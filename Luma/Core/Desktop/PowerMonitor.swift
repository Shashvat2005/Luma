import AppKit
import IOKit.ps
import Observation

nonisolated struct PowerState: Equatable {
    var sleeping = false
    var screensOff = false
    var locked = false
    var inactive = false
    var lowPower = false
    var hot = false
    var batteryPercent: Int?

    func shouldPause(_ settings: Preferences) -> Bool {
        if sleeping || screensOff || locked || inactive || hot { return true }
        if lowPower && (settings.pauseLowPower || settings.mode == .eco) { return true }
        if let batteryPercent {
            return settings.pauseBattery || settings.mode == .eco || batteryPercent <= settings.batteryLimit
        }
        return false
    }
}

@MainActor
final class PowerMonitor {
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    private var source: CFRunLoopSource?
    private var state = PowerState()
    var changed: ((PowerState) -> Void)?
    var screensChanged: (() -> Void)?
    var occlusionChanged: (() -> Void)?

    func start() {
        let workspace = NSWorkspace.shared.notificationCenter
        observe(workspace, NSWorkspace.willSleepNotification) { $0.state.sleeping = true }
        observe(workspace, NSWorkspace.didWakeNotification) { $0.state.sleeping = false }
        observe(workspace, NSWorkspace.screensDidSleepNotification) { $0.state.screensOff = true }
        observe(workspace, NSWorkspace.screensDidWakeNotification) { $0.state.screensOff = false }
        observe(workspace, NSWorkspace.sessionDidResignActiveNotification) { $0.state.inactive = true }
        observe(workspace, NSWorkspace.sessionDidBecomeActiveNotification) { $0.state.inactive = false }
        let distributed = DistributedNotificationCenter.default()
        observe(distributed, .init("com.apple.screenIsLocked")) { $0.state.locked = true }
        observe(distributed, .init("com.apple.screenIsUnlocked")) { $0.state.locked = false }
        observe(.default, ProcessInfo.thermalStateDidChangeNotification) { _ in }
        observe(.default, .NSProcessInfoPowerStateDidChange) { _ in }
        observe(.default, NSApplication.didChangeScreenParametersNotification) { $0.screensChanged?() }
        observe(workspace, NSWorkspace.didMountNotification) { $0.screensChanged?() }
        observe(workspace, NSWorkspace.didUnmountNotification) { $0.screensChanged?() }
        let token = NotificationCenter.default.addObserver(forName: NSWindow.didChangeOcclusionStateNotification,
                                                            object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.occlusionChanged?() }
        }
        observers.append((.default, token))
        source = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            MainActor.assumeIsolated {
                Unmanaged<PowerMonitor>.fromOpaque(context).takeUnretainedValue().refresh()
            }
        }, Unmanaged.passUnretained(self).toOpaque())?.takeRetainedValue()
        if let source { CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes) }
        refresh()
    }

    func stop() {
        for (center, token) in observers { center.removeObserver(token) }
        observers.removeAll()
        if let source { CFRunLoopSourceInvalidate(source) }
        source = nil
    }

    private func observe(_ center: NotificationCenter, _ name: Notification.Name,
                         _ action: @escaping @MainActor @Sendable (PowerMonitor) -> Void) {
        let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                action(self)
                self.refresh()
            }
        }
        observers.append((center, token))
    }

    private func refresh() {
        let process = ProcessInfo.processInfo
        state.lowPower = process.isLowPowerModeEnabled
        state.hot = [.serious, .critical].contains(process.thermalState)
        state.batteryPercent = nil
        if let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
           let sources = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as? [CFTypeRef] {
            for item in sources {
                guard let info = IOPSGetPowerSourceDescription(snapshot, item)?.takeUnretainedValue() as? [String: Any],
                      info[kIOPSPowerSourceStateKey] as? String == kIOPSBatteryPowerValue,
                      let value = info[kIOPSCurrentCapacityKey] as? Int,
                      let max = info[kIOPSMaxCapacityKey] as? Int, max > 0 else { continue }
                state.batteryPercent = value * 100 / max
            }
        }
        changed?(state)
    }
}

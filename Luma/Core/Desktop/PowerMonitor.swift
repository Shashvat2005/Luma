import AppKit
import IOKit.ps
import Observation

nonisolated enum PlaybackPause: Equatable {
    case manual, sleeping, display, locked, inactive, thermal, lowPower, battery, lowBattery

    var label: String {
        switch self {
        case .manual: String(localized: "Paused")
        case .sleeping: String(localized: "Mac asleep")
        case .display: String(localized: "Display asleep")
        case .locked: String(localized: "Screen locked")
        case .inactive: String(localized: "Inactive session")
        case .thermal: String(localized: "Cooling down")
        case .lowPower: String(localized: "Low Power Mode")
        case .battery: String(localized: "On battery")
        case .lowBattery: String(localized: "Low battery")
        }
    }
}

nonisolated struct PowerState: Equatable {
    var sleeping = false
    var screensOff = false
    var locked = false
    var inactive = false
    var lowPower = false
    var hot = false
    var batteryPercent: Int?

    func pauseReason(_ settings: Preferences) -> PlaybackPause? {
        if settings.paused { return .manual }
        if sleeping { return .sleeping }
        if screensOff { return .display }
        if locked { return .locked }
        if inactive { return .inactive }
        if hot { return .thermal }
        if lowPower && (settings.pauseLowPower || settings.mode == .eco) { return .lowPower }
        if let batteryPercent {
            if settings.pauseBattery || settings.mode == .eco { return .battery }
            if batteryPercent <= settings.batteryLimit { return .lowBattery }
        }
        return nil
    }

    func shouldPause(_ settings: Preferences) -> Bool { pauseReason(settings) != nil }

    mutating func reconcileForeground(onConsole: Bool, screenLocked: Bool, displayAwake: Bool) {
        guard onConsole, !screenLocked, displayAwake else { return }
        sleeping = false
        screensOff = false
        locked = false
        inactive = false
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
        observe(distributed, .init("com.apple.screenIsUnlocked")) {
            $0.state.locked = false
            $0.reconcileForeground()
        }
        observe(.default, NSApplication.didBecomeActiveNotification) { $0.reconcileForeground() }
        observe(workspace, NSWorkspace.activeSpaceDidChangeNotification) { $0.occlusionChanged?() }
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

    /// Recover from missed sleep/session notifications when the user returns.
    /// An ordinary background power update cannot clear a lock or sleep flag.
    private func reconcileForeground() {
        guard let session = CGSessionCopyCurrentDictionary() as? [String: Any] else { return }
        let active = session[kCGSessionOnConsoleKey] as? Bool == true &&
            session[kCGSessionLoginDoneKey] as? Bool == true
        let awake = NSScreen.screens.contains { screen in
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
                return false
            }
            return CGDisplayIsAsleep(number.uint32Value) == 0 && CGDisplayIsActive(number.uint32Value) != 0
        }
        state.reconcileForeground(onConsole: active, screenLocked: session["CGSSessionScreenIsLocked"] as? Bool == true,
                                  displayAwake: awake)
    }

    func userRequestedPlayback() {
        // A long Set Both export may finish while the screen is locked.
        if NSApp.isActive { reconcileForeground() }
        refresh()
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

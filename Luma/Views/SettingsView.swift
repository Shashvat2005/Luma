import SwiftUI
import ServiceManagement
import VideoToolbox

struct SettingsView: View {
    @Bindable var model: WallpaperCoordinator
    @State private var tab = 0

    var body: some View {
        VStack(spacing: 0) {
            Picker("Settings", selection: $tab) {
                Text("General").tag(0)
                Text("Lock Screen").tag(1)
                Text("Performance").tag(2)
                Text("Storage").tag(3)
                Text("Advanced").tag(4)
            }
            .pickerStyle(.segmented).labelsHidden().fixedSize().padding()
            Form {
                switch tab {
                case 0: GeneralSettings(model: model)
                case 1: LockSettings(model: model).onDisappear { model.endLockSetup() }
                case 2: PerformanceSettings(model: model)
                case 3: StorageSettings(model: model)
                default: AdvancedSettings(model: model)
                }
            }
            .formStyle(.grouped)
        }
        .onAppear {
            if model.recovery?.phase == .installing || model.recovery?.phase == .restoring { tab = 1 }
        }
        .onChange(of: model.reviewLock, initial: true) { _, requested in
            guard requested else { return }
            tab = 1
            model.reviewLock = false
        }
    }
}

struct GeneralSettings: View {
    @Bindable var model: WallpaperCoordinator
    var body: some View {
        Section("General") {
            Toggle("Launch at Login", isOn: Binding(get: { model.loginEnabled }, set: model.changeLogin))
            Toggle("Show Luma in the Menu Bar", isOn: $model.preferences.menuBar)
            Picker("Appearance", selection: $model.preferences.appearance) {
                Text("System").tag("system")
                Text("Light").tag("light")
                Text("Dark").tag("dark")
            }
        }
        Section("Desktop") {
            DisplayPicker(model: model)
            ScalingPicker(model: model)
            Picker("Playback Speed", selection: $model.preferences.speed) {
                ForEach([0.25, 0.5, 0.75, 1, 1.25, 1.5, 2], id: \.self) { speed in
                    Text("\(speed, format: .number)×").tag(speed)
                }
            }
            Toggle("Fade Between Videos", isOn: $model.preferences.fade)
            Text("Display and scaling choices apply the next time you set a desktop.").foregroundStyle(.secondary)
        }
        Section {
            Button("Restore Original Wallpaper") { model.restoreOriginal() }.disabled(model.busy != nil)
        } footer: {
            Text("Stops desktop loops and playlists. If Luma replaced an aerial, select the wallpaper folder to verify and restore the backup.")
        }
    }
}

struct LockSettings: View {
    @Bindable var model: WallpaperCoordinator
    @Environment(\.scenePhase) private var phase

    var body: some View {
        if model.recovery != nil || model.lockProgress.stage != nil {
            NativePlaybackSettings(model: model)
        }
        Section {
            if model.aerialDiagnostics?.selection?.hasSeparateScreenSaver == true {
                Text("Your desktop and screen saver both use the same aerial. Changing its movie affects both. If the lock screen stays still, choose Automatic in System Settings › Wallpaper › Screen Saver, then check again.")
            } else {
                Text("In System Settings › Wallpaper, select one downloaded Apple aerial. Turn on Show on all Spaces and choose Automatic under Screen Saver. Leave the start timer as it is.")
            }
            HStack {
                Button("Check Selected Aerial…") { model.checkLock() }
                    .accessibilityIdentifier("check-aerial")
                    .disabled(model.busy != nil)
                Text("Read-only check").font(.callout).foregroundStyle(.secondary)
            }
            Text(model.lockStatus).textSelection(.enabled)
            if let report = model.aerialDiagnostics {
                AerialDetails(report: report)
            }
        } header: {
            Text("1. Check your Apple aerial")
        } footer: {
            Text("Choose ~/Library/Application Support/com.apple.wallpaper when prompted. Press ⇧⌘G in the folder picker to enter the path.")
                .textSelection(.enabled)
        }
        .onChange(of: phase) { _, newPhase in
            if newPhase == .active { model.refreshLockCheck() }
        }

        Section {
            Text("Replacing the aerial can affect your system desktop and screen saver. Authentication stays with macOS. On macOS 27, the built-in Luma Player can check which video is open. It asks before restarting the wallpaper player. Restart is unavailable on macOS 26.")
            Toggle("Enable Experimental Lock Screen", isOn: $model.preferences.experiment)
                .accessibilityIdentifier("enable-lock")
            Toggle("Repeat Short Movies to at Least 3 Minutes", isOn: $model.preferences.extendLock)
                .disabled(!model.preferences.experiment)
        } header: {
            Text("2. Review the experiment")
        } footer: {
            Text("The tested Solstice setup used a three-minute movie. Repeating short clips uses more space. Restore the original before deleting Luma.")
        }
        Section("3. Choose your video") {
            if let item = model.setupWallpaper {
                LabeledContent(model.requestedBoth ? "Desktop and Lock Screen" : "Lock Screen", value: item.title)
                Button("Review Replacement…") {
                    model.checkLock(item, both: model.requestedBoth)
                }
                .accessibilityIdentifier("review-replacement")
                .disabled(!model.preferences.experiment || model.busy != nil ||
                          model.aerialDiagnostics?.selection == nil || model.aerialDiagnostics?.canWriteVideos != true)
            } else {
                Text("Open a video in your library and choose Set Lock Screen. You’ll review the exact movie and backup before anything changes.")
                Button("Open My Library") { model.section = .library }
            }
        }
        Section("Recovery") {
            if let saved = model.recovery {
                Text(saved.id.uuidString).textSelection(.enabled)
                Text("Backup SHA-256 \(saved.original)").font(.caption).textSelection(.enabled)
            }
            Button("Restore Original Wallpaper") { model.restoreOriginal() }.disabled(model.busy != nil)
            Button("Open Recovery Folder") { NSWorkspace.shared.open(model.storage.support.appending(path: "Recovery")) }
                .disabled(model.recovery == nil)
        }
    }
}

private struct NativePlaybackSettings: View {
    let model: WallpaperCoordinator

    var body: some View {
        Section("Native Playback") {
            if let stage = model.lockProgress.stage {
                Label(stage.label, systemImage: stage == .confirmed ? "checkmark.circle" : "play.rectangle")
                    .font(.headline)
            }
            if model.recovery?.phase == .installed || model.recovery?.phase == .restored {
                Text(model.recovery?.phase == .restored
                     ? "Expected on lock · Original Apple aerial"
                     : "Expected on lock · Your installed video")
                    .foregroundStyle(.secondary)
                if model.lockProgress.stage == .blackOnLock {
                    Text(model.lockProgress.previouslyPlayed
                         ? "The video played before, then went black on a later lock. Your desktop plays separately."
                         : "Your desktop plays separately. A black lock screen can mean macOS stopped reading the video.")
                }
                if model.lockProgress.stage == .needsPreparation {
                    Text("This older video lacks frame information that macOS can use when unlocking. Open the original video and choose Set Lock Screen to review a new export. Your desktop and original backup will stay in place.")
                    Button("Open Discover") { model.section = .discover }
                    Button("Open My Library") { model.section = .library }
                } else if model.lockProgress.stage != .confirmed {
                    Text("Check the video format and which copy macOS has open. Luma Player asks before any restart.")
                        .foregroundStyle(.secondary)
                    Button("Check Wallpaper Player…") { model.checkLock(refreshOnly: true) }
                        .accessibilityIdentifier("retry-refresh")
                    if model.lockProgress.request != nil {
                        Text("Review the result in Luma Player. If the right movie is already open, no restart is needed.")
                    }
                }
                if model.lockProgress.stage == .awaitingPlayback || model.lockProgress.stage == .refreshPending ||
                    model.lockProgress.stage == .blackOnLock {
                    Text("Press Control–Command–Q. After unlocking, report what you saw while the Mac was locked.")
                    HStack {
                        Button("Expected Movie Played") { model.recordLockPlayback(true) }
                        Menu("Report a Problem") {
                            Button("Black While Locked") { model.recordBlackLock() }
                            Button("Animated, Then Black After Unlock") {
                                model.recordLockPlayback(true, blackAfterUnlock: true)
                            }
                            Button("Wrong Movie or Still Frame") { model.recordLockPlayback(false) }
                        }
                        .fixedSize()
                    }
                } else if model.lockProgress.stage == .confirmed {
                    if model.lockProgress.blackAfterUnlock {
                        Text("The lock video played. Keep Luma running in the menu bar for your desktop. Closing the window is fine. Quitting reveals the system background.")
                        if model.preferences.displays.isEmpty {
                            Text("Choose Set Desktop in your library. This leaves the lock screen unchanged.")
                        } else {
                            Button("Show Saved Desktop") { model.showSavedDesktop() }
                        }
                        Button("Desktop Looks Right Now") { model.recordLockPlayback(true) }
                    } else {
                        Button("Black Desktop After Unlock") { model.recordLockPlayback(true, blackAfterUnlock: true) }
                    }
                    Button("Black on a Later Lock") { model.recordBlackLock() }
                    Button("Wrong Movie or Still Frame on Lock") { model.recordLockPlayback(false) }
                }
            }
            if model.lockProgress.history.count > 1 {
                DisclosureGroup("Verification History") {
                    ForEach(Array(model.lockProgress.history.enumerated()), id: \.offset) { _, stage in
                        Text(stage.label).font(.callout)
                    }
                }
            }
        }
        .disabled(model.busy != nil)
    }
}

private struct AerialDetails: View {
    let report: AerialDiagnostics

    var body: some View {
        let unknown = String(localized: "Unknown")
        DisclosureGroup("Aerial Diagnostics") {
            Group {
                LabeledContent("Last Check", value: report.checkedAt.formatted(date: .abbreviated, time: .standard))
                LabeledContent("System", value: ProcessInfo.processInfo.operatingSystemVersionString)
                LabeledContent("Wallpaper", value: report.name ?? unknown)
                LabeledContent("Asset ID", value: report.assetID?.uuidString ?? unknown)
                LabeledContent("Provider", value: report.provider ?? unknown)
                LabeledContent("Shuffle", value: report.shuffle ?? unknown)
                LabeledContent("Screen Saver", value: report.screenSaver ?? unknown)
                LabeledContent("Scope", value: report.scope ?? unknown)
                LabeledContent("File Access", value: report.access)
                if let selection = report.selection {
                    LabeledContent("Movie SHA-256", value: selection.sha256)
                }
            }
            .textSelection(.enabled)
            .font(.callout)
        }
    }
}

struct PerformanceSettings: View {
    @Bindable var model: WallpaperCoordinator
    var body: some View {
        Section {
            Picker("Desktop Quality", selection: $model.preferences.mode) {
                Text("Eco").tag(PerformanceMode.eco)
                Text("Balanced").tag(PerformanceMode.balanced)
                Text("Quality").tag(PerformanceMode.quality)
            }
            .pickerStyle(.segmented)
            switch model.preferences.mode {
            case .eco: Text("Up to 1080p at 24 fps. Pauses on battery and in Low Power Mode.")
            case .balanced: Text("Up to 1440p at 30 fps. Larger movies get a cached desktop copy.")
            case .quality: Text("Up to 4K at the original frame rate.")
            }
        } header: { Text("Playback") }
        Section {
            Toggle("Pause on Battery", isOn: $model.preferences.pauseBattery)
            Toggle("Pause in Low Power Mode", isOn: $model.preferences.pauseLowPower)
            Stepper("Pause at or below \(Double(model.preferences.batteryLimit) / 100, format: .percent) battery",
                    value: $model.preferences.batteryLimit, in: 0...90, step: 5)
        } header: { Text("Power") } footer: {
            Text("The battery threshold applies even when Pause on Battery is off. Playback resumes when power conditions allow.")
        }
        .disabled(model.preferences.mode == .eco)
        Section {
            Toggle("Pause Fully Covered Displays", isOn: $model.preferences.pauseCovered)
        } footer: {
            Text("Coverage depends on macOS window visibility reports. Luma also pauses on sleep, session lock notifications and serious thermal pressure.")
        }
    }
}

struct StorageSettings: View {
    @Bindable var model: WallpaperCoordinator
    var body: some View {
        Section {
            Toggle("Reference New Videos in Place", isOn: $model.preferences.referenceFiles)
            Text("For external SSDs, leave the drive connected during playback. Turn this off to copy future imports into Luma’s library.")
                .foregroundStyle(.secondary)
            Text(model.storage.library.path).textSelection(.enabled).font(.callout)
            Button("Show Luma Storage") { NSWorkspace.shared.open(model.storage.support) }
        } header: { Text("Imports") }
        Section {
            if model.usage.count == 4 {
                LabeledContent("Managed Originals") { Text(model.usage[0], format: .byteCount(style: .file)) }
                LabeledContent("Playback Cache") { Text(model.usage[1], format: .byteCount(style: .file)) }
                LabeledContent("Prepared Movies") { Text(model.usage[2], format: .byteCount(style: .file)) }
                LabeledContent("Protected Backups") { Text(model.usage[3], format: .byteCount(style: .file)) }
            }
            Button("Clear Unused Playback Cache") { Task { await model.storageUsage(clear: true) } }
                .disabled(model.busy != nil)
        } header: { Text("Disk Usage") }
        .task { await model.storageUsage() }
    }
}

struct AdvancedSettings: View {
    let model: WallpaperCoordinator
    var body: some View {
        Section("Diagnostics") {
            LabeledContent("HEVC Hardware Decoding") {
                Text(VTIsHardwareDecodeSupported(kCMVideoCodecType_HEVC) ? "Available" : "Unavailable")
            }
            LabeledContent("Active Desktop Players") { Text(model.desktop.surfaces.count, format: .number) }
            Text(model.lockStatus).textSelection(.enabled)
            Button("Export Session Log…") { model.exportLog() }
            Text("Logs may include file names and local paths. Review before sharing.").foregroundStyle(.secondary)
        }
        Section {
            Button("Restore Preferences") {
                var defaults = Preferences()
                defaults.displays = model.preferences.displays
                model.stopRotation()
                model.preferences = defaults
            }
            Button("Show Welcome") { model.onboarding = true }
        } footer: { Text("Restoring preferences leaves your videos, current desktop, backups and login item in place.") }
    }
}

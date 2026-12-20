import SwiftUI
import AppKit

/// Diagnostics run before SwiftData, playback or the application delegate start.
@main
enum LumaEntryPoint {
    @MainActor static func main() {
        if CommandLine.arguments.dropFirst().elementsEqual(["--audit-player"]) {
            let host = Bundle.main.bundleURL
            let sibling = host.deletingLastPathComponent().appending(path: "Luma Player.app")
            let status = PlayerCompanion.signatureStatus(sibling, host: host)
            let readable = FileManager.default.isReadableFile(atPath: sibling.appending(path: "Contents/Info.plist").path)
            print("siblingReadable=\(readable) signatureStatus=\(status)")
            exit(status == 0 ? EXIT_SUCCESS : EXIT_FAILURE)
        }
        if CommandLine.arguments.dropFirst().elementsEqual(["--audit-original-video"]) {
            Task.detached {
                do {
                    let storage = Storage()
                    let audit = try RecoveryAudit.read(support: storage.support)
                    let url = storage.backups.appending(path: audit.record.id.uuidString + ".mov")
                    let video = try await VideoProcessingService.shared.inspect(url)
                    print("Original \(video.resolution) \(video.codec) \(video.fps) fps")
                    print(try await MovieTiming.read(url).summary)
                    print(try await TemporalLayers.read(url).summary)
                    let preferences = try Preferences.load(.standard)
                    print("desktopAssignments=\(preferences.displays.count) allDisplays=\(preferences.displays["*"] != nil) paused=\(preferences.paused)")
                    exit(EXIT_SUCCESS)
                } catch {
                    FileHandle.standardError.write(Data((error.localizedDescription + "\n").utf8))
                    exit(EXIT_FAILURE)
                }
            }
            dispatchMain()
        }
        if CommandLine.arguments.dropFirst().elementsEqual(["--audit-recovery"]) {
            do {
                let storage = Storage()
                print(try RecoveryAudit.read(support: storage.support).summary)
                if FileManager.default.fileExists(atPath: storage.prepared.path) {
                    let files = try FileManager.default.contentsOfDirectory(at: storage.prepared, includingPropertiesForKeys: nil)
                    print("preparedFiles=\(files.count)")
                } else {
                    print("preparedFiles=0")
                }
                return
            } catch {
                FileHandle.standardError.write(Data((error.localizedDescription + "\n").utf8))
                exit(EXIT_FAILURE)
            }
        }
        LumaApp.main()
    }
}

struct LumaApp: App {
    @State private var model = WallpaperCoordinator()
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        Window("Luma", id: "library") {
            ContentView(model: model)
                .task {
                    delegate.model = model
                    await model.start()
                }
                .preferredColorScheme(model.preferences.appearance == "dark" ? .dark :
                                      model.preferences.appearance == "light" ? .light : nil)
        }
        .defaultSize(width: 1100, height: 760)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Import Videos…") { model.chooseVideos() }
                    .keyboardShortcut("i")
                    .disabled(model.busy != nil)
            }
            CommandGroup(replacing: .appSettings) {
                LibraryLink(model: model, settings: true)
                    .keyboardShortcut(",")
            }
        }
        MenuBarExtra("Luma", systemImage: "sun.horizon.fill", isInserted: $model.preferences.menuBar) {
            PlaybackMenu(model: model)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    weak var model: WallpaperCoordinator?
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    func applicationWillTerminate(_ notification: Notification) { model?.shutdown() }
}

struct LibraryLink: View {
    let model: WallpaperCoordinator
    var settings = false
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button(settings ? LocalizedStringResource("Settings…") : LocalizedStringResource("Open Luma")) {
            model.detail = nil
            model.section = settings ? .settings : .library
            openWindow(id: "library")
            NSApp.activate()
        }
    }
}

struct PlaybackMenu: View {
    @Bindable var model: WallpaperCoordinator

    var body: some View {
        if let current = model.current { Text(current.title) } else { Text("System wallpaper") }
        Button(model.preferences.paused ? LocalizedStringResource("Resume") : LocalizedStringResource("Pause")) {
            model.preferences.paused.toggle()
        }
        Button("Previous Wallpaper") { model.advance(-1) }
        Button("Next Wallpaper") { model.advance() }
        Button("Shuffle") { model.advance(shuffle: true) }
        Toggle("Battery Saver", isOn: $model.preferences.pauseBattery)
        Divider()
        LibraryLink(model: model)
        LibraryLink(model: model, settings: true)
        Button("Restore Original Wallpaper") { model.restoreOriginal() }.disabled(model.busy != nil)
        Divider()
        Button("Quit Luma") { NSApp.terminate(nil) }.keyboardShortcut("q")
    }
}

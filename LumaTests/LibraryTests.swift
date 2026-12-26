import Foundation
import Testing
import SwiftData
@testable import Luma

struct LibraryTests {
    @MainActor @Test func reloadsSavedLibrary() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        try Files.directory(root)
        let storage = Storage(support: root, cache: root.appending(path: "cache"))
        let library = LibraryService(storage: storage)
        let item = try await library.ingest(LocalCatalog.url("Glacier"), known: [], reference: false)
        let schema = Schema([Wallpaper.self, Playlist.self])
        let config = ModelConfiguration(schema: schema, url: root.appending(path: "test.store"), cloudKitDatabase: .none)
        do {
            let container = try ModelContainer(for: schema, configurations: [config])
            let wallpaper = Wallpaper(item)
            wallpaper.favourite = true
            container.mainContext.insert(wallpaper)
            container.mainContext.insert(Playlist(title: "Morning", members: [item.id]))
            try container.mainContext.save()
        }
        let reopened = try ModelContainer(for: schema, configurations: [config])
        let saved = try #require(reopened.mainContext.fetch(FetchDescriptor<Wallpaper>()).first)
        #expect(saved.favourite && saved.id == item.id)
        #expect(saved.metadata == item.metadata)
        #expect(saved.thumbnail == item.thumbnail)
        #expect(try reopened.mainContext.fetch(FetchDescriptor<Playlist>()).first?.members == [item.id])
    }
    @Test func managedImportDuplicateAndCleanup() async throws {
        let root = FileManager.default.temporaryDirectory.resolvingSymlinksInPath().appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let storage = Storage(support: root, cache: root.appending(path: "cache"))
        let service = LibraryService(storage: storage)
        let source = try LocalCatalog.url("Solstice")
        let item = try await service.ingest(source, known: [], reference: false)
        let copy = try storage.managed(item.id, ext: item.ext)
        #expect(try Files.digest(copy) == item.digest)
        await #expect(throws: (any Error).self) {
            try await service.ingest(source, known: [item.digest], reference: false)
        }
        try Files.directory(storage.backups)
        try Files.directory(storage.cache)
        let backup = storage.backups.appending(path: "protected.mov")
        let cached = storage.cache.appending(path: "temp.mov")
        try Data([42]).write(to: backup)
        try Data([21]).write(to: cached)
        try await service.clearCache(excluding: [cached])
        #expect(try await service.usage()[1] == 1)
        try await service.clearCache(excluding: [])
        #expect(try await service.usage()[1] == 0)
        #expect(try Data(contentsOf: backup) == Data([42]))
        try await service.removeCopy(item.id, ext: item.ext)
        #expect(!FileManager.default.fileExists(atPath: copy.path))
        #expect(try Files.digest(source) == item.digest)
    }

    @Test func referencesDoNotCopy() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        try Files.directory(root)
        let service = LibraryService(storage: Storage(support: root, cache: root.appending(path: "cache")))
        let url = root.appending(path: "personal.mov")
        try FileManager.default.copyItem(at: LocalCatalog.url("Glacier"), to: url)
        let item = try await service.ingest(url, known: [], reference: true)
        let reference = try await service.resolve(id: item.id, ext: item.ext, bookmark: item.bookmark, sample: nil)
        #expect(try Files.digest(reference.url) == item.digest)
        #expect(try await service.usage()[0] == 0)
        #expect(FileManager.default.fileExists(atPath: url.path))
    }

    @MainActor @Test func catalogAndPersistence() async throws {
        let model = WallpaperCoordinator(testing: true)
        defer { model.shutdown() }
        await model.start()
        #expect(model.errorMessage == nil)
        #expect(model.wallpapers.count == 3)
        let item = try #require(model.wallpapers.first)
        #expect(model.url(for: item) != nil)
        item.favourite = true
        model.createPlaylist("Dusk")
        model.playlists.first?.members.append(item.id)
        model.save()
        #expect(model.errorMessage == nil)
        #expect(model.playlists.first?.members == [item.id])
    }

    @Test func displayPreferences() throws {
        let name = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        var prefs = Preferences()
        prefs.displays["display"] = DisplayConfiguration(id: UUID(), scaling: .crop, cropX: 0.2, cropY: 0.7)
        prefs.mode = .eco
        try prefs.save(defaults)
        #expect(try Preferences.load(defaults) == prefs)
    }

    @Test func powerTransitions() {
        var prefs = Preferences()
        var state = PowerState()
        #expect(!state.shouldPause(prefs))
        state.locked = true
        state.screensOff = true
        state.locked = false
        #expect(state.shouldPause(prefs))
        state.screensOff = false
        state.batteryPercent = 10
        #expect(state.shouldPause(prefs))
        state.batteryPercent = 85
        #expect(!state.shouldPause(prefs))
        prefs.mode = .eco
        #expect(state.shouldPause(prefs))
        state.batteryPercent = nil
        state.hot = true
        #expect(state.shouldPause(prefs))
        state.hot = false
        state.lowPower = true
        #expect(state.shouldPause(prefs))
    }

    @Test func foregroundReconcilesMissedNotificationsAndHonorsPowerPolicy() {
        var prefs = Preferences()
        var state = PowerState(sleeping: true, screensOff: true, locked: true, inactive: true)
        let sleeping = state
        state.reconcileForeground(onConsole: false, screenLocked: false, displayAwake: true)
        state.reconcileForeground(onConsole: true, screenLocked: true, displayAwake: true)
        state.reconcileForeground(onConsole: true, screenLocked: false, displayAwake: false)
        #expect(state == sleeping)
        state.reconcileForeground(onConsole: true, screenLocked: false, displayAwake: true)
        #expect(!state.shouldPause(prefs))
        state.hot = true
        state.lowPower = true
        state.batteryPercent = prefs.batteryLimit
        state.reconcileForeground(onConsole: true, screenLocked: false, displayAwake: true)
        #expect(state.pauseReason(prefs) == .thermal)
        state.hot = false
        #expect(state.pauseReason(prefs) == .lowPower)
        state.lowPower = false
        #expect(state.pauseReason(prefs) == .lowBattery)
        state.batteryPercent = prefs.batteryLimit + 1
        #expect(state.pauseReason(prefs) == nil)
        prefs.pauseBattery = true
        #expect(state.pauseReason(prefs) == .battery)
        prefs.paused = true
        state.batteryPercent = nil
        #expect(state.pauseReason(prefs) == .manual)
    }
}

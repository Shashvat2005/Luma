import Foundation
import Testing
@testable import Luma

/// Reproduce the 27.0.1 store shape with temporary UUIDs, movies and manifest.
struct AerialDetectionTests {
    private typealias Record = [String: Any]

    private func plist(_ value: Record) throws -> Data {
        try PropertyListSerialization.data(fromPropertyList: value, format: .binary, options: 0)
    }

    private func linked(_ id: UUID, shuffle: Any? = "$null",
                        provider: String = "com.apple.wallpaper.choice.aerials",
                        configuration: Data? = nil) throws -> Record {
        let config = try configuration ?? plist(["assetID": id.uuidString])
        let choice: Record = ["Provider": provider, "Configuration": config, "Files": []]
        let options = try plist(["aerialVariant": ["picker": ["_0": ["id": UUID().uuidString]]]])
        var content: Record = ["Choices": [choice], "EncodedOptionValues": options]
        content["Shuffle"] = shuffle
        return ["Type": "linked", "Linked": ["Content": content, "LastUse": Date()]]
    }

    private func write(_ f: AerialFixture, project: Record, overrides: Record = [:]) throws {
        var index: Record = ["AllSpacesAndDisplays": project, "SystemDefault": project,
                             "Displays": Record(), "Spaces": Record()]
        index.merge(overrides) { _, new in new }
        try plist(index).write(to: f.index, options: .atomic)
    }

    @Test(arguments: [true, false])
    func inheritedAutomaticSaver(withNullSentinel: Bool) throws {
        let f = try AerialFixture()
        defer { f.cleanup() }
        let store = AerialStore(root: f.root, majorVersion: 27)
        try write(f, project: linked(f.id, shuffle: withNullSentinel ? "$null" : nil))
        let manifest = f.root.appending(path: "aerials/manifest")
        let table = manifest.appending(path: "TVIdleScreenStrings.bundle/Contents/Resources/Localizable.nocache.loctable")
        try Files.directory(table.deletingLastPathComponent())
        let key = "DB_D002_C003_NAME"
        try plist(["en": [key: "Dubai Skyline"]]).write(to: table)
        let other = UUID()
        try Data("other".utf8).write(to: store.movie(other))
        let assets: [Record] = [
            ["id": other.uuidString, "accessibilityLabel": "Dubai"],
            ["id": f.id.uuidString, "accessibilityLabel": "Dubai", "localizedNameKey": key, "includeInShuffle": true]
        ]
        try JSONSerialization.data(withJSONObject: ["assets": assets]).write(to: manifest.appending(path: "entries.json"))
        let before = try Data(contentsOf: f.index)
        let report = try store.inspect()
        #expect(report.failure == nil)
        #expect(report.name == "Dubai Skyline")
        #expect(report.assetID == f.id)
        #expect(report.provider == "com.apple.wallpaper.choice.aerials")
        #expect(report.screenSaver?.contains("Automatic") == true)
        #expect(report.shuffle?.contains("Off") == true)
        #expect(report.selection?.movie.path == f.movie.path)
        #expect(report.selection?.downloads == 2)
        #expect(try Data(contentsOf: f.index) == before)
        #expect(try Data(contentsOf: f.movie) == Data("before".utf8))
        #expect(!FileManager.default.fileExists(atPath: f.support.path))
    }

    // After reselecting an aerial on macOS 27, Desktop and Idle can be
    // independent choices. Their display options and timestamps can differ.
    private func individual(desktop: Record, idle: Record) throws -> Record {
        let background = try #require(desktop["Linked"] as? Record)
        let saver = try #require(idle["Linked"] as? Record)
        return ["Type": "individual", "Desktop": background, "Idle": saver]
    }

    @Test func matchingSeparateProjectsOn27() throws {
        let f = try AerialFixture()
        defer { f.cleanup() }
        let project = try individual(desktop: linked(f.id), idle: linked(f.id, shuffle: nil))
        try write(f, project: project, overrides: ["Spaces": ["work": ["Default": project]]])
        let before = try Data(contentsOf: f.index)
        let report = try AerialStore(root: f.root, majorVersion: 27).inspect()
        #expect(report.selection?.id == f.id)
        #expect(report.selection?.movie == f.movie)
        #expect(report.screenSaver?.contains("Separate") == true)
        #expect(report.shuffle?.contains("Off") == true)
        #expect(try f.store.inspect().selection == nil) // No evidence for this layout on 26.
        #expect(try Data(contentsOf: f.index) == before)
        #expect(!FileManager.default.fileExists(atPath: f.support.path))
    }

    @Test(arguments: ["Desktop", "Idle"])
    func unsafeSeparateChoiceFailsClosed(branch: String) throws {
        let f = try AerialFixture()
        defer { f.cleanup() }
        let store = AerialStore(root: f.root, majorVersion: 27)
        let pair = try individual(desktop: linked(f.id), idle: linked(f.id))
        let badChoices: [Record] = try [
            linked(UUID()), linked(f.id, provider: "other.provider"),
            linked(f.id, shuffle: ["order": "random"]), linked(f.id, configuration: Data())
        ]
        var invalid = badChoices.compactMap { $0["Linked"] as? Record }
        let choice: Record = ["Provider": "com.apple.wallpaper.choice.aerials",
                              "Configuration": try plist(["assetID": f.id.uuidString])]
        var redirected = choice
        redirected["Files"] = ["external.mov"]
        invalid.append(["Content": ["Choices": [choice, choice]]])
        invalid.append(["Content": ["Choices": [redirected]]])
        for bad in invalid + [Record()] {
            var project = pair
            project[branch] = bad
            try write(f, project: project)
            let report = try store.inspect()
            #expect(report.selection == nil)
            #expect(report.failure?.contains(branch) == true)
        }
        var incomplete = pair
        incomplete[branch] = nil
        try write(f, project: incomplete)
        #expect(throws: LumaError.self) { try store.selection() }
        var mixed = pair
        mixed["Linked"] = pair["Desktop"]
        try write(f, project: mixed)
        #expect(throws: LumaError.self) { try store.selection() }
    }

    @Test func changingScreenSaverInvalidatesReviewAndPreservesBackup() async throws {
        let f = try AerialFixture()
        defer { f.cleanup() }
        let store = AerialStore(root: f.root, majorVersion: 27)
        let engine = LockScreenEngine(store: store, support: f.support)
        try await engine.install(prepared: f.prepared, approved: store.selection())
        let original = try Files.digest(f.backup)
        let journal = try Data(contentsOf: f.journal)
        let saved = try #require(try await engine.record())
        let reviewed = try store.selection()
        let pair = try individual(desktop: linked(f.id), idle: linked(f.id))
        try write(f, project: pair)
        let check = try await engine.refreshRequest(for: saved)
        #expect(check.asset == f.id)
        #expect(check.digest == reviewed.sha256)
        try Data("new video".utf8).write(to: f.prepared)
        await #expect(throws: LumaError.self) { try await engine.install(prepared: f.prepared, approved: reviewed) }
        let fresh = try store.selection()
        let mismatch = try individual(desktop: linked(f.id), idle: linked(UUID()))
        try write(f, project: pair, overrides: ["Displays": ["external": mismatch]])
        await #expect(throws: LumaError.self) { try await engine.refreshRequest(for: saved) }
        await #expect(throws: LumaError.self) { try await engine.install(prepared: f.prepared, approved: fresh) }
        #expect(try Data(contentsOf: f.journal) == journal)
        #expect(try Files.digest(f.movie) == reviewed.sha256)
        try write(f, project: pair)
        try await engine.install(prepared: f.prepared, approved: store.selection())
        #expect(try Files.digest(f.backup) == original)
        try await engine.restore(confirmedID: f.id)
        #expect(try Files.digest(f.movie) == original)
    }

    @Test func recheckAfterIdleOnlyProject() throws {
        let f = try AerialFixture()
        defer { f.cleanup() }
        let store = AerialStore(root: f.root, majorVersion: 27)
        let saver = ["Provider": "com.apple.wallpaper.choice.screen-saver"]
        try write(f, project: ["Type": "idle", "Idle": ["Content": ["Choices": [saver]]]])
        let failed = try store.inspect()
        #expect(failed.selection == nil)
        #expect(failed.provider == saver["Provider"])
        #expect(failed.failure?.contains("AllSpacesAndDisplays") == true)
        #expect(failed.failure?.contains("idle") == true)
        #expect(failed.failure?.contains("shuffle") == false)
        try write(f, project: linked(f.id))
        #expect(try store.inspect().selection?.id == f.id)
    }

    @Test(arguments: ["SystemDefault", "Displays.external", "Spaces.work.Default", "Spaces.work.Displays.external"])
    func verifiesEveryOverride(path: String) throws {
        let f = try AerialFixture()
        defer { f.cleanup() }
        let store = AerialStore(root: f.root, majorVersion: 27)
        for id in [f.id, UUID()] {
            var node = try linked(id)
            for key in path.split(separator: ".").reversed() { node = [String(key): node] }
            try write(f, project: linked(f.id), overrides: node)
            let report = try store.inspect()
            if id == f.id {
                #expect(report.selection?.id == f.id)
            } else {
                #expect(report.selection == nil)
                #expect(report.assetID == f.id)
                #expect(report.failure?.contains(path) == true)
                #expect(report.failure?.contains(id.uuidString) == true)
                #expect(throws: LumaError.self) { try store.selection() }
            }
        }
    }

    @Test func rejectsUnsafeChoicesWithSpecificReasons() throws {
        let f = try AerialFixture()
        defer { f.cleanup() }
        let store = AerialStore(root: f.root, majorVersion: 27)
        var separate = try linked(f.id)
        separate["Idle"] = Record()
        let cases: [(Record, String)] = try [
            (linked(f.id, shuffle: ["Order": "random"]), "Shuffle"),
            (linked(f.id, shuffle: true), "Shuffle"),
            (linked(f.id, provider: "another.provider"), "another.provider"),
            (linked(f.id, configuration: Data("malformed".utf8)), "Configuration"),
            (linked(f.id, configuration: plist(["assetID": "invalid"])), "assetID"),
            (separate, "Idle")
        ]
        for (project, reason) in cases {
            try write(f, project: project)
            let report = try store.inspect()
            #expect(report.selection == nil)
            #expect(report.failure?.contains(reason) == true)
        }
    }

    @Test func readOnlyFolderAllowsDiscoveryButPreventsInstallation() async throws {
        let f = try AerialFixture()
        let fm = FileManager.default
        defer {
            try? fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: f.store.videos.path)
            f.cleanup()
        }
        let store = AerialStore(root: f.root, majorVersion: 27)
        let engine = LockScreenEngine(store: store, support: f.support)
        try fm.setAttributes([.posixPermissions: 0o500], ofItemAtPath: store.videos.path)
        let report = try await engine.inspect()
        let approved = try #require(report.selection)
        #expect(!report.canWriteVideos)
        #expect(approved.id == f.id)
        await #expect(throws: LumaError.self) {
            try await engine.install(prepared: f.prepared, approved: approved)
        }
        #expect(!fm.fileExists(atPath: f.support.path))
        #expect(try Files.digest(f.movie) == approved.sha256)
    }

    @Test func rejectsChangedDisplayAfterReview() async throws {
        let f = try AerialFixture()
        defer { f.cleanup() }
        let store = AerialStore(root: f.root, majorVersion: 27)
        let engine = LockScreenEngine(store: store, support: f.support)
        try write(f, project: linked(f.id))
        let approved = try #require(try await engine.inspect().selection)
        try write(f, project: linked(f.id), overrides: ["Displays": ["external": try linked(UUID())]])
        await #expect(throws: LumaError.self) {
            try await engine.install(prepared: f.prepared, approved: approved)
        }
        #expect(!FileManager.default.fileExists(atPath: f.backup.path))
        #expect(!FileManager.default.fileExists(atPath: f.journal.path))
        #expect(try Files.digest(f.movie) == approved.sha256)
    }

    @Test func rejectsUnknownOverridesAndDuplicateManifestMatches() throws {
        let f = try AerialFixture()
        defer { f.cleanup() }
        let store = AerialStore(root: f.root, majorVersion: 27)
        try write(f, project: linked(f.id), overrides: ["Spaces": ["work": ["FutureScope": try linked(UUID())]]])
        let unsafe = try store.inspect()
        #expect(unsafe.failure?.contains("Spaces.work") == true)
        #expect(unsafe.selection == nil)
        try write(f, project: linked(f.id))
        let entry = ["id": f.id.uuidString]
        try JSONSerialization.data(withJSONObject: ["assets": [entry, entry]])
            .write(to: f.root.appending(path: "aerials/manifest/entries.json"))
        let duplicate = try store.inspect()
        #expect(duplicate.failure?.contains("Found 2") == true)
        #expect(duplicate.selection == nil)
    }

    @Test func distinguishesMissingDownloadFromMissingAccess() throws {
        let f = try AerialFixture()
        defer { f.cleanup() }
        let store = AerialStore(root: f.root, majorVersion: 27)
        try FileManager.default.removeItem(at: f.movie)
        let missing = try store.inspect()
        #expect(missing.assetID == f.id)
        #expect(missing.failure?.contains(f.movie.lastPathComponent) == true)
        #expect(missing.selection == nil)
        try FileManager.default.removeItem(at: f.index)
        let unreadable = try store.inspect()
        #expect(unreadable.assetID == nil)
        #expect(unreadable.failure?.contains("Index.plist") == true)
        #expect(unreadable.selection == nil)
    }
}

import Foundation
import Testing
@testable import Luma

struct AerialFixture {
    let root = FileManager.default.temporaryDirectory.resolvingSymlinksInPath().appending(path: UUID().uuidString)
    let id = UUID()
    var store: AerialStore { AerialStore(root: root, majorVersion: 26) }
    var support: URL { root.appending(path: "support") }
    var movie: URL { store.videos.appending(path: id.uuidString + ".mov") }
    var prepared: URL { root.appending(path: "test.mov") }
    var backup: URL { support.appending(path: "Backups/OriginalAerials/" + id.uuidString + ".mov") }
    var journal: URL { support.appending(path: "Recovery/transaction.json") }
    var index: URL { root.appending(path: "Store/Index.plist") }
    var engine: LockScreenEngine { LockScreenEngine(store: store, support: support) }

    init() throws {
        try Files.directory(store.videos)
        try Files.directory(root.appending(path: "Store"))
        try Files.directory(root.appending(path: "aerials/manifest"))
        try Data("before".utf8).write(to: movie)
        try Data("after".utf8).write(to: prepared)
        try JSONSerialization.data(withJSONObject: ["assets": [["id": id.uuidString]]])
            .write(to: root.appending(path: "aerials/manifest/entries.json"))
        try select(id)
    }

    func select(_ id: UUID, conflict: Bool = false) throws {
        func entry(_ id: UUID) throws -> [String: Any] {
            let config = try PropertyListSerialization.data(fromPropertyList: ["assetID": id.uuidString], format: .binary, options: 0)
            let choice: [String: Any] = ["Provider": "com.apple.wallpaper.choice.aerials", "Configuration": config]
            return ["Type": "linked", "Linked": ["Content": ["Choices": [choice]]]]
        }
        let plist = try ["AllSpacesAndDisplays": entry(id), "SystemDefault": entry(conflict ? UUID() : id)]
        try PropertyListSerialization.data(fromPropertyList: plist, format: .binary, options: 0).write(to: index)
    }

    func cleanup() { try? FileManager.default.removeItem(at: root) }
}

struct LockScreenTests {
    @Test func refusesWrongRecoveryIDAndModifiedRestoredMovie() async throws {
        let f = try AerialFixture()
        defer { f.cleanup() }
        let engine = f.engine
        try await engine.install(prepared: f.prepared, approved: f.store.selection())
        await #expect(throws: LumaError.self) { try await engine.restore(confirmedID: UUID()) }
        #expect(try Files.digest(f.movie) == Files.digest(f.prepared))
        try await engine.restore(confirmedID: f.id)
        try FileManager.default.removeItem(at: f.backup)
        try Data("changed by another utility".utf8).write(to: f.movie)
        await #expect(throws: LumaError.self) {
            try await engine.install(prepared: f.prepared, approved: f.store.selection())
        }
        #expect(!FileManager.default.fileExists(atPath: f.backup.path))
    }

    @Test func staleManifestOrProviderCannotSelectDownloads() throws {
        let f = try AerialFixture()
        defer { f.cleanup() }
        try Data(#"{"assets":[]}"#.utf8).write(to: f.root.appending(path: "aerials/manifest/entries.json"))
        #expect(throws: LumaError.self) { try f.store.selection() }
        try PropertyListSerialization.data(fromPropertyList: ["AllSpacesAndDisplays": ["Type": "idle"]],
                                            format: .binary, options: 0).write(to: f.index)
        #expect(throws: LumaError.self) { try f.store.selection() }
        #expect(try f.store.downloads() == [f.id])
    }

    @Test func switchesAndRestoresOriginal() async throws {
        let f = try AerialFixture()
        defer { f.cleanup() }
        let engine = f.engine
        let initial = try f.store.selection()
        let initialIndex = try Data(contentsOf: f.index)
        try await engine.install(prepared: f.prepared, approved: initial)
        #expect(try Files.digest(f.backup) == initial.sha256)
        #expect(try Files.digest(f.movie) == Files.digest(f.prepared))
        try Data("another".utf8).write(to: f.prepared)
        try await engine.install(prepared: f.prepared, approved: f.store.selection())
        #expect(try Files.digest(f.backup) == initial.sha256)
        try await f.engine.restore()
        try await f.engine.restore()
        #expect(try f.store.selection() == initial)
        #expect(try Data(contentsOf: f.index) == initialIndex)
        #expect(try await engine.record()?.phase == .restored)
    }

    @Test(arguments: [true, false])
    func interruptedInstall(afterSwap: Bool) async throws {
        let f = try AerialFixture()
        defer { f.cleanup() }
        let selection = try f.store.selection()
        try await f.engine.install(prepared: f.prepared, approved: selection)
        var entry = try #require(try await f.engine.record())
        entry.phase = .installing
        try JSONEncoder().encode(entry).write(to: f.journal)
        let tmp = f.store.videos.appending(path: ".luma-" + entry.stagingID.uuidString + ".tmp")
        try FileManager.default.copyItem(at: afterSwap ? f.backup : f.prepared, to: tmp)
        if !afterSwap { try Data("before".utf8).write(to: f.movie) }
        try await f.engine.restore()
        #expect(try f.store.selection() == selection)
        #expect(!FileManager.default.fileExists(atPath: tmp.path))
    }

    @Test(arguments: ["backup", "movie", "missing", "journal"])
    func refusesDamage(_ kind: String) async throws {
        let f = try AerialFixture()
        defer { f.cleanup() }
        try await f.engine.install(prepared: f.prepared, approved: f.store.selection())
        switch kind {
        case "missing": try FileManager.default.removeItem(at: f.movie)
        case "backup": try Data("damaged".utf8).write(to: f.backup)
        case "journal": try Data("invalid".utf8).write(to: f.journal)
        default: try Data("external".utf8).write(to: f.movie)
        }
        let current = try? Data(contentsOf: f.movie)
        await #expect(throws: (any Error).self) { try await f.engine.restore() }
        #expect((try? Data(contentsOf: f.movie)) == current)
    }

    @Test func rejectsAmbiguityAndStaleConsent() async throws {
        let f = try AerialFixture()
        defer { f.cleanup() }
        let approved = try f.store.selection()
        #expect(throws: (any Error).self) { try AerialStore(root: f.root, majorVersion: 28).selection() }
        try f.select(f.id, conflict: true)
        #expect(throws: (any Error).self) { try f.store.selection() }
        try f.select(UUID())
        #expect(throws: (any Error).self) { try f.store.selection() }
        try f.select(f.id)
        try Data("external".utf8).write(to: f.movie)
        await #expect(throws: (any Error).self) { try await f.engine.install(prepared: f.prepared, approved: approved) }
        #expect(!FileManager.default.fileExists(atPath: f.backup.path))
    }

    @Test func rejectsSymlinks() throws {
        let f = try AerialFixture()
        defer { f.cleanup() }
        try FileManager.default.removeItem(at: f.movie)
        try FileManager.default.createSymbolicLink(at: f.movie, withDestinationURL: f.prepared)
        #expect(throws: (any Error).self) { try f.store.selection() }
    }
}

import Foundation
import Testing
@testable import Luma

struct FirstRunTests {
    @MainActor @Test func firstLaunchGuidesBothWithoutWriting() async throws {
        let model = WallpaperCoordinator(testing: true)
        defer {
            model.shutdown()
            try? FileManager.default.removeItem(at: model.storage.support)
        }
        await model.start()
        #expect(model.loaded && model.onboarding)
        #expect(!model.preferences.experiment)
        #expect(model.preferences.lockMinimumDuration == 180)
        #expect(model.preferences.displays.isEmpty)
        #expect(model.recovery == nil)
        let sample = try #require(model.wallpapers.first { $0.sample == "Solstice" })
        model.welcome()
        model.detail = sample
        model.checkLock(sample, both: true)
        #expect(!model.onboarding && model.detail == nil)
        #expect(model.section == .settings && model.reviewLock)
        #expect(model.setupWallpaper?.id == sample.id && model.requestedBoth)
        #expect(model.pending == nil && model.errorMessage == nil)
        model.preferences.experiment = true
        model.checkLock(sample, both: true)
        #expect(model.pending == nil && model.errorMessage != nil)
        #expect(try await model.lock.record() == nil)
        model.endLockSetup()
        #expect(model.setupWallpaper == nil && !model.requestedBoth)
    }

    @Test func savedShortClipChoiceIsPreserved() throws {
        let name = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        var saved = try Preferences.load(defaults)
        #expect(saved.lockMinimumDuration == 180)
        saved.extendLock = false
        try saved.save(defaults)
        #expect(try Preferences.load(defaults).lockMinimumDuration == 0)
    }

    @Test func missingWallpaperStoreProvidesSetupWithoutGuessing() throws {
        let fixture = try AerialFixture()
        defer { fixture.cleanup() }
        try FileManager.default.removeItem(at: fixture.index)
        let report = try AerialStore(root: fixture.root, majorVersion: 27).inspect()
        #expect(report.selection == nil && !report.canWriteVideos)
        #expect(report.failure?.contains("Store/Index.plist") == true)
        #expect(try Data(contentsOf: fixture.movie) == Data("before".utf8))
        #expect(!FileManager.default.fileExists(atPath: fixture.journal.path))
    }

    @MainActor @Test func deniedRestorePreservesDesktopAndRotation() {
        let model = WallpaperCoordinator(testing: true)
        defer { model.shutdown() }
        model.preferences.displays["*"] = DisplayConfiguration(id: UUID(), scaling: .fill)
        model.preferences.rotation = UUID()
        let snapshot = model.preferences
        model.recovery = WallpaperBackup(id: UUID(), original: "A", previous: "A", replacement: "B",
                                         phase: .installed, stagingID: UUID())
        model.restoreOriginal()
        #expect(model.errorMessage != nil)
        #expect(model.preferences == snapshot)
        #expect(model.recovery?.phase == .installed)
        model.recovery = nil
        model.restoreOriginal()
        #expect(model.preferences.displays.isEmpty)
        #expect(model.preferences.rotation == nil)
    }

    @Test func missingOrWrongPlayerFailsVerification() {
        let host = Bundle.main.bundleURL
        let missing = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString + ".app")
        #expect(PlayerCompanion.signatureStatus(missing, host: host) != 0)
        #expect(PlayerCompanion.signatureStatus(host, host: host) != 0)
    }

    @Test func cleanInstallChecksDisplacedReaderThenRestoresOriginal() async throws {
        let fixture = try AerialFixture()
        defer { fixture.cleanup() }
        let store = AerialStore(root: fixture.root, majorVersion: 27)
        let engine = LockScreenEngine(store: store, support: fixture.support)
        try Data(contentsOf: LocalCatalog.url("Glacier")).write(to: fixture.movie)
        let original = try store.selection()
        let before = try MovieIdentity.read(fixture.movie)
        let output = fixture.root.appending(path: "new.mov")
        let video = try await VideoProcessingService.shared.prepare(LocalCatalog.url("Solstice"), to: output,
            lock: true, minimumDuration: Preferences().lockMinimumDuration)
        #expect(abs(video.duration - 180) < 0.05)
        #expect(try await TemporalLayers.read(output).hasHierarchy)
        #expect(try await engine.record() == nil)
        try await engine.install(prepared: output, approved: original)
        let audit = try RecoveryAudit.read(support: fixture.support)
        #expect(audit.digest == original.sha256)
        let request = try await engine.refreshRequest(for: audit.record)
        let selected = try store.selection()
        let reviewURL = try #require(request.reviewURL())
        let review = try #require(PlayerReview(reviewURL))
        var player = AerialPlayer(agents: [12], renderers: [34], readers: [
            .init(pid: 34, descriptor: 5, identity: before, links: 0,
                  filename: ".luma-\(audit.record.stagingID.uuidString).tmp")
        ])
        #expect(review.matches(selected, request.identity, player))
        #expect(player.refreshTargets(movie: fixture.movie, identity: request.identity) != nil)
        player.readers = [.init(pid: 34, descriptor: 6, identity: request.identity, links: 1,
                                filename: fixture.movie.lastPathComponent)]
        #expect(review.matches(selected, request.identity, player))
        #expect(player.refreshTargets(movie: fixture.movie, identity: request.identity) == nil)
        try await engine.restore(confirmedID: original.id)
        let restored = try RecoveryAudit.read(support: fixture.support)
        #expect(restored.record.phase == .restored)
        #expect(try store.selection() == original)
        #expect(try await engine.refreshRequest(for: restored.record).digest == original.sha256)
    }
}

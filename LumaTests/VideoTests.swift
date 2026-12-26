import AppKit
import Testing
import Foundation
import AVFoundation
@testable import Luma

struct VideoTests {
    let service = VideoProcessingService()

    @Test func installAndRecoverPreparedMovie() async throws {
        let fixture = try AerialFixture()
        defer { fixture.cleanup() }
        let original = try LocalCatalog.url("Violet Tide")
        try Data(contentsOf: original).write(to: fixture.movie, options: .atomic)
        let originalHash = try Files.digest(original)
        let approved = try fixture.store.selection()
        let movie = fixture.root.appending(path: "silent.mov")
        _ = try await service.prepare(LocalCatalog.url("Solstice"), to: movie, lock: true, trim: 0..<1)
        try await fixture.engine.install(prepared: movie, approved: approved)
        let installed = try await service.inspect(fixture.movie)
        #expect(installed.codec == "HEVC")
        #expect(try await TemporalLayers.read(fixture.movie).hasHierarchy)
        #expect(try Files.digest(fixture.backup) == originalHash)
        try await fixture.engine.restore(confirmedID: approved.id)
        #expect(try Files.digest(fixture.movie) == originalHash)
    }

    @Test func scaleAndFrameRateRules() {
        let video = VideoMetadata(width: 3840, height: 2160, fps: 60, duration: 10, codec: "HEVC",
                                  bytes: 1024, hdr: false, rotated: false)
        #expect(PerformanceMode.eco.scale(video) == 0.5)
        #expect(PerformanceMode.balanced.maxFPS == 30)
        #expect(PerformanceMode.balanced.needsConversion(video))
        #expect(!PerformanceMode.quality.needsConversion(video))
    }

    @Test func desktopPresetsConvertSixtyFPSAndReuseCache() async throws {
        let f = try AerialFixture()
        defer { f.cleanup() }
        let input = AVURLAsset(url: try LocalCatalog.url("Solstice"))
        let tracks = try await input.loadTracks(withMediaType: .video)
        let source = try #require(tracks.first)
        let timeline = AVMutableComposition()
        let track = try #require(timeline.addMutableTrack(withMediaType: .video,
                                                         preferredTrackID: kCMPersistentTrackID_Invalid))
        let range = CMTimeRange(start: .zero, duration: CMTime(value: 5, timescale: 1))
        try track.insertTimeRange(range, of: source, at: .zero)
        track.scaleTimeRange(range, toDuration: CMTime(value: 2, timescale: 1))
        let fast = f.root.appending(path: "fast.mp4")
        let session = try #require(AVAssetExportSession(asset: timeline, presetName: AVAssetExportPresetPassthrough))
        try await session.export(to: fast, as: .mp4)
        let metadata = try await service.inspect(fast)
        try #require(abs(metadata.fps - 60) < 0.05)
        let library = LibraryService(storage: Storage(support: f.support, cache: f.root.appending(path: "cache")))
        let quality = try await library.optimized(fast, id: f.id, metadata: metadata, mode: .quality, progress: { _ in })
        #expect(quality == fast)
        let eco = try await library.optimized(fast, id: f.id, metadata: metadata, mode: .eco, progress: { _ in })
        let ecoInfo = try await service.inspect(eco)
        #expect(abs(ecoInfo.fps - 24) < 0.05)
        #expect(abs(ecoInfo.duration - 2) < 0.05)
        let output = try await library.optimized(fast, id: f.id, metadata: metadata, mode: .balanced, progress: { _ in })
        let info = try await service.inspect(output)
        #expect(abs(info.fps - 30) < 0.05)
        #expect(abs(info.duration - 2) < 0.05)
        let original = try MovieIdentity.read(output)
        let cached = try await library.optimized(fast, id: f.id, metadata: metadata, mode: .balanced, progress: { _ in })
        #expect(try MovieIdentity.read(cached) == original)
    }

    @Test func cancellationAndPassthrough() async throws {
        let url = try LocalCatalog.url("Violet Tide")
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let output = root.appending(path: "copy.mov")
        let job = Task { try await service.prepare(url, to: output, minimumDuration: 120) }
        job.cancel()
        await #expect(throws: (any Error).self) { try await job.value }
        #expect(!FileManager.default.fileExists(atPath: output.path))
        let video = try await service.prepare(url, to: output)
        #expect(video.codec == "H.264")
        #expect(try FileManager.default.contentsOfDirectory(atPath: root.path).count == 1)
    }

    @Test func validatesMetadataAndThumbnail() async throws {
        let url = try #require(Bundle.main.url(forResource: "Solstice", withExtension: "mov"))
        let info = try await service.inspect(url)
        #expect(info.width == 1920 && info.height == 1080)
        #expect(info.codec == "H.264")
        #expect(abs(info.fps - 24) < 0.01)
        #expect(abs(info.duration - 10) < 0.1)
        #expect(try await service.thumbnail(url).count > 1000)
    }

    @Test func exportAndExtend() async throws {
        let url = try #require(Bundle.main.url(forResource: "Glacier", withExtension: "mov"))
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let output = root.appending(path: "extended.mov")
        let info = try await service.prepare(url, to: output, lock: true, minimumDuration: 3, trim: 1..<2)
        #expect(info.duration >= 2.99)
        #expect(info.codec == "HEVC")
        let timing = try await MovieTiming.read(output)
        #expect(timing.samples == 72)
        let layers = try await TemporalLayers.read(output)
        #expect(layers.samples == timing.samples)
        #expect(layers.hasHierarchy)
        #expect(layers.missing == 0)
        #expect(timing.syncSamples >= 3)
        #expect(timing.invalidDecodeSteps == 0)
        #expect(timing.displayGaps == 0)
        let audio = try await AVURLAsset(url: output).loadTracks(withMediaType: .audio)
        #expect(audio.isEmpty)
        #expect(try FileManager.default.contentsOfDirectory(atPath: root.path).count == 1)
    }

    @Test func plainHEVCMustBeReencodedForLockAndLayeredVideoCanBeReused() async throws {
        let f = try AerialFixture()
        defer { f.cleanup() }
        let source = try LocalCatalog.url("Solstice")
        let plain = f.root.appending(path: "ordinary.mov")
        let layered = f.root.appending(path: "layered.mov")
        let repeated = f.root.appending(path: "remux.mov")

        // Reproduce the previous lock encoder with the ordinary HEVC preset.
        let legacy = try await service.prepare(source, to: plain, trim: 0..<1)
        #expect(legacy.codec == "HEVC")
        let before = try await TemporalLayers.read(plain)
        #expect(!before.hasHierarchy)
        #expect(before.missing == before.samples)
        let checksum = try Files.digest(plain)
        _ = try await service.prepare(plain, to: layered, lock: true)
        let after = try await TemporalLayers.read(layered)
        #expect(after.hasHierarchy)
        #expect(after.samples == before.samples)
        #expect(after.accessPoints > 0)
        #expect(try Files.digest(plain) == checksum)

        _ = try await service.prepare(layered, to: repeated, lock: true, minimumDuration: 3)
        let loop = try await TemporalLayers.read(repeated)
        #expect(loop.samples == after.samples * 3)
        #expect(loop.levels == after.levels.mapValues { $0 * 3 })
        #expect(loop.accessPoints == after.accessPoints * 3)
        #expect(loop.missing == 0)
    }

    @Test func repeatedSolsticeSurvivesVerifiedUpgradeAndRestore() async throws {
        let f = try AerialFixture()
        defer { f.cleanup() }
        let source = try LocalCatalog.url("Solstice")
        let original = try f.store.selection()
        let engine = f.engine
        let legacy = f.root.appending(path: "old.mov")
        _ = try await service.prepare(source, to: legacy, trim: 0..<1)
        try await engine.install(prepared: legacy, approved: original)
        let prior = try f.store.selection()
        let corrected = f.root.appending(path: "new.mov")
        let video = try await service.prepare(source, to: corrected, lock: true, minimumDuration: 180)
        #expect(video.codec == "HEVC")
        #expect(abs(video.duration - 180) < 0.05)
        try await engine.install(prepared: corrected, approved: prior)
        let audit = try RecoveryAudit.read(support: f.support)
        #expect(audit.record.previous == prior.sha256)
        #expect(audit.digest == original.sha256)
        let metadata = try await TemporalLayers.read(f.movie)
        #expect(metadata.hasHierarchy)
        #expect(metadata.samples == 4320)
        #expect(metadata.missing == 0)
        #expect(try await AVURLAsset(url: f.movie).loadTracks(withMediaType: .audio).isEmpty)
        try await engine.restore(confirmedID: original.id)
        #expect(try Files.digest(f.movie) == original.sha256)
    }

    @Test func cancellingTemporalEncodeLeavesNoPartialMovie() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let source = try LocalCatalog.url("Solstice")
        let output = root.appending(path: "cancelled.mov")
        let job = Task {
            try await service.prepare(source, to: output, lock: true) { fraction in
                if fraction > 0.05 { withUnsafeCurrentTask { $0?.cancel() } }
            }
        }
        await #expect(throws: CancellationError.self) { try await job.value }
        #expect(try FileManager.default.contentsOfDirectory(atPath: root.path).isEmpty)
    }

    @Test func rejectsBadSources() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try Files.directory(root)
        defer { try? FileManager.default.removeItem(at: root) }
        for name in ["missing.mp4", "bogus.mov", "wrong.avi"] {
            let url = root.appending(path: name)
            if name != "missing.mp4" { try Data("broken".utf8).write(to: url) }
            await #expect(throws: (any Error).self) { try await service.inspect(url) }
        }
    }

    @Test func desktopRecoveryDistinguishesLoopBoundariesAndLimitsRebuilds() {
        var health = DesktopPlaybackHealth()
        #expect(health.observe(loop: 0, seconds: 2, failed: false, paused: false) == nil)
        #expect(health.observe(loop: 1, seconds: 2, failed: false, paused: false) == nil)
        #expect(health.observe(loop: 1, seconds: 2, failed: false, paused: false) == .resume)
        #expect(health.observe(loop: 1, seconds: 5, failed: false, paused: false) == nil)
        #expect(health.observe(loop: 1, seconds: 5, failed: false, paused: true) == .resume)
        #expect(health.observe(loop: 1, seconds: 5, failed: false, paused: true) == .rebuild)
        health.replacedQueue()
        #expect(health.observe(loop: 0, seconds: .nan, failed: true, paused: true) == .rebuild)
        health.replacedQueue()
        #expect(health.observe(loop: 0, seconds: .nan, failed: true, paused: true) == .exhausted)
        #expect(health.observe(loop: 0, seconds: .nan, failed: true, paused: true) == nil)
        #expect(health.observe(loop: 0, seconds: 1, failed: false, paused: false) == nil)
        #expect(health.observe(loop: 0, seconds: 2, failed: true, paused: true) == .rebuild)
    }

    @MainActor @Test func reapplyingRecreatesOnlyTheRequestedPlayerAndRespectsPause() async throws {
        let engine = DesktopWallpaperEngine { _ in }
        defer { engine.stop() }
        let screen = try #require(NSScreen.screens.first)
        let url = try LocalCatalog.url("Solstice")
        let metadata = try await service.inspect(url)
        let config = DisplayConfiguration(id: UUID(), scaling: .fill)
        func show(reload: Bool) {
            engine.show(url, metadata: metadata, thumbnail: nil, on: screen,
                        configuration: config, fade: false, reload: reload)
        }
        show(reload: false)
        let view = try #require(engine.surfaces[screen.displayKey]?.view)
        let original = try #require(view.player)
        show(reload: false)
        #expect(view.player === original)
        original.pause()
        #expect(view.checkPlayback() == .resume)
        engine.suspended = true
        #expect(view.checkPlayback() == nil)
        show(reload: true)
        let replacement = try #require(view.player)
        #expect(replacement !== original)
        #expect(original.items().isEmpty)
        #expect(replacement.rate == 0 && !view.playing)
        #expect(view.checkPlayback() == nil)
        engine.suspended = false
        #expect(view.playing && replacement.isMuted)
        engine.stop()
        #expect(view.player == nil && view.checkPlayback() == nil)
    }

    @MainActor @Test func stalledDesktopResumesWithoutUserIntervention() async throws {
        let engine = DesktopWallpaperEngine { _ in }
        defer { engine.stop() }
        let screen = try #require(NSScreen.screens.first)
        let url = try LocalCatalog.url("Solstice")
        let metadata = try await service.inspect(url)
        engine.show(url, metadata: metadata, thumbnail: nil, on: screen,
                    configuration: DisplayConfiguration(id: UUID(), scaling: .fill), fade: false)
        let view = try #require(engine.surfaces[screen.displayKey]?.view)
        let player = try #require(view.player)
        let clock = ContinuousClock()
        let ready = clock.now + .seconds(5)
        while !(player.currentTime().seconds > 0.1), clock.now < ready {
            try await Task.sleep(for: .milliseconds(50))
        }
        try #require(player.currentTime().seconds > 0)
        player.pause()
        let stopped = player.currentTime().seconds
        let deadline = clock.now + .seconds(9)
        while !(player.currentTime().seconds > stopped + 0.1), clock.now < deadline {
            try await Task.sleep(for: .milliseconds(100))
        }
        #expect(player.currentTime().seconds > stopped + 0.1)
        #expect(view.player === player)
    }

    @MainActor @Test func playerCleanupAndGeometry() async throws {
        let view = LoopView(frame: CGRect(x: 0, y: 0, width: 400, height: 300))
        let window = WallpaperWindow(frame: view.frame)
        #expect(!window.canBecomeKey && !window.canBecomeMain && window.ignoresMouseEvents)
        #expect(window.level.rawValue < Int(CGWindowLevelForKey(.desktopIconWindow)))
        #expect(window.collectionBehavior.contains(.canJoinAllSpaces))
        let url = try #require(Bundle.main.url(forResource: "Solstice", withExtension: "mov"))
        let metadata = try await service.inspect(url)
        for _ in 0..<5 {
            view.load(url, metadata: metadata, thumbnail: nil)
            #expect(view.player?.isMuted == true)
            view.playing = false
            #expect(view.player?.rate == 0)
            view.stop()
            #expect(view.player == nil && view.source == nil)
        }
        window.close()
        let screen = try #require(NSScreen.screens.first)
        let engine = DesktopWallpaperEngine { window in
            #expect(!window.isVisible)
        }
        let config = DisplayConfiguration(id: UUID(), scaling: .fill)
        engine.show(url, metadata: metadata, thumbnail: nil, on: screen, configuration: config, fade: false)
        let surface = try #require(engine.surfaces[screen.displayKey])
        engine.suspended = true
        #expect(surface.view.player?.rate == 0)
        engine.show(try LocalCatalog.url("Glacier"), metadata: metadata, thumbnail: nil,
                    on: screen, configuration: config, fade: false)
        #expect(engine.surfaces.count == 1)
        #expect(surface.view.source?.lastPathComponent == "Glacier.mov")
        engine.retainDisplays([])
        #expect(surface.view.player == nil && engine.surfaces.isEmpty)
    }
}

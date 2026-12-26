import Foundation
import Synchronization
import Testing
@testable import Luma

struct NativePlaybackTests {
    @Test func sameInputReviewsInstalledMovieWithoutExchangingIt() async throws {
        let f = try AerialFixture()
        defer { f.cleanup() }
        let engine = f.engine
        let source = try await engine.sourceIdentity(f.prepared, minimumDuration: 180)
        try await engine.install(prepared: f.prepared, approved: f.store.selection(), source: source)
        let installed = try f.store.selection()
        let identity = try MovieIdentity.read(f.movie)
        let journal = try Data(contentsOf: f.journal)
        let reopened = f.engine
        let existing = try #require(try await reopened.installedMovie(for: source, selected: installed))
        let request = try await reopened.refreshRequest(for: existing)
        #expect(request.identity == identity)
        #expect(try Data(contentsOf: f.journal) == journal)
        #expect(try MovieIdentity.read(f.movie) == identity)
        let differentPolicy = LockMovieSource(digest: source.digest, minimumDuration: 0)
        #expect(try await reopened.installedMovie(for: differentPolicy, selected: installed) == nil)
        try Data("changed input".utf8).write(to: f.prepared)
        let changed = try await reopened.sourceIdentity(f.prepared, minimumDuration: 180)
        #expect(try await reopened.installedMovie(for: changed, selected: installed) == nil)
        try await reopened.restore(confirmedID: f.id)
        #expect(try await reopened.installedMovie(for: source, selected: f.store.selection()) == nil)
    }

    @Test func legacyInstallationNeverGuessesInputOrSkipsConflicts() async throws {
        let f = try AerialFixture()
        defer { f.cleanup() }
        let engine = f.engine
        let source = try await engine.sourceIdentity(f.prepared, minimumDuration: 180)
        try await engine.install(prepared: f.prepared, approved: f.store.selection())
        #expect(try await engine.installedMovie(for: source, selected: f.store.selection()) == nil)
        try await engine.restore()
        try await engine.install(prepared: f.prepared, approved: f.store.selection(), source: source)
        try Data("external change".utf8).write(to: f.movie)
        let foreign = try f.store.selection()
        await #expect(throws: LumaError.self) { try await engine.installedMovie(for: source, selected: foreign) }
        #expect(try Data(contentsOf: f.movie) == Data("external change".utf8))
    }

    @Test func openHandleKeepsDisplacedBytesAcrossInstallAndRestore() async throws {
        let f = try AerialFixture()
        defer { f.cleanup() }
        let engine = f.engine
        let original = try f.store.selection()
        let before = try MovieIdentity.read(f.movie)
        let originalHandle = try FileHandle(forReadingFrom: f.movie)
        defer { try? originalHandle.close() }
        let steps = Mutex<[LockStage]>([])
        try await engine.install(prepared: f.prepared, approved: original) { event in
            steps.withLock { $0.append(event) }
        }
        let installed = try MovieIdentity.read(f.movie)
        #expect(before.inode != installed.inode)
        #expect(try originalHandle.readToEnd() == Data("before".utf8))
        #expect(try Data(contentsOf: f.movie) == Data("after".utf8))
        let events = steps.withLock { $0 }
        #expect(events == [.backupVerified, .installed, .assetVerified, .refreshPending])

        let installedHandle = try FileHandle(forReadingFrom: f.movie)
        defer { try? installedHandle.close() }
        steps.withLock { $0.removeAll() }
        try await engine.restore(confirmedID: f.id) { event in steps.withLock { $0.append(event) } }
        #expect(try installedHandle.readToEnd() == Data("after".utf8))
        #expect(try Files.digest(f.movie) == original.sha256)
        let result = steps.withLock { $0 }
        #expect(result == [.backupVerified, .restored, .assetVerified, .refreshPending])
    }

    @Test func refreshDoesNotReinstallOrAlterJournal() async throws {
        let f = try AerialFixture()
        defer { f.cleanup() }
        let engine = f.engine
        try await engine.install(prepared: f.prepared, approved: f.store.selection())
        try FileManager.default.removeItem(at: f.prepared)
        let audit = try RecoveryAudit.read(support: f.support)
        let initial = try MovieIdentity.read(f.movie)
        let retry = try await engine.refreshRequest(for: audit.record)
        let next = try await engine.refreshRequest(for: audit.record)
        #expect(retry.asset == f.id)
        #expect(retry.digest == audit.record.replacement)
        #expect(next.challenge != retry.challenge)
        #expect(try MovieIdentity.read(f.movie) == initial)
        #expect(try Files.digest(f.journal) == audit.journalDigest)
        #expect(try Files.digest(f.backup) == audit.digest)
        try await engine.restore(confirmedID: f.id)
        let restored = try RecoveryAudit.read(support: f.support)
        let restoredRequest = try await engine.refreshRequest(for: restored.record)
        #expect(restoredRequest.digest == audit.digest)
        await #expect(throws: LumaError.self) { try await engine.refreshRequest(for: audit.record) }
    }

    @Test(arguments: ["movie", "backup", "conflict", "interrupted"])
    func refusesUnverifiedRefresh(_ cause: String) async throws {
        let f = try AerialFixture()
        defer { f.cleanup() }
        let engine = f.engine
        try await engine.install(prepared: f.prepared, approved: f.store.selection())
        var entry = try #require(try await engine.record())
        switch cause {
        case "movie": try Data("externally changed".utf8).write(to: f.movie)
        case "backup": try Data("foreign original".utf8).write(to: f.backup)
        case "conflict": try f.select(f.id, conflict: true)
        default:
            entry.phase = .restoring
            try JSONEncoder().encode(entry).write(to: f.journal)
        }
        let current = try Files.digest(f.movie)
        let journal = try Files.digest(f.journal)
        await #expect(throws: LumaError.self) { try await engine.refreshRequest(for: entry) }
        #expect(try Files.digest(f.movie) == current)
        #expect(try Files.digest(f.journal) == journal)
    }

    @Test func reportsRefreshAndConfirmationSeparately() throws {
        let identity = MovieIdentity(device: 1, inode: 20, bytes: 42)
        let request = RefreshRequest(asset: UUID(), digest: "example", identity: identity)
        var progress = LockProgress()
        progress.beginRefresh(request)
        progress.observedOpen(UUID())
        #expect(progress.stage == .refreshPending)
        progress.observedOpen(request.challenge)
        #expect(progress.history.suffix(2) == [.refreshCompleted, .awaitingPlayback])
        #expect(!progress.history.contains(.confirmed))
        progress.recordObservation(played: false)
        #expect(progress.stage == .refreshPending)
        progress.observedOpen(request.challenge)
        #expect(progress.stage == .refreshPending)
        progress.recordObservation(played: true)
        #expect(progress.stage == .confirmed)
        progress.advance(.recoveryRequired)
        progress.recordObservation(played: true)
        #expect(progress.stage == .recoveryRequired)
    }

    @Test func unlockFailurePreservesSuccessfulNativePlayback() {
        let entry = WallpaperBackup(id: UUID(), original: "old", previous: "old", replacement: "new",
                                    phase: .installed, stagingID: UUID())
        var status = LockProgress()
        status.load(entry)
        status.recordObservation(played: true, blackAfterUnlock: true)
        #expect(status.stage == .confirmed)
        #expect(status.blackAfterUnlock)
        status.load(entry, confirmed: true, blackAfterUnlock: true)
        #expect(status.stage == .confirmed)
        #expect(status.blackAfterUnlock)
        status.recordObservation(played: true)
        #expect(status.stage == .confirmed)
        #expect(!status.blackAfterUnlock)
        status.recordObservation(played: false, blackAfterUnlock: true)
        #expect(status.stage == .refreshPending)
        #expect(!status.blackAfterUnlock)
        status.load(nil, confirmed: true, blackAfterUnlock: true)
        #expect(status.stage == nil)
        #expect(!status.blackAfterUnlock)
    }

    @Test func blackWhileLockedIsIndependentOfDesktopAndEarlierPlayback() {
        var record = WallpaperBackup(id: UUID(), original: "old", previous: "old", replacement: "new",
                                     phase: .installed, stagingID: UUID())
        var status = LockProgress()
        status.load(record, blackOnLock: true)
        #expect(status.stage == .blackOnLock)
        #expect(!status.previouslyPlayed && !status.blackAfterUnlock)
        status.recordObservation(played: true, blackAfterUnlock: true)
        status.recordBlackLock()
        #expect(status.stage == .blackOnLock)
        #expect(status.previouslyPlayed && !status.blackAfterUnlock)
        status.load(record, confirmed: true, blackOnLock: true)
        #expect(status.stage == .blackOnLock)
        #expect(status.previouslyPlayed)
        status.recordObservation(played: true)
        #expect(status.stage == .confirmed)
        record.phase = .restoring
        status.load(record, confirmed: true, blackOnLock: true)
        status.recordBlackLock()
        #expect(status.stage == .recoveryRequired)
        #expect(!status.previouslyPlayed)
    }

    @Test func playerReviewChecksTheExactTransactionAndFile() async throws {
        let f = try AerialFixture()
        defer { f.cleanup() }
        let engine = f.engine
        let old = try MovieIdentity.read(f.movie)
        try await engine.install(prepared: f.prepared, approved: f.store.selection())
        let record = try #require(try await engine.record())
        let request = try await engine.refreshRequest(for: record)
        let selected = try f.store.selection()
        let live = try MovieIdentity.read(f.movie)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let url = try #require(request.reviewURL(now: now))
        let review = try #require(PlayerReview(url, now: now))
        #expect(!url.absoluteString.contains(selected.sha256))
        #expect(!url.absoluteString.contains(f.movie.path))
        #expect(review.challenge == request.challenge)
        #expect(review.stagingID == record.stagingID)
        #expect(PlayerReview(url, now: now.addingTimeInterval(121)) == nil)
        #expect(PlayerReview(url, now: now.addingTimeInterval(-1)) == nil)
        for invalid in [url.absoluteString + "?restart=true", url.absoluteString + "#extra",
                        url.absoluteString.replacingOccurrences(of: "inspect", with: "restart"),
                        url.absoluteString.replacingOccurrences(of: "luma-player", with: "https")] {
            #expect(PlayerReview(try #require(URL(string: invalid)), now: now) == nil)
        }
        func player(stagingID: UUID) -> AerialPlayer {
            AerialPlayer(agents: [50], renderers: [100], readers: [
                .init(pid: 100, descriptor: 5, identity: old, links: 0, filename: ".luma-\(stagingID.uuidString).tmp")
            ])
        }
        let stale = player(stagingID: record.stagingID)
        let inspection = PlayerInspection(request: review, selected: selected, identity: live, player: stale)
        let retry = try await engine.refreshRequest(for: record)
        let later = now.addingTimeInterval(60)
        let retryURL = try #require(retry.reviewURL(now: later))
        let next = try #require(PlayerReview(retryURL, now: later))
        #expect(inspection.allowsRetry(next, now: later))
        #expect(!review.isFresh(at: review.expiration))
        #expect(!inspection.allowsRetry(review, now: review.expiration))
        #expect(inspection.allowsRetry(next, now: review.expiration))
        var unrelated = retry
        unrelated.stagingID = UUID()
        let otherURL = try #require(unrelated.reviewURL(now: later))
        let otherRequest = try #require(PlayerReview(otherURL, now: later))
        #expect(!inspection.allowsRetry(otherRequest, now: later))
        #expect(inspection.allowsRetry(otherRequest, now: review.expiration))
        #expect(review.matches(selected, live, stale, now: now))
        #expect(!review.matches(selected, live, player(stagingID: UUID()), now: now))
        #expect(!review.matches(selected, live, stale, now: now.addingTimeInterval(121)))
        #expect(!review.matches(selected, live, AerialPlayer(), now: now))
        let changed = MovieIdentity(device: live.device, inode: live.inode + 1, bytes: live.bytes)
        #expect(!review.matches(selected, changed, stale, now: now))
        let other = AerialSelection(id: f.id, movie: f.movie, sha256: record.original, downloads: 1)
        #expect(!review.matches(other, live, stale, now: now))
        let current = AerialPlayer(agents: [50], renderers: [100], readers: [
            .init(pid: 100, descriptor: 7, identity: live, links: 1, filename: f.movie.lastPathComponent)
        ])
        #expect(review.matches(selected, live, current, now: now))
        #expect(current.refreshTargets(movie: f.movie, identity: live) == nil)
        try await engine.restore(confirmedID: f.id)
        let restored = try #require(try await engine.record())
        let restoreRequest = try await engine.refreshRequest(for: restored)
        let restoreURL = try #require(restoreRequest.reviewURL(now: now))
        let restoreReview = try #require(PlayerReview(restoreURL, now: now))
        #expect(restoreReview.stagingID != record.stagingID)
        let replacement = AerialPlayer(agents: [50], renderers: [100], readers: [
            .init(pid: 100, descriptor: 7, identity: live, links: 0,
                  filename: ".luma-\(restored.stagingID.uuidString).tmp")
        ])
        let restoredMovie = try f.store.selection()
        let restoredID = try MovieIdentity.read(f.movie)
        #expect(restoreReview.matches(restoredMovie, restoredID, replacement, now: now))
        #expect(!review.matches(restoredMovie, restoredID, replacement, now: now))
    }

    @Test func rendererRetainsFirstCustomMovieAcrossTwoChangesAndRestore() async throws {
        let f = try AerialFixture()
        defer { f.cleanup() }
        let engine = f.engine
        let original = try f.store.selection()
        try await engine.install(prepared: f.prepared, approved: original)
        let solstice = try MovieIdentity.read(f.movie)
        let handle = try FileHandle(forReadingFrom: f.movie)
        defer { try? handle.close() }
        try Data("second movie".utf8).write(to: f.prepared)
        try await engine.install(prepared: f.prepared, approved: f.store.selection())
        let firstSwap = try #require(try await engine.record())
        try Data("third movie".utf8).write(to: f.prepared)
        try await engine.install(prepared: f.prepared, approved: f.store.selection())
        let latest = try #require(try await f.engine.record())
        #expect(latest.stagingID != firstSwap.stagingID)
        #expect(try handle.readToEnd() == Data("after".utf8))
        let before = try Files.digest(f.journal)
        let request = try await f.engine.refreshRequest(for: latest)
        let url = try #require(request.reviewURL())
        let review = try #require(PlayerReview(url))
        #expect(!url.absoluteString.contains(firstSwap.stagingID.uuidString))
        #expect(try Files.digest(f.journal) == before)
        let live = try f.store.selection()
        func reader(_ id: UUID, _ identity: MovieIdentity) -> AerialPlayer.Reader {
            .init(pid: 101, descriptor: 6, identity: identity, links: 0, filename: ".luma-\(id.uuidString).tmp")
        }
        var player = AerialPlayer(agents: [100], renderers: [101],
            readers: [reader(firstSwap.stagingID, solstice)])
        #expect(review.matches(live, request.identity, player))
        let otherInode = MovieIdentity(device: solstice.device, inode: solstice.inode + 999, bytes: solstice.bytes)
        var wrong = player
        wrong.readers = [reader(firstSwap.stagingID, otherInode)]
        #expect(review.mismatch(live, request.identity, wrong) == .unknownExchange)
        wrong.readers = [reader(UUID(), solstice)]
        #expect(review.mismatch(live, request.identity, wrong) == .unknownExchange)
        let second = try #require(latest.displaced?.last)
        wrong.readers = player.readers + [reader(second.stagingID, second.identity)]
        #expect(review.mismatch(live, request.identity, wrong) == .ambiguous)
        #expect(wrong.refreshTargets(movie: f.movie, identity: request.identity) == nil)
        #expect(review.mismatch(live, request.identity, AerialPlayer()) == .unavailable)

        let shortened = try #require(URL(string: url.absoluteString.split(separator: ".").dropLast().joined(separator: ".")))
        let altered = try #require(PlayerReview(shortened))
        #expect(altered.mismatch(live, request.identity, player) == .selectionChanged)
        try await engine.restore(confirmedID: f.id)
        let restored = try #require(try await f.engine.record())
        let retry = try await f.engine.refreshRequest(for: restored)
        let restoreURL = try #require(retry.reviewURL())
        let restoreCheck = try #require(PlayerReview(restoreURL))
        #expect(restoreCheck.matches(original, retry.identity, player))
        #expect(!review.matches(original, retry.identity, player))
        #expect(try Files.digest(f.backup) == original.sha256)
        player.readers = [reader(restored.stagingID, request.identity)]
        #expect(restoreCheck.matches(original, retry.identity, player))
    }

    @Test func originalJournalDoesNotAssumeAnUnknownReaderIsSafe() async throws {
        let f = try AerialFixture()
        defer { f.cleanup() }
        let engine = f.engine
        let before = try MovieIdentity.read(f.movie)
        try await engine.install(prepared: f.prepared, approved: f.store.selection())
        var record = try #require(try await engine.record())
        record.displaced = nil
        try JSONEncoder().encode(record).write(to: f.journal, options: .atomic)
        let saved = try #require(try await engine.record())
        let request = try await engine.refreshRequest(for: saved)
        let url = try #require(request.reviewURL())
        let review = try #require(PlayerReview(url))
        let current = try f.store.selection()
        func observed(_ staging: UUID) -> AerialPlayer {
            AerialPlayer(agents: [12], renderers: [34], readers: [
                .init(pid: 34, descriptor: 7, identity: before, links: 0, filename: ".luma-\(staging.uuidString).tmp")
            ])
        }
        #expect(review.matches(current, request.identity, observed(saved.stagingID)))
        #expect(review.mismatch(current, request.identity, observed(UUID())) == .unknownExchange)
        try await engine.restore(confirmedID: f.id)
        #expect(try Files.digest(f.movie) == saved.original)
    }

    @Test func historyIsBoundedAndDoesNotCrossAerials() async throws {
        let f = try AerialFixture()
        defer { f.cleanup() }
        let engine = f.engine
        for value in 0...DisplacedMovie.limit {
            try Data("version \(value)".utf8).write(to: f.prepared)
            try await engine.install(prepared: f.prepared, approved: f.store.selection())
        }
        let entry = try #require(try await engine.record())
        #expect(entry.displaced?.count == DisplacedMovie.limit)
        let request = try await engine.refreshRequest(for: entry)
        let url = try #require(request.reviewURL())
        #expect(PlayerReview(url) != nil)
        let long = try #require(URL(string: url.absoluteString + "." + String(repeating: "0", count: 64)))
        #expect(PlayerReview(long) == nil)
        try await engine.restore(confirmedID: f.id)
        let otherID = UUID()
        try f.select(otherID)
        try Data("another aerial".utf8).write(to: f.store.movie(otherID))
        try JSONSerialization.data(withJSONObject: ["assets": [["id": otherID.uuidString]]])
            .write(to: f.root.appending(path: "aerials/manifest/entries.json"))
        try await engine.install(prepared: f.prepared, approved: f.store.selection())
        let other = try #require(try await engine.record())
        #expect(other.id == otherID)
        #expect(other.displaced?.count == 1)
        #expect(other.displaced?.first?.stagingID == other.stagingID)
    }

    @Test func oldExportCannotOfferRefreshOrConsumeOldReceipt() {
        let request = RefreshRequest(asset: UUID(), digest: "example",
                                     identity: MovieIdentity(device: 1, inode: 30, bytes: 18))
        var progress = LockProgress()
        progress.beginRefresh(request)
        progress.recordObservation(played: true)
        progress.recordBlackLock()
        progress.beginRefresh(request, needsPreparation: true)
        #expect(progress.stage == .needsPreparation)
        #expect(progress.previouslyPlayed)
        #expect(progress.request == nil)
        #expect(!progress.canReport)
        progress.observedOpen(request.challenge)
        #expect(progress.stage == .needsPreparation)
        #expect(!progress.history.contains(.recoveryRequired))
    }

    @Test func existingReaderDoesNotClaimARestartOrPlayback() {
        let request = RefreshRequest(asset: UUID(), digest: "example",
                                     identity: MovieIdentity(device: 1, inode: 30, bytes: 18))
        var progress = LockProgress()
        progress.beginRefresh(request)
        progress.observedOpen(request.challenge, restarted: false)
        #expect(progress.history.suffix(2) == [.alreadyOpen, .awaitingPlayback])
        #expect(!progress.history.contains(.refreshCompleted))
        #expect(!progress.previouslyPlayed)
        progress.recordBlackLock()
        progress.observedOpen(request.challenge)
        #expect(progress.stage == .blackOnLock)
        #expect(!progress.history.contains(.refreshCompleted))
    }

    @Test func interruptedJournalCannotReportPlayback() {
        let entry = WallpaperBackup(id: UUID(), original: "old", previous: "old", replacement: "new",
                                    phase: .installing, stagingID: UUID())
        var progress = LockProgress()
        progress.load(entry, confirmed: true)
        #expect(progress.stage == .recoveryRequired)
        #expect(progress.request == nil)
    }

    @Test func classifiesOpenFileIdentityAndRejectsAmbiguousProcesses() throws {
        let f = try AerialFixture()
        defer { f.cleanup() }
        let live = MovieIdentity(device: 18, inode: 20, bytes: 42)
        let directory = f.store.videos.path
        let prefix = """
        p100
        cWallpaperAgent
        ftxt
        n\(AerialPlayer.agentPath)
        p200
        cWallpaperAerialsExtension
        ftxt
        n\(AerialPlayer.extensionPath)
        """
        let old = "\nf6\nD0x12\ns999\ni10\nk0\nn\(directory)/.luma-\(UUID().uuidString).tmp"
        let current = "\nf7\nD0x12\ns42\ni20\nk1\nn\(directory)/\(f.movie.lastPathComponent)"
        func parse(_ value: String) -> AerialPlayer { AerialPlayer.parse(value, videos: f.store.videos) }
        let stale = parse(prefix + old)
        #expect(stale.state(movie: f.movie, identity: live) == .displaced)
        let pair = try #require(stale.refreshTargets(movie: f.movie, identity: live))
        #expect(pair.agent == 100 && pair.renderer == 200)
        let open = parse(prefix + current)
        #expect(open.state(movie: f.movie, identity: live) == .current)
        #expect(open.refreshTargets(movie: f.movie, identity: live) == nil)
        for unsafe in [
            "", prefix, prefix + old + current, prefix + old + "\np300\ncWallpaperAgent\nftxt\nn\(AerialPlayer.agentPath)",
            (prefix + old).replacingOccurrences(of: AerialPlayer.extensionPath, with: "/tmp/WallpaperAerialsExtension"),
            (prefix + old).replacingOccurrences(of: directory, with: "/unrelated"),
            (prefix + old).replacingOccurrences(of: "k0", with: "k1"),
            (prefix + old).replacingOccurrences(of: "D0x12", with: "D0x23")
        ] {
            #expect(parse(unsafe).refreshTargets(movie: f.movie, identity: live) == nil)
        }
    }
}

import Foundation
import CryptoKit

/// File events are emitted only after the corresponding operation. Playback
/// evidence lives outside transaction.json, which remains recovery-only.
nonisolated enum LockStage: String, Sendable, Equatable {
    case prepared, backupVerified, installed, restored, assetVerified, needsPreparation
    case refreshPending, refreshCompleted, alreadyOpen, awaitingPlayback, confirmed, blackOnLock, recoveryRequired

    var label: String {
        switch self {
        case .prepared: String(localized: "Video prepared")
        case .backupVerified: String(localized: "Backup verified")
        case .installed: String(localized: "Replacement installed")
        case .restored: String(localized: "Original restored")
        case .assetVerified: String(localized: "Installed asset verified")
        case .needsPreparation: String(localized: "This lock video needs a new export")
        case .refreshPending: String(localized: "Check which movie macOS has open")
        case .alreadyOpen: String(localized: "The correct movie was already open")
        case .refreshCompleted: String(localized: "Native player refresh completed")
        case .awaitingPlayback: String(localized: "Playback awaiting physical confirmation")
        case .confirmed: String(localized: "Playback confirmed by you")
        case .blackOnLock: String(localized: "Black background while locked")
        case .recoveryRequired: String(localized: "Recovery required")
        }
    }
}

nonisolated struct RefreshRequest: Equatable, Sendable {
    let asset: UUID
    let digest: String
    let identity: MovieIdentity
    let challenge = UUID()
    var stagingID: UUID?
    var displaced: [DisplacedMovie] = []

    // Only an acknowledgement of an open file. Never authorizes a write,
    // starts a process or confirms what the user saw on the lock screen.
    static let notification = Notification.Name("Luma.AerialPlayerOpened.v1")

    func reviewURL(now: Date = .now) -> URL? {
        guard let stagingID, displaced.count <= DisplacedMovie.limit else { return nil }
        let proofs = displaced.map { PlayerReview.proof(for: $0, challenge: challenge) }
        return PlayerReview(challenge: challenge, stagingID: stagingID, created: Int(now.timeIntervalSince1970),
                            asset: asset, digest: digest, identity: identity, proofs: proofs).url
    }
}

/// This handoff only requests an inspection. It contains no command, target
/// process, file path or permission to refresh. Treat inbound URLs as untrusted.
nonisolated struct PlayerReview: Equatable, Sendable {
    let challenge: UUID
    let stagingID: UUID
    let created: Int
    private let fingerprint: String
    private let proofs: [String]

    private static func hash(_ fields: [String]) -> String {
        SHA256.hash(data: Data(fields.joined(separator: "|").utf8))
            .map { String(format: "%02x", $0) }.joined()
    }

    // Bind each past exchange to this inspection without sending old file
    // names, paths or inode numbers through Launch Services.
    fileprivate static func proof(for movie: DisplacedMovie, challenge: UUID) -> String {
        let file = movie.identity
        return hash([challenge.uuidString, movie.stagingID.uuidString, String(file.device),
                     String(file.inode), String(file.bytes)])
    }

    fileprivate init(challenge: UUID, stagingID: UUID, created: Int, asset: UUID, digest: String,
                     identity: MovieIdentity, proofs: [String]) {
        self.challenge = challenge
        self.stagingID = stagingID
        self.created = created
        self.proofs = proofs
        let fields = [challenge.uuidString, stagingID.uuidString, String(created), asset.uuidString,
                      digest, String(identity.device), String(identity.inode), String(identity.bytes)]
        fingerprint = Self.hash(fields + proofs)
    }

    var url: URL? {
        let values = ([fingerprint] + proofs).joined(separator: ".")
        return URL(string: "luma-player://inspect/\(challenge.uuidString)/\(stagingID.uuidString)/\(created)/\(values)")
    }

    init?(_ input: URL, now: Date = .now) {
        guard input.absoluteString.utf8.count <= 1024 else { return nil }
        let parts = input.pathComponents
        guard parts.count == 5, let challenge = UUID(uuidString: parts[1]),
              let staging = UUID(uuidString: parts[2]), let created = Int(parts[3]) else { return nil }
        let values = parts[4].split(separator: ".", omittingEmptySubsequences: false)
        guard let first = values.first, values.count <= DisplacedMovie.limit + 1,
              values.allSatisfy({ $0.utf8.count == 64 && $0.allSatisfy(\.isHexDigit) }) else { return nil }
        self.challenge = challenge
        stagingID = staging
        self.created = created
        fingerprint = String(first)
        proofs = values.dropFirst().map(String.init)
        guard input.absoluteString == url?.absoluteString, isFresh(at: now) else { return nil }
    }

    var expiration: Date { Date(timeIntervalSince1970: Double(created) + 120) }

    func isFresh(at now: Date) -> Bool {
        now.timeIntervalSince1970 >= Double(created) && now < expiration
    }

    nonisolated enum Mismatch: LocalizedError {
        case expired, selectionChanged, unknownExchange, ambiguous, unavailable

        var errorDescription: String? {
            switch self {
            case .expired:
                String(localized: "The two-minute check expired. Start a new check in Luma.")
            case .selectionChanged:
                String(localized: "The selected aerial or installed file changed during the check. Verify the selection again in Luma.")
            case .unknownExchange:
                String(localized: "macOS is holding an older movie that Luma can’t match to a recorded change. Nothing was restarted. Leave the video installed. After saving your work, log out and back in to reload the wallpaper.")
            case .ambiguous:
                String(localized: "The open wallpaper files don’t identify a single movie. Nothing was restarted. Check your aerial and displays in System Settings.")
            case .unavailable:
                String(localized: "No open aerial movie was visible. Wait for the wallpaper to load, then check again in Luma.")
            }
        }
    }

    func mismatch(_ selection: AerialSelection, _ identity: MovieIdentity, _ player: AerialPlayer,
                  now: Date = .now) -> Mismatch? {
        guard isFresh(at: now) else { return .expired }
        guard self == PlayerReview(challenge: challenge, stagingID: stagingID, created: created,
            asset: selection.id, digest: selection.sha256, identity: identity, proofs: proofs) else {
            return .selectionChanged
        }
        switch player.state(movie: selection.movie, identity: identity) {
        case .current: return nil
        case .displaced:
            // state() has verified that all open descriptors share one file.
            guard let reader = player.readers.first, let id = AerialPlayer.stagingID(reader.filename) else {
                return .ambiguous
            }
            // Original journals only recorded the most recent staging ID.
            if proofs.isEmpty { return id == stagingID ? nil : .unknownExchange }
            let movie = DisplacedMovie(stagingID: id, identity: reader.identity)
            return proofs.contains(Self.proof(for: movie, challenge: challenge)) ? nil : .unknownExchange
        case .ambiguous: return .ambiguous
        case .unavailable: return .unavailable
        }
    }

    func matches(_ selection: AerialSelection, _ identity: MovieIdentity, _ player: AerialPlayer,
                 now: Date = .now) -> Bool {
        mismatch(selection, identity, player, now: now) == nil
    }
}

/// An approval is bound to the visible snapshot. A retry for the same
/// transaction may request a new inspection, never authorize a restart.
nonisolated struct PlayerInspection: Sendable {
    let request: PlayerReview
    let selected: AerialSelection
    let identity: MovieIdentity
    let player: AerialPlayer

    func allowsRetry(_ next: PlayerReview, now: Date = .now) -> Bool {
        guard next.isFresh(at: now) else { return false }
        if !request.isFresh(at: now) { return true }
        return next.stagingID == request.stagingID && next.matches(selected, identity, player, now: now)
    }
}

nonisolated struct LockProgress: Equatable, Sendable {
    private(set) var history: [LockStage] = []
    private(set) var request: RefreshRequest?
    private(set) var blackAfterUnlock = false
    private(set) var previouslyPlayed = false
    var stage: LockStage? { history.last }

    mutating func load(_ saved: WallpaperBackup?, confirmed: Bool = false, blackAfterUnlock: Bool = false,
                       blackOnLock: Bool = false) {
        self = LockProgress()
        guard let saved else { return }
        switch saved.phase {
        case .installing, .restoring: advance(.recoveryRequired)
        case .installed, .restored:
            advance(saved.phase == .installed ? .installed : .restored)
            advance(confirmed ? .confirmed : .refreshPending)
            previouslyPlayed = confirmed
            self.blackAfterUnlock = confirmed && blackAfterUnlock
            if blackOnLock { recordBlackLock() }
        }
    }

    mutating func advance(_ event: LockStage) {
        if event == .installed || event == .restored || event == .recoveryRequired {
            previouslyPlayed = false
        }
        if event == .recoveryRequired || event == .refreshPending || event == .needsPreparation {
            request = nil
            blackAfterUnlock = false
        }
        if stage != event { history.append(event) }
    }

    mutating func beginRefresh(_ verified: RefreshRequest, needsPreparation: Bool = false) {
        advance(.backupVerified)
        advance(.assetVerified)
        if needsPreparation {
            advance(.needsPreparation)
            return
        }
        advance(.refreshPending)
        request = verified
    }

    mutating func observedOpen(_ challenge: UUID, restarted: Bool = true) {
        guard stage == .refreshPending, request?.challenge == challenge else { return }
        request = nil
        advance(restarted ? .refreshCompleted : .alreadyOpen)
        advance(.awaitingPlayback)
    }

    var canReport: Bool {
        stage == .awaitingPlayback || stage == .refreshPending || stage == .confirmed || stage == .blackOnLock
    }

    mutating func recordBlackLock() {
        guard canReport else { return }
        request = nil
        blackAfterUnlock = false
        advance(.blackOnLock)
    }

    mutating func recordObservation(played: Bool, blackAfterUnlock: Bool = false) {
        guard canReport else { return }
        previouslyPlayed = played
        request = nil
        advance(played ? .confirmed : .refreshPending)
        self.blackAfterUnlock = played && blackAfterUnlock
    }
}

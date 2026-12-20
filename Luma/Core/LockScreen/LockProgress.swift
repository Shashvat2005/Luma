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

    // Only an acknowledgement of an open file. Never authorizes a write,
    // starts a process or confirms what the user saw on the lock screen.
    static let notification = Notification.Name("Luma.AerialPlayerOpened.v1")

    func reviewURL(now: Date = .now) -> URL? {
        guard let stagingID else { return nil }
        return PlayerReview(challenge: challenge, stagingID: stagingID, created: Int(now.timeIntervalSince1970),
                            asset: asset, digest: digest, identity: identity).url
    }
}

/// This handoff only requests an inspection. It contains no command, target
/// process, file path or permission to refresh. Treat inbound URLs as untrusted.
nonisolated struct PlayerReview: Equatable, Sendable {
    let challenge: UUID
    let stagingID: UUID
    let created: Int
    private let fingerprint: String

    init(challenge: UUID, stagingID: UUID, created: Int, asset: UUID, digest: String, identity: MovieIdentity) {
        self.challenge = challenge
        self.stagingID = stagingID
        self.created = created
        let fields = [challenge.uuidString, stagingID.uuidString, String(created), asset.uuidString,
                      digest, String(identity.device), String(identity.inode), String(identity.bytes)]
        fingerprint = SHA256.hash(data: Data(fields.joined(separator: "|").utf8))
            .map { String(format: "%02x", $0) }.joined()
    }

    var url: URL? {
        URL(string: "luma-player://inspect/\(challenge.uuidString)/\(stagingID.uuidString)/\(created)/\(fingerprint)")
    }

    init?(_ input: URL, now: Date = .now) {
        let parts = input.pathComponents
        guard parts.count == 5, let challenge = UUID(uuidString: parts[1]),
              let staging = UUID(uuidString: parts[2]), let created = Int(parts[3]),
              parts[4].utf8.count == 64, parts[4].allSatisfy(\.isHexDigit) else { return nil }
        self.challenge = challenge
        stagingID = staging
        self.created = created
        fingerprint = parts[4]
        guard input.absoluteString == url?.absoluteString, isFresh(at: now) else { return nil }
    }

    func isFresh(at now: Date) -> Bool {
        (0...120).contains(now.timeIntervalSince1970 - Double(created))
    }

    func matches(_ selection: AerialSelection, _ identity: MovieIdentity, _ player: AerialPlayer,
                 now: Date = .now) -> Bool {
        guard isFresh(at: now), self == PlayerReview(challenge: challenge, stagingID: stagingID, created: created,
            asset: selection.id, digest: selection.sha256, identity: identity) else { return false }
        switch player.state(movie: selection.movie, identity: identity) {
        case .current: return true
        case .displaced:
            return player.readers.allSatisfy { AerialPlayer.stagingID($0.filename) == stagingID }
        case .ambiguous, .unavailable: return false
        }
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

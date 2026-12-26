import Foundation
import Darwin

/// Evidence for a file Luma actually verified after atomic exchange. A native
/// reader can stay on that inode across multiple installs and a restore.
nonisolated struct DisplacedMovie: Codable, Equatable, Sendable {
    static let limit = 8
    let stagingID: UUID
    let identity: MovieIdentity
}

/// Identity of the input and preparation policy, independent of container
/// timestamps and other differences between two encodes of the same video.
nonisolated struct LockMovieSource: Codable, Equatable, Sendable {
    let digest: String
    let minimumDuration: Double
}

nonisolated struct WallpaperBackup: Codable, Sendable {
    enum Phase: String, Codable { case installing, installed, restoring, restored }
    let id: UUID
    let original: String
    var previous: String
    var replacement: String
    var phase: Phase
    var stagingID: UUID
    // A missing history is valid for original installations.
    var displaced: [DisplacedMovie]?
    // Earlier journals can still be restored but cannot prove an input match.
    var source: LockMovieSource?
}

/// The app and standalone recovery tool share these exact checks and paths.
/// A journal never supplies an arbitrary filesystem path.
actor LockScreenEngine {
    let store: AerialStore
    let support: URL
    private let fm = FileManager.default
    private var journal: URL { support.appending(path: "Recovery/transaction.json") }
    private var backups: URL { support.appending(path: "Backups/OriginalAerials") }
    private let conflict = LumaError(String(localized: "The aerial or backup has changed. Luma stopped to protect your files. Check Recovery before continuing."))

    init(store: AerialStore, support: URL) {
        self.store = store
        self.support = support
    }

    func inspect() throws -> AerialDiagnostics { try store.inspect() }

    func sourceIdentity(_ url: URL, minimumDuration: Double) throws -> LockMovieSource {
        try LockMovieSource(digest: Files.digest(url), minimumDuration: minimumDuration)
    }

    /// This is only a routing decision. The player handoff independently audits
    /// the original, selection, installed digest, journal and temporal layers.
    func installedMovie(for source: LockMovieSource, selected: AerialSelection) throws -> WallpaperBackup? {
        guard let saved = try record(), saved.phase == .installed,
              saved.id == selected.id, saved.source == source else { return nil }
        guard saved.replacement == selected.sha256 else { throw conflict }
        return saved
    }

    func record() throws -> WallpaperBackup? {
        guard fm.fileExists(atPath: journal.path) else { return nil }
        try Files.requireDirectPath(journal)
        return try JSONDecoder().decode(WallpaperBackup.self, from: Data(contentsOf: journal))
    }

    private func save(_ record: WallpaperBackup) throws {
        let bytes = try JSONEncoder().encode(record)
        try bytes.write(to: journal, options: .atomic)
        let file = try FileHandle(forWritingTo: journal)
        try file.synchronize()
        try file.close()
    }

    private func exclusive(_ work: () throws -> Void) throws {
        let folder = journal.deletingLastPathComponent()
        try Files.directory(folder)
        try Files.directory(backups)
        try Files.requireDirectPath(folder)
        try Files.requireDirectPath(backups)
        let fd = open(folder.appending(path: "writer.lock").path, O_CREAT | O_RDWR | O_NOFOLLOW, 0o600)
        guard fd >= 0 else { throw POSIXError(.EACCES) }
        defer { close(fd) }
        guard flock(fd, LOCK_EX | LOCK_NB) == 0 else { throw POSIXError(.EBUSY) }
        try work()
    }

    private func backup(_ id: UUID) -> URL { backups.appending(path: id.uuidString + ".mov") }
    private func staging(_ entry: WallpaperBackup) -> URL {
        store.videos.appending(path: ".luma-" + entry.stagingID.uuidString + ".tmp")
    }

    /// Compare the journal, backup, current selection and live bytes again
    /// without entering the writer lock or creating any files.
    func refreshRequest(for expected: WallpaperBackup) throws -> RefreshRequest {
        let audit = try RecoveryAudit.read(support: support)
        guard audit.record.id == expected.id, audit.record.stagingID == expected.stagingID,
              audit.record.phase == expected.phase, let digest = audit.expectedDigest else { throw conflict }
        let url = try store.movie(expected.id)
        let before = try MovieIdentity.read(url)
        let selected = try store.selection()
        guard selected.id == expected.id else {
            throw LumaError(String(localized: "The active aerial differs from the recorded movie. Refresh cancelled."))
        }
        guard selected.sha256 == digest, try MovieIdentity.read(url) == before,
              try Files.digest(journal) == audit.journalDigest else { throw conflict }
        return RefreshRequest(asset: selected.id, digest: digest, identity: before,
                              stagingID: audit.record.stagingID, displaced: audit.record.displaced ?? [])
    }

    typealias Progress = @Sendable (LockStage) -> Void

    func install(prepared: URL, approved: AerialSelection, source: LockMovieSource? = nil,
                 progress: Progress = { _ in }) throws {
        guard fm.isWritableFile(atPath: store.videos.path) else {
            throw LumaError(String(localized: "No write access to aerials/videos. Select the com.apple.wallpaper folder again."))
        }
        try exclusive {
            let selection = try store.selection()
            guard selection == approved else { throw conflict }
            let target = selection.movie
            let copy = backup(selection.id)
            let digest = try Files.digest(prepared)
            let old = try record()
            try Files.requireDirectPath(copy)
            if let old, old.id == selection.id, old.phase == .restored {
                guard old.original == selection.sha256 else { throw conflict }
            }
            if let old, old.phase != .restored {
                guard old.phase == .installed, old.id == selection.id, old.replacement == selection.sha256,
                      try Files.digest(copy) == old.original else { throw conflict }
            } else if fm.fileExists(atPath: copy.path) {
                guard try Files.digest(copy) == selection.sha256 else { throw conflict }
            } else {
                let tmp = backups.appending(path: UUID().uuidString + ".tmp")
                try fm.copyItem(at: target, to: tmp)
                defer { try? fm.removeItem(at: tmp) }
                guard try Files.digest(tmp) == selection.sha256 else { throw conflict }
                try fm.moveItem(at: tmp, to: copy)
            }
            let original = try Files.digest(copy)
            guard digest != original, digest != selection.sha256 else {
                throw LumaError(String(localized: "The selected movie is already present or matches the original."))
            }
            progress(.backupVerified)
            var entry = WallpaperBackup(id: selection.id, original: original, previous: selection.sha256,
                                        replacement: digest, phase: .installing, stagingID: UUID(), source: source)
            if let old, old.id == entry.id, old.original == original {
                entry.displaced = old.displaced
            }
            try save(entry)
            try exchange(&entry, source: prepared, expected: digest, current: selection.sha256, approved: approved, progress: progress)
        }
    }

    /// Recover either side of an interrupted swap. A foreign movie is never
    /// replaced, even if System Settings now points to a different aerial.
    func restore(confirmedID: UUID? = nil, progress: Progress = { _ in }) throws {
        try exclusive {
            guard var entry = try record(), entry.phase != .restored else { return }
            if let confirmedID, confirmedID != entry.id { throw conflict }
            let target = try store.movie(entry.id)
            let copy = backup(entry.id)
            guard try Files.digest(copy) == entry.original else { throw conflict }
            progress(.backupVerified)
            let current = try Files.digest(target)
            var allowed = [entry.original, entry.replacement]
            if entry.phase != .installed { allowed.append(entry.previous) }
            guard allowed.contains(current) else { throw conflict }
            let tmp = staging(entry)
            if fm.fileExists(atPath: tmp.path) {
                guard allowed.contains(try Files.digest(tmp)) else { throw conflict }
                try fm.removeItem(at: tmp)
            }
            if current == entry.original {
                entry.phase = .restored
                try save(entry)
                progress(.restored)
                progress(.assetVerified)
                progress(.refreshPending)
                return
            }
            entry.phase = .restoring
            entry.previous = current
            entry.stagingID = UUID()
            try save(entry)
            try exchange(&entry, source: copy, expected: entry.original, current: current, approved: nil, progress: progress)
        }
    }

    private func exchange(_ entry: inout WallpaperBackup, source: URL, expected: String,
                          current: String, approved: AerialSelection?, progress: Progress) throws {
        let target = try store.movie(entry.id)
        let tmp = staging(entry)
        try Files.requireDirectPath(tmp)
        try fm.copyItem(at: source, to: tmp)
        if approved != nil {
            let attributes = try fm.attributesOfItem(atPath: target.path)
            if let permissions = attributes[.posixPermissions] {
                try fm.setAttributes([.posixPermissions: permissions], ofItemAtPath: tmp.path)
            }
        }
        guard try Files.digest(tmp) == expected, try Files.digest(backup(entry.id)) == entry.original else {
            throw conflict
        }
        if let approved {
            guard try store.selection() == approved else { throw conflict }
        } else {
            guard try Files.digest(target) == current else { throw conflict }
        }
        try Task.checkCancellation()
        // Swap keeps the displaced inode until both sides have been verified.
        guard renamex_np(tmp.path, target.path, UInt32(RENAME_SWAP)) == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
        progress(approved == nil ? .restored : .installed)
        let displaced = try MovieIdentity.read(tmp)
        guard try Files.digest(tmp) == current, try Files.digest(target) == expected,
              try MovieIdentity.read(tmp) == displaced else {
            // Keep both files for recovery if a concurrent writer won the race.
            throw conflict
        }
        var history = entry.displaced ?? []
        history.append(DisplacedMovie(stagingID: entry.stagingID, identity: displaced))
        entry.displaced = Array(history.suffix(DisplacedMovie.limit))
        try fm.removeItem(at: tmp)
        entry.phase = approved == nil ? .restored : .installed
        try save(entry)
        progress(.assetVerified)
        progress(.refreshPending)
    }
}

import Foundation

/// Only reads Luma's own journal and the corresponding original. No writer
/// lock, directory creation, restore or system-folder access is needed.
nonisolated struct RecoveryAudit: Sendable {
    let record: WallpaperBackup
    let digest: String
    let journalDigest: String
    let backupSize: Int
    let backupFileID: UInt64

    static func read(support: URL) throws -> RecoveryAudit {
        let journal = support.appending(path: "Recovery/transaction.json")
        try Files.requireDirectPath(journal)
        let journalDigest = try Files.digest(journal)
        let record = try JSONDecoder().decode(WallpaperBackup.self, from: Data(contentsOf: journal))
        let backup = support.appending(path: "Backups/OriginalAerials/\(record.id.uuidString).mov")
        try Files.requireDirectPath(backup)
        let digest = try Files.digest(backup)
        guard digest == record.original else {
            throw LumaError(String(localized: "The original backup checksum differs from the journal. Keep both files and review Recovery."))
        }
        let attributes = try FileManager.default.attributesOfItem(atPath: backup.path)
        guard let bytes = attributes[.size] as? NSNumber,
              let fileID = attributes[.systemFileNumber] as? NSNumber,
              try Files.digest(journal) == journalDigest else {
            throw LumaError(String(localized: "Recovery information changed during verification. Check again."))
        }
        return RecoveryAudit(record: record, digest: digest, journalDigest: journalDigest,
                             backupSize: bytes.intValue, backupFileID: fileID.uint64Value)
    }

    var expectedDigest: String? {
        switch record.phase {
        case .installed: record.replacement
        case .restored: record.original
        case .installing, .restoring: nil
        }
    }

    var summary: String {
        """
        asset=\(record.id.uuidString)
        phase=\(record.phase.rawValue)
        staging=\(record.stagingID.uuidString)
        original=\(record.original)
        backup=\(digest)
        backupBytes=\(backupSize)
        backupFileID=\(backupFileID)
        previous=\(record.previous)
        prepared=\(record.replacement)
        expected=\(expectedDigest ?? "interrupted")
        journal=\(journalDigest)
        """
    }
}

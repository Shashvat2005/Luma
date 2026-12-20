import Foundation

nonisolated struct LibraryItem: Sendable {
    let id: UUID
    let title: String
    let metadata: VideoMetadata
    let thumbnail: Data
    let digest: String
    let ext: String
    let bookmark: Data?
    let sample: String?
}

nonisolated struct Storage: Sendable {
    var support: URL = URL.applicationSupportDirectory.appending(path: "Luma")
    var cache: URL = URL.cachesDirectory.appending(path: "Luma/Processed")
    var library: URL { support.appending(path: "Library/Originals") }
    var prepared: URL { support.appending(path: "LockScreen/Prepared") }
    var backups: URL { support.appending(path: "Backups/OriginalAerials") }

    func managed(_ id: UUID, ext: String) throws -> URL {
        guard ["mov", "mp4", "m4v"].contains(ext) else { throw LumaError(String(localized: "Invalid video extension.")) }
        return library.appending(path: id.uuidString + "." + ext)
    }
}

nonisolated struct LocalCatalog {
    static let names = ["Solstice", "Glacier", "Violet Tide"]
    static func url(_ name: String) throws -> URL {
        guard let url = Bundle.main.url(forResource: name, withExtension: "mov") else {
            throw LumaError(String(localized: "This sample is missing. Reinstall Luma to restore the bundled movies."))
        }
        return url
    }
}

nonisolated final class FileAccess: Sendable {
    let url: URL
    private let scoped: Bool

    init(_ url: URL) {
        self.url = url
        scoped = url.startAccessingSecurityScopedResource()
    }

    deinit { if scoped { url.stopAccessingSecurityScopedResource() } }
}

actor LibraryService {
    let storage: Storage
    let video: VideoProcessingService
    private var pending: Set<URL> = []

    init(storage: Storage, video: VideoProcessingService = .shared) {
        self.storage = storage
        self.video = video
    }

    func ingest(_ url: URL, known: Set<String>, reference: Bool, sample: String? = nil) async throws -> LibraryItem {
        let access = FileAccess(url)
        defer { withExtendedLifetime(access) {} }
        let info = try await video.inspect(url)
        let digest = try Files.digest(url)
        guard !known.contains(digest) else { throw LumaError(String(localized: "This video is already in your library.")) }
        let thumbnail = try await video.thumbnail(url)
        let id = UUID()
        let ext = url.pathExtension.lowercased()
        var bookmark: Data?
        if sample == nil {
            if reference {
                bookmark = try url.bookmarkData(options: [.withSecurityScope, .securityScopeAllowOnlyReadAccess])
            } else {
                try Files.directory(storage.library)
                let target = try storage.managed(id, ext: ext)
                try FileManager.default.copyItem(at: url, to: target)
                do {
                    guard try Files.digest(target) == digest else {
                        throw LumaError(String(localized: "The file changed while copying. Import it again."))
                    }
                } catch {
                    try? FileManager.default.removeItem(at: target)
                    throw error
                }
            }
        }
        return LibraryItem(id: id, title: url.deletingPathExtension().lastPathComponent, metadata: info,
                           thumbnail: thumbnail, digest: digest, ext: ext, bookmark: bookmark, sample: sample)
    }

    func resolve(id: UUID, ext: String, bookmark: Data?, sample: String?) throws -> FileAccess {
        let url: URL
        if let sample {
            url = try LocalCatalog.url(sample)
        } else if let bookmark {
            var stale = false
            url = try URL(resolvingBookmarkData: bookmark, options: [.withSecurityScope, .withoutUI, .withoutMounting],
                          relativeTo: nil, bookmarkDataIsStale: &stale)
        } else {
            url = try storage.managed(id, ext: ext)
        }
        let access = FileAccess(url)
        guard FileManager.default.isReadableFile(atPath: url.path) else {
            throw LumaError(String(localized: "Reconnect the drive or locate the original video."))
        }
        return access
    }

    func optimized(_ url: URL, id: UUID, metadata: VideoMetadata, mode: PerformanceMode,
                   progress: @escaping VideoProcessingService.ProgressHandler) async throws -> URL {
        guard mode.needsConversion(metadata) else { return url }
        let output = storage.cache.appending(path: id.uuidString + "-" + mode.rawValue + ".mov")
        if FileManager.default.fileExists(atPath: output.path),
           let info = try? await video.inspect(output),
           abs(info.duration - metadata.duration) < 0.2, !mode.needsConversion(info),
           FileManager.default.fileExists(atPath: output.path) { return output }
        // Actor calls can interleave while AVFoundation exports. Never hand
        // two sessions the same output path, even during display reconnects.
        let staging = storage.cache.appending(path: ".export-" + UUID().uuidString + ".mov")
        pending.insert(staging)
        defer {
            pending.remove(staging)
            try? FileManager.default.removeItem(at: staging)
        }
        let result = try await video.prepare(url, to: staging, mode: mode, progress: progress)
        guard abs(result.duration - metadata.duration) < 0.2, !mode.needsConversion(result) else {
            throw LumaError(String(localized: "The optimized video failed validation. Try Quality mode."))
        }
        try Task.checkCancellation()
        if FileManager.default.fileExists(atPath: output.path) {
            _ = try FileManager.default.replaceItemAt(output, withItemAt: staging)
        } else {
            try FileManager.default.moveItem(at: staging, to: output)
        }
        return output
    }

    func removeCopy(_ id: UUID, ext: String) throws {
        let target = try storage.managed(id, ext: ext)
        try Files.requireDirectPath(target)
        if FileManager.default.fileExists(atPath: target.path) { try FileManager.default.removeItem(at: target) }
    }

    func clearCache(excluding active: Set<URL>) throws {
        guard pending.isEmpty else {
            throw LumaError(String(localized: "A desktop video is being prepared. Try clearing the cache after playback starts."))
        }
        try Files.directory(storage.cache)
        try Files.requireDirectPath(storage.cache)
        for url in try FileManager.default.contentsOfDirectory(at: storage.cache, includingPropertiesForKeys: nil)
        where !active.contains(url) && url.pathExtension == "mov" {
            try FileManager.default.removeItem(at: url)
        }
    }

    func usage() throws -> [Int64] {
        try [storage.library, storage.cache, storage.prepared, storage.backups].map { folder in
            guard FileManager.default.fileExists(atPath: folder.path) else { return 0 }
            let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.fileSizeKey])
            return try files.reduce(0) { $0 + Int64(try $1.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0) }
        }
    }
}

import Foundation
import Darwin

nonisolated struct MovieIdentity: Codable, Equatable, Sendable {
    let device: UInt64
    let inode: UInt64
    let bytes: UInt64

    static func read(_ url: URL) throws -> MovieIdentity {
        try Files.requireDirectPath(url)
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        guard attributes[.type] as? FileAttributeType == .typeRegular,
              let volume = attributes[.systemNumber] as? NSNumber,
              let file = attributes[.systemFileNumber] as? NSNumber,
              let size = attributes[.size] as? NSNumber else {
            throw LumaError(String(localized: "Cannot identify the aerial movie."))
        }
        return MovieIdentity(device: volume.uint64Value, inode: file.uint64Value, bytes: size.uint64Value)
    }
}

/// Only open movies belonging to the current user's system aerial extension
/// matter. No window, screen, authentication, or unrelated process data is saved.
nonisolated struct AerialPlayer: Equatable, Sendable {
    enum State: String, Sendable { case current, displaced, ambiguous, unavailable }
    struct Reader: Equatable, Sendable {
        let pid: Int32
        let descriptor: Int
        let identity: MovieIdentity
        let links: Int
        let filename: String
    }

    static let agentPath = "/System/Library/CoreServices/WallpaperAgent.app/Contents/MacOS/WallpaperAgent"
    static let extensionPath = "/System/Library/ExtensionKit/Extensions/WallpaperAerialsExtension.appex/Contents/MacOS/WallpaperAerialsExtension"

    var agents: [Int32] = []
    var renderers: [Int32] = []
    var readers: [Reader] = []

    func state(movie: URL, identity: MovieIdentity) -> State {
        guard !renderers.isEmpty, !readers.isEmpty else { return .unavailable }
        guard renderers.count == 1, readers.allSatisfy({ $0.pid == renderers.first }) else { return .ambiguous }
        if readers.allSatisfy({ $0.links > 0 && $0.identity == identity && $0.filename == movie.lastPathComponent }) {
            return .current
        }
        // A renderer can have multiple descriptors for a single movie. Mixed
        // movies must never qualify for a restart, even if both are old.
        if let first = readers.first, readers.allSatisfy({
            $0.links == 0 && $0.identity.device == identity.device && $0.identity.inode != identity.inode &&
            $0.identity == first.identity && $0.filename == first.filename && Self.stagingID($0.filename) != nil
        }) {
            return .displaced
        }
        return .ambiguous
    }

    func refreshTargets(movie: URL, identity: MovieIdentity) -> (agent: Int32, renderer: Int32)? {
        guard state(movie: movie, identity: identity) == .displaced,
              agents.count == 1, let agent = agents.first, let renderer = renderers.first,
              agent > 1, renderer > 1, agent != renderer else { return nil }
        return (agent, renderer)
    }

    static func stagingID(_ name: String) -> UUID? {
        guard name.hasPrefix(".luma-"), name.hasSuffix(".tmp") else { return nil }
        return UUID(uuidString: String(name.dropFirst(6).dropLast(4)))
    }

    var summary: String {
        let items = readers.map { "fd=\($0.descriptor) inode=\($0.identity.inode) bytes=\($0.identity.bytes) links=\($0.links) \($0.filename)" }
        return (["WallpaperAgent \(agents), WallpaperAerialsExtension \(renderers)"] + items).joined(separator: " • ")
    }

    static func inspect(videos: URL) throws -> AerialPlayer {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/sbin/lsof")
        process.arguments = ["-nP", "+c", "0", "-a", "-u", String(getuid()),
                             "-c", "/^Wallpaper(Agent|AerialsExtension)$/", "-FpcfDiksn"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        try process.run()
        let output = try pipe.fileHandleForReading.readToEnd() ?? Data()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw LumaError(String(localized: "macOS did not expose the wallpaper player’s open files."))
        }
        return parse(String(decoding: output, as: UTF8.self), videos: videos)
    }

    // lsof field mode avoids parsing column widths and paths containing spaces.
    static func parse(_ text: String, videos: URL) -> AerialPlayer {
        var result = AerialPlayer()
        var pid: Int32?
        var command = ""
        var fields: [Character: String] = [:]
        var candidates: [Reader] = []
        for line in text.split(separator: "\n") {
            guard let key = line.first else { continue }
            let value = String(line.dropFirst())
            switch key {
            case "p":
                pid = Int32(value)
                command = ""
                fields.removeAll()
            case "c": command = value
            case "f": fields = [key: value]
            case "n":
                guard let pid, pid > 1 else { continue }
                if fields["f"] == "txt" {
                    if command == "WallpaperAgent", value == agentPath { result.agents.append(pid) }
                    if command == "WallpaperAerialsExtension", value == extensionPath { result.renderers.append(pid) }
                    continue
                }
                guard command == "WallpaperAerialsExtension",
                      let descriptor = fields["f"].flatMap(Int.init),
                      let device = fields["D"], device.hasPrefix("0x"),
                      let volume = UInt64(device.dropFirst(2), radix: 16),
                      let inode = fields["i"].flatMap(UInt64.init),
                      let size = fields["s"].flatMap(UInt64.init),
                      let links = fields["k"].flatMap(Int.init),
                      value.hasPrefix(videos.path + "/") else { continue }
                let name = String(value.dropFirst(videos.path.count + 1))
                guard !name.contains("/"), stagingID(name) != nil ||
                    (name.hasSuffix(".mov") && UUID(uuidString: String(name.dropLast(4))) != nil) else { continue }
                candidates.append(Reader(pid: pid, descriptor: descriptor,
                    identity: MovieIdentity(device: volume, inode: inode, bytes: size), links: links, filename: name))
            default: fields[key] = value
            }
        }
        result.readers = candidates.filter { result.renderers.contains($0.pid) }
        return result
    }
}

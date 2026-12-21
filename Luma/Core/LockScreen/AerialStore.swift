import Foundation
import CryptoKit

nonisolated struct LumaError: LocalizedError, Sendable {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

nonisolated enum Files {
    static func digest(_ url: URL) throws -> String {
        let info = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        guard info.isRegularFile == true, info.isSymbolicLink != true, (info.fileSize ?? 0) > 0 else {
            throw LumaError(String(localized: "Choose a nonempty, regular file."))
        }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hash = SHA256()
        while let block = try handle.read(upToCount: 1_048_576), !block.isEmpty {
            try Task.checkCancellation()
            hash.update(data: block)
        }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }

    static func directory(_ url: URL) throws {
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    static func requireDirectPath(_ url: URL) throws {
        guard url.standardizedFileURL.path == url.resolvingSymlinksInPath().standardizedFileURL.path else {
            throw LumaError(String(localized: "A symbolic link was found in a protected path. No changes made."))
        }
    }
}

nonisolated struct AerialSelection: Equatable, Sendable {
    let id: UUID
    let movie: URL
    let sha256: String
    let downloads: Int
    // Include the reviewed layout in equality when the engine rechecks approval.
    var hasSeparateScreenSaver = false
}

/// A snapshot of one read-only check. Preserve partial evidence on failure.
nonisolated struct AerialDiagnostics: Sendable {
    let checkedAt = Date()
    var name: String?
    var assetID: UUID?
    var provider: String?
    var shuffle: String?
    var screenSaver: String?
    var hasSeparateScreenSaver = false
    var scope: String?
    var access = String(localized: "Not checked")
    var canWriteVideos = false
    var failure: String?
    var selection: AerialSelection?

    var summary: String {
        let unknown = String(localized: "Unknown")
        return [
            String(localized: "Checked \(checkedAt.formatted())"),
            String(localized: "Wallpaper — \(name ?? unknown)"),
            String(localized: "Asset ID — \(assetID?.uuidString ?? unknown)"),
            String(localized: "Provider — \(provider ?? unknown)"),
            String(localized: "Shuffle — \(shuffle ?? unknown)"),
            String(localized: "Screen saver — \(screenSaver ?? unknown)"),
            String(localized: "Scope — \(scope ?? unknown)"),
            String(localized: "File access — \(access)"),
            failure ?? (selection == nil ? String(localized: "No verified selection") : String(localized: "Selected movie verified"))
        ].joined(separator: "\n")
    }
}

nonisolated struct AerialStore: Sendable {
    let root: URL
    let majorVersion: Int
    var videos: URL { root.appending(path: "aerials/videos", directoryHint: .isDirectory) }
    private var index: URL { root.appending(path: "Store/Index.plist") }
    private var manifest: URL { root.appending(path: "aerials/manifest") }

    static var userFolder: URL {
        let home = getpwuid(getuid()).map { String(cString: $0.pointee.pw_dir) } ?? NSHomeDirectory()
        return URL(filePath: home).appending(path: "Library/Application Support/com.apple.wallpaper")
    }

    func downloads() throws -> [UUID] {
        try Files.requireDirectPath(videos)
        return try FileManager.default.contentsOfDirectory(at: videos, includingPropertiesForKeys: nil)
            .compactMap { url in
                guard url.pathExtension == "mov" else { return nil }
                return UUID(uuidString: url.deletingPathExtension().lastPathComponent)
            }
    }

    func movie(_ id: UUID) throws -> URL {
        let url = videos.appending(path: id.uuidString + ".mov")
        try Files.requireDirectPath(url)
        return url
    }

    func selection() throws -> AerialSelection {
        var report = AerialDiagnostics()
        return try resolve(report: &report)
    }

    func inspect() throws -> AerialDiagnostics {
        var report = AerialDiagnostics()
        do {
            let selected = try resolve(report: &report)
            report.selection = selected
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            report.failure = error.localizedDescription
        }
        return report
    }

    private func resolve(report: inout AerialDiagnostics) throws -> AerialSelection {
        guard [26, 27].contains(majorVersion) else {
            throw LumaError(String(localized: "macOS \(majorVersion) has no supported aerial adapter."))
        }
        report.access = String(localized: "Cannot read Store/Index.plist")
        guard FileManager.default.isReadableFile(atPath: index.path) else {
            throw LumaError(String(localized: "Can’t read Store/Index.plist. Select and download one Apple aerial in System Settings › Wallpaper, then grant access to the com.apple.wallpaper folder and check again."))
        }
        let adapter = AerialProjectAdapter(majorVersion: majorVersion)
        let snapshot = try read(index)
        report.access = String(localized: "Index readable")
        let id: UUID
        do {
            id = try adapter.selectedID(in: snapshot, report: &report)
        } catch {
            // Keep the selected name visible even if another display conflicts.
            if let candidate = report.assetID { report.name = try? assetName(candidate) }
            throw error
        }
        report.access = String(localized: "Index readable. Manifest not verified.")
        report.name = try assetName(id)
        report.access = String(localized: "Index and manifest readable. Videos folder not verified.")
        let ids: [UUID]
        do { ids = try downloads() }
        catch {
            throw LumaError(String(localized: "Cannot list aerials/videos. \(error.localizedDescription)"))
        }
        guard ids.contains(id) else {
            report.access = String(localized: "Selected movie missing")
            throw LumaError(String(localized: "No download for \(id.uuidString).mov. Finish downloading this aerial in Wallpaper settings, then check again."))
        }
        report.access = String(localized: "Cannot verify the selected movie")
        let url = try movie(id)
        let hash: String
        do {
            hash = try Files.digest(url)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw LumaError(String(localized: "Cannot read \(url.lastPathComponent). \(error.localizedDescription)"))
        }
        report.access = String(localized: "Index, manifest and movie readable")
        // Hashing can take seconds. Never offer a review for a superseded choice.
        let latest = try read(index)
        if latest != snapshot {
            var fresh = AerialDiagnostics()
            let latestID: UUID
            do { latestID = try adapter.selectedID(in: latest, report: &fresh) }
            catch {
                throw LumaError(String(localized: "Wallpaper settings changed during verification. \(error.localizedDescription) Check again."))
            }
            guard latestID == id else {
                throw LumaError(String(localized: "The selected aerial changed to \(latestID.uuidString) during verification. Check again."))
            }
            guard fresh.hasSeparateScreenSaver == report.hasSeparateScreenSaver else {
                throw LumaError(String(localized: "The screen saver setting changed during verification. Check again."))
            }
            report.scope = fresh.scope
            report.shuffle = fresh.shuffle
        }
        // Read-only detection must work even without an installation grant.
        // The app gates review separately. Never test access by creating a file.
        report.canWriteVideos = FileManager.default.isWritableFile(atPath: videos.path)
        report.access = report.canWriteVideos
            ? String(localized: "Movie verified. Videos folder reports write access.")
            : String(localized: "Movie verified. No write access to the videos folder.")
        return AerialSelection(id: id, movie: url, sha256: hash, downloads: ids.count,
                               hasSeparateScreenSaver: report.hasSeparateScreenSaver)
    }

    private func read(_ url: URL) throws -> Data {
        try Files.requireDirectPath(url)
        do { return try Data(contentsOf: url, options: .uncached) }
        catch {
            throw LumaError(String(localized: "Cannot read \(url.lastPathComponent). \(error.localizedDescription) Select the com.apple.wallpaper folder and check again."))
        }
    }

    private struct Catalog: Decodable {
        struct Asset: Decodable {
            let id: String
            let localizedNameKey: String?
            let accessibilityLabel: String?
        }
        let assets: [Asset]
    }

    private func assetName(_ id: UUID) throws -> String {
        let data = try read(manifest.appending(path: "entries.json"))
        let catalog: Catalog
        do { catalog = try JSONDecoder().decode(Catalog.self, from: data) }
        catch { throw LumaError(String(localized: "Cannot decode the aerial manifest entries.json. \(error.localizedDescription)")) }
        let matches = catalog.assets.filter { UUID(uuidString: $0.id) == id }
        guard matches.count == 1, let asset = matches.first else {
            throw LumaError(String(localized: "Expected one manifest entry for \(id.uuidString). Found \(matches.count). No safe match."))
        }
        // The manifest's accessibilityLabel can be shared by several videos.
        // Names are presentation only. The nested choice UUID selects the movie.
        if let key = asset.localizedNameKey, let name = localizedTitle(key) { return name }
        return asset.accessibilityLabel ?? asset.localizedNameKey ?? id.uuidString
    }

    private func localizedTitle(_ key: String) -> String? {
        let table = manifest.appending(path: "TVIdleScreenStrings.bundle/Contents/Resources/Localizable.nocache.loctable")
        guard let data = try? read(table),
              let strings = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else { return nil }
        let languages = Bundle.preferredLocalizations(from: Array(strings.keys), forPreferences: Locale.preferredLanguages + ["en"])
        for language in languages + ["en"] {
            if let value = (strings[language] as? [String: Any])?[key] as? String, !value.isEmpty { return value }
        }
        return nil
    }
}

/// A linked project or two independently verified choices can share one movie.
/// Only wallpaper projects have authority to select an asset. Encoded options,
/// preview entries and catalogue eligibility never select a movie.
private nonisolated struct AerialProjectAdapter {
    let majorVersion: Int
    typealias Record = [String: Any]

    func selectedID(in data: Data, report: inout AerialDiagnostics) throws -> UUID {
        let decoded: Any
        do { decoded = try PropertyListSerialization.propertyList(from: data, format: nil) }
        catch {
            throw LumaError(String(localized: "Cannot decode Store/Index.plist. \(error.localizedDescription)"))
        }
        guard let store = decoded as? Record else {
            throw LumaError(String(localized: "Store/Index.plist has no wallpaper dictionary."))
        }
        let displays = try records(store["Displays"], path: "Displays")
        let spaces = try records(store["Spaces"], path: "Spaces")
        report.scope = String(localized: "\(displays.count) display records, \(spaces.count) Space records")
        guard let global = store["AllSpacesAndDisplays"] as? Record else {
            throw LumaError(String(localized: "No AllSpacesAndDisplays project. Luma cannot determine one shared aerial from separate display choices."))
        }
        let id = try choice(global, path: "AllSpacesAndDisplays", report: &report)
        func check(_ node: Any, path: String) throws {
            guard let entry = node as? Record else {
                throw LumaError(String(localized: "\(path) is not a wallpaper project."))
            }
            var local = AerialDiagnostics()
            let other = try choice(entry, path: path, report: &local)
            guard local.hasSeparateScreenSaver == report.hasSeparateScreenSaver else {
                throw LumaError(String(localized: "\(path) uses a different screen saver mode. Choose Automatic across all displays and Spaces."))
            }
            guard other == id else {
                throw LumaError(String(localized: "\(path) selects \(other.uuidString), while the global aerial is \(id.uuidString). Choose one aerial across displays and Spaces."))
            }
        }

        if let system = store["SystemDefault"] { try check(system, path: "SystemDefault") }
        for (key, value) in displays.sorted(by: { $0.key < $1.key }) {
            try check(value, path: "Displays.\(key)")
        }
        for key in spaces.keys.sorted() {
            let path = "Spaces.\(key)"
            guard let space = spaces[key] as? Record else {
                throw LumaError(String(localized: "\(path) is not a Space dictionary."))
            }
            if space["Type"] != nil || space["Linked"] != nil || space["Desktop"] != nil || space["Idle"] != nil {
                try check(space, path: path)
            } else if !space.keys.allSatisfy({ $0 == "Default" || $0 == "Displays" }) {
                throw LumaError(String(localized: "\(path) has an unknown override structure. Luma cannot verify this Space."))
            }
            if let entry = space["Default"] { try check(entry, path: path + ".Default") }
            let overrides = try records(space["Displays"], path: path + ".Displays")
            for (display, value) in overrides.sorted(by: { $0.key < $1.key }) {
                try check(value, path: path + ".Displays." + display)
            }
        }
        report.scope = displays.isEmpty && spaces.isEmpty
            ? String(localized: "All Spaces and displays")
            : String(localized: "Matching overrides across \(displays.count) displays and \(spaces.count) Spaces")
        return id
    }

    private func records(_ value: Any?, path: String) throws -> Record {
        guard let value else { return [:] }
        guard let result = value as? Record else {
            throw LumaError(String(localized: "\(path) is not a dictionary. Luma cannot verify overrides."))
        }
        return result
    }

    private func choice(_ entry: Record, path: String, report: inout AerialDiagnostics) throws -> UUID {
        let type = entry["Type"] as? String ?? String(localized: "missing")
        let linked = entry["Linked"] as? Record
        let desktop = entry["Desktop"] as? Record
        let idle = entry["Idle"] as? Record
        if type == "linked" {
            guard let linked else {
                throw LumaError(String(localized: "\(path).Linked is missing or malformed. Reselect the aerial in Wallpaper settings."))
            }
            guard entry["Idle"] == nil, entry["Desktop"] == nil else {
                let key = entry["Idle"] != nil ? "Idle" : "Desktop"
                throw LumaError(String(localized: "\(path) contains both Linked and \(key). Luma cannot determine which project controls the screen saver."))
            }
            report.screenSaver = String(localized: "Automatic (inherits wallpaper)")
            return try movieID(linked, path: path + ".Linked", report: &report)
        }

        report.screenSaver = idle == nil ? String(localized: "No verified link") : String(localized: "Separate screen saver")
        guard majorVersion == 27, type == "individual", entry["Linked"] == nil else {
            // Preserve the provider for troubleshooting incomplete and legacy stores.
            let content = (desktop ?? idle ?? linked)?["Content"] as? Record
            let choices = content?["Choices"] as? [Record]
            if choices?.count == 1 { report.provider = choices?.first?["Provider"] as? String }
            throw LumaError(String(localized: "\(path).Type is “\(type)”. Luma cannot verify a shared aerial. Choose a downloaded aerial and select Automatic in Wallpaper › Screen Saver."))
        }
        guard let desktop, let idle else {
            throw LumaError(String(localized: "\(path) needs both Desktop and Idle choices. Select Automatic in Wallpaper › Screen Saver and check again."))
        }

        // macOS 27 can keep two explicit choices after the wallpaper changes.
        // Only Configuration.assetID selects a movie. Appearance options can differ.
        let desktopID = try movieID(desktop, path: path + ".Desktop", report: &report)
        var saver = AerialDiagnostics()
        let idleID: UUID
        do {
            idleID = try movieID(idle, path: path + ".Idle", report: &saver)
        } catch {
            report.shuffle = saver.shuffle
            throw error
        }
        guard desktopID == idleID else {
            throw LumaError(String(localized: "\(path).Desktop selects \(desktopID.uuidString) but Idle selects \(idleID.uuidString). Choose Automatic in Wallpaper › Screen Saver and check again."))
        }
        report.hasSeparateScreenSaver = true
        report.screenSaver = String(localized: "Separate screen saver (same aerial)")
        report.shuffle = String(localized: "Off for both choices")
        return desktopID
    }

    private func movieID(_ project: Record, path: String, report: inout AerialDiagnostics) throws -> UUID {
        guard let content = project["Content"] as? Record, let choices = content["Choices"] as? [Record] else {
            throw LumaError(String(localized: "\(path).Content.Choices is missing or invalid."))
        }
        guard choices.count == 1, let single = choices.first else {
            throw LumaError(String(localized: "\(path) has \(choices.count) choices. Select a single aerial."))
        }
        report.provider = single["Provider"] as? String
        let shuffle = content["Shuffle"]
        let shuffled = shuffle != nil && shuffle as? String != "$null"
        report.shuffle = shuffled ? String(localized: "Active or unrecognized")
            : (shuffle == nil ? String(localized: "Off (field absent)") : String(localized: "Off"))
        guard !shuffled else {
            throw LumaError(String(localized: "\(path).Content.Shuffle contains a shuffle setting. Choose an individual aerial instead of Shuffle Aerials."))
        }
        guard report.provider == "com.apple.wallpaper.choice.aerials" else {
            let provider = report.provider ?? String(localized: "missing")
            throw LumaError(String(localized: "\(path) uses provider “\(provider)”. Select a downloaded Apple aerial in Wallpaper settings."))
        }
        if let files = single["Files"], (files as? [Any])?.isEmpty != true {
            throw LumaError(String(localized: "\(path) includes an unrecognized file reference. Reselect a downloaded Apple aerial."))
        }
        guard let config = single["Configuration"] as? Data else {
            throw LumaError(String(localized: "\(path) has no binary Configuration for its aerial choice."))
        }
        guard let values = try? PropertyListSerialization.propertyList(from: config, format: nil) as? Record else {
            throw LumaError(String(localized: "\(path).Content.Choices[0].Configuration is not a valid property list dictionary."))
        }
        guard let value = values["assetID"] as? String, let id = UUID(uuidString: value) else {
            throw LumaError(String(localized: "\(path) has no valid UUID at Configuration.assetID. Reselect the aerial and check again."))
        }
        report.assetID = id
        return id
    }
}

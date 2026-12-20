#if !LUMA_STANDALONE
import AppKit
import Security
import UniformTypeIdentifiers

/// Preflight only verifies the companion. Only Check Wallpaper Player launches it.
/// A sandboxed caller sends an inspection URL to the verified app explicitly.
enum PlayerCompanion {
    nonisolated static let identifier = "org.luma.mac.PlayerReview"

    @MainActor
    static func locate() async throws -> FileAccess {
        let host = Bundle.main.bundleURL
        let sibling = host.deletingLastPathComponent().appending(path: "Luma Player.app")
        let installed = NSWorkspace.shared.urlForApplication(withBundleIdentifier: identifier)
        let candidates = [sibling, URL(filePath: "/Applications/Luma Player.app"), installed].compactMap { $0 }
        let suggested = await Task.detached {
            candidates.first { signatureStatus($0, host: host) == errSecSuccess }
        }.value
        try Task.checkCancellation()
        let target: URL
        if let suggested {
            target = suggested
        } else {
            // A development build on the Desktop may not have access to its
            // sibling. A user-selected application must pass the same check.
            let panel = NSOpenPanel()
            panel.directoryURL = host.deletingLastPathComponent()
            panel.allowedContentTypes = [.applicationBundle]
            panel.allowsMultipleSelection = false
            panel.canCreateDirectories = false
            panel.prompt = String(localized: "Check Player")
            panel.message = String(localized: "Select Luma Player.app from the same package as Luma. If it’s missing, install both apps in Applications, then try again. This checks the signature only.")
            guard await panel.begin() == .OK, let chosen = panel.url else { throw CancellationError() }
            target = chosen
        }
        let access = FileAccess(target)
        try await verify(access)
        return access
    }

    @MainActor
    static func verify(_ access: FileAccess) async throws {
        let host = Bundle.main.bundleURL
        let status = await Task.detached { signatureStatus(access.url, host: host) }.value
        try Task.checkCancellation()
        guard status == errSecSuccess else {
            throw LumaError(String(localized: "Luma couldn’t verify this copy of Luma Player. Use the two apps from the same signed disk image. Your video is still in place."))
        }
    }

    @MainActor
    static func open(_ request: RefreshRequest, using supplied: FileAccess? = nil) async throws {
        let access: FileAccess
        if let supplied {
            try await verify(supplied)
            access = supplied
        } else {
            access = try await locate()
        }
        defer { withExtendedLifetime(access) {} }
        guard let url = request.reviewURL() else {
            throw LumaError(String(localized: "Start a new player check in Lock Screen settings."))
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.addsToRecentItems = false
        configuration.allowsRunningApplicationSubstitution = false
        _ = try await NSWorkspace.shared.open([url], withApplicationAt: access.url, configuration: configuration)
    }

    nonisolated static func signatureStatus(_ url: URL, host: URL) -> OSStatus {
        let flags = SecCSFlags(rawValue: 0)
        var hostCode: SecStaticCode?
        var candidate: SecStaticCode?
        var info: CFDictionary?
        var requirement: SecRequirement?
        guard SecStaticCodeCreateWithPath(host as CFURL, flags, &hostCode) == errSecSuccess,
              let hostCode,
              SecCodeCopySigningInformation(hostCode, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess,
              let values = info as? [String: Any] else { return errSecCSUnsigned }
        let rule: String
        if let team = values[kSecCodeInfoTeamIdentifier as String] as? String, !team.isEmpty {
            guard team.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) else { return errSecParam }
            rule = "anchor apple generic and identifier \"\(identifier)\" and certificate leaf[subject.OU] = \"\(team)\""
        } else {
            // Only a locally packaged ad hoc host can use this path. Pin its
            // exact companion's CodeDirectory hash, never a bundle ID alone.
            guard let bundle = Bundle(url: host), bundle.bundleIdentifier == "org.luma.local.Luma",
                  let hash = bundle.object(forInfoDictionaryKey: "LumaLocalPlayerCDHash") as? String,
                  hash.utf8.count == 40, hash.allSatisfy({ $0.isASCII && $0.isHexDigit }),
                  SecStaticCodeCheckValidity(hostCode, flags, nil) == errSecSuccess else {
                return errSecCSUnsigned
            }
            rule = "identifier \"\(identifier)\" and cdhash H\"\(hash)\""
        }
        let parsed = SecRequirementCreateWithString(rule as CFString, flags, &requirement)
        guard parsed == errSecSuccess, let requirement else { return errSecParam }
        let opened = SecStaticCodeCreateWithPath(url as CFURL, flags, &candidate)
        guard opened == errSecSuccess, let candidate else { return opened == 0 ? errSecParam : opened }
        return SecStaticCodeCheckValidity(candidate, flags, requirement)
    }
}
#endif

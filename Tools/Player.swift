import Foundation
import CoreGraphics
import Darwin

/// The CLI and native review window share the same guarded refresh operation.
/// Only the CLI interprets command-line arguments.
#if !PLAYER_APP
@main
#endif
struct PlayerTool {
    static let store = AerialStore(root: AerialStore.userFolder,
                                   majorVersion: ProcessInfo.processInfo.operatingSystemVersion.majorVersion)

    #if !PLAYER_APP
    static func main() {
        do {
            let args = Array(CommandLine.arguments.dropFirst())
            if args == ["--help"] {
                print("luma-player [--watch | --refresh ASSET-UUID SHA256 [REQUEST-UUID]]\nDefault and --watch are read-only. Refresh asks again before signalling either process.")
                return
            }
            guard args.isEmpty || args == ["--watch"] || ((3...4).contains(args.count) && args.first == "--refresh") else {
                throw LumaError("Unknown arguments. Run luma-player --help.")
            }
            let selected = try store.selection()
            let identity = try MovieIdentity.read(selected.movie)
            print("Selected \(selected.id.uuidString)  SHA-256 \(selected.sha256)")
            let player = try AerialPlayer.inspect(videos: store.videos)
            let state = report(player, selected, identity)
            if args == ["--watch"] {
                try watch(selected, identity)
            } else if args.first == "--refresh" {
                guard UUID(uuidString: args[1]) == selected.id, args[2] == selected.sha256 else {
                    throw LumaError("The selected aerial or its contents changed. Verify again in Luma.")
                }
                let challenge = args.count == 4 ? UUID(uuidString: args[3]) : nil
                guard args.count == 3 || challenge != nil else { throw LumaError("Invalid request identifier.") }
                if state == .current {
                    print("The player already holds the verified movie. No refresh needed. Check native playback.")
                } else {
                    guard try refresh(selected, identity, player) else { return }
                }
                if let challenge {
                    acknowledge(challenge, restarted: state != .current)
                }
            }
        } catch {
            FileHandle.standardError.write(Data((error.localizedDescription + "\n").utf8))
            exit(EXIT_FAILURE)
        }
    }
    #endif

    static func acknowledge(_ challenge: UUID, restarted: Bool) {
        let receipt = restarted ? challenge.uuidString : "current." + challenge.uuidString
        DistributedNotificationCenter.default().postNotificationName(
            RefreshRequest.notification, object: receipt, userInfo: nil, deliverImmediately: true)
    }

    @discardableResult
    static func report(_ player: AerialPlayer, _ selected: AerialSelection, _ identity: MovieIdentity) -> AerialPlayer.State {
        let state = player.state(movie: selected.movie, identity: identity)
        print("\(Date.now.ISO8601Format()) live inode=\(identity.inode) bytes=\(identity.bytes) state=\(state.rawValue)")
        print(player.summary)
        return state
    }

    static func watch(_ selected: AerialSelection, _ identity: MovieIdentity) throws {
        print("Read-only for 90 seconds. Lock and unlock normally. Only wallpaper file identities and times are sampled.")
        let end = Date.now.addingTimeInterval(90)
        var previous: AerialPlayer?
        var lastReport = Date.distantPast
        while Date.now < end {
            guard try MovieIdentity.read(selected.movie) == identity else {
                throw LumaError("The installed file identity changed during observation.")
            }
            do {
                let player = try AerialPlayer.inspect(videos: store.videos)
                if player != previous || Date.now.timeIntervalSince(lastReport) >= 10 {
                    report(player, selected, identity)
                    previous = player
                    lastReport = .now
                }
            } catch {
                if previous != nil { print("\(Date.now.ISO8601Format()) Player unavailable.") }
                previous = nil
            }
            Thread.sleep(forTimeInterval: 1)
        }
        guard try store.selection() == selected else { throw LumaError("Selection or content changed.") }
        print("Observation ended. The selected movie and digest are unchanged.")
    }

    static func foregroundSession() -> Bool {
        guard getuid() == geteuid(), getuid() != 0,
              let info = CGSessionCopyCurrentDictionary() as? [String: Any],
              info["kCGSSessionOnConsoleKey"] as? Bool == true,
              info["kCGSessionLoginDoneKey"] as? Bool == true,
              info["CGSSessionScreenIsLocked"] as? Bool != true else { return false }
        return true
    }

    #if !PLAYER_APP
    static func refresh(_ selected: AerialSelection, _ identity: MovieIdentity, _ player: AerialPlayer) throws -> Bool {
        guard ProcessInfo.processInfo.operatingSystemVersion.majorVersion == 27,
              let pair = player.refreshTargets(movie: selected.movie, identity: identity) else {
            throw LumaError("No unique macOS 27 renderer holding a displaced Luma movie. No processes changed.")
        }
        guard isatty(STDIN_FILENO) == 1, foregroundSession() else {
            throw LumaError("Run interactively as the logged-in user with the screen unlocked.")
        }
        print("Send SIGTERM once to WallpaperAerialsExtension \(pair.renderer) and WallpaperAgent \(pair.agent)?")
        print("macOS controls relaunch. Wallpaper may briefly flash or stay still. No movie, settings or cache will be edited.")
        print("Type REFRESH to proceed, or press Return to cancel.")
        guard readLine() == "REFRESH" else { print("Cancelled."); return false }
        try approvedRefresh(selected, identity, player, review: nil)
        return true
    }
    #endif

    static func approvedRefresh(_ selected: AerialSelection, _ identity: MovieIdentity,
                                _ player: AerialPlayer, review: PlayerReview?) throws {
        guard ProcessInfo.processInfo.operatingSystemVersion.majorVersion == 27,
              let pair = player.refreshTargets(movie: selected.movie, identity: identity) else {
            throw LumaError(String(localized: "There isn’t a single wallpaper player using an older copy. Nothing was restarted."))
        }
        guard try store.selection() == selected, try MovieIdentity.read(selected.movie) == identity,
              try AerialPlayer.inspect(videos: store.videos) == player, foregroundSession(),
              review?.matches(selected, identity, player) != false else {
            throw LumaError(String(localized: "The check expired or the wallpaper player changed. Check again in Luma. Nothing was restarted."))
        }
        guard Darwin.kill(pair.renderer, SIGTERM) == 0 else {
            throw LumaError(String(localized: "The wallpaper player declined the request. The agent was left alone."))
        }
        guard Darwin.kill(pair.agent, SIGTERM) == 0 else {
            throw LumaError(String(localized: "The wallpaper agent declined the request. Check the player again in Luma."))
        }
        // Wait for a *new* renderer reading the current inode. Sending a signal
        // is not evidence that the new movie was opened or actually played.
        for _ in 0..<30 {
            Thread.sleep(forTimeInterval: 0.5)
            if let after = try? AerialPlayer.inspect(videos: store.videos),
               !after.renderers.contains(pair.renderer), !after.agents.contains(pair.agent),
               after.agents.count == 1, after.state(movie: selected.movie, identity: identity) == .current {
                guard try store.selection() == selected, try MovieIdentity.read(selected.movie) == identity else {
                    throw LumaError(String(localized: "The video changed during the restart. Review Recovery in Luma."))
                }
                report(after, selected, identity)
                print("Refresh completed. The new player opened the verified file. Playback still needs physical confirmation.")
                return
            }
        }
        throw LumaError(String(localized: "macOS hasn’t reopened the verified movie yet. Check the player again in Luma. There will be no automatic retry."))
    }
}

import AppKit
import SwiftUI

/// A foreground window with no login item, background observer or automatic
/// restart. Opening a URL can only start a read-only inspection.
@main
struct PlayerApp: App {
    @NSApplicationDelegateAdaptor(PlayerDelegate.self) private var delegate

    var body: some Scene {
        Window("Luma Player", id: "player") {
            PlayerWindow(review: delegate.review)
        }
        .windowResizability(.contentSize)
    }
}

@MainActor
final class PlayerDelegate: NSObject, NSApplicationDelegate {
    let review = ReviewModel()

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func application(_ application: NSApplication, open urls: [URL]) {
        guard urls.count == 1, let first = urls.first else { return }
        review.inspect(first)
        application.activate()
        if let window = application.windows.first(where: { $0.canBecomeMain }) {
            if window.isMiniaturized { window.deminiaturize(nil) }
            window.makeKeyAndOrderFront(nil)
        }
    }
}

private extension PlayerInspection {
    nonisolated static func read(_ request: PlayerReview) throws -> Self {
        let store = PlayerTool.store
        let selected = try store.selection()
        let identity = try MovieIdentity.read(selected.movie)
        let player = try AerialPlayer.inspect(videos: store.videos)
        if let reason = request.mismatch(selected, identity, player) { throw reason }
        guard PlayerTool.foregroundSession() else {
            throw LumaError(String(localized: "Unlock this Mac and check the wallpaper from your active login session. Nothing was restarted."))
        }
        return Self(request: request, selected: selected, identity: identity, player: player)
    }
}

@MainActor @Observable
final class ReviewModel {
    private(set) var title = String(localized: "Check your lock screen video")
    private(set) var detail = String(localized: "Open Luma → Settings → Lock Screen and choose Check Wallpaper Player.")
    private(set) var busy = false
    private var pending: PlayerInspection?
    var canRestart: Bool { pending != nil && !busy }
    var challenge: UUID? { pending?.request.challenge }

    func expireWhenDue() async {
        guard let request = pending?.request else { return }
        while request.isFresh(at: .now) {
            do {
                try await Task.sleep(for: .seconds(max(0, request.expiration.timeIntervalSinceNow)))
            } catch { return }
        }
        guard pending?.request == request else { return }
        expire()
    }

    private func expire() {
        pending = nil
        title = String(localized: "Player check expired")
        detail = String(localized: "Choose Check Wallpaper Player again in Luma. Your movie is installed. Nothing was restarted.")
    }

    func inspect(_ url: URL) {
        guard !busy else { return }
        if let pending, !pending.request.isFresh(at: .now) { expire() }
        guard let request = PlayerReview(url) else {
            guard pending == nil else { return }
            title = String(localized: "Start a new check")
            detail = String(localized: "This check is invalid or expired. Return to Luma and choose Check Wallpaper Player.")
            return
        }
        let previous = pending
        guard previous?.allowsRetry(request) != false else { return }
        pending = nil
        busy = true
        title = String(localized: "Checking the open video…")
        detail = String(localized: "Your wallpaper and backup stay in place.")
        Task {
            defer { busy = false }
            do {
                let snapshot = try await Task.detached { try PlayerInspection.read(request) }.value
                let player = snapshot.player
                if player.state(movie: snapshot.selected.movie, identity: snapshot.identity) == .current {
                    finish(request, restarted: false)
                    return
                }
                if let previous, previous.player != player {
                    throw LumaError(String(localized: "The wallpaper player changed. Start a new check in Luma. Nothing was restarted."))
                }
                guard ProcessInfo.processInfo.operatingSystemVersion.majorVersion == 27,
                      let pair = player.refreshTargets(movie: snapshot.selected.movie, identity: snapshot.identity) else {
                    throw LumaError(String(localized: "Luma couldn’t verify a single pair of wallpaper processes on macOS 27. Nothing was restarted."))
                }
                pending = snapshot
                title = String(localized: "macOS still has the old video open")
                detail = String(localized: "Restart the wallpaper player once so macOS can open the verified video? The background may flash briefly. No videos, settings or backups will change.\n\nThis asks WallpaperAerialsExtension (\(pair.renderer)) and WallpaperAgent (\(pair.agent)) to quit. macOS controls when they reopen.")
            } catch { fail(error) }
        }
    }

    func approveOnce() {
        guard let snapshot = pending, !busy else { return }
        guard snapshot.request.isFresh(at: .now) else { expire(); return }
        pending = nil
        busy = true
        title = String(localized: "Waiting for macOS to reopen the video…")
        detail = String(localized: "Keep your Mac unlocked for up to 15 seconds.")
        Task {
            defer { busy = false }
            do {
                try await Task.detached {
                    try PlayerTool.approvedRefresh(snapshot.selected, snapshot.identity, snapshot.player,
                                                   review: snapshot.request)
                }.value
                finish(snapshot.request, restarted: true)
            } catch { fail(error) }
        }
    }

    private func finish(_ request: PlayerReview, restarted: Bool) {
        PlayerTool.acknowledge(request.challenge, restarted: restarted)
        title = restarted ? String(localized: "macOS opened the verified video")
                          : String(localized: "The right video is already open")
        detail = String(localized: "Press Control–Command–Q and watch the lock screen. After unlocking, tell Luma what played. If the lock screen is black, report Black While Locked. You don’t need to reinstall the video.")
    }

    private func fail(_ error: Error) {
        title = String(localized: "Couldn’t verify the player")
        detail = error.localizedDescription
    }
}

private struct PlayerWindow: View {
    let review: ReviewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                if review.busy { ProgressView().controlSize(.small) }
                Text(review.title).font(.headline)
            }
            Text(review.detail).fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                if review.canRestart {
                    Button("Cancel") { NSApp.terminate(nil) }.keyboardShortcut(.cancelAction)
                    Button("Restart Wallpaper Player Once", role: .destructive) { review.approveOnce() }
                } else {
                    Button("Done") { NSApp.terminate(nil) }.disabled(review.busy)
                }
            }
        }
        .padding(24)
        .frame(width: 440)
        .task(id: review.challenge) { await review.expireWhenDue() }
    }
}

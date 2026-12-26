import AppKit
import AVFoundation
import Observation

nonisolated enum Scaling: String, Codable, CaseIterable {
    case fill, fit, crop
}

nonisolated struct DisplayConfiguration: Codable, Equatable {
    var id: UUID
    var scaling: Scaling
    var cropX = 0.5
    var cropY = 0.5
}

extension NSScreen {
    var displayKey: String {
        if let number = deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber,
           let uuid = CGDisplayCreateUUIDFromDisplayID(number.uint32Value)?.takeRetainedValue() {
            return CFUUIDCreateString(nil, uuid) as String
        }
        return localizedName
    }
}

final class WallpaperWindow: NSWindow {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    init(frame: CGRect) {
        super.init(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        level = .init(rawValue: Int(CGWindowLevelForKey(.desktopWindow)) + 1)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        isExcludedFromWindowsMenu = true
        animationBehavior = .none
        isReleasedWhenClosed = false
        ignoresMouseEvents = true
        hasShadow = false
        isRestorable = false
        canHide = false
        backgroundColor = .black
        setFrame(frame, display: false)
    }
}

/// Compare media time across widely spaced samples. Rate alone can remain
/// positive on a stalled player. A loop boundary also counts as progress.
nonisolated struct DesktopPlaybackHealth {
    enum Action { case resume, rebuild, exhausted }
    private struct Position: Equatable {
        let loop: Int
        let seconds: Double?
    }

    private var last: Position?
    private var resumed = false
    private var rebuilds = 0
    private(set) var exhausted = false

    mutating func observe(loop: Int, seconds: Double, failed: Bool, paused: Bool) -> Action? {
        let position = Position(loop: loop, seconds: seconds.isFinite ? seconds : nil)
        defer { last = position }
        guard failed || paused || last == position else {
            if last != nil, position.seconds != nil {
                rebuilds = 0
                exhausted = false
            }
            resumed = false
            return nil
        }
        guard !exhausted else { return nil }
        if !failed && !resumed {
            resumed = true
            return .resume
        }
        guard rebuilds < 2 else {
            exhausted = true
            return .exhausted
        }
        rebuilds += 1
        resumed = false
        return .rebuild
    }

    mutating func replacedQueue() { last = nil }
}

/// One queue and looper per visible surface. No frame callbacks or audio.
final class LoopView: NSView {
    private(set) var player: AVQueuePlayer?
    private var looper: AVPlayerLooper?
    private let movie = AVPlayerLayer()
    private let poster = CALayer()
    private var size = CGSize(width: 16, height: 9)
    private(set) var source: URL?
    var configuration: DisplayConfiguration? { didSet { needsLayout = true } }
    var speed: Float = 1
    private var health = DesktopPlaybackHealth()
    var playing = false {
        didSet {
            if playing != oldValue { health = DesktopPlaybackHealth() }
            updateRate()
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
        layer?.masksToBounds = true
        layer?.addSublayer(poster)
        layer?.addSublayer(movie)
        poster.contentsGravity = .resize
        movie.videoGravity = .resize
    }

    required init?(coder: NSCoder) { nil }

    override func layout() {
        super.layout()
        let x = bounds.width / size.width
        let y = bounds.height / size.height
        let ratio = configuration?.scaling == .fit ? min(x, y) : max(x, y)
        let width = size.width * ratio
        let height = size.height * ratio
        let crop = configuration?.scaling == .crop
        let rect = CGRect(x: (bounds.width - width) * (crop ? configuration?.cropX ?? 0.5 : 0.5),
                          y: (bounds.height - height) * (crop ? configuration?.cropY ?? 0.5 : 0.5),
                          width: width, height: height)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        poster.frame = rect
        movie.frame = rect
        CATransaction.commit()
    }

    func load(_ url: URL, metadata: VideoMetadata, thumbnail: Data?, reload: Bool = false) {
        guard source != url || reload else { return }
        stop()
        source = url
        size = CGSize(width: metadata.width, height: metadata.height)
        poster.contents = thumbnail.flatMap { NSImage(data: $0)?.cgImage(forProposedRect: nil, context: nil, hints: nil) }
        createQueue(url)
        needsLayout = true
    }

    private func createQueue(_ url: URL) {
        let queue = AVQueuePlayer()
        queue.isMuted = true
        queue.preventsDisplaySleepDuringVideoPlayback = false
        let template = AVPlayerItem(url: url)
        template.preferredForwardBufferDuration = 2
        looper = AVPlayerLooper(player: queue, templateItem: template)
        player = queue
        movie.player = queue
        updateRate()
    }

    /// Called only by the desktop engine. Previews have no health monitor.
    func checkPlayback() -> DesktopPlaybackHealth.Action? {
        guard playing, let player, let source else { return nil }
        let failed = player.status == .failed || player.currentItem?.status == .failed || looper?.status == .failed
        let action = health.observe(loop: looper?.loopCount ?? 0, seconds: player.currentTime().seconds,
                                    failed: failed, paused: player.timeControlStatus == .paused)
        switch action {
        case .resume:
            player.playImmediately(atRate: speed)
        case .rebuild:
            releaseQueue()
            health.replacedQueue()
            createQueue(source)
        case .exhausted, nil:
            break
        }
        return action
    }

    func updateRate() {
        movie.isHidden = !playing && poster.contents != nil
        if playing {
            if player?.rate != speed { player?.playImmediately(atRate: speed) }
        } else {
            player?.pause()
        }
    }

    func setPoster(_ data: Data) {
        poster.contents = NSImage(data: data)?.cgImage(forProposedRect: nil, context: nil, hints: nil)
        updateRate()
    }

    func stop() {
        releaseQueue()
        health = DesktopPlaybackHealth()
        source = nil
    }

    private func releaseQueue() {
        player?.pause()
        looper?.disableLooping()
        movie.player = nil
        player?.removeAllItems()
        looper = nil
        player = nil
    }
}

@MainActor
final class DesktopWallpaperEngine {
    private let present: (WallpaperWindow) -> Void

    init(present: @escaping (WallpaperWindow) -> Void = { $0.orderFrontRegardless() }) {
        self.present = present
    }

    struct Surface {
        let window: WallpaperWindow
        let view: LoopView
    }
    private(set) var surfaces: [String: Surface] = [:]
    private var healthTask: Task<Void, Never>?
    var onRecovery: ((DesktopPlaybackHealth.Action) -> Void)?
    var suspended = false { didSet { refresh() } }
    var pauseCovered = false { didSet { refresh() } }
    var speed: Float = 1 { didSet { refresh() } }

    func show(_ url: URL, metadata: VideoMetadata, thumbnail: Data?, on screen: NSScreen,
              configuration: DisplayConfiguration, fade: Bool, reload: Bool = false) {
        let key = screen.displayKey
        let surface: Surface
        if let existing = surfaces[key] {
            surface = existing
        } else {
            let window = WallpaperWindow(frame: screen.frame)
            let view = LoopView(frame: CGRect(origin: .zero, size: screen.frame.size))
            window.contentView = view
            surface = Surface(window: window, view: view)
            surfaces[key] = surface
        }
        surface.window.setFrame(screen.frame, display: true)
        let view = surface.view
        if fade && view.source != url && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            let transition = CATransition()
            transition.type = .fade
            transition.duration = 0.38
            view.layer?.add(transition, forKey: "wallpaper")
        }
        view.configuration = configuration
        view.load(url, metadata: metadata, thumbnail: thumbnail, reload: reload)
        present(surface.window)
        refresh()
    }

    func refresh() {
        for surface in surfaces.values {
            let covered = pauseCovered && !surface.window.occlusionState.contains(.visible)
            let playing = !suspended && !covered
            if surface.view.speed != speed || surface.view.playing != playing {
                surface.view.speed = speed
                surface.view.playing = playing
            }
        }
        monitorPlaybackIfNeeded()
    }

    private func monitorPlaybackIfNeeded() {
        guard surfaces.values.contains(where: { $0.view.playing }) else {
            healthTask?.cancel()
            healthTask = nil
            return
        }
        guard healthTask == nil else { return }
        healthTask = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(5), tolerance: .seconds(1)) }
                catch { return }
                guard let self, !Task.isCancelled else { return }
                for surface in self.surfaces.values {
                    if let action = surface.view.checkPlayback() { self.onRecovery?(action) }
                }
            }
        }
    }

    func retainDisplays(_ keys: Set<String>) {
        for key in Array(surfaces.keys) where !keys.contains(key) {
            let surface = surfaces.removeValue(forKey: key)
            surface?.view.stop()
            surface?.window.orderOut(nil)
            surface?.window.close()
        }
        monitorPlaybackIfNeeded()
    }

    func stop() { retainDisplays([]) }
}

import AppKit
import AVFoundation
import Darwin

/// Measures only Luma's playback component in a disposable, nonactivating
/// preview panel. It never touches system wallpaper files or preferences.
@main @MainActor
struct PlaybackProbe {
    static func cpu() -> Double {
        var value = rusage()
        getrusage(RUSAGE_SELF, &value)
        return Double(value.ru_utime.tv_sec + value.ru_stime.tv_sec)
            + Double(value.ru_utime.tv_usec + value.ru_stime.tv_usec) / 1_000_000
    }

    static func measure(_ state: String, seconds: Int, view: LoopView) async throws {
        let start = ProcessInfo.processInfo.systemUptime
        let initial = cpu()
        try await Task.sleep(for: .seconds(seconds))
        let elapsed = ProcessInfo.processInfo.systemUptime - start
        let percent = (cpu() - initial) * 100 / elapsed
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        let peak = Double(usage.ru_maxrss) / 1_048_576
        let time = view.player?.currentTime().seconds ?? 0
        print(String(format: "%@ elapsed=%.2fs processCPU=%.3f%% peakRSS=%.2fMiB playerTime=%.3f",
                     state, elapsed, percent, peak, time))
    }

    static func main() async throws {
        let args = CommandLine.arguments
        guard args.count > 1 else { throw LumaError("Pass a local video path.") }
        let url = URL(filePath: args[1])
        let duration = max(5, args.count > 2 ? Int(args[2]) ?? 20 : 20)
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.finishLaunching()
        let info = try await VideoProcessingService.shared.inspect(url)
        let frame = CGRect(x: 20, y: 50, width: 960, height: 540)
        let panel = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        let view = LoopView(frame: CGRect(origin: .zero, size: frame.size))
        panel.contentView = view
        panel.orderFrontRegardless()
        print("Source \(info.resolution), \(info.fps) fps, \(info.codec), scale \(panel.backingScaleFactor)")
        try await measure("idle", seconds: 5, view: view)
        let start = ProcessInfo.processInfo.systemUptime
        view.load(url, metadata: info, thumbnail: nil)
        view.playing = true
        for _ in 0..<200 {
            if let time = view.player?.currentTime().seconds, time > 0 { break }
            try await Task.sleep(for: .milliseconds(25))
        }
        guard let player = view.player, player.rate > 0, player.currentTime().seconds > 0 else {
            throw LumaError("Playback failed to start.")
        }
        print("First advancing timestamp after \(ProcessInfo.processInfo.systemUptime - start)s")
        try await measure("loop", seconds: duration, view: view)
        let events: [AVPlayerItemAccessLogEvent]
        if #available(macOS 27, *) {
            events = await player.currentItem?.accessLog?.events ?? []
        } else {
            events = player.currentItem?.accessLog()?.events ?? []
        }
        if !events.isEmpty { print("Current item access log dropped frames \(events.reduce(0) { $0 + $1.numberOfDroppedVideoFrames })") }
        view.playing = false
        try await Task.sleep(for: .seconds(1))
        try await measure("paused", seconds: 5, view: view)
        view.stop()
        panel.close()
        print("Player detached \(view.player == nil)")
    }
}

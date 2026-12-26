import AVFoundation
import VideoToolbox
import ImageIO
import UniformTypeIdentifiers
import Foundation

nonisolated struct VideoMetadata: Codable, Sendable, Equatable {
    let width: Int
    let height: Int
    let fps: Double
    let duration: Double
    let codec: String
    let bytes: Int64
    let hdr: Bool
    let rotated: Bool
    var resolution: String { "\(width) × \(height)" }
}

nonisolated enum PerformanceMode: String, CaseIterable, Codable, Sendable {
    case eco, balanced, quality
    var maxSize: CGSize {
        switch self {
        case .eco: CGSize(width: 1920, height: 1080)
        case .balanced: CGSize(width: 2560, height: 1440)
        case .quality: CGSize(width: 3840, height: 2160)
        }
    }
    var maxFPS: Double {
        switch self {
        case .eco: 24
        case .balanced: 30
        case .quality: .infinity
        }
    }

    func scale(_ video: VideoMetadata) -> Double {
        min(1, maxSize.width / Double(max(video.width, video.height)),
            maxSize.height / Double(min(video.width, video.height)))
    }

    func needsConversion(_ video: VideoMetadata) -> Bool {
        scale(video) < 1 || video.fps > maxFPS + 0.05
    }
}

actor VideoProcessingService {
    typealias ProgressHandler = @Sendable (Double) async -> Void
    static let shared = VideoProcessingService()

    func inspect(_ url: URL) async throws -> VideoMetadata {
        guard url.isFileURL, ["mp4", "mov", "m4v"].contains(url.pathExtension.lowercased()) else {
            throw LumaError(String(localized: "Select a local MP4, M4V or MOV video."))
        }
        let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        let asset = AVURLAsset(url: url)
        guard size > 0, try await asset.load(.isPlayable), try await !asset.load(.hasProtectedContent),
              let track = try await asset.loadTracks(withMediaType: .video).first,
              let format = try await track.load(.formatDescriptions).first else {
            throw LumaError(String(localized: "The file has no playable, unprotected video track."))
        }
        let codec: String
        switch CMFormatDescriptionGetMediaSubType(format) {
        case kCMVideoCodecType_H264: codec = "H.264"
        case kCMVideoCodecType_HEVC: codec = "HEVC"
        default: throw LumaError(String(localized: "Choose H.264 or HEVC video."))
        }
        let (natural, transform, fps, range) = try await track.load(.naturalSize, .preferredTransform, .nominalFrameRate, .timeRange)
        let bounds = CGRect(origin: .zero, size: natural).applying(transform)
        let seconds = range.duration.seconds
        guard seconds.isFinite, seconds > 0.1, fps.isFinite, fps > 0,
              bounds.width > 0, bounds.height > 0, bounds.width <= 16384, bounds.height <= 16384 else {
            throw LumaError(String(localized: "Invalid dimensions, frame rate or video duration."))
        }
        let hdr = try await track.load(.mediaCharacteristics).contains(.containsHDRVideo)
        return VideoMetadata(width: Int(bounds.width.rounded()), height: Int(bounds.height.rounded()),
                             fps: Double(fps), duration: seconds, codec: codec, bytes: Int64(size),
                             hdr: hdr, rotated: !transform.isIdentity)
    }

    func thumbnail(_ url: URL, at seconds: Double = 0) async throws -> Data {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 1000, height: 640)
        let (frame, _) = try await generator.image(at: CMTime(seconds: seconds, preferredTimescale: 600))
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw LumaError(String(localized: "Cannot create the preview image."))
        }
        CGImageDestinationAddImage(destination, frame, [kCGImageDestinationLossyCompressionQuality: 0.88] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw LumaError(String(localized: "Preview encoding failed.")) }
        return data as Data
    }

    /// Only the video track enters the composition. Repetition happens after
    /// conversion so a short clip is never encoded hundreds of times.
    func prepare(_ url: URL, to output: URL, mode: PerformanceMode = .quality, lock: Bool = false,
                 minimumDuration: Double = 0, trim: Range<Double>? = nil,
                 progress: @escaping ProgressHandler = { _ in }) async throws -> VideoMetadata {
        let video = try await inspect(url)
        guard !FileManager.default.fileExists(atPath: output.path), output.pathExtension == "mov",
              minimumDuration.isFinite, (0...600).contains(minimumDuration) else {
            throw LumaError(String(localized: "Choose a new MOV destination and a duration up to ten minutes."))
        }
        if lock && (video.hdr || video.width < video.height) {
            throw LumaError(String(localized: "For this experiment, select a landscape SDR video. HDR and portrait are available on the desktop."))
        }
        try Files.directory(output.deletingLastPathComponent())
        let intermediate = output.deletingLastPathComponent().appending(path: UUID().uuidString + ".mov")
        defer { try? FileManager.default.removeItem(at: intermediate) }
        var convert = mode.needsConversion(video) || (lock && (video.codec != "HEVC" || video.rotated)) || trim != nil
        if lock && !convert {
            // Plain HEVC may play once but fail when the native player slows
            // down on unlock. Only pass through an existing layered stream.
            convert = try await !TemporalLayers.read(url).hasHierarchy
        }
        let repeatAfter = minimumDuration > (trim.map { $0.upperBound - $0.lowerBound } ?? video.duration)
        do {
            try await export(url, to: intermediate, video: video, mode: mode, convert: convert,
                             trim: trim, minimumDuration: 0, layered: lock && convert) { fraction in
                await progress(fraction * (repeatAfter ? 0.6 : 0.95))
            }
            try Task.checkCancellation()
            if repeatAfter {
                try await export(intermediate, to: output, video: video, mode: mode, convert: false,
                                 trim: nil, minimumDuration: minimumDuration) { fraction in
                    await progress(0.6 + fraction * 0.35)
                }
            } else {
                try FileManager.default.moveItem(at: intermediate, to: output)
            }
            let result = try await inspect(output)
            guard !lock || (result.codec == "HEVC" && !result.rotated && !result.hdr),
                  result.duration + 0.1 >= minimumDuration else {
                throw LumaError(String(localized: "The export failed compatibility checks. Try a different source."))
            }
            if lock {
                // Inspect the final file, including every loop seam. Hardware
                // encoders can silently ignore the requested compression key.
                let layers = try await TemporalLayers.read(output)
                guard layers.hasHierarchy else {
                    throw LumaError(String(localized: "The encoder didn’t preserve the HEVC layers needed for unlocking. Your wallpaper is unchanged."))
                }
            }
            try Task.checkCancellation()
            await progress(1)
            return result
        } catch {
            try? FileManager.default.removeItem(at: output)
            throw error
        }
    }

    private func export(_ source: URL, to output: URL, video: VideoMetadata, mode: PerformanceMode,
                        convert: Bool, trim: Range<Double>?, minimumDuration: Double, layered: Bool = false,
                        progress: @escaping ProgressHandler) async throws {
        let asset = AVURLAsset(url: source)
        let timeline = AVMutableComposition()
        guard let input = try await asset.loadTracks(withMediaType: .video).first,
              let track = timeline.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else {
            throw LumaError(String(localized: "Cannot create a video timeline."))
        }
        var range = try await input.load(.timeRange)
        if let trim {
            guard trim.lowerBound >= 0, trim.upperBound <= range.duration.seconds + 0.001,
                  trim.upperBound - trim.lowerBound >= 0.2 else { throw LumaError(String(localized: "Select at least 0.2 seconds.")) }
            range = CMTimeRange(start: range.start + CMTime(seconds: trim.lowerBound, preferredTimescale: 60000),
                                duration: CMTime(seconds: trim.upperBound - trim.lowerBound, preferredTimescale: 60000))
        }
        guard range.duration.seconds > 0.1 else { throw LumaError(String(localized: "Video is too short.")) }
        var cursor = CMTime.zero
        repeat {
            try Task.checkCancellation()
            try track.insertTimeRange(range, of: input, at: cursor)
            cursor = cursor + range.duration
        } while cursor.seconds < minimumDuration
        let transform = try await input.load(.preferredTransform)
        track.preferredTransform = transform
        var composition: AVVideoComposition?
        if convert {
            let scale = mode.scale(video)
            let size = CGSize(width: max(2, floor(Double(video.width) * scale / 2) * 2),
                              height: max(2, floor(Double(video.height) * scale / 2) * 2))
            let natural = try await input.load(.naturalSize)
            let bounds = CGRect(origin: .zero, size: natural).applying(transform)
            let normalized = transform.concatenating(.init(translationX: -bounds.minX, y: -bounds.minY))
                .concatenating(.init(scaleX: size.width / bounds.width, y: size.height / bounds.height))
            track.preferredTransform = .identity
            var layer = AVVideoCompositionLayerInstruction.Configuration(trackID: track.trackID)
            layer.setTransform(normalized, at: .zero)
            let instruction = AVVideoCompositionInstruction(configuration: .init(
                layerInstructions: [AVVideoCompositionLayerInstruction(configuration: layer)],
                timeRange: CMTimeRange(start: .zero, duration: cursor)))
            var config = try await AVVideoComposition.Configuration(for: timeline)
            config.instructions = [instruction]
            config.renderSize = size
            // The inferred source track otherwise takes precedence over
            // frameDuration, keeping a 60 fps input at 60 fps in Balanced.
            if video.fps > mode.maxFPS { config.sourceTrackIDForFrameTiming = kCMPersistentTrackID_Invalid }
            config.frameDuration = CMTime(seconds: 1 / min(video.fps, mode.maxFPS), preferredTimescale: 60000)
            let render = AVVideoComposition(configuration: config)
            if layered {
                try await TemporalEncoder.write(timeline, track: track, composition: render,
                    duration: cursor, to: output, progress: progress)
                return
            }
            composition = render
        }
        let preset = convert ? AVAssetExportPresetHEVCHighestQuality : AVAssetExportPresetPassthrough
        guard let exporter = AVAssetExportSession(asset: timeline, presetName: preset) else {
            throw LumaError(String(localized: "This Mac cannot export the selected format."))
        }
        if let composition { exporter.videoComposition = composition }
        exporter.shouldOptimizeForNetworkUse = true
        let states = exporter.states(updateInterval: 0.25)
        let updates = Task {
            for await state in states {
                if case .exporting(let value) = state { await progress(value.fractionCompleted) }
            }
        }
        defer { updates.cancel() }
        try await exporter.export(to: output, as: .mov)
    }
}

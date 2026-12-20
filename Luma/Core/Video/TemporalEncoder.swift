import AVFoundation
import VideoToolbox

/// AVAssetExportSession's HEVC preset does not request temporal scalability.
/// Keep AVFoundation's compositor and backpressure, and pass the base rate to
/// VideoToolbox through AVVideoCompressionPropertiesKey for lock movies only.
nonisolated enum TemporalEncoder {
    nonisolated(nonsending) static func write(_ asset: AVAsset, track: AVAssetTrack, composition: AVVideoComposition,
                      duration: CMTime, to url: URL,
                      progress: @escaping VideoProcessingService.ProgressHandler) async throws {
        let size = composition.renderSize
        let fps = 1 / composition.frameDuration.seconds
        guard fps.isFinite, fps > 0, duration.seconds.isFinite, duration.seconds > 0 else {
            throw LumaError(String(localized: "The lock video has an invalid frame rate or duration."))
        }
        let reader = try AVAssetReader(asset: asset)
        let frames = AVAssetReaderVideoCompositionOutput(videoTracks: [track], videoSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        ])
        frames.videoComposition = composition
        frames.alwaysCopiesSampleData = false
        guard reader.canAdd(frames) else {
            throw LumaError(String(localized: "This movie can’t be read for lock screen preparation."))
        }
        let provider = reader.outputProvider(for: frames)

        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let bitRate = min(60_000_000, max(2_000_000, size.width * size.height * fps * 0.10))
        let compression: [String: Any] = [
            AVVideoProfileLevelKey: kVTProfileLevel_HEVC_Main10_AutoLevel,
            AVVideoAllowFrameReorderingKey: true,
            AVVideoExpectedSourceFrameRateKey: fps,
            AVVideoAverageBitRateKey: Int(bitRate),
            AVVideoMaxKeyFrameIntervalKey: Int(min(300, max(1, (fps * 5).rounded()))),
            kVTCompressionPropertyKey_BaseLayerFrameRate as String: fps / 2
        ]
        let settings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.hevc,
            AVVideoWidthKey: Int(size.width),
            AVVideoHeightKey: Int(size.height),
            AVVideoCompressionPropertiesKey: compression
        ]
        guard writer.canApply(outputSettings: settings, forMediaType: .video) else {
            throw LumaError(String(localized: "This Mac can’t prepare a layered HEVC lock screen video."))
        }
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        guard writer.canAdd(input) else {
            throw LumaError(String(localized: "Couldn’t create the lock screen video track."))
        }
        let receiver = writer.inputReceiver(for: input)

        defer {
            if reader.status == .reading { reader.cancelReading() }
            if writer.status == .writing { writer.cancelWriting() }
        }
        try Task.checkCancellation()
        try reader.start()
        try writer.start()
        writer.startSession(atSourceTime: .zero)
        var lastProgress = 0.0
        while let frame = try await provider.next() {
            try Task.checkCancellation()
            if frame.contentType == .markerOnly { continue }
            try await receiver.append(frame)
            let fraction = frame.presentationTimeStamp.seconds / duration.seconds
            if fraction.isFinite, fraction >= lastProgress + 0.01 {
                lastProgress = min(1, fraction)
                await progress(lastProgress)
            }
        }
        guard reader.status == .completed else {
            throw reader.error ?? LumaError(String(localized: "The lock screen video couldn’t be read completely."))
        }
        try Task.checkCancellation()
        receiver.finish()
        await writer.finishWriting()
        guard writer.status == .completed else {
            throw writer.error ?? LumaError(String(localized: "The lock screen encoder stopped early."))
        }
        await progress(1)
    }
}

import AVFoundation
import Foundation

/// Inspect the compressed samples that AVFoundation actually presents to a
/// reader. A codec name or an encoder setting alone cannot establish this.
nonisolated struct TemporalLayers: Sendable, Equatable {
    private(set) var samples = 0
    private(set) var missing = 0
    private(set) var levels: [Int: Int] = [:]
    private(set) var accessPoints = 0

    var hasHierarchy: Bool {
        samples > 0 && missing == 0 && levels.count >= 2 && levels[0] != nil
    }

    var summary: String {
        let distribution = levels.keys.sorted().map { "\($0)=\(levels[$0, default: 0])" }.joined(separator: ",")
        return "samples=\(samples) missingTemporalInfo=\(missing) levels=[\(distribution)] subLayerAccess=\(accessPoints)"
    }

    @concurrent static func read(_ url: URL) async throws -> Self {
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else {
            throw LumaError(String(localized: "The movie has no video track."))
        }
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: nil)
        output.alwaysCopiesSampleData = false
        let provider = reader.outputProvider(for: output)
        try reader.start()
        defer { if reader.status == .reading { reader.cancelReading() } }

        var result = Self()
        while let buffer = try await provider.next() {
            try Task.checkCancellation()
            // AVAssetReader can also emit zero-sample edit boundary markers.
            if buffer.contentType == .markerOnly { continue }
            guard let block = CMReadySampleBuffer<CMReadOnlyDataBlockBuffer>(buffer) else {
                throw LumaError(String(localized: "Couldn’t read the compressed video samples."))
            }
            for sample in block.sampleProperties {
                result.samples += 1
                if let level = sample.attachments.hevcTemporalInfo?.temporalLayerID {
                    result.levels[level, default: 0] += 1
                } else {
                    result.missing += 1
                }
                if sample.attachments.hevcTemporalSubLayerAccess { result.accessPoints += 1 }
            }
        }
        guard reader.status == .completed, result.samples > 0 else {
            throw reader.error ?? LumaError(String(localized: "The video sample check didn’t finish."))
        }
        return result
    }
}

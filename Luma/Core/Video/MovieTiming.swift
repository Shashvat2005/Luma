import AVFoundation
import Foundation

/// Read compressed sample metadata only. Unlock ramp-down is controlled by
/// macOS, so timing differences are diagnostic evidence, not a playback test.
nonisolated struct MovieTiming: Sendable {
    let samples: Int
    let syncSamples: Int
    let reordered: Int
    let maxSyncInterval: Int
    let invalidDecodeSteps: Int
    let displayGaps: Int

    var summary: String {
        "samples=\(samples) fullSync=\(syncSamples) reorderedPTS=\(reordered) maxSyncInterval=\(maxSyncInterval) nonIncreasingDTS=\(invalidDecodeSteps) presentationGaps=\(displayGaps)"
    }

    static func read(_ url: URL) async throws -> MovieTiming {
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .video).first,
              let cursor = track.makeSampleCursorAtFirstSampleInDecodeOrder() else {
            throw LumaError(String(localized: "This video has no readable sample timeline."))
        }
        var count = 0
        var sync = 0
        var lastSync = 0
        var maxInterval = 0
        var reordered = 0
        var badSteps = 0
        var lastPTS: CMTime?
        var lastDTS: CMTime?
        repeat {
            if count.isMultiple(of: 256) { try Task.checkCancellation() }
            let pts = cursor.presentationTimeStamp
            let dts = cursor.decodeTimeStamp
            if let lastPTS, pts < lastPTS { reordered += 1 }
            if let lastDTS, dts <= lastDTS { badSteps += 1 }
            if cursor.currentSampleSyncInfo.sampleIsFullSync.boolValue {
                maxInterval = max(maxInterval, count - lastSync)
                lastSync = count
                sync += 1
            }
            count += 1
            lastPTS = pts
            lastDTS = dts
        } while cursor.stepInDecodeOrder(byCount: 1) == 1
        maxInterval = max(maxInterval, count - lastSync)

        guard let display = track.makeSampleCursor(presentationTimeStamp: .negativeInfinity) else {
            throw LumaError(String(localized: "Cannot read the movie’s display timestamps."))
        }
        var gaps = 0
        var visited = 0
        repeat {
            if visited.isMultiple(of: 256) { try Task.checkCancellation() }
            let end = display.presentationTimeStamp + display.currentSampleDuration
            visited += 1
            guard display.stepInPresentationOrder(byCount: 1) == 1 else { break }
            if display.presentationTimeStamp > end { gaps += 1 }
        } while visited < count
        return MovieTiming(samples: count, syncSamples: sync, reordered: reordered, maxSyncInterval: maxInterval,
                           invalidDecodeSteps: badSteps, displayGaps: gaps)
    }
}

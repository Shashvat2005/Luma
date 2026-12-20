import AVFoundation
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// Native offline artwork generator. The app ships the output and never draws
// wallpaper frames in its playback loop.
@main
struct GenerateSamples {
    static let benchmark = CommandLine.arguments.contains("--4k")
    static let factor = benchmark ? 2 : 1
    static let space = CGColorSpaceCreateDeviceRGB()
    static let themes = [
        [0x17153B, 0xB23864, 0xFF975F, 0xFFDE9B, 0xA83557, 0x201638],
        [0x03092E, 0x10638A, 0x66D8CB, 0xCAF9DF, 0x117D88, 0x091535],
        [0x1B103F, 0x7851CE, 0xEDABF8, 0xFFEBDD, 0x8348BF, 0x171033]
    ]
    static func color(_ rgb: Int, _ opacity: Double = 1) -> CGColor {
        CGColor(red: Double(rgb >> 16) / 255, green: Double((rgb >> 8) & 255) / 255,
                blue: Double(rgb & 255) / 255, alpha: opacity)
    }
    static func draw(_ canvas: CGContext, theme: Int, phase: Double) {
        let p = themes[theme]
        func wash(_ colors: [CGColor], _ start: CGPoint, _ end: CGPoint) {
            guard let g = CGGradient(colorsSpace: space, colors: colors as CFArray, locations: nil) else { return }
            canvas.drawLinearGradient(g, start: start, end: end, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
        wash([color(p[0]), color(p[1]), color(p[2]), color(p[3])], CGPoint(x: 0, y: 1110), CGPoint(x: 240, y: 320))
        let center = CGPoint(x: [1260.0, 640, 990][theme] + 16 * cos(phase), y: 600 + 20 * sin(phase))
        if let glow = CGGradient(colorsSpace: space, colors: [color(p[3], 0.75), color(p[2], 0)] as CFArray, locations: nil) {
            canvas.drawRadialGradient(glow, startCenter: center, startRadius: 50, endCenter: center, endRadius: 740, options: [])
        }
        for i in 1...420 {
            let t = Double(i)
            let x = (sin(t * 732.9) + 1) * 965 + 5 * sin(phase + t)
            let y = (cos(t * 316.7) + 1) * 333 + 480
            let r = 0.5 + pow(sin(t * 9), 8) * 2.4
            canvas.setFillColor(color(0xFFFFFF, (0.36 + 0.27 * cos(phase * 2 + t)) * ((y - 470) / 690)))
            canvas.fillEllipse(in: CGRect(x: x, y: y, width: r, height: r))
        }
        canvas.saveGState()
        let radius = [130.0, 86, 192][theme]
        canvas.addEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
        canvas.clip()
        wash([color(0xFFF9E5), color(p[3], 0.28)], CGPoint(x: 0, y: center.y + radius), CGPoint(x: 0, y: center.y - radius))
        canvas.restoreGState()
        for layer in 0..<9 {
            let d = Double(layer)
            let h = 510 - d * 66
            canvas.saveGState()
            canvas.move(to: .zero)
            for x in stride(from: 0, through: 1920, by: 2) {
                let u = Double(x) / 1920
                let a = d * 0.86 + Double(theme) * 3.2
                let v = u * 6.28 + 0.28 * sin(phase + a) + a
                var y = h + (74 + 9 * d) * sin(v) + 55 * cos(v * 1.7 + a + 0.22 * cos(phase))
                if theme == 1 {
                    y += 34 * sin(5 * v + d) + 10 * sin(19 * v) + 4 * cos(53 * v)
                } else if theme == 2 {
                    y += 112 * sin(u * 9 + phase + a * 0.38)
                }
                canvas.addLine(to: CGPoint(x: Double(x), y: y))
            }
            canvas.addLine(to: CGPoint(x: 1920, y: 0))
            canvas.closePath()
            canvas.clip()
            wash([color(p[4], 0.52), color(p[5], 0.95)], CGPoint(x: 0, y: h + 170), CGPoint(x: 0, y: h - 165))
            wash([color(p[3], 0.18), color(p[4], 0), color(p[5], 0.54)], CGPoint(x: 1780, y: 700), CGPoint(x: 60, y: 50))
            canvas.restoreGState()
        }
    }

    static func frame(_ theme: Int, _ index: Int) throws -> CVReadOnlyPixelBuffer {
        var buffer: CVPixelBuffer?
        CVPixelBufferCreate(nil, 1920 * factor, 1080 * factor, kCVPixelFormatType_32BGRA, nil, &buffer)
        guard let buffer else { throw CocoaError(.fileWriteUnknown) }
        CVPixelBufferLockBaseAddress(buffer, [])
        guard let ctx = CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: 1920 * factor, height: 1080 * factor, bitsPerComponent: 8,
                                  bytesPerRow: CVPixelBufferGetBytesPerRow(buffer), space: space,
                                  bitmapInfo: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.noneSkipFirst.rawValue) else {
            throw CocoaError(.fileWriteUnknown)
        }
        ctx.scaleBy(x: CGFloat(factor), y: CGFloat(factor))
        draw(ctx, theme: theme, phase: 2 * .pi * Double(index) / (benchmark ? 120 : 240))
        CVPixelBufferUnlockBaseAddress(buffer, [])
        return CVReadOnlyPixelBuffer(unsafeBuffer: buffer)
    }

    static func main() async throws {
        let root = URL(filePath: benchmark ? ".build/4K" : "Luma/Samples", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        for (theme, name) in ["Solstice", "Glacier", "Violet Tide"].enumerated() {
            if benchmark && theme > 0 { break }
            let url = root.appending(path: name + ".mov")
            let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
            let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
                AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 1920 * factor, AVVideoHeightKey: 1080 * factor,
                AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 2_200_000 * factor * factor]
            ])
            let receiver = writer.inputPixelBufferReceiver(for: input, pixelBufferAttributes: nil)
            try writer.start()
            writer.startSession(atSourceTime: .zero)
            for i in 0..<(benchmark ? 120 : 240) {
                try await receiver.append(frame(theme, i), with: CMTime(value: Int64(i), timescale: 24))
            }
            receiver.finish()
            await writer.finishWriting()
            if let error = writer.error { throw error }
            print(name)
        }
    }
}

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// Draw the same vector mark at each macOS icon scale.
let folder = URL(filePath: "Luma/Assets.xcassets/AppIcon.appiconset")
let manifest = folder.appending(path: "Contents.json")
var catalog = try JSONSerialization.jsonObject(with: Data(contentsOf: manifest)) as? [String: Any] ?? [:]
var images = catalog["images"] as? [[String: String]] ?? []
let rgb = CGColorSpaceCreateDeviceRGB()
func shade(_ code: Int) -> CGColor {
    CGColor(red: CGFloat(code >> 16) / 255, green: CGFloat((code >> 8) & 255) / 255,
            blue: CGFloat(code & 255) / 255, alpha: 1)
}
for i in images.indices {
    let size = Int(images[i]["size"]?.split(separator: "x").first ?? "0") ?? 0
    let scale = images[i]["scale"] == "2x" ? 2 : 1
    let pixels = size * scale
    let filename = "Luma-\(size)@\(scale)x.png"
    images[i]["filename"] = filename
    guard let c = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8,
                            bytesPerRow: pixels * 4, space: rgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { throw CocoaError(.fileWriteUnknown) }
    c.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
    let outline = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824),
                         cornerWidth: 188, cornerHeight: 188, transform: nil)
    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: -14), blur: 27, color: CGColor(gray: 0, alpha: 0.23))
    c.addPath(outline)
    c.fillPath()
    c.restoreGState()
    c.addPath(outline)
    c.clip()
    func gradient(_ colors: [Int], from: CGPoint, to: CGPoint) {
        guard let wash = CGGradient(colorsSpace: rgb, colors: colors.map(shade) as CFArray, locations: nil) else { return }
        c.drawLinearGradient(wash, start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }
    gradient([0x19133C, 0x72296B, 0xF25967, 0xFFC583], from: CGPoint(x: 180, y: 940), to: CGPoint(x: 640, y: 340))
    c.saveGState()
    c.addEllipse(in: CGRect(x: 306, y: 340, width: 412, height: 412))
    c.clip()
    gradient([0xFFFFF2, 0xFFDF8F, 0xF88659], from: CGPoint(x: 480, y: 750), to: CGPoint(x: 500, y: 340))
    c.restoreGState()
    for n in 0...2 {
        c.saveGState()
        let dy = Double(n) * 95
        c.move(to: CGPoint(x: 0, y: 595 - dy))
        c.addCurve(to: CGPoint(x: 1024, y: 500 - dy),
                   control1: CGPoint(x: 380, y: 720 - 2.4 * dy),
                   control2: CGPoint(x: 550, y: 180 + dy * 0.8))
        c.addLine(to: CGPoint(x: 1024, y: 0))
        c.addLine(to: .zero)
        c.clip()
        gradient([[0xEF627A, 0x992080], [0x9C3ABB, 0x4B287D], [0x381966, 0x100D3D]][n],
                 from: CGPoint(x: 120, y: 510), to: CGPoint(x: 780, y: 170))
        c.restoreGState()
    }
    guard let destination = CGImageDestinationCreateWithURL(folder.appending(path: filename) as CFURL, UTType.png.identifier as CFString, 1, nil),
          let image = c.makeImage() else { throw CocoaError(.fileWriteUnknown) }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
}
catalog["images"] = images
try JSONSerialization.data(withJSONObject: catalog, options: [.prettyPrinted, .sortedKeys]).write(to: manifest)

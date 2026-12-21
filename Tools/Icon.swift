import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// Run from the repository root. Both targets use the same macOS icon set.
struct IconSet: Decodable {
    struct Slot: Decodable {
        let filename: String
        let size: String
        let scale: String
    }

    let images: [Slot]
}

let folder = URL(filePath: "Luma/Assets.xcassets/AppIcon.appiconset")
let manifest = try Data(contentsOf: folder.appending(path: "Contents.json"))
let catalog = try JSONDecoder().decode(IconSet.self, from: manifest)
let artworkURL = URL(filePath: "Tools/Artwork/Luma.png")
guard let source = CGImageSourceCreateWithURL(artworkURL as CFURL, nil),
      let artwork = CGImageSourceCreateImageAtIndex(source, 0, nil),
      artwork.width == artwork.height, artwork.width >= 1024,
      let rgb = CGColorSpace(name: CGColorSpace.sRGB) else {
    throw CocoaError(.fileReadCorruptFile)
}

func canvas(_ pixels: Int) throws -> CGContext {
    guard let context = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8,
                                  bytesPerRow: pixels * 4, space: rgb,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
        throw CocoaError(.fileWriteUnknown)
    }
    context.interpolationQuality = .high
    return context
}

// Render the existing macOS tile and shadow once so they scale with the artwork.
let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
let outline = CGPath(roundedRect: tile, cornerWidth: 188, cornerHeight: 188, transform: nil)
let master = try canvas(1024)
master.saveGState()
master.setShadow(offset: CGSize(width: 0, height: -14), blur: 27, color: CGColor(gray: 0, alpha: 0.23))
master.addPath(outline)
master.fillPath()
master.restoreGState()
master.addPath(outline)
master.clip()
master.draw(artwork, in: tile)
guard let icon = master.makeImage() else { throw CocoaError(.fileWriteUnknown) }

for slot in catalog.images {
    guard let points = Int(slot.size.split(separator: "x").first ?? ""),
          slot.size == "\(points)x\(points)", ["1x", "2x"].contains(slot.scale),
          slot.filename == "Luma-\(points)@\(slot.scale).png" else {
        throw CocoaError(.fileReadCorruptFile)
    }
    let pixels = points * (slot.scale == "2x" ? 2 : 1)
    let context = try canvas(pixels)
    context.draw(icon, in: CGRect(x: 0, y: 0, width: pixels, height: pixels))
    let png = NSMutableData()
    guard let image = context.makeImage(),
          let destination = CGImageDestinationCreateWithData(png, UTType.png.identifier as CFString, 1, nil)
    else { throw CocoaError(.fileWriteUnknown) }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
    try (png as Data).write(to: folder.appending(path: slot.filename), options: .atomic)
}

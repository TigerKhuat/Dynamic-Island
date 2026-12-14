import Foundation
import ImageIO

// CGImage is immutable and can safely move from the decoding task to AppKit.
struct DecodedArtwork: @unchecked Sendable {
    let image: CGImage
    let tint: ArtworkTint
}

enum ArtworkDecoder {
    static func decode(_ data: Data) -> DecodedArtwork? {
        guard data.count <= 8 * 1_024 * 1_024,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceThumbnailMaxPixelSize: 256,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceShouldCacheImmediately: true
              ] as CFDictionary) else { return nil }
        return DecodedArtwork(image: image, tint: ArtworkPalette.tint(from: image))
    }
}

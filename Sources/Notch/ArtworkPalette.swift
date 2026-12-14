import AppKit
import CoreGraphics

struct ArtworkTint: Equatable, Sendable {
    let red: Double
    let green: Double
    let blue: Double

    static let fallback = ArtworkTint(red: 0.84, green: 0.86, blue: 0.90)
    var nsColor: NSColor { NSColor(srgbRed: red, green: green, blue: blue, alpha: 1) }
    var luminance: Double {
        func linear(_ value: Double) -> Double { value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    /// Preserve the cover's hue while making dark colors readable on the black island.
    func readableOnBlack() -> ArtworkTint {
        guard luminance < 0.24 else { return self }
        var low = 0.0, high = 1.0
        for _ in 0..<16 {
            let amount = (low + high) / 2
            let mixed = mixingWhite(amount)
            if mixed.luminance < 0.24 { low = amount } else { high = amount }
        }
        return mixingWhite(high)
    }

    private func mixingWhite(_ amount: Double) -> ArtworkTint {
        ArtworkTint(red: red + (1 - red) * amount, green: green + (1 - green) * amount, blue: blue + (1 - blue) * amount)
    }
}

enum ArtworkPalette {
    private struct Bucket {
        var weight = 0.0
        var red = 0.0
        var green = 0.0
        var blue = 0.0
    }

    /// A small sRGB thumbnail keeps extraction bounded and independent of the source image's profile/size.
    static func tint(from image: CGImage) -> ArtworkTint {
        let side = 48
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let rendered = pixels.withUnsafeMutableBytes { bytes -> Bool in
            guard let context = CGContext(data: bytes.baseAddress, width: side, height: side,
                                          bitsPerComponent: 8, bytesPerRow: side * 4,
                                          space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                          bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.interpolationQuality = .low
            context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard rendered else { return .fallback }
        var buckets: [Int: Bucket] = [:]
        var neutral = Bucket()
        for index in stride(from: 0, to: pixels.count, by: 4) {
            let alpha = Double(pixels[index + 3]) / 255
            guard alpha >= 0.5 else { continue }
            let red = min(1, Double(pixels[index]) / 255 / alpha)
            let green = min(1, Double(pixels[index + 1]) / 255 / alpha)
            let blue = min(1, Double(pixels[index + 2]) / 255 / alpha)
            let value = max(red, green, blue), minimum = min(red, green, blue)
            guard value > 0.10 else { continue }
            let delta = value - minimum, saturation = delta / value
            neutral.weight += alpha
            neutral.red += red * alpha; neutral.green += green * alpha; neutral.blue += blue * alpha
            // Ignore white borders and black backgrounds when a colored region exists.
            guard saturation >= 0.18 else { continue }
            var hue: Double
            if value == red { hue = ((green - blue) / delta).truncatingRemainder(dividingBy: 6) }
            else if value == green { hue = (blue - red) / delta + 2 }
            else { hue = (red - green) / delta + 4 }
            hue = (hue / 6 + 1).truncatingRemainder(dividingBy: 1)
            let key = min(23, Int(hue * 24)) * 9 + min(2, Int(saturation * 3)) * 3 + min(2, Int(value * 3))
            let weight = alpha * (0.5 + 0.5 * saturation)
            var bucket = buckets[key, default: Bucket()]
            bucket.weight += weight
            bucket.red += red * weight; bucket.green += green * weight; bucket.blue += blue * weight
            buckets[key] = bucket
        }
        // Stable tie-breaking prevents flicker when two color regions have equal coverage.
        let dominant = buckets.sorted { $0.value.weight == $1.value.weight ? $0.key < $1.key : $0.value.weight > $1.value.weight }.first?.value
        let chosen = dominant ?? neutral
        guard chosen.weight > 0 else { return .fallback }
        return ArtworkTint(red: chosen.red / chosen.weight, green: chosen.green / chosen.weight,
                           blue: chosen.blue / chosen.weight).readableOnBlack()
    }
}

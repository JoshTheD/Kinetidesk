import Foundation
import CoreGraphics
import ImageIO
import AVFoundation

/// Fast on-device dominant color extractor & perceptual color-distance matcher.
/// Enables searching wallpapers by color ("or close to it"), exact #RRGGBB hex, or color names.
enum ColorPaletteExtractor {
    private static let namedColorHexes: [String: String] = [
        "red": "#E63946", "crimson": "#C1121F", "rose": "#F472B6", "pink": "#FF5E99",
        "orange": "#FE8019", "coral": "#FF6B6B", "amber": "#F59E0B", "warm": "#F59E0B",
        "yellow": "#FACC15", "gold": "#FABD2F", "cream": "#F5F0E6",
        "green": "#22C55E", "emerald": "#10B981", "mint": "#6EE7B7", "lime": "#A3E635", "sage": "#84A98C",
        "teal": "#14B8A6", "aqua": "#2DD4BF", "cyan": "#00D4FF", "ice": "#89DCEB", "cool": "#38BDF8",
        "blue": "#3B82F6", "sky": "#60A5FA", "navy": "#1E3A8A", "indigo": "#6366F1",
        "purple": "#9333EA", "violet": "#7C3AED", "lavender": "#CBA6F7", "magenta": "#D946EF",
        "brown": "#8B5A2B", "black": "#0B0E14", "dark": "#111620", "charcoal": "#282828",
        "gray": "#6B7280", "grey": "#6B7280", "slate": "#475569", "white": "#F5F7FA", "light": "#EFF1F5",
        "pastel": "#E9D5FF", "neon": "#00F5D4"
    ]

    static func resolveQueryHex(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !trimmed.isEmpty else { return nil }
        if let named = namedColorHexes[trimmed] { return named }
        if let hex = CustomThemePalette.normalizeHex(trimmed) { return hex }
        return nil
    }

    static func extract(from url: URL, maxColors: Int = 5) -> [String] {
        let ext = url.pathExtension.lowercased()
        let cg: CGImage?
        if ["mp4", "mov", "m4v", "webm"].contains(ext) {
            cg = firstVideoFrame(from: url)
        } else {
            cg = firstImageFrame(from: url)
        }
        guard let image = cg else { return [] }
        return extract(from: image, maxColors: maxColors)
    }

    static func firstImageFrame(from url: URL) -> CGImage? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 128
        ]
        return CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary)
            ?? CGImageSourceCreateImageAtIndex(src, 0, nil)
    }

    static func firstVideoFrame(from url: URL, at seconds: Double = 0.5) -> CGImage? {
        let asset = AVURLAsset(url: url)
        let gen = AVAssetImageGenerator(asset: asset)
        gen.appliesPreferredTrackTransform = true
        gen.maximumSize = CGSize(width: 256, height: 256)
        let time = CMTime(seconds: seconds, preferredTimescale: 600)
        return (try? gen.copyCGImage(at: time, actualTime: nil))
            ?? (try? gen.copyCGImage(at: .zero, actualTime: nil))
    }

    /// Quantizes pixels into coarse RGB buckets and returns up to `maxColors` perceptually distinct hexes.
    static func extract(from cgImage: CGImage, maxColors: Int = 5) -> [String] {
        let w = 64, h = 48
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: &pixels, width: w, height: h, bitsPerComponent: 8,
            bytesPerRow: w * 4, space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return []
        }
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: w, height: h))

        struct Bucket {
            var rSum: Double = 0
            var gSum: Double = 0
            var bSum: Double = 0
            var weight: Double = 0
        }

        var buckets: [Int: Bucket] = [:]
        for i in stride(from: 0, to: pixels.count, by: 4) {
            if pixels[i + 3] < 32 { continue }
            let r = Int(pixels[i]), g = Int(pixels[i + 1]), b = Int(pixels[i + 2])
            // 16 levels per channel (4-bit quantized) groups near-identical hues smoothly
            let key = ((r >> 4) << 8) | ((g >> 4) << 4) | (b >> 4)
            let mx = Double(max(r, g, b))
            let mn = Double(min(r, g, b))
            let sat = mx > 0 ? (mx - mn) / mx : 0
            // Slight boost for vibrant accents so palettes aren't dominated solely by dark sky
            let wgt = 1.0 + sat * 1.4
            var entry = buckets[key] ?? Bucket()
            entry.rSum += Double(r) * wgt
            entry.gSum += Double(g) * wgt
            entry.bSum += Double(b) * wgt
            entry.weight += wgt
            buckets[key] = entry
        }

        let sorted = buckets.values
            .filter { $0.weight > 0 }
            .sorted { $0.weight > $1.weight }

        var chosen: [(r: Double, g: Double, b: Double)] = []
        for bkt in sorted {
            let r = bkt.rSum / bkt.weight
            let g = bkt.gSum / bkt.weight
            let b = bkt.bSum / bkt.weight
            let tooClose = chosen.contains { colorDistance(r, g, b, $0.r, $0.g, $0.b) < 42.0 }
            if !tooClose {
                chosen.append((r, g, b))
                if chosen.count >= maxColors { break }
            }
        }

        return chosen.map {
            String(format: "#%02X%02X%02X",
                   Int(round(max(0, min(255, $0.r)))),
                   Int(round(max(0, min(255, $0.g)))),
                   Int(round(max(0, min(255, $0.b)))))
        }
    }

    /// Weighted RGB perceptual distance (0 = identical, ~442 = opposite).
    static func colorDistance(
        _ r1: Double, _ g1: Double, _ b1: Double,
        _ r2: Double, _ g2: Double, _ b2: Double
    ) -> Double {
        let rMean = (r1 + r2) * 0.5
        let dr = r1 - r2
        let dg = g1 - g2
        let db = b1 - b2
        return sqrt(((2.0 + rMean / 256.0) * dr * dr) + (4.0 * dg * dg) + ((2.0 + (255.0 - rMean) / 256.0) * db * db))
    }

    static func distance(hexA: String, hexB: String) -> Double {
        let (r1, g1, b1) = CustomThemePalette.rgb(hex: hexA)
        let (r2, g2, b2) = CustomThemePalette.rgb(hex: hexB)
        return colorDistance(r1 * 255.0, g1 * 255.0, b1 * 255.0, r2 * 255.0, g2 * 255.0, b2 * 255.0)
    }

    /// Returns true if any color in `palette` is within `tolerance` (default 145 = "close") of `targetHex`.
    static func matches(targetHex: String, palette: [String], tolerance: Double = 145.0) -> Bool {
        guard !palette.isEmpty else { return false }
        return palette.contains { distance(hexA: targetHex, hexB: $0) <= tolerance }
    }

    static func closestDistance(targetHex: String, palette: [String]) -> Double {
        palette.map { distance(hexA: targetHex, hexB: $0) }.min() ?? .infinity
    }
}

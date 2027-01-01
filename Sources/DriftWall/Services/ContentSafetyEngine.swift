import Foundation
import CoreGraphics
import ImageIO
import AVFoundation

enum AgeRating: String, Codable, CaseIterable, Identifiable {
    case everyone = "everyone"
    case mature18 = "18+"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .everyone: return "All Ages"
        case .mature18: return "18+"
        }
    }

    var fullLabel: String {
        switch self {
        case .everyone: return "All Ages (SFW)"
        case .mature18: return "18+ (Mature)"
        }
    }
}

enum AgeRatingFilter: String, CaseIterable, Identifiable {
    case safe
    case all
    case matureOnly

    var id: String { rawValue }

    var label: String {
        switch self {
        case .safe: return "All Ages"
        case .all: return "All Ratings"
        case .matureOnly: return "18+ Only"
        }
    }
}

struct ContentSafetyResult: Equatable {
    let isFlagged: Bool
    let suggestedRating: AgeRating
    let score: Double
    let skinRatio: Double
    let flaggedFrameCount: Int
    let totalFramesScanned: Int
    let reasons: [String]

    static let clean = ContentSafetyResult(
        isFlagged: false,
        suggestedRating: .everyone,
        score: 0,
        skinRatio: 0,
        flaggedFrameCount: 0,
        totalFramesScanned: 0,
        reasons: []
    )
}

/// On-device heuristic content screener checking sampled image/GIF frames (YCbCr skin-tone
/// concentration) and submission metadata (word-boundary explicit keywords).
/// Note: Heuristic screening helps catch potentially explicit uploads but is not a replacement
/// for human review — flagged items can always be submitted for admin approval.
enum ContentSafetyEngine {
    private static let explicitTerms: [String] = [
        "nsfw", "r18", "r-18", "nude", "nudes", "nudity", "naked",
        "porn", "porno", "pornography", "hentai", "xxx", "erotic", "erotica",
        "explicit", "lewd", "ecchi", "fetish", "boobs", "breasts", "nipple",
        "nipples", "genital", "genitals", "lingerie", "boudoir", "onlyfans",
        "sex", "sexual", "sexy", "adult-only", "mature18", "uncensored", "topless"
    ]

    /// Async wrapper running frame sampling off the main thread.
    static func scan(
        fileURL: URL?,
        title: String,
        description: String,
        tags: [String]
    ) async -> ContentSafetyResult {
        await Task.detached(priority: .userInitiated) {
            scanSync(fileURL: fileURL, title: title, description: description, tags: tags)
        }.value
    }

    static func scanSync(
        fileURL: URL?,
        title: String,
        description: String,
        tags: [String]
    ) -> ContentSafetyResult {
        var reasons: [String] = []
        var score: Double = 0

        // 1. Metadata word-boundary scan
        let joinedText = ([title, description] + tags).joined(separator: " ").lowercased()
        let matchedTerms = detectExplicitTerms(in: joinedText)
        if !matchedTerms.isEmpty {
            reasons.append("Potential explicit/18+ keywords detected in details (\(matchedTerms.prefix(3).joined(separator: ", ")))")
            score = max(score, 0.78)
        }
        if joinedText.contains("18+") {
            reasons.append("Metadata explicitly references 18+ content")
            score = max(score, 0.85)
        }

        // 2. Visual frame scan (up to 8 evenly spaced frames for GIFs, 1 for static images)
        var maxCenterSkin = 0.0
        var avgSkin = 0.0
        var flaggedFrames = 0
        var scannedCount = 0

        if let url = fileURL {
            let ext = url.pathExtension.lowercased()
            let sampleFrames: [CGImage]
            if ["mp4", "mov", "m4v", "webm"].contains(ext) {
                sampleFrames = sampleVideoFrames(from: url, maxSamples: 6)
            } else {
                sampleFrames = sampleImageFrames(from: url, maxSamples: 8)
            }

            var skinSum = 0.0
            for cg in sampleFrames {
                let metrics = measureSkinTone(in: cg)
                scannedCount += 1
                skinSum += metrics.overallRatio
                maxCenterSkin = max(maxCenterSkin, metrics.centerRatio)
                if metrics.centerRatio >= 0.42 || metrics.overallRatio >= 0.36 {
                    flaggedFrames += 1
                }
            }

            if scannedCount > 0 {
                avgSkin = skinSum / Double(scannedCount)
                let frameFraction = Double(flaggedFrames) / Double(scannedCount)
                if frameFraction >= 0.40 || maxCenterSkin >= 0.56 {
                    let pct = Int(round(max(avgSkin, maxCenterSkin) * 100))
                    reasons.append("High skin-tone visual concentration detected in \(flaggedFrames)/\(scannedCount) frame(s) (up to \(pct)%)")
                    score = max(score, min(0.95, 0.45 + max(avgSkin, maxCenterSkin) * 0.6))
                }
            }
        }

        let isFlagged = !reasons.isEmpty
        return ContentSafetyResult(
            isFlagged: isFlagged,
            suggestedRating: isFlagged ? .mature18 : .everyone,
            score: score,
            skinRatio: max(avgSkin, maxCenterSkin),
            flaggedFrameCount: flaggedFrames,
            totalFramesScanned: scannedCount,
            reasons: reasons
        )
    }

    private static func sampleImageFrames(from url: URL, maxSamples: Int) -> [CGImage] {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return [] }
        let count = max(1, CGImageSourceGetCount(src))
        let samples = min(count, maxSamples)
        var indices: [Int] = []
        if samples == 1 {
            indices = [0]
        } else {
            for i in 0..<samples {
                let idx = Int(round(Double(i) * Double(count - 1) / Double(samples - 1)))
                if indices.last != idx { indices.append(idx) }
            }
        }
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 128
        ]
        return indices.compactMap { idx in
            CGImageSourceCreateThumbnailAtIndex(src, idx, opts as CFDictionary)
                ?? CGImageSourceCreateImageAtIndex(src, idx, nil)
        }
    }

    private static func sampleVideoFrames(from url: URL, maxSamples: Int) -> [CGImage] {
        let asset = AVURLAsset(url: url)
        let durationSec = max(0.5, CMTimeGetSeconds(asset.duration))
        let gen = AVAssetImageGenerator(asset: asset)
        gen.appliesPreferredTrackTransform = true
        gen.maximumSize = CGSize(width: 192, height: 192)
        var frames: [CGImage] = []
        for i in 0..<maxSamples {
            let t = durationSec * (Double(i) + 0.5) / Double(maxSamples)
            if let cg = try? gen.copyCGImage(at: CMTime(seconds: t, preferredTimescale: 600), actualTime: nil) {
                frames.append(cg)
            }
        }
        return frames
    }

    static func detectExplicitTerms(in lowerText: String) -> [String] {
        var hits: [String] = []
        for term in explicitTerms {
            let escaped = NSRegularExpression.escapedPattern(for: term)
            let pattern = "(?<![a-z0-9])\(escaped)(?![a-z0-9])"
            if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) {
                let range = NSRange(lowerText.startIndex..<lowerText.endIndex, in: lowerText)
                if regex.firstMatch(in: lowerText, range: range) != nil {
                    hits.append(term)
                }
            }
        }
        return hits
    }

    /// Computes skin-tone pixel coverage in YCbCr color space (overall and center-weighted region)
    /// while ignoring low-saturation grays/whites/blacks and heavily dim backgrounds.
    static func measureSkinTone(in cgImage: CGImage) -> (overallRatio: Double, centerRatio: Double) {
        let w = 96
        let h = 64
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: &pixels,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: w * 4,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return (0, 0)
        }
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: w, height: h))

        let cx0 = w / 5, cx1 = w - w / 5
        let cy0 = h / 5, cy1 = h - h / 5
        var totalPixels = 0
        var skinPixels = 0
        var centerTotal = 0
        var centerSkin = 0

        for y in 0..<h {
            for x in 0..<w {
                let i = (y * w + x) * 4
                let a = pixels[i + 3]
                if a < 20 { continue }
                let r = Double(pixels[i])
                let g = Double(pixels[i + 1])
                let b = Double(pixels[i + 2])

                // Exclude very low saturation neutral tones (walls, fog, sepia shadows)
                let maxC = max(r, g, b)
                let minC = min(r, g, b)
                let sat = maxC > 0 ? (maxC - minC) / maxC : 0

                let yVal = 0.299 * r + 0.587 * g + 0.114 * b
                let cb = 128.0 - 0.168736 * r - 0.331264 * g + 0.5 * b
                let cr = 128.0 + 0.5 * r - 0.418688 * g - 0.081312 * b

                let isSkin = yVal >= 58 && yVal <= 238 &&
                    sat >= 0.18 && sat <= 0.78 &&
                    cb >= 77 && cb <= 127 &&
                    cr >= 133 && cr <= 173 &&
                    r > g && r > b

                totalPixels += 1
                if isSkin { skinPixels += 1 }
                if x >= cx0 && x <= cx1 && y >= cy0 && y <= cy1 {
                    centerTotal += 1
                    if isSkin { centerSkin += 1 }
                }
            }
        }

        let overall = totalPixels > 0 ? Double(skinPixels) / Double(totalPixels) : 0
        let center = centerTotal > 0 ? Double(centerSkin) / Double(centerTotal) : 0
        return (overall, center)
    }
}

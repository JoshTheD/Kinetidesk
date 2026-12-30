import Foundation
import ImageIO
import CoreGraphics

struct GIFMetadata {
    let width: Int
    let height: Int
    let frameCount: Int
    let fileSizeBytes: Int64
}

struct DecodedGIF {
    let frames: [CGImage]
    let delays: [Double]
    let totalDuration: Double
    let width: Int
    let height: Int
}

final class GIFDecoder {
    static let shared = GIFDecoder()

    private let cache = NSCache<NSURL, BoxedGIF>()
    private let decodeQueue = DispatchQueue(label: "com.driftwall.gifdecoder", qos: .userInitiated)

    private final class BoxedGIF: NSObject {
        let value: DecodedGIF
        init(_ value: DecodedGIF) { self.value = value }
    }

    private init() {
        cache.countLimit = 6
        cache.totalCostLimit = 140 * 1024 * 1024 // ~140 MB decoded cache ceiling
    }

    func metadata(for url: URL) -> GIFMetadata? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let count = CGImageSourceGetCount(source)
        let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        let width = (props?[kCGImagePropertyPixelWidth] as? Int) ?? 0
        let height = (props?[kCGImagePropertyPixelHeight] as? Int) ?? 0
        let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
        let size = (attrs?[.size] as? Int64) ?? 0
        return GIFMetadata(width: width, height: height, frameCount: count, fileSizeBytes: size)
    }

    func firstFrame(for url: URL, maxPixelSize: Int = 560) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
            ?? CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    func load(url: URL, completion: @escaping (DecodedGIF?) -> Void) {
        let key = url as NSURL
        if let cached = cache.object(forKey: key) {
            completion(cached.value)
            return
        }

        decodeQueue.async { [weak self] in
            let decoded = Self.decodeSync(url: url)
            if let decoded = decoded, let self = self {
                let estimatedCost = decoded.frames.count * decoded.width * decoded.height * 4
                self.cache.setObject(BoxedGIF(decoded), forKey: key, cost: min(estimatedCost, 120 * 1024 * 1024))
            }
            DispatchQueue.main.async {
                completion(decoded)
            }
        }
    }

    private static func decodeSync(url: URL) -> DecodedGIF? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let count = CGImageSourceGetCount(source)
        guard count > 0 else { return nil }

        // Guard against huge 500-frame GIFs exhausting RAM: subsample gracefully if > 180 frames.
        let stride = count > 180 ? max(1, count / 160) : 1
        let maxDim: Int = count > 90 ? 1280 : 1920

        var frames: [CGImage] = []
        var delays: [Double] = []
        var w = 0
        var h = 0

        let frameOptions: [CFString: Any] = [
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceShouldAllowFloat: false,
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxDim
        ]

        var i = 0
        while i < count {
            let img: CGImage?
            if count > 1 {
                img = CGImageSourceCreateThumbnailAtIndex(source, i, frameOptions as CFDictionary)
                    ?? CGImageSourceCreateImageAtIndex(source, i, nil)
            } else {
                img = CGImageSourceCreateImageAtIndex(source, 0, nil)
            }

            if let image = img {
                if w == 0 {
                    w = image.width
                    h = image.height
                }
                frames.append(image)

                var combinedDelay = 0.0
                for j in i..<min(i + stride, count) {
                    combinedDelay += Self.frameDelay(source: source, index: j)
                }
                delays.append(max(0.02, combinedDelay))
            }
            i += stride
        }

        guard !frames.isEmpty else { return nil }
        let total = delays.reduce(0, +)
        return DecodedGIF(frames: frames, delays: delays, totalDuration: total, width: w, height: h)
    }

    private static func frameDelay(source: CGImageSource, index: Int) -> Double {
        let defaultDelay = 0.08
        guard let props = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any],
              let gifDict = props[kCGImagePropertyGIFDictionary] as? [CFString: Any] else {
            return defaultDelay
        }
        let unclamped = gifDict[kCGImagePropertyGIFUnclampedDelayTime] as? Double
        let clamped = gifDict[kCGImagePropertyGIFDelayTime] as? Double
        let value = (unclamped != nil && unclamped! > 0.001) ? unclamped! : (clamped ?? defaultDelay)
        return value < 0.02 ? 0.08 : value
    }
}

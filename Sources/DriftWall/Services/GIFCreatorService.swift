import Foundation
import AppKit
import CoreGraphics
import CoreImage
import ImageIO
import UniformTypeIdentifiers

enum GIFEffectPreset: String, CaseIterable, Identifiable {
    case kenBurns
    case pulse
    case parallax
    case shimmer
    case particles
    case rain
    case slideshow

    var id: String { rawValue }

    var label: String {
        switch self {
        case .kenBurns: return "Ken Burns Drift"
        case .pulse: return "Breathing Pulse"
        case .parallax: return "Float Drift"
        case .shimmer: return "Color Shimmer"
        case .particles: return "Floating Bokeh"
        case .rain: return "Soft Rain"
        case .slideshow: return "Cross-Fade Loop"
        }
    }

    var icon: String {
        switch self {
        case .kenBurns: return "camera.metering.center.weighted"
        case .pulse: return "circle.circle"
        case .parallax: return "move.3d"
        case .shimmer: return "sparkles"
        case .particles: return "aqi.medium"
        case .rain: return "cloud.rain"
        case .slideshow: return "square.stack.3d.forward.dottedline"
        }
    }

    var subtitle: String {
        switch self {
        case .kenBurns: return "Gentle cinematic zoom & pan loop"
        case .pulse: return "Subtle rhythmic breathing scale"
        case .parallax: return "Smooth floating drift in all directions"
        case .shimmer: return "Ambient hue/color glow wave"
        case .particles: return "Drifting glowing dust & bokeh orbs"
        case .rain: return "Soft atmospheric rain streaks"
        case .slideshow: return "Smooth fade between multiple images"
        }
    }
}

enum StudioResolution: String, CaseIterable, Identifiable {
    case compact
    case hd
    case wide

    var id: String { rawValue }

    var label: String {
        switch self {
        case .compact: return "640 × 400"
        case .hd: return "800 × 500"
        case .wide: return "960 × 600"
        }
    }

    var width: Int {
        switch self {
        case .compact: return 640
        case .hd: return 800
        case .wide: return 960
        }
    }

    var height: Int {
        switch self {
        case .compact: return 400
        case .hd: return 500
        case .wide: return 600
        }
    }
}

struct GIFStudioConfig {
    var effect: GIFEffectPreset = .kenBurns
    var resolution: StudioResolution = .compact
    var fps: Int = 15
    var durationSeconds: Double = 3.0
    var intensity: Double = 0.55
    var overlayDensity: Double = 0.55
    var brightness: Double = 0.0
    var contrast: Double = 1.0
    var saturation: Double = 1.0
    var vignette: Double = 0.2
    var tintHex: String = "#00D4FF"
    var tintStrength: Double = 0.0
}

enum GIFCreatorService {
    private static let sharedCIContext = CIContext(options: [.useSoftwareRenderer: false])
    private static let colorSpace = CGColorSpaceCreateDeviceRGB()

    private struct ParticleSeed {
        let x: Double
        let y: Double
        let r: Double
        let drift: Double
        let phase: Double
        let alpha: Double
        let colIndex: Int
    }

    static func renderFrame(
        images: [CGImage],
        progress u: Double,
        width: Int,
        height: Int,
        config: GIFStudioConfig
    ) -> CGImage? {
        guard !images.isEmpty else { return nil }
        let w = CGFloat(width)
        let h = CGFloat(height)
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        ctx.interpolationQuality = .high
        ctx.setFillColor(CGColor(red: 0.03, green: 0.04, blue: 0.07, alpha: 1.0))
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))

        let phase = u * Double.pi * 2.0
        let k = config.intensity

        // Choose active image(s)
        if config.effect == .slideshow && images.count > 1 {
            let scaled = u * Double(images.count)
            let idxA = Int(floor(scaled)) % images.count
            let idxB = (idxA + 1) % images.count
            let local = scaled - floor(scaled)
            let blend = local > 0.65 ? (local - 0.65) / 0.35 : 0.0
            let smooth = blend * blend * (3.0 - 2.0 * blend)

            drawAspectFill(ctx: ctx, image: images[idxA], w: w, h: h, zoom: 1.0 + 0.04 * k * local, offsetX: 0, offsetY: 0, alpha: 1.0)
            if smooth > 0.001 {
                drawAspectFill(ctx: ctx, image: images[idxB], w: w, h: h, zoom: 1.0 + 0.04 * k * (1.0 - smooth), offsetX: 0, offsetY: 0, alpha: smooth)
            }
        } else {
            let img = images.count == 1 ? images[0] : images[min(images.count - 1, Int(u * Double(images.count)))]
            var zoom: CGFloat = 1.0
            var ox: CGFloat = 0.0
            var oy: CGFloat = 0.0

            switch config.effect {
            case .kenBurns:
                zoom = CGFloat(1.04 + (0.08 * k) * (0.5 - 0.5 * cos(phase)))
                ox = CGFloat(sin(phase) * 0.035 * k) * w
                oy = CGFloat(cos(phase) * 0.025 * k) * h
            case .pulse:
                zoom = CGFloat(1.02 + (0.09 * k) * (0.5 + 0.5 * sin(phase)))
            case .parallax:
                zoom = CGFloat(1.06 + 0.04 * k)
                ox = CGFloat(sin(phase) * 0.045 * k) * w
                oy = CGFloat(sin(phase * 2.0) * 0.022 * k) * h
            case .shimmer, .particles, .rain, .slideshow:
                zoom = CGFloat(1.01 + 0.025 * k * (0.5 + 0.5 * sin(phase)))
            }

            drawAspectFill(ctx: ctx, image: img, w: w, h: h, zoom: zoom, offsetX: ox, offsetY: oy, alpha: 1.0)
        }

        // Effect-specific overlays
        switch config.effect {
        case .pulse:
            let glowAlpha = CGFloat((0.06 + 0.14 * k) * (0.5 + 0.5 * sin(phase)))
            ctx.setBlendMode(.screen)
            ctx.setFillColor(CGColor(red: 0.75, green: 0.90, blue: 1.0, alpha: glowAlpha))
            ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
            ctx.setBlendMode(.normal)

        case .shimmer:
            let hueShift = u
            let col = NSColor(hue: CGFloat(hueShift), saturation: 0.75, brightness: 0.95, alpha: CGFloat(0.14 + 0.22 * k)).cgColor
            let clear = CGColor(red: 0, green: 0, blue: 0, alpha: 0)
            if let grad = CGGradient(colorsSpace: colorSpace, colors: [col, clear] as CFArray, locations: [0, 1]) {
                let cx = w * CGFloat(0.2 + 0.6 * (0.5 + 0.5 * sin(phase)))
                let cy = h * CGFloat(0.25 + 0.5 * (0.5 + 0.5 * cos(phase)))
                ctx.setBlendMode(.screen)
                ctx.drawRadialGradient(grad, startCenter: CGPoint(x: cx, y: cy), startRadius: 0, endCenter: CGPoint(x: cx, y: cy), endRadius: max(w, h) * 0.72, options: [])
                ctx.setBlendMode(.normal)
            }

        case .particles:
            drawParticles(ctx: ctx, w: w, h: h, u: u, phase: phase, density: config.overlayDensity, intensity: k)

        case .rain:
            drawRain(ctx: ctx, w: w, h: h, u: u, density: config.overlayDensity, intensity: k)

        default:
            break
        }

        // User Tint Overlay
        if config.tintStrength > 0.005 {
            let tint = ColorFromHex(config.tintHex).withAlphaComponent(CGFloat(config.tintStrength)).cgColor
            ctx.setBlendMode(.color)
            ctx.setFillColor(tint)
            ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
            ctx.setBlendMode(.normal)
        }

        // Simple brightness / contrast adjustment via lightweight overlay
        if abs(config.brightness) > 0.01 {
            if config.brightness > 0 {
                ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: CGFloat(config.brightness * 0.65)))
            } else {
                ctx.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: CGFloat(-config.brightness * 0.75)))
            }
            ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        }

        // Vignette
        if config.vignette > 0.01 {
            let clear = CGColor(red: 0, green: 0, blue: 0, alpha: 0)
            let dark = CGColor(red: 0, green: 0, blue: 0, alpha: CGFloat(config.vignette * 0.78))
            if let vig = CGGradient(colorsSpace: colorSpace, colors: [clear, dark] as CFArray, locations: [0, 1]) {
                let center = CGPoint(x: w * 0.5, y: h * 0.5)
                ctx.drawRadialGradient(
                    vig,
                    startCenter: center,
                    startRadius: min(w, h) * 0.28,
                    endCenter: center,
                    endRadius: max(w, h) * 0.72,
                    options: []
                )
            }
        }

        guard let rawImg = ctx.makeImage() else { return nil }

        // Apply contrast / saturation via CoreImage only when adjusted
        if abs(config.contrast - 1.0) > 0.02 || abs(config.saturation - 1.0) > 0.02 {
            let ci = CIImage(cgImage: rawImg)
            if let filter = CIFilter(name: "CIColorControls") {
                filter.setValue(ci, forKey: kCIInputImageKey)
                filter.setValue(config.contrast, forKey: kCIInputContrastKey)
                filter.setValue(config.saturation, forKey: kCIInputSaturationKey)
                if let out = filter.outputImage {
                    return Self.sharedCIContext.createCGImage(out, from: ci.extent) ?? rawImg
                }
            }
        }

        return rawImg
    }

    static func exportGIF(
        imageURLs: [URL],
        config: GIFStudioConfig,
        outputURL: URL,
        onProgress: @escaping @MainActor (Double) -> Void
    ) async throws -> Int {
        let images: [CGImage] = imageURLs.compactMap { url in
            guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
            let opts: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: max(config.resolution.width, config.resolution.height) * 2
            ]
            return CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary)
                ?? CGImageSourceCreateImageAtIndex(src, 0, nil)
        }
        guard !images.isEmpty else {
            throw NSError(domain: "KinetiDeskStudio", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "Could not load any valid images."])
        }

        let fps = max(8, min(24, config.fps))
        let duration = max(1.5, min(8.0, config.durationSeconds))
        let frameCount = max(12, Int(round(Double(fps) * duration)))
        let delay = 1.0 / Double(fps)

        guard let dest = CGImageDestinationCreateWithURL(outputURL as CFURL, UTType.gif.identifier as CFString, frameCount, nil) else {
            throw NSError(domain: "KinetiDeskStudio", code: 2,
                          userInfo: [NSLocalizedDescriptionKey: "Failed to create GIF output file."])
        }

        let fileProps: [String: Any] = [
            kCGImagePropertyGIFDictionary as String: [kCGImagePropertyGIFLoopCount as String: 0]
        ]
        CGImageDestinationSetProperties(dest, fileProps as CFDictionary)

        let frameProps: [String: Any] = [
            kCGImagePropertyGIFDictionary as String: [
                kCGImagePropertyGIFDelayTime as String: delay,
                kCGImagePropertyGIFUnclampedDelayTime as String: delay
            ]
        ]

        for i in 0..<frameCount {
            let u = Double(i) / Double(frameCount)
            if let frame = renderFrame(images: images, progress: u, width: config.resolution.width, height: config.resolution.height, config: config) {
                CGImageDestinationAddImage(dest, frame, frameProps as CFDictionary)
            }
            let pct = Double(i + 1) / Double(frameCount)
            await MainActor.run { onProgress(pct) }
        }

        guard CGImageDestinationFinalize(dest) else {
            throw NSError(domain: "KinetiDeskStudio", code: 3,
                          userInfo: [NSLocalizedDescriptionKey: "Failed to finalize animated GIF."])
        }
        return frameCount
    }

    private static func drawAspectFill(
        ctx: CGContext,
        image: CGImage,
        w: CGFloat,
        h: CGFloat,
        zoom: CGFloat,
        offsetX: CGFloat,
        offsetY: CGFloat,
        alpha: CGFloat
    ) {
        let iw = CGFloat(image.width)
        let ih = CGFloat(image.height)
        guard iw > 0 && ih > 0 else { return }

        let scale = max(w / iw, h / ih) * zoom
        let dw = iw * scale
        let dh = ih * scale
        let x = (w - dw) * 0.5 + offsetX
        let y = (h - dh) * 0.5 + offsetY

        ctx.saveGState()
        ctx.setAlpha(alpha)
        ctx.draw(image, in: CGRect(x: x, y: y, width: dw, height: dh))
        ctx.restoreGState()
    }

    private static let cachedParticles: [ParticleSeed] = {
        var seed: UInt64 = 987654321
        func rand() -> Double {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Double((seed >> 33) & 0xFFFFFF) / Double(0xFFFFFF)
        }
        return (0..<48).map { i in
            ParticleSeed(
                x: rand(),
                y: rand(),
                r: 5 + rand() * 20,
                drift: 0.015 + rand() * 0.03,
                phase: rand() * Double.pi * 2,
                alpha: 0.18 + rand() * 0.38,
                colIndex: i % 4
            )
        }
    }()

    private static func drawParticles(ctx: CGContext, w: CGFloat, h: CGFloat, u: Double, phase: Double, density: Double, intensity: Double) {
        let palette: [(CGFloat, CGFloat, CGFloat)] = [
            (0.25, 0.90, 1.0),
            (1.0, 0.85, 0.55),
            (0.75, 0.48, 1.0),
            (0.35, 1.0, 0.82)
        ]
        let count = max(8, Int(Double(cachedParticles.count) * density))
        ctx.setBlendMode(.screen)
        for i in 0..<count {
            let p = cachedParticles[i]
            let py = (p.y + u).truncatingRemainder(dividingBy: 1.0)
            let px = p.x + sin(phase + p.phase) * p.drift
            let cx = CGFloat(px) * w
            let cy = CGFloat(py) * h
            let rad = CGFloat(p.r) * (w / 640.0)
            let pulse = CGFloat(0.65 + 0.35 * sin(phase * 2 + p.phase))
            let c = palette[p.colIndex]
            let alpha = CGFloat(p.alpha * (0.45 + 0.55 * intensity)) * pulse
            let cols = [
                CGColor(red: c.0, green: c.1, blue: c.2, alpha: alpha),
                CGColor(red: c.0, green: c.1, blue: c.2, alpha: 0)
            ] as CFArray
            if let g = CGGradient(colorsSpace: colorSpace, colors: cols, locations: [0, 1]) {
                ctx.drawRadialGradient(g, startCenter: CGPoint(x: cx, y: cy), startRadius: 0, endCenter: CGPoint(x: cx, y: cy), endRadius: rad, options: [])
            }
        }
        ctx.setBlendMode(.normal)
    }

    private static func drawRain(ctx: CGContext, w: CGFloat, h: CGFloat, u: Double, density: Double, intensity: Double) {
        let count = max(25, Int(130.0 * density))
        ctx.saveGState()
        ctx.setStrokeColor(CGColor(red: 0.82, green: 0.92, blue: 1.0, alpha: CGFloat(0.18 + 0.28 * intensity)))
        ctx.setLineWidth(max(1.0, w / 600.0))
        ctx.beginPath()
        var seed: UInt64 = 1234567
        func rand() -> Double {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Double((seed >> 33) & 0xFFFFFF) / Double(0xFFFFFF)
        }
        for _ in 0..<count {
            let baseX = rand()
            let baseY = rand()
            let len = CGFloat(14 + rand() * 24) * (h / 400.0)
            let speed = 1.0 + floor(rand() * 2.0)
            let rawY = (baseY - u * speed).truncatingRemainder(dividingBy: 1.0)
            let y = CGFloat(rawY < 0 ? rawY + 1.0 : rawY) * h
            let x = CGFloat(baseX) * w
            ctx.move(to: CGPoint(x: x, y: y))
            ctx.addLine(to: CGPoint(x: x - len * 0.16, y: y - len))
        }
        ctx.strokePath()
        ctx.restoreGState()
    }

    private static func ColorFromHex(_ hex: String) -> NSColor {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r = CGFloat((int >> 16) & 0xFF) / 255.0
        let g = CGFloat((int >> 8) & 0xFF) / 255.0
        let b = CGFloat(int & 0xFF) / 255.0
        return NSColor(red: r, green: g, blue: b, alpha: 1.0)
    }
}

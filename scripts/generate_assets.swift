import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

let fm = FileManager.default
let projectDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : FileManager.default.currentDirectoryPath
let presetsDir = URL(fileURLWithPath: projectDir).appendingPathComponent("Resources/Presets", isDirectory: true)
let iconsetDir = URL(fileURLWithPath: projectDir).appendingPathComponent("Resources/AppIcon.iconset", isDirectory: true)

try fm.createDirectory(at: presetsDir, withIntermediateDirectories: true)
try? fm.removeItem(at: iconsetDir)
try fm.createDirectory(at: iconsetDir, withIntermediateDirectories: true)

func makeContext(width: Int, height: Int) -> CGContext {
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    return CGContext(
        data: nil,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: width * 4,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
}

func saveGIF(url: URL, frames: [CGImage], delay: Double) throws {
    guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.gif.identifier as CFString, frames.count, nil) else {
        throw NSError(domain: "KinetiDesk", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to create GIF destination"])
    }
    let fileProps: [String: Any] = [
        kCGImagePropertyGIFDictionary as String: [
            kCGImagePropertyGIFLoopCount as String: 0
        ]
    ]
    CGImageDestinationSetProperties(dest, fileProps as CFDictionary)
    let frameProps: [String: Any] = [
        kCGImagePropertyGIFDictionary as String: [
            kCGImagePropertyGIFDelayTime as String: delay,
            kCGImagePropertyGIFUnclampedDelayTime as String: delay
        ]
    ]
    for frame in frames {
        CGImageDestinationAddImage(dest, frame, frameProps as CFDictionary)
    }
    if !CGImageDestinationFinalize(dest) {
        throw NSError(domain: "KinetiDesk", code: 2, userInfo: [NSLocalizedDescriptionKey: "Failed to finalize GIF"])
    }
}

func savePNG(image: CGImage, url: URL) throws {
    guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        throw NSError(domain: "KinetiDesk", code: 3, userInfo: [NSLocalizedDescriptionKey: "Failed to create PNG destination"])
    }
    CGImageDestinationAddImage(dest, image, nil)
    CGImageDestinationFinalize(dest)
}

func rgba(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1.0) -> CGColor {
    CGColor(red: r, green: g, blue: b, alpha: a)
}

// 1. Prism Wave GIF (smooth seamless looping layered waves)
do {
    let w = 640, h = 400
    let frameCount = 42
    var frames: [CGImage] = []
    let colorSpace = CGColorSpaceCreateDeviceRGB()

    for i in 0..<frameCount {
        let phase = (Double(i) / Double(frameCount)) * Double.pi * 2.0
        let ctx = makeContext(width: w, height: h)

        // Deep cosmic backdrop gradient
        let bgColors = [rgba(0.03, 0.04, 0.11), rgba(0.07, 0.05, 0.19), rgba(0.02, 0.07, 0.15)] as CFArray
        let bgGrad = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 0.52, 1.0])!
        ctx.drawLinearGradient(bgGrad, start: CGPoint(x: 0, y: h), end: CGPoint(x: w, y: 0), options: [])

        // Soft ambient glow orbs
        let orbs: [(Double, Double, Double, CGColor)] = [
            (0.28 + 0.08 * sin(phase), 0.72 + 0.06 * cos(phase), 210, rgba(0.10, 0.72, 1.0, 0.30)),
            (0.74 + 0.07 * cos(phase), 0.64 + 0.07 * sin(phase), 230, rgba(0.62, 0.24, 1.0, 0.28)),
            (0.50 + 0.10 * sin(phase + 1.4), 0.30 + 0.06 * cos(phase), 190, rgba(0.05, 0.92, 0.76, 0.22))
        ]
        for (ox, oy, rad, col) in orbs {
            let g = CGGradient(colorsSpace: colorSpace, colors: [col, rgba(0, 0, 0, 0)] as CFArray, locations: [0, 1])!
            let center = CGPoint(x: ox * Double(w), y: oy * Double(h))
            ctx.drawRadialGradient(g, startCenter: center, startRadius: 0, endCenter: center, endRadius: rad, options: [])
        }

        // Layered glowing prism ribbons
        let ribbons: [(Double, Double, Double, Double, CGColor, CGColor)] = [
            (0.58, 42, 2.2, 0.0, rgba(0.0, 0.90, 1.0, 0.38), rgba(0.32, 0.20, 1.0, 0.10)),
            (0.46, 36, 3.0, 1.1, rgba(0.58, 0.30, 1.0, 0.42), rgba(0.0, 0.85, 0.92, 0.08)),
            (0.35, 30, 2.6, 2.2, rgba(0.05, 0.96, 0.76, 0.44), rgba(0.15, 0.40, 0.98, 0.12)),
            (0.24, 24, 3.4, 3.6, rgba(0.95, 0.32, 0.72, 0.38), rgba(0.28, 0.08, 0.48, 0.18))
        ]

        for (baseY, amp, freq, shift, topCol, botCol) in ribbons {
            let path = CGMutablePath()
            path.move(to: CGPoint(x: 0, y: 0))
            let steps = 80
            for s in 0...steps {
                let u = Double(s) / Double(steps)
                let y = baseY * Double(h)
                    + sin(u * Double.pi * 2.0 * freq + phase + shift) * amp
                    + cos(u * Double.pi * 2.0 * (freq * 0.5) - phase + shift) * (amp * 0.42)
                path.addLine(to: CGPoint(x: u * Double(w), y: y))
            }
            path.addLine(to: CGPoint(x: Double(w), y: 0))
            path.closeSubpath()

            ctx.saveGState()
            ctx.addPath(path)
            ctx.clip()
            let g = CGGradient(colorsSpace: colorSpace, colors: [topCol, botCol] as CFArray, locations: [0, 1])!
            ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: baseY * Double(h) + amp), end: CGPoint(x: 0, y: 0), options: [])
            ctx.restoreGState()

            // Crisp luminous crest stroke
            let crest = CGMutablePath()
            for s in 0...steps {
                let u = Double(s) / Double(steps)
                let y = baseY * Double(h)
                    + sin(u * Double.pi * 2.0 * freq + phase + shift) * amp
                    + cos(u * Double.pi * 2.0 * (freq * 0.5) - phase + shift) * (amp * 0.42)
                let pt = CGPoint(x: u * Double(w), y: y)
                if s == 0 { crest.move(to: pt) } else { crest.addLine(to: pt) }
            }
            ctx.saveGState()
            ctx.setStrokeColor(topCol)
            ctx.setLineWidth(2.0)
            ctx.addPath(crest)
            ctx.strokePath()
            ctx.restoreGState()
        }

        frames.append(ctx.makeImage()!)
    }

    let out = presetsDir.appendingPathComponent("prism_wave.gif")
    try saveGIF(url: out, frames: frames, delay: 0.05)
    print("Generated \(out.path)")
}

// 2. Starfall Bokeh GIF (warm-cool twilight bokeh + looping star drift)
do {
    let w = 640, h = 400
    let frameCount = 42
    var frames: [CGImage] = []
    let colorSpace = CGColorSpaceCreateDeviceRGB()

    struct Particle {
        let x: Double
        let y: Double
        let r: Double
        let speedY: Double
        let drift: Double
        let phase: Double
        let col: (CGFloat, CGFloat, CGFloat)
        let alpha: CGFloat
    }

    let palette: [(CGFloat, CGFloat, CGFloat)] = [
        (0.28, 0.88, 1.0),
        (0.65, 0.45, 1.0),
        (1.0, 0.55, 0.72),
        (1.0, 0.82, 0.45),
        (0.25, 1.0, 0.82)
    ]

    var seed: UInt64 = 42917
    func rand() -> Double {
        seed = seed &* 6364136223846793005 &+ 1442695040888963407
        return Double((seed >> 33) & 0xFFFFFF) / Double(0xFFFFFF)
    }

    let particles: [Particle] = (0..<52).map { i in
        let c = palette[i % palette.count]
        return Particle(
            x: rand(),
            y: rand(),
            r: 6 + rand() * 34,
            speedY: 1.0,
            drift: 0.015 + rand() * 0.025,
            phase: rand() * Double.pi * 2,
            col: c,
            alpha: CGFloat(0.16 + rand() * 0.30)
        )
    }

    let stars: [(Double, Double, Double, Double)] = (0..<85).map { _ in
        (rand(), rand(), 0.9 + rand() * 1.8, rand() * Double.pi * 2)
    }

    for i in 0..<frameCount {
        let u = Double(i) / Double(frameCount)
        let phase = u * Double.pi * 2.0
        let ctx = makeContext(width: w, height: h)

        let bg = CGGradient(
            colorsSpace: colorSpace,
            colors: [rgba(0.02, 0.03, 0.09), rgba(0.08, 0.04, 0.17), rgba(0.03, 0.09, 0.18)] as CFArray,
            locations: [0, 0.55, 1]
        )!
        ctx.drawLinearGradient(bg, start: CGPoint(x: 0, y: h), end: CGPoint(x: w, y: 0), options: [])

        // Twinkling starfield
        for (sx, sy, sr, sp) in stars {
            let twinkle = CGFloat(0.35 + 0.65 * (0.5 + 0.5 * sin(phase + sp)))
            ctx.setFillColor(rgba(0.86, 0.94, 1.0, twinkle))
            ctx.fillEllipse(in: CGRect(x: sx * Double(w) - sr, y: sy * Double(h) - sr, width: sr * 2, height: sr * 2))
        }

        // Seamless wrapping shooting bokeh orbs
        ctx.setBlendMode(.screen)
        for p in particles {
            let py = (p.y - u * p.speedY).truncatingRemainder(dividingBy: 1.0)
            let wrappedY = py < 0 ? py + 1.0 : py
            let px = p.x + sin(phase + p.phase) * p.drift
            let cx = px * Double(w)
            let cy = wrappedY * Double(h)
            let pulse = CGFloat(0.72 + 0.28 * sin(phase * 2.0 + p.phase))
            let g = CGGradient(
                colorsSpace: colorSpace,
                colors: [
                    rgba(p.col.0, p.col.1, p.col.2, p.alpha * pulse),
                    rgba(p.col.0, p.col.1, p.col.2, p.alpha * 0.28 * pulse),
                    rgba(p.col.0, p.col.1, p.col.2, 0)
                ] as CFArray,
                locations: [0, 0.55, 1]
            )!
            ctx.drawRadialGradient(g, startCenter: CGPoint(x: cx, y: cy), startRadius: 0, endCenter: CGPoint(x: cx, y: cy), endRadius: p.r, options: [])
        }
        ctx.setBlendMode(.normal)

        frames.append(ctx.makeImage()!)
    }

    let out = presetsDir.appendingPathComponent("starfall_bokeh.gif")
    try saveGIF(url: out, frames: frames, delay: 0.055)
    print("Generated \(out.path)")
}

// 3. AppIcon Generator (1024x1024 sleek rounded macOS icon)
func renderIcon(size: Int) -> CGImage {
    let ctx = makeContext(width: size, height: size)
    let s = CGFloat(size)
    let colorSpace = CGColorSpaceCreateDeviceRGB()

    // Rounded squircle clip
    let inset = s * 0.08
    let rect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let radius = rect.width * 0.225
    let path = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
    ctx.saveGState()
    ctx.addPath(path)
    ctx.clip()

    // Obsidian base gradient
    let base = CGGradient(
        colorsSpace: colorSpace,
        colors: [rgba(0.05, 0.07, 0.14), rgba(0.08, 0.06, 0.22), rgba(0.03, 0.14, 0.22)] as CFArray,
        locations: [0, 0.55, 1]
    )!
    ctx.drawLinearGradient(base, start: CGPoint(x: rect.minX, y: rect.maxY), end: CGPoint(x: rect.maxX, y: rect.minY), options: [])

    // Glowing cyan + violet aurora arcs
    let g1 = CGGradient(colorsSpace: colorSpace, colors: [rgba(0.0, 0.90, 1.0, 0.72), rgba(0, 0, 0, 0)] as CFArray, locations: [0, 1])!
    ctx.drawRadialGradient(g1, startCenter: CGPoint(x: s * 0.28, y: s * 0.72), startRadius: 0, endCenter: CGPoint(x: s * 0.28, y: s * 0.72), endRadius: s * 0.48, options: [])

    let g2 = CGGradient(colorsSpace: colorSpace, colors: [rgba(0.60, 0.28, 1.0, 0.65), rgba(0, 0, 0, 0)] as CFArray, locations: [0, 1])!
    ctx.drawRadialGradient(g2, startCenter: CGPoint(x: s * 0.75, y: s * 0.28), startRadius: 0, endCenter: CGPoint(x: s * 0.75, y: s * 0.28), endRadius: s * 0.45, options: [])

    // Stylized layered display frame + wave
    let frameRect = CGRect(x: s * 0.21, y: s * 0.27, width: s * 0.58, height: s * 0.44)
    let framePath = CGPath(roundedRect: frameRect, cornerWidth: s * 0.065, cornerHeight: s * 0.065, transform: nil)
    ctx.saveGState()
    ctx.addPath(framePath)
    ctx.clip()

    let screenGrad = CGGradient(
        colorsSpace: colorSpace,
        colors: [rgba(0.06, 0.16, 0.34), rgba(0.14, 0.08, 0.36), rgba(0.02, 0.22, 0.30)] as CFArray,
        locations: [0, 0.5, 1]
    )!
    ctx.drawLinearGradient(screenGrad, start: CGPoint(x: frameRect.minX, y: frameRect.maxY), end: CGPoint(x: frameRect.maxX, y: frameRect.minY), options: [])

    // Inner glowing ribbon waves
    let w1 = CGMutablePath()
    w1.move(to: CGPoint(x: frameRect.minX, y: frameRect.minY))
    w1.addLine(to: CGPoint(x: frameRect.minX, y: frameRect.minY + frameRect.height * 0.52))
    w1.addCurve(
        to: CGPoint(x: frameRect.maxX, y: frameRect.minY + frameRect.height * 0.45),
        control1: CGPoint(x: frameRect.minX + frameRect.width * 0.35, y: frameRect.minY + frameRect.height * 0.90),
        control2: CGPoint(x: frameRect.minX + frameRect.width * 0.65, y: frameRect.minY + frameRect.height * 0.12)
    )
    w1.addLine(to: CGPoint(x: frameRect.maxX, y: frameRect.minY))
    w1.closeSubpath()
    let waveGrad = CGGradient(
        colorsSpace: colorSpace,
        colors: [rgba(0.0, 0.96, 0.88, 0.92), rgba(0.42, 0.35, 1.0, 0.72)] as CFArray,
        locations: [0, 1]
    )!
    ctx.addPath(w1)
    ctx.clip()
    ctx.drawLinearGradient(waveGrad, start: CGPoint(x: frameRect.minX, y: frameRect.maxY), end: CGPoint(x: frameRect.maxX, y: frameRect.minY), options: [])
    ctx.restoreGState()

    // Display frame glass border
    ctx.setStrokeColor(rgba(0.85, 0.96, 1.0, 0.85))
    ctx.setLineWidth(max(1.5, s * 0.022))
    ctx.addPath(framePath)
    ctx.strokePath()

    // Play/Motion prism dot in top-right of screen
    let dotR = s * 0.04
    let dotCenter = CGPoint(x: frameRect.maxX - s * 0.095, y: frameRect.maxY - s * 0.095)
    ctx.setFillColor(rgba(1.0, 1.0, 1.0, 0.92))
    ctx.fillEllipse(in: CGRect(x: dotCenter.x - dotR, y: dotCenter.y - dotR, width: dotR * 2, height: dotR * 2))

    // Subtle stand bar underneath
    let standRect = CGRect(x: s * 0.39, y: s * 0.20, width: s * 0.22, height: s * 0.028)
    let standPath = CGPath(roundedRect: standRect, cornerWidth: s * 0.014, cornerHeight: s * 0.014, transform: nil)
    ctx.setFillColor(rgba(0.80, 0.92, 1.0, 0.75))
    ctx.addPath(standPath)
    ctx.fillPath()

    // Subtle outer border highlight
    ctx.restoreGState()
    ctx.setStrokeColor(rgba(0.55, 0.88, 1.0, 0.28))
    ctx.setLineWidth(max(1, s * 0.006))
    ctx.addPath(path)
    ctx.strokePath()

    return ctx.makeImage()!
}

let iconSpecs: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

for (name, px) in iconSpecs {
    let img = renderIcon(size: px)
    try savePNG(image: img, url: iconsetDir.appendingPathComponent(name))
}
print("Generated iconset at \(iconsetDir.path)")

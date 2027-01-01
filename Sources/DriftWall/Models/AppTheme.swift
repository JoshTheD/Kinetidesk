import SwiftUI
import AppKit
import CoreImage

enum AppThemeID: String, Codable, CaseIterable, Identifiable {
    case obsidian
    case catppuccinMocha
    case catppuccinMacchiato
    case catppuccinFrappe
    case catppuccinLatte
    case gruvboxDark
    case nord
    case tokyoNight
    case dracula
    case rosePine

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .obsidian: return "KinetiDesk Obsidian"
        case .catppuccinMocha: return "Catppuccin Mocha"
        case .catppuccinMacchiato: return "Catppuccin Macchiato"
        case .catppuccinFrappe: return "Catppuccin Frappé"
        case .catppuccinLatte: return "Catppuccin Latte"
        case .gruvboxDark: return "Gruvbox Dark"
        case .nord: return "Nord"
        case .tokyoNight: return "Tokyo Night"
        case .dracula: return "Dracula"
        case .rosePine: return "Rosé Pine"
        }
    }

    var palette: AppThemePalette {
        AppThemePalette.palette(for: self)
    }
}

/// User-created or imported custom color palette persisted inside settings.json.
struct CustomThemePalette: Identifiable, Codable, Equatable, Hashable {
    var id: UUID = UUID()
    var name: String
    var isLight: Bool
    var bgCanvasHex: String
    var bgPanelHex: String
    var bgCardHex: String
    var bgElevatedHex: String
    var accentHex: String
    var accentSecondaryHex: String
    var successHex: String = "#28E09B"
    var warningHex: String = "#FFB84D"
    var dangerHex: String = "#FF5C75"
    var textPrimaryHex: String
    var textSecondaryHex: String
    var textMutedHex: String

    func toAppThemePalette() -> AppThemePalette {
        let accentInk = Self.wcagAccentInk(for: accentHex)
        return AppThemePalette(
            id: nil,
            customID: id,
            name: name,
            isLight: isLight,
            bgCanvasHex: bgCanvasHex,
            bgPanelHex: bgPanelHex,
            bgCardHex: bgCardHex,
            bgElevatedHex: bgElevatedHex,
            accentHex: accentHex,
            accentSecondaryHex: accentSecondaryHex,
            accentInkHex: accentInk,
            successHex: successHex,
            warningHex: warningHex,
            dangerHex: dangerHex,
            textPrimaryHex: textPrimaryHex,
            textSecondaryHex: textSecondaryHex,
            textMutedHex: textMutedHex,
            borderAlpha: isLight ? 0.10 : 0.09,
            borderStrongAlpha: isLight ? 0.20 : 0.18
        )
    }

    /// Exports a clean portable JSON file shareable across macOS, Windows, and Linux.
    func exportJSONData() throws -> Data {
        let payload: [String: Any] = [
            "name": name,
            "isLight": isLight,
            "bgCanvas": bgCanvasHex,
            "bgPanel": bgPanelHex,
            "bgCard": bgCardHex,
            "bgElevated": bgElevatedHex,
            "accent": accentHex,
            "accentSecondary": accentSecondaryHex,
            "success": successHex,
            "warning": warningHex,
            "danger": dangerHex,
            "textPrimary": textPrimaryHex,
            "textSecondary": textSecondaryHex,
            "textMuted": textMutedHex
        ]
        return try JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys])
    }

    /// Parses either a full KinetiDesk palette JSON OR a minimal color list JSON:
    /// `{ "name": "My Theme", "colors": ["#1e1e2e", "#313244", "#cba6f7", "#89dceb"] }`
    /// or `{ "name": "My Theme", "bg": "#...", "card": "#...", "accent": "#...", "accent2": "#..." }`.
    static func parse(from data: Data, fallbackName: String = "Custom Palette") throws -> CustomThemePalette {
        guard let rawObj = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw NSError(domain: "KinetiDeskTheme", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "Palette JSON must be an object."])
        }

        let name = (rawObj["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalName = (name?.isEmpty == false) ? name! : fallbackName

        func pickHex(_ keys: [String]) -> String? {
            for k in keys {
                if let s = rawObj[k] as? String, let norm = normalizeHex(s) {
                    return norm
                }
            }
            return nil
        }

        let listColors: [String] = (rawObj["colors"] as? [String])?.compactMap(normalizeHex) ?? []

        let bgCanvas = pickHex(["bgCanvas", "bgCanvasHex", "bg", "background", "base"])
            ?? listColors[safe: 0]
            ?? "#14161F"
        let isLight = (rawObj["isLight"] as? Bool) ?? (luminance(hex: bgCanvas) > 0.55)

        let bgPanel = pickHex(["bgPanel", "bgPanelHex", "panel", "mantle"])
            ?? shiftHex(bgCanvas, by: isLight ? -0.04 : 0.04)
        let bgCard = pickHex(["bgCard", "bgCardHex", "card", "surface"])
            ?? listColors[safe: 1]
            ?? shiftHex(bgCanvas, by: isLight ? -0.08 : 0.08)
        let bgElevated = pickHex(["bgElevated", "bgElevatedHex", "elevated", "surface2"])
            ?? shiftHex(bgCard, by: isLight ? -0.06 : 0.07)

        let accent = pickHex(["accent", "accentHex", "primary"])
            ?? listColors[safe: 2]
            ?? "#00D4FF"
        let accent2 = pickHex(["accentSecondary", "accentSecondaryHex", "accent2", "secondary"])
            ?? listColors[safe: 3]
            ?? shiftHue(accent, degrees: 35)

        let success = pickHex(["success", "successHex", "green"]) ?? (isLight ? "#40A02B" : "#28E09B")
        let warning = pickHex(["warning", "warningHex", "yellow"]) ?? (isLight ? "#DF8E1D" : "#FFB84D")
        let danger = pickHex(["danger", "dangerHex", "red"]) ?? (isLight ? "#D20F39" : "#FF5C75")

        let textPrimary = pickHex(["textPrimary", "textPrimaryHex", "text", "foreground", "fg"])
            ?? (isLight ? "#2A2D3D" : "#F0F4FF")
        let textSecondary = pickHex(["textSecondary", "textSecondaryHex", "subtext"])
            ?? (isLight ? "#4E5368" : "#A6ADC8")
        let textMuted = pickHex(["textMuted", "textMutedHex", "muted"])
            ?? (isLight ? "#6C7186" : "#77819B")

        return CustomThemePalette(
            id: UUID(),
            name: finalName,
            isLight: isLight,
            bgCanvasHex: bgCanvas,
            bgPanelHex: bgPanel,
            bgCardHex: bgCard,
            bgElevatedHex: bgElevated,
            accentHex: accent,
            accentSecondaryHex: accent2,
            successHex: success,
            warningHex: warning,
            dangerHex: danger,
            textPrimaryHex: textPrimary,
            textSecondaryHex: textSecondary,
            textMutedHex: textMuted
        )
    }

    static func normalizeHex(_ raw: String) -> String? {
        let cleaned = raw.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        guard cleaned.count == 6 || cleaned.count == 3 else { return nil }
        guard cleaned.allSatisfy({ $0.isHexDigit }) else { return nil }
        if cleaned.count == 3 {
            let chars = Array(cleaned)
            return "#\(chars[0])\(chars[0])\(chars[1])\(chars[1])\(chars[2])\(chars[2])".uppercased()
        }
        return "#\(cleaned.uppercased())"
    }

    static func rgb(hex: String) -> (Double, Double, Double) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        return (
            Double((int >> 16) & 0xFF) / 255.0,
            Double((int >> 8) & 0xFF) / 255.0,
            Double(int & 0xFF) / 255.0
        )
    }

    static func luminance(hex: String) -> Double {
        let (r, g, b) = rgb(hex: hex)
        func linearize(_ c: Double) -> Double {
            c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linearize(r) + 0.7152 * linearize(g) + 0.0722 * linearize(b)
    }

    /// Returns whichever ink color (#FFFFFF or #11131A) has higher WCAG contrast ratio against `hex`.
    static func wcagAccentInk(for hex: String) -> String {
        let bgL = luminance(hex: hex)
        let whiteContrast = (1.05) / (bgL + 0.05)
        let darkL = luminance(hex: "#11131A")
        let darkContrast = (max(bgL, darkL) + 0.05) / (min(bgL, darkL) + 0.05)
        return darkContrast >= whiteContrast ? "#11131A" : "#FFFFFF"
    }

    static func contrastRatio(fgHex: String, bgHex: String) -> Double {
        let l1 = luminance(hex: fgHex)
        let l2 = luminance(hex: bgHex)
        return (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05)
    }

    static func shiftHex(_ hex: String, by amount: Double) -> String {
        let (r, g, b) = rgb(hex: hex)
        let nr = Int(round(max(0, min(1, r + amount)) * 255))
        let ng = Int(round(max(0, min(1, g + amount)) * 255))
        let nb = Int(round(max(0, min(1, b + amount)) * 255))
        return String(format: "#%02X%02X%02X", nr, ng, nb)
    }

    static func shiftHue(_ hex: String, degrees: Double) -> String {
        let (r, g, b) = rgb(hex: hex)
        let ns = NSColor(red: r, green: g, blue: b, alpha: 1.0)
        var h: CGFloat = 0, s: CGFloat = 0, br: CGFloat = 0, a: CGFloat = 0
        ns.getHue(&h, saturation: &s, brightness: &br, alpha: &a)
        let nh = (h + CGFloat(degrees / 360.0)).truncatingRemainder(dividingBy: 1.0)
        let adjusted = NSColor(hue: nh < 0 ? nh + 1.0 : nh, saturation: max(0.35, s), brightness: br, alpha: 1.0)
            .usingColorSpace(.sRGB) ?? ns
        return String(format: "#%02X%02X%02X",
                      Int(round(adjusted.redComponent * 255)),
                      Int(round(adjusted.greenComponent * 255)),
                      Int(round(adjusted.blueComponent * 255)))
    }
}

private extension Array {
    subscript(safe idx: Int) -> Element? {
        indices.contains(idx) ? self[idx] : nil
    }
}

struct AppThemePalette: Equatable, Hashable {
    let id: AppThemeID?
    let customID: UUID?
    let name: String
    let isLight: Bool
    let bgCanvasHex: String
    let bgPanelHex: String
    let bgCardHex: String
    let bgElevatedHex: String
    let accentHex: String
    let accentSecondaryHex: String
    let accentInkHex: String
    let successHex: String
    let warningHex: String
    let dangerHex: String
    let textPrimaryHex: String
    let textSecondaryHex: String
    let textMutedHex: String
    let borderAlpha: Double
    let borderStrongAlpha: Double

    /// Stable identifier used for caching theme-recolored preset thumbnails & JS diffing.
    var cacheKey: String {
        if let customID = customID {
            return "custom:\(customID.uuidString):\(bgCanvasHex):\(accentHex):\(accentSecondaryHex)"
        }
        return id?.rawValue ?? "obsidian"
    }

    var swatchHexes: [String] {
        [bgCanvasHex, bgCardHex, accentHex, accentSecondaryHex]
    }

    private static var hexColorCache: [String: Color] = [:]
    private static let hexCacheLock = NSLock()

    static func cachedColor(hex: String) -> Color {
        hexCacheLock.lock()
        defer { hexCacheLock.unlock() }
        if let hit = hexColorCache[hex] { return hit }
        let color = Color(hex: hex)
        hexColorCache[hex] = color
        return color
    }

    var bgCanvas: Color { Self.cachedColor(hex: bgCanvasHex) }
    var bgPanel: Color { Self.cachedColor(hex: bgPanelHex) }
    var bgCard: Color { Self.cachedColor(hex: bgCardHex) }
    var bgElevated: Color { Self.cachedColor(hex: bgElevatedHex) }
    var accent: Color { Self.cachedColor(hex: accentHex) }
    var accentSecondary: Color { Self.cachedColor(hex: accentSecondaryHex) }
    var accentInk: Color { Self.cachedColor(hex: accentInkHex) }
    var success: Color { Self.cachedColor(hex: successHex) }
    var warning: Color { Self.cachedColor(hex: warningHex) }
    var danger: Color { Self.cachedColor(hex: dangerHex) }
    var textPrimary: Color { Self.cachedColor(hex: textPrimaryHex) }
    var textSecondary: Color { Self.cachedColor(hex: textSecondaryHex) }
    var textMuted: Color { Self.cachedColor(hex: textMutedHex) }
    var border: Color { (isLight ? Color.black : Color.white).opacity(borderAlpha) }
    var borderStrong: Color { (isLight ? Color.black : Color.white).opacity(borderStrongAlpha) }

    var accentGradient: LinearGradient {
        LinearGradient(
            colors: [accent, accentSecondary],
            startPoint: .leading,
            endPoint: .trailing
        )
    }

    /// JSON dictionary injected into HTML5 preset wallpapers via window.__dwApplyTheme(...)
    func toJSONString() -> String {
        let dict: [String: Any] = [
            "key": cacheKey,
            "name": name,
            "isLight": isLight,
            "bg": bgCanvasHex,
            "panel": bgPanelHex,
            "card": bgCardHex,
            "elevated": bgElevatedHex,
            "accent": accentHex,
            "accent2": accentSecondaryHex,
            "success": successHex,
            "warning": warningHex,
            "danger": dangerHex,
            "text": textPrimaryHex,
            "muted": textMutedHex
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: dict),
              let json = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return json
    }

    static func palette(for id: AppThemeID) -> AppThemePalette {
        switch id {
        case .obsidian:
            return AppThemePalette(
                id: .obsidian, customID: nil, name: id.displayName, isLight: false,
                bgCanvasHex: "#0B0E14", bgPanelHex: "#111620", bgCardHex: "#151B27", bgElevatedHex: "#1A2231",
                accentHex: "#00D4FF", accentSecondaryHex: "#6D5DFF", accentInkHex: "#041019",
                successHex: "#28E09B", warningHex: "#FFB84D", dangerHex: "#FF5C75",
                textPrimaryHex: "#F0F4FF", textSecondaryHex: "#9DAAC0", textMutedHex: "#8794AB",
                borderAlpha: 0.08, borderStrongAlpha: 0.16
            )

        case .catppuccinMocha:
            return AppThemePalette(
                id: .catppuccinMocha, customID: nil, name: id.displayName, isLight: false,
                bgCanvasHex: "#11111B", bgPanelHex: "#181825", bgCardHex: "#1E1E2E", bgElevatedHex: "#313244",
                accentHex: "#CBA6F7", accentSecondaryHex: "#89DCEB", accentInkHex: "#11111B",
                successHex: "#A6E3A1", warningHex: "#F9E2AF", dangerHex: "#F38BA8",
                textPrimaryHex: "#CDD6F4", textSecondaryHex: "#BAC2DE", textMutedHex: "#9399B2",
                borderAlpha: 0.09, borderStrongAlpha: 0.18
            )

        case .catppuccinMacchiato:
            return AppThemePalette(
                id: .catppuccinMacchiato, customID: nil, name: id.displayName, isLight: false,
                bgCanvasHex: "#181926", bgPanelHex: "#1E2030", bgCardHex: "#24273A", bgElevatedHex: "#363A4F",
                accentHex: "#C6A0F6", accentSecondaryHex: "#91D7E3", accentInkHex: "#181926",
                successHex: "#A6DA95", warningHex: "#EED49F", dangerHex: "#ED8796",
                textPrimaryHex: "#CAD3F5", textSecondaryHex: "#A5ADCB", textMutedHex: "#8087A2",
                borderAlpha: 0.09, borderStrongAlpha: 0.18
            )

        case .catppuccinFrappe:
            return AppThemePalette(
                id: .catppuccinFrappe, customID: nil, name: id.displayName, isLight: false,
                bgCanvasHex: "#232634", bgPanelHex: "#292C3C", bgCardHex: "#303446", bgElevatedHex: "#414559",
                accentHex: "#CA9EE6", accentSecondaryHex: "#99D1DB", accentInkHex: "#232634",
                successHex: "#A6D189", warningHex: "#E5C890", dangerHex: "#E78284",
                textPrimaryHex: "#C6D0F5", textSecondaryHex: "#A5ADCE", textMutedHex: "#838BA7",
                borderAlpha: 0.10, borderStrongAlpha: 0.20
            )

        case .catppuccinLatte:
            return AppThemePalette(
                id: .catppuccinLatte, customID: nil, name: id.displayName, isLight: true,
                bgCanvasHex: "#EFF1F5", bgPanelHex: "#E6E9EF", bgCardHex: "#DCE0E8", bgElevatedHex: "#CCD0DA",
                accentHex: "#8839EF", accentSecondaryHex: "#1E66F5", accentInkHex: "#FFFFFF",
                successHex: "#40A02B", warningHex: "#DF8E1D", dangerHex: "#D20F39",
                textPrimaryHex: "#4C4F69", textSecondaryHex: "#4C4F69", textMutedHex: "#5C5F77",
                borderAlpha: 0.12, borderStrongAlpha: 0.22
            )

        case .gruvboxDark:
            return AppThemePalette(
                id: .gruvboxDark, customID: nil, name: id.displayName, isLight: false,
                bgCanvasHex: "#1D2021", bgPanelHex: "#282828", bgCardHex: "#32302F", bgElevatedHex: "#3C3836",
                accentHex: "#FE8019", accentSecondaryHex: "#FABD2F", accentInkHex: "#1D2021",
                successHex: "#B8BB26", warningHex: "#FABD2F", dangerHex: "#FB4934",
                textPrimaryHex: "#EBDBB2", textSecondaryHex: "#D5C4A1", textMutedHex: "#A89984",
                borderAlpha: 0.10, borderStrongAlpha: 0.20
            )

        case .nord:
            return AppThemePalette(
                id: .nord, customID: nil, name: id.displayName, isLight: false,
                bgCanvasHex: "#242933", bgPanelHex: "#2E3440", bgCardHex: "#3B4252", bgElevatedHex: "#434C5E",
                accentHex: "#88C0D0", accentSecondaryHex: "#81A1C1", accentInkHex: "#1D222B",
                successHex: "#A3BE8C", warningHex: "#EBCB8B", dangerHex: "#BF616A",
                textPrimaryHex: "#ECEFF4", textSecondaryHex: "#D8DEE9", textMutedHex: "#9DA9BE",
                borderAlpha: 0.10, borderStrongAlpha: 0.20
            )

        case .tokyoNight:
            return AppThemePalette(
                id: .tokyoNight, customID: nil, name: id.displayName, isLight: false,
                bgCanvasHex: "#13141C", bgPanelHex: "#1A1B26", bgCardHex: "#24283B", bgElevatedHex: "#2F354D",
                accentHex: "#7AA2F7", accentSecondaryHex: "#BB9AF7", accentInkHex: "#13141C",
                successHex: "#9ECE6A", warningHex: "#E0AF68", dangerHex: "#F7768E",
                textPrimaryHex: "#C0CAF5", textSecondaryHex: "#A9B1D6", textMutedHex: "#7882A4",
                borderAlpha: 0.09, borderStrongAlpha: 0.18
            )

        case .dracula:
            return AppThemePalette(
                id: .dracula, customID: nil, name: id.displayName, isLight: false,
                bgCanvasHex: "#1E1F29", bgPanelHex: "#282A36", bgCardHex: "#313444", bgElevatedHex: "#44475A",
                accentHex: "#BD93F9", accentSecondaryHex: "#FF79C6", accentInkHex: "#1E1F29",
                successHex: "#50FA7B", warningHex: "#F1FA8C", dangerHex: "#FF5555",
                textPrimaryHex: "#F8F8F2", textSecondaryHex: "#C8C9DC", textMutedHex: "#8E92B2",
                borderAlpha: 0.10, borderStrongAlpha: 0.20
            )

        case .rosePine:
            return AppThemePalette(
                id: .rosePine, customID: nil, name: id.displayName, isLight: false,
                bgCanvasHex: "#12101B", bgPanelHex: "#191724", bgCardHex: "#1F1D2E", bgElevatedHex: "#2A273F",
                accentHex: "#EBBCBA", accentSecondaryHex: "#C4A7E7", accentInkHex: "#191724",
                successHex: "#9CCFD8", warningHex: "#F6C177", dangerHex: "#EB6F92",
                textPrimaryHex: "#E0DEF4", textSecondaryHex: "#B8B5CE", textMutedHex: "#86829F",
                borderAlpha: 0.09, borderStrongAlpha: 0.18
            )
        }
    }
}

/// Fast cached 3-stop palette mapper for preset thumbnails & GIFs so every predesigned
/// wallpaper immediately shifts its background and thumbnail to match the active app theme.
final class ThemeRecolorCache {
    static let shared = ThemeRecolorCache()

    private let cache = NSCache<NSString, NSImage>()
    private let ciContext = CIContext(options: [.useSoftwareRenderer: false])

    private init() {
        cache.countLimit = 48
    }

    func recoloredThumbnail(base: NSImage, key: String, palette: AppThemePalette) -> NSImage {
        if palette.id == .obsidian { return base }
        let fullKey = "\(key)::\(palette.cacheKey)" as NSString
        if let hit = cache.object(forKey: fullKey) {
            return hit
        }
        guard let cg = base.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let recoloredCG = applyPaletteLUT(to: cg, palette: palette) else {
            return base
        }
        let img = NSImage(cgImage: recoloredCG, size: NSSize(width: recoloredCG.width, height: recoloredCG.height))
        cache.setObject(img, forKey: fullKey)
        return img
    }

    /// Maps luminance smoothly across bgCanvas -> bgCard -> accentSecondary -> accent -> highlight.
    func applyPaletteLUT(to cgImage: CGImage, palette: AppThemePalette) -> CGImage? {
        let highlightHex = palette.isLight
            ? CustomThemePalette.shiftHex(palette.accentHex, by: 0.25)
            : palette.textPrimaryHex
        let stops: [(Double, Double, Double)] = [
            CustomThemePalette.rgb(hex: palette.bgCanvasHex),
            CustomThemePalette.rgb(hex: palette.bgCardHex),
            CustomThemePalette.rgb(hex: palette.accentSecondaryHex),
            CustomThemePalette.rgb(hex: palette.accentHex),
            CustomThemePalette.rgb(hex: highlightHex)
        ]

        let size = 32
        var cube = [Float](repeating: 0, count: size * size * size * 4)
        var offset = 0
        for b in 0..<size {
            let bf = Double(b) / Double(size - 1)
            for g in 0..<size {
                let gf = Double(g) / Double(size - 1)
                for r in 0..<size {
                    let rf = Double(r) / Double(size - 1)
                    let lum = 0.299 * rf + 0.587 * gf + 0.114 * bf
                    // Gentle power curve lifts mid-dark preset glows into the palette's accent stops
                    let curved = pow(max(0, min(1, lum)), 0.62)
                    let mapped = sampleStops(stops, t: curved)
                    // Blend slightly with original RGB so hues retain natural depth & crispness
                    let blend = 0.85
                    cube[offset + 0] = Float(mapped.0 * blend + rf * (1.0 - blend))
                    cube[offset + 1] = Float(mapped.1 * blend + gf * (1.0 - blend))
                    cube[offset + 2] = Float(mapped.2 * blend + bf * (1.0 - blend))
                    cube[offset + 3] = 1.0
                    offset += 4
                }
            }
        }

        let cubeData = Data(bytes: &cube, count: cube.count * MemoryLayout<Float>.size)
        guard let srgb = CGColorSpace(name: CGColorSpace.sRGB),
              let filter = CIFilter(name: "CIColorCubeWithColorSpace") else { return nil }
        filter.setValue(size, forKey: "inputCubeDimension")
        filter.setValue(cubeData, forKey: "inputCubeData")
        filter.setValue(srgb, forKey: "inputColorSpace")
        let ciIn = CIImage(cgImage: cgImage)
        filter.setValue(ciIn, forKey: kCIInputImageKey)
        guard let out = filter.outputImage else { return nil }
        return ciContext.createCGImage(out, from: ciIn.extent)
    }

    private func sampleStops(_ stops: [(Double, Double, Double)], t: Double) -> (Double, Double, Double) {
        let scaled = t * Double(stops.count - 1)
        let i0 = min(stops.count - 1, max(0, Int(floor(scaled))))
        let i1 = min(stops.count - 1, i0 + 1)
        let frac = scaled - Double(i0)
        let a = stops[i0]
        let b = stops[i1]
        return (a.0 + (b.0 - a.0) * frac, a.1 + (b.1 - a.1) * frac, a.2 + (b.2 - a.2) * frac)
    }
}

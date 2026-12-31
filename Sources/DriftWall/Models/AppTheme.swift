import SwiftUI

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

struct AppThemePalette: Equatable {
    let id: AppThemeID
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

    var swatchHexes: [String] {
        [bgCanvasHex, bgCardHex, accentHex, accentSecondaryHex]
    }

    var bgCanvas: Color { Color(hex: bgCanvasHex) }
    var bgPanel: Color { Color(hex: bgPanelHex) }
    var bgCard: Color { Color(hex: bgCardHex) }
    var bgElevated: Color { Color(hex: bgElevatedHex) }
    var accent: Color { Color(hex: accentHex) }
    var accentSecondary: Color { Color(hex: accentSecondaryHex) }
    var accentInk: Color { Color(hex: accentInkHex) }
    var success: Color { Color(hex: successHex) }
    var warning: Color { Color(hex: warningHex) }
    var danger: Color { Color(hex: dangerHex) }
    var textPrimary: Color { Color(hex: textPrimaryHex) }
    var textSecondary: Color { Color(hex: textSecondaryHex) }
    var textMuted: Color { Color(hex: textMutedHex) }
    var border: Color { (isLight ? Color.black : Color.white).opacity(borderAlpha) }
    var borderStrong: Color { (isLight ? Color.black : Color.white).opacity(borderStrongAlpha) }

    var accentGradient: LinearGradient {
        LinearGradient(
            colors: [accent, accentSecondary],
            startPoint: .leading,
            endPoint: .trailing
        )
    }

    static func palette(for id: AppThemeID) -> AppThemePalette {
        switch id {
        case .obsidian:
            return AppThemePalette(
                id: .obsidian, isLight: false,
                bgCanvasHex: "#0B0E14", bgPanelHex: "#111620", bgCardHex: "#151B27", bgElevatedHex: "#1A2231",
                accentHex: "#00D4FF", accentSecondaryHex: "#6D5DFF", accentInkHex: "#041019",
                successHex: "#28E09B", warningHex: "#FFB84D", dangerHex: "#FF5C75",
                textPrimaryHex: "#F0F4FF", textSecondaryHex: "#95A2B8", textMutedHex: "#66748B",
                borderAlpha: 0.08, borderStrongAlpha: 0.16
            )

        case .catppuccinMocha:
            return AppThemePalette(
                id: .catppuccinMocha, isLight: false,
                bgCanvasHex: "#11111B", bgPanelHex: "#181825", bgCardHex: "#1E1E2E", bgElevatedHex: "#313244",
                accentHex: "#CBA6F7", accentSecondaryHex: "#89DCEB", accentInkHex: "#11111B",
                successHex: "#A6E3A1", warningHex: "#F9E2AF", dangerHex: "#F38BA8",
                textPrimaryHex: "#CDD6F4", textSecondaryHex: "#A6ADC8", textMutedHex: "#7F849C",
                borderAlpha: 0.09, borderStrongAlpha: 0.18
            )

        case .catppuccinMacchiato:
            return AppThemePalette(
                id: .catppuccinMacchiato, isLight: false,
                bgCanvasHex: "#181926", bgPanelHex: "#1E2030", bgCardHex: "#24273A", bgElevatedHex: "#363A4F",
                accentHex: "#C6A0F6", accentSecondaryHex: "#91D7E3", accentInkHex: "#181926",
                successHex: "#A6DA95", warningHex: "#EED49F", dangerHex: "#ED8796",
                textPrimaryHex: "#CAD3F5", textSecondaryHex: "#A5ADCB", textMutedHex: "#8087A2",
                borderAlpha: 0.09, borderStrongAlpha: 0.18
            )

        case .catppuccinFrappe:
            return AppThemePalette(
                id: .catppuccinFrappe, isLight: false,
                bgCanvasHex: "#232634", bgPanelHex: "#292C3C", bgCardHex: "#303446", bgElevatedHex: "#414559",
                accentHex: "#CA9EE6", accentSecondaryHex: "#99D1DB", accentInkHex: "#232634",
                successHex: "#A6D189", warningHex: "#E5C890", dangerHex: "#E78284",
                textPrimaryHex: "#C6D0F5", textSecondaryHex: "#A5ADCE", textMutedHex: "#838BA7",
                borderAlpha: 0.10, borderStrongAlpha: 0.20
            )

        case .catppuccinLatte:
            return AppThemePalette(
                id: .catppuccinLatte, isLight: true,
                bgCanvasHex: "#EFF1F5", bgPanelHex: "#E6E9EF", bgCardHex: "#DCE0E8", bgElevatedHex: "#CCD0DA",
                accentHex: "#8839EF", accentSecondaryHex: "#1E66F5", accentInkHex: "#FFFFFF",
                successHex: "#40A02B", warningHex: "#DF8E1D", dangerHex: "#D20F39",
                textPrimaryHex: "#4C4F69", textSecondaryHex: "#5C5F77", textMutedHex: "#6C6F85",
                borderAlpha: 0.10, borderStrongAlpha: 0.20
            )

        case .gruvboxDark:
            return AppThemePalette(
                id: .gruvboxDark, isLight: false,
                bgCanvasHex: "#1D2021", bgPanelHex: "#282828", bgCardHex: "#32302F", bgElevatedHex: "#3C3836",
                accentHex: "#FE8019", accentSecondaryHex: "#FABD2F", accentInkHex: "#1D2021",
                successHex: "#B8BB26", warningHex: "#FABD2F", dangerHex: "#FB4934",
                textPrimaryHex: "#EBDBB2", textSecondaryHex: "#D5C4A1", textMutedHex: "#A89984",
                borderAlpha: 0.10, borderStrongAlpha: 0.20
            )

        case .nord:
            return AppThemePalette(
                id: .nord, isLight: false,
                bgCanvasHex: "#242933", bgPanelHex: "#2E3440", bgCardHex: "#3B4252", bgElevatedHex: "#434C5E",
                accentHex: "#88C0D0", accentSecondaryHex: "#81A1C1", accentInkHex: "#1D222B",
                successHex: "#A3BE8C", warningHex: "#EBCB8B", dangerHex: "#BF616A",
                textPrimaryHex: "#ECEFF4", textSecondaryHex: "#D8DEE9", textMutedHex: "#9DA9BE",
                borderAlpha: 0.10, borderStrongAlpha: 0.20
            )

        case .tokyoNight:
            return AppThemePalette(
                id: .tokyoNight, isLight: false,
                bgCanvasHex: "#13141C", bgPanelHex: "#1A1B26", bgCardHex: "#24283B", bgElevatedHex: "#2F354D",
                accentHex: "#7AA2F7", accentSecondaryHex: "#BB9AF7", accentInkHex: "#13141C",
                successHex: "#9ECE6A", warningHex: "#E0AF68", dangerHex: "#F7768E",
                textPrimaryHex: "#C0CAF5", textSecondaryHex: "#A9B1D6", textMutedHex: "#7882A4",
                borderAlpha: 0.09, borderStrongAlpha: 0.18
            )

        case .dracula:
            return AppThemePalette(
                id: .dracula, isLight: false,
                bgCanvasHex: "#1E1F29", bgPanelHex: "#282A36", bgCardHex: "#313444", bgElevatedHex: "#44475A",
                accentHex: "#BD93F9", accentSecondaryHex: "#FF79C6", accentInkHex: "#1E1F29",
                successHex: "#50FA7B", warningHex: "#F1FA8C", dangerHex: "#FF5555",
                textPrimaryHex: "#F8F8F2", textSecondaryHex: "#C8C9DC", textMutedHex: "#8E92B2",
                borderAlpha: 0.10, borderStrongAlpha: 0.20
            )

        case .rosePine:
            return AppThemePalette(
                id: .rosePine, isLight: false,
                bgCanvasHex: "#12101B", bgPanelHex: "#191724", bgCardHex: "#1F1D2E", bgElevatedHex: "#2A273F",
                accentHex: "#EBBCBA", accentSecondaryHex: "#C4A7E7", accentInkHex: "#191724",
                successHex: "#9CCFD8", warningHex: "#F6C177", dangerHex: "#EB6F92",
                textPrimaryHex: "#E0DEF4", textSecondaryHex: "#B8B5CE", textMutedHex: "#86829F",
                borderAlpha: 0.09, borderStrongAlpha: 0.18
            )
        }
    }
}

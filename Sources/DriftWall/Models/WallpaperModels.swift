import Foundation
import SwiftUI
import AppKit

enum WallpaperKind: String, Codable, CaseIterable, Identifiable {
    case gif
    case web

    var id: String { rawValue }

    var label: String {
        switch self {
        case .gif: return "GIF"
        case .web: return "WEB"
        }
    }

    var systemImage: String {
        switch self {
        case .gif: return "photo.stack.fill"
        case .web: return "globe"
        }
    }
}

enum FitMode: String, Codable, CaseIterable, Identifiable {
    case fill
    case fit
    case stretch
    case center

    var id: String { rawValue }

    var label: String {
        switch self {
        case .fill: return "Fill"
        case .fit: return "Fit"
        case .stretch: return "Stretch"
        case .center: return "Center"
        }
    }
}

enum LibraryFilter: String, CaseIterable, Identifiable {
    case all
    case gifs
    case web
    case favorites
    case presets

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return "Installed"
        case .gifs: return "GIFs"
        case .web: return "Web Pages"
        case .favorites: return "Favorites"
        case .presets: return "Built-in"
        }
    }

    var icon: String {
        switch self {
        case .all: return "square.grid.2x2.fill"
        case .gifs: return "sparkles.rectangle.stack"
        case .web: return "globe.americas.fill"
        case .favorites: return "heart.fill"
        case .presets: return "wand.and.stars"
        }
    }
}

enum SortOrder: String, CaseIterable, Identifiable {
    case newest
    case name
    case favorites
    case type

    var id: String { rawValue }

    var label: String {
        switch self {
        case .newest: return "Recently Added"
        case .name: return "Name (A–Z)"
        case .favorites: return "Favorites First"
        case .type: return "Type"
        }
    }
}

enum RotationScope: String, Codable, CaseIterable, Identifiable {
    case all
    case favorites
    case gifs
    case web

    var id: String { rawValue }

    var label: String {
        switch self {
        case .all: return "All Wallpapers"
        case .favorites: return "Favorites Only"
        case .gifs: return "GIFs Only"
        case .web: return "Web Pages Only"
        }
    }
}

enum AppSection: String, CaseIterable, Identifiable {
    case library
    case studio
    case community

    var id: String { rawValue }
}

enum SidebarWidgetID: String, Codable, CaseIterable, Identifiable {
    case playPause
    case mute
    case fps
    case next
    case theme
    case syncTheme
    case rotation
    case enable
    case fullscreenPause
    case checkUpdate

    var id: String { rawValue }

    /// Default bottom-left widgets. Refresh rate (`fps`) is intentionally excluded by default.
    static let defaultWidgets: [SidebarWidgetID] = [.playPause, .mute]

    var title: String {
        switch self {
        case .playPause: return "Play / Pause"
        case .mute: return "Mute Audio"
        case .fps: return "Refresh Rate (FPS)"
        case .next: return "Next Wallpaper"
        case .theme: return "Cycle Theme"
        case .syncTheme: return "Sync Presets to Theme"
        case .rotation: return "Playlist Cycle"
        case .enable: return "Enable / Disable Wallpaper"
        case .fullscreenPause: return "Pause on Fullscreen"
        case .checkUpdate: return "Check for Updates"
        }
    }

    var systemImage: String {
        switch self {
        case .playPause: return "playpause.fill"
        case .mute: return "speaker.wave.2.fill"
        case .fps: return "speedometer"
        case .next: return "forward.end.fill"
        case .theme: return "paintpalette.fill"
        case .syncTheme: return "sparkles"
        case .rotation: return "repeat"
        case .enable: return "power"
        case .fullscreenPause: return "macwindow.on.rectangle"
        case .checkUpdate: return "arrow.triangle.2.circlepath"
        }
    }
}

enum InspectorTab: String, CaseIterable, Identifiable {
    case adjust
    case visuals
    case source

    var id: String { rawValue }

    var label: String {
        switch self {
        case .adjust: return "Adjust"
        case .visuals: return "Visuals"
        case .source: return "Source"
        }
    }
}

enum PerformanceProfile: String, Codable, CaseIterable, Identifiable {
    case eco
    case balanced
    case smooth

    var id: String { rawValue }

    var label: String {
        switch self {
        case .eco: return "Eco (15 FPS)"
        case .balanced: return "Balanced (30 FPS)"
        case .smooth: return "Smooth (60 FPS)"
        }
    }

    var shortLabel: String {
        switch self {
        case .eco: return "15 FPS"
        case .balanced: return "30 FPS"
        case .smooth: return "60 FPS"
        }
    }

    var maxFPS: Int {
        switch self {
        case .eco: return 15
        case .balanced: return 30
        case .smooth: return 60
        }
    }

    var description: String {
        switch self {
        case .eco: return "Lowest GPU & battery draw for background motion"
        case .balanced: return "Smooth wallpaper motion with low GPU usage (recommended)"
        case .smooth: return "Full 60 FPS animation (higher GPU & power draw)"
        }
    }
}

struct WallpaperAdjustments: Codable, Equatable, Hashable {
    // Layout & transform
    var fitMode: FitMode = .fill
    var zoom: Double = 1.0
    var offsetX: Double = 0.0
    var offsetY: Double = 0.0
    var flipHorizontal: Bool = false
    var flipVertical: Bool = false

    // Visual grading
    var brightness: Double = 0.0
    var contrast: Double = 1.0
    var saturation: Double = 1.0
    var hueRotation: Double = 0.0
    var blurRadius: Double = 0.0
    var opacity: Double = 1.0
    var vignette: Double = 0.0
    var tintHex: String = "#00D4FF"
    var tintStrength: Double = 0.0
    var backdropHex: String = "#090B11"

    // GIF controls
    var playbackSpeed: Double = 1.0

    // Web controls
    var webZoom: Double = 1.0
    var scrollX: Double = 0.0
    var scrollY: Double = 0.0
    var hideScrollbars: Bool = true
    var interactiveMode: Bool = false
    var autoRefreshSeconds: Int = 0
    var muteAudio: Bool = true
    var useMobileUserAgent: Bool = false
    var customCSS: String = ""
    var customJS: String = ""

    static let `default` = WallpaperAdjustments()

    mutating func resetVisuals() {
        brightness = 0.0
        contrast = 1.0
        saturation = 1.0
        hueRotation = 0.0
        blurRadius = 0.0
        opacity = 1.0
        vignette = 0.0
        tintStrength = 0.0
    }

    mutating func resetLayout() {
        fitMode = .fill
        zoom = 1.0
        offsetX = 0.0
        offsetY = 0.0
        flipHorizontal = false
        flipVertical = false
        playbackSpeed = 1.0
        webZoom = 1.0
        scrollX = 0.0
        scrollY = 0.0
    }
}

struct WallpaperItem: Identifiable, Codable, Equatable, Hashable {
    var id: UUID
    var title: String
    var kind: WallpaperKind
    /// For bundled presets: filename inside Resources/Presets.
    /// For imported local files: relative filename inside Application Support/KinetiDesk/Media.
    /// For remote web pages: full https:// URL.
    var source: String
    var isBundledPreset: Bool
    var isLocalFile: Bool
    var isFavorite: Bool
    var tags: [String]
    var dateAdded: Date
    var width: Int?
    var height: Int?
    var frameCount: Int?
    var fileSizeBytes: Int64?
    var adjustments: WallpaperAdjustments

    var subtitleText: String {
        switch kind {
        case .gif:
            if let w = width, let h = height {
                if let f = frameCount, f > 1 {
                    return "\(w)×\(h) • \(f) frames"
                }
                return "\(w)×\(h)"
            }
            return isBundledPreset ? "Built-in GIF" : "Local GIF"
        case .web:
            if isBundledPreset {
                return "Live Shader Preset"
            }
            if isLocalFile {
                return source
            }
            return URL(string: source)?.host ?? source
        }
    }
}

struct AppSettings: Codable, Equatable {
    var isWallpaperEnabled: Bool = true
    var globalPaused: Bool = false
    var globalMuted: Bool = true
    var mirrorAllDisplays: Bool = true
    var autoApplyChanges: Bool = true
    var performanceProfile: PerformanceProfile = .balanced
    var pauseOnBattery: Bool = false
    var pauseOnLowPowerMode: Bool = true
    var pauseOnFullscreen: Bool = true
    var rotationEnabled: Bool = false
    var rotationIntervalMinutes: Int = 15
    var rotationShuffle: Bool = false
    var rotationScope: RotationScope = .favorites
    var keepRunningInMenuBar: Bool = true
    var showMenuBarIcon: Bool = true
    var autoCheckUpdates: Bool = true
    var skippedUpdateVersion: String? = nil
    var communityCatalogURL: String = "https://raw.githubusercontent.com/JoshTheD/Kinetidesk/main/community/catalog.json"
    var authorName: String = ""
    var themeID: AppThemeID = .obsidian
    var selectedCustomThemeID: UUID? = nil
    var customThemes: [CustomThemePalette] = []
    var syncPresetsToTheme: Bool = true
    var sidebarWidgets: [SidebarWidgetID] = SidebarWidgetID.defaultWidgets
    var reduceMotion: Bool = false
    var highContrast: Bool = false
    var largerControls: Bool = false
    var showFocusRings: Bool = true
    var showMatureContent: Bool = false
    var activeWallpaperByDisplay: [String: UUID] = [:]

    var activePalette: AppThemePalette {
        if let cid = selectedCustomThemeID,
           let custom = customThemes.first(where: { $0.id == cid }) {
            return custom.toAppThemePalette()
        }
        return themeID.palette
    }
    var lastSelectedDisplayKey: String = "ALL"

    static let allDisplaysKey = "ALL"

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        isWallpaperEnabled = try c.decodeIfPresent(Bool.self, forKey: .isWallpaperEnabled) ?? true
        globalPaused = try c.decodeIfPresent(Bool.self, forKey: .globalPaused) ?? false
        globalMuted = try c.decodeIfPresent(Bool.self, forKey: .globalMuted) ?? true
        mirrorAllDisplays = try c.decodeIfPresent(Bool.self, forKey: .mirrorAllDisplays) ?? true
        autoApplyChanges = try c.decodeIfPresent(Bool.self, forKey: .autoApplyChanges) ?? true
        performanceProfile = try c.decodeIfPresent(PerformanceProfile.self, forKey: .performanceProfile) ?? .balanced
        pauseOnBattery = try c.decodeIfPresent(Bool.self, forKey: .pauseOnBattery) ?? false
        pauseOnLowPowerMode = try c.decodeIfPresent(Bool.self, forKey: .pauseOnLowPowerMode) ?? true
        pauseOnFullscreen = try c.decodeIfPresent(Bool.self, forKey: .pauseOnFullscreen) ?? true
        rotationEnabled = try c.decodeIfPresent(Bool.self, forKey: .rotationEnabled) ?? false
        rotationIntervalMinutes = try c.decodeIfPresent(Int.self, forKey: .rotationIntervalMinutes) ?? 15
        rotationShuffle = try c.decodeIfPresent(Bool.self, forKey: .rotationShuffle) ?? false
        rotationScope = try c.decodeIfPresent(RotationScope.self, forKey: .rotationScope) ?? .favorites
        keepRunningInMenuBar = try c.decodeIfPresent(Bool.self, forKey: .keepRunningInMenuBar) ?? true
        showMenuBarIcon = try c.decodeIfPresent(Bool.self, forKey: .showMenuBarIcon) ?? true
        autoCheckUpdates = try c.decodeIfPresent(Bool.self, forKey: .autoCheckUpdates) ?? true
        skippedUpdateVersion = try c.decodeIfPresent(String.self, forKey: .skippedUpdateVersion)
        communityCatalogURL = try c.decodeIfPresent(String.self, forKey: .communityCatalogURL)
            ?? "https://raw.githubusercontent.com/JoshTheD/Kinetidesk/main/community/catalog.json"
        if communityCatalogURL.contains("JoshTheD/driftwall/") {
            communityCatalogURL = communityCatalogURL.replacingOccurrences(of: "JoshTheD/driftwall/", with: "JoshTheD/Kinetidesk/")
        }
        authorName = try c.decodeIfPresent(String.self, forKey: .authorName) ?? ""
        themeID = try c.decodeIfPresent(AppThemeID.self, forKey: .themeID) ?? .obsidian
        selectedCustomThemeID = try c.decodeIfPresent(UUID.self, forKey: .selectedCustomThemeID)
        customThemes = try c.decodeIfPresent([CustomThemePalette].self, forKey: .customThemes) ?? []
        syncPresetsToTheme = try c.decodeIfPresent(Bool.self, forKey: .syncPresetsToTheme) ?? true
        if let rawWidgets = try c.decodeIfPresent([String].self, forKey: .sidebarWidgets) {
            var seen = Set<SidebarWidgetID>()
            sidebarWidgets = rawWidgets.compactMap { SidebarWidgetID(rawValue: $0) }.filter { seen.insert($0).inserted }
        } else {
            sidebarWidgets = SidebarWidgetID.defaultWidgets
        }
        reduceMotion = try c.decodeIfPresent(Bool.self, forKey: .reduceMotion) ?? false
        highContrast = try c.decodeIfPresent(Bool.self, forKey: .highContrast) ?? false
        largerControls = try c.decodeIfPresent(Bool.self, forKey: .largerControls) ?? false
        showFocusRings = try c.decodeIfPresent(Bool.self, forKey: .showFocusRings) ?? true
        showMatureContent = try c.decodeIfPresent(Bool.self, forKey: .showMatureContent) ?? false
        activeWallpaperByDisplay = try c.decodeIfPresent([String: UUID].self, forKey: .activeWallpaperByDisplay) ?? [:]
        lastSelectedDisplayKey = try c.decodeIfPresent(String.self, forKey: .lastSelectedDisplayKey) ?? "ALL"
    }
}

struct DisplayInfo: Identifiable, Equatable {
    let id: String
    let name: String
    let resolutionText: String
    let aspectRatio: CGFloat
    let isMain: Bool
}

// MARK: - Color Hex Helpers

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r, g, b: Double
        switch cleaned.count {
        case 6:
            r = Double((int >> 16) & 0xFF) / 255.0
            g = Double((int >> 8) & 0xFF) / 255.0
            b = Double(int & 0xFF) / 255.0
        case 3:
            r = Double(((int >> 8) & 0xF) * 17) / 255.0
            g = Double(((int >> 4) & 0xF) * 17) / 255.0
            b = Double((int & 0xF) * 17) / 255.0
        default:
            r = 0.04; g = 0.05; b = 0.08
        }
        self.init(red: r, green: g, blue: b)
    }

    func toHexString() -> String {
        let nsColor = NSColor(self).usingColorSpace(.sRGB) ?? NSColor(red: 0, green: 0.83, blue: 1, alpha: 1)
        let r = Int(round(max(0, min(1, nsColor.redComponent)) * 255))
        let g = Int(round(max(0, min(1, nsColor.greenComponent)) * 255))
        let b = Int(round(max(0, min(1, nsColor.blueComponent)) * 255))
        return String(format: "#%02X%02X%02X", r, g, b)
    }
}

extension URL {
    /// Ensures user-typed website strings always have a valid scheme.
    static func normalizedWebURL(from raw: String) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if trimmed.hasPrefix("file://") {
            return URL(string: trimmed)
        }
        if trimmed.hasPrefix("/") {
            return URL(fileURLWithPath: trimmed)
        }
        if trimmed.contains("://") {
            return URL(string: trimmed)
        }
        return URL(string: "https://\(trimmed)")
    }
}

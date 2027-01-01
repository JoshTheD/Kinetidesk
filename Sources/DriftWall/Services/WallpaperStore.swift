import Foundation
import AppKit
import AVFoundation
import ImageIO

extension Notification.Name {
    static let kinetiDeskOpenSettings = Notification.Name("com.kinetidesk.openSettings")
}
import Combine

@MainActor
final class WallpaperStore: ObservableObject {
    @Published var items: [WallpaperItem] = []
    @Published var settings: AppSettings = AppSettings()
    @Published var statusBanner: String?

    private let fileManager = FileManager.default
    let appSupportURL: URL
    let mediaDirectoryURL: URL
    private let libraryFileURL: URL
    private let settingsFileURL: URL

    init(baseDirectoryURL: URL? = nil, seedPresets: Bool = true) {
        if let customBase = baseDirectoryURL {
            appSupportURL = customBase
        } else {
            let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            let newDir = base.appendingPathComponent("KinetiDesk", isDirectory: true)
            let legacyDir = base.appendingPathComponent("DriftWall", isDirectory: true)
            // Migrate saved library/settings/media seamlessly if upgrading from DriftWall
            if !fileManager.fileExists(atPath: newDir.path) && fileManager.fileExists(atPath: legacyDir.path) {
                try? fileManager.copyItem(at: legacyDir, to: newDir)
            }
            appSupportURL = newDir
        }
        mediaDirectoryURL = appSupportURL.appendingPathComponent("Media", isDirectory: true)
        libraryFileURL = appSupportURL.appendingPathComponent("library.json")
        settingsFileURL = appSupportURL.appendingPathComponent("settings.json")

        try? fileManager.createDirectory(at: mediaDirectoryURL, withIntermediateDirectories: true)
        load()
        DWTheme.current = settings.activePalette
        if seedPresets {
            seedBuiltInPresetsIfNeeded()
        }
        ensureDefaultActiveWallpaper()
    }

    // MARK: - Preset Resource Resolution

    func presetsDirectoryURL() -> URL? {
        if let bundled = Bundle.main.resourceURL?.appendingPathComponent("Presets", isDirectory: true),
           fileManager.fileExists(atPath: bundled.path) {
            return bundled
        }
        // Fallback when running from `swift run` or standalone test binary
        let cwd = URL(fileURLWithPath: fileManager.currentDirectoryPath).appendingPathComponent("Resources/Presets", isDirectory: true)
        if fileManager.fileExists(atPath: cwd.path) {
            return cwd
        }
        let execParent = Bundle.main.executableURL?
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Resources/Presets", isDirectory: true)
        if let p = execParent, fileManager.fileExists(atPath: p.path) {
            return p
        }
        return nil
    }

    func resolveURL(for item: WallpaperItem) -> URL? {
        if item.isBundledPreset {
            return presetsDirectoryURL()?.appendingPathComponent(item.source)
        }
        if item.isLocalFile {
            let local = mediaDirectoryURL.appendingPathComponent(item.source)
            if fileManager.fileExists(atPath: local.path) {
                return local
            }
            let direct = URL(fileURLWithPath: item.source)
            if fileManager.fileExists(atPath: direct.path) {
                return direct
            }
            return nil
        }
        return URL.normalizedWebURL(from: item.source)
    }

    // MARK: - Persistence

    private func load() {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let data = try? Data(contentsOf: libraryFileURL),
           let loaded = try? decoder.decode([WallpaperItem].self, from: data) {
            items = loaded
        }
        if let data = try? Data(contentsOf: settingsFileURL),
           let loaded = try? decoder.decode(AppSettings.self, from: data) {
            settings = loaded
        }
    }

    func saveLibrary() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(items) {
            try? data.write(to: libraryFileURL, options: .atomic)
        }
    }

    func saveSettings() {
        DWTheme.current = settings.activePalette
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(settings) {
            try? data.write(to: settingsFileURL, options: .atomic)
        }
    }

    private func seedBuiltInPresetsIfNeeded() {
        let existingSources = Set(items.filter { $0.isBundledPreset }.map { $0.source })
        let presetDefinitions: [(title: String, kind: WallpaperKind, file: String, tags: [String], favorite: Bool, interactive: Bool)] = [
            ("Aurora Drift", .web, "aurora_drift.html", ["aurora", "shader", "interactive", "night"], true, true),
            ("Prism Wave", .gif, "prism_wave.gif", ["abstract", "neon", "loop", "waves"], true, false),
            ("Neon Synth Grid", .web, "neon_synth_grid.html", ["synthwave", "retro", "horizon", "grid"], false, false),
            ("Starfall Bokeh", .gif, "starfall_bokeh.gif", ["bokeh", "stars", "ambient", "dark"], false, false),
            ("Minimal Glass Clock", .web, "minimal_glass_clock.html", ["clock", "minimal", "glass", "widget"], true, false),
            ("Rainy Lo-Fi Window", .web, "rainy_lofi_window.html", ["rain", "lofi", "cozy", "city"], false, false)
        ]

        var changed = false
        for def in presetDefinitions where !existingSources.contains(def.file) {
            var adj = WallpaperAdjustments.default
            adj.interactiveMode = def.interactive

            var width: Int?
            var height: Int?
            var frameCount: Int?
            var fileSize: Int64?

            if def.kind == .gif, let url = presetsDirectoryURL()?.appendingPathComponent(def.file),
               let meta = GIFDecoder.shared.metadata(for: url) {
                width = meta.width
                height = meta.height
                frameCount = meta.frameCount
                fileSize = meta.fileSizeBytes
            }

            let item = WallpaperItem(
                id: UUID(),
                title: def.title,
                kind: def.kind,
                source: def.file,
                isBundledPreset: true,
                isLocalFile: true,
                isFavorite: def.favorite,
                tags: def.tags,
                dateAdded: Date(),
                width: width,
                height: height,
                frameCount: frameCount,
                fileSizeBytes: fileSize,
                adjustments: adj
            )
            items.append(item)
            changed = true
        }
        if changed {
            saveLibrary()
        }
    }

    private func ensureDefaultActiveWallpaper() {
        if settings.activeWallpaperByDisplay.isEmpty, let first = items.first {
            settings.activeWallpaperByDisplay[AppSettings.allDisplaysKey] = first.id
            saveSettings()
        }
    }

    // MARK: - CRUD & Import

    @discardableResult
    func importLocalGIF(from sourceURL: URL, customTitle: String? = nil) throws -> WallpaperItem {
        let accessed = sourceURL.startAccessingSecurityScopedResource()
        defer { if accessed { sourceURL.stopAccessingSecurityScopedResource() } }

        let filename = "\(UUID().uuidString).gif"
        let dest = mediaDirectoryURL.appendingPathComponent(filename)
        try fileManager.copyItem(at: sourceURL, to: dest)

        let meta = GIFDecoder.shared.metadata(for: dest)
        let colors = ColorPaletteExtractor.extract(from: dest)
        let baseName = customTitle?.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = (baseName?.isEmpty == false) ? baseName! : sourceURL.deletingPathExtension().lastPathComponent

        let item = WallpaperItem(
            id: UUID(),
            title: title,
            kind: .gif,
            source: filename,
            isBundledPreset: false,
            isLocalFile: true,
            isFavorite: false,
            tags: ["imported", "gif"],
            dateAdded: Date(),
            width: meta?.width,
            height: meta?.height,
            frameCount: meta?.frameCount,
            fileSizeBytes: meta?.fileSizeBytes,
            dominantColors: colors.isEmpty ? nil : colors,
            adjustments: .default
        )
        items.insert(item, at: 0)
        saveLibrary()
        showToast("Imported GIF: \(item.title)")
        return item
    }

    @discardableResult
    func importLocalVideo(from sourceURL: URL, customTitle: String? = nil) throws -> WallpaperItem {
        let accessed = sourceURL.startAccessingSecurityScopedResource()
        defer { if accessed { sourceURL.stopAccessingSecurityScopedResource() } }

        let ext = sourceURL.pathExtension.isEmpty ? "mp4" : sourceURL.pathExtension.lowercased()
        let filename = "\(UUID().uuidString).\(ext)"
        let dest = mediaDirectoryURL.appendingPathComponent(filename)
        try fileManager.copyItem(at: sourceURL, to: dest)

        let asset = AVURLAsset(url: dest)
        var w: Int?
        var h: Int?
        if let track = asset.tracks(withMediaType: .video).first {
            let sz = track.naturalSize.applying(track.preferredTransform)
            w = Int(abs(sz.width))
            h = Int(abs(sz.height))
        }
        let attrs = try? fileManager.attributesOfItem(atPath: dest.path)
        let sizeBytes = (attrs?[.size] as? NSNumber)?.int64Value
        let colors = ColorPaletteExtractor.extract(from: dest)
        let baseName = customTitle?.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = (baseName?.isEmpty == false) ? baseName! : sourceURL.deletingPathExtension().lastPathComponent

        let item = WallpaperItem(
            id: UUID(),
            title: title,
            kind: .video,
            source: filename,
            isBundledPreset: false,
            isLocalFile: true,
            isFavorite: false,
            tags: ["imported", "video", ext],
            dateAdded: Date(),
            width: w,
            height: h,
            frameCount: nil,
            fileSizeBytes: sizeBytes,
            dominantColors: colors.isEmpty ? nil : colors,
            adjustments: .default
        )
        items.insert(item, at: 0)
        saveLibrary()
        showToast("Imported Video: \(item.title)")
        return item
    }

    @discardableResult
    func importLocalImage(from sourceURL: URL, customTitle: String? = nil) throws -> WallpaperItem {
        let accessed = sourceURL.startAccessingSecurityScopedResource()
        defer { if accessed { sourceURL.stopAccessingSecurityScopedResource() } }

        let ext = sourceURL.pathExtension.isEmpty ? "png" : sourceURL.pathExtension.lowercased()
        let filename = "\(UUID().uuidString).\(ext)"
        let dest = mediaDirectoryURL.appendingPathComponent(filename)
        try fileManager.copyItem(at: sourceURL, to: dest)

        var w: Int?
        var h: Int?
        if let src = CGImageSourceCreateWithURL(dest as CFURL, nil),
           let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any] {
            w = props[kCGImagePropertyPixelWidth] as? Int
            h = props[kCGImagePropertyPixelHeight] as? Int
        }
        let attrs = try? fileManager.attributesOfItem(atPath: dest.path)
        let sizeBytes = (attrs?[.size] as? NSNumber)?.int64Value
        let colors = ColorPaletteExtractor.extract(from: dest)
        let baseName = customTitle?.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = (baseName?.isEmpty == false) ? baseName! : sourceURL.deletingPathExtension().lastPathComponent

        let item = WallpaperItem(
            id: UUID(),
            title: title,
            kind: .image,
            source: filename,
            isBundledPreset: false,
            isLocalFile: true,
            isFavorite: false,
            tags: ["imported", "image", ext],
            dateAdded: Date(),
            width: w,
            height: h,
            frameCount: 1,
            fileSizeBytes: sizeBytes,
            dominantColors: colors.isEmpty ? nil : colors,
            adjustments: .default
        )
        items.insert(item, at: 0)
        saveLibrary()
        showToast("Imported Image: \(item.title)")
        return item
    }

    @discardableResult
    func importLocalHTML(from sourceURL: URL, customTitle: String? = nil) throws -> WallpaperItem {
        let accessed = sourceURL.startAccessingSecurityScopedResource()
        defer { if accessed { sourceURL.stopAccessingSecurityScopedResource() } }

        let ext = sourceURL.pathExtension.isEmpty ? "html" : sourceURL.pathExtension
        let filename = "\(UUID().uuidString).\(ext)"
        let dest = mediaDirectoryURL.appendingPathComponent(filename)
        try fileManager.copyItem(at: sourceURL, to: dest)

        let baseName = customTitle?.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = (baseName?.isEmpty == false) ? baseName! : sourceURL.deletingPathExtension().lastPathComponent

        let item = WallpaperItem(
            id: UUID(),
            title: title,
            kind: .web,
            source: filename,
            isBundledPreset: false,
            isLocalFile: true,
            isFavorite: false,
            tags: ["html", "local"],
            dateAdded: Date(),
            width: nil,
            height: nil,
            frameCount: nil,
            fileSizeBytes: nil,
            adjustments: .default
        )
        items.insert(item, at: 0)
        saveLibrary()
        showToast("Imported Web Page: \(item.title)")
        return item
    }

    @discardableResult
    func addWebsite(urlString: String, title: String, interactive: Bool = false, hideScrollbars: Bool = true, autoRefreshSeconds: Int = 0) -> WallpaperItem? {
        guard let url = URL.normalizedWebURL(from: urlString) else { return nil }
        let cleanedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalTitle = cleanedTitle.isEmpty ? (url.host ?? "Web Wallpaper") : cleanedTitle

        var adj = WallpaperAdjustments.default
        adj.interactiveMode = interactive
        adj.hideScrollbars = hideScrollbars
        adj.autoRefreshSeconds = autoRefreshSeconds

        let item = WallpaperItem(
            id: UUID(),
            title: finalTitle,
            kind: .web,
            source: url.absoluteString,
            isBundledPreset: false,
            isLocalFile: false,
            isFavorite: false,
            tags: ["web"],
            dateAdded: Date(),
            width: nil,
            height: nil,
            frameCount: nil,
            fileSizeBytes: nil,
            adjustments: adj
        )
        items.insert(item, at: 0)
        saveLibrary()
        showToast("Added Website: \(item.title)")
        return item
    }

    func downloadAndImportGIF(from rawURL: String, title: String) async throws -> WallpaperItem {
        guard let url = URL.normalizedWebURL(from: rawURL) else {
            throw NSError(domain: "KinetiDesk", code: 400, userInfo: [NSLocalizedDescriptionKey: "Please enter a valid GIF URL."])
        }
        let (tempURL, response) = try await URLSession.shared.download(from: url)
        defer { try? fileManager.removeItem(at: tempURL) }
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw NSError(domain: "KinetiDesk", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "Server returned HTTP \(http.statusCode)."])
        }
        // Validate GIF magic bytes (GIF87a / GIF89a) so error pages aren't imported as broken wallpapers
        if let handle = try? FileHandle(forReadingFrom: tempURL),
           let header = try? handle.read(upToCount: 6),
           let sig = String(data: header, encoding: .ascii),
           !sig.hasPrefix("GIF8") {
            try? handle.close()
            throw NSError(domain: "KinetiDesk", code: 415, userInfo: [NSLocalizedDescriptionKey: "URL did not return a valid GIF file."])
        }
        let finalTitle = title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? url.deletingPathExtension().lastPathComponent
            : title
        let item = try importLocalGIF(from: tempURL, customTitle: finalTitle)
        return item
    }

    func replaceLocalGIF(for id: UUID, with sourceURL: URL) throws {
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        let accessed = sourceURL.startAccessingSecurityScopedResource()
        defer { if accessed { sourceURL.stopAccessingSecurityScopedResource() } }

        let filename = "\(UUID().uuidString).gif"
        let dest = mediaDirectoryURL.appendingPathComponent(filename)
        try fileManager.copyItem(at: sourceURL, to: dest)
        let meta = GIFDecoder.shared.metadata(for: dest)

        let old = items[idx]
        if !old.isBundledPreset && old.isLocalFile {
            try? fileManager.removeItem(at: mediaDirectoryURL.appendingPathComponent(old.source))
        }
        items[idx].source = filename
        items[idx].isBundledPreset = false
        items[idx].isLocalFile = true
        items[idx].width = meta?.width
        items[idx].height = meta?.height
        items[idx].frameCount = meta?.frameCount
        items[idx].fileSizeBytes = meta?.fileSizeBytes
        saveLibrary()
        showToast("Updated GIF source")
    }

    func update(_ item: WallpaperItem) {
        guard let idx = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[idx] = item
        saveLibrary()
    }

    func toggleFavorite(_ id: UUID) {
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        items[idx].isFavorite.toggle()
        saveLibrary()
    }

    func duplicate(_ id: UUID) -> WallpaperItem? {
        guard let original = items.first(where: { $0.id == id }) else { return nil }
        var copy = original
        copy.id = UUID()
        copy.title = "\(original.title) Copy"
        copy.dateAdded = Date()
        if !original.isBundledPreset && original.isLocalFile {
            let ext = URL(fileURLWithPath: original.source).pathExtension
            let newName = "\(UUID().uuidString).\(ext.isEmpty ? "gif" : ext)"
            let src = mediaDirectoryURL.appendingPathComponent(original.source)
            let dst = mediaDirectoryURL.appendingPathComponent(newName)
            if (try? fileManager.copyItem(at: src, to: dst)) != nil {
                copy.source = newName
            }
        }
        items.insert(copy, at: 0)
        saveLibrary()
        showToast("Duplicated \(original.title)")
        return copy
    }

    func delete(_ id: UUID) {
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        let item = items[idx]
        if !item.isBundledPreset && item.isLocalFile {
            let fileURL = mediaDirectoryURL.appendingPathComponent(item.source)
            try? fileManager.removeItem(at: fileURL)
        }
        items.remove(at: idx)
        settings.activeWallpaperByDisplay = settings.activeWallpaperByDisplay.filter { $0.value != id }
        saveLibrary()
        saveSettings()
        showToast("Removed \(item.title)")
    }

    func item(for id: UUID?) -> WallpaperItem? {
        guard let id = id else { return nil }
        return items.first(where: { $0.id == id })
    }

    func mediaFolderSizeString() -> String {
        guard let enumerator = fileManager.enumerator(at: mediaDirectoryURL, includingPropertiesForKeys: [.fileSizeKey]) else {
            return "0 KB"
        }
        var total: Int64 = 0
        for case let fileURL as URL in enumerator {
            if let size = (try? fileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize) {
                total += Int64(size)
            }
        }
        return ByteCountFormatter.string(fromByteCount: total, countStyle: .file)
    }

    // MARK: - Custom Color Palettes

    @discardableResult
    func importCustomTheme(from fileURL: URL) throws -> CustomThemePalette {
        let accessed = fileURL.startAccessingSecurityScopedResource()
        defer { if accessed { fileURL.stopAccessingSecurityScopedResource() } }
        let data = try Data(contentsOf: fileURL)
        let fallback = fileURL.deletingPathExtension().lastPathComponent
        let palette = try CustomThemePalette.parse(from: data, fallbackName: fallback)
        settings.customThemes.append(palette)
        settings.selectedCustomThemeID = palette.id
        saveSettings()
        showToast("Imported theme: \(palette.name)")
        return palette
    }

    func saveCustomTheme(_ palette: CustomThemePalette, select: Bool = true) {
        if let idx = settings.customThemes.firstIndex(where: { $0.id == palette.id }) {
            settings.customThemes[idx] = palette
        } else {
            settings.customThemes.append(palette)
        }
        if select {
            settings.selectedCustomThemeID = palette.id
        }
        saveSettings()
        showToast("Saved theme: \(palette.name)")
    }

    func deleteCustomTheme(_ id: UUID) {
        settings.customThemes.removeAll { $0.id == id }
        if settings.selectedCustomThemeID == id {
            settings.selectedCustomThemeID = nil
        }
        saveSettings()
        showToast("Removed custom theme")
    }

    func selectBuiltInTheme(_ id: AppThemeID) {
        settings.selectedCustomThemeID = nil
        settings.themeID = id
        saveSettings()
    }

    func selectCustomTheme(_ id: UUID) {
        settings.selectedCustomThemeID = id
        saveSettings()
    }

    // MARK: - Sidebar Quick Widgets

    func toggleSidebarWidget(_ id: SidebarWidgetID) {
        if let idx = settings.sidebarWidgets.firstIndex(of: id) {
            settings.sidebarWidgets.remove(at: idx)
        } else {
            settings.sidebarWidgets.append(id)
        }
        saveSettings()
    }

    func moveSidebarWidget(_ id: SidebarWidgetID, offset: Int) {
        guard let idx = settings.sidebarWidgets.firstIndex(of: id) else { return }
        let target = idx + offset
        guard settings.sidebarWidgets.indices.contains(target) else { return }
        settings.sidebarWidgets.swapAt(idx, target)
        saveSettings()
    }

    func resetSidebarWidgets() {
        settings.sidebarWidgets = SidebarWidgetID.defaultWidgets
        saveSettings()
        showToast("Sidebar widgets reset to default")
    }

    func clearUnusedMediaFiles() {
        let used = Set(items.filter { !$0.isBundledPreset && $0.isLocalFile }.map { $0.source })
        guard let files = try? fileManager.contentsOfDirectory(at: mediaDirectoryURL, includingPropertiesForKeys: nil) else { return }
        var removed = 0
        for file in files where !used.contains(file.lastPathComponent) {
            if (try? fileManager.removeItem(at: file)) != nil {
                removed += 1
            }
        }
        showToast(removed > 0 ? "Cleaned \(removed) unused file(s)" : "Media cache is already clean")
    }

    private var toastToken: UUID = UUID()

    func showToast(_ message: String) {
        let token = UUID()
        toastToken = token
        statusBanner = message
        if let win = NSApp.mainWindow ?? NSApp.keyWindow {
            NSAccessibility.post(element: win, notification: .announcementRequested, userInfo: [
                .announcement: message,
                .priority: NSAccessibilityPriorityLevel.medium.rawValue
            ])
        }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_600_000_000)
            if self.toastToken == token {
                self.statusBanner = nil
            }
        }
    }
}

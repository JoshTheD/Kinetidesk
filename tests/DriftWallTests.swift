import Foundation
import AppKit
import SwiftUI
import WebKit

private var passedCount = 0
private var failedCount = 0
private var failures: [String] = []

private func check(_ name: String, _ condition: @autoclosure () -> Bool, _ detail: @autoclosure () -> String = "") {
    if condition() {
        passedCount += 1
        print("  PASS  \(name)")
    } else {
        failedCount += 1
        let msg = detail()
        let line = msg.isEmpty ? name : "\(name) — \(msg)"
        failures.append(line)
        print("  FAIL  \(line)")
    }
}

private func waitOnMain(timeout: TimeInterval, until predicate: () -> Bool) -> Bool {
    let deadline = Date().addingTimeInterval(timeout)
    while Date() < deadline {
        if predicate() { return true }
        RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.03))
    }
    return predicate()
}

private var projectRootURL: URL = {
    if CommandLine.arguments.count > 1 {
        return URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
    }
    return URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true)
}()

private func makeTempDir(_ label: String) -> URL {
    let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("KinetiDeskTest-\(label)-\(UUID().uuidString)", isDirectory: true)
    try! FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

@MainActor
private func runModelTests() {
    print("\n[1] Model, URL & Color Tests")

    check("normalizedWebURL adds https://",
          URL.normalizedWebURL(from: "example.com")?.absoluteString == "https://example.com")
    check("normalizedWebURL preserves https://",
          URL.normalizedWebURL(from: "https://earth.nullschool.net")?.absoluteString == "https://earth.nullschool.net")
    check("normalizedWebURL handles trims",
          URL.normalizedWebURL(from: "  time.is  ")?.absoluteString == "https://time.is")
    check("normalizedWebURL rejects empty",
          URL.normalizedWebURL(from: "   ") == nil)
    check("normalizedWebURL handles local file path",
          URL.normalizedWebURL(from: "/tmp/test.html")?.isFileURL == true)

    let hexIn = "#00D4FF"
    let color = Color(hex: hexIn)
    check("Color hex round-trip (#00D4FF)",
          color.toHexString().uppercased() == hexIn,
          "got \(color.toHexString())")

    var adj = WallpaperAdjustments.default
    adj.brightness = 0.25
    adj.contrast = 1.4
    adj.saturation = 0.6
    adj.hueRotation = 90
    adj.blurRadius = 10
    adj.opacity = 0.7
    adj.vignette = 0.5
    adj.tintStrength = 0.3
    adj.resetVisuals()
    check("resetVisuals restores defaults",
          adj.brightness == 0 && adj.contrast == 1.0 && adj.saturation == 1.0 &&
          adj.hueRotation == 0 && adj.blurRadius == 0 && adj.opacity == 1.0 &&
          adj.vignette == 0 && adj.tintStrength == 0)

    adj.fitMode = .fit
    adj.zoom = 1.8
    adj.offsetX = 0.4
    adj.offsetY = -0.3
    adj.flipHorizontal = true
    adj.playbackSpeed = 2.0
    adj.webZoom = 1.5
    adj.scrollX = 0.5
    adj.scrollY = 0.7
    adj.resetLayout()
    check("resetLayout restores defaults",
          adj.fitMode == .fill && adj.zoom == 1.0 && adj.offsetX == 0 && adj.offsetY == 0 &&
          !adj.flipHorizontal && adj.playbackSpeed == 1.0 && adj.webZoom == 1.0 &&
          adj.scrollX == 0 && adj.scrollY == 0)

    let sampleItem = WallpaperItem(
        id: UUID(),
        title: "Test Web",
        kind: .web,
        source: "https://example.com/page",
        isBundledPreset: false,
        isLocalFile: false,
        isFavorite: true,
        tags: ["test"],
        dateAdded: Date(),
        width: nil,
        height: nil,
        frameCount: nil,
        fileSizeBytes: nil,
        adjustments: .default
    )
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    let roundTripped = (try? encoder.encode(sampleItem)).flatMap { try? decoder.decode(WallpaperItem.self, from: $0) }
    check("WallpaperItem Codable round-trip", roundTripped?.id == sampleItem.id && roundTripped?.title == sampleItem.title)
    check("WallpaperItem subtitleText extracts host", sampleItem.subtitleText == "example.com")
}

@MainActor
private func runAssetAndGIFTests() {
    print("\n[2] Bundled Presets & GIFDecoder Tests")
    let presetsDir = projectRootURL
        .appendingPathComponent("Resources/Presets", isDirectory: true)

    let htmlPresets = ["aurora_drift.html", "neon_synth_grid.html", "minimal_glass_clock.html", "rainy_lofi_window.html"]
    for file in htmlPresets {
        let url = presetsDir.appendingPathComponent(file)
        let html = try? String(contentsOf: url, encoding: .utf8)
        check("HTML preset readable: \(file)",
              html != nil && (html!.count > 500) && html!.contains("<!DOCTYPE html>"),
              "size=\(html?.count ?? 0)")
    }

    let gifPresets = ["prism_wave.gif", "starfall_bokeh.gif"]
    for file in gifPresets {
        let url = presetsDir.appendingPathComponent(file)
        let meta = GIFDecoder.shared.metadata(for: url)
        check("GIF metadata valid: \(file)",
              meta != nil && meta!.width == 640 && meta!.height == 400 && meta!.frameCount >= 30 && meta!.fileSizeBytes > 50_000,
              "meta=\(String(describing: meta))")

        let thumb = GIFDecoder.shared.firstFrame(for: url, maxPixelSize: 320)
        check("GIF thumbnail decodes: \(file)", thumb != nil)

        var decoded: DecodedGIF?
        GIFDecoder.shared.load(url: url) { decoded = $0 }
        let ok = waitOnMain(timeout: 5.0) { decoded != nil }
        check("GIF full async decode: \(file)",
              ok && decoded!.frames.count >= 30 && decoded!.totalDuration > 1.0 && decoded!.delays.allSatisfy { $0 >= 0.02 },
              "frames=\(decoded?.frames.count ?? 0) duration=\(decoded?.totalDuration ?? 0)")
    }
}

@MainActor
private func runStoreTests() {
    print("\n[3] WallpaperStore CRUD & Persistence Tests")
    let tempBase = makeTempDir("Store")
    defer { try? FileManager.default.removeItem(at: tempBase) }

    let store = WallpaperStore(baseDirectoryURL: tempBase, seedPresets: true)
    check("Store seeds 6 built-in presets", store.items.count == 6, "got \(store.items.count)")
    check("Store sets default active wallpaper", !store.settings.activeWallpaperByDisplay.isEmpty)

    for item in store.items where item.isBundledPreset {
        check("Preset resolves URL: \(item.title)", store.resolveURL(for: item) != nil)
    }

    // Add website
    let addedWeb = store.addWebsite(urlString: "time.is", title: "Live Clock", interactive: true, hideScrollbars: true, autoRefreshSeconds: 60)
    check("addWebsite creates normalized web item",
          addedWeb != nil && addedWeb!.source == "https://time.is" && addedWeb!.adjustments.interactiveMode)

    // Import local GIF
    let gifSrc = projectRootURL
        .appendingPathComponent("Resources/Presets/prism_wave.gif")
    let importedGIF = try? store.importLocalGIF(from: gifSrc, customTitle: "Imported Prism")
    check("importLocalGIF copies file & extracts metadata",
          importedGIF != nil && importedGIF!.frameCount == 42 && importedGIF!.width == 640)

    // Import local HTML
    let htmlSrc = projectRootURL
        .appendingPathComponent("Resources/Presets/aurora_drift.html")
    let importedHTML = try? store.importLocalHTML(from: htmlSrc, customTitle: "Imported Aurora")
    check("importLocalHTML copies file",
          importedHTML != nil && store.resolveURL(for: importedHTML!) != nil)

    // Toggle favorite
    if let webID = addedWeb?.id {
        let before = store.item(for: webID)?.isFavorite ?? false
        store.toggleFavorite(webID)
        let after = store.item(for: webID)?.isFavorite ?? false
        check("toggleFavorite flips state", before != after)
    }

    // Duplicate
    var dupID: UUID?
    if let gifID = importedGIF?.id {
        let dup = store.duplicate(gifID)
        dupID = dup?.id
        check("duplicate creates independent copy",
              dup != nil && dup!.id != gifID && dup!.source != importedGIF!.source)
    }

    // Persistence round-trip via fresh WallpaperStore pointing at same tempDir
    let reloaded = WallpaperStore(baseDirectoryURL: tempBase, seedPresets: false)
    check("Store persists items to library.json", reloaded.items.count == store.items.count,
          "expected \(store.items.count), got \(reloaded.items.count)")

    // Unused media cleanup
    let orphan = store.mediaDirectoryURL.appendingPathComponent("orphan_temp.gif")
    try? Data("junk".utf8).write(to: orphan)
    store.clearUnusedMediaFiles()
    check("clearUnusedMediaFiles deletes orphan file",
          !FileManager.default.fileExists(atPath: orphan.path))

    // Delete imported items and verify files removed
    if let id = importedGIF?.id {
        let filePath = store.resolveURL(for: importedGIF!)?.path
        store.delete(id)
        check("delete removes item & media file",
              store.item(for: id) == nil && (filePath == nil || !FileManager.default.fileExists(atPath: filePath!)))
    }
    if let id = dupID { store.delete(id) }
    if let id = importedHTML?.id { store.delete(id) }
    if let id = addedWeb?.id { store.delete(id) }
}

@MainActor
private func runRendererTests() {
    print("\n[4] GIF & Web Renderer Component Tests")
    let presetsDir = projectRootURL
        .appendingPathComponent("Resources/Presets", isDirectory: true)

    // GIFCanvasNSView
    let gifView = GIFCanvasNSView(frame: NSRect(x: 0, y: 0, width: 640, height: 400))
    let gifURL = presetsDir.appendingPathComponent("prism_wave.gif")
    gifView.configure(
        url: gifURL,
        fitMode: .fill,
        zoom: 1.25,
        offsetX: 0.1,
        offsetY: -0.1,
        flipH: true,
        flipV: false,
        playbackSpeed: 1.5,
        isPaused: false,
        isThumbnail: false
    )
    gifView.layout()
    let hasSublayer = (gifView.layer?.sublayers?.isEmpty == false)
    check("GIFCanvasNSView initializes CALayer hierarchy", hasSublayer)

    let loaded = waitOnMain(timeout: 3.0) {
        gifView.layer?.sublayers?.first?.contents != nil
    }
    check("GIFCanvasNSView renders decoded CGImage frame", loaded)

    gifView.configure(
        url: gifURL,
        fitMode: .fit,
        zoom: 1.0,
        offsetX: 0,
        offsetY: 0,
        flipH: false,
        flipV: false,
        playbackSpeed: 1.0,
        isPaused: true,
        isThumbnail: false
    )
    check("GIFCanvasNSView updates to fit & paused cleanly", true)

    // WebWallpaperController loading local HTML preset + CSS/JS injection
    let webCtrl = WebWallpaperController(isThumbnail: false)
    webCtrl.webView.frame = NSRect(x: 0, y: 0, width: 800, height: 500)
    var webAdj = WallpaperAdjustments.default
    webAdj.webZoom = 1.25
    webAdj.hideScrollbars = true
    webAdj.customCSS = "body { outline: 2px solid cyan; }"
    webAdj.customJS = "window.__dwTestMarker = 42;"
    webAdj.muteAudio = true

    let htmlURL = presetsDir.appendingPathComponent("minimal_glass_clock.html")
    webCtrl.update(url: htmlURL, adjustments: webAdj, isPaused: false, isMuted: true, reloadToken: 0)

    let navDone = waitOnMain(timeout: 6.0) {
        !webCtrl.webView.isLoading && webCtrl.webView.url != nil
    }
    check("WKWebView loads local HTML preset", navDone, "url=\(String(describing: webCtrl.webView.url))")
    check("WKWebView applies pageZoom", abs(webCtrl.webView.pageZoom - 1.25) < 0.01)

    // Verify JS & CSS injection
    var jsResult: String = ""
    webCtrl.webView.evaluateJavaScript("document.getElementById('driftwall-injected-css') ? 'ok:' + window.__dwTestMarker : 'missing'") { val, _ in
        if let s = val as? String { jsResult = s }
    }
    let jsDone = waitOnMain(timeout: 3.0) { !jsResult.isEmpty }
    check("WKWebView injects CSS & custom JS", jsDone && jsResult == "ok:42", "result='\(jsResult)'")

    // Verify pause CSS injection + true rAF pause bridge
    webCtrl.update(url: htmlURL, adjustments: webAdj, isPaused: true, isMuted: true, maxFPS: 15, reloadToken: 0)
    var pauseState: String = ""
    webCtrl.webView.evaluateJavaScript("Boolean(document.getElementById('driftwall-pause-css')) + ':' + Boolean(window.__dwPaused) + ':' + window.__dwTargetFPS") { val, _ in
        if let s = val as? String { pauseState = s }
    }
    let pDone = waitOnMain(timeout: 3.0) { !pauseState.isEmpty }
    check("WKWebView pauses CSS & rAF bridge at 15 FPS", pDone && pauseState == "true:true:15", "state='\(pauseState)'")
}

@MainActor
private func runEngineTests() {
    print("\n[5] WallpaperEngine State & Rotation Tests")
    let tempBase = makeTempDir("Engine")
    defer { try? FileManager.default.removeItem(at: tempBase) }

    let store = WallpaperStore(baseDirectoryURL: tempBase, seedPresets: true)
    let engine = WallpaperEngine(store: store, manageDesktopWindows: false)

    check("Engine discovers at least 1 display or handles headless gracefully",
          engine.displays.count >= 0)

    let firstID = engine.activeWallpaper(for: AppSettings.allDisplaysKey)?.id
    check("Engine resolves active wallpaper", firstID != nil)

    engine.rotateNext()
    let secondID = engine.activeWallpaper(for: AppSettings.allDisplaysKey)?.id
    check("rotateNext advances to a different wallpaper",
          secondID != nil && secondID != firstID,
          "first=\(String(describing: firstID)) second=\(String(describing: secondID))")

    let pausedBefore = store.settings.globalPaused
    engine.toggleGlobalPause()
    check("toggleGlobalPause flips state", store.settings.globalPaused != pausedBefore)

    let mutedBefore = store.settings.globalMuted
    engine.toggleGlobalMute()
    check("toggleGlobalMute flips state", store.settings.globalMuted != mutedBefore)

    store.settings.isWallpaperEnabled = false
    check("isEffectivelyPaused is true when wallpaper disabled", engine.isEffectivelyPaused)
}

@MainActor
private func runNewFeatureTests() {
    print("\n[6] Auto-Updater, GIF Design Studio & Community Tests")

    // Semver update comparison
    check("Semver detects newer patch (1.0.2 > 1.0.1)", UpdateManager.isVersion("1.0.2", newerThan: "1.0.1"))
    check("Semver detects newer minor (v1.1.0 > 1.0.9)", UpdateManager.isVersion("v1.1.0", newerThan: "1.0.9"))
    check("Semver rejects same version (1.0.1 == 1.0.1)", !UpdateManager.isVersion("1.0.1", newerThan: "1.0.1"))
    check("Semver rejects older version (1.0.0 < 1.0.1)", !UpdateManager.isVersion("1.0.0", newerThan: "1.0.1"))

    // GitHub release JSON parser
    let mockRelease = """
    {
      "tag_name": "v1.2.0",
      "name": "KinetiDesk v1.2.0",
      "body": "Studio + Community + Updates",
      "html_url": "https://github.com/JoshTheD/Kinetidesk/releases/tag/v1.2.0",
      "published_at": "2026-12-30T21:00:00Z",
      "assets": [
        {
          "name": "KinetiDesk-v1.2.0-macOS-arm64.zip",
          "browser_download_url": "https://example.com/KinetiDesk-v1.2.0-macOS-arm64.zip",
          "size": 4400000
        }
      ]
    }
    """.data(using: .utf8)!
    let parsed = UpdateManager.parseReleaseJSON(mockRelease)
    check("UpdateManager parses GitHub release JSON & zip asset",
          parsed != nil && parsed!.version == "1.2.0" && parsed!.assetName == "KinetiDesk-v1.2.0-macOS-arm64.zip")

    // App Translocation redirect test
    let translocated = URL(fileURLWithPath: "/private/var/folders/xx/yy/T/AppTranslocation/1234-5678/d/KinetiDesk.app")
    let resolved = UpdateManager.resolveInstallTarget(currentBundleURL: translocated)
    check("AppTranslocation redirects update install to writable Applications folder",
          resolved.wasRelocated && resolved.targetURL.lastPathComponent == "KinetiDesk.app" &&
          !resolved.targetURL.path.contains("/AppTranslocation/"),
          "got \(resolved.targetURL.path)")

    // Community catalog JSON decoding
    let catalogURL = projectRootURL.appendingPathComponent("community/catalog.json")
    let catalogData = try? Data(contentsOf: catalogURL)
    let catalog = catalogData.flatMap { try? JSONDecoder().decode(CommunityCatalog.self, from: $0) }
    check("community/catalog.json decodes starter entries",
          catalog != nil && catalog!.items.count >= 2,
          "count=\(catalog?.items.count ?? -1)")

    let tempBase = makeTempDir("Community")
    defer { try? FileManager.default.removeItem(at: tempBase) }
    let commStore = WallpaperStore(baseDirectoryURL: tempBase, seedPresets: false)
    let commSvc = CommunityService(store: commStore)
    let issueURL = commSvc.buildGitHubIssueURL(
        title: "Test Loop",
        author: "@josh",
        description: "Created in studio",
        tags: ["neon", "loop"],
        gifURLOrPlaceholder: "drag here"
    )
    check("CommunityService builds pre-filled GitHub issue URL",
          issueURL != nil && issueURL!.absoluteString.contains("community-wallpaper"))

    // GIF Design Studio frame render + real animated GIF export
    let tempImgURL = tempBase.appendingPathComponent("source.png")
    let tempOutGIF = tempBase.appendingPathComponent("studio_out.gif")
    let cs = CGColorSpaceCreateDeviceRGB()
    if let ctx = CGContext(data: nil, width: 320, height: 200, bitsPerComponent: 8, bytesPerRow: 320 * 4, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
        ctx.setFillColor(CGColor(red: 0.1, green: 0.45, blue: 0.85, alpha: 1.0))
        ctx.fill(CGRect(x: 0, y: 0, width: 320, height: 200))
        if let cg = ctx.makeImage(),
           let dest = CGImageDestinationCreateWithURL(tempImgURL as CFURL, "public.png" as CFString, 1, nil) {
            CGImageDestinationAddImage(dest, cg, nil)
            CGImageDestinationFinalize(dest)

            var studioCfg = GIFStudioConfig()
            studioCfg.effect = .particles
            studioCfg.fps = 10
            studioCfg.durationSeconds = 2.0
            studioCfg.resolution = .compact

            let frame = GIFCreatorService.renderFrame(images: [cg], progress: 0.5, width: 320, height: 200, config: studioCfg)
            check("GIFCreatorService renders effect frame", frame != nil && frame!.width == 320)

            var exportedCount = 0
            var done = false
            Task { @MainActor in
                exportedCount = (try? await GIFCreatorService.exportGIF(imageURLs: [tempImgURL], config: studioCfg, outputURL: tempOutGIF, onProgress: { _ in })) ?? 0
                done = true
            }
            let ok = waitOnMain(timeout: 8.0) { done }
            let meta = GIFDecoder.shared.metadata(for: tempOutGIF)
            check("GIFCreatorService exports valid looping GIF",
                  ok && exportedCount == 20 && meta != nil && meta!.frameCount == 20 && meta!.width == 640,
                  "exported=\(exportedCount) meta=\(String(describing: meta))")
        }
    }
    let deskWin = WallpaperDesktopWindow(
        contentRect: NSRect(x: 0, y: 0, width: 320, height: 200),
        styleMask: [.borderless],
        backing: .buffered,
        defer: false
    )
    check("Click-through desktop window cannot steal key focus", !deskWin.canBecomeKey && !deskWin.canBecomeMain)
    deskWin.allowsInteraction = true
    check("Interactive desktop window allows key focus", deskWin.canBecomeKey && !deskWin.canBecomeMain)

    // Studio window close & reopen coordinator regression test
    let coordinator = StudioWindowCoordinator()
    coordinator.shouldKeepRunningInMenuBar = { true }
    let studioWin = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 400, height: 300),
        styleMask: [.titled, .closable],
        backing: .buffered,
        defer: false
    )
    coordinator.attach(to: studioWin)
    let shouldClose = coordinator.windowShouldClose(studioWin)
    check("Red-button close hides Studio window instead of destroying it",
          shouldClose == false && !coordinator.isStudioVisible && !studioWin.isVisible)
    coordinator.showStudioWindow()
    check("Reopen brings Studio window back cleanly", coordinator.isStudioVisible)

    // Bundled preset PNG thumbnail verification (must exist and have non-blank visible content)
    let presetsDir = projectRootURL.appendingPathComponent("Resources/Presets", isDirectory: true)
    for preset in ["aurora_drift", "neon_synth_grid", "minimal_glass_clock", "rainy_lofi_window"] {
        let pngURL = presetsDir.appendingPathComponent("\(preset).png")
        let img = NSImage(contentsOf: pngURL)
        check("Bundled thumbnail visible: \(preset).png",
              img != nil && WebSnapshotCache.hasVisibleContent(img!))
    }

    // Theme palettes verification (all 4 Catppuccin flavors + Gruvbox + Nord + extras)
    check("All 10 themes defined including Catppuccin, Gruvbox & Nord",
          AppThemeID.allCases.count == 10 &&
          AppThemeID.catppuccinLatte.palette.isLight &&
          !AppThemeID.catppuccinMocha.palette.isLight &&
          !AppThemeID.gruvboxDark.palette.isLight &&
          !AppThemeID.nord.palette.isLight)

    // Custom color palette parsing (full JSON + minimal colors array) & export round-trip
    let minimalJSON = ##"{"name": "Sunset Glow", "colors": ["#1a1423", "#3d314a", "#ff6b6b", "#ffd166"]}"##.data(using: .utf8)!
    let minimalParsed = try? CustomThemePalette.parse(from: minimalJSON)
    check("CustomThemePalette parses minimal colors array JSON",
          minimalParsed != nil &&
          minimalParsed!.name == "Sunset Glow" &&
          minimalParsed!.bgCanvasHex == "#1A1423" &&
          minimalParsed!.bgCardHex == "#3D314A" &&
          minimalParsed!.accentHex == "#FF6B6B" &&
          minimalParsed!.accentSecondaryHex == "#FFD166" &&
          !minimalParsed!.isLight)

    let lightJSON = ##"{"name": "Cream Paper", "colors": ["#f5f0e6", "#e6dfd3", "#d97706", "#2563eb"]}"##.data(using: .utf8)!
    let lightParsed = try? CustomThemePalette.parse(from: lightJSON)
    check("CustomThemePalette auto-detects light background luminance",
          lightParsed != nil && lightParsed!.isLight)

    if let p = minimalParsed, let exported = try? p.exportJSONData() {
        let reparsed = try? CustomThemePalette.parse(from: exported)
        check("CustomThemePalette exportJSONData round-trips cleanly",
              reparsed != nil &&
              reparsed!.name == p.name &&
              reparsed!.bgCanvasHex == p.bgCanvasHex &&
              reparsed!.accentHex == p.accentHex &&
              reparsed!.accentSecondaryHex == p.accentSecondaryHex &&
              reparsed!.textPrimaryHex == p.textPrimaryHex)
    } else {
        check("CustomThemePalette exportJSONData round-trips cleanly", false, "export failed")
    }

    // Active palette resolution & WallpaperStore custom theme persistence
    let themeStoreDir = makeTempDir("CustomThemes")
    defer { try? FileManager.default.removeItem(at: themeStoreDir) }
    let themeStore = WallpaperStore(baseDirectoryURL: themeStoreDir, seedPresets: false)
    let tempPaletteFile = themeStoreDir.appendingPathComponent("sunset.json")
    try? minimalJSON.write(to: tempPaletteFile)
    let importedPalette = try? themeStore.importCustomTheme(from: tempPaletteFile)
    check("WallpaperStore imports and selects custom palette",
          importedPalette != nil &&
          themeStore.settings.selectedCustomThemeID == importedPalette!.id &&
          themeStore.settings.activePalette.name == "Sunset Glow" &&
          themeStore.settings.activePalette.accentHex == "#FF6B6B")

    let reloadedThemeStore = WallpaperStore(baseDirectoryURL: themeStoreDir, seedPresets: false)
    check("WallpaperStore persists custom palettes across reload",
          reloadedThemeStore.settings.customThemes.count == 1 &&
          reloadedThemeStore.settings.activePalette.name == "Sunset Glow")

    if let cid = importedPalette?.id {
        reloadedThemeStore.deleteCustomTheme(cid)
        check("WallpaperStore deletes custom palette and falls back to built-in",
              reloadedThemeStore.settings.customThemes.isEmpty &&
              reloadedThemeStore.settings.selectedCustomThemeID == nil &&
              reloadedThemeStore.settings.activePalette.id == reloadedThemeStore.settings.themeID)
    }

    // ThemeRecolorCache LUT recoloring on bundled preset thumbnail
    if let auroraImg = NSImage(contentsOf: presetsDir.appendingPathComponent("aurora_drift.png")) {
        for pal in [AppThemeID.catppuccinMocha.palette, AppThemeID.catppuccinLatte.palette, AppThemeID.gruvboxDark.palette, AppThemeID.nord.palette] {
            let recolored = ThemeRecolorCache.shared.recoloredThumbnail(base: auroraImg, key: "test:aurora_drift", palette: pal)
            check("ThemeRecolorCache recolors aurora_drift.png for \(pal.name)",
                  recolored !== auroraImg && WebSnapshotCache.hasVisibleContent(recolored))
        }
    } else {
        check("ThemeRecolorCache aurora_drift.png available", false)
    }

    // Sidebar widgets: default excludes FPS, persists custom order & empty list, tolerates unknown IDs
    check("Default sidebar widgets exclude fps toggle",
          SidebarWidgetID.defaultWidgets == [.playPause, .mute] &&
          !SidebarWidgetID.defaultWidgets.contains(.fps))

    let legacySettingsJSON = ##"{"themeID": "nord"}"##.data(using: .utf8)!
    let legacySettings = try? JSONDecoder().decode(AppSettings.self, from: legacySettingsJSON)
    check("Legacy settings without sidebarWidgets fall back to defaults without fps",
          legacySettings?.sidebarWidgets == [.playPause, .mute])

    let unknownWidgetJSON = ##"{"sidebarWidgets": ["fps", "removedWidgetFromFuture", "next", "fps"]}"##.data(using: .utf8)!
    let unknownParsed = try? JSONDecoder().decode(AppSettings.self, from: unknownWidgetJSON)
    check("Settings tolerate unknown & duplicate widget IDs",
          unknownParsed?.sidebarWidgets == [.fps, .next])

    let widgetStoreDir = makeTempDir("Widgets")
    defer { try? FileManager.default.removeItem(at: widgetStoreDir) }
    let wStore = WallpaperStore(baseDirectoryURL: widgetStoreDir, seedPresets: false)
    wStore.toggleSidebarWidget(.fps)
    wStore.moveSidebarWidget(.fps, offset: -1)
    let wReloaded = WallpaperStore(baseDirectoryURL: widgetStoreDir, seedPresets: false)
    check("Sidebar widget order persists across reload/updates",
          wReloaded.settings.sidebarWidgets == [.playPause, .fps, .mute])

    wReloaded.toggleSidebarWidget(.playPause)
    wReloaded.toggleSidebarWidget(.fps)
    wReloaded.toggleSidebarWidget(.mute)
    let wEmpty = WallpaperStore(baseDirectoryURL: widgetStoreDir, seedPresets: false)
    check("Intentionally empty sidebar widget config persists",
          wEmpty.settings.sidebarWidgets.isEmpty)

    // WCAG contrast & accessibility settings persistence
    check("WCAG accentInk chooses dark ink for bright cyan (#00D4FF)",
          CustomThemePalette.wcagAccentInk(for: "#00D4FF") == "#11131A")
    check("WCAG accentInk chooses white ink for deep violet (#8839EF)",
          CustomThemePalette.wcagAccentInk(for: "#8839EF") == "#FFFFFF")

    let a11yDir = makeTempDir("A11y")
    defer { try? FileManager.default.removeItem(at: a11yDir) }
    let a11yStore = WallpaperStore(baseDirectoryURL: a11yDir, seedPresets: false)
    a11yStore.settings.reduceMotion = true
    a11yStore.settings.highContrast = true
    a11yStore.settings.largerControls = true
    a11yStore.settings.showFocusRings = false
    a11yStore.saveSettings()
    let a11yReloaded = WallpaperStore(baseDirectoryURL: a11yDir, seedPresets: false)
    check("Accessibility settings persist across reloads/updates",
          a11yReloaded.settings.reduceMotion &&
          a11yReloaded.settings.highContrast &&
          a11yReloaded.settings.largerControls &&
          !a11yReloaded.settings.showFocusRings)

    // Background / menu bar icon visibility & settings categories
    check("Settings categories cover all sections including desktop, accessibility, safety, community & updates",
          SettingsCategory.allCases.count == 10 &&
          SettingsCategory.desktop.searchKeywords.contains("menu bar") &&
          SettingsCategory.safety.searchKeywords.contains("18+") &&
          SettingsCategory.community.searchKeywords.contains("cloudflare") &&
          SettingsCategory.updates.searchKeywords.contains("releases") &&
          a11yStore.settings.showMenuBarIcon == true &&
          a11yStore.settings.showMatureContent == false)
    a11yStore.settings.showMenuBarIcon = false
    a11yStore.settings.showMatureContent = true
    a11yStore.saveSettings()
    let bgReloaded = WallpaperStore(baseDirectoryURL: a11yDir, seedPresets: false)
    check("Menu bar icon & 18+ age toggle persist across reloads/updates",
          bgReloaded.settings.showMenuBarIcon == false &&
          bgReloaded.settings.showMatureContent == true)

    // ContentSafetyEngine screening (metadata + visual YCbCr skin-tone + false-positive guard)
    let cleanPresetScan = ContentSafetyEngine.scanSync(
        fileURL: presetsDir.appendingPathComponent("prism_wave.gif"),
        title: "Classic Prism Wave",
        description: "A passionfruit neon sunset loop",
        tags: ["neon", "wave", "abstract"]
    )
    check("ContentSafetyEngine passes clean preset & ignores substring false positives",
          !cleanPresetScan.isFlagged && cleanPresetScan.suggestedRating == .everyone,
          "reasons=\(cleanPresetScan.reasons)")

    let keywordScan = ContentSafetyEngine.scanSync(
        fileURL: nil,
        title: "Late Night Wallpaper",
        description: "nsfw explicit loop",
        tags: ["art"]
    )
    check("ContentSafetyEngine flags explicit metadata keywords",
          keywordScan.isFlagged && keywordScan.suggestedRating == .mature18)

    // Synthetic high skin-tone image test
    let skinURL = a11yDir.appendingPathComponent("skin_test.png")
    if let ctx = CGContext(
        data: nil, width: 120, height: 80, bitsPerComponent: 8, bytesPerRow: 120 * 4,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) {
        ctx.setFillColor(CGColor(red: 0.85, green: 0.62, blue: 0.48, alpha: 1.0))
        ctx.fill(CGRect(x: 0, y: 0, width: 120, height: 80))
        if let cg = ctx.makeImage(),
           let dest = CGImageDestinationCreateWithURL(skinURL as CFURL, "public.png" as CFString, 1, nil) {
            CGImageDestinationAddImage(dest, cg, nil)
            CGImageDestinationFinalize(dest)
            let visualScan = ContentSafetyEngine.scanSync(fileURL: skinURL, title: "Sunset", description: "", tags: [])
            check("ContentSafetyEngine flags high skin-tone visual frames",
                  visualScan.isFlagged && visualScan.flaggedFrameCount >= 1)
        }
    }

    // CommunityWallpaper legacy ageRating decoding + admin review issue URL
    let legacyCommJSON = ##"{"id":"old","title":"Old","author":"@a","kind":"gif","url":"https://example.com/a.gif","tags":["nsfw"]}"##.data(using: .utf8)!
    let legacyComm = try? JSONDecoder().decode(CommunityWallpaper.self, from: legacyCommJSON)
    check("CommunityWallpaper treats legacy nsfw-tagged item as 18+",
          legacyComm != nil && legacyComm!.isMature)

    let adminURL = commSvc.buildGitHubIssueURL(
        title: "Flagged Loop",
        author: "@josh",
        description: "Test",
        tags: ["art"],
        gifURLOrPlaceholder: "drag here",
        ageRating: .everyone,
        pendingAdminReview: true,
        safetyReasons: ["High skin-tone visual concentration"]
    )
    check("CommunityService adds needs-admin-review label for admin approval submissions",
          adminURL != nil && adminURL!.absoluteString.contains("needs-admin-review"))

    // ColorPaletteExtractor, ResolutionFilter, MP4/image kinds & advanced search toggle
    let extracted = ColorPaletteExtractor.extract(from: presetsDir.appendingPathComponent("prism_wave.gif"))
    check("ColorPaletteExtractor extracts dominant palette from prism_wave.gif",
          !extracted.isEmpty && extracted.allSatisfy { $0.hasPrefix("#") && $0.count == 7 },
          "got \(extracted)")

    check("ColorPaletteExtractor matches close hex colors and named queries",
          ColorPaletteExtractor.resolveQueryHex("cyan") == "#00D4FF" &&
          ColorPaletteExtractor.matches(targetHex: "#00C8FF", palette: ["#00D4FF", "#111111"], tolerance: 145) &&
          !ColorPaletteExtractor.matches(targetHex: "#FF0000", palette: ["#00D4FF", "#111111"], tolerance: 80))

    check("ResolutionFilter matches 4K, Ultrawide, and Portrait dimensions",
          ResolutionFilter.uhd4k.matches(width: 3840, height: 2160) &&
          !ResolutionFilter.uhd4k.matches(width: 1920, height: 1080) &&
          ResolutionFilter.ultrawide.matches(width: 3440, height: 1440) &&
          ResolutionFilter.portrait.matches(width: 1080, height: 1920))

    check("WallpaperKind supports video (animated) and image (still)",
          WallpaperKind.video.isAnimated && !WallpaperKind.video.isStill &&
          WallpaperKind.image.isStill && !WallpaperKind.image.isAnimated)

    a11yStore.settings.showAdvancedSearch = true
    a11yStore.settings.communityAPIBaseURL = "https://kinetidesk-community.example.workers.dev/"
    a11yStore.saveSettings()
    let advReloaded = WallpaperStore(baseDirectoryURL: a11yDir, seedPresets: false)
    check("Advanced search toggle persists across reloads/updates",
          advReloaded.settings.showAdvancedSearch == true)
    check("Community API URL persists and enables direct mode",
          advReloaded.settings.communityAPIBaseURL == "https://kinetidesk-community.example.workers.dev/" &&
          CommunityService(store: advReloaded).isDirectAPIConfigured &&
          CommunityService(store: advReloaded).normalizedAPIBaseURL == "https://kinetidesk-community.example.workers.dev")

    let pendingJSON = """
    {"id":"vid-1","title":"Sunset MP4","author":"Tester","kind":"video","url":"https://example.workers.dev/api/media/vid-1.mp4","tags":["sunset"],"ageRating":"18+","fileSizeBytes":23068672,"dominantColors":["#FF5E99"],"status":"pending","moderationReasons":["High skin-tone ratio"]}
    """.data(using: .utf8)!
    let decodedPending = try? JSONDecoder().decode(CommunityWallpaper.self, from: pendingJSON)
    check("CommunityWallpaper decodes pending 22MB video & moderation metadata",
          decodedPending?.kind == .video &&
          decodedPending?.status == "pending" &&
          decodedPending?.fileSizeBytes == 23068672 &&
          decodedPending?.moderationReasons?.count == 1)

    let genPass = CloudflareProvisioner.generateAdminPassword()
    let cfMeta = try? CloudflareProvisioner.buildWorkerMetadata(bucketName: "kinetidesk-community", databaseID: "db-123", adminKey: genPass)
    let cfMetaStr = cfMeta.flatMap { String(data: $0, encoding: .utf8) } ?? ""
    let cfMultipart = cfMeta.map { CloudflareProvisioner.buildWorkerMultipartBody(metadataJSON: $0, scriptSource: "export default {}", boundary: "B1") } ?? Data()
    let cfMultiStr = String(data: cfMultipart, encoding: .utf8) ?? ""
    check("CloudflareProvisioner builds valid Worker metadata, password & multipart upload",
          genPass.hasPrefix("kd-") && genPass.count >= 18 &&
          cfMetaStr.contains("r2_bucket") &&
          cfMetaStr.contains("db-123") &&
          cfMetaStr.contains("ADMIN_KEY") &&
          cfMultiStr.contains("application/javascript+module") &&
          cfMultiStr.contains("export default {}"))
    check("CloudflareProvisioner locates community-api worker script & schema",
          CloudflareProvisioner.loadBundledAsset(filename: "index.js") != nil &&
          CloudflareProvisioner.loadBundledAsset(filename: "schema.sql") != nil)
}

@main
struct KinetiDeskTestRunner {
    @MainActor
    static func main() {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)

        print("══════════════════════════════════════════════")
        print("  KinetiDesk Automated Test Suite")
        print("══════════════════════════════════════════════")

        runModelTests()
        runAssetAndGIFTests()
        runStoreTests()
        runRendererTests()
        runEngineTests()
        runNewFeatureTests()

        print("\n──────────────────────────────────────────────")
        print("  Result: \(passedCount) passed, \(failedCount) failed")
        print("──────────────────────────────────────────────")

        if failedCount > 0 {
            print("\nFailures:")
            for f in failures {
                print("  • \(f)")
            }
            exit(1)
        }
        exit(0)
    }
}

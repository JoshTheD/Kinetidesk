import Foundation
import AppKit
import WebKit
import CryptoKit

/// Captures and caches lightweight static PNG thumbnails for web wallpapers so the
/// gallery grid never spawns multiple simultaneous live WKWebView GPU processes.
/// Uses a hidden offscreen NSWindow because macOS WebKit does not reliably composite
/// unattached WKWebViews when calling takeSnapshot.
@MainActor
final class WebSnapshotCache: NSObject, ObservableObject, WKNavigationDelegate {
    static let shared = WebSnapshotCache()

    @Published private(set) var version: Int = 0

    private let memoryCache = NSCache<NSString, NSImage>()
    private let diskDirectory: URL
    private var inFlightKeys = Set<String>()
    private var failedKeys = Set<String>()
    private var queue: [(key: String, url: URL)] = []
    private var currentJob: (key: String, url: URL)?
    private var hostWindow: NSWindow?
    private var webView: WKWebView?
    private var timeoutWorkItem: DispatchWorkItem?

    private override init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        // v2 cleanly bypasses any blank snapshots created before offscreen NSWindow hosting.
        diskDirectory = base.appendingPathComponent("KinetiDesk/Thumbnails/v2", isDirectory: true)
        super.init()
        try? FileManager.default.createDirectory(at: diskDirectory, withIntermediateDirectories: true)
        memoryCache.countLimit = 48
    }

    func cacheKey(for url: URL) -> String {
        let digest = SHA256.hash(data: Data(url.absoluteString.utf8))
        return digest.prefix(12).map { String(format: "%02x", $0) }.joined()
    }

    /// Pure read — safe to call directly from SwiftUI body without mutating state.
    func cachedThumbnail(for url: URL) -> NSImage? {
        let key = cacheKey(for: url)
        if let mem = memoryCache.object(forKey: key as NSString) {
            return mem
        }
        let diskURL = diskDirectory.appendingPathComponent("\(key).png")
        if let data = try? Data(contentsOf: diskURL),
           data.count > 1200,
           let img = NSImage(data: data) {
            memoryCache.setObject(img, forKey: key as NSString)
            return img
        }
        return nil
    }

    /// Checks for a pre-bundled static thumbnail sitting next to a preset HTML file (e.g. aurora_drift.png).
    func bundledThumbnail(for item: WallpaperItem, sourceURL: URL) -> NSImage? {
        guard item.isBundledPreset, item.kind == .web else { return nil }
        let thumbURL = sourceURL.deletingPathExtension().appendingPathExtension("png")
        let key = "bundled:\(thumbURL.path)"
        if let mem = memoryCache.object(forKey: key as NSString) {
            return mem
        }
        if FileManager.default.fileExists(atPath: thumbURL.path),
           let img = NSImage(contentsOf: thumbURL) {
            memoryCache.setObject(img, forKey: key as NSString)
            return img
        }
        return nil
    }

    /// Enqueues a snapshot capture safely outside SwiftUI body evaluation.
    func requestIfNeeded(for url: URL) {
        let key = cacheKey(for: url)
        guard cachedThumbnail(for: url) == nil,
              !inFlightKeys.contains(key),
              !failedKeys.contains(key) else {
            return
        }
        inFlightKeys.insert(key)
        queue.append((key, url))
        processNextIfIdle()
    }

    func invalidate(for url: URL) {
        let key = cacheKey(for: url)
        memoryCache.removeObject(forKey: key as NSString)
        failedKeys.remove(key)
        let diskURL = diskDirectory.appendingPathComponent("\(key).png")
        try? FileManager.default.removeItem(at: diskURL)
        requestIfNeeded(for: url)
    }

    private func processNextIfIdle() {
        guard currentJob == nil, !queue.isEmpty else {
            if currentJob == nil && queue.isEmpty {
                teardownWebView()
            }
            return
        }

        let job = queue.removeFirst()
        currentJob = job

        let wv = ensureWebView()
        timeoutWorkItem?.cancel()
        let timeout = DispatchWorkItem { [weak self] in
            self?.finishCurrentJob(succeeded: false)
        }
        timeoutWorkItem = timeout
        DispatchQueue.main.asyncAfter(deadline: .now() + 9.0, execute: timeout)

        if job.url.isFileURL {
            wv.loadFileURL(job.url, allowingReadAccessTo: job.url.deletingLastPathComponent())
        } else {
            wv.load(URLRequest(url: job.url, cachePolicy: .returnCacheDataElseLoad, timeoutInterval: 8))
        }
    }

    private func ensureWebView() -> WKWebView {
        if let existing = webView { return existing }

        let size = NSRect(x: 0, y: 0, width: 640, height: 400)
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.mediaTypesRequiringUserActionForPlayback = .all
        let script = WKUserScript(
            source: "window.__dwTargetFPS = 30; window.__dwPaused = false; window.__dwSnapshot = true;",
            injectionTime: .atDocumentStart,
            forMainFrameOnly: true
        )
        config.userContentController.addUserScript(script)

        let wv = WKWebView(frame: size, configuration: config)
        wv.navigationDelegate = self
        wv.setValue(true, forKey: "drawsBackground")

        // Attach to a tiny invisible offscreen NSWindow so WebKit genuinely composites canvas/CSS.
        let win = NSWindow(
            contentRect: NSRect(x: -10000, y: -10000, width: 640, height: 400),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        win.backgroundColor = NSColor(red: 0.04, green: 0.05, blue: 0.09, alpha: 1.0)
        win.isOpaque = true
        win.alphaValue = 0.0
        win.ignoresMouseEvents = true
        win.isReleasedWhenClosed = false
        win.contentView = wv
        win.orderBack(nil)

        hostWindow = win
        webView = wv
        return wv
    }

    private func teardownWebView() {
        webView?.stopLoading()
        webView?.navigationDelegate = nil
        webView = nil
        hostWindow?.orderOut(nil)
        hostWindow?.close()
        hostWindow = nil
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard let job = currentJob else { return }
        // Give canvas/CSS frames time to render into the compositor before snapshotting.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) { [weak self, weak webView] in
            guard let self = self, let wv = webView, self.currentJob?.key == job.key else { return }
            wv.layoutSubtreeIfNeeded()
            let cfg = WKSnapshotConfiguration()
            cfg.rect = NSRect(x: 0, y: 0, width: 640, height: 400)
            cfg.snapshotWidth = 480
            wv.takeSnapshot(with: cfg) { [weak self] image, _ in
                Task { @MainActor in
                    guard let self = self else { return }
                    var saved = false
                    if let image = image,
                       Self.hasVisibleContent(image),
                       let tiff = image.tiffRepresentation,
                       let rep = NSBitmapImageRep(data: tiff),
                       let png = rep.representation(using: .png, properties: [:]) {
                        let diskURL = self.diskDirectory.appendingPathComponent("\(job.key).png")
                        try? png.write(to: diskURL, options: .atomic)
                        self.memoryCache.setObject(image, forKey: job.key as NSString)
                        self.version += 1
                        saved = true
                    }
                    self.finishCurrentJob(succeeded: saved)
                }
            }
        }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        finishCurrentJob(succeeded: false)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        finishCurrentJob(succeeded: false)
    }

    private func finishCurrentJob(succeeded: Bool) {
        timeoutWorkItem?.cancel()
        timeoutWorkItem = nil
        if let job = currentJob {
            inFlightKeys.remove(job.key)
            if !succeeded {
                failedKeys.insert(job.key)
            }
        }
        currentJob = nil
        processNextIfIdle()
    }

    /// Rejects completely blank/uniform snapshots so failed renders aren't permanently cached.
    static func hasVisibleContent(_ image: NSImage) -> Bool {
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return false }
        let w = 32, h = 20
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(data: &pixels, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            return false
        }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        var minLum = 255.0, maxLum = 0.0
        for i in stride(from: 0, to: pixels.count, by: 4) {
            let a = pixels[i + 3]
            if a < 10 { continue }
            let lum = 0.299 * Double(pixels[i]) + 0.587 * Double(pixels[i + 1]) + 0.114 * Double(pixels[i + 2])
            if lum < minLum { minLum = lum }
            if lum > maxLum { maxLum = lum }
        }
        return (maxLum - minLum) > 12.0
    }
}

import Foundation
import AppKit
import WebKit
import CryptoKit

/// Captures and caches lightweight static PNG thumbnails for web wallpapers so the
/// gallery grid never spawns multiple simultaneous live WKWebView GPU processes.
@MainActor
final class WebSnapshotCache: NSObject, ObservableObject, WKNavigationDelegate {
    static let shared = WebSnapshotCache()

    @Published private(set) var version: Int = 0

    private let memoryCache = NSCache<NSString, NSImage>()
    private let diskDirectory: URL
    private var inFlightKeys = Set<String>()
    private var queue: [(key: String, url: URL)] = []
    private var currentJob: (key: String, url: URL)?
    private var webView: WKWebView?
    private var timeoutWorkItem: DispatchWorkItem?

    private override init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        diskDirectory = base.appendingPathComponent("DriftWall/Thumbnails", isDirectory: true)
        super.init()
        try? FileManager.default.createDirectory(at: diskDirectory, withIntermediateDirectories: true)
        memoryCache.countLimit = 40
    }

    func cacheKey(for url: URL) -> String {
        let digest = SHA256.hash(data: Data(url.absoluteString.utf8))
        return digest.prefix(12).map { String(format: "%02x", $0) }.joined()
    }

    func thumbnail(for url: URL) -> NSImage? {
        let key = cacheKey(for: url)
        if let mem = memoryCache.object(forKey: key as NSString) {
            return mem
        }
        let diskURL = diskDirectory.appendingPathComponent("\(key).png")
        if let data = try? Data(contentsOf: diskURL),
           let img = NSImage(data: data) {
            memoryCache.setObject(img, forKey: key as NSString)
            return img
        }
        enqueue(key: key, url: url)
        return nil
    }

    func invalidate(for url: URL) {
        let key = cacheKey(for: url)
        memoryCache.removeObject(forKey: key as NSString)
        let diskURL = diskDirectory.appendingPathComponent("\(key).png")
        try? FileManager.default.removeItem(at: diskURL)
        enqueue(key: key, url: url)
    }

    private func enqueue(key: String, url: URL) {
        guard !inFlightKeys.contains(key) else { return }
        inFlightKeys.insert(key)
        queue.append((key, url))
        processNextIfIdle()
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
            self?.finishCurrentJob()
        }
        timeoutWorkItem = timeout
        DispatchQueue.main.asyncAfter(deadline: .now() + 8.0, execute: timeout)

        if job.url.isFileURL {
            wv.loadFileURL(job.url, allowingReadAccessTo: job.url.deletingLastPathComponent())
        } else {
            wv.load(URLRequest(url: job.url, cachePolicy: .returnCacheDataElseLoad, timeoutInterval: 8))
        }
    }

    private func ensureWebView() -> WKWebView {
        if let existing = webView { return existing }
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.mediaTypesRequiringUserActionForPlayback = .all
        // Cap internal canvas work during snapshot capture too.
        let script = WKUserScript(
            source: "window.__dwTargetFPS = 15; window.__dwPaused = false; window.__dwSnapshot = true;",
            injectionTime: .atDocumentStart,
            forMainFrameOnly: true
        )
        config.userContentController.addUserScript(script)
        let wv = WKWebView(frame: NSRect(x: 0, y: 0, width: 640, height: 400), configuration: config)
        wv.navigationDelegate = self
        wv.setValue(false, forKey: "drawsBackground")
        webView = wv
        return wv
    }

    private func teardownWebView() {
        webView?.stopLoading()
        webView?.navigationDelegate = nil
        webView = nil
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard let job = currentJob else { return }
        // Give canvas/CSS ~350ms to paint one crisp frame, then capture & tear down.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self, weak webView] in
            guard let self = self, let wv = webView, self.currentJob?.key == job.key else { return }
            let cfg = WKSnapshotConfiguration()
            cfg.rect = NSRect(x: 0, y: 0, width: 640, height: 400)
            cfg.snapshotWidth = 480
            wv.takeSnapshot(with: cfg) { [weak self] image, _ in
                Task { @MainActor in
                    guard let self = self else { return }
                    if let image = image,
                       let tiff = image.tiffRepresentation,
                       let rep = NSBitmapImageRep(data: tiff),
                       let png = rep.representation(using: .png, properties: [:]) {
                        let diskURL = self.diskDirectory.appendingPathComponent("\(job.key).png")
                        try? png.write(to: diskURL, options: .atomic)
                        self.memoryCache.setObject(image, forKey: job.key as NSString)
                        self.version += 1
                    }
                    self.finishCurrentJob()
                }
            }
        }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        finishCurrentJob()
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        finishCurrentJob()
    }

    private func finishCurrentJob() {
        timeoutWorkItem?.cancel()
        timeoutWorkItem = nil
        if let job = currentJob {
            inFlightKeys.remove(job.key)
        }
        currentJob = nil
        processNextIfIdle()
    }
}

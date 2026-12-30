import SwiftUI
import WebKit
import AppKit

final class WebWallpaperController: NSObject, WKNavigationDelegate {
    let webView: WKWebView
    private var loadedURL: URL?
    private var lastMobileUA: Bool = false
    private var lastCustomCSS: String = ""
    private var lastCustomJS: String = ""
    private var lastHideScrollbars: Bool = true
    private var lastMuted: Bool = true
    private var lastPaused: Bool = false
    private var lastReloadToken: Int = 0
    private var autoRefreshTimer: Timer?
    private var currentRefreshSeconds: Int = 0

    var isThumbnail: Bool = false

    private let mobileUA = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"
    private let desktopUA = "Mozilla/5.0 (Macintosh; Intel Mac OS X 14_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"

    init(isThumbnail: Bool) {
        self.isThumbnail = isThumbnail
        let config = WKWebViewConfiguration()
        config.mediaTypesRequiringUserActionForPlayback = []
        config.preferences.setValue(true, forKey: "developerExtrasEnabled")
        config.suppressesIncrementalRendering = false

        webView = WKWebView(frame: .zero, configuration: config)
        super.init()
        webView.navigationDelegate = self
        webView.setValue(false, forKey: "drawsBackground")
        webView.allowsBackForwardNavigationGestures = false
        webView.customUserAgent = desktopUA
    }

    deinit {
        autoRefreshTimer?.invalidate()
    }

    func update(
        url: URL,
        adjustments: WallpaperAdjustments,
        isPaused: Bool,
        isMuted: Bool,
        reloadToken: Int
    ) {
        // User agent switch requires reload
        let uaChanged = (lastMobileUA != adjustments.useMobileUserAgent)
        if uaChanged {
            lastMobileUA = adjustments.useMobileUserAgent
            webView.customUserAgent = adjustments.useMobileUserAgent ? mobileUA : desktopUA
        }

        // Load URL if changed or forced reload
        let urlChanged = (loadedURL != url)
        let forceReload = (lastReloadToken != reloadToken)
        if urlChanged || uaChanged || forceReload {
            loadedURL = url
            lastReloadToken = reloadToken
            load(url: url)
        }

        // Zoom
        let targetZoom = max(0.35, min(3.0, adjustments.webZoom))
        if abs(webView.pageZoom - targetZoom) > 0.005 {
            webView.pageZoom = targetZoom
        }

        // Scrollbars + custom CSS
        if lastHideScrollbars != adjustments.hideScrollbars || lastCustomCSS != adjustments.customCSS {
            lastHideScrollbars = adjustments.hideScrollbars
            lastCustomCSS = adjustments.customCSS
            applyCSS(hideScrollbars: adjustments.hideScrollbars, customCSS: adjustments.customCSS)
        }

        // Custom JS
        if lastCustomJS != adjustments.customJS && !adjustments.customJS.isEmpty {
            lastCustomJS = adjustments.customJS
            webView.evaluateJavaScript(adjustments.customJS, completionHandler: nil)
        } else if adjustments.customJS.isEmpty {
            lastCustomJS = ""
        }

        // Audio mute
        if lastMuted != isMuted {
            lastMuted = isMuted
            applyMute(isMuted)
        }

        // Pause/Resume animations & media
        if lastPaused != isPaused {
            lastPaused = isPaused
            applyPause(isPaused)
        }

        // Scroll positioning
        applyScroll(x: adjustments.scrollX, y: adjustments.scrollY)

        // Auto-refresh interval
        if !isThumbnail && currentRefreshSeconds != adjustments.autoRefreshSeconds {
            currentRefreshSeconds = adjustments.autoRefreshSeconds
            rebuildRefreshTimer()
        }
    }

    private func load(url: URL) {
        if url.isFileURL {
            webView.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        } else {
            let request = URLRequest(url: url, cachePolicy: .useProtocolCachePolicy, timeoutInterval: 25)
            webView.load(request)
        }
    }

    private func rebuildRefreshTimer() {
        autoRefreshTimer?.invalidate()
        autoRefreshTimer = nil
        guard currentRefreshSeconds > 0 else { return }
        autoRefreshTimer = Timer.scheduledTimer(withTimeInterval: TimeInterval(currentRefreshSeconds), repeats: true) { [weak self] _ in
            guard let self = self, !self.lastPaused else { return }
            self.webView.reload()
        }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        applyCSS(hideScrollbars: lastHideScrollbars, customCSS: lastCustomCSS)
        applyMute(lastMuted)
        if !lastCustomJS.isEmpty {
            webView.evaluateJavaScript(lastCustomJS, completionHandler: nil)
        }
        if lastPaused {
            applyPause(true)
        }
    }

    private func applyCSS(hideScrollbars: Bool, customCSS: String) {
        var css = ""
        if hideScrollbars {
            css += """
            html, body {
              scrollbar-width: none !important;
              -ms-overflow-style: none !important;
            }
            ::-webkit-scrollbar {
              display: none !important;
              width: 0 !important;
              height: 0 !important;
            }
            """
        }
        if !customCSS.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            css += "\n" + customCSS
        }

        let escaped = Self.jsStringLiteral(css)
        let js = """
        (function() {
          var style = document.getElementById('driftwall-injected-css');
          if (!style) {
            style = document.createElement('style');
            style.id = 'driftwall-injected-css';
            document.head.appendChild(style);
          }
          style.textContent = \(escaped);
        })();
        """
        webView.evaluateJavaScript(js, completionHandler: nil)
    }

    private func applyMute(_ muted: Bool) {
        let js = """
        (function() {
          document.querySelectorAll('video, audio').forEach(function(el) {
            el.muted = \(muted ? "true" : "false");
          });
        })();
        """
        webView.evaluateJavaScript(js, completionHandler: nil)
    }

    private func applyPause(_ paused: Bool) {
        let js = """
        (function() {
          var state = \(paused ? "'paused'" : "'running'");
          var pid = 'driftwall-pause-css';
          var existing = document.getElementById(pid);
          if (\(paused ? "true" : "false")) {
            if (!existing) {
              var s = document.createElement('style');
              s.id = pid;
              s.textContent = '*, *::before, *::after { animation-play-state: paused !important; transition: none !important; }';
              document.head.appendChild(s);
            }
            document.querySelectorAll('video, audio').forEach(function(el) {
              if (!el.paused) { el.dataset.dwWasPlaying = '1'; el.pause(); }
            });
          } else {
            if (existing) existing.remove();
            document.querySelectorAll('video, audio').forEach(function(el) {
              if (el.dataset.dwWasPlaying === '1') { el.play().catch(function(){}); delete el.dataset.dwWasPlaying; }
            });
          }
        })();
        """
        webView.evaluateJavaScript(js, completionHandler: nil)
    }

    private func applyScroll(x: Double, y: Double) {
        let js = """
        (function() {
          var maxX = Math.max(0, document.documentElement.scrollWidth - window.innerWidth);
          var maxY = Math.max(0, document.documentElement.scrollHeight - window.innerHeight);
          if (maxX > 0 || maxY > 0) {
            window.scrollTo(maxX * \(x), maxY * \(y));
          }
        })();
        """
        webView.evaluateJavaScript(js, completionHandler: nil)
    }

    private static func jsStringLiteral(_ str: String) -> String {
        guard let data = try? JSONEncoder().encode(str),
              let json = String(data: data, encoding: .utf8) else {
            return "\"\""
        }
        return json
    }
}

struct WebNSView: NSViewRepresentable {
    let url: URL
    let adjustments: WallpaperAdjustments
    let isPaused: Bool
    let isMuted: Bool
    let isThumbnail: Bool
    let reloadToken: Int

    func makeCoordinator() -> WebWallpaperController {
        WebWallpaperController(isThumbnail: isThumbnail)
    }

    func makeNSView(context: Context) -> WKWebView {
        context.coordinator.update(
            url: url,
            adjustments: adjustments,
            isPaused: isPaused,
            isMuted: isMuted,
            reloadToken: reloadToken
        )
        return context.coordinator.webView
    }

    func updateNSView(_ nsView: WKWebView, context: Context) {
        context.coordinator.update(
            url: url,
            adjustments: adjustments,
            isPaused: isPaused,
            isMuted: isMuted,
            reloadToken: reloadToken
        )
    }
}

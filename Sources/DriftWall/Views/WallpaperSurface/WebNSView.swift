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
    private var lastTargetFPS: Int = 30
    private var lastScrollX: Double = 0.0
    private var lastScrollY: Double = 0.0
    private var lastThemeKey: String = ""
    private var lastThemeJSON: String = ""
    private var lastReloadToken: Int = 0
    private var autoRefreshTimer: Timer?
    private var currentRefreshSeconds: Int = 0

    var isThumbnail: Bool = false

    private let mobileUA = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"
    private let desktopUA = "Mozilla/5.0 (Macintosh; Intel Mac OS X 14_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"

    /// Injected at document start so ANY website, canvas, or WebGL shader
    /// obeys KinetiDesk's pause state and FPS cap for dramatically lower GPU load.
    private static let frameControlScriptSource = """
    (function() {
      if (window.__dwBridgeInstalled) return;
      window.__dwBridgeInstalled = true;
      window.__dwPaused = false;
      window.__dwTargetFPS = 30;

      var nativeRAF = window.requestAnimationFrame.bind(window);
      var nativeCancelRAF = window.cancelAnimationFrame.bind(window);
      var pending = [];
      var nextRafId = 1;
      var scheduledTimer = null;
      var scheduledRAF = null;
      var lastRun = 0;

      function flush(ts) {
        scheduledRAF = null;
        if (window.__dwPaused) return;
        lastRun = performance.now();
        var batch = pending.splice(0, pending.length);
        for (var i = 0; i < batch.length; i++) {
          try { batch[i].cb(ts); } catch (e) {}
        }
      }

      function schedule() {
        if (window.__dwPaused || scheduledRAF !== null || scheduledTimer !== null) return;
        var fps = Math.max(5, Math.min(60, window.__dwTargetFPS || 30));
        if (fps >= 58) {
          scheduledRAF = nativeRAF(flush);
          return;
        }
        var minMs = 1000 / fps;
        var elapsed = performance.now() - lastRun;
        var wait = Math.max(0, minMs - elapsed);
        if (wait <= 2) {
          scheduledRAF = nativeRAF(flush);
        } else {
          scheduledTimer = setTimeout(function() {
            scheduledTimer = null;
            if (!window.__dwPaused) {
              scheduledRAF = nativeRAF(flush);
            }
          }, wait);
        }
      }

      window.requestAnimationFrame = function(cb) {
        var id = nextRafId++;
        pending.push({ id: id, cb: cb });
        schedule();
        return id;
      };

      window.cancelAnimationFrame = function(id) {
        for (var i = pending.length - 1; i >= 0; i--) {
          if (pending[i].id === id) {
            pending.splice(i, 1);
            return;
          }
        }
        try { nativeCancelRAF(id); } catch (e) {}
      };

      window.__dwSetState = function(paused, fps) {
        window.__dwPaused = !!paused;
        if (typeof fps === 'number' && fps > 0) {
          window.__dwTargetFPS = fps;
        }
        if (window.__dwPaused) {
          if (scheduledTimer !== null) { clearTimeout(scheduledTimer); scheduledTimer = null; }
          if (scheduledRAF !== null) { nativeCancelRAF(scheduledRAF); scheduledRAF = null; }
        } else if (pending.length > 0) {
          schedule();
        }
        try {
          window.dispatchEvent(new CustomEvent('driftwall:state', {
            detail: { paused: window.__dwPaused, fps: window.__dwTargetFPS }
          }));
        } catch (e) {}
      };
    })();
    """

    init(isThumbnail: Bool) {
        self.isThumbnail = isThumbnail
        let config = WKWebViewConfiguration()
        config.mediaTypesRequiringUserActionForPlayback = isThumbnail ? .all : []
        config.suppressesIncrementalRendering = false

        let bridgeScript = WKUserScript(
            source: Self.frameControlScriptSource,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: false
        )
        config.userContentController.addUserScript(bridgeScript)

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
        maxFPS: Int = 30,
        themePalette: AppThemePalette? = nil,
        reloadToken: Int
    ) {
        let clampedFPS = max(10, min(60, maxFPS))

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
            lastScrollX = adjustments.scrollX
            lastScrollY = adjustments.scrollY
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

        // Pause/Resume + FPS Cap
        if lastPaused != isPaused || lastTargetFPS != clampedFPS {
            lastPaused = isPaused
            lastTargetFPS = clampedFPS
            applyPlaybackState(paused: isPaused, fps: clampedFPS)
        }

        // Scroll positioning only when actually changed
        if abs(lastScrollX - adjustments.scrollX) > 0.002 || abs(lastScrollY - adjustments.scrollY) > 0.002 {
            lastScrollX = adjustments.scrollX
            lastScrollY = adjustments.scrollY
            applyScroll(x: adjustments.scrollX, y: adjustments.scrollY)
        }

        // Auto-refresh interval
        if !isThumbnail && currentRefreshSeconds != adjustments.autoRefreshSeconds {
            currentRefreshSeconds = adjustments.autoRefreshSeconds
            rebuildRefreshTimer()
        }

        // Dynamic palette theme injection for bundled HTML5 presets
        let nextKey = themePalette?.cacheKey ?? ""
        let nextJSON = themePalette?.toJSONString() ?? ""
        let hadPreviousTheme = !lastThemeKey.isEmpty
        if nextKey != lastThemeKey || urlChanged || forceReload {
            lastThemeKey = nextKey
            lastThemeJSON = nextJSON
            if !nextJSON.isEmpty {
                applyTheme(json: nextJSON)
            } else if hadPreviousTheme && !urlChanged && !forceReload {
                // Turning theme sync off restores the preset's original built-in colors.
                load(url: url)
            }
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
        let timer = Timer(timeInterval: TimeInterval(currentRefreshSeconds), repeats: true) { [weak self] _ in
            guard let self = self, !self.lastPaused else { return }
            self.webView.reload()
        }
        timer.tolerance = min(5.0, Double(currentRefreshSeconds) * 0.1)
        autoRefreshTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        applyCSS(hideScrollbars: lastHideScrollbars, customCSS: lastCustomCSS)
        applyMute(lastMuted)
        if !lastCustomJS.isEmpty {
            webView.evaluateJavaScript(lastCustomJS, completionHandler: nil)
        }
        if lastScrollX > 0.002 || lastScrollY > 0.002 {
            applyScroll(x: lastScrollX, y: lastScrollY)
        }
        if !lastThemeJSON.isEmpty {
            applyTheme(json: lastThemeJSON)
        }
        applyPlaybackState(paused: lastPaused, fps: lastTargetFPS)
    }

    private func applyTheme(json: String) {
        let js = """
        (function() {
          if (typeof window.__dwApplyTheme === 'function') {
            window.__dwApplyTheme(\(json));
          }
        })();
        """
        webView.evaluateJavaScript(js, completionHandler: nil)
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

    private func applyPlaybackState(paused: Bool, fps: Int) {
        let js = """
        (function() {
          if (typeof window.__dwSetState === 'function') {
            window.__dwSetState(\(paused ? "true" : "false"), \(fps));
          }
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
    let maxFPS: Int
    var themePalette: AppThemePalette? = nil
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
            maxFPS: maxFPS,
            themePalette: themePalette,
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
            maxFPS: maxFPS,
            themePalette: themePalette,
            reloadToken: reloadToken
        )
    }
}

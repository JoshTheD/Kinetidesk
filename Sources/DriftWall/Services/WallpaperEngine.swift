import Foundation
import AppKit
import SwiftUI
import Combine
import IOKit.ps

final class WallpaperDesktopWindow: NSWindow {
    var allowsInteraction: Bool = false
    override var canBecomeKey: Bool { allowsInteraction }
    override var canBecomeMain: Bool { false }
}

private struct RenderSignature: Equatable {
    let itemID: UUID
    let sourceURL: URL
    let adjustments: WallpaperAdjustments
    let isPaused: Bool
    let isMuted: Bool
    let maxFPS: Int
    let themeKey: String
    let frame: CGRect
}

@MainActor
final class WallpaperEngine: ObservableObject {
    @Published private(set) var displays: [DisplayInfo] = []
    @Published private(set) var autoPausedReason: String?
    @Published private(set) var isRunningOnDesktop: Bool = false

    let store: WallpaperStore
    private let manageDesktopWindows: Bool
    private var windowsByScreenID: [String: WallpaperDesktopWindow] = [:]
    private var hostingByScreenID: [String: NSHostingView<AnyView>] = [:]
    private var lastSignatureByScreenID: [String: RenderSignature] = [:]
    private var cancellables = Set<AnyCancellable>()
    private var monitorTimer: Timer?
    private var rotationTimer: Timer?
    private var lastRotationKey: String = ""
    private var screenObserver: NSObjectProtocol?
    private var workspaceObservers: [NSObjectProtocol] = []
    private var isSystemSuspended = false

    init(store: WallpaperStore, manageDesktopWindows: Bool = true) {
        self.store = store
        self.manageDesktopWindows = manageDesktopWindows
        refreshDisplays()
        bindStore()
        setupObservers()
        startMonitoring()
        rebuildRotationTimer()
        syncAllDesktopWindows()
    }

    deinit {
        if let obs = screenObserver {
            NotificationCenter.default.removeObserver(obs)
        }
        let wsCenter = NSWorkspace.shared.notificationCenter
        for obs in workspaceObservers {
            wsCenter.removeObserver(obs)
        }
        monitorTimer?.invalidate()
        rotationTimer?.invalidate()
    }

    // MARK: - Reactive Bindings

    private func bindStore() {
        store.$settings
            .receive(on: RunLoop.main)
            .sink { [weak self] s in
                guard let self = self else { return }
                self.evaluateAutoPause()
                self.syncAllDesktopWindows()
                let rotKey = "\(s.rotationEnabled)|\(s.rotationIntervalMinutes)|\(s.rotationScope.rawValue)|\(s.rotationShuffle)"
                if rotKey != self.lastRotationKey {
                    self.lastRotationKey = rotKey
                    self.rebuildRotationTimer()
                }
            }
            .store(in: &cancellables)

        store.$items
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.syncAllDesktopWindows()
            }
            .store(in: &cancellables)
    }

    private func setupObservers() {
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.refreshDisplays()
                self?.syncAllDesktopWindows()
            }
        }

        // Immediately pause GPU rendering when display sleeps or user switches/locks session.
        let wsCenter = NSWorkspace.shared.notificationCenter
        let sleepNames: [Notification.Name] = [
            NSWorkspace.screensDidSleepNotification,
            NSWorkspace.willSleepNotification,
            NSWorkspace.sessionDidResignActiveNotification
        ]
        for name in sleepNames {
            let obs = wsCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    self?.isSystemSuspended = true
                    self?.evaluateAutoPause()
                }
            }
            workspaceObservers.append(obs)
        }

        let wakeNames: [Notification.Name] = [
            NSWorkspace.screensDidWakeNotification,
            NSWorkspace.didWakeNotification,
            NSWorkspace.sessionDidBecomeActiveNotification
        ]
        for name in wakeNames {
            let obs = wsCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    self?.isSystemSuspended = false
                    self?.evaluateAutoPause()
                }
            }
            workspaceObservers.append(obs)
        }
    }

    // MARK: - Display Discovery

    static func screenID(for screen: NSScreen) -> String {
        if let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber {
            return number.stringValue
        }
        return screen.localizedName
    }

    func refreshDisplays() {
        let mainScreen = NSScreen.main
        displays = NSScreen.screens.enumerated().map { idx, screen in
            let id = Self.screenID(for: screen)
            let frame = screen.frame
            let name = screen.localizedName.isEmpty ? "Display \(idx + 1)" : screen.localizedName
            let w = Int(frame.width)
            let h = Int(frame.height)
            return DisplayInfo(
                id: id,
                name: name,
                resolutionText: "\(w)×\(h)",
                aspectRatio: max(1.0, frame.width / max(1.0, frame.height)),
                isMain: screen == mainScreen
            )
        }
    }

    // MARK: - Active Wallpaper Assignment

    func activeWallpaper(for displayKey: String) -> WallpaperItem? {
        if store.settings.mirrorAllDisplays || displayKey == AppSettings.allDisplaysKey {
            if let id = store.settings.activeWallpaperByDisplay[AppSettings.allDisplaysKey] {
                return store.item(for: id)
            }
            return store.items.first
        }
        if let id = store.settings.activeWallpaperByDisplay[displayKey] {
            return store.item(for: id)
        }
        if let fallbackID = store.settings.activeWallpaperByDisplay[AppSettings.allDisplaysKey] {
            return store.item(for: fallbackID)
        }
        return store.items.first
    }

    func apply(_ item: WallpaperItem, to displayKey: String = AppSettings.allDisplaysKey) {
        if displayKey == AppSettings.allDisplaysKey || store.settings.mirrorAllDisplays {
            store.settings.activeWallpaperByDisplay[AppSettings.allDisplaysKey] = item.id
            if store.settings.mirrorAllDisplays {
                for display in displays {
                    store.settings.activeWallpaperByDisplay[display.id] = item.id
                }
            }
        } else {
            store.settings.activeWallpaperByDisplay[displayKey] = item.id
        }
        store.settings.isWallpaperEnabled = true
        store.saveSettings()
        syncAllDesktopWindows()
        store.showToast("Applied \"\(item.title)\"")
    }

    func applyToAllDisplays(_ item: WallpaperItem) {
        store.settings.activeWallpaperByDisplay[AppSettings.allDisplaysKey] = item.id
        for display in displays {
            store.settings.activeWallpaperByDisplay[display.id] = item.id
        }
        store.settings.isWallpaperEnabled = true
        store.saveSettings()
        syncAllDesktopWindows()
        store.showToast("Applied \"\(item.title)\" to all displays")
    }

    func toggleGlobalPause() {
        store.settings.globalPaused.toggle()
        store.saveSettings()
    }

    func toggleGlobalMute() {
        store.settings.globalMuted.toggle()
        store.saveSettings()
    }

    func toggleWallpaperEnabled() {
        store.settings.isWallpaperEnabled.toggle()
        store.saveSettings()
    }

    func rotateNext() {
        let pool = rotationPool()
        guard !pool.isEmpty else { return }
        let currentID = activeWallpaper(for: AppSettings.allDisplaysKey)?.id
        let next: WallpaperItem
        if store.settings.rotationShuffle && pool.count > 1 {
            let candidates = pool.filter { $0.id != currentID }
            next = candidates.randomElement() ?? pool[0]
        } else if let idx = pool.firstIndex(where: { $0.id == currentID }) {
            next = pool[(idx + 1) % pool.count]
        } else {
            next = pool[0]
        }
        apply(next, to: AppSettings.allDisplaysKey)
    }

    private func rotationPool() -> [WallpaperItem] {
        switch store.settings.rotationScope {
        case .all:
            return store.items
        case .favorites:
            let favs = store.items.filter { $0.isFavorite }
            return favs.isEmpty ? store.items : favs
        case .gifs:
            return store.items.filter { $0.kind == .gif }
        case .web:
            return store.items.filter { $0.kind == .web }
        }
    }

    // MARK: - Effective Playback State

    var isEffectivelyPaused: Bool {
        store.settings.globalPaused || autoPausedReason != nil || !store.settings.isWallpaperEnabled || isSystemSuspended
    }

    // MARK: - Desktop Window Management

    func syncAllDesktopWindows() {
        guard manageDesktopWindows else {
            isRunningOnDesktop = false
            return
        }
        guard store.settings.isWallpaperEnabled else {
            teardownAllWindows()
            isRunningOnDesktop = false
            return
        }

        let currentScreens = NSScreen.screens
        let activeScreenIDs = Set(currentScreens.map { Self.screenID(for: $0) })

        // Remove windows for disconnected screens
        for (screenID, win) in windowsByScreenID where !activeScreenIDs.contains(screenID) {
            win.orderOut(nil)
            win.close()
            windowsByScreenID.removeValue(forKey: screenID)
            hostingByScreenID.removeValue(forKey: screenID)
            lastSignatureByScreenID.removeValue(forKey: screenID)
        }

        let targetFPS = store.settings.performanceProfile.maxFPS
        var shownAny = false

        for screen in currentScreens {
            let sID = Self.screenID(for: screen)
            guard let item = activeWallpaper(for: sID),
                  let resolvedURL = store.resolveURL(for: item) else {
                windowsByScreenID[sID]?.orderOut(nil)
                lastSignatureByScreenID.removeValue(forKey: sID)
                continue
            }

            let effectiveMuted = store.settings.globalMuted || item.adjustments.muteAudio
            let effectivePaused = isEffectivelyPaused
            let appliedPalette: AppThemePalette? = (store.settings.syncPresetsToTheme && item.isBundledPreset) ? store.settings.activePalette : nil
            let sig = RenderSignature(
                itemID: item.id,
                sourceURL: resolvedURL,
                adjustments: item.adjustments,
                isPaused: effectivePaused,
                isMuted: effectiveMuted,
                maxFPS: targetFPS,
                themeKey: appliedPalette?.cacheKey ?? "none",
                frame: screen.frame
            )

            // Skip expensive NSHostingView.rootView rebuilds when nothing affecting this screen changed!
            if lastSignatureByScreenID[sID] == sig, windowsByScreenID[sID] != nil {
                shownAny = true
                continue
            }
            lastSignatureByScreenID[sID] = sig

            let window = windowForScreen(screen, screenID: sID)
            if window.frame != screen.frame {
                window.setFrame(screen.frame, display: true)
            }

            let interactive = (item.kind == .web) && item.adjustments.interactiveMode
            window.allowsInteraction = interactive
            if window.ignoresMouseEvents == interactive {
                window.ignoresMouseEvents = !interactive
            }
            if !interactive && window.isKeyWindow {
                window.resignKey()
            }

            let rootView = AnyView(
                WallpaperSurfaceView(
                    itemID: item.id,
                    kind: item.kind,
                    sourceURL: resolvedURL,
                    adjustments: item.adjustments,
                    isPaused: effectivePaused,
                    isMuted: effectiveMuted,
                    isThumbnail: false,
                    maxFPS: targetFPS,
                    themePalette: appliedPalette,
                    reloadToken: 0
                )
                .frame(width: screen.frame.width, height: screen.frame.height)
                .ignoresSafeArea()
            )

            if let hosting = hostingByScreenID[sID] {
                hosting.rootView = rootView
            } else {
                let hosting = NSHostingView(rootView: rootView)
                hosting.frame = NSRect(origin: .zero, size: screen.frame.size)
                hosting.autoresizingMask = [.width, .height]
                window.contentView = hosting
                hostingByScreenID[sID] = hosting
            }

            window.orderBack(nil)
            shownAny = true
        }
        isRunningOnDesktop = shownAny
    }

    private func windowForScreen(_ screen: NSScreen, screenID: String) -> WallpaperDesktopWindow {
        if let existing = windowsByScreenID[screenID] {
            return existing
        }

        let window = WallpaperDesktopWindow(
            contentRect: screen.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false,
            screen: screen
        )

        // Sit strictly on the desktop wallpaper layer (above static OS picture, below Finder icons).
        let desktopLevel = Int(CGWindowLevelForKey(.desktopWindow))
        window.level = NSWindow.Level(rawValue: desktopLevel)
        window.collectionBehavior = [
            .canJoinAllSpaces,
            .stationary,
            .ignoresCycle,
            .fullScreenNone
        ]
        window.backgroundColor = NSColor(red: 0.03, green: 0.04, blue: 0.07, alpha: 1.0)
        window.isOpaque = true
        window.hasShadow = false
        window.isMovable = false
        window.isReleasedWhenClosed = false
        window.hidesOnDeactivate = false
        window.acceptsMouseMovedEvents = true
        window.ignoresMouseEvents = true
        window.sharingType = .readOnly

        windowsByScreenID[screenID] = window
        return window
    }

    private func teardownAllWindows() {
        for (_, win) in windowsByScreenID {
            win.orderOut(nil)
            win.close()
        }
        windowsByScreenID.removeAll()
        hostingByScreenID.removeAll()
        lastSignatureByScreenID.removeAll()
    }

    // MARK: - Smart Power & Fullscreen Monitoring

    private func startMonitoring() {
        monitorTimer?.invalidate()
        let timer = Timer(timeInterval: 4.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.evaluateAutoPause()
            }
        }
        timer.tolerance = 1.5
        monitorTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func rebuildRotationTimer() {
        rotationTimer?.invalidate()
        rotationTimer = nil
        guard store.settings.rotationEnabled else { return }
        let seconds = TimeInterval(max(1, store.settings.rotationIntervalMinutes) * 60)
        let timer = Timer(timeInterval: seconds, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self = self, !self.store.settings.globalPaused, self.store.settings.isWallpaperEnabled else { return }
                self.rotateNext()
            }
        }
        timer.tolerance = min(15.0, seconds * 0.1)
        rotationTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func evaluateAutoPause() {
        var reason: String?

        if isSystemSuspended {
            reason = "Display Asleep"
        } else if store.settings.pauseOnLowPowerMode && ProcessInfo.processInfo.isLowPowerModeEnabled {
            reason = "Low Power Mode"
        } else if store.settings.pauseOnBattery && Self.isRunningOnBattery() {
            reason = "On Battery"
        } else if store.settings.pauseOnFullscreen && Self.isAnotherAppTrulyFullscreen() {
            reason = "Fullscreen App"
        }

        if reason != autoPausedReason {
            autoPausedReason = reason
            syncAllDesktopWindows()
        }
    }

    private static func isRunningOnBattery() -> Bool {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] else {
            return false
        }
        for ps in list {
            if let desc = IOPSGetPowerSourceDescription(blob, ps)?.takeUnretainedValue() as? [String: Any],
               let state = desc[kIOPSPowerSourceStateKey as String] as? String,
               state == kIOPSBatteryPowerValue as String {
                return true
            }
        }
        return false
    }

    private static func isAnotherAppTrulyFullscreen() -> Bool {
        let myPID = ProcessInfo.processInfo.processIdentifier
        let screenFrames = NSScreen.screens.map { $0.frame }
        guard !screenFrames.isEmpty else { return false }
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let windowList = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            return false
        }

        for info in windowList {
            guard let layer = info[kCGWindowLayer as String] as? Int, layer == 0,
                  let pid = info[kCGWindowOwnerPID as String] as? Int32, pid != myPID,
                  let alpha = info[kCGWindowAlpha as String] as? Double, alpha > 0.9,
                  let boundsDict = info[kCGWindowBounds as String] as? [String: CGFloat],
                  let x = boundsDict["X"], let y = boundsDict["Y"],
                  let w = boundsDict["Width"], let h = boundsDict["Height"] else {
                continue
            }
            let owner = (info[kCGWindowOwnerName as String] as? String) ?? ""
            if owner == "Window Server" || owner == "Dock" || owner == "Finder" {
                continue
            }
            let winRect = CGRect(x: x, y: y, width: w, height: h)
            // Match true OS fullscreen windows covering any connected monitor.
            for frame in screenFrames {
                if abs(winRect.minX - frame.minX) <= 2 &&
                   abs(winRect.minY - frame.minY) <= 2 &&
                   winRect.width >= frame.width - 2 &&
                   winRect.height >= frame.height - 2 {
                    return true
                }
            }
        }
        return false
    }
}

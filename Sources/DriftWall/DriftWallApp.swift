import SwiftUI
import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    weak var store: WallpaperStore?
    weak var windowCoordinator: StudioWindowCoordinator?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return !(store?.settings.keepRunningInMenuBar ?? true)
    }

    /// Always reopen the Studio window when clicking the Dock icon — even when
    /// borderless desktop wallpaper windows make macOS pass `hasVisibleWindows == true`.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        Task { @MainActor in
            windowCoordinator?.showStudioWindow()
        }
        return true
    }
}

/// Captures the hosting NSWindow cleanly so StudioWindowCoordinator can attach its close handler.
private struct WindowAccessor: NSViewRepresentable {
    let coordinator: StudioWindowCoordinator

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async { [weak view] in
            if let win = view?.window {
                coordinator.attach(to: win)
            }
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async { [weak nsView] in
            if let win = nsView?.window {
                coordinator.attach(to: win)
            }
        }
    }
}

@main
struct KinetiDeskApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var store: WallpaperStore
    @StateObject private var engine: WallpaperEngine
    @StateObject private var community: CommunityService
    @StateObject private var updateManager: UpdateManager
    @StateObject private var windowCoordinator = StudioWindowCoordinator()

    init() {
        let storeInstance = WallpaperStore()
        _store = StateObject(wrappedValue: storeInstance)
        _engine = StateObject(wrappedValue: WallpaperEngine(store: storeInstance))
        _community = StateObject(wrappedValue: CommunityService(store: storeInstance))
        _updateManager = StateObject(wrappedValue: UpdateManager(store: storeInstance))
    }

    var body: some Scene {
        WindowGroup("KinetiDesk Studio", id: "main-studio") {
            ContentView(
                store: store,
                engine: engine,
                community: community,
                updateManager: updateManager,
                windowCoordinator: windowCoordinator
            )
            .background(WindowAccessor(coordinator: windowCoordinator))
            .frame(minWidth: 1080, minHeight: 680)
            .onAppear {
                appDelegate.store = store
                appDelegate.windowCoordinator = windowCoordinator
                windowCoordinator.shouldKeepRunningInMenuBar = {
                    store.settings.keepRunningInMenuBar
                }
                NSApp.activate(ignoringOtherApps: true)
            }
        }
        .windowStyle(.titleBar)
        .defaultSize(width: 1280, height: 800)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandGroup(replacing: .appSettings) {
                Button("Settings…") {
                    windowCoordinator.showStudioWindow()
                    NotificationCenter.default.post(name: .kinetiDeskOpenSettings, object: nil)
                }
                .keyboardShortcut(",", modifiers: [.command])
            }
            CommandGroup(after: .appInfo) {
                Button("Check for Updates…") {
                    updateManager.checkForUpdates(userInitiated: true)
                }
            }
            CommandMenu("Wallpaper") {
                Button(store.settings.globalPaused ? "Resume Wallpaper" : "Pause Wallpaper") {
                    engine.toggleGlobalPause()
                }
                .keyboardShortcut("p", modifiers: [.command, .shift])

                Button("Next Wallpaper") {
                    engine.rotateNext()
                }
                .keyboardShortcut("n", modifiers: [.command, .shift])

                Button(store.settings.globalMuted ? "Unmute Audio" : "Mute Audio") {
                    engine.toggleGlobalMute()
                }
                .keyboardShortcut("m", modifiers: [.command, .shift])
            }
        }

        // Use a read-only constant binding so SwiftUI's AttributeGraph can never call
        // saveSettings() inside a transaction flush (which caused a 99% CPU hang on macOS 27).
        MenuBarExtra(
            "KinetiDesk",
            systemImage: "sparkles.tv",
            isInserted: .constant(store.settings.showMenuBarIcon)
        ) {
            MenuBarView(
                store: store,
                engine: engine,
                updateManager: updateManager,
                windowCoordinator: windowCoordinator
            )
        }
        .menuBarExtraStyle(.menu)
    }
}

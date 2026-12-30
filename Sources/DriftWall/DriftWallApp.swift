import SwiftUI
import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    weak var store: WallpaperStore?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return !(store?.settings.keepRunningInMenuBar ?? true)
    }
}

@main
struct DriftWallApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var store: WallpaperStore
    @StateObject private var engine: WallpaperEngine
    @StateObject private var community: CommunityService
    @StateObject private var updateManager: UpdateManager

    init() {
        let storeInstance = WallpaperStore()
        _store = StateObject(wrappedValue: storeInstance)
        _engine = StateObject(wrappedValue: WallpaperEngine(store: storeInstance))
        _community = StateObject(wrappedValue: CommunityService(store: storeInstance))
        _updateManager = StateObject(wrappedValue: UpdateManager(store: storeInstance))
    }

    var body: some Scene {
        WindowGroup("DriftWall Studio", id: "main-studio") {
            ContentView(store: store, engine: engine, community: community, updateManager: updateManager)
                .frame(minWidth: 1080, minHeight: 680)
                .onAppear {
                    appDelegate.store = store
                    NSApp.activate(ignoringOtherApps: true)
                }
        }
        .windowStyle(.titleBar)
        .defaultSize(width: 1280, height: 800)
        .commands {
            CommandGroup(replacing: .newItem) {}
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

        MenuBarExtra("DriftWall", systemImage: "sparkles.tv") {
            MenuBarView(store: store, engine: engine, updateManager: updateManager)
        }
        .menuBarExtraStyle(.menu)
    }
}

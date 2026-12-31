import SwiftUI
import AppKit

struct MenuBarView: View {
    @ObservedObject var store: WallpaperStore
    @ObservedObject var engine: WallpaperEngine
    @ObservedObject var updateManager: UpdateManager
    @ObservedObject var windowCoordinator: StudioWindowCoordinator
    @Environment(\.openWindow) private var openWindow

    private func reopenStudio() {
        if windowCoordinator.studioWindow != nil {
            windowCoordinator.showStudioWindow()
        } else {
            openWindow(id: "main-studio")
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let active = engine.activeWallpaper(for: AppSettings.allDisplaysKey) {
                HStack(spacing: 8) {
                    Image(systemName: active.kind.systemImage)
                        .foregroundColor(DWTheme.accent)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(active.title)
                            .font(.system(size: 12.5, weight: .semibold))
                        Text(engine.isEffectivelyPaused ? "Paused" : "Active • \(active.kind.label)")
                            .font(.system(size: 10.5))
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                }
                .padding(.horizontal, 6)
                .padding(.top, 2)
            }

            Divider()

            if let update = updateManager.availableUpdate {
                Button {
                    updateManager.showingUpdateSheet = true
                    reopenStudio()
                } label: {
                    Label("Update Available (v\(update.version))…", systemImage: "arrow.down.circle.fill")
                }
                Divider()
            }

            Button {
                engine.toggleWallpaperEnabled()
            } label: {
                Label(
                    store.settings.isWallpaperEnabled ? "Disable Wallpaper" : "Enable Wallpaper",
                    systemImage: store.settings.isWallpaperEnabled ? "eye.slash" : "eye"
                )
            }

            Button {
                engine.toggleGlobalPause()
            } label: {
                Label(
                    store.settings.globalPaused ? "Resume Animation" : "Pause Animation",
                    systemImage: store.settings.globalPaused ? "play.fill" : "pause.fill"
                )
            }

            Button {
                engine.toggleGlobalMute()
            } label: {
                Label(
                    store.settings.globalMuted ? "Unmute Audio" : "Mute Audio",
                    systemImage: store.settings.globalMuted ? "speaker.wave.2" : "speaker.slash"
                )
            }

            Button {
                engine.rotateNext()
            } label: {
                Label("Next Wallpaper", systemImage: "forward.end")
            }

            let favorites = store.items.filter { $0.isFavorite }
            if !favorites.isEmpty {
                Divider()
                Menu("Favorites") {
                    ForEach(favorites.prefix(12)) { item in
                        Button {
                            engine.apply(item, to: AppSettings.allDisplaysKey)
                        } label: {
                            Text(item.title)
                        }
                    }
                }
            }

            Divider()

            Button {
                reopenStudio()
            } label: {
                Label("Open KinetiDesk Studio", systemImage: "macwindow")
            }

            Button {
                updateManager.checkForUpdates(userInitiated: true)
                reopenStudio()
            } label: {
                Label("Check for Updates…", systemImage: "arrow.triangle.2.circlepath")
            }

            Button(role: .destructive) {
                NSApp.terminate(nil)
            } label: {
                Label("Quit KinetiDesk", systemImage: "power")
            }
        }
        .padding(6)
        .frame(width: 240)
    }
}

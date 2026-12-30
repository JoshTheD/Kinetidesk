import SwiftUI
import AppKit

struct SettingsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var store: WallpaperStore
    @ObservedObject var engine: WallpaperEngine
    @ObservedObject var updateManager: UpdateManager
    @ObservedObject var community: CommunityService
    @State private var cacheSize: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("DriftWall Settings")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(.white)
                    Text("Control desktop engine performance, multi-display behavior, and playlist cycling.")
                        .font(.system(size: 11.5))
                        .foregroundColor(DWTheme.textSecondary)
                }
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 18))
                        .foregroundColor(DWTheme.textMuted)
                }
                .buttonStyle(.plain)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    settingsCard {
                        DWSectionHeader(title: "Desktop Engine", icon: "desktopcomputer")
                        DWToggleRow(
                            title: "Live Wallpaper Enabled",
                            subtitle: "Show active GIF or web wallpaper behind desktop icons",
                            isOn: binding(\.isWallpaperEnabled)
                        )
                        DWToggleRow(
                            title: "Mirror Across All Displays",
                            subtitle: "When off, each connected monitor can run a different wallpaper",
                            isOn: binding(\.mirrorAllDisplays)
                        )
                        DWToggleRow(
                            title: "Keep Running in Menu Bar",
                            subtitle: "Closing the studio window keeps your live wallpaper active",
                            isOn: binding(\.keepRunningInMenuBar)
                        )
                    }

                    settingsCard {
                        DWSectionHeader(title: "Smart Playback Rules", icon: "bolt.shield.fill")
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("Performance Mode")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundColor(DWTheme.textPrimary)
                                Spacer()
                                Text(store.settings.performanceProfile.shortLabel)
                                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                    .foregroundColor(DWTheme.accent)
                            }
                            Picker("", selection: binding(\.performanceProfile)) {
                                ForEach(PerformanceProfile.allCases) { profile in
                                    Text(profile.label).tag(profile)
                                }
                            }
                            .pickerStyle(.segmented)
                            .labelsHidden()
                            Text(store.settings.performanceProfile.description)
                                .font(.system(size: 10.5))
                                .foregroundColor(DWTheme.textSecondary)
                        }
                        Divider().background(DWTheme.border)
                        DWToggleRow(
                            title: "Pause When App Covers Screen",
                            subtitle: "Saves GPU & CPU during fullscreen or maximized apps",
                            isOn: binding(\.pauseOnFullscreen)
                        )
                        DWToggleRow(
                            title: "Pause in Low Power Mode",
                            subtitle: "Respects macOS Low Power Mode automatically",
                            isOn: binding(\.pauseOnLowPowerMode)
                        )
                        DWToggleRow(
                            title: "Pause on Battery Power",
                            subtitle: "Only animate while connected to power adapter",
                            isOn: binding(\.pauseOnBattery)
                        )
                    }

                    settingsCard {
                        DWSectionHeader(title: "Playlist Auto-Rotation", icon: "repeat")
                        DWToggleRow(
                            title: "Enable Automatic Rotation",
                            subtitle: "Cycle through wallpapers on a schedule",
                            isOn: binding(\.rotationEnabled)
                        )
                        HStack {
                            Text("Rotation Scope")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(DWTheme.textPrimary)
                            Spacer()
                            Picker("", selection: binding(\.rotationScope)) {
                                ForEach(RotationScope.allCases) { scope in
                                    Text(scope.label).tag(scope)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 170)
                        }
                        HStack {
                            Text("Change Every")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(DWTheme.textPrimary)
                            Spacer()
                            Picker("", selection: binding(\.rotationIntervalMinutes)) {
                                Text("1 minute").tag(1)
                                Text("5 minutes").tag(5)
                                Text("15 minutes").tag(15)
                                Text("30 minutes").tag(30)
                                Text("1 hour").tag(60)
                                Text("3 hours").tag(180)
                            }
                            .labelsHidden()
                            .frame(width: 170)
                        }
                        DWToggleRow(
                            title: "Shuffle Order",
                            isOn: binding(\.rotationShuffle)
                        )
                    }

                    settingsCard {
                        DWSectionHeader(title: "Updates & Community", icon: "arrow.triangle.2.circlepath")
                        DWToggleRow(
                            title: "Automatically Check for Updates",
                            subtitle: "Current version v\(updateManager.currentVersion) • Checks GitHub Releases",
                            isOn: binding(\.autoCheckUpdates)
                        )
                        HStack {
                            if let msg = updateManager.statusMessage {
                                Text(msg)
                                    .font(.system(size: 11))
                                    .foregroundColor(updateManager.availableUpdate != nil ? DWTheme.accent : DWTheme.textSecondary)
                            } else if let err = updateManager.errorMessage {
                                Text(err)
                                    .font(.system(size: 11))
                                    .foregroundColor(DWTheme.danger)
                            } else {
                                Text("GitHub Releases auto-installer")
                                    .font(.system(size: 11))
                                    .foregroundColor(DWTheme.textMuted)
                            }
                            Spacer()
                            Button(updateManager.isChecking ? "Checking…" : "Check Now") {
                                updateManager.checkForUpdates(userInitiated: true)
                            }
                            .buttonStyle(DWSecondaryButtonStyle(compact: true))
                            .disabled(updateManager.isChecking)
                        }
                        Divider().background(DWTheme.border)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Community Catalog URL")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(DWTheme.textSecondary)
                            HStack(spacing: 6) {
                                TextField("https://raw.githubusercontent.com/…/catalog.json", text: binding(\.communityCatalogURL))
                                    .textFieldStyle(.plain)
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundColor(.white)
                                    .padding(6)
                                    .background(RoundedRectangle(cornerRadius: 6).fill(DWTheme.bgPanel))
                                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(DWTheme.border, lineWidth: 0.8))
                                Button("Sync") {
                                    community.refresh()
                                }
                                .buttonStyle(DWSecondaryButtonStyle(compact: true))
                            }
                        }
                    }

                    settingsCard {
                        DWSectionHeader(title: "Storage & Cache", icon: "internaldrive")
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Imported Media Folder")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundColor(DWTheme.textPrimary)
                                Text("Currently using \(cacheSize)")
                                    .font(.system(size: 11))
                                    .foregroundColor(DWTheme.textSecondary)
                            }
                            Spacer()
                            Button("Reveal") {
                                NSWorkspace.shared.open(store.mediaDirectoryURL)
                            }
                            .buttonStyle(DWSecondaryButtonStyle(compact: true))
                            Button("Clean Unused") {
                                store.clearUnusedMediaFiles()
                                cacheSize = store.mediaFolderSizeString()
                            }
                            .buttonStyle(DWSecondaryButtonStyle(compact: true))
                        }
                    }
                }
            }

            HStack {
                if let reason = engine.autoPausedReason {
                    Label("Auto-paused right now (\(reason))", systemImage: "pause.circle.fill")
                        .font(.system(size: 11.5))
                        .foregroundColor(DWTheme.warning)
                }
                Spacer()
                Button("Done") { dismiss() }
                    .buttonStyle(DWPrimaryButtonStyle())
            }
        }
        .padding(22)
        .frame(width: 540, height: 590)
        .background(DWTheme.bgPanel)
        .preferredColorScheme(.dark)
        .onAppear {
            cacheSize = store.mediaFolderSizeString()
        }
    }

    private func binding<T>(_ keyPath: WritableKeyPath<AppSettings, T>) -> Binding<T> {
        Binding(
            get: { store.settings[keyPath: keyPath] },
            set: { newValue in
                store.settings[keyPath: keyPath] = newValue
                store.saveSettings()
            }
        )
    }

    @ViewBuilder
    private func settingsCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            content()
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(DWTheme.bgCard))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(DWTheme.border, lineWidth: 0.8))
    }
}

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
                    Text("KinetiDesk Settings")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(DWTheme.textPrimary)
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
                        DWSectionHeader(title: "Appearance & Theme", icon: "paintpalette.fill")
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                            ForEach(AppThemeID.allCases) { theme in
                                let pal = theme.palette
                                let isSelected = store.settings.themeID == theme
                                Button {
                                    DWTheme.current = pal
                                    store.settings.themeID = theme
                                    store.saveSettings()
                                } label: {
                                    HStack(spacing: 9) {
                                        HStack(spacing: 2.5) {
                                            ForEach(Array(pal.swatchHexes.enumerated()), id: \.offset) { _, hex in
                                                Circle()
                                                    .fill(Color(hex: hex))
                                                    .frame(width: 11, height: 11)
                                                    .overlay(Circle().stroke(Color.black.opacity(0.22), lineWidth: 0.5))
                                            }
                                        }
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(theme.displayName)
                                                .font(.system(size: 11.5, weight: isSelected ? .bold : .medium))
                                                .foregroundColor(DWTheme.textPrimary)
                                                .lineLimit(1)
                                            Text(pal.isLight ? "Light" : "Dark")
                                                .font(.system(size: 9.5))
                                                .foregroundColor(DWTheme.textMuted)
                                        }
                                        Spacer(minLength: 2)
                                        if isSelected {
                                            Image(systemName: "checkmark.circle.fill")
                                                .font(.system(size: 13))
                                                .foregroundColor(DWTheme.accent)
                                        }
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 8)
                                    .background(
                                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                                            .fill(isSelected ? DWTheme.accent.opacity(0.14) : DWTheme.bgPanel)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                                            .stroke(isSelected ? DWTheme.accent : DWTheme.border, lineWidth: isSelected ? 1.4 : 0.8)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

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
                            title: "Pause When App Is Fullscreen",
                            subtitle: "Saves GPU & CPU during fullscreen games or video",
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
        .frame(width: 560, height: 640)
        .background(DWTheme.bgPanel)
        .preferredColorScheme(store.settings.themeID.palette.isLight ? .light : .dark)
        .id(store.settings.themeID)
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

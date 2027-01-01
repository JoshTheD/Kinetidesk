import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct SettingsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var store: WallpaperStore
    @ObservedObject var engine: WallpaperEngine
    @ObservedObject var updateManager: UpdateManager
    @ObservedObject var community: CommunityService
    @State private var cacheSize: String = ""
    @State private var showCustomBuilder: Bool = false
    @State private var builderName: String = "My Palette"
    @State private var builderIsLight: Bool = false
    @State private var builderBG: Color = Color(hex: "#161320")
    @State private var builderCard: Color = Color(hex: "#231E33")
    @State private var builderAccent: Color = Color(hex: "#FF7AC6")
    @State private var builderAccent2: Color = Color(hex: "#78E8FF")
    @State private var themeError: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("KinetiDesk Settings")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(DWTheme.textPrimary)
                    Text("Customize themes, upload palettes, tune performance, and manage updates.")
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
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Close Settings")
                .accessibilityLabel("Close Settings")
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    settingsCard {
                        HStack {
                            DWSectionHeader(title: "Appearance & Theme", icon: "paintpalette.fill")
                            Spacer()
                            Button {
                                importPaletteJSON()
                            } label: {
                                Label("Import JSON…", systemImage: "square.and.arrow.down")
                            }
                            .buttonStyle(DWSecondaryButtonStyle(compact: true))

                            Button {
                                showCustomBuilder.toggle()
                            } label: {
                                Label("New Palette", systemImage: showCustomBuilder ? "chevron.up" : "plus")
                            }
                            .buttonStyle(DWSecondaryButtonStyle(compact: true))
                        }

                        DWToggleRow(
                            title: "Sync Pre-Designed Wallpapers to Theme",
                            subtitle: "Recolor built-in backgrounds and gallery thumbnails to match your active palette",
                            isOn: binding(\.syncPresetsToTheme)
                        )

                        if let err = themeError {
                            Text(err)
                                .font(.system(size: 11))
                                .foregroundColor(DWTheme.danger)
                        }

                        if showCustomBuilder {
                            VStack(alignment: .leading, spacing: 10) {
                                TextField("Palette Name", text: $builderName)
                                    .textFieldStyle(.plain)
                                    .font(.system(size: 12))
                                    .foregroundColor(DWTheme.textPrimary)
                                    .padding(7)
                                    .background(RoundedRectangle(cornerRadius: 7).fill(DWTheme.bgPanel))
                                    .overlay(RoundedRectangle(cornerRadius: 7).stroke(DWTheme.borderStrong, lineWidth: 0.8))

                                HStack(spacing: 12) {
                                    ColorPicker("Base", selection: $builderBG, supportsOpacity: false)
                                    ColorPicker("Card", selection: $builderCard, supportsOpacity: false)
                                    ColorPicker("Accent", selection: $builderAccent, supportsOpacity: false)
                                    ColorPicker("Accent 2", selection: $builderAccent2, supportsOpacity: false)
                                }
                                .font(.system(size: 11))
                                .foregroundColor(DWTheme.textSecondary)

                                HStack {
                                    Toggle("Light mode text", isOn: $builderIsLight)
                                        .toggleStyle(.switch)
                                        .controlSize(.mini)
                                        .font(.system(size: 11))
                                        .foregroundColor(DWTheme.textSecondary)
                                    Spacer()
                                    Button("Save & Apply Palette") {
                                        createCustomPalette()
                                    }
                                    .buttonStyle(DWPrimaryButtonStyle(compact: true))
                                }
                            }
                            .padding(10)
                            .background(RoundedRectangle(cornerRadius: 9).fill(DWTheme.bgElevated.opacity(0.6)))
                            .overlay(RoundedRectangle(cornerRadius: 9).stroke(DWTheme.accent.opacity(0.35), lineWidth: 0.8))
                        }

                        // Built-in Themes Grid
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                            ForEach(AppThemeID.allCases) { theme in
                                let pal = theme.palette
                                let isSelected = (store.settings.selectedCustomThemeID == nil && store.settings.themeID == theme)
                                themeTile(palette: pal, isSelected: isSelected, customID: nil) {
                                    store.selectBuiltInTheme(theme)
                                }
                            }
                        }

                        // Uploaded / Custom Themes
                        if !store.settings.customThemes.isEmpty {
                            Divider().background(DWTheme.border)
                            DWSectionHeader(title: "Custom Uploaded Palettes", icon: "sparkles")
                            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                                ForEach(store.settings.customThemes) { custom in
                                    let pal = custom.toAppThemePalette()
                                    let isSelected = (store.settings.selectedCustomThemeID == custom.id)
                                    themeTile(palette: pal, isSelected: isSelected, customID: custom.id) {
                                        store.selectCustomTheme(custom.id)
                                    }
                                }
                            }
                        }
                    }

                    settingsCard {
                        DWSectionHeader(title: "Accessibility", icon: "accessibility")
                        DWToggleRow(
                            title: "Reduce Motion",
                            subtitle: "Disable UI hover zoom and smooth transitions across the studio",
                            isOn: binding(\.reduceMotion)
                        )
                        DWToggleRow(
                            title: "High Contrast Borders",
                            subtitle: "Strengthen active outlines and control edges for readability",
                            isOn: binding(\.highContrast)
                        )
                        DWToggleRow(
                            title: "Larger Controls",
                            subtitle: "Increase click target padding for sidebar rows and quick widgets",
                            isOn: binding(\.largerControls)
                        )
                        DWToggleRow(
                            title: "Show Keyboard Focus Rings",
                            subtitle: "Keep clear outlines visible when navigating by keyboard",
                            isOn: binding(\.showFocusRings)
                        )
                    }

                    settingsCard {
                        HStack {
                            DWSectionHeader(title: "Sidebar Widgets", icon: "square.grid.2x2")
                            Spacer()
                            Button("Reset Default") {
                                store.resetSidebarWidgets()
                            }
                            .buttonStyle(DWSecondaryButtonStyle(compact: true))
                        }
                        Text("Customize the quick widgets in the bottom-left dock. Settings always stays pinned on the right, and your layout persists across updates.")
                            .font(.system(size: 10.5))
                            .foregroundColor(DWTheme.textSecondary)
                        SidebarWidgetEditorList(store: store)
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
                                    .foregroundColor(DWTheme.textPrimary)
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
        .frame(width: 600, height: 690)
        .background(DWTheme.bgPanel)
        .preferredColorScheme(store.settings.activePalette.isLight ? .light : .dark)
        .id(store.settings.activePalette.cacheKey)
        .onAppear {
            cacheSize = store.mediaFolderSizeString()
        }
    }

    @ViewBuilder
    private func themeTile(palette pal: AppThemePalette, isSelected: Bool, customID: UUID?, onSelect: @escaping () -> Void) -> some View {
        HStack(spacing: 8) {
            Button(action: onSelect) {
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
                        Text(pal.name)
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
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(pal.name), \(pal.isLight ? "light" : "dark") theme")
            .accessibilityAddTraits(isSelected ? .isSelected : [])

            if let cid = customID,
               let customObj = store.settings.customThemes.first(where: { $0.id == cid }) {
                Button {
                    exportPaletteJSON(customObj)
                } label: {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 11))
                        .foregroundColor(DWTheme.textMuted)
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Export palette JSON")
                .accessibilityLabel("Export \(pal.name) JSON")

                Button {
                    store.deleteCustomTheme(cid)
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 11))
                        .foregroundColor(DWTheme.danger.opacity(0.85))
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Delete custom palette")
                .accessibilityLabel("Delete \(pal.name) palette")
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

    private func importPaletteJSON() {
        themeError = nil
        let panel = NSOpenPanel()
        panel.title = "Import Color Palette JSON"
        panel.allowedContentTypes = [.json]
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try store.importCustomTheme(from: url)
        } catch {
            themeError = "Could not import palette: \(error.localizedDescription)"
        }
    }

    private func exportPaletteJSON(_ custom: CustomThemePalette) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "\(custom.name.lowercased().replacingOccurrences(of: " ", with: "-")).json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        if let data = try? custom.exportJSONData() {
            try? data.write(to: url, options: .atomic)
            store.showToast("Exported \(custom.name)")
        }
    }

    private func createCustomPalette() {
        let bg = builderBG.toHexString()
        let card = builderCard.toHexString()
        let accent = builderAccent.toHexString()
        let accent2 = builderAccent2.toHexString()
        let trimmed = builderName.trimmingCharacters(in: .whitespacesAndNewlines)
        let palette = CustomThemePalette(
            id: UUID(),
            name: trimmed.isEmpty ? "Custom Palette" : trimmed,
            isLight: builderIsLight,
            bgCanvasHex: bg,
            bgPanelHex: CustomThemePalette.shiftHex(bg, by: builderIsLight ? -0.04 : 0.04),
            bgCardHex: card,
            bgElevatedHex: CustomThemePalette.shiftHex(card, by: builderIsLight ? -0.06 : 0.07),
            accentHex: accent,
            accentSecondaryHex: accent2,
            successHex: builderIsLight ? "#40A02B" : "#28E09B",
            warningHex: builderIsLight ? "#DF8E1D" : "#FFB84D",
            dangerHex: builderIsLight ? "#D20F39" : "#FF5C75",
            textPrimaryHex: builderIsLight ? "#2A2D3D" : "#F0F4FF",
            textSecondaryHex: builderIsLight ? "#4E5368" : "#A6ADC8",
            textMutedHex: builderIsLight ? "#6C7186" : "#77819B"
        )
        store.saveCustomTheme(palette, select: true)
        showCustomBuilder = false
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

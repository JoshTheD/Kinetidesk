import SwiftUI
import AppKit
import UniformTypeIdentifiers

enum SettingsCategory: String, CaseIterable, Identifiable {
    case appearance
    case widgets
    case desktop
    case performance
    case rotation
    case accessibility
    case safety
    case community
    case updates
    case storage

    var id: String { rawValue }

    var title: String {
        switch self {
        case .appearance: return "Appearance"
        case .widgets: return "Sidebar Widgets"
        case .desktop: return "Desktop & Background"
        case .performance: return "Performance"
        case .rotation: return "Rotation"
        case .accessibility: return "Accessibility"
        case .safety: return "Safety & Age Ratings"
        case .community: return "Community"
        case .updates: return "Updates"
        case .storage: return "Storage"
        }
    }

    var shortTitle: String {
        switch self {
        case .desktop: return "Desktop"
        case .safety: return "Safety"
        case .updates: return "Updates"
        default: return title
        }
    }

    var icon: String {
        switch self {
        case .appearance: return "paintpalette.fill"
        case .widgets: return "square.grid.2x2.fill"
        case .desktop: return "desktopcomputer"
        case .performance: return "bolt.shield.fill"
        case .rotation: return "repeat"
        case .accessibility: return "accessibility"
        case .safety: return "shield.lefthalf.filled"
        case .community: return "person.3.fill"
        case .updates: return "arrow.triangle.2.circlepath"
        case .storage: return "internaldrive.fill"
        }
    }

    var badgeColor: Color {
        switch self {
        case .appearance: return Color(hex: "#9B6BFF")
        case .widgets: return Color(hex: "#00B8E6")
        case .desktop: return Color(hex: "#4C7DFF")
        case .performance: return Color(hex: "#FF9F38")
        case .rotation: return Color(hex: "#28C77F")
        case .accessibility: return Color(hex: "#007AFF")
        case .safety: return Color(hex: "#FF453A")
        case .community: return Color(hex: "#38BDF8")
        case .updates: return Color(hex: "#20C9B0")
        case .storage: return Color(hex: "#7C8798")
        }
    }

    var searchKeywords: String {
        switch self {
        case .appearance:
            return "appearance theme palette color catppuccin mocha macchiato frappe latte gruvbox nord tokyo dracula rose pine custom json upload import export sync preset background thumbnail advanced search filter file type dimensions resolution hex"
        case .widgets:
            return "sidebar widgets dock bottom left quick toggle fps refresh rate pause mute theme reset reorder customize"
        case .desktop:
            return "desktop background menu bar icon tray hide run background keep running enabled live wallpaper mirror displays monitor dock"
        case .performance:
            return "performance fps 15 30 60 eco balanced smooth gpu battery fullscreen low power pause smart playback"
        case .rotation:
            return "rotation playlist cycle timer interval shuffle favorites scope auto change"
        case .accessibility:
            return "accessibility reduce motion high contrast larger controls keyboard focus rings voiceover readable"
        case .safety:
            return "safety age rating 18+ mature nsfw nudity explicit filter moderation admin approval hide show adult"
        case .community:
            return "community upload server api cloudflare worker r2 d1 wrangler setup guide direct moderation admin key catalog url sync 100mb"
        case .updates:
            return "updates check version github releases auto installer"
        case .storage:
            return "storage cache folder media reveal clean unused disk space"
        }
    }
}

struct SettingsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var store: WallpaperStore
    @ObservedObject var engine: WallpaperEngine
    @ObservedObject var updateManager: UpdateManager
    @ObservedObject var community: CommunityService

    @State private var selectedCategory: SettingsCategory = .appearance
    @State private var searchText: String = ""
    @State private var cacheSize: String = ""
    @State private var showCustomBuilder: Bool = false
    @State private var builderName: String = "My Palette"
    @State private var builderIsLight: Bool = false
    @State private var builderBG: Color = Color(hex: "#161320")
    @State private var builderCard: Color = Color(hex: "#231E33")
    @State private var builderAccent: Color = Color(hex: "#FF7AC6")
    @State private var builderAccent2: Color = Color(hex: "#78E8FF")
    @State private var themeError: String?
    @State private var showingSetupWizard: Bool = false

    private var trimmedQuery: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private var isSearching: Bool { !trimmedQuery.isEmpty }

    private var matchingCategories: [SettingsCategory] {
        guard isSearching else { return [selectedCategory] }
        return SettingsCategory.allCases.filter { cat in
            cat.title.lowercased().contains(trimmedQuery) ||
            cat.searchKeywords.lowercased().contains(trimmedQuery)
        }
    }

    var body: some View {
        HStack(spacing: 0) {
            // Left Sidebar — Search Bar + macOS-style Categories
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 7) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(DWTheme.textMuted)
                    TextField("Search", text: $searchText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .foregroundColor(DWTheme.textPrimary)
                        .accessibilityLabel("Search settings")
                    if !searchText.isEmpty {
                        Button {
                            searchText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 11.5))
                                .foregroundColor(DWTheme.textMuted)
                                .frame(width: 20, height: 20)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help("Clear search")
                        .accessibilityLabel("Clear search")
                    }
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(DWTheme.bgCard)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(DWTheme.borderStrong, lineWidth: store.settings.highContrast ? 1.2 : 0.8)
                )
                .padding(.horizontal, 12)
                .padding(.top, 16)

                ScrollView {
                    VStack(alignment: .leading, spacing: 3) {
                        ForEach(SettingsCategory.allCases) { category in
                            let isHighlighted = isSearching
                                ? matchingCategories.contains(category)
                                : (selectedCategory == category)
                            Button {
                                selectedCategory = category
                                if isSearching { searchText = "" }
                            } label: {
                                HStack(spacing: 9) {
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                                            .fill(category.badgeColor)
                                            .frame(width: 22, height: 22)
                                        Image(systemName: category.icon)
                                            .font(.system(size: 11, weight: .semibold))
                                            .foregroundColor(.white)
                                    }
                                    Text(category.shortTitle)
                                        .font(.system(size: 12.5, weight: isHighlighted ? .semibold : .medium))
                                        .foregroundColor(isHighlighted ? DWTheme.textPrimary : DWTheme.textSecondary)
                                        .lineLimit(1)
                                    Spacer(minLength: 0)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, store.settings.largerControls ? 8 : 5.5)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(isHighlighted ? DWTheme.accent.opacity(isSearching ? 0.12 : 0.18) : Color.clear)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .stroke(
                                            isHighlighted && store.settings.highContrast ? DWTheme.accent.opacity(0.8) : Color.clear,
                                            lineWidth: 1.2
                                        )
                                )
                                .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(category.title)
                            .accessibilityAddTraits(selectedCategory == category && !isSearching ? .isSelected : [])
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                }
                .frame(maxHeight: .infinity)

                Text("KinetiDesk v\(updateManager.currentVersion)")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundColor(DWTheme.textMuted)
                    .padding(.horizontal, 14)
                    .padding(.bottom, 12)
            }
            .frame(width: 214)
            .background(DWTheme.bgPanel)

            Divider().background(DWTheme.border)

            // Right Content Pane
            VStack(alignment: .leading, spacing: 0) {
                // Pane Header
                HStack(spacing: 10) {
                    if isSearching {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(DWTheme.accent)
                        Text("Results for “\(searchText.trimmingCharacters(in: .whitespacesAndNewlines))”")
                            .font(.system(size: 17, weight: .bold))
                            .foregroundColor(DWTheme.textPrimary)
                            .lineLimit(1)
                    } else {
                        ZStack {
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(selectedCategory.badgeColor)
                                .frame(width: 26, height: 26)
                            Image(systemName: selectedCategory.icon)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(.white)
                        }
                        Text(selectedCategory.title)
                            .font(.system(size: 17, weight: .bold))
                            .foregroundColor(DWTheme.textPrimary)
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
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 12)

                Divider().background(DWTheme.border)

                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        if matchingCategories.isEmpty {
                            VStack(spacing: 10) {
                                Image(systemName: "magnifyingglass")
                                    .font(.system(size: 28))
                                    .foregroundColor(DWTheme.textMuted)
                                Text("No settings match “\(searchText)”")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundColor(DWTheme.textPrimary)
                                Button("Clear Search") {
                                    searchText = ""
                                }
                                .buttonStyle(DWSecondaryButtonStyle(compact: true))
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 60)
                        } else {
                            ForEach(matchingCategories) { category in
                                sectionView(for: category, showCategoryLabel: isSearching)
                            }
                        }
                    }
                    .padding(20)
                }

                Divider().background(DWTheme.border)

                HStack {
                    if let reason = engine.autoPausedReason {
                        Label("Auto-paused right now (\(reason))", systemImage: "pause.circle.fill")
                            .font(.system(size: 11.5))
                            .foregroundColor(DWTheme.warning)
                    } else if !store.settings.showMenuBarIcon {
                        Label("Menu bar icon hidden — reopen anytime via Dock", systemImage: "eye.slash")
                            .font(.system(size: 11))
                            .foregroundColor(DWTheme.textSecondary)
                    }
                    Spacer()
                    Button("Done") { dismiss() }
                        .buttonStyle(DWPrimaryButtonStyle(compact: true))
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(DWTheme.bgCanvas)
        }
        .frame(width: 780, height: 590)
        .preferredColorScheme(store.settings.activePalette.isLight ? .light : .dark)
        .sheet(isPresented: $showingSetupWizard) {
            CommunitySetupSheet(store: store, community: community)
        }
        .onAppear {
            let mediaDir = store.mediaDirectoryURL
            Task.detached(priority: .utility) {
                var total: Int64 = 0
                if let files = try? FileManager.default.contentsOfDirectory(at: mediaDir, includingPropertiesForKeys: [.fileSizeKey]) {
                    for url in files {
                        total += Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
                    }
                }
                let formatted = ByteCountFormatter.string(fromByteCount: total, countStyle: .file)
                await MainActor.run { cacheSize = formatted }
            }
        }
    }

    @ViewBuilder
    private func sectionView(for category: SettingsCategory, showCategoryLabel: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if showCategoryLabel {
                Text(category.title.uppercased())
                    .font(.system(size: 10, weight: .bold))
                    .tracking(0.8)
                    .foregroundColor(DWTheme.textMuted)
                    .padding(.leading, 2)
            }

            switch category {
            case .appearance:
                appearanceSection
            case .widgets:
                widgetsSection
            case .desktop:
                desktopSection
            case .performance:
                performanceSection
            case .rotation:
                rotationSection
            case .accessibility:
                accessibilitySection
            case .safety:
                safetySection
            case .community:
                communitySection
            case .updates:
                updatesSection
            case .storage:
                storageSection
            }
        }
    }

    private var appearanceSection: some View {
        settingsCard {
            HStack {
                DWSectionHeader(title: "Theme & Color Palette", icon: "paintpalette.fill")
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
            DWToggleRow(
                title: "Enable Advanced Search Filters",
                subtitle: "Show file type, exact hex color tolerance, screen dimensions, and author filters in Community",
                isOn: binding(\.showAdvancedSearch)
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

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(AppThemeID.allCases) { theme in
                    let pal = theme.palette
                    let isSelected = (store.settings.selectedCustomThemeID == nil && store.settings.themeID == theme)
                    themeTile(palette: pal, isSelected: isSelected, customID: nil) {
                        store.selectBuiltInTheme(theme)
                    }
                }
            }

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
    }

    private var widgetsSection: some View {
        settingsCard {
            HStack {
                DWSectionHeader(title: "Bottom-Left Quick Dock", icon: "square.grid.2x2")
                Spacer()
                Button("Reset Default") {
                    store.resetSidebarWidgets()
                }
                .buttonStyle(DWSecondaryButtonStyle(compact: true))
            }
            Text("Add, remove, and reorder quick widgets. Settings always stays pinned on the right, and your layout persists across updates.")
                .font(.system(size: 11))
                .foregroundColor(DWTheme.textSecondary)
            SidebarWidgetEditorList(store: store)
        }
    }

    private var desktopSection: some View {
        settingsCard {
            DWSectionHeader(title: "Desktop Engine & Background", icon: "desktopcomputer")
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
            Divider().background(DWTheme.border)
            DWToggleRow(
                title: "Keep Running in Background",
                subtitle: "Closing the studio window keeps your live wallpaper running silently",
                isOn: binding(\.keepRunningInMenuBar)
            )
            DWToggleRow(
                title: "Show Menu Bar Icon",
                subtitle: "Turn off to run cleanly in the background without an icon in the macOS menu bar — reopen anytime via the Dock or Spotlight",
                isOn: binding(\.showMenuBarIcon)
            )
        }
    }

    private var performanceSection: some View {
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
    }

    private var rotationSection: some View {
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
    }

    private var accessibilitySection: some View {
        settingsCard {
            DWSectionHeader(title: "Accessibility & Readability", icon: "accessibility")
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
    }

    private var safetySection: some View {
        settingsCard {
            DWSectionHeader(title: "Content Safety & Age Ratings", icon: "shield.lefthalf.filled")
            DWToggleRow(
                title: "Show 18+ Community Wallpapers",
                subtitle: "When off (default), wallpapers rated 18+ or tagged NSFW are hidden from the Community page",
                isOn: binding(\.showMatureContent)
            )
            Divider().background(DWTheme.border)
            Text("When sharing a wallpaper, KinetiDesk runs an automatic on-device heuristic check on sampled frames and metadata. If flagged, you can submit for admin approval, tag as 18+, or cancel the upload. Automated screening is a helper and not a replacement for human review.")
                .font(.system(size: 10.5))
                .foregroundColor(DWTheme.textMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var communitySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            settingsCard {
                DWSectionHeader(title: "Direct Community Server", icon: "person.3.fill")
                VStack(alignment: .leading, spacing: 4) {
                    Text("Community API URL (Direct In-App Uploads up to 100 MB)")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(DWTheme.textSecondary)
                    HStack(spacing: 6) {
                        TextField("https://kinetidesk-community-api.<you>.workers.dev", text: binding(\.communityAPIBaseURL))
                            .textFieldStyle(.plain)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundColor(DWTheme.textPrimary)
                            .padding(6)
                            .background(RoundedRectangle(cornerRadius: 6).fill(DWTheme.bgPanel))
                            .overlay(RoundedRectangle(cornerRadius: 6).stroke(DWTheme.border, lineWidth: 0.8))
                        Button("Test") {
                            Task { @MainActor in
                                do {
                                    let h = try await community.checkHealth()
                                    store.showToast("Connected! Max upload: \(h.maxUploadMB ?? 100) MB")
                                } catch {
                                    store.showToast(error.localizedDescription)
                                }
                            }
                        }
                        .buttonStyle(DWSecondaryButtonStyle(compact: true))
                    }
                    Text(community.isDirectAPIConfigured
                         ? "Direct uploads enabled — users can upload GIF, MP4, MOV, WebM, PNG, JPG, WebP & HEIC straight inside KinetiDesk."
                         : "Not connected yet — browsing falls back to the read-only catalog URL below until you paste a Worker URL.")
                        .font(.system(size: 10.5))
                        .foregroundColor(community.isDirectAPIConfigured ? DWTheme.success : DWTheme.textMuted)
                }
                Divider().background(DWTheme.border)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Fallback Catalog URL (Read-Only)")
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
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color(hex: "#38BDF8").opacity(0.18))
                            .frame(width: 40, height: 40)
                        Image(systemName: "wand.and.stars")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(Color(hex: "#38BDF8"))
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Automatic Setup — No Terminal Needed")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(DWTheme.textPrimary)
                        Text("Paste a free Cloudflare API token and KinetiDesk creates the storage, database, and upload server for you automatically.")
                            .font(.system(size: 11))
                            .foregroundColor(DWTheme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                }
                HStack(spacing: 8) {
                    Button {
                        showingSetupWizard = true
                    } label: {
                        Label(community.isDirectAPIConfigured ? "Re-Run Guided Setup…" : "Start Guided Setup…", systemImage: "sparkles")
                    }
                    .buttonStyle(DWPrimaryButtonStyle(compact: true))
                    if let healthURL = URL(string: "\(community.normalizedAPIBaseURL)/api/health"), community.isDirectAPIConfigured {
                        Button("Open Health Check") {
                            NSWorkspace.shared.open(healthURL)
                        }
                        .buttonStyle(DWSecondaryButtonStyle(compact: true))
                    }
                }
            }

            DisclosureGroup("Advanced: Manual Terminal Setup (Optional)") {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("If you prefer deploying via Wrangler CLI instead of the Guided Setup wizard:")
                            .font(.system(size: 10.5))
                            .foregroundColor(DWTheme.textMuted)
                        Spacer()
                        Button("Copy Commands") {
                            let cmds = """
                            cd community-api
                            npm install
                            npx wrangler login
                            npx wrangler r2 bucket create kinetidesk-community
                            npx wrangler d1 create kinetidesk-community-db
                            # Paste the printed database_id into community-api/wrangler.toml
                            npm run db:init
                            npx wrangler secret put ADMIN_KEY
                            npm run deploy
                            """
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(cmds, forType: .string)
                            store.showToast("Copied setup commands!")
                        }
                        .buttonStyle(DWSecondaryButtonStyle(compact: true))
                    }
                    Text("1. Enable R2 on a free account at dash.cloudflare.com.\n2. Run the copied commands inside `community-api/` (Node.js 20+ required).\n3. Paste the printed `https://…workers.dev` URL above and click **Test**.")
                        .font(.system(size: 10.5))
                        .foregroundColor(DWTheme.textSecondary)
                }
                .padding(.top, 6)
            }
            .font(.system(size: 11, weight: .medium))
            .foregroundColor(DWTheme.textSecondary)
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 11).fill(DWTheme.bgCard))
            .overlay(RoundedRectangle(cornerRadius: 11).stroke(DWTheme.border, lineWidth: 0.8))
        }
    }

    private var updatesSection: some View {
        settingsCard {
            DWSectionHeader(title: "App Updates", icon: "arrow.triangle.2.circlepath")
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
        }
    }

    private var storageSection: some View {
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
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(DWTheme.border, lineWidth: store.settings.highContrast ? 1.2 : 0.8)
        )
    }
}

import SwiftUI
import AppKit

struct InspectorView: View {
    @ObservedObject var store: WallpaperStore
    @ObservedObject var engine: WallpaperEngine
    let selectedDisplayKey: String
    @Binding var selectedID: UUID?
    var isStudioVisible: Bool = true

    @State private var activeTab: InspectorTab = .adjust
    @State private var draftURL: String = ""
    @State private var draftTitle: String = ""
    @State private var reloadToken: Int = 0
    @State private var tintColor: Color = Color(hex: "#00D4FF")
    @State private var backdropColor: Color = Color(hex: "#090B11")
    @State private var isAppActive: Bool = NSApp.isActive

    private var selectedIndex: Int? {
        guard let id = selectedID else { return nil }
        return store.items.firstIndex(where: { $0.id == id })
    }

    var body: some View {
        Group {
            if let idx = selectedIndex {
                let item = store.items[idx]
                inspectorContent(for: item, index: idx)
                    .onAppear { syncDraftFields(from: item) }
                    .onChange(of: selectedID) { _, _ in
                        if let newIdx = selectedIndex {
                            syncDraftFields(from: store.items[newIdx])
                        }
                    }
            } else {
                VStack(spacing: 10) {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 32))
                        .foregroundColor(DWTheme.textMuted)
                    Text("Select a wallpaper")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundColor(DWTheme.textSecondary)
                    Text("Adjust playback speed, framing, website URL, CSS injection, and color grading right here.")
                        .font(.system(size: 11.5))
                        .foregroundColor(DWTheme.textMuted)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(DWTheme.bgPanel)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            isAppActive = true
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
            isAppActive = false
        }
    }

    private func syncDraftFields(from item: WallpaperItem) {
        draftTitle = item.title
        draftURL = item.source
        tintColor = Color(hex: item.adjustments.tintHex)
        backdropColor = Color(hex: item.adjustments.backdropHex)
    }

    private func itemBinding(for id: UUID, fallback: WallpaperItem) -> Binding<WallpaperItem> {
        Binding(
            get: { store.items.first(where: { $0.id == id }) ?? fallback },
            set: { updated in
                guard let idx = store.items.firstIndex(where: { $0.id == id }) else { return }
                store.items[idx] = updated
                store.saveLibrary()
                if store.settings.autoApplyChanges &&
                    engine.activeWallpaper(for: selectedDisplayKey)?.id == updated.id {
                    engine.syncAllDesktopWindows()
                }
            }
        )
    }

    @ViewBuilder
    private func inspectorContent(for item: WallpaperItem, index: Int) -> some View {
        let binding = itemBinding(for: item.id, fallback: item)
        let isActive = engine.activeWallpaper(for: selectedDisplayKey)?.id == item.id

        VStack(spacing: 0) {
            // Live Preview Header
            VStack(alignment: .leading, spacing: 10) {
                ZStack(alignment: .topTrailing) {
                    if let url = store.resolveURL(for: item) {
                        let appliedPalette: AppThemePalette? = (store.settings.syncPresetsToTheme && item.isBundledPreset) ? store.settings.activePalette : nil
                        WallpaperSurfaceView(
                            itemID: item.id,
                            kind: item.kind,
                            sourceURL: url,
                            adjustments: item.adjustments,
                            isPaused: !isStudioVisible || !isAppActive || engine.isEffectivelyPaused,
                            isMuted: true,
                            isThumbnail: false,
                            maxFPS: min(store.settings.performanceProfile.maxFPS, 30),
                            themePalette: appliedPalette,
                            reloadToken: reloadToken
                        )
                    } else {
                        DWTheme.bgCard
                    }

                    HStack(spacing: 5) {
                        DWBadge(
                            text: item.kind.label,
                            color: badgeColor(for: item.kind)
                        )
                        if isActive {
                            DWBadge(text: "LIVE", color: DWTheme.success, solid: true)
                        }
                    }
                    .padding(8)
                }
                .aspectRatio(16.0 / 10.0, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(isActive ? DWTheme.success.opacity(0.6) : DWTheme.borderStrong, lineWidth: 1)
                )

                // Editable title + favorite
                HStack(spacing: 8) {
                    TextField("Wallpaper name", text: $draftTitle)
                        .textFieldStyle(.plain)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(DWTheme.textPrimary)
                        .onSubmit {
                            var copy = item
                            let cleaned = draftTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                            if !cleaned.isEmpty {
                                copy.title = cleaned
                                binding.wrappedValue = copy
                            }
                        }
                    Spacer()
                    Button {
                        store.toggleFavorite(item.id)
                    } label: {
                        Image(systemName: item.isFavorite ? "heart.fill" : "heart")
                            .font(.system(size: 14))
                            .foregroundColor(item.isFavorite ? Color(hex: "#FF5E99") : DWTheme.textSecondary)
                            .frame(width: 28, height: 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(item.isFavorite ? "Remove from Favorites" : "Add to Favorites")
                    .accessibilityLabel(item.isFavorite ? "Remove from Favorites" : "Add to Favorites")
                }

                // Apply Buttons
                HStack(spacing: 8) {
                    Button {
                        engine.apply(item, to: selectedDisplayKey)
                    } label: {
                        Label(
                            isActive ? "Re-Apply" : "Set as Wallpaper",
                            systemImage: isActive ? "checkmark.circle.fill" : "display"
                        )
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(DWPrimaryButtonStyle(compact: true))

                    Menu {
                        Button {
                            engine.applyToAllDisplays(item)
                        } label: {
                            Label("Apply to All Displays", systemImage: "rectangle.3.group")
                        }
                        ForEach(engine.displays) { disp in
                            Button {
                                engine.apply(item, to: disp.id)
                            } label: {
                                Label("Apply to \(disp.name)", systemImage: "display")
                            }
                        }
                        Divider()
                        Button {
                            if let copy = store.duplicate(item.id) {
                                selectedID = copy.id
                            }
                        } label: {
                            Label("Duplicate", systemImage: "plus.square.on.square")
                        }
                        Button {
                            var copy = item
                            copy.adjustments = .default
                            binding.wrappedValue = copy
                            syncDraftFields(from: copy)
                        } label: {
                            Label("Reset All Adjustments", systemImage: "arrow.counterclockwise")
                        }
                        Divider()
                        Button(role: .destructive) {
                            let nextID = store.items.first(where: { $0.id != item.id })?.id
                            selectedID = nextID
                            store.delete(item.id)
                        } label: {
                            Label("Remove", systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 13, weight: .bold))
                            .frame(width: 24, height: 18)
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    .padding(.horizontal, 6)
                    .padding(.vertical, 5)
                    .background(RoundedRectangle(cornerRadius: 8).fill((DWTheme.current.isLight ? Color.black : Color.white).opacity(0.06)))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(DWTheme.borderStrong, lineWidth: 0.8))
                    .accessibilityLabel("More actions for \(item.title)")
                }

                // Segmented Inspector Tabs
                HStack(spacing: 4) {
                    ForEach(InspectorTab.allCases) { tab in
                        let isSel = activeTab == tab
                        Button {
                            activeTab = tab
                        } label: {
                            Text(tab.label)
                                .font(.system(size: 11.5, weight: isSel ? .semibold : .medium))
                                .foregroundColor(isSel ? DWTheme.textPrimary : DWTheme.textSecondary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                                .background(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .fill(isSel ? DWTheme.accent.opacity(0.2) : Color.clear)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .stroke(isSel ? DWTheme.accent.opacity(store.settings.highContrast ? 0.8 : 0.4) : Color.clear, lineWidth: store.settings.highContrast ? 1.4 : 0.8)
                                )
                                .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(tab.label) tab")
                        .accessibilityAddTraits(isSel ? .isSelected : [])
                    }
                }
                .padding(3)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(DWTheme.bgCard))
            }
            .padding(14)

            Divider().background(DWTheme.border)

            // Tab Controls Scroll Body
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    switch activeTab {
                    case .adjust:
                        adjustTab(binding: binding, item: item)
                    case .visuals:
                        visualsTab(binding: binding, item: item)
                    case .source:
                        sourceTab(binding: binding, item: item)
                    }
                }
                .padding(14)
            }

            Divider().background(DWTheme.border)

            // Live Auto-Apply Footer
            HStack {
                Toggle("Live sync changes", isOn: Binding(
                    get: { store.settings.autoApplyChanges },
                    set: {
                        store.settings.autoApplyChanges = $0
                        store.saveSettings()
                    }
                ))
                .toggleStyle(.switch)
                .controlSize(.mini)
                .font(.system(size: 11))
                .foregroundColor(DWTheme.textSecondary)
                Spacer()
                Button("Reset") {
                    var copy = item
                    if activeTab == .visuals {
                        copy.adjustments.resetVisuals()
                    } else {
                        copy.adjustments.resetLayout()
                    }
                    binding.wrappedValue = copy
                    syncDraftFields(from: copy)
                }
                .buttonStyle(.plain)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(DWTheme.accent)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
        }
    }

    private func badgeColor(for kind: WallpaperKind) -> Color {
        switch kind {
        case .gif: return DWTheme.accent
        case .video: return Color(hex: "#FF9F38")
        case .image: return DWTheme.success
        case .web: return DWTheme.accentSecondary
        }
    }

    @ViewBuilder
    private func adjustTab(binding: Binding<WallpaperItem>, item: WallpaperItem) -> some View {
        if item.kind != .web {
            if item.kind.isAnimated {
                DWSectionHeader(title: "Playback", icon: "play.circle.fill")
                DWSliderRow(
                    title: "Animation Speed",
                    value: binding.adjustments.playbackSpeed,
                    range: 0.1...3.0,
                    defaultValue: 1.0,
                    format: { String(format: "%.2f×", $0) }
                )

                Divider().background(DWTheme.border)
            }

            DWSectionHeader(title: "Framing", icon: "aspectratio")
            VStack(alignment: .leading, spacing: 6) {
                Text("Fit Mode")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundColor(DWTheme.textPrimary.opacity(0.88))
                Picker("", selection: binding.adjustments.fitMode) {
                    ForEach(FitMode.allCases) { mode in
                        Text(mode.label).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }

            DWSliderRow(
                title: "Zoom",
                value: binding.adjustments.zoom,
                range: 0.5...2.5,
                defaultValue: 1.0,
                format: { "\(Int(round($0 * 100)))%" }
            )
            DWSliderRow(
                title: "Horizontal Offset",
                value: binding.adjustments.offsetX,
                range: -1.0...1.0,
                defaultValue: 0.0,
                format: { "\(Int(round($0 * 100)))%" }
            )
            DWSliderRow(
                title: "Vertical Offset",
                value: binding.adjustments.offsetY,
                range: -1.0...1.0,
                defaultValue: 0.0,
                format: { "\(Int(round($0 * 100)))%" }
            )
        } else {
            DWSectionHeader(title: "Web Page Controls", icon: "globe")
            DWToggleRow(
                title: "Interactive Desktop",
                subtitle: "Allow clicks, scrolling & hover directly on desktop",
                isOn: binding.adjustments.interactiveMode
            )
            DWToggleRow(
                title: "Hide Scrollbars",
                subtitle: "Injects clean CSS to hide browser scrollbars",
                isOn: binding.adjustments.hideScrollbars
            )
            DWToggleRow(
                title: "Mute Page Audio",
                subtitle: "Silences embedded videos and sound effects",
                isOn: binding.adjustments.muteAudio
            )

            Divider().background(DWTheme.border)

            DWSectionHeader(title: "Zoom & Position", icon: "magnifyingglass")
            DWSliderRow(
                title: "Page Zoom",
                value: binding.adjustments.webZoom,
                range: 0.4...2.5,
                defaultValue: 1.0,
                format: { "\(Int(round($0 * 100)))%" }
            )
            DWSliderRow(
                title: "Scroll X",
                value: binding.adjustments.scrollX,
                range: 0.0...1.0,
                defaultValue: 0.0,
                format: { "\(Int(round($0 * 100)))%" }
            )
            DWSliderRow(
                title: "Scroll Y",
                value: binding.adjustments.scrollY,
                range: 0.0...1.0,
                defaultValue: 0.0,
                format: { "\(Int(round($0 * 100)))%" }
            )
            DWSliderRow(
                title: "Shift X",
                value: binding.adjustments.offsetX,
                range: -0.5...0.5,
                defaultValue: 0.0,
                format: { "\(Int(round($0 * 100)))%" }
            )
            DWSliderRow(
                title: "Shift Y",
                value: binding.adjustments.offsetY,
                range: -0.5...0.5,
                defaultValue: 0.0,
                format: { "\(Int(round($0 * 100)))%" }
            )

            Divider().background(DWTheme.border)

            DWSectionHeader(title: "Auto Refresh", icon: "arrow.clockwise")
            Picker("Refresh Interval", selection: binding.adjustments.autoRefreshSeconds) {
                Text("Off").tag(0)
                Text("Every 30 sec").tag(30)
                Text("Every 1 min").tag(60)
                Text("Every 5 min").tag(300)
                Text("Every 15 min").tag(900)
                Text("Every 30 min").tag(1800)
                Text("Every 1 hour").tag(3600)
            }
            .pickerStyle(.menu)
            .font(.system(size: 12))
        }

        Divider().background(DWTheme.border)

        DWSectionHeader(title: "Transform & Backdrop", icon: "arrow.left.and.right.righttriangle.left.righttriangle.right")
        HStack(spacing: 8) {
            Button {
                binding.adjustments.flipHorizontal.wrappedValue.toggle()
            } label: {
                Label("Flip H", systemImage: "arrow.left.and.right")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(DWSecondaryButtonStyle(compact: true))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(item.adjustments.flipHorizontal ? DWTheme.accent : Color.clear, lineWidth: 1.2)
            )

            Button {
                binding.adjustments.flipVertical.wrappedValue.toggle()
            } label: {
                Label("Flip V", systemImage: "arrow.up.and.down")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(DWSecondaryButtonStyle(compact: true))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(item.adjustments.flipVertical ? DWTheme.accent : Color.clear, lineWidth: 1.2)
            )
        }

        ColorPicker("Backdrop Color", selection: $backdropColor, supportsOpacity: false)
            .font(.system(size: 11.5, weight: .medium))
            .onChange(of: backdropColor) { _, newColor in
                binding.adjustments.backdropHex.wrappedValue = newColor.toHexString()
            }
    }

    @ViewBuilder
    private func visualsTab(binding: Binding<WallpaperItem>, item: WallpaperItem) -> some View {
        DWSectionHeader(title: "Color Grading", icon: "paintpalette.fill")

        DWSliderRow(
            title: "Brightness",
            value: binding.adjustments.brightness,
            range: -0.5...0.5,
            defaultValue: 0.0,
            format: { String(format: "%+.0f%%", $0 * 100) }
        )
        DWSliderRow(
            title: "Contrast",
            value: binding.adjustments.contrast,
            range: 0.5...1.8,
            defaultValue: 1.0,
            format: { "\(Int(round($0 * 100)))%" }
        )
        DWSliderRow(
            title: "Saturation",
            value: binding.adjustments.saturation,
            range: 0.0...2.0,
            defaultValue: 1.0,
            format: { "\(Int(round($0 * 100)))%" }
        )
        DWSliderRow(
            title: "Hue Shift",
            value: binding.adjustments.hueRotation,
            range: -180...180,
            defaultValue: 0.0,
            format: { "\(Int(round($0)))°" }
        )

        Divider().background(DWTheme.border)

        DWSectionHeader(title: "Atmosphere", icon: "sparkles")
        DWSliderRow(
            title: "Blur",
            value: binding.adjustments.blurRadius,
            range: 0.0...24.0,
            defaultValue: 0.0,
            format: { String(format: "%.1f px", $0) }
        )
        DWSliderRow(
            title: "Opacity",
            value: binding.adjustments.opacity,
            range: 0.1...1.0,
            defaultValue: 1.0,
            format: { "\(Int(round($0 * 100)))%" }
        )
        DWSliderRow(
            title: "Vignette",
            value: binding.adjustments.vignette,
            range: 0.0...1.0,
            defaultValue: 0.0,
            format: { "\(Int(round($0 * 100)))%" }
        )

        Divider().background(DWTheme.border)

        DWSectionHeader(title: "Color Tint Overlay", icon: "eyedropper")
        ColorPicker("Tint Color", selection: $tintColor, supportsOpacity: false)
            .font(.system(size: 11.5, weight: .medium))
            .onChange(of: tintColor) { _, newColor in
                binding.adjustments.tintHex.wrappedValue = newColor.toHexString()
            }
        DWSliderRow(
            title: "Tint Intensity",
            value: binding.adjustments.tintStrength,
            range: 0.0...0.65,
            defaultValue: 0.0,
            format: { "\(Int(round($0 * 100)))%" }
        )
    }

    @ViewBuilder
    private func sourceTab(binding: Binding<WallpaperItem>, item: WallpaperItem) -> some View {
        if item.kind == .web {
            DWSectionHeader(title: "Website URL", icon: "link")
            if item.isBundledPreset {
                Text("Built-in interactive HTML5 wallpaper preset (\(item.source)).")
                    .font(.system(size: 11.5))
                    .foregroundColor(DWTheme.textSecondary)
                HStack(spacing: 8) {
                    Button {
                        reloadToken += 1
                    } label: {
                        Label("Reload Preview", systemImage: "arrow.clockwise")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(DWSecondaryButtonStyle(compact: true))
                }
            } else {
                TextField("https://example.com", text: $draftURL)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundColor(DWTheme.textPrimary)
                    .padding(8)
                    .background(RoundedRectangle(cornerRadius: 7).fill(DWTheme.bgCard))
                    .overlay(RoundedRectangle(cornerRadius: 7).stroke(DWTheme.borderStrong, lineWidth: 0.8))
                    .onSubmit {
                        applyURLChange(binding: binding, item: item)
                    }

                HStack(spacing: 8) {
                    Button {
                        applyURLChange(binding: binding, item: item)
                    } label: {
                        Label("Apply URL", systemImage: "checkmark")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(DWPrimaryButtonStyle(compact: true))

                    Button {
                        reloadToken += 1
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .buttonStyle(DWSecondaryButtonStyle(compact: true))
                    .help("Reload Web Page")

                    if let url = store.resolveURL(for: item) {
                        Button {
                            NSWorkspace.shared.open(url)
                        } label: {
                            Image(systemName: "safari")
                        }
                        .buttonStyle(DWSecondaryButtonStyle(compact: true))
                        .help("Open in Default Browser")
                    }
                }

                DWToggleRow(
                    title: "Mobile User Agent",
                    subtitle: "Load compact mobile layout for widgets or feeds",
                    isOn: binding.adjustments.useMobileUserAgent
                )
            }

            Divider().background(DWTheme.border)

            DWSectionHeader(title: "Custom CSS Injection", icon: "chevron.left.forwardslash.chevron.right")
            TextEditor(text: binding.adjustments.customCSS)
                .font(.system(size: 11, design: .monospaced))
                .foregroundColor(DWTheme.textPrimary)
                .scrollContentBackground(.hidden)
                .padding(6)
                .frame(height: 92)
                .background(RoundedRectangle(cornerRadius: 8).fill(DWTheme.bgCard))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(DWTheme.border, lineWidth: 0.8))
            Text("Hide headers, tweak opacity, or override page backgrounds dynamically.")
                .font(.system(size: 10))
                .foregroundColor(DWTheme.textMuted)

            DWSectionHeader(title: "Custom JavaScript", icon: "terminal")
            TextEditor(text: binding.adjustments.customJS)
                .font(.system(size: 11, design: .monospaced))
                .foregroundColor(DWTheme.textPrimary)
                .scrollContentBackground(.hidden)
                .padding(6)
                .frame(height: 76)
                .background(RoundedRectangle(cornerRadius: 8).fill(DWTheme.bgCard))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(DWTheme.border, lineWidth: 0.8))
        } else {
            let sectionTitle = item.kind == .video ? "Video Source Details" : (item.kind == .image ? "Image Source Details" : "GIF Source Details")
            DWSectionHeader(title: sectionTitle, icon: "doc.richtext")
            VStack(alignment: .leading, spacing: 8) {
                metaRow(label: "File", value: item.isBundledPreset ? "Built-in Preset" : item.source)
                if let w = item.width, let h = item.height {
                    metaRow(label: "Resolution", value: "\(w) × \(h) px")
                }
                if let frames = item.frameCount, item.kind == .gif {
                    metaRow(label: "Frames", value: "\(frames)")
                }
                if let bytes = item.fileSizeBytes {
                    metaRow(label: "Size", value: ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file))
                }
                if let colors = item.dominantColors, !colors.isEmpty {
                    HStack {
                        Text("Palette")
                            .font(.system(size: 11))
                            .foregroundColor(DWTheme.textMuted)
                        Spacer()
                        HStack(spacing: 4) {
                            ForEach(colors.prefix(5), id: \.self) { hex in
                                Circle()
                                    .fill(Color(hex: hex))
                                    .frame(width: 12, height: 12)
                                    .overlay(Circle().stroke(Color.white.opacity(0.28), lineWidth: 0.8))
                                    .help(hex)
                            }
                        }
                    }
                }
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 9).fill(DWTheme.bgCard))
            .overlay(RoundedRectangle(cornerRadius: 9).stroke(DWTheme.border, lineWidth: 0.8))

            HStack(spacing: 8) {
                if item.kind == .gif {
                    Button {
                        let panel = NSOpenPanel()
                        panel.allowedContentTypes = [.gif]
                        panel.canChooseFiles = true
                        panel.canChooseDirectories = false
                        if panel.runModal() == .OK, let url = panel.url {
                            try? store.replaceLocalGIF(for: item.id, with: url)
                        }
                    } label: {
                        Label("Replace GIF…", systemImage: "arrow.triangle.2.circlepath")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(DWSecondaryButtonStyle(compact: true))
                }

                if let url = store.resolveURL(for: item) {
                    Button {
                        NSWorkspace.shared.activateFileViewerSelecting([url])
                    } label: {
                        if item.kind == .gif {
                            Image(systemName: "folder")
                        } else {
                            Label("Reveal in Finder", systemImage: "folder")
                                .frame(maxWidth: .infinity)
                        }
                    }
                    .buttonStyle(DWSecondaryButtonStyle(compact: true))
                    .help("Reveal in Finder")
                }
            }
        }
    }

    private func applyURLChange(binding: Binding<WallpaperItem>, item: WallpaperItem) {
        guard let normalized = URL.normalizedWebURL(from: draftURL) else { return }
        var copy = item
        copy.source = normalized.absoluteString
        copy.isLocalFile = normalized.isFileURL
        copy.isBundledPreset = false
        binding.wrappedValue = copy
        draftURL = normalized.absoluteString
        reloadToken += 1
        WebSnapshotCache.shared.invalidate(for: normalized)
        store.showToast("Updated website URL")
    }

    private func metaRow(label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 11))
                .foregroundColor(DWTheme.textMuted)
            Spacer()
            Text(value)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundColor(DWTheme.textPrimary)
                .lineLimit(1)
                .truncationMode(.middle)
        }
    }
}

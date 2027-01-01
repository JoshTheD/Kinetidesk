import SwiftUI

/// Wraps widget tiles into clean horizontal rows so pills like "30 FPS" never collapse inside narrow sidebars.
struct WidgetFlowLayout: Layout {
    var horizontalSpacing: CGFloat = 6
    var verticalSpacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var rowHeight: CGFloat = 0
        var maxRowWidth: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX > 0 && currentX + size.width > maxWidth {
                maxRowWidth = max(maxRowWidth, currentX - horizontalSpacing)
                currentX = 0
                currentY += rowHeight + verticalSpacing
                rowHeight = 0
            }
            currentX += size.width + horizontalSpacing
            rowHeight = max(rowHeight, size.height)
        }
        maxRowWidth = max(maxRowWidth, currentX - (currentX > 0 ? horizontalSpacing : 0))
        return CGSize(width: maxRowWidth, height: currentY + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var currentX = bounds.minX
        var currentY = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX > bounds.minX && currentX + size.width > bounds.maxX {
                currentX = bounds.minX
                currentY += rowHeight + verticalSpacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: currentX, y: currentY), proposal: ProposedViewSize(size))
            currentX += size.width + horizontalSpacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

/// Customizable bottom-left quick widget dock with a permanently pinned Settings button.
struct SidebarWidgetDock: View {
    @ObservedObject var store: WallpaperStore
    @ObservedObject var engine: WallpaperEngine
    @ObservedObject var updateManager: UpdateManager
    @Binding var showingSettings: Bool
    @State private var showingCustomizer = false

    private var tileHeight: CGFloat { store.settings.largerControls ? 32 : 28 }
    private var iconWidth: CGFloat { store.settings.largerControls ? 34 : 30 }

    var body: some View {
        HStack(alignment: .bottom, spacing: 6) {
            WidgetFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                ForEach(store.settings.sidebarWidgets) { widget in
                    widgetButton(for: widget)
                        .contextMenu {
                            let idx = store.settings.sidebarWidgets.firstIndex(of: widget)
                            if let idx = idx, idx > 0 {
                                Button {
                                    store.moveSidebarWidget(widget, offset: -1)
                                } label: {
                                    Label("Move Left", systemImage: "arrow.left")
                                }
                            }
                            if let idx = idx, idx < store.settings.sidebarWidgets.count - 1 {
                                Button {
                                    store.moveSidebarWidget(widget, offset: 1)
                                } label: {
                                    Label("Move Right", systemImage: "arrow.right")
                                }
                            }
                            Button(role: .destructive) {
                                store.toggleSidebarWidget(widget)
                            } label: {
                                Label("Remove Widget", systemImage: "minus.circle")
                            }
                            Divider()
                            Button {
                                showingCustomizer = true
                            } label: {
                                Label("Customize Widgets…", systemImage: "slider.horizontal.3")
                            }
                        }
                }

                // Compact "+" button to customize the dock directly in place
                Button {
                    showingCustomizer.toggle()
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundColor(DWTheme.textMuted)
                        .frame(width: store.settings.largerControls ? 28 : 24, height: tileHeight)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill((DWTheme.current.isLight ? Color.black : Color.white).opacity(0.04))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(DWTheme.borderStrong, style: StrokeStyle(lineWidth: 0.8, dash: [3, 2]))
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)
                .help("Customize sidebar widgets")
                .accessibilityLabel("Customize sidebar widgets")
                .popover(isPresented: $showingCustomizer, arrowEdge: .top) {
                    SidebarWidgetCustomizerPopover(store: store)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // Settings stays permanently pinned outside the customizable widget list
            Button {
                showingSettings = true
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(DWTheme.textPrimary)
                    .frame(width: iconWidth, height: tileHeight)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill((DWTheme.current.isLight ? Color.black : Color.white).opacity(0.06))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(DWTheme.borderStrong, lineWidth: store.settings.highContrast ? 1.4 : 0.8)
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .buttonStyle(.plain)
            .help("Settings")
            .accessibilityLabel("Open Settings")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .contextMenu {
            Button {
                showingCustomizer = true
            } label: {
                Label("Customize Widgets…", systemImage: "slider.horizontal.3")
            }
            Button {
                store.resetSidebarWidgets()
            } label: {
                Label("Reset Widgets to Default", systemImage: "arrow.counterclockwise")
            }
        }
    }

    @ViewBuilder
    private func widgetButton(for widget: SidebarWidgetID) -> some View {
        let isHighlighted = isWidgetHighlighted(widget)
        Button {
            trigger(widget)
        } label: {
            Group {
                if widget == .fps {
                    HStack(spacing: 3.5) {
                        Image(systemName: "speedometer")
                            .font(.system(size: 9.5, weight: .bold))
                        Text(store.settings.performanceProfile.shortLabel)
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .foregroundColor(DWTheme.accent)
                    .padding(.horizontal, 8)
                    .frame(height: 28)
                    .fixedSize(horizontal: true, vertical: false)
                } else if widget == .theme {
                    ZStack(alignment: .bottomTrailing) {
                        Image(systemName: "paintpalette.fill")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundColor(DWTheme.textPrimary)
                        Circle()
                            .fill(DWTheme.accent)
                            .frame(width: 6, height: 6)
                            .offset(x: 3, y: 2)
                    }
                    .frame(width: 30, height: 28)
                } else {
                    Image(systemName: iconName(for: widget))
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(isHighlighted ? DWTheme.accent : DWTheme.textPrimary)
                        .frame(width: 30, height: 28)
                }
            }
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(
                        isHighlighted
                            ? DWTheme.accent.opacity(0.16)
                            : (DWTheme.current.isLight ? Color.black : Color.white).opacity(0.06)
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(
                        isHighlighted ? DWTheme.accent.opacity(store.settings.highContrast ? 0.85 : 0.45) : DWTheme.borderStrong,
                        lineWidth: store.settings.highContrast ? 1.4 : 0.8
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .help(tooltip(for: widget))
        .accessibilityLabel(tooltip(for: widget))
    }

    private func iconName(for widget: SidebarWidgetID) -> String {
        switch widget {
        case .playPause:
            return store.settings.globalPaused ? "play.fill" : "pause.fill"
        case .mute:
            return store.settings.globalMuted ? "speaker.slash.fill" : "speaker.wave.2.fill"
        case .fps:
            return "speedometer"
        case .next:
            return "forward.end.fill"
        case .theme:
            return "paintpalette.fill"
        case .syncTheme:
            return "sparkles"
        case .rotation:
            return "repeat"
        case .enable:
            return "power"
        case .fullscreenPause:
            return "macwindow.on.rectangle"
        case .checkUpdate:
            return updateManager.availableUpdate != nil ? "arrow.down.circle.fill" : "arrow.triangle.2.circlepath"
        }
    }

    private func isWidgetHighlighted(_ widget: SidebarWidgetID) -> Bool {
        switch widget {
        case .playPause: return store.settings.globalPaused
        case .mute: return false
        case .fps: return true
        case .next: return false
        case .theme: return false
        case .syncTheme: return store.settings.syncPresetsToTheme
        case .rotation: return store.settings.rotationEnabled
        case .enable: return store.settings.isWallpaperEnabled
        case .fullscreenPause: return store.settings.pauseOnFullscreen
        case .checkUpdate: return updateManager.availableUpdate != nil
        }
    }

    private func tooltip(for widget: SidebarWidgetID) -> String {
        switch widget {
        case .playPause: return store.settings.globalPaused ? "Resume Playback" : "Pause Playback"
        case .mute: return store.settings.globalMuted ? "Unmute Audio" : "Mute Audio"
        case .fps: return "Refresh Rate: \(store.settings.performanceProfile.label) — Click to cycle"
        case .next: return "Next Wallpaper"
        case .theme: return "Theme: \(store.settings.activePalette.name) — Click to cycle"
        case .syncTheme: return store.settings.syncPresetsToTheme ? "Preset Theme Sync: On" : "Preset Theme Sync: Off"
        case .rotation: return store.settings.rotationEnabled ? "Playlist Cycle: On" : "Playlist Cycle: Off"
        case .enable: return store.settings.isWallpaperEnabled ? "Disable Wallpaper" : "Enable Wallpaper"
        case .fullscreenPause: return store.settings.pauseOnFullscreen ? "Pause on Fullscreen: On" : "Pause on Fullscreen: Off"
        case .checkUpdate: return updateManager.availableUpdate.map { "Update v\($0.version) available" } ?? "Check for Updates"
        }
    }

    private func trigger(_ widget: SidebarWidgetID) {
        switch widget {
        case .playPause:
            engine.toggleGlobalPause()
        case .mute:
            engine.toggleGlobalMute()
        case .fps:
            let all = PerformanceProfile.allCases
            if let idx = all.firstIndex(of: store.settings.performanceProfile) {
                store.settings.performanceProfile = all[(idx + 1) % all.count]
                store.saveSettings()
                store.showToast("Refresh Rate: \(store.settings.performanceProfile.label)")
            }
        case .next:
            engine.rotateNext()
        case .theme:
            let all = AppThemeID.allCases
            if store.settings.selectedCustomThemeID != nil {
                store.selectBuiltInTheme(all[0])
            } else if let idx = all.firstIndex(of: store.settings.themeID) {
                store.selectBuiltInTheme(all[(idx + 1) % all.count])
            }
            store.showToast("Theme: \(store.settings.activePalette.name)")
        case .syncTheme:
            store.settings.syncPresetsToTheme.toggle()
            store.saveSettings()
            store.showToast(store.settings.syncPresetsToTheme ? "Preset theme sync enabled" : "Preset theme sync disabled")
        case .rotation:
            store.settings.rotationEnabled.toggle()
            store.saveSettings()
            store.showToast(store.settings.rotationEnabled ? "Playlist cycle enabled" : "Playlist cycle paused")
        case .enable:
            store.settings.isWallpaperEnabled.toggle()
            store.saveSettings()
            store.showToast(store.settings.isWallpaperEnabled ? "Wallpaper enabled" : "Wallpaper disabled")
        case .fullscreenPause:
            store.settings.pauseOnFullscreen.toggle()
            store.saveSettings()
            store.showToast(store.settings.pauseOnFullscreen ? "Pause on fullscreen enabled" : "Pause on fullscreen disabled")
        case .checkUpdate:
            if updateManager.availableUpdate != nil {
                updateManager.showingUpdateSheet = true
            } else {
                updateManager.checkForUpdates(userInitiated: true)
            }
        }
    }
}

/// Popover editor for adding, removing, and reordering sidebar dock widgets.
struct SidebarWidgetCustomizerPopover: View {
    @ObservedObject var store: WallpaperStore

    private var tileHeight: CGFloat { store.settings.largerControls ? 32 : 28 }
    private var iconWidth: CGFloat { store.settings.largerControls ? 34 : 30 }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Sidebar Widgets")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(DWTheme.textPrimary)
                    Text("Saved automatically across updates")
                        .font(.system(size: 10))
                        .foregroundColor(DWTheme.textMuted)
                }
                Spacer()
                Button("Reset") {
                    store.resetSidebarWidgets()
                }
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundColor(DWTheme.accent)
                .buttonStyle(.plain)
            }

            Divider().background(DWTheme.border)

            SidebarWidgetEditorList(store: store)
        }
        .padding(14)
        .frame(width: 280)
        .background(DWTheme.bgPanel)
    }
}

/// Shared editor list used in both the quick dock popover and SettingsSheet.
struct SidebarWidgetEditorList: View {
    @ObservedObject var store: WallpaperStore

    private var tileHeight: CGFloat { store.settings.largerControls ? 32 : 28 }
    private var iconWidth: CGFloat { store.settings.largerControls ? 34 : 30 }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !store.settings.sidebarWidgets.isEmpty {
                Text("ACTIVE (IN ORDER)")
                    .font(.system(size: 9.5, weight: .bold))
                    .tracking(0.6)
                    .foregroundColor(DWTheme.textMuted)

                ForEach(Array(store.settings.sidebarWidgets.enumerated()), id: \.element) { idx, widget in
                    HStack(spacing: 8) {
                        Image(systemName: widget.systemImage)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(DWTheme.accent)
                            .frame(width: 16)
                        Text(widget.title)
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundColor(DWTheme.textPrimary)
                        Spacer()
                        Button {
                            store.moveSidebarWidget(widget, offset: -1)
                        } label: {
                            Image(systemName: "chevron.up")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(idx > 0 ? DWTheme.textSecondary : DWTheme.textMuted.opacity(0.35))
                                .frame(width: 24, height: 24)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(idx == 0)
                        .help("Move \(widget.title) up")
                        .accessibilityLabel("Move \(widget.title) up")

                        Button {
                            store.moveSidebarWidget(widget, offset: 1)
                        } label: {
                            Image(systemName: "chevron.down")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(idx < store.settings.sidebarWidgets.count - 1 ? DWTheme.textSecondary : DWTheme.textMuted.opacity(0.35))
                                .frame(width: 24, height: 24)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(idx == store.settings.sidebarWidgets.count - 1)
                        .help("Move \(widget.title) down")
                        .accessibilityLabel("Move \(widget.title) down")

                        Button {
                            store.toggleSidebarWidget(widget)
                        } label: {
                            Image(systemName: "minus.circle.fill")
                                .font(.system(size: 13))
                                .foregroundColor(DWTheme.danger.opacity(0.9))
                                .frame(width: 24, height: 24)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help("Remove \(widget.title) from dock")
                        .accessibilityLabel("Remove \(widget.title) from dock")
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(DWTheme.bgCard))
                    .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(DWTheme.border, lineWidth: 0.7))
                }
            } else {
                Text("No widgets active — click + below to add any (Settings stays pinned).")
                    .font(.system(size: 10.5))
                    .foregroundColor(DWTheme.textMuted)
                    .padding(.vertical, 4)
            }

            let inactive = SidebarWidgetID.allCases.filter { !store.settings.sidebarWidgets.contains($0) }
            if !inactive.isEmpty {
                Text("AVAILABLE")
                    .font(.system(size: 9.5, weight: .bold))
                    .tracking(0.6)
                    .foregroundColor(DWTheme.textMuted)
                    .padding(.top, 4)

                ForEach(inactive) { widget in
                    HStack(spacing: 8) {
                        Image(systemName: widget.systemImage)
                            .font(.system(size: 11))
                            .foregroundColor(DWTheme.textSecondary)
                            .frame(width: 16)
                        Text(widget.title)
                            .font(.system(size: 11.5))
                            .foregroundColor(DWTheme.textSecondary)
                        Spacer()
                        Button {
                            store.toggleSidebarWidget(widget)
                        } label: {
                            Image(systemName: "plus.circle.fill")
                                .font(.system(size: 13))
                                .foregroundColor(DWTheme.accent)
                                .frame(width: 24, height: 24)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help("Add \(widget.title) to dock")
                        .accessibilityLabel("Add \(widget.title) to dock")
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4.5)
                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(DWTheme.bgPanel.opacity(0.6)))
                }
            }
        }
    }
}

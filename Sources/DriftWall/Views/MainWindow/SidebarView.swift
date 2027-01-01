import SwiftUI

struct SidebarView: View {
    @ObservedObject var store: WallpaperStore
    @ObservedObject var engine: WallpaperEngine
    @ObservedObject var community: CommunityService
    @ObservedObject var updateManager: UpdateManager
    @Binding var section: AppSection
    @Binding var filter: LibraryFilter
    @Binding var selectedDisplayKey: String
    @Binding var showingSettings: Bool

    private var subtleFill: Color {
        (DWTheme.current.isLight ? Color.black : Color.white).opacity(0.06)
    }

    private func rowVerticalPad(_ base: CGFloat) -> CGFloat {
        store.settings.largerControls ? base + 3 : base
    }

    private func count(for f: LibraryFilter) -> Int {
        switch f {
        case .all: return store.items.count
        case .gifs: return store.items.filter { $0.kind == .gif }.count
        case .videos: return store.items.filter { $0.kind == .video }.count
        case .images: return store.items.filter { $0.kind == .image }.count
        case .web: return store.items.filter { $0.kind == .web }.count
        case .favorites: return store.items.filter { $0.isFavorite }.count
        case .presets: return store.items.filter { $0.isBundledPreset }.count
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // App Brand Header
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(DWTheme.accentGradient)
                        .frame(width: 34, height: 34)
                        .shadow(color: DWTheme.accent.opacity(0.32), radius: 8, y: 2)
                    Image(systemName: "waveform.path.ecg.rectangle")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(DWTheme.accentInk)
                }
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text("KinetiDesk")
                            .font(.system(size: 15.5, weight: .bold))
                            .foregroundColor(DWTheme.textPrimary)
                        Button {
                            updateManager.checkForUpdates(userInitiated: true)
                        } label: {
                            Text("v\(updateManager.currentVersion)")
                                .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                                .foregroundColor(DWTheme.accent)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(DWTheme.accent.opacity(0.14)))
                                .overlay(Capsule().stroke(DWTheme.accent.opacity(0.3), lineWidth: 0.6))
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .help("Click to check for updates")
                        .accessibilityLabel("Version \(updateManager.currentVersion). Check for updates")
                    }
                    HStack(spacing: 5) {
                        Circle()
                            .fill(engine.isEffectivelyPaused ? DWTheme.warning : DWTheme.success)
                            .frame(width: 6, height: 6)
                        Text(statusLabel)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundColor(DWTheme.textSecondary)
                            .lineLimit(1)
                    }
                }
                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.top, 16)
            .padding(.bottom, 12)

            // Update Available Pill
            if let update = updateManager.availableUpdate {
                Button {
                    updateManager.showingUpdateSheet = true
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "arrow.down.circle.fill")
                            .font(.system(size: 12))
                            .foregroundColor(DWTheme.accentInk)
                        Text("Update v\(update.version)")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(DWTheme.accentInk)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundColor(DWTheme.accentInk.opacity(0.8))
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, rowVerticalPad(7))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(DWTheme.accentGradient)
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Update available: version \(update.version)")
                .padding(.horizontal, 10)
                .padding(.bottom, 10)
            }

            Divider().background(DWTheme.border)

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // Main Workspace Navigation
                    VStack(alignment: .leading, spacing: 4) {
                        Text("WORKSPACE")
                            .font(.system(size: 10, weight: .bold))
                            .tracking(0.9)
                            .foregroundColor(DWTheme.textMuted)
                            .padding(.horizontal, 10)
                            .padding(.bottom, 2)

                        sectionRow(.library, title: "Library", icon: "square.grid.2x2.fill", badge: "\(store.items.count)")
                        sectionRow(.studio, title: "Design Studio", icon: "wand.and.rays", badge: "GIF")
                        sectionRow(.community, title: "Community", icon: "person.3.fill", badge: community.items.isEmpty ? nil : "\(community.items.count)")
                    }

                    // Library Filters (shown cleanly in sidebar)
                    if section == .library {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("FILTERS")
                                .font(.system(size: 10, weight: .bold))
                                .tracking(0.9)
                                .foregroundColor(DWTheme.textMuted)
                                .padding(.horizontal, 10)
                                .padding(.bottom, 2)

                            ForEach(LibraryFilter.allCases) { f in
                                let selected = (filter == f)
                                Button {
                                    filter = f
                                } label: {
                                    HStack(spacing: 9) {
                                        Image(systemName: f.icon)
                                            .font(.system(size: 12, weight: .medium))
                                            .foregroundColor(selected ? DWTheme.accent : DWTheme.textSecondary)
                                            .frame(width: 18)
                                        Text(f.title)
                                            .font(.system(size: 12, weight: selected ? .semibold : .medium))
                                            .foregroundColor(selected ? DWTheme.textPrimary : DWTheme.textSecondary)
                                        Spacer()
                                        Text("\(count(for: f))")
                                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                            .foregroundColor(selected ? DWTheme.accent : DWTheme.textMuted)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 1.5)
                                            .background(
                                                Capsule()
                                                    .fill(selected ? DWTheme.accent.opacity(0.16) : subtleFill)
                                            )
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, rowVerticalPad(6))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .fill(selected ? DWTheme.accent.opacity(0.12) : Color.clear)
                                    )
                                    .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("\(f.title), \(count(for: f)) wallpapers")
                                .accessibilityAddTraits(selected ? .isSelected : [])
                            }
                        }
                    }

                    // Displays Switcher
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("DISPLAYS")
                                .font(.system(size: 10, weight: .bold))
                                .tracking(0.9)
                                .foregroundColor(DWTheme.textMuted)
                            Spacer()
                            Toggle("", isOn: Binding(
                                get: { store.settings.mirrorAllDisplays },
                                set: { newVal in
                                    store.settings.mirrorAllDisplays = newVal
                                    if newVal {
                                        selectedDisplayKey = AppSettings.allDisplaysKey
                                    }
                                    store.saveSettings()
                                }
                            ))
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.mini)
                            .help("Mirror same wallpaper across all displays")
                            .accessibilityLabel("Mirror across all displays")
                        }
                        .padding(.horizontal, 10)

                        displayRow(
                            key: AppSettings.allDisplaysKey,
                            title: "All Displays",
                            subtitle: store.settings.mirrorAllDisplays ? "Mirroring active" : "Apply everywhere",
                            icon: "rectangle.3.group.fill"
                        )

                        ForEach(engine.displays) { display in
                            displayRow(
                                key: display.id,
                                title: display.name,
                                subtitle: "\(display.resolutionText)\(display.isMain ? " • Main" : "")",
                                icon: "display"
                            )
                        }
                    }

                    // Auto-Rotation Quick Card
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Label("Playlist Cycle", systemImage: "repeat")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundColor(DWTheme.textPrimary)
                            Spacer()
                            Toggle("", isOn: Binding(
                                get: { store.settings.rotationEnabled },
                                set: {
                                    store.settings.rotationEnabled = $0
                                    store.saveSettings()
                                }
                            ))
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.mini)
                        }
                        if store.settings.rotationEnabled {
                            Text("Every \(store.settings.rotationIntervalMinutes)m • \(store.settings.rotationScope.label)")
                                .font(.system(size: 10.5))
                                .foregroundColor(DWTheme.textSecondary)
                        } else {
                            Text("Auto-rotate favorites or playlists on a timer")
                                .font(.system(size: 10.5))
                                .foregroundColor(DWTheme.textMuted)
                        }
                        Button {
                            engine.rotateNext()
                        } label: {
                            Label("Next Wallpaper", systemImage: "forward.end.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(DWSecondaryButtonStyle(compact: true))
                    }
                    .padding(10)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(DWTheme.bgCard)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(DWTheme.border, lineWidth: 0.8)
                    )
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 14)
            }

            Divider().background(DWTheme.border)

            // Customizable Bottom Quick-Widget Dock (Settings stays pinned on the right)
            SidebarWidgetDock(
                store: store,
                engine: engine,
                updateManager: updateManager,
                showingSettings: $showingSettings
            )
        }
        .background(DWTheme.bgPanel)
    }

    private func sectionRow(_ target: AppSection, title: String, icon: String, badge: String?) -> some View {
        let selected = section == target
        return Button {
            section = target
        } label: {
            HStack(spacing: 9) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(selected ? DWTheme.accent : DWTheme.textSecondary)
                    .frame(width: 18)
                Text(title)
                    .font(.system(size: 12.5, weight: selected ? .bold : .medium))
                    .foregroundColor(selected ? DWTheme.textPrimary : DWTheme.textPrimary.opacity(0.86))
                Spacer()
                if let badge = badge {
                    Text(badge)
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .foregroundColor(selected ? DWTheme.accent : DWTheme.textMuted)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(selected ? DWTheme.accent.opacity(0.18) : subtleFill))
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, rowVerticalPad(7.5))
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(selected ? DWTheme.accent.opacity(0.16) : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(selected ? DWTheme.accent.opacity(store.settings.highContrast ? 0.8 : 0.38) : Color.clear, lineWidth: store.settings.highContrast ? 1.4 : 0.8)
            )
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(badge != nil ? "\(title), \(badge!)" : title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var statusLabel: String {
        if !store.settings.isWallpaperEnabled { return "Disabled" }
        if store.settings.globalPaused { return "Paused" }
        if let reason = engine.autoPausedReason { return "Paused: \(reason)" }
        return "Live on Desktop"
    }

    @ViewBuilder
    private func displayRow(key: String, title: String, subtitle: String, icon: String) -> some View {
        let isSelected = selectedDisplayKey == key
        let active = engine.activeWallpaper(for: key)
        Button {
            selectedDisplayKey = key
            store.settings.lastSelectedDisplayKey = key
            if key != AppSettings.allDisplaysKey && store.settings.mirrorAllDisplays {
                store.settings.mirrorAllDisplays = false
            }
            store.saveSettings()
        } label: {
            HStack(spacing: 9) {
                Image(systemName: icon)
                    .font(.system(size: 12.5))
                    .foregroundColor(isSelected ? DWTheme.accent : DWTheme.textSecondary)
                    .frame(width: 18)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                        .foregroundColor(isSelected ? DWTheme.textPrimary : DWTheme.textPrimary.opacity(0.85))
                        .lineLimit(1)
                    Text(active?.title ?? subtitle)
                        .font(.system(size: 10))
                        .foregroundColor(DWTheme.textMuted)
                        .lineLimit(1)
                }
                Spacer()
                if isSelected {
                    Circle()
                        .fill(DWTheme.accent)
                        .frame(width: 6, height: 6)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, rowVerticalPad(6.5))
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isSelected ? subtleFill : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(isSelected ? DWTheme.borderStrong : Color.clear, lineWidth: store.settings.highContrast ? 1.4 : 0.8)
            )
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title), \(active?.title ?? subtitle)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

import SwiftUI

struct GalleryView: View {
    @ObservedObject var store: WallpaperStore
    @ObservedObject var engine: WallpaperEngine
    let items: [WallpaperItem]
    let selectedDisplayKey: String
    @Binding var selectedID: UUID?
    @Binding var searchText: String
    @Binding var sortOrder: SortOrder
    @Binding var showingInspector: Bool

    let onImportGIF: () -> Void
    let onImportHTML: () -> Void
    let onAddWebsite: () -> Void
    let onAddGIFURL: () -> Void

    private let columns = [
        GridItem(.adaptive(minimum: 220, maximum: 320), spacing: 14)
    ]

    var body: some View {
        VStack(spacing: 0) {
            // Top Studio Toolbar
            HStack(spacing: 10) {
                HStack(spacing: 7) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 12))
                        .foregroundColor(DWTheme.textMuted)
                    TextField("Search wallpapers, domains, tags…", text: $searchText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12.5))
                        .foregroundColor(DWTheme.textPrimary)
                    if !searchText.isEmpty {
                        Button {
                            searchText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 11.5))
                                .foregroundColor(DWTheme.textMuted)
                                .frame(width: 22, height: 22)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help("Clear search")
                        .accessibilityLabel("Clear search")
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6.5)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(DWTheme.bgCard)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(DWTheme.border, lineWidth: 0.8)
                )
                .frame(maxWidth: 320)

                Picker("", selection: $sortOrder) {
                    ForEach(SortOrder.allCases) { order in
                        Text(order.label).tag(order)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(width: 145)

                Spacer()

                Menu {
                    Button {
                        onImportGIF()
                    } label: {
                        Label("Import Media (GIF, MP4, PNG, JPG, WebP)…", systemImage: "photo.on.rectangle")
                    }
                    Button {
                        onAddGIFURL()
                    } label: {
                        Label("Import GIF from URL…", systemImage: "link.badge.plus")
                    }
                    Divider()
                    Button {
                        onAddWebsite()
                    } label: {
                        Label("Add Website Wallpaper…", systemImage: "globe.badge.chevron.backward")
                    }
                    Button {
                        onImportHTML()
                    } label: {
                        Label("Import Local HTML Page…", systemImage: "doc.text.image")
                    }
                } label: {
                    Label("Add Wallpaper", systemImage: "plus")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .foregroundColor(Color(hex: "#041019"))
                .font(.system(size: 12, weight: .semibold))
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(DWTheme.accentGradient)
                )

                Button {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        showingInspector.toggle()
                    }
                } label: {
                    Image(systemName: "sidebar.right")
                        .font(.system(size: 13))
                        .foregroundColor(showingInspector ? DWTheme.accent : DWTheme.textSecondary)
                }
                .buttonStyle(DWSecondaryButtonStyle(compact: true))
                .help("Toggle Properties Inspector")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(DWTheme.bgPanel.opacity(0.65))

            Divider().background(DWTheme.border)

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    // Active Desktop Hero Banner
                    if let active = engine.activeWallpaper(for: selectedDisplayKey) {
                        activeHeroStrip(item: active)
                    }

                    // Quick Action Cards Row (when search is empty)
                    if searchText.isEmpty {
                        quickAddStrip
                    }

                    // Gallery Grid
                    if items.isEmpty {
                        emptyStateView
                    } else {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 8) {
                                Text("\(items.count) Wallpaper\(items.count == 1 ? "" : "s")")
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundColor(DWTheme.textPrimary.opacity(0.88))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Capsule().fill(Color.white.opacity(0.06)))
                                Spacer()
                                Text("Click to adjust  •  Double-click to apply")
                                    .font(.system(size: 11))
                                    .foregroundColor(DWTheme.textMuted)
                            }

                            LazyVGrid(columns: columns, spacing: 14) {
                                ForEach(items) { item in
                                    let activeForDisplay = engine.activeWallpaper(for: selectedDisplayKey)?.id == item.id
                                    let appliedPalette: AppThemePalette? = store.settings.syncPresetsToTheme ? store.settings.activePalette : nil
                                    WallpaperCardView(
                                        item: item,
                                        sourceURL: store.resolveURL(for: item),
                                        themePalette: appliedPalette,
                                        isSelected: selectedID == item.id,
                                        isActive: activeForDisplay,
                                        reduceMotion: store.settings.reduceMotion,
                                        onSelect: {
                                            selectedID = item.id
                                            if !showingInspector {
                                                withAnimation(.easeInOut(duration: 0.18)) {
                                                    showingInspector = true
                                                }
                                            }
                                        },
                                        onApply: {
                                            engine.apply(item, to: selectedDisplayKey)
                                        },
                                        onApplyAll: {
                                            engine.applyToAllDisplays(item)
                                        },
                                        onToggleFavorite: {
                                            store.toggleFavorite(item.id)
                                        },
                                        onDuplicate: {
                                            if let copy = store.duplicate(item.id) {
                                                selectedID = copy.id
                                            }
                                        },
                                        onRevealInFinder: {
                                            if let url = store.resolveURL(for: item) {
                                                NSWorkspace.shared.activateFileViewerSelecting([url])
                                            }
                                        },
                                        onDelete: {
                                            if selectedID == item.id {
                                                selectedID = store.items.first(where: { $0.id != item.id })?.id
                                            }
                                            store.delete(item.id)
                                        }
                                    )
                                }
                            }
                        }
                    }
                }
                .padding(16)
            }
        }
        .background(DWTheme.bgCanvas)
    }

    @ViewBuilder
    private func activeHeroStrip(item: WallpaperItem) -> some View {
        let appliedPalette: AppThemePalette? = store.settings.syncPresetsToTheme ? store.settings.activePalette : nil
        HStack(spacing: 14) {
            CachedThumbnailView(item: item, sourceURL: store.resolveURL(for: item), themePalette: appliedPalette)
                .frame(width: 126, height: 74)
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .stroke(DWTheme.accent.opacity(0.45), lineWidth: 1)
                )

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(engine.isEffectivelyPaused ? DWTheme.warning : DWTheme.success)
                        .frame(width: 7, height: 7)
                    Text(engine.isEffectivelyPaused ? "PAUSED" : "CURRENTLY RUNNING")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(0.8)
                        .foregroundColor(engine.isEffectivelyPaused ? DWTheme.warning : DWTheme.success)
                    DWBadge(
                        text: item.kind.label,
                        color: item.kind == .gif ? DWTheme.accent : DWTheme.accentSecondary
                    )
                    if item.kind == .web && item.adjustments.interactiveMode {
                        DWBadge(text: "INTERACTIVE", color: DWTheme.warning)
                    }
                }
                Text(item.title)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(DWTheme.textPrimary)
                    .lineLimit(1)
                Text(item.subtitleText)
                    .font(.system(size: 11.5))
                    .foregroundColor(DWTheme.textSecondary)
                    .lineLimit(1)
            }

            Spacer()

            HStack(spacing: 8) {
                Button {
                    selectedID = item.id
                    showingInspector = true
                } label: {
                    Label("Adjust", systemImage: "slider.horizontal.3")
                }
                .buttonStyle(DWSecondaryButtonStyle(compact: true))

                Button {
                    engine.toggleGlobalPause()
                } label: {
                    Label(
                        store.settings.globalPaused ? "Resume" : "Pause",
                        systemImage: store.settings.globalPaused ? "play.fill" : "pause.fill"
                    )
                }
                .buttonStyle(DWSecondaryButtonStyle(compact: true))

                Button {
                    engine.rotateNext()
                } label: {
                    Image(systemName: "forward.end.fill")
                }
                .buttonStyle(DWSecondaryButtonStyle(compact: true))
                .help("Rotate to Next Wallpaper")
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(DWTheme.bgCard)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(
                    LinearGradient(
                        colors: [DWTheme.accent.opacity(0.32), DWTheme.borderStrong, DWTheme.accentSecondary.opacity(0.24)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        )
    }

    private var quickAddStrip: some View {
        HStack(spacing: 10) {
            quickActionChip(
                icon: "photo.stack.fill",
                title: "Import GIF",
                subtitle: "From your Mac or drag & drop",
                color: DWTheme.accent,
                action: onImportGIF
            )
            quickActionChip(
                icon: "globe",
                title: "Add Website",
                subtitle: "Live URL, clock, shader or app",
                color: DWTheme.accentSecondary,
                action: onAddWebsite
            )
            quickActionChip(
                icon: "arrow.down.circle.fill",
                title: "GIF from URL",
                subtitle: "Download & loop any direct link",
                color: DWTheme.success,
                action: onAddGIFURL
            )
        }
    }

    private func quickActionChip(icon: String, title: String, subtitle: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(color.opacity(0.16))
                        .frame(width: 34, height: 34)
                    Image(systemName: icon)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(color)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(DWTheme.textPrimary)
                    Text(subtitle)
                        .font(.system(size: 10.5))
                        .foregroundColor(DWTheme.textSecondary)
                        .lineLimit(1)
                }
                Spacer()
            }
            .padding(10)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(DWTheme.bgCard)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .stroke(DWTheme.border, lineWidth: store.settings.highContrast ? 1.2 : 0.8)
            )
            .contentShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title): \(subtitle)")
    }

    private var emptyStateView: some View {
        VStack(spacing: 12) {
            Image(systemName: "sparkles.rectangle.stack")
                .font(.system(size: 36))
                .foregroundColor(DWTheme.textMuted)
            Text("No wallpapers match your filter")
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(DWTheme.textPrimary)
            Text("Import a local GIF, drop an HTML file, or add a live website URL to get started.")
                .font(.system(size: 12))
                .foregroundColor(DWTheme.textSecondary)
                .multilineTextAlignment(.center)
            HStack(spacing: 10) {
                Button("Import GIF…", action: onImportGIF)
                    .buttonStyle(DWPrimaryButtonStyle(compact: true))
                Button("Add Website…", action: onAddWebsite)
                    .buttonStyle(DWSecondaryButtonStyle(compact: true))
            }
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 54)
    }
}

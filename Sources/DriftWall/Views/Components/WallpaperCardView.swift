import SwiftUI

struct CachedThumbnailView: View {
    let item: WallpaperItem
    let sourceURL: URL?
    var themePalette: AppThemePalette? = nil
    @ObservedObject private var snapshotCache = WebSnapshotCache.shared

    var body: some View {
        ZStack {
            Color(hex: (themePalette != nil && themePalette?.id != .obsidian && item.isBundledPreset)
                  ? themePalette!.bgCanvasHex
                  : item.adjustments.backdropHex)

            if let url = sourceURL {
                switch item.kind {
                case .gif:
                    if item.isBundledPreset,
                       let pal = themePalette,
                       pal.id != .obsidian,
                       let cg = GIFDecoder.shared.firstFrame(for: url) {
                        let base = NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
                        let themed = ThemeRecolorCache.shared.recoloredThumbnail(base: base, key: "gif:\(item.source)", palette: pal)
                        Image(nsImage: themed)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .clipped()
                    } else {
                        GIFNSView(
                            url: url,
                            adjustments: item.adjustments,
                            isPaused: true,
                            isThumbnail: true,
                            maxFPS: 15
                        )
                    }
                case .video, .image:
                    StillImageNSViewRepresentable(
                        url: url,
                        adjustments: item.adjustments,
                        isThumbnail: true
                    )
                case .web:
                    let _ = snapshotCache.version
                    if let raw = snapshotCache.bundledThumbnail(for: item, sourceURL: url)
                        ?? snapshotCache.cachedThumbnail(for: url) {
                        let displayed: NSImage = (item.isBundledPreset && themePalette != nil)
                            ? ThemeRecolorCache.shared.recoloredThumbnail(base: raw, key: "web:\(item.source)", palette: themePalette!)
                            : raw
                        Image(nsImage: displayed)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .clipped()
                    } else {
                        webPlaceholder
                            .task(id: url) {
                                snapshotCache.requestIfNeeded(for: url)
                            }
                    }
                }
            } else {
                VStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle")
                        .foregroundColor(DWTheme.warning)
                    Text("Source missing")
                        .font(.system(size: 10.5))
                        .foregroundColor(DWTheme.textSecondary)
                }
            }
        }
        .clipped()
    }

    private var webPlaceholder: some View {
        ZStack {
            LinearGradient(
                colors: placeholderGradientColors,
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            VStack(spacing: 6) {
                Image(systemName: item.isBundledPreset ? "sparkles" : "globe")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundColor(.white.opacity(0.72))
                Text(item.subtitleText)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(.white.opacity(0.55))
                    .lineLimit(1)
                    .padding(.horizontal, 10)
            }
        }
    }

    private var placeholderGradientColors: [Color] {
        switch item.source {
        case "aurora_drift.html":
            return [Color(hex: "#071429"), Color(hex: "#0C4E52")]
        case "neon_synth_grid.html":
            return [Color(hex: "#19083A"), Color(hex: "#9E1F63")]
        case "minimal_glass_clock.html":
            return [Color(hex: "#121C3A"), Color(hex: "#0D3B4C")]
        case "rainy_lofi_window.html":
            return [Color(hex: "#0E162B"), Color(hex: "#33223A")]
        default:
            return [Color(hex: "#12192A"), Color(hex: "#1E2642")]
        }
    }
}

struct WallpaperCardView: View {
    let item: WallpaperItem
    let sourceURL: URL?
    var themePalette: AppThemePalette? = nil
    let isSelected: Bool
    let isActive: Bool
    var reduceMotion: Bool = false
    let onSelect: () -> Void
    let onApply: () -> Void
    let onApplyAll: () -> Void
    let onToggleFavorite: () -> Void
    let onDuplicate: () -> Void
    let onRevealInFinder: () -> Void
    let onDelete: () -> Void

    @Environment(\.accessibilityReduceMotion) private var osReduceMotion
    @State private var isHovered = false
    private var shouldReduceMotion: Bool { reduceMotion || osReduceMotion }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.clear
                .aspectRatio(16.0 / 10.0, contentMode: .fit)
                .overlay(
                    ZStack(alignment: .topLeading) {
                        // Zero persistent WKWebViews in the gallery grid!
                        // Web cards show cached static PNG snapshots; GIF cards animate only on hover at 15 FPS.
                        if (item.kind == .gif || item.kind == .video), isHovered, let url = sourceURL {
                            WallpaperSurfaceView(
                                itemID: item.id,
                                kind: item.kind,
                                sourceURL: url,
                                adjustments: item.adjustments,
                                isPaused: false,
                                isMuted: true,
                                isThumbnail: false,
                                maxFPS: 15,
                                themePalette: item.isBundledPreset ? themePalette : nil,
                                reloadToken: 0
                            )
                        } else {
                            CachedThumbnailView(item: item, sourceURL: sourceURL, themePalette: themePalette)
                        }

                        // Subtle bottom readability gradient
                        LinearGradient(
                            colors: [Color.clear, Color.black.opacity(0.62)],
                            startPoint: .center,
                            endPoint: .bottom
                        )
                        .allowsHitTesting(false)

                        // Top badges
                        HStack(spacing: 6) {
                            DWBadge(
                                text: item.kind.label,
                                color: item.kind == .gif ? Color(hex: "#00D4FF") : (item.kind == .video ? Color(hex: "#FF9F38") : (item.kind == .image ? Color(hex: "#28E09B") : Color(hex: "#9B7CFF")))
                            )
                            if item.isBundledPreset {
                                DWBadge(text: "PRESET", color: DWTheme.success)
                            }
                            Spacer()
                            if isActive {
                                HStack(spacing: 4) {
                                    Circle()
                                        .fill(DWTheme.success)
                                        .frame(width: 6, height: 6)
                                    Text("ACTIVE")
                                        .font(.system(size: 9, weight: .bold))
                                        .tracking(0.4)
                                }
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .foregroundColor(.white)
                                .background(Capsule().fill(Color.black.opacity(0.62)))
                                .overlay(Capsule().stroke(DWTheme.success.opacity(0.55), lineWidth: 0.8))
                            }
                        }
                        .padding(8)

                        // Hover quick-apply overlay
                        if isHovered && !isActive {
                            VStack {
                                Spacer()
                                HStack {
                                    Spacer()
                                    Button {
                                        onApply()
                                    } label: {
                                        Label("Apply", systemImage: "play.fill")
                                    }
                                    .buttonStyle(DWPrimaryButtonStyle(compact: true))
                                }
                                .padding(8)
                            }
                            .transition(.opacity.combined(with: .move(edge: .bottom)))
                        }
                    }
                )
                .clipped()

            // Footer metadata
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundColor(DWTheme.textPrimary)
                        .lineLimit(1)
                    Text(item.subtitleText)
                        .font(.system(size: 10.5))
                        .foregroundColor(DWTheme.textSecondary)
                        .lineLimit(1)
                }
                Spacer()
                Button {
                    onToggleFavorite()
                } label: {
                    Image(systemName: item.isFavorite ? "heart.fill" : "heart")
                        .font(.system(size: 13))
                        .foregroundColor(item.isFavorite ? Color(hex: "#FF5E99") : DWTheme.textMuted)
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(item.isFavorite ? "Remove from Favorites" : "Add to Favorites")
                .accessibilityLabel(item.isFavorite ? "Unfavorite \(item.title)" : "Favorite \(item.title)")
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .background(DWTheme.bgCard)
        }
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(
                    isSelected ? DWTheme.accent : (isActive ? DWTheme.success.opacity(0.72) : (isHovered ? DWTheme.borderStrong : DWTheme.border)),
                    lineWidth: isSelected ? 1.8 : (isActive ? 1.3 : 1.0)
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.white.opacity(isHovered ? 0.08 : 0.0), lineWidth: 0.6)
                .allowsHitTesting(false)
        )
        .scaleEffect(!shouldReduceMotion && isHovered ? 1.012 : 1.0)
        .animation(shouldReduceMotion ? nil : .easeOut(duration: 0.14), value: isHovered)
        .animation(shouldReduceMotion ? nil : .easeOut(duration: 0.14), value: isSelected)
        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(item.title), \(item.kind.label)\(isActive ? ", active wallpaper" : "")")
        .accessibilityHint("Click to inspect, double-click to apply as wallpaper")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .onHover { hovering in
            isHovered = hovering
        }
        .onTapGesture(count: 2) {
            onSelect()
            onApply()
        }
        .onTapGesture {
            onSelect()
        }
        .contextMenu {
            Button {
                onApply()
            } label: {
                Label("Set as Wallpaper", systemImage: "display")
            }
            Button {
                onApplyAll()
            } label: {
                Label("Apply to All Displays", systemImage: "rectangle.3.group")
            }
            Divider()
            Button {
                onToggleFavorite()
            } label: {
                Label(item.isFavorite ? "Unfavorite" : "Favorite", systemImage: item.isFavorite ? "heart.slash" : "heart")
            }
            Button {
                onDuplicate()
            } label: {
                Label("Duplicate", systemImage: "plus.square.on.square")
            }
            if item.isLocalFile {
                Button {
                    onRevealInFinder()
                } label: {
                    Label("Reveal in Finder", systemImage: "folder")
                }
            }
            Divider()
            Button(role: .destructive) {
                onDelete()
            } label: {
                Label("Remove Wallpaper", systemImage: "trash")
            }
        }
    }
}

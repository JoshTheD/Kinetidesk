import SwiftUI

struct WallpaperCardView: View {
    let item: WallpaperItem
    let sourceURL: URL?
    let isSelected: Bool
    let isActive: Bool
    let onSelect: () -> Void
    let onApply: () -> Void
    let onApplyAll: () -> Void
    let onToggleFavorite: () -> Void
    let onDuplicate: () -> Void
    let onRevealInFinder: () -> Void
    let onDelete: () -> Void

    @State private var isHovered = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topLeading) {
                if let url = sourceURL {
                    WallpaperSurfaceView(
                        itemID: item.id,
                        kind: item.kind,
                        sourceURL: url,
                        adjustments: item.adjustments,
                        isPaused: !isHovered,
                        isMuted: true,
                        isThumbnail: item.kind == .gif ? !isHovered : true,
                        reloadToken: 0
                    )
                } else {
                    ZStack {
                        DWTheme.bgElevated
                        VStack(spacing: 6) {
                            Image(systemName: "exclamationmark.triangle")
                                .foregroundColor(DWTheme.warning)
                            Text("Source missing")
                                .font(.system(size: 10.5))
                                .foregroundColor(DWTheme.textSecondary)
                        }
                    }
                }

                // Subtle bottom readability gradient
                LinearGradient(
                    colors: [Color.clear, Color.black.opacity(0.65)],
                    startPoint: .center,
                    endPoint: .bottom
                )
                .allowsHitTesting(false)

                // Top badges
                HStack(spacing: 6) {
                    DWBadge(
                        text: item.kind.label,
                        color: item.kind == .gif ? Color(hex: "#00D4FF") : Color(hex: "#9B7CFF")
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
            .aspectRatio(16.0 / 10.0, contentMode: .fill)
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
                        .font(.system(size: 12.5))
                        .foregroundColor(item.isFavorite ? Color(hex: "#FF5E99") : DWTheme.textMuted)
                }
                .buttonStyle(.plain)
                .help(item.isFavorite ? "Remove from Favorites" : "Add to Favorites")
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .background(DWTheme.bgCard)
        }
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(
                    isSelected ? DWTheme.accent : (isActive ? DWTheme.success.opacity(0.6) : (isHovered ? DWTheme.borderStrong : DWTheme.border)),
                    lineWidth: isSelected ? 1.8 : 1.0
                )
        )
        .shadow(
            color: isSelected ? DWTheme.accent.opacity(0.22) : Color.black.opacity(isHovered ? 0.35 : 0.18),
            radius: isSelected ? 12 : (isHovered ? 10 : 5),
            y: 3
        )
        .scaleEffect(isHovered ? 1.015 : 1.0)
        .animation(.spring(response: 0.22, dampingFraction: 0.8), value: isHovered)
        .animation(.easeOut(duration: 0.15), value: isSelected)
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

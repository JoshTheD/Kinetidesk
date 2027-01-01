import SwiftUI

struct WallpaperSurfaceView: View {
    let itemID: UUID
    let kind: WallpaperKind
    let sourceURL: URL
    let adjustments: WallpaperAdjustments
    let isPaused: Bool
    let isMuted: Bool
    let isThumbnail: Bool
    var maxFPS: Int = 30
    var themePalette: AppThemePalette? = nil
    let reloadToken: Int

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color(hex: effectiveBackdropHex)

                gradedContent(size: geo.size)

                // Harmonize bundled GIF presets into the active app theme palette when enabled
                if kind == .gif, let palette = themePalette, palette.id != .obsidian {
                    LinearGradient(
                        colors: [palette.accent, palette.accentSecondary],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    .opacity(palette.isLight ? 0.42 : 0.52)
                    .blendMode(.color)
                    .allowsHitTesting(false)

                    if palette.isLight {
                        palette.bgCanvas
                            .opacity(0.45)
                            .blendMode(.screen)
                            .allowsHitTesting(false)
                    } else {
                        palette.bgCanvas
                            .opacity(0.24)
                            .blendMode(.multiply)
                            .allowsHitTesting(false)
                    }
                }

                if adjustments.tintStrength > 0.005 {
                    Color(hex: adjustments.tintHex)
                        .opacity(adjustments.tintStrength)
                        .blendMode(.color)
                        .allowsHitTesting(false)
                }

                if adjustments.vignette > 0.005 {
                    RadialGradient(
                        colors: [
                            Color.clear,
                            Color.black.opacity(adjustments.vignette * 0.85)
                        ],
                        center: .center,
                        startRadius: min(geo.size.width, geo.size.height) * 0.25,
                        endRadius: max(geo.size.width, geo.size.height) * 0.72
                    )
                    .allowsHitTesting(false)
                }
            }
            .clipped()
        }
    }

    private var effectiveBackdropHex: String {
        if let palette = themePalette, palette.id != .obsidian, adjustments.backdropHex == "#090B11" {
            return palette.bgCanvasHex
        }
        return adjustments.backdropHex
    }

    /// Only attach GPU color/blur passes when values actually differ from neutral defaults.
    /// Unadjusted wallpapers skip offscreen CoreAnimation flattening completely.
    @ViewBuilder
    private func gradedContent(size: CGSize) -> some View {
        let base = contentLayer(size: size)
        let b1 = abs(adjustments.brightness) > 0.002 ? AnyView(base.brightness(adjustments.brightness)) : AnyView(base)
        let b2 = abs(adjustments.contrast - 1.0) > 0.005 ? AnyView(b1.contrast(adjustments.contrast)) : b1
        let b3 = abs(adjustments.saturation - 1.0) > 0.005 ? AnyView(b2.saturation(adjustments.saturation)) : b2
        let b4 = abs(adjustments.hueRotation) > 0.5 ? AnyView(b3.hueRotation(.degrees(adjustments.hueRotation))) : b3
        let blurAmt = isThumbnail ? min(adjustments.blurRadius * 0.4, 8) : adjustments.blurRadius
        let b5 = blurAmt > 0.05 ? AnyView(b4.blur(radius: blurAmt)) : b4
        if abs(adjustments.opacity - 1.0) > 0.005 {
            b5.opacity(adjustments.opacity)
        } else {
            b5
        }
    }

    @ViewBuilder
    private func contentLayer(size: CGSize) -> some View {
        switch kind {
        case .gif:
            GIFNSView(
                url: sourceURL,
                adjustments: adjustments,
                isPaused: isPaused,
                isThumbnail: isThumbnail,
                maxFPS: maxFPS
            )
            .id(itemID)
        case .video:
            if isThumbnail {
                StillImageNSViewRepresentable(
                    url: sourceURL,
                    adjustments: adjustments,
                    isThumbnail: true
                )
                .id(itemID)
            } else {
                VideoNSView(
                    url: sourceURL,
                    adjustments: adjustments,
                    isPaused: isPaused,
                    isMuted: isMuted
                )
                .id(itemID)
            }
        case .image:
            StillImageNSViewRepresentable(
                url: sourceURL,
                adjustments: adjustments,
                isThumbnail: isThumbnail
            )
            .id(itemID)
        case .web:
            let needsTransform = adjustments.flipHorizontal || adjustments.flipVertical
            let needsOffset = abs(adjustments.offsetX) > 0.002 || abs(adjustments.offsetY) > 0.002
            let web = WebNSView(
                url: sourceURL,
                adjustments: adjustments,
                isPaused: isPaused,
                isMuted: isMuted,
                isThumbnail: isThumbnail,
                maxFPS: maxFPS,
                themePalette: themePalette,
                reloadToken: reloadToken
            )
            .id(itemID)
            if needsTransform || needsOffset {
                web
                    .scaleEffect(
                        x: adjustments.flipHorizontal ? -1 : 1,
                        y: adjustments.flipVertical ? -1 : 1
                    )
                    .offset(
                        x: adjustments.offsetX * size.width * 0.35,
                        y: adjustments.offsetY * size.height * 0.35
                    )
                    .allowsHitTesting(!isThumbnail && adjustments.interactiveMode)
            } else {
                web
                    .allowsHitTesting(!isThumbnail && adjustments.interactiveMode)
            }
        }
    }
}

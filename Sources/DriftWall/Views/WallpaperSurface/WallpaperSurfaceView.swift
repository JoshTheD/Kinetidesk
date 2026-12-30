import SwiftUI

struct WallpaperSurfaceView: View {
    let itemID: UUID
    let kind: WallpaperKind
    let sourceURL: URL
    let adjustments: WallpaperAdjustments
    let isPaused: Bool
    let isMuted: Bool
    let isThumbnail: Bool
    let reloadToken: Int

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color(hex: adjustments.backdropHex)

                contentLayer(size: geo.size)
                    .brightness(adjustments.brightness)
                    .contrast(adjustments.contrast)
                    .saturation(adjustments.saturation)
                    .hueRotation(.degrees(adjustments.hueRotation))
                    .blur(radius: isThumbnail ? min(adjustments.blurRadius * 0.4, 8) : adjustments.blurRadius)
                    .opacity(adjustments.opacity)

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

    @ViewBuilder
    private func contentLayer(size: CGSize) -> some View {
        switch kind {
        case .gif:
            GIFNSView(
                url: sourceURL,
                adjustments: adjustments,
                isPaused: isPaused,
                isThumbnail: isThumbnail
            )
            .id(itemID)
        case .web:
            WebNSView(
                url: sourceURL,
                adjustments: adjustments,
                isPaused: isPaused,
                isMuted: isMuted,
                isThumbnail: isThumbnail,
                reloadToken: reloadToken
            )
            .id(itemID)
            .scaleEffect(
                x: adjustments.flipHorizontal ? -1 : 1,
                y: adjustments.flipVertical ? -1 : 1
            )
            .offset(
                x: adjustments.offsetX * size.width * 0.35,
                y: adjustments.offsetY * size.height * 0.35
            )
            .allowsHitTesting(!isThumbnail && adjustments.interactiveMode)
        }
    }
}

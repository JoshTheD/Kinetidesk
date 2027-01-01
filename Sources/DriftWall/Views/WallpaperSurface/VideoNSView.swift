import SwiftUI
import AppKit
import AVFoundation
import QuartzCore

/// Hardware-decoded looping MP4 / MOV / M4V wallpaper view using AVPlayerLayer.
final class VideoPlayerNSView: NSView {
    private let playerLayer = AVPlayerLayer()
    private var player: AVPlayer?
    private var looper: Any?
    private var loadedURL: URL?
    private var endObserver: NSObjectProtocol?

    private var fitMode: FitMode = .fill
    private var zoom: Double = 1.0
    private var offsetX: Double = 0.0
    private var offsetY: Double = 0.0
    private var flipH: Bool = false
    private var flipV: Bool = false
    private var isPaused: Bool = false
    private var isMuted: Bool = true
    private var playbackSpeed: Double = 1.0
    private var lastBoundsSize: CGSize = .zero

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.masksToBounds = true
        layer?.backgroundColor = NSColor.clear.cgColor

        playerLayer.videoGravity = .resizeAspectFill
        playerLayer.masksToBounds = true
        playerLayer.actions = [
            "transform": NSNull(),
            "bounds": NSNull(),
            "position": NSNull()
        ]
        layer?.addSublayer(playerLayer)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        teardownPlayer()
    }

    override func layout() {
        super.layout()
        if bounds.size != lastBoundsSize {
            applyGeometry()
        }
    }

    func configure(
        url: URL,
        fitMode: FitMode,
        zoom: Double,
        offsetX: Double,
        offsetY: Double,
        flipH: Bool,
        flipV: Bool,
        playbackSpeed: Double,
        isPaused: Bool,
        isMuted: Bool
    ) {
        let needsReload = (loadedURL != url)
        let geometryChanged = (
            self.fitMode != fitMode ||
            abs(self.zoom - zoom) > 0.001 ||
            abs(self.offsetX - offsetX) > 0.001 ||
            abs(self.offsetY - offsetY) > 0.001 ||
            self.flipH != flipH ||
            self.flipV != flipV
        )

        self.fitMode = fitMode
        self.zoom = zoom
        self.offsetX = offsetX
        self.offsetY = offsetY
        self.flipH = flipH
        self.flipV = flipV
        self.playbackSpeed = max(0.1, min(4.0, playbackSpeed))
        self.isPaused = isPaused
        self.isMuted = isMuted

        if needsReload {
            loadedURL = url
            teardownPlayer()
            let asset = AVURLAsset(url: url)
            let item = AVPlayerItem(asset: asset)
            let p = AVPlayer(playerItem: item)
            p.actionAtItemEnd = .none
            p.isMuted = isMuted
            playerLayer.player = p
            player = p
            endObserver = NotificationCenter.default.addObserver(
                forName: .AVPlayerItemDidPlayToEndTime,
                object: item,
                queue: .main
            ) { [weak p] _ in
                p?.seek(to: .zero)
                p?.play()
            }
            applyGeometry()
            updatePlayback()
        } else {
            if geometryChanged { applyGeometry() }
            player?.isMuted = isMuted
            updatePlayback()
        }
    }

    private func applyGeometry() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let b = bounds
        lastBoundsSize = b.size
        playerLayer.position = CGPoint(
            x: b.midX + CGFloat(offsetX) * b.width * 0.45,
            y: b.midY - CGFloat(offsetY) * b.height * 0.45
        )
        playerLayer.bounds = CGRect(origin: .zero, size: b.size)
        switch fitMode {
        case .fill: playerLayer.videoGravity = .resizeAspectFill
        case .fit: playerLayer.videoGravity = .resizeAspect
        case .stretch: playerLayer.videoGravity = .resize
        case .center: playerLayer.videoGravity = .resizeAspect
        }
        let sx = CGFloat(zoom) * (flipH ? -1.0 : 1.0)
        let sy = CGFloat(zoom) * (flipV ? -1.0 : 1.0)
        playerLayer.setAffineTransform(CGAffineTransform(scaleX: sx, y: sy))
        CATransaction.commit()
    }

    private func updatePlayback() {
        guard let p = player else { return }
        if isPaused {
            p.pause()
        } else {
            p.playImmediately(atRate: Float(playbackSpeed))
        }
    }

    private func teardownPlayer() {
        if let obs = endObserver {
            NotificationCenter.default.removeObserver(obs)
            endObserver = nil
        }
        player?.pause()
        playerLayer.player = nil
        player = nil
        looper = nil
    }
}

struct VideoNSView: NSViewRepresentable {
    let url: URL
    let adjustments: WallpaperAdjustments
    let isPaused: Bool
    let isMuted: Bool

    func makeNSView(context: Context) -> VideoPlayerNSView {
        VideoPlayerNSView()
    }

    func updateNSView(_ nsView: VideoPlayerNSView, context: Context) {
        nsView.configure(
            url: url,
            fitMode: adjustments.fitMode,
            zoom: adjustments.zoom,
            offsetX: adjustments.offsetX,
            offsetY: adjustments.offsetY,
            flipH: adjustments.flipHorizontal,
            flipV: adjustments.flipVertical,
            playbackSpeed: adjustments.playbackSpeed,
            isPaused: isPaused,
            isMuted: isMuted
        )
    }
}

/// Crisp cached still image wallpaper view supporting PNG, JPG/JPEG, WebP, HEIC, BMP, TIFF.
final class StillImageNSView: NSView {
    private let imageLayer = CALayer()
    private var loadedURL: URL?
    private var lastBoundsSize: CGSize = .zero
    private var fitMode: FitMode = .fill
    private var zoom: Double = 1.0
    private var offsetX: Double = 0.0
    private var offsetY: Double = 0.0
    private var flipH: Bool = false
    private var flipV: Bool = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.masksToBounds = true
        imageLayer.contentsGravity = .resizeAspectFill
        imageLayer.masksToBounds = true
        imageLayer.actions = ["contents": NSNull(), "transform": NSNull(), "bounds": NSNull(), "position": NSNull()]
        layer?.addSublayer(imageLayer)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        if bounds.size != lastBoundsSize { applyGeometry() }
    }

    func configure(url: URL, fitMode: FitMode, zoom: Double, offsetX: Double, offsetY: Double, flipH: Bool, flipV: Bool, isThumbnail: Bool) {
        let needsReload = (loadedURL != url)
        self.fitMode = fitMode
        self.zoom = zoom
        self.offsetX = offsetX
        self.offsetY = offsetY
        self.flipH = flipH
        self.flipV = flipV
        applyGeometry()
        if needsReload {
            loadedURL = url
            let maxPx = isThumbnail ? 480 : 3840
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                let ext = url.pathExtension.lowercased()
                let cg: CGImage?
                if ["mp4", "mov", "m4v", "webm"].contains(ext) {
                    cg = ColorPaletteExtractor.firstVideoFrame(from: url)
                } else if let src = CGImageSourceCreateWithURL(url as CFURL, nil) {
                    let opts: [CFString: Any] = [
                        kCGImageSourceCreateThumbnailFromImageAlways: true,
                        kCGImageSourceCreateThumbnailWithTransform: true,
                        kCGImageSourceThumbnailMaxPixelSize: maxPx
                    ]
                    cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary)
                        ?? CGImageSourceCreateImageAtIndex(src, 0, nil)
                } else {
                    cg = nil
                }
                DispatchQueue.main.async {
                    guard let self = self, self.loadedURL == url else { return }
                    self.imageLayer.contents = cg
                }
            }
        }
    }

    private func applyGeometry() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let b = bounds
        lastBoundsSize = b.size
        imageLayer.position = CGPoint(
            x: b.midX + CGFloat(offsetX) * b.width * 0.45,
            y: b.midY - CGFloat(offsetY) * b.height * 0.45
        )
        imageLayer.bounds = CGRect(origin: .zero, size: b.size)
        switch fitMode {
        case .fill: imageLayer.contentsGravity = .resizeAspectFill
        case .fit: imageLayer.contentsGravity = .resizeAspect
        case .stretch: imageLayer.contentsGravity = .resize
        case .center: imageLayer.contentsGravity = .center
        }
        let sx = CGFloat(zoom) * (flipH ? -1.0 : 1.0)
        let sy = CGFloat(zoom) * (flipV ? -1.0 : 1.0)
        imageLayer.setAffineTransform(CGAffineTransform(scaleX: sx, y: sy))
        CATransaction.commit()
    }
}

struct StillImageNSViewRepresentable: NSViewRepresentable {
    let url: URL
    let adjustments: WallpaperAdjustments
    let isThumbnail: Bool

    func makeNSView(context: Context) -> StillImageNSView { StillImageNSView() }

    func updateNSView(_ nsView: StillImageNSView, context: Context) {
        nsView.configure(
            url: url,
            fitMode: adjustments.fitMode,
            zoom: adjustments.zoom,
            offsetX: adjustments.offsetX,
            offsetY: adjustments.offsetY,
            flipH: adjustments.flipHorizontal,
            flipV: adjustments.flipVertical,
            isThumbnail: isThumbnail
        )
    }
}

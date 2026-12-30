import SwiftUI
import AppKit
import QuartzCore

final class GIFCanvasNSView: NSView {
    private let imageLayer = CALayer()
    private var loadedURL: URL?
    private var decoded: DecodedGIF?
    private var currentFrameIndex = 0
    private var timer: Timer?

    private var playbackSpeed: Double = 1.0
    private var isPaused: Bool = false
    private var isThumbnail: Bool = false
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
        layer?.backgroundColor = NSColor.clear.cgColor

        imageLayer.contentsGravity = .resizeAspectFill
        imageLayer.masksToBounds = true
        imageLayer.actions = [
            "contents": NSNull(),
            "transform": NSNull(),
            "bounds": NSNull(),
            "position": NSNull()
        ]
        layer?.addSublayer(imageLayer)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        stopTimer()
    }

    override func layout() {
        super.layout()
        applyGeometry()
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
        isThumbnail: Bool
    ) {
        let needsReload = (loadedURL != url) || (self.isThumbnail != isThumbnail && !isThumbnail)
        self.fitMode = fitMode
        self.zoom = zoom
        self.offsetX = offsetX
        self.offsetY = offsetY
        self.flipH = flipH
        self.flipV = flipV
        self.playbackSpeed = max(0.1, min(4.0, playbackSpeed))
        self.isPaused = isPaused
        self.isThumbnail = isThumbnail

        applyGeometry()

        if needsReload {
            loadedURL = url
            stopTimer()
            if isThumbnail {
                decoded = nil
                DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                    let thumb = GIFDecoder.shared.firstFrame(for: url)
                    DispatchQueue.main.async {
                        guard let self = self, self.loadedURL == url else { return }
                        self.imageLayer.contents = thumb
                        self.applyGeometry()
                    }
                }
            } else {
                GIFDecoder.shared.load(url: url) { [weak self] gif in
                    guard let self = self, self.loadedURL == url else { return }
                    self.decoded = gif
                    self.currentFrameIndex = 0
                    if let first = gif?.frames.first {
                        self.imageLayer.contents = first
                    }
                    self.applyGeometry()
                    self.updatePlayback()
                }
            }
        } else {
            updatePlayback()
        }
    }

    private func applyGeometry() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)

        let b = bounds
        let centerX = b.midX + CGFloat(offsetX) * b.width * 0.45
        let centerY = b.midY - CGFloat(offsetY) * b.height * 0.45

        imageLayer.position = CGPoint(x: centerX, y: centerY)
        imageLayer.bounds = CGRect(origin: .zero, size: b.size)

        switch fitMode {
        case .fill:
            imageLayer.contentsGravity = .resizeAspectFill
        case .fit:
            imageLayer.contentsGravity = .resizeAspect
        case .stretch:
            imageLayer.contentsGravity = .resize
        case .center:
            imageLayer.contentsGravity = .center
        }

        let sx = CGFloat(zoom) * (flipH ? -1.0 : 1.0)
        let sy = CGFloat(zoom) * (flipV ? -1.0 : 1.0)
        imageLayer.setAffineTransform(CGAffineTransform(scaleX: sx, y: sy))

        CATransaction.commit()
    }

    private func updatePlayback() {
        stopTimer()
        guard !isThumbnail, !isPaused, let gif = decoded, gif.frames.count > 1 else { return }
        scheduleNextFrame()
    }

    private func scheduleNextFrame() {
        guard !isPaused, let gif = decoded, gif.frames.count > 1 else { return }
        let rawDelay = gif.delays[currentFrameIndex % gif.delays.count]
        let adjusted = max(0.016, rawDelay / playbackSpeed)

        timer = Timer.scheduledTimer(withTimeInterval: adjusted, repeats: false) { [weak self] _ in
            guard let self = self, !self.isPaused, let gif = self.decoded else { return }
            self.currentFrameIndex = (self.currentFrameIndex + 1) % gif.frames.count
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            self.imageLayer.contents = gif.frames[self.currentFrameIndex]
            CATransaction.commit()
            self.scheduleNextFrame()
        }
        if let timer = timer {
            RunLoop.main.add(timer, forMode: .common)
        }
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }
}

struct GIFNSView: NSViewRepresentable {
    let url: URL
    let adjustments: WallpaperAdjustments
    let isPaused: Bool
    let isThumbnail: Bool

    func makeNSView(context: Context) -> GIFCanvasNSView {
        GIFCanvasNSView()
    }

    func updateNSView(_ nsView: GIFCanvasNSView, context: Context) {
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
            isThumbnail: isThumbnail
        )
    }
}

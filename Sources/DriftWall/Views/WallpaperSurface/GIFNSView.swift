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
    private var maxFPS: Int = 30
    private var isPaused: Bool = false
    private var isThumbnail: Bool = false
    private var fitMode: FitMode = .fill
    private var zoom: Double = 1.0
    private var offsetX: Double = 0.0
    private var offsetY: Double = 0.0
    private var flipH: Bool = false
    private var flipV: Bool = false
    private var lastBoundsSize: CGSize = .zero

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.masksToBounds = true
        layer?.backgroundColor = NSColor.clear.cgColor

        imageLayer.contentsGravity = .resizeAspectFill
        imageLayer.masksToBounds = true
        imageLayer.shouldRasterize = false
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
        maxFPS: Int = 30,
        isPaused: Bool,
        isThumbnail: Bool
    ) {
        let needsReload = (loadedURL != url) || (self.isThumbnail != isThumbnail && !isThumbnail)
        let geometryChanged = (
            self.fitMode != fitMode ||
            abs(self.zoom - zoom) > 0.001 ||
            abs(self.offsetX - offsetX) > 0.001 ||
            abs(self.offsetY - offsetY) > 0.001 ||
            self.flipH != flipH ||
            self.flipV != flipV
        )
        let playbackChanged = (
            self.isPaused != isPaused ||
            self.maxFPS != maxFPS ||
            abs(self.playbackSpeed - max(0.1, min(4.0, playbackSpeed))) > 0.001 ||
            self.isThumbnail != isThumbnail
        )

        self.fitMode = fitMode
        self.zoom = zoom
        self.offsetX = offsetX
        self.offsetY = offsetY
        self.flipH = flipH
        self.flipV = flipV
        self.playbackSpeed = max(0.1, min(4.0, playbackSpeed))
        self.maxFPS = max(10, min(60, maxFPS))
        self.isPaused = isPaused
        self.isThumbnail = isThumbnail

        if geometryChanged || needsReload {
            applyGeometry()
        }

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
        } else if playbackChanged {
            updatePlayback()
        }
    }

    private func applyGeometry() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)

        let b = bounds
        lastBoundsSize = b.size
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
        let minInterval = 1.0 / Double(maxFPS)
        let rawDelay = gif.delays[currentFrameIndex % gif.delays.count]
        let targetDelay = max(minInterval, rawDelay / playbackSpeed)

        // Skip intermediate frames if maxFPS cap is slower than the GIF's native frame rate
        var steps = 1
        var accumulated = rawDelay / playbackSpeed
        while accumulated < targetDelay && steps < gif.frames.count {
            let nextIdx = (currentFrameIndex + steps) % gif.frames.count
            accumulated += gif.delays[nextIdx] / playbackSpeed
            steps += 1
        }
        let adjusted = max(minInterval, accumulated)

        let nextTimer = Timer(timeInterval: adjusted, repeats: false) { [weak self] _ in
            guard let self = self, !self.isPaused, let gif = self.decoded else { return }
            self.currentFrameIndex = (self.currentFrameIndex + steps) % gif.frames.count
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            self.imageLayer.contents = gif.frames[self.currentFrameIndex]
            CATransaction.commit()
            self.scheduleNextFrame()
        }
        nextTimer.tolerance = min(0.012, adjusted * 0.15)
        timer = nextTimer
        RunLoop.main.add(nextTimer, forMode: .common)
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
    let maxFPS: Int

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
            maxFPS: maxFPS,
            isPaused: isPaused,
            isThumbnail: isThumbnail
        )
    }
}

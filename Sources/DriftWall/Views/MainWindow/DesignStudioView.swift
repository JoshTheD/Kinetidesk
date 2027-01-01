import SwiftUI
import AppKit
import UniformTypeIdentifiers
import ImageIO

struct DesignStudioView: View {
    @ObservedObject var store: WallpaperStore
    @ObservedObject var engine: WallpaperEngine
    let selectedDisplayKey: String
    var isStudioVisible: Bool = true
    let onCreated: (WallpaperItem, Bool) -> Void

    @State private var imageURLs: [URL] = []
    @State private var loadedCGImages: [CGImage] = []
    @State private var config = GIFStudioConfig()
    @State private var title: String = "My Animated Wallpaper"
    @State private var author: String = ""
    @State private var tagsText: String = "custom, motion"
    @State private var tintColor: Color = Color(hex: "#00D4FF")
    @State private var applyImmediately: Bool = true
    @State private var isExporting: Bool = false
    @State private var exportProgress: Double = 0
    @State private var errorMessage: String?
    @State private var isDropTargeted: Bool = false

    @State private var previewImage: CGImage?
    @State private var previewProgress: Double = 0
    @State private var previewTimer: Timer?

    var body: some View {
        HStack(spacing: 0) {
            // Left Canvas + Image Strip
            VStack(spacing: 16) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("GIF Design Studio")
                            .font(.system(size: 19, weight: .bold))
                            .foregroundColor(DWTheme.textPrimary)
                        Text("Turn any image (or image sequence) into a smooth looping wallpaper GIF.")
                            .font(.system(size: 12))
                            .foregroundColor(DWTheme.textSecondary)
                    }
                    Spacer()
                    Button {
                        pickImages()
                    } label: {
                        Label(imageURLs.isEmpty ? "Add Images…" : "Add More…", systemImage: "photo.badge.plus")
                    }
                    .buttonStyle(DWSecondaryButtonStyle(compact: true))
                }

                // Live Preview Stage
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(DWTheme.bgCard)

                    if let frame = previewImage {
                        Image(nsImage: NSImage(cgImage: frame, size: NSSize(width: frame.width, height: frame.height)))
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    } else {
                        VStack(spacing: 12) {
                            ZStack {
                                Circle()
                                    .fill(DWTheme.accent.opacity(0.14))
                                    .frame(width: 68, height: 68)
                                Image(systemName: "photo.on.rectangle.angled")
                                    .font(.system(size: 28, weight: .semibold))
                                    .foregroundColor(DWTheme.accent)
                            }
                            Text("Drop images here or click Add Images")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(DWTheme.textPrimary)
                            Text("Supports PNG, JPG, HEIC, WebP • 1 image for motion effects or multiple for a cross-fade loop")
                                .font(.system(size: 11.5))
                                .foregroundColor(DWTheme.textSecondary)
                                .multilineTextAlignment(.center)
                            Button("Choose Image(s)…", action: pickImages)
                                .buttonStyle(DWPrimaryButtonStyle(compact: true))
                                .padding(.top, 4)
                        }
                        .padding(32)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(
                            isDropTargeted ? DWTheme.accent : DWTheme.borderStrong,
                            style: isDropTargeted ? StrokeStyle(lineWidth: 2, dash: [8, 6]) : StrokeStyle(lineWidth: 1)
                        )
                )
                .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { handleDrop($0) }

                // Selected images strip
                if !imageURLs.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(Array(imageURLs.enumerated()), id: \.offset) { idx, url in
                                ZStack(alignment: .topTrailing) {
                                    if idx < loadedCGImages.count {
                                        Image(nsImage: NSImage(cgImage: loadedCGImages[idx], size: NSSize(width: 96, height: 60)))
                                            .resizable()
                                            .aspectRatio(contentMode: .fill)
                                            .frame(width: 96, height: 60)
                                            .clipped()
                                            .clipShape(RoundedRectangle(cornerRadius: 8))
                                    }
                                    Button {
                                        removeImage(at: idx)
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .font(.system(size: 14))
                                            .foregroundColor(.white)
                                            .background(Circle().fill(Color.black.opacity(0.65)))
                                    }
                                    .buttonStyle(.plain)
                                    .padding(4)
                                }
                            }
                            Button {
                                pickImages()
                            } label: {
                                VStack(spacing: 4) {
                                    Image(systemName: "plus")
                                        .font(.system(size: 16, weight: .semibold))
                                    Text("Add")
                                        .font(.system(size: 10))
                                }
                                .foregroundColor(DWTheme.textSecondary)
                                .frame(width: 68, height: 60)
                                .background(RoundedRectangle(cornerRadius: 8).fill(DWTheme.bgCard))
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(DWTheme.borderStrong, lineWidth: 0.8))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .frame(height: 66)
                }

                // Motion Presets Strip
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(GIFEffectPreset.allCases) { preset in
                            let selected = config.effect == preset
                            Button {
                                config.effect = preset
                                renderPreviewFrame()
                            } label: {
                                HStack(spacing: 7) {
                                    Image(systemName: preset.icon)
                                        .font(.system(size: 12.5))
                                        .foregroundColor(selected ? DWTheme.accent : DWTheme.textSecondary)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(preset.label)
                                            .font(.system(size: 11.5, weight: .semibold))
                                            .foregroundColor(selected ? .white : DWTheme.textPrimary.opacity(0.85))
                                        Text(preset.subtitle)
                                            .font(.system(size: 9.5))
                                            .foregroundColor(DWTheme.textMuted)
                                            .lineLimit(1)
                                    }
                                }
                                .padding(.horizontal, 11)
                                .padding(.vertical, 8)
                                .background(
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .fill(selected ? DWTheme.accent.opacity(0.16) : DWTheme.bgCard)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .stroke(selected ? DWTheme.accent : DWTheme.border, lineWidth: selected ? 1.2 : 0.8)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(18)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(DWTheme.bgCanvas)

            Divider().background(DWTheme.border)

            // Right Studio Controls
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        DWSectionHeader(title: "Export Details", icon: "tag.fill")
                        studioField(label: "Title", placeholder: "Neon Sunset Loop", text: $title)
                        studioField(label: "Author (for Community)", placeholder: "Your handle", text: $author)
                        studioField(label: "Tags (comma separated)", placeholder: "nature, neon, calm", text: $tagsText)

                        Divider().background(DWTheme.border)

                        DWSectionHeader(title: "Output Settings", icon: "slider.horizontal.3")
                        HStack {
                            Text("Resolution")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundColor(DWTheme.textPrimary)
                            Spacer()
                            Picker("", selection: $config.resolution) {
                                ForEach(StudioResolution.allCases) { r in
                                    Text(r.label).tag(r)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 120)
                        }
                        HStack {
                            Text("Frame Rate")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundColor(DWTheme.textPrimary)
                            Spacer()
                            Picker("", selection: $config.fps) {
                                Text("12 FPS").tag(12)
                                Text("15 FPS").tag(15)
                                Text("20 FPS").tag(20)
                                Text("24 FPS").tag(24)
                            }
                            .labelsHidden()
                            .frame(width: 120)
                        }
                        DWSliderRow(
                            title: "Loop Duration",
                            value: $config.durationSeconds,
                            range: 2.0...8.0,
                            defaultValue: 3.0,
                            format: { String(format: "%.1fs", $0) }
                        )

                        Divider().background(DWTheme.border)

                        DWSectionHeader(title: "Motion & Grading", icon: "wand.and.stars")
                        DWSliderRow(
                            title: "Effect Intensity",
                            value: $config.intensity,
                            range: 0.1...1.0,
                            defaultValue: 0.55,
                            format: { "\(Int(round($0 * 100)))%" }
                        )
                        if config.effect == .particles || config.effect == .rain {
                            DWSliderRow(
                                title: "Overlay Density",
                                value: $config.overlayDensity,
                                range: 0.2...1.0,
                                defaultValue: 0.55,
                                format: { "\(Int(round($0 * 100)))%" }
                            )
                        }
                        DWSliderRow(
                            title: "Brightness",
                            value: $config.brightness,
                            range: -0.4...0.4,
                            defaultValue: 0.0,
                            format: { String(format: "%+.0f%%", $0 * 100) }
                        )
                        DWSliderRow(
                            title: "Contrast",
                            value: $config.contrast,
                            range: 0.6...1.6,
                            defaultValue: 1.0,
                            format: { "\(Int(round($0 * 100)))%" }
                        )
                        DWSliderRow(
                            title: "Saturation",
                            value: $config.saturation,
                            range: 0.0...1.8,
                            defaultValue: 1.0,
                            format: { "\(Int(round($0 * 100)))%" }
                        )
                        DWSliderRow(
                            title: "Vignette",
                            value: $config.vignette,
                            range: 0.0...1.0,
                            defaultValue: 0.2,
                            format: { "\(Int(round($0 * 100)))%" }
                        )
                        ColorPicker("Tint Color", selection: $tintColor, supportsOpacity: false)
                            .font(.system(size: 11.5, weight: .medium))
                            .onChange(of: tintColor) { _, newColor in
                                config.tintHex = newColor.toHexString()
                            }
                        DWSliderRow(
                            title: "Tint Strength",
                            value: $config.tintStrength,
                            range: 0.0...0.6,
                            defaultValue: 0.0,
                            format: { "\(Int(round($0 * 100)))%" }
                        )

                        DWToggleRow(
                            title: "Apply as Wallpaper Immediately",
                            isOn: $applyImmediately
                        )

                        if let err = errorMessage {
                            Text(err)
                                .font(.system(size: 11))
                                .foregroundColor(DWTheme.danger)
                        }
                    }
                    .padding(14)
                }

                Divider().background(DWTheme.border)

                VStack(spacing: 8) {
                    if isExporting {
                        ProgressView(value: exportProgress)
                            .tint(DWTheme.accent)
                        Text("Encoding GIF… \(Int(round(exportProgress * 100)))%")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundColor(DWTheme.textSecondary)
                    }

                    Button {
                        export(shareAfter: false)
                    } label: {
                        Label("Create & Add to Library", systemImage: "square.and.arrow.down")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(DWPrimaryButtonStyle())
                    .disabled(imageURLs.isEmpty || isExporting)

                    Button {
                        export(shareAfter: true)
                    } label: {
                        Label("Create & Share to Community", systemImage: "globe.badge.chevron.backward")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(DWSecondaryButtonStyle(compact: true))
                    .disabled(imageURLs.isEmpty || isExporting)
                }
                .padding(14)
            }
            .frame(width: 320)
            .background(DWTheme.bgPanel)
        }
        .onAppear {
            if author.isEmpty {
                author = store.settings.authorName
            }
            startPreviewLoop()
        }
        .onDisappear {
            previewTimer?.invalidate()
            previewTimer = nil
        }
        .onChange(of: isStudioVisible) { _, _ in
            startPreviewLoop()
        }
        .onChange(of: store.settings.reduceMotion) { _, _ in
            startPreviewLoop()
        }
    }

    private func studioField(label: String, placeholder: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(DWTheme.textSecondary)
            TextField(placeholder, text: text)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .foregroundColor(DWTheme.textPrimary)
                .padding(7)
                .background(RoundedRectangle(cornerRadius: 7).fill(DWTheme.bgCard))
                .overlay(RoundedRectangle(cornerRadius: 7).stroke(DWTheme.border, lineWidth: 0.8))
        }
    }

    private func pickImages() {
        let panel = NSOpenPanel()
        panel.title = "Choose Images for GIF Studio"
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK else { return }
        addImageURLs(panel.urls)
    }

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        var found = false
        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            found = true
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { data, _ in
                guard let urlData = data as? Data,
                      let url = URL(dataRepresentation: urlData, relativeTo: nil) else { return }
                Task { @MainActor in
                    addImageURLs([url])
                }
            }
        }
        return found
    }

    private func addImageURLs(_ urls: [URL]) {
        for url in urls {
            guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { continue }
            let opts: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 640
            ]
            if let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) {
                imageURLs.append(url)
                loadedCGImages.append(cg)
            }
        }
        if imageURLs.count == 1 && title == "My Animated Wallpaper" {
            title = imageURLs[0].deletingPathExtension().lastPathComponent
        } else if imageURLs.count > 1 && config.effect == .kenBurns {
            config.effect = .slideshow
        }
        renderPreviewFrame()
    }

    private func removeImage(at idx: Int) {
        guard idx < imageURLs.count else { return }
        imageURLs.remove(at: idx)
        if idx < loadedCGImages.count {
            loadedCGImages.remove(at: idx)
        }
        if loadedCGImages.isEmpty {
            previewImage = nil
        } else {
            renderPreviewFrame()
        }
    }

    private func startPreviewLoop() {
        previewTimer?.invalidate()
        guard isStudioVisible, !store.settings.reduceMotion else { return }
        let timer = Timer(timeInterval: 1.0 / 12.0, repeats: true) { [self] _ in
            guard !loadedCGImages.isEmpty, !isExporting else { return }
            let step = (1.0 / 12.0) / max(1.5, config.durationSeconds)
            previewProgress = (previewProgress + step).truncatingRemainder(dividingBy: 1.0)
            renderPreviewFrame()
        }
        timer.tolerance = 0.015
        previewTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func renderPreviewFrame() {
        guard !loadedCGImages.isEmpty else { return }
        previewImage = GIFCreatorService.renderFrame(
            images: loadedCGImages,
            progress: previewProgress,
            width: 480,
            height: 300,
            config: config
        )
    }

    private func export(shareAfter: Bool) {
        guard !imageURLs.isEmpty, !isExporting else { return }
        isExporting = true
        exportProgress = 0
        errorMessage = nil

        let trimmedAuthor = author.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedAuthor.isEmpty && trimmedAuthor != store.settings.authorName {
            store.settings.authorName = trimmedAuthor
            store.saveSettings()
        }

        let urls = imageURLs
        let cfg = config
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Custom GIF" : title.trimmingCharacters(in: .whitespacesAndNewlines)
        let tags = tagsText
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
            .filter { !$0.isEmpty }

        let tempOut = FileManager.default.temporaryDirectory
            .appendingPathComponent("kinetidesk-studio-\(UUID().uuidString).gif")

        Task { @MainActor in
            do {
                _ = try await GIFCreatorService.exportGIF(imageURLs: urls, config: cfg, outputURL: tempOut) { pct in
                    Task { @MainActor in
                        exportProgress = pct
                    }
                }
                var item = try store.importLocalGIF(from: tempOut, customTitle: cleanTitle)
                item.tags = Array(Set(item.tags + tags))
                store.update(item)
                try? FileManager.default.removeItem(at: tempOut)

                if applyImmediately {
                    engine.apply(item, to: selectedDisplayKey)
                }
                isExporting = false
                exportProgress = 1.0
                onCreated(item, shareAfter)
            } catch {
                errorMessage = error.localizedDescription
                isExporting = false
            }
        }
    }
}

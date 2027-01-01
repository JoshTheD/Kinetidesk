import SwiftUI
import AppKit
import UniformTypeIdentifiers
import AVFoundation
import ImageIO

struct PublishCommunitySheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var store: WallpaperStore
    @ObservedObject var community: CommunityService
    let initialItem: WallpaperItem?

    @State private var sourceMode: Int = 1 // 0 = Library, 1 = Local File, 2 = Direct URL
    @State private var selectedItemID: UUID?
    @State private var customFileURL: URL?
    @State private var directURLString: String = ""
    @State private var title: String = ""
    @State private var author: String = ""
    @State private var descriptionText: String = ""
    @State private var tagsText: String = "community"
    @State private var ageRating: AgeRating = .everyone
    @State private var extractedColors: [String] = []
    @State private var fileSizeBytes: Int64 = 0
    @State private var isDropTargeted: Bool = false
    @State private var showingSetupWizard: Bool = false
    @State private var isScanning: Bool = false
    @State private var flaggedResult: ContentSafetyResult?
    @State private var statusMessage: String?
    @State private var errorMessage: String?

    private var shareableLibraryItems: [WallpaperItem] {
        store.items.filter { ($0.kind == .gif || $0.kind == .video || $0.kind == .image) && !$0.isBundledPreset }
            + store.items.filter { ($0.kind == .gif || $0.kind == .video || $0.kind == .image) && $0.isBundledPreset }
    }

    private var activeLibraryItem: WallpaperItem? {
        if let id = selectedItemID {
            return shareableLibraryItems.first(where: { $0.id == id })
        }
        return shareableLibraryItems.first
    }

    private var activeFileURL: URL? {
        if sourceMode == 1 { return customFileURL }
        if sourceMode == 0, let it = activeLibraryItem { return store.resolveURL(for: it) }
        return nil
    }

    private var canSubmit: Bool {
        if !community.isDirectAPIConfigured { return false }
        if sourceMode == 0 { return activeLibraryItem != nil }
        if sourceMode == 1 { return customFileURL != nil }
        return URL.normalizedWebURL(from: directURLString) != nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Upload to Community")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(DWTheme.textPrimary)
                    Text("Direct in-app upload up to 100 MB (GIF, MP4, MOV, WebM, PNG, JPG, WebP, HEIC).")
                        .font(.system(size: 11))
                        .foregroundColor(DWTheme.textSecondary)
                }
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 18))
                        .foregroundColor(DWTheme.textMuted)
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close")
            }

            if !community.isDirectAPIConfigured {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Image(systemName: "link.badge.plus")
                            .foregroundColor(DWTheme.accent)
                            .font(.system(size: 18))
                        Text("One-Time Community Server Setup Needed")
                            .font(.system(size: 13.5, weight: .bold))
                            .foregroundColor(DWTheme.textPrimary)
                    }
                    Text("Direct in-app uploads use a free Cloudflare Worker + R2 bucket (10 GB storage, 100 MB files, zero egress fees — no GitHub needed). Open **Settings → Community** for the step-by-step setup guide and URL field.")
                        .font(.system(size: 11.5))
                        .foregroundColor(DWTheme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 8) {
                        Button {
                            showingSetupWizard = true
                        } label: {
                            Label("Start Guided Setup (No Terminal)", systemImage: "wand.and.stars")
                        }
                        .buttonStyle(DWPrimaryButtonStyle(compact: true))
                        Button("Open Settings") {
                            dismiss()
                            NotificationCenter.default.post(name: .kinetiDeskOpenSettings, object: nil)
                        }
                        .buttonStyle(DWSecondaryButtonStyle(compact: true))
                        Spacer()
                    }
                }
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 12).fill(DWTheme.bgCard))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(DWTheme.accent.opacity(0.4), lineWidth: 1))
                Spacer()
            } else if let safety = flaggedResult {
                safetyWarningPanel(safety)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 11) {
                        Picker("", selection: $sourceMode) {
                            Text("Choose File").tag(1)
                            Text("From Library").tag(0)
                            Text("Direct URL").tag(2)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .onChange(of: sourceMode) { _, _ in refreshFileInfo() }

                        if sourceMode == 1 {
                            VStack(spacing: 8) {
                                Image(systemName: customFileURL == nil ? "arrow.up.doc.fill" : "checkmark.circle.fill")
                                    .font(.system(size: 24))
                                    .foregroundColor(customFileURL == nil ? DWTheme.accent : DWTheme.success)
                                if let u = customFileURL {
                                    Text(u.lastPathComponent)
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundColor(DWTheme.textPrimary)
                                        .lineLimit(1)
                                    Text("\(ByteCountFormatter.string(fromByteCount: fileSizeBytes, countStyle: .file)) • Ready to upload")
                                        .font(.system(size: 10.5))
                                        .foregroundColor(DWTheme.textSecondary)
                                } else {
                                    Text("Drop a wallpaper file here or click Browse")
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundColor(DWTheme.textPrimary)
                                    Text("GIF, MP4, MOV, WebM, PNG, JPG, WebP, HEIC • Up to 100 MB")
                                        .font(.system(size: 10.5))
                                        .foregroundColor(DWTheme.textMuted)
                                }
                                Button(customFileURL == nil ? "Browse File…" : "Change File…") { pickLocalFile() }
                                    .buttonStyle(DWSecondaryButtonStyle(compact: true))
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                            .background(
                                RoundedRectangle(cornerRadius: 10)
                                    .fill(isDropTargeted ? DWTheme.accent.opacity(0.14) : DWTheme.bgCard)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 10)
                                    .strokeBorder(style: StrokeStyle(lineWidth: isDropTargeted ? 2 : 1, dash: [6]))
                                    .foregroundColor(isDropTargeted ? DWTheme.accent : DWTheme.borderStrong)
                            )
                            .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
                                handleDrop(providers: providers)
                            }
                        } else if sourceMode == 0 {
                            if shareableLibraryItems.isEmpty {
                                Text("No media items in your library yet — switch to Choose File or Direct URL.")
                                    .font(.system(size: 11.5))
                                    .foregroundColor(DWTheme.textSecondary)
                            } else {
                                HStack {
                                    Text("Wallpaper")
                                        .font(.system(size: 11.5, weight: .medium))
                                        .foregroundColor(DWTheme.textSecondary)
                                    Spacer()
                                    Picker("", selection: $selectedItemID) {
                                        ForEach(shareableLibraryItems) { item in
                                            Text("\(item.title) (\(item.kind.label))").tag(Optional(item.id))
                                        }
                                    }
                                    .labelsHidden()
                                    .frame(width: 280)
                                    .onChange(of: selectedItemID) { _, _ in
                                        if let it = activeLibraryItem {
                                            title = it.title
                                            tagsText = it.tags.filter { !$0.hasPrefix("community:") }.joined(separator: ", ")
                                            refreshFileInfo()
                                        }
                                    }
                                }
                            }
                        } else {
                            field("Direct Media URL", placeholder: "https://example.com/my-wallpaper.mp4", text: $directURLString)
                        }

                        if !extractedColors.isEmpty {
                            HStack(spacing: 8) {
                                Text("Extracted Palette")
                                    .font(.system(size: 10.5, weight: .medium))
                                    .foregroundColor(DWTheme.textSecondary)
                                ForEach(extractedColors, id: \.self) { hex in
                                    HStack(spacing: 3) {
                                        Circle()
                                            .fill(Color(hex: hex))
                                            .frame(width: 11, height: 11)
                                            .overlay(Circle().stroke(Color.black.opacity(0.25), lineWidth: 0.5))
                                        Text(hex)
                                            .font(.system(size: 9.5, design: .monospaced))
                                            .foregroundColor(DWTheme.textMuted)
                                    }
                                }
                                Spacer()
                            }
                            .padding(.vertical, 4)
                            .padding(.horizontal, 8)
                            .background(RoundedRectangle(cornerRadius: 7).fill(DWTheme.bgCard))
                        }

                        field("Title", placeholder: "Aurora Loop", text: $title)
                        field("Author", placeholder: "Your name or @handle", text: $author)
                        field("Tags (comma separated)", placeholder: "neon, nature, loop", text: $tagsText)
                        field("Short Description", placeholder: "Ambient wallpaper", text: $descriptionText)

                        HStack {
                            Text("Age Rating")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundColor(DWTheme.textSecondary)
                            Spacer()
                            Picker("", selection: $ageRating) {
                                ForEach(AgeRating.allCases) { r in Text(r.fullLabel).tag(r) }
                            }
                            .pickerStyle(.segmented)
                            .labelsHidden()
                            .frame(width: 240)
                        }

                        Text("Clean uploads publish straight into the Community Hub for everyone on macOS, Windows, and Linux. Flagged items are routed to the in-app Moderation Queue.")
                            .font(.system(size: 10.5))
                            .foregroundColor(DWTheme.textMuted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            if community.isUploading {
                VStack(alignment: .leading, spacing: 4) {
                    ProgressView(value: community.uploadProgress)
                        .tint(DWTheme.accent)
                    Text("Uploading directly… \(Int(round(community.uploadProgress * 100)))%")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(DWTheme.accent)
                }
            }

            if let msg = statusMessage {
                Text(msg)
                    .font(.system(size: 11.5))
                    .foregroundColor(DWTheme.success)
            }
            if let err = errorMessage {
                Text(err)
                    .font(.system(size: 11.5))
                    .foregroundColor(DWTheme.danger)
            }

            if community.isDirectAPIConfigured && flaggedResult == nil {
                HStack {
                    Spacer()
                    Button("Cancel") { dismiss() }
                        .buttonStyle(DWSecondaryButtonStyle())
                        .disabled(community.isUploading)
                    Button {
                        runSafetyCheckAndUpload()
                    } label: {
                        Label(
                            isScanning ? "Scanning…" : (community.isUploading ? "Uploading…" : "Upload Live"),
                            systemImage: isScanning ? "shield.lefthalf.filled" : "arrow.up.circle.fill"
                        )
                    }
                    .buttonStyle(DWPrimaryButtonStyle())
                    .disabled(!canSubmit || isScanning || community.isUploading)
                }
            }
        }
        .padding(22)
        .frame(width: 560, height: 560)
        .background(DWTheme.bgPanel)
        .preferredColorScheme(store.settings.activePalette.isLight ? .light : .dark)
        .sheet(isPresented: $showingSetupWizard) {
            CommunitySetupSheet(store: store, community: community)
        }
        .onAppear {
            if let seed = initialItem {
                sourceMode = 0
                selectedItemID = seed.id
                title = seed.title
                tagsText = seed.tags.filter { !$0.hasPrefix("community:") }.joined(separator: ", ")
            } else {
                sourceMode = 1
                selectedItemID = shareableLibraryItems.first?.id
            }
            author = store.settings.authorName
            refreshFileInfo()
        }
    }

    private func pickLocalFile() {
        let panel = NSOpenPanel()
        panel.title = "Choose Wallpaper to Upload"
        var types: [UTType] = [.gif, .mpeg4Movie, .quickTimeMovie, .png, .jpeg, .heic, .bmp, .tiff]
        if let webp = UTType(filenameExtension: "webp") { types.append(webp) }
        if let m4v = UTType(filenameExtension: "m4v") { types.append(m4v) }
        if let webm = UTType(filenameExtension: "webm") { types.append(webm) }
        panel.allowedContentTypes = types
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        customFileURL = url
        if title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            title = url.deletingPathExtension().lastPathComponent
        }
        refreshFileInfo()
    }

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }) else {
            return false
        }
        provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { data, _ in
            guard let urlData = data as? Data, let url = URL(dataRepresentation: urlData, relativeTo: nil) else { return }
            Task { @MainActor in
                customFileURL = url
                if title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    title = url.deletingPathExtension().lastPathComponent
                }
                refreshFileInfo()
            }
        }
        return true
    }

    private func refreshFileInfo() {
        guard let url = activeFileURL else {
            extractedColors = []
            fileSizeBytes = 0
            return
        }
        let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
        fileSizeBytes = (attrs?[.size] as? NSNumber)?.int64Value ?? 0
        Task.detached(priority: .userInitiated) {
            let colors = ColorPaletteExtractor.extract(from: url)
            await MainActor.run { extractedColors = colors }
        }
    }

    @ViewBuilder
    private func safetyWarningPanel(_ safety: ContentSafetyResult) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "exclamationmark.shield.fill")
                    .font(.system(size: 24))
                    .foregroundColor(DWTheme.warning)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Possible Mature / Explicit Content Detected")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(DWTheme.textPrimary)
                    Text("Automated screening flagged this upload before publishing.")
                        .font(.system(size: 11))
                        .foregroundColor(DWTheme.textSecondary)
                }
            }
            VStack(alignment: .leading, spacing: 5) {
                ForEach(safety.reasons, id: \.self) { reason in
                    Text("• \(reason)")
                        .font(.system(size: 11.5))
                        .foregroundColor(DWTheme.textPrimary)
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 8).fill(DWTheme.warning.opacity(0.10)))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(DWTheme.warning.opacity(0.35), lineWidth: 0.8))

            Text("On-device screening checks sampled frames and metadata — it is not a guarantee. Choose how to proceed:")
                .font(.system(size: 10.5))
                .foregroundColor(DWTheme.textMuted)

            VStack(spacing: 8) {
                Button {
                    let reasons = safety.reasons
                    flaggedResult = nil
                    performUpload(rating: ageRating, requestApproval: true, reasons: reasons)
                } label: {
                    Label("Submit to Admin Review Queue", systemImage: "person.badge.shield.checkmark.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(DWSecondaryButtonStyle())

                Button {
                    ageRating = .mature18
                    flaggedResult = nil
                    performUpload(rating: .mature18, requestApproval: false, reasons: [])
                } label: {
                    Label("Tag as 18+ & Publish Now", systemImage: "18.circle.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(DWPrimaryButtonStyle())

                Button {
                    flaggedResult = nil
                    dismiss()
                } label: {
                    Label("Do Not Upload", systemImage: "xmark.circle")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(DWSecondaryButtonStyle())
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 12).fill(DWTheme.bgCard))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(DWTheme.warning.opacity(0.45), lineWidth: 1))
    }

    private func field(_ label: String, placeholder: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundColor(DWTheme.textSecondary)
            TextField(placeholder, text: text)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .foregroundColor(DWTheme.textPrimary)
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 7).fill(DWTheme.bgCard))
                .overlay(RoundedRectangle(cornerRadius: 7).stroke(DWTheme.border, lineWidth: 0.8))
        }
    }

    private func parsedTags() -> [String] {
        tagsText.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
            .filter { !$0.isEmpty }
    }

    private func runSafetyCheckAndUpload() {
        if ageRating == .mature18 {
            performUpload(rating: .mature18, requestApproval: false, reasons: [])
            return
        }
        isScanning = true
        errorMessage = nil
        statusMessage = nil
        let finalTitle = title.isEmpty ? "Community Wallpaper" : title
        let desc = descriptionText
        let tags = parsedTags()
        let fileURL = activeFileURL
        Task { @MainActor in
            let res = await ContentSafetyEngine.scan(fileURL: fileURL, title: finalTitle, description: desc, tags: tags)
            isScanning = false
            if res.isFlagged {
                flaggedResult = res
            } else {
                performUpload(rating: ageRating, requestApproval: false, reasons: [])
            }
        }
    }

    private func performUpload(rating: AgeRating, requestApproval: Bool, reasons: [String]) {
        let trimmedAuthor = author.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedAuthor.isEmpty {
            store.settings.authorName = trimmedAuthor
            store.saveSettings()
        }
        errorMessage = nil
        statusMessage = nil
        let fileURL = activeFileURL
        let directURL = (sourceMode == 2) ? directURLString : nil
        let itemMeta = (sourceMode == 0) ? activeLibraryItem : nil

        Task { @MainActor in
            do {
                let res = try await community.uploadDirect(
                    fileURL: fileURL,
                    directURL: directURL,
                    title: title.isEmpty ? (fileURL?.deletingPathExtension().lastPathComponent ?? "Community Wallpaper") : title,
                    author: trimmedAuthor,
                    description: descriptionText,
                    tags: parsedTags(),
                    ageRating: rating,
                    dominantColors: extractedColors,
                    width: itemMeta?.width,
                    height: itemMeta?.height,
                    frameCount: itemMeta?.frameCount,
                    requestApproval: requestApproval,
                    safetyReasons: reasons
                )
                statusMessage = res.status == "pending"
                    ? "Sent directly to the Moderation Queue!"
                    : "Published live! Everyone will see it right away."
                try? await Task.sleep(nanoseconds: 900_000_000)
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}

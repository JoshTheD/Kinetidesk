import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct PublishCommunitySheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var store: WallpaperStore
    @ObservedObject var community: CommunityService
    let initialItem: WallpaperItem?

    @State private var sourceMode: Int = 0 // 0 = Library, 1 = Local File, 2 = Direct URL
    @State private var selectedItemID: UUID?
    @State private var customFileURL: URL?
    @State private var directURLString: String = ""
    @State private var title: String = ""
    @State private var author: String = ""
    @State private var descriptionText: String = ""
    @State private var tagsText: String = "community"
    @State private var ageRating: AgeRating = .everyone
    @State private var extractedColors: [String] = []
    @State private var publishMode: Int = 0 // 0 = GitHub Issue (zero-token), 1 = Direct API Push
    @State private var repoSlug: String = "JoshTheD/Kinetidesk"
    @State private var githubToken: String = ""
    @State private var isScanning: Bool = false
    @State private var isPublishing: Bool = false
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

    private var activeMediaKind: WallpaperKind {
        let ext: String
        if sourceMode == 1, let u = customFileURL {
            ext = u.pathExtension.lowercased()
        } else if sourceMode == 2 {
            ext = (URL(string: directURLString)?.pathExtension ?? "").lowercased()
        } else if let it = activeLibraryItem {
            return it.kind
        } else {
            return .gif
        }
        if ["mp4", "mov", "m4v", "webm"].contains(ext) { return .video }
        if ["png", "jpg", "jpeg", "webp", "heic", "bmp", "tiff"].contains(ext) { return .image }
        return .gif
    }

    private var canSubmit: Bool {
        if sourceMode == 0 { return activeLibraryItem != nil }
        if sourceMode == 1 { return customFileURL != nil }
        return URL.normalizedWebURL(from: directURLString) != nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Share to Community")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(DWTheme.textPrimary)
                    Text("Supports GIF, MP4, MOV, WebM, PNG, JPG, and WebP • Auto-extracts colors & scans safety.")
                        .font(.system(size: 11))
                        .foregroundColor(DWTheme.textSecondary)
                }
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 18))
                        .foregroundColor(DWTheme.textMuted)
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Close")
                .accessibilityLabel("Close")
            }

            if let safety = flaggedResult {
                safetyWarningPanel(safety)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 11) {
                        // Source selector: Library / Local File / Direct URL
                        Picker("", selection: $sourceMode) {
                            Text("From Library").tag(0)
                            Text("Choose Local File…").tag(1)
                            Text("Direct URL").tag(2)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .onChange(of: sourceMode) { _, _ in
                            refreshPalettePreview()
                        }

                        if sourceMode == 0 {
                            if shareableLibraryItems.isEmpty {
                                Text("No media items in your library yet — switch to Choose Local File… or Direct URL.")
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
                                            refreshPalettePreview()
                                        }
                                    }
                                }
                            }
                        } else if sourceMode == 1 {
                            HStack(spacing: 10) {
                                Button {
                                    pickLocalFile()
                                } label: {
                                    Label(customFileURL == nil ? "Browse File…" : "Change File…", systemImage: "folder.badge.plus")
                                }
                                .buttonStyle(DWSecondaryButtonStyle(compact: true))
                                if let u = customFileURL {
                                    Text(u.lastPathComponent)
                                        .font(.system(size: 11.5, weight: .medium))
                                        .foregroundColor(DWTheme.textPrimary)
                                        .lineLimit(1)
                                } else {
                                    Text("GIF, MP4, MOV, PNG, JPG, WebP, HEIC")
                                        .font(.system(size: 11))
                                        .foregroundColor(DWTheme.textMuted)
                                }
                                Spacer()
                            }
                        } else {
                            field("Direct Media URL", placeholder: "https://example.com/my-wallpaper.mp4", text: $directURLString)
                        }

                        // Auto-extracted dominant color palette preview
                        if !extractedColors.isEmpty {
                            HStack(spacing: 8) {
                                Text("Extracted Palette")
                                    .font(.system(size: 10.5, weight: .medium))
                                    .foregroundColor(DWTheme.textSecondary)
                                HStack(spacing: 5) {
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
                        field("Short Description", placeholder: "Ambient wallpaper created in KinetiDesk", text: $descriptionText)

                        HStack {
                            Text("Age Rating")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundColor(DWTheme.textSecondary)
                            Spacer()
                            Picker("", selection: $ageRating) {
                                ForEach(AgeRating.allCases) { r in
                                    Text(r.fullLabel).tag(r)
                                }
                            }
                            .pickerStyle(.segmented)
                            .labelsHidden()
                            .frame(width: 240)
                        }

                        Divider().background(DWTheme.border)

                        VStack(alignment: .leading, spacing: 8) {
                            Text("Submission Method")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(DWTheme.textPrimary)

                            Picker("", selection: $publishMode) {
                                Text("GitHub Issue (Recommended)").tag(0)
                                Text("Direct Push (Token)").tag(1)
                            }
                            .pickerStyle(.segmented)
                            .labelsHidden()

                            if publishMode == 0 {
                                methodExplanation(
                                    title: "GitHub Issue — Best for Everyone (No Token Needed)",
                                    detail: "Opens a pre-filled request on GitHub where you can drag & drop your file or paste a link. A maintainer reviews and approves it, and once approved it automatically appears for every KinetiDesk user on sync."
                                )
                            } else {
                                methodExplanation(
                                    title: "Direct Push — Maintainers / Repository Owners Only",
                                    detail: "Uploads the file straight into the repository immediately using a GitHub Personal Access Token (`repo` scope, never saved to disk). Only works if you have write permission on the repo (or are pushing to your own fork)."
                                )
                                field("Repository", placeholder: "JoshTheD/Kinetidesk", text: $repoSlug)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Personal Access Token (repo scope, never saved to disk)")
                                        .font(.system(size: 10.5, weight: .medium))
                                        .foregroundColor(DWTheme.textSecondary)
                                    SecureField("ghp_…", text: $githubToken)
                                        .textFieldStyle(.plain)
                                        .font(.system(size: 12, design: .monospaced))
                                        .foregroundColor(DWTheme.textPrimary)
                                        .padding(8)
                                        .background(RoundedRectangle(cornerRadius: 7).fill(DWTheme.bgCard))
                                        .overlay(RoundedRectangle(cornerRadius: 7).stroke(DWTheme.borderStrong, lineWidth: 0.8))
                                }
                            }
                        }
                    }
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

            if flaggedResult == nil {
                HStack {
                    Spacer()
                    Button("Cancel") { dismiss() }
                        .buttonStyle(DWSecondaryButtonStyle())
                    Button {
                        runSafetyCheckAndProceed()
                    } label: {
                        Label(
                            isScanning ? "Scanning…" : (isPublishing ? "Publishing…" : (publishMode == 0 ? "Check & Submit" : "Check & Publish")),
                            systemImage: isScanning ? "shield.lefthalf.filled" : (publishMode == 0 ? "arrow.up.right.square" : "paperplane.fill")
                        )
                    }
                    .buttonStyle(DWPrimaryButtonStyle())
                    .disabled(!canSubmit || isScanning || isPublishing || (publishMode == 1 && (githubToken.isEmpty || activeFileURL == nil)))
                }
            }
        }
        .padding(22)
        .frame(width: 580, height: 610)
        .background(DWTheme.bgPanel)
        .preferredColorScheme(store.settings.activePalette.isLight ? .light : .dark)
        .onAppear {
            let seed = initialItem ?? shareableLibraryItems.first
            selectedItemID = seed?.id
            title = seed?.title ?? ""
            author = store.settings.authorName
            tagsText = seed?.tags.filter { !$0.hasPrefix("community:") }.joined(separator: ", ") ?? "community"
            refreshPalettePreview()
        }
    }

    private func methodExplanation(title: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(DWTheme.accent)
            Text(detail)
                .font(.system(size: 10.5))
                .foregroundColor(DWTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8).fill(DWTheme.bgCard))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(DWTheme.border, lineWidth: 0.8))
    }

    private func pickLocalFile() {
        let panel = NSOpenPanel()
        panel.title = "Choose Wallpaper to Share"
        var types: [UTType] = [.gif, .mpeg4Movie, .quickTimeMovie, .png, .jpeg, .heic, .bmp, .tiff]
        if let webp = UTType(filenameExtension: "webp") { types.append(webp) }
        if let m4v = UTType(filenameExtension: "m4v") { types.append(m4v) }
        panel.allowedContentTypes = types
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        customFileURL = url
        if title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            title = url.deletingPathExtension().lastPathComponent
        }
        refreshPalettePreview()
    }

    private func refreshPalettePreview() {
        guard let url = activeFileURL else {
            extractedColors = []
            return
        }
        Task.detached(priority: .userInitiated) {
            let colors = ColorPaletteExtractor.extract(from: url)
            await MainActor.run {
                extractedColors = colors
            }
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
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "circle.fill")
                            .font(.system(size: 5))
                            .foregroundColor(DWTheme.warning)
                            .padding(.top, 5)
                        Text(reason)
                            .font(.system(size: 11.5))
                            .foregroundColor(DWTheme.textPrimary)
                    }
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 8).fill(DWTheme.warning.opacity(0.10)))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(DWTheme.warning.opacity(0.35), lineWidth: 0.8))

            Text("Note: On-device heuristic screening checks frame colors and metadata — it is not a guarantee. Choose how you would like to proceed:")
                .font(.system(size: 10.5))
                .foregroundColor(DWTheme.textMuted)
                .fixedSize(horizontal: false, vertical: true)

            VStack(spacing: 8) {
                Button {
                    flaggedResult = nil
                    submitViaIssue(rating: ageRating, pendingAdminReview: true, safetyReasons: safety.reasons)
                } label: {
                    Label("Submit for Admin Approval", systemImage: "person.badge.shield.checkmark.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(DWSecondaryButtonStyle())

                Button {
                    ageRating = .mature18
                    flaggedResult = nil
                    proceedWithUpload(rating: .mature18)
                } label: {
                    Label("Tag as 18+ & Upload", systemImage: "18.circle.fill")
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

    private func saveAuthor() {
        let trimmed = author.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            store.settings.authorName = trimmed
            store.saveSettings()
        }
    }

    private func runSafetyCheckAndProceed() {
        if ageRating == .mature18 {
            proceedWithUpload(rating: .mature18)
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
            let result = await ContentSafetyEngine.scan(
                fileURL: fileURL,
                title: finalTitle,
                description: desc,
                tags: tags
            )
            isScanning = false
            if result.isFlagged {
                flaggedResult = result
            } else {
                proceedWithUpload(rating: ageRating)
            }
        }
    }

    private func proceedWithUpload(rating: AgeRating) {
        if publishMode == 0 {
            submitViaIssue(rating: rating, pendingAdminReview: false, safetyReasons: [])
        } else {
            publishDirectly(rating: rating)
        }
    }

    private func submitViaIssue(rating: AgeRating, pendingAdminReview: Bool, safetyReasons: [String]) {
        saveAuthor()
        let placeholder: String
        if let fileURL = activeFileURL {
            NSWorkspace.shared.activateFileViewerSelecting([fileURL])
            placeholder = "<!-- Drag & drop \(fileURL.lastPathComponent) here -->"
        } else {
            placeholder = directURLString.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let issueURL = community.buildGitHubIssueURL(
            title: title.isEmpty ? "Community Wallpaper" : title,
            author: author,
            description: descriptionText,
            tags: parsedTags(),
            gifURLOrPlaceholder: placeholder,
            ageRating: rating,
            pendingAdminReview: pendingAdminReview,
            safetyReasons: safetyReasons,
            dominantColors: extractedColors,
            mediaKind: activeMediaKind
        ) {
            NSWorkspace.shared.open(issueURL)
            statusMessage = pendingAdminReview
                ? "Opened GitHub submission marked for admin approval."
                : "Opened GitHub submission — attach your file (if local) and click Submit!"
        }
    }

    private func publishDirectly(rating: AgeRating) {
        guard let fileURL = activeFileURL else {
            errorMessage = "Choose a local or library file for Direct Push."
            return
        }
        saveAuthor()
        isPublishing = true
        errorMessage = nil
        statusMessage = nil

        Task { @MainActor in
            do {
                _ = try await community.publishDirectlyToGitHub(
                    gifFileURL: fileURL,
                    title: title.isEmpty ? fileURL.deletingPathExtension().lastPathComponent : title,
                    author: author,
                    description: descriptionText,
                    tags: parsedTags(),
                    ageRating: rating,
                    dominantColors: extractedColors,
                    mediaKind: activeMediaKind,
                    repo: repoSlug.trimmingCharacters(in: .whitespacesAndNewlines),
                    token: githubToken
                )
                statusMessage = "Published live! Every KinetiDesk user will see it on sync."
                isPublishing = false
                try? await Task.sleep(nanoseconds: 1_100_000_000)
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
                isPublishing = false
            }
        }
    }
}

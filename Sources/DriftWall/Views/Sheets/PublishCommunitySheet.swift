import SwiftUI
import AppKit

struct PublishCommunitySheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var store: WallpaperStore
    @ObservedObject var community: CommunityService
    let initialItem: WallpaperItem?

    @State private var selectedItemID: UUID?
    @State private var title: String = ""
    @State private var author: String = ""
    @State private var descriptionText: String = ""
    @State private var tagsText: String = "community, gif"
    @State private var ageRating: AgeRating = .everyone
    @State private var publishMode: Int = 0 // 0 = GitHub Issue (zero-token), 1 = Direct API Push
    @State private var repoSlug: String = "JoshTheD/Kinetidesk"
    @State private var githubToken: String = ""
    @State private var isScanning: Bool = false
    @State private var isPublishing: Bool = false
    @State private var flaggedResult: ContentSafetyResult?
    @State private var statusMessage: String?
    @State private var errorMessage: String?

    private var gifItems: [WallpaperItem] {
        store.items.filter { $0.kind == .gif }
    }

    private var activeItem: WallpaperItem? {
        if let id = selectedItemID {
            return gifItems.first(where: { $0.id == id })
        }
        return gifItems.first
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Share to Community")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(DWTheme.textPrimary)
                    Text("Every upload runs an automatic safety check before sharing.")
                        .font(.system(size: 11.5))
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
            } else if gifItems.isEmpty {
                Text("Import or create a GIF in Design Studio first before sharing.")
                    .font(.system(size: 12.5))
                    .foregroundColor(DWTheme.textSecondary)
                    .padding(.vertical, 24)
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Wallpaper GIF")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundColor(DWTheme.textSecondary)
                        Spacer()
                        Picker("", selection: $selectedItemID) {
                            ForEach(gifItems) { item in
                                Text(item.title).tag(Optional(item.id))
                            }
                        }
                        .labelsHidden()
                        .frame(width: 240)
                        .onChange(of: selectedItemID) { _, _ in
                            if let it = activeItem {
                                title = it.title
                                tagsText = it.tags.filter { !$0.hasPrefix("community:") }.joined(separator: ", ")
                            }
                        }
                    }

                    field("Title", placeholder: "Aurora Loop", text: $title)
                    field("Author", placeholder: "Your name or @handle", text: $author)
                    field("Tags (comma separated)", placeholder: "neon, nature, loop", text: $tagsText)
                    field("Short Description", placeholder: "Ambient looping background created in KinetiDesk", text: $descriptionText)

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

                    Picker("", selection: $publishMode) {
                        Text("GitHub Issue (No Token)").tag(0)
                        Text("Direct Push (GitHub Token)").tag(1)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()

                    if publishMode == 0 {
                        Text("Opens a pre-filled submission on JoshTheD/Kinetidesk and reveals your GIF in Finder so you can drag & drop it into the issue.")
                            .font(.system(size: 11))
                            .foregroundColor(DWTheme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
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
                    .disabled(activeItem == nil || isScanning || isPublishing || (publishMode == 1 && githubToken.isEmpty))
                }
            }
        }
        .padding(22)
        .frame(width: 530)
        .background(DWTheme.bgPanel)
        .preferredColorScheme(store.settings.activePalette.isLight ? .light : .dark)
        .onAppear {
            let seed = initialItem ?? gifItems.first
            selectedItemID = seed?.id
            title = seed?.title ?? ""
            author = store.settings.authorName
            tagsText = seed?.tags.filter { !$0.hasPrefix("community:") }.joined(separator: ", ") ?? "community, gif"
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
        guard let item = activeItem, let fileURL = store.resolveURL(for: item) else { return }
        // If already explicitly marked 18+ by user, skip warning prompt and proceed directly
        if ageRating == .mature18 {
            proceedWithUpload(rating: .mature18)
            return
        }
        isScanning = true
        errorMessage = nil
        statusMessage = nil
        let finalTitle = title.isEmpty ? item.title : title
        let desc = descriptionText
        let tags = parsedTags()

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
        guard let item = activeItem, let fileURL = store.resolveURL(for: item) else { return }
        saveAuthor()
        NSWorkspace.shared.activateFileViewerSelecting([fileURL])
        if let issueURL = community.buildGitHubIssueURL(
            title: title.isEmpty ? item.title : title,
            author: author,
            description: descriptionText,
            tags: parsedTags(),
            gifURLOrPlaceholder: "<!-- Drag & drop \(fileURL.lastPathComponent) here -->",
            ageRating: rating,
            pendingAdminReview: pendingAdminReview,
            safetyReasons: safetyReasons
        ) {
            NSWorkspace.shared.open(issueURL)
            statusMessage = pendingAdminReview
                ? "Opened GitHub submission marked for admin approval & revealed GIF in Finder."
                : "Opened GitHub submission & revealed GIF in Finder — drag it into the issue!"
        }
    }

    private func publishDirectly(rating: AgeRating) {
        guard let item = activeItem, let fileURL = store.resolveURL(for: item) else { return }
        saveAuthor()
        isPublishing = true
        errorMessage = nil
        statusMessage = nil

        Task { @MainActor in
            do {
                _ = try await community.publishDirectlyToGitHub(
                    gifFileURL: fileURL,
                    title: title.isEmpty ? item.title : title,
                    author: author,
                    description: descriptionText,
                    tags: parsedTags(),
                    ageRating: rating,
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

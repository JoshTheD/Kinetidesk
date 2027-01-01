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
    @State private var publishMode: Int = 0 // 0 = GitHub Issue (zero-token), 1 = Direct API Push
    @State private var repoSlug: String = "JoshTheD/Kinetidesk"
    @State private var githubToken: String = ""
    @State private var isPublishing: Bool = false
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
                    Text("Publish a GIF wallpaper so every KinetiDesk user receives it on sync.")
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
                }
                .buttonStyle(.plain)
            }

            if gifItems.isEmpty {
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

                    Divider().background(DWTheme.border)

                    Picker("", selection: $publishMode) {
                        Text("GitHub Issue (No Token)").tag(0)
                        Text("Direct Push (GitHub Token)").tag(1)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()

                    if publishMode == 0 {
                        Text("Opens a pre-filled submission on JoshTheD/Kinetidesk and reveals your GIF in Finder so you can drag & drop it into the issue. Once merged/approved by the sync Action, it appears automatically for all users!")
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

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .buttonStyle(DWSecondaryButtonStyle())
                if publishMode == 0 {
                    Button {
                        submitViaIssue()
                    } label: {
                        Label("Open GitHub Submission", systemImage: "arrow.up.right.square")
                    }
                    .buttonStyle(DWPrimaryButtonStyle())
                    .disabled(activeItem == nil)
                } else {
                    Button {
                        publishDirectly()
                    } label: {
                        Label(isPublishing ? "Publishing…" : "Publish Live Now", systemImage: "paperplane.fill")
                    }
                    .buttonStyle(DWPrimaryButtonStyle())
                    .disabled(activeItem == nil || isPublishing || githubToken.isEmpty)
                }
            }
        }
        .padding(22)
        .frame(width: 520)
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

    private func submitViaIssue() {
        guard let item = activeItem, let fileURL = store.resolveURL(for: item) else { return }
        saveAuthor()
        NSWorkspace.shared.activateFileViewerSelecting([fileURL])
        if let issueURL = community.buildGitHubIssueURL(
            title: title.isEmpty ? item.title : title,
            author: author,
            description: descriptionText,
            tags: parsedTags(),
            gifURLOrPlaceholder: "<!-- Drag & drop \(fileURL.lastPathComponent) here -->"
        ) {
            NSWorkspace.shared.open(issueURL)
            statusMessage = "Opened GitHub submission & revealed GIF in Finder — drag it into the issue!"
        }
    }

    private func publishDirectly() {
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

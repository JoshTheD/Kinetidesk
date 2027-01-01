import SwiftUI

struct AdminModerationSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var store: WallpaperStore
    @ObservedObject var community: CommunityService

    @State private var adminKey: String = ""
    @State private var pendingItems: [CommunityWallpaper] = []
    @State private var isUnlocked = false
    @State private var isLoading = false
    @State private var busyID: String?
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Moderation Queue")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(DWTheme.textPrimary)
                    Text("Review flagged or pending submissions right inside KinetiDesk.")
                        .font(.system(size: 11))
                        .foregroundColor(DWTheme.textSecondary)
                }
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 18))
                        .foregroundColor(DWTheme.textMuted)
                }
                .buttonStyle(.plain)
            }

            if !community.isDirectAPIConfigured {
                VStack(spacing: 10) {
                    Image(systemName: "server.rack")
                        .font(.system(size: 28))
                        .foregroundColor(DWTheme.textMuted)
                    Text("Connect your Community API URL in Settings → Updates & Community to enable the in-app review queue.")
                        .font(.system(size: 12))
                        .foregroundColor(DWTheme.textSecondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if !isUnlocked {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Admin Key")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(DWTheme.textSecondary)
                    SecureField("Enter your Worker ADMIN_KEY…", text: $adminKey)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12, design: .monospaced))
                        .padding(9)
                        .background(RoundedRectangle(cornerRadius: 8).fill(DWTheme.bgCard))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(DWTheme.borderStrong, lineWidth: 0.8))
                        .onSubmit { loadQueue() }
                    Text("Kept in memory for this session only — never saved to disk.")
                        .font(.system(size: 10.5))
                        .foregroundColor(DWTheme.textMuted)
                    if let err = errorMessage {
                        Text(err)
                            .font(.system(size: 11.5))
                            .foregroundColor(DWTheme.danger)
                    }
                    HStack {
                        Spacer()
                        Button(isLoading ? "Checking…" : "Load Queue") { loadQueue() }
                            .buttonStyle(DWPrimaryButtonStyle())
                            .disabled(adminKey.trimmingCharacters(in: .whitespaces).isEmpty || isLoading)
                    }
                }
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 12).fill(DWTheme.bgCard))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(DWTheme.border, lineWidth: 0.8))
                Spacer()
            } else {
                HStack {
                    Text("\(pendingItems.count) pending submission\(pendingItems.count == 1 ? "" : "s")")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(DWTheme.textSecondary)
                    Spacer()
                    Button("Refresh") { loadQueue() }
                        .buttonStyle(DWSecondaryButtonStyle(compact: true))
                        .disabled(isLoading)
                }

                if let err = errorMessage {
                    Text(err)
                        .font(.system(size: 11.5))
                        .foregroundColor(DWTheme.danger)
                }

                if pendingItems.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "checkmark.shield.fill")
                            .font(.system(size: 30))
                            .foregroundColor(DWTheme.success)
                        Text("All caught up — no pending wallpapers!")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(DWTheme.textPrimary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        VStack(spacing: 10) {
                            ForEach(pendingItems) { item in
                                pendingRow(item)
                            }
                        }
                    }
                }
            }
        }
        .padding(22)
        .frame(width: 560, height: 480)
        .background(DWTheme.bgPanel)
        .preferredColorScheme(store.settings.activePalette.isLight ? .light : .dark)
    }

    @ViewBuilder
    private func pendingRow(_ item: CommunityWallpaper) -> some View {
        let _ = community.thumbnailVersion
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                ZStack {
                    DWTheme.bgElevated
                    if let img = community.thumbnail(for: item) {
                        Image(nsImage: img).resizable().aspectRatio(contentMode: .fill)
                    } else {
                        Image(systemName: item.kind.systemImage).foregroundColor(DWTheme.textMuted)
                    }
                }
                .frame(width: 96, height: 60)
                .clipShape(RoundedRectangle(cornerRadius: 8))

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(item.title)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(DWTheme.textPrimary)
                        DWBadge(text: item.kind.label, color: DWTheme.accent)
                        if item.isMature { DWBadge(text: "18+", color: DWTheme.danger, solid: true) }
                    }
                    Text("by \(item.author)")
                        .font(.system(size: 11))
                        .foregroundColor(DWTheme.textSecondary)
                    if let bytes = item.fileSizeBytes, bytes > 0 {
                        Text(ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file))
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundColor(DWTheme.textMuted)
                    }
                }
                Spacer()
            }

            if let reasons = item.moderationReasons, !reasons.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(reasons, id: \.self) { r in
                        Text("• \(r)")
                            .font(.system(size: 10.5))
                            .foregroundColor(DWTheme.warning)
                    }
                }
                .padding(7)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 7).fill(DWTheme.warning.opacity(0.10)))
            }

            HStack(spacing: 8) {
                Button("Approve (All Ages)") { moderate(item, action: "approve") }
                    .buttonStyle(DWPrimaryButtonStyle(compact: true))
                Button("Approve as 18+") { moderate(item, action: "approve18") }
                    .buttonStyle(DWSecondaryButtonStyle(compact: true))
                Spacer()
                Button("Reject & Delete") { moderate(item, action: "reject") }
                    .buttonStyle(DWSecondaryButtonStyle(compact: true))
            }
            .disabled(busyID == item.id)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 10).fill(DWTheme.bgCard))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(DWTheme.border, lineWidth: 0.8))
    }

    private func loadQueue() {
        isLoading = true
        errorMessage = nil
        Task { @MainActor in
            defer { isLoading = false }
            do {
                pendingItems = try await community.fetchPendingQueue(adminKey: adminKey)
                isUnlocked = true
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    private func moderate(_ item: CommunityWallpaper, action: String) {
        busyID = item.id
        errorMessage = nil
        Task { @MainActor in
            defer { busyID = nil }
            do {
                try await community.moderateItem(id: item.id, action: action, adminKey: adminKey)
                pendingItems.removeAll { $0.id == item.id }
                store.showToast(action == "reject" ? "Removed submission" : "Approved & published live!")
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}

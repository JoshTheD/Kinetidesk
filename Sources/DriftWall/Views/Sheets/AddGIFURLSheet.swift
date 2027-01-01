import SwiftUI

struct AddGIFURLSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var store: WallpaperStore
    @ObservedObject var engine: WallpaperEngine
    let selectedDisplayKey: String
    let onAdded: (WallpaperItem) -> Void

    @State private var urlString: String = ""
    @State private var title: String = ""
    @State private var applyImmediately: Bool = true
    @State private var isDownloading: Bool = false
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Import GIF from URL")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundColor(DWTheme.textPrimary)
                    Text("Downloads and caches a direct .gif link for smooth offline playback.")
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

            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("DIRECT GIF URL")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(0.8)
                        .foregroundColor(DWTheme.textMuted)
                    TextField("https://example.com/animation.gif", text: $urlString)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13, design: .monospaced))
                        .foregroundColor(DWTheme.textPrimary)
                        .padding(9)
                        .background(RoundedRectangle(cornerRadius: 8).fill(DWTheme.bgCard))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(DWTheme.borderStrong, lineWidth: 1))
                }

                VStack(alignment: .leading, spacing: 5) {
                    Text("TITLE (OPTIONAL)")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(0.8)
                        .foregroundColor(DWTheme.textMuted)
                    TextField("e.g. Rainy Neon Loop", text: $title)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13))
                        .foregroundColor(DWTheme.textPrimary)
                        .padding(9)
                        .background(RoundedRectangle(cornerRadius: 8).fill(DWTheme.bgCard))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(DWTheme.border, lineWidth: 1))
                }

                DWToggleRow(
                    title: "Set as Wallpaper Immediately",
                    isOn: $applyImmediately
                )
            }

            if let errorMessage = errorMessage {
                Text(errorMessage)
                    .font(.system(size: 11.5))
                    .foregroundColor(DWTheme.danger)
            }

            HStack {
                if isDownloading {
                    ProgressView()
                        .controlSize(.small)
                    Text("Downloading GIF…")
                        .font(.system(size: 12))
                        .foregroundColor(DWTheme.textSecondary)
                }
                Spacer()
                Button("Cancel") { dismiss() }
                    .buttonStyle(DWSecondaryButtonStyle())
                    .disabled(isDownloading)
                Button("Download & Import") {
                    download()
                }
                .buttonStyle(DWPrimaryButtonStyle())
                .disabled(isDownloading || urlString.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(22)
        .frame(width: 470)
        .background(DWTheme.bgPanel)
        .preferredColorScheme(store.settings.activePalette.isLight ? .light : .dark)
    }

    private func download() {
        isDownloading = true
        errorMessage = nil
        Task { @MainActor in
            do {
                let item = try await store.downloadAndImportGIF(from: urlString, title: title)
                if applyImmediately {
                    engine.apply(item, to: selectedDisplayKey)
                }
                onAdded(item)
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
                isDownloading = false
            }
        }
    }
}

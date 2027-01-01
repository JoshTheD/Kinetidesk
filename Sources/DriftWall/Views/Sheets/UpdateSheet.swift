import SwiftUI
import AppKit

struct UpdateSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var updateManager: UpdateManager

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(DWTheme.accentGradient)
                        .frame(width: 44, height: 44)
                    Image(systemName: "arrow.down.app.fill")
                        .font(.system(size: 21, weight: .bold))
                        .foregroundColor(Color(hex: "#041019"))
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(updateManager.availableUpdate.map { "KinetiDesk v\($0.version) Available" } ?? "Software Update")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundColor(DWTheme.textPrimary)
                    Text("Installed version: v\(updateManager.currentVersion)")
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

            if let release = updateManager.availableUpdate {
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("RELEASE NOTES")
                                .font(.system(size: 10, weight: .bold))
                                .tracking(0.8)
                                .foregroundColor(DWTheme.textMuted)
                            Spacer()
                            if let bytes = release.assetSizeBytes {
                                Text(ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file))
                                    .font(.system(size: 10.5, design: .monospaced))
                                    .foregroundColor(DWTheme.textSecondary)
                            }
                        }
                        Text(release.notes.isEmpty ? "Bug fixes and improvements." : release.notes)
                            .font(.system(size: 12))
                            .foregroundColor(DWTheme.textPrimary.opacity(0.9))
                            .textSelection(.enabled)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                }
                .frame(height: 220)
                .background(RoundedRectangle(cornerRadius: 10).fill(DWTheme.bgCard))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(DWTheme.border, lineWidth: 0.8))

                if updateManager.isDownloading {
                    VStack(alignment: .leading, spacing: 6) {
                        ProgressView(value: updateManager.downloadProgress)
                            .tint(DWTheme.accent)
                        HStack {
                            Text(updateManager.statusMessage ?? "Downloading…")
                                .font(.system(size: 11.5))
                                .foregroundColor(DWTheme.textSecondary)
                            Spacer()
                            if updateManager.totalBytes > 0 {
                                Text("\(ByteCountFormatter.string(fromByteCount: updateManager.downloadedBytes, countStyle: .file)) / \(ByteCountFormatter.string(fromByteCount: updateManager.totalBytes, countStyle: .file))")
                                    .font(.system(size: 10.5, design: .monospaced))
                                    .foregroundColor(DWTheme.textSecondary)
                            }
                            Text("\(Int(round(updateManager.downloadProgress * 100)))%")
                                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                .foregroundColor(DWTheme.accent)
                        }
                    }
                }

                if let err = updateManager.errorMessage {
                    Text(err)
                        .font(.system(size: 11.5))
                        .foregroundColor(DWTheme.danger)
                }

                HStack {
                    if updateManager.isDownloading {
                        Button("Cancel Download") {
                            updateManager.cancelDownload()
                        }
                        .buttonStyle(DWSecondaryButtonStyle(compact: true))
                    } else {
                        Button("Skip Version") {
                            updateManager.skipAvailableUpdate()
                        }
                        .buttonStyle(DWSecondaryButtonStyle(compact: true))
                    }

                    Button("GitHub Page") {
                        NSWorkspace.shared.open(release.htmlURL)
                    }
                    .buttonStyle(DWSecondaryButtonStyle(compact: true))
                    .disabled(updateManager.isDownloading)

                    Spacer()

                    Button(updateManager.isDownloading ? "Installing…" : "Download & Install") {
                        updateManager.downloadAndInstall(release)
                    }
                    .buttonStyle(DWPrimaryButtonStyle())
                    .disabled(updateManager.isDownloading)
                }
            } else {
                VStack(spacing: 10) {
                    Image(systemName: updateManager.isChecking ? "arrow.triangle.2.circlepath" : "checkmark.seal.fill")
                        .font(.system(size: 30))
                        .foregroundColor(DWTheme.success)
                    Text(updateManager.statusMessage ?? "KinetiDesk is up to date.")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(DWTheme.textPrimary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 32)

                HStack {
                    Spacer()
                    Button("Done") { dismiss() }
                        .buttonStyle(DWPrimaryButtonStyle())
                }
            }
        }
        .padding(22)
        .frame(width: 500)
        .background(DWTheme.bgPanel)
        .preferredColorScheme(DWTheme.current.isLight ? .light : .dark)
    }
}

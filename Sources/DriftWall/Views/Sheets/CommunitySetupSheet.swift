import SwiftUI
import AppKit

struct CommunitySetupSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var store: WallpaperStore
    @ObservedObject var community: CommunityService
    @StateObject private var provisioner = CloudflareProvisioner()

    @State private var apiToken: String = ""
    @State private var accountID: String = ""
    @State private var adminPassword: String = CloudflareProvisioner.generateAdminPassword()
    @State private var showToken: Bool = false
    @State private var showAdminKey: Bool = false
    @State private var copiedAdmin: Bool = false
    @State private var copiedURL: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Color(hex: "#38BDF8"))
                        .frame(width: 32, height: 32)
                    Image(systemName: "wand.and.stars")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(.white)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Guided Community Setup")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundColor(DWTheme.textPrimary)
                    Text("No terminal commands needed — KinetiDesk sets up everything automatically on Cloudflare's free tier.")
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
                .disabled(provisioner.isRunning)
            }

            Divider().background(DWTheme.border)

            if let info = provisioner.result {
                successView(info)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        stepCard(number: "1", title: "Open Cloudflare & turn on free R2 storage") {
                            Text("Sign in (or create a free account), click **R2 Object Storage** in the left menu to turn on the free tier (10 GB storage, $0 bandwidth), and open **Workers & Pages** once if you haven't picked a `.workers.dev` name yet.")
                                .font(.system(size: 11))
                                .foregroundColor(DWTheme.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                            HStack(spacing: 8) {
                                Button("Open Cloudflare Dashboard") {
                                    NSWorkspace.shared.open(URL(string: "https://dash.cloudflare.com/")!)
                                }
                                .buttonStyle(DWSecondaryButtonStyle(compact: true))
                                Button("Create API Token") {
                                    NSWorkspace.shared.open(URL(string: "https://dash.cloudflare.com/profile/api-tokens")!)
                                }
                                .buttonStyle(DWPrimaryButtonStyle(compact: true))
                            }
                        }

                        stepCard(number: "2", title: "Paste your one-time setup token") {
                            Text("On the API Tokens page, click **Create Token → Create Custom Token** and add these **Account** permissions as **Edit**:\n• **Workers Scripts** → Edit  • **Workers R2 Storage** → Edit  • **D1** → Edit")
                                .font(.system(size: 10.5))
                                .foregroundColor(DWTheme.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)

                            VStack(alignment: .leading, spacing: 4) {
                                Text("Cloudflare API Token (never saved to disk)")
                                    .font(.system(size: 10.5, weight: .medium))
                                    .foregroundColor(DWTheme.textSecondary)
                                HStack(spacing: 6) {
                                    if showToken {
                                        TextField("Paste token here…", text: $apiToken)
                                            .textFieldStyle(.plain)
                                            .font(.system(size: 11.5, design: .monospaced))
                                    } else {
                                        SecureField("Paste token here…", text: $apiToken)
                                            .textFieldStyle(.plain)
                                            .font(.system(size: 11.5, design: .monospaced))
                                    }
                                    Button(showToken ? "Hide" : "Show") { showToken.toggle() }
                                        .buttonStyle(.plain)
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .foregroundColor(DWTheme.accent)
                                }
                                .padding(8)
                                .background(RoundedRectangle(cornerRadius: 7).fill(DWTheme.bgPanel))
                                .overlay(RoundedRectangle(cornerRadius: 7).stroke(DWTheme.borderStrong, lineWidth: 0.8))
                            }

                            VStack(alignment: .leading, spacing: 4) {
                                Text("Account ID (optional — auto-detected if left blank)")
                                    .font(.system(size: 10.5, weight: .medium))
                                    .foregroundColor(DWTheme.textSecondary)
                                TextField("Auto-detect from token", text: $accountID)
                                    .textFieldStyle(.plain)
                                    .font(.system(size: 11.5, design: .monospaced))
                                    .padding(8)
                                    .background(RoundedRectangle(cornerRadius: 7).fill(DWTheme.bgPanel))
                                    .overlay(RoundedRectangle(cornerRadius: 7).stroke(DWTheme.border, lineWidth: 0.8))
                            }
                        }

                        stepCard(number: "3", title: "Pick your moderation password") {
                            Text("You'll enter this inside **Community → Review Queue** whenever you approve or remove flagged uploads. Save a copy somewhere safe.")
                                .font(.system(size: 10.5))
                                .foregroundColor(DWTheme.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                            HStack(spacing: 6) {
                                if showAdminKey {
                                    TextField("Admin password", text: $adminPassword)
                                        .textFieldStyle(.plain)
                                        .font(.system(size: 11.5, design: .monospaced))
                                } else {
                                    SecureField("Admin password", text: $adminPassword)
                                        .textFieldStyle(.plain)
                                        .font(.system(size: 11.5, design: .monospaced))
                                }
                                Button(showAdminKey ? "Hide" : "Show") { showAdminKey.toggle() }
                                    .buttonStyle(.plain)
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundColor(DWTheme.accent)
                                Button("Generate") {
                                    adminPassword = CloudflareProvisioner.generateAdminPassword()
                                    showAdminKey = true
                                }
                                .buttonStyle(DWSecondaryButtonStyle(compact: true))
                            }
                            .padding(8)
                            .background(RoundedRectangle(cornerRadius: 7).fill(DWTheme.bgPanel))
                            .overlay(RoundedRectangle(cornerRadius: 7).stroke(DWTheme.border, lineWidth: 0.8))
                        }

                        if provisioner.isRunning || provisioner.errorMessage != nil {
                            progressCard
                        }
                    }
                }

                Divider().background(DWTheme.border)

                HStack {
                    Text("Your token is cleared as soon as setup finishes.")
                        .font(.system(size: 10.5))
                        .foregroundColor(DWTheme.textMuted)
                    Spacer()
                    Button("Cancel") { dismiss() }
                        .buttonStyle(DWSecondaryButtonStyle())
                        .disabled(provisioner.isRunning)
                    Button {
                        startSetup()
                    } label: {
                        Label(
                            provisioner.isRunning ? "Setting Up…" : (provisioner.errorMessage == nil ? "Set Up Automatically" : "Retry Setup"),
                            systemImage: provisioner.isRunning ? "hourglass" : "sparkles"
                        )
                    }
                    .buttonStyle(DWPrimaryButtonStyle())
                    .disabled(apiToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || provisioner.isRunning)
                }
            }
        }
        .padding(22)
        .frame(width: 590, height: 610)
        .background(DWTheme.bgPanel)
        .preferredColorScheme(store.settings.activePalette.isLight ? .light : .dark)
    }

    private func stepCard<Content: View>(number: String, title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(number)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(DWTheme.accentInk)
                    .frame(width: 20, height: 20)
                    .background(Circle().fill(DWTheme.accent))
                Text(title)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundColor(DWTheme.textPrimary)
            }
            content()
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 11).fill(DWTheme.bgCard))
        .overlay(RoundedRectangle(cornerRadius: 11).stroke(DWTheme.border, lineWidth: 0.8))
    }

    private var progressCard: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("Setup Progress")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundColor(DWTheme.textPrimary)
            ForEach(provisioner.steps) { step in
                HStack(spacing: 8) {
                    stepIcon(step.state)
                        .frame(width: 16, height: 16)
                    Text(step.title)
                        .font(.system(size: 11.5))
                        .foregroundColor(DWTheme.textPrimary)
                    Spacer()
                    switch step.state {
                    case .done(let note):
                        Text(note)
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundColor(DWTheme.success)
                    case .failed:
                        Text("Needs attention")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundColor(DWTheme.danger)
                    case .running:
                        Text("Working…")
                            .font(.system(size: 10.5))
                            .foregroundColor(DWTheme.accent)
                    case .pending:
                        EmptyView()
                    }
                }
            }
            if let err = provisioner.errorMessage {
                Text(err)
                    .font(.system(size: 11))
                    .foregroundColor(DWTheme.danger)
                    .padding(.top, 4)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 11).fill(DWTheme.bgCard))
        .overlay(RoundedRectangle(cornerRadius: 11).stroke(DWTheme.borderStrong, lineWidth: 0.8))
    }

    @ViewBuilder
    private func stepIcon(_ state: ProvisionStepState) -> some View {
        switch state {
        case .pending:
            Image(systemName: "circle")
                .font(.system(size: 11))
                .foregroundColor(DWTheme.textMuted)
        case .running:
            ProgressView()
                .controlSize(.small)
                .scaleEffect(0.65)
        case .done:
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 13))
                .foregroundColor(DWTheme.success)
        case .failed:
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 12))
                .foregroundColor(DWTheme.danger)
        }
    }

    private func successView(_ info: ProvisionSuccessInfo) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 30))
                    .foregroundColor(DWTheme.success)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Your Community Server Is Live!")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(DWTheme.textPrimary)
                    Text("Direct uploads up to 100 MB are now active and saved in KinetiDesk.")
                        .font(.system(size: 11.5))
                        .foregroundColor(DWTheme.textSecondary)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Community API URL (share this with friends so they can connect too)")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundColor(DWTheme.textSecondary)
                HStack {
                    Text(info.workerURL)
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundColor(DWTheme.accent)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    Button(copiedURL ? "Copied!" : "Copy") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(info.workerURL, forType: .string)
                        copiedURL = true
                    }
                    .buttonStyle(DWSecondaryButtonStyle(compact: true))
                }
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 10).fill(DWTheme.bgCard))

            VStack(alignment: .leading, spacing: 6) {
                Text("Your Admin Moderation Password (save this — not stored in the app)")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundColor(DWTheme.textSecondary)
                HStack {
                    Text(info.adminKey)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundColor(DWTheme.textPrimary)
                        .textSelection(.enabled)
                    Spacer()
                    Button(copiedAdmin ? "Copied!" : "Copy") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(info.adminKey, forType: .string)
                        copiedAdmin = true
                    }
                    .buttonStyle(DWSecondaryButtonStyle(compact: true))
                }
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 10).fill(DWTheme.bgCard))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(DWTheme.warning.opacity(0.45), lineWidth: 0.8))

            Text("Created R2 bucket `\(info.bucketName)` and D1 database `\(info.databaseName)`. Your API token has been cleared from memory — you can even revoke it in Cloudflare now if you like!")
                .font(.system(size: 11))
                .foregroundColor(DWTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            Spacer()

            HStack {
                Spacer()
                Button("Done") { dismiss() }
                    .buttonStyle(DWPrimaryButtonStyle())
            }
        }
    }

    private func startSetup() {
        let token = apiToken
        let acct = accountID
        let pass = adminPassword
        Task { @MainActor in
            if let info = await provisioner.provision(apiToken: token, accountIDOverride: acct, adminKey: pass) {
                store.settings.communityAPIBaseURL = info.workerURL
                store.saveSettings()
                apiToken = "" // Immediately clear token from memory after successful setup
                community.refresh()
                store.showToast("Community server is live!")
            }
        }
    }
}

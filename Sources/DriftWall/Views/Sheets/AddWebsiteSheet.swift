import SwiftUI

struct AddWebsiteSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var store: WallpaperStore
    @ObservedObject var engine: WallpaperEngine
    let selectedDisplayKey: String
    let onAdded: (WallpaperItem) -> Void

    @State private var urlString: String = "https://"
    @State private var title: String = ""
    @State private var interactiveMode: Bool = false
    @State private var hideScrollbars: Bool = true
    @State private var autoRefreshSeconds: Int = 0
    @State private var applyImmediately: Bool = true
    @State private var errorMessage: String?

    private let examples: [(name: String, url: String)] = [
        ("Wikipedia Live Globe", "https://earth.nullschool.net"),
        ("Time.is Clock", "https://time.is"),
        ("Shadertoy Explore", "https://www.shadertoy.com/results?query=aurora"),
        ("NASA Eyes", "https://eyes.nasa.gov/apps/solar-system/")
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Add Website Wallpaper")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundColor(DWTheme.textPrimary)
                    Text("Display any live web page, clock, shader, or dashboard on your desktop.")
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

            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("WEBSITE URL")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(0.8)
                        .foregroundColor(DWTheme.textMuted)
                    TextField("https://example.com", text: $urlString)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13, design: .monospaced))
                        .foregroundColor(DWTheme.textPrimary)
                        .padding(9)
                        .background(RoundedRectangle(cornerRadius: 8).fill(DWTheme.bgCard))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(DWTheme.borderStrong, lineWidth: 1))
                }

                VStack(alignment: .leading, spacing: 5) {
                    Text("DISPLAY NAME (OPTIONAL)")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(0.8)
                        .foregroundColor(DWTheme.textMuted)
                    TextField("e.g. Live Weather Map", text: $title)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13))
                        .foregroundColor(DWTheme.textPrimary)
                        .padding(9)
                        .background(RoundedRectangle(cornerRadius: 8).fill(DWTheme.bgCard))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(DWTheme.border, lineWidth: 1))
                }

                // Inspiration quick chips
                VStack(alignment: .leading, spacing: 6) {
                    Text("QUICK IDEAS")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(0.8)
                        .foregroundColor(DWTheme.textMuted)
                    HStack(spacing: 6) {
                        ForEach(examples, id: \.url) { ex in
                            Button {
                                urlString = ex.url
                                title = ex.name
                                interactiveMode = true
                            } label: {
                                Text(ex.name)
                                    .font(.system(size: 10.5, weight: .medium))
                                    .foregroundColor(DWTheme.accent)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(Capsule().fill(DWTheme.accent.opacity(0.14)))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                Divider().background(DWTheme.border)

                DWToggleRow(
                    title: "Interactive Desktop Mode",
                    subtitle: "Let mouse clicks & hover pass through to the website",
                    isOn: $interactiveMode
                )
                DWToggleRow(
                    title: "Hide Scrollbars",
                    subtitle: "Clean frameless appearance",
                    isOn: $hideScrollbars
                )
                HStack {
                    Text("Auto-Refresh")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(DWTheme.textPrimary)
                    Spacer()
                    Picker("", selection: $autoRefreshSeconds) {
                        Text("Off").tag(0)
                        Text("1 min").tag(60)
                        Text("5 min").tag(300)
                        Text("15 min").tag(900)
                        Text("30 min").tag(1800)
                    }
                    .labelsHidden()
                    .frame(width: 120)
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
                Spacer()
                Button("Cancel") { dismiss() }
                    .buttonStyle(DWSecondaryButtonStyle())
                Button("Add Website") {
                    guard let added = store.addWebsite(
                        urlString: urlString,
                        title: title,
                        interactive: interactiveMode,
                        hideScrollbars: hideScrollbars,
                        autoRefreshSeconds: autoRefreshSeconds
                    ) else {
                        errorMessage = "Please enter a valid website URL."
                        return
                    }
                    if applyImmediately {
                        engine.apply(added, to: selectedDisplayKey)
                    }
                    onAdded(added)
                    dismiss()
                }
                .buttonStyle(DWPrimaryButtonStyle())
            }
        }
        .padding(22)
        .frame(width: 500)
        .background(DWTheme.bgPanel)
        .preferredColorScheme(store.settings.activePalette.isLight ? .light : .dark)
    }
}

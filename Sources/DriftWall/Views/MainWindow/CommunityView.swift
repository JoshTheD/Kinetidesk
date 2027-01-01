import SwiftUI

struct CommunityView: View {
    @ObservedObject var store: WallpaperStore
    @ObservedObject var engine: WallpaperEngine
    @ObservedObject var community: CommunityService
    let selectedDisplayKey: String
    let onOpenStudio: () -> Void
    let onShareItem: () -> Void

    @State private var searchText: String = ""
    @State private var selectedTag: String = "All"
    @State private var ageFilter: AgeRatingFilter = .safe
    @State private var motionFilter: MotionFilter = .all
    @State private var selectedColorHex: String? = nil
    @State private var colorTolerance: Double = 145.0
    @State private var formatFilter: FileFormatFilter = .any
    @State private var resolutionFilter: ResolutionFilter = .any
    @State private var authorFilter: String = ""
    @State private var showingModeration: Bool = false

    private let colorSwatches: [(name: String, hex: String)] = [
        ("Cyan", "#00D4FF"), ("Blue", "#3B82F6"), ("Purple", "#9333EA"),
        ("Pink", "#FF5E99"), ("Orange", "#FE8019"), ("Green", "#22C55E"),
        ("Dark", "#111620"), ("Light", "#EFF1F5")
    ]

    private let columns = [
        GridItem(.adaptive(minimum: 230, maximum: 320), spacing: 14)
    ]

    private var effectiveAgeFilter: AgeRatingFilter {
        store.settings.showMatureContent ? ageFilter : .safe
    }

    private var hiddenMatureCount: Int {
        guard !store.settings.showMatureContent else { return 0 }
        return community.items.filter { $0.isMature }.count
    }

    private var visibleBaseItems: [CommunityWallpaper] {
        community.items.filter { item in
            switch effectiveAgeFilter {
            case .safe: return !item.isMature
            case .all: return true
            case .matureOnly: return item.isMature
            }
        }
    }

    private var allTags: [String] {
        let set = Set(visibleBaseItems.flatMap { $0.tags })
        return ["All"] + set.sorted()
    }

    private var filteredItems: [CommunityWallpaper] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let queryColor = ColorPaletteExtractor.resolveQueryHex(q)
        let activeColor = selectedColorHex ?? queryColor
        let authorQ = authorFilter.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        return visibleBaseItems.filter { item in
            let matchesTag = (selectedTag == "All") || item.tags.contains(selectedTag)
            let matchesMotion: Bool = {
                switch motionFilter {
                case .all: return true
                case .animated: return item.kind.isAnimated
                case .still: return item.kind.isStill
                }
            }()
            let matchesFormat: Bool = {
                guard store.settings.showAdvancedSearch else { return true }
                switch formatFilter {
                case .any: return true
                case .gif: return item.kind == .gif
                case .video: return item.kind == .video
                case .png: return item.fileExtension == "png"
                case .jpg: return item.fileExtension == "jpg" || item.fileExtension == "jpeg"
                case .webp: return item.fileExtension == "webp"
                case .web: return item.kind == .web
                }
            }()
            let matchesRes = !store.settings.showAdvancedSearch || resolutionFilter.matches(width: item.width, height: item.height)
            let matchesAuthor = !store.settings.showAdvancedSearch || authorQ.isEmpty || item.author.lowercased().contains(authorQ)
            let matchesColor: Bool = {
                guard let target = activeColor else { return true }
                return ColorPaletteExtractor.matches(targetHex: target, palette: item.dominantColors, tolerance: colorTolerance)
            }()
            let matchesText: Bool = {
                if q.isEmpty { return true }
                if queryColor != nil && matchesColor { return true }
                return item.title.lowercased().contains(q)
                    || item.author.lowercased().contains(q)
                    || item.tags.contains(where: { $0.lowercased().contains(q) })
            }()
            return matchesTag && matchesMotion && matchesFormat && matchesRes && matchesAuthor && matchesColor && matchesText
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Top Toolbar
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Community Hub")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(DWTheme.textPrimary)
                    Text(syncSubtitle)
                        .font(.system(size: 10.5))
                        .foregroundColor(DWTheme.textSecondary)
                }

                Spacer()

                HStack(spacing: 7) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 12))
                        .foregroundColor(DWTheme.textMuted)
                    TextField("Search community, authors, tags…", text: $searchText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .foregroundColor(DWTheme.textPrimary)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .frame(width: 240)
                .background(RoundedRectangle(cornerRadius: 8).fill(DWTheme.bgCard))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(DWTheme.border, lineWidth: 0.8))

                Button {
                    community.refresh()
                } label: {
                    Label(community.isLoading ? "Syncing…" : "Sync", systemImage: "arrow.triangle.2.circlepath")
                }
                .buttonStyle(DWSecondaryButtonStyle(compact: true))
                .disabled(community.isLoading)

                Button {
                    showingModeration = true
                } label: {
                    Label("Review Queue", systemImage: "shield.lefthalf.filled")
                }
                .buttonStyle(DWSecondaryButtonStyle(compact: true))

                Button {
                    onShareItem()
                } label: {
                    Label("Upload", systemImage: "arrow.up.circle.fill")
                }
                .buttonStyle(DWPrimaryButtonStyle(compact: true))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(DWTheme.bgPanel.opacity(0.65))

            Divider().background(DWTheme.border)

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let err = community.errorMessage {
                        HStack(spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundColor(DWTheme.warning)
                            Text(err)
                                .font(.system(size: 11.5))
                                .foregroundColor(DWTheme.textPrimary)
                            Spacer()
                            Button("Retry") { community.refresh() }
                                .buttonStyle(DWSecondaryButtonStyle(compact: true))
                        }
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: 10).fill(DWTheme.warning.opacity(0.12)))
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(DWTheme.warning.opacity(0.4), lineWidth: 0.8))
                    }

                    // Age Rating Filter Row
                    HStack(spacing: 8) {
                        Label("Rating:", systemImage: "shield.lefthalf.filled")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(DWTheme.textSecondary)

                        ForEach(AgeRatingFilter.allCases) { option in
                            let allowed = store.settings.showMatureContent || option == .safe
                            if allowed {
                                let isSel = effectiveAgeFilter == option
                                Button {
                                    ageFilter = option
                                } label: {
                                    Text(option.label)
                                        .font(.system(size: 11, weight: isSel ? .semibold : .medium))
                                        .foregroundColor(isSel ? DWTheme.accentInk : DWTheme.textSecondary)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 4.5)
                                        .background(
                                            Capsule().fill(
                                                isSel
                                                    ? (option == .matureOnly ? DWTheme.danger : DWTheme.accent)
                                                    : (DWTheme.current.isLight ? Color.black : Color.white).opacity(0.06)
                                            )
                                        )
                                        .contentShape(Capsule())
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Filter by \(option.label)")
                                .accessibilityAddTraits(isSel ? .isSelected : [])
                            }
                        }

                        if hiddenMatureCount > 0 {
                            Text("\(hiddenMatureCount) 18+ hidden (Settings → Safety)")
                                .font(.system(size: 10.5))
                                .foregroundColor(DWTheme.textMuted)
                        }

                        Divider().frame(height: 16)

                        ForEach(MotionFilter.allCases) { mf in
                            let isSel = motionFilter == mf
                            Button {
                                motionFilter = mf
                            } label: {
                                Text(mf.label)
                                    .font(.system(size: 11, weight: isSel ? .semibold : .medium))
                                    .foregroundColor(isSel ? DWTheme.accentInk : DWTheme.textSecondary)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 4.5)
                                    .background(Capsule().fill(isSel ? DWTheme.accent : (DWTheme.current.isLight ? Color.black : Color.white).opacity(0.06)))
                                    .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                        Spacer()
                    }

                    // Color Search Swatches ("close to" color matching)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            Label("Color:", systemImage: "paintpalette")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(DWTheme.textSecondary)

                            Button {
                                selectedColorHex = nil
                            } label: {
                                Text("Any")
                                    .font(.system(size: 10.5, weight: selectedColorHex == nil ? .semibold : .medium))
                                    .foregroundColor(selectedColorHex == nil ? DWTheme.accentInk : DWTheme.textSecondary)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3.5)
                                    .background(Capsule().fill(selectedColorHex == nil ? DWTheme.accent : (DWTheme.current.isLight ? Color.black : Color.white).opacity(0.06)))
                                    .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)

                            ForEach(colorSwatches, id: \.hex) { sw in
                                let active = selectedColorHex == sw.hex
                                Button {
                                    selectedColorHex = active ? nil : sw.hex
                                } label: {
                                    HStack(spacing: 4) {
                                        Circle()
                                            .fill(Color(hex: sw.hex))
                                            .frame(width: 10, height: 10)
                                            .overlay(Circle().stroke(Color.white.opacity(0.35), lineWidth: 0.6))
                                        Text(sw.name)
                                            .font(.system(size: 10.5, weight: active ? .semibold : .medium))
                                            .foregroundColor(active ? DWTheme.textPrimary : DWTheme.textSecondary)
                                    }
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3.5)
                                    .background(Capsule().fill(active ? DWTheme.accent.opacity(0.22) : (DWTheme.current.isLight ? Color.black : Color.white).opacity(0.05)))
                                    .overlay(Capsule().stroke(active ? DWTheme.accent : Color.clear, lineWidth: 1))
                                    .contentShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    // Advanced Search Bar (enabled in Settings → Appearance)
                    if store.settings.showAdvancedSearch {
                        HStack(spacing: 12) {
                            Picker("Format", selection: $formatFilter) {
                                ForEach(FileFormatFilter.allCases) { f in Text(f.label).tag(f) }
                            }
                            .frame(width: 165)

                            Picker("Size", selection: $resolutionFilter) {
                                ForEach(ResolutionFilter.allCases) { r in Text(r.label).tag(r) }
                            }
                            .frame(width: 185)

                            HStack(spacing: 5) {
                                Text("Color Match")
                                    .font(.system(size: 10.5))
                                    .foregroundColor(DWTheme.textSecondary)
                                Slider(value: $colorTolerance, in: 35...220)
                                    .frame(width: 90)
                                    .tint(DWTheme.accent)
                            }

                            TextField("Author…", text: $authorFilter)
                                .textFieldStyle(.plain)
                                .font(.system(size: 11.5))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .frame(width: 120)
                                .background(RoundedRectangle(cornerRadius: 6).fill(DWTheme.bgPanel))
                                .overlay(RoundedRectangle(cornerRadius: 6).stroke(DWTheme.border, lineWidth: 0.8))

                            Spacer()
                            Button("Reset Filters") {
                                formatFilter = .any
                                resolutionFilter = .any
                                authorFilter = ""
                                selectedColorHex = nil
                                colorTolerance = 145
                                motionFilter = .all
                                selectedTag = "All"
                            }
                            .buttonStyle(DWSecondaryButtonStyle(compact: true))
                        }
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: 10).fill(DWTheme.bgCard))
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(DWTheme.accent.opacity(0.3), lineWidth: 0.8))
                    }

                    // Tag Filter Pills
                    if allTags.count > 1 {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(allTags, id: \.self) { tag in
                                    let active = selectedTag == tag
                                    Button {
                                        selectedTag = tag
                                    } label: {
                                        Text(tag == "All" ? "All" : "#\(tag)")
                                            .font(.system(size: 11, weight: active ? .semibold : .medium))
                                            .foregroundColor(active ? Color(hex: "#041019") : DWTheme.textSecondary)
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 5)
                                            .background(
                                                Capsule().fill(active ? DWTheme.accent : Color.white.opacity(0.06))
                                            )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }

                    if filteredItems.isEmpty {
                        VStack(spacing: 12) {
                            Image(systemName: community.isLoading ? "icloud.and.arrow.down" : "person.3.fill")
                                .font(.system(size: 34))
                                .foregroundColor(DWTheme.textMuted)
                            Text(community.isLoading ? "Syncing community catalog…" : "No community wallpapers found")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(DWTheme.textPrimary)
                            Text("Create a looping GIF from any image in Design Studio and share it with everyone using KinetiDesk.")
                                .font(.system(size: 12))
                                .foregroundColor(DWTheme.textSecondary)
                                .multilineTextAlignment(.center)
                            HStack(spacing: 10) {
                                Button("Open Design Studio", action: onOpenStudio)
                                    .buttonStyle(DWPrimaryButtonStyle(compact: true))
                                Button("Sync Now") { community.refresh() }
                                    .buttonStyle(DWSecondaryButtonStyle(compact: true))
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 56)
                    } else {
                        LazyVGrid(columns: columns, spacing: 14) {
                            ForEach(filteredItems) { item in
                                communityCard(item)
                            }
                        }
                    }
                }
                .padding(16)
            }
        }
        .background(DWTheme.bgCanvas)
        .onAppear {
            if community.lastSynced == nil {
                community.refresh()
            }
        }
        .sheet(isPresented: $showingModeration) {
            AdminModerationSheet(store: store, community: community)
        }
    }

    private var syncSubtitle: String {
        if community.isLoading { return community.isDirectAPIConfigured ? "Syncing live community…" : "Syncing catalog…" }
        if let date = community.lastSynced {
            let src = community.usingDirectAPI ? "Direct API" : "Public Catalog"
            return "\(community.items.count) wallpapers • \(src) • Synced \(date.formatted(date: .omitted, time: .shortened))"
        }
        return "\(community.items.count) cached • Syncs across macOS, Windows & Linux"
    }

    @ViewBuilder
    private func communityCard(_ item: CommunityWallpaper) -> some View {
        let installed = community.isInstalled(item)
        let installing = community.installingIDs.contains(item.id)
        let _ = community.thumbnailVersion

        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topLeading) {
                if let img = community.thumbnail(for: item) {
                    Image(nsImage: img)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } else {
                    ZStack {
                        DWTheme.bgElevated
                        Image(systemName: item.kind.systemImage)
                            .font(.system(size: 22))
                            .foregroundColor(DWTheme.textMuted)
                    }
                }

                LinearGradient(
                    colors: [Color.clear, Color.black.opacity(0.65)],
                    startPoint: .center,
                    endPoint: .bottom
                )

                HStack(spacing: 5) {
                    DWBadge(text: item.kind.label, color: item.kind == .video ? Color(hex: "#FF9F38") : (item.kind == .image ? DWTheme.success : (item.kind == .gif ? DWTheme.accent : DWTheme.accentSecondary)))
                    DWBadge(text: item.resolutionLabel, color: .white.opacity(0.75))
                    if item.isMature {
                        DWBadge(text: "18+", color: DWTheme.danger, solid: true)
                    }
                    Spacer()
                    if installed {
                        DWBadge(text: "INSTALLED", color: DWTheme.success, solid: true)
                    }
                }
                .padding(8)
            }
            .aspectRatio(16.0 / 10.0, contentMode: .fill)
            .clipped()

            VStack(alignment: .leading, spacing: 6) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(DWTheme.textPrimary)
                        .lineLimit(1)
                    Text("by \(item.author)")
                        .font(.system(size: 10.5))
                        .foregroundColor(DWTheme.accent.opacity(0.88))
                        .lineLimit(1)
                }
                if let desc = item.description, !desc.isEmpty {
                    Text(desc)
                        .font(.system(size: 10.5))
                        .foregroundColor(DWTheme.textSecondary)
                        .lineLimit(2)
                }
                if !item.dominantColors.isEmpty {
                    HStack(spacing: 4) {
                        ForEach(item.dominantColors.prefix(5), id: \.self) { hex in
                            Button {
                                selectedColorHex = (selectedColorHex == hex) ? nil : hex
                            } label: {
                                Circle()
                                    .fill(Color(hex: hex))
                                    .frame(width: 12, height: 12)
                                    .overlay(Circle().stroke(selectedColorHex == hex ? DWTheme.accent : Color.black.opacity(0.25), lineWidth: selectedColorHex == hex ? 1.5 : 0.6))
                                    .contentShape(Circle())
                            }
                            .buttonStyle(.plain)
                            .help("Search colors close to \(hex)")
                        }
                        Spacer()
                    }
                }
                HStack(spacing: 6) {
                    Button {
                        Task {
                            _ = await community.install(item, engine: engine, displayKey: selectedDisplayKey, applyImmediately: true)
                        }
                    } label: {
                        Label(
                            installing ? "Installing…" : (installed ? "Re-Apply" : "Install & Apply"),
                            systemImage: installing ? "arrow.down.circle" : "play.fill"
                        )
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(DWPrimaryButtonStyle(compact: true))
                    .disabled(installing)
                }
            }
            .padding(10)
            .background(DWTheme.bgCard)
        }
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(installed ? DWTheme.success.opacity(0.5) : DWTheme.border, lineWidth: 1)
        )
    }
}

import SwiftUI
import UniformTypeIdentifiers
import AppKit

struct ContentView: View {
    @ObservedObject var store: WallpaperStore
    @ObservedObject var engine: WallpaperEngine
    @ObservedObject var community: CommunityService
    @ObservedObject var updateManager: UpdateManager
    @ObservedObject var windowCoordinator: StudioWindowCoordinator

    @State private var section: AppSection = .library
    @State private var filter: LibraryFilter = .all
    @State private var sortOrder: SortOrder = .newest
    @State private var searchText: String = ""
    @State private var selectedID: UUID?
    @State private var selectedDisplayKey: String = AppSettings.allDisplaysKey
    @State private var showingInspector: Bool = true
    @State private var showingAddWebsite: Bool = false
    @State private var showingAddGIFURL: Bool = false
    @State private var showingSettings: Bool = false
    @State private var showingPublishSheet: Bool = false
    @State private var publishTargetItem: WallpaperItem?
    @State private var isDropTargeted: Bool = false

    private var filteredItems: [WallpaperItem] {
        var list = store.items

        switch filter {
        case .all:
            break
        case .gifs:
            list = list.filter { $0.kind == .gif }
        case .videos:
            list = list.filter { $0.kind == .video }
        case .images:
            list = list.filter { $0.kind == .image }
        case .web:
            list = list.filter { $0.kind == .web }
        case .favorites:
            list = list.filter { $0.isFavorite }
        case .presets:
            list = list.filter { $0.isBundledPreset }
        }

        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !query.isEmpty {
            list = list.filter {
                $0.title.lowercased().contains(query)
                || $0.source.lowercased().contains(query)
                || $0.tags.contains(where: { $0.lowercased().contains(query) })
            }
        }

        switch sortOrder {
        case .newest:
            list.sort { $0.dateAdded > $1.dateAdded }
        case .name:
            list.sort { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        case .favorites:
            list.sort { ($0.isFavorite ? 0 : 1, $0.title) < ($1.isFavorite ? 0 : 1, $1.title) }
        case .type:
            list.sort { ($0.kind.rawValue, $0.title) < ($1.kind.rawValue, $1.title) }
        }

        return list
    }

    var body: some View {
        ZStack {
            HStack(spacing: 0) {
                SidebarView(
                    store: store,
                    engine: engine,
                    community: community,
                    updateManager: updateManager,
                    section: $section,
                    filter: $filter,
                    selectedDisplayKey: $selectedDisplayKey,
                    showingSettings: $showingSettings
                )
                .frame(width: 224)

                Divider().background(DWTheme.border)

                switch section {
                case .library:
                    GalleryView(
                        store: store,
                        engine: engine,
                        items: filteredItems,
                        selectedDisplayKey: selectedDisplayKey,
                        selectedID: $selectedID,
                        searchText: $searchText,
                        sortOrder: $sortOrder,
                        showingInspector: $showingInspector,
                        onImportGIF: pickAndImportGIF,
                        onImportHTML: pickAndImportHTML,
                        onAddWebsite: { showingAddWebsite = true },
                        onAddGIFURL: { showingAddGIFURL = true }
                    )
                    .frame(minWidth: 480, maxWidth: .infinity, maxHeight: .infinity)

                    if showingInspector {
                        Divider().background(DWTheme.border)

                        InspectorView(
                            store: store,
                            engine: engine,
                            selectedDisplayKey: selectedDisplayKey,
                            selectedID: $selectedID,
                            isStudioVisible: windowCoordinator.isStudioVisible
                        )
                        .frame(width: 320)
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                    }

                case .studio:
                    DesignStudioView(
                        store: store,
                        engine: engine,
                        selectedDisplayKey: selectedDisplayKey,
                        isStudioVisible: windowCoordinator.isStudioVisible
                    ) { createdItem, shareAfter in
                        selectedID = createdItem.id
                        if shareAfter {
                            publishTargetItem = createdItem
                            showingPublishSheet = true
                        } else {
                            section = .library
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                case .community:
                    CommunityView(
                        store: store,
                        engine: engine,
                        community: community,
                        selectedDisplayKey: selectedDisplayKey,
                        onOpenStudio: { section = .studio },
                        onShareItem: {
                            publishTargetItem = store.item(for: selectedID)
                            showingPublishSheet = true
                        }
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }

            if isDropTargeted && section == .library {
                DropOverlayView()
                    .transition(.opacity)
            }

            // Floating toast banner
            if let toast = store.statusBanner {
                VStack {
                    Spacer()
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundColor(DWTheme.success)
                        Text(toast)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundColor(DWTheme.textPrimary)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 9)
                    .background(
                        Capsule()
                            .fill(DWTheme.bgElevated.opacity(0.96))
                    )
                    .overlay(
                        Capsule()
                            .stroke(DWTheme.accent.opacity(0.45), lineWidth: 1)
                    )
                    .shadow(color: Color.black.opacity(0.4), radius: 14, y: 6)
                    .padding(.bottom, 22)
                }
                .allowsHitTesting(false)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .preferredColorScheme(store.settings.activePalette.isLight ? .light : .dark)
        .animation(store.settings.reduceMotion ? nil : .easeOut(duration: 0.18), value: store.statusBanner)
        .animation(store.settings.reduceMotion ? nil : .easeOut(duration: 0.15), value: isDropTargeted)
        .onReceive(NotificationCenter.default.publisher(for: .kinetiDeskOpenSettings)) { _ in
            if !showingSettings {
                showingSettings = true
            }
        }
        .onAppear {
            selectedDisplayKey = store.settings.lastSelectedDisplayKey
            if selectedID == nil {
                selectedID = engine.activeWallpaper(for: selectedDisplayKey)?.id ?? store.items.first?.id
            }
        }
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
            guard section == .library else { return false }
            return handleDrop(providers: providers)
        }
        .sheet(isPresented: $showingAddWebsite) {
            AddWebsiteSheet(store: store, engine: engine, selectedDisplayKey: selectedDisplayKey) { added in
                selectedID = added.id
                showingInspector = true
            }
        }
        .sheet(isPresented: $showingAddGIFURL) {
            AddGIFURLSheet(store: store, engine: engine, selectedDisplayKey: selectedDisplayKey) { added in
                selectedID = added.id
                showingInspector = true
            }
        }
        .sheet(isPresented: $showingSettings) {
            SettingsSheet(store: store, engine: engine, updateManager: updateManager, community: community)
        }
        .sheet(isPresented: $updateManager.showingUpdateSheet) {
            UpdateSheet(updateManager: updateManager)
        }
        .sheet(isPresented: $showingPublishSheet) {
            PublishCommunitySheet(store: store, community: community, initialItem: publishTargetItem)
        }
    }

    private func pickAndImportGIF() {
        let panel = NSOpenPanel()
        panel.title = "Import Media Wallpaper (GIF, MP4, PNG, JPG, WebP, HEIC)"
        var types: [UTType] = [.gif, .mpeg4Movie, .quickTimeMovie, .png, .jpeg, .heic, .bmp, .tiff]
        if let webp = UTType(filenameExtension: "webp") { types.append(webp) }
        if let m4v = UTType(filenameExtension: "m4v") { types.append(m4v) }
        panel.allowedContentTypes = types
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK else { return }

        var lastItem: WallpaperItem?
        for url in panel.urls {
            let ext = url.pathExtension.lowercased()
            if ext == "gif", let item = try? store.importLocalGIF(from: url) {
                lastItem = item
            } else if ["mp4", "mov", "m4v"].contains(ext), let item = try? store.importLocalVideo(from: url) {
                lastItem = item
            } else if let item = try? store.importLocalImage(from: url) {
                lastItem = item
            }
        }
        if let last = lastItem {
            selectedID = last.id
            engine.apply(last, to: selectedDisplayKey)
        }
    }

    private func pickAndImportHTML() {
        let panel = NSOpenPanel()
        panel.title = "Import Local HTML5 Wallpaper"
        panel.allowedContentTypes = [.html]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK else { return }

        var lastItem: WallpaperItem?
        for url in panel.urls {
            if let item = try? store.importLocalHTML(from: url) {
                lastItem = item
            }
        }
        if let last = lastItem {
            selectedID = last.id
            engine.apply(last, to: selectedDisplayKey)
        }
    }

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        var accepted = false
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                accepted = true
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { data, _ in
                    guard let urlData = data as? Data,
                          let url = URL(dataRepresentation: urlData, relativeTo: nil) else { return }
                    let ext = url.pathExtension.lowercased()
                    Task { @MainActor in
                        if ext == "gif", let item = try? store.importLocalGIF(from: url) {
                            selectedID = item.id
                            engine.apply(item, to: selectedDisplayKey)
                        } else if ["mp4", "mov", "m4v"].contains(ext), let item = try? store.importLocalVideo(from: url) {
                            selectedID = item.id
                            engine.apply(item, to: selectedDisplayKey)
                        } else if ["png", "jpg", "jpeg", "webp", "heic", "bmp", "tiff"].contains(ext), let item = try? store.importLocalImage(from: url) {
                            selectedID = item.id
                            engine.apply(item, to: selectedDisplayKey)
                        } else if ext == "html" || ext == "htm", let item = try? store.importLocalHTML(from: url) {
                            selectedID = item.id
                            engine.apply(item, to: selectedDisplayKey)
                        } else {
                            store.showToast("Unsupported file: .\(ext)")
                        }
                    }
                }
            }
        }
        return accepted
    }
}

import Foundation
import AppKit
import ImageIO

struct CommunityCatalog: Codable, Equatable {
    var version: Int = 1
    var updatedAt: String?
    var items: [CommunityWallpaper]
}

struct CommunityWallpaper: Identifiable, Codable, Equatable, Hashable {
    var id: String
    var title: String
    var author: String
    var description: String?
    var kind: WallpaperKind
    var url: String
    var thumbnailURL: String?
    var tags: [String]
    var width: Int?
    var height: Int?
    var frameCount: Int?
    var dateAdded: String?
    var ageRating: AgeRating = .everyone
    var dominantColors: [String] = []

    var isMature: Bool {
        if ageRating == .mature18 { return true }
        return tags.contains { ["18+", "nsfw", "r18", "r-18", "explicit"].contains($0.lowercased()) }
    }

    var fileExtension: String {
        let ext = (URL(string: url)?.pathExtension ?? "").lowercased()
        if !ext.isEmpty { return ext }
        switch kind {
        case .gif: return "gif"
        case .video: return "mp4"
        case .image: return "png"
        case .web: return "html"
        }
    }

    var resolutionLabel: String {
        if let w = width, let h = height {
            return "\(w)×\(h)"
        }
        return kind.label
    }

    enum CodingKeys: String, CodingKey {
        case id, title, author, description, kind, url, thumbnailURL, tags, width, height, frameCount, dateAdded, ageRating, dominantColors
    }

    init(
        id: String,
        title: String,
        author: String,
        description: String?,
        kind: WallpaperKind,
        url: String,
        thumbnailURL: String?,
        tags: [String],
        width: Int?,
        height: Int?,
        frameCount: Int?,
        dateAdded: String?,
        ageRating: AgeRating = .everyone,
        dominantColors: [String] = []
    ) {
        self.id = id
        self.title = title
        self.author = author
        self.description = description
        self.kind = kind
        self.url = url
        self.thumbnailURL = thumbnailURL
        self.tags = tags
        self.width = width
        self.height = height
        self.frameCount = frameCount
        self.dateAdded = dateAdded
        self.ageRating = ageRating
        self.dominantColors = dominantColors
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        title = try c.decode(String.self, forKey: .title)
        author = try c.decode(String.self, forKey: .author)
        description = try c.decodeIfPresent(String.self, forKey: .description)
        kind = try c.decode(WallpaperKind.self, forKey: .kind)
        url = try c.decode(String.self, forKey: .url)
        thumbnailURL = try c.decodeIfPresent(String.self, forKey: .thumbnailURL)
        tags = try c.decodeIfPresent([String].self, forKey: .tags) ?? []
        width = try c.decodeIfPresent(Int.self, forKey: .width)
        height = try c.decodeIfPresent(Int.self, forKey: .height)
        frameCount = try c.decodeIfPresent(Int.self, forKey: .frameCount)
        dateAdded = try c.decodeIfPresent(String.self, forKey: .dateAdded)
        let rawRating = try c.decodeIfPresent(String.self, forKey: .ageRating)
        ageRating = (rawRating == "18+" || rawRating == "mature18") ? .mature18 : .everyone
        dominantColors = try c.decodeIfPresent([String].self, forKey: .dominantColors) ?? []
    }
}

@MainActor
final class CommunityService: ObservableObject {
    @Published private(set) var items: [CommunityWallpaper] = []
    @Published private(set) var isLoading = false
    @Published private(set) var lastSynced: Date?
    @Published private(set) var errorMessage: String?
    @Published private(set) var installingIDs: Set<String> = []
    @Published private(set) var thumbnailVersion: Int = 0

    private let store: WallpaperStore
    private let cacheFileURL: URL
    private let thumbCache = NSCache<NSString, NSImage>()
    private var inFlightThumbs = Set<String>()

    init(store: WallpaperStore) {
        self.store = store
        self.cacheFileURL = store.appSupportURL.appendingPathComponent("community_catalog.json")
        self.thumbCache.countLimit = 48
        loadCachedCatalog()
    }

    private func loadCachedCatalog() {
        guard let data = try? Data(contentsOf: cacheFileURL),
              let catalog = try? JSONDecoder().decode(CommunityCatalog.self, from: data) else {
            return
        }
        items = catalog.items
    }

    func refresh() {
        guard !isLoading else { return }
        guard let url = URL.normalizedWebURL(from: store.settings.communityCatalogURL) else {
            errorMessage = "Invalid Community catalog URL."
            return
        }
        isLoading = true
        errorMessage = nil

        Task { @MainActor in
            defer { self.isLoading = false }
            do {
                var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
                req.setValue("KinetiDesk/1.0", forHTTPHeaderField: "User-Agent")
                let (data, response) = try await URLSession.shared.data(for: req)
                if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                    throw NSError(domain: "KinetiDeskCommunity", code: http.statusCode,
                                  userInfo: [NSLocalizedDescriptionKey: "Could not reach community catalog (HTTP \(http.statusCode))."])
                }
                let catalog = try JSONDecoder().decode(CommunityCatalog.self, from: data)
                self.items = catalog.items
                self.lastSynced = Date()
                try? data.write(to: self.cacheFileURL, options: .atomic)
            } catch {
                self.errorMessage = error.localizedDescription
            }
        }
    }

    func thumbnail(for item: CommunityWallpaper) -> NSImage? {
        let key = item.id as NSString
        if let cached = thumbCache.object(forKey: key) {
            return cached
        }
        let targetStr = item.thumbnailURL ?? item.url
        guard let url = URL(string: targetStr), !inFlightThumbs.contains(item.id) else {
            return nil
        }
        inFlightThumbs.insert(item.id)
        let itemID = item.id
        Task { @MainActor [weak self] in
            defer { self?.inFlightThumbs.remove(itemID) }
            let cg: CGImage? = await Task.detached(priority: .utility) {
                guard let (data, _) = try? await URLSession.shared.data(from: url),
                      let src = CGImageSourceCreateWithData(data as CFData, nil) else {
                    return nil
                }
                let opts: [CFString: Any] = [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceThumbnailMaxPixelSize: 480
                ]
                return CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary)
                    ?? CGImageSourceCreateImageAtIndex(src, 0, nil)
            }.value
            if let cg = cg, let self = self {
                let nsImg = NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
                self.thumbCache.setObject(nsImg, forKey: key)
                self.thumbnailVersion += 1
            }
        }
        return nil
    }

    func isInstalled(_ item: CommunityWallpaper) -> Bool {
        let tag = "community:\(item.id)"
        return store.items.contains(where: { $0.tags.contains(tag) })
    }

    func install(_ item: CommunityWallpaper, engine: WallpaperEngine, displayKey: String, applyImmediately: Bool) async -> WallpaperItem? {
        installingIDs.insert(item.id)
        defer { installingIDs.remove(item.id) }

        do {
            let localItem: WallpaperItem
            if item.kind == .gif {
                var imported = try await store.downloadAndImportGIF(from: item.url, title: item.title)
                imported.tags = Array(Set(imported.tags + item.tags + ["community", "community:\(item.id)"]))
                store.update(imported)
                localItem = imported
            } else {
                guard var added = store.addWebsite(urlString: item.url, title: item.title, interactive: true) else {
                    return nil
                }
                added.tags = Array(Set(added.tags + item.tags + ["community", "community:\(item.id)"]))
                store.update(added)
                localItem = added
            }
            if applyImmediately {
                engine.apply(localItem, to: displayKey)
            }
            store.showToast("Installed \"\(item.title)\" from Community")
            return localItem
        } catch {
            self.errorMessage = "Install failed: \(error.localizedDescription)"
            return nil
        }
    }

    // MARK: - Publishing

    func buildGitHubIssueURL(
        title: String,
        author: String,
        description: String,
        tags: [String],
        gifURLOrPlaceholder: String,
        ageRating: AgeRating = .everyone,
        pendingAdminReview: Bool = false,
        safetyReasons: [String] = [],
        dominantColors: [String] = [],
        mediaKind: WallpaperKind = .gif
    ) -> URL? {
        var components = URLComponents(string: "https://github.com/JoshTheD/Kinetidesk/issues/new")!
        let finalTags = ageRating == .mature18
            ? Array(Set(tags + ["18+"]))
            : tags
        let reviewNote = pendingAdminReview
            ? "Pending Admin Approval" + (safetyReasons.isEmpty ? "" : "\n\nSafety Check Notes:\n- " + safetyReasons.joined(separator: "\n- "))
            : "Standard Submission"
        let colorLine = dominantColors.isEmpty ? "Auto-detect" : dominantColors.joined(separator: ", ")
        let body = """
        ### Wallpaper Title
        \(title)

        ### Author
        \(author.isEmpty ? "Anonymous" : author)

        ### Media Type
        \(mediaKind.label)

        ### Age Rating
        \(ageRating.fullLabel)

        ### Dominant Colors
        \(colorLine)

        ### Review Status
        \(reviewNote)

        ### Tags
        \(finalTags.joined(separator: ", "))

        ### Description
        \(description.isEmpty ? "Shared from KinetiDesk Design Studio" : description)

        ### GIF File or Direct URL
        \(gifURLOrPlaceholder)
        """
        var labels = ["community-wallpaper"]
        if pendingAdminReview { labels.append("needs-admin-review") }
        if ageRating == .mature18 { labels.append("rating:18+") }
        components.queryItems = [
            URLQueryItem(name: "labels", value: labels.joined(separator: ",")),
            URLQueryItem(name: "title", value: "[Community] \(title)"),
            URLQueryItem(name: "body", value: body)
        ]
        return components.url
    }

    /// Direct upload to JoshTheD/Kinetidesk (or custom fork) via GitHub Contents API using a user-provided PAT.
    func publishDirectlyToGitHub(
        gifFileURL: URL,
        title: String,
        author: String,
        description: String,
        tags: [String],
        ageRating: AgeRating = .everyone,
        dominantColors: [String] = [],
        mediaKind: WallpaperKind = .gif,
        repo: String = "JoshTheD/Kinetidesk",
        token: String
    ) async throws -> CommunityWallpaper {
        let trimmedToken = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedToken.isEmpty else {
            throw NSError(domain: "KinetiDeskCommunity", code: 401,
                          userInfo: [NSLocalizedDescriptionKey: "Enter a GitHub token with repo scope."])
        }
        let fileData = try Data(contentsOf: gifFileURL)
        let ext = gifFileURL.pathExtension.isEmpty ? (mediaKind == .video ? "mp4" : (mediaKind == .image ? "png" : "gif")) : gifFileURL.pathExtension.lowercased()
        let slug = Self.slugify(title) + "-" + String(UUID().uuidString.prefix(6)).lowercased()
        let folder = ext == "gif" ? "community/gifs" : "community/media"
        let repoFilePath = "\(folder)/\(slug).\(ext)"
        let meta = ext == "gif" ? GIFDecoder.shared.metadata(for: gifFileURL) : nil
        let colors = dominantColors.isEmpty ? ColorPaletteExtractor.extract(from: gifFileURL) : dominantColors

        // 1. Upload media file to repository
        try await githubPutFile(
            repo: repo,
            path: repoFilePath,
            contentBase64: fileData.base64EncodedString(),
            message: "Add community wallpaper (\(ext.uppercased())): \(title)",
            token: trimmedToken,
            existingSHA: nil
        )

        // 2. Fetch existing community/catalog.json + SHA
        let catalogPath = "community/catalog.json"
        let (existingCatalog, sha) = try await githubGetCatalog(repo: repo, path: catalogPath, token: trimmedToken)

        let rawURL = "https://raw.githubusercontent.com/\(repo)/main/\(repoFilePath)"
        let iso = ISO8601DateFormatter().string(from: Date())
        let finalTags = ageRating == .mature18
            ? Array(Set(tags + ["18+"]))
            : tags
        let entry = CommunityWallpaper(
            id: slug,
            title: title,
            author: author.isEmpty ? "Community" : author,
            description: description.isEmpty ? nil : description,
            kind: mediaKind,
            url: rawURL,
            thumbnailURL: nil,
            tags: finalTags,
            width: meta?.width,
            height: meta?.height,
            frameCount: meta?.frameCount,
            dateAdded: iso,
            ageRating: ageRating,
            dominantColors: colors
        )

        var updated = existingCatalog
        updated.updatedAt = iso
        updated.items.insert(entry, at: 0)

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let catalogData = try encoder.encode(updated)

        try await githubPutFile(
            repo: repo,
            path: catalogPath,
            contentBase64: catalogData.base64EncodedString(),
            message: "Update community catalog: add \(title)",
            token: trimmedToken,
            existingSHA: sha
        )

        self.items = updated.items
        self.lastSynced = Date()
        try? catalogData.write(to: self.cacheFileURL, options: .atomic)
        store.showToast("Published \"\(title)\" to Community!")
        return entry
    }

    private func githubGetCatalog(repo: String, path: String, token: String) async throws -> (CommunityCatalog, String?) {
        let url = URL(string: "https://api.github.com/repos/\(repo)/contents/\(path)")!
        var req = URLRequest(url: url, timeoutInterval: 20)
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let (data, resp) = try await URLSession.shared.data(for: req)
        if let http = resp as? HTTPURLResponse, http.statusCode == 404 {
            return (CommunityCatalog(version: 1, updatedAt: nil, items: []), nil)
        }
        guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let contentB64 = json["content"] as? String else {
            throw NSError(domain: "KinetiDeskCommunity", code: 500,
                          userInfo: [NSLocalizedDescriptionKey: "Failed to load existing community catalog."])
        }
        let cleaned = contentB64.replacingOccurrences(of: "\n", with: "")
        let decoded = Data(base64Encoded: cleaned) ?? Data()
        let catalog = (try? JSONDecoder().decode(CommunityCatalog.self, from: decoded))
            ?? CommunityCatalog(version: 1, updatedAt: nil, items: [])
        return (catalog, json["sha"] as? String)
    }

    private func githubPutFile(repo: String, path: String, contentBase64: String, message: String, token: String, existingSHA: String?) async throws {
        let url = URL(string: "https://api.github.com/repos/\(repo)/contents/\(path)")!
        var req = URLRequest(url: url, timeoutInterval: 60)
        req.httpMethod = "PUT"
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")

        var body: [String: Any] = [
            "message": message,
            "content": contentBase64,
            "branch": "main"
        ]
        if let sha = existingSHA {
            body["sha"] = sha
        }
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (_, resp) = try await URLSession.shared.data(for: req)
        guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            let code = (resp as? HTTPURLResponse)?.statusCode ?? -1
            throw NSError(domain: "KinetiDeskCommunity", code: code,
                          userInfo: [NSLocalizedDescriptionKey: "GitHub upload failed (HTTP \(code)). Check token permissions."])
        }
    }

    private static func slugify(_ input: String) -> String {
        let lower = input.lowercased()
        let allowed = lower.map { c -> Character in
            if c.isLetter || c.isNumber { return c }
            return "-"
        }
        let collapsed = String(allowed).replacingOccurrences(of: "-+", with: "-", options: .regularExpression)
        let trimmed = collapsed.trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        return trimmed.isEmpty ? "wallpaper" : String(trimmed.prefix(36))
    }
}

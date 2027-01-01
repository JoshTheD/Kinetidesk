import Foundation
import AppKit
import ImageIO
import AVFoundation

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
    var fileSizeBytes: Int64?
    var dateAdded: String?
    var ageRating: AgeRating = .everyone
    var dominantColors: [String] = []
    var status: String?
    var moderationReasons: [String]?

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
        case id, title, author, description, kind, url, thumbnailURL, tags, width, height, frameCount, fileSizeBytes, dateAdded, ageRating, dominantColors, status, moderationReasons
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
        fileSizeBytes: Int64? = nil,
        dateAdded: String?,
        ageRating: AgeRating = .everyone,
        dominantColors: [String] = [],
        status: String? = nil,
        moderationReasons: [String]? = nil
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
        self.fileSizeBytes = fileSizeBytes
        self.dateAdded = dateAdded
        self.ageRating = ageRating
        self.dominantColors = dominantColors
        self.status = status
        self.moderationReasons = moderationReasons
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
        fileSizeBytes = try c.decodeIfPresent(Int64.self, forKey: .fileSizeBytes)
        dateAdded = try c.decodeIfPresent(String.self, forKey: .dateAdded)
        let rawRating = try c.decodeIfPresent(String.self, forKey: .ageRating)
        ageRating = (rawRating == "18+" || rawRating == "mature18") ? .mature18 : .everyone
        dominantColors = try c.decodeIfPresent([String].self, forKey: .dominantColors) ?? []
        status = try c.decodeIfPresent(String.self, forKey: .status)
        moderationReasons = try c.decodeIfPresent([String].self, forKey: .moderationReasons)
    }
}

struct CommunityUploadResponse: Codable {
    var ok: Bool
    var status: String?
    var item: CommunityWallpaper?
    var error: String?
}

struct CommunityHealthResponse: Codable {
    var ok: Bool
    var service: String?
    var maxUploadMB: Int?
}

struct CommunityPendingResponse: Codable {
    var ok: Bool
    var items: [CommunityWallpaper]?
    var error: String?
}

private final class UploadProgressDelegate: NSObject, URLSessionTaskDelegate {
    let onProgress: (Double) -> Void
    init(onProgress: @escaping (Double) -> Void) {
        self.onProgress = onProgress
    }
    func urlSession(_ session: URLSession, task: URLSessionTask, didSendBodyData bytesSent: Int64, totalBytesSent: Int64, totalBytesExpectedToSend: Int64) {
        guard totalBytesExpectedToSend > 0 else { return }
        let ratio = min(1.0, max(0.0, Double(totalBytesSent) / Double(totalBytesExpectedToSend)))
        DispatchQueue.main.async { self.onProgress(ratio) }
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
    @Published private(set) var isUploading = false
    @Published private(set) var uploadProgress: Double = 0
    @Published private(set) var usingDirectAPI = false

    private let store: WallpaperStore
    private let cacheFileURL: URL
    private let thumbCache = NSCache<NSString, NSImage>()
    private var inFlightThumbs = Set<String>()

    var normalizedAPIBaseURL: String {
        store.settings.communityAPIBaseURL
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    }

    var isDirectAPIConfigured: Bool {
        !normalizedAPIBaseURL.isEmpty && URL.normalizedWebURL(from: normalizedAPIBaseURL) != nil
    }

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

    private func activeCatalogURL() -> URL? {
        if isDirectAPIConfigured {
            return URL.normalizedWebURL(from: "\(normalizedAPIBaseURL)/api/catalog")
        }
        return URL.normalizedWebURL(from: store.settings.communityCatalogURL)
    }

    func refresh() {
        guard !isLoading else { return }
        guard let url = activeCatalogURL() else {
            errorMessage = "Invalid Community catalog URL."
            return
        }
        isLoading = true
        errorMessage = nil
        usingDirectAPI = isDirectAPIConfigured

        Task { @MainActor in
            defer { self.isLoading = false }
            do {
                var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
                req.setValue("KinetiDesk/1.5", forHTTPHeaderField: "User-Agent")
                let (data, response) = try await URLSession.shared.data(for: req)
                if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                    throw NSError(domain: "KinetiDeskCommunity", code: http.statusCode,
                                  userInfo: [NSLocalizedDescriptionKey: "Could not reach community server (HTTP \(http.statusCode))."])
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

    func checkHealth(baseURLOverride: String? = nil) async throws -> CommunityHealthResponse {
        let base = (baseURLOverride ?? normalizedAPIBaseURL)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let url = URL.normalizedWebURL(from: "\(base)/api/health") else {
            throw NSError(domain: "KinetiDeskCommunity", code: 400,
                          userInfo: [NSLocalizedDescriptionKey: "Enter a valid https:// Worker URL."])
        }
        let (data, resp) = try await URLSession.shared.data(from: url)
        guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            let code = (resp as? HTTPURLResponse)?.statusCode ?? -1
            throw NSError(domain: "KinetiDeskCommunity", code: code,
                          userInfo: [NSLocalizedDescriptionKey: "Health check failed (HTTP \(code))."])
        }
        return try JSONDecoder().decode(CommunityHealthResponse.self, from: data)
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
        let isVideoNoThumb = (item.kind == .video && item.thumbnailURL == nil)
        Task { @MainActor [weak self] in
            defer { self?.inFlightThumbs.remove(itemID) }
            let cg: CGImage? = await Task.detached(priority: .utility) {
                if isVideoNoThumb {
                    let asset = AVURLAsset(url: url)
                    let gen = AVAssetImageGenerator(asset: asset)
                    gen.appliesPreferredTrackTransform = true
                    gen.maximumSize = CGSize(width: 480, height: 300)
                    return try? gen.copyCGImage(at: CMTime(seconds: 0.5, preferredTimescale: 600), actualTime: nil)
                }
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
                if !item.dominantColors.isEmpty { imported.dominantColors = item.dominantColors }
                store.update(imported)
                localItem = imported
            } else if item.kind == .video || item.kind == .image {
                guard let remoteURL = URL(string: item.url) else { return nil }
                let (tmpURL, response) = try await URLSession.shared.download(from: remoteURL)
                if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                    throw NSError(domain: "KinetiDeskCommunity", code: http.statusCode,
                                  userInfo: [NSLocalizedDescriptionKey: "Download failed (HTTP \(http.statusCode))."])
                }
                let ext = item.fileExtension
                let stagedURL = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).\(ext)")
                try? FileManager.default.removeItem(at: stagedURL)
                try FileManager.default.moveItem(at: tmpURL, to: stagedURL)
                defer { try? FileManager.default.removeItem(at: stagedURL) }

                var imported = item.kind == .video
                    ? try store.importLocalVideo(from: stagedURL, customTitle: item.title)
                    : try store.importLocalImage(from: stagedURL, customTitle: item.title)
                imported.tags = Array(Set(imported.tags + item.tags + ["community", "community:\(item.id)"]))
                if !item.dominantColors.isEmpty { imported.dominantColors = item.dominantColors }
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

    // MARK: - Direct In-App Upload (Cloudflare Worker + R2 + D1)

    func uploadDirect(
        fileURL: URL?,
        directURL: String?,
        title: String,
        author: String,
        description: String,
        tags: [String],
        ageRating: AgeRating,
        dominantColors: [String],
        width: Int?,
        height: Int?,
        frameCount: Int?,
        requestApproval: Bool,
        safetyReasons: [String]
    ) async throws -> CommunityUploadResponse {
        guard isDirectAPIConfigured, let endpoint = URL(string: "\(normalizedAPIBaseURL)/api/upload") else {
            throw NSError(domain: "KinetiDeskCommunity", code: 400,
                          userInfo: [NSLocalizedDescriptionKey: "Community server URL is not configured yet. Open Settings → Updates & Community to connect your Worker URL."])
        }

        isUploading = true
        uploadProgress = 0.02
        defer {
            isUploading = false
            uploadProgress = 0
        }

        let boundary = "KinetiDesk-\(UUID().uuidString)"
        let tempBodyURL = FileManager.default.temporaryDirectory.appendingPathComponent("dw-upload-\(UUID().uuidString).multipart")
        FileManager.default.createFile(atPath: tempBodyURL.path, contents: nil)
        defer { try? FileManager.default.removeItem(at: tempBodyURL) }

        let handle = try FileHandle(forWritingTo: tempBodyURL)
        defer { try? handle.close() }

        func appendTextField(_ name: String, _ value: String) {
            let chunk = "--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n"
            handle.write(Data(chunk.utf8))
        }

        let finalTags = ageRating == .mature18 ? Array(Set(tags + ["18+"])) : tags
        appendTextField("title", title)
        appendTextField("author", author.isEmpty ? "Community" : author)
        appendTextField("description", description)
        appendTextField("tags", finalTags.joined(separator: ","))
        appendTextField("ageRating", ageRating == .mature18 ? "18+" : "everyone")
        appendTextField("requestApproval", requestApproval ? "1" : "0")
        if let colorsData = try? JSONEncoder().encode(dominantColors), let s = String(data: colorsData, encoding: .utf8) {
            appendTextField("dominantColors", s)
        }
        if let reasonsData = try? JSONEncoder().encode(safetyReasons), let s = String(data: reasonsData, encoding: .utf8) {
            appendTextField("safetyReasons", s)
        }
        if let w = width { appendTextField("width", "\(w)") }
        if let h = height { appendTextField("height", "\(h)") }
        if let f = frameCount { appendTextField("frameCount", "\(f)") }

        if let fileURL = fileURL {
            let accessed = fileURL.startAccessingSecurityScopedResource()
            defer { if accessed { fileURL.stopAccessingSecurityScopedResource() } }
            let ext = fileURL.pathExtension.lowercased()
            let mime = Self.mimeType(for: ext)
            let safeName = fileURL.lastPathComponent.replacingOccurrences(of: "\"", with: "_")
            let header = "--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"\(safeName)\"\r\nContent-Type: \(mime)\r\n\r\n"
            handle.write(Data(header.utf8))

            // Stream file in 1 MB chunks so 50–100 MB MP4s never spike RAM
            let reader = try FileHandle(forReadingFrom: fileURL)
            defer { try? reader.close() }
            while let chunk = try reader.read(upToCount: 1024 * 1024), !chunk.isEmpty {
                handle.write(chunk)
            }
            handle.write(Data("\r\n".utf8))
        } else if let directURL = directURL?.trimmingCharacters(in: .whitespacesAndNewlines), !directURL.isEmpty {
            appendTextField("directURL", directURL)
        } else {
            throw NSError(domain: "KinetiDeskCommunity", code: 400,
                          userInfo: [NSLocalizedDescriptionKey: "Choose a file or enter a direct media URL."])
        }

        handle.write(Data("--\(boundary)--\r\n".utf8))
        try handle.close()

        var req = URLRequest(url: endpoint, timeoutInterval: 300)
        req.httpMethod = "POST"
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

        let delegate = UploadProgressDelegate { [weak self] ratio in
            Task { @MainActor in self?.uploadProgress = ratio }
        }
        let session = URLSession(configuration: .default, delegate: delegate, delegateQueue: nil)
        let (data, resp) = try await session.upload(for: req, fromFile: tempBodyURL)
        session.finishTasksAndInvalidate()

        let decoded = try? JSONDecoder().decode(CommunityUploadResponse.self, from: data)
        if let http = resp as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw NSError(domain: "KinetiDeskCommunity", code: http.statusCode,
                          userInfo: [NSLocalizedDescriptionKey: decoded?.error ?? "Upload failed (HTTP \(http.statusCode))."])
        }
        guard let result = decoded, result.ok else {
            throw NSError(domain: "KinetiDeskCommunity", code: 500,
                          userInfo: [NSLocalizedDescriptionKey: decoded?.error ?? "Unexpected response from community server."])
        }
        if result.status == "approved", let newItem = result.item {
            items.insert(newItem, at: 0)
            lastSynced = Date()
            store.showToast("Published \"\(newItem.title)\" live!")
        } else {
            store.showToast("Submitted for admin review!")
        }
        return result
    }

    // MARK: - In-App Admin Approval Queue

    func fetchPendingQueue(adminKey: String) async throws -> [CommunityWallpaper] {
        guard isDirectAPIConfigured, let url = URL(string: "\(normalizedAPIBaseURL)/api/admin/pending") else {
            throw NSError(domain: "KinetiDeskCommunity", code: 400,
                          userInfo: [NSLocalizedDescriptionKey: "Configure your Community API URL in Settings first."])
        }
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        req.setValue(adminKey.trimmingCharacters(in: .whitespacesAndNewlines), forHTTPHeaderField: "X-Admin-Key")
        let (data, resp) = try await URLSession.shared.data(for: req)
        let decoded = try? JSONDecoder().decode(CommunityPendingResponse.self, from: data)
        guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode), decoded?.ok == true else {
            throw NSError(domain: "KinetiDeskCommunity", code: (resp as? HTTPURLResponse)?.statusCode ?? 401,
                          userInfo: [NSLocalizedDescriptionKey: decoded?.error ?? "Invalid admin key or server error."])
        }
        return decoded?.items ?? []
    }

    func moderateItem(id: String, action: String, adminKey: String) async throws {
        guard isDirectAPIConfigured, let url = URL(string: "\(normalizedAPIBaseURL)/api/admin/moderate") else {
            throw NSError(domain: "KinetiDeskCommunity", code: 400,
                          userInfo: [NSLocalizedDescriptionKey: "Configure your Community API URL in Settings first."])
        }
        var req = URLRequest(url: url, timeoutInterval: 20)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(adminKey.trimmingCharacters(in: .whitespacesAndNewlines), forHTTPHeaderField: "X-Admin-Key")
        req.httpBody = try JSONSerialization.data(withJSONObject: ["id": id, "action": action])
        let (data, resp) = try await URLSession.shared.data(for: req)
        guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            let msg = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["error"] as? String
            throw NSError(domain: "KinetiDeskCommunity", code: (resp as? HTTPURLResponse)?.statusCode ?? 500,
                          userInfo: [NSLocalizedDescriptionKey: msg ?? "Moderation action failed."])
        }
        if action != "reject" {
            refresh()
        }
    }

    // MARK: - Legacy Helpers (kept for unit test backwards compatibility)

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
        let finalTags = ageRating == .mature18 ? Array(Set(tags + ["18+"])) : tags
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

    private static func mimeType(for ext: String) -> String {
        switch ext {
        case "gif": return "image/gif"
        case "mp4": return "video/mp4"
        case "mov": return "video/quicktime"
        case "m4v": return "video/x-m4v"
        case "webm": return "video/webm"
        case "png": return "image/png"
        case "jpg", "jpeg": return "image/jpeg"
        case "webp": return "image/webp"
        case "heic": return "image/heic"
        default: return "application/octet-stream"
        }
    }
}

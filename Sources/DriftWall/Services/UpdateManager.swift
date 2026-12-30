import Foundation
import AppKit

struct GitHubReleaseInfo: Equatable {
    let tagName: String
    let version: String
    let title: String
    let notes: String
    let htmlURL: URL
    let downloadURL: URL?
    let assetName: String?
    let assetSizeBytes: Int64?
    let publishedAt: String?
}

@MainActor
final class UpdateManager: ObservableObject {
    @Published private(set) var isChecking = false
    @Published private(set) var isDownloading = false
    @Published private(set) var downloadProgress: Double = 0
    @Published private(set) var availableUpdate: GitHubReleaseInfo?
    @Published private(set) var statusMessage: String?
    @Published private(set) var errorMessage: String?
    @Published private(set) var lastChecked: Date?
    @Published var showingUpdateSheet = false

    let repoOwner = "JoshTheD"
    let repoName = "driftwall"

    private let store: WallpaperStore
    private var periodicTimer: Timer?

    init(store: WallpaperStore, autoSchedule: Bool = true) {
        self.store = store
        if autoSchedule {
            scheduleAutoChecks()
        }
    }

    deinit {
        periodicTimer?.invalidate()
    }

    var currentVersion: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.0.1"
    }

    private func scheduleAutoChecks() {
        guard store.settings.autoCheckUpdates else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.5) { [weak self] in
            guard let self = self, self.store.settings.autoCheckUpdates else { return }
            self.checkForUpdates(userInitiated: false)
        }
        let timer = Timer(timeInterval: 6 * 3600, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self = self, self.store.settings.autoCheckUpdates else { return }
                self.checkForUpdates(userInitiated: false)
            }
        }
        timer.tolerance = 300
        periodicTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    // MARK: - Semver Comparison

    static func normalizeVersion(_ raw: String) -> String {
        var v = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if v.hasPrefix("v") || v.hasPrefix("V") {
            v.removeFirst()
        }
        if let dashIdx = v.firstIndex(of: "-") {
            v = String(v[..<dashIdx])
        }
        return v
    }

    static func isVersion(_ candidate: String, newerThan current: String) -> Bool {
        let a = normalizeVersion(candidate).split(separator: ".").map { Int($0) ?? 0 }
        let b = normalizeVersion(current).split(separator: ".").map { Int($0) ?? 0 }
        let maxLen = max(a.count, b.count)
        for i in 0..<maxLen {
            let av = i < a.count ? a[i] : 0
            let bv = i < b.count ? b[i] : 0
            if av != bv { return av > bv }
        }
        return false
    }

    // MARK: - Check GitHub Releases

    func checkForUpdates(userInitiated: Bool) {
        guard !isChecking else { return }
        isChecking = true
        errorMessage = nil
        if userInitiated {
            statusMessage = "Checking GitHub for updates…"
        }

        Task { @MainActor in
            defer {
                self.isChecking = false
                self.lastChecked = Date()
            }
            guard let apiURL = URL(string: "https://api.github.com/repos/\(repoOwner)/\(repoName)/releases/latest") else {
                self.errorMessage = "Invalid update URL."
                return
            }
            var request = URLRequest(url: apiURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
            request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            request.setValue("DriftWall/\(currentVersion)", forHTTPHeaderField: "User-Agent")

            do {
                let (data, response) = try await URLSession.shared.data(for: request)
                if let http = response as? HTTPURLResponse, http.statusCode == 404 {
                    self.statusMessage = userInitiated ? "No releases published yet." : nil
                    return
                }
                if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                    throw NSError(domain: "DriftWallUpdate", code: http.statusCode,
                                  userInfo: [NSLocalizedDescriptionKey: "GitHub returned HTTP \(http.statusCode)."])
                }
                guard let info = Self.parseReleaseJSON(data) else {
                    throw NSError(domain: "DriftWallUpdate", code: -1,
                                  userInfo: [NSLocalizedDescriptionKey: "Could not parse release info."])
                }

                if Self.isVersion(info.version, newerThan: currentVersion) {
                    self.availableUpdate = info
                    let skipped = (self.store.settings.skippedUpdateVersion == info.version)
                    self.statusMessage = "Update v\(info.version) available!"
                    if userInitiated || !skipped {
                        if userInitiated {
                            self.showingUpdateSheet = true
                        }
                    }
                } else {
                    self.availableUpdate = nil
                    self.statusMessage = userInitiated ? "You're up to date (v\(currentVersion))." : nil
                }
            } catch {
                if userInitiated {
                    self.errorMessage = error.localizedDescription
                    self.statusMessage = nil
                }
            }
        }
    }

    static func parseReleaseJSON(_ data: Data) -> GitHubReleaseInfo? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = json["tag_name"] as? String,
              let htmlStr = json["html_url"] as? String,
              let htmlURL = URL(string: htmlStr) else {
            return nil
        }

        let name = (json["name"] as? String) ?? tag
        let body = (json["body"] as? String) ?? ""
        let published = json["published_at"] as? String
        let assets = json["assets"] as? [[String: Any]] ?? []

        // Prefer macOS arm64 zip asset
        let chosen = assets.first(where: {
            let n = ($0["name"] as? String ?? "").lowercased()
            return n.hasSuffix(".zip") && (n.contains("macos") || n.contains("arm64") || n.contains("driftwall"))
        }) ?? assets.first(where: {
            ($0["name"] as? String ?? "").lowercased().hasSuffix(".zip")
        })

        let dlURL = (chosen?["browser_download_url"] as? String).flatMap { URL(string: $0) }
        let assetName = chosen?["name"] as? String
        let assetSize = (chosen?["size"] as? NSNumber)?.int64Value

        return GitHubReleaseInfo(
            tagName: tag,
            version: normalizeVersion(tag),
            title: name,
            notes: body,
            htmlURL: htmlURL,
            downloadURL: dlURL,
            assetName: assetName,
            assetSizeBytes: assetSize,
            publishedAt: published
        )
    }

    func skipAvailableUpdate() {
        guard let info = availableUpdate else { return }
        store.settings.skippedUpdateVersion = info.version
        store.saveSettings()
        showingUpdateSheet = false
    }

    // MARK: - Download, Verify & Self-Install

    func downloadAndInstall(_ release: GitHubReleaseInfo) {
        guard let downloadURL = release.downloadURL else {
            NSWorkspace.shared.open(release.htmlURL)
            return
        }
        guard !isDownloading else { return }
        isDownloading = true
        downloadProgress = 0
        errorMessage = nil
        statusMessage = "Downloading v\(release.version)…"

        Task { @MainActor [weak self] in
            guard let self = self else { return }
            do {
                let delegate = DownloadProgressDelegate { [weak self] pct in
                    Task { @MainActor in
                        self?.downloadProgress = pct
                    }
                }
                let session = URLSession(configuration: .default, delegate: delegate, delegateQueue: nil)
                let (tempZip, response) = try await session.download(from: downloadURL)
                session.finishTasksAndInvalidate()

                if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                    throw NSError(domain: "DriftWallUpdate", code: http.statusCode,
                                  userInfo: [NSLocalizedDescriptionKey: "Download failed (HTTP \(http.statusCode))."])
                }

                statusMessage = "Extracting & verifying…"
                let fm = FileManager.default
                let stagingDir = fm.temporaryDirectory.appendingPathComponent("DriftWallUpdate-\(UUID().uuidString)", isDirectory: true)
                try fm.createDirectory(at: stagingDir, withIntermediateDirectories: true)

                let zipDest = stagingDir.appendingPathComponent("update.zip")
                try fm.moveItem(at: tempZip, to: zipDest)

                let unzip = Process()
                unzip.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
                unzip.arguments = ["-x", "-k", zipDest.path, stagingDir.path]
                try unzip.run()
                unzip.waitUntilExit()
                guard unzip.terminationStatus == 0 else {
                    throw NSError(domain: "DriftWallUpdate", code: -2,
                                  userInfo: [NSLocalizedDescriptionKey: "Failed to unzip update archive."])
                }

                guard let newAppURL = Self.findAppBundle(in: stagingDir) else {
                    throw NSError(domain: "DriftWallUpdate", code: -3,
                                  userInfo: [NSLocalizedDescriptionKey: "No DriftWall.app found inside release zip."])
                }

                // Verify extracted signature integrity before replacing current app
                let verify = Process()
                verify.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
                verify.arguments = ["--verify", "--deep", "--strict", newAppURL.path]
                try verify.run()
                verify.waitUntilExit()
                guard verify.terminationStatus == 0 else {
                    throw NSError(domain: "DriftWallUpdate", code: -4,
                                  userInfo: [NSLocalizedDescriptionKey: "Update signature verification failed."])
                }

                statusMessage = "Installing v\(release.version) & relaunching…"
                let targetAppURL = Bundle.main.bundleURL
                let pid = ProcessInfo.processInfo.processIdentifier

                // Detached updater waits for exit, replaces bundle safely with rollback, clears quarantine, relaunches.
                let script = """
                #!/bin/sh
                PID=\(pid)
                SRC='\(Self.shellEscape(newAppURL.path))'
                DST='\(Self.shellEscape(targetAppURL.path))'
                BAK="${DST}.bak"
                STAGE='\(Self.shellEscape(stagingDir.path))'

                while kill -0 "$PID" 2>/dev/null; do
                    sleep 0.2
                done

                rm -rf "$BAK"
                if [ -d "$DST" ]; then
                    mv "$DST" "$BAK" || exit 1
                fi
                if mv "$SRC" "$DST"; then
                    rm -rf "$BAK"
                    xattr -cr "$DST" 2>/dev/null || true
                    open "$DST"
                else
                    [ -d "$BAK" ] && mv "$BAK" "$DST"
                fi
                rm -rf "$STAGE"
                """

                let scriptURL = stagingDir.appendingPathComponent("install_update.sh")
                try script.write(to: scriptURL, atomically: true, encoding: .utf8)
                try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptURL.path)

                let launcher = Process()
                launcher.executableURL = URL(fileURLWithPath: "/bin/sh")
                launcher.arguments = [scriptURL.path]
                try launcher.run()

                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                    NSApp.terminate(nil)
                }
            } catch {
                self.errorMessage = error.localizedDescription
                self.statusMessage = nil
                self.isDownloading = false
            }
        }
    }

    private static func findAppBundle(in dir: URL) -> URL? {
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(at: dir, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) else {
            return nil
        }
        for case let url as URL in enumerator {
            if url.pathExtension == "app" && url.lastPathComponent == "DriftWall.app" {
                let exec = url.appendingPathComponent("Contents/MacOS/DriftWall")
                if fm.fileExists(atPath: exec.path) {
                    return url
                }
            }
        }
        return nil
    }

    private static func shellEscape(_ path: String) -> String {
        path.replacingOccurrences(of: "'", with: "'\"'\"'")
    }
}

private final class DownloadProgressDelegate: NSObject, URLSessionDownloadDelegate {
    let onProgress: (Double) -> Void

    init(onProgress: @escaping (Double) -> Void) {
        self.onProgress = onProgress
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        onProgress(1.0)
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        guard totalBytesExpectedToWrite > 0 else { return }
        onProgress(min(1.0, Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)))
    }
}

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
    @Published private(set) var downloadedBytes: Int64 = 0
    @Published private(set) var totalBytes: Int64 = 0
    @Published private(set) var availableUpdate: GitHubReleaseInfo?
    @Published private(set) var statusMessage: String?
    @Published private(set) var errorMessage: String?
    @Published private(set) var lastChecked: Date?
    @Published var showingUpdateSheet = false

    let repoOwner = "JoshTheD"
    let repoName = "Kinetidesk"

    private let store: WallpaperStore
    private var periodicTimer: Timer?
    private var activeDownloader: UpdateDownloader?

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
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.3.2"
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

        Task { @MainActor [weak self] in
            guard let self = self else { return }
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
            request.setValue("KinetiDesk/\(currentVersion)", forHTTPHeaderField: "User-Agent")

            do {
                let (data, response) = try await URLSession.shared.data(for: request)
                if let http = response as? HTTPURLResponse, http.statusCode == 404 {
                    self.statusMessage = userInitiated ? "No releases published yet." : nil
                    return
                }
                if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                    throw NSError(domain: "KinetiDeskUpdate", code: http.statusCode,
                                  userInfo: [NSLocalizedDescriptionKey: "GitHub returned HTTP \(http.statusCode)."])
                }
                guard let info = Self.parseReleaseJSON(data) else {
                    throw NSError(domain: "KinetiDeskUpdate", code: -1,
                                  userInfo: [NSLocalizedDescriptionKey: "Could not parse release info."])
                }

                if Self.isVersion(info.version, newerThan: currentVersion) {
                    self.availableUpdate = info
                    self.statusMessage = "Update v\(info.version) available!"
                    if userInitiated {
                        self.showingUpdateSheet = true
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

        let chosen = assets.first(where: {
            let n = ($0["name"] as? String ?? "").lowercased()
            return n.hasSuffix(".zip") && (n.contains("macos") || n.contains("arm64") || n.contains("kinetidesk") || n.contains("driftwall"))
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

    func cancelDownload() {
        activeDownloader?.cancel()
        activeDownloader = nil
        isDownloading = false
        downloadProgress = 0
        downloadedBytes = 0
        statusMessage = "Download cancelled."
    }

    // MARK: - Download, Verify & Self-Install

    func downloadAndInstall(_ release: GitHubReleaseInfo) {
        guard let downloadURL = release.downloadURL else {
            NSWorkspace.shared.open(release.htmlURL)
            return
        }
        guard !isDownloading else { return }

        let fm = FileManager.default
        let stagingDir = fm.temporaryDirectory.appendingPathComponent("KinetiDeskUpdate-\(UUID().uuidString)", isDirectory: true)
        try? fm.createDirectory(at: stagingDir, withIntermediateDirectories: true)
        let zipDest = stagingDir.appendingPathComponent("update.zip")

        isDownloading = true
        downloadProgress = 0
        downloadedBytes = 0
        totalBytes = release.assetSizeBytes ?? 0
        errorMessage = nil
        statusMessage = "Downloading v\(release.version)…"

        let downloader = UpdateDownloader(
            url: downloadURL,
            destinationURL: zipDest,
            expectedBytes: release.assetSizeBytes ?? 0,
            userAgent: "KinetiDesk/\(currentVersion)",
            onProgress: { [weak self] written, expected in
                Task { @MainActor in
                    guard let self = self, self.isDownloading else { return }
                    self.downloadedBytes = written
                    if expected > 0 {
                        self.totalBytes = expected
                        self.downloadProgress = min(1.0, max(0.0, Double(written) / Double(expected)))
                    }
                }
            },
            onComplete: { [weak self] result in
                Task { @MainActor in
                    guard let self = self else { return }
                    self.activeDownloader = nil
                    switch result {
                    case .failure(let error):
                        try? FileManager.default.removeItem(at: stagingDir)
                        self.isDownloading = false
                        if (error as NSError).code != NSURLErrorCancelled {
                            self.errorMessage = error.localizedDescription
                            self.statusMessage = nil
                        }
                    case .success(let localZip):
                        self.downloadProgress = 1.0
                        self.statusMessage = "Extracting & verifying…"
                        self.extractVerifyAndInstall(zipURL: localZip, stagingDir: stagingDir, version: release.version)
                    }
                }
            }
        )
        activeDownloader = downloader
        downloader.start()
    }

    /// Resolves a writable destination `.app` path for self-update.
    /// When macOS launches a quarantined app from Downloads via App Translocation
    /// (`/private/var/folders/.../T/AppTranslocation/<UUID>/d/KinetiDesk.app`),
    /// that mount is read-only — redirect cleanly to `/Applications/KinetiDesk.app`
    /// (or `~/Applications/KinetiDesk.app` if `/Applications` is not writable).
    nonisolated static func resolveInstallTarget(currentBundleURL: URL, fileManager: FileManager = .default) -> (targetURL: URL, wasRelocated: Bool) {
        let path = currentBundleURL.path
        let parentURL = currentBundleURL.deletingLastPathComponent()
        let isTranslocated = path.contains("/AppTranslocation/")
        let isWritableParent = fileManager.isWritableFile(atPath: parentURL.path)

        if !isTranslocated && isWritableParent {
            return (currentBundleURL, false)
        }

        let systemApps = URL(fileURLWithPath: "/Applications", isDirectory: true)
        if fileManager.isWritableFile(atPath: systemApps.path) {
            return (systemApps.appendingPathComponent("KinetiDesk.app", isDirectory: true), true)
        }

        let userApps = fileManager.homeDirectoryForCurrentUser.appendingPathComponent("Applications", isDirectory: true)
        try? fileManager.createDirectory(at: userApps, withIntermediateDirectories: true)
        return (userApps.appendingPathComponent("KinetiDesk.app", isDirectory: true), true)
    }

    private func extractVerifyAndInstall(zipURL: URL, stagingDir: URL, version: String) {
        let currentBundleURL = Bundle.main.bundleURL
        let resolution = Self.resolveInstallTarget(currentBundleURL: currentBundleURL)
        let targetAppURL = resolution.targetURL
        let wasRelocated = resolution.wasRelocated
        let pid = ProcessInfo.processInfo.processIdentifier

        Task.detached(priority: .userInitiated) {
            do {
                let logDir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
                    .appendingPathComponent("KinetiDesk", isDirectory: true)
                if let logDir = logDir {
                    try? FileManager.default.createDirectory(at: logDir, withIntermediateDirectories: true)
                }
                let logURL = logDir?.appendingPathComponent("update.log")
                    ?? FileManager.default.temporaryDirectory.appendingPathComponent("kinetidesk-update.log")

                let unzip = Process()
                let unzipErr = Pipe()
                unzip.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
                unzip.arguments = ["-x", "-k", zipURL.path, stagingDir.path]
                unzip.standardError = unzipErr
                try unzip.run()
                unzip.waitUntilExit()
                guard unzip.terminationStatus == 0 else {
                    let msg = String(data: unzipErr.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
                    throw NSError(domain: "KinetiDeskUpdate", code: -2,
                                  userInfo: [NSLocalizedDescriptionKey: "Failed to unzip update archive. \(msg.trimmingCharacters(in: .whitespacesAndNewlines))"])
                }

                guard let newAppURL = Self.findAppBundle(in: stagingDir) else {
                    throw NSError(domain: "KinetiDeskUpdate", code: -3,
                                  userInfo: [NSLocalizedDescriptionKey: "No KinetiDesk.app found inside release zip."])
                }

                let verify = Process()
                let verifyErr = Pipe()
                verify.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
                verify.arguments = ["--verify", "--deep", "--strict", newAppURL.path]
                verify.standardError = verifyErr
                try verify.run()
                verify.waitUntilExit()
                guard verify.terminationStatus == 0 else {
                    let msg = String(data: verifyErr.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
                    throw NSError(domain: "KinetiDeskUpdate", code: -4,
                                  userInfo: [NSLocalizedDescriptionKey: "Update signature verification failed. \(msg.trimmingCharacters(in: .whitespacesAndNewlines))"])
                }

                // Safely handles cross-volume installs (ditto instead of mv), bounded PID wait,
                // rollback backup, quarantine clearing, detailed logging, and forced relaunch.
                let script = """
                #!/bin/sh
                LOG='\(Self.shellEscape(logURL.path))'
                exec >>"$LOG" 2>&1
                echo "=== KinetiDesk update to v\(Self.shellEscape(version)) at $(date) ==="
                echo "Current bundle: \(Self.shellEscape(currentBundleURL.path)) (relocated=\(wasRelocated))"

                PID=\(pid)
                SRC='\(Self.shellEscape(newAppURL.path))'
                DST='\(Self.shellEscape(targetAppURL.path))'
                DST_DIR="$(dirname "$DST")"
                BAK="${DST}.bak"
                STAGE='\(Self.shellEscape(stagingDir.path))'
                FALLBACK='\(Self.shellEscape(currentBundleURL.path))'

                WAIT_COUNT=0
                while kill -0 "$PID" 2>/dev/null; do
                    sleep 0.2
                    WAIT_COUNT=$((WAIT_COUNT + 1))
                    if [ "$WAIT_COUNT" -eq 15 ]; then
                        echo "Sending SIGTERM to old PID $PID"
                        kill -TERM "$PID" 2>/dev/null || true
                    fi
                    if [ "$WAIT_COUNT" -ge 35 ]; then
                        echo "Sending SIGKILL to old PID $PID"
                        kill -KILL "$PID" 2>/dev/null || true
                        sleep 0.4
                        break
                    fi
                done

                mkdir -p "$DST_DIR" 2>/dev/null || true
                rm -rf "$BAK"
                if [ -d "$DST" ]; then
                    if ! mv "$DST" "$BAK"; then
                        echo "ERROR: could not move $DST to $BAK"
                        /usr/bin/open -n "$FALLBACK" 2>/dev/null || true
                        rm -rf "$STAGE"
                        exit 1
                    fi
                fi

                if /usr/bin/ditto "$SRC" "$DST"; then
                    rm -rf "$BAK"
                    /usr/bin/xattr -cr "$DST" 2>/dev/null || true
                    echo "Install succeeded, launching $DST"
                    /usr/bin/open -n "$DST"
                else
                    echo "ERROR: ditto failed, rolling back"
                    rm -rf "$DST"
                    [ -d "$BAK" ] && mv "$BAK" "$DST"
                    /usr/bin/open -n "$DST" 2>/dev/null || /usr/bin/open -n "$FALLBACK" 2>/dev/null || true
                fi
                rm -rf "$STAGE"
                """

                let scriptURL = stagingDir.appendingPathComponent("install_update.sh")
                try script.write(to: scriptURL, atomically: true, encoding: .utf8)
                try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptURL.path)

                // Fully detach child updater from KinetiDesk's stdio/process lifecycle so exit never kills it.
                let launcher = Process()
                launcher.executableURL = URL(fileURLWithPath: "/bin/sh")
                launcher.arguments = ["-c", "/usr/bin/nohup /bin/sh '\(Self.shellEscape(scriptURL.path))' </dev/null >/dev/null 2>&1 &"]
                launcher.standardInput = FileHandle.nullDevice
                launcher.standardOutput = FileHandle.nullDevice
                launcher.standardError = FileHandle.nullDevice
                try launcher.run()
                launcher.waitUntilExit()

                await MainActor.run { [weak self] in
                    self?.statusMessage = wasRelocated
                        ? "Installing v\(version) into \(targetAppURL.deletingLastPathComponent().path) & relaunching…"
                        : "Installing v\(version) & relaunching…"
                    // Close the modal UpdateSheet and any attached sheets first so macOS never blocks terminate().
                    self?.showingUpdateSheet = false
                    for window in NSApp.windows {
                        if let sheet = window.attachedSheet {
                            window.endSheet(sheet)
                        }
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                        NSApp.terminate(nil)
                    }
                    // Safety exit in case AppKit defers termination while another window/modal is closing.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                        exit(0)
                    }
                }
            } catch {
                try? FileManager.default.removeItem(at: stagingDir)
                await MainActor.run { [weak self] in
                    self?.errorMessage = error.localizedDescription
                    self?.statusMessage = nil
                    self?.isDownloading = false
                }
            }
        }
    }

    private nonisolated static func findAppBundle(in dir: URL) -> URL? {
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(at: dir, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) else {
            return nil
        }
        for case let url as URL in enumerator {
            guard url.pathExtension == "app" else { continue }
            if url.lastPathComponent == "KinetiDesk.app" || url.lastPathComponent == "DriftWall.app" {
                let exec1 = url.appendingPathComponent("Contents/MacOS/KinetiDesk")
                let exec2 = url.appendingPathComponent("Contents/MacOS/DriftWall")
                if fm.fileExists(atPath: exec1.path) || fm.fileExists(atPath: exec2.path) {
                    return url
                }
            }
        }
        return nil
    }

    private nonisolated static func shellEscape(_ path: String) -> String {
        path.replacingOccurrences(of: "'", with: "'\"'\"'")
    }
}

/// Robust delegate-driven URLSessionDownloadTask helper supporting GitHub 302 redirects,
/// real byte progress reporting, immediate temp-file preservation, and clean cancellation.
final class UpdateDownloader: NSObject, URLSessionDownloadDelegate {
    private let url: URL
    private let destinationURL: URL
    private let expectedBytes: Int64
    private let userAgent: String
    private let onProgress: (Int64, Int64) -> Void
    private let onComplete: (Result<URL, Error>) -> Void

    private var session: URLSession?
    private var task: URLSessionDownloadTask?
    private var finished = false
    private let lock = NSLock()

    init(
        url: URL,
        destinationURL: URL,
        expectedBytes: Int64,
        userAgent: String,
        onProgress: @escaping (Int64, Int64) -> Void,
        onComplete: @escaping (Result<URL, Error>) -> Void
    ) {
        self.url = url
        self.destinationURL = destinationURL
        self.expectedBytes = expectedBytes
        self.userAgent = userAgent
        self.onProgress = onProgress
        self.onComplete = onComplete
    }

    func start() {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 30
        cfg.timeoutIntervalForResource = 180
        cfg.httpAdditionalHeaders = [
            "User-Agent": userAgent,
            "Accept": "application/octet-stream"
        ]
        let session = URLSession(configuration: cfg, delegate: self, delegateQueue: nil)
        self.session = session

        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("application/octet-stream", forHTTPHeaderField: "Accept")

        let task = session.downloadTask(with: request)
        self.task = task
        task.resume()
    }

    func cancel() {
        task?.cancel()
        session?.invalidateAndCancel()
    }

    private func finish(_ result: Result<URL, Error>) {
        lock.lock()
        guard !finished else {
            lock.unlock()
            return
        }
        finished = true
        let s = session
        session = nil
        task = nil
        lock.unlock()

        s?.finishTasksAndInvalidate()
        onComplete(result)
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        let expected = totalBytesExpectedToWrite > 0 ? totalBytesExpectedToWrite : expectedBytes
        onProgress(totalBytesWritten, expected)
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        if let http = downloadTask.response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            finish(.failure(NSError(
                domain: "KinetiDeskUpdate",
                code: http.statusCode,
                userInfo: [NSLocalizedDescriptionKey: "Download failed (HTTP \(http.statusCode))."]
            )))
            return
        }

        // Move immediately before URLSession deletes the temporary file!
        do {
            let fm = FileManager.default
            if fm.fileExists(atPath: destinationURL.path) {
                try fm.removeItem(at: destinationURL)
            }
            try fm.moveItem(at: location, to: destinationURL)
            finish(.success(destinationURL))
        } catch {
            finish(.failure(error))
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error = error {
            finish(.failure(error))
        }
    }
}

import Foundation
import Security

enum ProvisionStepState: Equatable {
    case pending
    case running
    case done(String)
    case failed(String)
}

struct ProvisionStep: Identifiable, Equatable {
    let id: String
    let title: String
    var state: ProvisionStepState = .pending
}

struct ProvisionSuccessInfo: Equatable {
    let workerURL: String
    let adminKey: String
    let bucketName: String
    let databaseName: String
}

@MainActor
final class CloudflareProvisioner: ObservableObject {
    static let defaultWorkerName = "kinetidesk-community-api"
    static let defaultBucketName = "kinetidesk-community"
    static let defaultDatabaseName = "kinetidesk-community-db"
    static let apiBase = "https://api.cloudflare.com/client/v4"

    @Published var steps: [ProvisionStep] = CloudflareProvisioner.initialSteps()
    @Published private(set) var isRunning = false
    @Published private(set) var errorMessage: String?
    @Published private(set) var result: ProvisionSuccessInfo?

    static func initialSteps() -> [ProvisionStep] {
        [
            ProvisionStep(id: "auth", title: "Verify Cloudflare token & account"),
            ProvisionStep(id: "r2", title: "Create media storage (R2 bucket)"),
            ProvisionStep(id: "d1", title: "Create catalog database (D1)"),
            ProvisionStep(id: "schema", title: "Initialize database tables"),
            ProvisionStep(id: "worker", title: "Deploy KinetiDesk community server"),
            ProvisionStep(id: "route", title: "Enable live URL & verify health")
        ]
    }

    static func generateAdminPassword() -> String {
        var bytes = [UInt8](repeating: 0, count: 18)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        let alphabet = Array("ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789")
        let chars = bytes.map { alphabet[Int($0) % alphabet.count] }
        return "kd-" + String(chars)
    }

    static func buildWorkerMetadata(bucketName: String, databaseID: String, adminKey: String) throws -> Data {
        let metadata: [String: Any] = [
            "main_module": "index.js",
            "compatibility_date": "2024-12-01",
            "bindings": [
                ["type": "plain_text", "name": "MAX_UPLOAD_MB", "text": "100"],
                ["type": "r2_bucket", "name": "MEDIA", "bucket_name": bucketName],
                ["type": "d1", "name": "DB", "id": databaseID],
                ["type": "secret_text", "name": "ADMIN_KEY", "text": adminKey]
            ]
        ]
        return try JSONSerialization.data(withJSONObject: metadata, options: [.sortedKeys])
    }

    static func buildWorkerMultipartBody(metadataJSON: Data, scriptSource: String, boundary: String) -> Data {
        var body = Data()
        func append(_ s: String) { body.append(Data(s.utf8)) }
        append("--\(boundary)\r\n")
        append("Content-Disposition: form-data; name=\"metadata\"; filename=\"metadata.json\"\r\n")
        append("Content-Type: application/json\r\n\r\n")
        body.append(metadataJSON)
        append("\r\n--\(boundary)\r\n")
        append("Content-Disposition: form-data; name=\"index.js\"; filename=\"index.js\"\r\n")
        append("Content-Type: application/javascript+module\r\n\r\n")
        append(scriptSource)
        append("\r\n--\(boundary)--\r\n")
        return body
    }

    static func loadBundledAsset(filename: String, subdirectory: String = "CommunityAPI") -> String? {
        if let url = Bundle.main.url(forResource: filename, withExtension: nil, subdirectory: subdirectory),
           let content = try? String(contentsOf: url, encoding: .utf8),
           !content.isEmpty {
            return content
        }
        // Fallback for dev / test runs relative to current working directory
        let fallbackPaths = [
            "community-api/src/\(filename)",
            "community-api/\(filename)"
        ]
        for rel in fallbackPaths {
            if let content = try? String(contentsOfFile: rel, encoding: .utf8), !content.isEmpty {
                return content
            }
        }
        return nil
    }

    private func setStep(_ id: String, _ state: ProvisionStepState) {
        if let idx = steps.firstIndex(where: { $0.id == id }) {
            steps[idx].state = state
        }
    }

    func provision(
        apiToken rawToken: String,
        accountIDOverride rawAccountID: String,
        adminKey rawAdminKey: String,
        scriptOverride: String? = nil,
        schemaOverride: String? = nil
    ) async -> ProvisionSuccessInfo? {
        let token = rawToken.trimmingCharacters(in: .whitespacesAndNewlines)
        let manualAccountID = rawAccountID.trimmingCharacters(in: .whitespacesAndNewlines)
        let adminKey = rawAdminKey.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !token.isEmpty else {
            errorMessage = "Paste your Cloudflare API token first."
            return nil
        }
        guard !adminKey.isEmpty else {
            errorMessage = "Choose an admin moderation password (or click Generate)."
            return nil
        }

        let scriptSource = scriptOverride ?? Self.loadBundledAsset(filename: "index.js")
        guard let workerJS = scriptSource, !workerJS.isEmpty else {
            errorMessage = "Could not find the bundled community server script (index.js)."
            return nil
        }
        let schemaSQL = schemaOverride ?? Self.loadBundledAsset(filename: "schema.sql") ?? Self.fallbackSchemaSQL

        steps = Self.initialSteps()
        errorMessage = nil
        result = nil
        isRunning = true
        defer { isRunning = false }

        var activeStep = "auth"
        do {
            // 1. Verify token & resolve Account ID
            setStep("auth", .running)
            let accountID = try await resolveAccountID(token: token, manualAccountID: manualAccountID)
            setStep("auth", .done("Connected"))

            // 2. Create or reuse R2 bucket
            activeStep = "r2"
            setStep("r2", .running)
            let bucketName = Self.defaultBucketName
            let bucketStatus = try await ensureR2Bucket(accountID: accountID, token: token, name: bucketName)
            setStep("r2", .done(bucketStatus))

            // 3. Create or reuse D1 database
            activeStep = "d1"
            setStep("d1", .running)
            let dbName = Self.defaultDatabaseName
            let (dbID, dbStatus) = try await ensureD1Database(accountID: accountID, token: token, name: dbName)
            setStep("d1", .done(dbStatus))

            // 4. Initialize schema
            activeStep = "schema"
            setStep("schema", .running)
            try await executeD1Schema(accountID: accountID, token: token, databaseID: dbID, sql: schemaSQL)
            setStep("schema", .done("Ready"))

            // 5. Deploy Worker script with bindings & ADMIN_KEY secret
            activeStep = "worker"
            setStep("worker", .running)
            let metaData = try Self.buildWorkerMetadata(bucketName: bucketName, databaseID: dbID, adminKey: adminKey)
            try await deployWorker(accountID: accountID, token: token, name: Self.defaultWorkerName, metadataJSON: metaData, scriptSource: workerJS)
            setStep("worker", .done("Deployed"))

            // 6. Enable workers.dev route, discover live URL, and verify /api/health
            activeStep = "route"
            setStep("route", .running)
            try await enableWorkerSubdomainRoute(accountID: accountID, token: token, name: Self.defaultWorkerName)
            let subdomain = try await fetchAccountSubdomain(accountID: accountID, token: token)
            let liveURL = "https://\(Self.defaultWorkerName).\(subdomain).workers.dev"
            let healthy = await waitForHealthCheck(baseURL: liveURL)
            setStep("route", .done(healthy ? "Online" : "Deployed (warming up)"))

            let info = ProvisionSuccessInfo(
                workerURL: liveURL,
                adminKey: adminKey,
                bucketName: bucketName,
                databaseName: dbName
            )
            result = info
            return info
        } catch {
            let msg = error.localizedDescription
            setStep(activeStep, .failed(msg))
            errorMessage = msg
            return nil
        }
    }

    // MARK: - Cloudflare REST API Calls

    private func cfRequest(
        method: String = "GET",
        path: String,
        token: String,
        body: Data? = nil,
        contentType: String = "application/json"
    ) async throws -> (status: Int, json: [String: Any]) {
        guard let url = URL(string: "\(Self.apiBase)\(path)") else {
            throw makeError("Invalid Cloudflare API URL.")
        }
        var req = URLRequest(url: url, timeoutInterval: 45)
        req.httpMethod = method
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let body = body {
            req.httpBody = body
            req.setValue(contentType, forHTTPHeaderField: "Content-Type")
        }
        let (data, resp) = try await URLSession.shared.data(for: req)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? -1
        let parsed = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
        return (status, parsed)
    }

    private func cfErrorMessage(from json: [String: Any], status: Int, fallback: String) -> String {
        if let errors = json["errors"] as? [[String: Any]], let first = errors.first {
            let msg = (first["message"] as? String) ?? fallback
            let code = first["code"] as? Int
            if code == 10042 || msg.lowercased().contains("enable r2") || msg.lowercased().contains("r2") && status == 403 {
                return "Enable R2 once in your Cloudflare dashboard (left sidebar → R2 Object Storage → Free tier), then click Retry."
            }
            if status == 401 || code == 10000 {
                return "Token was rejected. Check that it's copied completely and has Workers Scripts (Edit), R2 Storage (Edit), and D1 (Edit) permissions."
            }
            return msg
        }
        if status == 401 || status == 403 {
            return "Permission denied (HTTP \(status)). Make sure your API token has Workers Scripts (Edit), R2 Storage (Edit), and D1 (Edit)."
        }
        return "\(fallback) (HTTP \(status))."
    }

    private func resolveAccountID(token: String, manualAccountID: String) async throws -> String {
        if !manualAccountID.isEmpty {
            let (status, json) = try await cfRequest(path: "/accounts/\(manualAccountID)", token: token)
            if (200...299).contains(status), (json["success"] as? Bool) == true {
                return manualAccountID
            }
            // Fall through to /accounts listing only if manual check failed due to Account Read scope
            if status == 401 {
                throw makeError(cfErrorMessage(from: json, status: status, fallback: "Invalid Cloudflare token"))
            }
            return manualAccountID
        }
        let (status, json) = try await cfRequest(path: "/accounts", token: token)
        guard (200...299).contains(status),
              let results = json["result"] as? [[String: Any]],
              let firstID = results.first?["id"] as? String,
              !firstID.isEmpty else {
            throw makeError("Could not auto-detect your Account ID. Paste your Account ID from the Cloudflare dashboard URL (dash.cloudflare.com/<Account ID>/...) and retry.")
        }
        return firstID
    }

    private func ensureR2Bucket(accountID: String, token: String, name: String) async throws -> String {
        let body = try JSONSerialization.data(withJSONObject: ["name": name])
        let (status, json) = try await cfRequest(method: "POST", path: "/accounts/\(accountID)/r2/buckets", token: token, body: body)
        if (200...299).contains(status) && (json["success"] as? Bool) == true {
            return "Created"
        }
        let errors = (json["errors"] as? [[String: Any]]) ?? []
        let alreadyExists = errors.contains { err in
            let code = err["code"] as? Int
            let msg = (err["message"] as? String ?? "").lowercased()
            return code == 10004 || msg.contains("already exist")
        }
        if alreadyExists || status == 409 {
            return "Reused existing"
        }
        throw makeError(cfErrorMessage(from: json, status: status, fallback: "Could not create R2 bucket"))
    }

    private func ensureD1Database(accountID: String, token: String, name: String) async throws -> (String, String) {
        let (listStatus, listJSON) = try await cfRequest(path: "/accounts/\(accountID)/d1/database?per_page=100", token: token)
        if (200...299).contains(listStatus),
           let list = listJSON["result"] as? [[String: Any]],
           let existing = list.first(where: { ($0["name"] as? String) == name }),
           let id = existing["uuid"] as? String ?? existing["id"] as? String {
            return (id, "Reused existing")
        }
        let body = try JSONSerialization.data(withJSONObject: ["name": name])
        let (status, json) = try await cfRequest(method: "POST", path: "/accounts/\(accountID)/d1/database", token: token, body: body)
        if (200...299).contains(status),
           let res = json["result"] as? [String: Any],
           let id = res["uuid"] as? String ?? res["id"] as? String {
            return (id, "Created")
        }
        throw makeError(cfErrorMessage(from: json, status: status, fallback: "Could not create D1 database"))
    }

    private func executeD1Schema(accountID: String, token: String, databaseID: String, sql: String) async throws {
        let statements = sql
            .components(separatedBy: ";")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        for stmt in statements {
            let body = try JSONSerialization.data(withJSONObject: ["sql": stmt])
            let (status, json) = try await cfRequest(method: "POST", path: "/accounts/\(accountID)/d1/database/\(databaseID)/query", token: token, body: body)
            guard (200...299).contains(status) && (json["success"] as? Bool) == true else {
                throw makeError(cfErrorMessage(from: json, status: status, fallback: "Could not initialize database schema"))
            }
        }
    }

    private func deployWorker(accountID: String, token: String, name: String, metadataJSON: Data, scriptSource: String) async throws {
        let boundary = "KinetiDeskCF-\(UUID().uuidString)"
        let multipart = Self.buildWorkerMultipartBody(metadataJSON: metadataJSON, scriptSource: scriptSource, boundary: boundary)
        let (status, json) = try await cfRequest(
            method: "PUT",
            path: "/accounts/\(accountID)/workers/scripts/\(name)",
            token: token,
            body: multipart,
            contentType: "multipart/form-data; boundary=\(boundary)"
        )
        guard (200...299).contains(status) && (json["success"] as? Bool) == true else {
            throw makeError(cfErrorMessage(from: json, status: status, fallback: "Could not deploy community Worker"))
        }
    }

    private func enableWorkerSubdomainRoute(accountID: String, token: String, name: String) async throws {
        let body = try JSONSerialization.data(withJSONObject: ["enabled": true])
        let (status, json) = try await cfRequest(method: "POST", path: "/accounts/\(accountID)/workers/scripts/\(name)/subdomain", token: token, body: body)
        guard (200...299).contains(status) && (json["success"] as? Bool) == true else {
            throw makeError(cfErrorMessage(from: json, status: status, fallback: "Could not enable workers.dev route"))
        }
    }

    private func fetchAccountSubdomain(accountID: String, token: String) async throws -> String {
        let (status, json) = try await cfRequest(path: "/accounts/\(accountID)/workers/subdomain", token: token)
        guard (200...299).contains(status),
              let res = json["result"] as? [String: Any],
              let sub = res["subdomain"] as? String,
              !sub.isEmpty else {
            throw makeError("Open Workers & Pages once in your Cloudflare dashboard to claim your free .workers.dev subdomain, then click Retry.")
        }
        return sub
    }

    private func waitForHealthCheck(baseURL: String) async -> Bool {
        guard let url = URL(string: "\(baseURL)/api/health") else { return false }
        for _ in 0..<5 {
            if let (data, resp) = try? await URLSession.shared.data(from: url),
               let http = resp as? HTTPURLResponse,
               (200...299).contains(http.statusCode),
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               (json["ok"] as? Bool) == true {
                return true
            }
            try? await Task.sleep(nanoseconds: 1_500_000_000)
        }
        return false
    }

    private func makeError(_ message: String) -> NSError {
        NSError(domain: "KinetiDeskCloudflare", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
    }

    private static let fallbackSchemaSQL = """
    CREATE TABLE IF NOT EXISTS wallpapers (
      id TEXT PRIMARY KEY,
      title TEXT NOT NULL,
      author TEXT NOT NULL,
      description TEXT,
      kind TEXT NOT NULL CHECK (kind IN ('gif', 'video', 'image', 'web')),
      ext TEXT NOT NULL,
      r2_key TEXT NOT NULL,
      tags TEXT NOT NULL DEFAULT '[]',
      width INTEGER,
      height INTEGER,
      frame_count INTEGER,
      file_size_bytes INTEGER NOT NULL DEFAULT 0,
      dominant_colors TEXT NOT NULL DEFAULT '[]',
      age_rating TEXT NOT NULL DEFAULT 'everyone' CHECK (age_rating IN ('everyone', '18+')),
      status TEXT NOT NULL DEFAULT 'approved' CHECK (status IN ('approved', 'pending', 'rejected')),
      moderation_reasons TEXT NOT NULL DEFAULT '[]',
      date_added TEXT NOT NULL
    );
    CREATE INDEX IF NOT EXISTS idx_wallpapers_status_date ON wallpapers (status, date_added DESC);
    """
}

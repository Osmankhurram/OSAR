import Foundation

struct CloudConfiguration {
    let url: URL
    let publicKey: String
    static var current: CloudConfiguration? {
        guard let raw = Bundle.main.object(forInfoDictionaryKey: "SUPABASE_URL") as? String,
              let url = URL(string: raw), url.scheme == "https", url.host != nil,
              !raw.contains("$("), !raw.contains("YOUR_"),
              let key = Bundle.main.object(forInfoDictionaryKey: "SUPABASE_ANON_KEY") as? String,
              !key.isEmpty, !key.contains("$("), !key.contains("YOUR_") else { return nil }
        return .init(url: url, publicKey: key)
    }
}

struct CloudSession: Codable {
    struct User: Codable { let id: UUID }
    let access_token: String
    let refresh_token: String
    let expires_at: Double?
    let user: User
}

actor CloudService {
    static let shared = CloudService()
    private var session: CloudSession?
    private var generation = 0
    private var refreshTask: (id: UUID, task: Task<CloudSession, Error>)?
    private let secureKey = "cloud-session"
    private let transport: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = false
        configuration.urlCache = nil
        return URLSession(configuration: configuration)
    }()
    private func restore() {
        if session == nil, let data = SecureStore.read(secureKey) { session = try? JSONDecoder().decode(CloudSession.self, from: data) }
    }
    func signIn(idToken: String, rawNonce: String) async throws -> CloudSession {
        guard CloudConfiguration.current != nil else { throw CloudError.notConfigured }
        generation += 1
        let expectedGeneration = generation
        refreshTask?.task.cancel(); refreshTask = nil
        let body = try JSONSerialization.data(withJSONObject: ["provider": "apple", "id_token": idToken, "nonce": rawNonce])
        let data = try await send(path: "auth/v1/token?grant_type=id_token", method: "POST", body: body, authenticated: false)
        let value = try JSONDecoder().decode(CloudSession.self, from: data)
        guard generation == expectedGeneration else { throw CloudError.signedOut }
        try Task.checkCancellation()
        try SecureStore.write(JSONEncoder().encode(value), key: secureKey)
        session = value
        return value
    }
    func registerAppleRevocation(authorizationCode: String) async throws {
        let body = try JSONSerialization.data(withJSONObject: ["authorization_code": authorizationCode])
        _ = try await send(path: "functions/v1/register-apple-revocation", method: "POST", body: body)
    }
    // The account service verifies StoreKit and exchanges signaling. Media stays on WebRTC.
    func liveCoachAnswer(techniqueID: String, offer: String, storeTransaction: String, accountID: UUID) async throws -> String {
        struct Answer: Decodable { let sdp: String }
        try await refreshIfNeeded()
        try Task.checkCancellation()
        guard session?.user.id == accountID else { throw CloudError.signedOut }
        let body = try JSONEncoder().encode(["technique_id": techniqueID, "sdp": offer,
                                             "store_transaction": storeTransaction])
        guard body.count <= 65536 else { throw CloudError.requestFailed }
        let data = try await send(path: "functions/v1/live-coach", method: "POST", body: body)
        let answer = try JSONDecoder().decode(Answer.self, from: data)
        guard !answer.sdp.isEmpty else { throw CloudError.badResponse }
        return answer.sdp
    }
    func refreshIfNeeded() async throws {
        restore()
        guard let current = session else { throw CloudError.signedOut }
        guard (current.expires_at ?? 0) < Date().timeIntervalSince1970 + 120 else { return }
        let expectedGeneration = generation
        let pending: (id: UUID, task: Task<CloudSession, Error>)
        if let existing = refreshTask { pending = existing }
        else {
            let id = UUID()
            let task = Task { () throws -> CloudSession in
                let body = try JSONSerialization.data(withJSONObject: ["refresh_token": current.refresh_token])
                let data = try await self.send(path: "auth/v1/token?grant_type=refresh_token", method: "POST", body: body, authenticated: false)
                try Task.checkCancellation()
                return try JSONDecoder().decode(CloudSession.self, from: data)
            }
            pending = (id, task)
            refreshTask = pending
        }
        do {
            let value = try await pending.task.value
            guard generation == expectedGeneration, session?.user.id == current.user.id else { throw CloudError.signedOut }
            try SecureStore.write(JSONEncoder().encode(value), key: secureKey)
            session = value
            if refreshTask?.id == pending.id { refreshTask = nil }
        } catch {
            if refreshTask?.id == pending.id { refreshTask = nil }
            throw error
        }
    }
    func upload(_ results: [TrainingResult]) async throws {
        try await refreshIfNeeded()
        guard let userID = session?.user.id else { throw CloudError.signedOut }
        let rows = results.map { HistoryRow($0, userID: userID) }
        guard !rows.isEmpty else { return }
        let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601
        _ = try await send(path: "rest/v1/training_results?on_conflict=id", method: "POST", body: encoder.encode(rows), extraHeaders: ["Prefer": "resolution=merge-duplicates"])
    }
    func download() async throws -> [TrainingResult] {
        try await refreshIfNeeded()
        guard let userID = session?.user.id else { throw CloudError.signedOut }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let text = try decoder.singleValueContainer().decode(String.self)
            let fractional = ISO8601DateFormatter(); fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            guard let date = fractional.date(from: text) ?? ISO8601DateFormatter().date(from: text) else { throw CloudError.badResponse }
            return date
        }
        var rows: [HistoryRow] = []
        var offset = 0
        while true {
            let data = try await send(path: "rest/v1/training_results?select=*&user_id=eq.\(userID.uuidString)&order=created_at.desc,id.asc&limit=1000&offset=\(offset)", method: "GET")
            let page = try decoder.decode([HistoryRow].self, from: data)
            rows.append(contentsOf: page)
            if page.count < 1000 { break }
            offset += page.count
        }
        return rows.map { $0.result }
    }
    func deletedResultIDs() async throws -> Set<UUID> {
        try await refreshIfNeeded()
        guard let userID = session?.user.id else { throw CloudError.signedOut }
        struct Row: Decodable { let id: UUID }
        var ids = Set<UUID>()
        var offset = 0
        while true {
            let data = try await send(path: "rest/v1/training_result_deletions?select=id&user_id=eq.\(userID.uuidString)&order=id.asc&limit=1000&offset=\(offset)", method: "GET")
            let page = try JSONDecoder().decode([Row].self, from: data)
            ids.formUnion(page.map(\.id))
            if page.count < 1000 { break }
            offset += page.count
        }
        return ids
    }
    func deleteResult(_ id: UUID) async throws {
        try await refreshIfNeeded()
        guard let userID = session?.user.id else { throw CloudError.signedOut }
        _ = try await send(path: "rest/v1/training_results?id=eq.\(id.uuidString)&user_id=eq.\(userID.uuidString)", method: "DELETE")
    }
    func deleteAllResults() async throws {
        try await refreshIfNeeded()
        guard let userID = session?.user.id else { throw CloudError.signedOut }
        _ = try await send(path: "rest/v1/training_results?user_id=eq.\(userID.uuidString)", method: "DELETE")
    }
    func deleteAccount() async throws {
        try await refreshIfNeeded()
        _ = try await send(path: "functions/v1/delete-account", method: "POST", body: Data("{}".utf8))
        clearSession()
    }
    func signOut() async {
        restore()
        let token = session?.access_token
        clearSession()
        if let token {
            _ = try? await send(path: "auth/v1/logout?scope=local", method: "POST", authenticated: false, extraHeaders: ["Authorization": "Bearer \(token)"])
        }
    }
    func clearSession() {
        generation += 1
        refreshTask?.task.cancel(); refreshTask = nil
        session = nil; SecureStore.delete(secureKey)
    }
    private func send(path: String, method: String, body: Data? = nil, authenticated: Bool = true, extraHeaders: [String: String] = [:]) async throws -> Data {
        guard let config = CloudConfiguration.current,
              let url = URL(string: config.url.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + "/" + path) else { throw CloudError.notConfigured }
        let requestGeneration = generation
        var request = URLRequest(url: url); request.httpMethod = method; request.httpBody = body; request.timeoutInterval = 30
        request.setValue(config.publicKey, forHTTPHeaderField: "apikey")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if authenticated {
            restore()
            guard let token = session?.access_token else { throw CloudError.signedOut }
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        extraHeaders.forEach { request.setValue($0.value, forHTTPHeaderField: $0.key) }
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let (data, response) = try await transport.data(for: request)
        if authenticated, requestGeneration != generation { throw CloudError.signedOut }
        guard let http = response as? HTTPURLResponse else { throw CloudError.badResponse }
        guard (200...299).contains(http.statusCode) else {
            throw CloudError.responseError(path: path, status: http.statusCode, data: data)
        }
        return data
    }
    private struct HistoryRow: Codable {
        let id: UUID
        let user_id: UUID
        let technique_id: String
        let created_at: Date
        let score: Int?
        let cues: [String]
        let metrics: [MovementMetric]
        let analysis_note: String
        init(_ result: TrainingResult, userID: UUID) {
            id = result.id; user_id = userID; technique_id = result.techniqueID; created_at = result.date
            score = result.score; cues = result.cues; metrics = result.metrics; analysis_note = result.analysisNote
        }
        var result: TrainingResult { .init(id: id, date: created_at, techniqueID: technique_id, score: score, cues: cues, metrics: metrics, analysisNote: analysis_note) }
    }
    enum CloudError: LocalizedError {
        case notConfigured, signedOut, badResponse, requestFailed, reauthenticationRequired, subscriptionRequired
        static func responseError(path: String, status: Int, data: Data) -> Self {
            if status == 401 { return .signedOut }
            if status == 409 { return .reauthenticationRequired }
            if status == 503 { return .notConfigured }
            if status == 403, path == "functions/v1/live-coach" {
                struct Denial: Decodable { let error: String }
                if (try? JSONDecoder().decode(Denial.self, from: data))?.error == "subscription_required" {
                    return .subscriptionRequired
                }
            }
            return .requestFailed
        }
        var errorDescription: String? {
            switch self {
            case .notConfigured: return "Account services aren't configured yet. Your training stays on this device."
            case .signedOut: return "Please sign in with Apple again to reconnect your account."
            case .subscriptionRequired: return "Your iPhone will review this set. For Camera Coach, use the account linked to Pro or contact support."
            case .badResponse, .requestFailed: return "The account service couldn't complete this request. Please try again."
            case .reauthenticationRequired: return "Sign in with Apple again, then retry account deletion to revoke your Apple connection."
            }
        }
    }
}

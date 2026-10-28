import Foundation

#if canImport(FirebaseAuth)
import FirebaseAuth
#endif
#if canImport(FirebaseAppCheck)
import FirebaseAppCheck
#endif

protocol FeatureBoardServiceProtocol: Sendable {
    func fetchViewerState() async throws -> FeatureBoardMeResponse
    func listRequests(status: FeatureRequestStatus?, sort: FeatureBoardSort) async throws -> [FeatureRequest]
    func createRequest(title: String, description: String, category: FeatureRequestCategory) async throws -> FeatureRequest
    func toggleVote(id: String) async throws -> FeatureRequest
    func report(id: String, reason: FeatureReportReason, details: String?) async throws
    func delete(id: String) async throws
    func moderationQueue() async throws -> [FeatureRequest]
    func moderate(id: String, status: FeatureRequestStatus, note: String?) async throws -> FeatureRequest
}

actor FeatureBoardAPIService: FeatureBoardServiceProtocol {
    private let session: URLSession
    private let baseURLOverride: URL?
    private let decoder: JSONDecoder
    private let encoder = JSONEncoder()

    init(baseURL: URL? = nil, session: URLSession = .shared) {
        self.baseURLOverride = baseURL
        self.session = session
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let value = try decoder.singleValueContainer().decode(String.self)
            if let date = FeatureBoardAPIService.parseDate(value) { return date }
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Invalid Feature Board date"))
        }
        self.decoder = decoder
    }

    func fetchViewerState() async throws -> FeatureBoardMeResponse {
        try await request(path: "me", method: "GET")
    }

    func listRequests(status: FeatureRequestStatus?, sort: FeatureBoardSort) async throws -> [FeatureRequest] {
        var path = "requests?sort=\(sort.rawValue)"
        if let status { path += "&status=\(status.rawValue)" }
        return try await request(path: path, method: "GET")
    }

    func createRequest(title: String, description: String, category: FeatureRequestCategory) async throws -> FeatureRequest {
        try await request(path: "requests", method: "POST", body: CreateBody(title: title, description: description, category: category))
    }

    func toggleVote(id: String) async throws -> FeatureRequest {
        try await request(path: "requests/\(safe(id))/vote", method: "POST", body: EmptyBody())
    }

    func report(id: String, reason: FeatureReportReason, details: String?) async throws {
        let _: MutationResponse = try await request(path: "requests/\(safe(id))/report", method: "POST", body: ReportBody(reason: reason, details: details))
    }

    func delete(id: String) async throws {
        let _: MutationResponse = try await request(path: "requests/\(safe(id))", method: "DELETE")
    }

    func moderationQueue() async throws -> [FeatureRequest] {
        try await request(path: "moderation/queue", method: "GET")
    }

    func moderate(id: String, status: FeatureRequestStatus, note: String?) async throws -> FeatureRequest {
        try await request(path: "moderation/requests/\(safe(id))", method: "PATCH", body: ModerationBody(status: status, note: note))
    }

    private func request<Response: Decodable>(path: String, method: String) async throws -> Response {
        try await request(path: path, method: method, bodyData: nil)
    }

    private func request<Response: Decodable, Body: Encodable>(path: String, method: String, body: Body) async throws -> Response {
        try await request(path: path, method: method, bodyData: try encoder.encode(body))
    }

    private func request<Response: Decodable>(path: String, method: String, bodyData: Data?) async throws -> Response {
        let url = try endpoint(path: path)
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 30
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let bodyData {
            request.httpBody = bodyData
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let credentials = try await authenticationHeaders()
        request.setValue("Bearer \(credentials.idToken)", forHTTPHeaderField: "Authorization")
        request.setValue(credentials.appCheckToken, forHTTPHeaderField: "X-Firebase-AppCheck")

        let data: Data
        let response: URLResponse
        do { (data, response) = try await session.data(for: request) }
        catch is CancellationError { throw CancellationError() }
        catch { throw Self.mapTransport(error) }
        guard let http = response as? HTTPURLResponse else { throw FeatureBoardError.network }
        guard 200..<300 ~= http.statusCode else {
            let envelope = try? decoder.decode(ErrorEnvelope.self, from: data)
            let code = envelope?.detail
            if code == "request_not_found" { throw FeatureBoardError.notFound }
            if code == "already_reported" { throw FeatureBoardError.alreadyReported }
            if http.statusCode == 429 || code == "rate_limited" { throw FeatureBoardError.rateLimited }
            throw FeatureBoardError.server(status: http.statusCode, code: code)
        }
        do { return try decoder.decode(Response.self, from: data) }
        catch { throw FeatureBoardError.server(status: http.statusCode, code: "invalid_response") }
    }

    private func endpoint(path: String) throws -> URL {
        guard let configured = baseURLOverride ?? AIscendChatConfiguration.live.apiBaseURL else { throw FeatureBoardError.configuration }
        var base = configured.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if base.hasSuffix("/api/face_scan") { base = String(base.dropLast("/face_scan".count)) }
        if !base.hasSuffix("/api") { base += "/api" }
        guard let root = URL(string: base + "/feature-board/") else { throw FeatureBoardError.configuration }
        guard let components = URLComponents(url: root.appending(path: path), resolvingAgainstBaseURL: false)?.url else { throw FeatureBoardError.configuration }
        return components
    }

    private func authenticationHeaders() async throws -> (idToken: String, appCheckToken: String) {
        #if canImport(FirebaseAuth) && canImport(FirebaseAppCheck)
        guard let user = Auth.auth().currentUser else { throw FeatureBoardError.notAuthenticated }
        do {
            async let idToken = user.getIDToken(forcingRefresh: false)
            async let appCheck = Self.appCheckToken()
            return try await (idToken, appCheck)
        } catch { throw FeatureBoardError.notAuthenticated }
        #else
        throw FeatureBoardError.notAuthenticated
        #endif
    }

    #if canImport(FirebaseAppCheck)
    private static func appCheckToken() async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            AppCheck.appCheck().token(forcingRefresh: false) { token, error in
                if let error { continuation.resume(throwing: error) }
                else if let value = token?.token { continuation.resume(returning: value) }
                else { continuation.resume(throwing: FeatureBoardError.notAuthenticated) }
            }
        }
    }
    #endif

    private func safe(_ value: String) -> String { value.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? value }
    private static func mapTransport(_ error: Error) -> FeatureBoardError {
        if let mapped = error as? FeatureBoardError { return mapped }
        return .network
    }

    private struct CreateBody: Encodable { let title: String; let description: String; let category: FeatureRequestCategory }
    private struct ReportBody: Encodable { let reason: FeatureReportReason; let details: String? }
    private struct ModerationBody: Encodable { let status: FeatureRequestStatus; let note: String? }
    private struct EmptyBody: Encodable {}
    private struct MutationResponse: Decodable { let status: String? }
    private struct ErrorEnvelope: Decodable { let detail: String? }

    private static func parseDate(_ value: String) -> Date? {
        let fractionalFormatter = ISO8601DateFormatter()
        fractionalFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return fractionalFormatter.date(from: value) ?? ISO8601DateFormatter().date(from: value)
    }
}

private extension URL {
    func appending(path: String) -> URL {
        let parts = path.split(separator: "?", maxSplits: 1).map(String.init)
        var url = appendingPathComponent(parts[0])
        if parts.count == 2, var components = URLComponents(url: url, resolvingAgainstBaseURL: false) {
            components.percentEncodedQuery = parts[1]
            url = components.url ?? url
        }
        return url
    }
}

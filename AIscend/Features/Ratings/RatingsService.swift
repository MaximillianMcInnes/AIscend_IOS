import Foundation

#if canImport(FirebaseAppCheck)
import FirebaseAppCheck
#endif
#if canImport(FirebaseAuth)
import FirebaseAuth
#endif
#if canImport(FirebaseStorage)
import FirebaseStorage
#endif

protocol RatingsServiceProtocol: Sendable {
    func loadMyRatingsProfile() async throws -> UserRatingsProfile
    func loadSubmission(id: String) async throws -> RatingSubmission
    func loadRatingHistory() async throws -> [RatingHistoryPoint]
    func initiateSubmission(visibility: RatingsVisibilityMode, consentVersion: String) async throws -> SubmissionUploadSession
    func uploadImage(_ data: Data, session: SubmissionUploadSession, progress: @escaping @Sendable (Double) -> Void) async throws
    func completeSubmissionUpload(submissionId: String, idempotencyKey: String) async throws -> RatingSubmission
    func loadNextComparison() async throws -> RatingComparison?
    func submitVote(comparisonId: String, selectedSubmissionId: String, nonce: String, idempotencyKey: String, responseTimeMilliseconds: Int) async throws -> RatingVoteResult
    func skipComparison(comparisonId: String, reason: VoteSkipReason, nonce: String, idempotencyKey: String) async throws
    func loadLeaderboard(type: RatingsLeaderboardType, cursor: String?) async throws -> RatingsLeaderboardPage
    func pauseSubmission(id: String) async throws
    func resumeSubmission(id: String) async throws
    func deleteSubmission(id: String) async throws
    func updateVisibility(id: String, visibility: RatingsVisibilityMode) async throws
    func updatePrivacy(_ settings: RatingsPrivacySettings) async throws -> RatingsPrivacySettings
    func reportSubmission(id: String, category: RatingReportCategory, details: String?) async throws
    func blockUser(id: String) async throws
}

actor RatingsAPIService: RatingsServiceProtocol {
    static let consentVersion = "ratings-consent-v1"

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
            if let date = RatingsAPIService.parseDate(value) { return date }
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Invalid Ratings date"))
        }
        self.decoder = decoder
    }

    func loadMyRatingsProfile() async throws -> UserRatingsProfile {
        try await request(path: "me", method: "GET")
    }

    func loadSubmission(id: String) async throws -> RatingSubmission {
        try await request(path: "submissions/\(safe(id))", method: "GET")
    }

    func loadRatingHistory() async throws -> [RatingHistoryPoint] {
        try await request(path: "me/history?limit=200", method: "GET")
    }

    func initiateSubmission(visibility: RatingsVisibilityMode, consentVersion: String) async throws -> SubmissionUploadSession {
        try await request(path: "submissions/initiate", method: "POST", body: InitiateBody(
            visibility: visibility,
            consentVersion: consentVersion,
            consentConfirmed: true,
            idempotencyKey: UUID().uuidString
        ))
    }

    func uploadImage(_ data: Data, session uploadSession: SubmissionUploadSession, progress: @escaping @Sendable (Double) -> Void) async throws {
        #if canImport(FirebaseStorage)
        guard !data.isEmpty else { throw RatingsError.invalidImage("Choose a valid photograph to continue.") }
        let reference = Storage.storage().reference(withPath: uploadSession.uploadStoragePath)
        let metadata = StorageMetadata()
        metadata.contentType = "image/jpeg"
        metadata.cacheControl = "private, no-store"
        metadata.customMetadata = uploadSession.requiredMetadata
        let cancellation = StorageUploadCancellationBox()

        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                let task = reference.putData(data, metadata: metadata) { _, error in
                    if let error { continuation.resume(throwing: RatingsAPIService.mapTransport(error)) }
                    else { progress(1); continuation.resume() }
                }
                task.observe(.progress) { snapshot in
                    guard snapshot.progress?.totalUnitCount ?? 0 > 0, let value = snapshot.progress?.fractionCompleted else { return }
                    progress(min(max(value, 0), 1))
                }
                cancellation.setTask(task)
            }
        } onCancel: {
            cancellation.cancel()
        }
        #else
        throw RatingsError.configuration
        #endif
    }

    func completeSubmissionUpload(submissionId: String, idempotencyKey: String) async throws -> RatingSubmission {
        try await request(path: "submissions/\(safe(submissionId))/complete-upload", method: "POST", body: MutationBody(idempotencyKey: idempotencyKey))
    }

    func loadNextComparison() async throws -> RatingComparison? {
        do {
            return try await request(path: "comparisons/next", method: "GET")
        } catch RatingsError.server(_, let code) where code == "no_eligible_pair" || code == "no_eligible_candidates" {
            return nil
        }
    }

    func submitVote(comparisonId: String, selectedSubmissionId: String, nonce: String, idempotencyKey: String, responseTimeMilliseconds: Int) async throws -> RatingVoteResult {
        try await request(path: "comparisons/\(safe(comparisonId))/vote", method: "POST", body: VoteBody(
            selectedSubmissionId: selectedSubmissionId,
            nonce: nonce,
            idempotencyKey: idempotencyKey,
            responseTimeMs: max(0, responseTimeMilliseconds)
        ))
    }

    func skipComparison(comparisonId: String, reason: VoteSkipReason, nonce: String, idempotencyKey: String) async throws {
        let _: RatingVoteResult = try await request(path: "comparisons/\(safe(comparisonId))/skip", method: "POST", body: SkipBody(reason: reason, nonce: nonce, idempotencyKey: idempotencyKey))
    }

    func loadLeaderboard(type: RatingsLeaderboardType, cursor: String?) async throws -> RatingsLeaderboardPage {
        guard RatingsFeatureAvailability.rankingsEnabled else { throw RatingsError.configuration }
        let offset = max(0, Int(cursor ?? "0") ?? 0)
        let entries: [RatingsLeaderboardEntry] = try await request(path: "leaderboard?pool=\(type.rawValue)&limit=30&cursor=\(offset)", method: "GET")
        return RatingsLeaderboardPage(entries: entries, nextCursor: entries.count == 30 ? String(offset + entries.count) : nil)
    }

    func pauseSubmission(id: String) async throws {
        let _: MutationResponse = try await request(path: "submissions/\(safe(id))/pause", method: "POST", body: MutationBody(idempotencyKey: UUID().uuidString))
    }

    func resumeSubmission(id: String) async throws {
        let _: MutationResponse = try await request(path: "submissions/\(safe(id))/resume", method: "POST", body: MutationBody(idempotencyKey: UUID().uuidString))
    }

    func deleteSubmission(id: String) async throws {
        let _: MutationResponse = try await request(path: "submissions/\(safe(id))", method: "DELETE", body: MutationBody(idempotencyKey: UUID().uuidString))
    }

    func updateVisibility(id: String, visibility: RatingsVisibilityMode) async throws {
        let _: MutationResponse = try await request(path: "submissions/\(safe(id))/visibility", method: "PATCH", body: VisibilityBody(visibility: visibility, idempotencyKey: UUID().uuidString))
    }

    func updatePrivacy(_ settings: RatingsPrivacySettings) async throws -> RatingsPrivacySettings {
        let response: PrivacyResponse = try await request(path: "me/privacy", method: "PATCH", body: settings)
        return response.privacySettings
    }

    func reportSubmission(id: String, category: RatingReportCategory, details: String?) async throws {
        let _: MutationResponse = try await request(path: "reports", method: "POST", body: ReportBody(submissionId: id, category: category, details: details))
    }

    func blockUser(id: String) async throws {
        let _: MutationResponse = try await request(path: "submissions/\(safe(id))/block-owner", method: "POST", body: EmptyBody())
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
        guard let http = response as? HTTPURLResponse else { throw RatingsError.network }
        guard 200..<300 ~= http.statusCode else {
            let envelope = try? decoder.decode(ErrorEnvelope.self, from: data)
            let detail = envelope?.detail
            let code = detail?.code ?? detail?.message ?? envelope?.message
            if code == "comparison_expired" { throw RatingsError.expiredComparison }
            throw RatingsError.server(status: http.statusCode, code: code)
        }
        do { return try decoder.decode(Response.self, from: data) }
        catch { throw RatingsError.server(status: http.statusCode, code: "invalid_response") }
    }

    private func endpoint(path: String) throws -> URL {
        guard let configured = baseURLOverride ?? AIscendChatConfiguration.live.apiBaseURL else { throw RatingsError.configuration }
        var base = configured.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if base.hasSuffix("/api/face_scan") { base = String(base.dropLast("/face_scan".count)) }
        if !base.hasSuffix("/api") { base += "/api" }
        guard let root = URL(string: base + "/ratings/") else { throw RatingsError.configuration }
        guard let components = URLComponents(url: root.appending(path: path), resolvingAgainstBaseURL: false)?.url else { throw RatingsError.configuration }
        return components
    }

    private func authenticationHeaders() async throws -> (idToken: String, appCheckToken: String) {
        #if canImport(FirebaseAuth) && canImport(FirebaseAppCheck)
        guard let user = Auth.auth().currentUser else { throw RatingsError.notAuthenticated }
        do {
            async let idToken = user.getIDToken(forcingRefresh: false)
            async let appCheck = Self.appCheckToken()
            return try await (idToken, appCheck)
        } catch { throw RatingsError.notAuthenticated }
        #else
        throw RatingsError.notAuthenticated
        #endif
    }

    #if canImport(FirebaseAppCheck)
    private static func appCheckToken() async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            AppCheck.appCheck().token(forcingRefresh: false) { token, error in
                if let error { continuation.resume(throwing: error) }
                else if let value = token?.token { continuation.resume(returning: value) }
                else { continuation.resume(throwing: RatingsError.notAuthenticated) }
            }
        }
    }
    #endif

    private func safe(_ value: String) -> String { value.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? value }
    private static func mapTransport(_ error: Error) -> RatingsError {
        if let ratingError = error as? RatingsError { return ratingError }
        return .network
    }

    private struct InitiateBody: Encodable { let visibility: RatingsVisibilityMode; let consentVersion: String; let consentConfirmed: Bool; let idempotencyKey: String }
    private struct MutationBody: Encodable { let idempotencyKey: String }
    private struct VoteBody: Encodable { let selectedSubmissionId: String; let nonce: String; let idempotencyKey: String; let responseTimeMs: Int }
    private struct SkipBody: Encodable { let reason: VoteSkipReason; let nonce: String; let idempotencyKey: String }
    private struct ReportBody: Encodable { let submissionId: String; let category: RatingReportCategory; let details: String? }
    private struct VisibilityBody: Encodable { let visibility: RatingsVisibilityMode; let idempotencyKey: String }
    private struct EmptyBody: Encodable {}
    private struct MutationResponse: Decodable { let submissionId: String?; let status: String? }
    private struct PrivacyResponse: Decodable { let privacySettings: RatingsPrivacySettings }
    private struct ErrorEnvelope: Decodable {
        struct Detail: Decodable {
            let code: String?
            let message: String?
            init(from decoder: Decoder) throws {
                let value = try decoder.singleValueContainer()
                if let string = try? value.decode(String.self) { code = string; message = string }
                else { let object = try value.decode(Object.self); code = object.code; message = object.message }
            }
            private struct Object: Decodable { let code: String?; let message: String? }
        }
        let detail: Detail?
        let message: String?
    }

    private static func parseDate(_ value: String) -> Date? {
        let fractionalFormatter = ISO8601DateFormatter()
        fractionalFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return fractionalFormatter.date(from: value) ?? ISO8601DateFormatter().date(from: value)
    }
}

#if canImport(FirebaseStorage)
private final class StorageUploadCancellationBox: @unchecked Sendable {
    private let lock = NSLock()
    private var task: StorageUploadTask?
    private var isCancelled = false

    func setTask(_ task: StorageUploadTask) {
        lock.lock()
        let shouldCancel = isCancelled
        if !shouldCancel { self.task = task }
        lock.unlock()
        if shouldCancel { task.cancel() }
    }

    func cancel() {
        lock.lock()
        isCancelled = true
        let task = task
        lock.unlock()
        task?.cancel()
    }
}
#endif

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

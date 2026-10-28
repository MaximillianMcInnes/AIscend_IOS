//
//  AscendTogetherAPI.swift
//  AIscend
//

import Foundation

#if canImport(FirebaseAppCheck)
import FirebaseAppCheck
#endif
#if canImport(FirebaseAuth)
import FirebaseAuth
#endif

struct GrowthInviteDTO: Codable, Sendable {
    let schemaVersion: Int
    let inviteId: String
    let code: String
    let shareLink: String
    let expiresAt: Date
}

struct GrowthPartnershipDTO: Codable, Identifiable, Hashable, Sendable {
    let schemaVersion: Int
    let id: String
    let memberUserIds: [String]
    let status: String
    var permissionsByUserId: [String: PartnerSharePermissions]
    let createdAt: Date
    let acceptedAt: Date?
    let updatedAt: Date
}

struct GrowthEncouragementDTO: Codable, Identifiable, Hashable, Sendable {
    let schemaVersion: Int
    let id: String
    let senderUserId: String
    let recipientUserId: String
    let memberUserIds: [String]
    let kind: String
    let dayKey: String
    let createdAt: Date
    let readAt: Date?
}

struct GrowthChallengeDTO: Codable, Identifiable, Hashable, Sendable {
    let schemaVersion: Int
    let id: String
    let memberUserIds: [String]
    let title: String
    let targetMeaningfulDaysPerParticipant: Int
    let weekStartKey: String
    let progressByUserId: [String: Int]
    let createdAt: Date
    let updatedAt: Date
    let completedAt: Date?

    var combinedProgress: Int { progressByUserId.values.reduce(0, +) }
    var combinedTarget: Int { max(targetMeaningfulDaysPerParticipant, 1) * memberUserIds.count }
}

enum AscendTogetherAPIError: LocalizedError {
    case configuration
    case notAuthenticated
    case invalidResponse
    case server(String)

    var errorDescription: String? {
        switch self {
        case .configuration: "This feature isn't available right now."
        case .notAuthenticated: "Sign in again to continue."
        case .invalidResponse, .server: "Something went wrong. Please try again."
        }
    }
}

actor AscendTogetherAPI {
    private let session: URLSession
    private let baseURLOverride: URL?
    private let encoder = JSONEncoder()
    private let decoder: JSONDecoder

    init(baseURL: URL? = nil, session: URLSession = .shared) {
        baseURLOverride = baseURL
        self.session = session
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let value = try container.decode(String.self)
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = formatter.date(from: value) ?? ISO8601DateFormatter().date(from: value) { return date }
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Invalid date")
        }
        self.decoder = decoder
    }

    func createInvite() async throws -> GrowthInviteDTO {
        try await request(path: "invites", method: "POST", body: ["schemaVersion": 1, "expiresInHours": 168])
    }

    func acceptInvite(code: String) async throws -> GrowthPartnershipDTO {
        try await request(
            path: "invites/accept",
            method: "POST",
            body: AcceptInviteBody(schemaVersion: 1, code: code)
        )
    }

    func partnerships() async throws -> [GrowthPartnershipDTO] {
        try await request(path: "partnerships", method: "GET", bodyData: nil)
    }

    func inbox() async throws -> [GrowthEncouragementDTO] {
        try await request(path: "encouragements/inbox", method: "GET", bodyData: nil)
    }

    func challenges() async throws -> [GrowthChallengeDTO] {
        try await request(path: "challenges", method: "GET", bodyData: nil)
    }

    func createChallenge(participantUserIDs: [String], title: String, target: Int, weekStartKey: String) async throws -> GrowthChallengeDTO {
        try await request(
            path: "challenges",
            method: "POST",
            body: CreateChallengeBody(
                schemaVersion: 1,
                participantUserIds: participantUserIDs,
                title: title,
                targetMeaningfulDays: target,
                weekStartKey: weekStartKey
            )
        )
    }

    func recordChallengeProgress(challengeID: String, dateKey: String) async throws {
        let _: ChallengeProgressResponse = try await request(
            path: "challenges/\(safe(challengeID))/progress",
            method: "POST",
            body: ChallengeProgressBody(schemaVersion: 1, dateKey: dateKey)
        )
    }

    func updatePermissions(partnershipID: String, permissions: PartnerSharePermissions) async throws {
        let body = PermissionsBody(schemaVersion: 1, showedUpToday: permissions.showUpToday, consistency: permissions.consistency, routineCompletion: permissions.routineCompletion, selectedMilestoneIds: Array(permissions.selectedMilestoneIDs))
        let _: EmptyResponse = try await request(path: "partnerships/\(safe(partnershipID))/permissions", method: "PATCH", body: body)
    }

    func sendEncouragement(recipientUserID: String, kind: String = "keep_going") async throws {
        let body = EncouragementBody(schemaVersion: 1, recipientUserId: recipientUserID, kind: kind)
        let _: GrowthEncouragementDTO = try await request(path: "encouragements", method: "POST", body: body)
    }

    func leave(partnershipID: String) async throws {
        let _: EmptyResponse = try await request(path: "partnerships/\(safe(partnershipID))", method: "DELETE", bodyData: nil)
    }

    func block(userID: String) async throws {
        let _: EmptyResponse = try await request(path: "blocks/\(safe(userID))", method: "POST", bodyData: Data("{\"schemaVersion\":1}".utf8))
    }

    func deleteAccountData() async throws {
        let _: EmptyResponse = try await request(path: "me", method: "DELETE", bodyData: nil)
    }

    private func request<Response: Decodable, Body: Encodable>(path: String, method: String, body: Body) async throws -> Response {
        try await request(path: path, method: method, bodyData: try encoder.encode(body))
    }

    private func request<Response: Decodable>(path: String, method: String, bodyData: Data?) async throws -> Response {
        guard let configured = baseURLOverride ?? AIscendChatConfiguration.live.apiBaseURL else { throw AscendTogetherAPIError.configuration }
        var base = configured.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if base.hasSuffix("/api/face_scan") { base = String(base.dropLast("/face_scan".count)) }
        if !base.hasSuffix("/api") { base += "/api" }
        guard let url = URL(string: base + "/growth/social/" + path) else { throw AscendTogetherAPIError.configuration }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 30
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let bodyData {
            request.httpBody = bodyData
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let credentials = try await credentials()
        request.setValue("Bearer \(credentials.idToken)", forHTTPHeaderField: "Authorization")
        request.setValue(credentials.appCheckToken, forHTTPHeaderField: "X-Firebase-AppCheck")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw AscendTogetherAPIError.invalidResponse }
        guard 200..<300 ~= http.statusCode else {
            let detail = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["detail"] as? String
            throw AscendTogetherAPIError.server(detail ?? "request_failed")
        }
        if Response.self == EmptyResponse.self, data.isEmpty || String(data: data, encoding: .utf8) == "null" {
            return EmptyResponse() as! Response
        }
        return try decoder.decode(Response.self, from: data)
    }

    private func credentials() async throws -> (idToken: String, appCheckToken: String) {
        #if canImport(FirebaseAuth) && canImport(FirebaseAppCheck)
        guard let user = Auth.auth().currentUser else { throw AscendTogetherAPIError.notAuthenticated }
        async let idToken = user.getIDToken(forcingRefresh: false)
        async let appCheckToken = Self.appCheckToken()
        return try await (idToken, appCheckToken)
        #else
        throw AscendTogetherAPIError.notAuthenticated
        #endif
    }

    #if canImport(FirebaseAppCheck)
    private static func appCheckToken() async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            AppCheck.appCheck().token(forcingRefresh: false) { token, error in
                if let error { continuation.resume(throwing: error) }
                else if let token { continuation.resume(returning: token.token) }
                else { continuation.resume(throwing: AscendTogetherAPIError.notAuthenticated) }
            }
        }
    }
    #endif

    private func safe(_ value: String) -> String {
        value.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? value
    }

    private struct PermissionsBody: Encodable { let schemaVersion: Int; let showedUpToday: Bool; let consistency: Bool; let routineCompletion: Bool; let selectedMilestoneIds: [String] }
    private struct AcceptInviteBody: Encodable { let schemaVersion: Int; let code: String }
    private struct EncouragementBody: Encodable { let schemaVersion: Int; let recipientUserId: String; let kind: String }
    private struct CreateChallengeBody: Encodable { let schemaVersion: Int; let participantUserIds: [String]; let title: String; let targetMeaningfulDays: Int; let weekStartKey: String }
    private struct ChallengeProgressBody: Encodable { let schemaVersion: Int; let dateKey: String }
    private struct ChallengeProgressResponse: Decodable { let challengeId: String; let progressByUserId: [String: Int]; let completed: Bool }
    private struct EmptyResponse: Codable { init() {} }
}

//
//  ReferralService.swift
//  AIscend
//

import Foundation

#if canImport(FirebaseAuth)
import FirebaseAuth
#endif

actor ReferralService {
    private let baseURL = URL(string: "https://aiscend-referral-764650279068.europe-west1.run.app")!
    private let session: URLSession
    private let decoder: JSONDecoder
    private let encoder: JSONEncoder

    init(session: URLSession = .shared) {
        self.session = session
        self.decoder = JSONDecoder()
        self.encoder = JSONEncoder()
    }

    func createReferralCode() async throws -> ReferralCodeResponse {
        try await request(
            path: "/referrals/create-code",
            method: "POST",
            body: EmptyReferralRequest(),
            responseType: ReferralCodeResponse.self
        )
    }

    func activateReferral(referralCodeUsed: String) async throws -> ReferralActivationResponse {
        let cleanedCode = referralCodeUsed.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !cleanedCode.isEmpty else {
            throw ReferralServiceError.invalidReferralCode
        }

        return try await request(
            path: "/referrals/activate",
            method: "POST",
            body: ReferralActivationRequest(referralCodeUsed: cleanedCode),
            responseType: ReferralActivationResponse.self
        )
    }

    func redeemRewards() async throws -> ReferralRedeemResponse {
        try await request(
            path: "/referrals/redeem-rewards",
            method: "POST",
            body: EmptyReferralRequest(),
            responseType: ReferralRedeemResponse.self
        )
    }

    func fetchAccessStatus() async throws -> ReferralAccessStatus {
        try await request(
            path: "/referrals/access-status",
            method: "GET",
            body: Optional<EmptyReferralRequest>.none,
            responseType: ReferralAccessStatus.self
        )
    }
}

extension ReferralService {
    enum ReferralServiceError: LocalizedError, Equatable {
        case missingFirebaseUser
        case missingIDToken
        case invalidReferralCode
        case invalidResponse
        case backend(statusCode: Int, message: String)

        var errorDescription: String? {
            switch self {
            case .missingFirebaseUser:
                return "Sign in before using referrals."
            case .missingIDToken:
                return "Your secure session could not be verified. Please sign in again."
            case .invalidReferralCode:
                return "Enter a valid referral code."
            case .invalidResponse:
                return "AIscend could not read the referral response. Please try again."
            case .backend(_, let message):
                return message
            }
        }
    }
}

private extension ReferralService {
    struct EmptyReferralRequest: Encodable {}

    struct ReferralActivationRequest: Encodable {
        let referralCodeUsed: String
        let referral_code_used: String

        init(referralCodeUsed: String) {
            self.referralCodeUsed = referralCodeUsed
            self.referral_code_used = referralCodeUsed
        }
    }

    func request<RequestBody: Encodable, ResponseBody: Decodable>(
        path: String,
        method: String,
        body: RequestBody?,
        responseType: ResponseBody.Type
    ) async throws -> ResponseBody {
        let idToken = try await currentIDToken()

        let normalizedPath = path.hasPrefix("/") ? String(path.dropFirst()) : path
        var request = URLRequest(url: baseURL.appendingPathComponent(normalizedPath))
        request.httpMethod = method
        request.timeoutInterval = 30
        request.setValue("Bearer \(idToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try encoder.encode(body)
        }

        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw ReferralServiceError.invalidResponse
        }

        guard (200..<300).contains(httpResponse.statusCode) else {
            throw ReferralServiceError.backend(
                statusCode: httpResponse.statusCode,
                message: backendMessage(from: data, statusCode: httpResponse.statusCode)
            )
        }

        do {
            return try decoder.decode(ResponseBody.self, from: data)
        } catch {
            throw ReferralServiceError.invalidResponse
        }
    }

    func currentIDToken() async throws -> String {
        #if canImport(FirebaseAuth)
        guard let user = Auth.auth().currentUser else {
            throw ReferralServiceError.missingFirebaseUser
        }

        let token = try await user.getIDToken(forcingRefresh: true)
        guard !token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ReferralServiceError.missingIDToken
        }

        return token
        #else
        throw ReferralServiceError.missingFirebaseUser
        #endif
    }

    func backendMessage(from data: Data, statusCode: Int) -> String {
        if let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            for key in ["error", "message", "detail"] {
                if let value = object[key] as? String {
                    let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty {
                        return Self.cleanMessage(trimmed)
                    }
                }
            }
        }

        switch statusCode {
        case 400:
            return "That referral code could not be used."
        case 401, 403:
            return "Your session needs a refresh. Please sign in again."
        case 404:
            return "That referral code was not found."
        case 409:
            return "This referral has already been processed."
        case 500...599:
            return "AIscend referrals are temporarily unavailable. Please try again soon."
        default:
            return "The referral request could not be completed."
        }
    }

    static func cleanMessage(_ message: String) -> String {
        let lowercased = message.lowercased()

        if lowercased.contains("self") && lowercased.contains("referral") {
            return "You cannot use your own referral code."
        }

        if lowercased.contains("already") && lowercased.contains("activ") {
            return "This referral has already been activated."
        }

        if lowercased.contains("first chat") || lowercased.contains("first_chat") {
            return "Complete your first AI chat to activate this code."
        }

        if lowercased.contains("invalid") {
            return "That referral code is not valid."
        }

        return message
    }
}

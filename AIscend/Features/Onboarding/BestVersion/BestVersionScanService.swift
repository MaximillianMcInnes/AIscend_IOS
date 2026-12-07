//
//  BestVersionScanService.swift
//  AIscend
//

import Foundation
import OSLog

struct BestVersionPreauthStartRequest: Encodable, Sendable {
    let deviceID: String?

    enum CodingKeys: String, CodingKey {
        case deviceID = "device_id"
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        if let deviceID {
            try container.encode(deviceID, forKey: .deviceID)
        } else {
            try container.encodeNil(forKey: .deviceID)
        }
    }
}

struct BestVersionPreauthStartResponse: Decodable, Equatable, Sendable {
    let success: Bool
    let sessionID: String
    let preauthToken: String
    let expiresInSeconds: Int

    enum CodingKeys: String, CodingKey {
        case success
        case sessionID = "sessionId"
        case preauthToken
        case expiresInSeconds
    }
}

struct BestVersionScanRequest: Encodable, Sendable {
    let imageURL: String
    let sessionID: String
    let preauthToken: String
    let userImprovements: [String]
    let userGoals: [String]
    let userLookmodels: [String]

    enum CodingKeys: String, CodingKey {
        case imageURL = "image_url"
        case sessionID = "session_id"
        case preauthToken = "preauth_token"
        case userImprovements = "user_improvements"
        case userGoals = "user_goals"
        case userLookmodels = "user_lookmodels"
    }
}

struct BestVersionScanResponse: Decodable, Equatable, Sendable {
    let success: Bool
    let scanID: String
    let sessionID: String
    let originalImageURL: String
    let generatedImageURL: String

    enum CodingKeys: String, CodingKey {
        case success
        case scanID = "scanId"
        case sessionID = "sessionId"
        case originalImageURL = "originalImageUrl"
        case generatedImageURL = "generatedImageUrl"
        case scanIDSnake = "scan_id"
        case sessionIDSnake = "session_id"
        case originalImageURLSnake = "original_image_url"
        case generatedImageURLSnake = "generated_image_url"
    }

    init(
        success: Bool,
        scanID: String,
        sessionID: String,
        originalImageURL: String,
        generatedImageURL: String
    ) {
        self.success = success
        self.scanID = scanID
        self.sessionID = sessionID
        self.originalImageURL = originalImageURL
        self.generatedImageURL = generatedImageURL
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        success = try container.decode(Bool.self, forKey: .success)
        scanID = try container.decodeString(for: .scanID, fallback: .scanIDSnake)
        sessionID = try container.decodeString(for: .sessionID, fallback: .sessionIDSnake)
        originalImageURL = try container.decodeString(for: .originalImageURL, fallback: .originalImageURLSnake)
        generatedImageURL = try container.decodeString(for: .generatedImageURL, fallback: .generatedImageURLSnake)
    }
}

private extension KeyedDecodingContainer where Key == BestVersionScanResponse.CodingKeys {
    func decodeString(for key: Key, fallback: Key) throws -> String {
        if let value = try decodeIfPresent(String.self, forKey: key) {
            return value
        }

        return try decode(String.self, forKey: fallback)
    }
}

protocol BestVersionScanServiceProtocol: Sendable {
    func uploadBestVersionImage(_ imageData: Data, deviceID: String) async throws -> String
    func generateBestVersionScan(
        imageURL: String,
        userImprovements: [String],
        userGoals: [String],
        userLookmodels: [String],
        deviceID: String?
    ) async throws -> BestVersionScanResponse
    func generateBestVersionScan(
        imageData: Data,
        userImprovements: [String],
        userGoals: [String],
        userLookmodels: [String],
        deviceID: String
    ) async throws -> BestVersionScanResponse
}

actor BestVersionScanService: BestVersionScanServiceProtocol {
    private let apiClient: BestVersionAPIClient
    private let uploadService: FirebaseImageUploadServiceProtocol

    init(
        configuration: BestVersionScanConfiguration = .live,
        session: URLSession? = nil,
        uploadService: FirebaseImageUploadServiceProtocol = FirebaseImageUploadService()
    ) {
        self.apiClient = BestVersionAPIClient(configuration: configuration, session: session)
        self.uploadService = uploadService
    }

    func uploadBestVersionImage(_ imageData: Data, deviceID: String) async throws -> String {
        let authContext: FirebaseImageUploadContext
        do {
            authContext = try await uploadService.authContext(fallbackEmail: nil)
        } catch FirebaseImageUploadError.notAuthenticated {
            // Onboarding runs before sign-in, with no Firebase user: use the preauth/ path the
            // Storage rules allow. AuthSessionStore moves the preview onto the account at sign-in.
            return try await uploadService.uploadPreauthJPEGImage(
                imageData,
                deviceID: deviceID,
                folder: "best-version",
                kind: "face"
            )
        }
        return try await uploadService.uploadJPEGImage(
            imageData,
            userID: authContext.userID,
            folder: "best-version",
            kind: "face"
        )
    }

    func generateBestVersionScan(
        imageURL: String,
        userImprovements: [String],
        userGoals: [String],
        userLookmodels: [String],
        deviceID: String?
    ) async throws -> BestVersionScanResponse {
        let response = try await apiClient.generateBestVersionScan(
            imageURL: imageURL,
            userImprovements: userImprovements,
            userGoals: userGoals,
            userLookmodels: userLookmodels,
            deviceID: deviceID
        )

        do {
            let authContext = try await uploadService.authContext(fallbackEmail: nil)
            try await AuthenticatedBestVersionPreviewStore.save(
                response: response,
                sourceImageURL: imageURL,
                context: authContext
            )
        } catch {
            #if DEBUG
            print("AIscend could not attach the Best Version preview to the signed-in account:", error.localizedDescription)
            #endif
        }

        return response
    }

    func generateBestVersionScan(
        imageData: Data,
        userImprovements: [String],
        userGoals: [String],
        userLookmodels: [String],
        deviceID: String
    ) async throws -> BestVersionScanResponse {
        let imageURL = try await uploadBestVersionImage(imageData, deviceID: deviceID)

        return try await generateBestVersionScan(
            imageURL: imageURL,
            userImprovements: userImprovements,
            userGoals: userGoals,
            userLookmodels: userLookmodels,
            deviceID: deviceID
        )
    }
}

struct BestVersionScanConfiguration: Sendable {
    let baseURL: URL?

    static let productionBaseURL = URL(string: "https://aiscend-best-version-api-764650279068.europe-west1.run.app")

    static let live = BestVersionScanConfiguration(
        baseURL: normalizedBaseURL(
            from: urlValue(for: "AISCEND_BEST_VERSION_API_URL")
                ?? urlValue(for: "BEST_VERSION_API_URL")
                ?? productionBaseURL
        )
    )

    private static func normalizedBaseURL(from url: URL?) -> URL? {
        guard let url,
              var components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        else {
            return nil
        }

        let trimmedPath = components.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if trimmedPath == "improvement" {
            components.path = ""
        } else if trimmedPath == "preauth/start" {
            components.path = ""
        }

        return components.url
    }

    private static func urlValue(for key: String) -> URL? {
        if let environmentValue = ProcessInfo.processInfo.environment[key]?.trimmingCharacters(in: .whitespacesAndNewlines),
           !environmentValue.isEmpty,
           let url = URL(string: environmentValue)
        {
            return url
        }

        guard let infoValue = Bundle.main.object(forInfoDictionaryKey: key) as? String else {
            return nil
        }

        let trimmed = infoValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.hasPrefix("$(") else {
            return nil
        }

        return URL(string: trimmed)
    }
}

actor BestVersionAPIClient {
    private static let requestTimeoutNanoseconds: UInt64 = 240_000_000_000
    private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "uk.co.aiscend.AIscend",
        category: "BestVersionScan"
    )

    private let configuration: BestVersionScanConfiguration
    private let session: URLSession
    /// No injected session: the long `improvement` call goes through the background URLSession.
    private let usesBackgroundTransport: Bool

    init(configuration: BestVersionScanConfiguration = .live, session: URLSession? = nil) {
        self.configuration = configuration
        self.session = session ?? Self.makeLongRunningSession()
        self.usesBackgroundTransport = session == nil
        if let baseURL = configuration.baseURL {
            Self.logger.info("Best Version API base URL: \(baseURL.absoluteString, privacy: .public)")
        } else {
            Self.logger.error("Best Version API base URL is missing")
        }
    }

    func startPreauthSession(deviceID: String?) async throws -> BestVersionPreauthStartResponse {
        let endpointURL = try endpoint(path: "preauth/start")
        let body = BestVersionPreauthStartRequest(
            deviceID: deviceID?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        )

        let data = try await sendJSONRequest(to: endpointURL, body: body)

        do {
            let decoded = try JSONDecoder().decode(BestVersionPreauthStartResponse.self, from: data)
            guard decoded.success,
                  decoded.sessionID.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty != nil,
                  decoded.preauthToken.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty != nil
            else {
                throw BestVersionScanError.preauthStartFailed
            }
            return decoded
        } catch let error as BestVersionScanError {
            throw error
        } catch {
            throw BestVersionScanError.preauthStartFailed
        }
    }

    func generateBestVersionScan(
        imageURL rawImageURL: String,
        userImprovements: [String],
        userGoals: [String],
        userLookmodels: [String],
        deviceID: String?
    ) async throws -> BestVersionScanResponse {
        let imageURL = try Self.validatedDownloadURL(rawImageURL)
        let cleanImprovements = BestVersionInputSanitizer.sanitized(userImprovements)
        let cleanGoals = BestVersionInputSanitizer.sanitized(userGoals)
        let cleanLookmodels = BestVersionInputSanitizer.sanitized(userLookmodels, limit: 5)

        let firstSession = try await startPreauthSession(deviceID: deviceID)

        do {
            let response = try await performImprovement(
                imageURL: imageURL,
                sessionID: firstSession.sessionID,
                preauthToken: firstSession.preauthToken,
                userImprovements: cleanImprovements,
                userGoals: cleanGoals,
                userLookmodels: cleanLookmodels
            )
            await persistGeneratedPreview(response, deviceID: deviceID, imageURL: imageURL)
            return response
        } catch let error as BestVersionScanError where error.isExpiredPreauthToken {
            let retrySession = try await startPreauthSession(deviceID: deviceID)
            let response = try await performImprovement(
                imageURL: imageURL,
                sessionID: retrySession.sessionID,
                preauthToken: retrySession.preauthToken,
                userImprovements: cleanImprovements,
                userGoals: cleanGoals,
                userLookmodels: cleanLookmodels
            )
            await persistGeneratedPreview(response, deviceID: deviceID, imageURL: imageURL)
            return response
        }
    }

    private func persistGeneratedPreview(
        _ response: BestVersionScanResponse,
        deviceID: String?,
        imageURL: String
    ) async {
        guard let deviceID = deviceID?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty else {
            return
        }

        PreauthImageUploadStore.cacheGeneratedPreview(
            response: response,
            deviceID: deviceID,
            imageURL: imageURL
        )

        #if canImport(FirebaseFirestore)
        do {
            try await PreauthImageUploadStore.markGenerated(
                response: response,
                deviceID: deviceID,
                imageURL: imageURL
            )
        } catch {
            #if DEBUG
            print("AIscend preauth preview generation record update failed:", error.localizedDescription)
            #endif
        }
        #endif
    }
}

enum BestVersionInputSanitizer {
    static func sanitized(_ values: [String], limit: Int? = nil) -> [String] {
        var seen = Set<String>()
        var result: [String] = []

        for value in values {
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let cleanValue = trimmed.nilIfEmpty else {
                continue
            }

            let key = cleanValue.lowercased()
            guard !seen.contains(key) else {
                continue
            }

            seen.insert(key)
            result.append(cleanValue)

            if let limit, result.count >= limit {
                break
            }
        }

        return result
    }
}

private extension BestVersionAPIClient {
    static func makeLongRunningSession() -> URLSession {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 240
        configuration.timeoutIntervalForResource = 300
        configuration.waitsForConnectivity = true
        return URLSession(configuration: configuration)
    }

    func endpoint(path: String) throws -> URL {
        guard let baseURL = configuration.baseURL,
              let scheme = baseURL.scheme?.lowercased(),
              ["http", "https"].contains(scheme),
              baseURL.host?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty != nil
        else {
            throw BestVersionScanError.missingEndpoint
        }

        return baseURL.appendingPathComponent(path)
    }

    func performImprovement(
        imageURL: String,
        sessionID: String,
        preauthToken: String,
        userImprovements: [String],
        userGoals: [String],
        userLookmodels: [String]
    ) async throws -> BestVersionScanResponse {
        guard sessionID.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty != nil else {
            throw BestVersionScanError.preauthStartFailed
        }

        guard preauthToken.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty != nil else {
            throw BestVersionScanError.missingPreauthToken
        }

        let body = BestVersionScanRequest(
            imageURL: imageURL,
            sessionID: sessionID,
            preauthToken: preauthToken,
            userImprovements: userImprovements,
            userGoals: userGoals,
            userLookmodels: userLookmodels
        )

        let data = try await sendJSONRequest(
            to: try endpoint(path: "improvement"),
            body: body,
            inBackground: usesBackgroundTransport
        )

        do {
            let decoded = try JSONDecoder().decode(BestVersionScanResponse.self, from: data)
            guard decoded.success,
                  decoded.scanID.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty != nil,
                  decoded.sessionID.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty != nil,
                  decoded.originalImageURL.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty != nil,
                  decoded.generatedImageURL.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty != nil
            else {
                throw BestVersionScanError.invalidResponse
            }
            return decoded
        } catch let error as BestVersionScanError {
            throw error
        } catch {
            throw BestVersionScanError.invalidResponse
        }
    }

    func sendJSONRequest<Body: Encodable>(to endpointURL: URL, body: Body, inBackground: Bool = false) async throws -> Data {
        var request = URLRequest(url: endpointURL)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 240
        request.httpBody = try JSONEncoder().encode(body)
        await AppCheckRequestSigner.sign(&request)

        let startedAt = Date()
        Self.logger.info("Best Version request started: \(endpointURL.absoluteString, privacy: .public)")

        let data: Data
        let response: URLResponse
        do {
            // The background session has its own resource timeout; the sleep-based one below
            // would fire on return from a long suspension even if the response is ready.
            (data, response) = inBackground
                ? try await BestVersionBackgroundTransport.shared.data(for: request)
                : try await Self.data(for: request, using: session)
        } catch is CancellationError {
            Self.logger.info("Best Version request cancelled for \(endpointURL.absoluteString, privacy: .public)")
            throw CancellationError()
        } catch let error as URLError where error.code == .cancelled {
            Self.logger.info("Best Version request cancelled for \(endpointURL.absoluteString, privacy: .public)")
            throw CancellationError()
        } catch let error as URLError {
            Self.logger.error("Best Version transport error for \(endpointURL.absoluteString, privacy: .public): \(error.localizedDescription, privacy: .public)")
            throw BestVersionScanError.network(Self.transportMessage(for: error))
        } catch let error as BestVersionScanError {
            Self.logger.error("Best Version request error for \(endpointURL.absoluteString, privacy: .public): \(String(describing: error), privacy: .public)")
            throw error
        } catch {
            Self.logger.error("Best Version unknown request error for \(endpointURL.absoluteString, privacy: .public): \(error.localizedDescription, privacy: .public)")
            throw BestVersionScanError.network("Connection issue. Please check your internet and try again.")
        }

        guard let httpResponse = response as? HTTPURLResponse else {
            Self.logger.error("Best Version response was not HTTP for \(endpointURL.absoluteString, privacy: .public)")
            throw BestVersionScanError.invalidResponse
        }

        let elapsedMilliseconds = Int(Date().timeIntervalSince(startedAt) * 1_000)
        Self.logger.info("Best Version response: \(httpResponse.statusCode, privacy: .public) from \(endpointURL.absoluteString, privacy: .public) in \(elapsedMilliseconds, privacy: .public)ms")

        guard (200..<300).contains(httpResponse.statusCode) else {
            let backendMessage = Self.backendMessage(from: data, statusCode: httpResponse.statusCode)
            Self.logger.error("Best Version backend error \(httpResponse.statusCode, privacy: .public): \(backendMessage, privacy: .public)")
            throw BestVersionScanError.backend(
                statusCode: httpResponse.statusCode,
                message: backendMessage
            )
        }

        return data
    }

    static func data(for request: URLRequest, using session: URLSession) async throws -> (Data, URLResponse) {
        try await withThrowingTaskGroup(of: (Data, URLResponse).self) { group in
            group.addTask {
                try await session.data(for: request)
            }

            group.addTask {
                try await Task.sleep(nanoseconds: requestTimeoutNanoseconds)
                throw BestVersionScanError.timeout
            }

            guard let result = try await group.next() else {
                throw BestVersionScanError.invalidResponse
            }

            group.cancelAll()
            return result
        }
    }

    static func validatedDownloadURL(_ rawURL: String) throws -> String {
        let trimmed = rawURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              ["http", "https"].contains(scheme),
              url.host?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty != nil
        else {
            throw BestVersionScanError.invalidImageURL
        }

        return trimmed
    }

    static func transportMessage(for error: URLError) -> String {
        switch error.code {
        case .notConnectedToInternet, .networkConnectionLost:
            return "Connection issue. Please check your internet and try again."
        case .timedOut:
            return "The preview is taking longer than expected. Try again with a stable connection."
        case .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed:
            return "Connection issue. Please check your internet and try again."
        default:
            return "Connection issue. Please check your internet and try again."
        }
    }

    static func backendMessage(from data: Data, statusCode: Int) -> String {
        if let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            for key in ["detail", "error", "message"] {
                if let message = object[key] as? String,
                   !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    return message
                }

                if let details = object[key] as? [[String: Any]] {
                    let messages = details.compactMap { detail -> String? in
                        guard let message = detail["msg"] as? String else {
                            return nil
                        }

                        if let location = detail["loc"] as? [Any] {
                            let path = location.compactMap { component -> String? in
                                if let component = component as? String {
                                    return component
                                }

                                if let component = component as? Int {
                                    return String(component)
                                }

                                return nil
                            }
                            .filter { $0 != "body" }
                            .joined(separator: ".")

                            if !path.isEmpty {
                                return "\(path): \(message)"
                            }
                        }

                        return message
                    }
                    if !messages.isEmpty {
                        return messages.joined(separator: "\n")
                    }
                }
            }
        }

        switch statusCode {
        case 400:
            return "BAD_REQUEST"
        case 401:
            return "INVALID_PREAUTH_TOKEN"
        case 429:
            return "RATE_LIMITED"
        default:
            return "GENERATION_FAILED"
        }
    }
}

enum BestVersionScanError: LocalizedError, Equatable {
    case missingEndpoint
    case missingImageURL
    case missingPreauthToken
    case preauthStartFailed
    case invalidImageURL
    case localFaceValidation(String)
    case upload(String)
    case network(String)
    case timeout
    case backend(statusCode: Int, message: String)
    case invalidResponse

    var errorDescription: String? {
        recoveryMessage
    }

    var recoveryMessage: String {
        switch self {
        case .missingEndpoint:
            "Something went wrong while preparing your scan."
        case .missingImageURL:
            "We couldn't read that image. Please upload it again."
        case .missingPreauthToken, .preauthStartFailed:
            "Our preview server didn't open a session for you. That's on our side, not your connection."
        case .invalidImageURL:
            "We couldn't read that image. Please upload it again."
        case .localFaceValidation(let message):
            message
        case .upload(let message):
            message
        case .network:
            "Connection issue. Please check your internet and try again."
        case .timeout:
            "The preview is taking longer than expected. Please try again in a moment."
        case .backend(let statusCode, let message):
            Self.userFacingBackendMessage(statusCode: statusCode, detail: message)
        case .invalidResponse:
            "Something went wrong while generating your result."
        }
    }

    /// The photo itself is the problem (local check or the server's 400), so retrying won't help.
    var isFaceDetectionFailure: Bool {
        switch self {
        case .localFaceValidation, .backend(statusCode: 400, message: _):
            return true
        default:
            return false
        }
    }

    var isExpiredPreauthToken: Bool {
        guard case .backend(let statusCode, let message) = self else {
            return false
        }

        let normalized = message.lowercased()
        return statusCode == 401
            && (normalized.contains("preauth")
                || normalized.contains("token")
                || normalized.contains("expired")
                || normalized.contains("used")
                || normalized.contains("invalid"))
    }

    private static func userFacingBackendMessage(statusCode: Int, detail: String) -> String {
        let normalized = detail.lowercased()

        if statusCode == 429 {
            return "Too many attempts. Please wait a moment and try again."
        }

        if statusCode == 400 {
            if normalized.contains("face") {
                return "We couldn't find exactly one clear face in that photo. Try another one."
            }

            if normalized.contains("url must point to an image")
                || normalized.contains("invalid image")
                || normalized.contains("cannot be downloaded")
                || normalized.contains("could not download") {
                return "We couldn't read that image. Please upload it again."
            }

            if normalized.contains("image too large")
                || normalized.contains("too large") {
                return "Please upload a smaller image or compress it before trying again."
            }

            return "We couldn't read that image. Please upload it again."
        }

        if statusCode == 401 {
            return "Our preview server turned the request down. That's on our side, not your connection."
        }

        if statusCode >= 500 {
            return "Our preview server is busy or waking up. That's on our side, not your connection."
        }

        return "Something went wrong while generating your result."
    }
}

private extension String {
    var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}

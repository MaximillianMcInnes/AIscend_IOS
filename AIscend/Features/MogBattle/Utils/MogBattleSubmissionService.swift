//
//  MogBattleSubmissionService.swift
//  AIscend
//

import Foundation

#if canImport(FirebaseAuth)
import FirebaseAuth
#endif

struct MogBattleScanRequest {
    let person1_image: Data
    let person2_image: Data
    let userId: String?
    let authToken: String?
    let gender1: String?
    let gender2: String?

    init(
        person1_image: Data,
        person2_image: Data,
        userId: String?,
        authToken: String?,
        gender1: String? = nil,
        gender2: String? = nil
    ) {
        self.person1_image = person1_image
        self.person2_image = person2_image
        self.userId = userId
        self.authToken = authToken
        self.gender1 = gender1
        self.gender2 = gender2
    }
}

enum MogBattleRunStage: String, CaseIterable, Equatable, Sendable {
    case preparing
    case uploading
    case comparing
    case revealing

    var title: String {
        switch self {
        case .preparing:
            "Preparing photos"
        case .uploading:
            "Uploading contenders"
        case .comparing:
            "Comparing faces"
        case .revealing:
            "Revealing winner"
        }
     }

    var detail: String {
        switch self {
        case .preparing:
            "Locking both confirmed images before the round starts."
        case .uploading:
            "Sending both battle photos in parallel."
        case .comparing:
            "AIscend is scoring the matchup."
        case .revealing:
            "Building the final verdict."
        }
    }
}

struct MogBattleScanSubmission: Equatable {
    let requestID: String
    let status: Status
    let result: MogBattleResult

    enum Status: Equatable {
        case completed
    }
}

enum MogBattleJSONValue: Codable, Equatable, Sendable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case object([String: MogBattleJSONValue])
    case array([MogBattleJSONValue])
    case null

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()

        if container.decodeNil() {
            self = .null
        } else if let bool = try? container.decode(Bool.self) {
            self = .bool(bool)
        } else if let number = try? container.decode(Double.self) {
            self = .number(number)
        } else if let string = try? container.decode(String.self) {
            self = .string(string)
        } else if let array = try? container.decode([MogBattleJSONValue].self) {
            self = .array(array)
        } else {
            self = .object(try container.decode([String: MogBattleJSONValue].self))
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .string(let value):
            try container.encode(value)
        case .number(let value):
            try container.encode(value)
        case .bool(let value):
            try container.encode(value)
        case .object(let value):
            try container.encode(value)
        case .array(let value):
            try container.encode(value)
        case .null:
            try container.encodeNil()
        }
    }

    var doubleValue: Double? {
        switch self {
        case .number(let value):
            value
        case .string(let value):
            Double(value.trimmingCharacters(in: .whitespacesAndNewlines))
        case .bool, .object, .array, .null:
            nil
        }
    }

    var shortDisplayValue: String? {
        switch self {
        case .string(let value):
            value.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        case .number(let value):
            MogBattleNumberFormatter.score(value)
        case .bool(let value):
            value ? "Yes" : "No"
        case .object(let object):
            "\(object.count) fields"
        case .array(let array):
            "\(array.count) items"
        case .null:
            nil
        }
    }
}

enum MogBattleSubmissionError: LocalizedError, Equatable {
    case missingEndpoint
    case missingAuth
    case offline
    case upload(String)
    case network(String)
    case timeout
    case backend(statusCode: Int, code: String?, message: String)
    /// The server rejected one contender's photo specifically.
    case photoRejected(slot: MogBattleParticipantSlot, code: String?, message: String)
    case invalidResponse

    var errorDescription: String? {
        switch self {
        case .missingEndpoint:
            "Mog Battle is not configured yet."
        case .missingAuth:
            "Sign in again before starting a Mog Battle."
        case .offline:
            "No internet connection. Reconnect, then tap Retry Battle. Your photos are still here."
        case .upload(let message), .network(let message):
            message
        case .timeout:
            "The battle is taking longer than expected. Try again with a stable connection."
        case .backend(_, let code, let message):
            Self.userMessage(for: code, fallback: message)
        case .photoRejected(let slot, let code, let message):
            "\(slot.contenderTitle)'s photo was rejected. \(Self.userMessage(for: code, fallback: message))"
        case .invalidResponse:
            "AIscend could not read the battle result. Please try again."
        }
    }

    static func message(for error: Error) -> String {
        if let localizedError = error as? LocalizedError,
           let message = localizedError.errorDescription,
           !message.isEmpty {
            return message
        }

        return "Mog Battle failed. Please try again."
    }

    private static let photoErrorCodes: Set<String> = [
        "INVALID_INPUT", "INVALID_IMAGE", "NO_FACE_DETECTED", "MULTIPLE_FACES_DETECTED", "LANDMARK_EXTRACTION_FAILED"
    ]

    /// Works out which contender a backend photo error is about from its code,
    /// message, and details (e.g. `image_2`, `Image2URL`, `person 1`). Returns nil
    /// when it is not a photo error or the server named both/neither image.
    static func rejectedSlot(statusCode: Int, code: String?, message: String, details: String?) -> MogBattleParticipantSlot? {
        let isPhotoError = code.map { photoErrorCodes.contains($0.uppercased()) } ?? [400, 422].contains(statusCode)
        guard isPhotoError else { return nil }

        let text = [code, message, details].compactMap { $0 }.joined(separator: " ").lowercased()
        let mentionsFirst = text.range(
            of: #"\b(image|person|contender|photo|face|img)[\s_-]?(1|one)(?![0-9])|\bfirst (image|photo|face|person)\b"#,
            options: .regularExpression
        ) != nil
        let mentionsSecond = text.range(
            of: #"\b(image|person|contender|photo|face|img)[\s_-]?(2|two)(?![0-9])|\bsecond (image|photo|face|person)\b"#,
            options: .regularExpression
        ) != nil

        switch (mentionsFirst, mentionsSecond) {
        case (true, false): return .person1
        case (false, true): return .person2
        default: return nil
        }
    }

    private static func userMessage(for code: String?, fallback: String) -> String {
        switch code?.uppercased() {
        case "INVALID_INPUT":
            "Check both photos and try again."
        case "INVALID_IMAGE":
            "Upload a clearer supported image."
        case "NO_FACE_DETECTED":
            "Use a clearer single-face image."
        case "MULTIPLE_FACES_DETECTED":
            "Use an image with only one face."
        case "LANDMARK_EXTRACTION_FAILED":
            "Use a better lit photo with an unobstructed face."
        case "MISSING_AUTH", "BAD_AUTH":
            "Your session expired. Sign in again, then rerun the battle."
        case "VALIDATION_ERROR":
            "Something went wrong preparing the battle. Re-select both photos and try again."
        case "MODEL_FAILURE":
            "The comparison model hit an issue. Try again in a moment."
        case "STORAGE_FAILURE":
            "Image storage failed. Re-upload both photos and try again."
        default:
            sanitizedBackendMessage(fallback)
                ?? "Mog Battle failed. Please try again."
        }
    }

    private static func sanitizedBackendMessage(_ rawMessage: String) -> String? {
        let message = rawMessage.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !message.isEmpty else {
            return nil
        }

        let lowercased = message.lowercased()
        let looksInternal = lowercased.contains("traceback")
            || lowercased.contains("stack trace")
            || lowercased.contains("exception")
            || lowercased.contains("/users/")
            || lowercased.contains(".py\", line")

        return looksInternal ? nil : message
    }
}

actor MogBattleAPIClient {
    private static let requestTimeoutNanoseconds: UInt64 = 240_000_000_000

    private let configuration: AIscendChatConfiguration
    private let session: URLSession
    private let uploadService: FirebaseImageUploadServiceProtocol

    init(
        configuration: AIscendChatConfiguration = .live,
        session: URLSession? = nil,
        uploadService: FirebaseImageUploadServiceProtocol = FirebaseImageUploadService()
    ) {
        self.configuration = configuration
        self.session = session ?? Self.makeLongRunningSession()
        self.uploadService = uploadService
    }

    func submitMogBattleScan(
        _ request: MogBattleScanRequest,
        onStageChange: (@Sendable (MogBattleRunStage) async -> Void)? = nil
    ) async throws -> MogBattleScanSubmission {
        MogBattleDiagnostics.info(
            "stage=api_prepare person1_bytes=\(request.person1_image.count) person2_bytes=\(request.person2_image.count)"
        )
        await onStageChange?(.preparing)
        let userID = try Self.validatedAuthValue(request.userId)
        let authToken = try Self.validatedAuthValue(request.authToken)

        await onStageChange?(.uploading)
        MogBattleDiagnostics.info("stage=uploads_started")
        let image1URL: String
        let image2URL: String
        do {
            async let uploadedImage1URL = uploadImageWithRetry(
                request.person1_image,
                userID: userID,
                kind: "image-1"
            )
            async let uploadedImage2URL = uploadImageWithRetry(
                request.person2_image,
                userID: userID,
                kind: "image-2"
            )
            image1URL = try await uploadedImage1URL
            image2URL = try await uploadedImage2URL
            MogBattleDiagnostics.info(
                "stage=uploads_completed image_1_url=\(Self.redactedURL(image1URL)) image_2_url=\(Self.redactedURL(image2URL))"
            )
        } catch FirebaseImageUploadError.notAuthenticated {
            MogBattleDiagnostics.warning("stage=uploads_failed reason=not_authenticated")
            throw MogBattleSubmissionError.missingAuth
        } catch FirebaseImageUploadError.offline {
            MogBattleDiagnostics.warning("stage=uploads_failed reason=offline")
            throw MogBattleSubmissionError.offline
        } catch let error as LocalizedError {
            MogBattleDiagnostics.error("uploads_failed", error: error)
            throw MogBattleSubmissionError.upload(
                error.errorDescription?.trimmedNonEmpty
                    ?? "AIscend could not upload your battle photos. Check your connection and try again."
            )
        } catch {
            MogBattleDiagnostics.error("uploads_failed", error: error)
            throw MogBattleSubmissionError.upload("AIscend could not upload your battle photos. Check your connection and try again.")
        }

        let body = MogBattleAPIRequest(
            image1URL: image1URL,
            image2URL: image2URL,
            gender1: request.gender1?.trimmedNonEmpty,
            gender2: request.gender2?.trimmedNonEmpty
        )

        await onStageChange?(.comparing)
        MogBattleDiagnostics.info("stage=model_request_started")
        let data = try await sendBattleRequest(body, authToken: authToken)
        let result = try Self.decodeResult(
            from: data,
            requestedGenderProfiles: (body.gender1, body.gender2)
        )
        MogBattleDiagnostics.info(
            "stage=model_response_decoded winner=\(result.winner) scores=\(Self.diagnosticMap(result.scores)) overall_scores=\(Self.diagnosticMap(result.overallScores)) score_difference=\(Self.diagnosticNumber(result.scoreDifference)) confidence=\(Self.diagnosticNumber(result.confidence))"
        )
        await onStageChange?(.revealing)

        return MogBattleScanSubmission(
            requestID: Self.requestID(from: data) ?? UUID().uuidString,
            status: .completed,
            result: result
        )
    }
}

func submitMogBattleScan(
    _ request: MogBattleScanRequest,
    onStageChange: (@Sendable (MogBattleRunStage) async -> Void)? = nil
) async throws -> MogBattleScanSubmission {
    try await MogBattleAPIClient().submitMogBattleScan(request, onStageChange: onStageChange)
}

private extension MogBattleAPIClient {
    func uploadImageWithRetry(
        _ data: Data,
        userID: String,
        kind: String
    ) async throws -> String {
        let maximumAttempts = 2

        for attempt in 1...maximumAttempts {
            do {
                MogBattleDiagnostics.info(
                    "stage=upload_attempt kind=\(kind) attempt=\(attempt) bytes=\(data.count)"
                )
                let url = try await uploadService.uploadJPEGImage(
                    data,
                    userID: userID,
                    folder: "mog-battle",
                    kind: kind
                )
                MogBattleDiagnostics.info(
                    "stage=upload_succeeded kind=\(kind) attempt=\(attempt) url=\(Self.redactedURL(url))"
                )
                return url
            } catch FirebaseImageUploadError.offline where attempt < maximumAttempts {
                MogBattleDiagnostics.warning("stage=upload_retry kind=\(kind) attempt=\(attempt + 1) reason=offline")
                try await Task.sleep(nanoseconds: 850_000_000)
            } catch {
                throw error
            }
        }

        throw MogBattleSubmissionError.offline
    }
}

struct MogBattleAuthContext {
    let userId: String?
    let authToken: String?

    static func current(sessionUser: SessionUser?) async -> MogBattleAuthContext {
        #if canImport(FirebaseAuth)
        if let user = Auth.auth().currentUser {
            let token = try? await withCheckedThrowingContinuation { (continuation: CheckedContinuation<String?, Error>) in
                user.getIDTokenForcingRefresh(false) { token, error in
                    if let error {
                        continuation.resume(throwing: error)
                    } else {
                        continuation.resume(returning: token)
                    }
                }
            }

            return MogBattleAuthContext(userId: user.uid, authToken: token)
        }
#endif // canImport(FirebaseAuth)

        return MogBattleAuthContext(userId: sessionUser?.id, authToken: nil)
    }
}

private extension MogBattleAPIClient {
    struct MogBattleAPIRequest: Encodable {
        let image1URL: String
        let image2URL: String
        let gender1: String?
        let gender2: String?

        enum CodingKeys: String, CodingKey {
            case image1URL = "Image1URL"
            case image2URL = "Image2URL"
            case gender1 = "Gender1"
            case gender2 = "Gender2"
        }
    }

    struct ErrorEnvelope: Decodable {
        let success: Bool?
        let error: BackendError?
    }

    struct BackendError: Decodable {
        let code: String?
        let message: String?
        let details: MogBattleJSONValue?
    }

    static func makeLongRunningSession() -> URLSession {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 180
        configuration.timeoutIntervalForResource = 240
        // Fail fast when offline so the battle screen shows a clear error instead
        // of sitting on "Comparing faces" for minutes waiting for a connection.
        configuration.waitsForConnectivity = false
        return URLSession(configuration: configuration)
    }

    func endpointURL() throws -> URL {
        guard let baseURL = configuration.apiBaseURL,
              let scheme = baseURL.scheme?.lowercased(),
              ["http", "https"].contains(scheme),
              baseURL.host?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty != nil
        else {
            throw MogBattleSubmissionError.missingEndpoint
        }

        var base = baseURL.absoluteString.trimmingCharacters(in: .whitespacesAndNewlines)
        while base.hasSuffix("/") {
            base.removeLast()
        }

        let endpoint: String
        if base.hasSuffix("/api/mog_battle") {
            endpoint = base
        } else if base.hasSuffix("/api") {
            endpoint = "\(base)/mog_battle"
        } else if base.hasSuffix("/api/face_scan") {
            endpoint = String(base.dropLast("/face_scan".count)) + "/mog_battle"
        } else {
            endpoint = "\(base)/api/mog_battle"
        }

        guard let url = URL(string: endpoint),
              url.path == "/api/mog_battle"
        else {
            throw MogBattleSubmissionError.missingEndpoint
        }

        return url
    }

    func sendBattleRequest(_ body: MogBattleAPIRequest, authToken: String) async throws -> Data {
        let url = try endpointURL()
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("Bearer \(authToken)", forHTTPHeaderField: "Authorization")
        request.timeoutInterval = 180
        request.httpBody = try JSONEncoder().encode(body)
        MogBattleDiagnostics.info(
            "stage=model_request_prepared endpoint=\(url.absoluteString) body_bytes=\(request.httpBody?.count ?? 0)"
        )

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await Self.data(for: request, using: session)
        } catch is CancellationError {
            MogBattleDiagnostics.warning("stage=model_request_cancelled")
            throw CancellationError()
        } catch let error as URLError where error.code == .cancelled {
            MogBattleDiagnostics.warning("stage=model_request_cancelled reason=url_cancelled")
            throw CancellationError()
        } catch let error as URLError {
            MogBattleDiagnostics.error("model_transport_failed", error: error)
            throw MogBattleSubmissionError.network(Self.transportMessage(for: error))
        } catch let error as MogBattleSubmissionError {
            MogBattleDiagnostics.error("model_request_failed", error: error)
            throw error
        } catch {
            MogBattleDiagnostics.error("model_request_failed", error: error)
            throw MogBattleSubmissionError.network("Mog Battle could not reach AIscend right now. Check your connection and try again.")
        }

        guard let httpResponse = response as? HTTPURLResponse else {
            MogBattleDiagnostics.warning("stage=model_response_invalid reason=non_http_response")
            throw MogBattleSubmissionError.invalidResponse
        }

        MogBattleDiagnostics.info("stage=model_response_received status=\(httpResponse.statusCode) bytes=\(data.count)")
        MogBattleDiagnostics.responseBody(
            stage: "model_response_body",
            statusCode: httpResponse.statusCode,
            data: data
        )

        guard (200..<300).contains(httpResponse.statusCode) else {
            let backendError = Self.backendError(from: data)
            let message = backendError.message ?? Self.fallbackMessage(statusCode: httpResponse.statusCode)
            let rejectedSlot = MogBattleSubmissionError.rejectedSlot(
                statusCode: httpResponse.statusCode,
                code: backendError.code,
                message: message,
                details: backendError.details
            )
            MogBattleDiagnostics.warning(
                "stage=model_response_failed status=\(httpResponse.statusCode) code=\(backendError.code ?? "none") rejected_slot=\(rejectedSlot?.rawValue ?? "none")"
            )
            if let rejectedSlot {
                throw MogBattleSubmissionError.photoRejected(slot: rejectedSlot, code: backendError.code, message: message)
            }
            throw MogBattleSubmissionError.backend(
                statusCode: httpResponse.statusCode,
                code: backendError.code,
                message: backendError.message ?? Self.fallbackMessage(statusCode: httpResponse.statusCode)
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
                throw MogBattleSubmissionError.timeout
            }

            guard let result = try await group.next() else {
                throw MogBattleSubmissionError.invalidResponse
            }

            group.cancelAll()
            return result
        }
    }

    static func decodeResult(
        from data: Data,
        requestedGenderProfiles: (String?, String?) = (nil, nil)
    ) throws -> MogBattleResult {
        do {
            let decoded = try JSONDecoder().decode(MogBattleAPIResponse.self, from: data)
            guard decoded.success != false else {
                throw MogBattleSubmissionError.invalidResponse
            }

            guard let result = MogBattleResultNormalizer.normalize(
                decoded,
                requestedGenderProfiles: requestedGenderProfiles
            ) else {
                throw MogBattleSubmissionError.invalidResponse
            }
            return result
        } catch let error as MogBattleSubmissionError {
            MogBattleDiagnostics.error("model_decode_failed", error: error)
            throw error
        } catch {
            MogBattleDiagnostics.decodingFailure(stage: "model_decode_failed", error: error)
            MogBattleDiagnostics.error("model_decode_failed", error: error)
            throw MogBattleSubmissionError.invalidResponse
        }
    }

    static func doubleMap(from values: [String: MogBattleJSONValue]?) -> [String: Double] {
        guard let values else {
            return [:]
        }

        return values.reduce(into: [:]) { result, pair in
            if let value = pair.value.doubleValue {
                result[pair.key] = value
            }
        }
    }

    static func backendError(from data: Data) -> (code: String?, message: String?, details: String?) {
        if let envelope = try? JSONDecoder().decode(ErrorEnvelope.self, from: data),
           let error = envelope.error {
            let details = error.details
                .flatMap { try? JSONEncoder().encode($0) }
                .flatMap { String(data: $0, encoding: .utf8) }
            return (error.code?.trimmedNonEmpty, error.message?.trimmedNonEmpty, details)
        }

        if let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let error = object["error"] as? [String: Any] {
                let code = error["code"] as? String
                let message = error["message"] as? String
                return (code?.trimmedNonEmpty, message?.trimmedNonEmpty, Self.jsonString(error["details"]))
            }

            for key in ["detail", "message", "error"] {
                if let message = object[key] as? String,
                   let trimmed = message.trimmedNonEmpty {
                    return (nil, trimmed, nil)
                }
            }
        }

        return (nil, nil, nil)
    }

    static func jsonString(_ value: Any?) -> String? {
        guard let value, !(value is NSNull) else { return nil }
        if let string = value as? String { return string }
        guard JSONSerialization.isValidJSONObject(value),
              let data = try? JSONSerialization.data(withJSONObject: value)
        else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    static func requestID(from data: Data) -> String? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }

        return (object["request_id"] as? String)?.trimmedNonEmpty
            ?? (object["requestId"] as? String)?.trimmedNonEmpty
            ?? (object["id"] as? String)?.trimmedNonEmpty
    }

    static func redactedURL(_ rawValue: String) -> String {
        guard let url = URL(string: rawValue),
              var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return "<available>"
        }

        components.query = nil
        components.fragment = nil
        return components.string ?? "<available>"
    }

    static func diagnosticMap(_ values: [String: Double]) -> String {
        values
            .sorted { $0.key < $1.key }
            .map { "\($0.key):\($0.value)" }
            .joined(separator: ",")
    }

    static func diagnosticNumber(_ value: Double?) -> String {
        value.map { String($0) } ?? "none"
    }

    static func validatedAuthValue(_ rawValue: String?) throws -> String {
        guard let value = rawValue?.trimmedNonEmpty else {
            throw MogBattleSubmissionError.missingAuth
        }

        return value
    }

    static func transportMessage(for error: URLError) -> String {
        switch error.code {
        case .notConnectedToInternet, .networkConnectionLost:
            "Your connection dropped during the battle. Check Wi-Fi or cellular, then try again."
        case .timedOut:
            "The battle took longer than expected. Try again with a stronger connection."
        case .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed:
            "AIscend could not reach the Mog Battle server. Check the API URL and try again."
        default:
            "Mog Battle could not reach AIscend right now. Check your connection and try again."
        }
    }

    static func fallbackMessage(statusCode: Int) -> String {
        switch statusCode {
        case 400:
            "Check both photos and try again."
        case 401:
            "Your session expired. Sign in again, then rerun the battle."
        case 403:
            "This battle is blocked for the current account. Sign in again and try once more."
        case 413:
            "The photos are too large. Re-upload smaller images and try again."
        case 422:
            "Something went wrong preparing the battle. Re-select both photos and try again."
        case 500...599:
            "The battle server hit an issue. Please try again in a moment."
        default:
            "Mog Battle failed. Please try again."
        }
    }
}

enum MogBattleNumberFormatter {
    static func score(_ value: Double) -> String {
        if value.rounded() == value {
            return String(Int(value))
        }

        return String(format: "%.1f", value)
    }

    static func percent(_ value: Double) -> String {
        let normalized = value <= 1 ? value * 100 : value
        return "\(Int(normalized.rounded()))%"
    }
}

private extension String {
    var nilIfEmpty: String? {
        isEmpty ? nil : self
    }

    var trimmedNonEmpty: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

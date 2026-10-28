//
//  SkinAnalysisAPIClient.swift
//  AIscend
//

import Foundation
import OSLog

enum SkinAnalysisDiagnostics {
    private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "uk.co.aiscend.app",
        category: "SkinLabs"
    )

    static func info(_ event: String, _ details: String = "") {
        emit(level: "INFO", event: event, details: details)
    }

    static func warning(_ event: String, _ details: String = "") {
        let line = line(event: event, details: details)
        logger.warning("\(line, privacy: .public)")
    }

    static func error(_ event: String, error: Error, details: String = "") {
        let nsError = error as NSError
        let errorDetails = [
            details,
            "error_type=\(String(describing: type(of: error)))",
            "domain=\(nsError.domain)",
            "code=\(nsError.code)",
            "message=\(singleLine(error.localizedDescription))"
        ]
        .filter { !$0.isEmpty }
        .joined(separator: " ")
        let line = line(event: event, details: errorDetails)
        logger.error("\(line, privacy: .public)")
    }

    static func httpError(data: Data, response: HTTPURLResponse) {
        let details = [
            "method=\(response.url == nil ? "unknown" : "response")",
            "path=\(response.url?.path ?? "unknown")",
            "status=\(response.statusCode)",
            "request_id=\(requestID(from: response) ?? "none")",
            "retry_after=\(response.value(forHTTPHeaderField: "Retry-After") ?? "none")",
            "body=\(sanitizedBody(from: data))"
        ].joined(separator: " ")
        let line = line(event: "http_error", details: details)
        logger.error("\(line, privacy: .public)")
    }

    static func decodeError(_ event: String, error: Error, data: Data) {
        self.error(event, error: error, details: "body=\(sanitizedBody(from: data))")
    }

    /// Skin Labs responses contain user analysis data, so the complete JSON is emitted
    /// only in debug builds. Authentication values and signed URL queries are redacted.
    static func jsonResponse(_ event: String, data: Data, response: HTTPURLResponse) {
        #if DEBUG
        // Processing responses repeat every few seconds and contain no result data.
        // Keep the accepted response and the separate final-result JSON, but silence polls.
        guard event != "status_response" else { return }
        let requestID = requestID(from: response) ?? "none"
        print(
            "[SkinLabs][JSON] event=\(event) status=\(response.statusCode) "
                + "request_id=\(requestID) body=\(sanitizedBody(from: data, maximumLength: 20_000))"
        )
        #endif
    }

    /// Prints the complete final analysis payload as readable JSON in Xcode's console.
    /// Sensitive response values are still redacted and release builds emit nothing.
    static func completedResultJSON(data: Data, response: HTTPURLResponse) {
        #if DEBUG
        let requestID = requestID(from: response) ?? "none"
        print(
            "[SkinLabs][RESULT JSON] status=\(response.statusCode) request_id=\(requestID)\n"
                + sanitizedPrettyBody(from: data)
        )
        #endif
    }

    /// High-detail face-mapping diagnostics are intentionally console-only. They make
    /// coordinate and region mismatches visible without adding face geometry to release logs.
    static func landmark(_ event: String, _ details: String = "") {
        #if DEBUG
        let usefulEvents: Set<String> = [
            "vision_request_finished",
            "region_anchors_derived",
            "pipeline_source_missing",
            "pipeline_cache_hit",
            "display_mapping_resolved",
            "local_mapping_ready",
            "local_mapping_failed"
        ]
        guard usefulEvents.contains(event) else { return }
        let line = line(event: event, details: details)
        print("[SkinLabs][LANDMARK] \(line)")
        #endif
    }

    private static func emit(level: String, event: String, details: String) {
        let line = line(event: event, details: details)
        logger.info("\(line, privacy: .public)")
    }

    private static func line(event: String, details: String) -> String {
        details.isEmpty ? "event=\(event)" : "event=\(event) \(details)"
    }

    private static func requestID(from response: HTTPURLResponse) -> String? {
        ["X-Request-ID", "X-Cloud-Trace-Context", "Traceparent"]
            .compactMap { response.value(forHTTPHeaderField: $0) }
            .first
    }

    private static func sanitizedBody(from data: Data, maximumLength: Int = 4_000) -> String {
        let value: String
        if data.isEmpty {
            value = "<empty>"
        } else if let object = try? JSONSerialization.jsonObject(with: data),
                  JSONSerialization.isValidJSONObject(object),
                  let safeData = try? JSONSerialization.data(withJSONObject: sanitize(object), options: [.sortedKeys]),
                  let json = String(data: safeData, encoding: .utf8) {
            value = json
        } else {
            value = String(data: data, encoding: .utf8) ?? "<non-utf8:\(data.count)-bytes>"
        }
        let singleLineValue = singleLine(value)
        guard singleLineValue.count > maximumLength else { return singleLineValue }
        return String(singleLineValue.prefix(maximumLength)) + "…<truncated>"
    }

    private static func sanitizedPrettyBody(from data: Data) -> String {
        guard !data.isEmpty else { return "<empty>" }
        guard let object = try? JSONSerialization.jsonObject(with: data),
              JSONSerialization.isValidJSONObject(object),
              let safeData = try? JSONSerialization.data(
                  withJSONObject: sanitize(object),
                  options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
              ),
              let json = String(data: safeData, encoding: .utf8)
        else {
            return String(data: data, encoding: .utf8) ?? "<non-utf8:\(data.count)-bytes>"
        }
        return json
    }

    private static func sanitize(_ value: Any) -> Any {
        if let dictionary = value as? [String: Any] {
            return dictionary.reduce(into: [String: Any]()) { result, entry in
                let key = entry.key.lowercased()
                if key.contains("token") || key.contains("authorization") || key.contains("api_key") {
                    result[entry.key] = "<redacted>"
                } else {
                    result[entry.key] = sanitize(entry.value)
                }
            }
        }
        if let array = value as? [Any] {
            return array.map(sanitize)
        }
        if let string = value as? String,
           let url = URL(string: string),
           var components = URLComponents(url: url, resolvingAgainstBaseURL: false),
           components.scheme != nil {
            components.query = components.query == nil ? nil : "<redacted>"
            return components.string ?? "<url>"
        }
        return value
    }

    private static func singleLine(_ value: String) -> String {
        value.replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "\r", with: " ")
    }

}

enum SkinAnalysisJobStatus: String, Codable, Hashable, Sendable {
    case processing
    case completed
    case failed
}

struct SkinAnalysisAccepted: Codable, Hashable, Sendable {
    let analysisID: String
    let status: SkinAnalysisJobStatus

    enum CodingKeys: String, CodingKey {
        case analysisID = "analysis_id"
        case status
    }
}

struct SkinAnalysisAPIErrorPayload: Codable, Hashable, Sendable {
    let code: String
    let message: String
}

struct SkinAnalysisStatusResponse: Codable, Hashable, Sendable {
    let analysisID: String
    let status: SkinAnalysisJobStatus
    let skinAnalysis: [String: ScanJSONValue]?
    let enhancedImageURL: URL?
    let analysisVersion: String
    let createdAt: String?
    let completedAt: String?
    let skinAge: ScanJSONValue?
    let error: SkinAnalysisAPIErrorPayload?

    enum CodingKeys: String, CodingKey {
        case analysisID = "analysis_id"
        case status
        case skinAnalysis = "skin_analysis"
        case enhancedImageURL = "enhanced_image_url"
        case analysisVersion = "analysis_version"
        case createdAt = "created_at"
        case completedAt = "completed_at"
        case skinAge = "skin_age"
        case error
    }

    func savedScan(userUID: String, originalImageURL: URL?) throws -> SavedSkinScan {
        guard status == .completed, let skinAnalysis, !skinAnalysis.isEmpty else {
            throw SkinAnalysisAPIError.invalidResponse
        }

        var normalized = skinAnalysis
        normalized["scan_id"] = .string(analysisID)
        normalized["processing_version"] = .string(analysisVersion)
        if let createdAt { normalized["created_at"] = .string(createdAt) }
        if let enhancedImageURL { normalized["enhanced_image_url"] = .string(enhancedImageURL.absoluteString) }
        let hasNestedSkinAge = ["skin_age", "skinAge", "estimated_skin_age"]
            .contains { normalized[$0]?.numberValue != nil }
        if !hasNestedSkinAge, let skinAge, skinAge.numberValue != nil {
            normalized["skin_age"] = skinAge
        }

        let data = try JSONEncoder().encode(ScanJSONValue.object(normalized))
        let response = try JSONDecoder().decode(SkinAnalysisResponse.self, from: data)
        guard let saved = SkinAnalysisResponseMapper.savedScan(
            from: response,
            authenticatedUserUID: userUID,
            fallbackScanID: analysisID,
            fallbackDate: Self.date(from: createdAt),
            fallbackOriginalURL: originalImageURL,
            source: "skin-analysis-api",
            captureType: "skin"
        ) else {
            throw SkinAnalysisAPIError.invalidResponse
        }
        return saved
    }

    private static func date(from value: String?) -> Date? {
        guard let value else { return nil }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = formatter.date(from: value) { return date }
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: value)
    }
}

struct SkinAnalysisPollingPolicy: Hashable, Sendable {
    var initialDelay: TimeInterval = 3
    var slowDelay: TimeInterval = 5
    var slowAfter: TimeInterval = 60
    var timeout: TimeInterval = 900
    var transientRetryDelay: TimeInterval = 5
    var maximumRetryDelay: TimeInterval = 30
    var maximumConsecutiveTransientFailures = 6
}

enum SkinAnalysisAPIError: LocalizedError, Equatable, Sendable {
    case invalidEndpoint
    case invalidImagePath
    case invalidIdempotencyKey
    case notAuthenticated
    case unsupportedImage
    case imageTooLarge
    case invalidImageDimensions
    case imageNotFound
    case imageOwnershipMismatch
    case faceValidation(message: String)
    case weeklyLimitReached(resetsAt: Date)
    case rateLimited(retryAfterSeconds: Int?)
    case sourceImageChanged
    case serviceUnavailable
    case analysisFailed(code: String?, message: String)
    case timedOut
    case transport
    case invalidResponse

    var requiresNewSubmission: Bool {
        switch self {
        case .analysisFailed, .imageNotFound, .imageOwnershipMismatch, .faceValidation,
             .sourceImageChanged, .invalidResponse:
            true
        case .invalidEndpoint, .invalidImagePath, .invalidIdempotencyKey, .notAuthenticated, .unsupportedImage,
             .imageTooLarge, .invalidImageDimensions, .rateLimited, .weeklyLimitReached,
             .serviceUnavailable, .timedOut, .transport:
            false
        }
    }

    var errorDescription: String? {
        switch self {
        case .invalidEndpoint:
            "Skin analysis is not configured correctly in this build."
        case .invalidImagePath:
            "The selected photo could not be prepared for secure analysis."
        case .invalidIdempotencyKey:
            "The analysis request identifier is invalid. Start a new analysis and try again."
        case .notAuthenticated:
            "Your session has expired. Sign in again, then retry the analysis."
        case .unsupportedImage:
            "Choose a JPEG, PNG, or WebP image."
        case .imageTooLarge:
            "Choose an image under 10 MB."
        case .invalidImageDimensions:
            "Choose an image between 128 and 4096 pixels per side and under 12 megapixels."
        case .imageNotFound:
            "The uploaded photo is no longer available. Choose it again and retry."
        case .imageOwnershipMismatch:
            "That photo is not in your private upload folder. Choose it again and retry."
        case .faceValidation(let message):
            message
        case .weeklyLimitReached(let resetsAt):
            "You have used both Skin Labs analyses for this week. Try again \(resetsAt.formatted(date: .abbreviated, time: .omitted))."
        case .rateLimited(let retryAfterSeconds):
            if let retryAfterSeconds {
                "Too many analyses were requested. Try again in \(retryAfterSeconds) seconds."
            } else {
                "Too many analyses were requested. Wait a moment, then retry."
            }
        case .sourceImageChanged:
            "The source image changed after upload. Choose the photo again to start a new analysis."
        case .serviceUnavailable:
            "Skin analysis is temporarily unavailable. Your selected photo is still here—try again shortly."
        case .analysisFailed(_, let message):
            message.isEmpty ? "Skin analysis could not be completed." : message
        case .timedOut:
            "Your analysis is still processing. Reconnect to check it again without starting over."
        case .transport:
            "AIscend could not reach the skin analysis service. Check your connection and try again."
        case .invalidResponse:
            "The skin analysis service returned an unreadable result. Try again."
        }
    }
}

actor SkinAnalysisAPIClient {
    static let liveBaseURL = URL(string: "https://skin-764650279068.europe-west1.run.app")!

    private struct CreateRequest: Encodable {
        let imagePath: String
        let requestID: String

        enum CodingKeys: String, CodingKey {
            case imagePath = "image_path"
            case requestID = "request_id"
        }
    }

    private let baseURL: URL
    private let session: URLSession
    private let pollingPolicy: SkinAnalysisPollingPolicy
    private var retryAfterByAnalysisID: [String: TimeInterval] = [:]

    init(
        baseURL: URL = SkinAnalysisAPIClient.liveBaseURL,
        session: URLSession = .shared,
        pollingPolicy: SkinAnalysisPollingPolicy = SkinAnalysisPollingPolicy()
    ) {
        self.baseURL = baseURL
        self.session = session
        self.pollingPolicy = pollingPolicy
        SkinAnalysisDiagnostics.info("client_initialized", "base_url=\(baseURL.absoluteString)")
    }

    func createAnalysis(
        imagePath: String,
        idToken: String,
        idempotencyKey: String = UUID().uuidString
    ) async throws -> SkinAnalysisAccepted {
        let imagePath = try Self.validatedImagePath(imagePath)
        let idToken = try Self.validatedToken(idToken)
        let idempotencyKey = try Self.validatedIdempotencyKey(idempotencyKey)

        var request = URLRequest(url: try endpointURL(path: "api/v1/skin/analyses"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(idToken)", forHTTPHeaderField: "Authorization")
        request.setValue(idempotencyKey, forHTTPHeaderField: "Idempotency-Key")
        request.httpBody = try JSONEncoder().encode(
            CreateRequest(imagePath: imagePath, requestID: idempotencyKey)
        )
        request.timeoutInterval = 30

        SkinAnalysisDiagnostics.info(
            "create_started",
            "image_file=\(URL(fileURLWithPath: imagePath).lastPathComponent) idempotency_key=\(idempotencyKey)"
        )

        let (data, response) = try await perform(request)
        SkinAnalysisDiagnostics.jsonResponse("create_response", data: data, response: response)
        guard response.statusCode == 202 else {
            SkinAnalysisDiagnostics.httpError(data: data, response: response)
            throw Self.apiError(data: data, response: response)
        }
        do {
            let accepted = try JSONDecoder().decode(SkinAnalysisAccepted.self, from: data)
            let retryAfter = Self.retryAfter(from: response)
            let retryAfterText = retryAfter.map { String(format: "%.1f", $0) } ?? "none"
            retryAfterByAnalysisID[accepted.analysisID] = retryAfter
            SkinAnalysisDiagnostics.info(
                "create_accepted",
                "analysis_id=\(accepted.analysisID) status=\(accepted.status.rawValue) retry_after=\(retryAfterText)"
            )
            return accepted
        } catch {
            SkinAnalysisDiagnostics.decodeError("create_decode_failed", error: error, data: data)
            throw SkinAnalysisAPIError.invalidResponse
        }
    }

    func status(analysisID: String, idToken: String) async throws -> SkinAnalysisStatusResponse {
        let idToken = try Self.validatedToken(idToken)
        guard !analysisID.isEmpty,
              analysisID.range(of: #"^[0-9a-fA-F-]{36}$"#, options: .regularExpression) != nil
        else { throw SkinAnalysisAPIError.invalidResponse }

        var request = URLRequest(url: try endpointURL(path: "api/v1/skin/analyses/\(analysisID)"))
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("Bearer \(idToken)", forHTTPHeaderField: "Authorization")
        request.timeoutInterval = 30

        let (data, response) = try await perform(request)
        SkinAnalysisDiagnostics.jsonResponse("status_response", data: data, response: response)
        guard (200..<300).contains(response.statusCode) else {
            SkinAnalysisDiagnostics.httpError(data: data, response: response)
            throw Self.apiError(data: data, response: response)
        }
        do {
            let status = try JSONDecoder().decode(SkinAnalysisStatusResponse.self, from: data)
            if status.status == .completed {
                SkinAnalysisDiagnostics.completedResultJSON(data: data, response: response)
            }
            let retryAfter = Self.retryAfter(from: response)
            let retryAfterText = retryAfter.map { String(format: "%.1f", $0) } ?? "none"
            if status.status == .processing {
                retryAfterByAnalysisID[analysisID] = retryAfter
            } else {
                retryAfterByAnalysisID.removeValue(forKey: analysisID)
            }
            if status.status != .processing {
                SkinAnalysisDiagnostics.info(
                    "status_received",
                    "analysis_id=\(analysisID) status=\(status.status.rawValue) retry_after=\(retryAfterText) api_error_code=\(status.error?.code ?? "none")"
                )
            }
            return status
        } catch {
            SkinAnalysisDiagnostics.decodeError("status_decode_failed", error: error, data: data)
            throw SkinAnalysisAPIError.invalidResponse
        }
    }

    func waitForCompletion(
        analysisID: String,
        idToken: String,
        onPoll: (@Sendable (SkinAnalysisStatusResponse) async -> Void)? = nil
    ) async throws -> SkinAnalysisStatusResponse {
        let startedAt = Date()
        var consecutiveTransientFailures = 0
        while Date().timeIntervalSince(startedAt) < pollingPolicy.timeout {
            try Task.checkCancellation()
            let elapsed = Date().timeIntervalSince(startedAt)
            let policyDelay = elapsed >= pollingPolicy.slowAfter ? pollingPolicy.slowDelay : pollingPolicy.initialDelay
            let delay = min(
                retryAfterByAnalysisID.removeValue(forKey: analysisID) ?? policyDelay,
                pollingPolicy.maximumRetryDelay
            )
            if delay > 0 {
                try await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            }

            let response: SkinAnalysisStatusResponse
            do {
                response = try await status(analysisID: analysisID, idToken: idToken)
                consecutiveTransientFailures = 0
            } catch is CancellationError {
                throw CancellationError()
            } catch let error as SkinAnalysisAPIError where Self.isTransientPollingError(error) {
                consecutiveTransientFailures += 1
                guard consecutiveTransientFailures <= pollingPolicy.maximumConsecutiveTransientFailures else {
                    SkinAnalysisDiagnostics.warning(
                        "poll_transient_retry_exhausted",
                        "analysis_id=\(analysisID) failures=\(consecutiveTransientFailures)"
                    )
                    throw error
                }

                let retryDelay = Self.retryDelay(
                    after: error,
                    attempt: consecutiveTransientFailures,
                    policy: pollingPolicy
                )
                retryAfterByAnalysisID[analysisID] = retryDelay
                SkinAnalysisDiagnostics.warning(
                    "poll_transient_retry",
                    "analysis_id=\(analysisID) attempt=\(consecutiveTransientFailures) delay_seconds=\(String(format: "%.1f", retryDelay))"
                )
                continue
            }
            await onPoll?(response)
            switch response.status {
            case .processing:
                continue
            case .completed:
                SkinAnalysisDiagnostics.info("poll_completed", "analysis_id=\(analysisID)")
                return response
            case .failed:
                SkinAnalysisDiagnostics.warning(
                    "poll_failed",
                    "analysis_id=\(analysisID) api_error_code=\(response.error?.code ?? "none") api_error_message=\(response.error?.message ?? "none")"
                )
                throw SkinAnalysisAPIError.analysisFailed(
                    code: response.error?.code,
                    message: response.error?.message ?? "Skin analysis could not be completed."
                )
            }
        }
        // Do one last server read at the boundary so a result completed during the final
        // sleep is not incorrectly reported as taking too long.
        if let final = try? await status(analysisID: analysisID, idToken: idToken) {
            switch final.status {
            case .completed:
                SkinAnalysisDiagnostics.info("poll_completed_at_deadline", "analysis_id=\(analysisID)")
                return final
            case .failed:
                throw SkinAnalysisAPIError.analysisFailed(
                    code: final.error?.code,
                    message: final.error?.message ?? "Skin analysis could not be completed."
                )
            case .processing:
                break
            }
        }
        SkinAnalysisDiagnostics.warning(
            "poll_deferred",
            "analysis_id=\(analysisID) elapsed_seconds=\(Int(Date().timeIntervalSince(startedAt)))"
        )
        throw SkinAnalysisAPIError.timedOut
    }

    private static func isTransientPollingError(_ error: SkinAnalysisAPIError) -> Bool {
        switch error {
        case .transport, .serviceUnavailable, .rateLimited, .timedOut:
            true
        default:
            false
        }
    }

    private static func retryDelay(
        after error: SkinAnalysisAPIError,
        attempt: Int,
        policy: SkinAnalysisPollingPolicy
    ) -> TimeInterval {
        if case .rateLimited(let seconds) = error, let seconds {
            return min(max(TimeInterval(seconds), 0), policy.maximumRetryDelay)
        }
        let exponential = policy.transientRetryDelay * pow(1.7, Double(max(attempt - 1, 0)))
        return min(exponential, policy.maximumRetryDelay)
    }

    static func validatedImagePath(_ rawPath: String) throws -> String {
        let path = rawPath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard path.count >= 20,
              path.count <= 1_024,
              !path.contains(".."),
              path.range(
                of: #"^users/[^/]+/uploads/[^/]+\.(?:jpg|jpeg|png|webp)$"#,
                options: [.regularExpression, .caseInsensitive]
              ) != nil
        else { throw SkinAnalysisAPIError.invalidImagePath }
        return path
    }

    private static func validatedToken(_ rawToken: String) throws -> String {
        let token = rawToken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !token.isEmpty else { throw SkinAnalysisAPIError.notAuthenticated }
        return token
    }

    private static func validatedIdempotencyKey(_ rawKey: String) throws -> String {
        let key = rawKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard key.range(
            of: #"^[A-Za-z0-9_-]{8,128}$"#,
            options: .regularExpression
        ) != nil else {
            throw SkinAnalysisAPIError.invalidIdempotencyKey
        }
        return key
    }

    private func endpointURL(path: String) throws -> URL {
        guard let scheme = baseURL.scheme?.lowercased(),
              ["http", "https"].contains(scheme),
              baseURL.host != nil,
              var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false)
        else { throw SkinAnalysisAPIError.invalidEndpoint }

        let basePath = components.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        components.path = "/" + [basePath, path]
            .filter { !$0.isEmpty }
            .joined(separator: "/")
        guard let url = components.url else { throw SkinAnalysisAPIError.invalidEndpoint }
        return url
    }

    private func perform(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let startedAt = Date()
        let method = request.httpMethod ?? "unknown"
        let path = request.url?.path ?? "unknown"
        do {
            let (data, response) = try await session.data(for: request)
            guard let response = response as? HTTPURLResponse else {
                SkinAnalysisDiagnostics.warning("http_invalid_response", "method=\(method) path=\(path)")
                throw SkinAnalysisAPIError.invalidResponse
            }
            if request.httpMethod != "GET" || !(200...299).contains(response.statusCode) {
                SkinAnalysisDiagnostics.info(
                    "http_response",
                    "method=\(method) path=\(path) status=\(response.statusCode) bytes=\(data.count) elapsed_ms=\(Int(Date().timeIntervalSince(startedAt) * 1_000))"
                )
            }
            return (data, response)
        } catch is CancellationError {
            SkinAnalysisDiagnostics.info("http_cancelled", "method=\(method) path=\(path)")
            throw CancellationError()
        } catch let error as SkinAnalysisAPIError {
            SkinAnalysisDiagnostics.error("http_client_failed", error: error, details: "method=\(method) path=\(path)")
            throw error
        } catch {
            SkinAnalysisDiagnostics.error("http_transport_failed", error: error, details: "method=\(method) path=\(path)")
            throw SkinAnalysisAPIError.transport
        }
    }

    private static func apiError(data: Data, response: HTTPURLResponse) -> SkinAnalysisAPIError {
        let payload = try? JSONDecoder().decode(SkinAnalysisAPIErrorPayload.self, from: data)
        let nestedPayload: SkinAnalysisAPIErrorPayload? = {
            guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let error = object["error"] as? [String: Any],
                  let message = error["message"] as? String
            else { return nil }
            return SkinAnalysisAPIErrorPayload(code: error["code"] as? String ?? "REQUEST_FAILED", message: message)
        }()
        let errorPayload = payload ?? nestedPayload
        let code = errorPayload?.code.uppercased() ?? ""

        switch response.statusCode {
        case 400 where code.contains("IDEMPOTENCY"):
            return .invalidIdempotencyKey
        case 400:
            return .invalidImagePath
        case 401:
            return .notAuthenticated
        case 403:
            return .imageOwnershipMismatch
        case 404:
            return .imageNotFound
        case 409:
            return .sourceImageChanged
        case 413:
            return .imageTooLarge
        case 415, 422:
            return .unsupportedImage
        case 429:
            return .rateLimited(retryAfterSeconds: response.value(forHTTPHeaderField: "Retry-After").flatMap(Int.init))
        case 500 where code.contains("TIMEOUT"):
            return .timedOut
        case 502, 503, 504:
            return .serviceUnavailable
        default:
            return .analysisFailed(code: errorPayload?.code, message: errorPayload?.message ?? "Skin analysis could not be completed.")
        }
    }

    private static func retryAfter(from response: HTTPURLResponse) -> TimeInterval? {
        guard let rawValue = response.value(forHTTPHeaderField: "Retry-After")?
            .trimmingCharacters(in: .whitespacesAndNewlines),
              let seconds = TimeInterval(rawValue),
              seconds >= 0
        else { return nil }
        return seconds
    }
}

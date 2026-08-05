//
//  FaceScanAPIClient.swift
//  AIscend
//

import Foundation

actor FaceScanAPIClient {
    static let automaticSubscription = "Paid"
    static let automaticAccessLevel = "Paid"

    private static let faceScanPath = "api/face_scan"
    private static let scanStatusPath = "api/scan"
    private static let maximumPollingDuration: TimeInterval = 180

    private let configuration: AIscendChatConfiguration
    private let session: URLSession

    init(
        configuration: AIscendChatConfiguration = .live,
        session: URLSession? = nil
    ) {
        self.configuration = configuration
        self.session = session ?? Self.makeLongRunningSession()
    }

    func analyze(
        frontImagePath rawFrontImagePath: String,
        sideImagePath rawSideImagePath: String,
        frontImageURL rawFrontImageURL: String,
        sideImageURL rawSideImageURL: String,
        email: String,
        idToken: String
    ) async throws -> PersistedScanRecord {
        guard let baseURL = configuration.apiBaseURL else {
            throw ScanAnalysisError.missingBaseURL
        }

        let frontImagePath = try Self.validatedStoragePath(rawFrontImagePath, label: "front")
        let sideImagePath = try Self.validatedStoragePath(rawSideImagePath, label: "side")
        let frontImageURL = try Self.validatedDownloadURL(rawFrontImageURL, label: "front")
        let sideImageURL = try Self.validatedDownloadURL(rawSideImageURL, label: "side")
        let url = try Self.endpointURL(baseURL: baseURL)
        let requestBody = FaceScanAPIRequest(
            frontImagePath: frontImagePath,
            sideImagePath: sideImagePath,
            frontImageURL: frontImageURL,
            sideImageURL: sideImageURL,
            email: email,
            subscription: Self.automaticSubscription
        )

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("Bearer \(idToken)", forHTTPHeaderField: "Authorization")
        request.timeoutInterval = 180
        request.httpBody = try JSONEncoder().encode(requestBody)

        Self.logRequestStart(url: url, body: requestBody, tokenExists: !idToken.isEmpty)

        let data: Data
        let response: URLResponse
        let startedAt = Date()
        do {
            (data, response) = try await session.data(for: request)
        } catch let urlError as URLError {
            if urlError.code == .cancelled || Task.isCancelled {
                throw CancellationError()
            }
            throw ScanAnalysisError.transport(Self.transportMessage(for: urlError))
        } catch {
            if Task.isCancelled {
                throw CancellationError()
            }
            throw ScanAnalysisError.transport("The scan could not reach AIScend right now. Check your connection and try again.")
        }

        guard let httpResponse = response as? HTTPURLResponse else {
            throw ScanAnalysisError.invalidResponse
        }

        Self.logResponseFinish(data, response: httpResponse, elapsed: Date().timeIntervalSince(startedAt))

        guard (200..<300).contains(httpResponse.statusCode) else {
            throw ScanAnalysisError.backend(
                statusCode: httpResponse.statusCode,
                message: Self.backendMessage(from: data, statusCode: httpResponse.statusCode)
            )
        }

        if let job = Self.scanJob(from: data), job.needsPolling {
            return try await pollScan(
                scanID: job.scanID,
                baseURL: baseURL,
                idToken: idToken,
                fallbackEmail: email,
                frontReference: frontImageURL,
                sideReference: sideImageURL,
                initialRetryAfter: job.retryAfterSeconds
            )
        }

        Self.logReturnedJSON(
            data,
            stage: "final_scan_response",
            statusCode: httpResponse.statusCode
        )
        return try Self.decodeRecord(
            from: data,
            fallbackEmail: email,
            frontReference: frontImageURL,
            sideReference: sideImageURL,
            subscription: Self.automaticSubscription
        )
    }
}

private extension FaceScanAPIClient {
    struct FaceScanAPIRequest: Encodable {
        let frontImagePath: String
        let sideImagePath: String
        let frontImageURL: String
        let sideImageURL: String
        let email: String
        let subscription: String

        enum CodingKeys: String, CodingKey {
            case frontImagePath
            case sideImagePath
            case legacyFrontImagePath = "FrontimagePath"
            case legacySideImagePath = "SideimagePath"
            case legacyFrontImageURL = "FrontimageUrl"
            case legacySideImageURL = "SideimageUrl"
            case email
            case subscription
        }

        func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(frontImagePath, forKey: .frontImagePath)
            try container.encode(sideImagePath, forKey: .sideImagePath)
            try container.encode(frontImagePath, forKey: .legacyFrontImagePath)
            try container.encode(sideImagePath, forKey: .legacySideImagePath)
            try container.encode(frontImageURL, forKey: .legacyFrontImageURL)
            try container.encode(sideImageURL, forKey: .legacySideImageURL)
            try container.encode(email, forKey: .email)
            try container.encode(subscription, forKey: .subscription)
        }
    }

    struct ScanJob {
        let status: String
        let scanID: String
        let retryAfterSeconds: Int?
        let errorMessage: String?

        var needsPolling: Bool {
            ["uploaded", "queued", "processing"].contains(status.lowercased())
        }
    }

    struct ScanFaceResponse: Decodable {
        let status: String?
        let uid: String?
        let email: String?
        let subscription: String?
        let data: ScanPayload

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: DynamicCodingKey.self)

            status = try container.decodeIfPresent(String.self, forKey: .required("status"))
            uid = try container.decodeIfPresent(String.self, forKey: .required("uid"))
                ?? container.decodeIfPresent(String.self, forKey: .required("user_id"))
            email = try container.decodeIfPresent(String.self, forKey: .required("email"))
            subscription = try container.decodeIfPresent(String.self, forKey: .required("subscription"))

            // Normalize from the complete response. Some direct responses put
            // combined_rating and fallback branches beside `data`, while queued
            // responses put the analyzer response inside `data`.
            data = try ScanPayload(from: decoder)
        }
    }

    static func makeLongRunningSession() -> URLSession {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 180
        configuration.timeoutIntervalForResource = 240
        configuration.waitsForConnectivity = true
        return URLSession(configuration: configuration)
    }

    static func endpointURL(baseURL: URL) throws -> URL {
        var base = baseURL.absoluteString.trimmingCharacters(in: .whitespacesAndNewlines)
        while base.hasSuffix("/") {
            base.removeLast()
        }

        let endpoint: String
        if base.hasSuffix("/api/face_scan") {
            endpoint = base
        } else if base.hasSuffix("/api") {
            endpoint = "\(base)/face_scan"
        } else {
            endpoint = "\(base)/\(faceScanPath)"
        }

        guard let url = URL(string: endpoint),
              let scheme = url.scheme?.lowercased(),
              ["http", "https"].contains(scheme),
              url.host?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty != nil,
              url.path == "/api/face_scan"
        else {
            throw ScanAnalysisError.invalidEndpointURL(endpoint)
        }

        return url
    }

    static func statusURL(baseURL: URL, scanID: String) throws -> URL {
        var base = baseURL.absoluteString.trimmingCharacters(in: .whitespacesAndNewlines)
        while base.hasSuffix("/") {
            base.removeLast()
        }

        let endpoint: String
        if base.hasSuffix("/api/face_scan") {
            endpoint = String(base.dropLast("/face_scan".count)) + "/scan/\(scanID)"
        } else if base.hasSuffix("/api") {
            endpoint = "\(base)/scan/\(scanID)"
        } else {
            endpoint = "\(base)/\(scanStatusPath)/\(scanID)"
        }

        guard let url = URL(string: endpoint),
              let scheme = url.scheme?.lowercased(),
              ["http", "https"].contains(scheme),
              url.host?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty != nil,
              url.path.hasPrefix("/api/scan/")
        else {
            throw ScanAnalysisError.invalidEndpointURL(endpoint)
        }

        return url
    }

    static func validatedStoragePath(_ rawPath: String, label: String) throws -> String {
        let trimmed = rawPath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw ScanAnalysisError.missingImageURL(label)
        }

        guard URL(string: trimmed)?.scheme == nil,
              trimmed.hasPrefix("users/"),
              trimmed.contains("/uploads/"),
              trimmed.hasSuffix(".jpg") || trimmed.hasSuffix(".jpeg") || trimmed.hasSuffix(".png") || trimmed.hasSuffix(".webp")
        else {
            throw ScanAnalysisError.uploadURLNotResolved(label)
        }

        return trimmed
    }

    static func validatedDownloadURL(_ rawURL: String, label: String) throws -> String {
        let trimmed = rawURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw ScanAnalysisError.missingImageURL(label)
        }

        guard let url = URL(string: trimmed),
              url.scheme?.lowercased() == "https",
              url.host?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty != nil
        else {
            throw ScanAnalysisError.uploadURLNotResolved(label)
        }

        return trimmed
    }

    func pollScan(
        scanID: String,
        baseURL: URL,
        idToken: String,
        fallbackEmail: String,
        frontReference: String,
        sideReference: String,
        initialRetryAfter: Int?
    ) async throws -> PersistedScanRecord {
        let url = try Self.statusURL(baseURL: baseURL, scanID: scanID)
        let deadline = Date().addingTimeInterval(Self.maximumPollingDuration)
        var retryAfter = initialRetryAfter

        while Date() < deadline {
            try Task.checkCancellation()
            let delay = max(1, min(retryAfter ?? 2, 8))
            try await Task.sleep(nanoseconds: UInt64(delay) * 1_000_000_000)

            var request = URLRequest(url: url)
            request.httpMethod = "GET"
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            request.setValue("Bearer \(idToken)", forHTTPHeaderField: "Authorization")
            request.timeoutInterval = 30

            let data: Data
            let response: URLResponse
            do {
                (data, response) = try await session.data(for: request)
            } catch let urlError as URLError {
                if urlError.code == .cancelled || Task.isCancelled {
                    throw CancellationError()
                }
                throw ScanAnalysisError.transport(Self.transportMessage(for: urlError))
            }

            guard let httpResponse = response as? HTTPURLResponse else {
                throw ScanAnalysisError.invalidResponse
            }

            Self.logReturnedJSON(data, stage: "poll_response", statusCode: httpResponse.statusCode)

            guard (200..<300).contains(httpResponse.statusCode) else {
                throw ScanAnalysisError.backend(
                    statusCode: httpResponse.statusCode,
                    message: Self.backendMessage(from: data, statusCode: httpResponse.statusCode)
                )
            }

            if let job = Self.scanJob(from: data) {
                retryAfter = job.retryAfterSeconds
                switch job.status.lowercased() {
                case "completed":
                    Self.logReturnedJSON(
                        data,
                        stage: "final_scan_response",
                        statusCode: httpResponse.statusCode
                    )
                    return try Self.decodeRecord(
                        from: data,
                        fallbackEmail: fallbackEmail,
                        frontReference: frontReference,
                        sideReference: sideReference,
                        subscription: Self.automaticSubscription
                    )
                case "failed", "expired":
                    throw ScanAnalysisError.backend(
                        statusCode: 500,
                        message: job.errorMessage ?? "AIScend could not finish this scan."
                    )
                default:
                    continue
                }
            }
        }

        throw ScanAnalysisError.transport("The scan is still processing. Try again in a moment.")
    }

    static func decodeRecord(
        from data: Data,
        fallbackEmail: String?,
        frontReference: String,
        sideReference: String,
        subscription: String
    ) throws -> PersistedScanRecord {
        guard !data.isEmpty else {
            throw ScanAnalysisError.emptyResponse
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        if let response = try? decoder.decode(ScanFaceResponse.self, from: data) {
            let record = PersistedScanRecord(
                payload: response.data,
                meta: ScanResultMeta(
                    frontUrl: frontReference,
                    sideUrl: sideReference,
                    email: response.email ?? fallbackEmail,
                    type: response.subscription ?? subscription,
                    scanId: Self.scanID(from: data),
                    source: "scan-flow"
                ),
                savedAt: .now
            )

            guard record.isDisplayable else {
                throw ScanAnalysisError.invalidResponse
            }

            return record.withFallbackMeta(email: fallbackEmail, frontReference: frontReference, sideReference: sideReference, type: subscription)
        }

        if let record = try? decoder.decode(PersistedScanRecord.self, from: data), record.isDisplayable {
            return record.withFallbackMeta(email: fallbackEmail, frontReference: frontReference, sideReference: sideReference, type: subscription)
        }

        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ScanAnalysisError.decodingFailed(debugRawResponse(from: data))
        }

        for key in ["result", "scan", "data", "analysis"] {
            if let nested = object[key],
               let nestedData = try? JSONSerialization.data(withJSONObject: nested),
               let record = try? decoder.decode(PersistedScanRecord.self, from: nestedData),
               record.isDisplayable {
                return record.withFallbackMeta(email: fallbackEmail, frontReference: frontReference, sideReference: sideReference, type: subscription)
            }
        }

        let payloadObject = Self.scanPayloadObject(from: object)
        let jsonData = try JSONSerialization.data(withJSONObject: payloadObject)
        let payload: ScanPayload
        do {
            payload = try decoder.decode(ScanPayload.self, from: jsonData)
        } catch {
            Self.logDecodeFailure(error, data: data)
            throw ScanAnalysisError.decodingFailed(debugRawResponse(from: data))
        }

        let metaSource = object["meta"] ?? object
        let metaData = try? JSONSerialization.data(withJSONObject: metaSource)
        let meta = metaData.flatMap { try? decoder.decode(ScanResultMeta.self, from: $0) }
        let record = PersistedScanRecord(
            payload: payload,
            meta: meta ?? ScanResultMeta(frontUrl: frontReference, sideUrl: sideReference, email: fallbackEmail, type: subscription, scanId: Self.scanID(from: data), source: "scan-flow"),
            savedAt: .now
        )

        guard record.isDisplayable else {
            throw ScanAnalysisError.invalidResponse
        }

        return record.withFallbackMeta(email: fallbackEmail, frontReference: frontReference, sideReference: sideReference, type: subscription)
    }

    static func scanJob(from data: Data) -> ScanJob? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let status = object["status"] as? String,
              let scanID = (object["scan_id"] as? String)
                ?? (object["scanId"] as? String)
                ?? (object["id"] as? String)
        else {
            return nil
        }

        let retryAfter = object["retry_after_seconds"] as? Int
            ?? object["retryAfterSeconds"] as? Int
        let error = object["error"] as? String
            ?? object["detail"] as? String
            ?? object["message"] as? String

        return ScanJob(status: status, scanID: scanID, retryAfterSeconds: retryAfter, errorMessage: error)
    }

    static func scanID(from data: Data) -> String? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }

        if let scanID = object["scan_id"] as? String
            ?? object["scanId"] as? String
            ?? object["id"] as? String {
            return scanID
        }

        if let meta = object["meta"] as? [String: Any] {
            return meta["scanId"] as? String
                ?? meta["scan_id"] as? String
                ?? meta["id"] as? String
        }

        return nil
    }

    static func scanPayloadObject(from object: [String: Any]) -> Any {
        return object
    }

    static func looksLikeScanPayload(_ object: [String: Any]) -> Bool {
        object["Scores"] != nil
        || object["scores"] != nil
        || object["front_profile"] != nil
        || object["frontProfile"] != nil
        || object["side_profile"] != nil
        || object["sideProfile"] != nil
    }

    static func logRequestStart(url: URL, body: FaceScanAPIRequest, tokenExists: Bool) {
        #if DEBUG
        print(
            """
            [FaceScanAPIClient] Starting face scan request to \(url.absoluteString)
            [FaceScanAPIClient] Request body fields: frontImagePath/FrontimagePath path length=\(body.frontImagePath.count), sideImagePath/SideimagePath path length=\(body.sideImagePath.count), FrontimageUrl length=\(body.frontImageURL.count), SideimageUrl length=\(body.sideImageURL.count), email set=\(!body.email.isEmpty), subscription set=\(!body.subscription.isEmpty), token exists=\(tokenExists)
            """
        )
        #endif
    }

    static func logResponseFinish(_ data: Data, response: HTTPURLResponse, elapsed: TimeInterval) {
        #if DEBUG
        print(
            """
            [FaceScanAPIClient] Face scan completed with status \(response.statusCode) in \(String(format: "%.1f", elapsed))s
            [FaceScanAPIClient] Backend response \(response.statusCode) \(response.url?.absoluteString ?? "")
            """
        )
        #endif
        logReturnedJSON(data, stage: "initial_response", statusCode: response.statusCode)
    }

    static func logReturnedJSON(_ data: Data, stage: String, statusCode: Int) {
        #if DEBUG
        let body: String
        if let jsonObject = try? JSONSerialization.jsonObject(with: data),
           JSONSerialization.isValidJSONObject(jsonObject),
           let prettyData = try? JSONSerialization.data(
               withJSONObject: sanitizedJSONValue(jsonObject),
               options: [.prettyPrinted, .sortedKeys]
           ),
           let prettyBody = String(data: prettyData, encoding: .utf8) {
            body = prettyBody
        } else {
            body = String(data: data, encoding: .utf8) ?? "<\(data.count) bytes; not utf8>"
        }

        print("[FaceScan][RETURN_JSON] stage=\(stage) status=\(statusCode)\n\(body)")
        #endif
    }

    static func sanitizedJSONValue(_ value: Any) -> Any {
        if let dictionary = value as? [String: Any] {
            return dictionary.reduce(into: [String: Any]()) { result, entry in
                let key = entry.key.lowercased()
                if key.contains("token")
                    || key.contains("authorization")
                    || key.contains("api_key")
                    || key.contains("apikey") {
                    result[entry.key] = "<redacted>"
                } else {
                    result[entry.key] = sanitizedJSONValue(entry.value)
                }
            }
        }

        if let array = value as? [Any] {
            return array.map(sanitizedJSONValue)
        }

        if let string = value as? String,
           let url = URL(string: string),
           let scheme = url.scheme?.lowercased(),
           scheme == "http" || scheme == "https",
           var components = URLComponents(url: url, resolvingAgainstBaseURL: false) {
            components.queryItems = components.queryItems?.map { item in
                let key = item.name.lowercased()
                let sensitive = key.contains("token") || key.contains("key")
                return URLQueryItem(name: item.name, value: sensitive ? "<redacted>" : item.value)
            }
            return components.string ?? string
        }

        return value
    }

    static func logDecodeFailure(_ error: Error, data: Data) {
        #if DEBUG
        print(
            """
            [FaceScanAPIClient] Decoding failed: \(error)
            [FaceScanAPIClient] Raw response prefix: \(debugRawResponse(from: data))
            """
        )
        #endif
    }

    static func debugRawResponse(from data: Data) -> String {
        #if DEBUG
        let raw = String(data: data, encoding: .utf8) ?? "<\(data.count) bytes; not utf8>"
        return String(raw.prefix(500))
        #else
        return ""
        #endif
    }

    static func backendMessage(from data: Data, statusCode: Int) -> String {
        if let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            for key in ["detail", "error", "message"] {
                if let message = object[key] as? String, !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    return actionableMessage(from: message, statusCode: statusCode)
                }

                if let details = object[key] as? [[String: Any]] {
                    let messages = details.compactMap { detail -> String? in
                        guard let message = detail["msg"] as? String else { return nil }
                        let location = (detail["loc"] as? [Any])?
                            .compactMap { "\($0)" }
                            .filter { $0 != "body" }
                            .joined(separator: " ")

                        if let location, !location.isEmpty {
                            return "\(location): \(message)"
                        }

                        return message
                    }

                    if !messages.isEmpty {
                        return actionableMessage(from: messages.joined(separator: "\n"), statusCode: statusCode)
                    }
                }
            }
        }

        return actionableMessage(from: nil, statusCode: statusCode)
    }

    static func actionableMessage(from rawMessage: String?, statusCode: Int) -> String {
        let message = rawMessage?.trimmingCharacters(in: .whitespacesAndNewlines)

        if let message, !message.isEmpty {
            return message
        }

        switch statusCode {
        case 400:
            return "AIScend could not read these photos. Use clear, well-lit front and side images and try again."
        case 401:
            return "Your session expired. Sign in again, then rerun the scan."
        case 403:
            return "This scan is blocked for the current account. Confirm you are signed in with the same email and try again."
        case 413:
            return "The photos are too large to upload. Try retaking them or choosing smaller images."
        case 500...599:
            return "The scan server hit an issue while processing your photos. Please try again in a moment."
        default:
            return "AIScend could not analyze this scan right now. Please try again."
        }
    }

    static func transportMessage(for error: URLError) -> String {
        switch error.code {
        case .cancelled:
            return "Scan cancelled."
        case .notConnectedToInternet, .networkConnectionLost:
            return "Your connection dropped while uploading the scan. Check Wi-Fi or cellular, then try again."
        case .timedOut:
            return "The scan took longer than expected. Try again with a stronger connection."
        case .cannotFindHost, .cannotConnectToHost:
            return "AIScend could not reach the scan server. Check the API URL and try again."
        default:
            return "The scan could not reach AIScend right now. Check your connection and try again."
        }
    }
}

private extension PersistedScanRecord {
    func withFallbackMeta(email: String?, frontReference: String, sideReference: String, type: String) -> PersistedScanRecord {
        var copy = self
        if copy.meta.email?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true {
            copy.meta.email = email
        }
        if copy.meta.frontUrl?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true {
            copy.meta.frontUrl = frontReference
        }
        if copy.meta.sideUrl?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true {
            copy.meta.sideUrl = sideReference
        }
        if copy.meta.type?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true {
            copy.meta.type = type
        }
        if copy.meta.source?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true {
            copy.meta.source = "scan-flow"
        }
        if copy.savedAt == nil {
            copy.savedAt = .now
        }
        return copy
    }
}

private extension String {
    var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}

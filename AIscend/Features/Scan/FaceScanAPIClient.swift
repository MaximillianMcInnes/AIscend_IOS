//
//  FaceScanAPIClient.swift
//  AIscend
//

import Foundation
import os

/// Scans the server accepted but the app never got a result for (a dropped poll, the app
/// timing out first, or iOS closing the app mid-scan). Retrying with the same photos resumes
/// that job instead of starting a new one, which the server's 30s per-user cooldown would
/// reject with a 429. Kept on disk so a relaunch can still collect the result.
actor PendingFaceScanStore {
    static let shared = PendingFaceScanStore()

    struct Entry: Codable, Sendable {
        let scanID: String
        let fingerprint: String
        let frontReference: String
        let sideReference: String
        let createdAt: Date
    }

    /// Server results live for days; this only stops a very old job from being polled.
    private static let maximumAge: TimeInterval = 24 * 60 * 60
    private static let defaultsKey = "aiscend.faceScan.pending.v1"
    private var entry: Entry?

    init() {
        entry = UserDefaults.standard.data(forKey: Self.defaultsKey)
            .flatMap { try? JSONDecoder().decode(Entry.self, from: $0) }
    }

    func resumable(for fingerprint: String) -> Entry? {
        guard let entry, entry.fingerprint == fingerprint,
              Date().timeIntervalSince(entry.createdAt) < Self.maximumAge
        else { return nil }
        return entry
    }

    func remember(_ entry: Entry) {
        self.entry = entry
        UserDefaults.standard.set(try? JSONEncoder().encode(entry), forKey: Self.defaultsKey)
    }

    func clear(scanID: String) {
        if entry?.scanID == scanID {
            entry = nil
            UserDefaults.standard.removeObject(forKey: Self.defaultsKey)
        }
    }
}

/// One line per scan step, tagged with the attempt id (sent as `X-Client-Request-ID`) and the
/// server `scan_id`, so a failed attempt can be matched to the server logs. Logged through
/// os.Logger so it shows in Console / `log stream` in release builds too; no personal data.
enum FaceScanTrace {
    private static let logger = Logger(subsystem: "uk.co.aiscend.AIscend", category: "FaceScan")

    static func log(_ attemptID: String, _ message: String) {
        logger.notice("[FaceScan][TRACE] attempt=\(attemptID, privacy: .public) \(message, privacy: .public)")
        #if DEBUG
        print("[FaceScan][TRACE] attempt=\(attemptID) \(message)")
        #endif
    }
}

actor FaceScanAPIClient {
    static let automaticSubscription = "Paid"
    static let automaticAccessLevel = "Paid"

    private static let faceScanPath = "api/face_scan"
    private static let scanStatusPath = "api/scan"
    private static let maximumPollingDuration: TimeInterval = 180
    /// Polls that may fail in a row (network blip, 404 before the job is visible, 5xx)
    /// before the scan is reported as failed. A single bad poll used to fail the scan.
    private static let maximumConsecutivePollFailures = 6
    private static let maximumCreateAttempts = 5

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
        idToken: String,
        imageFingerprint: String? = nil
    ) async throws -> PersistedScanRecord {
        guard let baseURL = configuration.apiBaseURL else {
            throw ScanAnalysisError.missingBaseURL
        }
        let attemptID = Self.makeAttemptID()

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
        request.setValue(attemptID, forHTTPHeaderField: "X-Client-Request-ID")
        request.timeoutInterval = 180
        request.httpBody = try JSONEncoder().encode(requestBody)

        Self.logRequestStart(url: url, body: requestBody, tokenExists: !idToken.isEmpty)
        FaceScanTrace.log(attemptID, "stage=create start url=\(url.absoluteString)")

        let (data, httpResponse) = try await createScan(request: request, attemptID: attemptID)

        guard (200..<300).contains(httpResponse.statusCode) else {
            FaceScanTrace.log(attemptID, "stage=create FAIL status=\(httpResponse.statusCode) body=\(Self.traceSnippet(data))")
            throw Self.failureError(from: data, statusCode: httpResponse.statusCode)
        }

        // A 2xx that still carries the failure envelope is a failed scan, not a result.
        if let failure = ScanBackendFailure.parse(data) {
            FaceScanTrace.log(attemptID, "stage=create FAIL status=\(httpResponse.statusCode) code=\(failure.code.rawValue)")
            throw ScanBackendFailure.error(for: failure, statusCode: httpResponse.statusCode)
        }

        if let job = Self.scanJob(from: data), job.needsPolling {
            FaceScanTrace.log(attemptID, "stage=create ok status=\(httpResponse.statusCode) scan_id=\(job.scanID) job=\(job.status)")
            if let imageFingerprint {
                await PendingFaceScanStore.shared.remember(.init(
                    scanID: job.scanID,
                    fingerprint: imageFingerprint,
                    frontReference: frontImageURL,
                    sideReference: sideImageURL,
                    createdAt: .now
                ))
            }
            let record = try await pollScan(
                scanID: job.scanID,
                baseURL: baseURL,
                idToken: idToken,
                fallbackEmail: email,
                frontReference: frontImageURL,
                sideReference: sideImageURL,
                initialRetryAfter: job.retryAfterSeconds,
                attemptID: attemptID
            )
            await PendingFaceScanStore.shared.clear(scanID: job.scanID)
            return record
        }

        FaceScanTrace.log(attemptID, "stage=create ok status=\(httpResponse.statusCode) direct-result")

        // `logResponseFinish` already logs direct responses. Avoid pretty-printing
        // the same large analysis payload twice in debug builds.
        return try Self.decodeRecord(
            from: data,
            fallbackEmail: email,
            frontReference: frontImageURL,
            sideReference: sideImageURL,
            subscription: Self.automaticSubscription,
            attemptID: attemptID
        )
    }

    /// Wakes the scan server while the person is still taking photos. The backend scales to
    /// zero when idle, and the first scan after that used to fail while the instance loaded
    /// its models, which is why the same photos often needed three tries. Any response,
    /// even a 404, means an instance is up; errors are ignored.
    func warmUp() async {
        guard let baseURL = configuration.apiBaseURL,
              let url = try? Self.endpointURL(baseURL: baseURL) else { return }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 30
        _ = try? await session.data(for: request)
    }

    /// Picks up a scan the server already accepted for these exact photos. Returns nil when
    /// there is nothing to resume (or the old job is gone), so the caller starts a new scan.
    func resumePendingScan(
        imageFingerprint: String,
        email: String,
        idToken: String
    ) async throws -> PersistedScanRecord? {
        guard let baseURL = configuration.apiBaseURL,
              let pending = await PendingFaceScanStore.shared.resumable(for: imageFingerprint)
        else { return nil }

        let attemptID = Self.makeAttemptID()
        FaceScanTrace.log(attemptID, "stage=resume scan_id=\(pending.scanID) age=\(Int(Date().timeIntervalSince(pending.createdAt)))s")
        do {
            let record = try await pollScan(
                scanID: pending.scanID,
                baseURL: baseURL,
                idToken: idToken,
                fallbackEmail: email,
                frontReference: pending.frontReference,
                sideReference: pending.sideReference,
                initialRetryAfter: 0,
                attemptID: attemptID
            )
            await PendingFaceScanStore.shared.clear(scanID: pending.scanID)
            return record
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            // The old job failed or vanished; forget it and let the caller start fresh.
            FaceScanTrace.log(attemptID, "stage=resume gave-up scan_id=\(pending.scanID) error=\(error.localizedDescription)")
            await PendingFaceScanStore.shared.clear(scanID: pending.scanID)
            return nil
        }
    }

    /// Sends the create request, retrying only when it is safe: the request never reached the
    /// server, the server is briefly unavailable (502/503/504, usually a cold start), or the
    /// per-user cooldown (429) from a scan that is still finishing.
    private func createScan(request: URLRequest, attemptID: String) async throws -> (Data, HTTPURLResponse) {
        var attempt = 0
        while true {
            attempt += 1
            let startedAt = Date()
            do {
                let (data, response) = try await session.data(for: request)
                guard let httpResponse = response as? HTTPURLResponse else {
                    throw ScanAnalysisError.invalidResponse
                }
                let normalized = Self.normalizedJSONData(data)
                Self.logResponseFinish(normalized, response: httpResponse, elapsed: Date().timeIntervalSince(startedAt))

                let retryDelay: UInt64?
                switch httpResponse.statusCode {
                case 502, 503, 504:
                    // Cloud Run answers with these while a scaled-to-zero instance is still
                    // loading its models. Back off long enough to cover that cold start; a
                    // retry of a request that did reach the server lands on the 429 below.
                    retryDelay = UInt64(min(4 * attempt, 12))
                case 429 where Self.isCooldownResponse(normalized):
                    retryDelay = 11
                default:
                    retryDelay = nil
                }

                if let retryDelay, attempt < Self.maximumCreateAttempts {
                    FaceScanTrace.log(attemptID, "stage=create retry status=\(httpResponse.statusCode) attempt=\(attempt) wait=\(retryDelay)s")
                    try await Task.sleep(nanoseconds: retryDelay * 1_000_000_000)
                    continue
                }
                return (normalized, httpResponse)
            } catch let urlError as URLError {
                if urlError.code == .cancelled || Task.isCancelled {
                    throw CancellationError()
                }
                FaceScanTrace.log(attemptID, "stage=create transport-error code=\(urlError.code.rawValue) attempt=\(attempt)")
                if Self.requestNeverReachedServer(urlError), attempt < Self.maximumCreateAttempts {
                    try await Task.sleep(nanoseconds: UInt64(2 * attempt) * 1_000_000_000)
                    continue
                }
                throw ScanAnalysisError.transport(Self.transportMessage(for: urlError))
            } catch let error as ScanAnalysisError {
                throw error
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                if Task.isCancelled {
                    throw CancellationError()
                }
                FaceScanTrace.log(attemptID, "stage=create error=\(error.localizedDescription)")
                throw ScanAnalysisError.transport("The scan could not reach AIscend right now. Check your connection and try again.")
            }
        }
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
        initialRetryAfter: Int?,
        attemptID: String
    ) async throws -> PersistedScanRecord {
        let url = try Self.statusURL(baseURL: baseURL, scanID: scanID)
        let startedAt = Date()
        let deadline = startedAt.addingTimeInterval(Self.maximumPollingDuration)
        var retryAfter = initialRetryAfter
        var pollCount = 0
        var consecutiveFailures = 0
        var lastFailure: ScanAnalysisError = .transport("The scan is still processing. Try again in a moment.")

        // A bad poll is not a failed scan: the job keeps running server-side. Only give up
        // after several failures in a row, or when the server says the job itself failed.
        func recordSoftFailure(_ error: ScanAnalysisError, reason: String) throws {
            consecutiveFailures += 1
            lastFailure = error
            FaceScanTrace.log(attemptID, "stage=poll soft-fail scan_id=\(scanID) poll=\(pollCount) consecutive=\(consecutiveFailures) reason=\(reason)")
            if consecutiveFailures >= Self.maximumConsecutivePollFailures {
                FaceScanTrace.log(attemptID, "stage=poll FAIL scan_id=\(scanID) after \(consecutiveFailures) consecutive failures")
                throw error
            }
        }

        while Date() < deadline {
            try Task.checkCancellation()
            let baseDelay = retryAfter ?? 2
            let backoff = consecutiveFailures > 0 ? min(consecutiveFailures * 2, 8) : 0
            let delay = max(1, min(max(baseDelay, backoff), 8))
            try await Task.sleep(nanoseconds: UInt64(delay) * 1_000_000_000)
            pollCount += 1

            var request = URLRequest(url: url)
            request.httpMethod = "GET"
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            request.setValue("Bearer \(idToken)", forHTTPHeaderField: "Authorization")
            request.setValue(attemptID, forHTTPHeaderField: "X-Client-Request-ID")
            request.timeoutInterval = 30

            let rawData: Data
            let response: URLResponse
            do {
                (rawData, response) = try await session.data(for: request)
            } catch let urlError as URLError {
                if urlError.code == .cancelled || Task.isCancelled {
                    throw CancellationError()
                }
                try recordSoftFailure(
                    .transport(Self.transportMessage(for: urlError)),
                    reason: "transport code=\(urlError.code.rawValue)"
                )
                continue
            }

            guard let httpResponse = response as? HTTPURLResponse else {
                try recordSoftFailure(.invalidResponse, reason: "non-http response")
                continue
            }

            let data = Self.normalizedJSONData(rawData)
            Self.logReturnedJSON(data, stage: "poll_response", statusCode: httpResponse.statusCode)

            guard (200..<300).contains(httpResponse.statusCode) else {
                let error = Self.failureError(from: data, statusCode: httpResponse.statusCode)
                // A coded failure is the scan job's verdict (bad photo, auth, input), so
                // stop polling instead of retrying it six times.
                let failure = ScanBackendFailure.parse(data)
                let isDefinitive = failure.map { !$0.code.isTransientDuringPolling } ?? false
                switch httpResponse.statusCode {
                case _ where isDefinitive:
                    FaceScanTrace.log(attemptID, "stage=poll FAIL scan_id=\(scanID) status=\(httpResponse.statusCode) code=\(failure?.code.rawValue ?? "-")")
                    throw error
                case 401, 403:
                    FaceScanTrace.log(attemptID, "stage=poll FAIL scan_id=\(scanID) status=\(httpResponse.statusCode) body=\(Self.traceSnippet(data))")
                    throw error
                default:
                    // 404 right after create (job not visible yet), 408/429, and 5xx are transient.
                    try recordSoftFailure(error, reason: "status=\(httpResponse.statusCode) body=\(Self.traceSnippet(data))")
                    continue
                }
            }

            if let failure = ScanBackendFailure.parse(data), !failure.code.isTransientDuringPolling {
                FaceScanTrace.log(attemptID, "stage=poll FAIL scan_id=\(scanID) status=\(httpResponse.statusCode) code=\(failure.code.rawValue)")
                throw ScanBackendFailure.error(for: failure, statusCode: httpResponse.statusCode)
            }

            guard let job = Self.scanJob(from: data) else {
                try recordSoftFailure(.invalidResponse, reason: "unreadable poll body=\(Self.traceSnippet(data))")
                continue
            }

            consecutiveFailures = 0
            retryAfter = job.retryAfterSeconds
            switch job.status.lowercased() {
            case "completed":
                Self.logReturnedJSON(data, stage: "final_scan_response", statusCode: httpResponse.statusCode)
                FaceScanTrace.log(attemptID, "stage=poll completed scan_id=\(scanID) polls=\(pollCount) elapsed=\(Int(Date().timeIntervalSince(startedAt)))s bytes=\(data.count)")
                return try Self.decodeRecord(
                    from: data,
                    fallbackEmail: fallbackEmail,
                    frontReference: frontReference,
                    sideReference: sideReference,
                    subscription: Self.automaticSubscription,
                    attemptID: attemptID
                )
            case "failed", "expired":
                FaceScanTrace.log(attemptID, "stage=poll FAIL scan_id=\(scanID) job=\(job.status) error=\(job.errorMessage ?? "-")")
                let photoIssues = ScanPhotoIssueParser.issues(fromResponseBody: data)
                    + ScanPhotoIssueParser.issues(fromMessage: job.errorMessage ?? "")
                if !photoIssues.isEmpty {
                    throw ScanAnalysisError.photoRejected(ScanPhotoIssueParser.deduplicated(photoIssues))
                }
                if let failure = ScanBackendFailure.parse(data) {
                    throw ScanBackendFailure.error(for: failure, statusCode: 500)
                }
                throw ScanAnalysisError.backend(
                    statusCode: 500,
                    message: job.errorMessage ?? "AIscend could not finish this scan."
                )
            default:
                if pollCount == 1 || pollCount % 5 == 0 {
                    FaceScanTrace.log(attemptID, "stage=poll waiting scan_id=\(scanID) job=\(job.status) poll=\(pollCount)")
                }
                continue
            }
        }

        FaceScanTrace.log(attemptID, "stage=poll FAIL scan_id=\(scanID) deadline after \(pollCount) polls")
        if consecutiveFailures > 0 {
            throw lastFailure
        }
        throw ScanAnalysisError.transport("The scan is still processing. Try again in a moment.")
    }

    static func decodeRecord(
        from data: Data,
        fallbackEmail: String?,
        frontReference: String,
        sideReference: String,
        subscription: String,
        attemptID: String = "-"
    ) throws -> PersistedScanRecord {
        guard !data.isEmpty else {
            FaceScanTrace.log(attemptID, "stage=decode FAIL empty body")
            throw ScanAnalysisError.emptyResponse
        }
        let data = normalizedJSONData(data)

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

            if record.isDisplayable {
                FaceScanTrace.log(attemptID, "stage=decode ok shape=status-envelope \(ScanResultCoverage.summary(for: record))")
                return record.withFallbackMeta(email: fallbackEmail, frontReference: frontReference, sideReference: sideReference, type: subscription)
            }
            // Fall through: another response shape may still carry a displayable result.
            FaceScanTrace.log(attemptID, "stage=decode envelope-not-displayable keys=\(topLevelKeys(data))")
        }

        if let record = try? decoder.decode(PersistedScanRecord.self, from: data), record.isDisplayable {
            return record.withFallbackMeta(email: fallbackEmail, frontReference: frontReference, sideReference: sideReference, type: subscription)
        }

        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            FaceScanTrace.log(attemptID, "stage=decode FAIL not-json body=\(traceSnippet(data))")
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
            FaceScanTrace.log(attemptID, "stage=decode FAIL error=\(error) keys=\(topLevelKeys(data))")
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
            FaceScanTrace.log(attemptID, "stage=decode FAIL not-displayable keys=\(topLevelKeys(data)) \(ScanResultCoverage.summary(for: record))")
            throw ScanAnalysisError.invalidResponse
        }

        FaceScanTrace.log(attemptID, "stage=decode ok shape=raw-payload \(ScanResultCoverage.summary(for: record))")
        return record.withFallbackMeta(email: fallbackEmail, frontReference: frontReference, sideReference: sideReference, type: subscription)
    }

    static func makeAttemptID() -> String {
        "ios-" + UUID().uuidString.prefix(8).lowercased()
    }

    static func topLevelKeys(_ data: Data) -> String {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return "<not-an-object>"
        }
        var keys = object.keys.sorted()
        if let nested = object["data"] as? [String: Any] {
            keys.append("data.{\(nested.keys.sorted().joined(separator: ","))}")
        }
        return keys.joined(separator: ",")
    }

    static func traceSnippet(_ data: Data) -> String {
        let text = String(data: data.prefix(300), encoding: .utf8) ?? "<\(data.count) bytes>"
        return text.replacingOccurrences(of: "\n", with: " ")
    }

    /// The server's per-user "one scan at a time" cooldown, as opposed to the hourly/daily limits.
    static func isCooldownResponse(_ data: Data) -> Bool {
        let body = String(data: data, encoding: .utf8)?.lowercased() ?? ""
        return body.contains("wait before starting another scan")
    }

    /// Errors where the request body was never delivered, so sending it again cannot create
    /// a second scan job.
    static func requestNeverReachedServer(_ error: URLError) -> Bool {
        switch error.code {
        case .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed, .notConnectedToInternet,
             .secureConnectionFailed, .internationalRoamingOff, .dataNotAllowed:
            return true
        default:
            return false
        }
    }

    /// Python servers can emit `NaN`/`Infinity`, which strict JSON parsing rejects outright.
    /// Re-encode such bodies with those numbers as null so one bad metric cannot fail a scan.
    static func normalizedJSONData(_ data: Data) -> Data {
        guard !data.isEmpty, (try? JSONSerialization.jsonObject(with: data)) == nil,
              let lenient = try? JSONSerialization.jsonObject(with: data, options: [.json5Allowed]),
              let repaired = try? JSONSerialization.data(withJSONObject: replacingNonFiniteNumbers(lenient))
        else { return data }
        return repaired
    }

    static func replacingNonFiniteNumbers(_ value: Any) -> Any {
        if let dictionary = value as? [String: Any] {
            return dictionary.mapValues(replacingNonFiniteNumbers)
        }
        if let array = value as? [Any] {
            return array.map(replacingNonFiniteNumbers)
        }
        if let number = value as? NSNumber,
           CFGetTypeID(number) != CFBooleanGetTypeID(),
           !number.doubleValue.isFinite {
            return NSNull()
        }
        return value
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
            ?? (object["error"] as? [String: Any])?["message"] as? String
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

    /// Maps a non-2xx scan response to the most specific error available: per-photo
    /// issues first, then the backend's error code, then the status code.
    static func failureError(from data: Data, statusCode: Int) -> ScanAnalysisError {
        let photoIssues = ScanPhotoIssueParser.issues(fromResponseBody: data)
        if !photoIssues.isEmpty {
            return .photoRejected(photoIssues)
        }
        if let failure = ScanBackendFailure.parse(data) {
            return ScanBackendFailure.error(for: failure, statusCode: statusCode)
        }
        return .backend(statusCode: statusCode, message: backendMessage(from: data, statusCode: statusCode))
    }

    static func backendMessage(from data: Data, statusCode: Int) -> String {
        if let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            for key in ["detail", "error", "message"] {
                if let message = object[key] as? String, !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    return actionableMessage(from: message, statusCode: statusCode)
                }

                if let detail = object[key] as? [String: Any],
                   let message = detail["message"] as? String,
                   !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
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
            return "AIscend could not read these photos. Use clear, well-lit front and side images and try again."
        case 401:
            return "Your session expired. Sign in again, then rerun the scan."
        case 403:
            return "This scan is blocked for the current account. Confirm you are signed in with the same email and try again."
        case 413:
            return "The photos are too large to upload. Try retaking them or choosing smaller images."
        case 500...599:
            return "The scan server hit an issue while processing your photos. Please try again in a moment."
        default:
            return "AIscend could not analyze this scan right now. Please try again."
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
            return "AIscend could not reach the scan server. Check the API URL and try again."
        default:
            return "The scan could not reach AIscend right now. Check your connection and try again."
        }
    }
}

/// Works out which scan photo (front or side) a backend error is about.
///
/// The scan server answers photo rejections with a structured `detail.photos`
/// list. Older servers and failed analysis jobs only send text such as
/// "Side image rejected: No face detected.", so that is parsed as a fallback.
enum ScanPhotoIssueParser {
    static func issues(fromResponseBody data: Data) -> [ScanPhotoIssue] {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return []
        }

        for key in ["detail", "error"] {
            if let detail = object[key] as? [String: Any] {
                let structured = structuredIssues(from: detail)
                if !structured.isEmpty {
                    return structured
                }
            }
        }

        let structured = structuredIssues(from: object)
        if !structured.isEmpty {
            return structured
        }

        for key in ["detail", "error", "message"] {
            if let message = object[key] as? String {
                let parsed = issues(fromMessage: message)
                if !parsed.isEmpty {
                    return parsed
                }
            }
            if let detail = object[key] as? [String: Any], let message = detail["message"] as? String {
                let parsed = issues(fromMessage: message)
                if !parsed.isEmpty {
                    return parsed
                }
            }
        }

        return []
    }

    /// Only returns issues when the text clearly names a photo *and* a known
    /// photo problem, so server faults are never blamed on the user's photos.
    static func issues(fromMessage rawMessage: String) -> [ScanPhotoIssue] {
        let sentences = rawMessage
            .components(separatedBy: CharacterSet(charactersIn: ".\n;"))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        var issues: [ScanPhotoIssue] = []
        var lastSlots: [ScanPhotoSlot] = []
        for sentence in sentences {
            let lowered = sentence.lowercased()
            let mentioned = slots(mentionedIn: lowered)
            let slotsForSentence = mentioned.isEmpty ? lastSlots : mentioned
            if !mentioned.isEmpty {
                lastSlots = mentioned
            }

            for slot in slotsForSentence {
                if let message = friendlyMessage(for: reason(in: lowered), slot: slot) {
                    issues.append(ScanPhotoIssue(slot: slot, message: message))
                }
            }
        }

        return deduplicated(issues)
    }

    static func deduplicated(_ issues: [ScanPhotoIssue]) -> [ScanPhotoIssue] {
        var seen = Set<ScanPhotoSlot>()
        return issues.filter { seen.insert($0.slot).inserted }
    }

    static func friendlyMessage(for reason: String?, slot: ScanPhotoSlot) -> String? {
        let photo = slot.photoName
        switch reason {
        case "no_face":
            return slot == .front
                ? "We couldn't find a face in your front photo. Look straight at the camera with your whole face in frame."
                : "We couldn't find a side profile in your side photo. Turn fully sideways so your nose, lips, and chin show in outline."
        case "multiple_faces":
            return "More than one face is in your \(photo). Make sure only you are in the shot."
        case "face_too_small":
            return "Your face is too small in the \(photo). Move closer so your face fills the guide."
        case "unreadable":
            return "Your \(photo) couldn't be read. Pick a different photo or retake it in AIscend."
        case "bad_dimensions":
            return "Your \(photo) is too small or an unusual size. Use a normal camera photo."
        case "too_large":
            return "Your \(photo) file is too large. Retake it in AIscend."
        case "unsafe":
            return "Your \(photo) was blocked by our safety checks. Use a different photo."
        case "duplicate":
            return "Your \(photo) was already used in a recent scan. Take a new \(photo)."
        case "missing":
            return "Your \(photo) didn't finish uploading. Try again."
        case "landmarks":
            return "We couldn't map your features in the \(photo). Retake it sharp and evenly lit, with nothing covering your face."
        default:
            return nil
        }
    }

    private static func structuredIssues(from detail: [String: Any]) -> [ScanPhotoIssue] {
        var entries: [[String: Any]] = []
        if let photos = detail["photos"] as? [[String: Any]] {
            entries = photos
        } else if detail["photo"] != nil {
            entries = [detail]
        }

        return deduplicated(entries.compactMap { entry in
            guard let rawSlot = (entry["photo"] as? String)?.lowercased(),
                  let slot = ScanPhotoSlot(rawValue: rawSlot)
            else {
                return nil
            }

            let reasonCode = (entry["reason"] as? String)?.lowercased()
            let message = (entry["message"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            let resolved = (message?.isEmpty == false ? message : nil)
                ?? friendlyMessage(for: reasonCode, slot: slot)
                ?? "Your \(slot.photoName) couldn't be used. Retake it and try again."
            return ScanPhotoIssue(slot: slot, message: resolved)
        })
    }

    static func slots(mentionedIn text: String) -> [ScanPhotoSlot] {
        var slots: [ScanPhotoSlot] = []
        if text.range(of: #"\bfront(al)?\b"#, options: .regularExpression) != nil {
            slots.append(.front)
        }
        if text.range(of: #"\b(side|profile)\b"#, options: .regularExpression) != nil {
            slots.append(.side)
        }
        return slots
    }

    private static func reason(in text: String) -> String? {
        let rules: [(String, [String])] = [
            ("multiple_faces", ["multiple face", "more than one face", "multiple people"]),
            ("no_face", ["no face", "face not detected", "no profile", "could not detect", "could not find a face"]),
            ("face_too_small", ["too small in", "face is too small", "face too small"]),
            ("bad_dimensions", ["dimensions"]),
            ("too_large", ["too large"]),
            ("unreadable", ["corrupt", "unreadable", "could not be decoded", "unsupported mime"]),
            ("unsafe", ["safety"]),
            ("duplicate", ["already submitted", "already used"]),
            ("missing", ["was not found", "missing staged"]),
            ("landmarks", ["landmark", "blur", "occluded"])
        ]

        return rules.first { _, needles in needles.contains { text.contains($0) } }?.0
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

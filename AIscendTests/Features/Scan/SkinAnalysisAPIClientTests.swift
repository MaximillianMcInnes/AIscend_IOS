//
//  SkinAnalysisAPIClientTests.swift
//  AIscendTests
//

import Foundation
import Testing
@testable import AIscend

@Suite(.serialized)
struct SkinAnalysisAPIClientTests {
    @Test func createUsesExactEndpointBearerTokenIdempotencyAndStoragePathBody() async throws {
        let session = Self.stubbedSession { request in
            #expect(request.url?.path == "/api/v1/skin/analyses")
            #expect(request.httpMethod == "POST")
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer firebase-token")
            #expect(request.value(forHTTPHeaderField: "Idempotency-Key") == "550e8400-e29b-41d4-a716-446655440000")
            #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")

            let body = try Self.bodyData(from: request)
            let object = try #require(JSONSerialization.jsonObject(with: body) as? [String: String])
            #expect(object == [
                "image_path": "users/user-1/uploads/skin-photo.jpg",
                "request_id": "550e8400-e29b-41d4-a716-446655440000"
            ])

            return Self.response(
                url: try #require(request.url),
                status: 202,
                json: #"{"analysis_id":"16bb9d77-a3d1-4d89-94a8-0ed949f67729","status":"processing"}"#
            )
        }
        defer { SkinAnalysisURLProtocolStub.handler = nil }

        let client = SkinAnalysisAPIClient(session: session)
        let accepted = try await client.createAnalysis(
            imagePath: "users/user-1/uploads/skin-photo.jpg",
            idToken: "firebase-token",
            idempotencyKey: "550e8400-e29b-41d4-a716-446655440000"
        )

        #expect(accepted.analysisID == "16bb9d77-a3d1-4d89-94a8-0ed949f67729")
        #expect(accepted.status == .processing)
    }

    @Test func completedEnvelopeMapsEveryDocumentedMetricWithoutTreatingSkinTypeAsScore() throws {
        let response = try JSONDecoder().decode(
            SkinAnalysisStatusResponse.self,
            from: Data(Self.completedResponse.utf8)
        )
        let scan = try response.savedScan(
            userUID: "user-1",
            originalImageURL: URL(fileURLWithPath: "/tmp/original.jpg")
        )

        #expect(scan.scanID == "16bb9d77-a3d1-4d89-94a8-0ed949f67729")
        #expect(scan.processingVersion == "skin-analysis-v1")
        #expect(scan.improvedImageURL?.absoluteString == "https://example.com/enhanced.jpg")
        #expect(scan.skinType?.category == .normal)
        #expect(scan.skinType?.modelProbability == 0.81)
        #expect(scan.metrics.count == 15)

        let hydration = try #require(scan.metrics.first { $0.type == .hydration })
        #expect(hydration.scoreDirection == .higherIsBetter)
        #expect(hydration.positiveDisplayScore == 7.2)

        let oiliness = try #require(scan.metrics.first { $0.type == .oiliness })
        #expect(oiliness.scoreDirection == .balancedAtFive)
        #expect(abs((oiliness.positiveDisplayScore ?? 0) - 9.8) < 0.0001)

        #expect(scan.metrics.contains { $0.type == .crowFeet })
        #expect(scan.metrics.contains { $0.type == .foreheadLines })
        #expect(scan.metrics.contains { $0.type == .nasolabialFolds })
        #expect(scan.metrics.contains { $0.type == .rosaceaLikeRedness })
        #expect(scan.metrics.contains { $0.type == .eczemaLikeIrritation })
        #expect(scan.metrics.contains { $0.type == .underEye })
    }

    @Test func productionEnvelopeDecodesAllReturnedFieldsWithoutSkinAge() throws {
        let response = try JSONDecoder().decode(
            SkinAnalysisStatusResponse.self,
            from: Data(Self.productionResponse.utf8)
        )
        let scan = try response.savedScan(
            userUID: "user-1",
            originalImageURL: URL(fileURLWithPath: "/tmp/original.jpg")
        )

        #expect(scan.scanID == "1c4b9a1d-e6aa-59fb-8763-6117b89bcf9f")
        #expect(scan.processingVersion == "skin-analysis-v1")
        let dateFormatter = ISO8601DateFormatter()
        dateFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        #expect(scan.createdAt == dateFormatter.date(from: "2026-08-25T21:58:56.943000Z"))
        #expect(scan.improvedImageURL?.absoluteString == "https://example.com/enhanced.png")
        #expect(scan.estimatedSkinAge == nil)
        #expect(scan.skinType?.category == .normal)
        #expect(scan.skinType?.modelProbability == 0.5275)
        #expect(scan.metrics.count == 14)
        #expect(scan.metrics.first { $0.type == .pores }?.rawSeverityScore == 2.82)
        #expect(scan.metrics.first { $0.type == .hydration }?.rawSeverityScore == 6.96)
        #expect(scan.metrics.first { $0.type == .unevenPigmentation }?.rawSeverityScore == 7.38)
    }

    @Test func skinAgeCanBeAddedInsideAnalysisOrAtEnvelopeLevel() throws {
        let base = try #require(
            JSONSerialization.jsonObject(with: Data(Self.productionResponse.utf8)) as? [String: Any]
        )

        var nestedObject = base
        var nestedAnalysis = try #require(nestedObject["skin_analysis"] as? [String: Any])
        nestedAnalysis["skin_age"] = 28.6
        nestedObject["skin_analysis"] = nestedAnalysis

        var envelopeObject = base
        envelopeObject["skin_age"] = "29.4"

        for (object, expectedAge) in [(nestedObject, 28.6), (envelopeObject, 29.4)] {
            let data = try JSONSerialization.data(withJSONObject: object)
            let response = try JSONDecoder().decode(SkinAnalysisStatusResponse.self, from: data)
            let scan = try response.savedScan(userUID: "user-1", originalImageURL: nil)
            #expect(scan.estimatedSkinAge == expectedAge)
        }
    }

    @Test func concernRankingRespectsPositiveAndBalancedMetrics() throws {
        let scan = SavedSkinScan(
            scanID: "rank",
            userUID: "user-1",
            createdAt: .now,
            originalImageURL: nil,
            improvedImageURL: nil,
            metrics: [
                SkinMetric(type: .hydration, rawSeverityScore: 9),
                SkinMetric(type: .oiliness, rawSeverityScore: 5),
                SkinMetric(type: .acne, rawSeverityScore: 6)
            ],
            estimatedSkinAge: nil,
            faceRegionResults: [],
            warnings: [],
            modelVersions: [:],
            processingVersion: nil,
            processingTimeMilliseconds: nil,
            appVersion: nil,
            source: "test",
            captureType: nil
        )

        let concerns = SkinConcernRankingService().topConcerns(for: scan)
        #expect(concerns.map(\.type) == [.acne, .hydration, .oiliness])
    }

    @Test func rateLimitUsesRetryAfterForActionableError() async throws {
        let session = Self.stubbedSession { request in
            let url = try #require(request.url)
            let response = try #require(HTTPURLResponse(
                url: url,
                statusCode: 429,
                httpVersion: "HTTP/1.1",
                headerFields: ["Retry-After": "37"]
            ))
            return (response, Data(#"{"code":"RATE_LIMITED","message":"Slow down"}"#.utf8))
        }
        defer { SkinAnalysisURLProtocolStub.handler = nil }

        let client = SkinAnalysisAPIClient(session: session)
        await #expect(throws: SkinAnalysisAPIError.rateLimited(retryAfterSeconds: 37)) {
            try await client.createAnalysis(
                imagePath: "users/user-1/uploads/skin-photo.jpg",
                idToken: "firebase-token"
            )
        }
    }

    @Test func pollingUsesRetryAfterFromEachProcessingResponse() async throws {
        let requests = SkinAnalysisRequestTimes()
        let session = Self.stubbedSession { request in
            let url = try #require(request.url)
            if request.httpMethod == "POST" {
                return Self.response(
                    url: url,
                    status: 202,
                    json: #"{"analysis_id":"16bb9d77-a3d1-4d89-94a8-0ed949f67729","status":"processing"}"#,
                    headers: ["Retry-After": "0"]
                )
            }

            let pollNumber = requests.recordPoll()
            if pollNumber == 1 {
                return Self.response(
                    url: url,
                    status: 200,
                    json: Self.processingResponse,
                    headers: ["Retry-After": "0.05"]
                )
            }
            return Self.response(url: url, status: 200, json: Self.completedResponse)
        }
        defer { SkinAnalysisURLProtocolStub.handler = nil }

        let policy = SkinAnalysisPollingPolicy(initialDelay: 0, slowDelay: 0, slowAfter: 60, timeout: 1)
        let client = SkinAnalysisAPIClient(session: session, pollingPolicy: policy)
        let accepted = try await client.createAnalysis(
            imagePath: "users/user-1/uploads/skin-photo.jpg",
            idToken: "firebase-token"
        )
        _ = try await client.waitForCompletion(analysisID: accepted.analysisID, idToken: "firebase-token")

        let interval = try #require(requests.intervalBetweenFirstTwoPolls)
        #expect(interval >= 0.04)
    }

    @Test func pollingRecoversFromTransientServiceFailure() async throws {
        let requests = SkinAnalysisRequestTimes()
        let session = Self.stubbedSession { request in
            let url = try #require(request.url)
            let pollNumber = requests.recordPoll()
            if pollNumber == 1 {
                return Self.response(
                    url: url,
                    status: 503,
                    json: #"{"code":"SERVICE_UNAVAILABLE","message":"Try again"}"#
                )
            }
            return Self.response(url: url, status: 200, json: Self.completedResponse)
        }
        defer { SkinAnalysisURLProtocolStub.handler = nil }

        let policy = SkinAnalysisPollingPolicy(
            initialDelay: 0,
            slowDelay: 0,
            slowAfter: 60,
            timeout: 1,
            transientRetryDelay: 0,
            maximumRetryDelay: 0,
            maximumConsecutiveTransientFailures: 2
        )
        let client = SkinAnalysisAPIClient(session: session, pollingPolicy: policy)
        let completed = try await client.waitForCompletion(
            analysisID: "16bb9d77-a3d1-4d89-94a8-0ed949f67729",
            idToken: "firebase-token"
        )

        #expect(completed.status == .completed)
        #expect(requests.pollCount == 2)
    }

    @Test func forbiddenImageIsNotReportedAsExpiredAuthentication() async throws {
        let session = Self.stubbedSession { request in
            Self.response(
                url: try #require(request.url),
                status: 403,
                json: #"{"error":{"code":"FORBIDDEN","message":"Image belongs to another user.","details":{}}}"#
            )
        }
        defer { SkinAnalysisURLProtocolStub.handler = nil }

        let client = SkinAnalysisAPIClient(session: session)
        await #expect(throws: SkinAnalysisAPIError.imageOwnershipMismatch) {
            try await client.createAnalysis(
                imagePath: "users/user-1/uploads/skin-photo.jpg",
                idToken: "firebase-token"
            )
        }
    }

    @Test func imagePathValidationRejectsURLsTraversalAndUnsupportedExtensions() {
        #expect(throws: SkinAnalysisAPIError.invalidImagePath) {
            try SkinAnalysisAPIClient.validatedImagePath("https://example.com/photo.jpg")
        }
        #expect(throws: SkinAnalysisAPIError.invalidImagePath) {
            try SkinAnalysisAPIClient.validatedImagePath("users/user-1/uploads/../secret.jpg")
        }
        #expect(throws: SkinAnalysisAPIError.invalidImagePath) {
            try SkinAnalysisAPIClient.validatedImagePath("users/user-1/uploads/photo.gif")
        }
        #expect(throws: SkinAnalysisAPIError.invalidImagePath) {
            try SkinAnalysisAPIClient.validatedImagePath("users/user-1/private/uploads/photo.jpg")
        }
    }

    @Test func createAcceptsBackendCompatibleNonUUIDIdempotencyKey() async throws {
        let session = Self.stubbedSession { request in
            #expect(request.value(forHTTPHeaderField: "Idempotency-Key") == "retry_key-01")
            let body = try Self.bodyData(from: request)
            let object = try #require(JSONSerialization.jsonObject(with: body) as? [String: String])
            #expect(object["request_id"] == "retry_key-01")
            return Self.response(
                url: try #require(request.url),
                status: 202,
                json: #"{"analysis_id":"16bb9d77-a3d1-4d89-94a8-0ed949f67729","status":"processing"}"#
            )
        }
        defer { SkinAnalysisURLProtocolStub.handler = nil }

        let client = SkinAnalysisAPIClient(session: session)
        _ = try await client.createAnalysis(
            imagePath: "users/user-1/uploads/skin-photo.jpg",
            idToken: "firebase-token",
            idempotencyKey: "retry_key-01"
        )
    }

    @Test func createRejectsInvalidIdempotencyKeyBeforeSending() async {
        let client = SkinAnalysisAPIClient()
        await #expect(throws: SkinAnalysisAPIError.invalidIdempotencyKey) {
            try await client.createAnalysis(
                imagePath: "users/user-1/uploads/skin-photo.jpg",
                idToken: "firebase-token",
                idempotencyKey: "retry-1"
            )
        }
    }

    private static func stubbedSession(
        handler: @escaping (URLRequest) throws -> (HTTPURLResponse, Data)
    ) -> URLSession {
        SkinAnalysisURLProtocolStub.handler = handler
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [SkinAnalysisURLProtocolStub.self]
        return URLSession(configuration: configuration)
    }

    private static func response(
        url: URL,
        status: Int,
        json: String,
        headers: [String: String] = [:]
    ) -> (HTTPURLResponse, Data) {
        var responseHeaders = ["Content-Type": "application/json"]
        responseHeaders.merge(headers) { _, new in new }
        let response = HTTPURLResponse(
            url: url,
            statusCode: status,
            httpVersion: "HTTP/1.1",
            headerFields: responseHeaders
        )!
        return (response, Data(json.utf8))
    }

    private static func bodyData(from request: URLRequest) throws -> Data {
        if let body = request.httpBody {
            return body
        }

        let stream = try #require(request.httpBodyStream)
        stream.open()
        defer { stream.close() }

        var body = Data()
        var buffer = [UInt8](repeating: 0, count: 1_024)
        while true {
            let bytesRead = stream.read(&buffer, maxLength: buffer.count)
            if bytesRead < 0 {
                throw stream.streamError ?? SkinAnalysisAPIError.invalidResponse
            }
            if bytesRead == 0 {
                return body
            }
            body.append(buffer, count: bytesRead)
        }
    }

    private static let completedResponse = #"""
    {
      "analysis_id": "16bb9d77-a3d1-4d89-94a8-0ed949f67729",
      "status": "completed",
      "skin_analysis": {
        "blemishes": 3.4,
        "crows_feet": 2.1,
        "forehead_lines": 4.0,
        "hydration": 7.2,
        "hyperpigmentation": 3.8,
        "nasolabial_folds": 2.7,
        "oiliness": 5.1,
        "visible_pores": 4.3,
        "uneven_pigmentation": 3.2,
        "sun_spots": 2.6,
        "rosacea_like_redness": 1.9,
        "eczema_like_irritation": 1.2,
        "milia": 2.0,
        "under_eye": 2.8,
        "texture": 3.1,
        "skin_type": {
          "skin_type": "normal",
          "skin_type_model_probability": 0.81
        }
      },
      "enhanced_image_url": "https://example.com/enhanced.jpg",
      "analysis_version": "skin-analysis-v1",
      "created_at": "2026-08-14T10:00:00Z",
      "completed_at": "2026-08-14T10:00:34Z",
      "error": null
    }
    """#

    private static let processingResponse = #"""
    {
      "analysis_id": "16bb9d77-a3d1-4d89-94a8-0ed949f67729",
      "status": "processing",
      "skin_analysis": null,
      "enhanced_image_url": null,
      "analysis_version": "skin-analysis-v1",
      "created_at": "2026-08-21T12:00:00Z",
      "completed_at": null,
      "error": null
    }
    """#

    private static let productionResponse = #"""
    {
      "analysis_id": "1c4b9a1d-e6aa-59fb-8763-6117b89bcf9f",
      "analysis_version": "skin-analysis-v1",
      "completed_at": "2026-08-25T22:02:13.600000Z",
      "created_at": "2026-08-25T21:58:56.943000Z",
      "enhanced_image_url": "https://example.com/enhanced.png",
      "error": null,
      "skin_analysis": {
        "blemishes": 0,
        "crows_feet": 0,
        "eczema_like_irritation": 0.27,
        "forehead_lines": 0,
        "hydration": 6.96,
        "hyperpigmentation": 7.69,
        "milia": 3.51,
        "nasolabial_folds": 0.58,
        "oiliness": 4.86,
        "pores": 2.82,
        "rosacea_like_redness": 1.7,
        "skin_type": {
          "skin_type": "normal",
          "skin_type_model_probability": 0.5275,
          "skin_type_scores": {
            "dry": 0.1697,
            "normal": 0.5275,
            "oily": 0.3028
          }
        },
        "sun_spots": 7.38,
        "under_eye": 0.09,
        "uneven_pigmentation": 7.38
      },
      "status": "completed"
    }
    """#
}

private final class SkinAnalysisRequestTimes: @unchecked Sendable {
    private let lock = NSLock()
    private var pollDates: [Date] = []

    func recordPoll() -> Int {
        lock.lock()
        defer { lock.unlock() }
        pollDates.append(.now)
        return pollDates.count
    }

    var intervalBetweenFirstTwoPolls: TimeInterval? {
        lock.lock()
        defer { lock.unlock() }
        guard pollDates.count >= 2 else { return nil }
        return pollDates[1].timeIntervalSince(pollDates[0])
    }

    var pollCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return pollDates.count
    }
}

private final class SkinAnalysisURLProtocolStub: URLProtocol {
    nonisolated(unsafe) static var handler: ((URLRequest) throws -> (HTTPURLResponse, Data))?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let handler = Self.handler else {
            client?.urlProtocol(self, didFailWithError: SkinAnalysisAPIError.invalidResponse)
            return
        }
        do {
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

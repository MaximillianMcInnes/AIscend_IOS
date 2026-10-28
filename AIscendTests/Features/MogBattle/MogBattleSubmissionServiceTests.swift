//
//  MogBattleSubmissionServiceTests.swift
//  AIscendTests
//

import Foundation
import Testing
import UIKit
@testable import AIscend

struct MogBattleSubmissionServiceTests {

    @Test func resultDisplayScoresPreferScoresAndFallbackToOverallScores() {
        let primary = MogBattleResult(
            winner: "image_1",
            scores: ["image_1": 91, "image_2": 84],
            overallScores: ["image_1": 10, "image_2": 9],
            scoreDifference: 7,
            confidence: 0.86,
            comparisonBreakdown: nil,
            data: nil
        )
        let fallback = MogBattleResult(
            winner: "image_2",
            scores: [:],
            overallScores: ["image_1": 72, "image_2": 78],
            scoreDifference: 6,
            confidence: 0.74,
            comparisonBreakdown: nil,
            data: nil
        )

        #expect(primary.displayScores == ["image_1": 91, "image_2": 84])
        #expect(fallback.displayScores == ["image_1": 72, "image_2": 78])
    }

    @Test func backendErrorCodesMapToCleanMogBattleMessages() {
        let noFace = MogBattleSubmissionError.backend(
            statusCode: 400,
            code: "NO_FACE_DETECTED",
            message: "Backend detail"
        )
        let auth = MogBattleSubmissionError.backend(
            statusCode: 401,
            code: "BAD_AUTH",
            message: "Token failed"
        )
        let internalTrace = MogBattleSubmissionError.backend(
            statusCode: 500,
            code: nil,
            message: "Traceback: File \"/Users/service/app.py\", line 10"
        )

        #expect(noFace.errorDescription == "Use a clearer single-face image.")
        #expect(auth.errorDescription == "Your session expired. Sign in again, then rerun the battle.")
        #expect(internalTrace.errorDescription == "Mog Battle failed. Please try again.")
        #expect(MogBattleSubmissionError.offline.errorDescription == "No internet connection. Reconnect, then tap Retry Battle. Your photos are still here.")
    }

    @Test func runStagesStayInExpectedUserFacingOrder() {
        #expect(MogBattleRunStage.allCases == [.preparing, .uploading, .comparing, .revealing])
        #expect(MogBattleRunStage.uploading.title == "Uploading contenders")
        #expect(MogBattleRunStage.comparing.detail == "AIScend is scoring the matchup.")
        #expect(MogBattleAnalysisTiming.etaLabel(stage: .comparing, elapsed: 0) == "~30s left")
        #expect(MogBattleAnalysisTiming.etaLabel(stage: .revealing, elapsed: 0) == "Almost ready")
    }

    @Test func mogBattleImportCanPreserveTheFullPhotoFrame() throws {
        let sourceSize = CGSize(width: 1_200, height: 800)
        let source = UIGraphicsImageRenderer(size: sourceSize).image { context in
            UIColor.darkGray.setFill()
            context.fill(CGRect(origin: .zero, size: sourceSize))
        }

        let prepared = try #require(
            source.aiscendPreparedScanImage(
                maxPixelDimension: 1_200,
                cropToPortrait: false
            )
        )

        let aspectRatio = prepared.image.size.width / prepared.image.size.height
        #expect(abs(aspectRatio - 1.5) < 0.01)
    }

    @Test func diagnosticJSONRedactsSecretsAndRemoteURLs() throws {
        let data = try #require(
            """
            {
              "winner": "image_1",
              "scores": {"image_1": 91, "image_2": 84},
              "image_url": "https://storage.example.com/private/user/photo.jpg?token=secret",
              "authToken": "raw-secret",
              "nested": {"api-key": "key-secret"}
            }
            """.data(using: .utf8)
        )

        let output = MogBattleDiagnostics.sanitizedBody(from: data)

        #expect(output.contains("\"winner\":\"image_1\""))
        #expect(output.contains("\"image_url\":\"<redacted-url>\""))
        #expect(output.contains("\"authToken\":\"<redacted>\""))
        #expect(output.contains("\"api-key\":\"<redacted>\""))
        #expect(!output.contains("storage.example.com"))
        #expect(!output.contains("raw-secret"))
    }

    @Test func diagnosticChunksReconstructTheSanitizedPayload() {
        let payload = String(repeating: "0123456789", count: 525)
        let chunks = MogBattleDiagnostics.chunked(payload, maximumLength: 2_000)

        #expect(chunks.count == 3)
        #expect(chunks.joined() == payload)
        #expect(chunks.allSatisfy { $0.count <= 2_000 })
    }

    @Test(arguments: [200, 422])
    func diagnosticResponseCaptureIncludesStatusBytesAndNumberedChunks(statusCode: Int) throws {
        let data = try #require("{\"scores\":{\"image_1\":91}}".data(using: .utf8))
        let messages = MogBattleDiagnostics.responseLogMessages(
            stage: "model_response_body",
            statusCode: statusCode,
            data: data
        )

        #expect(messages.first?.contains("status=\(statusCode)") == true)
        #expect(messages.first?.contains("response_bytes=\(data.count)") == true)
        #expect(messages.dropFirst().first?.contains("return_json_chunk=1/1") == true)
        #expect(messages.dropFirst().joined().contains("\"scores\""))
    }

    @Test func decodingDiagnosticsIncludeCodingPathAndExpectedType() throws {
        struct Envelope: Decodable { let scores: [String: Double] }
        let data = try #require("{\"scores\":{\"image_1\":\"not-a-number\"}}".data(using: .utf8))

        do {
            _ = try JSONDecoder().decode(Envelope.self, from: data)
            Issue.record("Expected decoding to fail")
        } catch {
            let description = MogBattleDiagnostics.decodingFailureDescription(error)
            #expect(description.contains("scores.image_1"))
            #expect(description.contains("Double"))
        }
    }
}

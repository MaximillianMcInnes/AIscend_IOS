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
}

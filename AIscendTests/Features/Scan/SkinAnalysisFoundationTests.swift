//
//  SkinAnalysisFoundationTests.swift
//  AIscendTests
//

import Foundation
import Testing
@testable import AIscend

struct SkinAnalysisFoundationTests {
    @Test func modernResponseDecodesRawScoresDatesRegionsAndUnknownMetrics() throws {
        let response = try JSONDecoder().decode(SkinAnalysisResponse.self, from: Data(Self.modernResponse.utf8))

        #expect(response.success)
        #expect(response.scanID == "scan-123")
        #expect(response.createdAt != nil)
        #expect(response.estimatedSkinAge == 22.4)
        #expect(response.metrics.count == 4)

        let acne = try #require(response.metrics.first { $0.type == .acne })
        #expect(acne.rawSeverityScore == 3.8)
        #expect(acne.positiveDisplayScore == 6.2)
        #expect(acne.percentageDisplayScore == 62)
        #expect(acne.coveragePercentage == 4.1)
        #expect(acne.confidence == 0.94)

        let unknown = try #require(response.metrics.first { $0.type == .unknown("barrier_stress") })
        #expect(unknown.rawSeverityScore == 4)
        #expect(!SkinMetricCatalog.configuration(for: unknown.type).contributesToOverallScore)
        #expect(response.faceRegionResults.first?.region == .forehead)
    }

    @Test func responseToleratesNullMissingAndFailedScorers() throws {
        let response = try JSONDecoder().decode(SkinAnalysisResponse.self, from: Data(Self.partialResponse.utf8))

        #expect(response.createdAt == nil)
        #expect(response.improvedImageURL == nil)
        #expect(response.estimatedSkinAge == nil)
        #expect(response.faceRegionResults.isEmpty)
        #expect(response.metrics.count == 2)
        #expect(response.metrics.first { $0.type == .wrinkles }?.rawSeverityScore == nil)
        #expect(response.metrics.first { $0.type == .wrinkles }?.scorerFailed == true)
    }

    @Test func overallScoreExcludesMissingFailedAndUnknownMetrics() throws {
        let scan = Self.makeScan(
            id: "current",
            date: Date(timeIntervalSince1970: 2_000),
            metrics: [
                Self.metric(.acne, 2, confidence: 1),
                Self.metric(.redness, 4, confidence: 1),
                SkinMetric(type: .texture, rawSeverityScore: nil),
                SkinMetric(type: .pores, rawSeverityScore: 7, scorerFailed: true),
                Self.metric(.unknown("new_metric"), 10, confidence: 1)
            ]
        )

        let score = try #require(SkinOverallScoreService().overallPositiveScore(for: scan))
        #expect(abs(score - 7) < 0.0001)
    }

    @Test func comparisonUsesSeverityDirectionAndUnchangedThreshold() throws {
        let previous = Self.makeScan(
            id: "previous",
            date: Date(timeIntervalSince1970: 1_000),
            metrics: [Self.metric(.acne, 6), Self.metric(.redness, 4), Self.metric(.texture, 3.5)]
        )
        let current = Self.makeScan(
            id: "current",
            date: Date(timeIntervalSince1970: 2_000),
            metrics: [Self.metric(.acne, 4), Self.metric(.redness, 4.1), Self.metric(.texture, 5)]
        )
        let comparison = try #require(SkinScanComparisonService().comparison(current: current, previous: previous))

        let acne = try #require(comparison.metricComparisons.first { $0.metricType == .acne })
        #expect(acne.rawChange == -2)
        #expect(acne.improvement == 2)
        #expect(abs((acne.improvementPercentage ?? 0) - 33.3333) < 0.01)
        #expect(acne.status == .improved)
        #expect(comparison.metricComparisons.first { $0.metricType == .redness }?.status == .unchanged)
        #expect(comparison.metricComparisons.first { $0.metricType == .texture }?.status == .worsened)
    }

    @Test func meaningfulImprovementsPrioritizePreviouslyWorstConcerns() {
        let previous = Self.makeScan(
            id: "previous",
            date: Date(timeIntervalSince1970: 1_000),
            metrics: [Self.metric(.acne, 8), Self.metric(.redness, 6), Self.metric(.texture, 1)]
        )
        let current = Self.makeScan(
            id: "current",
            date: Date(timeIntervalSince1970: 2_000),
            metrics: [Self.metric(.acne, 7), Self.metric(.redness, 5.5), Self.metric(.texture, 0)]
        )

        let improvements = SkinScanComparisonService().meaningfulImprovements(current: current, previous: previous)
        #expect(improvements.map(\.metricType) == [.acne, .redness])
    }

    @Test func combinedUnderEyesAreDuplicatedOnlyForVisualPresentation() {
        let combined = FaceRegionResult(
            region: .underEyes,
            primaryConcern: .darkCircles,
            rawSeverityScore: 6.2,
            severity: .moderate,
            confidence: 0.9
        )
        let visual = SkinRegionPresentationService.visualResults(from: [combined])
        #expect(visual.count == 3)
        #expect(visual.contains { $0.region == .leftUnderEye })
        #expect(visual.contains { $0.region == .rightUnderEye })
    }

    @Test func responseDecodesFaceRegionsReturnedAsAnArray() throws {
        let json = """
        {
          "success": true,
          "scores": { "pores": { "score": 4.2 } },
          "analysis": {
            "face_regions": [
              { "region": "nose", "primary_concern": "pores", "score": 4.2, "severity": "moderate", "reliability": 0.88 }
            ]
          }
        }
        """

        let response = try JSONDecoder().decode(SkinAnalysisResponse.self, from: Data(json.utf8))
        let nose = try #require(response.faceRegionResults.first)
        #expect(nose.region == .nose)
        #expect(nose.primaryConcern == .pores)
        #expect(nose.confidence == 0.88)
    }

    @Test func displayableDownloadURLWinsOverBackendStoragePath() throws {
        let response = try JSONDecoder().decode(
            SkinAnalysisResponse.self,
            from: Data(
                """
                {
                  "success": true,
                  "scan_id": "scan-image-url",
                  "original_image_url": "users/user-1/uploads/skin-photo.jpg",
                  "scores": { "pores": { "score": 4.2 } }
                }
                """.utf8
            )
        )
        let downloadURL = try #require(URL(string: "https://firebasestorage.example/skin-photo.jpg?token=private"))
        let scan = try #require(
            SkinAnalysisResponseMapper.savedScan(
                from: response,
                authenticatedUserUID: "user-1",
                fallbackOriginalURL: downloadURL
            )
        )

        #expect(scan.originalImageURL == downloadURL)
    }

    private static func metric(_ type: SkinMetricType, _ raw: Double, confidence: Double = 0.9) -> SkinMetric {
        SkinMetric(type: type, rawSeverityScore: raw, confidence: confidence)
    }

    private static func makeScan(id: String, date: Date, metrics: [SkinMetric]) -> SavedSkinScan {
        SavedSkinScan(
            scanID: id,
            userUID: "user-1",
            createdAt: date,
            originalImageURL: nil,
            improvedImageURL: nil,
            metrics: metrics,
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
    }

    private static let modernResponse = """
    {
      "success": true,
      "scan_id": "scan-123",
      "user_uuid": "backend-user",
      "original_image_url": "https://example.com/original.jpg",
      "improved_image_url": "https://example.com/improved.jpg",
      "created_at": "2026-08-02T14:00:00.123Z",
      "scores": {
        "acne": {
          "score": 3.8,
          "severity": "mild",
          "coverage_percent": 4.1,
          "confidence": 0.94,
          "explanation": "Mild visible acne activity.",
          "recommendation": "Continue a gentle acne routine."
        },
        "redness": { "score": 2, "severity": "mild" },
        "wrinkles": { "score": 1.5, "severity": "unexpected_new_value" },
        "barrier_stress": { "score": 4, "severity": "moderate" }
      },
      "analysis": {
        "skin_age": 22.4,
        "face_regions": {
          "forehead": { "primary_concern": "texture", "score": 5.1, "severity": "moderate" }
        }
      },
      "warnings": [],
      "model_versions": { "skin": "v2" },
      "processing_time_ms": 12000
    }
    """

    private static let partialResponse = """
    {
      "success": true,
      "scanId": "old-scan",
      "createdAt": null,
      "improvedImageURL": null,
      "scores": {
        "wrinkles": { "score": null, "status": "failed", "error": true },
        "pores": 4
      },
      "warnings": ["Lighting reduced confidence."],
      "future_field": { "anything": true }
    }
    """
}

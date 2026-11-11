import Foundation
import Testing
@testable import AIscend

@Suite("Facial scoring presentation")
struct FacialScoringPresentationTests {
    @Test func scoreBandsUseCentralizedBoundaries() {
        #expect(ScoringBand.band(for: 100) == .exceptional)
        #expect(ScoringBand.band(for: 90) == .exceptional)
        #expect(ScoringBand.band(for: 89.99) == .high)
        #expect(ScoringBand.band(for: 80) == .high)
        #expect(ScoringBand.band(for: 70) == .aboveAverage)
        #expect(ScoringBand.band(for: 55) == .average)
        #expect(ScoringBand.band(for: 40) == .belowAverage)
        #expect(ScoringBand.band(for: 39.99) == .low)
    }

    @Test func structuredLandmarkAnalysisMapsDynamicCategoriesConfidenceProfileAndMetrics() throws {
        let payload = try JSONDecoder().decode(ScanPayload.self, from: Data(Self.structuredResponse.utf8))
        let result = payload.result
        let presentation = FacialScoringPresentation(result: result)
        let record = PersistedScanRecord(payload: payload, meta: ScanResultMeta(type: "premium"), savedAt: .now)

        #expect(result.landmarkAnalysis.isLegacy == false)
        #expect(result.landmarkAnalysis.scoringVersion == "landmark_scoring_v2")
        #expect(result.landmarkAnalysis.calibrationVersion == "2.0-provisional")
        #expect(presentation.overallScore == 76.4)
        #expect(presentation.overallConfidence == 0.89)
        #expect(record.isDisplayable)
        #expect(record.overallScoreValue == 76.4)

        let symmetry = try #require(presentation.coreScores.first { $0.id == "symmetry" })
        #expect(symmetry.score == 81.2)
        #expect(symmetry.confidenceLabel == "High confidence")
        #expect(symmetry.metrics.map(\.title) == ["Overall bilateral balance", "Facial midline", "Mouth corner height"])
        #expect(symmetry.metrics.first?.score == 87)
        #expect(symmetry.metrics.last?.score == nil)

        let angularity = try #require(presentation.coreScores.first { $0.id == "angularity" })
        #expect(angularity.score == 72.6)
        #expect(angularity.isProvisional)
        #expect(angularity.metrics.first?.title == "Jaw width")

        let dimorphism = try #require(presentation.coreScores.first { $0.id == "dimorphism" })
        #expect(dimorphism.score == 79.1)
        #expect(dimorphism.formattedProfile == "Male")
        #expect(dimorphism.metrics.first?.title == "Brow position")

        #expect(presentation.qualityWarnings == [
            "Head rotation may reduce symmetry accuracy. Face directly forward for a more reliable scan."
        ])
    }

    @Test func invalidMissingAndLowConfidenceCategoriesNeverBecomeZero() throws {
        let response = #"""
        {
          "data": {
            "Scores": {"overall": 68},
            "landmark_analysis": {
              "overall": {"score": 68, "confidence": 0.61, "valid": true},
              "categories": {
                "symmetry": {
                  "score": 91,
                  "confidence": 0.4,
                  "valid": false,
                  "warnings": ["excessive_yaw"],
                  "metrics": {"eyes": {"score": null, "valid": false}}
                },
                "angularity": {
                  "score": 140,
                  "confidence": 0.5,
                  "valid": true,
                  "warnings": [],
                  "metrics": {}
                }
              }
            }
          }
        }
        """#

        let presentation = FacialScoringPresentation(
            result: try JSONDecoder().decode(ScanResult.self, from: Data(response.utf8))
        )
        let symmetry = try #require(presentation.coreScores.first { $0.id == "symmetry" })
        let angularity = try #require(presentation.coreScores.first { $0.id == "angularity" })
        let dimorphism = try #require(presentation.coreScores.first { $0.id == "dimorphism" })

        #expect(symmetry.valid == false)
        #expect(symmetry.score == nil)
        #expect(symmetry.confidenceLabel == "Low confidence")
        #expect(symmetry.warnings.first?.contains("Head rotation") == true)
        #expect(angularity.score == 100)
        #expect(angularity.warnings.isEmpty)
        #expect(dimorphism.score == nil)
        #expect(dimorphism.hasResult == false)
        #expect(dimorphism.valid == false)
        #expect(LandmarkScoreDisplay.score(dimorphism.score) == nil)
    }

    @Test func legacyScoresRemainVisibleWithoutInventedBreakdowns() throws {
        let result = try decodedResult()
        let presentation = FacialScoringPresentation(result: result)
        let symmetry = try #require(presentation.coreScores.first { $0.id == "symmetry" })

        #expect(result.landmarkAnalysis.isLegacy)
        #expect(symmetry.score == 90)
        #expect(symmetry.metrics.isEmpty)
        #expect(symmetry.confidenceLabel == nil)
        #expect(symmetry.isLegacy)
    }

    @Test func confidenceAndUnknownMetricFormattingAreStable() {
        #expect(ConfidenceBand.band(for: nil) == nil)
        #expect(ConfidenceBand.band(for: 0.85) == .high)
        #expect(ConfidenceBand.band(for: 0.65) == .moderate)
        #expect(ConfidenceBand.band(for: 0.64) == .low)
        #expect(FacialScoringPresentation.metricTitle("mouth_corner_height") == "Mouth corner height")
        #expect(LandmarkScoreDisplay.score(-20) == "0")
        #expect(LandmarkScoreDisplay.score(120) == "100")
    }

    @Test func loadingPresentationUsesFacialStagesAndApproximateETA() {
        let loadingPhases: [ScanAnalysisRequestPhase] = [.preparing, .uploading, .analysing, .complete]
        let copy = loadingPhases.flatMap { [$0.loadingTitle, $0.loadingDetail] }.joined(separator: " ")

        #expect(loadingPhases.map(\.isLoading) == [true, true, true, true])
        #expect(!copy.localizedCaseInsensitiveContains("model"))
        #expect(!copy.contains("%"))
        #expect(ScanAnalysisStep.defaultSteps.map(\.title) == [
            "Securing your photos",
            "Reading facial measurements",
            "Comparing facial harmony",
            "Building facial insights",
            "Preparing your reveal"
        ])
        #expect(ScanAnalysisTiming.etaLabel(phase: .preparing, elapsed: 0) == "~1:30 left")
        #expect(ScanAnalysisTiming.etaLabel(phase: .analysing, elapsed: 61) == "~0:29 left")
        #expect(ScanAnalysisTiming.etaLabel(phase: .analysing, elapsed: 85) == "Almost done")
        #expect(ScanAnalysisTiming.etaLabel(phase: .analysing, elapsed: 400) == "Almost done")
        #expect(ScanAnalysisTiming.etaLabel(phase: .complete, elapsed: 0) == "Done")
        #expect(ScanAnalysisTiming.progress(phase: .analysing, elapsed: 400) < 1)
        #expect(ScanAnalysisTiming.progress(phase: .complete, elapsed: 0) == 1)
    }

    @Test func analysisErrorPresentationIsSafeAndActionable() {
        let error = ScanAnalysisError.backend(statusCode: 500, message: "private backend trace")

        #expect(error.errorDescription == "The analysis service could not complete this request.")
        #expect(error.errorDescription?.contains("private backend trace") == false)
        #expect(error.recoverySuggestion?.localizedCaseInsensitiveContains("try again") == true)
    }

    @Test func categoryAccessibilitySummaryIncludesScoreConfidenceAndValidity() throws {
        let presentation = FacialScoringPresentation(
            result: try JSONDecoder().decode(ScanResult.self, from: Data(Self.structuredResponse.utf8))
        )
        let symmetry = try #require(presentation.coreScores.first { $0.id == "symmetry" })

        #expect(symmetry.accessibilitySummary.contains("Symmetry"))
        #expect(symmetry.accessibilitySummary.contains("score 81 out of 100"))
        #expect(symmetry.accessibilitySummary.contains("High confidence"))
    }

    @Test func landmarkScoresAreOwnedByFacialScoringOnly() throws {
        let result = try decodedResult()
        let metrics = result.landmarkScores.metrics

        #expect(metrics.count == 5)
        #expect(metrics.allSatisfy { $0.category == .landmarkScoring })
        #expect(result.dimorphismSubscores.metrics.allSatisfy { $0.category == .landmarkScoring })
        #expect(result.metrics(for: .jaw).contains { $0.id == "angularity" } == false)
        #expect(result.metrics(for: .harmony).contains { ["dimorphism", "harmony", "symmetry"].contains($0.id) } == false)
        #expect(result.metrics(for: .eyes).contains { $0.id.hasPrefix("dimorphism_") } == false)
        #expect(result.metrics(for: .jaw).contains { $0.id.hasPrefix("dimorphism_") } == false)
        #expect(result.metrics(for: .harmony).contains { $0.id.hasPrefix("dimorphism_") } == false)
    }

    @Test func presentationMapsScoresBreakdownsAndAllRatioStates() throws {
        let presentation = FacialScoringPresentation(result: try decodedResult())

        #expect(presentation.overallScore == 74)
        #expect(Set(presentation.coreScores.map(\.id)) == ["angularity", "dimorphism", "harmony", "symmetry"])
        #expect(presentation.dimorphismMetrics.count == 7)
        #expect(presentation.topPositiveContributors.map(\.id) == ["fwhr"])
        #expect(presentation.weakestContributors.first?.id == "jaw_slope")

        let groupedIDs = Set(RatioSectionKind.allCases.flatMap { section in
            presentation.ratios(in: section, category: nil, searchText: "", sort: .rank).map(\.id)
        })
        #expect(groupedIDs == Set(presentation.ratioRankings.map(\.id)))
        #expect(presentation.ratios(in: .unsupported, category: nil, searchText: "", sort: .rank).first?.id == "neck_width")
        #expect(presentation.ratios(in: .strongest, category: .faceWidthStructure, searchText: "facial width", sort: .points).map(\.id) == ["fwhr"])
    }

    @Test func rawRatiosExcludeRankedEquivalents() throws {
        let presentation = FacialScoringPresentation(result: try decodedResult())

        #expect(presentation.unrankedRawRatios.map(\.id) == ["facialConvexityAngle"])
        #expect(presentation.unrankedRawRatios.contains { $0.id.lowercased().contains("fwhr") } == false)
    }

    @Test func resultFlowPlacesFacialScoringBetweenPlacementAndHarmony() throws {
        let payload = try JSONDecoder().decode(ScanPayload.self, from: Data(Self.response.utf8))
        let record = PersistedScanRecord(
            payload: payload,
            meta: ScanResultMeta(type: "free", scanId: "facial-scoring-flow"),
            savedAt: .now
        )

        let recordPages = record.pageSequence
        #expect(recordPages.firstIndex(of: .placement).map { recordPages.index(after: $0) } == recordPages.firstIndex(of: .facialScoring))
        #expect(recordPages.firstIndex(of: .facialScoring).map { recordPages.index(after: $0) } == recordPages.firstIndex(of: .harmony))

        let freePages = ScanAccessController(isUserPremium: false).pageSequence(for: record)
        #expect(Array(freePages.prefix(4)) == [.overview, .placement, .facialScoring, .harmony])
    }

    private func decodedResult() throws -> ScanResult {
        try JSONDecoder().decode(ScanResult.self, from: Data(Self.response.utf8))
    }

    private static let response = #"""
    {
      "data": {
        "Scores": {"overall": 80},
        "landmark_ratings": {
          "overall": 74,
          "angularity": 67,
          "dimorphism": 46.4,
          "harmony": 63.34,
          "symmetry": 90
        },
        "subscores": {
          "dimorphism": {
            "brow_height_eye_distance": 71,
            "eye_height_width": 98.4,
            "eyebrow_thickness": 62,
            "eyebrow_tilt": 55,
            "lower_third_dominance": 44,
            "nose_width_ratio": 66,
            "palpebral_fissure_length": 82
          }
        },
        "harmony_details": {
          "total_points": 7.5,
          "min_points": -120,
          "max_points": 140,
          "ranked_ratio_count": 4,
          "geometry_version": "v2",
          "gender_profile": "male"
        },
        "ratio_rankings": {
          "fwhr": {"supported": true, "value": 1.82, "unit": "", "points": 12, "rank": 1},
          "jaw_slope": {"supported": true, "value": 36.5, "unit": "degrees", "points": -8, "rank": 6},
          "mouth_to_nose_width": {"supported": true, "value": 1.3, "unit": "", "points": 0, "rank": 3},
          "neck_width": {"supported": false, "value": null, "points": null, "rank": null, "reason": "Neck landmarks were not available."}
        },
        "ratios": {
          "FWHR": 1.82,
          "facialConvexityAngle": 155.7
        }
      }
    }
    """#

    private static let structuredResponse = #"""
    {
      "data": {
        "landmark_analysis": {
          "overall": {"score": 76.4, "confidence": 0.89, "valid": true},
          "categories": {
            "harmony": {"score": 74.8, "confidence": 0.91, "valid": true, "metrics": {}},
            "symmetry": {
              "score": 81.2,
              "internal_score": 8.12,
              "confidence": 0.88,
              "valid": true,
              "warnings": [],
              "metrics": {
                "global_bilateral": {
                  "raw_value": 0.014,
                  "raw_unit": "ratio",
                  "score": 8.7,
                  "weight": 0.3,
                  "weighted_contribution": 2.61,
                  "valid": true,
                  "confidence": 0.93
                },
                "midline": {"score": 8.1, "valid": true},
                "mouth_corner_height": {"score": null, "valid": false}
              }
            },
            "angularity": {
              "score": 72.6,
              "internal_score": 7.26,
              "confidence": 0.87,
              "valid": true,
              "warnings": [],
              "metrics": {
                "bigonial_width_ratio": {"score": 7.6, "valid": true}
              }
            },
            "dimorphism": {
              "score": 79.1,
              "internal_score": 7.91,
              "profile": "male",
              "confidence": 0.9,
              "valid": true,
              "warnings": [],
              "metrics": {
                "brow_height_eye_distance": {"score": 8.2, "valid": true}
              }
            }
          },
          "quality": {
            "yaw_degrees": 2.1,
            "pitch_degrees": -1.4,
            "roll_degrees": 0.8,
            "blur_score": 0.91,
            "face_visibility": 0.97,
            "warnings": ["head_rotation"]
          },
          "scoring_version": "landmark_scoring_v2",
          "calibration_version": "2.0-provisional"
        }
      }
    }
    """#
}

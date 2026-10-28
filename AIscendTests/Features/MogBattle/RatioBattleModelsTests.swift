//
//  RatioBattleModelsTests.swift
//  AIscendTests
//

import Foundation
import Testing
@testable import AIscend

struct RatioBattleModelsTests {
    @Test func normalizesDynamicRankingsInStableDisplayOrder() throws {
        let battle = try fixtureBattle()

        #expect(battle.comparisons.count == 13)
        #expect(battle.comparisons.first?.id == "canthal_tilt")
        #expect(battle.comparisons.map(\.id).contains("fwhr"))
        #expect(Set(battle.comparisons.map(\.id)).count == battle.comparisons.count)
        #expect(battle.personA.measurements.map(\.id) == battle.personA.measurements.map(\.id).uniqued())
    }

    @Test func canonicalDataRankingsWinWithoutMergingDuplicates() throws {
        let battle = try fixtureBattle()
        let canthalTilt = try comparison("canthal_tilt", in: battle)

        #expect(canthalTilt.personA.value == 5.4)
        #expect(canthalTilt.personAPoints == 8)
        #expect(canthalTilt.personA.source == .dataRatioRankings)
        #expect(!battle.comparisons.map(\.id).contains("raw_only_should_not_merge"))
        #expect(battle.comparisons.filter { $0.id == "canthal_tilt" }.count == 1)
    }

    @Test func legacyMetricGroupsScoreAllDimensionlessRatiosWithEmptyUnits() throws {
        let metricIDs = [
            "mouth_corner_position",
            "mouth_to_nose_width",
            "lower_lip_to_upper_lip_ratio",
            "chin_to_philtrum_ratio",
            "nose_tip_position",
            "face_length",
            "eyebrow_setness",
            "intercanthal_nasal_width_ratio",
            "cupids_bow_depth",
            "fwhr",
            "eye_aspect_ratio",
            "midface_ratio",
            "eyebrow_low_setedness"
        ]
        let image1Metrics = Dictionary(uniqueKeysWithValues: metricIDs.enumerated().map { index, id in
            (
                id,
                [
                    "value": Double(index + 1) / 10,
                    "unit": "",
                    "points": Double(index + 2),
                    "supported": true
                ] as [String: Any]
            )
        })
        let image2Metrics = Dictionary(uniqueKeysWithValues: metricIDs.enumerated().map { index, id in
            (
                id,
                [
                    "value": Double(index + 2) / 10,
                    "unit": "",
                    "points": Double(index + 1),
                    "supported": true
                ] as [String: Any]
            )
        })
        let payload: [String: Any] = [
            "success": true,
            "breakdown": [
                "image_1": ["metric_groups": ["face": image1Metrics]],
                "image_2": ["metric_groups": ["face": image2Metrics]]
            ]
        ]
        let data = try JSONSerialization.data(withJSONObject: payload)
        let battle = try battleFromJSON(String(decoding: data, as: UTF8.self))
        let comparisons = try metricIDs.map { try comparison($0, in: battle) }

        #expect(comparisons.count == 13)
        #expect(comparisons.allSatisfy { $0.winner == .personA })
        #expect(comparisons.allSatisfy { $0.scoringMethod == .backendPoints })
        #expect(comparisons.allSatisfy { $0.countsTowardTotal })
        #expect(battle.summary.unsupported == 0)
        #expect(battle.summary.totalExcluded == 0)
        #expect(battle.summary.countedComparisons == 13)
    }

    @Test func valueOnlyGeometryResponseBuildsCategorizedPagerResults() throws {
        let battle = try battleFromJSON("""
        {
          "success": true,
          "winner": "image_1",
          "confidence": 0.51,
          "breakdown": {
            "image_1": {
              "metric_groups": {
                "harmony": {
                  "canthal_tilt": {"value": -0.432816},
                  "fwhr": {"value": 1.681809}
                }
              },
              "scores": {"overall": 30.73}
            },
            "image_2": {
              "metric_groups": {
                "harmony": {
                  "canthal_tilt": {"value": 2.22818},
                  "fwhr": {"value": 1.539321}
                }
              },
              "scores": {"overall": 29.28}
            }
          }
        }
        """)

        #expect(battle.comparisons.count == 2)
        // Built-in harmony bands score bare geometry values.
        #expect(try comparison("canthal_tilt", in: battle).winner == .personB)
        #expect(try comparison("fwhr", in: battle).winner == .personA)
        #expect(battle.comparisons.allSatisfy { $0.outcome.strategy == .lowerDistanceFromIdealWins })
        #expect(battle.comparisons.allSatisfy { $0.category != .unsupported })
        #expect(battle.summary.countedComparisons == 2)
        #expect(battle.summary.unsupported == 0)
        #expect(battle.summary.overallWinner == .personA)
        #expect(battle.summary.overallMethod == .landmarkOverallScore)

        let slides = RatioBattleFlowSlide.make(from: battle)
        #expect(slides.filter { slide in
            if case .comparison = slide.content { return true }
            return false
        }.count == 2)
        #expect(slides.contains { slide in
            if case .categorySummary(.eyesAndBrows, _, _) = slide.content { return true }
            return false
        })
        #expect(slides.contains { slide in
            if case .categorySummary(.facialStructure, _, _) = slide.content { return true }
            return false
        })
    }

    @Test func personAWinsClearlyFromBackendPoints() throws {
        let comparison = try comparison("canthal_tilt", in: fixtureBattle())

        #expect(comparison.winner == .personA)
        #expect(comparison.outcome.strategy == .higherPointsWins)
        #expect(comparison.margin == 3)
        #expect(comparison.countsTowardTotal)
        #expect(comparison.confidence == 0.91)
    }

    @Test func personBWinsClearlyWithoutUsingTheLargerRawValue() throws {
        let comparison = try comparison("fwhr", in: fixtureBattle())

        #expect(comparison.personA.value == 1.82)
        #expect(comparison.personB.value == 1.75)
        #expect(comparison.winner == .personB)
        #expect(comparison.outcome.strategy == .higherPointsWins)
    }

    @Test func exactAndNearPointTiesUseConfiguredTolerance() throws {
        let battle = try fixtureBattle()
        let exact = try comparison("eye_aspect_ratio", in: battle)
        let near = try comparison("eyebrow_tilt", in: battle)

        #expect(exact.winner == .tie)
        #expect(exact.margin == 0)
        #expect(near.winner == .tie)
        #expect(near.margin.map { abs($0 - 0.004) < 0.000_001 } == true)
    }

    @Test func oneUnsupportedSidePreservesReasonAndNeverConvertsNilToZero() throws {
        let comparison = try comparison("neck_width", in: fixtureBattle())

        #expect(comparison.winner == .unsupported)
        #expect(!comparison.countsTowardTotal)
        #expect(comparison.category == .unsupported)
        #expect(!comparison.personASupported)
        #expect(comparison.personAUnsupportedReason == "Neck landmarks were outside the crop.")
        #expect(comparison.personA.value == nil)
        #expect(comparison.personAPoints == nil)
        #expect(comparison.personARank == nil)
        #expect(comparison.personBSupported)
        #expect(comparison.personB.value == 61)
    }

    @Test func bothUnsupportedSidesRemainUnsupportedWithParticipantReasons() throws {
        let comparison = try comparison("unsupported_both_signal", in: fixtureBattle())

        #expect(comparison.winner == .unsupported)
        #expect(comparison.personAUnsupportedReason == "Required landmarks were unavailable.")
        #expect(comparison.personBUnsupportedReason == "The lower frame was occluded.")
        #expect(comparison.personA.value == nil)
        #expect(comparison.personB.value == nil)
    }

    @Test func missingPointsUseOnlyBackendProvidedIdealTarget() throws {
        let comparison = try comparison("nose_tip_position", in: fixtureBattle())

        #expect(comparison.personAPoints == nil)
        #expect(comparison.personBPoints == nil)
        #expect(comparison.idealReference?.target == 0.55)
        #expect(comparison.winner == .personA)
        #expect(comparison.outcome.strategy == .lowerDistanceFromIdealWins)
        #expect(comparison.scoringDirection == .closestToIdeal)
    }

    @Test func idealRangeRulesHandleInsideAndOutsideValuesWithoutInventingPreference() throws {
        let battle = try fixtureBattle()
        let bothInside = try comparison("bitemporal_width", in: battle)
        let insideVersusOutside = try comparison("face_length", in: battle)

        #expect(bothInside.winner == .tie)
        #expect(bothInside.margin == 0)
        #expect(insideVersusOutside.winner == .personA)
        #expect(insideVersusOutside.margin == 10)
    }

    @Test func missingPointsAndMissingValidatedRuleAreInconclusive() throws {
        let comparison = try comparison("cheekbone_setness", in: fixtureBattle())

        #expect(comparison.personA.value == 48)
        #expect(comparison.personB.value == 52)
        #expect(comparison.winner == .inconclusive)
        #expect(comparison.outcome.strategy == .notComparable)
        #expect(!comparison.countsTowardTotal)
    }

    @Test func incompatibleUnitsBlockEvenAnExplicitRawValueStrategy() throws {
        let comparison = try comparison("jaw_slope", in: fixtureBattle())

        #expect(comparison.personA.unit == "degrees")
        #expect(comparison.personB.unit == "%")
        #expect(comparison.winner == .inconclusive)
        #expect(comparison.explanation.contains("incompatible units"))
        #expect(!comparison.countsTowardTotal)
    }

    @Test func nestedDetailsRemainAvailableForBothParticipants() throws {
        let comparison = try comparison("facial_thirds", in: fixtureBattle())

        #expect(comparison.personADetails["upper"] == .number(0.31))
        #expect(comparison.personBDetails["valid"] == .bool(true))
        guard case .array(let segments) = comparison.personADetails["segments"] else {
            Issue.record("Expected the nested facial-thirds array")
            return
        }
        #expect(segments.count == 3)
    }

    @Test func partialParticipantResponseProducesMissingMeasurementNotZero() throws {
        let response = try fixtureResponse(named: "ratio_battle_partial")
        let result = try #require(MogBattleResultNormalizer.normalize(response))
        let battle = try #require(result.ratioBattleResult)
        let comparison = try comparison("mouth_to_nose_width", in: battle)

        #expect(result.participant2.scores.overall == 47.5)
        #expect(comparison.personA.value == 1.47)
        #expect(comparison.personB.value == nil)
        #expect(!comparison.personB.wasReturned)
        #expect(comparison.personBUnsupportedReason == "Measurement not returned for this participant.")
        #expect(comparison.winner == .unsupported)
        #expect(!comparison.countsTowardTotal)
    }

    @Test func allCanonicalFallbackSourcesDecodeInPriorityOrder() throws {
        let landmark = try battleFromJSON("""
        {"breakdown":{"image_1":{"landmarkRatings":{"ratioRankings":{"FWHR":{"value":1.8,"points":2,"supported":true}}}},"image_2":{"landmark_ratings":{"ratio_rankings":{"fwhr":{"value":1.7,"points":1,"supported":true}}}}}}
        """)
        let dataRaw = try battleFromJSON("""
        {"breakdown":{"image_1":{"data":{"ratios":{"canthalTilt":4.2}}},"image_2":{"data":{"ratios":{"canthal_tilt":3.8}}}}}
        """)
        let rootRaw = try battleFromJSON("""
        {"breakdown":{"image_1":{"ratios":{"jawSlope":12}},"image_2":{"ratios":{"jaw_slope":13}}}}
        """)
        let legacy = try battleFromJSON("""
        {"breakdown":{"image_1":{"metric_groups":{"eyes":{"eye_aspect_ratio":{"value":2.8,"points":2,"supported":true}}}},"image_2":{"metric_groups":{"eyes":{"eye_aspect_ratio":{"value":2.7,"points":1,"supported":true}}}}}}
        """)

        #expect(try comparison("fwhr", in: landmark).personA.source == .landmarkRatioRankings)
        #expect(try comparison("canthal_tilt", in: dataRaw).personA.source == .dataRatios)
        #expect(try comparison("jaw_slope", in: rootRaw).personA.source == .rootRatios)
        #expect(try comparison("eye_aspect_ratio", in: legacy).personA.source == .legacyMetricGroups)
    }

    @Test func explicitRawValueDirectionWorksOnlyWhenBackendDeclaresIt() throws {
        let battle = try battleFromJSON("""
        {"breakdown":{"image_1":{"data":{"ratio_rankings":{"signal":{"value":2,"unit":"ratio","supported":true,"comparison_strategy":"lower_value_wins"}}}},"image_2":{"data":{"ratio_rankings":{"signal":{"value":3,"unit":"unitless","supported":true,"comparison_strategy":"lower_value_wins"}}}}}}
        """)
        let comparison = try comparison("signal", in: battle)

        #expect(comparison.winner == .personA)
        #expect(comparison.outcome.strategy == .lowerValueWins)
        #expect(comparison.scoringDirection == .lowerIsBetter)
    }

    @Test func landmarkOverallDecodesFlexiblyAndDrivesTheFinalTieBreak() throws {
        let battle = try battleFromJSON("""
        {"breakdown":{"image_1":{"landmark_ratings":{"overall":"72","ratio_rankings":{"signal":{"value":1,"unit":"ratio","points":3,"supported":true}}}},"image_2":{"landmarkRatings":{"overall":69,"ratioRankings":{"signal":{"value":1,"unit":"ratio","points":3,"supported":true}}}}}}
        """)

        #expect(battle.summary.overallWinner == .personA)
        #expect(battle.summary.overallMethod == .landmarkOverallScore)
    }

    @Test func geometryMetricGroupsDedupeScoreSymmetryAndFollowBackendOverall() throws {
        // Trimmed from a real `/api/mog_battle` response (2026-09-24).
        let battle = try battleFromJSON("""
        {
          "success": true,
          "winner": "image_2",
          "breakdown": {
            "image_1": {
              "metric_groups": {
                "angularity": {"zygomatic_angle": {"value": 179.116421}},
                "dimorphism": {"fwhr": {"value": 1.65105}, "jaw_frontal_angle": {"value": 112.548684}},
                "harmony": {
                  "fwhr": {"value": 1.65105},
                  "jaw_frontal_angle": {"value": 79.011119},
                  "eyebrow_tilt": {"value": 4.093986},
                  "midface_ratio": {"value": 0.517439},
                  "lower_upper_lip_ratio": {"value": 1.098942}
                },
                "symmetry": {"eyebrow_tilt": {"value": 1.265387}, "nose": {"value": 0.006579}}
              },
              "scores": {"overall": 26.56}
            },
            "image_2": {
              "metric_groups": {
                "angularity": {"zygomatic_angle": {"value": 178.227334}},
                "dimorphism": {"fwhr": {"value": 1.678363}, "jaw_frontal_angle": {"value": 124.963499}},
                "harmony": {
                  "fwhr": {"value": 1.678363},
                  "jaw_frontal_angle": {"value": 85.400623},
                  "eyebrow_tilt": {"value": -2.522839},
                  "midface_ratio": {"value": 0.522672},
                  "lower_upper_lip_ratio": {"value": 1.275008}
                },
                "symmetry": {"eyebrow_tilt": {"value": 2.401636}, "nose": {"value": 0.004268}}
              },
              "scores": {"overall": 31.19}
            }
          }
        }
        """)

        // Harmony wins the cross-group overlap; its jaw angle is the one the band describes.
        let jaw = try comparison("jaw_frontal_angle", in: battle)
        #expect(jaw.personA.value == 79.011119)
        #expect(jaw.winner == .personB)

        // Symmetry entries are separate, lower-is-better deviation metrics.
        let browTilt = try comparison("eyebrow_tilt", in: battle)
        let browSymmetry = try comparison("symmetry_eyebrow_tilt", in: battle)
        #expect(browTilt.personA.value == 4.093986)
        #expect(browSymmetry.category == .symmetry)
        #expect(browSymmetry.outcome.strategy == .lowerValueWins)
        #expect(browSymmetry.winner == .personA)
        #expect(try comparison("symmetry_nose", in: battle).winner == .personB)

        // Geometry key aliases map onto the reference catalog.
        #expect(try comparison("lower_lip_to_upper_lip_ratio", in: battle).winner == .personB)

        // No validated rule: measured, not scored, and not given a slide.
        let midface = try comparison("midface_ratio", in: battle)
        let zygomatic = try comparison("zygomatic_angle", in: battle)
        #expect(midface.winner == .inconclusive)
        #expect(zygomatic.winner == .inconclusive)

        #expect(battle.summary.overallWinner == .personB)
        #expect(battle.summary.overallMethod == .landmarkOverallScore)

        let slideIDs = RatioBattleFlowSlide.make(from: battle).map(\.id)
        #expect(slideIDs.contains("ratio-symmetry_nose"))
        #expect(slideIDs.contains("category-Symmetry"))
        #expect(!slideIDs.contains("ratio-midface_ratio"))
        #expect(!slideIDs.contains("ratio-zygomatic_angle"))
    }

    @Test func requestedGenderSelectsTheGenderSpecificBandWhenBackendOmitsIt() throws {
        let json = """
        {"breakdown":{
          "image_1":{"metric_groups":{"harmony":{"canthal_tilt":{"value":5.2}}}},
          "image_2":{"metric_groups":{"harmony":{"canthal_tilt":{"value":9.2}}}}
        }}
        """
        let response = try JSONDecoder().decode(MogBattleAPIResponse.self, from: Data(json.utf8))

        let male = try #require(MogBattleResultNormalizer.normalize(response, requestedGenderProfiles: ("male", "male"))?.ratioBattleResult)
        let female = try #require(MogBattleResultNormalizer.normalize(response, requestedGenderProfiles: ("female", "female"))?.ratioBattleResult)

        #expect(try comparison("canthal_tilt", in: male).winner == .personA)
        #expect(try comparison("canthal_tilt", in: female).winner == .personB)
        #expect(male.personA.genderProfile == "male")
    }

    @Test func metricGroupScoringMetadataOverridesBuiltInRules() throws {
        let battle = try battleFromJSON("""
        {"breakdown":{
          "image_1":{"metric_groups":{"harmony":{"custom_metric":{"value":0.5,"ideal_range":[0,1]}}}},
          "image_2":{"metric_groups":{"harmony":{"custom_metric":{"value":2,"ideal_range":[0,1]}}}}
        }}
        """)
        let metric = try comparison("custom_metric", in: battle)

        #expect(metric.outcome.strategy == .lowerDistanceFromIdealWins)
        #expect(metric.winner == .personA)

        let directional = try battleFromJSON("""
        {"breakdown":{
          "image_1":{"metric_groups":{"angularity":{"chin_angle":{"value":150,"scoring_direction":"lower_is_better"}}}},
          "image_2":{"metric_groups":{"angularity":{"chin_angle":{"value":160,"scoring_direction":"lower_is_better"}}}}
        }}
        """)
        #expect(try comparison("chin_angle", in: directional).winner == .personA)
    }

    @Test func topLevelAnalysisWrapperIsReadWhenBreakdownIsAbsent() throws {
        let battle = try battleFromJSON("""
        {"winner":"image_1",
         "image_1":{"analysis":{"metric_groups":{"symmetry":{"nose":{"value":0.004}}},"scores":{"overall":40}}},
         "image_2":{"analysis":{"metric_groups":{"symmetry":{"nose":{"value":0.009}}},"scores":{"overall":35}}}}
        """)

        #expect(try comparison("symmetry_nose", in: battle).winner == .personA)
        #expect(battle.summary.overallWinner == .personA)
    }

    @Test func attributeScoresPinnedAtTheScaleLimitAreFlagged() {
        #expect(RatioBattleAttributeScores.isSaturatedPair(0, 0))
        #expect(RatioBattleAttributeScores.isSaturatedPair(100, 100))
        #expect(!RatioBattleAttributeScores.isSaturatedPair(0, 6.25))
        #expect(!RatioBattleAttributeScores.isSaturatedPair(nil, 0))
    }

    @Test func scoreSummaryCountsOnlyValidOutcomesAndDoesNotSynthesizePointTotals() throws {
        let summary = try fixtureBattle().summary

        #expect(summary.personAWins >= 1)
        #expect(summary.personBWins >= 1)
        #expect(summary.ties >= 1)
        #expect(summary.inconclusive >= 1)
        #expect(summary.unsupported == 3)
        #expect(summary.countedComparisons < summary.totalComparisons)
        #expect(summary.personATotalPoints != nil)
        #expect(summary.personBTotalPoints != nil)
    }

    @Test func displayRegistryCategoriesAndFormattingCoverTechnicalMetrics() {
        #expect(RatioMetricRegistry.displayName(for: "FWHR") == "Facial Width-to-Height Ratio")
        #expect(RatioMetricRegistry.displayName(for: "chin_to_philtrum_ratio") == "Chin-to-Philtrum Ratio")
        #expect(RatioMetricRegistry.displayName(for: "deviation_iaa_to_jfa") == "IAA-to-Jaw Angle Deviation")
        #expect(RatioMetricRegistry.category(for: "mouth_to_nose_width") == .lipsAndMouth)
        #expect(RatioMetricRegistry.category(for: "nose_tip_position") == .sideProfile)
        #expect(RatioBattleFormatter.percentage(48.275) == "48.28%")
        #expect(RatioBattleFormatter.degrees(4.5) == "4.5°")
        #expect(RatioBattleFormatter.decimalRatio(1.8234) == "1.823")
        #expect(RatioBattleFormatter.normalizedRaw(0.0064) == "0.0064")
        #expect(RatioBattleFormatter.points(-2.25) == "−2.25 pts")
        #expect(RatioBattleFormatter.rank(nil) == "Rank unavailable")
    }

    private func fixtureBattle() throws -> RatioBattleResult {
        let response = try fixtureResponse(named: "ratio_battle_result")
        let result = try #require(MogBattleResultNormalizer.normalize(response))
        return try #require(result.ratioBattleResult)
    }

    private func fixtureResponse(named name: String) throws -> MogBattleAPIResponse {
        let file = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures/\(name).json")
        return try JSONDecoder().decode(MogBattleAPIResponse.self, from: Data(contentsOf: file))
    }

    private func battleFromJSON(_ json: String) throws -> RatioBattleResult {
        let response = try JSONDecoder().decode(MogBattleAPIResponse.self, from: Data(json.utf8))
        let result = try #require(MogBattleResultNormalizer.normalize(response))
        return try #require(result.ratioBattleResult)
    }

    private func comparison(_ id: String, in result: RatioBattleResult) throws -> RatioComparison {
        try #require(result.comparisons.first { $0.id == id })
    }
}

private extension Array where Element: Hashable {
    func uniqued() -> [Element] {
        var seen = Set<Element>()
        return filter { seen.insert($0).inserted }
    }
}

//
//  MogBattleResultTests.swift
//  AIscendTests
//

import Foundation
import SwiftUI
import Testing
import UIKit
@testable import AIscend

struct MogBattleResultTests {
    @Test func decodesSuppliedRealResponseShapeAndDynamicDetails() throws {
        let response = try fixtureResponse()
        let result = try #require(MogBattleResultNormalizer.normalize(response))

        #expect(result.participant1.genderProfile == "male")
        #expect(result.participant1.metricGroups["eyes"]?["canthal_tilt"]?.points == 3.71)
        #expect(result.participant1.symmetryBreakdown["global_bilateral_symmetry"]?.score == 55.68)
        #expect(result.participant1.symmetryBreakdown["global_bilateral_symmetry"]?.details["pair_errors"] != nil)
    }

    @Test func rootBreakdownWinsBeforeDuplicateWrappers() throws {
        let result = try #require(MogBattleResultNormalizer.normalize(try fixtureResponse()))
        #expect(result.participant1.scores.overall == 34.99)
        #expect(result.participant2.scores.overall == 32.39)
    }

    @Test @MainActor func scorecardDisplaysOverallDimorphismSymmetryAndAngularity() throws {
        let result = try #require(MogBattleResultNormalizer.normalize(try fixtureResponse()))
        let comparisons = MogBattleResultViewModel(result: result).scoreComparisons

        #expect(comparisons.first { $0.id == "overall" }?.participant1 == 34.99)
        #expect(comparisons.first { $0.id == "dimorphism" }?.participant1 == 58)
        #expect(comparisons.first { $0.id == "symmetry" }?.participant1 == 67.3)
        #expect(comparisons.first { $0.id == "angularity" }?.participant1 == 52)
    }

    @Test func ratioBattlePreservesCoreAttributeScores() throws {
        let result = try #require(MogBattleResultNormalizer.normalize(try fixtureResponse()))
        let ratioBattle = try #require(result.ratioBattleResult)

        #expect(ratioBattle.personAAttributeScores?.overall == 34.99)
        #expect(ratioBattle.personAAttributeScores?.dimorphism == 58)
        #expect(ratioBattle.personAAttributeScores?.symmetry == 67.3)
        #expect(ratioBattle.personAAttributeScores?.angularity == 52)
        #expect(ratioBattle.personBAttributeScores?.overall == 32.39)
        #expect(ratioBattle.personBAttributeScores?.dimorphism == 61)
        #expect(ratioBattle.personBAttributeScores?.symmetry == 70.1)
        #expect(ratioBattle.personBAttributeScores?.angularity == 49)
    }

    @Test func fallsBackToComparisonBreakdown() throws {
        let result = try normalizeJSON("""
        {"confidence":0.72,"comparison_breakdown":{"image_1":{"scores":{"overall":41}},"image_2":{"scores":{"overall":44}}}}
        """)
        #expect(result.participant1.scores.overall == 41)
        #expect(result.participant2.scores.overall == 44)
    }

    @Test func fallsBackToNestedDataBreakdown() throws {
        let result = try normalizeJSON("""
        {"data":{"breakdown":{"image_1":{"scores":{"overall":55}},"image_2":{"scores":{"overall":54}}}}}
        """)
        #expect(result.participant1.scores.overall == 55)
        #expect(result.participant2.scores.overall == 54)
    }

    @Test func toleratesMissingBreakdownWrapper() throws {
        let result = try normalizeJSON("""
        {"confidence":0.81,"image_1":{"scores":{"overall":61}},"image_2":{"scores":{"overall":59}}}
        """)
        #expect(result.participant1.scores.overall == 61)
        #expect(result.participant2.scores.overall == 59)
        #expect(result.confidence == 0.81)
    }

    @Test func negativePointValuesRemainNegative() throws {
        let result = try #require(MogBattleResultNormalizer.normalize(try fixtureResponse()))
        #expect(result.participant1.metricGroups["face"]?["fwhr"]?.points == -2.25)
        #expect(result.participant1.scores.totalPoints == -35.87)
    }

    @Test func missingOptionalFieldsStillNormalize() throws {
        let result = try normalizeJSON("""
        {"breakdown":{"image_1":{"metric_groups":{"eyes":{"signal":{"points":2}}}},"image_2":{"metric_groups":{}}}}
        """)
        #expect(result.participant1.metricGroups["eyes"]?["signal"]?.supported == true)
        #expect(result.participant1.scores.overall == nil)
        #expect(result.confidence == nil)
    }

    @Test @MainActor func unsupportedMetricsAreExcludedFromAggregation() throws {
        let result = try #require(MogBattleResultNormalizer.normalize(try fixtureResponse()))
        let category = try #require(MogBattleResultViewModel(result: result).categories.first { $0.key == "eyes" })
        #expect(category.participant1Points == 3.71)
        #expect(category.metrics.count == 1)
        #expect(category.metrics.first?.key == "canthal_tilt")
    }

    @Test func overallTieUsesTotalPointsThenSymmetry() throws {
        let totalPointsWinner = try normalizeJSON("""
        {"breakdown":{"image_1":{"scores":{"overall":50,"total_points":2,"symmetry":80}},"image_2":{"scores":{"overall":50,"total_points":3,"symmetry":70}}}}
        """)
        let symmetryWinner = try normalizeJSON("""
        {"breakdown":{"image_1":{"scores":{"overall":50,"total_points":3,"symmetry":80}},"image_2":{"scores":{"overall":50,"total_points":3,"symmetry":81}}}}
        """)
        let draw = try normalizeJSON("""
        {"breakdown":{"image_1":{"scores":{"overall":50,"total_points":3,"symmetry":80}},"image_2":{"scores":{"overall":50,"total_points":3,"symmetry":80}}}}
        """)

        #expect(totalPointsWinner.outcome == .participant2)
        #expect(symmetryWinner.outcome == .participant2)
        #expect(draw.outcome == .draw)
    }

    @Test func greaterOverallAlwaysDeterminesWinnerFirst() throws {
        let result = try normalizeJSON("""
        {"breakdown":{"image_1":{"scores":{"overall":51,"total_points":-100,"symmetry":20}},"image_2":{"scores":{"overall":50,"total_points":100,"symmetry":99}}}}
        """)
        #expect(result.outcome == .participant1)
        #expect(result.scoreDifference == 1)
    }

    @Test @MainActor func categoryAggregationUsesReferenceFitAndCountsWins() throws {
        let result = try #require(MogBattleResultNormalizer.normalize(try fixtureResponse()))
        let categories = MogBattleResultViewModel(result: result).categories
        let eyes = try #require(categories.first { $0.key == "eyes" })
        let face = try #require(categories.first { $0.key == "face" })
        let lips = try #require(categories.first { $0.key == "lips" })

        #expect(eyes.winner == .participant2)
        #expect(eyes.participant2MetricWins == 1)
        #expect(face.participant1Points == -2.25)
        #expect(face.winner == .participant1)
        #expect((face.participant1ReferenceScore ?? 0) > (face.participant2ReferenceScore ?? 0))
        #expect(lips.tiedMetrics == 1)
        #expect(eyes.title == "Eyes & Brows")
        #expect(face.title == "Facial Proportions")
        #expect(lips.title == "Lips & Mouth")
    }

    @Test @MainActor func midpointProximityOverridesRawRubricPointOrdering() throws {
        let result = try normalizeJSON("""
        {"breakdown":{
          "image_1":{"scores":{"symmetry":80,"angularity":60,"dimorphism":40},"metric_groups":{"face":{"fwhr":{"value":1.98,"points":-10,"tier":5}}}},
          "image_2":{"scores":{"symmetry":80,"angularity":60,"dimorphism":40},"metric_groups":{"face":{"fwhr":{"value":1.90,"points":10,"tier":1}}}}
        }}
        """)
        let viewModel = MogBattleResultViewModel(result: result)
        let face = try #require(viewModel.categories.first { $0.key == "face" })
        let metric = try #require(face.metrics.first)

        #expect(metric.winner == .participant1)
        #expect(metric.participant1Assessment?.reference?.target == 1.98)
        #expect(metric.participant1Assessment?.fitScore == 100)
        #expect(abs((metric.participant2Assessment?.fitScore ?? 0) - 50) < 0.001)
        #expect(abs((viewModel.battleScores.participant1 ?? 0) - 79) < 0.001)
        #expect(abs((viewModel.battleScores.participant2 ?? 0) - 59) < 0.001)
        #expect(viewModel.outcome == .participant1)
    }

    @Test func confidenceLabelsUseRequiredBoundaries() {
        #expect(MogBattleConfidencePresentation.make(for: 0.80).label == "High confidence")
        #expect(MogBattleConfidencePresentation.make(for: 0.60).label == "Moderate confidence")
        #expect(MogBattleConfidencePresentation.make(for: 0.40).label == "Limited confidence")
        #expect(MogBattleConfidencePresentation.make(for: 0.39).label == "Low confidence")
    }

    @Test func unknownMetricGroupsArePreserved() throws {
        let result = try #require(MogBattleResultNormalizer.normalize(try fixtureResponse()))
        #expect(result.participant1.metricGroups["experimental_group"]?["new_signal"]?.value == 0.0064)
    }

    @Test func dynamicNestedDetailsSupportObjectsArraysAndBooleans() throws {
        let result = try normalizeJSON("""
        {"breakdown":{"image_1":{"metric_groups":{"eyes":{"signal":{"points":1,"details":{"flag":true,"pairs":[{"error":0.01},null]}}}}},"image_2":{"metric_groups":{}}}}
        """)
        guard case .object(let details) = result.participant1.metricGroups["eyes"]?["signal"]?.details else {
            Issue.record("Expected dynamic object details")
            return
        }
        #expect(details["flag"] == .bool(true))
        guard case .array(let pairs) = details["pairs"] else {
            Issue.record("Expected dynamic array details")
            return
        }
        #expect(pairs.count == 2)
    }

    @Test func oneMalformedMetricDoesNotDiscardValidMetrics() throws {
        let result = try #require(MogBattleResultNormalizer.normalize(try fixtureResponse()))
        let eyes = try #require(result.participant1.metricGroups["eyes"])
        #expect(eyes["broken_metric"] == nil)
        #expect(eyes["canthal_tilt"] != nil)
    }

    @Test func formatsPercentagesDegreesPointsRatiosAndDisplayNames() {
        #expect(MogBattleValueFormatter.rawValue(48.27, unit: "%") == "48.3%")
        #expect(MogBattleValueFormatter.rawValue(0.4165, unit: "degrees") == "0.4°")
        #expect(MogBattleValueFormatter.rawValue(1.823, unit: "") == "1.82")
        #expect(MogBattleValueFormatter.rawValue(0.0064, unit: "") == "0.006")
        #expect(MogBattleValueFormatter.points(3.71) == "+3.71")
        #expect(MogBattleValueFormatter.points(-2.25) == "−2.25")
        #expect(MogBattleDisplayName.title(for: "fwhr") == "Facial Width-to-Height Ratio")
        #expect(MogBattleDisplayName.title(for: "deviation_iaa_to_jfa") == "IAA to JFA Deviation")
    }

    @Test @MainActor func resultViewRendersAcrossPhoneSizesAndEdgeStates() throws {
        let fixture = try #require(MogBattleResultNormalizer.normalize(try fixtureResponse()))
        let closeResult = try normalizeJSON("""
        {"confidence":0.58,"breakdown":{"image_1":{"scores":{"overall":50.1,"total_points":-2,"symmetry":71,"angularity":52,"dimorphism":48,"harmony":60},"metric_groups":{"jaw_area":{"exceptionally_long_metric_name_for_dynamic_type_validation":{"value":1.234,"points":-2,"tier":5}}}},"image_2":{"scores":{"overall":50,"total_points":-2.1,"symmetry":70.9,"angularity":51.9,"dimorphism":48.1,"harmony":60},"metric_groups":{"jaw_area":{"exceptionally_long_metric_name_for_dynamic_type_validation":{"value":1.235,"points":-2.1,"tier":5}}}}}}
        """)
        let tiedResult = try normalizeJSON("""
        {"confidence":0.35,"breakdown":{"image_1":{"scores":{"overall":50,"total_points":-3,"symmetry":75,"angularity":60,"dimorphism":55,"harmony":62}},"image_2":{"scores":{"overall":50,"total_points":-3,"symmetry":75,"angularity":60,"dimorphism":55,"harmony":62}}}}
        """)
        let image = UIGraphicsImageRenderer(size: CGSize(width: 2, height: 3)).image { context in
            UIColor.darkGray.setFill()
            context.cgContext.fill(CGRect(x: 0, y: 0, width: 2, height: 3))
        }

        let cases: [(CGSize, MogBattleResult, UIImage?, UIImage?, DynamicTypeSize, Bool)] = [
            (CGSize(width: 320, height: 568), fixture, image, nil, .accessibility3, true),
            (CGSize(width: 393, height: 852), closeResult, image, image, .large, false),
            (CGSize(width: 430, height: 932), tiedResult, image, image, .large, false)
        ]

        for (size, result, firstImage, secondImage, typeSize, reduceMotion) in cases {
            let view = MogBattleResultView(
                result: result,
                participant1Image: firstImage,
                participant2Image: secondImage,
                reduceMotion: reduceMotion,
                onBack: {},
                onBattleAgain: {}
            )
            .environment(\.dynamicTypeSize, typeSize)
            .frame(width: size.width, height: size.height)

            let renderer = ImageRenderer(content: view)
            renderer.scale = 1
            let rendered = try #require(renderer.uiImage)
            #expect(rendered.size == size)
        }
    }

    private func fixtureResponse() throws -> MogBattleAPIResponse {
        let file = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures/mog_battle_result.json")
        return try JSONDecoder().decode(MogBattleAPIResponse.self, from: Data(contentsOf: file))
    }

    private func normalizeJSON(_ json: String) throws -> MogBattleResult {
        let response = try JSONDecoder().decode(MogBattleAPIResponse.self, from: Data(json.utf8))
        return try #require(MogBattleResultNormalizer.normalize(response))
    }
}

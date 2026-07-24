//
//  RatioBattleResultsFlowViewTests.swift
//  AIscendTests
//

import Foundation
import SwiftUI
import Testing
import UIKit
@testable import AIscend

struct RatioBattleResultsFlowViewTests {
    @Test @MainActor func fullFlowRendersAtCompactAndStandardPhoneSizes() throws {
        let battle = try fixtureBattle()
        let image = testImage()
        let sizes = [CGSize(width: 320, height: 568), CGSize(width: 430, height: 932)]

        for size in sizes {
            let flow = RatioBattleResultsFlowView(
                result: battle,
                personAImage: image,
                personBImage: image,
                personAName: "Person A",
                personBName: "Person B",
                battleID: "render-\(Int(size.width))",
                onClose: {},
                onComplete: {}
            )
            .frame(width: size.width, height: size.height)

            let renderer = ImageRenderer(content: flow)
            renderer.scale = 1
            let rendered = try #require(renderer.uiImage)
            #expect(rendered.size == size)
        }
    }

    @Test @MainActor func strategyAndUnsupportedComparisonSlidesRender() throws {
        let battle = try fixtureBattle()
        let comparisons = ["canthal_tilt", "nose_tip_position", "neck_width"].compactMap { id in
            battle.comparisons.first { $0.id == id }
        }
        #expect(comparisons.count == 3)

        for (index, comparison) in comparisons.enumerated() {
            let slide = RatioComparisonSlide(
                comparison: comparison,
                ratioIndex: index,
                ratioCount: comparisons.count,
                personAImage: nil,
                personBImage: nil,
                personAName: "Person A",
                personBName: "Person B",
                compact: true,
                animateOnFirstVisit: false,
                onAnimationStarted: {},
                onNext: {}
            )
            .padding(16)
            .background(AIscendTheme.Colors.appBackground)
            .frame(width: 320, height: 500)

            let renderer = ImageRenderer(content: slide)
            renderer.scale = 1
            #expect(renderer.uiImage != nil)
        }
    }

    @Test func categorySummaryFollowsTheLastRatioInEverySupportedCategory() throws {
        let battle = try fixtureBattle()
        let slides = RatioBattleFlowSlide.make(from: battle)

        for category in RatioCategory.allCases where category != .unsupported {
            let comparisons = battle.comparisons.filter { $0.category == category }
            guard !comparisons.isEmpty else { continue }

            let summaryIndex = try #require(slides.firstIndex { slide in
                if case .categorySummary(let slideCategory, _, _) = slide.content {
                    return slideCategory == category
                }
                return false
            })
            #expect(summaryIndex > 0)
            let preceding = slides[summaryIndex - 1]
            guard case .comparison(let lastComparison, _, _) = preceding.content else {
                Issue.record("Category summary must immediately follow a ratio slide")
                continue
            }
            #expect(lastComparison.category == category)
        }

        #expect(!slides.contains { slide in
            if case .categorySummary(.unsupported, _, _) = slide.content { return true }
            return false
        })
    }

    @Test func previewScenariosExerciseAllRequestedOverallOutcomes() {
        let personA = RatioBattlePreviewFixtures.result(.decisivePersonA).summary
        let personB = RatioBattlePreviewFixtures.result(.decisivePersonB).summary
        let exactTie = RatioBattlePreviewFixtures.result(.exactTie).summary
        let pointsTieBreak = RatioBattlePreviewFixtures.result(.tieResolvedByPoints).summary
        let insufficient = RatioBattlePreviewFixtures.result(.insufficientData).summary

        #expect(personA.overallWinner == .personA)
        #expect(personB.overallWinner == .personB)
        #expect(exactTie.overallWinner == .tie)
        #expect(pointsTieBreak.overallWinner == .personB)
        #expect(pointsTieBreak.overallMethod == .totalBackendPoints)
        #expect(insufficient.overallWinner == .inconclusive)
        #expect(insufficient.overallMethod == .noComparableRatios)
    }

    @Test @MainActor func categoryAndOverallSlidesRenderForEveryPreviewOutcome() throws {
        for scenario in RatioBattlePreviewFixtures.Scenario.allCases {
            let battle = RatioBattlePreviewFixtures.result(scenario)
            let score = try #require(battle.summary.categoryScores.first { $0.category != .unsupported })
            let comparisons = battle.comparisons.filter { $0.category == score.category }

            let category = CategorySummarySlide(
                category: score.category,
                comparisons: comparisons,
                score: score,
                personAName: "Person A",
                personBName: "Person B",
                compact: true,
                animateOnFirstVisit: false,
                onAnimationStarted: {},
                onNext: {}
            )
            .padding(12)
            .background(AIscendTheme.Colors.appBackground)
            .frame(width: 320, height: 568)

            let overall = OverallRatioWinnerSlide(
                result: battle,
                personAImage: nil,
                personBImage: nil,
                personAName: "Person A",
                personBName: "Person B",
                compact: true,
                animateOnFirstVisit: false,
                onAnimationStarted: {},
                onRunAnotherBattle: {},
                onAskAI: nil,
                onReviewRatio: { _ in },
                onNext: {}
            )
            .padding(12)
            .background(AIscendTheme.Colors.appBackground)
            .frame(width: 320, height: 568)

            #expect(ImageRenderer(content: category).uiImage != nil)
            #expect(ImageRenderer(content: overall).uiImage != nil)
        }
    }

    private func fixtureBattle() throws -> RatioBattleResult {
        let file = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures/ratio_battle_result.json")
        let response = try JSONDecoder().decode(MogBattleAPIResponse.self, from: Data(contentsOf: file))
        let result = try #require(MogBattleResultNormalizer.normalize(response))
        return try #require(result.ratioBattleResult)
    }

    private func testImage() -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 3, height: 4)).image { context in
            UIColor.darkGray.setFill()
            context.cgContext.fill(CGRect(x: 0, y: 0, width: 3, height: 4))
        }
    }
}

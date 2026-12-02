//
//  SymmetryBaselineTests.swift
//  AIscendTests
//

import Foundation
import Testing
@testable import AIscend

struct SymmetryBaselineTests {
    private func result(score: Double, best: Double = 90, weakest: Double = 30) -> SymmetryAnalysisResult {
        SymmetryAnalysisResult(
            score: score,
            best_point: SymmetryAnalysisPoint(name: "eyes", score: best),
            weakest_point: SymmetryAnalysisPoint(name: "nose", score: weakest)
        )
    }

    @Test func overallKeepsTheMeasuredValueUpTo80() {
        #expect(result(score: 72.4).onboardingBaseline().score == 72.4)
        #expect(result(score: 93).onboardingBaseline().score == 80)
        for measured in [0.0, 12.5, 50, 81.3, 100, -20, 140, .nan] {
            let baseline = result(score: measured).onboardingBaseline()
            #expect((55...80).contains(baseline.score), "measured \(measured) -> \(baseline.score)")
        }
    }

    @Test func higherMeasuredSymmetryStillShowsHigher() {
        let lower = result(score: 60).onboardingBaseline().score
        let higher = result(score: 78).onboardingBaseline().score
        #expect(higher > lower)
    }

    @Test func weakestFeatureIsCappedAt50AndKeepsItsName() {
        let capped = result(score: 70, weakest: 88).onboardingBaseline()
        #expect(capped.weakest_point?.score == 50)
        #expect(capped.weakest_point?.name == "nose")
        #expect(result(score: 70, weakest: 41).onboardingBaseline().weakest_point?.score == 41)
    }

    @Test func strongestFeatureNeverReadsBelowTheOverall() {
        let baseline = result(score: 100, best: 20).onboardingBaseline()
        let best = try? #require(baseline.best_point?.score)
        #expect((best ?? 0) > baseline.score)
        #expect((best ?? 100) <= 95)
    }

    @Test func freeStepFollowsTheGoalThenTheWeakestPoint() {
        #expect(SymmetryFreeStep.action(goal: .skin, weakestPoint: "jaw") == SymmetryFreeStep.skinBasics)
        #expect(SymmetryFreeStep.action(goal: .hair, weakestPoint: nil) == GlowupSharedAction.levelGroomingLines)
        #expect(SymmetryFreeStep.action(goal: .symmetry, weakestPoint: "Eye symmetry") == GlowupSharedAction.matchBrows)
        #expect(SymmetryFreeStep.action(goal: nil, weakestPoint: "Jaw symmetry") == GlowupSharedAction.chinTucks)
        #expect(SymmetryFreeStep.action(goal: .overallAttractiveness, weakestPoint: "nose") == GlowupSharedAction.levelGroomingLines)
    }
}

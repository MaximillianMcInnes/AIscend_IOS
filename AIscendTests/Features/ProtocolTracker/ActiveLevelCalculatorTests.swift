//
//  ActiveLevelCalculatorTests.swift
//  AIscendTests
//

import Foundation
import Testing
@testable import AIscend

struct ActiveLevelCalculatorTests {
    @Test func remainingAmountUsesHalfLifeDecay() {
        let afterOneHalfLife = ActiveLevelCalculator.calculateRemainingAmount(
            doseAmount: 100,
            elapsedHours: 24,
            halfLifeHours: 24
        )
        let afterTwoHalfLives = ActiveLevelCalculator.calculateRemainingAmount(
            doseAmount: 100,
            elapsedHours: 48,
            halfLifeHours: 24
        )

        #expect(abs(afterOneHalfLife - 50) < 0.0001)
        #expect(abs(afterTwoHalfLives - 25) < 0.0001)
    }

    @Test func totalActiveAmountStacksOnlyPreviousDoses() {
        let base = Date(timeIntervalSince1970: 1_800_000_000)
        let target = base.addingTimeInterval(24 * 3600)
        let doses = [
            dose(id: "first", amount: 100, takenAt: base, halfLife: 24),
            dose(id: "second", amount: 50, takenAt: base.addingTimeInterval(12 * 3600), halfLife: 24),
            dose(id: "future", amount: 500, takenAt: base.addingTimeInterval(48 * 3600), halfLife: 24)
        ]

        let total = ActiveLevelCalculator.calculateTotalActiveAmount(doses: doses, targetTime: target)
        let expected = 50 + (50 * pow(0.5, 0.5))

        #expect(abs(total - expected) < 0.0001)
    }

    @Test func generatedCurveNormalizesRelativePercentToPeak() {
        let base = Date(timeIntervalSince1970: 1_800_000_000)
        let points = ActiveLevelCalculator.generateLevelCurve(
            doses: [
                dose(id: "first", amount: 100, takenAt: base, halfLife: 24),
                dose(id: "second", amount: 100, takenAt: base.addingTimeInterval(24 * 3600), halfLife: 24)
            ],
            startDate: base,
            endDate: base.addingTimeInterval(48 * 3600),
            intervalHours: 12
        )

        #expect(points.count >= 5)
        #expect(points.map(\.relativeLevelPercent).max() == 100)
        #expect(ActiveLevelCalculator.calculatePeakLevel(points: points) > 100)
        #expect(ActiveLevelCalculator.calculateTroughLevel(points: points) >= 0)
    }

    @Test func steadyStateUsesFiveHalfLivesInDays() {
        #expect(ActiveLevelCalculator.estimateSteadyState(halfLifeHours: 24) == 5)
        #expect(ActiveLevelCalculator.estimateSteadyState(halfLifeHours: 0) == nil)
    }

    private func dose(id: String, amount: Double, takenAt: Date, halfLife: Double?, unit: String = "mg") -> ActiveLevelDose {
        ActiveLevelDose(
            id: id,
            protocolId: "protocol",
            compoundName: "Compound",
            category: .peptide,
            doseAmount: amount,
            doseUnit: unit,
            takenAt: takenAt,
            halfLifeHours: halfLife,
            route: "subcutaneous",
            notes: ""
        )
    }
}

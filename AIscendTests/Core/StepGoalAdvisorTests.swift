//
//  StepGoalAdvisorTests.swift
//  AIscendTests
//

import Foundation
import Testing
@testable import AIscend

struct StepGoalAdvisorTests {
    private let range = 2_000...30_000

    /// Oldest → newest, the last value being today.
    private func history(_ steps: [Int]) -> [HealthStepDay] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        return steps.enumerated().map { index, value in
            let date = calendar.date(byAdding: .day, value: index - (steps.count - 1), to: today)!
            return HealthStepDay(date: date, steps: value)
        }
    }

    @Test func needsFiveCarriedDays() {
        let days = history([6_000, 7_000, 8_000, 100, 0, 9_000])
        #expect(StepGoalAdvisor.recommendation(completedDays: days, range: range) == nil)
    }

    @Test func goalSitsJustAboveTypicalDay() {
        let days = history([6_000, 7_000, 8_000, 9_000, 10_000, 0, 200])
        let result = StepGoalAdvisor.recommendation(completedDays: days, range: range)
        #expect(result?.baseline == 8_000)
        #expect(result?.sampleDays == 5)
        // 8,000 + 800 = 8,800 → rounds to 9,000.
        #expect(result?.goal == 9_000)
    }

    @Test func lowBaselineGetsAtLeastFiveHundredMore() {
        let days = history([2_000, 2_000, 2_000, 2_000, 2_000])
        #expect(StepGoalAdvisor.recommendation(completedDays: days, range: range)?.goal == 2_500)
    }

    @Test func highBaselineBumpIsCapped() {
        let days = history(Array(repeating: 25_000, count: 7))
        // +10% would be 2,500; capped at 2,000.
        #expect(StepGoalAdvisor.recommendation(completedDays: days, range: range)?.goal == 27_000)
    }

    @Test func goalIsClampedToRange() {
        let days = history(Array(repeating: 40_000, count: 7))
        #expect(StepGoalAdvisor.recommendation(completedDays: days, range: range)?.goal == 30_000)
    }

    @Test func summaryIsNilWithoutCarriedDays() {
        #expect(StepGoalAdvisor.summary(history: history([0, 100, 0]), goal: 8_000) == nil)
    }

    @Test func streakCountsBackFromToday() {
        let summary = StepGoalAdvisor.summary(history: history([3_000, 9_000, 9_500, 10_000, 8_500]), goal: 8_000)
        #expect(summary?.goalStreak == 4)
        #expect(summary?.goalHitsLast7 == 4)
        #expect(summary?.headline.contains("4-day") == true)
    }

    @Test func unfinishedTodayDoesNotBreakStreak() {
        let summary = StepGoalAdvisor.summary(history: history([9_000, 9_000, 9_000, 1_200]), goal: 8_000)
        #expect(summary?.goalStreak == 3)
    }

    @Test func weekOverWeekDropIsCalledOut() {
        let steps = Array(repeating: 10_000, count: 7) + Array(repeating: 6_000, count: 7) + [2_000]
        let summary = StepGoalAdvisor.summary(history: history(steps), goal: 12_000)
        #expect(summary?.averageLast7 == 6_000)
        #expect(summary?.averagePrevious7 == 10_000)
        #expect(summary?.headline.hasPrefix("Steps are down 40%") == true)
    }

    @Test func walkingMinutesRoundUpToFive() {
        #expect(StepGoalAdvisor.walkingMinutes(for: 1_100) == 15)
        #expect(StepGoalAdvisor.walkingMinutes(for: 100) == 5)
    }
}

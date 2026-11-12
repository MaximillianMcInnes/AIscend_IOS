import Foundation
import Testing

@testable import AIscend

struct FitnessGoalPickerTests {
    private func ids(_ snapshot: FitnessHealthSnapshot, pool: [KnowledgeTask] = FitnessGoalPicker.pool) -> [String] {
        FitnessGoalPicker.pick(snapshot, from: pool).map(\.id)
    }

    @Test func noDataOrDeniedGivesStartingPoints() {
        // Denied read access looks exactly like no data to HealthKit.
        #expect(!FitnessHealthSnapshot.empty.hasData)
        #expect(ids(.empty) == ["body.daily-steps", "body.strength-session", "sleep.fixed-wake-time"])
    }

    @Test func lowStepsShortSleepNoWorkouts() {
        let snapshot = FitnessHealthSnapshot(stepBaseline: 4_200, workoutsThisWeek: 0, sleepAverage: 6 * 3600)
        let picks = FitnessGoalPicker.pick(snapshot)
        #expect(picks.map(\.id) == ["body.daily-steps", "body.strength-session", "sleep.bedtime-alarm"])
        #expect(picks.first?.reason.contains(4_200.formatted()) == true)
    }

    @Test func activeUserGetsTheNextStep() {
        let snapshot = FitnessHealthSnapshot(stepBaseline: 11_000, workoutsThisWeek: 4, sleepAverage: 8 * 3600)
        #expect(ids(snapshot) == ["body.incline-walk", "body.protein-each-meal", "sleep.fixed-wake-time"])
    }

    @Test func emptyCatalogueGivesNoGoals() {
        #expect(ids(.empty, pool: []).isEmpty)
    }

    @Test func missingPreferredTaskFallsBackByGoal() {
        let pool = FitnessGoalPicker.pool.filter { !["body.daily-steps", "sleep.fixed-wake-time"].contains($0.id) }
        let picks = FitnessGoalPicker.pick(.empty, from: pool)
        #expect(picks.count == 3)
        #expect(Set(picks.map(\.id)).count == 3)
        #expect(picks.allSatisfy { !$0.task.isSafety })
        #expect(picks.last?.task.goals.contains(.sleep) == true)
    }
}

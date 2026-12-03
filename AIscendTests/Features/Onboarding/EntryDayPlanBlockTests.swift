import Testing

@testable import AIscend

/// The onboarding Your day page groups the real starter routine into before work,
/// work or school, and after work, in time order.
@MainActor
struct EntryDayPlanBlockTests {
    private func lifestyle(wake: Int, bedHour: Int, workout: RoutineWorkoutPreference) -> RoutineLifestyleProfile {
        var profile = RoutineLifestyleProfile()
        profile.wakeUpHour = wake
        profile.wakeUpMinute = 0
        profile.workSchoolStartHour = 9
        profile.workSchoolStartMinute = 0
        profile.workSchoolEndHour = 17
        profile.workSchoolEndMinute = 0
        profile.bedTimeHour = bedHour
        profile.bedTimeMinute = 0
        profile.workoutPreference = workout
        return profile
    }

    private func ids(_ block: EntryDayPlanBlock) -> [String] { block.items.map(\.id) }

    @Test func itemsLandInTheirBlockInTimeOrder() {
        let blocks = EntryDayPlanBlock.blocks(for: lifestyle(wake: 7, bedHour: 23, workout: .evening))
        #expect(blocks.map(\.id) == ["morning", "work", "evening"])
        #expect(ids(blocks[0]) == ["morning-hydration", "morning-prime"])
        // Hydration check (10:30) comes before the meal (12:00); the work block itself isn't repeated.
        #expect(ids(blocks[1]).first == "hydration-check")
        #expect(ids(blocks[1]).contains("midday-meal"))
        #expect(!blocks.flatMap(ids).contains("work-school-block"))
        #expect(ids(blocks[2]).last == "wind-down")
        #expect(ids(blocks[2]).contains("workout-window"))
    }

    @Test func afterMidnightWindDownStaysInTheEvening() {
        // Bed at 1am: wind-down is 12:15am, which must sort last in the evening, not first in the morning.
        let blocks = EntryDayPlanBlock.blocks(for: lifestyle(wake: 7, bedHour: 1, workout: .morning))
        #expect(ids(blocks[2]).last == "wind-down")
        #expect(!ids(blocks[0]).contains("wind-down"))
        #expect(ids(blocks[0]).contains("workout-window"))
    }
}

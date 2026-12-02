import Testing

@testable import AIscend

/// "Your day" puts every schedule anchor in the block its time falls in.
@MainActor
struct RoutineDayTimelineTests {
    private func lifestyle(wake: Int, start: Int, workout: RoutineWorkoutPreference) -> RoutineLifestyleProfile {
        var profile = RoutineLifestyleProfile()
        profile.wakeUpHour = wake
        profile.wakeUpMinute = 0
        profile.workSchoolStartHour = start
        profile.workSchoolStartMinute = 0
        profile.workSchoolEndHour = 17
        profile.workSchoolEndMinute = 0
        profile.bedTimeHour = 23
        profile.bedTimeMinute = 0
        profile.workoutPreference = workout
        return profile
    }

    @Test func fixedAnchorsLandInTheirBlock() {
        let profile = lifestyle(wake: 7, start: 9, workout: .evening)
        let periods = Dictionary(uniqueKeysWithValues: profile.starterRecommendations.map {
            ($0.id, RoutineDayTimelineCard.period(ofAnchor: $0.id, lifestyle: profile))
        })
        #expect(periods["morning-hydration"] == .morning)
        #expect(periods["work-school-block"] == .daytime)
        #expect(periods["midday-meal"] == .daytime)
        #expect(periods["wind-down"] == .evening)
        #expect(periods["workout-window"] == .evening)
    }

    @Test func flexibleWorkoutFollowsTheFreeMorning() {
        // 7:00 wake, 9:00 start: two free hours, so the workout goes in the morning.
        let early = lifestyle(wake: 7, start: 9, workout: .flexible)
        #expect(RoutineDayTimelineCard.period(ofAnchor: "workout-window", lifestyle: early) == .morning)
        // 8:00 wake, 9:00 start: no room, so it moves to the evening.
        let late = lifestyle(wake: 8, start: 9, workout: .flexible)
        #expect(RoutineDayTimelineCard.period(ofAnchor: "workout-window", lifestyle: late) == .evening)
    }
}

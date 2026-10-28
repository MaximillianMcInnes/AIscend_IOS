//
//  SleepAccountabilityEngineTests.swift
//  AIscendTests
//

import Foundation
import Testing
@testable import AIscend

struct SleepAccountabilityEngineTests {
    private func minutes(_ hour: Int, _ minute: Int = 0) -> Int { hour * 60 + minute }

    @Test func eightAndAHalfHoursIsRested() {
        let result = SleepAccountabilityEngine.evaluate(wakeMinutes: minutes(7), bedMinutes: minutes(22, 30))
        #expect(result.plannedMinutes == 510)
        #expect(result.severity == .rested)
        #expect(!result.needsNudge)
        #expect(result.deficitMinutes == 0)
    }

    @Test func eightHoursIsSlacking() {
        let result = SleepAccountabilityEngine.evaluate(wakeMinutes: minutes(7), bedMinutes: minutes(23))
        #expect(result.plannedMinutes == 480)
        #expect(result.severity == .slacking)
        #expect(result.deficitMinutes == 30)
    }

    @Test func sixAndAHalfHoursIsCooked() {
        let result = SleepAccountabilityEngine.evaluate(wakeMinutes: minutes(6, 30), bedMinutes: 0)
        #expect(result.plannedMinutes == 390)
        #expect(result.severity == .cooked)
    }

    @Test func afterMidnightBedtimeUnderSixHoursIsCriminal() {
        let result = SleepAccountabilityEngine.evaluate(wakeMinutes: minutes(6, 30), bedMinutes: minutes(1))
        #expect(result.plannedMinutes == 330)
        #expect(result.severity == .criminal)
        #expect(result.needsNudge)
    }

    @Test func suggestedBedtimeGivesEightAndAHalfHours() {
        let result = SleepAccountabilityEngine.evaluate(wakeMinutes: minutes(6, 30), bedMinutes: minutes(1))
        #expect(result.suggestedBedMinutes == minutes(22))

        let early = SleepAccountabilityEngine.evaluate(wakeMinutes: minutes(5), bedMinutes: minutes(23))
        #expect(early.suggestedBedMinutes == minutes(20, 30))
    }

    @Test func dayShiftSleepIsHandled() {
        let result = SleepAccountabilityEngine.evaluate(wakeMinutes: minutes(16), bedMinutes: minutes(8))
        #expect(result.plannedMinutes == 480)
        #expect(result.severity == .slacking)
    }

    @Test func applySuggestedBedtimeFixesLifestyle() {
        var lifestyle = RoutineLifestyleProfile()
        lifestyle.wakeUpHour = 6
        lifestyle.wakeUpMinute = 30
        lifestyle.bedTimeHour = 1
        lifestyle.bedTimeMinute = 0

        lifestyle.applySuggestedBedtime()

        #expect(lifestyle.bedTimeHour == 22)
        #expect(lifestyle.bedTimeMinute == 0)
        #expect(lifestyle.sleepAccountability?.severity == .rested)
    }

    @Test func missingTimesProduceNoAccountability() {
        #expect(RoutineLifestyleProfile().sleepAccountability == nil)
    }

    @Test func roastMentionsSuggestedBedtime() {
        let result = SleepAccountabilityEngine.evaluate(wakeMinutes: minutes(6, 30), bedMinutes: minutes(1))
        #expect(result.roast.contains(SleepAccountabilityEngine.clockLabel(minutes(22))))
    }

    @Test func applyScheduleMirrorsWakeTime() {
        var profile = RoutineProfile()
        var lifestyle = RoutineLifestyleProfile()
        lifestyle.wakeUpHour = 5
        lifestyle.wakeUpMinute = 45

        profile.applySchedule(lifestyle)

        #expect(profile.wakeUpHour == 5)
        #expect(profile.wakeUpMinute == 45)
        #expect(profile.lifestyle.wakeUpHour == 5)
    }

    @Test func sleepPreferenceDecodesEnabledByDefault() throws {
        let payload = #"{"notificationsEnabled": true}"#.data(using: .utf8)!
        let preferences = try JSONDecoder().decode(AIScendNotificationPreferences.self, from: payload)
        #expect(preferences.sleepAccountabilityRemindersEnabled)
        #expect(preferences.isEnabled(.sleepAccountability))
    }
}

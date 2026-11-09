//
//  CendiReminderTests.swift
//  AIscendTests
//

import Foundation
import Testing
@testable import AIscend

struct CendiReminderTests {
    private let calendar = Calendar.current

    private func date(_ day: Int, hour: Int, minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 11, day: day, hour: hour, minute: minute))!
    }

    // MARK: Gate

    @Test func quietHoursBlockNudgesButNotScheduledReminders() {
        var settings = CendiReminderSettings()
        settings.quietStartMinutes = 22 * 60
        settings.quietEndMinutes = 7 * 60
        let late = date(5, hour: 23)

        #expect(!CendiReminderGate.allows(kind: .nudge, fireDate: late, minutesOfDay: 23 * 60, settings: settings, now: date(5, hour: 9)))
        #expect(CendiReminderGate.allows(kind: .scheduled, fireDate: late, minutesOfDay: 23 * 60, settings: settings, now: date(5, hour: 9)))
        #expect(CendiReminderGate.allows(kind: .nudge, fireDate: date(5, hour: 13), minutesOfDay: 13 * 60, settings: settings, now: date(5, hour: 9)))

        settings.quietHoursEnabled = false
        #expect(CendiReminderGate.allows(kind: .nudge, fireDate: late, minutesOfDay: 23 * 60, settings: settings, now: date(5, hour: 9)))
    }

    @Test func pauseHoldsEverythingUntilItEnds() {
        var settings = CendiReminderSettings()
        settings.quietHoursEnabled = false
        settings.pausedUntil = date(7, hour: 0)
        let now = date(5, hour: 9)

        #expect(!CendiReminderGate.allows(kind: .scheduled, fireDate: date(6, hour: 8), minutesOfDay: 8 * 60, settings: settings, now: now))
        // Dated reminders after the pause stay, so reminders come back without an app open.
        #expect(CendiReminderGate.allows(kind: .nudge, fireDate: date(7, hour: 20), minutesOfDay: 20 * 60, settings: settings, now: now))
        // A repeating trigger has no end, so it waits for the pause to end.
        #expect(!CendiReminderGate.allows(kind: .nudge, fireDate: nil, minutesOfDay: 20 * 60, settings: settings, now: now))
        // Once the pause is over, everything is allowed again.
        #expect(CendiReminderGate.allows(kind: .nudge, fireDate: nil, minutesOfDay: 20 * 60, settings: settings, now: date(8, hour: 9)))
    }

    @Test func nudgesNeverStackOrExceedTheDailyLimit() {
        let fire = date(5, hour: 20)
        let skinCare = ["aiscend.routineReminder.skincare.pm.2026-11-05": date(5, hour: 20, minute: 30)]
        #expect(CendiReminderGate.isCrowded(fireDate: fire, pending: skinCare, dailyLimit: 4))

        let twoNudges = [
            "aiscend.notifications.smart.hydrationNudge": date(5, hour: 13),
            "aiscend.notifications.smart.dailyPhoto": date(5, hour: 16)
        ]
        #expect(CendiReminderGate.isCrowded(fireDate: fire, pending: twoNudges, dailyLimit: 2))
        #expect(!CendiReminderGate.isCrowded(fireDate: fire, pending: twoNudges, dailyLimit: 3))
        // User-set reminders don't use up the nudge limit.
        let userSet = ["aiscend.sleepcoach.windDown.daily": date(5, hour: 22)]
        #expect(!CendiReminderGate.isCrowded(fireDate: fire, pending: userSet, dailyLimit: 1))
    }

    @Test func settingsDecodeFromOlderData() throws {
        let decoded = try JSONDecoder().decode(CendiReminderSettings.self, from: Data("{}".utf8))
        #expect(decoded == CendiReminderSettings())
        #expect(!decoded.isPaused(at: .now))
    }

    // MARK: Voice

    private func allCopy(on day: Date) -> [CendiReminderCopy] {
        var copy: [CendiReminderCopy] = [
            CendiReminderVoice.routine(nextStep: "Evening skin care", remaining: 3, streak: 4, on: day),
            CendiReminderVoice.routine(nextStep: nil, remaining: nil, streak: 4, on: day),
            CendiReminderVoice.routine(nextStep: nil, remaining: nil, streak: 0, on: day),
            CendiReminderVoice.streakEvening(streak: 6, on: day),
            CendiReminderVoice.hydration(on: day),
            CendiReminderVoice.dailyPhoto(on: day),
            CendiReminderVoice.scanProgress(daysSinceScan: 15, on: day),
            CendiReminderVoice.skinCare(isMorning: false, stepCount: 4, firstStep: "Cleanser", on: day),
            CendiReminderVoice.waterSlot(target: "2.8 L", on: day, slot: 0),
            CendiReminderVoice.windDownCheck(planned: "6h", bedBy: "23:00", isShort: true, on: day)
        ]
        for streak in [0, 3, 6, 12] {
            for hadStreak in [true, false] {
                copy.append(CendiReminderVoice.dailyNudge(
                    streak: streak, freezesUsed: 0, freezesLeft: 0, hadStreak: hadStreak,
                    kickstartDay: nil, kickstartGoal: 9, finishedYesterday: true, on: day
                ))
            }
        }
        copy.append(CendiReminderVoice.dailyNudge(
            streak: 5, freezesUsed: 1, freezesLeft: 0, hadStreak: true,
            kickstartDay: nil, kickstartGoal: 9, finishedYesterday: false, on: day
        ))
        copy += [5, 7, 14, 30].map { CendiReminderVoice.comeback(daysAway: $0, kickstartActive: false) }
        return copy
    }

    @Test func copyNeverGuiltsOrThreatens() {
        let banned = ["miss", "on the line", "lose", "lost", "break the chain", "don’t let", "don't let",
                      "sabotage", "disappoint", "sad", "excuse", "reset", "noticed", "saw you", "suffer"]
        for day in 1...3 {
            for copy in allCopy(on: date(day, hour: 9)) {
                let text = "\(copy.title) \(copy.body)".lowercased()
                for word in banned {
                    #expect(!text.contains(word), "\"\(word)\" in: \(text)")
                }
            }
        }
    }

    @Test func consecutiveDaysDontRepeatTheSameLine() {
        for day in 1...10 {
            let today = date(day, hour: 9)
            let tomorrow = date(day + 1, hour: 9)
            #expect(CendiReminderVoice.hydration(on: today) != CendiReminderVoice.hydration(on: tomorrow))
            #expect(CendiReminderVoice.dailyPhoto(on: today) != CendiReminderVoice.dailyPhoto(on: tomorrow))
            #expect(CendiReminderVoice.streakEvening(streak: 4, on: today) != CendiReminderVoice.streakEvening(streak: 4, on: tomorrow))
            #expect(
                CendiReminderVoice.routine(nextStep: "Walk", remaining: 2, streak: 1, on: today)
                    != CendiReminderVoice.routine(nextStep: "Walk", remaining: 2, streak: 1, on: tomorrow)
            )
        }
    }

    @Test func routineCopyNamesTheRealNextStep() {
        for day in 1...3 {
            let copy = CendiReminderVoice.routine(nextStep: "Evening skin care", remaining: 2, streak: 0, on: date(day, hour: 9))
            #expect("\(copy.title) \(copy.body)".contains("Evening skin care"))
        }
    }

    @Test func finishedDayIsMentionedOnlyWhenTrue() {
        let finished = CendiReminderVoice.dailyNudge(
            streak: 3, freezesUsed: 0, freezesLeft: 0, hadStreak: true,
            kickstartDay: 4, kickstartGoal: 9, finishedYesterday: true, on: date(2, hour: 9)
        )
        let notFinished = CendiReminderVoice.dailyNudge(
            streak: 3, freezesUsed: 0, freezesLeft: 0, hadStreak: true,
            kickstartDay: 4, kickstartGoal: 9, finishedYesterday: false, on: date(2, hour: 9)
        )
        #expect(!notFinished.body.contains("Yesterday"))
        #expect(finished.title == "Day 4 of 9")
    }
}

import Foundation
import Testing

@testable import AIscend

/// Resume a skin care session mid-way, the saved history and backup merge, and the
/// AM / PM reminder plans that follow the retinoid night plan.
@MainActor
struct SkinCareSessionTests {
    private let now = Date(timeIntervalSince1970: 1_793_000_000)

    private func step(_ id: String = "fallback-am-cleanse", phases: [SkinCareStepTimerPlan.Phase]) -> SkinCareSessionStep {
        SkinCareSessionStep(
            id: id, title: "Gentle cleanse", detail: "", symbol: "drop.fill", timeLabel: nil, isComplete: false,
            guide: SkinCareStepGuide(
                amount: nil, why: "", focusID: nil, howTo: [],
                timer: SkinCareStepTimerPlan(productName: "Gentle cleanse", phases: phases),
                isOptional: false
            )
        )
    }

    private let cleansePhases: [SkinCareStepTimerPlan.Phase] = [
        .init(kind: .massage, seconds: 60, instruction: "Circles"),
        .init(kind: .washOff, seconds: 20, instruction: "Rinse")
    ]

    // MARK: Resume

    @Test func pausedTimerResumesAtTheSamePhaseAndSeconds() {
        let saved = SkinCareSessionProgress(
            dayKey: HydrationDayKey.value(for: now), startedAt: now.addingTimeInterval(-300),
            stepID: "fallback-am-cleanse", phaseIndex: 1, remaining: 12, phaseEndDate: nil, hasStarted: true
        )
        let timer = SkinCareSessionTimer()
        timer.load(step: step(phases: cleansePhases))
        timer.restore(saved, now: now)

        #expect(timer.phaseIndex == 1)
        #expect(timer.remaining == 12)
        #expect(timer.hasStarted)
        #expect(!timer.isRunning)
        #expect(timer.progress(stepID: "fallback-am-cleanse", startedAt: saved.startedAt, now: now) == saved)
    }

    @Test func runningTimerKeepsCountingWhileTheAppWasClosed() {
        let saved = SkinCareSessionProgress(
            dayKey: HydrationDayKey.value(for: now), startedAt: now.addingTimeInterval(-120),
            stepID: "fallback-am-cleanse", phaseIndex: 0, remaining: 50,
            phaseEndDate: now.addingTimeInterval(25), hasStarted: true
        )
        let timer = SkinCareSessionTimer()
        timer.load(step: step(phases: cleansePhases))
        timer.restore(saved, now: now)

        #expect(timer.isRunning)
        #expect(timer.remaining == 25)
        timer.stop()
    }

    @Test func savedProgressForAnotherStepIsIgnored() {
        let saved = SkinCareSessionProgress(
            dayKey: HydrationDayKey.value(for: now), startedAt: now,
            stepID: "fallback-am-spf", phaseIndex: 1, remaining: 5, phaseEndDate: nil, hasStarted: true
        )
        let timer = SkinCareSessionTimer()
        timer.load(step: step(phases: cleansePhases))
        timer.restore(saved, now: now)

        #expect(timer.phaseIndex == 0)
        #expect(timer.remaining == 60)
        #expect(!timer.hasStarted)
    }

    @Test func onlyTodaysSessionIsResumable() throws {
        var saved = SkinCareSessionSaved()
        saved.progress["morning"] = SkinCareSessionProgress(
            dayKey: HydrationDayKey.value(for: now), startedAt: now,
            stepID: "a", phaseIndex: 0, remaining: 10, phaseEndDate: nil, hasStarted: true
        )
        #expect(SkinCareSessionStore.resumable(.morning, in: saved, now: now) != nil)
        #expect(SkinCareSessionStore.resumable(.evening, in: saved, now: now) == nil)
        #expect(SkinCareSessionStore.resumable(.morning, in: saved, now: now.addingTimeInterval(2 * 86_400)) == nil)
    }

    @Test func finishingRecordsHistoryAndClearsTheResumePoint() {
        var saved = SkinCareSessionSaved()
        saved.progress["evening"] = SkinCareSessionProgress(
            dayKey: HydrationDayKey.value(for: now), startedAt: now, stepID: "a",
            phaseIndex: 0, remaining: 10, phaseEndDate: nil, hasStarted: true
        )
        SkinCareSessionStore.recordFinish(.evening, stepsDone: 4, stepCount: 5, startedAt: now.addingTimeInterval(-420), in: &saved, now: now)
        // A second run the same evening replaces the first.
        SkinCareSessionStore.recordFinish(.evening, stepsDone: 5, stepCount: 5, startedAt: now.addingTimeInterval(-300), in: &saved, now: now.addingTimeInterval(60))

        #expect(saved.progress["evening"] == nil)
        #expect(saved.history.count == 1)
        #expect(saved.history.first?.stepsDone == 5)
        #expect(saved.history.first?.seconds == 360)
        #expect(SkinCareSessionStore.countThisWeek(.evening, in: saved, now: now) == 1)
        #expect(SkinCareSessionStore.countThisWeek(.morning, in: saved, now: now) == 0)
    }

    @Test func backupMergeKeepsBothPhonesHistoryAndThisPhonesProductNames() throws {
        let phoneA = UserDefaults(suiteName: "SkinCareSessionTests.\(UUID().uuidString)")!
        let phoneB = UserDefaults(suiteName: "SkinCareSessionTests.\(UUID().uuidString)")!
        var a = SkinCareSessionSaved(productNames: ["fallback-am-spf": "Anthelios", "fallback-pm-repair": "CeraVe PM"])
        SkinCareSessionStore.recordFinish(.morning, stepsDone: 3, stepCount: 3, startedAt: now.addingTimeInterval(-600), in: &a, now: now)
        var b = SkinCareSessionSaved(productNames: ["fallback-am-spf": "Heliocare"])
        SkinCareSessionStore.recordFinish(.evening, stepsDone: 4, stepCount: 4, startedAt: now.addingTimeInterval(-600), in: &b, now: now)
        SkinCareSessionStore.save(a, namespace: "u", defaults: phoneA)
        SkinCareSessionStore.save(b, namespace: "u", defaults: phoneB)

        let backup = try #require(phoneA.data(forKey: SkinCareSessionStore.storageKey("u")))
        #expect(AccountBackup.applyRemote(backup, kind: .skinCareSessions, namespace: "u", defaults: phoneB) != nil)
        let merged = SkinCareSessionStore.load(namespace: "u", defaults: phoneB)

        #expect(Set(merged.history.map(\.period)) == ["morning", "evening"])
        #expect(merged.productNames["fallback-am-spf"] == "Heliocare")
        #expect(merged.productNames["fallback-pm-repair"] == "CeraVe PM")
    }

    @Test func productNamesAreTrimmedAndCapped() {
        #expect(SkinCareSessionStore.cleanProductName("   ") == nil)
        #expect(SkinCareSessionStore.cleanProductName("  CeraVe  ") == "CeraVe")
        #expect(SkinCareSessionStore.cleanProductName(String(repeating: "x", count: 100))?.count == SkinCareSessionStore.maxProductName)
    }

    // MARK: Reminders

    @Test func remindersAreOffByDefault() {
        #expect(SkinCareReminderScheduler.plans(SkinCareReminderPreferences(), nightPlan: nil).isEmpty)
    }

    @Test func morningAndPlainEveningAreOneDailyReminderEach() {
        let preferences = SkinCareReminderPreferences(morningEnabled: true, morningMinutes: 7 * 60, eveningEnabled: true, eveningMinutes: 22 * 60)
        let plans = SkinCareReminderScheduler.plans(preferences, nightPlan: nil)

        #expect(plans.map(\.identifier) == ["aiscend.skincare.am.daily", "aiscend.skincare.pm.daily"])
        #expect(plans.allSatisfy { $0.weekday == nil })
        #expect(plans.map(\.minutes) == [420, 1320])
    }

    @Test func eveningRemindersFollowTheRetinoidNightPlan() throws {
        // Mon, Wed, Fri retinol; the rest are recovery nights.
        let nightPlan = SkinCareNightPlan(activeByWeekday: [2: "retinol", 4: "retinol", 6: "retinol"], tonightWeekday: 2)
        let preferences = SkinCareReminderPreferences(eveningEnabled: true, eveningMinutes: 21 * 60 + 30)
        let plans = SkinCareReminderScheduler.plans(preferences, nightPlan: nightPlan)

        #expect(plans.count == 7)
        #expect(plans.allSatisfy { $0.identifier.hasPrefix(SkinCareReminderScheduler.prefix) && $0.period == .evening })
        #expect(Set(plans.compactMap(\.weekday)) == Set(1...7))
        let retinolNights = plans.filter { $0.body.hasPrefix("Retinol night") }.compactMap(\.weekday)
        #expect(Set(retinolNights) == [2, 4, 6])
        let monday = try #require(plans.first { $0.weekday == 2 })
        #expect(monday.body.contains("pea-sized"))
        let sunday = try #require(plans.first { $0.weekday == 1 })
        #expect(sunday.body.hasPrefix("Recovery night"))
    }

    @Test func otherActivesAreNamedOnTheirNights() {
        #expect(SkinCareReminderScheduler.eveningBody(.bha).hasPrefix("BHA night"))
        #expect(SkinCareReminderScheduler.eveningBody(.azelaic).hasPrefix("Azelaic acid night"))
        #expect(SkinCareReminderScheduler.eveningBody(.prescribed).contains("as prescribed"))
    }

    // MARK: Plan ring

    @Test func ringArcsFollowThePhaseTimes() throws {
        let plan = SkinCareStepTimerPlan(productName: "x", phases: cleansePhases)
        let segments = SkinCarePlanRing.segments(for: plan)
        #expect(segments.count == 2)
        let first = try #require(segments.first), second = try #require(segments.last)
        // 60 s and 20 s: the first arc is three times the second.
        #expect(abs((first.upperBound - first.lowerBound) / (second.upperBound - second.lowerBound) - 3) < 0.2)
        #expect(first.upperBound < second.lowerBound)
        #expect(SkinCarePlanRing.segments(for: SkinCareStepTimerPlan(productName: "x", phases: [cleansePhases[0]])) == [0...1])
    }
}

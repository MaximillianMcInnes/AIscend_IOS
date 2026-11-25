import Foundation
import Testing

@testable import AIscend

@MainActor
struct TrackingTests {
    private let london = TimeZone(identifier: "Europe/London")!

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = london
        return calendar
    }

    private func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 11, day: day, hour: hour, minute: minute))!
    }

    private func defaults() -> UserDefaults {
        UserDefaults(suiteName: "TrackingTests.\(UUID().uuidString)")!
    }

    // MARK: Tracker layout

    @Test func layoutRoundTripsAndDropsUnknownTrackers() {
        #expect(TrackerLayout(stored: "") == .default)
        let layout = TrackerLayout(stored: "gym,water,teleport,water")
        #expect(layout.visible == [.water])
        #expect(TrackerLayout(stored: layout.stored) == layout)
    }

    @Test func hidingEverythingIsRememberedAndNotResetToDefault() {
        var layout = TrackerLayout.default
        for kind in TrackerKind.allCases { layout.setVisible(kind, false) }
        #expect(layout.visible.isEmpty)
        #expect(TrackerLayout(stored: layout.stored).visible.isEmpty)
        #expect(layout.hidden == TrackerKind.available)
    }

    @Test func reorderingMovesATracker() {
        var layout = TrackerLayout(visible: [.water, .supplements, .steps])
        layout.move(fromOffsets: IndexSet(integer: 2), toOffset: 0)
        #expect(layout.visible == [.steps, .water, .supplements])
    }

    @Test func gymIsNeverShownOrOffered() {
        #expect(!TrackerLayout.default.visible.contains(.gym))
        #expect(!TrackerLayout.default.hidden.contains(.gym))
        let allTrackers = TrackerLayout(visible: TrackerKind.allCases)
        #expect(!allTrackers.visible.contains(.gym))
        #expect(!allTrackers.hidden.contains(.gym))
        let storedGym = TrackerLayout(stored: "gym")
        #expect(storedGym.visible.isEmpty)
        #expect(!storedGym.visible.contains(.gym))
        #expect(!storedGym.hidden.contains(.gym))
    }

    @Test func defaultShowsWaterAndSupplementsOnly() {
        let layout = TrackerLayout(stored: "")
        #expect(layout.visible == [.water, .supplements])
        #expect(layout.hidden == [.electrolytes, .calories, .steps])
    }

    // MARK: Consistency and milestones

    @Test func weeklyLoggingCountsOnlyDaysWithRecords() {
        let keys = TrackingConsistency.dayKeys(days: 7, now: date(4, 12), calendar: calendar)
        #expect(keys.count == 7)
        #expect(keys.last == "2026-11-04")
        #expect(keys.first == "2026-10-29")
        #expect(TrackingConsistency.loggedDays(in: keys, loggedKeys: ["2026-11-04", "2026-11-01", "2026-10-01"]) == 2)
    }

    @Test func milestonesComeFromRecordedCountsOnly() {
        let input = TrackingMilestoneInput(sleepNightsLogged: 7, waterTargetDays: 0, supplementDaysLogged: 3, routineActions: 30)
        let ids = TrackingMilestones.reached(input).map(\.id)
        #expect(ids.contains("sleep.7"))
        #expect(ids.contains("routine.25"))
        #expect(!ids.contains { $0.hasPrefix("water") })
        #expect(!ids.contains { $0.hasPrefix("supplements") })
        let upcoming = TrackingMilestones.upcoming(input)
        #expect(upcoming.contains { $0.milestone.id == "supplements.7" && $0.current == 3 })
    }

    @Test func aReturningUserGetsOneCelebrationNotAStack() {
        let reached = TrackingMilestones.reached(TrackingMilestoneInput(sleepNightsLogged: 40, routineActions: 120))
        let first = TrackingMilestones.toCelebrate(reached: reached, celebrated: [])
        #expect(first?.threshold == 100)
        #expect(TrackingMilestones.toCelebrate(reached: reached, celebrated: Set(reached.map(\.id))) == nil)
    }

    @Test func earnedMilestonesSurviveARaisedTargetOrDeletedLog() {
        // Water target was met on 7 days, then the target went up: only 2 days qualify now.
        let celebrated: Set<String> = ["water.1", "water.7", "routine.1", "bogus.3", "water.9"]
        let earned = TrackingMilestones.earned(TrackingMilestoneInput(waterTargetDays: 2, routineActions: 1), celebrated: celebrated)
        #expect(earned.map(\.id) == ["routine.1", "water.1", "water.7"])
        // Today's progress toward the next one still uses today's count.
        #expect(TrackingMilestones.upcoming(TrackingMilestoneInput(waterTargetDays: 2)).first?.current == 2)
    }

    @Test func milestoneLedgerIsPerAccount() {
        let store = defaults()
        TrackingMilestoneLedger.mark(["sleep.1"], userID: "a", defaults: store)
        #expect(TrackingMilestoneLedger.celebrated(userID: "a", defaults: store) == ["sleep.1"])
        #expect(TrackingMilestoneLedger.celebrated(userID: "b", defaults: store).isEmpty)
    }

    @Test func restartGentlyShowsAfterABreakUntilDoneToday() {
        let now = date(4, 9)
        #expect(RestartGently.shouldOffer(recovery: .gentleReturn(daysAway: 8), isWelcomeBackDay: false, completedDay: "", now: now))
        #expect(RestartGently.shouldOffer(recovery: .active, isWelcomeBackDay: true, completedDay: "", now: now))
        #expect(!RestartGently.shouldOffer(recovery: .active, isWelcomeBackDay: false, completedDay: "", now: now))
        #expect(!RestartGently.shouldOffer(recovery: .gentleReturn(daysAway: 8), isWelcomeBackDay: true, completedDay: PlanDay.key(for: now), now: now))
    }

    @Test func dayKeyParsesToTheSameLocalDay() {
        let parsed = TrackingDayKey.date(from: "2026-03-29", calendar: calendar)
        #expect(parsed.map { PlanDay.key(for: $0, calendar: calendar) } == "2026-03-29")
        #expect(TrackingDayKey.date(from: "nonsense") == nil)
    }

    // MARK: Supplements

    private func supplement(times: [Int] = [8 * 60, 20 * 60], weekdays: Set<Int> = []) -> Supplement {
        var supplement = Supplement.new(colorIndex: 0, now: date(1, 8))
        supplement.name = "Vitamin D"
        supplement.servingAmount = 1
        supplement.servingUnit = .softgel
        supplement.schedule = SupplementSchedule(times: times, weekdays: weekdays)
        return supplement
    }

    @Test func savingNeedsANameAndAPositiveAmount() throws {
        let store = SupplementStore(defaults: defaults(), userID: "u")
        var bad = supplement()
        bad.name = "   "
        #expect(throws: SupplementError.missingName) { try store.save(bad) }
        var zero = supplement()
        zero.servingAmount = 0
        #expect(throws: SupplementError.invalidAmount) { try store.save(zero) }
        try store.save(supplement())
        #expect(store.active.count == 1)
    }

    @Test func aSlotCanOnlyBeLoggedOncePerDay() throws {
        let store = SupplementStore(defaults: defaults(), userID: "u")
        let item = supplement()
        try store.save(item)
        let first = store.logSlot(item, minutes: 480, on: date(4, 9), takenAt: date(4, 9), calendar: calendar)
        let again = store.logSlot(item, minutes: 480, on: date(4, 9), takenAt: date(4, 9, 1), calendar: calendar)
        #expect(first.id == again.id)
        #expect(store.logs.count == 1)
        store.logSlot(item, minutes: 1200, on: date(4, 20), takenAt: date(4, 20), calendar: calendar)
        store.logSlot(item, minutes: 480, on: date(5, 9), takenAt: date(5, 9), calendar: calendar)
        #expect(store.logs.count == 3)
    }

    @Test func slotsFollowTheLocalDayAndWeekdays() throws {
        let store = SupplementStore(defaults: defaults(), userID: "u")
        // 4 Nov 2026 is a Wednesday (weekday 4).
        let weekdaysOnly = supplement(times: [480], weekdays: [2, 3, 4, 5, 6])
        let weekend = supplement(times: [600], weekdays: [1, 7])
        try store.save(weekdaysOnly)
        try store.save(weekend)
        #expect(store.slots(on: date(4, 12), calendar: calendar).map(\.supplement.id) == [weekdaysOnly.id])
        // Just before and after midnight are different days.
        store.logSlot(weekdaysOnly, minutes: 480, on: date(4, 23, 59), takenAt: date(4, 23, 59), calendar: calendar)
        #expect(store.slots(on: date(4, 12), calendar: calendar).first?.log != nil)
        #expect(store.slots(on: date(5, 0, 1), calendar: calendar).first?.log == nil)
    }

    @Test func archivingHidesFromTodayButKeepsHistory() throws {
        let store = SupplementStore(defaults: defaults(), userID: "u")
        let item = supplement()
        try store.save(item)
        store.logSlot(item, minutes: 480, on: date(4, 9), takenAt: date(4, 9), calendar: calendar)
        store.setArchived(item.id, true)
        #expect(store.slots(on: date(4, 12), calendar: calendar).isEmpty)
        #expect(store.logs.count == 1)
        #expect(store.archived.first?.remindersEnabled == false)
        store.setArchived(item.id, false)
        #expect(store.active.count == 1)
    }

    @Test func correctingALogValidatesAndKeepsTheSlotDay() throws {
        let store = SupplementStore(defaults: defaults(), userID: "u")
        let item = supplement()
        try store.save(item)
        let log = store.logSlot(item, minutes: 480, on: date(4, 9), takenAt: date(4, 9), calendar: calendar)
        #expect(throws: SupplementError.inFuture) {
            try store.updateLog(log, takenAt: date(4, 12), amount: 1, note: nil, now: date(4, 10), calendar: calendar)
        }
        try store.updateLog(log, takenAt: date(5, 0, 30), amount: 2, note: " late ", now: date(5, 1), calendar: calendar)
        let updated = try #require(store.logs.first)
        #expect(updated.dayKey == "2026-11-04")
        #expect(updated.amount == 2)
        #expect(updated.note == "late")
    }

    @Test func undoDoesNotDuplicateARefilledSlot() throws {
        let store = SupplementStore(defaults: defaults(), userID: "u")
        let item = supplement()
        try store.save(item)
        let log = store.logSlot(item, minutes: 480, on: date(4, 9), takenAt: date(4, 9), calendar: calendar)
        store.deleteLog(log)
        store.logSlot(item, minutes: 480, on: date(4, 9), takenAt: date(4, 9, 5), calendar: calendar)
        store.restore(log)
        #expect(store.logs.count == 1)
    }

    @Test func asNeededDoubleTapLogsOnce() throws {
        let store = SupplementStore(defaults: defaults(), userID: "u")
        let item = supplement(times: [])
        try store.save(item)
        store.logUnscheduled(item, takenAt: date(4, 9), calendar: calendar)
        store.logUnscheduled(item, takenAt: date(4, 9).addingTimeInterval(5), calendar: calendar)
        #expect(store.logs.count == 1)
        store.logUnscheduled(item, takenAt: date(4, 15), calendar: calendar)
        #expect(store.logs.count == 2)
        #expect(store.slots(on: date(4, 12), calendar: calendar).isEmpty)
    }

    @Test func supplementsPersistPerAccount() throws {
        let shared = defaults()
        let store = SupplementStore(defaults: shared, userID: "a")
        try store.save(supplement())
        #expect(SupplementStore(defaults: shared, userID: "a").active.count == 1)
        #expect(SupplementStore(defaults: shared, userID: "b").active.isEmpty)
        SupplementStore.clearStoredData(userID: "a", defaults: shared)
        #expect(SupplementStore(defaults: shared, userID: "a").active.isEmpty)
    }

    @Test func remindersOnlyForActiveSupplementsWithTimes() throws {
        var on = supplement(times: [480, 1200])
        on.remindersEnabled = true
        var weekly = supplement(times: [600], weekdays: [2, 4])
        weekly.remindersEnabled = true
        var archived = supplement()
        archived.remindersEnabled = true
        archived.archivedAt = .now
        let plans = SupplementReminderScheduler.plans(for: [on, weekly, archived, supplement()])
        #expect(plans.count == 4)
        #expect(plans.filter { $0.weekday != nil }.map(\.weekday) == [2, 4])
    }

    // MARK: Water

    @Test func cendiStopsPushingOnceTheBottleIsFull() {
        let reached = WaterBottleDialogue.line(creditMl: 2500, targetMl: 2500, justAddedMl: 250, justReachedTarget: true, unit: .ml)
        #expect(reached.mood == .celebrating)
        let after = WaterBottleDialogue.line(creditMl: 2750, targetMl: 2500, justAddedMl: 250, justReachedTarget: false, unit: .ml)
        #expect(after.mood != .celebrating)
        #expect(after.text.contains("no pushing"))
        let wayOver = WaterBottleDialogue.line(creditMl: 4000, targetMl: 2500, justAddedMl: 250, justReachedTarget: false, unit: .ml)
        #expect(wayOver.text.contains("More isn’t better"))
    }

    @Test func targetSourceIsHonest() {
        var profile = HydrationGoalProfile()
        #expect(WaterTargetSource(profile: profile) == .starting)
        profile.weightKg = 70
        #expect(WaterTargetSource(profile: profile) == .bodySize)
        profile.manualTargetMl = 2000
        #expect(WaterTargetSource(profile: profile) == .userSet)
    }

    // MARK: Sleep

    @Test func sleepNextStepAsksForWhatsMissingFirst() {
        let empty = SleepCoach.progress(entries: [], now: date(4, 9), calendar: calendar)
        let noPlan = SleepCoach.nextStep(progress: empty, goalMinutes: 480, preferences: nil, loggedToday: false, now: date(4, 9), calendar: calendar)
        #expect(noPlan.action == .setSchedule)
        let plan = SleepCoachPreferences(wakeMinutes: 420)
        let morning = SleepCoach.nextStep(progress: empty, goalMinutes: 480, preferences: plan, loggedToday: false, now: date(4, 9), calendar: calendar)
        #expect(morning.action == .logNight)
        let evening = SleepCoach.nextStep(progress: empty, goalMinutes: 480, preferences: plan, loggedToday: true, now: date(4, 20), calendar: calendar)
        #expect(evening.action == .logNight)
        #expect(evening.text.localizedCaseInsensitiveContains("three more mornings"))
    }

    @Test func sleepStoresInTheSameAccountStayInSync() async throws {
        let shared = defaults()
        let card = SleepLogStore(defaults: shared, userID: "u")
        let coach = SleepLogStore(defaults: shared, userID: "u")
        let other = SleepLogStore(defaults: shared, userID: "someone-else")
        let wake = Date().addingTimeInterval(-3600)
        try coach.logNight(bedtime: wake.addingTimeInterval(-8 * 3600), wakeTime: wake)
        try await Task.sleep(for: .milliseconds(100))
        #expect(card.entries.count == 1)
        #expect(other.entries.isEmpty)
    }
}

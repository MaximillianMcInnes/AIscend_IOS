import Foundation
import Testing

@testable import AIscend

/// Apple Health import, bedtime consistency, morning/weekly reminder ids and backup of the
/// sleep tracking additions (2026-12-01).
@MainActor
struct SleepTrackingTests {
    private let london = TimeZone(identifier: "Europe/London")!

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = london
        return calendar
    }

    /// Wednesday 2026-11-04 12:00 London.
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 11, day: 4, hour: 12))!
    }

    private func at(daysAgo: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        let day = calendar.date(byAdding: .day, value: -daysAgo, to: now)!
        return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day)!
    }

    private func night(daysAgo: Int, bed: (Int, Int), wake: (Int, Int), quality: Int? = nil) -> SleepLogEntry {
        let resolved = SleepLogStore.resolveNight(
            bedHour: bed.0, bedMinute: bed.1, wakeHour: wake.0, wakeMinute: wake.1,
            wakeDay: calendar.date(byAdding: .day, value: -daysAgo, to: now)!, timeZone: london
        )!
        return SleepLogEntry(
            id: UUID().uuidString, bedtime: resolved.bedtime, wakeTime: resolved.wakeTime,
            timeZoneIdentifier: london.identifier, source: .manualEstimate, createdAt: now, quality: quality
        )
    }

    private func healthNight(daysAgo: Int, asleepHours: Double, blocks: [DateInterval] = []) -> HealthSleepNight {
        HealthSleepNight(
            wakeDay: calendar.startOfDay(for: calendar.date(byAdding: .day, value: -daysAgo, to: now)!),
            asleepSeconds: asleepHours * 3600,
            inBedOrAsleep: blocks
        )
    }

    // MARK: Import merge

    @Test func chartJoinsLogsAndHealthByMorningWithoutMixingThem() {
        let entries = [
            night(daysAgo: 0, bed: (23, 0), wake: (7, 0), quality: 4),
            night(daysAgo: 2, bed: (0, 30), wake: (7, 0)),
            night(daysAgo: 20, bed: (23, 0), wake: (7, 0))
        ]
        let health = [
            healthNight(daysAgo: 0, asleepHours: 7.25),
            healthNight(daysAgo: 1, asleepHours: 6),
            healthNight(daysAgo: 3, asleepHours: 0)
        ]
        let nights = SleepCoach.chartNights(entries: entries, health: health, now: now, calendar: calendar)
        #expect(nights.count == SleepCoach.windowDays)
        #expect(nights.last?.id == "2026-11-04")
        #expect(nights.first?.id == "2026-10-22")

        let today = nights[13], yesterday = nights[12], twoAgo = nights[11], threeAgo = nights[10]
        #expect(today.inBedMinutes == 480 && today.measuredMinutes == 435 && today.quality == 4)
        #expect(yesterday.inBedMinutes == nil && yesterday.measuredMinutes == 360)
        #expect(twoAgo.inBedMinutes == 390 && twoAgo.measuredMinutes == nil)
        // A night with no recorded sleep is a gap, not zero.
        #expect(threeAgo.inBedMinutes == nil && threeAgo.measuredMinutes == nil)
        // The 20-day-old log is outside the window.
        #expect(nights.compactMap(\.inBedMinutes).count == 2)
    }

    @Test func prefillUsesTheMainBlockSoANapDoesNotMoveWakeTime() throws {
        let health = [healthNight(daysAgo: 0, asleepHours: 7, blocks: [
            DateInterval(start: at(daysAgo: 1, 22, 50), end: at(daysAgo: 0, 2, 0)),
            // 40-minute wake-up in the night: joined into the same block.
            DateInterval(start: at(daysAgo: 0, 2, 40), end: at(daysAgo: 0, 6, 55)),
            // Late-morning nap, still before `now`.
            DateInterval(start: at(daysAgo: 0, 10, 0), end: at(daysAgo: 0, 10, 40))
        ])]
        let prefill = try #require(SleepCoach.healthPrefill(from: health, now: now, calendar: calendar))
        #expect(prefill.start == at(daysAgo: 1, 22, 50))
        #expect(prefill.end == at(daysAgo: 0, 6, 55))
    }

    @Test func prefillNeedsLastNightAndAPlausibleLength() {
        let short = [healthNight(daysAgo: 0, asleepHours: 1, blocks: [DateInterval(start: at(daysAgo: 0, 5), end: at(daysAgo: 0, 6, 30))])]
        #expect(SleepCoach.healthPrefill(from: short, now: now, calendar: calendar) == nil)

        let yesterdayOnly = [healthNight(daysAgo: 1, asleepHours: 8, blocks: [DateInterval(start: at(daysAgo: 2, 23), end: at(daysAgo: 1, 7))])]
        #expect(SleepCoach.healthPrefill(from: yesterdayOnly, now: now, calendar: calendar) == nil)
        #expect(SleepCoach.healthPrefill(from: [], now: now, calendar: calendar) == nil)
    }

    // MARK: Bedtime consistency

    @Test func bedtimeConsistencyWaitsForFiveNightsAndHandlesMidnight() throws {
        let four = (0..<4).map { night(daysAgo: $0, bed: (23, 0), wake: (7, 0)) }
        #expect(SleepCoach.bedtimeConsistency(four) == nil)

        // Bedtimes 22:30, 23:00, 23:10, 23:30, 00:30 → relative -90, -60, -50, -30, +30.
        let five = [
            night(daysAgo: 0, bed: (22, 30), wake: (7, 0)),
            night(daysAgo: 1, bed: (23, 0), wake: (7, 0)),
            night(daysAgo: 2, bed: (23, 10), wake: (7, 0)),
            night(daysAgo: 3, bed: (23, 30), wake: (7, 0)),
            night(daysAgo: 4, bed: (0, 30), wake: (7, 0))
        ]
        let result = try #require(SleepCoach.bedtimeConsistency(five))
        #expect(result.typicalBedMinutes == -50)
        // |−40| + |−10| + 0 + 20 + 80 = 150 / 5 = 30.
        #expect(result.typicalDeviationMinutes == 30)
        #expect(result.nights == 5)

        // An even count takes the mean of the middle two.
        let six = five + [night(daysAgo: 5, bed: (23, 20), wake: (7, 0))]
        #expect(SleepCoach.bedtimeConsistency(six)?.typicalBedMinutes == -45)
    }

    @Test func bedtimeInsightIsAnObservationAndOnlySuggestsWhenSpread() {
        let steady = (0..<5).map { night(daysAgo: $0, bed: (23, $0 * 5), wake: (7, 0)) }
        let steadyInsight = SleepCoach.insights(
            progress: SleepCoach.progress(entries: steady, now: now, calendar: calendar),
            goalMinutes: 480, preferences: nil
        ).first { $0.kind == .bedtime }
        #expect(steadyInsight?.observation.contains("usually got into bed around") == true)
        #expect(steadyInsight?.suggestion == nil)

        let spread = [(21, 30), (23, 0), (0, 45), (2, 0), (22, 15)].enumerated().map { night(daysAgo: $0.offset, bed: $0.element, wake: (8, 0)) }
        let spreadInsight = SleepCoach.insights(
            progress: SleepCoach.progress(entries: spread, now: now, calendar: calendar),
            goalMinutes: 480, preferences: nil
        ).first { $0.kind == .bedtime }
        #expect(spreadInsight?.suggestion != nil)
        #expect(spreadInsight?.sourceIDs.isEmpty == false)

        let four = Array(steady.prefix(4))
        #expect(!SleepCoach.insights(
            progress: SleepCoach.progress(entries: four, now: now, calendar: calendar),
            goalMinutes: 480, preferences: nil
        ).contains { $0.kind == .bedtime })
    }

    // MARK: Schedule ids

    @Test func morningPromptsSkipLoggedAndPastMorningsWithStableIds() throws {
        var preferences = SleepCoachPreferences(wakeMinutes: 7 * 60)
        preferences.morningLogReminderEnabled = true
        let earlyMorning = at(daysAgo: 0, 6, 0)

        let all = SleepReminderScheduler.plans(preferences: preferences, goalMinutes: 480, now: earlyMorning, calendar: calendar)
        #expect(all.count == 7)
        #expect(Set(all.map(\.identifier)).count == 7)
        #expect(Set(all.map(\.identifier)).isSubset(of: Set(SleepReminderScheduler.allIdentifiers)))
        let first = try #require(all.first)
        #expect(first.identifier == SleepReminderScheduler.morningIdentifier(weekday: 4))
        #expect(first.fireDate == at(daysAgo: 0, 7, 30))

        // Logged this morning: today's prompt is dropped, the rest stay.
        let logged = SleepReminderScheduler.plans(
            preferences: preferences, goalMinutes: 480, loggedMornings: ["2026-11-04"], now: earlyMorning, calendar: calendar
        )
        #expect(logged.count == 6)
        #expect(!logged.contains { $0.identifier == SleepReminderScheduler.morningIdentifier(weekday: 4) })

        // At noon today's 07:30 has passed.
        #expect(SleepReminderScheduler.plans(preferences: preferences, goalMinutes: 480, now: now, calendar: calendar).count == 6)
    }

    @Test func morningPromptFollowsFreeDayWakeTime() {
        var preferences = SleepCoachPreferences(wakeMinutes: 7 * 60)
        preferences.freeDayWakeMinutes = 9 * 60
        preferences.morningLogReminderEnabled = true
        let plans = SleepReminderScheduler.plans(preferences: preferences, goalMinutes: 480, now: now, calendar: calendar)
        #expect(plans.first { $0.weekday == 7 }?.minutesOfDay == 9 * 60 + 30)
        #expect(plans.first { $0.weekday == 5 }?.minutesOfDay == 7 * 60 + 30)
    }

    @Test func weeklyRecapIsOneRepeatingSundayReminder() {
        var preferences = SleepCoachPreferences(wakeMinutes: 7 * 60)
        preferences.weeklyRecapEnabled = true
        let plans = SleepReminderScheduler.plans(preferences: preferences, goalMinutes: 480, now: now, calendar: calendar)
        #expect(plans.count == 1)
        #expect(plans.first?.kind == .weeklyRecap)
        #expect(plans.first?.weekday == 1)
        #expect(plans.first?.minutesOfDay == 18 * 60)
        #expect(plans.first?.fireDate == nil)
        #expect(SleepReminderScheduler.allIdentifiers.contains(plans.first?.identifier ?? ""))
    }

    @Test func newRemindersStayOffByDefault() {
        let preferences = SleepCoachPreferences(wakeMinutes: 7 * 60)
        #expect(!preferences.anyReminderEnabled)
        #expect(SleepReminderScheduler.plans(preferences: preferences, goalMinutes: 480, now: now, calendar: calendar).isEmpty)
    }

    // MARK: Saving

    @Test func qualityNotesAndReminderChoicesSurviveBackupRestore() throws {
        let uid = "sleep-tracking-backup"
        let oldPhone = UserDefaults(suiteName: "SleepTrackingTests.\(UUID().uuidString)")!
        let old = SleepLogStore(defaults: oldPhone, userID: uid)
        let entry = night(daysAgo: 1, bed: (23, 15), wake: (7, 0))
        try old.logNight(bedtime: entry.bedtime, wakeTime: entry.wakeTime, quality: 2, note: "noisy street", timeZone: london, now: now)
        var coach = SleepCoachPreferences(wakeMinutes: 420)
        coach.morningLogReminderEnabled = true
        coach.weeklyRecapEnabled = true
        old.saveCoach(coach)
        let backup = try #require(oldPhone.data(forKey: SleepLogStore.storageKey(uid)))

        let newPhone = UserDefaults(suiteName: "SleepTrackingTests.\(UUID().uuidString)")!
        #expect(AccountBackup.applyRemote(backup, kind: .sleepLog, namespace: uid, defaults: newPhone) != nil)
        let restored = SleepLogStore(defaults: newPhone, userID: uid)
        #expect(restored.entries.first?.quality == 2)
        #expect(restored.entries.first?.note == "noisy street")
        #expect(restored.coach?.morningLogReminderEnabled == true)
        #expect(restored.coach?.weeklyRecapEnabled == true)
    }

    @Test func scheduleSavedBeforeNewRemindersStillLoads() throws {
        let legacy = """
        {"schemaVersion":1,"goalMinutes":450,"entries":[{"id":"a","bedtime":"2026-11-03T23:00:00Z","wakeTime":"2026-11-04T07:00:00Z","timeZoneIdentifier":"Europe/London","source":"manualEstimate","createdAt":"2026-11-04T07:05:00Z","quality":3,"note":"ok"}],"coach":{"wakeMinutes":390,"freeWeekdays":[1,7],"windDownMinutes":30,"windDownReminderEnabled":true,"bedtimeReminderEnabled":false}}
        """
        let defaults = UserDefaults(suiteName: "SleepTrackingTests.\(UUID().uuidString)")!
        defaults.set(Data(legacy.utf8), forKey: SleepLogStore.storageKey(HydrationDayKey.namespace(for: "legacy")))
        let store = SleepLogStore(defaults: defaults, userID: "legacy")
        #expect(store.coach?.wakeMinutes == 390)
        #expect(store.coach?.windDownMinutes == 30)
        #expect(store.coach?.windDownReminderEnabled == true)
        #expect(store.coach?.morningLogReminderEnabled == false)
        #expect(store.entries.first?.note == "ok")
        #expect(store.goalMinutes == 450)
    }
}

import Foundation
import Testing

@testable import AIscend

@MainActor
struct SleepCoachTests {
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

    private func night(daysAgo: Int, bed: (Int, Int), wake: (Int, Int), quality: Int? = nil) -> SleepLogEntry {
        let wakeDay = calendar.date(byAdding: .day, value: -daysAgo, to: now)!
        let resolved = SleepLogStore.resolveNight(
            bedHour: bed.0, bedMinute: bed.1, wakeHour: wake.0, wakeMinute: wake.1,
            wakeDay: wakeDay, timeZone: london
        )!
        return SleepLogEntry(
            id: UUID().uuidString, bedtime: resolved.bedtime, wakeTime: resolved.wakeTime,
            timeZoneIdentifier: london.identifier, source: .manualEstimate, createdAt: now, quality: quality
        )
    }

    private func store() -> SleepLogStore {
        let defaults = UserDefaults(suiteName: "SleepCoachTests.\(UUID().uuidString)")!
        return SleepLogStore(defaults: defaults, userID: "tester")
    }

    @Test func overnightRangeResolvesToThePreviousEvening() {
        let entry = night(daysAgo: 0, bed: (23, 30), wake: (7, 0))
        #expect(entry.timeInBedMinutes == 450)
        #expect(entry.bedMinutesRelativeToWakeDay == -30)
    }

    @Test func fewNightsGiveNoInsightsAndExplainWhy() {
        let progress = SleepCoach.progress(entries: [night(daysAgo: 0, bed: (1, 0), wake: (6, 0))], now: now, calendar: calendar)
        #expect(SleepCoach.insights(progress: progress, goalMinutes: 480, preferences: nil).isEmpty)
        #expect(SleepCoach.dataNeed(for: progress)?.contains("1 of 3") == true)
    }

    @Test func missingNightsAreGapsNotZeroes() {
        // Three logged nights spread over a week: the average uses only those three.
        let entries = [0, 3, 6].map { night(daysAgo: $0, bed: (23, 0), wake: (7, 0)) }
        let progress = SleepCoach.progress(entries: entries, now: now, calendar: calendar)
        #expect(progress.loggedCount == 3)
        #expect(progress.averageInBedMinutes == 480)
        let duration = SleepCoach.insights(progress: progress, goalMinutes: 480, preferences: nil).first { $0.kind == .duration }
        #expect(duration?.observation.contains("close to your") == true)
    }

    @Test func shortNightsAreDescribedAsTimeInBedAndCiteSources() {
        let entries = (0..<4).map { night(daysAgo: $0, bed: (0, 30), wake: (6, 30)) }
        let progress = SleepCoach.progress(entries: entries, now: now, calendar: calendar)
        let duration = SleepCoach.insights(progress: progress, goalMinutes: 480, preferences: nil).first { $0.kind == .duration }
        #expect(duration?.observation.contains("6h in bed") == true)
        #expect(duration?.observation.contains("2h under") == true)
        #expect(duration?.sourceIDs.isEmpty == false)
        for id in duration?.sourceIDs ?? [] {
            #expect(SleepAdviceSource.all.contains { $0.id == id })
        }
    }

    @Test func wakeSpreadNeedsFiveNights() {
        let four = [(7, 0), (9, 30), (7, 0), (9, 30)].enumerated().map { night(daysAgo: $0.offset, bed: (23, 0), wake: $0.element) }
        let fourProgress = SleepCoach.progress(entries: four, now: now, calendar: calendar)
        #expect(!SleepCoach.insights(progress: fourProgress, goalMinutes: 480, preferences: nil).contains { $0.kind == .consistency })

        let five = four + [night(daysAgo: 4, bed: (23, 0), wake: (7, 0))]
        let fiveProgress = SleepCoach.progress(entries: five, now: now, calendar: calendar)
        let consistency = SleepCoach.insights(progress: fiveProgress, goalMinutes: 480, preferences: nil).first { $0.kind == .consistency }
        #expect(consistency?.observation.contains("2h 30m") == true)
    }

    @Test func qualityLinkOnlyWithAClearDifference() {
        let similar = (0..<6).map { night(daysAgo: $0, bed: $0 % 2 == 0 ? (23, 0) : (1, 0), wake: (7, 0), quality: 3) }
        let similarProgress = SleepCoach.progress(entries: similar, now: now, calendar: calendar)
        #expect(!SleepCoach.insights(progress: similarProgress, goalMinutes: 480, preferences: nil).contains { $0.kind == .qualityAndTime })

        let different = (0..<6).map { night(daysAgo: $0, bed: $0 % 2 == 0 ? (23, 0) : (1, 0), wake: (7, 0), quality: $0 % 2 == 0 ? 5 : 2) }
        let differentProgress = SleepCoach.progress(entries: different, now: now, calendar: calendar)
        let link = SleepCoach.insights(progress: differentProgress, goalMinutes: 480, preferences: nil).first { $0.kind == .qualityAndTime }
        #expect(link?.possibleReason?.contains("can’t show cause") == true)
    }

    @Test func unratedNightsNeverCountAsRough() {
        let entries = (0..<7).map { night(daysAgo: $0, bed: (23, 0), wake: (7, 0)) }
        let progress = SleepCoach.progress(entries: entries, now: now, calendar: calendar)
        #expect(progress.ratedCount == 0)
        #expect(!SleepCoach.insights(progress: progress, goalMinutes: 480, preferences: nil).contains { $0.kind == .roughStretch })
    }

    @Test func freeDaysShiftTheSuggestedBedtimeTheNightBefore() {
        var preferences = SleepCoachPreferences(wakeMinutes: 7 * 60)
        preferences.freeDayWakeMinutes = 9 * 60
        // Friday (6) evening → Saturday free day; Sunday (1) evening → Monday workday.
        #expect(preferences.bedMinutes(eveningOf: 6, goalMinutes: 480) == 60)
        #expect(preferences.bedMinutes(eveningOf: 1, goalMinutes: 480) == 23 * 60)
        #expect(preferences.windDownMinutes(eveningOf: 1, goalMinutes: 480) == 23 * 60 - 45)
    }

    @Test func remindersAreOffUntilOptedInAndCollapseToDailyWhenUniform() {
        var preferences = SleepCoachPreferences(wakeMinutes: 7 * 60)
        #expect(SleepReminderScheduler.plans(preferences: preferences, goalMinutes: 480).isEmpty)

        preferences.windDownReminderEnabled = true
        let daily = SleepReminderScheduler.plans(preferences: preferences, goalMinutes: 480)
        #expect(daily.count == 1)
        #expect(daily.first?.weekday == nil)
        #expect(daily.first?.minutesOfDay == 23 * 60 - 45)

        preferences.freeDayWakeMinutes = 9 * 60
        let weekly = SleepReminderScheduler.plans(preferences: preferences, goalMinutes: 480)
        #expect(weekly.count == 7)
        // Friday evening's wind-down for a 9:00 Saturday is 00:15, which fires on Saturday.
        let friday = weekly.first { $0.identifier.hasSuffix(".6") }
        #expect(friday?.minutesOfDay == 15)
        #expect(friday?.weekday == 7)
        #expect(Set(weekly.map(\.identifier)).isSubset(of: Set(SleepReminderScheduler.allIdentifiers)))
    }

    @Test func storeKeepsQualityAndNotesAndEditsInPlace() throws {
        let store = store()
        let entry = night(daysAgo: 0, bed: (23, 0), wake: (7, 0))
        let saved = try store.logNight(bedtime: entry.bedtime, wakeTime: entry.wakeTime, quality: 9, note: "  late coffee  ", timeZone: london, now: now)
        #expect(saved.quality == 5)
        #expect(saved.note == "late coffee")

        try store.update(saved, bedtime: entry.bedtime.addingTimeInterval(-1800), wakeTime: entry.wakeTime, quality: nil, note: nil, now: now)
        #expect(store.entries.count == 1)
        #expect(store.entries.first?.timeInBedMinutes == 510)
        #expect(store.entries.first?.quality == nil)
        #expect(store.entries.first?.editedAt != nil)
    }

    @Test func storeRejectsImpossibleNights() {
        let store = store()
        let entry = night(daysAgo: 0, bed: (23, 0), wake: (7, 0))
        #expect(throws: SleepLogError.wakeBeforeBed) {
            try store.logNight(bedtime: entry.wakeTime, wakeTime: entry.bedtime, now: now)
        }
        #expect(throws: SleepLogError.inFuture) {
            try store.logNight(bedtime: now.addingTimeInterval(3600), wakeTime: now.addingTimeInterval(7200), now: now)
        }
    }

    @Test func entriesSavedBeforeQualityExistedStillDecode() throws {
        let legacy = """
        {"id":"a","bedtime":"2026-11-03T23:00:00Z","wakeTime":"2026-11-04T07:00:00Z","timeZoneIdentifier":"Europe/London","source":"manualEstimate","createdAt":"2026-11-04T07:05:00Z"}
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let entry = try decoder.decode(SleepLogEntry.self, from: Data(legacy.utf8))
        #expect(entry.quality == nil)
        #expect(entry.note == nil)
        #expect(entry.timeInBedMinutes == 480)
    }

    @Test func coachSettingsPersistAndDeleteAllClearsThem() {
        let defaults = UserDefaults(suiteName: "SleepCoachTests.\(UUID().uuidString)")!
        let first = SleepLogStore(defaults: defaults, userID: "tester")
        first.saveCoach(SleepCoachPreferences(wakeMinutes: 6 * 60 + 30, windDownReminderEnabled: true))
        let reloaded = SleepLogStore(defaults: defaults, userID: "tester")
        #expect(reloaded.coach?.wakeMinutes == 390)
        #expect(reloaded.coach?.windDownReminderEnabled == true)
        reloaded.deleteAll()
        #expect(SleepLogStore(defaults: defaults, userID: "tester").coach == nil)
    }

    @Test func eveningLinesNeverGuilt() {
        let lateNight = calendar.date(bySettingHour: 0, minute: 30, second: 0, of: now)!
        var localCalendar = Calendar(identifier: .gregorian)
        localCalendar.timeZone = london
        let line = SleepCoachDialogue.line(.init(
            now: lateNight, hasSchedule: true, loggedLastNight: nil, loggedCount: 4,
            bedMinutes: 23 * 60, windDownMinutes: 22 * 60 + 15, windDownDone: 0, windDownTotal: 4
        ), calendar: localCalendar)
        #expect(line.mood == .sleepy)
        #expect(line.text.contains("Whenever you’re ready"))

        let windDown = calendar.date(bySettingHour: 22, minute: 30, second: 0, of: now)!
        let windDownLine = SleepCoachDialogue.line(.init(
            now: windDown, hasSchedule: true, loggedLastNight: nil, loggedCount: 4,
            bedMinutes: 23 * 60, windDownMinutes: 22 * 60 + 15, windDownDone: 0, windDownTotal: 4
        ), calendar: localCalendar)
        #expect(windDownLine.text.contains("Wind-down time"))
    }
}

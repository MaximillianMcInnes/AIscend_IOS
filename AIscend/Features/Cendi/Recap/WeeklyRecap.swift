//
//  WeeklyRecap.swift
//  AIscend
//
//  Cendi's Sunday recap of the last 7 days, built only from real app data: days the
//  user showed up, routine days, streak, daily check-in answers, progress photos and
//  scan scores. Nothing is estimated or invented; empty sections are left out.
//

import Foundation

struct WeeklyRecap: Equatable {
    struct CheckInHighlight: Equatable {
        let phrase: String
        let count: Int
        let answered: Int
    }

    /// First scan ever vs the latest one: a longer span than the recap's 7 days.
    struct ScanChange: Equatable {
        let from: Int
        let to: Int
        var fromDate: Date?
        var toDate: Date?
        var delta: Int { to - from }

        /// "3 Oct → 14 Nov", so the score is never read as this week's result.
        var spanText: String? {
            guard let fromDate, let toDate else { return nil }
            let style = Date.FormatStyle().day().month(.abbreviated)
            return "\(fromDate.formatted(style)) → \(toDate.formatted(style))"
        }
    }

    let weekKey: String
    let startDate: Date
    let endDate: Date
    let daysShownUp: Int
    let routineDays: Int
    let currentStreak: Int
    let checkInsAnswered: Int
    let tweaksDone: Int
    let highlight: CheckInHighlight?
    let photosThisWeek: Int
    /// Every progress photo, oldest first, for the timelapse.
    let timelapsePhotos: [(dayKey: String, url: URL)]
    let scanChange: ScanChange?

    var hasActivity: Bool {
        daysShownUp > 0 || photosThisWeek > 0 || checkInsAnswered > 0 || scanChange != nil
    }

    var dateRangeText: String {
        let formatter = DateIntervalFormatter()
        formatter.dateTemplate = "d MMM"
        return formatter.string(from: startDate, to: endDate)
    }

    /// Cendi's closing line, from the strongest real signal this week.
    var closingLine: String {
        if let scanChange, scanChange.delta > 0 {
            return "Your scan score is up \(scanChange.delta) since your first scan."
        }
        if daysShownUp >= 6 {
            return "\(daysShownUp) out of 7 days. That’s real consistency."
        }
        if photosThisWeek >= 3 {
            return "\(photosThisWeek) progress photos this week. Future you will thank you."
        }
        if tweaksDone >= 2 {
            return "You did \(tweaksDone) of my tweaks. I noticed."
        }
        if daysShownUp > 0 {
            return "You showed up \(daysShownUp == 1 ? "once" : "\(daysShownUp) times"). Let’s beat it next week."
        }
        return "New week, clean slate. I’ll be right here."
    }

    static func == (lhs: WeeklyRecap, rhs: WeeklyRecap) -> Bool {
        lhs.weekKey == rhs.weekKey
            && lhs.daysShownUp == rhs.daysShownUp
            && lhs.photosThisWeek == rhs.photosThisWeek
            && lhs.checkInsAnswered == rhs.checkInsAnswered
            && lhs.timelapsePhotos.map(\.dayKey) == rhs.timelapsePhotos.map(\.dayKey)
            && lhs.scanChange == rhs.scanChange
    }
}

@MainActor
enum WeeklyRecapBuilder {
    static func build(
        dailyCheckInStore: DailyCheckInStore,
        dailyPhotoStore: DailyPhotoStore,
        checkInStore: CendiCheckInStore,
        scans: [PersistedScanRecord],
        now: Date = .now,
        calendar: Calendar = .current
    ) -> WeeklyRecap {
        let today = calendar.startOfDay(for: now)
        let start = calendar.date(byAdding: .day, value: -6, to: today) ?? today
        let startKey = AIscendDayKey.string(for: start)

        var photos = dailyPhotoStore.sortedEntries(order: .oldestFirst).compactMap { entry -> (dayKey: String, url: URL)? in
            dailyPhotoStore.imageURL(for: entry).map { (entry.ymd, $0) }
        }
        #if DEBUG
        // Simulator testing: SIMCTL_CHILD_AISCEND_RECAP_PHOTOS_DIR points at a folder of JPEGs
        // that stand in for daily photos, one per day ending today.
        if let folder = ProcessInfo.processInfo.environment["AISCEND_RECAP_PHOTOS_DIR"],
           let files = try? FileManager.default.contentsOfDirectory(atPath: folder) {
            let jpegs = files.filter { $0.lowercased().hasSuffix(".jpg") }.sorted()
            photos = jpegs.enumerated().map { index, file in
                let day = calendar.date(byAdding: .day, value: index - jpegs.count + 1, to: today) ?? today
                return (AIscendDayKey.string(for: day), URL(fileURLWithPath: folder).appendingPathComponent(file))
            }
        }
        #endif

        let answers = checkInStore.records(inLast: 7, now: now, calendar: calendar)
        let highlight = Self.highlight(from: answers)

        return WeeklyRecap(
            weekKey: WeeklyRecapSchedule.weekKey(for: now, calendar: calendar),
            startDate: start,
            endDate: today,
            daysShownUp: dailyCheckInStore.completionCount(days: 7, now: now),
            routineDays: dailyCheckInStore.routineCompletionCount(days: 7, now: now),
            currentStreak: dailyCheckInStore.snapshot.currentStreak,
            checkInsAnswered: answers.count,
            tweaksDone: answers.filter(\.tweakDone).count,
            highlight: highlight,
            photosThisWeek: photos.filter { $0.dayKey >= startKey }.count,
            timelapsePhotos: photos,
            scanChange: scanChange(from: scans)
        )
    }

    /// The question answered most this week, with how often the answer was a good one.
    private static func highlight(from answers: [CendiCheckInRecord]) -> WeeklyRecap.CheckInHighlight? {
        let grouped = Dictionary(grouping: answers, by: \.questionID)
        let best = grouped
            .compactMap { questionID, records -> WeeklyRecap.CheckInHighlight? in
                guard let question = CendiCheckInBank.question(id: questionID) else { return nil }
                let positives = records.filter { question.answer(id: $0.answerID)?.isPositive == true }.count
                guard positives > 0 else { return nil }
                return WeeklyRecap.CheckInHighlight(phrase: question.recapPhrase, count: positives, answered: records.count)
            }
            .max { $0.count < $1.count }
        return best
    }

    /// First scan vs latest scan, when there are at least two with a score.
    private static func scanChange(from scans: [PersistedScanRecord]) -> WeeklyRecap.ScanChange? {
        let scored = scans
            .filter(\.isDisplayable)
            .compactMap { record -> (Date, Double)? in
                guard let score = record.overallScoreValue, let date = record.savedAt else { return nil }
                return (date, score)
            }
            .sorted { $0.0 < $1.0 }
        guard scored.count >= 2, let first = scored.first, let last = scored.last else { return nil }
        return WeeklyRecap.ScanChange(from: Int(first.1.rounded()), to: Int(last.1.rounded()), fromDate: first.0, toDate: last.0)
    }
}

/// When the recap card appears on Home: Sunday and Monday, until opened that week.
enum WeeklyRecapSchedule {
    static func weekKey(for date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date)
        return "\(parts.yearForWeekOfYear ?? 0)-W\(parts.weekOfYear ?? 0)"
    }

    /// The recap shown on a Monday belongs to the week that just ended.
    static func recapWeekKey(for date: Date, calendar: Calendar = .current) -> String {
        let weekday = calendar.component(.weekday, from: date)
        let anchor = weekday == 2 ? calendar.date(byAdding: .day, value: -1, to: date) ?? date : date
        return weekKey(for: anchor, calendar: calendar)
    }

    static func isRecapDay(_ date: Date, calendar: Calendar = .current) -> Bool {
        if ProcessInfo.processInfo.arguments.contains("--uitest-weekly-recap") { return true }
        let weekday = calendar.component(.weekday, from: date)
        return weekday == 1 || weekday == 2
    }

    private static func openedKey(userID: String) -> String {
        "aiscend.weeklyRecap.opened.\(userID)"
    }

    static func wasOpened(userID: String, on date: Date = .now, defaults: UserDefaults = .standard) -> Bool {
        if ProcessInfo.processInfo.arguments.contains("--uitest-weekly-recap") { return false }
        return defaults.string(forKey: openedKey(userID: userID)) == recapWeekKey(for: date)
    }

    static func markOpened(userID: String, on date: Date = .now, defaults: UserDefaults = .standard) {
        defaults.set(recapWeekKey(for: date), forKey: openedKey(userID: userID))
    }
}

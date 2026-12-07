//
//  SleepLogStore.swift
//  AIscend
//
//  Morning sleep check-ins. A night is stored as two absolute instants plus the
//  time zone it was logged in, so nights that cross midnight, DST changes and
//  travel all resolve correctly. Manual entries are estimates of time in bed;
//  Apple Health sleep is shown separately as measured sleep, never mixed in.
//  Quality and notes are optional; a night without them is just unrated.
//  Kept in UserDefaults per account and backed up to the account by AccountBackup.
//  Nights imported from Apple Health (SleepNightMerge) are never stored here, so they
//  stay on the iPhone; only manual logs are saved and backed up.
//

import Combine
import Foundation

enum SleepLogSource: String, Codable, Hashable, Sendable {
    case manualEstimate
    /// Read from Apple Health for this screen only. Never persisted or backed up.
    case appleHealth
}

struct SleepLogEntry: Codable, Hashable, Identifiable, Sendable {
    let id: String
    var bedtime: Date
    var wakeTime: Date
    var timeZoneIdentifier: String
    var source: SleepLogSource
    let createdAt: Date
    var editedAt: Date?
    /// 1 (rough) ... 5 (great), how the night felt. Nil when not rated.
    var quality: Int?
    var note: String?
    /// For an imported night, the app it came from ("WHOOP"). Nil for manual logs.
    var sourceName: String?

    /// True for a night read from Apple Health rather than logged by the user.
    var isImported: Bool { source == .appleHealth }

    var timeZone: TimeZone { TimeZone(identifier: timeZoneIdentifier) ?? .current }

    var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }

    var timeInBedMinutes: Int {
        max(Int(wakeTime.timeIntervalSince(bedtime) / 60), 0)
    }

    /// The local morning this night belongs to, in the zone it was logged in.
    var wakeDayKey: String { PlanDay.key(for: wakeTime, calendar: calendar) }

    /// Wake time as minutes after local midnight, for spread calculations.
    var wakeMinutesOfDay: Int {
        let components = calendar.dateComponents([.hour, .minute], from: wakeTime)
        return (components.hour ?? 0) * 60 + (components.minute ?? 0)
    }

    /// Bedtime as minutes after the wake day's midnight; evenings are negative
    /// (23:00 is -60), so spreads across midnight compare correctly.
    var bedMinutesRelativeToWakeDay: Int {
        let midnight = calendar.startOfDay(for: wakeTime)
        return Int(bedtime.timeIntervalSince(midnight) / 60)
    }

    /// Weekday of the wake morning (1 = Sunday), in the zone it was logged in.
    var wakeWeekday: Int { calendar.component(.weekday, from: wakeTime) }
}

/// What the sleep coach knows about the user's schedule. Wake times are the anchor;
/// bedtimes are suggested from them and the sleep goal, never prescribed.
struct SleepCoachPreferences: Codable, Equatable, Sendable {
    /// Usual wake time on work or school days, minutes after midnight.
    var wakeMinutes: Int
    /// A different wake time on free days, or nil when it's the same every day.
    var freeDayWakeMinutes: Int?
    /// Calendar weekdays (1 = Sunday) that use the free-day wake time.
    var freeWeekdays: Set<Int> = [1, 7]
    var windDownMinutes: Int = 45
    var windDownReminderEnabled = false
    var bedtimeReminderEnabled = false
    /// Morning "log last night" prompt, about 30 minutes after the wake time.
    var morningLogReminderEnabled = false
    /// Sunday evening "your sleep week" notification.
    var weeklyRecapEnabled = false

    static let windDownChoices = [30, 45, 60]

    var anyReminderEnabled: Bool {
        windDownReminderEnabled || bedtimeReminderEnabled || morningLogReminderEnabled || weeklyRecapEnabled
    }

    func wakeMinutes(onWeekday weekday: Int) -> Int {
        if let freeDayWakeMinutes, freeWeekdays.contains(weekday) { return freeDayWakeMinutes }
        return wakeMinutes
    }

    /// Suggested bedtime on the evening of `weekday`, aimed at the next morning's wake time.
    func bedMinutes(eveningOf weekday: Int, goalMinutes: Int) -> Int {
        let nextMorning = weekday % 7 + 1
        return Self.normalized(wakeMinutes(onWeekday: nextMorning) - goalMinutes)
    }

    func windDownMinutes(eveningOf weekday: Int, goalMinutes: Int) -> Int {
        Self.normalized(bedMinutes(eveningOf: weekday, goalMinutes: goalMinutes) - windDownMinutes)
    }

    static func normalized(_ minutes: Int) -> Int {
        ((minutes % 1440) + 1440) % 1440
    }
}

extension SleepCoachPreferences {
    /// Missing keys fall back to defaults, so schedules saved before a field existed
    /// (and backups from older app versions) still load instead of being dropped.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(wakeMinutes: try container.decode(Int.self, forKey: .wakeMinutes))
        freeDayWakeMinutes = try container.decodeIfPresent(Int.self, forKey: .freeDayWakeMinutes)
        freeWeekdays = try container.decodeIfPresent(Set<Int>.self, forKey: .freeWeekdays) ?? freeWeekdays
        windDownMinutes = try container.decodeIfPresent(Int.self, forKey: .windDownMinutes) ?? windDownMinutes
        windDownReminderEnabled = try container.decodeIfPresent(Bool.self, forKey: .windDownReminderEnabled) ?? false
        bedtimeReminderEnabled = try container.decodeIfPresent(Bool.self, forKey: .bedtimeReminderEnabled) ?? false
        morningLogReminderEnabled = try container.decodeIfPresent(Bool.self, forKey: .morningLogReminderEnabled) ?? false
        weeklyRecapEnabled = try container.decodeIfPresent(Bool.self, forKey: .weeklyRecapEnabled) ?? false
    }
}

enum SleepLogError: LocalizedError, Equatable {
    case wakeBeforeBed
    case tooLong
    case inFuture

    var errorDescription: String? {
        switch self {
        case .wakeBeforeBed: "Wake time needs to be after bedtime."
        case .tooLong: "That's over 16 hours. Check the times and try again."
        case .inFuture: "That wake time hasn't happened yet."
        }
    }
}

@MainActor
final class SleepLogStore: ObservableObject {
    struct Persisted: Codable {
        var schemaVersion = 1
        var entries: [SleepLogEntry] = []
        var goalMinutes: Int?
        var coach: SleepCoachPreferences?

        init() {}

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            schemaVersion = try container.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
            entries = (try? container.decodeIfPresent([SleepLogEntry].self, forKey: .entries)) ?? []
            goalMinutes = try container.decodeIfPresent(Int.self, forKey: .goalMinutes)
            coach = try? container.decodeIfPresent(SleepCoachPreferences.self, forKey: .coach)
        }
    }

    static let minimumGoalMinutes = 360
    static let maximumGoalMinutes = 600
    static let defaultGoalMinutes = 480
    nonisolated private static let maxEntries = 120

    @Published private(set) var entries: [SleepLogEntry] = []
    @Published private(set) var goalMinutes: Int = SleepLogStore.defaultGoalMinutes
    @Published private(set) var hasCustomGoal = false
    /// Nil until the user saves their sleep schedule in the coach.
    @Published private(set) var coach: SleepCoachPreferences?

    private let defaults: UserDefaults
    private var namespace: String
    /// Several screens hold their own store (the tracking card and the sleep coach),
    /// so each save tells the others to reload.
    static let didChange = Notification.Name("aiscend.sleepLog.didChange")
    private let instanceID = UUID().uuidString
    private var changeObserver: AnyCancellable?

    init(defaults: UserDefaults = .standard, userID: String? = nil) {
        self.defaults = defaults
        self.namespace = HydrationDayKey.namespace(for: userID)
        restore()
        changeObserver = NotificationCenter.default.publisher(for: Self.didChange)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] note in
                MainActor.assumeIsolated {
                    guard let self,
                          note.object as? String != self.instanceID,
                          note.userInfo?["namespace"] as? String == self.namespace
                    else { return }
                    self.restore()
                }
            }
    }

    private func announceChange() {
        NotificationCenter.default.post(name: Self.didChange, object: instanceID, userInfo: ["namespace": namespace])
    }

    func applyAuthenticatedUserID(_ userID: String?) {
        let next = HydrationDayKey.namespace(for: userID)
        guard next != namespace else { return }
        namespace = next
        restore()
    }

    /// Sets a starting goal from the user's planned schedule, once, for people who
    /// already set bed and wake times before sleep logging existed.
    func seedGoalIfNeeded(plannedBedMinutes: Int?, plannedWakeMinutes: Int?) {
        guard !hasCustomGoal, let bed = plannedBedMinutes, let wake = plannedWakeMinutes else { return }
        let planned = ((wake - bed) % 1440 + 1440) % 1440
        goalMinutes = Self.clampGoal(planned == 0 ? Self.defaultGoalMinutes : planned)
        hasCustomGoal = true
        persist()
    }

    func setGoal(minutes: Int) {
        goalMinutes = Self.clampGoal(minutes)
        hasCustomGoal = true
        persist()
    }

    func saveCoach(_ preferences: SleepCoachPreferences) {
        coach = preferences
        persist()
    }

    static func clampGoal(_ minutes: Int) -> Int {
        min(max(minutes, minimumGoalMinutes), maximumGoalMinutes)
    }

    // MARK: Logging

    /// Builds bedtime and wake instants from clock times. Bedtime at or after the
    /// wake clock time belongs to the previous evening.
    static func resolveNight(
        bedHour: Int, bedMinute: Int,
        wakeHour: Int, wakeMinute: Int,
        wakeDay: Date,
        timeZone: TimeZone
    ) -> (bedtime: Date, wakeTime: Date)? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        guard let wake = calendar.date(bySettingHour: wakeHour, minute: wakeMinute, second: 0, of: wakeDay),
              var bed = calendar.date(bySettingHour: bedHour, minute: bedMinute, second: 0, of: wakeDay)
        else { return nil }
        if bed >= wake {
            guard let previous = calendar.date(byAdding: .day, value: -1, to: bed) else { return nil }
            bed = previous
        }
        return (bed, wake)
    }

    /// Logs or replaces the night ending on the wake day. Returns the saved entry.
    @discardableResult
    func logNight(
        bedtime: Date,
        wakeTime: Date,
        quality: Int? = nil,
        note: String? = nil,
        timeZone: TimeZone = .current,
        now: Date = .now
    ) throws -> SleepLogEntry {
        try Self.validate(bedtime: bedtime, wakeTime: wakeTime, now: now)
        var entry = SleepLogEntry(
            id: UUID().uuidString,
            bedtime: bedtime,
            wakeTime: wakeTime,
            timeZoneIdentifier: timeZone.identifier,
            source: .manualEstimate,
            createdAt: now,
            editedAt: nil,
            quality: Self.clampQuality(quality),
            note: Self.cleanNote(note)
        )
        if let index = entries.firstIndex(where: { $0.wakeDayKey == entry.wakeDayKey }) {
            entry = SleepLogEntry(
                id: entries[index].id,
                bedtime: bedtime,
                wakeTime: wakeTime,
                timeZoneIdentifier: timeZone.identifier,
                source: .manualEstimate,
                createdAt: entries[index].createdAt,
                editedAt: now,
                quality: Self.clampQuality(quality),
                note: Self.cleanNote(note)
            )
            entries[index] = entry
        } else {
            entries.append(entry)
        }
        entries.sort { $0.wakeTime > $1.wakeTime }
        if entries.count > Self.maxEntries { entries = Array(entries.prefix(Self.maxEntries)) }
        persist()
        return entry
    }

    func update(
        _ entry: SleepLogEntry,
        bedtime: Date,
        wakeTime: Date,
        quality: Int?,
        note: String?,
        now: Date = .now
    ) throws {
        try Self.validate(bedtime: bedtime, wakeTime: wakeTime, now: now)
        guard let index = entries.firstIndex(where: { $0.id == entry.id }) else { return }
        var updated = entries[index]
        updated.bedtime = bedtime
        updated.wakeTime = wakeTime
        updated.quality = Self.clampQuality(quality)
        updated.note = Self.cleanNote(note)
        updated.editedAt = now
        // Editing into a morning that already has an entry replaces that one.
        entries.removeAll { $0.id != updated.id && $0.wakeDayKey == updated.wakeDayKey }
        if let newIndex = entries.firstIndex(where: { $0.id == updated.id }) {
            entries[newIndex] = updated
        }
        entries.sort { $0.wakeTime > $1.wakeTime }
        persist()
    }

    func delete(_ entry: SleepLogEntry) {
        entries.removeAll { $0.id == entry.id }
        persist()
    }

    /// Removes every night, the goal and the coach schedule for this account on this device.
    func deleteAll() {
        entries = []
        goalMinutes = Self.defaultGoalMinutes
        hasCustomGoal = false
        coach = nil
        defaults.removeObject(forKey: storageKey)
        AccountBackup.shared.deleteBackup(.sleepLog, namespace: namespace)
        announceChange()
    }

    /// Clears a signed-out or deleted account's sleep data without loading it.
    nonisolated static func clearStoredData(userID: String?, defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: storageKey(HydrationDayKey.namespace(for: userID)))
    }

    static let maxNoteLength = 280

    private static func clampQuality(_ quality: Int?) -> Int? {
        quality.map { min(max($0, 1), 5) }
    }

    private static func cleanNote(_ note: String?) -> String? {
        let trimmed = note?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : String(trimmed.prefix(maxNoteLength))
    }

    private static func validate(bedtime: Date, wakeTime: Date, now: Date) throws {
        guard wakeTime > bedtime else { throw SleepLogError.wakeBeforeBed }
        guard wakeTime.timeIntervalSince(bedtime) <= 16 * 3600 else { throw SleepLogError.tooLong }
        guard wakeTime <= now.addingTimeInterval(5 * 60) else { throw SleepLogError.inFuture }
    }

    // MARK: Reading

    /// Last night: the entry whose wake morning is today in the current zone,
    /// or in the zone it was logged in when travelling.
    func lastNight(now: Date = .now, calendar: Calendar = .current) -> SleepLogEntry? {
        let today = PlanDay.key(for: now, calendar: calendar)
        return entries.first { $0.wakeDayKey == today || PlanDay.key(for: $0.wakeTime, calendar: calendar) == today }
    }

    func hasCheckedIn(now: Date = .now, calendar: Calendar = .current) -> Bool {
        lastNight(now: now, calendar: calendar) != nil
    }

    /// Minutes in bed for each of the last `days` mornings, oldest first; nil where nothing was logged.
    func trend(days: Int = 7, now: Date = .now, calendar: Calendar = .current) -> [(dayKey: String, minutes: Int?)] {
        (0..<days).reversed().compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: -offset, to: now) else { return nil }
            let key = PlanDay.key(for: day, calendar: calendar)
            return (key, entries.first { $0.wakeDayKey == key }?.timeInBedMinutes)
        }
    }

    func recentStats(nights: Int = 7, now: Date = .now) -> (averageMinutes: Int?, count: Int, wakeSpreadMinutes: Int?) {
        let cutoff = now.addingTimeInterval(-Double(nights) * 86_400 - 6 * 3600)
        let recent = entries.filter { $0.wakeTime >= cutoff }
        guard !recent.isEmpty else { return (nil, 0, nil) }
        let average = recent.map(\.timeInBedMinutes).reduce(0, +) / recent.count
        let wakes = recent.map(\.wakeMinutesOfDay)
        let spread = (wakes.max() ?? 0) - (wakes.min() ?? 0)
        return (average, recent.count, spread)
    }

    // MARK: Persistence

    private var storageKey: String { Self.storageKey(namespace) }

    nonisolated static func storageKey(_ namespace: String) -> String { "aiscend.dailyPlan.sleepLog.v1.\(namespace)" }

    /// Every live store on `namespace` reloads (after a backup was restored into it).
    static func reloadAll(namespace: String) {
        NotificationCenter.default.post(name: didChange, object: nil, userInfo: ["namespace": namespace])
    }

    /// Union of two saved copies: one night per wake morning (the later edit wins,
    /// the device on a tie); goal and coach schedule from the device when it has them.
    nonisolated static func mergedBackup(local: Data?, remote: Data) -> Data? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let theirs = try? decoder.decode(Persisted.self, from: remote) else { return nil }
        let ours = local.flatMap { try? decoder.decode(Persisted.self, from: $0) } ?? Persisted()
        var byMorning: [String: SleepLogEntry] = [:]
        for entry in theirs.entries + ours.entries {
            if let kept = byMorning[entry.wakeDayKey],
               (kept.editedAt ?? kept.createdAt) > (entry.editedAt ?? entry.createdAt) { continue }
            byMorning[entry.wakeDayKey] = entry
        }
        var merged = ours
        merged.entries = Array(byMorning.values.sorted { $0.wakeTime > $1.wakeTime }.prefix(maxEntries))
        merged.goalMinutes = ours.goalMinutes ?? theirs.goalMinutes
        merged.coach = ours.coach ?? theirs.coach
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return try? encoder.encode(merged)
    }

    private func restore() {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let persisted = defaults.data(forKey: storageKey).flatMap { try? decoder.decode(Persisted.self, from: $0) } ?? Persisted()
        entries = persisted.entries.sorted { $0.wakeTime > $1.wakeTime }
        goalMinutes = Self.clampGoal(persisted.goalMinutes ?? Self.defaultGoalMinutes)
        hasCustomGoal = persisted.goalMinutes != nil
        coach = persisted.coach
    }

    private func persist() {
        var persisted = Persisted()
        // Only the user's own logs are saved and backed up; Health nights stay on the phone.
        persisted.entries = entries.filter { !$0.isImported }
        persisted.goalMinutes = hasCustomGoal ? goalMinutes : nil
        persisted.coach = coach
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(persisted) {
            defaults.set(data, forKey: storageKey)
            AccountBackup.shared.scheduleUpload(.sleepLog, namespace: namespace, data: data)
        }
        announceChange()
    }
}

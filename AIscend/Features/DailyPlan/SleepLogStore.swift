//
//  SleepLogStore.swift
//  AIscend
//
//  Morning sleep check-ins. A night is stored as two absolute instants plus the
//  time zone it was logged in, so nights that cross midnight, DST changes and
//  travel all resolve correctly. Manual entries are estimates of time in bed;
//  Apple Health sleep is shown separately as measured sleep, never mixed in.
//

import Combine
import Foundation

enum SleepLogSource: String, Codable, Hashable, Sendable {
    case manualEstimate
}

struct SleepLogEntry: Codable, Hashable, Identifiable, Sendable {
    let id: String
    var bedtime: Date
    var wakeTime: Date
    var timeZoneIdentifier: String
    var source: SleepLogSource
    let createdAt: Date
    var editedAt: Date?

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

        init() {}

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            schemaVersion = try container.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
            entries = (try? container.decodeIfPresent([SleepLogEntry].self, forKey: .entries)) ?? []
            goalMinutes = try container.decodeIfPresent(Int.self, forKey: .goalMinutes)
        }
    }

    static let minimumGoalMinutes = 360
    static let maximumGoalMinutes = 600
    static let defaultGoalMinutes = 480
    private static let maxEntries = 120

    @Published private(set) var entries: [SleepLogEntry] = []
    @Published private(set) var goalMinutes: Int = SleepLogStore.defaultGoalMinutes
    @Published private(set) var hasCustomGoal = false

    private let defaults: UserDefaults
    private var namespace: String

    init(defaults: UserDefaults = .standard, userID: String? = nil) {
        self.defaults = defaults
        self.namespace = HydrationDayKey.namespace(for: userID)
        restore()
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
    func logNight(bedtime: Date, wakeTime: Date, timeZone: TimeZone = .current, now: Date = .now) throws -> SleepLogEntry {
        try Self.validate(bedtime: bedtime, wakeTime: wakeTime, now: now)
        var entry = SleepLogEntry(
            id: UUID().uuidString,
            bedtime: bedtime,
            wakeTime: wakeTime,
            timeZoneIdentifier: timeZone.identifier,
            source: .manualEstimate,
            createdAt: now,
            editedAt: nil
        )
        if let index = entries.firstIndex(where: { $0.wakeDayKey == entry.wakeDayKey }) {
            entry = SleepLogEntry(
                id: entries[index].id,
                bedtime: bedtime,
                wakeTime: wakeTime,
                timeZoneIdentifier: timeZone.identifier,
                source: .manualEstimate,
                createdAt: entries[index].createdAt,
                editedAt: now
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

    func update(_ entry: SleepLogEntry, bedtime: Date, wakeTime: Date, now: Date = .now) throws {
        try Self.validate(bedtime: bedtime, wakeTime: wakeTime, now: now)
        guard let index = entries.firstIndex(where: { $0.id == entry.id }) else { return }
        var updated = entries[index]
        updated.bedtime = bedtime
        updated.wakeTime = wakeTime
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

    private var storageKey: String { "aiscend.dailyPlan.sleepLog.v1.\(namespace)" }

    private func restore() {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let persisted = defaults.data(forKey: storageKey).flatMap { try? decoder.decode(Persisted.self, from: $0) } ?? Persisted()
        entries = persisted.entries.sorted { $0.wakeTime > $1.wakeTime }
        goalMinutes = Self.clampGoal(persisted.goalMinutes ?? Self.defaultGoalMinutes)
        hasCustomGoal = persisted.goalMinutes != nil
    }

    private func persist() {
        var persisted = Persisted()
        persisted.entries = entries
        persisted.goalMinutes = hasCustomGoal ? goalMinutes : nil
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(persisted) {
            defaults.set(data, forKey: storageKey)
        }
    }
}

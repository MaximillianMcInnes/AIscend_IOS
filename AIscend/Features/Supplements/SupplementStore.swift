//
//  SupplementStore.swift
//  AIscend
//
//  The user's own supplement log, kept apart from the peptide protocol tracker.
//  Names, serving amounts and schedules are exactly what the user typed: the app
//  never suggests a dose, a combination, or taking extra after a missed entry.
//
//  A scheduled time is a "slot". Each slot on a given day holds at most one log,
//  so double taps, reminders and widgets can't create duplicates. Entries without
//  a schedule ("as needed") are separate records each time.
//
//  Stored in UserDefaults per account, like the sleep log, and backed up by AccountBackup.
//

import Combine
import Foundation
import UserNotifications

enum SupplementUnit: String, Codable, CaseIterable, Identifiable {
    case capsule, tablet, softgel, gummy, scoop, drop, ml, g, mg, mcg, iu

    var id: String { rawValue }

    func label(for amount: Double) -> String {
        let plural = amount != 1
        switch self {
        case .capsule: return plural ? "capsules" : "capsule"
        case .tablet: return plural ? "tablets" : "tablet"
        case .softgel: return plural ? "softgels" : "softgel"
        case .gummy: return plural ? "gummies" : "gummy"
        case .scoop: return plural ? "scoops" : "scoop"
        case .drop: return plural ? "drops" : "drop"
        case .ml: return "ml"
        case .g: return "g"
        case .mg: return "mg"
        case .mcg: return "mcg"
        case .iu: return "IU"
        }
    }
}

struct SupplementSchedule: Codable, Hashable {
    /// Minutes after local midnight. Empty means "as needed": no slots, no reminders.
    var times: [Int] = []
    /// Calendar weekdays (1 = Sunday). Empty means every day.
    var weekdays: Set<Int> = []

    func isScheduled(onWeekday weekday: Int) -> Bool {
        !times.isEmpty && (weekdays.isEmpty || weekdays.contains(weekday))
    }

    /// Sorted, de-duplicated and inside a day.
    var normalized: SupplementSchedule {
        SupplementSchedule(times: Array(Set(times.map { min(max($0, 0), 1439) })).sorted(), weekdays: weekdays)
    }
}

struct Supplement: Codable, Identifiable, Hashable {
    let id: String
    var name: String
    var brand: String?
    /// Anything from the label the user wants to keep, e.g. "D3 25 µg per softgel".
    var productDetails: String?
    var servingAmount: Double
    var servingUnit: SupplementUnit
    var schedule: SupplementSchedule
    var remindersEnabled: Bool
    /// Picks the bottle colour.
    var colorIndex: Int
    let createdAt: Date
    var archivedAt: Date?

    var isArchived: Bool { archivedAt != nil }

    var servingText: String {
        "\(SupplementFormat.amount(servingAmount)) \(servingUnit.label(for: servingAmount))"
    }

    static func new(colorIndex: Int, now: Date = .now) -> Supplement {
        Supplement(
            id: UUID().uuidString, name: "", brand: nil, productDetails: nil,
            servingAmount: 1, servingUnit: .capsule, schedule: SupplementSchedule(times: [8 * 60]),
            remindersEnabled: false, colorIndex: colorIndex, createdAt: now, archivedAt: nil
        )
    }
}

struct SupplementLog: Codable, Identifiable, Hashable {
    let id: String
    let supplementID: String
    /// The local day the record belongs to. For a slot, that's the slot's day.
    var dayKey: String
    /// The scheduled time this log fills, or nil for an unscheduled entry.
    let slotMinutes: Int?
    var takenAt: Date
    var amount: Double
    var unit: SupplementUnit
    var note: String?
    let createdAt: Date
    var editedAt: Date?

    var amountText: String { "\(SupplementFormat.amount(amount)) \(unit.label(for: amount))" }
}

enum SupplementFormat {
    static func amount(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...2)))
    }

    static func clock(_ minutes: Int) -> String {
        SleepCoach.clock(minutes)
    }
}

enum SupplementError: LocalizedError, Equatable {
    case missingName
    case invalidAmount
    case inFuture

    var errorDescription: String? {
        switch self {
        case .missingName: "Give it a name so you can recognise it."
        case .invalidAmount: "Enter the amount you take, as a number above zero."
        case .inFuture: "That time hasn’t happened yet."
        }
    }
}

@MainActor
final class SupplementStore: ObservableObject {
    struct Slot: Identifiable, Equatable {
        let supplement: Supplement
        let minutes: Int
        let log: SupplementLog?

        var id: String { "\(supplement.id)|\(minutes)" }
    }

    private struct Persisted: Codable {
        var schemaVersion = 1
        var supplements: [Supplement] = []
        var logs: [SupplementLog] = []
    }

    static let maxNoteLength = 280
    static let maxAmount = 100_000.0
    nonisolated private static let maxLogs = 3_000

    @Published private(set) var supplements: [Supplement] = []
    @Published private(set) var logs: [SupplementLog] = []

    private let defaults: UserDefaults
    private var namespace: String
    private var restoreObserver: AnyCancellable?

    init(defaults: UserDefaults = .standard, userID: String? = nil) {
        self.defaults = defaults
        namespace = HydrationDayKey.namespace(for: userID)
        restore()
        restoreObserver = AccountBackup.onRestore(.supplements) { [weak self] namespace in
            guard let self, namespace == self.namespace else { return }
            self.restore()
        }
    }

    func applyAuthenticatedUserID(_ userID: String?) {
        let next = HydrationDayKey.namespace(for: userID)
        guard next != namespace else { return }
        namespace = next
        restore()
    }

    var active: [Supplement] { supplements.filter { !$0.isArchived } }
    var archived: [Supplement] { supplements.filter(\.isArchived) }

    func supplement(id: String) -> Supplement? { supplements.first { $0.id == id } }

    // MARK: Supplements

    func save(_ supplement: Supplement) throws {
        var cleaned = supplement
        cleaned.name = supplement.name.trimmingCharacters(in: .whitespacesAndNewlines)
        cleaned.brand = Self.clean(supplement.brand, limit: 80)
        cleaned.productDetails = Self.clean(supplement.productDetails, limit: 200)
        cleaned.schedule = supplement.schedule.normalized
        if cleaned.schedule.times.isEmpty { cleaned.remindersEnabled = false }
        guard !cleaned.name.isEmpty else { throw SupplementError.missingName }
        cleaned.name = String(cleaned.name.prefix(60))
        guard cleaned.servingAmount > 0, cleaned.servingAmount <= Self.maxAmount, cleaned.servingAmount.isFinite else {
            throw SupplementError.invalidAmount
        }
        if let index = supplements.firstIndex(where: { $0.id == cleaned.id }) {
            supplements[index] = cleaned
        } else {
            supplements.append(cleaned)
        }
        persist()
    }

    func setArchived(_ id: String, _ archived: Bool, now: Date = .now) {
        guard let index = supplements.firstIndex(where: { $0.id == id }) else { return }
        supplements[index].archivedAt = archived ? now : nil
        if archived { supplements[index].remindersEnabled = false }
        persist()
    }

    /// Removes the supplement and its history for good.
    func delete(_ id: String) {
        supplements.removeAll { $0.id == id }
        logs.removeAll { $0.supplementID == id }
        persist()
    }

    var nextColorIndex: Int { supplements.count % SupplementPalette.count }

    // MARK: Logs

    /// Records a scheduled slot as taken. A slot that already has a log returns
    /// that log unchanged, so it can never be counted twice.
    @discardableResult
    func logSlot(
        _ supplement: Supplement,
        minutes: Int,
        on day: Date = .now,
        takenAt: Date = .now,
        calendar: Calendar = .current
    ) -> SupplementLog {
        let dayKey = PlanDay.key(for: day, calendar: calendar)
        if let existing = logs.first(where: { $0.supplementID == supplement.id && $0.dayKey == dayKey && $0.slotMinutes == minutes }) {
            return existing
        }
        let log = SupplementLog(
            id: UUID().uuidString, supplementID: supplement.id, dayKey: dayKey, slotMinutes: minutes,
            takenAt: min(takenAt, Date().addingTimeInterval(300)), amount: supplement.servingAmount, unit: supplement.servingUnit,
            note: nil, createdAt: .now, editedAt: nil
        )
        insert(log)
        return log
    }

    /// An unscheduled entry. A second tap within a minute returns the first one
    /// instead of logging twice.
    @discardableResult
    func logUnscheduled(_ supplement: Supplement, takenAt: Date = .now, calendar: Calendar = .current) -> SupplementLog {
        if let recent = logs.first(where: {
            $0.supplementID == supplement.id && $0.slotMinutes == nil && abs($0.createdAt.timeIntervalSince(takenAt)) < 60
        }) {
            return recent
        }
        let log = SupplementLog(
            id: UUID().uuidString, supplementID: supplement.id, dayKey: PlanDay.key(for: takenAt, calendar: calendar),
            slotMinutes: nil, takenAt: takenAt, amount: supplement.servingAmount, unit: supplement.servingUnit,
            note: nil, createdAt: takenAt, editedAt: nil
        )
        insert(log)
        return log
    }

    func updateLog(_ log: SupplementLog, takenAt: Date, amount: Double, note: String?, now: Date = .now, calendar: Calendar = .current) throws {
        guard takenAt <= now.addingTimeInterval(300) else { throw SupplementError.inFuture }
        guard amount > 0, amount <= Self.maxAmount, amount.isFinite else { throw SupplementError.invalidAmount }
        guard let index = logs.firstIndex(where: { $0.id == log.id }) else { return }
        logs[index].takenAt = takenAt
        logs[index].amount = amount
        logs[index].note = Self.clean(note, limit: Self.maxNoteLength)
        logs[index].editedAt = now
        // A slot keeps its day; an unscheduled entry moves with its time.
        if logs[index].slotMinutes == nil {
            logs[index].dayKey = PlanDay.key(for: takenAt, calendar: calendar)
        }
        sortAndPersist()
    }

    func deleteLog(_ log: SupplementLog) {
        logs.removeAll { $0.id == log.id }
        persist()
    }

    /// Undo for a delete. Skips it if the slot was refilled in the meantime.
    func restore(_ log: SupplementLog) {
        guard !logs.contains(where: { $0.id == log.id }) else { return }
        if let slot = log.slotMinutes,
           logs.contains(where: { $0.supplementID == log.supplementID && $0.dayKey == log.dayKey && $0.slotMinutes == slot }) {
            return
        }
        insert(log)
    }

    // MARK: Reading

    /// Every scheduled slot for active supplements on `date`'s local day, by time.
    func slots(on date: Date = .now, calendar: Calendar = .current) -> [Slot] {
        let weekday = calendar.component(.weekday, from: date)
        let dayKey = PlanDay.key(for: date, calendar: calendar)
        let dayLogs = logs.filter { $0.dayKey == dayKey }
        var slots: [Slot] = []
        for supplement in active where supplement.schedule.isScheduled(onWeekday: weekday) {
            for minutes in supplement.schedule.times {
                let log = dayLogs.first { $0.supplementID == supplement.id && $0.slotMinutes == minutes }
                slots.append(Slot(supplement: supplement, minutes: minutes, log: log))
            }
        }
        return slots.sorted { lhs, rhs in
            lhs.minutes != rhs.minutes ? lhs.minutes < rhs.minutes : lhs.supplement.name < rhs.supplement.name
        }
    }

    func logs(on dayKey: String, supplementID: String? = nil) -> [SupplementLog] {
        logs.filter { $0.dayKey == dayKey && (supplementID == nil || $0.supplementID == supplementID) }
    }

    /// Days with at least one supplement log.
    var loggedDayKeys: Set<String> { Set(logs.map(\.dayKey)) }

    // MARK: Persistence

    private func insert(_ log: SupplementLog) {
        logs.append(log)
        if logs.count > Self.maxLogs {
            logs = Array(logs.sorted { $0.takenAt > $1.takenAt }.prefix(Self.maxLogs))
        }
        sortAndPersist()
    }

    private func sortAndPersist() {
        logs.sort { $0.takenAt > $1.takenAt }
        persist()
    }

    private static func clean(_ text: String?, limit: Int) -> String? {
        let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : String(trimmed.prefix(limit))
    }

    private var storageKey: String { Self.storageKey(namespace) }

    nonisolated static func storageKey(_ namespace: String) -> String { "aiscend.supplements.v1.\(namespace)" }

    /// Union of two saved copies: supplements by id (device wins), logs by id and one per
    /// scheduled slot a day, keeping the later edit (the device on a tie).
    nonisolated static func mergedBackup(local: Data?, remote: Data) -> Data? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let theirs = try? decoder.decode(Persisted.self, from: remote) else { return nil }
        let ours = local.flatMap { try? decoder.decode(Persisted.self, from: $0) } ?? Persisted()
        let ourIDs = Set(ours.supplements.map(\.id))
        var byKey: [String: SupplementLog] = [:]
        for log in theirs.logs + ours.logs {
            let key = log.slotMinutes.map { "\(log.supplementID)|\(log.dayKey)|\($0)" } ?? "id|\(log.id)"
            if let kept = byKey[key], (kept.editedAt ?? kept.createdAt) > (log.editedAt ?? log.createdAt) { continue }
            byKey[key] = log
        }
        var seenIDs = Set<String>()
        let logs = byKey.values.sorted { $0.takenAt > $1.takenAt }.filter { seenIDs.insert($0.id).inserted }
        let merged = Persisted(
            supplements: ours.supplements + theirs.supplements.filter { !ourIDs.contains($0.id) },
            logs: Array(logs.prefix(maxLogs))
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return try? encoder.encode(merged)
    }

    /// Clears a signed-out or deleted account's supplement data without loading it.
    nonisolated static func clearStoredData(userID: String?, defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: storageKey(HydrationDayKey.namespace(for: userID)))
    }

    private func restore() {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let persisted = defaults.data(forKey: storageKey).flatMap { try? decoder.decode(Persisted.self, from: $0) } ?? Persisted()
        supplements = persisted.supplements
        logs = persisted.logs.sorted { $0.takenAt > $1.takenAt }
    }

    private func persist() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let persisted = Persisted(supplements: supplements, logs: logs)
        if let data = try? encoder.encode(persisted) {
            defaults.set(data, forKey: storageKey)
            AccountBackup.shared.scheduleUpload(.supplements, namespace: namespace, data: data)
        }
    }
}

enum SupplementPalette {
    static let hexes = ["F59E0B", "34D399", "60A5FA", "F472B6", "A78BFA", "FB7185", "2DD4BF", "FACC15"]
    static var count: Int { hexes.count }
    static func hex(_ index: Int) -> String { hexes[((index % count) + count) % count] }
}

// MARK: - Reminders

/// Optional reminders at the times the user scheduled. The copy only asks them to
/// record what they took; it never tells them to take something, or to make up a miss.
enum SupplementReminderScheduler {
    static let deepLink = "aiscend://supplements"
    static let prefix = "aiscend.supplements."
    /// iOS keeps 64 pending notifications per app; leave room for everything else.
    static let maximumPending = 30

    struct Plan: Equatable {
        let identifier: String
        let supplementName: String
        let weekday: Int?
        let minutes: Int
    }

    static func plans(for supplements: [Supplement]) -> [Plan] {
        supplements
            .filter { !$0.isArchived && $0.remindersEnabled }
            .flatMap { supplement -> [Plan] in
                supplement.schedule.times.flatMap { minutes -> [Plan] in
                    if supplement.schedule.weekdays.isEmpty || supplement.schedule.weekdays.count == 7 {
                        return [Plan(identifier: "\(prefix)\(supplement.id).\(minutes)", supplementName: supplement.name, weekday: nil, minutes: minutes)]
                    }
                    return supplement.schedule.weekdays.sorted().map {
                        Plan(identifier: "\(prefix)\(supplement.id).\(minutes).\($0)", supplementName: supplement.name, weekday: $0, minutes: minutes)
                    }
                }
            }
    }

    /// Replaces every pending supplement reminder, then reports what iOS confirms.
    @MainActor
    static func apply(_ supplements: [Supplement], appNotificationsEnabled: Bool) async -> SleepReminderScheduler.Status {
        await cancelAll()
        let plans = plans(for: supplements)
        guard !plans.isEmpty else { return .off }
        guard appNotificationsEnabled else { return .offInApp }
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral: break
        default: return .blockedInSettings
        }
        for plan in plans.prefix(maximumPending) {
            var components = DateComponents()
            components.hour = plan.minutes / 60
            components.minute = plan.minutes % 60
            components.weekday = plan.weekday
            let content = UNMutableNotificationContent()
            content.title = plan.supplementName
            content.body = "Your \(SupplementFormat.clock(plan.minutes)) log. If you’ve taken it, tap to record it."
            content.sound = .default
            content.userInfo = ["deep_link": deepLink]
            try? await center.add(UNNotificationRequest(
                identifier: plan.identifier,
                content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
            ))
        }
        let pending = await center.pendingNotificationRequests().filter { $0.identifier.hasPrefix(prefix) }
        guard !pending.isEmpty else { return .notConfirmed }
        let next = pending.compactMap { ($0.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate() }.min()
        return .scheduled(count: pending.count, next: next)
    }

    static func cancelAll() async {
        let center = UNUserNotificationCenter.current()
        let ids = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
        center.removePendingNotificationRequests(withIdentifiers: ids)
    }
}

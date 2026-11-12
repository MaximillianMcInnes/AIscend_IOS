//
//  CareRoutineStore.swift
//  AIscend
//
//  Owns the opt-in care and movement activities: which ones the user picked,
//  each day's completions and skips, how far an interrupted session got, and
//  oral-care reminders. The Today plan only reads this store, like the others.
//  Kept in UserDefaults per account and backed up to the account by AccountBackup.
//

import Foundation
import UserNotifications

struct CareRoutinePreferences: Codable, Equatable, Sendable {
    var brushingEnabled = false
    var flossEnabled = false
    var waterFlossEnabled = false
    var whiteningEnabled = false
    /// Calendar weekdays (1 = Sunday) the user's own product instructions call for.
    var whiteningWeekdays: [Int] = []
    /// Wear time copied from the product's instructions; nil means no timer.
    var whiteningMinutes: Int?
    var neckMobilityEnabled = false
    /// The NHS suggests flexibility work at least twice a week.
    var neckMobilityWeekdays: [Int] = [2, 5]
    var chinTucksEnabled = false
    /// The sources give no frequency for general use, so the user picks the days.
    var chinTucksWeekdays: [Int] = [1, 2, 3, 4, 5, 6, 7]
    var oralRemindersEnabled = false
    var oralMorningMinutes = 7 * 60 + 30
    var oralEveningMinutes = 22 * 60

    init() {}

    // Lenient so a future field never resets someone's choices.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = CareRoutinePreferences()
        brushingEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .brushingEnabled)) ?? d.brushingEnabled
        flossEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .flossEnabled)) ?? d.flossEnabled
        waterFlossEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .waterFlossEnabled)) ?? d.waterFlossEnabled
        whiteningEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .whiteningEnabled)) ?? d.whiteningEnabled
        whiteningWeekdays = (try? c.decodeIfPresent([Int].self, forKey: .whiteningWeekdays)) ?? d.whiteningWeekdays
        whiteningMinutes = try? c.decodeIfPresent(Int.self, forKey: .whiteningMinutes)
        neckMobilityEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .neckMobilityEnabled)) ?? d.neckMobilityEnabled
        neckMobilityWeekdays = (try? c.decodeIfPresent([Int].self, forKey: .neckMobilityWeekdays)) ?? d.neckMobilityWeekdays
        chinTucksEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .chinTucksEnabled)) ?? d.chinTucksEnabled
        chinTucksWeekdays = (try? c.decodeIfPresent([Int].self, forKey: .chinTucksWeekdays)) ?? d.chinTucksWeekdays
        oralRemindersEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .oralRemindersEnabled)) ?? d.oralRemindersEnabled
        oralMorningMinutes = (try? c.decodeIfPresent(Int.self, forKey: .oralMorningMinutes)) ?? d.oralMorningMinutes
        oralEveningMinutes = (try? c.decodeIfPresent(Int.self, forKey: .oralEveningMinutes)) ?? d.oralEveningMinutes
    }

    var hasOralCare: Bool { brushingEnabled || flossEnabled || waterFlossEnabled || whiteningEnabled }
}

/// One scheduled run of a session today ("brush, evening").
struct CareOccurrence: Identifiable, Equatable, Sendable {
    let id: String
    let sessionID: String
    let period: TodayPlanPeriod
    let order: Int
}

struct CareRoutinePersistedState: Codable, Equatable, Sendable {
    var preferences = CareRoutinePreferences()
    var doneByDate: [String: [String]] = [:]
    var skippedByDate: [String: [String]] = [:]
    /// "dateKey|occurrenceID" → steps finished, so an interrupted session resumes.
    var stepProgress: [String: Int] = [:]

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        preferences = (try? c.decodeIfPresent(CareRoutinePreferences.self, forKey: .preferences)) ?? CareRoutinePreferences()
        doneByDate = (try? c.decodeIfPresent([String: [String]].self, forKey: .doneByDate)) ?? [:]
        skippedByDate = (try? c.decodeIfPresent([String: [String]].self, forKey: .skippedByDate)) ?? [:]
        stepProgress = (try? c.decodeIfPresent([String: Int].self, forKey: .stepProgress)) ?? [:]
    }
}

@MainActor
final class CareRoutineStore: ObservableObject {
    static let shared = CareRoutineStore()

    /// The morning wake-up session's occurrence id; its schedule lives in `WakeUpStore`.
    static let wakeUpOccurrenceID = "wake.movement"

    @Published private(set) var state: CareRoutinePersistedState
    @Published private(set) var lastSaveFailed = false

    private let defaults: UserDefaults
    private var namespace: String
    static let retentionDays = 60

    init(defaults: UserDefaults = .standard, userID: String? = nil) {
        self.defaults = defaults
        namespace = Self.namespace(for: userID)
        state = Self.load(defaults: defaults, namespace: namespace)
    }

    func applyAuthenticatedUserID(_ userID: String?) {
        let next = Self.namespace(for: userID)
        guard next != namespace else { return }
        namespace = next
        state = Self.load(defaults: defaults, namespace: next)
    }

    var preferences: CareRoutinePreferences { state.preferences }

    func setPreferences(_ preferences: CareRoutinePreferences) {
        guard preferences != state.preferences else { return }
        state.preferences = preferences
        save()
    }

    // MARK: Schedule

    /// What the user opted into for `date`, in the order the day should take them.
    func occurrences(on date: Date, wakeUpScheduled: Bool, calendar: Calendar = .current) -> [CareOccurrence] {
        let p = state.preferences
        let weekday = calendar.component(.weekday, from: date)
        var result: [CareOccurrence] = []
        if wakeUpScheduled {
            result.append(CareOccurrence(id: Self.wakeUpOccurrenceID, sessionID: Self.wakeUpOccurrenceID, period: .morning, order: 0))
        }
        if p.brushingEnabled {
            result.append(CareOccurrence(id: "oral.brush@am", sessionID: CareSessionCatalogue.brushing.id, period: .morning, order: 1))
        }
        if p.neckMobilityEnabled, p.neckMobilityWeekdays.contains(weekday) {
            result.append(CareOccurrence(id: "neck.mobility", sessionID: CareSessionCatalogue.neckMobility.id, period: .daytime, order: 2))
        }
        if p.chinTucksEnabled, p.chinTucksWeekdays.contains(weekday) {
            result.append(CareOccurrence(id: "neck.posture", sessionID: CareSessionCatalogue.chinTucks.id, period: .daytime, order: 2))
        }
        if p.whiteningEnabled, p.whiteningWeekdays.contains(weekday) {
            result.append(CareOccurrence(id: "oral.whitening", sessionID: "oral.whitening", period: .daytime, order: 3))
        }
        // The NHS says flossing is best done before brushing.
        if p.flossEnabled {
            result.append(CareOccurrence(id: "oral.floss", sessionID: CareSessionCatalogue.flossing.id, period: .evening, order: 4))
        }
        if p.waterFlossEnabled {
            result.append(CareOccurrence(id: "oral.waterFloss", sessionID: CareSessionCatalogue.waterFlossing.id, period: .evening, order: 5))
        }
        if p.brushingEnabled {
            result.append(CareOccurrence(id: "oral.brush@pm", sessionID: CareSessionCatalogue.brushing.id, period: .evening, order: 6))
        }
        return result
    }

    // MARK: Status

    func isDone(_ occurrenceID: String, on dateKey: String) -> Bool {
        state.doneByDate[dateKey]?.contains(occurrenceID) == true
    }

    func isSkipped(_ occurrenceID: String, on dateKey: String) -> Bool {
        state.skippedByDate[dateKey]?.contains(occurrenceID) == true
    }

    /// Idempotent: a second call for the same day never adds a second record.
    @discardableResult
    func complete(_ occurrenceID: String, on dateKey: String) -> Bool {
        guard !isDone(occurrenceID, on: dateKey) else { return false }
        state.doneByDate[dateKey, default: []].append(occurrenceID)
        remove(occurrenceID, from: &state.skippedByDate, dateKey: dateKey)
        state.stepProgress[progressKey(occurrenceID, dateKey)] = nil
        save()
        return true
    }

    func skip(_ occurrenceID: String, on dateKey: String) {
        guard !isDone(occurrenceID, on: dateKey), !isSkipped(occurrenceID, on: dateKey) else { return }
        state.skippedByDate[dateKey, default: []].append(occurrenceID)
        save()
    }

    func reopen(_ occurrenceID: String, on dateKey: String) {
        remove(occurrenceID, from: &state.doneByDate, dateKey: dateKey)
        remove(occurrenceID, from: &state.skippedByDate, dateKey: dateKey)
        save()
    }

    // MARK: Step progress

    func stepsFinished(_ occurrenceID: String, on dateKey: String) -> Int {
        state.stepProgress[progressKey(occurrenceID, dateKey)] ?? 0
    }

    func setStepsFinished(_ count: Int, for occurrenceID: String, on dateKey: String) {
        let key = progressKey(occurrenceID, dateKey)
        guard state.stepProgress[key] != count, !isDone(occurrenceID, on: dateKey) else { return }
        state.stepProgress[key] = count > 0 ? count : nil
        save()
    }

    func retrySave() { save() }

    /// Picks up a restored backup when it was written for the account on screen.
    func reload(namespace: String) {
        guard namespace == self.namespace else { return }
        state = Self.load(defaults: defaults, namespace: namespace)
    }

    // MARK: Persistence

    private func progressKey(_ occurrenceID: String, _ dateKey: String) -> String { "\(dateKey)|\(occurrenceID)" }

    private func remove(_ id: String, from map: inout [String: [String]], dateKey: String) {
        guard var ids = map[dateKey] else { return }
        ids.removeAll { $0 == id }
        map[dateKey] = ids.isEmpty ? nil : ids
    }

    private func save(now: Date = .now) {
        if let cutoffDate = Calendar.current.date(byAdding: .day, value: -Self.retentionDays, to: now) {
            let cutoff = RoutineDateKey.value(for: cutoffDate)
            state.doneByDate = state.doneByDate.filter { $0.key >= cutoff }
            state.skippedByDate = state.skippedByDate.filter { $0.key >= cutoff }
            state.stepProgress = state.stepProgress.filter { $0.key >= cutoff }
        }
        guard let data = try? JSONEncoder().encode(state) else {
            lastSaveFailed = true
            return
        }
        defaults.set(data, forKey: Self.storageKey(namespace))
        lastSaveFailed = false
        AccountBackup.shared.scheduleUpload(.careRoutine, namespace: namespace, data: data)
    }

    nonisolated static func storageKey(_ namespace: String) -> String { "aiscend.careRoutine.v1.\(namespace)" }

    /// Union of two saved copies: done and skipped per day (done wins), the furthest
    /// step reached, and the device's choices unless it still has the defaults.
    nonisolated static func mergedBackup(local: Data?, remote: Data) -> Data? {
        guard let theirs = try? JSONDecoder().decode(CareRoutinePersistedState.self, from: remote) else { return nil }
        let ours = local.flatMap { try? JSONDecoder().decode(CareRoutinePersistedState.self, from: $0) } ?? CareRoutinePersistedState()
        var merged = ours
        if ours.preferences == CareRoutinePreferences() { merged.preferences = theirs.preferences }
        for (day, ids) in theirs.doneByDate {
            merged.doneByDate[day] = (ours.doneByDate[day] ?? []) + ids.filter { !(ours.doneByDate[day] ?? []).contains($0) }
        }
        for (day, ids) in theirs.skippedByDate {
            let all = (ours.skippedByDate[day] ?? []) + ids.filter { !(ours.skippedByDate[day] ?? []).contains($0) }
            let open = all.filter { !(merged.doneByDate[day] ?? []).contains($0) }
            merged.skippedByDate[day] = open.isEmpty ? nil : open
        }
        merged.stepProgress.merge(theirs.stepProgress) { max($0, $1) }
        return try? JSONEncoder().encode(merged)
    }

    private static func load(defaults: UserDefaults, namespace: String) -> CareRoutinePersistedState {
        guard let data = defaults.data(forKey: storageKey(namespace)),
              let state = try? JSONDecoder().decode(CareRoutinePersistedState.self, from: data) else {
            return CareRoutinePersistedState()
        }
        return state
    }

    private static func namespace(for userID: String?) -> String {
        let trimmed = userID?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? "guest" : trimmed
    }
}

// MARK: - Oral-care reminders

/// Morning and evening brushing reminders as local notifications. The UI only says
/// "scheduled" once iOS reports the requests as pending.
enum CareReminderScheduler {
    static let identifiers = ["aiscend.care.oral.am", "aiscend.care.oral.pm"]

    enum Status: Equatable {
        case off
        case scheduled
        case blockedInSettings
        case offInApp
        case notConfirmed
    }

    @MainActor
    static func apply(_ preferences: CareRoutinePreferences, appNotificationsEnabled: Bool) async -> Status {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
        guard preferences.oralRemindersEnabled, preferences.hasOralCare else { return .off }
        guard appNotificationsEnabled else { return .offInApp }
        switch await center.notificationSettings().authorizationStatus {
        case .authorized, .provisional, .ephemeral: break
        default: return .blockedInSettings
        }
        let evening = preferences.flossEnabled || preferences.waterFlossEnabled
            ? "Clean between your teeth, then brush. Two minutes, spit don't rinse."
            : "Two minutes of brushing before bed. Spit, don't rinse."
        let plans: [(String, Int, String)] = [
            (identifiers[0], preferences.oralMorningMinutes, "Two minutes with fluoride toothpaste. Cendi will keep time."),
            (identifiers[1], preferences.oralEveningMinutes, evening)
        ]
        for (identifier, minutes, body) in plans where preferences.brushingEnabled || identifier == identifiers[1] {
            let content = UNMutableNotificationContent()
            content.title = "Oral care"
            content.body = body
            content.sound = .default
            content.userInfo = ["deep_link": "aiscend://routine"]
            var components = DateComponents()
            components.hour = minutes / 60
            components.minute = minutes % 60
            try? await center.add(UNNotificationRequest(
                identifier: identifier,
                content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
            ))
        }
        let pending = await center.pendingNotificationRequests().filter { identifiers.contains($0.identifier) }
        return pending.isEmpty ? .notConfirmed : .scheduled
    }
}

//
//  TodayRoutineStore.swift
//  AIscend
//

import Foundation
import SwiftUI

#if canImport(FirebaseFirestore)
import FirebaseFirestore
#endif

struct RoutineDayState: Codable, Hashable, Sendable {
    let dateKey: String
    var completions: [RoutineCompletion]
    var skippedTaskIDs: [String]
    var reminderDates: [String: Date]
    var mode: RoutineDayMode
    var minimumTaskIDs: [String]
    var qualification: RoutineDayQualification
    var completedMeaningfulTaskCount: Int
    var totalScheduledTaskCount: Int
    var updatedAt: Date

    static func empty(dateKey: String, now: Date) -> RoutineDayState {
        RoutineDayState(
            dateKey: dateKey,
            completions: [],
            skippedTaskIDs: [],
            reminderDates: [:],
            mode: .standard,
            minimumTaskIDs: [],
            qualification: .pending,
            completedMeaningfulTaskCount: 0,
            totalScheduledTaskCount: 0,
            updatedAt: now
        )
    }
}

struct RoutinePersistedState: Codable, Hashable, Sendable {
    static let schemaVersion = 1

    var daysByKey: [String: RoutineDayState]
    var streakHistory: RoutineStreakHistory
    var pendingSyncDateKeys: [String]
    let schemaVersion: Int

    static let empty = RoutinePersistedState(
        daysByKey: [:],
        streakHistory: .empty,
        pendingSyncDateKeys: [],
        schemaVersion: schemaVersion
    )
}

struct RoutineCompletionOutcome: Identifiable, Equatable, Sendable {
    let id: String
    let taskTitle: String
    let xpAwarded: Int
    let previousProgress: Double
    let currentProgress: Double
    let nextTaskTitle: String?
    let didCreateCompletion: Bool
    let didCompleteRoutine: Bool
    let didExtendStreak: Bool
    let streakDays: Int
}

protocol RoutineDaySyncing: Sendable {
    func sync(day: RoutineDayState, userID: String) async throws
}

actor RoutineDayCloudSyncer: RoutineDaySyncing {
    #if canImport(FirebaseFirestore)
    private let firestore: Firestore

    init(firestore: Firestore = Firestore.firestore()) {
        self.firestore = firestore
    }
    #else
    init() {}
    #endif

    func sync(day: RoutineDayState, userID: String) async throws {
        #if canImport(FirebaseFirestore)
        let payload: [String: Any] = [
            "dateKey": day.dateKey,
            "userId": userID,
            "ownerUid": userID,
            "mode": day.mode.rawValue,
            "qualification": day.qualification.rawValue,
            "completedMeaningfulTaskCount": day.completedMeaningfulTaskCount,
            "totalScheduledTaskCount": day.totalScheduledTaskCount,
            "minimumTaskIds": day.minimumTaskIDs,
            "skippedTaskIds": day.skippedTaskIDs,
            "reminderDates": day.reminderDates.mapValues(Timestamp.init(date:)),
            "completions": day.completions.map { completion in
                [
                    "id": completion.id,
                    "taskId": completion.taskID,
                    "sourceTaskId": completion.sourceTaskID,
                    "completedAt": Timestamp(date: completion.completedAt),
                    "dateKey": completion.dateKey,
                    "xpAwarded": completion.xpAwarded,
                    "source": completion.source.rawValue
                ] as [String: Any]
            },
            "schemaVersion": RoutinePersistedState.schemaVersion,
            "clientUpdatedAt": Timestamp(date: day.updatedAt),
            "updatedAt": FieldValue.serverTimestamp()
        ]

        let reference = firestore
            .collection("Routines")
            .document(userID)
            .collection("routineDays")
            .document(day.dateKey)

        try await withCheckedThrowingContinuation {
            (continuation: CheckedContinuation<Void, Error>) in
            reference.setData(payload, merge: true) { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: ())
                }
            }
        }
        #else
        _ = day
        _ = userID
        #endif
    }
}

@MainActor
final class TodayRoutineStore: ObservableObject {
    @Published private(set) var state: RoutinePersistedState
    @Published private(set) var lastCompletionOutcome: RoutineCompletionOutcome?
    /// True while at least one day failed to reach the account. Local progress is kept
    /// either way; this only drives the "saved here, not synced yet" notice and its retry.
    @Published private(set) var hasSyncProblem = false

    private let defaults: UserDefaults
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder
    private let cloudSyncer: any RoutineDaySyncing
    private var namespace: String
    private var authenticatedUserID: String?

    init(
        defaults: UserDefaults = .standard,
        userID: String? = nil,
        cloudSyncer: any RoutineDaySyncing = RoutineDayCloudSyncer()
    ) {
        self.defaults = defaults
        self.cloudSyncer = cloudSyncer
        authenticatedUserID = Self.normalized(userID)
        namespace = Self.namespace(for: userID)

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        self.encoder = encoder
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        self.decoder = decoder
        state = Self.load(defaults: defaults, decoder: decoder, namespace: namespace)
    }

    var streakHistory: RoutineStreakHistory { state.streakHistory }

    func applyAuthenticatedUserID(_ userID: String?) {
        let nextID = Self.normalized(userID)
        let nextNamespace = Self.namespace(for: nextID)
        guard nextNamespace != namespace else {
            retryPendingSyncs()
            return
        }

        authenticatedUserID = nextID
        namespace = nextNamespace
        state = Self.load(defaults: defaults, decoder: decoder, namespace: namespace)
        lastCompletionOutcome = nil
        retryPendingSyncs()
    }

    func resolvedRoutine(
        from baseRoutine: Routine,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> Routine {
        let key = RoutineDateKey.value(for: now, calendar: calendar)
        let day = state.daysByKey[key] ?? .empty(dateKey: key, now: now)
        let completionByTaskID = Dictionary(uniqueKeysWithValues: day.completions.map { ($0.taskID, $0) })
        let skippedIDs = Set(day.skippedTaskIDs)

        var resolved = baseRoutine
        resolved.mode = day.mode
        resolved.activeMinimumTaskIDs = day.minimumTaskIDs
        resolved.tasks = baseRoutine.tasks.map { task in
            var updated = task
            if let completion = completionByTaskID[task.id] {
                updated.status = .completed
                updated.completionTimestamp = completion.completedAt
            } else if task.status == .completed {
                updated.completionTimestamp = task.completionTimestamp ?? now
            } else if skippedIDs.contains(task.id) {
                updated.status = .skipped
                updated.completionTimestamp = nil
            } else if let reminderDate = day.reminderDates[task.id], reminderDate > now {
                updated.status = .upcoming
            } else if calendar.startOfDay(for: task.scheduledDate) > calendar.startOfDay(for: now) {
                updated.status = .upcoming
            } else {
                updated.status = .available
            }
            return updated
        }
        return resolved
    }

    @discardableResult
    func complete(
        taskID: String,
        in baseRoutine: Routine,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> RoutineCompletionOutcome? {
        let before = resolvedRoutine(from: baseRoutine, now: now, calendar: calendar)
        guard let task = before.tasks.first(where: { $0.id == taskID }) else { return nil }
        let dateKey = RoutineDateKey.value(for: now, calendar: calendar)
        var day = state.daysByKey[dateKey] ?? .empty(dateKey: dateKey, now: now)
        let completionID = RoutineCompletion.id(taskID: task.id, dateKey: dateKey)
        let alreadyCompleted = task.isComplete || day.completions.contains { $0.id == completionID }

        if !alreadyCompleted {
            day.completions.append(
                RoutineCompletion(
                    id: completionID,
                    taskID: task.id,
                    sourceTaskID: task.sourceTaskID,
                    completedAt: now,
                    dateKey: dateKey,
                    xpAwarded: task.xpValue,
                    source: task.source
                )
            )
            day.skippedTaskIDs.removeAll { $0 == task.id }
            day.reminderDates.removeValue(forKey: task.id)
            NotificationCenter.default.post(name: .aiscendActionCompleted, object: nil)
        }

        day.updatedAt = now
        state.daysByKey[dateKey] = day
        let after = resolvedRoutine(from: baseRoutine, now: now, calendar: calendar)
        let previousQualification = day.qualification
        updateQualification(for: after, dateKey: dateKey, now: now, calendar: calendar)
        let refreshed = resolvedRoutine(from: baseRoutine, now: now, calendar: calendar)
        let next = NextAscensionTaskEngine().nextTask(in: refreshed, now: now, calendar: calendar)
        let qualification = state.daysByKey[dateKey]?.qualification ?? .pending
        let didCompleteRoutine = !previousQualification.qualifiesForStreak && qualification.qualifiesForStreak

        let outcome = RoutineCompletionOutcome(
            id: completionID,
            taskTitle: task.title,
            xpAwarded: alreadyCompleted ? 0 : task.xpValue,
            previousProgress: before.progress,
            currentProgress: refreshed.progress,
            nextTaskTitle: next?.title,
            didCreateCompletion: !alreadyCompleted,
            didCompleteRoutine: didCompleteRoutine,
            didExtendStreak: didCompleteRoutine,
            streakDays: state.streakHistory.currentStreak
        )
        lastCompletionOutcome = outcome
        persist()
        queueSync(dateKey: dateKey)
        refreshWidgetSnapshot(dateKey: dateKey)
        return outcome
    }

    func skip(
        taskID: String,
        in baseRoutine: Routine,
        now: Date = .now,
        calendar: Calendar = .current
    ) {
        let key = RoutineDateKey.value(for: now, calendar: calendar)
        var day = state.daysByKey[key] ?? .empty(dateKey: key, now: now)
        guard !day.completions.contains(where: { $0.taskID == taskID }) else { return }
        if !day.skippedTaskIDs.contains(taskID) { day.skippedTaskIDs.append(taskID) }
        day.reminderDates.removeValue(forKey: taskID)
        day.updatedAt = now
        state.daysByKey[key] = day
        updateQualification(
            for: resolvedRoutine(from: baseRoutine, now: now, calendar: calendar),
            dateKey: key,
            now: now,
            calendar: calendar
        )
        persist()
        queueSync(dateKey: key)
        refreshWidgetSnapshot(dateKey: key)
    }

    func remindLater(
        taskID: String,
        in baseRoutine: Routine,
        reminderDate: Date,
        now: Date = .now,
        calendar: Calendar = .current
    ) {
        let key = RoutineDateKey.value(for: now, calendar: calendar)
        var day = state.daysByKey[key] ?? .empty(dateKey: key, now: now)
        guard !day.completions.contains(where: { $0.taskID == taskID }) else { return }
        day.reminderDates[taskID] = reminderDate
        day.updatedAt = now
        state.daysByKey[key] = day
        persist()
        queueSync(dateKey: key)
        _ = baseRoutine
    }

    func startMinimumRoutine(
        in baseRoutine: Routine,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> [RoutineTask] {
        let resolved = resolvedRoutine(from: baseRoutine, now: now, calendar: calendar)
        let tasks = MinimumRoutineEngine().tasks(from: resolved, now: now, calendar: calendar)
        guard !tasks.isEmpty else { return [] }

        let key = RoutineDateKey.value(for: now, calendar: calendar)
        var day = state.daysByKey[key] ?? .empty(dateKey: key, now: now)
        day.mode = .minimum
        day.minimumTaskIDs = tasks.map(\.id)
        day.updatedAt = now
        state.daysByKey[key] = day
        updateQualification(
            for: resolvedRoutine(from: baseRoutine, now: now, calendar: calendar),
            dateKey: key,
            now: now,
            calendar: calendar
        )
        persist()
        queueSync(dateKey: key)
        refreshWidgetSnapshot(dateKey: key)
        return tasks
    }

    /// Undo for both a completion and a skip, so the task is open again today.
    func reopen(
        taskID: String,
        in baseRoutine: Routine,
        now: Date = .now,
        calendar: Calendar = .current
    ) {
        let key = RoutineDateKey.value(for: now, calendar: calendar)
        guard var day = state.daysByKey[key] else { return }
        let hadRecord = day.completions.contains { $0.taskID == taskID } || day.skippedTaskIDs.contains(taskID)
        guard hadRecord else { return }
        day.completions.removeAll { $0.taskID == taskID }
        day.skippedTaskIDs.removeAll { $0 == taskID }
        day.updatedAt = now
        state.daysByKey[key] = day
        updateQualification(
            for: resolvedRoutine(from: baseRoutine, now: now, calendar: calendar),
            dateKey: key,
            now: now,
            calendar: calendar
        )
        if lastCompletionOutcome?.id == RoutineCompletion.id(taskID: taskID, dateKey: key) {
            lastCompletionOutcome = nil
        }
        persist()
        queueSync(dateKey: key)
        refreshWidgetSnapshot(dateKey: key)
    }

    /// Leaves the short version for today. Completions made meanwhile are kept.
    func exitMinimumRoutine(
        in baseRoutine: Routine,
        now: Date = .now,
        calendar: Calendar = .current
    ) {
        let key = RoutineDateKey.value(for: now, calendar: calendar)
        guard var day = state.daysByKey[key], day.mode == .minimum else { return }
        day.mode = .standard
        day.minimumTaskIDs = []
        day.updatedAt = now
        state.daysByKey[key] = day
        updateQualification(
            for: resolvedRoutine(from: baseRoutine, now: now, calendar: calendar),
            dateKey: key,
            now: now,
            calendar: calendar
        )
        persist()
        queueSync(dateKey: key)
        refreshWidgetSnapshot(dateKey: key)
    }

    func dismissCompletionOutcome() {
        lastCompletionOutcome = nil
    }

    /// Re-sends every day that hasn't reached the account yet. True once all of them have.
    /// Firestore holds writes while offline, so this can wait until a connection returns.
    @discardableResult
    func retrySync() async -> Bool {
        var allSent = true
        for key in state.pendingSyncDateKeys {
            if await !send(dateKey: key) { allSent = false }
        }
        return allSent
    }

    func weeklyQualifiedDays(
        now: Date = .now,
        calendar: Calendar = .current
    ) -> Int {
        let today = calendar.startOfDay(for: now)
        let validKeys = Set((0..<7).compactMap { offset in
            calendar.date(byAdding: .day, value: -offset, to: today)
                .map { RoutineDateKey.value(for: $0, calendar: calendar) }
        })
        return state.streakHistory.days.filter {
            validKeys.contains($0.dateKey) && $0.qualification.qualifiesForStreak
        }.count
    }

    /// Days this calendar week (today included) on which every scheduled step of the
    /// standard routine was ticked off. Only recorded days count; minimum days don't.
    func fullyCompletedDays(
        inWeekOf now: Date = .now,
        calendar: Calendar = .current
    ) -> Int {
        Self.fullyCompletedDays(in: state, inWeekOf: now, calendar: calendar)
    }

    /// The same count read straight from saved state, for screens (Home) that don't own the store.
    static func fullyCompletedDays(
        userID: String?,
        defaults: UserDefaults = .standard,
        inWeekOf now: Date = .now,
        calendar: Calendar = .current
    ) -> Int {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let state = load(defaults: defaults, decoder: decoder, namespace: namespace(for: normalized(userID)))
        return fullyCompletedDays(in: state, inWeekOf: now, calendar: calendar)
    }

    private static func fullyCompletedDays(
        in state: RoutinePersistedState,
        inWeekOf now: Date,
        calendar: Calendar
    ) -> Int {
        guard let week = calendar.dateInterval(of: .weekOfYear, for: now) else { return 0 }
        let today = calendar.startOfDay(for: now)
        var keys: Set<String> = []
        var day = week.start
        while day <= today {
            keys.insert(RoutineDateKey.value(for: day, calendar: calendar))
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return state.daysByKey.values.filter {
            keys.contains($0.dateKey)
                && $0.mode == .standard
                && $0.totalScheduledTaskCount > 0
                && $0.completedMeaningfulTaskCount >= $0.totalScheduledTaskCount
        }.count
    }

    private func updateQualification(
        for routine: Routine,
        dateKey: String,
        now: Date,
        calendar: Calendar
    ) {
        var day = state.daysByKey[dateKey] ?? .empty(dateKey: dateKey, now: now)
        let qualification = RoutineQualificationEngine().qualification(for: routine)
        day.qualification = qualification
        day.completedMeaningfulTaskCount = routine.activeTasks.filter(\.isComplete).count
        day.totalScheduledTaskCount = routine.activeTasks.count
        day.updatedAt = now
        state.daysByKey[dateKey] = day

        let streakDay = RoutineStreakDay(
            dateKey: dateKey,
            qualification: qualification,
            completedMeaningfulTaskCount: day.completedMeaningfulTaskCount,
            totalScheduledTaskCount: day.totalScheduledTaskCount,
            mode: day.mode,
            evaluatedAt: now
        )
        state.streakHistory = RoutineStreakEngine().history(
            replacing: streakDay,
            in: state.streakHistory,
            now: now,
            calendar: calendar
        )
    }

    private func refreshWidgetSnapshot(dateKey: String) {
        guard let day = state.daysByKey[dateKey] else { return }
        WidgetBridge.shared.updateRoutine(
            dateKey: dateKey,
            completed: day.completedMeaningfulTaskCount,
            total: day.totalScheduledTaskCount,
            streakDays: state.streakHistory.currentStreak
        )
    }

    private func queueSync(dateKey: String) {
        guard authenticatedUserID != nil, state.daysByKey[dateKey] != nil else { return }
        if !state.pendingSyncDateKeys.contains(dateKey) {
            state.pendingSyncDateKeys.append(dateKey)
            persist()
        }

        Task { await send(dateKey: dateKey) }
    }

    /// Sends the day as it is now. Local state stays authoritative: a failure keeps the
    /// date pending for the next change, launch or retry, and nothing is overwritten.
    @discardableResult
    private func send(dateKey: String) async -> Bool {
        guard let userID = authenticatedUserID, let day = state.daysByKey[dateKey] else { return false }
        do {
            try await cloudSyncer.sync(day: day, userID: userID)
            guard authenticatedUserID == userID else { return false }
            markSynced(day)
            return true
        } catch {
            guard authenticatedUserID == userID else { return false }
            if !state.pendingSyncDateKeys.contains(dateKey) {
                state.pendingSyncDateKeys.append(dateKey)
                persist()
            }
            hasSyncProblem = true
            return false
        }
    }

    private func retryPendingSyncs() {
        state.pendingSyncDateKeys.forEach(queueSync(dateKey:))
    }

    /// Clears the date only if nothing changed on it while this copy was in flight;
    /// otherwise the newer write still owes the account its update.
    private func markSynced(_ sent: RoutineDayState) {
        guard state.daysByKey[sent.dateKey] == sent else { return }
        state.pendingSyncDateKeys.removeAll { $0 == sent.dateKey }
        if state.pendingSyncDateKeys.isEmpty {
            hasSyncProblem = false
        }
        persist()
    }

    private func persist() {
        guard let data = try? encoder.encode(state) else { return }
        defaults.set(data, forKey: storageKey)
    }

    private var storageKey: String { "aiscend.todayRoutine.v1.\(namespace)" }

    private static func load(
        defaults: UserDefaults,
        decoder: JSONDecoder,
        namespace: String
    ) -> RoutinePersistedState {
        let key = "aiscend.todayRoutine.v1.\(namespace)"
        guard let data = defaults.data(forKey: key),
              let state = try? decoder.decode(RoutinePersistedState.self, from: data) else {
            return .empty
        }
        return state
    }

    private static func normalized(_ userID: String?) -> String? {
        guard let value = userID?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else {
            return nil
        }
        return value
    }

    private static func namespace(for userID: String?) -> String {
        normalized(userID) ?? "guest"
    }
}

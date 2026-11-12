//
//  DailyCheckInStore.swift
//  AIscend
//
//  Created by Codex on 4/8/26.
//

import Foundation
import SwiftUI
#if canImport(FirebaseFirestore)
import FirebaseFirestore
#endif

enum DailyCheckInMood: String, CaseIterable, Codable, Identifiable, Sendable {
    case lockedIn
    case steady
    case resetting

    var id: String { rawValue }

    var title: String {
        switch self {
        case .lockedIn:
            "Locked In"
        case .steady:
            "Steady"
        case .resetting:
            "Resetting"
        }
    }

    var subtitle: String {
        switch self {
        case .lockedIn:
            "Momentum is clean and execution is controlled."
        case .steady:
            "The day is under control and the chain stays intact."
        case .resetting:
            "Today is about recovering discipline, not forcing perfection."
        }
    }
}

struct DailyCheckInRecord: Codable, Hashable, Identifiable, Sendable {
    let ymd: String
    let mood: DailyCheckInMood
    let note: String
    let routineCompleted: Bool
    let selfCareCompleted: Bool
    let createdAt: Date

    var id: String { ymd }

    init(
        ymd: String,
        mood: DailyCheckInMood,
        note: String,
        routineCompleted: Bool,
        selfCareCompleted: Bool,
        createdAt: Date
    ) {
        self.ymd = ymd
        self.mood = mood
        self.note = note
        self.routineCompleted = routineCompleted
        self.selfCareCompleted = selfCareCompleted
        self.createdAt = createdAt
    }

    private enum CodingKeys: String, CodingKey {
        case ymd
        case mood
        case note
        case routineCompleted
        case selfCareCompleted
        case createdAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        ymd = try container.decode(String.self, forKey: .ymd)
        mood = try container.decode(DailyCheckInMood.self, forKey: .mood)
        note = try container.decodeIfPresent(String.self, forKey: .note) ?? ""
        routineCompleted = try container.decodeIfPresent(Bool.self, forKey: .routineCompleted) ?? false
        selfCareCompleted = try container.decodeIfPresent(Bool.self, forKey: .selfCareCompleted) ?? false
        createdAt = try container.decode(Date.self, forKey: .createdAt)
    }
}

extension Notification.Name {
    /// Posted whenever the user completes a real action (routine step, task, growth action).
    /// Completing any action locks today's streak day — no manual check-in required.
    static let aiscendActionCompleted = Notification.Name("aiscend.actionCompleted")
}

struct DailyCheckInOutcome: Sendable {
    let record: DailyCheckInRecord
    let snapshot: StreakSnapshot
    let wasNewCheckIn: Bool
}

@MainActor
final class DailyCheckInStore: ObservableObject {
    private enum Keys {
        static let records = "aiscend.dailyCheckIn.records"
        static let streakState = "aiscend.dailyCheckIn.streakState"
    }

    @Published private(set) var recordsByDay: [String: DailyCheckInRecord] = [:]
    @Published private(set) var snapshot: StreakSnapshot
    @Published private(set) var streakState: StreakState

    private let defaults: UserDefaults
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder
    private let streakManager: StreakManager
    private var usedFreezeRecently = false
    private var authenticatedUserID: String?
    private var actionObserver: NSObjectProtocol?
#if canImport(FirebaseFirestore)
    private let firestore = Firestore.firestore()
#endif

    init(
        defaults: UserDefaults = .standard,
        streakManager: StreakManager = StreakManager()
    ) {
        self.defaults = defaults
        self.streakManager = streakManager

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        self.encoder = encoder

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        self.decoder = decoder

        let loadedRecords: [String: DailyCheckInRecord]
        if let data = defaults.data(forKey: Keys.records),
           let decoded = try? decoder.decode([String: DailyCheckInRecord].self, from: data) {
            loadedRecords = decoded
        } else {
            loadedRecords = [:]
        }

        let loadedState: StreakState
        if let data = defaults.data(forKey: Keys.streakState),
           let decoded = try? decoder.decode(StreakState.self, from: data) {
            loadedState = decoded
        } else {
            loadedState = streakManager.bootstrapState(from: loadedRecords)
        }

        let reconciliation = streakManager.reconcile(state: loadedState)

        self.recordsByDay = loadedRecords
        self.streakState = reconciliation.state
        self.usedFreezeRecently = reconciliation.usedFreezeRecently
        self.snapshot = streakManager.makeSnapshot(
            from: loadedRecords,
            state: reconciliation.state,
            usedFreezeRecently: reconciliation.usedFreezeRecently
        )

        persist()

        actionObserver = NotificationCenter.default.addObserver(
            forName: .aiscendActionCompleted,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                _ = self?.recordCompletedAction()
            }
        }
    }

    deinit {
        if let actionObserver {
            NotificationCenter.default.removeObserver(actionObserver)
        }
    }

    var hasCheckedInToday: Bool {
        recordsByDay[Self.ymd(for: .now)] != nil
    }

    func applyAuthenticatedUserID(_ userID: String?) {
        let normalizedID = userID?.trimmingCharacters(in: .whitespacesAndNewlines)
        let nextUserID = normalizedID?.isEmpty == false ? normalizedID : nil
        guard authenticatedUserID != nextUserID else { return }

        authenticatedUserID = nextUserID
        persist()
    }

    func record(for date: Date) -> DailyCheckInRecord? {
        recordsByDay[Self.ymd(for: date)]
    }

    func checkInToday(
        mood: DailyCheckInMood,
        note: String,
        routineCompleted: Bool,
        selfCareCompleted: Bool
    ) -> DailyCheckInOutcome {
        refreshForCurrentDate()

        let key = Self.ymd(for: .now)
        let cleanNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        let wasNewCheckIn = recordsByDay[key] == nil

        let record = DailyCheckInRecord(
            ymd: key,
            mood: mood,
            note: cleanNote,
            routineCompleted: routineCompleted,
            selfCareCompleted: selfCareCompleted,
            createdAt: .now
        )

        recordsByDay[key] = record
        streakState = streakManager.recordCheckIn(state: streakState)
        usedFreezeRecently = false

        let updatedSnapshot = streakManager.makeSnapshot(
            from: recordsByDay,
            state: streakState,
            usedFreezeRecently: usedFreezeRecently
        )
        snapshot = updatedSnapshot
        persist()
        WidgetBridge.shared.updateCheckIn(streakDays: updatedSnapshot.currentStreak, checkedInToday: true)
        ReviewMoments.shared.celebrateStreak(updatedSnapshot.currentStreak)
        publishWidgetWeek()

        return DailyCheckInOutcome(
            record: record,
            snapshot: updatedSnapshot,
            wasNewCheckIn: wasNewCheckIn
        )
    }

    /// Locks today's streak day because the user completed an action. Idempotent per day,
    /// and never overwrites a richer record (mood / note) that already exists for today.
    @discardableResult
    func recordCompletedAction(now: Date = .now) -> Bool {
        refreshForCurrentDate(now: now)

        let key = Self.ymd(for: now)
        if let existing = recordsByDay[key] {
            guard !existing.routineCompleted else { return false }
            recordsByDay[key] = DailyCheckInRecord(
                ymd: existing.ymd,
                mood: existing.mood,
                note: existing.note,
                routineCompleted: true,
                selfCareCompleted: existing.selfCareCompleted,
                createdAt: existing.createdAt
            )
        } else {
            recordsByDay[key] = DailyCheckInRecord(
                ymd: key,
                mood: .lockedIn,
                note: "",
                routineCompleted: true,
                selfCareCompleted: false,
                createdAt: now
            )
        }

        streakState = streakManager.recordCheckIn(state: streakState, now: now)
        usedFreezeRecently = false
        snapshot = streakManager.makeSnapshot(
            from: recordsByDay,
            state: streakState,
            usedFreezeRecently: usedFreezeRecently,
            now: now
        )
        persist()
        WidgetBridge.shared.updateCheckIn(streakDays: snapshot.currentStreak, checkedInToday: true)
        ReviewMoments.shared.celebrateStreak(snapshot.currentStreak)
        publishWidgetWeek(now: now)
        return true
    }

    func claimWeeklyReward(
        _ tier: WeeklyStreakRewardTier,
        isPremium: Bool,
        now: Date = .now
    ) -> WeeklyRewardClaimOutcome? {
        refreshForCurrentDate(now: now)

        guard let result = streakManager.claimWeeklyReward(
            state: streakState,
            records: recordsByDay,
            tier: tier,
            isPremium: isPremium,
            now: now
        ) else {
            return nil
        }

        let bonusScans = tier.bonusScanGrant(isPremium: isPremium)
        PremiumAccessManager.shared.grantBonusScans(bonusScans)
        streakState = result.state
        usedFreezeRecently = false
        let updatedSnapshot = streakManager.makeSnapshot(
            from: recordsByDay,
            state: streakState,
            usedFreezeRecently: usedFreezeRecently,
            now: now
        )
        snapshot = updatedSnapshot
        persist()

        return WeeklyRewardClaimOutcome(
            claim: result.claim,
            grantedFreezes: result.grantedFreezes,
            grantedBonusScans: bonusScans,
            snapshot: updatedSnapshot
        )
    }

    func recentRecords(limit: Int = 7) -> [DailyCheckInRecord] {
        recordsByDay.values
            .sorted(by: { $0.ymd > $1.ymd })
            .prefix(limit)
            .map { $0 }
    }

    func completionCount(days: Int, now: Date = .now) -> Int {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)

        return (0..<days).reduce(into: 0) { partialResult, offset in
            guard let date = calendar.date(byAdding: .day, value: -offset, to: today) else {
                return
            }

            let key = Self.ymd(for: date)
            if recordsByDay[key] != nil {
                partialResult += 1
            }
        }
    }

    func routineCompletionCount(days: Int, now: Date = .now) -> Int {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)

        return (0..<days).reduce(into: 0) { partialResult, offset in
            guard let date = calendar.date(byAdding: .day, value: -offset, to: today) else {
                return
            }

            let key = Self.ymd(for: date)
            if recordsByDay[key]?.routineCompleted == true {
                partialResult += 1
            }
        }
    }

    func refreshForCurrentDate(now: Date = .now) {
        let reconciliation = streakManager.reconcile(state: streakState, now: now)
        streakState = reconciliation.state
        usedFreezeRecently = reconciliation.usedFreezeRecently
        snapshot = streakManager.makeSnapshot(
            from: recordsByDay,
            state: streakState,
            usedFreezeRecently: usedFreezeRecently,
            now: now
        )
        persist()
        WidgetBridge.shared.updateCheckIn(streakDays: snapshot.currentStreak, checkedInToday: snapshot.checkedInToday)
        publishWidgetWeek()
    }

    /// Mirrors this week's Mon–Sun statuses and the last 140 days of check-ins into the
    /// widget snapshot (week dots + consistency grid).
    private func publishWidgetWeek(now: Date = .now) {
        let days = snapshot.weeklyProgress.days
        guard days.count == 7, let monday = days.first?.date else { return }
        let calendar = Calendar.current
        let week = WidgetWeekSnapshot(
            weekStart: calendar.startOfDay(for: monday),
            days: days.map { WidgetDayStatus(rawValue: $0.status.rawValue) ?? .future }
        )
        let today = calendar.startOfDay(for: now)
        let consistency: [Bool] = (0..<140).reversed().map { offset in
            guard let day = calendar.date(byAdding: .day, value: -offset, to: today) else { return false }
            return recordsByDay[Self.ymd(for: day)] != nil
        }
        WidgetBridge.shared.updateWeek(week, consistency: consistency)
    }

    private func persist() {
        guard let encodedRecords = try? encoder.encode(recordsByDay),
              let encodedState = try? encoder.encode(streakState) else {
            return
        }

        defaults.set(encodedRecords, forKey: Keys.records)
        defaults.set(encodedState, forKey: Keys.streakState)
        persistRemoteIfAvailable()
    }

    private func persistRemoteIfAvailable() {
#if canImport(FirebaseFirestore)
        guard let authenticatedUserID else { return }

        let userRef = firestore.collection("Users").document(authenticatedUserID)
        let batch = firestore.batch()

        batch.setData(
            Self.firestoreStatePayload(state: streakState, snapshot: snapshot),
            forDocument: userRef.collection("dailyCheckIn").document("streakState"),
            merge: true
        )

        for record in recordsByDay.values {
            batch.setData(
                Self.firestoreRecordPayload(record),
                forDocument: userRef.collection("dailyCheckIns").document(record.ymd),
                merge: true
            )
        }

        batch.commit { _ in
            // Local state remains authoritative if network persistence is unavailable.
        }
#endif
    }

#if canImport(FirebaseFirestore)
    private nonisolated static func firestoreStatePayload(
        state: StreakState,
        snapshot: StreakSnapshot
    ) -> [String: Any] {
        [
            "currentStreak": state.streak,
            "bestStreak": state.longest,
            "lastCompletedDateKey": state.lastDate as Any,
            "freezesRemaining": state.freezes,
            "freezeUsageHistory": state.freezeUsageHistory.map { usage in
                [
                    "protectedDate": usage.protectedDate,
                    "usedAt": Timestamp(date: usage.usedAt),
                    "streakPreserved": usage.streakPreserved
                ] as [String: Any]
            },
            "weeklyRewardsClaimed": state.weeklyRewardsClaimed.map { claim in
                [
                    "weekStart": claim.weekStart,
                    "tier": claim.tier.rawValue,
                    "claimedAt": Timestamp(date: claim.claimedAt)
                ] as [String: Any]
            },
            "weeklyCompletedDays": snapshot.weeklyProgress.completedDays,
            "weeklyProgressWeekStart": snapshot.weeklyProgress.weekStart,
            "weeklyProgressWeekEnd": snapshot.weeklyProgress.weekEnd,
            "updatedAt": FieldValue.serverTimestamp()
        ]
    }

    private nonisolated static func firestoreRecordPayload(_ record: DailyCheckInRecord) -> [String: Any] {
        [
            "ymd": record.ymd,
            "mood": record.mood.rawValue,
            "note": record.note,
            "routineCompleted": record.routineCompleted,
            "selfCareCompleted": record.selfCareCompleted,
            "createdAt": Timestamp(date: record.createdAt),
            "updatedAt": FieldValue.serverTimestamp()
        ]
    }
#endif

    /// Day key in the user's calendar. Called from 60+ places, many inside day loops,
    /// so it avoids building a DateFormatter per call.
    nonisolated static func ymd(for date: Date) -> String {
        AIscendDayKey.string(for: date)
    }

    nonisolated static func date(from ymd: String) -> Date? {
        AIscendDayKey.date(from: ymd)
    }
}

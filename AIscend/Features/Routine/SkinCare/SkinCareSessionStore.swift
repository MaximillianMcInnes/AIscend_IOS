//
//  SkinCareSessionStore.swift
//  AIscend
//
//  What a skin care session keeps between launches, per account: where the current
//  step's timer was (so a killed app resumes mid-step), the user's own product name
//  for each step, and a morning / evening history. Step ticks stay in the Routine
//  tab's own store; this only adds what that store doesn't know. Backed up by
//  AccountBackup as `skinCareSessions`.
//

import Foundation

struct SkinCareSessionProgress: Codable, Equatable {
    /// "yyyy-MM-dd" of the day the session started; a new day starts fresh.
    var dayKey: String
    var startedAt: Date
    var stepID: String
    var phaseIndex: Int
    var remaining: Int
    /// Set while the countdown runs, so time spent away still counts.
    var phaseEndDate: Date?
    var hasStarted: Bool
}

struct SkinCareSessionRecord: Codable, Equatable, Identifiable {
    let dayKey: String
    let period: String
    let finishedAt: Date
    let stepsDone: Int
    let stepCount: Int
    let seconds: Int

    var id: String { "\(dayKey).\(period)" }
}

struct SkinCareSessionSaved: Codable, Equatable {
    /// Keyed by `SkinCareSessionPeriod.rawValue`.
    var progress: [String: SkinCareSessionProgress] = [:]
    /// Step id → the product the user uses for it.
    var productNames: [String: String] = [:]
    var history: [SkinCareSessionRecord] = []
}

enum SkinCareSessionStore {
    static let maxHistory = 400
    static let maxProductName = 60

    static func storageKey(_ namespace: String) -> String { "aiscend.skincare.sessions.v1.\(namespace)" }

    static func load(namespace: String, defaults: UserDefaults = .standard) -> SkinCareSessionSaved {
        defaults.data(forKey: storageKey(namespace)).flatMap(decode) ?? SkinCareSessionSaved()
    }

    @MainActor
    static func save(_ saved: SkinCareSessionSaved, namespace: String, defaults: UserDefaults = .standard) {
        guard let data = encode(saved) else { return }
        defaults.set(data, forKey: storageKey(namespace))
        AccountBackup.shared.scheduleUpload(.skinCareSessions, namespace: namespace, data: data)
    }

    /// Today's unfinished session for `period`, if there is one.
    static func resumable(
        _ period: SkinCareSessionPeriod,
        in saved: SkinCareSessionSaved,
        now: Date = .now
    ) -> SkinCareSessionProgress? {
        guard let progress = saved.progress[period.rawValue],
              progress.dayKey == HydrationDayKey.value(for: now) else { return nil }
        return progress
    }

    /// Adds today's finished session (one per period a day; a re-run replaces it) and
    /// clears the resume point.
    static func recordFinish(
        _ period: SkinCareSessionPeriod,
        stepsDone: Int,
        stepCount: Int,
        startedAt: Date,
        in saved: inout SkinCareSessionSaved,
        now: Date = .now
    ) {
        let record = SkinCareSessionRecord(
            dayKey: HydrationDayKey.value(for: now),
            period: period.rawValue,
            finishedAt: now,
            stepsDone: stepsDone,
            stepCount: stepCount,
            seconds: max(Int(now.timeIntervalSince(startedAt)), 0)
        )
        saved.history.removeAll { $0.id == record.id }
        saved.history.insert(record, at: 0)
        saved.history = Array(saved.history.prefix(maxHistory))
        saved.progress[period.rawValue] = nil
    }

    /// Finished sessions for `period` in the 7 days ending `now`.
    static func countThisWeek(_ period: SkinCareSessionPeriod, in saved: SkinCareSessionSaved, now: Date = .now, calendar: Calendar = .current) -> Int {
        let days = Set((0..<7).compactMap { calendar.date(byAdding: .day, value: -$0, to: now) }.map(HydrationDayKey.value))
        return saved.history.filter { $0.period == period.rawValue && days.contains($0.dayKey) }.count
    }

    static func cleanProductName(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : String(trimmed.prefix(maxProductName))
    }

    /// Union of two saved copies: history by day and period (later finish wins), product
    /// names and resume points from this device first, the backup filling the gaps.
    static func mergedBackup(local: Data?, remote: Data) -> Data? {
        guard let theirs = decode(remote) else { return nil }
        let ours = local.flatMap(decode) ?? SkinCareSessionSaved()
        var byID: [String: SkinCareSessionRecord] = [:]
        for record in theirs.history + ours.history {
            if let kept = byID[record.id], kept.finishedAt > record.finishedAt { continue }
            byID[record.id] = record
        }
        let merged = SkinCareSessionSaved(
            progress: ours.progress.merging(theirs.progress) { mine, _ in mine },
            productNames: ours.productNames.merging(theirs.productNames) { mine, _ in mine },
            history: Array(byID.values.sorted { $0.finishedAt > $1.finishedAt }.prefix(maxHistory))
        )
        return encode(merged)
    }

    private static func decode(_ data: Data) -> SkinCareSessionSaved? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(SkinCareSessionSaved.self, from: data)
    }

    private static func encode(_ saved: SkinCareSessionSaved) -> Data? {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = .sortedKeys
        return try? encoder.encode(saved)
    }
}

//
//  GrowthMetricsCalculator.swift
//  AIscend
//

import Foundation

struct GrowthDayEvidence: Codable, Hashable, Identifiable, Sendable {
    let dateKey: String
    var meaningfulActionCount: Int
    var continuityActionCount: Int
    var scheduledCoreActionCount: Int
    var completedCoreActionCount: Int
    var mode: GrowthPlanMode

    var id: String { dateKey }

    var qualifiesForContinuity: Bool {
        continuityActionCount > 0
    }
}

struct GrowthMetricsSnapshot: Hashable, Sendable {
    let consistency: GrowthConsistencySummary
    let continuity: GrowthContinuityInfo
    let recoveryState: RecoveryState
    let consecutiveMissedDays: Int
}

struct GrowthMetricsCalculator: Sendable {
    func calculate(
        evidence: [GrowthDayEvidence],
        previousContinuity: GrowthContinuityInfo = .empty,
        now: Date = .now,
        timeZoneIdentifier: String,
        freshStartRequested: Bool = false
    ) -> GrowthMetricsSnapshot {
        let growthCalendar = GrowthCalendar(timeZoneIdentifier: timeZoneIdentifier)
        let todayKey = growthCalendar.dateKey(for: now)
        let byDate = mergedEvidence(evidence)
        let qualifyingKeys = Set(byDate.values.filter(\.qualifiesForContinuity).map(\.dateKey))
        let currentDays = currentContinuity(
            qualifyingKeys: qualifyingKeys,
            todayKey: todayKey,
            calendar: growthCalendar
        )
        let longestDays = longestContinuity(
            qualifyingKeys: qualifyingKeys,
            calendar: growthCalendar
        )
        let lastQualifiedKey = qualifyingKeys.max()
        let missedDays = consecutiveMissedDays(
            lastQualifiedDateKey: lastQualifiedKey,
            todayKey: todayKey,
            calendar: growthCalendar
        )
        let continuity = GrowthContinuityInfo(
            currentDays: currentDays,
            longestDays: max(previousContinuity.longestDays, longestDays, currentDays),
            lastQualifiedDateKey: lastQualifiedKey,
            graceDaysRemaining: previousContinuity.graceDaysRemaining,
            lastRecoveryAt: previousContinuity.lastRecoveryAt
        )
        let consistency = GrowthConsistencySummary(
            sevenDayRate: rate(
                over: 7,
                byDate: byDate,
                endingAt: todayKey,
                calendar: growthCalendar
            ),
            thirtyDayRate: rate(
                over: 30,
                byDate: byDate,
                endingAt: todayKey,
                calendar: growthCalendar
            ),
            ninetyDayRate: rate(
                over: 90,
                byDate: byDate,
                endingAt: todayKey,
                calendar: growthCalendar
            ),
            lifetimeQualifiedDays: qualifyingKeys.count,
            lifetimeMeaningfulActions: byDate.values.reduce(0) { $0 + max($1.meaningfulActionCount, 0) },
            lastCalculatedAt: now
        )
        let recovery = recoveryState(
            byDate: byDate,
            qualifyingKeys: qualifyingKeys,
            previousContinuity: previousContinuity,
            currentContinuity: continuity,
            missedDays: missedDays,
            todayKey: todayKey,
            calendar: growthCalendar,
            freshStartRequested: freshStartRequested
        )

        return GrowthMetricsSnapshot(
            consistency: consistency,
            continuity: continuity,
            recoveryState: recovery,
            consecutiveMissedDays: missedDays
        )
    }

    private func mergedEvidence(_ values: [GrowthDayEvidence]) -> [String: GrowthDayEvidence] {
        values.reduce(into: [:]) { result, value in
            guard !value.dateKey.isEmpty else { return }
            guard let existing = result[value.dateKey] else {
                result[value.dateKey] = value
                return
            }

            result[value.dateKey] = GrowthDayEvidence(
                dateKey: value.dateKey,
                meaningfulActionCount: max(existing.meaningfulActionCount, value.meaningfulActionCount),
                continuityActionCount: max(existing.continuityActionCount, value.continuityActionCount),
                scheduledCoreActionCount: max(existing.scheduledCoreActionCount, value.scheduledCoreActionCount),
                completedCoreActionCount: max(existing.completedCoreActionCount, value.completedCoreActionCount),
                mode: value.mode
            )
        }
    }

    private func currentContinuity(
        qualifyingKeys: Set<String>,
        todayKey: String,
        calendar: GrowthCalendar
    ) -> Int {
        let startKey: String
        if qualifyingKeys.contains(todayKey) {
            startKey = todayKey
        } else if let yesterday = calendar.addingDays(-1, to: todayKey), qualifyingKeys.contains(yesterday) {
            startKey = yesterday
        } else {
            return 0
        }

        var cursor = startKey
        var count = 0
        while qualifyingKeys.contains(cursor) {
            count += 1
            guard let previous = calendar.addingDays(-1, to: cursor) else { break }
            cursor = previous
        }
        return count
    }

    private func longestContinuity(
        qualifyingKeys: Set<String>,
        calendar: GrowthCalendar
    ) -> Int {
        let sorted = qualifyingKeys.sorted()
        guard !sorted.isEmpty else { return 0 }

        var longest = 0
        var current = 0
        var previous: String?
        for key in sorted {
            if let previous, calendar.addingDays(1, to: previous) == key {
                current += 1
            } else {
                current = 1
            }
            longest = max(longest, current)
            previous = key
        }
        return longest
    }

    private func consecutiveMissedDays(
        lastQualifiedDateKey: String?,
        todayKey: String,
        calendar: GrowthCalendar
    ) -> Int {
        guard
            let lastQualifiedDateKey,
            let gap = calendar.dayGap(from: lastQualifiedDateKey, to: todayKey),
            gap > 0
        else {
            return 0
        }

        // Today is still actionable and is never counted as a miss before its
        // local-day boundary closes.
        return max(gap - 1, 0)
    }

    private func rate(
        over requestedWindow: Int,
        byDate: [String: GrowthDayEvidence],
        endingAt todayKey: String,
        calendar: GrowthCalendar
    ) -> Double {
        guard
            let firstKey = byDate.keys.min(),
            let accountAge = calendar.dayGap(from: firstKey, to: todayKey),
            accountAge >= 0
        else {
            return 0
        }

        let window = min(requestedWindow, accountAge + 1)
        let keys = calendar.trailingDateKeys(endingAt: todayKey, count: window)
        guard !keys.isEmpty else { return 0 }
        let qualified = keys.filter { byDate[$0]?.qualifiesForContinuity == true }.count
        return min(max(Double(qualified) / Double(keys.count), 0), 1)
    }

    private func recoveryState(
        byDate: [String: GrowthDayEvidence],
        qualifyingKeys: Set<String>,
        previousContinuity: GrowthContinuityInfo,
        currentContinuity: GrowthContinuityInfo,
        missedDays: Int,
        todayKey: String,
        calendar: GrowthCalendar,
        freshStartRequested: Bool
    ) -> RecoveryState {
        if freshStartRequested || qualifyingKeys.isEmpty {
            return .freshStart
        }
        if missedDays >= 14 {
            return .longAbsence
        }
        if hasRepeatedFailurePattern(byDate: byDate, todayKey: todayKey, calendar: calendar) {
            return .repeatedFailure
        }
        if previousContinuity.currentDays >= 3, currentContinuity.currentDays == 0, missedDays > 0 {
            return .brokenContinuity
        }
        if missedDays >= 2 {
            return .missedMultiple
        }
        if missedDays == 1 {
            return .missedOnce
        }
        return .active
    }

    private func hasRepeatedFailurePattern(
        byDate: [String: GrowthDayEvidence],
        todayKey: String,
        calendar: GrowthCalendar
    ) -> Bool {
        guard let yesterday = calendar.addingDays(-1, to: todayKey) else { return false }
        let keys = calendar.trailingDateKeys(endingAt: yesterday, count: 7)
        let attempts = keys.compactMap { key -> Bool? in
            guard let day = byDate[key], day.scheduledCoreActionCount > 0 else { return nil }
            return day.qualifiesForContinuity
        }
        guard attempts.count >= 4 else { return false }

        let failedCount = attempts.filter { !$0 }.count
        var longestFailureRun = 0
        var currentFailureRun = 0
        for succeeded in attempts {
            if succeeded {
                currentFailureRun = 0
            } else {
                currentFailureRun += 1
                longestFailureRun = max(longestFailureRun, currentFailureRun)
            }
        }
        return failedCount >= 4 && longestFailureRun >= 3
    }
}

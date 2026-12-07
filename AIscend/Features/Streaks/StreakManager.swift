//
//  StreakManager.swift
//  AIscend
//
//  Created by Codex on 4/8/26.
//

import Foundation

struct StreakManager: Sendable {
    private let calendar = Calendar.current

    @MainActor
    func makeSnapshot(
        from records: [String: DailyCheckInRecord],
        state: StreakState,
        usedFreezeRecently: Bool = false,
        now: Date = .now,
        windowSize: Int = 28
    ) -> StreakSnapshot {
        let todayKey = DailyCheckInStore.ymd(for: now)
        let checkedInToday = records[todayKey] != nil
        let current = max(state.streak, 0)
        let next = nextMilestone(for: current)
        let freezeHistory = dedupedFreezeHistory(state.freezeUsageHistory)
        let weeklyProgress = weeklyCompletionProgress(
            from: records,
            state: state,
            now: now
        )

        return StreakSnapshot(
            currentStreak: current,
            bestStreak: max(state.longest, bestStreak(from: records.keys.sorted())),
            lastCompletedDateKey: state.lastDate,
            totalCheckIns: records.count,
            checkedInToday: checkedInToday,
            freezesRemaining: max(state.freezes, 0),
            usedFreezeRecently: usedFreezeRecently,
            freezeUsageHistory: freezeHistory,
            lastFreezeUsedDate: freezeHistory.max(by: { $0.usedAt < $1.usedAt })?.protectedDate,
            nextMilestone: next,
            progressToNextMilestone: progressToNextMilestone(current: current, next: next),
            recentDays: recentDays(from: records, state: state, now: now, windowSize: windowSize),
            lastCheckInDate: lastCheckInDate(from: records),
            perfectWeeks: perfectWeeks(from: records, now: now),
            recentCompletionRate: recentCompletionRate(from: records, now: now),
            weeklyProgress: weeklyProgress
        )
    }

    @MainActor
    func bootstrapState(from records: [String: DailyCheckInRecord], now: Date = .now) -> StreakState {
        let sortedKeys = records.keys.sorted()
        let best = bestStreak(from: sortedKeys)
        let streak = currentStreakFromRecords(records, now: now)

        return StreakState(
            streak: streak,
            lastDate: sortedKeys.last,
            longest: max(best, streak),
            freezes: StreakState.default.freezes,
            freezeUsageHistory: [],
            weeklyRewardsClaimed: []
        )
    }

    func reconcile(
        state: StreakState,
        now: Date = .now
    ) -> (state: StreakState, usedFreezeRecently: Bool) {
        var updated = state
        var usedFreezeRecently = false
        let todayKey = DailyCheckInStore.ymd(for: now)
        updated.freezeUsageHistory = dedupedFreezeHistory(updated.freezeUsageHistory)
        updated.weeklyRewardsClaimed = dedupedWeeklyRewardClaims(updated.weeklyRewardsClaimed)
        refundWastedFreezes(in: &updated)

        guard let lastDate = updated.lastDate else {
            return (updated, false)
        }

        guard lastDate != todayKey else {
            return (updated, false)
        }

        guard let gap = uncoveredGapDays(since: lastDate, now: now), gap > 0 else {
            return (updated, false)
        }

        // A freeze only helps if every missed day can be covered. Too few freezes and the
        // streak breaks anyway, so keep them for next time instead of burning them for nothing.
        guard updated.freezes >= gap else {
            updated.streak = 0
            updated.lastDate = nil
            return (updated, false)
        }

        let preservedStreak = max(updated.streak, 0)
        for offset in 1...gap {
            guard let coveredDate = coveredDate(from: lastDate, offset: offset) else { continue }
            updated.freezes -= 1
            usedFreezeRecently = true
            updated.lastDate = coveredDate
            updated.freezeUsageHistory.append(
                StreakFreezeUsage(
                    protectedDate: coveredDate,
                    usedAt: now,
                    streakPreserved: preservedStreak
                )
            )
        }

        updated.longest = max(updated.longest, updated.streak)
        updated.freezeUsageHistory = dedupedFreezeHistory(updated.freezeUsageHistory)
        return (updated, usedFreezeRecently)
    }

    func recordCheckIn(
        state: StreakState,
        now: Date = .now
    ) -> StreakState {
        var updated = state
        let todayKey = DailyCheckInStore.ymd(for: now)

        if updated.lastDate == todayKey {
            return updated
        }

        if let lastDate = updated.lastDate,
           let gap = dayGap(from: lastDate, to: todayKey),
           gap == 1 {
            updated.streak += 1
        } else {
            updated.streak = max(updated.streak, 0) + 1
        }

        updated.lastDate = todayKey
        if updated.streak >= KickstartChallenge.goalDays, updated.longest < KickstartChallenge.goalDays {
            updated.freezes += KickstartChallenge.freezeReward
        }
        updated.longest = max(updated.longest, updated.streak)
        return updated
    }

    @MainActor
    func claimWeeklyReward(
        state: StreakState,
        records: [String: DailyCheckInRecord],
        tier: WeeklyStreakRewardTier,
        isPremium: Bool = false,
        now: Date = .now
    ) -> (state: StreakState, claim: WeeklyStreakRewardClaim, grantedFreezes: Int)? {
        let progress = weeklyCompletionProgress(from: records, state: state, now: now)
        guard progress.completedDays >= tier.rawValue else {
            return nil
        }

        let claimID = WeeklyStreakRewardClaim.id(weekStart: progress.weekStart, tier: tier)
        guard !state.weeklyRewardsClaimed.contains(where: { $0.id == claimID }) else {
            return nil
        }

        let claim = WeeklyStreakRewardClaim(
            weekStart: progress.weekStart,
            tier: tier,
            claimedAt: now
        )

        var updated = state
        updated.weeklyRewardsClaimed.append(claim)
        updated.weeklyRewardsClaimed = dedupedWeeklyRewardClaims(updated.weeklyRewardsClaimed)
        let freezes = tier.freezeGrant(isPremium: isPremium)
        updated.freezes += freezes

        return (updated, claim, freezes)
    }

    @MainActor
    private func bestStreak(from sortedKeys: [String]) -> Int {
        guard !sortedKeys.isEmpty else {
            return 0
        }

        var best = 0
        var current = 0
        var previousDate: Date?

        for key in sortedKeys {
            guard let date = DailyCheckInStore.date(from: key) else {
                continue
            }

            if let previousDate,
               let expected = calendar.date(byAdding: .day, value: 1, to: previousDate),
               calendar.isDate(expected, inSameDayAs: date) {
                current += 1
            } else {
                current = 1
            }

            best = max(best, current)
            previousDate = date
        }

        return best
    }

    private func nextMilestone(for streak: Int) -> Int {
        StreakMilestone.allCases
            .map(\.rawValue)
            .first(where: { $0 > streak })
        ?? (max(streak, 30) + 30)
    }

    private func progressToNextMilestone(current: Int, next: Int) -> Double {
        let previous = StreakMilestone.allCases
            .map(\.rawValue)
            .filter { $0 <= current }
            .max() ?? 0

        let span = max(next - previous, 1)
        let progress = Double(current - previous) / Double(span)
        return min(max(progress, 0), 1)
    }

    @MainActor
    private func lastCheckInDate(from records: [String: DailyCheckInRecord]) -> Date? {
        records.keys
            .compactMap(DailyCheckInStore.date(from:))
            .max()
    }

    @MainActor
    private func perfectWeeks(from records: [String: DailyCheckInRecord], now: Date) -> Int {
        let today = calendar.startOfDay(for: now)
        let startOfWeek = calendar.dateInterval(of: .weekOfYear, for: today)?.start ?? today
        var count = 0

        for weekOffset in 0..<12 {
            guard let weekStart = calendar.date(byAdding: .weekOfYear, value: -weekOffset, to: startOfWeek) else {
                continue
            }

            let isPerfect = (0..<7).allSatisfy { dayOffset in
                guard let date = calendar.date(byAdding: .day, value: dayOffset, to: weekStart) else {
                    return false
                }

                if date > today {
                    return false
                }

                let key = DailyCheckInStore.ymd(for: date)
                return records[key]?.routineCompleted == true
            }

            if isPerfect {
                count += 1
            }
        }

        return count
    }

    @MainActor
    private func recentCompletionRate(from records: [String: DailyCheckInRecord], now: Date) -> Double {
        let today = calendar.startOfDay(for: now)
        let completed = (0..<7).reduce(into: 0) { partialResult, offset in
            guard let date = calendar.date(byAdding: .day, value: -offset, to: today) else {
                return
            }

            let key = DailyCheckInStore.ymd(for: date)
            if records[key] != nil {
                partialResult += 1
            }
        }

        return Double(completed) / 7.0
    }

    @MainActor
    private func weeklyCompletionProgress(
        from records: [String: DailyCheckInRecord],
        state: StreakState,
        now: Date
    ) -> WeeklyCompletionProgress {
        let weekStart = startOfISOWeek(for: now)
        let protectedDates = Set(state.freezeUsageHistory.map(\.protectedDate))
        let days: [StreakDayModel] = (0..<7).compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: offset, to: weekStart) else {
                return nil
            }

            return streakDayModel(for: date, now: now, records: records, protectedDates: protectedDates)
        }

        let completedDays = days.reduce(into: 0) { partialResult, day in
            if records[day.id]?.routineCompleted == true {
                partialResult += 1
            }
        }

        let weekStartKey = DailyCheckInStore.ymd(for: weekStart)
        let rewards = WeeklyStreakRewardTier.allCases.map { tier in
            let claimID = WeeklyStreakRewardClaim.id(weekStart: weekStartKey, tier: tier)
            let isClaimed = state.weeklyRewardsClaimed.contains(where: { $0.id == claimID })
            let claimState: WeeklyRewardClaimState

            if isClaimed {
                claimState = .claimed
            } else if completedDays >= tier.rawValue {
                claimState = .available
            } else {
                claimState = .locked
            }

            return WeeklyStreakRewardStatus(tier: tier, state: claimState)
        }

        let weekEnd = calendar.date(byAdding: .day, value: 6, to: weekStart) ?? weekStart
        return WeeklyCompletionProgress(
            weekStart: weekStartKey,
            weekEnd: DailyCheckInStore.ymd(for: weekEnd),
            completedDays: completedDays,
            days: days,
            rewards: rewards
        )
    }

    @MainActor
    private func recentDays(
        from records: [String: DailyCheckInRecord],
        state: StreakState,
        now: Date,
        windowSize: Int
    ) -> [StreakDayModel] {
        let protectedDates = Set(state.freezeUsageHistory.map(\.protectedDate))

        return (0..<windowSize).compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: -(windowSize - 1 - offset), to: now) else {
                return nil
            }

            return streakDayModel(for: date, now: now, records: records, protectedDates: protectedDates)
        }
    }

    @MainActor
    private func streakDayModel(
        for date: Date,
        now: Date,
        records: [String: DailyCheckInRecord],
        protectedDates: Set<String>
    ) -> StreakDayModel {
        let weekdayFormatter = DateFormatter()
        weekdayFormatter.dateFormat = "E"

        let key = DailyCheckInStore.ymd(for: date)
        let today = calendar.startOfDay(for: now)
        let startOfDay = calendar.startOfDay(for: date)
        let status: StreakDayStatus

        if records[key] != nil {
            status = .completed
        } else if protectedDates.contains(key) {
            status = .protected
        } else if startOfDay > today {
            status = .future
        } else if calendar.isDate(startOfDay, inSameDayAs: today) {
            status = .pending
        } else {
            status = .missed
        }

        return StreakDayModel(
            id: key,
            date: date,
            weekdayLabel: weekdayFormatter.string(from: date).uppercased(),
            dayNumber: String(calendar.component(.day, from: date)),
            status: status
        )
    }

    @MainActor
    private func currentStreakFromRecords(_ records: [String: DailyCheckInRecord], now: Date) -> Int {
        var streak = 0
        let today = calendar.startOfDay(for: now)

        for offset in 0..<366 {
            guard let date = calendar.date(byAdding: .day, value: -offset, to: today) else {
                break
            }

            let key = DailyCheckInStore.ymd(for: date)
            if records[key] != nil {
                streak += 1
                continue
            }

            if offset == 0 {
                continue
            }

            break
        }

        return streak
    }

    /// Older builds spent freezes on a gap they couldn't cover, then reset the streak in the
    /// same pass. Those freezes saved nothing, so give them back. The tell: a freeze spent
    /// after the day following its run of frozen days had already passed unprotected.
    /// Freezes spent while that day could still be saved are kept.
    private func refundWastedFreezes(in state: inout StreakState) {
        let protectedDates = Set(state.freezeUsageHistory.map(\.protectedDate))
        let wasted = state.freezeUsageHistory.filter { usage in
            var blockEnd = usage.protectedDate
            while let next = coveredDate(from: blockEnd, offset: 1), protectedDates.contains(next) {
                blockEnd = next
            }
            guard let dayAfter = coveredDate(from: blockEnd, offset: 1),
                  let gap = dayGap(from: dayAfter, to: DailyCheckInStore.ymd(for: usage.usedAt)) else {
                return false
            }
            return gap > 0
        }
        guard !wasted.isEmpty else { return }

        let wastedDates = Set(wasted.map(\.protectedDate))
        state.freezeUsageHistory.removeAll { wastedDates.contains($0.protectedDate) }
        state.freezes += wasted.count
    }

    private func uncoveredGapDays(since lastDate: String, now: Date) -> Int? {
        let todayKey = DailyCheckInStore.ymd(for: now)
        guard let gap = dayGap(from: lastDate, to: todayKey) else {
            return nil
        }

        return max(gap - 1, 0)
    }

    private func coveredDate(from lastDate: String, offset: Int) -> String? {
        guard let date = DailyCheckInStore.date(from: lastDate),
              let protectedDate = calendar.date(byAdding: .day, value: offset, to: date) else {
            return nil
        }

        return DailyCheckInStore.ymd(for: protectedDate)
    }

    private func dayGap(from earlier: String, to later: String) -> Int? {
        guard let earlierDate = DailyCheckInStore.date(from: earlier),
              let laterDate = DailyCheckInStore.date(from: later) else {
            return nil
        }

        let earlierDay = calendar.startOfDay(for: earlierDate)
        let laterDay = calendar.startOfDay(for: laterDate)
        return calendar.dateComponents([.day], from: earlierDay, to: laterDay).day
    }

    private func startOfISOWeek(for date: Date) -> Date {
        var isoCalendar = calendar
        isoCalendar.firstWeekday = 2
        isoCalendar.minimumDaysInFirstWeek = 4
        let start = isoCalendar.dateInterval(of: .weekOfYear, for: date)?.start ?? calendar.startOfDay(for: date)
        return calendar.startOfDay(for: start)
    }

    private func dedupedFreezeHistory(_ history: [StreakFreezeUsage]) -> [StreakFreezeUsage] {
        var latestByDate: [String: StreakFreezeUsage] = [:]
        for usage in history {
            if let existing = latestByDate[usage.protectedDate], existing.usedAt >= usage.usedAt {
                continue
            }

            latestByDate[usage.protectedDate] = usage
        }

        return latestByDate.values.sorted { $0.protectedDate < $1.protectedDate }
    }

    private func dedupedWeeklyRewardClaims(_ claims: [WeeklyStreakRewardClaim]) -> [WeeklyStreakRewardClaim] {
        var latestByID: [String: WeeklyStreakRewardClaim] = [:]
        for claim in claims {
            if let existing = latestByID[claim.id], existing.claimedAt >= claim.claimedAt {
                continue
            }

            latestByID[claim.id] = claim
        }

        return latestByID.values.sorted { $0.claimedAt < $1.claimedAt }
    }
}

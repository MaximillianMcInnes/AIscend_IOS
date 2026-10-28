//
//  RoutineLongevityServices.swift
//  AIscend
//

import Foundation

struct HabitPhaseService: Sendable {
    let configuration: HabitPhaseConfiguration

    init(configuration: HabitPhaseConfiguration = .standard) {
        self.configuration = configuration
    }

    func phase(onJourneyDay day: Int) -> HabitPhase {
        let normalizedDay = max(day, 1)
        if normalizedDay <= configuration.startThroughDay { return .start }
        if normalizedDay <= configuration.buildThroughDay { return .build }
        if normalizedDay <= configuration.ascendThroughDay { return .ascend }
        return .maintain
    }

    func gamificationIntensity(onJourneyDay day: Int) -> RoutineGamificationIntensity {
        switch phase(onJourneyDay: day) {
        case .start: .high
        case .build: .supportive
        case .ascend: .restrained
        case .maintain: .minimal
        }
    }
}

struct RoutineHistoryService: Sendable {
    private let maximumRecentDayCount = 370

    func summary(
        from days: [RoutineDayState],
        previous: RoutineHistorySummary = .empty,
        longestStreak: Int = 0,
        calendar: Calendar = .current
    ) -> RoutineHistorySummary {
        var bucketsByKey = Dictionary(uniqueKeysWithValues: previous.recentDays.map { ($0.dateKey, $0) })
        for day in days {
            bucketsByKey[day.dateKey] = RoutineHistoryDayBucket(
                dateKey: day.dateKey,
                active: day.completedMeaningfulTaskCount > 0,
                meaningfulActions: day.completedMeaningfulTaskCount,
                scheduledActions: day.totalScheduledTaskCount,
                qualified: day.qualification.qualifiesForStreak
            )
        }

        let retained = bucketsByKey.values
            .sorted { $0.dateKey > $1.dateKey }
            .prefix(maximumRecentDayCount)
            .map { $0 }
        let knownDays = bucketsByKey.values
        let firstDate = knownDays.compactMap { date(from: $0.dateKey, calendar: calendar) }.min()
        let lastDate = knownDays
            .filter(\.active)
            .compactMap { date(from: $0.dateKey, calendar: calendar) }
            .max()

        // Totals can survive compaction through `previous`; rebuilding the same day is idempotent.
        let previousRecentByKey = Dictionary(uniqueKeysWithValues: previous.recentDays.map { ($0.dateKey, $0) })
        let changedKeys = Set(days.map(\.dateKey))
        var activeDays = previous.activeDays
        var meaningfulActions = previous.meaningfulActions
        var scheduledActions = previous.scheduledActions
        var qualifiedDays = previous.qualifiedDays
        for key in changedKeys {
            if let old = previousRecentByKey[key] {
                activeDays -= old.active ? 1 : 0
                meaningfulActions -= old.meaningfulActions
                scheduledActions -= old.scheduledActions
                qualifiedDays -= old.qualified ? 1 : 0
            }
            if let new = bucketsByKey[key] {
                activeDays += new.active ? 1 : 0
                meaningfulActions += new.meaningfulActions
                scheduledActions += new.scheduledActions
                qualifiedDays += new.qualified ? 1 : 0
            }
        }

        if previous.recentDays.isEmpty {
            activeDays = knownDays.filter(\.active).count
            meaningfulActions = knownDays.reduce(0) { $0 + $1.meaningfulActions }
            scheduledActions = knownDays.reduce(0) { $0 + $1.scheduledActions }
            qualifiedDays = knownDays.filter(\.qualified).count
        }

        return RoutineHistorySummary(
            firstActivityAt: previous.firstActivityAt ?? firstDate,
            lastActivityAt: lastDate ?? previous.lastActivityAt,
            activeDays: max(activeDays, 0),
            meaningfulActions: max(meaningfulActions, 0),
            scheduledActions: max(scheduledActions, 0),
            qualifiedDays: max(qualifiedDays, 0),
            longestStreak: max(previous.longestStreak, longestStreak),
            recentDays: retained,
            achievedMilestoneIDs: previous.achievedMilestoneIDs,
            schemaVersion: RoutineHistorySummary.schemaVersion
        )
    }

    func statistics(
        for window: PersonalBaselineWindow,
        summary: RoutineHistorySummary,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> RoutineWindowStatistics {
        if window == .allTime {
            let adherence = summary.scheduledActions > 0
                ? min(max(Double(summary.meaningfulActions) / Double(summary.scheduledActions), 0), 1)
                : 0
            return RoutineWindowStatistics(
                window: window,
                activeDays: summary.activeDays,
                meaningfulActions: summary.meaningfulActions,
                adherence: adherence
            )
        }
        let buckets: [RoutineHistoryDayBucket]
        if let lookback = window.lookbackDays,
           let start = calendar.date(byAdding: .day, value: -(lookback - 1), to: calendar.startOfDay(for: now)) {
            let startKey = RoutineDateKey.value(for: start, calendar: calendar)
            buckets = summary.recentDays.filter { $0.dateKey >= startKey }
        } else {
            buckets = summary.recentDays
        }
        let scheduled = buckets.reduce(0) { $0 + $1.scheduledActions }
        let meaningful = buckets.reduce(0) { $0 + $1.meaningfulActions }
        let adherence = scheduled > 0 ? min(max(Double(meaningful) / Double(scheduled), 0), 1) : 0
        return RoutineWindowStatistics(
            window: window,
            activeDays: buckets.filter(\.active).count,
            meaningfulActions: meaningful,
            adherence: adherence
        )
    }

    private func date(from key: String, calendar: Calendar) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }
}

struct LongTermMilestoneService: Sendable {
    func newlyReached(
        in summary: RoutineHistorySummary,
        journeyDay: Int,
        now: Date = .now
    ) -> [LongTermMilestone] {
        let candidates: [(LongTermMilestoneKind, Bool)] = [
            (.firstWeek, journeyDay >= 7 && summary.activeDays >= 3),
            (.thirtyDays, journeyDay >= 30 && summary.activeDays >= 12),
            (.hundredActions, summary.meaningfulActions >= 100),
            (.threeMonths, journeyDay >= 90 && summary.activeDays >= 36),
            (.sixMonths, journeyDay >= 183 && summary.activeDays >= 73),
            (.oneYear, journeyDay >= 365 && summary.activeDays >= 146)
        ]

        return candidates.compactMap { kind, reached in
            guard reached, !summary.achievedMilestoneIDs.contains(kind.rawValue) else { return nil }
            return LongTermMilestone(
                kind: kind,
                reachedAt: now,
                dayNumber: journeyDay,
                activeDays: summary.activeDays,
                meaningfulActions: summary.meaningfulActions
            )
        }
    }
}

struct RoutineRecoveryService: Sendable {
    let gentleReturnAfterDays: Int
    let refreshBaselineAfterDays: Int

    init(gentleReturnAfterDays: Int = 7, refreshBaselineAfterDays: Int = 28) {
        self.gentleReturnAfterDays = gentleReturnAfterDays
        self.refreshBaselineAfterDays = refreshBaselineAfterDays
    }

    func state(
        lastActivityAt: Date?,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> RoutineRecoveryState {
        guard let lastActivityAt else { return .active }
        let days = max(
            calendar.dateComponents(
                [.day],
                from: calendar.startOfDay(for: lastActivityAt),
                to: calendar.startOfDay(for: now)
            ).day ?? 0,
            0
        )
        if days >= refreshBaselineAfterDays { return .baselineRefresh(daysAway: days) }
        if days >= gentleReturnAfterDays { return .gentleReturn(daysAway: days) }
        return .active
    }
}

struct RoutineLifecycleService: Sendable {
    func expiredTaskIDs(
        in tasks: [RoutineTask],
        now: Date = .now,
        calendar: Calendar = .current,
        maximumCarryDays: Int = 0
    ) -> Set<String> {
        let today = calendar.startOfDay(for: now)
        return Set(tasks.compactMap { task in
            guard !task.isComplete, task.status != .inProgress else { return nil }
            let scheduled = calendar.startOfDay(for: task.scheduledDate)
            let age = calendar.dateComponents([.day], from: scheduled, to: today).day ?? 0
            return age > maximumCarryDays ? task.id : nil
        })
    }

    func lightweightRecoveryTasks(
        from tasks: [RoutineTask],
        now: Date = .now,
        maximumCount: Int = 3
    ) -> [RoutineTask] {
        tasks
            .filter { !$0.isComplete && $0.status != .skipped && $0.isCurrentlyAppropriate }
            .sorted {
                if $0.priority != $1.priority { return $0.priority.rawValue > $1.priority.rawValue }
                if $0.goalRelevance != $1.goalRelevance { return $0.goalRelevance > $1.goalRelevance }
                return $0.estimatedDuration < $1.estimatedDuration
            }
            .prefix(max(maximumCount, 0))
            .map { $0 }
    }
}

struct WeeklyRoutineReviewService: Sendable {
    func review(
        from snapshot: RoutineAnalyticsSnapshot,
        journeyDay: Int,
        scanIsDue: Bool,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> WeeklyRoutineReview {
        let weekday = calendar.component(.weekday, from: now)
        let isDue = snapshot.hasEnoughData && (weekday == 1 || journeyDay % 7 == 0)
        return WeeklyRoutineReview(
            weekNumber: max(Int(ceil(Double(max(journeyDay, 1)) / 7.0)), 1),
            adherence: snapshot.weeklySummary.completionRate,
            meaningfulActions: snapshot.weeklySummary.totalCompletedRoutineItems,
            currentStreak: snapshot.weeklySummary.currentStreak,
            strongestArea: snapshot.weeklySummary.bestHabit?.title,
            areaNeedingAttention: snapshot.weeklySummary.weakestArea?.title,
            isDue: isDue,
            scanIsDue: scanIsDue
        )
    }
}

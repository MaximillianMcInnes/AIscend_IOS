//
//  RoutineAnalyticsEngine.swift
//  AIscend
//
//  Created by Codex on 5/22/26.
//

import Foundation

enum RoutineAnalyticsEngine {
    static func makeSnapshot(
        records: [RoutineCompletionRecord],
        routineSections: [RoutineSection],
        streakSnapshot: StreakSnapshot?,
        now: Date = .now
    ) -> RoutineAnalyticsSnapshot {
        let totalItems = max(routineSections.flatMap(\.steps).count, 0)
        guard totalItems > 0 else {
            return .empty
        }

        let currentWeekDates = weekDates(containing: now)
        let previousWeekDates = currentWeekDates.compactMap {
            Calendar.current.date(byAdding: .day, value: -7, to: $0)
        }
        let recordsByDate = Dictionary(grouping: records, by: \.date)
        let currentSummaries = currentWeekDates.map {
            daySummary(for: $0, totalItems: totalItems, recordsByDate: recordsByDate, now: now)
        }
        let previousSummaries = previousWeekDates.map {
            daySummary(for: $0, totalItems: totalItems, recordsByDate: recordsByDate, now: now)
        }

        let currentExpectedDays = currentSummaries.filter { $0.date <= Calendar.current.startOfDay(for: now) }
        let previousExpectedDays = previousSummaries
        let currentExpectedItems = max(currentExpectedDays.count * totalItems, 1)
        let previousExpectedItems = max(previousExpectedDays.count * totalItems, 1)
        let completedThisWeek = currentExpectedDays.reduce(0) { $0 + $1.completedItems }
        let previousCompleted = previousExpectedDays.reduce(0) { $0 + $1.completedItems }
        let completionRate = Double(completedThisWeek) / Double(currentExpectedItems)
        let previousRate = Double(previousCompleted) / Double(previousExpectedItems)
        let categoryStats = makeCategoryStats(
            records: records,
            sections: routineSections,
            currentDates: currentWeekDates,
            previousDates: previousWeekDates,
            now: now
        )
        let bestHabit = categoryStats
            .filter { $0.expected > 0 }
            .max { $0.completionRate < $1.completionRate }?
            .category
        let weakestArea = categoryStats
            .filter { $0.expected >= 2 }
            .min { $0.completionRate < $1.completionRate }?
            .category
        let mostImprovedHabit = categoryStats
            .filter { $0.expected > 0 }
            .max { $0.improvement < $1.improvement }?
            .category
        let bestDay = currentExpectedDays.max { $0.completionRate < $1.completionRate }
        let fullDays = currentExpectedDays.filter { $0.totalItems > 0 && $0.completedItems >= $0.totalItems }.count
        let missedCount = currentExpectedDays.reduce(0) { $0 + $1.missedItems }
        let weekStart = DailyCheckInStore.ymd(for: currentWeekDates.first ?? now)
        let weekEnd = DailyCheckInStore.ymd(for: currentWeekDates.last ?? now)
        let weeklySummary = RoutineWeeklySummary(
            weekStart: weekStart,
            weekEnd: weekEnd,
            completionRate: min(max(completionRate, 0), 1),
            totalCompletedRoutineItems: completedThisWeek,
            fullRoutineCompletionDays: fullDays,
            missedHabitCount: missedCount,
            bestHabit: bestHabit,
            weakestArea: weakestArea,
            mostImprovedHabit: mostImprovedHabit,
            bestCompletionDay: bestDay,
            currentStreak: streakSnapshot?.currentStreak ?? 0,
            previousWeekCompletionRate: min(max(previousRate, 0), 1)
        )

        return RoutineAnalyticsSnapshot(
            weeklySummary: weeklySummary,
            daySummaries: currentSummaries,
            previousWeekDaySummaries: previousSummaries,
            categoryStats: categoryStats,
            insightText: insightText(for: weeklySummary),
            hasEnoughData: !records.isEmpty
        )
    }

    static func category(for step: RoutineStep, section: RoutineSection) -> RoutineHabitCategory {
        RoutineHabitCategory.inferred(stepID: step.id, title: step.title, sectionID: section.id)
    }

    private static func daySummary(
        for date: Date,
        totalItems: Int,
        recordsByDate: [String: [RoutineCompletionRecord]],
        now: Date
    ) -> RoutineDaySummary {
        let calendar = Calendar.current
        let dateKey = DailyCheckInStore.ymd(for: date)
        let completedIDs = Set(
            (recordsByDate[dateKey] ?? [])
                .filter { $0.completedAt != nil && !$0.wasSkipped }
                .map(\.routineItemId)
        )
        let isFuture = calendar.startOfDay(for: date) > calendar.startOfDay(for: now)
        let expected = isFuture ? 0 : totalItems
        let completed = isFuture ? 0 : min(completedIDs.count, totalItems)

        return RoutineDaySummary(
            dateKey: dateKey,
            date: date,
            completedItems: completed,
            totalItems: expected,
            missedItems: max(expected - completed, 0)
        )
    }

    private static func makeCategoryStats(
        records: [RoutineCompletionRecord],
        sections: [RoutineSection],
        currentDates: [Date],
        previousDates: [Date],
        now: Date
    ) -> [HabitCategoryStats] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        let currentKeys = Set(currentDates.filter { calendar.startOfDay(for: $0) <= today }.map(DailyCheckInStore.ymd(for:)))
        let previousKeys = Set(previousDates.map(DailyCheckInStore.ymd(for:)))
        let categoryPlanCounts = sections.reduce(into: [RoutineHabitCategory: Int]()) { result, section in
            for step in section.steps {
                let category = category(for: step, section: section)
                result[category, default: 0] += 1
            }
        }

        return categoryPlanCounts.keys.sorted { $0.title < $1.title }.map { category in
            let currentExpected = max((categoryPlanCounts[category] ?? 0) * currentKeys.count, 0)
            let previousExpected = max((categoryPlanCounts[category] ?? 0) * previousKeys.count, 1)
            let currentCompleted = records.filter {
                currentKeys.contains($0.date)
                    && $0.category == category
                    && $0.completedAt != nil
                    && !$0.wasSkipped
            }.count
            let previousCompleted = records.filter {
                previousKeys.contains($0.date)
                    && $0.category == category
                    && $0.completedAt != nil
                    && !$0.wasSkipped
            }.count

            return HabitCategoryStats(
                category: category,
                completed: currentCompleted,
                expected: currentExpected,
                missed: max(currentExpected - currentCompleted, 0),
                previousCompletionRate: min(max(Double(previousCompleted) / Double(previousExpected), 0), 1)
            )
        }
    }

    private static func weekDates(containing date: Date) -> [Date] {
        var isoCalendar = Calendar.current
        isoCalendar.firstWeekday = 2
        isoCalendar.minimumDaysInFirstWeek = 4
        let start = isoCalendar.dateInterval(of: .weekOfYear, for: date)?.start ?? Calendar.current.startOfDay(for: date)

        return (0..<7).compactMap {
            Calendar.current.date(byAdding: .day, value: $0, to: start)
        }
    }

    private static func insightText(for summary: RoutineWeeklySummary) -> String {
        let percent = Int((summary.completionRate * 100).rounded())
        let delta = Int((summary.weeklyComparisonDelta * 100).rounded())

        if summary.totalCompletedRoutineItems == 0 {
            return "Complete your first mission to unlock insights."
        }

        if delta > 0 {
            return "You completed \(percent)% of your routine this week, up \(delta)% from last week."
        }

        if let bestHabit = summary.bestHabit {
            return "You completed \(percent)% of your routine this week. \(bestHabit.title) is your strongest lane right now."
        }

        return "You completed \(percent)% of your routine this week. Keep the next mission simple and consistent."
    }
}

//
//  WidgetPreviewData.swift
//  AIscendShared
//
//  Sample snapshot for Xcode previews, the widget gallery placeholder and the
//  in-app widget gallery (so free users see what they'd unlock).
//

import Foundation

extension AIscendWidgetSnapshot {
    static func preview(isPremium: Bool = true, now: Date = .now) -> AIscendWidgetSnapshot {
        let calendar = Calendar.current
        let today = AIscendWidgetDateKey.value(for: now)
        let weekdayIndex = (calendar.component(.weekday, from: now) + 5) % 7
        let monday = calendar.date(byAdding: .day, value: -weekdayIndex, to: calendar.startOfDay(for: now)) ?? now
        let weekDays: [WidgetDayStatus] = (0..<7).map { index in
            if index < weekdayIndex { return .completed }
            if index == weekdayIndex { return .pending }
            return .future
        }
        func daysAgo(_ days: Int) -> Date {
            calendar.date(byAdding: .day, value: -days, to: now) ?? now
        }
        // Deterministic pseudo-random history so previews don't flicker.
        let consistency = (0..<140).map { index in
            index > 118 || (index * 7 + index / 3) % 5 != 0
        }

        var snapshot = AIscendWidgetSnapshot.empty
        snapshot.routineDateKey = today
        snapshot.routineCompletedCount = 5
        snapshot.routineTotalCount = 7
        snapshot.routineStreakDays = 21
        snapshot.hydrationDateKey = today
        snapshot.hydrationTotalMl = 1_750
        snapshot.hydrationTargetMl = 2_800
        snapshot.electrolyteDateKey = today
        snapshot.electrolyteSodiumMg = 500
        snapshot.electrolytePotassiumMg = 200
        snapshot.electrolyteMagnesiumMg = 50
        snapshot.checkInStreakDays = 32
        snapshot.checkedInToday = true
        snapshot.photoStreakDays = 18
        snapshot.hasPhotoToday = false
        snapshot.isPremium = isPremium
        snapshot.scan = WidgetScanSnapshot(
            overall: 72,
            potential: 84,
            tier: "Prime",
            lastScanDate: daysAgo(9),
            nextScanDate: calendar.date(byAdding: .day, value: 5, to: now) ?? now,
            overallDelta: 2.5,
            deltas: [
                WidgetMetricDelta(name: "Jaw", delta: 4),
                WidgetMetricDelta(name: "Skin", delta: 2),
                WidgetMetricDelta(name: "Eyes", delta: 1)
            ],
            history: [
                WidgetScorePoint(date: daysAgo(65), score: 64),
                WidgetScorePoint(date: daysAgo(51), score: 65.5),
                WidgetScorePoint(date: daysAgo(37), score: 67),
                WidgetScorePoint(date: daysAgo(23), score: 69.5),
                WidgetScorePoint(date: daysAgo(9), score: 72)
            ],
            projectedScore: 76.8,
            projectedDate: calendar.date(byAdding: .day, value: 30, to: now),
            projectionConfidence: "high"
        )
        snapshot.health = WidgetHealthSnapshot(
            dateKey: today,
            steps: 6_825,
            stepGoal: 10_000,
            stepsWeek: [9_120, 11_402, 7_310, 6_825, 0, 0, 0],
            sleepSeconds: 7.2 * 3600,
            sleepWeekAvgSeconds: 6.9 * 3600,
            activeKcal: 412,
            workoutsThisWeek: 3,
            weightKg: 78.4,
            weightDelta30d: -1.2,
            weightTrend: [79.6, 79.4, 79.5, 79.1, 78.9, 78.8, 78.6, 78.4]
        )
        snapshot.week = WidgetWeekSnapshot(weekStart: monday, days: weekDays)
        snapshot.consistency = consistency
        snapshot.today = WidgetTodayPlanSnapshot(
            dateKey: today,
            doneCount: 4,
            totalCount: 7,
            nextTitle: "Evening skin care",
            nextKind: "skin_care",
            nextIsEvening: true,
            nextOutfit: "skincare"
        )
        snapshot.bedtime = WidgetBedtimeSnapshot(bedMinutesByWeekday: Array(repeating: 23 * 60, count: 7), windDownMinutes: 45)
        snapshot.updatedAt = now
        return snapshot
    }
}

//
//  RoutinePersonalisationEngine.swift
//  AIscend
//
//  Created by Codex on 5/22/26.
//

import Foundation

enum RoutinePersonalisationEngine {
    static func generateInsights(
        analytics: RoutineAnalyticsSnapshot,
        records: [RoutineCompletionRecord],
        activeGoals: [RoutineGoal]
    ) -> [RoutinePersonalisationInsight] {
        guard analytics.hasEnoughData else {
            return [
                RoutinePersonalisationInsight(
                    id: "new-user-insight",
                    title: "Insights unlock after your first mission",
                    detail: "Complete a few routine items and AIScend will start adapting the daily plan around your actual rhythm.",
                    pattern: .consistencyImproving,
                    category: nil,
                    confidence: 0.4
                )
            ]
        }

        var insights: [RoutinePersonalisationInsight] = []

        if let best = analytics.weeklySummary.bestHabit {
            insights.append(
                RoutinePersonalisationInsight(
                    id: "strongest-\(best.rawValue)",
                    title: "\(best.title) is your strongest area",
                    detail: "This is where your routine currently has the cleanest follow-through.",
                    pattern: .strongestHabitArea,
                    category: best,
                    confidence: 0.82
                )
            )
        }

        if let weakest = analytics.weeklySummary.weakestArea,
           analytics.weeklySummary.missedHabitCount > 0 {
            insights.append(
                RoutinePersonalisationInsight(
                    id: "weakest-\(weakest.rawValue)",
                    title: "\(weakest.title) needs a lighter setup",
                    detail: "The pattern suggests this area may need an easier time slot or lower friction.",
                    pattern: .weakestHabitArea,
                    category: weakest,
                    confidence: 0.74
                )
            )
        }

        if analytics.weeklySummary.weeklyComparisonDelta > 0.10 {
            insights.append(
                RoutinePersonalisationInsight(
                    id: "improving-week",
                    title: "Consistency is improving",
                    detail: "You are trending up compared with last week. This is a good moment to keep the plan stable.",
                    pattern: .consistencyImproving,
                    category: nil,
                    confidence: 0.78
                )
            )
        }

        if let goalAligned = analytics.categoryStats.first(where: { activeGoals.contains($0.category.goal) }) {
            insights.append(
                RoutinePersonalisationInsight(
                    id: "goal-\(goalAligned.category.rawValue)",
                    title: "\(goalAligned.category.title) supports your current goals",
                    detail: "AIScend will prioritise this lane because it maps cleanly to your selected focus.",
                    pattern: .strongestHabitArea,
                    category: goalAligned.category,
                    confidence: 0.70
                )
            )
        }

        return Array(insights.prefix(3))
    }

    static func generateSuggestions(
        analytics: RoutineAnalyticsSnapshot,
        records: [RoutineCompletionRecord],
        activeGoals: [RoutineGoal],
        dismissedSuggestionIDs: Set<String>,
        notificationAuthorization: NotificationManager.AuthorizationState,
        now: Date = .now
    ) -> [RoutineSuggestion] {
        guard analytics.hasEnoughData else {
            return [
                suggestion(
                    id: "starter-first-mission",
                    type: .focusWeakestArea,
                    title: "Start with one clean mission",
                    detail: "Complete a few routine items and AIScend will begin tailoring suggestions to your real rhythm.",
                    category: nil,
                    action: .focusWeakestArea,
                    priority: 1,
                    now: now
                )
            ]
            .filter { !dismissedSuggestionIDs.contains($0.id) }
        }

        var suggestions: [RoutineSuggestion] = []

        if let weakest = analytics.weeklySummary.weakestArea,
           analytics.weeklySummary.missedHabitCount >= 3 {
            let missedCount = analytics.categoryStats.first(where: { $0.category == weakest })?.missed
                ?? analytics.weeklySummary.missedHabitCount
            let skippedLabel = missedCount == 1 ? "once" : "\(missedCount) times"
            suggestions.append(
                suggestion(
                    id: "move-earlier-\(weakest.rawValue)-\(analytics.weeklySummary.weekStart)",
                    type: .moveHabitEarlier,
                    title: "Move \(weakest.title.lowercased()) earlier?",
                    detail: "You skipped \(weakest.title.lowercased()) \(skippedLabel) this week. A morning slot may make it feel lighter.",
                    category: weakest,
                    action: .moveHabitEarlier,
                    recommendedWindow: .morning,
                    priority: 4,
                    now: now
                )
            )
        }

        if let weakestStat = analytics.categoryStats
            .filter({ $0.expected >= 2 && $0.completionRate < 0.42 })
            .min(by: { $0.completionRate < $1.completionRate }) {
            suggestions.append(
                suggestion(
                    id: "reduce-difficulty-\(weakestStat.category.rawValue)-\(analytics.weeklySummary.weekStart)",
                    type: .reduceDifficulty,
                    title: "Scale \(weakestStat.category.title.lowercased()) down for 3 days?",
                    detail: "This lane is landing at \(Int((weakestStat.completionRate * 100).rounded()))% this week. A shorter version may rebuild momentum faster than pushing harder.",
                    category: weakestStat.category,
                    action: .reduceDifficulty,
                    priority: 4,
                    now: now
                )
            )
        }

        if analytics.weeklySummary.completionRate < 0.45,
           analytics.weeklySummary.missedHabitCount >= 5 {
            suggestions.append(
                suggestion(
                    id: "simplify-week-\(analytics.weeklySummary.weekStart)",
                    type: .simplifyRoutine,
                    title: "Simplify tonight's routine?",
                    detail: "You may be carrying too many open loops. A shorter version can protect consistency without forcing perfection.",
                    category: analytics.weeklySummary.weakestArea,
                    action: .simplifyRoutine,
                    recommendedWindow: .evening,
                    priority: 5,
                    now: now
                )
            )
        }

        if let bestWindow = bestCompletionWindow(from: records),
           let frequentCategory = mostFrequentCompletedCategory(from: records) {
            suggestions.append(
                suggestion(
                    id: "window-\(frequentCategory.rawValue)-\(bestWindow.rawValue)",
                    type: .addReminder,
                    title: "\(frequentCategory.title) works best in the \(bestWindow.title.lowercased())",
                    detail: "You complete this most often around then. A gentle reminder could make the pattern easier to repeat.",
                    category: frequentCategory,
                    action: .addReminder,
                    recommendedWindow: bestWindow,
                    priority: 3,
                    now: now
                )
            )
        }

        if analytics.weeklySummary.completionRate >= 0.78,
           let strongest = analytics.weeklySummary.bestHabit {
            suggestions.append(
                suggestion(
                    id: "increase-\(strongest.rawValue)-\(analytics.weeklySummary.weekStart)",
                    type: .increaseDifficulty,
                    title: "Ready for a slightly harder \(strongest.title.lowercased()) challenge?",
                    detail: "Your consistency here is strong. A small difficulty bump could create a fresh win without overloading the routine.",
                    category: strongest,
                    action: .increaseDifficulty,
                    priority: 2,
                    now: now
                )
            )
        }

        if let goalCategory = analytics.categoryStats
            .filter({ activeGoals.contains($0.category.goal) })
            .min(by: { $0.completionRate < $1.completionRate })?
            .category {
            suggestions.append(
                suggestion(
                    id: "goal-focus-\(goalCategory.rawValue)-\(analytics.weeklySummary.weekStart)",
                    type: .focusWeakestArea,
                    title: "Prioritise \(goalCategory.title.lowercased()) for your goal",
                    detail: "This maps to your selected focus. Keeping it near the top of the routine should make the plan feel more relevant.",
                    category: goalCategory,
                    action: .focusWeakestArea,
                    priority: 3,
                    now: now
                )
            )
        }

        if notificationAuthorization == .denied || notificationAuthorization == .unknown {
            suggestions.append(
                suggestion(
                    id: "enable-routine-notifications",
                    type: .enableNotifications,
                    title: "Enable a gentle routine nudge?",
                    detail: notificationAuthorization == .denied
                        ? "Notifications are off right now. You can re-enable them in Settings when you want routine protection."
                        : "A light reminder can help protect the routine without adding pressure.",
                    category: analytics.weeklySummary.weakestArea,
                    action: .addReminder,
                    recommendedWindow: .morning,
                    priority: 2,
                    now: now
                )
            )
        }

        return suggestions
            .filter { !dismissedSuggestionIDs.contains($0.id) }
            .sorted { $0.priority > $1.priority }
            .uniquedByID()
            .prefix(4)
            .map { $0 }
    }

    private static func suggestion(
        id: String,
        type: RoutineSuggestionType,
        title: String,
        detail: String,
        category: RoutineHabitCategory?,
        action: RoutineAdaptationAction,
        recommendedWindow: RoutineTimeWindow? = nil,
        priority: Int,
        now: Date
    ) -> RoutineSuggestion {
        RoutineSuggestion(
            id: id,
            type: type,
            title: title,
            detail: detail,
            category: category,
            action: action,
            recommendedWindow: recommendedWindow,
            priority: priority,
            createdAt: now
        )
    }

    private static func bestCompletionWindow(from records: [RoutineCompletionRecord]) -> RoutineTimeWindow? {
        let windows = records
            .compactMap(\.completedAt)
            .map(RoutineTimeWindow.resolved(from:))
            .filter { $0 != .unknown }
        let counts = Dictionary(grouping: windows, by: { $0 }).mapValues(\.count)
        return counts.max { $0.value < $1.value }?.key
    }

    private static func mostFrequentCompletedCategory(from records: [RoutineCompletionRecord]) -> RoutineHabitCategory? {
        let categories = records
            .filter { $0.completedAt != nil && !$0.wasSkipped }
            .map(\.category)
        let counts = Dictionary(grouping: categories, by: { $0 }).mapValues(\.count)
        return counts.max { $0.value < $1.value }?.key
    }
}

private extension Array where Element == RoutineSuggestion {
    func uniquedByID() -> [RoutineSuggestion] {
        var seen: Set<String> = []
        return filter { suggestion in
            guard !seen.contains(suggestion.id) else {
                return false
            }

            seen.insert(suggestion.id)
            return true
        }
    }
}

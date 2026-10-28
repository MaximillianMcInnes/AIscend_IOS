//
//  RetentionRiskEngine.swift
//  AIscend
//

import Foundation

enum RetentionRiskLevel: String, Codable, Hashable, Sendable {
    case low
    case medium
    case high
}

enum RetentionIntervention: String, Codable, Hashable, Sendable {
    case none
    case simplifyPlan = "simplify_plan"
    case offerMinimumMode = "offer_minimum_mode"
    case adjustSchedule = "adjust_schedule"
    case showProgressEvidence = "show_progress_evidence"
    case startNewChapter = "start_new_chapter"
    case reduceNotifications = "reduce_notifications"
    case completeRecheck = "complete_recheck"
}

struct RetentionRiskFactor: Codable, Hashable, Identifiable, Sendable {
    let id: String
    let title: String
    let contribution: Double
}

struct RetentionRisk: Codable, Hashable, Sendable {
    let level: RetentionRiskLevel
    let score: Double
    let factors: [RetentionRiskFactor]
    let recommendedIntervention: RetentionIntervention
    let calculatedAt: Date
}

struct RetentionRiskInput: Sendable {
    let now: Date
    let daysSinceMeaningfulAction: Int
    let weeklyCompletionDecline: Double
    let repeatedSkippedActions: Int
    let consecutiveMinimumOnlyDays: Int
    let notificationIgnores: Int
    let missedScheduledRecheck: Bool
    let onboardingIncomplete: Bool
    let abandonedAnalysisRecommendations: Int
    let consistencyChange: Double
    let planDifficulty: GrowthDifficulty
    let plannedActionCount: Int
    let routineTimeDriftMinutes: Int
    let daysSinceProgressInsight: Int?
    let notificationOptOutOrFatigue: Bool
}

protocol RetentionRiskScoring: Sendable {
    func calculate(_ input: RetentionRiskInput) -> RetentionRisk
}

struct RetentionRiskEngine: RetentionRiskScoring {
    func calculate(_ input: RetentionRiskInput) -> RetentionRisk {
        var factors: [RetentionRiskFactor] = []
        add(&factors, input.daysSinceMeaningfulAction >= 4, "absence", "No meaningful action for \(input.daysSinceMeaningfulAction) days", 0.32)
        add(&factors, input.daysSinceMeaningfulAction >= 21, "long_absence", "A long absence makes the old plan less likely to fit", 0.24)
        add(&factors, input.weeklyCompletionDecline >= 0.40, "completion_decline", "Weekly completion fell substantially", 0.18)
        add(&factors, input.repeatedSkippedActions >= 3, "repeated_skips", "Several planned actions were skipped", 0.14)
        add(&factors, input.consecutiveMinimumOnlyDays >= 6, "minimum_only", "Minimum mode has carried the plan for several days", 0.16)
        add(&factors, input.notificationIgnores >= 3, "notification_ignores", "Recent prompts were repeatedly ignored", 0.12)
        add(&factors, input.missedScheduledRecheck, "missed_recheck", "A scheduled reassessment is overdue", 0.10)
        add(&factors, input.onboardingIncomplete, "incomplete_context", "The routine has no complete behavioural context", 0.08)
        add(&factors, input.abandonedAnalysisRecommendations >= 2, "abandoned_recommendations", "Analysis recommendations were not started", 0.10)
        add(&factors, input.consistencyChange <= -0.30, "consistency_decline", "Recent consistency declined", 0.14)
        add(&factors, input.planDifficulty == .challenging || input.plannedActionCount >= 8, "plan_load", "The current plan may be too demanding", 0.14)
        add(&factors, abs(input.routineTimeDriftMinutes) >= 120, "schedule_drift", "Routine timing has shifted from the selected context", 0.10)
        add(&factors, (input.daysSinceProgressInsight ?? 0) >= 60, "progress_invisible", "Visible progress evidence has been absent for a while", 0.06)
        add(&factors, input.notificationOptOutOrFatigue, "notification_fatigue", "Notification pressure appears unhelpful", 0.20)

        let score = min(factors.reduce(0) { $0 + $1.contribution }, 1)
        let level: RetentionRiskLevel = score >= 0.65 ? .high : score >= 0.30 ? .medium : .low
        return RetentionRisk(
            level: level,
            score: score,
            factors: factors.sorted { $0.contribution > $1.contribution },
            recommendedIntervention: intervention(input: input, level: level),
            calculatedAt: input.now
        )
    }

    private func intervention(input: RetentionRiskInput, level: RetentionRiskLevel) -> RetentionIntervention {
        if input.notificationOptOutOrFatigue || input.notificationIgnores >= 3 { return .reduceNotifications }
        if input.daysSinceMeaningfulAction >= 21 { return .startNewChapter }
        if input.missedScheduledRecheck { return .completeRecheck }
        if input.consecutiveMinimumOnlyDays >= 6 || input.plannedActionCount >= 8 { return .simplifyPlan }
        if abs(input.routineTimeDriftMinutes) >= 120 { return .adjustSchedule }
        if (input.daysSinceProgressInsight ?? 0) >= 60 { return .showProgressEvidence }
        if level != .low { return .offerMinimumMode }
        return .none
    }

    private func add(
        _ factors: inout [RetentionRiskFactor],
        _ condition: Bool,
        _ id: String,
        _ title: String,
        _ contribution: Double
    ) {
        if condition { factors.append(RetentionRiskFactor(id: id, title: title, contribution: contribution)) }
    }
}

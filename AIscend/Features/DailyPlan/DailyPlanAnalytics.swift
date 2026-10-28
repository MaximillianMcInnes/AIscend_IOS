//
//  DailyPlanAnalytics.swift
//  AIscend
//
//  Plan, tracking, reminder and journey events. Properties are deliberately
//  coarse: track, cadence, rank and buckets. Rule IDs, scan values, concern
//  names and anything derived from selfies are never sent, because a rule ID
//  like an acne rule would reveal what a scan found.
//

import Foundation

enum DailyPlanAnalytics {
    enum Event: String {
        case planGenerated = "plan_generated"
        case planViewed = "plan_viewed"
        case recommendationOpened = "plan_recommendation_opened"
        case questionAnswered = "plan_question_answered"
        case actionCompleted = "plan_action_completed"
        case actionSkipped = "plan_action_skipped"
        case actionReplaced = "plan_action_replaced"
        case actionDismissed = "plan_action_dismissed"
        case planActivated = "plan_activated"
        case waterLogged = "water_entry_logged"
        case waterCorrected = "water_entry_corrected"
        case waterUndone = "water_entry_undone"
        case waterGoalEdited = "water_goal_edited"
        case waterGoalReached = "water_goal_reached"
        case sleepLogged = "sleep_entry_logged"
        case sleepEdited = "sleep_entry_edited"
        case reminderOpened = "plan_reminder_opened"
        case reminderSnoozed = "plan_reminder_snoozed"
        case reminderSkippedToday = "plan_reminder_skipped_today"
        case reminderDisabled = "plan_reminder_disabled"
        case remindersEnabled = "plan_reminders_enabled"
        case checkpointReached = "mascot_checkpoint_reached"
        case returnedAfterInactivity = "user_returned_after_inactivity"
    }

    static func log(_ event: Event, _ parameters: [String: Any] = [:]) {
        var parameters = parameters
        parameters["app_area"] = "daily_plan"
        Task { @MainActor in
            AnalyticsManager.logRaw(event.rawValue, parameters: parameters)
        }
    }

    static func properties(for recommendation: PlanRecommendation, rank: Int?) -> [String: Any] {
        var parameters: [String: Any] = [
            "track": recommendation.track.analyticsValue,
            "cadence": recommendation.cadence.analyticsValue,
            "is_starter": recommendation.isStarter,
            "confidence": recommendation.confidence.rawValue
        ]
        if let rank { parameters["rank"] = rank }
        return parameters
    }

    static func amountBucket(ml: Int) -> String {
        switch ml {
        case ..<200: "lt200"
        case ..<350: "200_349"
        case ..<600: "350_599"
        default: "600_plus"
        }
    }

    static func daysBucket(_ days: Int) -> String {
        switch days {
        case ..<3: "2"
        case ..<7: "3_6"
        case ..<14: "7_13"
        default: "14_plus"
        }
    }
}

/// Local engagement measures used to judge whether the plan works: activation,
/// completion, repeat use and return after inactivity. Notification volume is
/// deliberately not one of them.
struct PlanEngagementMetrics: Equatable, Sendable {
    let activated: Bool
    let completionRate7d: Double?
    let activeDays7d: Int
    let returnsAfterInactivity: Int

    static func compute(
        records: [String: [String: PlanActionRecord]],
        journey: PlanJourneyState,
        returnsAfterInactivity: Int,
        now: Date,
        calendar: Calendar = .current
    ) -> PlanEngagementMetrics {
        let keys = (0..<7).compactMap { offset in
            calendar.date(byAdding: .day, value: -offset, to: now).map { PlanDay.key(for: $0, calendar: calendar) }
        }
        let week = keys.compactMap { records[$0] }
        let completed = week.flatMap(\.values).filter { $0.status == .completed }.count
        let skipped = week.flatMap(\.values).filter { $0.status == .skipped }.count
        let rate = completed + skipped > 0 ? Double(completed) / Double(completed + skipped) : nil
        let activeDays = keys.filter { journey.stepsByDay[$0, default: 0] > 0 || records[$0]?.values.contains { $0.status == .completed } == true }.count
        return PlanEngagementMetrics(
            activated: records.values.contains { $0.values.contains { $0.status == .completed } },
            completionRate7d: rate,
            activeDays7d: activeDays,
            returnsAfterInactivity: returnsAfterInactivity
        )
    }
}

//
//  RoutineTodayAnalytics.swift
//  AIscend
//

import Foundation

@MainActor
enum RoutineTodayAnalytics {
    static func track(
        _ event: AnalyticsEventName,
        task: RoutineTask? = nil,
        routine: Routine,
        extra: [String: Any] = [:]
    ) {
        var properties: [String: Any] = [
            "journey_day": routine.journeyDay,
            "routine_completion_percentage": Int((routine.progress * 100).rounded()),
            "routine_mode": routine.mode.rawValue,
            "app_area": "routine",
            "source_screen": "routine_today"
        ]
        if let task {
            properties["task_category"] = task.category
            properties["estimated_duration"] = task.estimatedDuration
            properties["task_source"] = task.source.rawValue
            properties["time_window"] = task.timeWindow.rawValue
        }
        properties.merge(extra) { _, new in new }
        AnalyticsManager.log(event, parameters: properties)
    }
}

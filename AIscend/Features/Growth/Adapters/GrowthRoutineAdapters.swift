//
//  GrowthRoutineAdapters.swift
//  AIscend
//

import Foundation

enum GrowthRoutineAdapter {
    static func action(
        from task: RoutineTask,
        userID: String,
        timeZoneIdentifier: String
    ) -> GrowthAction {
        let minimumDuration = min(max(task.estimatedDuration / 4, 30), 120)
        let lightDuration = min(max(task.estimatedDuration / 2, minimumDuration), max(task.estimatedDuration, minimumDuration))
        let criteria = GrowthCompletionCriteria(kind: .acknowledgement)
        let domain = growthDomain(category: task.category)

        return GrowthAction(
            id: task.id,
            userID: userID,
            domain: domain,
            title: task.title,
            description: task.description,
            estimatedDurationSeconds: task.estimatedDuration,
            priority: priority(task.priority),
            difficulty: difficulty(durationSeconds: task.estimatedDuration),
            actionType: actionType(source: task.source, domain: domain),
            completionCriteria: criteria,
            source: task.source.rawValue,
            reason: task.reason,
            linkedAnalysis: linkedAnalysis(for: task),
            recurrence: task.source == .manual ? .oneOff : .daily,
            contextAnchor: contextAnchor(for: task.timeWindow),
            scheduledWindow: scheduledWindow(for: task.timeWindow, timeZoneIdentifier: timeZoneIdentifier),
            minimumVersion: GrowthActionVariant(
                description: "Keep continuity with the smallest useful version of \(task.title.lowercased()).",
                estimatedDurationSeconds: minimumDuration,
                completionCriteria: criteria
            ),
            lightVersion: GrowthActionVariant(
                description: "Complete a reduced but useful version of \(task.title.lowercased()).",
                estimatedDurationSeconds: lightDuration,
                completionCriteria: criteria
            ),
            fullVersion: GrowthActionVariant(
                description: task.description,
                estimatedDurationSeconds: task.estimatedDuration,
                completionCriteria: criteria
            ),
            xpReward: task.xpValue,
            countsTowardDailyContinuity: task.isCurrentlyAppropriate,
            isMeaningfulGrowthAction: task.isCurrentlyAppropriate
        )
    }

    static func plan(
        from routine: Routine,
        timeZoneIdentifier: String,
        generatedBy: String = "existing_routine_adapter",
        generationVersion: String = "growth-v1"
    ) -> DailyGrowthPlan {
        let actions = routine.tasks.filter { $0.isCurrentlyAppropriate }
        let core = actions.filter { $0.priority == .high }.map(\.id)
        let recommended = actions.filter { $0.priority == .medium }.map(\.id)
        let optional = actions.filter { $0.priority == .low }.map(\.id)
        let completed = actions.filter(\.isComplete).map(\.id)
        let completionState: GrowthPlanCompletionState
        if completed.isEmpty {
            completionState = .notStarted
        } else if !core.isEmpty, Set(core).isSubset(of: Set(completed)) {
            completionState = .completed
        } else {
            completionState = .inProgress
        }

        let dateKey = GrowthCalendar(timeZoneIdentifier: timeZoneIdentifier).dateKey(for: routine.scheduledDate)
        return DailyGrowthPlan(
            id: dateKey,
            dateKey: dateKey,
            userID: routine.userID,
            timeZoneIdentifier: timeZoneIdentifier,
            generatedActionIDs: actions.map(\.id),
            coreActionIDs: core,
            recommendedActionIDs: recommended,
            optionalActionIDs: optional,
            completedActionIDs: completed,
            completionState: completionState,
            mode: planMode(routine.mode),
            generatedAt: .now,
            generatedBy: generatedBy,
            generationVersion: generationVersion
        )
    }

    static func completion(
        from completion: RoutineCompletion,
        userID: String,
        planID: String?,
        timeZoneIdentifier: String,
        wasPushInitiated: Bool,
        wasUnprompted: Bool,
        timeFromAppOpenSeconds: Double? = nil
    ) -> GrowthActionCompletion {
        GrowthActionCompletion(
            id: completion.id,
            actionID: completion.taskID,
            userID: userID,
            planID: planID,
            dateKey: completion.dateKey,
            timeZoneIdentifier: timeZoneIdentifier,
            timestamp: completion.completedAt,
            completionMode: .full,
            initiatedFromPushNotification: wasPushInitiated,
            initiatedUnprompted: wasUnprompted,
            timeFromAppOpenSeconds: timeFromAppOpenSeconds,
            xpGained: completion.xpAwarded,
            outcomeMetadata: ["source": completion.source.rawValue]
        )
    }

    private static func growthDomain(category: String) -> GrowthDomain {
        let normalized = category.lowercased()
        if normalized.contains("skin") { return .skin }
        if normalized.contains("hair") { return .hair }
        if normalized.contains("nutrition") || normalized.contains("meal") || normalized.contains("hydration") { return .nutrition }
        if normalized.contains("sleep") || normalized.contains("recovery") { return .sleepRecovery }
        if normalized.contains("style") || normalized.contains("groom") { return .style }
        if normalized.contains("fitness") || normalized.contains("body") || normalized.contains("movement") { return .fitnessBody }
        return .facialAesthetics
    }

    private static func priority(_ value: RoutineTaskPriority) -> GrowthActionPriority {
        switch value {
        case .high: .core
        case .medium: .recommended
        case .low: .low
        }
    }

    private static func difficulty(durationSeconds: Int) -> GrowthDifficulty {
        switch max(durationSeconds, 0) {
        case 0...120: .veryLow
        case 121...300: .low
        case 301...900: .moderate
        default: .challenging
        }
    }

    private static func actionType(source: RoutineTaskSource, domain: GrowthDomain) -> GrowthActionType {
        if source == .scanGenerated { return .routine }
        if domain == .nutrition { return .nutrition }
        if domain == .sleepRecovery { return .sleep }
        if domain == .fitnessBody { return .workout }
        if domain == .style || domain == .hair || domain == .skin { return .grooming }
        return .routine
    }

    private static func linkedAnalysis(for task: RoutineTask) -> GrowthLinkedAnalysis? {
        guard task.source == .scanGenerated else { return nil }
        return GrowthLinkedAnalysis(
            analysisID: task.sourceTaskID,
            analysisType: "scan_generated_routine_task",
            collectionPath: "Routines/{uid}/routineTasks",
            metricIDs: task.goalID.map { [$0] } ?? []
        )
    }

    private static func contextAnchor(for window: RoutineTaskTimeWindow) -> GrowthContextAnchor {
        GrowthContextAnchor(
            id: "time_window_\(window.rawValue)",
            title: window.title,
            source: "existing_routine"
        )
    }

    private static func scheduledWindow(
        for window: RoutineTaskTimeWindow,
        timeZoneIdentifier: String
    ) -> GrowthScheduledWindow {
        let range: (GrowthClockTime?, GrowthClockTime?)
        switch window {
        case .morning: range = (GrowthClockTime(hour: 5, minute: 0), GrowthClockTime(hour: 12, minute: 0))
        case .today: range = (GrowthClockTime(hour: 12, minute: 0), GrowthClockTime(hour: 17, minute: 0))
        case .evening: range = (GrowthClockTime(hour: 17, minute: 0), GrowthClockTime(hour: 23, minute: 59))
        case .flexible: range = (nil, nil)
        }
        return GrowthScheduledWindow(
            start: range.0,
            end: range.1,
            timeZoneIdentifier: timeZoneIdentifier,
            anchorID: "time_window_\(window.rawValue)"
        )
    }

    private static func planMode(_ mode: RoutineDayMode) -> GrowthPlanMode {
        switch mode {
        case .minimum, .illness: .minimum
        case .travel, .rest: .light
        case .standard: .full
        }
    }
}

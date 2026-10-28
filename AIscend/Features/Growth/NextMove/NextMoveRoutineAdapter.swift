//
//  NextMoveRoutineAdapter.swift
//  AIscend
//

import Foundation

enum NextMoveRoutineAdapter {
    struct AdaptedRoutine: Sendable {
        let actions: [GrowthAction]
        let candidates: [NextMoveCandidate]
        let plan: DailyGrowthPlan
    }

    static func adapt(
        sections: [RoutineSection],
        userID: String,
        timeZoneIdentifier: String,
        now: Date,
        mode: GrowthPlanMode,
        skippedActionIDs: Set<String> = []
    ) -> AdaptedRoutine {
        let growthCalendar = GrowthCalendar(timeZoneIdentifier: timeZoneIdentifier)
        let dateKey = growthCalendar.dateKey(for: now)
        var actions: [GrowthAction] = []
        var candidates: [NextMoveCandidate] = []
        var core: [String] = []
        var recommended: [String] = []
        var optional: [String] = []
        var completed: [String] = []

        for (sectionIndex, section) in sections.enumerated() {
            for step in section.steps {
                let action = action(
                    from: step,
                    section: section,
                    sectionIndex: sectionIndex,
                    userID: userID,
                    timeZoneIdentifier: timeZoneIdentifier
                )
                actions.append(action)
                switch action.priority {
                case .core: core.append(action.id)
                case .recommended: recommended.append(action.id)
                case .low: optional.append(action.id)
                }
                if step.isComplete {
                    completed.append(action.id)
                } else if !skippedActionIDs.contains(action.id) {
                    candidates.append(
                        NextMoveCandidate(
                            action: action,
                            expectedValue: expectedValue(for: action.priority),
                            contextualAnchorIDs: [section.id]
                        )
                    )
                }
            }
        }

        let completionState: GrowthPlanCompletionState
        if completed.isEmpty {
            completionState = .notStarted
        } else if !core.isEmpty, Set(core).isSubset(of: Set(completed)) {
            completionState = .completed
        } else {
            completionState = .inProgress
        }
        let plan = DailyGrowthPlan(
            id: dateKey,
            dateKey: dateKey,
            userID: userID,
            timeZoneIdentifier: timeZoneIdentifier,
            generatedActionIDs: actions.map(\.id),
            coreActionIDs: core,
            recommendedActionIDs: recommended,
            optionalActionIDs: optional,
            completedActionIDs: completed,
            completionState: completionState,
            mode: mode,
            generatedAt: now,
            generatedBy: "next_move_existing_routine_adapter",
            generationVersion: "next-move-v1"
        )
        return AdaptedRoutine(actions: actions, candidates: candidates, plan: plan)
    }

    static func goals(from values: [AnalysisGoal]) -> [GrowthGoal] {
        values.map {
            GrowthGoal(
                id: $0.rawValue,
                title: $0.title,
                domain: domain(for: $0),
                source: "analysis_goals"
            )
        }
    }

    static func domainPriorities(from goals: [GrowthGoal]) -> [GrowthDomain: Double] {
        var values: [GrowthDomain: Double] = [:]
        for (index, goal) in goals.enumerated() {
            let rankWeight = max(1 - Double(index) * 0.12, 0.5)
            values[goal.domain] = max(values[goal.domain] ?? 0, rankWeight)
        }
        return values
    }

    static func recommendationSignals(
        from insights: [RoutinePersonalisationInsight],
        now: Date
    ) -> [NextMoveRecommendationSignal] {
        insights.compactMap { insight in
            guard let category = insight.category else { return nil }
            return NextMoveRecommendationSignal(
                id: insight.id,
                domain: domain(for: category),
                strength: insight.confidence,
                createdAt: now
            )
        }
    }

    static func localCompletions(
        from records: [RoutineCompletionRecord],
        userID: String,
        timeZoneIdentifier: String
    ) -> [GrowthActionCompletion] {
        records.compactMap { record in
            guard let completedAt = record.completedAt, !record.wasSkipped else { return nil }
            let actionID = actionID(stepID: record.routineItemId)
            return GrowthActionCompletion(
                id: "local|\(record.id)",
                actionID: actionID,
                userID: userID,
                dateKey: GrowthCalendar(timeZoneIdentifier: timeZoneIdentifier).dateKey(for: completedAt),
                timeZoneIdentifier: timeZoneIdentifier,
                timestamp: completedAt,
                completionMode: .full,
                initiatedFromPushNotification: false,
                initiatedUnprompted: true,
                xpGained: 0,
                outcomeMetadata: ["source": "routine_intelligence_local_history"]
            )
        }
    }

    static func stepID(from action: GrowthAction) -> String? {
        action.extensionData["routineStepID"]
    }

    static func action(
        from step: RoutineStep,
        section: RoutineSection,
        sectionIndex: Int,
        userID: String,
        timeZoneIdentifier: String
    ) -> GrowthAction {
        let category = RoutineHabitCategory.inferred(stepID: step.id, title: step.title, sectionID: section.id)
        let minutes = RoutineDurationEstimator.estimatedDuration(for: step.id, category: category)
        let seconds = max(minutes * 60, 30)
        let minimumSeconds = min(max(seconds / 4, 30), 120)
        let lightSeconds = min(max(seconds / 2, minimumSeconds), seconds)
        let criteria = GrowthCompletionCriteria(kind: .acknowledgement)
        let priority: GrowthActionPriority = switch sectionIndex {
        case 0: .core
        case 1: .recommended
        default: .low
        }
        let domain = domain(for: category)
        let anchor = GrowthContextAnchor(
            id: section.id,
            title: section.title,
            detail: section.subtitle,
            source: "existing_routine"
        )
        return GrowthAction(
            id: actionID(stepID: step.id),
            userID: userID,
            domain: domain,
            title: step.title,
            description: step.detail,
            estimatedDurationSeconds: seconds,
            priority: priority,
            difficulty: difficulty(for: seconds),
            actionType: actionType(for: category),
            completionCriteria: criteria,
            source: "existing_daily_routine",
            reason: step.detail,
            recurrence: .daily,
            contextAnchor: anchor,
            scheduledWindow: scheduledWindow(
                sectionID: section.id,
                sectionTitle: section.title,
                timeZoneIdentifier: timeZoneIdentifier,
                anchorID: anchor.id
            ),
            minimumVersion: GrowthActionVariant(
                description: "Complete the smallest useful version of \(step.title.lowercased()).",
                estimatedDurationSeconds: minimumSeconds,
                completionCriteria: criteria
            ),
            lightVersion: GrowthActionVariant(
                description: "Complete a lighter useful version of \(step.title.lowercased()).",
                estimatedDurationSeconds: lightSeconds,
                completionCriteria: criteria
            ),
            fullVersion: GrowthActionVariant(
                description: step.detail,
                estimatedDurationSeconds: seconds,
                completionCriteria: criteria
            ),
            xpReward: XPSystem.baseXP(forRoutineItemID: step.id),
            countsTowardDailyContinuity: true,
            isMeaningfulGrowthAction: true,
            extensionData: [
                "routineStepID": step.id,
                "routineSectionID": section.id,
                "symbol": step.symbol
            ]
        )
    }

    private static func actionID(stepID: String) -> String {
        "routine|\(stepID)"
    }

    private static func expectedValue(for priority: GrowthActionPriority) -> Double {
        switch priority {
        case .core: 0.9
        case .recommended: 0.7
        case .low: 0.5
        }
    }

    private static func domain(for goal: AnalysisGoal) -> GrowthDomain {
        switch goal {
        case .skin: .skin
        case .hair: .hair
        case .jawline, .eyes, .symmetry, .overallAttractiveness: .facialAesthetics
        }
    }

    private static func domain(for category: RoutineHabitCategory) -> GrowthDomain {
        switch category {
        case .skincare: .skin
        case .movement: .fitnessBody
        case .hydration, .nutrition: .nutrition
        case .grooming: .hair
        case .recovery: .sleepRecovery
        case .mindset, .planning, .focus, .reflection: .facialAesthetics
        }
    }

    private static func actionType(for category: RoutineHabitCategory) -> GrowthActionType {
        switch category {
        case .movement: .workout
        case .hydration, .nutrition: .nutrition
        case .recovery: .sleep
        case .skincare, .grooming: .grooming
        case .reflection: .reflection
        default: .routine
        }
    }

    private static func difficulty(for seconds: Int) -> GrowthDifficulty {
        switch seconds {
        case 0...120: .veryLow
        case 121...300: .low
        case 301...900: .moderate
        default: .challenging
        }
    }

    private static func scheduledWindow(
        sectionID: String,
        sectionTitle: String,
        timeZoneIdentifier: String,
        anchorID: String
    ) -> GrowthScheduledWindow? {
        let searchable = "\(sectionID) \(sectionTitle)".lowercased()
        let range: (GrowthClockTime, GrowthClockTime)?
        if searchable.contains("launch") || searchable.contains("morning") {
            range = (GrowthClockTime(hour: 5, minute: 0), GrowthClockTime(hour: 12, minute: 0))
        } else if searchable.contains("close") || searchable.contains("evening") || searchable.contains("night") {
            range = (GrowthClockTime(hour: 17, minute: 0), GrowthClockTime(hour: 23, minute: 59))
        } else if searchable.contains("midday") || searchable.contains("momentum") || searchable.contains("afternoon") {
            range = (GrowthClockTime(hour: 11, minute: 0), GrowthClockTime(hour: 18, minute: 0))
        } else {
            range = nil
        }
        guard let range else { return nil }
        return GrowthScheduledWindow(
            start: range.0,
            end: range.1,
            timeZoneIdentifier: timeZoneIdentifier,
            anchorID: anchorID
        )
    }
}

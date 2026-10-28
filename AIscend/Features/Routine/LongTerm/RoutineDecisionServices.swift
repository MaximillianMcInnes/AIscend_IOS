//
//  RoutineDecisionServices.swift
//  AIscend
//

import Foundation

struct RoutineAdaptationService: Sendable {
    func proposals(
        records: [RoutineCompletionRecord],
        scanComparison: GlowUpComparison? = nil,
        notificationEvents: [NotificationEffectivenessEvent] = [],
        now: Date = .now,
        calendar: Calendar = .current
    ) -> [RoutineAdaptationProposal] {
        guard let cutoff = calendar.date(byAdding: .day, value: -30, to: now) else { return [] }
        let recent = records.filter { record in
            guard let date = date(from: record.date, calendar: calendar) else { return false }
            return date >= cutoff
        }
        let groups = Dictionary(grouping: recent, by: \.routineItemId)
        var results: [RoutineAdaptationProposal] = []

        for (taskID, taskRecords) in groups {
            let skipped = taskRecords.filter(\.wasSkipped).count
            let completed = taskRecords.filter { $0.completedAt != nil && !$0.wasSkipped }
            let sampleCount = taskRecords.count
            let title = taskRecords.first?.title ?? "Routine action"

            if sampleCount >= 4, Double(skipped) / Double(sampleCount) >= 0.60 {
                results.append(proposal(
                    id: "remove|\(taskID)",
                    kind: .removeTask,
                    taskID: taskID,
                    title: "Remove \(title.lowercased())?",
                    reason: "You skipped this in most recent opportunities. Removing a low-value loop may make the routine easier to trust.",
                    confidence: min(Double(sampleCount) / 10, 0.92),
                    requiresConfirmation: true,
                    now: now
                ))
            }

            let completionWindows = completed.compactMap(\.completedAt).map(RoutineTimeWindow.resolved(from:))
            let plannedWindows = completed.compactMap(\.scheduledTime).map(RoutineTimeWindow.resolved(from:))
            if completionWindows.count >= 4,
               let actual = mostCommon(completionWindows),
               let planned = mostCommon(plannedWindows),
               actual != planned,
               actual != .unknown {
                results.append(proposal(
                    id: "move|\(taskID)|\(actual.rawValue)",
                    kind: .moveTimeWindow,
                    taskID: taskID,
                    title: "Move \(title.lowercased()) to \(actual.title.lowercased())?",
                    reason: "Your completion history shows this action fits better in the \(actual.title.lowercased()).",
                    confidence: min(Double(completionWindows.count) / 10, 0.90),
                    requiresConfirmation: true,
                    now: now
                ))
            }
        }

        let routineEvents = notificationEvents.filter { $0.category == "routineReminder" && $0.occurredAt >= cutoff }
        let unprompted = routineEvents.filter { $0.outcome == .completedWithoutPrompt }.count
        if unprompted >= 5 {
            results.append(proposal(
                id: "reduce-reminder|routine",
                kind: .reduceReminder,
                taskID: nil,
                title: "Use fewer routine reminders",
                reason: "You usually complete the routine without a prompt, so reminders can step back.",
                confidence: min(Double(unprompted) / 10, 0.95),
                requiresConfirmation: false,
                now: now
            ))
        }

        if let comparison = scanComparison {
            if let improved = comparison.metricDeltas
                .filter({ ($0.delta ?? 0) >= 3 })
                .max(by: { ($0.delta ?? 0) < ($1.delta ?? 0) }) {
                results.append(proposal(
                    id: "scan-improved|\(improved.metricID.rawValue)|\(comparison.latest.id)",
                    kind: .reprioritise,
                    taskID: nil,
                    title: "Rebalance your plan around recent progress",
                    reason: "\(improved.title) improved by \(String(format: "%.1f", improved.delta ?? 0)) points. AIscend can protect that gain while focusing on the next opportunity.",
                    confidence: 0.86,
                    requiresConfirmation: true,
                    now: now
                ))
            }
        }

        return results
            .sorted {
                if $0.requiresConfirmation != $1.requiresConfirmation { return $0.requiresConfirmation }
                if $0.confidence != $1.confidence { return $0.confidence > $1.confidence }
                return $0.id < $1.id
            }
    }

    private func proposal(
        id: String,
        kind: RoutineAdaptationChangeKind,
        taskID: String?,
        title: String,
        reason: String,
        confidence: Double,
        requiresConfirmation: Bool,
        now: Date
    ) -> RoutineAdaptationProposal {
        RoutineAdaptationProposal(
            id: id,
            kind: kind,
            taskID: taskID,
            title: title,
            reason: reason,
            confidence: confidence,
            requiresConfirmation: requiresConfirmation,
            createdAt: now
        )
    }

    private func mostCommon<T: Hashable>(_ values: [T]) -> T? {
        Dictionary(grouping: values, by: { $0 }).max { $0.value.count < $1.value.count }?.key
    }

    private func date(from key: String, calendar: Calendar) -> Date? {
        let values = key.split(separator: "-").compactMap { Int($0) }
        guard values.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: values[0], month: values[1], day: values[2]))
    }
}

struct AdaptiveNotificationService: Sendable {
    func shouldSchedule(
        category: String,
        events: [NotificationEffectivenessEvent],
        now: Date = .now,
        calendar: Calendar = .current
    ) -> Bool {
        guard let cutoff = calendar.date(byAdding: .day, value: -28, to: now) else { return true }
        let recent = events.filter { $0.category == category && $0.occurredAt >= cutoff }
        let unprompted = recent.filter { $0.outcome == .completedWithoutPrompt }.count
        let opened = recent.filter { $0.outcome == .opened || $0.outcome == .completedAfterOpen }.count
        if unprompted >= 5 && opened == 0 { return false }

        let scheduled = recent.filter { $0.outcome == .scheduled }.count
        let completedAfterOpen = recent.filter { $0.outcome == .completedAfterOpen }.count
        if scheduled >= 8, Double(completedAfterOpen) / Double(scheduled) < 0.10, unprompted >= 3 {
            return false
        }
        return true
    }
}

struct NextBestActionService: Sendable {
    func action(
        routine: Routine,
        nextRoutineTask: RoutineTask?,
        recoveryState: RoutineRecoveryState,
        weeklyReview: WeeklyRoutineReview,
        scanIsDue: Bool,
        hasUnreviewedProgress: Bool,
        goalsNeedReview: Bool = false
    ) -> NextBestAction {
        switch recoveryState {
        case .baselineRefresh(let daysAway):
            return NextBestAction(
                kind: .scan,
                title: "Update your baseline",
                detail: "A lot can change in \(daysAway) days. A quick scan will rebuild a lightweight plan.",
                routineTask: nil,
                reason: "return_after_inactivity"
            )
        case .gentleReturn:
            if let nextRoutineTask {
                return taskAction(nextRoutineTask, reason: "gentle_return")
            }
        case .active:
            break
        }

        if weeklyReview.isDue {
            return NextBestAction(
                kind: .weeklyReview,
                title: "Review your week",
                detail: weeklyReview.scanIsDue ? "Your review is ready and a progress scan is due." : "See what worked and tune only what matters.",
                routineTask: nil,
                reason: "weekly_checkpoint_due"
            )
        }
        if let nextRoutineTask { return taskAction(nextRoutineTask, reason: "routine_task_available") }
        if scanIsDue {
            return NextBestAction(
                kind: .scan,
                title: "Check your progress",
                detail: "Your next matched scan is due.",
                routineTask: nil,
                reason: "scan_due"
            )
        }
        if hasUnreviewedProgress {
            return NextBestAction(
                kind: .progressReview,
                title: "See what changed",
                detail: "Your latest comparison is ready.",
                routineTask: nil,
                reason: "progress_unreviewed"
            )
        }
        if goalsNeedReview {
            return NextBestAction(
                kind: .updateGoal,
                title: "Choose your next focus",
                detail: "Your current goal is ready for a quick review.",
                routineTask: nil,
                reason: "goal_review_due"
            )
        }
        if routine.progress >= routine.schedule.fullDayCompletionThreshold || routine.mode == .rest {
            return NextBestAction(
                kind: .rest,
                title: "You're done for today",
                detail: "Everything is on track. Come back tomorrow.",
                routineTask: nil,
                reason: "day_complete"
            )
        }
        return NextBestAction(
            kind: .nothingRequired,
            title: "You're clear for now",
            detail: "The next useful action will appear when it is appropriate.",
            routineTask: nil,
            reason: "nothing_useful_available"
        )
    }

    private func taskAction(_ task: RoutineTask, reason: String) -> NextBestAction {
        NextBestAction(
            kind: .routineTask,
            title: task.title,
            detail: task.reason.isEmpty ? task.description : task.reason,
            routineTask: task,
            reason: reason
        )
    }
}

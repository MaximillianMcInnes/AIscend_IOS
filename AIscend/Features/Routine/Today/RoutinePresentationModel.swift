//
//  RoutinePresentationModel.swift
//  AIscend
//

import Foundation

struct RoutineTodayPresentationSnapshot: Equatable, Sendable {
    static let empty = RoutineTodayPresentationSnapshot(
        visibleTasks: [],
        hiddenTasks: [],
        completedTasks: [],
        futureTasks: [],
        progress: 0
    )

    let visibleTasks: [RoutineTask]
    let hiddenTasks: [RoutineTask]
    let completedTasks: [RoutineTask]
    let futureTasks: [RoutineTask]
    let progress: Double

    var hiddenTaskCount: Int { hiddenTasks.count }
}

enum RoutineTodayPresentationBuilder {
    static let visibleTaskLimit = 5

    static func make(
        routine: Routine,
        nextTaskID: String?,
        now: Date = .now,
        calendar: Calendar = .current,
        visibleLimit: Int = visibleTaskLimit
    ) -> RoutineTodayPresentationSnapshot {
        let currentWindow = RoutineTaskTimeWindow.current(at: now, calendar: calendar)
        let activeTasks = uniqueTasks(routine.activeTasks)
            .filter { $0.status != .skipped }
        let completedTasks = activeTasks
            .filter(\.isComplete)
            .sorted(by: completedSort)
        let futureTasks = activeTasks
            .filter { !$0.isComplete && isFuture($0, currentWindow: currentWindow) }
            .sorted(by: taskSort(nextTaskID: nextTaskID, currentWindow: currentWindow))
        let outstandingTasks = activeTasks
            .filter { !$0.isComplete && !isFuture($0, currentWindow: currentWindow) }
            .sorted(by: taskSort(nextTaskID: nextTaskID, currentWindow: currentWindow))
        let splitIndex = min(max(visibleLimit, 0), outstandingTasks.count)

        return RoutineTodayPresentationSnapshot(
            visibleTasks: Array(outstandingTasks.prefix(splitIndex)),
            hiddenTasks: Array(outstandingTasks.dropFirst(splitIndex)),
            completedTasks: completedTasks,
            futureTasks: futureTasks,
            progress: routine.progress
        )
    }

    private static func uniqueTasks(_ tasks: [RoutineTask]) -> [RoutineTask] {
        var seen = Set<String>()
        return tasks.filter { seen.insert($0.id).inserted }
    }

    private static func isFuture(
        _ task: RoutineTask,
        currentWindow: RoutineTaskTimeWindow
    ) -> Bool {
        if task.status == .upcoming {
            return true
        }

        return task.timeWindow == .evening && currentWindow != .evening
    }

    private static func taskSort(
        nextTaskID: String?,
        currentWindow: RoutineTaskTimeWindow
    ) -> (RoutineTask, RoutineTask) -> Bool {
        { lhs, rhs in
            let lhsNext = lhs.id == nextTaskID
            let rhsNext = rhs.id == nextTaskID
            if lhsNext != rhsNext { return lhsNext }

            let lhsCurrent = lhs.timeWindow == currentWindow || lhs.timeWindow == .flexible
            let rhsCurrent = rhs.timeWindow == currentWindow || rhs.timeWindow == .flexible
            if lhsCurrent != rhsCurrent { return lhsCurrent }

            if lhs.priority != rhs.priority { return lhs.priority.rawValue > rhs.priority.rawValue }
            if lhs.timeWindow.sortRank != rhs.timeWindow.sortRank {
                return lhs.timeWindow.sortRank < rhs.timeWindow.sortRank
            }
            return lhs.id < rhs.id
        }
    }

    private static func completedSort(_ lhs: RoutineTask, _ rhs: RoutineTask) -> Bool {
        let lhsDate = lhs.completionTimestamp ?? .distantPast
        let rhsDate = rhs.completionTimestamp ?? .distantPast
        if lhsDate != rhsDate { return lhsDate > rhsDate }
        return lhs.id < rhs.id
    }
}

@MainActor
final class RoutinePresentationModel: ObservableObject {
    private struct CacheKey: Equatable {
        let routine: Routine
        let nextTaskID: String?
        let currentWindow: RoutineTaskTimeWindow
        let visibleLimit: Int
    }

    private var cachedKey: CacheKey?
    private var cachedSnapshot = RoutineTodayPresentationSnapshot.empty

    func todaySnapshot(
        routine: Routine,
        nextTaskID: String?,
        now: Date = .now,
        calendar: Calendar = .current,
        visibleLimit: Int = RoutineTodayPresentationBuilder.visibleTaskLimit
    ) -> RoutineTodayPresentationSnapshot {
        let key = CacheKey(
            routine: routine,
            nextTaskID: nextTaskID,
            currentWindow: RoutineTaskTimeWindow.current(at: now, calendar: calendar),
            visibleLimit: visibleLimit
        )
        if cachedKey == key {
            return cachedSnapshot
        }

        let snapshot = RoutineTodayPresentationBuilder.make(
            routine: routine,
            nextTaskID: nextTaskID,
            now: now,
            calendar: calendar,
            visibleLimit: visibleLimit
        )
        cachedKey = key
        cachedSnapshot = snapshot
        return snapshot
    }
}

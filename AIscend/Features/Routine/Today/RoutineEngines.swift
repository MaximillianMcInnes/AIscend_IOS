//
//  RoutineEngines.swift
//  AIscend
//

import Foundation

struct NextAscensionTaskEngine: Sendable {
    func nextTask(
        in routine: Routine,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> RoutineTask? {
        rankedTasks(in: routine, now: now, calendar: calendar).first
    }

    func rankedTasks(
        in routine: Routine,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> [RoutineTask] {
        let completedIDs = Set(routine.tasks.filter(\.isComplete).map(\.id))
        let currentWindow = RoutineTaskTimeWindow.current(at: now, calendar: calendar)
        let today = calendar.startOfDay(for: now)

        return routine.activeTasks
            .filter { task in
                guard task.isActionable else { return false }
                guard task.isCurrentlyAppropriate else { return false }
                guard task.dependencyIDs.allSatisfy(completedIDs.contains) else { return false }
                return calendar.startOfDay(for: task.scheduledDate) <= today
            }
            .sorted { lhs, rhs in
                let lhsScore = score(for: lhs, currentWindow: currentWindow, now: now)
                let rhsScore = score(for: rhs, currentWindow: currentWindow, now: now)
                if lhsScore != rhsScore { return lhsScore > rhsScore }
                if lhs.scheduledDate != rhs.scheduledDate { return lhs.scheduledDate < rhs.scheduledDate }
                return lhs.id < rhs.id
            }
    }

    private func score(
        for task: RoutineTask,
        currentWindow: RoutineTaskTimeWindow,
        now: Date
    ) -> Double {
        var score = Double(task.priority.rawValue * 30)
        score += min(max(task.goalRelevance, 0), 1) * 24

        if task.status == .inProgress { score += 38 }
        if task.status == .available { score += 18 }

        switch (task.timeWindow, currentWindow) {
        case (.flexible, _): score += 72
        case let (taskWindow, activeWindow) where taskWindow == activeWindow: score += 110
        case (.morning, .today), (.morning, .evening), (.today, .evening): score += 42
        case (.today, .morning): score += 8
        case (.evening, .morning): score -= 90
        case (.evening, .today): score -= 28
        default: break
        }

        let effortMinutes = Double(max(task.estimatedDuration, 0)) / 60.0
        score += max(18 - effortMinutes, 0)
        score -= min(abs(task.scheduledDate.timeIntervalSince(now)) / 3600.0, 24)
        return score
    }
}

struct MinimumRoutineEngine: Sendable {
    func tasks(
        from routine: Routine,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> [RoutineTask] {
        let currentWindow = RoutineTaskTimeWindow.current(at: now, calendar: calendar)
        let candidates = routine.tasks
            .filter { $0.isMinimumRoutineEligible && !$0.isComplete && $0.status != .skipped }
            .sorted { lhs, rhs in
                let lhsWindow = windowScore(lhs.timeWindow, current: currentWindow)
                let rhsWindow = windowScore(rhs.timeWindow, current: currentWindow)
                if lhsWindow != rhsWindow { return lhsWindow > rhsWindow }
                if lhs.priority != rhs.priority { return lhs.priority.rawValue > rhs.priority.rawValue }
                if lhs.estimatedDuration != rhs.estimatedDuration {
                    return lhs.estimatedDuration < rhs.estimatedDuration
                }
                return lhs.id < rhs.id
            }

        var selected: [RoutineTask] = []
        var representedCategories = Set<String>()
        for task in candidates where selected.count < routine.schedule.minimumRoutineMaximumTaskCount {
            if representedCategories.insert(task.category).inserted || selected.count < routine.schedule.minimumMeaningfulTaskCount {
                selected.append(task)
            }
        }

        return selected
    }

    private func windowScore(_ window: RoutineTaskTimeWindow, current: RoutineTaskTimeWindow) -> Int {
        if window == current { return 3 }
        if window == .flexible { return 2 }
        if window.sortRank < current.sortRank { return 1 }
        return 0
    }
}

struct RoutineQualificationEngine: Sendable {
    func qualification(for routine: Routine) -> RoutineDayQualification {
        let tasks = routine.activeTasks
        guard !tasks.isEmpty else { return .pending }

        let completed = tasks.filter(\.isComplete).count
        let completionRate = Double(completed) / Double(tasks.count)

        if routine.mode == .minimum {
            let required = min(routine.schedule.minimumMeaningfulTaskCount, tasks.count)
            return completed >= required ? .minimumDay : .pending
        }

        return completionRate >= routine.schedule.fullDayCompletionThreshold ? .fullDay : .pending
    }
}

struct RoutineStreakEngine: Sendable {
    func history(
        replacing day: RoutineStreakDay,
        in history: RoutineStreakHistory,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> RoutineStreakHistory {
        var daysByKey = Dictionary(uniqueKeysWithValues: history.days.map { ($0.dateKey, $0) })
        daysByKey[day.dateKey] = day
        let days = daysByKey.values.sorted { $0.dateKey < $1.dateKey }
        let qualifiedKeys = Set(days.filter { $0.qualification.qualifiesForStreak }.map(\.dateKey))

        var longest = 0
        var running = 0
        var previousDate: Date?
        for item in days where item.qualification != .pending {
            guard let date = date(from: item.dateKey, calendar: calendar) else { continue }
            if item.qualification.qualifiesForStreak {
                if let previousDate,
                   let expected = calendar.date(byAdding: .day, value: 1, to: previousDate),
                   calendar.isDate(expected, inSameDayAs: date) {
                    running += 1
                } else {
                    running = 1
                }
                longest = max(longest, running)
            } else {
                running = 0
            }
            previousDate = date
        }

        let today = calendar.startOfDay(for: now)
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today) ?? today
        var cursor = qualifiedKeys.contains(RoutineDateKey.value(for: today, calendar: calendar)) ? today : yesterday
        var current = 0
        while qualifiedKeys.contains(RoutineDateKey.value(for: cursor, calendar: calendar)) {
            current += 1
            guard let prior = calendar.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = prior
        }

        return RoutineStreakHistory(days: days, currentStreak: current, longestStreak: max(longest, current))
    }

    private func date(from key: String, calendar: Calendar) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }
}

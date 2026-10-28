//
//  StepGoalAdvisor.swift
//  AIscend
//
//  Pure step maths for Apple Health data: the smart daily goal and the step
//  insight shown on the Insights tab. Kept free of HealthKit so it can be tested.
//

import Foundation

struct HealthStepDay: Equatable, Identifiable {
    let date: Date
    let steps: Int

    var id: Date { date }
}

struct StepGoalRecommendation: Equatable {
    let goal: Int
    /// Median steps on days the phone or Watch was actually carried.
    let baseline: Int
    let sampleDays: Int
}

struct StepInsightSummary: Equatable {
    /// Six previous days plus today, oldest → newest.
    let lastSevenDays: [HealthStepDay]
    let averageLast7: Int?
    let averagePrevious7: Int?
    let goalHitsLast7: Int
    let goalStreak: Int
    let bestDay: HealthStepDay?
    let headline: String
}

enum StepGoalAdvisor {
    /// Days under this are treated as "phone left on the desk" and ignored.
    static let carriedDayThreshold = 500
    static let minimumSampleDays = 5
    /// Roughly 100 steps per minute of brisk walking.
    static let stepsPerWalkingMinute = 100

    /// Goal a little above a typical day: +10%, at least +500 and at most +2,000 so it
    /// stays reachable, rounded to the nearest 500.
    static func recommendation(
        completedDays: [HealthStepDay],
        range: ClosedRange<Int>
    ) -> StepGoalRecommendation? {
        let counted = completedDays.map(\.steps).filter { $0 >= carriedDayThreshold }
        guard counted.count >= minimumSampleDays else { return nil }
        let baseline = median(counted)
        let bump = min(max(Double(baseline) * 0.10, 500), 2_000)
        let rounded = Int(((Double(baseline) + bump) / 500).rounded()) * 500
        return StepGoalRecommendation(
            goal: min(max(rounded, range.lowerBound), range.upperBound),
            baseline: baseline,
            sampleDays: counted.count
        )
    }

    /// `history` is oldest → newest with today last. Nil when no carried day exists.
    static func summary(history: [HealthStepDay], goal: Int) -> StepInsightSummary? {
        guard let today = history.last,
              history.contains(where: { $0.steps >= carriedDayThreshold }) else { return nil }
        let completed = Array(history.dropLast())
        let lastSeven = Array(history.suffix(7))
        let averageLast7 = average(completed.suffix(7))
        let averagePrevious7 = average(completed.dropLast(7).suffix(7))
        let hits = lastSeven.filter { $0.steps >= goal }.count

        var streak = today.steps >= goal ? 1 : 0
        for day in completed.reversed() {
            guard day.steps >= goal else { break }
            streak += 1
        }

        let best = completed.max { $0.steps < $1.steps }.flatMap { $0.steps >= carriedDayThreshold ? $0 : nil }

        return StepInsightSummary(
            lastSevenDays: lastSeven,
            averageLast7: averageLast7,
            averagePrevious7: averagePrevious7,
            goalHitsLast7: hits,
            goalStreak: streak,
            bestDay: best,
            headline: headline(
                goal: goal,
                streak: streak,
                hits: hits,
                averageLast7: averageLast7,
                averagePrevious7: averagePrevious7
            )
        )
    }

    private static func headline(
        goal: Int,
        streak: Int,
        hits: Int,
        averageLast7: Int?,
        averagePrevious7: Int?
    ) -> String {
        if streak >= 3 {
            return "\(streak)-day step goal streak. Keep it going today."
        }
        if let current = averageLast7, let previous = averagePrevious7, previous > 0 {
            let change = Double(current - previous) / Double(previous)
            let percent = Int((abs(change) * 100).rounded())
            if change >= 0.10 {
                return "Averaging \(current.formatted()) steps a day, up \(percent)% on the week before."
            }
            if change <= -0.10 {
                return "Steps are down \(percent)% on the week before. A 15-minute walk adds about 1,500."
            }
        }
        if hits >= 4 {
            return "You hit your step goal on \(hits) of the last 7 days."
        }
        if let current = averageLast7, current < goal {
            let minutes = walkingMinutes(for: goal - current)
            return "You average \((goal - current).formatted()) steps under your goal, about \(minutes) minutes of walking a day."
        }
        if let current = averageLast7 {
            return "Your typical day is \(current.formatted()) steps."
        }
        return "Keep your phone or Watch on you so AIscend can learn your typical day."
    }

    /// Rounded up to the nearest 5 minutes.
    static func walkingMinutes(for steps: Int) -> Int {
        let minutes = Double(max(steps, 0)) / Double(stepsPerWalkingMinute)
        return max(5, Int((minutes / 5).rounded(.up)) * 5)
    }

    private static func average<S: Sequence>(_ days: S) -> Int? where S.Element == HealthStepDay {
        let counted = days.map(\.steps).filter { $0 >= carriedDayThreshold }
        guard !counted.isEmpty else { return nil }
        return counted.reduce(0, +) / counted.count
    }

    private static func median(_ values: [Int]) -> Int {
        let sorted = values.sorted()
        let middle = sorted.count / 2
        return sorted.count.isMultiple(of: 2) ? (sorted[middle - 1] + sorted[middle]) / 2 : sorted[middle]
    }
}

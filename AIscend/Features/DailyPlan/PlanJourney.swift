//
//  PlanJourney.swift
//  AIscend
//
//  The shared journey with the mascot. Useful actions earn steps, capped per day
//  so repeated logging can't farm progress. When the user goes quiet the mascot
//  waits at the last checkpoint; progress is never taken away.
//

import Foundation

struct PlanJourneyState: Codable, Equatable, Sendable {
    static let stepsPerCheckpoint = 6
    static let dailyStepCap = 4
    static let inactivityDays = 2

    var steps = 0
    var stepsByDay: [String: Int] = [:]
    /// `dayKey|event` keys already rewarded, so the same action never pays twice.
    var rewardedKeys: Set<String> = []
    var lastActiveDayKey: String?
    /// Set on the day the user came back after going quiet.
    var returnedDayKey: String?
    var returnedAfterDays: Int?
    var lastCheckpointCelebrated = 0
    var seededFromLegacy = false

    init() {}

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        steps = try container.decodeIfPresent(Int.self, forKey: .steps) ?? 0
        stepsByDay = try container.decodeIfPresent([String: Int].self, forKey: .stepsByDay) ?? [:]
        rewardedKeys = try container.decodeIfPresent(Set<String>.self, forKey: .rewardedKeys) ?? []
        lastActiveDayKey = try container.decodeIfPresent(String.self, forKey: .lastActiveDayKey)
        returnedDayKey = try container.decodeIfPresent(String.self, forKey: .returnedDayKey)
        returnedAfterDays = try container.decodeIfPresent(Int.self, forKey: .returnedAfterDays)
        lastCheckpointCelebrated = try container.decodeIfPresent(Int.self, forKey: .lastCheckpointCelebrated) ?? 0
        seededFromLegacy = try container.decodeIfPresent(Bool.self, forKey: .seededFromLegacy) ?? false
    }

    var checkpoint: Int { steps / Self.stepsPerCheckpoint }
    var stepsIntoCheckpoint: Int { steps % Self.stepsPerCheckpoint }
    var progressToNextCheckpoint: Double { Double(stepsIntoCheckpoint) / Double(Self.stepsPerCheckpoint) }

    func stepsToday(_ dayKey: String) -> Int { stepsByDay[dayKey] ?? 0 }

    func daysInactive(asOf dayKey: String, calendar: Calendar = .current) -> Int {
        guard let last = lastActiveDayKey else { return 0 }
        return max(PlanDay.daysBetween(last, dayKey, calendar: calendar) ?? 0, 0)
    }

    func isWaiting(asOf dayKey: String, calendar: Calendar = .current) -> Bool {
        lastActiveDayKey != nil && lastActiveDayKey != dayKey && daysInactive(asOf: dayKey, calendar: calendar) >= Self.inactivityDays
    }

    struct AwardResult: Equatable {
        var stepAwarded = false
        var reachedCheckpoint: Int?
        var returnedAfterDays: Int?
    }

    /// Records a useful action. Activity always counts toward "active today"; a step
    /// is added only if this event hasn't been rewarded today and the daily cap allows.
    mutating func record(event: String, dayKey: String, calendar: Calendar = .current) -> AwardResult {
        var result = AwardResult()

        if lastActiveDayKey != dayKey {
            let gap = daysInactive(asOf: dayKey, calendar: calendar)
            if lastActiveDayKey != nil, gap >= Self.inactivityDays {
                returnedDayKey = dayKey
                returnedAfterDays = gap
                result.returnedAfterDays = gap
            }
            lastActiveDayKey = dayKey
        }

        let key = "\(dayKey)|\(event)"
        guard !rewardedKeys.contains(key), stepsToday(dayKey) < Self.dailyStepCap else { return result }
        rewardedKeys.insert(key)
        stepsByDay[dayKey, default: 0] += 1
        let before = checkpoint
        steps += 1
        result.stepAwarded = true
        if checkpoint > before {
            result.reachedCheckpoint = checkpoint
        }
        return result
    }

    /// Starting steps for people who used AIscend before the journey existed:
    /// one per past check-in day, up to three checkpoints. Runs once.
    mutating func seedFromLegacyIfNeeded(activeDays: Int, lastActiveDayKey legacyLastActive: String?) {
        guard !seededFromLegacy else { return }
        seededFromLegacy = true
        guard steps == 0, activeDays > 0 else { return }
        steps = min(activeDays, Self.stepsPerCheckpoint * 3)
        lastCheckpointCelebrated = checkpoint
        if lastActiveDayKey == nil { lastActiveDayKey = legacyLastActive }
    }

    mutating func prune(keepingDaysSince cutoffKey: String) {
        stepsByDay = stepsByDay.filter { $0.key >= cutoffKey }
        rewardedKeys = rewardedKeys.filter { ($0.split(separator: "|").first.map(String.init) ?? "") >= cutoffKey }
    }
}

// MARK: - Mascot

enum PlanMascotState: String, Hashable, Sendable {
    case ready
    case progressing
    case celebrating
    case waiting
    case welcomeBack
    case windDown
}

enum PlanMascotTarget: Hashable, Sendable {
    case item(String)
    case sleepCheckIn
    case water
    case openPlan
}

struct PlanMascotPresentation: Equatable, Sendable {
    let state: PlanMascotState
    let message: String
    let actionTitle: String?
    let target: PlanMascotTarget?
}

/// A real event the mascot reacts to for a few seconds.
enum PlanJourneyEvent: Equatable, Sendable {
    case actionCompleted(title: String)
    case waterLogged(remainingMl: Int, unit: WaterUnit)
    case waterGoalReached
    case sleepLogged(minutes: Int)
    case checkpointReached(Int)
    case welcomedBack
}

enum PlanMascotPresenter {
    static func presentation(
        journey: PlanJourneyState,
        items: [TodayPlanItem],
        now: Date,
        plannedBedMinutes: Int?,
        calendar: Calendar = .current
    ) -> PlanMascotPresentation {
        let today = PlanDay.key(for: now, calendar: calendar)
        let pending = items.filter { $0.status == .pending && !$0.isOptional }
        let next = pending.first(where: { $0.kind == .sleepCheckIn && isMorning(now, calendar: calendar) }) ?? pending.first
        let doneCount = items.filter { $0.status == .done }.count

        if journey.isWaiting(asOf: today, calendar: calendar) {
            let target = next ?? items.first
            return PlanMascotPresentation(
                state: .waiting,
                message: "I'm waiting at checkpoint \(journey.checkpoint). One quick check-in and we're moving again.",
                actionTitle: target.map { actionTitle(for: $0) },
                target: target.map(target(for:))
            )
        }

        if journey.returnedDayKey == today {
            return PlanMascotPresentation(
                state: .welcomeBack,
                message: pending.isEmpty
                    ? "Welcome back. Today's done, and your progress was right where you left it."
                    : "Welcome back. Let's make today manageable.",
                actionTitle: next.map { actionTitle(for: $0) },
                target: next.map(target(for:))
            )
        }

        if let bed = plannedBedMinutes, isInWindDownWindow(now, bedMinutes: bed, calendar: calendar) {
            return PlanMascotPresentation(
                state: .windDown,
                message: "Wind-down window. Bedtime is \(PlanClock.label(bed)), so phone on charge and lights low.",
                actionTitle: items.contains(where: { $0.id == "habit.sleep.winddown" && $0.status == .pending }) ? "Mark wind-down done" : nil,
                target: items.contains(where: { $0.id == "habit.sleep.winddown" && $0.status == .pending }) ? .item("habit.sleep.winddown") : nil
            )
        }

        if pending.isEmpty, doneCount > 0 {
            return PlanMascotPresentation(
                state: .celebrating,
                message: "Everything on today's plan is done. That's a full day.",
                actionTitle: "See your plan",
                target: .openPlan
            )
        }

        if doneCount == 0, let next {
            return PlanMascotPresentation(
                state: .ready,
                message: "\(pending.count) small \(pending.count == 1 ? "step" : "steps") today. Start with this one.",
                actionTitle: actionTitle(for: next),
                target: target(for: next)
            )
        }

        if let next {
            return PlanMascotPresentation(
                state: .progressing,
                message: "Your next step is ready.",
                actionTitle: actionTitle(for: next),
                target: target(for: next)
            )
        }

        return PlanMascotPresentation(state: .ready, message: "Your plan is ready.", actionTitle: "See your plan", target: .openPlan)
    }

    static func eventMessage(_ event: PlanJourneyEvent) -> String {
        switch event {
        case .actionCompleted(let title):
            "Done: \(title). Nice."
        case .waterLogged(let remaining, let unit):
            remaining > 0 ? "Logged. \(WaterUnitFormatter.format(ml: remaining, unit: unit)) to go, no rush." : "Logged."
        case .waterGoalReached:
            "Water goal reached. That's enough for today."
        case .sleepLogged(let minutes):
            "Got it: \(PlanClock.duration(minutes)) in bed. Your next step is ready."
        case .checkpointReached(let checkpoint):
            "Checkpoint \(checkpoint) reached. We're moving."
        case .welcomedBack:
            "Welcome back. That's us moving again."
        }
    }

    static func isInWindDownWindow(_ now: Date, bedMinutes: Int, calendar: Calendar) -> Bool {
        let components = calendar.dateComponents([.hour, .minute], from: now)
        let minutes = (components.hour ?? 0) * 60 + (components.minute ?? 0)
        let start = ((bedMinutes - 45) % 1440 + 1440) % 1440
        let end = (bedMinutes + 60) % 1440
        return start <= end ? (minutes >= start && minutes < end) : (minutes >= start || minutes < end)
    }

    private static func isMorning(_ now: Date, calendar: Calendar) -> Bool {
        (4..<12).contains(calendar.component(.hour, from: now))
    }

    private static func actionTitle(for item: TodayPlanItem) -> String {
        switch item.kind {
        case .sleepCheckIn: "Log last night"
        case .waterGoal: "Log a glass"
        case .recommendation: item.title
        }
    }

    private static func target(for item: TodayPlanItem) -> PlanMascotTarget {
        switch item.kind {
        case .sleepCheckIn: .sleepCheckIn
        case .waterGoal: .water
        case .recommendation: .item(item.id)
        }
    }
}

//
//  FitnessGoals.swift
//  AIscend
//
//  Fitness Cendi's starting goals: picked from the knowledge catalogue by the user's
//  Apple Health numbers, and stored on device for the routine to read later.
//

import Foundation

/// The Health numbers the picker looks at. All nil / zero = no data (not connected,
/// read access denied, or nothing recorded yet; HealthKit can't tell these apart).
struct FitnessHealthSnapshot: Equatable {
    /// Typical steps on carried days.
    var stepBaseline: Int?
    var workoutsThisWeek = 0
    var sleepAverage: TimeInterval?

    var hasData: Bool { stepBaseline != nil || workoutsThisWeek > 0 || sleepAverage != nil }

    static let empty = FitnessHealthSnapshot()
}

extension FitnessHealthSnapshot {
    @MainActor
    init(health: HealthDataManager) {
        guard health.isConnected else { self = .empty; return }
        self.init(
            stepBaseline: health.stepGoalRecommendation?.baseline,
            workoutsThisWeek: health.workoutsThisWeek.count,
            sleepAverage: health.sleepWeekAverage
        )
    }
}

struct FitnessGoalPick: Identifiable, Equatable {
    let task: KnowledgeTask
    /// Fitness Cendi's reason, from the user's own numbers.
    let reason: String
    let symbol: String
    var id: String { task.id }
}

enum FitnessGoalPicker {
    /// Steps under this pick the step habit; at or over it, hills (body-sleep.md).
    static let stepTarget = 7_500
    static let shortSleep: TimeInterval = 7 * 3600

    static var pool: [KnowledgeTask] {
        KnowledgeCatalogue.all.filter { $0.goals.contains(.fitness) || $0.goals.contains(.sleep) || $0.goals.contains(.leanerFace) }
    }

    /// One goal each for movement, training and sleep. Prefers the task that fits the
    /// numbers; if the catalogue lacks it, falls back to any unpicked task with that goal.
    static func pick(_ snapshot: FitnessHealthSnapshot, from pool: [KnowledgeTask] = pool) -> [FitnessGoalPick] {
        let slots: [(preferred: String, goal: KnowledgeGoal, reason: String)] = [
            movementSlot(snapshot),
            trainingSlot(snapshot),
            sleepSlot(snapshot)
        ]
        let symbols = ["figure.walk", "dumbbell.fill", "bed.double.fill"]
        var picks: [FitnessGoalPick] = []
        for (slot, symbol) in zip(slots, symbols) {
            let taken = Set(picks.map(\.id))
            let task = pool.first { $0.id == slot.preferred && !taken.contains($0.id) }
                ?? pool.first { $0.goals.contains(slot.goal) && !taken.contains($0.id) && !$0.isSafety }
            if let task { picks.append(FitnessGoalPick(task: task, reason: slot.reason, symbol: symbol)) }
        }
        return picks
    }

    private static func movementSlot(_ s: FitnessHealthSnapshot) -> (String, KnowledgeGoal, String) {
        guard let steps = s.stepBaseline else {
            return ("body.daily-steps", .fitness, "The easiest base to build on")
        }
        return steps < stepTarget
            ? ("body.daily-steps", .fitness, "Your typical day is \(steps.formatted()) steps")
            : ("body.incline-walk", .fitness, "You already walk \(steps.formatted()) a day")
    }

    private static func trainingSlot(_ s: FitnessHealthSnapshot) -> (String, KnowledgeGoal, String) {
        switch s.workoutsThisWeek {
        case 0 where s.hasData: ("body.strength-session", .fitness, "No workouts logged this week yet")
        case 0: ("body.strength-session", .fitness, "Two short sessions a week is plenty to start")
        case 1...2: ("body.strength-session", .fitness, "\(s.workoutsThisWeek) workouts this week. Build on them")
        default: ("body.protein-each-meal", .fitness, "\(s.workoutsThisWeek) workouts this week. Feed them")
        }
    }

    private static func sleepSlot(_ s: FitnessHealthSnapshot) -> (String, KnowledgeGoal, String) {
        guard let sleep = s.sleepAverage else {
            return ("sleep.fixed-wake-time", .sleep, "A steady wake time makes everything easier")
        }
        let hours = Duration.seconds(sleep).formatted(.units(allowed: [.hours, .minutes], width: .narrow))
        return sleep < shortSleep
            ? ("sleep.bedtime-alarm", .sleep, "You average \(hours) a night")
            : ("sleep.fixed-wake-time", .sleep, "\(hours) a night. Keep the rhythm")
    }
}

/// What the user picked in the Fitness Cendi moment. Local only: no Firestore.
enum FitnessGoalsStore {
    private static let pickedKey = "aiscend.fitnessCendi.pickedTaskIDs.v1"
    private static func seenKey(_ userID: String) -> String { "aiscend.fitnessCendi.seen.v1.\(userID)" }

    /// Catalogue task ids, in the order shown. Empty until the user taps Start.
    static var pickedTaskIDs: [String] {
        get { UserDefaults.standard.stringArray(forKey: pickedKey) ?? [] }
        set { UserDefaults.standard.set(newValue, forKey: pickedKey) }
    }

    static func shouldPresent(for userID: String) -> Bool {
        let isUITest = ProcessInfo.processInfo.arguments.contains { $0.hasPrefix("--uitest") }
        return !isUITest && !userID.isEmpty && !UserDefaults.standard.bool(forKey: seenKey(userID))
    }

    static func markSeen(for userID: String) {
        UserDefaults.standard.set(true, forKey: seenKey(userID))
    }
}

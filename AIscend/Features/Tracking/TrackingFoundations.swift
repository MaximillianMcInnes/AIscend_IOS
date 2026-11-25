//
//  TrackingFoundations.swift
//  AIscend
//
//  Shared logic for the Routine tab's Tracking page: which trackers are shown and
//  in what order, how weekly logging is counted, milestones earned from recorded
//  activity, and when to offer "Restart gently".
//
//  Every number here counts actions the user logged. None of it measures an
//  outcome: logging a routine is never presented as proof of a physical change.
//

import Foundation

// MARK: - Trackers

enum TrackerKind: String, CaseIterable, Identifiable, Codable {
    case water
    case supplements
    case electrolytes
    case calories
    case steps
    case gym

    var id: String { rawValue }

    /// Gym logging isn't built; it stays decodable but is never shown or offered.
    var isAvailable: Bool { self != .gym }
    static var available: [TrackerKind] { allCases.filter(\.isAvailable) }

    var title: String {
        switch self {
        case .water: "Water"
        case .supplements: "Supplements"
        case .electrolytes: "Electrolytes"
        case .calories: "Calories"
        case .steps: "Steps"
        case .gym: "Gym"
        }
    }

    var symbol: String {
        switch self {
        case .water: "waterbottle.fill"
        case .supplements: "pills.fill"
        case .electrolytes: "bolt.heart.fill"
        case .calories: "flame.fill"
        case .steps: "figure.walk"
        case .gym: "dumbbell.fill"
        }
    }

    var detail: String {
        switch self {
        case .water: "Fill the bottle as you drink."
        case .supplements: "Your own supplement log."
        case .electrolytes: "Sodium, potassium, magnesium."
        case .calories: "From Apple Health. Food logging is coming soon."
        case .steps: "From Apple Health."
        case .gym: "Not available yet."
        }
    }
}

/// The trackers shown on the Tracking page, in the user's order. Stored as a
/// comma-separated string so it fits in `@AppStorage`.
struct TrackerLayout: Equatable {
    static let storageKey = "aiscend.tracking.layout.v1"
    static let `default` = TrackerLayout(visible: [.water, .supplements])

    private(set) var visible: [TrackerKind]

    init(visible: [TrackerKind]) {
        var seen = Set<TrackerKind>()
        self.visible = visible.filter { $0.isAvailable && seen.insert($0).inserted }
    }

    /// Unknown names (from a newer build) are dropped; an empty string means the default.
    init(stored: String) {
        guard !stored.isEmpty else {
            self = .default
            return
        }
        // "-" marks "everything hidden" so it isn't mistaken for a fresh install.
        self.init(visible: stored == "-" ? [] : stored.split(separator: ",").compactMap { TrackerKind(rawValue: String($0)) })
    }

    var stored: String {
        visible.isEmpty ? "-" : visible.map(\.rawValue).joined(separator: ",")
    }

    var hidden: [TrackerKind] {
        TrackerKind.available.filter { !visible.contains($0) }
    }

    func isVisible(_ kind: TrackerKind) -> Bool { visible.contains(kind) }

    mutating func setVisible(_ kind: TrackerKind, _ isVisible: Bool) {
        if isVisible {
            if !visible.contains(kind) { visible.append(kind) }
        } else {
            visible.removeAll { $0 == kind }
        }
    }

    mutating func move(fromOffsets source: IndexSet, toOffset destination: Int) {
        visible.move(fromOffsets: source, toOffset: destination)
    }
}

// MARK: - Weekly logging

enum TrackingDayKey {
    /// Local midday of a "yyyy-MM-dd" key, so the day is unambiguous across DST.
    static func date(from key: String, calendar: Calendar = .current) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12))
    }
}

/// How many of the last seven days had at least one record. Days with nothing
/// recorded are gaps; they are never counted as a failed day.
enum TrackingConsistency {
    /// Day keys for the last `days` local days, oldest first, ending today.
    static func dayKeys(days: Int = 7, now: Date = .now, calendar: Calendar = .current) -> [String] {
        let today = calendar.startOfDay(for: now)
        return (0..<days).reversed().compactMap { offset in
            calendar.date(byAdding: .day, value: -offset, to: today).map { PlanDay.key(for: $0, calendar: calendar) }
        }
    }

    static func loggedDays(in keys: [String], loggedKeys: Set<String>) -> Int {
        keys.filter(loggedKeys.contains).count
    }

    struct TrackerDays: Identifiable, Equatable {
        let title: String
        let days: Int
        var id: String { title }
    }
}

// MARK: - Milestones

/// Counts of things the user actually recorded. Each feeds a milestone.
struct TrackingMilestoneInput: Equatable {
    var sleepNightsLogged = 0
    var waterTargetDays = 0
    var supplementDaysLogged = 0
    var routineActions = 0
}

struct TrackingMilestone: Identifiable, Equatable {
    enum Area: String {
        case sleep, water, supplements, routine

        /// The Cendi role that celebrates this area's milestones. nil = everyday Cendi.
        var cendiRole: CendiOutfit? {
            switch self {
            case .sleep: .sleep
            case .water: .water
            case .supplements: .peptide
            case .routine: nil
            }
        }
    }

    let area: Area
    let threshold: Int
    let title: String
    /// What was recorded, never what it achieved.
    let detail: String
    let symbol: String
    /// Different faces so celebrations don't all look the same.
    let mood: AIscendMascot.Mood
    let reaction: CendiReaction

    var id: String { "\(area.rawValue).\(threshold)" }
}

enum TrackingMilestones {
    private static let areas: [TrackingMilestone.Area] = [.routine, .sleep, .water, .supplements]

    private static let thresholds: [TrackingMilestone.Area: [Int]] = [
        .sleep: [1, 7, 30],
        .water: [1, 7, 30],
        .supplements: [7, 30],
        .routine: [1, 25, 100]
    ]

    static func count(for area: TrackingMilestone.Area, in input: TrackingMilestoneInput) -> Int {
        switch area {
        case .sleep: input.sleepNightsLogged
        case .water: input.waterTargetDays
        case .supplements: input.supplementDaysLogged
        case .routine: input.routineActions
        }
    }

    static func reached(_ input: TrackingMilestoneInput) -> [TrackingMilestone] {
        areas.flatMap { area in
            (thresholds[area] ?? []).filter { count(for: area, in: input) >= $0 }.map { milestone(area, $0) }
        }
    }

    /// Reached now, plus anything already earned on this device. Past water days are
    /// rechecked against today's target, so a raised target or a deleted log must
    /// never take an earned milestone back.
    static func earned(_ input: TrackingMilestoneInput, celebrated: Set<String>) -> [TrackingMilestone] {
        let now = reached(input)
        let kept = celebrated.subtracting(now.map(\.id)).compactMap { id -> TrackingMilestone? in
            let parts = id.split(separator: ".")
            guard parts.count == 2, let area = TrackingMilestone.Area(rawValue: String(parts[0])),
                  let threshold = Int(parts[1]), thresholds[area]?.contains(threshold) == true
            else { return nil }
            return milestone(area, threshold)
        }
        return (now + kept).sorted {
            let lhs = areas.firstIndex(of: $0.area) ?? 0, rhs = areas.firstIndex(of: $1.area) ?? 0
            return lhs != rhs ? lhs < rhs : $0.threshold < $1.threshold
        }
    }

    /// The closest unreached milestone per area that has started, for "next up" hints.
    struct Upcoming: Identifiable, Equatable {
        let milestone: TrackingMilestone
        let current: Int
        var id: String { milestone.id }
    }

    static func upcoming(_ input: TrackingMilestoneInput) -> [Upcoming] {
        areas.compactMap { area in
            let current = count(for: area, in: input)
            guard current > 0, let next = thresholds[area]?.first(where: { $0 > current }) else { return nil }
            return Upcoming(milestone: milestone(area, next), current: current)
        }
    }

    static func milestone(_ area: TrackingMilestone.Area, _ threshold: Int) -> TrackingMilestone {
        switch area {
        case .sleep:
            TrackingMilestone(
                area: .sleep, threshold: threshold,
                title: threshold == 1 ? "First night logged" : "\(threshold) nights logged",
                detail: threshold == 1 ? "Your sleep log has started." : "\(threshold) mornings checked in. More nights make the patterns clearer.",
                symbol: "moon.stars.fill",
                mood: threshold >= 30 ? .proud : .sleepy,
                reaction: threshold == 1 ? .smallSuccess : .encourage
            )
        case .water:
            TrackingMilestone(
                area: .water, threshold: threshold,
                title: threshold == 1 ? "First water target reached" : "Water target on \(threshold) days",
                detail: "Days you logged up to your target, counted over time. Today’s bottle is separate.",
                symbol: "drop.fill",
                mood: threshold >= 30 ? .proud : .happy,
                reaction: threshold >= 7 ? .routineComplete : .smallSuccess
            )
        case .supplements:
            TrackingMilestone(
                area: .supplements, threshold: threshold,
                title: "Supplements logged on \(threshold) days",
                detail: "Your own records, kept consistently.",
                symbol: "pills.fill",
                mood: .curious,
                reaction: .encourage
            )
        case .routine:
            TrackingMilestone(
                area: .routine, threshold: threshold,
                title: threshold == 1 ? "First step done" : "\(threshold) routine steps done",
                detail: "Steps you ticked off. Results show in photos and scans, not here.",
                symbol: "checkmark.seal.fill",
                mood: threshold >= 100 ? .celebrating : .proud,
                reaction: threshold >= 25 ? .routineComplete : .smallSuccess
            )
        }
    }

    /// The milestone worth celebrating now: the newest one not celebrated before.
    /// Everything reached is then marked, so a returning user with lots of history
    /// sees one celebration, not a stack of them.
    static func toCelebrate(reached: [TrackingMilestone], celebrated: Set<String>) -> TrackingMilestone? {
        reached.filter { !celebrated.contains($0.id) }.max { $0.threshold < $1.threshold }
    }
}

/// Which milestones have already been celebrated, per account on this device.
enum TrackingMilestoneLedger {
    private static func key(_ userID: String?) -> String {
        "aiscend.tracking.celebratedMilestones.\(HydrationDayKey.namespace(for: userID))"
    }

    static func celebrated(userID: String?, defaults: UserDefaults = .standard) -> Set<String> {
        Set(defaults.stringArray(forKey: key(userID)) ?? [])
    }

    static func mark(_ ids: [String], userID: String?, defaults: UserDefaults = .standard) {
        let all = celebrated(userID: userID, defaults: defaults).union(ids)
        defaults.set(Array(all).sorted(), forKey: key(userID))
    }
}

// MARK: - Restart gently

enum RestartGently {
    static let completedDayKey = "aiscend.tracking.restartGently.lastDay"

    /// Offered after a real break (the routine's own recovery state, or Cendi's
    /// welcome-back after 3+ days away), until the user finishes it today.
    static func shouldOffer(
        recovery: RoutineRecoveryState,
        isWelcomeBackDay: Bool,
        completedDay: String,
        now: Date = .now
    ) -> Bool {
        guard completedDay != PlanDay.key(for: now) else { return false }
        return recovery != .active || isWelcomeBackDay
    }
}

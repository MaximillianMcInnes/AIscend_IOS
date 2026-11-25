//
//  SixtyDayLoop.swift
//  AIscend
//
//  Concept E, the 60-day proof loop: one day count, a re-scan at day 30 and day 60,
//  and the day's steps grouped by the user's three scan focus areas.
//

import Foundation

// MARK: - Day count

/// Where the user is in their 60-day plan. Day 1 is the accepted plan start and re-scans
/// are due on day 30 and day 60. The plan stays at day 60 until a new plan is explicitly
/// started; elapsed time never silently creates another cycle.
struct SixtyDayLoop: Equatable, Sendable {
    static let length = GlowPlanEngine.programmeDays
    static let checkpoints = [GlowPlanEngine.midpointDay, GlowPlanEngine.programmeDays]

    /// 1...60.
    let day: Int
    /// Retained in persisted checkpoint keys for backwards compatibility. A new plan gets a
    /// new anchor instead of incrementing this automatically.
    let cycle: Int
    /// Day 1 of this cycle (start of day).
    let cycleStart: Date
    let lastScanDate: Date?
    let elapsedDays: Int
    private let calendar: Calendar

    init(anchor: Date, today: Date = .now, lastScanDate: Date?, calendar: Calendar = .current) {
        let start = calendar.startOfDay(for: anchor)
        let elapsed = max(calendar.dateComponents([.day], from: start, to: calendar.startOfDay(for: today)).day ?? 0, 0)
        elapsedDays = elapsed
        cycle = 0
        day = min(elapsed + 1, Self.length)
        cycleStart = start
        self.lastScanDate = lastScanDate
        self.calendar = calendar
    }

    func date(ofDay day: Int) -> Date {
        calendar.date(byAdding: .day, value: day - 1, to: cycleStart) ?? cycleStart
    }

    var progress: Double { Double(day) / Double(Self.length) }
    var isPastEnd: Bool { elapsedDays >= Self.length }

    /// The checkpoint the user has reached this cycle (30 or 60), if any.
    var reachedCheckpoint: Int? { Self.checkpoints.last { day >= $0 } }

    /// Scanned on or after the reached checkpoint's day.
    var hasRescannedForCheckpoint: Bool {
        guard let checkpoint = reachedCheckpoint, let lastScanDate else { return false }
        return lastScanDate >= date(ofDay: checkpoint)
    }

    /// Re-scan wanted: a checkpoint is reached and there's no scan since it.
    var isRescanDue: Bool { reachedCheckpoint != nil && !hasRescannedForCheckpoint }

    /// A progress photo is a prompt, never a completion requirement. Weekly prompts plus the
    /// two checkpoints provide useful comparisons without asking for compulsive daily proof.
    var isProgressPhotoDue: Bool {
        guard !isPastEnd else { return false }
        return day == 1 || Self.checkpoints.contains(day) || (day - 1).isMultiple(of: 7)
    }

    /// Days to the next checkpoint; 0 on day 60.
    var daysUntilRescan: Int { (Self.checkpoints.first { $0 > day } ?? day) - day }

    /// "Re-scan in 12 days", "Re-scan tomorrow", "Re-scan today".
    var rescanChipText: String {
        if isRescanDue { return "Re-scan today" }
        switch daysUntilRescan {
        case 0: return "Plan complete"
        case 1: return "Re-scan tomorrow"
        default: return "Re-scan in \(daysUntilRescan) days"
        }
    }

    /// Key for answers that belong to one checkpoint of one cycle, e.g. "c0-d30".
    var checkpointKey: String? { reachedCheckpoint.map { "c\(cycle)-d\($0)" } }
}

// MARK: - Missed day

/// How yesterday went, read from the streak calendar (freezes are applied by `StreakManager`).
enum LoopMissedDay: Equatable, Sendable {
    case none
    /// Nothing logged, but a streak freeze covered the day.
    case freezeUsed
    /// Nothing logged and no freeze left, so the streak reset.
    case missed

    init(yesterday: StreakDayStatus?, day: Int) {
        guard day > 1 else { self = .none; return }
        switch yesterday {
        case .protected: self = .freezeUsed
        case .missed: self = .missed
        default: self = .none
        }
    }

    /// A missed day runs the short version of the path.
    var usesShortPath: Bool { self != .none }
}

// MARK: - Focus areas

/// Today's steps grouped by the user's three scan focus areas.
struct LoopFocusGroup: Identifiable, Equatable, Sendable {
    let area: AnalysisGoal
    let items: [TodayStep]
    let isLocked: Bool

    var id: String { area.rawValue }
}

enum LoopFocusPlan {
    /// Free users get the first area; the other two show locked.
    static let freeUnlockedCount = 1

    /// The user's picks, padded to three in a fixed order so the page never reshuffles.
    static func areas(from goals: [AnalysisGoal]) -> [AnalysisGoal] {
        let padding: [AnalysisGoal] = [.skin, .jawline, .eyes, .hair, .symmetry, .overallAttractiveness]
        var result: [AnalysisGoal] = []
        for goal in goals + padding where !result.contains(goal) {
            result.append(goal)
            if result.count == 3 { break }
        }
        return result
    }

    /// Which areas a step works on, most direct first. Producers provide an explicit mapping;
    /// older saved/source actions use the conservative section fallback.
    static func serves(_ item: TodayStep) -> [AnalysisGoal] {
        TodayPlanCuration.focusAreas(for: item)
    }

    /// Each step goes to the first of the user's areas it serves; anything else counts as
    /// groundwork for the first area, so free users keep the basics.
    static func groups(items: [TodayStep], goals: [AnalysisGoal], isPremium: Bool) -> [LoopFocusGroup] {
        let areas = areas(from: goals)
        var buckets: [AnalysisGoal: [TodayStep]] = [:]
        for item in items {
            let area = serves(item).first(where: areas.contains) ?? areas[0]
            buckets[area, default: []].append(item)
        }
        return areas.enumerated().map { index, area in
            LoopFocusGroup(
                area: area,
                items: buckets[area] ?? [],
                isLocked: !isPremium && index >= freeUnlockedCount
            )
        }
    }

    /// Steps the user can run today: unlocked areas only.
    static func unlockedItems(_ groups: [LoopFocusGroup]) -> [TodayStep] {
        groups.filter { !$0.isLocked }.flatMap(\.items)
    }
}

// MARK: - Day 30 rundown

enum LoopRundownAnswer: String, CaseIterable, Codable, Identifiable, Sendable {
    case better
    case aLittle
    case same

    var id: String { rawValue }

    var title: String {
        switch self {
        case .better: "Better"
        case .aLittle: "A little"
        case .same: "Same"
        }
    }
}

// MARK: - Cendi's line

enum LoopCendiLine {
    static func make(
        loop: SixtyDayLoop,
        missed: LoopMissedDay,
        streak: Int,
        isDayDone: Bool,
        firstArea: AnalysisGoal
    ) -> String {
        if loop.isRescanDue {
            return "Day \(loop.day). Re-scan time. Let's see what \(loop.day) days did."
        }
        if loop.day == SixtyDayLoop.length, loop.hasRescannedForCheckpoint {
            return "Your 60-day plan is complete. Keep what worked, and only start another when you choose to."
        }
        if isDayDone {
            return "Day \(loop.day) is in. Same time tomorrow?"
        }
        switch missed {
        case .freezeUsed:
            return streak > 0
                ? "I used a streak freeze for yesterday, so your \(streak)-day run is safe. Short one today."
                : "I used a streak freeze for yesterday. Short one today."
        case .missed:
            return "Yesterday slipped, that's fine. Today's path is short so you can restart easy."
        case .none:
            break
        }
        if loop.day == 1 {
            return "Day 1. Small and steady beats big and rare. Your \(firstArea.shortTitle.lowercased()) first."
        }
        if loop.hasRescannedForCheckpoint, loop.reachedCheckpoint == 30 {
            return "Halfway. Same path, same time. The day 60 photo is the one to beat."
        }
        return "Day \(loop.day). Same path as yesterday. That's how the photos change."
    }
}

// MARK: - Store

/// Remembers when the loop started and the day 30 / 60 answers, per account.
@MainActor
final class SixtyDayLoopStore: ObservableObject {
    @Published private(set) var anchor: Date?
    @Published private(set) var answers: [String: [String: LoopRundownAnswer]] = [:]

    private let defaults: UserDefaults
    private var userID: String?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    private var anchorKey: String { "aiscend.loop60.anchor.\(userID ?? "local")" }
    private var answersKey: String { "aiscend.loop60.answers.\(userID ?? "local")" }

    func applyAuthenticatedUserID(_ userID: String?) {
        self.userID = userID
        anchor = defaults.object(forKey: anchorKey) as? Date
        if let data = defaults.data(forKey: answersKey),
           let decoded = try? JSONDecoder().decode([String: [String: LoopRundownAnswer]].self, from: data) {
            answers = decoded
        } else {
            answers = [:]
        }
    }

    /// Starts on the latest scan if it's under 60 days old, else today. Kept once set.
    func loop(latestScanDate: Date?, now: Date = .now, calendar: Calendar = .current) -> SixtyDayLoop {
        let start = anchor ?? Self.startDate(latestScanDate: latestScanDate, now: now, calendar: calendar)
        return SixtyDayLoop(anchor: start, today: now, lastScanDate: latestScanDate, calendar: calendar)
    }

    /// Saves the start date the first time the loop is shown.
    func claimAnchorIfNeeded(latestScanDate: Date?, now: Date = .now, calendar: Calendar = .current) {
        guard anchor == nil else { return }
        let start = Self.startDate(latestScanDate: latestScanDate, now: now, calendar: calendar)
        anchor = start
        defaults.set(start, forKey: anchorKey)
    }

    static func startDate(latestScanDate: Date?, now: Date, calendar: Calendar) -> Date {
        let today = calendar.startOfDay(for: now)
        guard let latestScanDate,
              let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: latestScanDate), to: today).day,
              (0..<SixtyDayLoop.length).contains(days) else { return today }
        return calendar.startOfDay(for: latestScanDate)
    }

    func answers(for checkpointKey: String) -> [String: LoopRundownAnswer] {
        answers[checkpointKey] ?? [:]
    }

    func setAnswer(_ answer: LoopRundownAnswer, area: AnalysisGoal, checkpointKey: String) {
        answers[checkpointKey, default: [:]][area.rawValue] = answer
        if let data = try? JSONEncoder().encode(answers) {
            defaults.set(data, forKey: answersKey)
        }
    }
}

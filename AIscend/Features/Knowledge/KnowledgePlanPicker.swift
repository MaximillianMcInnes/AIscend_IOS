//
//  KnowledgePlanPicker.swift
//  AIscend
//
//  Picks a few catalogue tasks for Today from the user's weakest pillar, their lowest
//  scan readings and their goals. Pure and deterministic for a given user and day: the
//  daily habits stay put day to day, weekly and one-off tasks rotate by day.
//  Foundation-only like the catalogue (`check-catalogue.sh` compiles this folder alone);
//  the app glue lives in `Routine/Today/KnowledgeTodaySteps.swift`.
//

import Foundation

/// What the picker knows about one user. Anything missing is left out, never guessed.
struct KnowledgePlanInput: Equatable, Sendable {
    /// 0–100 per pillar; lower is weaker.
    var pillarScores: [FacePillar: Double] = [:]
    /// 0–100 per scan metric key (`jaw_frontal_angle` or `jawFrontalAngle`); lower is weaker.
    var metricScores: [String: Double] = [:]
    var goals: Set<KnowledgeGoal> = []
    var isUnder18 = false
    /// On the plan elsewhere already (picked fitness goals) or one-offs finished on an earlier day.
    var excludedTaskIDs: Set<String> = []
    /// Stable per user, so two users with the same scores don't get the same rotation.
    var seed = ""
}

struct KnowledgePlanPick: Equatable, Sendable {
    let task: KnowledgeTask
    /// Plain "why this task", naming the pillar, reading or goal it came from.
    let reason: String
    let basis: Basis

    enum Basis: Equatable, Sendable {
        case scan
        case goal
        case general
    }
}

enum KnowledgePlanPicker {
    static let maxPicks = 4
    /// A reading counts as low under this, and only the lowest few are used.
    static let lowReading = 60.0

    /// Already on Today from another source: the skin care session (cleanse, moisturise, SPF,
    /// eye, depuff, lips), Activities (brushing, flossing, whitening), the water tracker, the
    /// lifestyle posture reset, and the DailyPlanRules haircut, facial-hair and colour suggestions.
    static let coveredElsewhere: Set<String> = [
        "skin.evening-cleanse", "skin.morning-moisturise", "skin.daily-spf", "skin.lip-balm",
        "eyes.under-eye-cream", "eyes.cold-spoon-depuff",
        "teeth.brush-twice", "teeth.floss-daily", "teeth.whitening-strips",
        "body.water-through-day", "lowerface.posture-reset-alarm",
        "hair.cut-for-thirds", "groom.beard-chin-balance", "style.colour-near-face"
    ]

    /// Body-fat and weight targets. Under-18s are still growing: habits only.
    static let bodyFatFocused: Set<String> = ["body.steady-lean-out", "body.lean-out-facts", "structure.lean-out-start"]

    static func picks(
        for input: KnowledgePlanInput,
        on date: Date,
        calendar: Calendar = .current,
        catalogue: [KnowledgeTask] = KnowledgeCatalogue.all
    ) -> [KnowledgePlanPick] {
        let day = calendar.ordinality(of: .day, in: .era, for: date) ?? 0
        let focus = input.pillarScores.min { ($0.value, rank($0.key)) < ($1.value, rank($1.key)) }?.key
        let lowKeys = input.metricScores
            .filter { $0.value < lowReading }
            .sorted { ($0.value, $0.key) < ($1.value, $1.key) }
            .prefix(3)
            .map { normalized($0.key) }
        let goals = input.goals

        func score(_ task: KnowledgeTask) -> Double {
            let keys = task.metricKeys.map(normalized)
            var value = 0.0
            for (index, key) in lowKeys.enumerated() where keys.contains(key) { value += Double(5 - index) }
            for pillar in task.pillars {
                if let pillarScore = input.pillarScores[pillar] { value += max(100 - pillarScore, 0) / 25 }
            }
            if let focus, task.pillars.contains(focus) { value += 3 }
            value += Double(task.goals.filter(goals.contains).count) * 2
            guard value > 0 else { return 0 }
            if task.evidence == .limited { value -= 1 }
            if task.cadence == .daily { value += 0.5 }
            return max(value, 0)
        }

        func reason(_ task: KnowledgeTask) -> (String, KnowledgePlanPick.Basis) {
            let keys = task.metricKeys.map(normalized)
            if let key = lowKeys.first(where: keys.contains),
               let raw = task.metricKeys.first(where: { normalized($0) == key }) {
                let name = raw == "fwhr" ? "face width-to-height" : raw.replacingOccurrences(of: "_", with: " ")
                return ("Your \(name) reading was one of the lowest on your latest scan.", .scan)
            }
            if let focus, task.pillars.contains(focus) {
                return ("Works on \(focus.plainName), your lowest pillar on your latest scan.", .scan)
            }
            if let goal = task.goals.first(where: goals.contains) {
                return ("You chose \(goal.plainName) as a goal.", .goal)
            }
            if let pillar = task.pillars.first(where: { input.pillarScores[$0] != nil }) {
                return ("Works on \(pillar.plainName), from your latest scan.", .scan)
            }
            return ("A general habit, not based on your scan.", .general)
        }

        func pick(_ task: KnowledgeTask) -> KnowledgePlanPick {
            let (text, basis) = reason(task)
            return KnowledgePlanPick(task: task, reason: task.isSafety ? "Safety step, always free. " + text : text, basis: basis)
        }

        let eligible = catalogue.filter { task in
            task.changeability != .fixed
                && !coveredElsewhere.contains(task.id)
                && !input.excludedTaskIDs.contains(task.id)
                && !(input.isUnder18 && bodyFatFocused.contains(task.id))
        }
        let scored = eligible.map { (task: $0, score: score($0)) }.filter { $0.score > 0 }
        // Best match first; ties broken per user (not per day) so the daily set stays stable.
        let ranked = scored.sorted { lhs, rhs in
            if lhs.score != rhs.score { return lhs.score > rhs.score }
            return stableHash("\(input.seed)|\(lhs.task.id)") < stableHash("\(input.seed)|\(rhs.task.id)")
        }.map(\.task)

        // Daily habits first and on their own, so the same ones stay put day to day
        // whatever rotates in beside them. At most two per group.
        var daily: [KnowledgeTask] = []
        for task in ranked where !task.isSafety && task.cadence == .daily {
            guard daily.filter({ $0.group == task.group }).count < 2 else { continue }
            daily.append(task)
        }

        var chosen: [KnowledgeTask] = []
        // One safety task whose trigger applies (a low linked reading or a matching goal), rotated by day.
        let safety = ranked.filter { task in
            task.isSafety && (task.metricKeys.map(normalized).contains(where: lowKeys.contains) || task.goals.contains(where: goals.contains))
        }.sorted { $0.id < $1.id }
        if !safety.isEmpty { chosen.append(safety[day % safety.count]) }

        // One weekly or one-off task, rotating through the best few by day.
        let occasional = Array(ranked.filter { !$0.isSafety && $0.cadence != .daily }.prefix(5))
        if !occasional.isEmpty { chosen.append(occasional[day % occasional.count]) }

        chosen += daily.prefix(maxPicks - chosen.count)
        return chosen.map(pick)
    }

    /// `jaw_frontal_angle`, `jawFrontalAngle` and `JAW-FRONTAL-ANGLE` all match.
    static func normalized(_ key: String) -> String {
        key.lowercased().filter { $0.isLetter || $0.isNumber }
    }

    private static func rank(_ pillar: FacePillar) -> Int { FacePillar.allCases.firstIndex(of: pillar) ?? 0 }

    /// FNV-1a: unlike `hashValue`, the same across launches.
    static func stableHash(_ text: String) -> UInt64 {
        text.utf8.reduce(14_695_981_039_346_656_037) { ($0 ^ UInt64($1)) &* 1_099_511_628_211 }
    }
}

extension FacePillar {
    var plainName: String {
        switch self {
        case .harmony: "harmony (how your features fit together)"
        case .symmetry: "symmetry (how closely your two sides match)"
        case .dimorphism: "dimorphism (how defined your features look)"
        case .angularity: "angularity (how sharp your jaw and cheek lines look)"
        case .miscellaneous: "skin and colouring"
        }
    }
}

extension KnowledgeGoal {
    var plainName: String {
        switch self {
        case .leanerFace: "a leaner face"
        case .sharperJaw: "a sharper jaw"
        case .eyeArea: "your eye area"
        case .clearSkin: "clearer skin"
        case .hair: "hair"
        case .grooming: "grooming"
        case .teeth: "teeth"
        case .posture: "posture"
        case .fitness: "fitness"
        case .debloat: "less puffiness"
        case .sleep: "better sleep"
        case .confidence: "confidence"
        }
    }
}

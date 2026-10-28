//
//  DailyPlanEngine.swift
//  AIscend
//
//  Deterministic plan generation:
//  observations → rule outcomes → feedback filter → dedupe → validation →
//  scoring → at most three priorities → today's 3-5 actions.
//

import Foundation

enum DailyPlanEngine {
    /// Bump when rules change meaningfully so existing plans regenerate once.
    static let engineVersion = 1
    static let maxPriorities = 3
    static let maxTodayRecommendationItems = 3

    struct FeedbackSignals {
        var removedIDs: Set<String> = []
        var penalisesCost = false
        var penalisesTime = false

        init(_ feedback: [PlanFeedbackEntry]) {
            for entry in feedback {
                removedIDs.insert(entry.recommendationID)
                switch entry.reason {
                case .tooExpensive: penalisesCost = true
                case .noTime: penalisesTime = true
                default: break
                }
            }
        }
    }

    static func generate(
        inputs: PlanInputs,
        feedback: [PlanFeedbackEntry],
        pinnedIDs: [String],
        previous: PlanVersion?,
        trigger: PlanGenerationTrigger,
        now: Date = .now
    ) -> PlanVersion {
        let built = PlanObservationBuilder.observations(from: inputs)
        let observationsByID = Dictionary(built.observations.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let context = PlanRuleContext(inputs: inputs, observations: observationsByID)
        let signals = FeedbackSignals(feedback)

        var candidates: [PlanRecommendation] = []
        var questions: [(PlanQuestion, Double)] = []
        var heldBack: [PlanHeldBack] = []

        for rule in DailyPlanRules.all {
            switch rule.evaluate(context) {
            case .recommend(let recommendation):
                if signals.removedIDs.contains(recommendation.id) {
                    heldBack.append(PlanHeldBack(ruleID: rule.id, reason: "You removed this from your plan."))
                } else {
                    candidates.append(recommendation)
                }
            case .ask(let questionID, let unlocks):
                let question = PlanQuestionCatalog.question(questionID, unlocks: unlocks)
                heldBack.append(PlanHeldBack(ruleID: rule.id, reason: "Waiting on: \(question.prompt)"))
                if !signals.removedIDs.contains(rule.id) {
                    questions.append((question, questionValue(ruleID: rule.id, goals: inputs.goals)))
                }
            case .heldBack(let reason):
                heldBack.append(PlanHeldBack(ruleID: rule.id, reason: reason))
            case .notApplicable:
                break
            }
        }

        // Score first so duplicates resolve in favour of the better option.
        var scored = candidates.map { recommendation -> PlanRecommendation in
            var copy = recommendation
            copy.score = score(recommendation, inputs: inputs, signals: signals)
            return copy
        }
        scored.sort { $0.score.total > $1.score.total }

        var kept: [PlanRecommendation] = []
        var seenTags = Set<String>()
        let dedupedTags: Set<String> = ["sunscreen", "haircut", "brow_shape", "face_scan", "acne"]
        for recommendation in scored {
            let shared = Set(recommendation.tags).intersection(dedupedTags).intersection(seenTags)
            if !shared.isEmpty {
                heldBack.append(PlanHeldBack(ruleID: recommendation.id, reason: "Covered by another recommendation (\(shared.sorted().joined(separator: ", ")))."))
                continue
            }
            let issues = PlanValidator.issues(for: recommendation, observations: observationsByID)
            if !issues.isEmpty {
                heldBack.append(PlanHeldBack(ruleID: recommendation.id, reason: "Failed validation: " + issues.joined(separator: "; ")))
                continue
            }
            seenTags.formUnion(recommendation.tags)
            kept.append(recommendation)
        }

        let priorityIDs = selectPriorities(from: kept, pinnedIDs: pinnedIDs, isStarter: !inputs.hasAnalysis)
        for (index, id) in priorityIDs.enumerated() {
            guard let position = kept.firstIndex(where: { $0.id == id }) else { continue }
            kept[position].whyInPlan = whyInPlan(kept[position], rank: index + 1, inputs: inputs, pinned: pinnedIDs.contains(id))
        }

        let question = questions.max { $0.1 < $1.1 }?.0
        let number = (previous?.number ?? 0) + 1
        return PlanVersion(
            id: "plan-\(number)-\(Int(now.timeIntervalSince1970))",
            number: number,
            createdAt: now,
            trigger: trigger,
            inputs: inputs,
            inputsFingerprint: inputs.fingerprint,
            observations: built.observations,
            recommendations: kept,
            priorityIDs: priorityIDs,
            pendingQuestion: question,
            heldBack: heldBack,
            qualityNotes: built.qualityNotes,
            isStarter: !inputs.hasAnalysis,
            changeSummary: changeSummary(previous: previous, priorities: priorityIDs, recommendations: kept)
        )
    }

    // MARK: - Ranking

    static func score(_ recommendation: PlanRecommendation, inputs: PlanInputs, signals: FeedbackSignals) -> PlanScore {
        let goals = Set(inputs.goals)
        let relevance: Double
        if recommendation.isStarter {
            relevance = 0.55
        } else if recommendation.track == .wellbeing {
            let trackedGap = (recommendation.tags.contains("sleep_winddown") && inputs.sleepRunsShort)
                || recommendation.tags.contains("sleep_wake")
            relevance = trackedGap ? 0.85 : 0.45
        } else if goals.isEmpty {
            relevance = 0.6
        } else {
            relevance = goals.isDisjoint(with: recommendation.goalLinks) ? 0.4 : 1
        }

        let available = Double(max(inputs.preferences.dailyMinutes, 5))
        let minutes = recommendation.cadence == .daily ? Double(recommendation.minutesPerSession) : Double(recommendation.minutesPerSession) / 4
        var effort = 1 - min(minutes / available, 1) * 0.6 - Double(recommendation.cost.rawValue) * 0.12
        if recommendation.cost > inputs.preferences.budget.maxCost { effort -= 0.25 }

        var compatibility = 1.0
        if signals.penalisesCost, recommendation.cost > .free { compatibility -= 0.4 }
        if signals.penalisesTime, recommendation.minutesPerSession > 5 { compatibility -= 0.4 }
        if recommendation.introducesActive != nil, inputs.preferences.sensitivity == .sensitive { compatibility -= 0.3 }

        return PlanScore(
            relevance: relevance,
            confidence: recommendation.confidence.weight,
            usefulness: recommendation.usefulness,
            effort: min(max(effort, 0), 1),
            compatibility: min(max(compatibility, 0), 1)
        )
    }

    static func selectPriorities(from recommendations: [PlanRecommendation], pinnedIDs: [String], isStarter: Bool) -> [String] {
        let pinned = pinnedIDs.compactMap { id in recommendations.first { $0.id == id } }
        let ordered = pinned + recommendations.filter { !pinnedIDs.contains($0.id) }

        var selected: [PlanRecommendation] = []
        for candidate in ordered {
            guard selected.count < maxPriorities else { break }
            // Tentative readings never headline the plan.
            guard candidate.confidence != .low else { continue }
            if candidate.introducesActive != nil, selected.contains(where: { $0.introducesActive != nil }) { continue }
            if candidate.tags.contains("pause_exfoliants"), selected.contains(where: { $0.introducesActive?.isExfoliatingOrRetinoid == true }) { continue }
            if candidate.introducesActive?.isExfoliatingOrRetinoid == true, selected.contains(where: { $0.tags.contains("pause_exfoliants") }) { continue }
            if selected.filter({ $0.track == candidate.track }).count >= 2 { continue }
            if !isStarter, candidate.track == .wellbeing, selected.contains(where: { $0.track == .wellbeing }) { continue }
            selected.append(candidate)
        }
        return selected.map(\.id)
    }

    private static func questionValue(ruleID: String, goals: [AnalysisGoal]) -> Double {
        let base: Double
        switch ruleID {
        case "skin.acne": base = 0.9
        case "skin.sunscreen": base = 0.8
        case "style.facial_hair": base = 0.6
        case "skin.tone.niacinamide", "skin.texture.exfoliant": base = 0.5
        default: base = 0.4
        }
        let skinGoal = goals.contains(.skin) && ruleID.hasPrefix("skin.")
        let styleGoal = (goals.contains(.hair) || goals.contains(.jawline)) && ruleID.hasPrefix("style.")
        return base + (skinGoal || styleGoal ? 0.3 : 0)
    }

    static func whyInPlan(_ recommendation: PlanRecommendation, rank: Int, inputs: PlanInputs, pinned: Bool) -> String {
        var parts: [String] = []
        if pinned {
            parts.append("You chose this as a replacement")
        }
        if recommendation.isStarter {
            parts.append("A starter step while there's no scan to personalise from")
        } else if recommendation.track == .wellbeing {
            parts.append(inputs.sleepRunsShort && recommendation.tags.contains("sleep_winddown")
                ? "Your logged sleep is under your goal"
                : "A general habit that supports everything else")
        } else {
            let matched = inputs.goals.filter { recommendation.goalLinks.contains($0) }
            if let goal = matched.first {
                parts.append("Matches your \(goal.title.lowercased()) goal")
            }
            if let first = recommendation.evidence.first {
                parts.append("based on \(first.summary.lowercased())")
            }
        }
        parts.append(recommendation.confidence.title.lowercased())
        let minutes = recommendation.minutesPerSession
        parts.append(minutes <= 2 ? "takes about \(max(minutes, 1)) min" : "about \(minutes) min")
        parts.append(recommendation.cost.title.lowercased())
        let sentence = parts.joined(separator: " · ")
        return "#\(rank): " + sentence.prefix(1).uppercased() + sentence.dropFirst()
    }

    private static func changeSummary(previous: PlanVersion?, priorities: [String], recommendations: [PlanRecommendation]) -> [String] {
        guard let previous else { return [] }
        let titles = Dictionary(recommendations.map { ($0.id, $0.title) }, uniquingKeysWith: { first, _ in first })
        let previousTitles = Dictionary(previous.recommendations.map { ($0.id, $0.title) }, uniquingKeysWith: { first, _ in first })
        var lines: [String] = []
        for id in priorities where !previous.priorityIDs.contains(id) {
            if let title = titles[id] { lines.append("New priority: \(title)") }
        }
        for id in previous.priorityIDs where !priorities.contains(id) {
            if let title = previousTitles[id] {
                lines.append(titles[id] == nil ? "Removed: \(title)" : "No longer a top priority: \(title)")
            }
        }
        return lines
    }

    // MARK: - Today

    /// Today's 3-5 actions. Daily items every day, weekly items until done this week,
    /// one-offs until done once, experiments shown as optional.
    static func todayItems(
        version: PlanVersion,
        records: [String: [String: PlanActionRecord]],
        now: Date,
        calendar: Calendar = .current,
        sleepCheckedIn: Bool,
        waterGoalMet: Bool
    ) -> [TodayPlanItem] {
        let today = PlanDay.key(for: now, calendar: calendar)
        let todayRecords = records[today] ?? [:]
        var items: [TodayPlanItem] = []

        let ordered = version.priorities + version.recommendations.filter { !version.priorityIDs.contains($0.id) && $0.confidence != .low }
        for recommendation in ordered {
            guard items.count < maxTodayRecommendationItems else { break }
            // The water habit is represented by the water goal item itself.
            if recommendation.tags.contains("water_goal") { continue }
            let isPriority = version.priorityIDs.contains(recommendation.id)
            // Non-priority daily actions only fill in when a priority is out of the way today.
            if !isPriority, recommendation.cadence == .daily || recommendation.introducesActive != nil { continue }

            let record = todayRecords[recommendation.id]
            switch recommendation.cadence {
            case .daily:
                break
            case .weekly:
                if record == nil, isDone(recommendation.id, inWeekOf: now, records: records, calendar: calendar) { continue }
            case .oneOff, .experiment:
                if record == nil, hasEverCompleted(recommendation.id, records: records) { continue }
                if !isPriority, recommendation.cadence == .experiment { continue }
            }

            items.append(
                TodayPlanItem(
                    id: recommendation.id,
                    kind: .recommendation,
                    recommendationID: recommendation.id,
                    title: recommendation.title,
                    detail: recommendation.shortAction,
                    cadence: recommendation.cadence,
                    track: recommendation.track,
                    isOptional: recommendation.cadence == .experiment,
                    status: status(of: record)
                )
            )
        }

        items.append(
            TodayPlanItem(
                id: TodayPlanItem.sleepCheckInID,
                kind: .sleepCheckIn,
                recommendationID: nil,
                title: "Morning sleep check-in",
                detail: "Log when you went to bed and woke up.",
                cadence: .daily,
                track: .wellbeing,
                isOptional: false,
                status: sleepCheckedIn ? .done : status(of: todayRecords[TodayPlanItem.sleepCheckInID])
            )
        )
        items.append(
            TodayPlanItem(
                id: TodayPlanItem.waterGoalID,
                kind: .waterGoal,
                recommendationID: nil,
                title: "Reach your water goal",
                detail: "Spread it across the day; no need to catch up all at once.",
                cadence: .daily,
                track: .wellbeing,
                isOptional: false,
                status: waterGoalMet ? .done : status(of: todayRecords[TodayPlanItem.waterGoalID])
            )
        )
        return items
    }

    private static func status(of record: PlanActionRecord?) -> TodayPlanItemStatus {
        switch record?.status {
        case .completed: .done
        case .skipped: .skipped
        case nil: .pending
        }
    }

    static func hasEverCompleted(_ id: String, records: [String: [String: PlanActionRecord]]) -> Bool {
        records.values.contains { $0[id]?.status == .completed }
    }

    static func isDone(_ id: String, inWeekOf date: Date, records: [String: [String: PlanActionRecord]], calendar: Calendar) -> Bool {
        guard let week = calendar.dateInterval(of: .weekOfYear, for: date) else { return false }
        return records.contains { dayKey, dayRecords in
            guard dayRecords[id]?.status == .completed, let day = PlanDay.date(from: dayKey, calendar: calendar) else { return false }
            return week.contains(day)
        }
    }
}

// MARK: - Validation

enum PlanValidator {
    /// Positive claims the plan must never make.
    static let forbiddenClaims = [
        "mewing", "jaw exercise", "facial exercise", "face yoga", "reshape your", "change your bone",
        "fix your face", "fix your jaw", "fix your nose", "widen your", "narrow your", "lift your cheekbones",
        "surgery", "filler", "botox", "prescription", "diagnos", "you have rosacea", "you have eczema", "you have acne"
    ]

    static func issues(for recommendation: PlanRecommendation, observations: [String: PlanObservation]) -> [String] {
        var issues: [String] = []
        if recommendation.title.isEmpty || recommendation.action.isEmpty || recommendation.expectedBenefit.isEmpty
            || recommendation.limits.isEmpty || recommendation.progressMeasure.isEmpty || recommendation.whyRelevant.isEmpty {
            issues.append("missing a required field")
        }
        if !recommendation.isStarter && recommendation.evidence.isEmpty {
            issues.append("personalised without evidence")
        }
        let referenced = recommendation.evidence.compactMap { observations[$0.observationID] }
        if referenced.count != recommendation.evidence.count {
            issues.append("references evidence that isn't in the inputs")
        }
        let analysis = referenced.filter { $0.source == .faceScan || $0.source == .skinScan }
        if let weakest = analysis.map(\.confidence).min(), recommendation.confidence > weakest {
            issues.append("claims more certainty than its evidence")
        }
        let text = [recommendation.title, recommendation.action, recommendation.expectedBenefit, recommendation.whyRelevant]
            .joined(separator: " ").lowercased()
        if let claim = forbiddenClaims.first(where: text.contains) {
            issues.append("contains a disallowed claim (\(claim))")
        }
        return issues
    }

    static func issues(for version: PlanVersion) -> [String] {
        let observations = Dictionary(version.observations.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var issues = version.recommendations.flatMap { recommendation in
            Self.issues(for: recommendation, observations: observations).map { "\(recommendation.id): \($0)" }
        }
        let priorities = version.priorities
        if priorities.count > DailyPlanEngine.maxPriorities { issues.append("more than three priorities") }
        if Set(version.recommendations.map(\.id)).count != version.recommendations.count { issues.append("duplicate recommendations") }
        if priorities.filter({ $0.introducesActive != nil }).count > 1 { issues.append("more than one new active in priorities") }
        if priorities.contains(where: { $0.confidence == .low }) { issues.append("tentative recommendation used as a priority") }
        if let actives = version.inputs.preferences.currentActives {
            for recommendation in version.recommendations {
                guard let active = recommendation.introducesActive else { continue }
                if actives.contains(active) { issues.append("\(recommendation.id): suggests a product already in use") }
                if active.isExfoliatingOrRetinoid, actives.contains(where: \.isExfoliatingOrRetinoid) {
                    issues.append("\(recommendation.id): stacks a second exfoliant or retinoid")
                }
            }
        }
        if version.recommendations.contains(where: { $0.introducesActive != nil }),
           version.inputs.preferences.currentActives == nil || version.inputs.preferences.sensitivity == nil {
            issues.append("suggests an active before checking products and sensitivity")
        }
        return issues
    }
}

// MARK: - Day keys

enum PlanDay {
    private static let lock = NSLock()
    private static let formatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    static func key(for date: Date, calendar: Calendar = .current) -> String {
        lock.lock()
        defer { lock.unlock() }
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        return formatter.string(from: date)
    }

    static func date(from key: String, calendar: Calendar = .current) -> Date? {
        lock.lock()
        defer { lock.unlock() }
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        return formatter.date(from: key)
    }

    static func daysBetween(_ fromKey: String, _ toKey: String, calendar: Calendar = .current) -> Int? {
        guard let from = date(from: fromKey, calendar: calendar), let to = date(from: toKey, calendar: calendar) else { return nil }
        return calendar.dateComponents([.day], from: calendar.startOfDay(for: from), to: calendar.startOfDay(for: to)).day
    }
}

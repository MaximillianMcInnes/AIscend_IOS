//
//  KnowledgeTodaySteps.swift
//  AIscend
//
//  Catalogue tasks as a Today source: builds the picker's input from what is already on
//  device (latest saved face scan, onboarding goals, glow-up age band), turns picks into
//  `TodayStep`s, and keeps their completions per task id and day, like the other sources.
//

import Combine
import Foundation

enum KnowledgeTodaySteps {
    static let caveat = "Lighting, angle and distance can change a scan reading, so treat it as a pointer, not a verdict."

    /// `scan` is only passed for Premium: scan-personalised steps follow the skin care rule
    /// (Premium from the scan, everyone else general). Safety tasks are never locked.
    static func input(
        scan: ScanResult?,
        analysisGoals: [AnalysisGoal],
        isUnder18: Bool,
        excludedTaskIDs: Set<String>,
        seed: String
    ) -> KnowledgePlanInput {
        var input = KnowledgePlanInput(
            goals: goals(from: analysisGoals),
            isUnder18: isUnder18,
            excludedTaskIDs: excludedTaskIDs,
            seed: seed
        )
        if let scan {
            (input.pillarScores, input.metricScores) = scores(from: scan)
        }
        return input
    }

    /// Pillar and per-metric scores from a saved face scan.
    static func scores(from result: ScanResult) -> ([FacePillar: Double], [String: Double]) {
        var pillars: [FacePillar: Double] = [:]
        pillars[.harmony] = result.landmarkScores.harmony
        pillars[.symmetry] = result.landmarkScores.symmetry
        pillars[.dimorphism] = result.landmarkScores.dimorphism
        pillars[.angularity] = result.landmarkScores.angularity
        pillars[.miscellaneous] = result.scores.skin

        var metrics: [String: Double] = [:]
        for category in result.landmarkAnalysis.categories.values {
            for (key, metric) in category.metrics {
                if let score = metric.displayScore { metrics[key] = score }
            }
        }
        // shortcut: ratio points are a +/- contribution, mapped to 50 ± 10 per point; use real per-ratio scores if the backend adds them.
        for ranking in result.ratioRankings where ranking.supported && metrics[ranking.id] == nil {
            if let points = ranking.points { metrics[ranking.id] = min(max(50 + points * 10, 0), 100) }
        }
        return (pillars, metrics)
    }

    /// Goals picked in the Fitness Cendi moment: daily ones every day, weekly ones on
    /// Mondays and Thursdays, one-offs until they are done.
    static func fitnessPicks(ids: [String], finished: Set<String>, on date: Date, calendar: Calendar = .current) -> [KnowledgePlanPick] {
        let weekday = calendar.component(.weekday, from: date) // 2 = Monday, 5 = Thursday
        return ids.compactMap(KnowledgeCatalogue.task).filter { task in
            switch task.cadence {
            case .daily: true
            case .weekly: weekday == 2 || weekday == 5
            case .oneOff: !finished.contains(task.id)
            }
        }.map { KnowledgePlanPick(task: $0, reason: "You picked this with Fitness Cendi.", basis: .goal) }
    }

    /// Onboarding goals that clearly match a catalogue goal. Symmetry and overall have none.
    static func goals(from analysisGoals: [AnalysisGoal]) -> Set<KnowledgeGoal> {
        Set(analysisGoals.flatMap { goal -> [KnowledgeGoal] in
            switch goal {
            case .jawline: [.sharperJaw]
            case .skin: [.clearSkin]
            case .eyes: [.eyeArea]
            case .hair: [.hair]
            case .symmetry, .overallAttractiveness: []
            }
        })
    }

    /// Today's picks plus anything already ticked or skipped today, so the day's record
    /// stays put if a new scan changes the picks mid-day.
    @MainActor
    static func steps(picks: [KnowledgePlanPick], store: KnowledgeTaskStore, dateKey: String) -> [TodayStep] {
        let pickedIDs = Set(picks.map(\.task.id))
        let earlier = store.touchedIDs(on: dateKey).subtracting(pickedIDs).sorted().compactMap { id in
            KnowledgeCatalogue.task(id).map { KnowledgePlanPick(task: $0, reason: "On your plan earlier today.", basis: .general) }
        }
        return (picks + earlier).enumerated().map { index, pick in
            let id = pick.task.id
            let status: TodayStepStatus = store.isDone(id, on: dateKey) ? .done : (store.isSkipped(id, on: dateKey) ? .skipped : .open)
            return step(pick, order: index, status: status)
        }
    }

    static func step(_ pick: KnowledgePlanPick, order: Int, status: TodayStepStatus) -> TodayStep {
        let task = pick.task
        let basis: TodayPlanBasis = switch pick.basis {
        case .scan: .scan
        case .goal: .preference
        case .general: .general
        }
        let period: TodayPlanPeriod = switch task.slot {
        case .morning: .morning
        case .evening: .evening
        case .daytime, .anytime: .daytime
        }
        let section: TodayPlanSection = if task.goals.contains(.fitness) || task.goals.contains(.posture) {
            .movement
        } else if task.id.hasPrefix("teeth.") {
            .oralCare
        } else {
            .habits
        }
        return TodayStep(
            id: "knowledge:\(task.id)",
            kind: .knowledge,
            sourceID: task.id,
            title: task.title,
            summary: task.cendiLine,
            instructions: task.steps,
            why: TodayPlanWhy(basis: basis, text: pick.reason, evidence: basis == .scan ? [caveat] : []),
            period: period,
            order: order,
            estimatedSeconds: task.minutes * 60,
            timerSeconds: nil,
            status: status,
            analyticsCategory: "knowledge_\(task.group.rawValue)",
            isEssential: task.isSafety || (task.cadence == .daily && task.minutes <= 3),
            safetyNote: task.caution,
            focusAreas: focusAreas(for: task),
            section: section
        )
    }

    private static func focusAreas(for task: KnowledgeTask) -> [AnalysisGoal] {
        var areas: [AnalysisGoal] = []
        func add(_ area: AnalysisGoal) {
            if !areas.contains(area) { areas.append(area) }
        }
        for goal in task.goals {
            switch goal {
            case .clearSkin, .debloat: add(.skin)
            case .eyeArea, .sleep: add(.eyes)
            case .hair: add(.hair)
            case .leanerFace, .sharperJaw, .posture, .fitness: add(.jawline)
            case .grooming, .teeth, .confidence: add(.overallAttractiveness)
            }
        }
        return areas
    }
}

// MARK: - Completions

struct KnowledgeTaskPersistedState: Codable, Equatable, Sendable {
    var doneByDate: [String: [String]] = [:]
    var skippedByDate: [String: [String]] = [:]
    /// One-off task id → the day it was done. Kept past the retention window so a
    /// finished one-off never comes back.
    var oneOffDoneOn: [String: String] = [:]
}

/// Ticks and skips for catalogue tasks on Today, per task id and day. On this device, per account.
@MainActor
final class KnowledgeTaskStore: ObservableObject {
    @Published private(set) var state: KnowledgeTaskPersistedState

    private let defaults: UserDefaults
    private var namespace: String
    static let retentionDays = 60
    private var restoreObserver: AnyCancellable?

    init(defaults: UserDefaults = .standard, userID: String? = nil) {
        self.defaults = defaults
        namespace = Self.namespace(for: userID)
        state = Self.load(defaults: defaults, namespace: namespace)
        restoreObserver = AccountBackup.onRestore(.knowledgeTasks) { [weak self] namespace in
            guard let self, namespace == self.namespace else { return }
            self.state = Self.load(defaults: self.defaults, namespace: namespace)
        }
    }

    func applyAuthenticatedUserID(_ userID: String?) {
        let next = Self.namespace(for: userID)
        guard next != namespace else { return }
        namespace = next
        state = Self.load(defaults: defaults, namespace: next)
    }

    func isDone(_ id: String, on dateKey: String) -> Bool { state.doneByDate[dateKey]?.contains(id) == true }
    func isSkipped(_ id: String, on dateKey: String) -> Bool { state.skippedByDate[dateKey]?.contains(id) == true }

    func touchedIDs(on dateKey: String) -> Set<String> {
        Set((state.doneByDate[dateKey] ?? []) + (state.skippedByDate[dateKey] ?? []))
    }

    /// One-offs finished on an earlier day; today's stay visible as done.
    func oneOffsFinished(before dateKey: String) -> Set<String> {
        Set(state.oneOffDoneOn.filter { $0.value < dateKey }.keys)
    }

    func complete(_ id: String, on dateKey: String) {
        guard !isDone(id, on: dateKey) else { return }
        state.doneByDate[dateKey, default: []].append(id)
        remove(id, from: &state.skippedByDate, dateKey: dateKey)
        if KnowledgeCatalogue.task(id)?.cadence == .oneOff { state.oneOffDoneOn[id] = dateKey }
        save()
    }

    func skip(_ id: String, on dateKey: String) {
        guard !isDone(id, on: dateKey), !isSkipped(id, on: dateKey) else { return }
        state.skippedByDate[dateKey, default: []].append(id)
        save()
    }

    func reopen(_ id: String, on dateKey: String) {
        remove(id, from: &state.doneByDate, dateKey: dateKey)
        remove(id, from: &state.skippedByDate, dateKey: dateKey)
        if state.oneOffDoneOn[id] == dateKey { state.oneOffDoneOn[id] = nil }
        save()
    }

    private func remove(_ id: String, from map: inout [String: [String]], dateKey: String) {
        guard var ids = map[dateKey] else { return }
        ids.removeAll { $0 == id }
        map[dateKey] = ids.isEmpty ? nil : ids
    }

    private func save(now: Date = .now) {
        if let cutoffDate = Calendar.current.date(byAdding: .day, value: -Self.retentionDays, to: now) {
            let cutoff = RoutineDateKey.value(for: cutoffDate)
            state.doneByDate = state.doneByDate.filter { $0.key >= cutoff }
            state.skippedByDate = state.skippedByDate.filter { $0.key >= cutoff }
        }
        if let data = try? JSONEncoder().encode(state) {
            defaults.set(data, forKey: Self.storageKey(namespace))
            AccountBackup.shared.scheduleUpload(.knowledgeTasks, namespace: namespace, data: data)
        }
    }

    nonisolated static func storageKey(_ namespace: String) -> String { "aiscend.knowledgeTasks.v1.\(namespace)" }

    /// Union of two saved copies: done and skipped per day (done wins), earliest one-off day.
    nonisolated static func mergedBackup(local: Data?, remote: Data) -> Data? {
        guard let theirs = try? JSONDecoder().decode(KnowledgeTaskPersistedState.self, from: remote) else { return nil }
        let ours = local.flatMap { try? JSONDecoder().decode(KnowledgeTaskPersistedState.self, from: $0) } ?? KnowledgeTaskPersistedState()
        var merged = ours
        merged.doneByDate.merge(theirs.doneByDate) { mine, other in mine + other.filter { !mine.contains($0) } }
        merged.skippedByDate.merge(theirs.skippedByDate) { mine, other in mine + other.filter { !mine.contains($0) } }
        for (day, ids) in merged.skippedByDate {
            let open = ids.filter { !(merged.doneByDate[day] ?? []).contains($0) }
            merged.skippedByDate[day] = open.isEmpty ? nil : open
        }
        merged.oneOffDoneOn.merge(theirs.oneOffDoneOn) { min($0, $1) }
        return try? JSONEncoder().encode(merged)
    }

    private static func load(defaults: UserDefaults, namespace: String) -> KnowledgeTaskPersistedState {
        guard let data = defaults.data(forKey: storageKey(namespace)),
              let state = try? JSONDecoder().decode(KnowledgeTaskPersistedState.self, from: data) else {
            return KnowledgeTaskPersistedState()
        }
        return state
    }

    private static func namespace(for userID: String?) -> String {
        let trimmed = userID?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? "guest" : trimmed
    }
}

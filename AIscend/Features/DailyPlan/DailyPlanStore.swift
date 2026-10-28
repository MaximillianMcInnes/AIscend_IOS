//
//  DailyPlanStore.swift
//  AIscend
//
//  Owns the saved plan: versions with the inputs that produced them, the user's
//  answers and feedback, per-day action records and the mascot journey.
//
//  A new version is generated only when the meaningful-input fingerprint
//  changes, the user asks, or feedback removes something. Action records and
//  feedback live outside versions and are keyed by stable recommendation IDs, so
//  regenerating never wipes a completion or quietly restores a dismissed card.
//

import Combine
import Foundation

struct DailyPlanPersistedState: Codable, Equatable {
    static let currentSchemaVersion = 1
    static let maxVersions = 8

    var schemaVersion = DailyPlanPersistedState.currentSchemaVersion
    var versions: [PlanVersion] = []
    var preferences = PlanPreferences()
    var feedback: [PlanFeedbackEntry] = []
    var pinnedIDs: [String] = []
    var records: [String: [String: PlanActionRecord]] = [:]
    var journey = PlanJourneyState()
    var activatedVersionIDs: Set<String> = []
    var returnsAfterInactivity = 0
    var reminderPromptDismissed = false
    var lastViewedKey: String?

    init() {}

    /// Each field decodes independently, so one unreadable part (e.g. versions written
    /// by a future build) never costs the user their completions or journey.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = (try? container.decodeIfPresent(Int.self, forKey: .schemaVersion)) ?? 1
        versions = (try? container.decodeIfPresent([PlanVersion].self, forKey: .versions)) ?? []
        preferences = (try? container.decodeIfPresent(PlanPreferences.self, forKey: .preferences)) ?? PlanPreferences()
        feedback = (try? container.decodeIfPresent([PlanFeedbackEntry].self, forKey: .feedback)) ?? []
        pinnedIDs = (try? container.decodeIfPresent([String].self, forKey: .pinnedIDs)) ?? []
        records = (try? container.decodeIfPresent([String: [String: PlanActionRecord]].self, forKey: .records)) ?? [:]
        journey = (try? container.decodeIfPresent(PlanJourneyState.self, forKey: .journey)) ?? PlanJourneyState()
        activatedVersionIDs = (try? container.decodeIfPresent(Set<String>.self, forKey: .activatedVersionIDs)) ?? []
        returnsAfterInactivity = (try? container.decodeIfPresent(Int.self, forKey: .returnsAfterInactivity)) ?? 0
        reminderPromptDismissed = (try? container.decodeIfPresent(Bool.self, forKey: .reminderPromptDismissed)) ?? false
        lastViewedKey = try? container.decodeIfPresent(String.self, forKey: .lastViewedKey)
    }
}

@MainActor
final class DailyPlanStore: ObservableObject {
    enum Phase: Equatable {
        case loading
        case ready
        case failed(String)
    }

    @Published private(set) var state = DailyPlanPersistedState()
    @Published private(set) var phase: Phase = .loading
    /// The latest real event, shown by the mascot for a few seconds.
    @Published private(set) var recentEvent: PlanJourneyEvent?

    private let directory: URL
    private var namespace: String
    private var lastInputs: PlanInputs?
    private var eventClearTask: Task<Void, Never>?
    private let writeQueue = DispatchQueue(label: "aiscend.dailyPlan.persistence", qos: .utility)
    private let calendar: () -> Calendar

    init(directory: URL? = nil, userID: String? = nil, calendar: @escaping () -> Calendar = { .current }) {
        let base = directory
            ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        self.directory = base.appendingPathComponent("DailyPlan", isDirectory: true)
        self.namespace = HydrationDayKey.namespace(for: userID)
        self.calendar = calendar
        restore()
    }

    var current: PlanVersion? { state.versions.last }
    var preferences: PlanPreferences { state.preferences }
    var journey: PlanJourneyState { state.journey }

    func applyAuthenticatedUserID(_ userID: String?) {
        let next = HydrationDayKey.namespace(for: userID)
        guard next != namespace else { return }
        namespace = next
        lastInputs = nil
        recentEvent = nil
        restore()
    }

    func reportLoadFailure(_ message: String) {
        if current == nil { phase = .failed(message) }
    }

    // MARK: - Generation

    /// Regenerates only when meaningful inputs changed or the user asked. Returns
    /// true when a new version was created.
    @discardableResult
    func refresh(inputs rawInputs: PlanInputs, requested: Bool = false, now: Date = .now) -> Bool {
        var inputs = rawInputs
        inputs.preferences = state.preferences
        lastInputs = inputs
        defer { phase = .ready }

        let trigger: PlanGenerationTrigger
        if requested {
            trigger = .userRequested
        } else if let current {
            guard current.inputsFingerprint != inputs.fingerprint else { return false }
            trigger = .inputsChanged
        } else {
            trigger = .initial
        }
        regenerate(inputs: inputs, trigger: trigger, now: now)
        return true
    }

    private func regenerate(inputs: PlanInputs, trigger: PlanGenerationTrigger, now: Date) {
        let version = DailyPlanEngine.generate(
            inputs: inputs,
            feedback: state.feedback,
            pinnedIDs: state.pinnedIDs,
            previous: current,
            trigger: trigger,
            now: now
        )
        state.versions.append(version)
        if state.versions.count > DailyPlanPersistedState.maxVersions {
            state.versions.removeFirst(state.versions.count - DailyPlanPersistedState.maxVersions)
        }
        // Pins only matter while the pinned recommendation still exists.
        state.pinnedIDs = state.pinnedIDs.filter { id in version.recommendations.contains { $0.id == id } }
        persist()

        DailyPlanAnalytics.log(.planGenerated, [
            "version": version.number,
            "trigger": trigger.rawValue,
            "is_starter": version.isStarter,
            "priority_count": version.priorityIDs.count,
            "recommendation_count": version.recommendations.count,
            "question_pending": version.pendingQuestion != nil
        ])
        #if DEBUG
        let issues = PlanValidator.issues(for: version)
        if !issues.isEmpty { print("DailyPlan validation issues:", issues) }
        #endif
    }

    func answer(_ question: PlanQuestion, selection: Set<String>, now: Date = .now) {
        var preferences = state.preferences
        guard PlanQuestionCatalog.apply(selection, to: question.id, preferences: &preferences) else { return }
        state.preferences = preferences
        DailyPlanAnalytics.log(.questionAnswered, ["question": question.id.rawValue])
        regenerateFromLastInputs(trigger: .inputsChanged, now: now)
    }

    func updatePreferences(now: Date = .now, _ mutate: (inout PlanPreferences) -> Void) {
        var preferences = state.preferences
        mutate(&preferences)
        guard preferences != state.preferences else { return }
        state.preferences = preferences
        regenerateFromLastInputs(trigger: .inputsChanged, now: now)
    }

    private func regenerateFromLastInputs(trigger: PlanGenerationTrigger, now: Date) {
        guard var inputs = lastInputs ?? current?.inputs else {
            persist()
            return
        }
        inputs.preferences = state.preferences
        lastInputs = inputs
        regenerate(inputs: inputs, trigger: trigger, now: now)
    }

    // MARK: - Today

    func todayItems(now: Date = .now, sleepCheckedIn: Bool, waterGoalMet: Bool) -> [TodayPlanItem] {
        guard let current else { return [] }
        return DailyPlanEngine.todayItems(
            version: current,
            records: state.records,
            now: now,
            calendar: calendar(),
            sleepCheckedIn: sleepCheckedIn,
            waterGoalMet: waterGoalMet
        )
    }

    func complete(_ item: TodayPlanItem, now: Date = .now) {
        let day = PlanDay.key(for: now, calendar: calendar())
        guard state.records[day]?[item.id]?.status != .completed else { return }
        state.records[day, default: [:]][item.id] = PlanActionRecord(itemID: item.id, dayKey: day, status: .completed, at: now)
        let rank = current?.priorityIDs.firstIndex(of: item.id).map { $0 + 1 }
        if let recommendation = item.recommendationID.flatMap({ current?.recommendation($0) }) {
            var properties = DailyPlanAnalytics.properties(for: recommendation, rank: rank)
            properties["days_active_7d"] = engagement(now: now).activeDays7d
            DailyPlanAnalytics.log(.actionCompleted, properties)
            if let version = current, !state.activatedVersionIDs.contains(version.id) {
                state.activatedVersionIDs.insert(version.id)
                let hours = Int(now.timeIntervalSince(version.createdAt) / 3600)
                DailyPlanAnalytics.log(.planActivated, ["version": version.number, "hours_since_generated": max(hours, 0)])
            }
        }
        reward(event: "action.\(item.id)", now: now, fallbackEvent: .actionCompleted(title: item.title))
        persist()
    }

    /// Un-ticks an item. Journey steps already earned stay earned.
    func undoCompletion(_ item: TodayPlanItem, now: Date = .now) {
        let day = PlanDay.key(for: now, calendar: calendar())
        guard state.records[day]?[item.id] != nil else { return }
        state.records[day]?[item.id] = nil
        persist()
    }

    func skip(_ item: TodayPlanItem, now: Date = .now) {
        let day = PlanDay.key(for: now, calendar: calendar())
        state.records[day, default: [:]][item.id] = PlanActionRecord(itemID: item.id, dayKey: day, status: .skipped, at: now)
        if let recommendation = item.recommendationID.flatMap({ current?.recommendation($0) }) {
            DailyPlanAnalytics.log(.actionSkipped, DailyPlanAnalytics.properties(for: recommendation, rank: nil))
        } else {
            DailyPlanAnalytics.log(.actionSkipped, ["track": "wellbeing", "habit": item.kind.rawValue])
        }
        persist()
    }

    func dismiss(_ recommendationID: String, reason: PlanDismissReason?, now: Date = .now) {
        guard let recommendation = current?.recommendation(recommendationID) else { return }
        state.feedback.append(PlanFeedbackEntry(recommendationID: recommendationID, kind: .dismissed, reason: reason, replacementID: nil, at: now))
        state.pinnedIDs.removeAll { $0 == recommendationID }
        // "It irritated my skin" is a sensitivity answer, so future suggestions get gentler.
        if reason == .irritation { state.preferences.sensitivity = .sensitive }
        if reason == .alreadyDoing, recommendation.tags.contains("sunscreen") { state.preferences.usesDailySunscreen = true }
        var properties = DailyPlanAnalytics.properties(for: recommendation, rank: current?.priorityIDs.firstIndex(of: recommendationID).map { $0 + 1 })
        properties["reason"] = reason?.rawValue ?? "none"
        DailyPlanAnalytics.log(.actionDismissed, properties)
        regenerateFromLastInputs(trigger: .feedback, now: now)
    }

    /// Alternatives in the same track that could take a priority's place.
    func replacementOptions(for recommendationID: String) -> [PlanRecommendation] {
        guard let version = current, let original = version.recommendation(recommendationID) else { return [] }
        let otherPriorities = version.priorities.filter { $0.id != recommendationID }
        return version.recommendations.filter { candidate in
            guard candidate.id != recommendationID, !version.priorityIDs.contains(candidate.id),
                  candidate.track == original.track, candidate.confidence != .low else { return false }
            if candidate.introducesActive != nil, otherPriorities.contains(where: { $0.introducesActive != nil }) { return false }
            return true
        }
    }

    func replace(_ recommendationID: String, with replacementID: String, now: Date = .now) {
        guard let original = current?.recommendation(recommendationID), current?.recommendation(replacementID) != nil else { return }
        state.feedback.append(PlanFeedbackEntry(recommendationID: recommendationID, kind: .replaced, reason: nil, replacementID: replacementID, at: now))
        state.pinnedIDs.removeAll { $0 == recommendationID || $0 == replacementID }
        state.pinnedIDs.insert(replacementID, at: 0)
        DailyPlanAnalytics.log(.actionReplaced, DailyPlanAnalytics.properties(for: original, rank: current?.priorityIDs.firstIndex(of: recommendationID).map { $0 + 1 }))
        regenerateFromLastInputs(trigger: .feedback, now: now)
    }

    /// Brings back everything the user removed, for when they change their mind.
    func restoreDismissed(now: Date = .now) {
        guard !state.feedback.isEmpty else { return }
        state.feedback.removeAll()
        state.pinnedIDs.removeAll()
        regenerateFromLastInputs(trigger: .userRequested, now: now)
    }

    var dismissedTitles: [String] {
        let ids = Set(state.feedback.map(\.recommendationID))
        let titles = state.versions.reversed().flatMap(\.recommendations).filter { ids.contains($0.id) }.map(\.title)
        return Array(NSOrderedSet(array: titles)) as? [String] ?? titles
    }

    // MARK: - Habit hooks

    func recordSleepCheckIn(minutesInBed: Int, now: Date = .now) {
        let day = PlanDay.key(for: now, calendar: calendar())
        state.records[day, default: [:]][TodayPlanItem.sleepCheckInID] = PlanActionRecord(
            itemID: TodayPlanItem.sleepCheckInID, dayKey: day, status: .completed, at: now
        )
        reward(event: "sleep_check_in", now: now, fallbackEvent: .sleepLogged(minutes: minutesInBed))
        persist()
    }

    /// Called whenever today's water total changes. Rewards the first log of the day
    /// and reaching the goal, nothing beyond it.
    func recordWaterChange(previousMl: Int, totalMl: Int, goalMl: Int, unit: WaterUnit, now: Date = .now) {
        guard totalMl > previousMl else { return }
        let day = PlanDay.key(for: now, calendar: calendar())
        if previousMl < goalMl, totalMl >= goalMl {
            state.records[day, default: [:]][TodayPlanItem.waterGoalID] = PlanActionRecord(
                itemID: TodayPlanItem.waterGoalID, dayKey: day, status: .completed, at: now
            )
            DailyPlanAnalytics.log(.waterGoalReached, [:])
            reward(event: "water_goal", now: now, fallbackEvent: .waterGoalReached)
        } else if totalMl < goalMl {
            reward(event: "water_first_log", now: now, fallbackEvent: .waterLogged(remainingMl: goalMl - totalMl, unit: unit))
        }
        persist()
    }

    private func reward(event: String, now: Date, fallbackEvent: PlanJourneyEvent) {
        let day = PlanDay.key(for: now, calendar: calendar())
        let result = state.journey.record(event: event, dayKey: day, calendar: calendar())
        var shown = fallbackEvent
        if let days = result.returnedAfterDays {
            state.returnsAfterInactivity += 1
            DailyPlanAnalytics.log(.returnedAfterInactivity, ["days_away": DailyPlanAnalytics.daysBucket(days)])
            shown = .welcomedBack
        }
        if let checkpoint = result.reachedCheckpoint {
            state.journey.lastCheckpointCelebrated = checkpoint
            DailyPlanAnalytics.log(.checkpointReached, ["checkpoint": checkpoint])
            shown = .checkpointReached(checkpoint)
        }
        if let cutoff = calendar().date(byAdding: .day, value: -45, to: now) {
            state.journey.prune(keepingDaysSince: PlanDay.key(for: cutoff, calendar: calendar()))
            state.records = state.records.filter { $0.key >= PlanDay.key(for: cutoff, calendar: calendar()) || $0.value.values.contains { $0.status == .completed } }
        }
        show(shown)
    }

    func show(_ event: PlanJourneyEvent) {
        recentEvent = event
        eventClearTask?.cancel()
        eventClearTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            self?.recentEvent = nil
        }
    }

    func seedJourneyFromLegacy(activeDays: Int, lastActiveDayKey: String?) {
        guard !state.journey.seededFromLegacy else { return }
        state.journey.seedFromLegacyIfNeeded(activeDays: activeDays, lastActiveDayKey: lastActiveDayKey)
        persist()
    }

    // MARK: - Viewing and metrics

    func markViewed(surface: String, now: Date = .now) {
        guard let version = current else { return }
        let key = "\(version.id)|\(PlanDay.key(for: now, calendar: calendar()))|\(surface)"
        guard state.lastViewedKey != key else { return }
        state.lastViewedKey = key
        DailyPlanAnalytics.log(.planViewed, ["surface": surface, "version": version.number, "is_starter": version.isStarter])
        persist()
    }

    func dismissReminderPrompt() {
        state.reminderPromptDismissed = true
        persist()
    }

    func engagement(now: Date = .now) -> PlanEngagementMetrics {
        PlanEngagementMetrics.compute(
            records: state.records,
            journey: state.journey,
            returnsAfterInactivity: state.returnsAfterInactivity,
            now: now,
            calendar: calendar()
        )
    }

    var hasCompletedAnyAction: Bool {
        state.records.values.contains { $0.values.contains { $0.status == .completed } }
    }

    // MARK: - Persistence

    private var fileURL: URL {
        let safe = namespace.replacingOccurrences(of: "[^A-Za-z0-9_-]", with: "_", options: .regularExpression)
        return directory.appendingPathComponent("plan-\(safe).json")
    }

    private func restore() {
        let url = fileURL
        guard FileManager.default.fileExists(atPath: url.path) else {
            state = DailyPlanPersistedState()
            phase = .loading
            return
        }
        do {
            let data = try Data(contentsOf: url)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            state = try decoder.decode(DailyPlanPersistedState.self, from: data)
            state.schemaVersion = DailyPlanPersistedState.currentSchemaVersion
            phase = state.versions.isEmpty ? .loading : .ready
        } catch {
            // Keep the unreadable file for support instead of overwriting it.
            let backup = directory.appendingPathComponent("plan-unreadable-\(Int(Date().timeIntervalSince1970)).json")
            try? FileManager.default.moveItem(at: url, to: backup)
            state = DailyPlanPersistedState()
            phase = .loading
        }
    }

    private func persist() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(state) else { return }
        let directory = directory
        let url = fileURL
        writeQueue.async {
            try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
    }

    /// Blocks until queued writes finish. Tests use this before reloading.
    func flushForTesting() {
        writeQueue.sync {}
    }
}

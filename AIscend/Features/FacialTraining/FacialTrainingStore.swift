//
//  FacialTrainingStore.swift
//  AIscend
//
//  Created by Codex on 5/10/26.
//
//  One JSON blob per account (`aiscend.facialTraining.v2.<uid>`) holds the plan,
//  session history, feedback, an unfinished session and the reminder choice. It joins
//  the account backup (Users/{uid}/localBackups/facialTraining), so history survives a
//  reinstall or a new phone. The older global keys and the old
//  Users/{uid}/FacialTraining/current document are imported once.
//

import Combine
import Foundation

#if canImport(FirebaseFirestore)
import FirebaseFirestore
#endif

/// Where an unfinished session stopped. Only offered again the same day, for the same routine.
struct FacialSessionResume: Codable, Equatable, Sendable {
    let routineID: UUID
    let index: Int
    let isResting: Bool
    let elapsedSeconds: Int
    let savedAt: Date
    var completedMoveIndices: Set<Int>? = nil
    var needsReview: Bool? = nil
}

struct FacialTrainingReminderSettings: Codable, Equatable, Sendable {
    var enabled = false
    /// Minutes after midnight.
    var minutesOfDay = 18 * 60
}

/// Everything the store keeps, as saved on the device and in the account backup.
struct FacialTrainingSaved: Codable, Equatable {
    var schemaVersion = 1
    var plan: FacialTrainingPlan?
    var progress: [ProgressSnapshot] = []
    var feedback: [SessionFeedback] = []
    var resume: FacialSessionResume?
    var reminder = FacialTrainingReminderSettings()

    static let maxProgress = 180
    static let maxFeedback = 90

    init(
        plan: FacialTrainingPlan? = nil,
        progress: [ProgressSnapshot] = [],
        feedback: [SessionFeedback] = [],
        resume: FacialSessionResume? = nil,
        reminder: FacialTrainingReminderSettings = FacialTrainingReminderSettings()
    ) {
        self.plan = plan
        self.progress = progress
        self.feedback = feedback
        self.resume = resume
        self.reminder = reminder
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion, plan, progress, feedback, resume, reminder
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try container.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        plan = try container.decodeIfPresent(FacialTrainingPlan.self, forKey: .plan)
        progress = try container.decodeIfPresent([ProgressSnapshot].self, forKey: .progress) ?? []
        feedback = try container.decodeIfPresent([SessionFeedback].self, forKey: .feedback) ?? []
        resume = try container.decodeIfPresent(FacialSessionResume.self, forKey: .resume)
        reminder = try container.decodeIfPresent(FacialTrainingReminderSettings.self, forKey: .reminder) ?? FacialTrainingReminderSettings()
    }

    /// Union of two copies: the newer plan, one session per day (this device wins a
    /// clash), feedback by id. Device settings win when the device has a copy.
    static func merged(device: FacialTrainingSaved?, backup: FacialTrainingSaved, calendar: Calendar = .current) -> FacialTrainingSaved {
        guard let device else { return backup }
        var result = device
        if let theirs = backup.plan, (device.plan?.lastUpdatedAt ?? .distantPast) < theirs.lastUpdatedAt {
            result.plan = theirs
        }
        var byDay: [Date: ProgressSnapshot] = [:]
        for snapshot in backup.progress + device.progress {
            byDay[calendar.startOfDay(for: snapshot.date)] = snapshot
        }
        result.progress = Array(byDay.values.sorted { $0.date > $1.date }.prefix(maxProgress))
        let deviceIDs = Set(device.feedback.map(\.id))
        result.feedback = Array((device.feedback + backup.feedback.filter { !deviceIDs.contains($0.id) })
            .sorted { $0.date > $1.date }
            .prefix(maxFeedback))
        let resume = [device.resume, backup.resume].compactMap { $0 }.max { $0.savedAt < $1.savedAt }
        result.resume = resume.flatMap { checkpoint in
            let wasCompleted = result.progress.contains {
                $0.completedRoutineID == checkpoint.routineID && $0.date >= checkpoint.savedAt
                    && calendar.isDate($0.date, inSameDayAs: checkpoint.savedAt)
            }
            return wasCompleted ? nil : checkpoint
        }
        return result
    }
}

@MainActor
final class FacialTrainingStore: ObservableObject {
    static let shared = FacialTrainingStore()
    /// The Today plan's step id for today's session (skips live in CareRoutineStore under it).
    static let todayOccurrenceID = "facialtraining.today"

    private enum LegacyKeys {
        static let plan = "aiscend.facialTraining.plan"
        static let progress = "aiscend.facialTraining.progress"
        static let feedback = "aiscend.facialTraining.feedback"
    }

    @Published private(set) var plan: FacialTrainingPlan?
    @Published private(set) var progress: [ProgressSnapshot] = []
    @Published private(set) var feedbackHistory: [SessionFeedback] = []
    @Published private(set) var resumePoint: FacialSessionResume?
    @Published private(set) var reminder = FacialTrainingReminderSettings()
    @Published private(set) var reminderStatus: SleepReminderScheduler.Status?

    private let defaults: UserDefaults
    private let engine: FacialTrainingSessionEngine
    private let calendar: Calendar
    private(set) var namespace: String
    private var restoreObserver: AnyCancellable?
    /// The in-app "All notifications" switch, as last reported by a screen; nil until then.
    private var appNotificationsEnabled: Bool?

    init(
        defaults: UserDefaults = .standard,
        engine: FacialTrainingSessionEngine = FacialTrainingSessionEngine(),
        calendar: Calendar = .current,
        userID: String? = nil
    ) {
        self.defaults = defaults
        self.engine = engine
        self.calendar = calendar
        namespace = HydrationDayKey.namespace(for: userID)
        load()
        restoreObserver = AccountBackup.onRestore(.facialTraining) { [weak self] namespace in
            guard let self, namespace == self.namespace else { return }
            self.load()
        }
    }

    nonisolated static func storageKey(_ namespace: String) -> String { "aiscend.facialTraining.v2.\(namespace)" }
    private nonisolated static func legacyRemoteCheckedKey(_ uid: String) -> String { "aiscend.facialTraining.legacyRemoteChecked.\(uid)" }

    var isSignedIn: Bool { namespace != "guest" }

    var hasGeneratedPlan: Bool {
        plan != nil
    }

    var todayRoutine: FacialRoutine? {
        routine(on: .now)
    }

    func routine(on date: Date) -> FacialRoutine? {
        plan.map { engine.routineForToday(plan: $0, progress: progress, date: date) }
    }

    var tomorrowRoutine: FacialRoutine? {
        calendar.date(byAdding: .day, value: 1, to: .now).flatMap(routine(on:))
    }

    var currentWeek: TrainingWeek? {
        guard let routine = todayRoutine, let plan else {
            return plan?.weeks.first
        }
        return plan.weeks.first(where: { $0.weekIndex == routine.weekIndex })
    }

    /// Sessions done since this plan started, against the plan's weekly targets.
    var planProgress: (done: Int, target: Int) {
        Self.planProgress(plan: plan, progress: progress, calendar: calendar)
    }

    nonisolated static func planProgress(plan: FacialTrainingPlan?, progress: [ProgressSnapshot], calendar: Calendar) -> (done: Int, target: Int) {
        guard let plan else { return (0, 0) }
        let start = calendar.startOfDay(for: plan.createdAt)
        let target = plan.weeks.reduce(0) { $0 + $1.targetSessions }
        let done = Set(progress.filter { $0.date >= start }.map { calendar.startOfDay(for: $0.date) }).count
        return (min(done, target), target)
    }

    var completionProgress: Double {
        let progress = planProgress
        guard progress.target > 0 else { return 0 }
        return Double(progress.done) / Double(progress.target)
    }

    var hasCompletedToday: Bool {
        engine.hasCompletedToday(progress)
    }

    var currentStreak: Int {
        engine.currentStreak(from: progress)
    }

    var latestReadinessScore: Double {
        progress.sorted { $0.date > $1.date }.first?.readinessScore ?? 0.78
    }

    func didTrain(on date: Date) -> Bool {
        progress.contains { calendar.isDate($0.date, inSameDayAs: date) }
    }

    /// The first day of the 7-day block (counted from the plan's start) that holds `date`.
    /// Not capped at week 6: after the plan, the repeat weeks still show today.
    func planWeekStart(containing date: Date = .now) -> Date? {
        guard let plan else { return nil }
        let start = calendar.startOfDay(for: plan.createdAt)
        let days = max(calendar.dateComponents([.day], from: start, to: calendar.startOfDay(for: date)).day ?? 0, 0)
        return calendar.date(byAdding: .day, value: days / 7 * 7, to: start)
    }

    // MARK: Account

    func applyAuthenticatedUserID(_ userID: String?) {
        let next = HydrationDayKey.namespace(for: userID)
        guard next != namespace else { return }
        namespace = next
        load()
    }

    /// Clears a signed-out or deleted account's facial training data without loading it.
    nonisolated static func clearStoredData(userID: String?, defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: storageKey(HydrationDayKey.namespace(for: userID)))
    }

    nonisolated static func mergedBackup(local: Data?, remote: Data) -> Data? {
        guard let backup = try? JSONDecoder().decode(FacialTrainingSaved.self, from: remote) else { return nil }
        let device = local.flatMap { try? JSONDecoder().decode(FacialTrainingSaved.self, from: $0) }
        return try? JSONEncoder().encode(FacialTrainingSaved.merged(device: device, backup: backup))
    }

    // MARK: Plan

    func generateInitialPlan(profile: UserTrainingGoals) {
        plan = engine.generatePlan(profile: sanitized(profile))
        progress = []
        feedbackHistory = []
        resumePoint = nil
        persist()
        refreshReminderAfterChange()
    }

    func regeneratePlan(using profile: UserTrainingGoals? = nil) {
        let source = profile ?? plan?.profile ?? .empty
        plan = engine.generatePlan(profile: sanitized(source))
        resumePoint = nil
        persist()
        refreshReminderAfterChange()
    }

    @discardableResult
    func recordCompletion(routine: FacialRoutine, feedback: SessionFeedback? = nil) -> UUID? {
        guard !routine.prescriptions.isEmpty else { return nil }
        let now = Date()
        let wasDoneToday = hasCompletedToday
        let feedback = feedback.flatMap { $0.routineID == routine.id ? $0 : nil }
        progress.removeAll { calendar.isDate($0.date, inSameDayAs: now) }
        let completion = engine.completionSnapshot(for: routine, feedback: feedback, recentProgress: progress)
        if let feedback {
            applyFeedback(feedback, to: completion)
        }
        progress.insert(completion, at: 0)
        progress = Array(progress.prefix(FacialTrainingSaved.maxProgress))
        if resumePoint?.routineID == routine.id { resumePoint = nil }

        persist()
        // A second session the same day replaces the first; it isn't a new action.
        if !wasDoneToday { NotificationCenter.default.post(name: .aiscendActionCompleted, object: nil) }
        refreshReminderAfterChange()
        return completion.id
    }

    /// Feedback is optional and updates the specific workout already recorded by the player.
    func saveFeedback(_ feedback: SessionFeedback, completionID: UUID) {
        guard let index = progress.firstIndex(where: { $0.id == completionID && $0.completedRoutineID == feedback.routineID }) else { return }
        let completion = progress[index]
        guard applyFeedback(feedback, to: completion) else { return }
        progress[index] = ProgressSnapshot(
            id: completion.id,
            date: completion.date,
            completedRoutineID: completion.completedRoutineID,
            weekIndex: completion.weekIndex,
            durationSeconds: completion.durationSeconds,
            completedExerciseIDs: completion.completedExerciseIDs,
            readinessScore: feedback.readinessScore,
            trainingLoadScore: completion.trainingLoadScore,
            consistencyScore: completion.consistencyScore
        )
        persist()
    }

    @discardableResult
    private func applyFeedback(_ feedback: SessionFeedback, to completion: ProgressSnapshot) -> Bool {
        guard !feedbackHistory.contains(where: { $0.id == feedback.id }) else { return false }
        feedbackHistory.removeAll {
            $0.routineID == feedback.routineID && calendar.isDate($0.date, inSameDayAs: completion.date)
        }
        feedbackHistory.insert(feedback, at: 0)
        feedbackHistory = Array(feedbackHistory.prefix(FacialTrainingSaved.maxFeedback))
        if let currentPlan = plan {
            plan = engine.adaptedPlan(
                plan: currentPlan,
                latestFeedback: feedback,
                feedbackHistory: feedbackHistory,
                progress: progress.filter { $0.id != completion.id }
            )
        }
        return true
    }

    /// A tick on the Today checklist: records today's session once, without feedback.
    @discardableResult
    func completeToday() -> Bool {
        guard !hasCompletedToday else { return true }
        guard let routine = todayRoutine else { return false }
        return recordCompletion(routine: routine) != nil
    }

    /// Undo from the Today checklist.
    func undoToday() {
        guard hasCompletedToday else { return }
        progress.removeAll { calendar.isDate($0.date, inSameDayAs: .now) }
        persist()
        refreshReminderAfterChange()
    }

    func resetPlan() {
        plan = nil
        progress = []
        feedbackHistory = []
        resumePoint = nil
        persist()
        refreshReminderAfterChange()
    }

    // MARK: Resume

    /// Where `routine` was left today, if it was.
    func resumePoint(for routine: FacialRoutine, now: Date = .now) -> FacialSessionResume? {
        Self.validResume(resumePoint, for: routine, now: now, calendar: calendar)
    }

    nonisolated static func validResume(_ resume: FacialSessionResume?, for routine: FacialRoutine, now: Date, calendar: Calendar) -> FacialSessionResume? {
        guard let resume,
              resume.routineID == routine.id,
              calendar.isDate(resume.savedAt, inSameDayAs: now),
              routine.prescriptions.indices.contains(resume.index),
              resume.elapsedSeconds >= 0
        else { return nil }
        let prescription = routine.prescriptions[resume.index]
        guard resume.isResting ? prescription.restSeconds > 0 : prescription.durationSeconds > 0 else { return nil }
        // Keep the old threshold for checkpoints that predate move-level tracking.
        guard resume.index > 0 || resume.isResting || resume.elapsedSeconds >= 10
                || resume.needsReview == true || resume.completedMoveIndices?.isEmpty == false
                || (resume.completedMoveIndices != nil && resume.elapsedSeconds > 0)
        else { return nil }
        return resume
    }

    func saveResume(_ resume: FacialSessionResume) {
        guard resume != resumePoint else { return }
        resumePoint = resume
        persist()
    }

    func clearResume() {
        guard resumePoint != nil else { return }
        resumePoint = nil
        persist()
    }

    // MARK: Reminder

    func setReminder(_ settings: FacialTrainingReminderSettings, appNotificationsEnabled: Bool) async {
        reminder = settings
        persist()
        await refreshReminder(appNotificationsEnabled: appNotificationsEnabled)
    }

    func refreshReminder(appNotificationsEnabled: Bool) async {
        self.appNotificationsEnabled = appNotificationsEnabled
        reminderStatus = await FacialTrainingReminderScheduler.apply(
            reminder,
            hasPlan: hasGeneratedPlan,
            doneToday: hasCompletedToday,
            appNotificationsEnabled: appNotificationsEnabled
        )
    }

    private func refreshReminderAfterChange() {
        guard reminder.enabled, let appNotificationsEnabled else { return }
        Task { await refreshReminder(appNotificationsEnabled: appNotificationsEnabled) }
    }

    // MARK: Storage

    private func load() {
        let saved = defaults.data(forKey: Self.storageKey(namespace))
            .flatMap { try? JSONDecoder().decode(FacialTrainingSaved.self, from: $0) }
            ?? migrateLegacyKeys()
            ?? FacialTrainingSaved()
        plan = saved.plan
        progress = saved.progress.sorted { $0.date > $1.date }
        feedbackHistory = saved.feedback
        resumePoint = saved.resume
        reminder = saved.reminder
    }

    /// Before v2 the store used three global keys. They move into the first signed-in
    /// account that has nothing saved yet; a guest only reads them.
    private func migrateLegacyKeys() -> FacialTrainingSaved? {
        let decoder = JSONDecoder()
        let legacyPlan = defaults.data(forKey: LegacyKeys.plan).flatMap { try? decoder.decode(FacialTrainingPlan.self, from: $0) }
        let legacyProgress = defaults.data(forKey: LegacyKeys.progress).flatMap { try? decoder.decode([ProgressSnapshot].self, from: $0) } ?? []
        let legacyFeedback = defaults.data(forKey: LegacyKeys.feedback).flatMap { try? decoder.decode([SessionFeedback].self, from: $0) } ?? []
        guard legacyPlan != nil || !legacyProgress.isEmpty else { return nil }
        let saved = FacialTrainingSaved(plan: legacyPlan, progress: legacyProgress, feedback: legacyFeedback)
        guard isSignedIn, let data = try? JSONEncoder().encode(saved) else { return saved }
        defaults.set(data, forKey: Self.storageKey(namespace))
        AccountBackup.shared.scheduleUpload(.facialTraining, namespace: namespace, data: data)
        [LegacyKeys.plan, LegacyKeys.progress, LegacyKeys.feedback].forEach(defaults.removeObject(forKey:))
        return saved
    }

    private var saved: FacialTrainingSaved {
        FacialTrainingSaved(plan: plan, progress: progress, feedback: feedbackHistory, resume: resumePoint, reminder: reminder)
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(saved) else { return }
        defaults.set(data, forKey: Self.storageKey(namespace))
        AccountBackup.shared.scheduleUpload(.facialTraining, namespace: namespace, data: data)
    }

    /// Accounts from before the account backup kept their plan in
    /// Users/{uid}/FacialTraining/current. Read once per account per install, cache first,
    /// and only while this device has no plan.
    func importLegacyRemoteIfNeeded() async {
        #if canImport(FirebaseFirestore)
        let uid = namespace
        guard isSignedIn, plan == nil, progress.isEmpty,
              !defaults.bool(forKey: Self.legacyRemoteCheckedKey(uid)) else { return }
        let reference = Firestore.firestore().collection("Users").document(uid).collection("FacialTraining").document("current")
        guard let snapshot = try? await FirestoreReadPolicy.$prefersCache.withValue(true, operation: {
            try await reference.aiscendGetDocument()
        }) else { return }
        defaults.set(true, forKey: Self.legacyRemoteCheckedKey(uid))
        var data = snapshot.data() ?? [:]
        data.removeValue(forKey: "updatedAt")
        guard uid == namespace, !data.isEmpty,
              let json = try? JSONSerialization.data(withJSONObject: data),
              let legacy = try? JSONDecoder().decode(FacialTrainingSaved.self, from: json)
        else { return }
        let merged = FacialTrainingSaved.merged(device: saved, backup: legacy, calendar: calendar)
        plan = merged.plan
        progress = merged.progress
        feedbackHistory = merged.feedback
        persist()
        #endif
    }

    private func sanitized(_ profile: UserTrainingGoals) -> UserTrainingGoals {
        var sanitized = profile
        sanitized.age = profile.age.clamped(to: 13...85)
        sanitized.availableDailyMinutes = profile.availableDailyMinutes.clamped(to: 10...15)
        if sanitized.goals.isEmpty {
            sanitized.goals = [.sharperJawline, .betterPosture]
        }
        if sanitized.equipment.isEmpty {
            sanitized.equipment = [.none]
        }
        return sanitized
    }
}

private extension Comparable {
    func clamped(to limits: ClosedRange<Self>) -> Self {
        min(max(self, limits.lowerBound), limits.upperBound)
    }
}

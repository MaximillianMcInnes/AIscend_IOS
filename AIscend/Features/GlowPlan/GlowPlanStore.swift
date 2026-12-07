//
//  GlowPlanStore.swift
//  AIscend
//
//  Owns the user's plan: local-first persistence per account (guests isolated
//  under "guest"), Firestore sync to Routines/{uid}/glowPlan/current, and the
//  rules for when a plan is generated, merged or proposed. Scan availability,
//  sign-in and entitlement stay separate inputs; the rendered state is derived.
//

import Foundation
import SwiftUI

#if canImport(FirebaseFirestore)
import FirebaseFirestore
#endif

// MARK: - Access state

enum GlowPlanRenderState: Equatable {
    case checking
    case starterNoScan(signedIn: Bool)
    case starterEntitledNoScan
    case scanUnusable
    case gatedPreview
    case personalised
    case generationFailed(hasPreviousPlan: Bool)

    var primaryCTA: GlowPlanCTA {
        switch self {
        case .checking: .none
        case .starterNoScan, .starterEntitledNoScan: .startScan
        case .scanUnusable: .retryScan
        case .gatedPreview: .unlockPlan
        case .personalised: .none
        case .generationFailed: .retryGeneration
        }
    }

    var analyticsName: String {
        switch self {
        case .checking: "checking"
        case .starterNoScan(let signedIn): signedIn ? "starter_no_scan" : "guest_no_scan"
        case .starterEntitledNoScan: "entitled_no_scan"
        case .scanUnusable: "scan_unusable"
        case .gatedPreview: "gated_preview"
        case .personalised: "personalised"
        case .generationFailed: "generation_failed"
        }
    }
}

enum GlowPlanCTA: String {
    case none, startScan, unlockPlan, retryScan, retryGeneration
}

enum GlowPlanAccess {
    /// Derives what to show from four independent facts. Paying never fixes scan quality,
    /// a technical failure never asks for payment, and entitled users never see a purchase CTA.
    static func resolve(
        isSignedIn: Bool,
        entitlement: GlowPlanEntitlement,
        scanStatus: GlowPlanScanStatus,
        generationStatus: GlowPlanGenerationStatus,
        planMode: GlowPlanMode?
    ) -> GlowPlanRenderState {
        switch scanStatus {
        case .none:
            return entitlement == .granted ? .starterEntitledNoScan : .starterNoScan(signedIn: isSignedIn)
        case .unusable:
            return .scanUnusable
        case .usable, .limited:
            guard entitlement == .granted else { return .gatedPreview }
            if generationStatus.isFailed {
                return .generationFailed(hasPreviousPlan: planMode == .personalised)
            }
            return planMode == .personalised ? .personalised : .checking
        }
    }
}

// MARK: - Persistence

struct GlowPlanChangeNotice: Codable, Hashable, Sendable {
    let title: String
    let lines: [String]
}

struct GlowPlanPersistedState: Codable, Sendable {
    static let schemaVersion = 1

    var plan: GlowPlan?
    /// Kept when access lapses so projects resume where they were.
    var archivedPersonalPlan: GlowPlan?
    var preferences: GlowPlanPreferences
    var generationStatus: GlowPlanGenerationStatus
    var lastAssessment: GlowPlanScanAssessment?
    /// Material changes from a new scan, waiting for the user to accept.
    var proposal: GlowPlan?
    var proposalSummary: [String]
    var changeNotice: GlowPlanChangeNotice?
    var valueCardDismissedAt: Date?
    var intakeCardDismissedAt: Date?
    var pendingSync: Bool
    var loggedStarterActivation: Bool
    var loggedFirstPersonalTask: Bool
    var schemaVersion: Int

    static let empty = GlowPlanPersistedState(
        plan: nil,
        archivedPersonalPlan: nil,
        preferences: GlowPlanPreferences(),
        generationStatus: .idle,
        lastAssessment: nil,
        proposal: nil,
        proposalSummary: [],
        changeNotice: nil,
        valueCardDismissedAt: nil,
        intakeCardDismissedAt: nil,
        pendingSync: false,
        loggedStarterActivation: false,
        loggedFirstPersonalTask: false,
        schemaVersion: schemaVersion
    )
}

// MARK: - Merge

enum GlowPlanMerger {
    struct Result {
        let plan: GlowPlan
        let summary: [String]
        let isMaterial: Bool
    }

    /// Applies a freshly generated candidate on top of the current plan, keeping
    /// completed history, confirmed bookings and the user's own edits.
    static func merge(
        current: GlowPlan?,
        extraRecords: [String: GlowPlanOccurrenceRecord] = [:],
        candidate: GlowPlan,
        preferences: GlowPlanPreferences,
        today: String,
        now: Date
    ) throws -> Result {
        guard let current else {
            var fresh = candidate
            fresh.records = extraRecords
            return Result(plan: fresh, summary: [], isMaterial: false)
        }

        let sameMode = current.mode == candidate.mode
        var merged = candidate
        merged.revision = current.revision + 1
        // A regenerated personalised plan keeps its Day 1; an upgrade from the starter starts today.
        merged.startDate = sameMode ? current.startDate : candidate.startDate
        merged.records = current.records.merging(extraRecords) { lhs, rhs in lhs.updatedAt >= rhs.updatedAt ? lhs : rhs }
        merged.createdAt = sameMode ? current.createdAt : now
        merged.updatedAt = now

        let completedIDs = Set(merged.records.values.filter { $0.status == .completed }.map(\.actionID))
        for index in merged.actions.indices {
            guard let previous = current.action(merged.actions[index].id) else { continue }
            merged.actions[index].removedByUser = previous.removedByUser
            merged.actions[index].confirmedAppointmentDate = previous.confirmedAppointmentDate
            merged.actions[index].bookingPending = previous.bookingPending
            if previous.userEdited {
                merged.actions[index].userEdited = true
                merged.actions[index].alreadyHandled = previous.alreadyHandled
                merged.actions[index].scheduledDate = previous.scheduledDate
            } else if completedIDs.contains(previous.id) {
                merged.actions[index].scheduledDate = previous.scheduledDate
            }
        }

        if sameMode {
            // Keep anything with real progress the new candidate dropped (an attended appointment,
            // a project half done) so history and active bookings never disappear.
            for previous in current.actions where merged.action(previous.id) == nil {
                let hasProgress = completedIDs.contains(previous.id) || previous.confirmedAppointmentDate != nil
                if hasProgress { merged.actions.append(previous) }
            }
        }

        let before = Set(current.activeActions.compactMap { GlowPlanCatalogue.template($0.templateID)?.projectID })
        let after = Set(merged.activeActions.compactMap { GlowPlanCatalogue.template($0.templateID)?.projectID })
        let added = after.subtracting(before).compactMap { GlowPlanCatalogue.project($0)?.title }.sorted()
        let removed = before.subtracting(after).compactMap { GlowPlanCatalogue.project($0)?.title }.sorted()

        var summary = added.map { "Added: \($0)" } + removed.map { "Removed: \($0)" }
        if !sameMode {
            let kept = Set(current.activeActions.map(\.id)).intersection(merged.activeActions.map(\.id))
            if !kept.isEmpty {
                summary.append("Kept \(kept.count) shared habit\(kept.count == 1 ? "" : "s") and their progress")
            }
        }

        let calendar = GlowPlanDates.calendar(timezoneID: merged.timezoneID)
        GlowPlanScheduler.schedule(
            &merged.actions,
            records: merged.records,
            startDate: merged.startDate,
            notBefore: today,
            preferences: preferences,
            calendar: calendar
        )
        try GlowPlanValidator.validate(merged, preferences: preferences)
        return Result(plan: merged, summary: summary, isMaterial: !added.isEmpty || !removed.isEmpty)
    }

    /// Two devices: keep the newer plan's actions (so deletions hold) and every recorded completion.
    static func reconcile(local: GlowPlan, remote: GlowPlan) -> GlowPlan {
        let newer = (remote.revision, remote.updatedAt) > (local.revision, local.updatedAt) ? remote : local
        var result = newer
        let mergedRecords = local.records.merging(remote.records) { lhs, rhs in lhs.updatedAt >= rhs.updatedAt ? lhs : rhs }
        result.records = mergedRecords
        result.revision = max(local.revision, remote.revision)
        if mergedRecords != newer.records {
            result.revision += 1
            result.updatedAt = max(local.updatedAt, remote.updatedAt).addingTimeInterval(0.001)
        }
        return result
    }
}

// MARK: - Cloud

protocol GlowPlanCloudSyncing: Sendable {
    func push(plan: GlowPlan, preferences: GlowPlanPreferences, userID: String) async throws
    func fetch(userID: String) async throws -> (plan: GlowPlan, preferences: GlowPlanPreferences)?
}

enum GlowPlanCloudSyncError: Error, Equatable {
    case staleRevision
}

struct GlowPlanCloudSyncer: GlowPlanCloudSyncing {
    func push(plan: GlowPlan, preferences: GlowPlanPreferences, userID: String) async throws {
        #if canImport(FirebaseFirestore)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let payload: [String: Any] = [
            "userId": userID,
            "ownerUid": userID,
            "revision": plan.revision,
            "mode": plan.mode.rawValue,
            "schemaVersion": GlowPlanPersistedState.schemaVersion,
            "planJson": String(decoding: try encoder.encode(plan), as: UTF8.self),
            "preferencesJson": String(decoding: try encoder.encode(preferences), as: UTF8.self),
            "clientUpdatedAt": Timestamp(date: plan.updatedAt),
            "updatedAt": FieldValue.serverTimestamp()
        ]
        let reference = Self.reference(userID)
        let result: Any? = try await withCheckedThrowingContinuation { continuation in
            Firestore.firestore().runTransaction({ transaction, errorPointer -> Any? in
                do {
                    let snapshot = try transaction.getDocument(reference)
                    if let data = snapshot.data() {
                        let remoteRevision = (data["revision"] as? NSNumber)?.intValue ?? -1
                        let remoteDate = (data["clientUpdatedAt"] as? Timestamp)?.dateValue() ?? .distantPast
                        if remoteRevision > plan.revision || (remoteRevision == plan.revision && remoteDate > plan.updatedAt) {
                            return ["status": "stale"]
                        }
                    }
                    transaction.setData(payload, forDocument: reference, merge: false)
                    return ["status": "written"]
                } catch {
                    errorPointer?.pointee = error as NSError
                    return nil
                }
            }, completion: { result, error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: result)
                }
            })
        }
        if (result as? [String: String])?["status"] == "stale" {
            throw GlowPlanCloudSyncError.staleRevision
        }
        #endif
    }

    func fetch(userID: String) async throws -> (plan: GlowPlan, preferences: GlowPlanPreferences)? {
        #if canImport(FirebaseFirestore)
        let snapshot = try await Self.reference(userID).getDocument()
        guard let data = snapshot.data(),
              let planJson = data["planJson"] as? String,
              let preferencesJson = data["preferencesJson"] as? String else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        var plan = try decoder.decode(GlowPlan.self, from: Data(planJson.utf8))
        guard plan.ownerID == userID else { return nil }
        // planJson dates are whole seconds; the push's stale check uses this full-precision copy,
        // so reconcile must too or a same-second edit is "stale" forever.
        if let exact = data["clientUpdatedAt"] as? Timestamp { plan.updatedAt = exact.dateValue() }
        let preferences = try decoder.decode(GlowPlanPreferences.self, from: Data(preferencesJson.utf8))
        return (plan, preferences)
        #else
        return nil
        #endif
    }

    #if canImport(FirebaseFirestore)
    private static func reference(_ userID: String) -> DocumentReference {
        Firestore.firestore()
            .collection("Routines").document(userID)
            .collection("glowPlan").document("current")
    }
    #endif
}

// MARK: - Analytics

/// Only kinds, categories, counts and states. Never photos, measurements or facial descriptions.
@MainActor
enum GlowPlanAnalytics {
    static func track(_ event: String, _ parameters: [String: Any] = [:]) {
        AnalyticsManager.logRaw("glow_plan_\(event)", parameters: parameters.merging(["app_area": "glow_plan"]) { lhs, _ in lhs })
    }
}

// MARK: - Store

@MainActor
final class GlowPlanStore: ObservableObject {
    @Published private(set) var state: GlowPlanPersistedState
    @Published private(set) var entitlement: GlowPlanEntitlement = .gated
    @Published private(set) var isSignedIn = false
    @Published private(set) var isCheckingScan = false
    /// Bumps on every change so views re-evaluate dated occurrences.
    @Published private(set) var tick = 0
    /// Set when a push to the account fails for a reason other than a newer remote copy.
    /// Local progress is already saved; the Today page offers a retry.
    @Published private(set) var hasSyncProblem = false

    private let defaults: UserDefaults
    private let cloud: any GlowPlanCloudSyncing
    private let clock: () -> Date
    private let timezone: () -> TimeZone
    private var namespace: String
    private var userID: String?
    private var hasConfigured = false

    static let valueCardSnooze: TimeInterval = 14 * 24 * 60 * 60

    init(
        defaults: UserDefaults = .standard,
        cloud: any GlowPlanCloudSyncing = GlowPlanCloudSyncer(),
        clock: @escaping () -> Date = Date.init,
        timezone: @escaping () -> TimeZone = { .current }
    ) {
        self.defaults = defaults
        self.cloud = cloud
        self.clock = clock
        self.timezone = timezone
        namespace = "guest"
        state = Self.load(defaults: defaults, namespace: "guest")
    }

    // MARK: Derived

    var plan: GlowPlan? { state.plan }
    var preferences: GlowPlanPreferences { state.preferences }

    var scanStatus: GlowPlanScanStatus { state.lastAssessment?.status ?? .none }

    var renderState: GlowPlanRenderState {
        if isCheckingScan, state.lastAssessment == nil { return .checking }
        return GlowPlanAccess.resolve(
            isSignedIn: isSignedIn,
            entitlement: entitlement,
            scanStatus: scanStatus,
            generationStatus: state.generationStatus,
            planMode: state.plan?.mode
        )
    }

    var calendar: Calendar {
        GlowPlanDates.calendar(timezoneID: state.plan?.timezoneID ?? timezone().identifier)
    }

    var todayKey: String { GlowPlanDates.key(for: clock(), calendar: calendar) }

    func occurrences(on date: String) -> [GlowPlanOccurrence] {
        guard let plan = state.plan else { return [] }
        return GlowPlanCalendar.occurrences(in: plan, on: date, today: todayKey)
    }

    var needsReschedule: [GlowPlanAction] {
        guard let plan = state.plan else { return [] }
        return GlowPlanCalendar.needsReschedule(in: plan, today: todayKey)
    }

    var shouldShowValueCard: Bool {
        guard renderState.primaryCTA == .startScan || renderState.primaryCTA == .unlockPlan else { return false }
        guard let dismissed = state.valueCardDismissedAt else { return true }
        return clock().timeIntervalSince(dismissed) > Self.valueCardSnooze
    }

    var shouldShowIntakeCard: Bool {
        guard state.plan?.mode == .personalised, !state.preferences.completedIntake else { return false }
        guard let dismissed = state.intakeCardDismissedAt else { return true }
        return clock().timeIntervalSince(dismissed) > 3 * 24 * 60 * 60
    }

    /// One real recommendation from this user's findings, for gated users. Nil when none exists.
    func preview() -> (action: GlowPlanAction, template: GlowPlanTemplate, projectCount: Int)? {
        guard entitlement == .gated, let assessment = state.lastAssessment, assessment.status != .unusable else { return nil }
        let input = GlowPlanInput(
            ownerID: userID ?? "guest", mode: .personalised, preferences: state.preferences,
            assessment: assessment, startDate: todayKey, timezoneID: timezone().identifier, now: clock()
        )
        let selection = GlowPlanSelector.personalised(input)
        let projectCount = Set(selection.actions.compactMap { GlowPlanCatalogue.template($0.templateID)?.projectID }).count
        guard let action = selection.actions.first(where: { $0.basis == .scanAndPreference }),
              let template = GlowPlanCatalogue.template(action.templateID) else { return nil }
        return (action, template, projectCount)
    }

    // MARK: Configuration

    func configure(userID rawUserID: String?, isEntitled: Bool, onboardingGoals: [AnalysisGoal]) {
        let nextUserID = rawUserID?.trimmingCharacters(in: .whitespacesAndNewlines).glowPlanNilIfEmpty
        let nextNamespace = nextUserID ?? "guest"
        isSignedIn = nextUserID != nil
        entitlement = isEntitled ? .granted : .gated

        if !hasConfigured || nextNamespace != namespace {
            let previousNamespace = namespace
            let previousState = state
            namespace = nextNamespace
            userID = nextUserID
            state = Self.load(defaults: defaults, namespace: nextNamespace)

            // Guest progress moves into the account the first time it signs in on this device.
            if previousNamespace == "guest", nextNamespace != "guest", state.plan == nil, previousState.plan != nil {
                state = previousState
                if var plan = state.plan {
                    plan.ownerID = nextNamespace
                    state.plan = plan
                }
                Self.clear(defaults: defaults, namespace: "guest")
            }
            hasConfigured = true
            if nextUserID != nil { Task { await pullRemote() } }
        }

        let goalIDs = Set(onboardingGoals.compactMap(Self.goalID))
        if state.preferences.onboardingGoalIDs != goalIDs {
            state.preferences.onboardingGoalIDs = goalIDs
        }
        reconcile(reason: .configuration)
    }

    private static func goalID(_ goal: AnalysisGoal) -> String? {
        switch goal {
        case .hair: "hair"
        case .eyes: "eyes"
        case .jawline: "jawline"
        case .overallAttractiveness: "overallAttractiveness"
        case .skin, .symmetry: nil
        }
    }

    func loadLatestScan(repository: ScanResultsRepository = ScanResultsRepository()) async {
        isCheckingScan = true
        let record = await repository.loadLatestPersistedResult()
        isCheckingScan = false
        ingest(record, isFreshScan: false)
    }

    /// Accepts a scan result. Older results arriving late never overwrite a newer one.
    func ingest(_ record: PersistedScanRecord?, isFreshScan: Bool) {
        guard let record, record.isDisplayable else {
            if state.lastAssessment == nil { reconcile(reason: .configuration) }
            return
        }
        let assessment = GlowPlanObservations.assess(record)
        if let current = state.lastAssessment, current.scanVersion != assessment.scanVersion,
           let currentDate = current.scannedAt, let newDate = assessment.scannedAt, newDate < currentDate {
            return
        }
        let isNew = state.lastAssessment?.scanVersion != assessment.scanVersion
        state.lastAssessment = assessment
        if isNew {
            GlowPlanAnalytics.track("scan_assessed", ["scan_status": assessment.status.rawValue, "fresh": isFreshScan])
        }
        reconcile(reason: isFreshScan ? .newScan : .configuration)
    }

    // MARK: Generation

    enum ReconcileReason {
        case configuration
        case newScan
        case preferences
        case retry
    }

    func reconcile(reason: ReconcileReason) {
        let now = clock()
        let today = GlowPlanDates.key(for: now, calendar: GlowPlanDates.calendar(timezoneID: timezone().identifier))
        let assessment = state.lastAssessment
        let wantsPersonal = entitlement == .granted && assessment.map { $0.status == .usable || $0.status == .limited } == true

        if !wantsPersonal {
            if state.plan?.mode == .personalised {
                // Access lapsed or the scan became unusable: keep the personalised plan aside and fall back.
                state.archivedPersonalPlan = state.plan
                state.plan = nil
            }
            if state.generationStatus == .generating || reason == .retry { state.generationStatus = .idle }
            ensureStarter(today: today, now: now)
            persistAndSync()
            return
        }

        let input = GlowPlanInput(
            ownerID: namespace, mode: .personalised, preferences: state.preferences,
            assessment: assessment, startDate: today, timezoneID: timezone().identifier, now: now
        )
        // Idempotent: the same scan version + answers + catalogue never regenerates.
        if state.plan?.mode == .personalised, state.plan?.generationKey == input.generationKey, !state.generationStatus.isFailed {
            return
        }
        if state.proposal?.generationKey == input.generationKey { return }

        let baseRevision = state.plan?.revision
        state.generationStatus = .generating
        do {
            let candidate = try GlowPlanEngine.makePlan(input)
            let current = state.plan?.mode == .personalised ? state.plan : (state.archivedPersonalPlan ?? state.plan)
            let extra = state.plan?.mode == .basic ? state.plan?.records ?? [:] : [:]
            let result = try GlowPlanMerger.merge(
                current: current, extraRecords: extra, candidate: candidate,
                preferences: state.preferences, today: today, now: now
            )

            // A newer plan was accepted while this one was being built: drop the stale result.
            guard state.plan?.revision == baseRevision else { return }

            let isUpgrade = state.plan?.mode != .personalised
            if !isUpgrade, reason == .newScan, result.isMaterial {
                state.proposal = result.plan
                state.proposalSummary = result.summary
                state.generationStatus = .ready
                persistAndSync()
                return
            }

            state.plan = result.plan
            state.archivedPersonalPlan = nil
            state.proposal = nil
            state.proposalSummary = []
            state.generationStatus = .ready
            if isUpgrade {
                state.changeNotice = GlowPlanChangeNotice(
                    title: "Your plan is now built from your scan",
                    lines: result.summary.isEmpty ? ["Projects were chosen from your scan and goals."] : result.summary
                )
            } else if !result.summary.isEmpty {
                state.changeNotice = GlowPlanChangeNotice(title: "Your plan was updated", lines: result.summary)
            }
            GlowPlanAnalytics.track("generated", [
                "mode": "personalised",
                "projects": Set(result.plan.activeActions.compactMap { GlowPlanCatalogue.template($0.templateID)?.projectID }).count,
                "scan_linked_actions": result.plan.activeActions.filter { $0.basis == .scanAndPreference }.count,
                "scan_status": assessment?.status.rawValue ?? "none",
                "reason": String(describing: reason)
            ])
        } catch {
            let code = (error as? GlowPlanValidationError)?.code ?? "unknown"
            state.generationStatus = .failed(code)
            GlowPlanAnalytics.track("generation_failed", ["code": code])
            ensureStarter(today: today, now: now)
        }
        persistAndSync()
    }

    private func ensureStarter(today: String, now: Date) {
        let input = GlowPlanInput(
            ownerID: namespace, mode: .basic, preferences: state.preferences,
            assessment: nil, startDate: today, timezoneID: timezone().identifier, now: now
        )
        if state.plan?.mode == .basic, state.plan?.generationKey == input.generationKey { return }
        guard state.plan == nil || state.plan?.mode == .basic else { return }
        do {
            let candidate = try GlowPlanEngine.makePlan(input)
            let personalRecords = state.archivedPersonalPlan?.records ?? [:]
            let result = try GlowPlanMerger.merge(
                current: state.plan, extraRecords: personalRecords, candidate: candidate,
                preferences: state.preferences, today: today, now: now
            )
            state.plan = result.plan
        } catch {
            state.generationStatus = .failed((error as? GlowPlanValidationError)?.code ?? "starter")
        }
    }

    func retryGeneration() {
        state.generationStatus = .idle
        reconcile(reason: .retry)
    }

    /// `markIntakeComplete` is false for quick edits from plan settings, so the
    /// fuller glow-up questions are still offered later.
    func savePreferences(_ preferences: GlowPlanPreferences, markIntakeComplete: Bool = true) {
        var updated = preferences
        updated.completedIntake = markIntakeComplete || state.preferences.completedIntake
        updated.onboardingGoalIDs = state.preferences.onboardingGoalIDs
        state.preferences = updated
        GlowPlanAnalytics.track("intake_completed", [
            "priorities": updated.priorities.count,
            "capacity": updated.capacity.rawValue
        ])
        reconcile(reason: .preferences)
        if let plan = state.plan, plan.mode == .personalised, plan.action("review.setup") != nil {
            let date = plan.action("review.setup")?.scheduledDate ?? todayKey
            setRecord(actionID: "review.setup", date: date, status: .completed, decision: .done)
            persistAndSync()
        }
    }

    func acceptProposal() {
        guard let proposal = state.proposal else { return }
        var accepted = proposal
        if let current = state.plan {
            accepted = GlowPlanMerger.reconcile(local: current, remote: proposal)
            accepted.actions = proposal.actions
        }
        state.plan = accepted
        state.changeNotice = GlowPlanChangeNotice(title: "Your plan was updated from your new scan", lines: state.proposalSummary)
        state.proposal = nil
        state.proposalSummary = []
        GlowPlanAnalytics.track("proposal_resolved", ["accepted": true])
        persistAndSync()
    }

    func declineProposal() {
        state.proposal = nil
        state.proposalSummary = []
        // Remember the declined key so the same scan doesn't propose again.
        if var plan = state.plan, let assessment = state.lastAssessment {
            let input = GlowPlanInput(
                ownerID: namespace, mode: .personalised, preferences: state.preferences,
                assessment: assessment, startDate: plan.startDate, timezoneID: plan.timezoneID, now: clock()
            )
            plan.generationKey = input.generationKey
            state.plan = plan
        }
        GlowPlanAnalytics.track("proposal_resolved", ["accepted": false])
        persistAndSync()
    }

    // MARK: Task actions

    func complete(_ occurrence: GlowPlanOccurrence, decision: GlowPlanDecision? = nil) {
        guard let action = state.plan?.action(occurrence.actionID) else { return }
        let date = occurrence.overdueSince ?? occurrence.localDate
        let wasCompleted = state.plan?.records["\(occurrence.actionID)@\(date)"]?.status == .completed
        setRecord(actionID: occurrence.actionID, date: date, status: .completed, decision: decision)
        // A real tick locks today's streak day; re-saving an already-done step is not a new action.
        if !wasCompleted {
            NotificationCenter.default.post(name: .aiscendActionCompleted, object: nil)
        }
        if decision == .pending, let index = state.plan?.actions.firstIndex(where: { $0.id == action.id }) {
            state.plan?.actions[index].bookingPending = true
        }
        if decision != nil { rescheduleOpenSteps() }

        let template = GlowPlanCatalogue.template(action.templateID)
        GlowPlanAnalytics.track("task_completed", [
            "kind": template?.kind.rawValue ?? "unknown",
            "category": template?.category.rawValue ?? "unknown",
            "basis": action.basis.rawValue,
            "mode": state.plan?.mode.rawValue ?? "none",
            "has_decision": decision != nil
        ])
        if state.plan?.mode == .basic, !state.loggedStarterActivation {
            state.loggedStarterActivation = true
            GlowPlanAnalytics.track("starter_activated")
        }
        if state.plan?.mode == .personalised, action.basis != .general, !state.loggedFirstPersonalTask {
            state.loggedFirstPersonalTask = true
            GlowPlanAnalytics.track("first_personal_task_completed", ["category": template?.category.rawValue ?? "unknown"])
        }
        persistAndSync()
    }

    func reopen(_ occurrence: GlowPlanOccurrence) {
        state.plan?.records.removeValue(forKey: occurrence.id)
        state.plan?.revision += 1
        rescheduleOpenSteps()
        persistAndSync()
    }

    func skip(_ occurrence: GlowPlanOccurrence) {
        setRecord(actionID: occurrence.actionID, date: occurrence.overdueSince ?? occurrence.localDate, status: .skipped, decision: nil)
        persistAndSync()
    }

    /// Later today for daily habits; a one-off moves to tomorrow instead.
    func snooze(_ occurrence: GlowPlanOccurrence) {
        guard let action = state.plan?.action(occurrence.actionID) else { return }
        if action.recurrence.isOneOff {
            reschedule(actionID: action.id, to: GlowPlanDates.adding(1, to: todayKey, calendar: calendar))
            return
        }
        let until = calendar.date(byAdding: .hour, value: 3, to: clock()) ?? clock()
        setRecord(actionID: occurrence.actionID, date: occurrence.localDate, status: .snoozed, decision: nil, snoozedUntil: until)
        persistAndSync()
    }

    func reschedule(actionID: String, to date: String) {
        guard var plan = state.plan, let index = plan.actions.firstIndex(where: { $0.id == actionID }) else { return }
        if let template = GlowPlanCatalogue.template(plan.actions[index].templateID), template.needsConfirmedDate {
            _ = confirmAppointment(actionID: actionID, date: date)
            return
        }
        plan.actions[index].scheduledDate = date
        plan.actions[index].userEdited = true
        state.plan = plan
        rescheduleOpenSteps()
        persistAndSync()
    }

    /// Records a real booking date. Refused while prerequisites (like a cleared allergy test) are missing.
    @discardableResult
    func confirmAppointment(actionID: String, date: String) -> Bool {
        guard var plan = state.plan, let index = plan.actions.firstIndex(where: { $0.id == actionID }) else { return false }
        guard GlowPlanCalendar.prerequisiteGate(for: actionID, in: plan) == .ready else { return false }
        plan.actions[index].confirmedAppointmentDate = date
        plan.actions[index].scheduledDate = date
        plan.actions[index].bookingPending = false
        plan.actions[index].userEdited = true
        state.plan = plan
        rescheduleOpenSteps()
        persistAndSync()
        return true
    }

    /// Booking step completed with a date: logs the booking, then dates the appointment it unlocks.
    func recordBooking(_ occurrence: GlowPlanOccurrence, appointmentDate: String?) {
        guard let plan = state.plan else { return }
        if let appointmentDate {
            complete(occurrence, decision: .booked)
            if let appointment = plan.actions.first(where: { $0.prerequisiteActionIDs.contains(occurrence.actionID)
                && GlowPlanCatalogue.template($0.templateID)?.needsConfirmedDate == true }) {
                confirmAppointment(actionID: appointment.id, date: appointmentDate)
            }
        } else {
            complete(occurrence, decision: .pending)
        }
    }

    /// Removing a step cancels everything that depends on it.
    func remove(actionID: String) {
        guard var plan = state.plan, let index = plan.actions.firstIndex(where: { $0.id == actionID }) else { return }
        plan.actions[index].removedByUser = true
        plan.actions[index].userEdited = true
        state.plan = plan
        rescheduleOpenSteps()
        GlowPlanAnalytics.track("task_removed", ["category": GlowPlanCatalogue.template(plan.actions[index].templateID)?.category.rawValue ?? "unknown"])
        persistAndSync()
    }

    func restore(actionID: String) {
        guard var plan = state.plan, let index = plan.actions.firstIndex(where: { $0.id == actionID }) else { return }
        plan.actions[index].removedByUser = false
        state.plan = plan
        rescheduleOpenSteps()
        persistAndSync()
    }

    /// Swaps a step for its easier catalogue alternative, if it has one.
    func replaceWithEasier(actionID: String) {
        guard var plan = state.plan, let index = plan.actions.firstIndex(where: { $0.id == actionID }),
              let alternative = GlowPlanCatalogue.template(plan.actions[index].templateID)?.easierAlternativeID else { return }
        plan.actions[index].removedByUser = true
        plan.actions[index].userEdited = true
        if let existing = plan.actions.firstIndex(where: { $0.id == alternative }) {
            plan.actions[existing].removedByUser = false
            plan.actions[existing].selected = true
        } else {
            var replacement = GlowPlanSelector.make(
                alternative, basis: plan.actions[index].basis == .general ? .general : .preference,
                reason: "The easier alternative you chose instead of “\(GlowPlanCatalogue.template(plan.actions[index].templateID)?.title ?? "")”.",
                prefs: state.preferences, preferences: plan.actions[index].preferenceIDs.isEmpty ? ["user.replacement"] : plan.actions[index].preferenceIDs
            )
            replacement.userEdited = true
            plan.actions.append(replacement)
        }
        state.plan = plan
        rescheduleOpenSteps()
        persistAndSync()
    }

    func setAlreadyHandled(actionID: String, _ handled: Bool) {
        guard var plan = state.plan, let index = plan.actions.firstIndex(where: { $0.id == actionID }) else { return }
        plan.actions[index].alreadyHandled = handled
        plan.actions[index].userEdited = true
        plan.revision += 1
        plan.updatedAt = clock()
        state.plan = plan
        persistAndSync()
    }

    /// Sends any unsynced plan changes again. True when nothing is left to send.
    @discardableResult
    func retrySync() async -> Bool {
        if let pushTask { _ = await pushTask.value }
        pushIfNeeded()
        return await pushTask?.value ?? !hasSyncProblem
    }

    func dismissValueCard() {
        state.valueCardDismissedAt = clock()
        GlowPlanAnalytics.track("value_card_dismissed", ["state": renderState.analyticsName])
        persist()
        touch()
    }

    func dismissIntakeCard() {
        state.intakeCardDismissedAt = clock()
        persist()
        touch()
    }

    func dismissChangeNotice() {
        state.changeNotice = nil
        persist()
        touch()
    }

    func trackCTA(_ cta: GlowPlanCTA, source: String) {
        GlowPlanAnalytics.track("cta_clicked", ["cta": cta.rawValue, "state": renderState.analyticsName, "source": source])
    }

    // MARK: Internals

    private func setRecord(
        actionID: String,
        date: String,
        status: GlowPlanOccurrenceStatus,
        decision: GlowPlanDecision?,
        snoozedUntil: Date? = nil
    ) {
        guard var plan = state.plan else { return }
        let id = "\(actionID)@\(date)"
        let now = clock()
        plan.records[id] = GlowPlanOccurrenceRecord(
            occurrenceID: id,
            actionID: actionID,
            localDate: date,
            status: status,
            completedAt: status == .completed ? now : nil,
            decision: decision,
            snoozedUntil: snoozedUntil,
            userEdited: true,
            updatedAt: now
        )
        plan.revision += 1
        plan.updatedAt = now
        state.plan = plan
    }

    private func rescheduleOpenSteps() {
        guard var plan = state.plan else { return }
        GlowPlanScheduler.schedule(
            &plan.actions,
            records: plan.records,
            startDate: plan.startDate,
            notBefore: todayKey,
            preferences: state.preferences,
            calendar: calendar
        )
        plan.revision += 1
        plan.updatedAt = clock()
        state.plan = plan
    }

    private func touch() {
        tick &+= 1
    }

    private func persistAndSync() {
        state.pendingSync = userID != nil
        persist()
        touch()
        pushIfNeeded()
    }

    private func persist() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(state) else {
            state.generationStatus = .failed("persistence")
            return
        }
        defaults.set(data, forKey: Self.storageKey(namespace))
    }

    /// One push at a time: each Firestore transaction parks a GCD worker while it reads, and
    /// unbounded pushes (stale → pull → two more pushes) filled all 64 and froze the app (0x8BADF00D).
    private var pushTask: Task<Bool, Never>?
    private var pushAgain = false
    static let maxPushRounds = 4

    private func pushIfNeeded() {
        guard pushTask == nil else {
            pushAgain = true
            return
        }
        pushTask = Task {
            var succeeded = await push()
            var rounds = 1
            // Changes made while a push was in flight go out together in the next round.
            // shortcut: a change after the last round waits for the next change, launch or retry.
            while pushAgain, rounds < Self.maxPushRounds {
                pushAgain = false
                succeeded = await push()
                rounds += 1
            }
            pushAgain = false
            pushTask = nil
            return succeeded
        }
    }

    @discardableResult
    private func push() async -> Bool {
        guard let userID, state.pendingSync, let plan = state.plan else { return !hasSyncProblem }
        let preferences = state.preferences
        let revision = plan.revision
        do {
            try await cloud.push(plan: plan, preferences: preferences, userID: userID)
            hasSyncProblem = false
            guard self.userID == userID, state.plan?.revision == revision else { return true }
            state.pendingSync = false
            persist()
            return true
        } catch {
            if (error as? GlowPlanCloudSyncError) == .staleRevision {
                // The account has a newer plan: merge it in, never overwrite it.
                await pullRemote()
                if !state.pendingSync { hasSyncProblem = false }
                return !state.pendingSync
            }
            // Local state stays pending; the next change, launch or retry sends it.
            hasSyncProblem = true
            return false
        }
    }

    private func pullRemote() async {
        guard let userID else { return }
        guard let remote = try? await cloud.fetch(userID: userID), self.userID == userID else {
            pushIfNeeded()
            return
        }
        if let local = state.plan {
            let reconciled = GlowPlanMerger.reconcile(local: local, remote: remote.plan)
            state.plan = reconciled
            state.pendingSync = reconciled != remote.plan
        } else {
            state.plan = remote.plan
            state.pendingSync = false
        }
        if !state.preferences.completedIntake, remote.preferences.completedIntake {
            let goals = state.preferences.onboardingGoalIDs
            state.preferences = remote.preferences
            state.preferences.onboardingGoalIDs = goals
        }
        persist()
        touch()
        reconcile(reason: .configuration)
        pushIfNeeded()
    }

    private static func storageKey(_ namespace: String) -> String {
        "aiscend.glowPlan.v1.\(namespace)"
    }

    private static func load(defaults: UserDefaults, namespace: String) -> GlowPlanPersistedState {
        guard let data = defaults.data(forKey: storageKey(namespace)) else { return .empty }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode(GlowPlanPersistedState.self, from: data)) ?? .empty
    }

    private static func clear(defaults: UserDefaults, namespace: String) {
        defaults.removeObject(forKey: storageKey(namespace))
    }
}

private extension String {
    var glowPlanNilIfEmpty: String? { isEmpty ? nil : self }
}

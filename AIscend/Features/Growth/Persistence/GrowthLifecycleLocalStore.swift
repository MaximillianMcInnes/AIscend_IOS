//
//  GrowthLifecycleLocalStore.swift
//  AIscend
//

import Foundation

private struct GrowthLifecycleLocalState: Codable {
    static let schemaVersion = 2

    var habitPlansByUser: [String: [GrowthHabitPlan]] = [:]
    var opportunitiesByUser: [String: [GrowthHabitOpportunity]] = [:]
    var automaticityByUser: [String: [HabitAutomaticityCheckIn]] = [:]
    var weeklyReportsByUser: [String: [GrowthWeeklyReportRecord]] = [:]
    var notificationDecisionsByUser: [String: [GrowthNotificationDecisionRecord]] = [:]
    var xpEventsByUser: [String: [GrowthXPEvent]] = [:]
    var recoveryWalletsByUser: [String: GrowthRecoveryTokenWallet] = [:]
    var completionOutboxByUser: [String: [GrowthLocalEvent]] = [:]
    var pendingOnboarding: PendingGrowthOnboardingEnvelope?
    var schemaVersion = GrowthLifecycleLocalState.schemaVersion
}

enum GrowthLifecycleLocalStoreError: Error, Equatable {
    case accountMismatch
    case onboardingAlreadyClaimed
}

/// Protected, account-scoped local durability for the Growth lifecycle. Cloud
/// collections remain authoritative after sync; this store makes relaunch and
/// offline behavior deterministic without allowing cross-account fallback.
actor GrowthLifecycleLocalStore {
    static let shared = GrowthLifecycleLocalStore()

    private let fileURL: URL
    private var cachedState: GrowthLifecycleLocalState?

    init(directoryURL: URL? = nil) {
        let base = directoryURL
            ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
                .appendingPathComponent("AIscend", isDirectory: true)
        fileURL = base.appendingPathComponent("growth-lifecycle-v2.json")
    }

    func habitPlans(userID: String) throws -> [GrowthHabitPlan] {
        try load().habitPlansByUser[userID, default: []].sorted { $0.updatedAt > $1.updatedAt }
    }

    func upsertHabitPlan(_ plan: GrowthHabitPlan) throws {
        try requireOwner(plan.userID)
        var state = try load()
        upsert(plan, in: &state.habitPlansByUser[plan.userID, default: []])
        try persist(state)
    }

    func opportunities(userID: String, limit: Int = 500) throws -> [GrowthHabitOpportunity] {
        let values = try load().opportunitiesByUser[userID, default: []]
            .sorted { ($0.scheduledAt ?? .distantPast) > ($1.scheduledAt ?? .distantPast) }
        return Array(values.prefix(max(limit, 1)))
    }

    func upsertOpportunity(_ opportunity: GrowthHabitOpportunity) throws {
        try requireOwner(opportunity.userID)
        var state = try load()
        upsert(opportunity, in: &state.opportunitiesByUser[opportunity.userID, default: []])
        try persist(state)
    }

    func opportunity(userID: String, id: String) throws -> GrowthHabitOpportunity? {
        try load().opportunitiesByUser[userID, default: []].first { $0.id == id }
    }

    @discardableResult
    func completeOpportunity(
        userID: String,
        id: String,
        completion: GrowthActionCompletion
    ) throws -> GrowthHabitOpportunity? {
        var state = try load()
        guard var opportunity = state.opportunitiesByUser[userID, default: []].first(where: { $0.id == id }) else {
            return nil
        }
        if opportunity.status != .completed {
            opportunity.status = .completed
            opportunity.startedAt = opportunity.startedAt ?? completion.timestamp
            opportunity.completedAt = completion.timestamp
            opportunity.completionMode = completion.completionMode
            opportunity.initiatedUnprompted = completion.initiatedUnprompted
            opportunity.failureReason = nil
            upsert(opportunity, in: &state.opportunitiesByUser[userID, default: []])
            try persist(state)
        }
        return opportunity
    }

    func automaticityCheckIns(userID: String, limit: Int = 100) throws -> [HabitAutomaticityCheckIn] {
        let values = try load().automaticityByUser[userID, default: []].sorted { $0.recordedAt > $1.recordedAt }
        return Array(values.prefix(max(limit, 1)))
    }

    func appendAutomaticityCheckIn(_ checkIn: HabitAutomaticityCheckIn) throws {
        try requireOwner(checkIn.userID)
        var state = try load()
        upsert(checkIn, in: &state.automaticityByUser[checkIn.userID, default: []])
        try persist(state)
    }

    func weeklyReports(userID: String, limit: Int = 52) throws -> [GrowthWeeklyReportRecord] {
        let values = try load().weeklyReportsByUser[userID, default: []].sorted { $0.generatedAt > $1.generatedAt }
        return Array(values.prefix(max(limit, 1)))
    }

    func upsertWeeklyReport(_ record: GrowthWeeklyReportRecord) throws {
        try requireOwner(record.userID)
        var state = try load()
        upsert(record, in: &state.weeklyReportsByUser[record.userID, default: []])
        try persist(state)
    }

    func appendNotificationDecision(_ record: GrowthNotificationDecisionRecord) throws {
        try requireOwner(record.userID)
        var state = try load()
        upsert(record, in: &state.notificationDecisionsByUser[record.userID, default: []])
        state.notificationDecisionsByUser[record.userID] = Array(
            state.notificationDecisionsByUser[record.userID, default: []]
                .sorted { $0.decidedAt > $1.decidedAt }
                .prefix(1_000)
        )
        try persist(state)
    }

    func notificationDecisions(userID: String, limit: Int = 200) throws -> [GrowthNotificationDecisionRecord] {
        let values = try load().notificationDecisionsByUser[userID, default: []].sorted { $0.decidedAt > $1.decidedAt }
        return Array(values.prefix(max(limit, 1)))
    }

    func upsertXPEvent(_ event: GrowthXPEvent) throws {
        try requireOwner(event.userID)
        var state = try load()
        upsert(event, in: &state.xpEventsByUser[event.userID, default: []])
        try persist(state)
    }

    func xpEvents(userID: String, limit: Int = 500) throws -> [GrowthXPEvent] {
        let values = try load().xpEventsByUser[userID, default: []].sorted { $0.occurredAt > $1.occurredAt }
        return Array(values.prefix(max(limit, 1)))
    }

    func recoveryWallet(userID: String) throws -> GrowthRecoveryTokenWallet {
        try load().recoveryWalletsByUser[userID] ?? GrowthRecoveryTokenWallet(userID: userID)
    }

    @discardableResult
    func spendRecoveryToken(userID: String, opportunityID: String, dateKey: String) throws -> Bool {
        var state = try load()
        var wallet = state.recoveryWalletsByUser[userID] ?? GrowthRecoveryTokenWallet(userID: userID)
        let spent = wallet.spend(opportunityID: opportunityID, dateKey: dateKey)
        guard spent else { return false }
        state.recoveryWalletsByUser[userID] = wallet
        try persist(state)
        return true
    }

    func completionEvent(userID: String, idempotencyKey: String) throws -> GrowthLocalEvent? {
        try load().completionOutboxByUser[userID, default: []].first { $0.idempotencyKey == idempotencyKey }
    }

    func completionOutbox(userID: String, includeSynced: Bool = false) throws -> [GrowthLocalEvent] {
        try load().completionOutboxByUser[userID, default: []]
            .filter { includeSynced || $0.stage != .synced }
            .sorted { $0.createdAt < $1.createdAt }
    }

    func upsertCompletionEvent(_ event: GrowthLocalEvent) throws {
        try requireOwner(event.userID)
        var state = try load()
        upsert(event, in: &state.completionOutboxByUser[event.userID, default: []])
        state.completionOutboxByUser[event.userID] = Array(
            state.completionOutboxByUser[event.userID, default: []]
                .sorted { $0.createdAt > $1.createdAt }
                .prefix(500)
        )
        try persist(state)
    }

    func pendingOnboardingEnvelope() throws -> PendingGrowthOnboardingEnvelope? {
        try load().pendingOnboarding
    }

    func savePendingOnboardingEnvelope(_ envelope: PendingGrowthOnboardingEnvelope) throws {
        var state = try load()
        state.pendingOnboarding = envelope
        try persist(state)
    }

    /// Claim is intentionally explicit. Call only after the signed-in user has
    /// accepted the attach-progress prompt.
    func claimPendingOnboarding(for userID: String) throws -> PendingGrowthOnboardingEnvelope? {
        var state = try load()
        guard var envelope = state.pendingOnboarding else { return nil }
        if let claimed = envelope.claimedUserID, claimed != userID {
            throw GrowthLifecycleLocalStoreError.onboardingAlreadyClaimed
        }
        envelope.claimedUserID = userID
        state.pendingOnboarding = envelope
        try persist(state)
        return envelope
    }

    func discardPendingOnboarding() throws {
        var state = try load()
        state.pendingOnboarding = nil
        try persist(state)
    }

    private func requireOwner(_ userID: String) throws {
        guard !userID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw GrowthLifecycleLocalStoreError.accountMismatch
        }
    }

    private func upsert<Value: Identifiable>(_ value: Value, in values: inout [Value]) where Value.ID: Equatable {
        values.removeAll { $0.id == value.id }
        values.append(value)
    }

    private func load() throws -> GrowthLifecycleLocalState {
        if let cachedState { return cachedState }
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            let state = GrowthLifecycleLocalState()
            cachedState = state
            return state
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let state = try decoder.decode(GrowthLifecycleLocalState.self, from: Data(contentsOf: fileURL))
        cachedState = state
        return state
    }

    private func persist(_ state: GrowthLifecycleLocalState) throws {
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(state).write(to: fileURL, options: [.atomic, .completeFileProtection])
        cachedState = state
    }
}

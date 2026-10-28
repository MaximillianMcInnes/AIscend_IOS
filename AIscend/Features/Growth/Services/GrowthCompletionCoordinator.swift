//
//  GrowthCompletionCoordinator.swift
//  AIscend
//

import Foundation

struct GrowthCompletionRequest: Hashable, Sendable {
    var userID: String
    var action: GrowthAction
    var planID: String?
    var plannedOpportunityID: String?
    var timeZoneIdentifier: String
    var timestamp: Date
    var mode: GrowthActionCompletionMode
    var initiatedFromPushNotification: Bool
    var initiatedUnprompted: Bool
    var appOpenedAt: Date?
    var sourceSurface: String
    var outcomeMetadata: [String: String]
    var xpGained: Int?

    var dateKey: String {
        GrowthCalendar(timeZoneIdentifier: timeZoneIdentifier).dateKey(for: timestamp)
    }

    var idempotencyKey: String {
        plannedOpportunityID ?? "\(dateKey)|\(action.id)"
    }

    func completion() -> GrowthActionCompletion {
        var metadata = outcomeMetadata
        metadata["source"] = sourceSurface
        metadata["plannedOpportunityID"] = plannedOpportunityID
        return GrowthActionCompletion(
            id: idempotencyKey,
            actionID: action.id,
            userID: userID,
            planID: planID,
            dateKey: dateKey,
            timeZoneIdentifier: GrowthCalendar.validatedTimeZoneIdentifier(timeZoneIdentifier),
            timestamp: timestamp,
            completionMode: mode,
            initiatedFromPushNotification: initiatedFromPushNotification,
            initiatedUnprompted: initiatedUnprompted,
            timeFromAppOpenSeconds: appOpenedAt.map { max(timestamp.timeIntervalSince($0), 0) },
            xpGained: max(xpGained ?? action.xpReward, 0),
            outcomeMetadata: metadata
        )
    }
}

enum GrowthLocalEventStage: String, Codable, Hashable, Sendable {
    case queued
    case projected
    case synced
}

struct GrowthLocalEvent: Codable, Hashable, Identifiable, Sendable {
    static let schemaVersion = 2

    let id: String
    var idempotencyKey: String
    var userID: String
    var completion: GrowthActionCompletion
    var action: GrowthAction
    var plannedOpportunityID: String?
    var sourceSurface: String
    var stage: GrowthLocalEventStage
    var projectionXP: Int?
    var cloudTotalXP: Int?
    var lastErrorCode: String?
    var createdAt: Date
    var updatedAt: Date
    var schemaVersion: Int
}

struct GrowthCompletionOutcome: Hashable, Sendable {
    let completion: GrowthActionCompletion
    let didProjectLocally: Bool
    let didSyncToCloud: Bool
    let wasDuplicate: Bool
    let projectedXP: Int
    let canonicalTotalXP: Int?
}

actor GrowthCompletionCoordinator {
    static let shared = GrowthCompletionCoordinator()

    private let localStore: GrowthLifecycleLocalStore
    private var inFlight = Set<String>()

    init(localStore: GrowthLifecycleLocalStore = .shared) {
        self.localStore = localStore
    }

    /// The sole public completion authority. It persists an outbox record
    /// before the UI projection, then syncs the same idempotent completion.
    func complete(
        _ request: GrowthCompletionRequest,
        service: GrowthSystemService,
        projectLocal: @MainActor @Sendable (GrowthActionCompletion) async throws -> Int
    ) async throws -> GrowthCompletionOutcome {
        let key = request.idempotencyKey
        if let existing = try await localStore.completionEvent(userID: request.userID, idempotencyKey: key) {
            if existing.stage == .synced || existing.stage == .projected || inFlight.contains(key) {
                return outcome(for: existing, duplicate: true)
            }
        }

        var completion = request.completion()
        var event = GrowthLocalEvent(
            id: key,
            idempotencyKey: key,
            userID: request.userID,
            completion: completion,
            action: request.action,
            plannedOpportunityID: request.plannedOpportunityID,
            sourceSurface: request.sourceSurface,
            stage: .queued,
            projectionXP: nil,
            cloudTotalXP: nil,
            lastErrorCode: nil,
            createdAt: request.timestamp,
            updatedAt: request.timestamp,
            schemaVersion: GrowthLocalEvent.schemaVersion
        )
        try await localStore.upsertCompletionEvent(event)
        inFlight.insert(key)
        defer { inFlight.remove(key) }

        let projectedXP = try await projectLocal(completion)
        completion.xpGained = max(projectedXP, 0)
        event.completion = completion
        event.stage = .projected
        event.projectionXP = max(projectedXP, 0)
        event.updatedAt = .now
        try await localStore.upsertCompletionEvent(event)
        await MainActor.run {
            NotificationCenter.default.post(name: .aiscendActionCompleted, object: nil)
        }
        if request.action.isMeaningfulGrowthAction {
            await MainActor.run {
                RetentionAnalyticsManager.shared.recordMeaningfulAction(
                    category: request.action.domain.rawValue,
                    usedMinimumRoutine: request.mode == .minimum
                )
            }
        }
        try await localStore.upsertXPEvent(
            GrowthXPEvent(
                id: key,
                userID: request.userID,
                completionID: completion.id,
                amount: completion.xpGained,
                source: request.sourceSurface,
                dateKey: completion.dateKey,
                timeZoneIdentifier: completion.timeZoneIdentifier,
                occurredAt: completion.timestamp,
                confirmedAt: nil,
                schemaVersion: GrowthXPEvent.schemaVersion
            )
        )

        do {
            let result = try await service.recordCompletion(completion, action: request.action)
            if let opportunityID = request.plannedOpportunityID,
               let opportunity = try await localStore.completeOpportunity(
                    userID: request.userID,
                    id: opportunityID,
                    completion: completion
               ) {
                try await service.saveOpportunity(opportunity)
            }
            event.stage = .synced
            event.cloudTotalXP = result.totalXP
            event.lastErrorCode = nil
            event.updatedAt = .now
            try await localStore.upsertCompletionEvent(event)
            let xpEvent = GrowthXPEvent(
                id: key,
                userID: request.userID,
                completionID: completion.id,
                amount: completion.xpGained,
                source: request.sourceSurface,
                dateKey: completion.dateKey,
                timeZoneIdentifier: completion.timeZoneIdentifier,
                occurredAt: completion.timestamp,
                confirmedAt: .now,
                schemaVersion: GrowthXPEvent.schemaVersion
            )
            try await localStore.upsertXPEvent(xpEvent)
            return outcome(for: event, duplicate: !result.didCreate)
        } catch {
            event.lastErrorCode = String(describing: type(of: error))
            event.updatedAt = .now
            try? await localStore.upsertCompletionEvent(event)
            return outcome(for: event, duplicate: false)
        }
    }

    /// Replays cloud writes only. Local projection is never repeated after its
    /// durable stage transition, preventing duplicate XP and streak mutations.
    @discardableResult
    func reconcileOutbox(userID: String, service: GrowthSystemService) async -> Int {
        guard let pending = try? await localStore.completionOutbox(userID: userID) else { return 0 }
        var synced = 0
        for var event in pending where event.stage == .projected {
            do {
                let result = try await service.recordCompletion(event.completion, action: event.action)
                if let opportunityID = event.plannedOpportunityID,
                   let opportunity = try await localStore.completeOpportunity(
                        userID: userID,
                        id: opportunityID,
                        completion: event.completion
                   ) {
                    try await service.saveOpportunity(opportunity)
                }
                event.stage = .synced
                event.cloudTotalXP = result.totalXP
                event.lastErrorCode = nil
                event.updatedAt = .now
                try await localStore.upsertCompletionEvent(event)
                var xpEvent = GrowthXPEvent(
                    id: event.idempotencyKey,
                    userID: userID,
                    completionID: event.completion.id,
                    amount: event.completion.xpGained,
                    source: event.sourceSurface,
                    dateKey: event.completion.dateKey,
                    timeZoneIdentifier: event.completion.timeZoneIdentifier,
                    occurredAt: event.completion.timestamp,
                    confirmedAt: .now,
                    schemaVersion: GrowthXPEvent.schemaVersion
                )
                xpEvent.confirmedAt = .now
                try await localStore.upsertXPEvent(xpEvent)
                synced += 1
            } catch {
                event.lastErrorCode = String(describing: type(of: error))
                event.updatedAt = .now
                try? await localStore.upsertCompletionEvent(event)
            }
        }
        return synced
    }

    private func outcome(for event: GrowthLocalEvent, duplicate: Bool) -> GrowthCompletionOutcome {
        GrowthCompletionOutcome(
            completion: event.completion,
            didProjectLocally: event.stage != .queued,
            didSyncToCloud: event.stage == .synced,
            wasDuplicate: duplicate,
            projectedXP: event.projectionXP ?? 0,
            canonicalTotalXP: event.cloudTotalXP
        )
    }
}

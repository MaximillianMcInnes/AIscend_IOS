//
//  GrowthSystemService.swift
//  AIscend
//

import Foundation
import OSLog

@MainActor
enum GrowthSystemDiagnostics {
    private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "uk.co.aiscend.AIscend",
        category: "GrowthSystem"
    )

    static func profileBootstrap(result: GrowthProfileBootstrapResult, userID: String) {
        logger.info("profile_bootstrap result=\(String(describing: result), privacy: .public) user=\(userID, privacy: .private(mask: .hash))")
        AnalyticsManager.logRaw(
            "growth_profile_bootstrapped",
            parameters: ["result": String(describing: result), "app_area": "growth_system"]
        )
    }

    static func planGenerationStarted(_ plan: DailyGrowthPlan, actionCount: Int) {
        logger.info("plan_generation_started date=\(plan.dateKey, privacy: .public) actions=\(actionCount)")
        AnalyticsManager.logRaw(
            "growth_plan_generation_started",
            parameters: [
                "date_key": plan.dateKey,
                "action_count": actionCount,
                "generation_version": plan.generationVersion,
                "app_area": "growth_system"
            ]
        )
    }

    static func planGenerationCompleted(_ plan: DailyGrowthPlan, actionCount: Int) {
        logger.info("plan_generation_completed date=\(plan.dateKey, privacy: .public) actions=\(actionCount)")
        AnalyticsManager.logRaw(
            "growth_plan_generated",
            parameters: [
                "date_key": plan.dateKey,
                "action_count": actionCount,
                "core_action_count": plan.coreActionIDs.count,
                "plan_mode": plan.mode.rawValue,
                "generation_version": plan.generationVersion,
                "app_area": "growth_system"
            ]
        )
    }

    static func planGenerationFailed(_ plan: DailyGrowthPlan, error: Error) {
        logger.error("plan_generation_failed date=\(plan.dateKey, privacy: .public) error=\(error.localizedDescription, privacy: .public)")
        AnalyticsManager.logRaw(
            "growth_plan_generation_failed",
            parameters: ["date_key": plan.dateKey, "error": error.localizedDescription, "app_area": "growth_system"]
        )
    }

    static func completionStarted(_ completion: GrowthActionCompletion) {
        logger.info("completion_started action=\(completion.actionID, privacy: .public) mode=\(completion.completionMode.rawValue, privacy: .public)")
        AnalyticsManager.logRaw(
            "growth_action_completion_started",
            parameters: [
                "action_id": completion.actionID,
                "completion_mode": completion.completionMode.rawValue,
                "from_push": completion.initiatedFromPushNotification,
                "app_area": "growth_system"
            ]
        )
    }

    static func completionRecorded(_ completion: GrowthActionCompletion, result: GrowthCompletionWriteResult) {
        logger.info("completion_recorded action=\(completion.actionID, privacy: .public) created=\(result.didCreate) xp=\(completion.xpGained)")
        AnalyticsManager.logRaw(
            "growth_action_completed",
            parameters: [
                "action_id": completion.actionID,
                "date_key": completion.dateKey,
                "completion_mode": completion.completionMode.rawValue,
                "from_push": completion.initiatedFromPushNotification,
                "unprompted": completion.initiatedUnprompted,
                "xp_gained": completion.xpGained,
                "was_new_completion": result.didCreate,
                "app_area": "growth_system"
            ]
        )
    }

    static func completionFailed(_ completion: GrowthActionCompletion, error: Error) {
        logger.error("completion_failed action=\(completion.actionID, privacy: .public) error=\(error.localizedDescription, privacy: .public)")
        AnalyticsManager.logRaw(
            "growth_action_completion_failed",
            parameters: ["action_id": completion.actionID, "error": error.localizedDescription, "app_area": "growth_system"]
        )
    }

    static func metricsReconciliationFailed(_ completion: GrowthActionCompletion, error: Error) {
        logger.error("metrics_reconciliation_failed action=\(completion.actionID, privacy: .public) error=\(error.localizedDescription, privacy: .public)")
        AnalyticsManager.logRaw(
            "growth_metrics_reconciliation_failed",
            parameters: ["action_id": completion.actionID, "error": error.localizedDescription, "app_area": "growth_system"]
        )
    }
}

actor GrowthSystemService {
    private struct CacheEntry<Value: Sendable>: Sendable {
        let value: Value
        let cachedAt: Date
    }

    private struct CompletionCache: Sendable {
        let values: [GrowthActionCompletion]
        let loadedLimit: Int
        let cachedAt: Date
    }

    private let repository: any GrowthSystemRepository
    private let cacheLifetime: TimeInterval = 30
    private var profileCache: [String: CacheEntry<UserGrowthProfile?>] = [:]
    private var planCache: [String: CacheEntry<DailyGrowthPlan?>] = [:]
    private var completionCache: [String: CompletionCache] = [:]

    init(repository: any GrowthSystemRepository = FirestoreGrowthSystemRepository()) {
        self.repository = repository
    }

    func loadProfile(userID: String) async throws -> UserGrowthProfile? {
        if let cached = profileCache[userID], isFresh(cached.cachedAt) {
            return cached.value
        }
        let value = try await repository.loadProfile(userID: userID)
        profileCache[userID] = CacheEntry(value: value, cachedAt: .now)
        return value
    }

    func loadDailyPlan(userID: String, dateKey: String) async throws -> DailyGrowthPlan? {
        let key = planCacheKey(userID: userID, dateKey: dateKey)
        if let cached = planCache[key], isFresh(cached.cachedAt) {
            return cached.value
        }
        let value = try await repository.loadDailyPlan(userID: userID, dateKey: dateKey)
        planCache[key] = CacheEntry(value: value, cachedAt: .now)
        return value
    }

    func loadRecentCompletions(userID: String, limit: Int = 120) async throws -> [GrowthActionCompletion] {
        let safeLimit = max(limit, 1)
        if let cached = completionCache[userID],
           cached.loadedLimit >= safeLimit,
           isFresh(cached.cachedAt) {
            return Array(cached.values.prefix(safeLimit))
        }
        let values = try await repository.loadRecentCompletions(userID: userID, limit: safeLimit)
        completionCache[userID] = CompletionCache(
            values: values,
            loadedLimit: safeLimit,
            cachedAt: .now
        )
        return values
    }

    @discardableResult
    func bootstrapProfileIfNeeded(_ profile: UserGrowthProfile) async throws -> GrowthProfileBootstrapResult {
        let result = try await repository.bootstrapProfileIfNeeded(profile)
        profileCache.removeValue(forKey: profile.userID)
        await GrowthSystemDiagnostics.profileBootstrap(result: result, userID: profile.userID)
        return result
    }

    func persistGeneratedPlan(_ plan: DailyGrowthPlan, actions: [GrowthAction]) async throws {
        await GrowthSystemDiagnostics.planGenerationStarted(plan, actionCount: actions.count)
        do {
            try await repository.saveDailyPlan(plan, actions: actions)
            planCache[planCacheKey(userID: plan.userID, dateKey: plan.dateKey)] = CacheEntry(
                value: plan,
                cachedAt: .now
            )
            await GrowthSystemDiagnostics.planGenerationCompleted(plan, actionCount: actions.count)
        } catch {
            await GrowthSystemDiagnostics.planGenerationFailed(plan, error: error)
            throw error
        }
    }

    @discardableResult
    func recordCompletion(
        _ completion: GrowthActionCompletion,
        action: GrowthAction? = nil
    ) async throws -> GrowthCompletionWriteResult {
        var prepared = completion
        if let action {
            prepared.outcomeMetadata["domain"] = action.domain.rawValue
            prepared.outcomeMetadata["isMeaningfulGrowthAction"] = String(action.isMeaningfulGrowthAction)
            prepared.outcomeMetadata["countsTowardDailyContinuity"] = String(action.countsTowardDailyContinuity)
        }

        await GrowthSystemDiagnostics.completionStarted(prepared)
        let result: GrowthCompletionWriteResult
        do {
            result = try await repository.recordCompletion(prepared)
        } catch {
            await GrowthSystemDiagnostics.completionFailed(prepared, error: error)
            throw error
        }

        await GrowthSystemDiagnostics.completionRecorded(prepared, result: result)
        if result.didCreate {
            completionCache.removeValue(forKey: prepared.userID)
            if let planID = prepared.planID {
                planCache.removeValue(forKey: planCacheKey(userID: prepared.userID, dateKey: planID))
            }
            profileCache.removeValue(forKey: prepared.userID)
            do {
                try await reconcileProfileMetrics(
                    userID: prepared.userID,
                    timeZoneIdentifier: prepared.timeZoneIdentifier
                )
            } catch {
                // The completion, XP, and plan state are already durable. A
                // derived-metrics refresh must not turn that success into a
                // false completion failure; the next refresh can reconcile it.
                await GrowthSystemDiagnostics.metricsReconciliationFailed(prepared, error: error)
            }
        }
        return result
    }

    func appendProgressEvent(_ event: GrowthProgressEvent) async throws {
        try await repository.appendProgressEvent(event)
        await MainActor.run {
            AnalyticsManager.logRaw(
                "growth_progress_recorded",
                parameters: [
                    "progress_type": event.type.rawValue,
                    "domain": event.domain.rawValue,
                    "app_area": "growth_system"
                ]
            )
        }
    }

    func saveOpportunity(_ opportunity: GrowthHabitOpportunity) async throws {
        try await repository.saveOpportunity(opportunity)
    }

    func reconcileProfileMetrics(
        userID: String,
        timeZoneIdentifier: String,
        now: Date = .now
    ) async throws {
        guard var profile = try await repository.loadProfile(userID: userID) else { return }
        let completions = try await repository.loadRecentCompletions(userID: userID, limit: 500)
        let grouped = Dictionary(grouping: completions, by: \.dateKey)
        let evidence = grouped.map { dateKey, values in
            let meaningful = values.filter {
                $0.outcomeMetadata["isMeaningfulGrowthAction"]?.lowercased() != "false"
            }
            let continuity = meaningful.filter {
                $0.outcomeMetadata["countsTowardDailyContinuity"]?.lowercased() != "false"
            }
            return GrowthDayEvidence(
                dateKey: dateKey,
                meaningfulActionCount: meaningful.count,
                continuityActionCount: continuity.count,
                scheduledCoreActionCount: 1,
                completedCoreActionCount: continuity.isEmpty ? 0 : 1,
                mode: values.contains(where: { $0.completionMode == .minimum }) ? .minimum : .full
            )
        }
        let metrics = GrowthMetricsCalculator().calculate(
            evidence: evidence,
            previousContinuity: profile.continuity,
            now: now,
            timeZoneIdentifier: timeZoneIdentifier
        )
        var consistency = metrics.consistency
        consistency.lifetimeQualifiedDays = max(
            profile.currentConsistency.lifetimeQualifiedDays,
            metrics.consistency.lifetimeQualifiedDays
        )
        consistency.lifetimeMeaningfulActions = max(
            profile.currentConsistency.lifetimeMeaningfulActions,
            metrics.consistency.lifetimeMeaningfulActions
        )
        profile.currentConsistency = consistency
        profile.continuity = metrics.continuity
        profile.recoveryState = metrics.recoveryState
        profile.timeZoneIdentifier = GrowthCalendar.validatedTimeZoneIdentifier(timeZoneIdentifier)
        try await repository.saveProfile(profile)
        profileCache[userID] = CacheEntry(value: profile, cachedAt: .now)
    }

    private func isFresh(_ date: Date, now: Date = .now) -> Bool {
        now.timeIntervalSince(date) >= 0 && now.timeIntervalSince(date) < cacheLifetime
    }

    private func planCacheKey(userID: String, dateKey: String) -> String {
        "\(userID)|\(dateKey)"
    }
}

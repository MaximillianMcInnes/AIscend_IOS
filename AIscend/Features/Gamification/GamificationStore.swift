//
//  GamificationStore.swift
//  AIscend
//
//  Created by Codex on 5/22/26.
//

import Foundation
import SwiftUI

@MainActor
final class GamificationStore: ObservableObject {
    private enum Keys {
        static let xpState = "aiscend.gamification.xpState"
        static let achievements = "aiscend.gamification.achievements"
    }

    @Published private(set) var xpState: UserXPState
    @Published private(set) var achievements: [UserAchievement]
    @Published private(set) var lastXPEvents: [XPEvent] = []
    @Published var latestLevelUp: LevelDefinition?
    @Published var latestAchievementUnlock: UserAchievement?
    @Published var latestStreakMilestone: Int?

    private let defaults: UserDefaults
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder
    private var storageNamespace: String
    private var latestStreakSnapshot: StreakSnapshot?

    init(defaults: UserDefaults = .standard, userID: String? = nil) {
        self.defaults = defaults
        self.storageNamespace = Self.namespace(for: userID)

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        self.encoder = encoder

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        self.decoder = decoder

        self.xpState = Self.loadXPState(
            defaults: defaults,
            decoder: decoder,
            namespace: storageNamespace
        )
        self.achievements = Self.loadAchievements(
            defaults: defaults,
            decoder: decoder,
            namespace: storageNamespace
        )

        resetWeeklyProgressIfNeeded()
        persist()
    }

    var currentLevel: LevelDefinition {
        xpState.currentLevelDefinition
    }

    var nextLevel: LevelDefinition {
        xpState.nextLevelDefinition
    }

    var achievementDisplayItems: [AchievementDisplayItem] {
        AchievementSystem.displayItems(
            xpState: xpState,
            achievements: achievements,
            streakSnapshot: latestStreakSnapshot
        )
    }

    func applyAuthenticatedUserID(_ userID: String?) {
        let nextNamespace = Self.namespace(for: userID)
        guard nextNamespace != storageNamespace else {
            return
        }

        storageNamespace = nextNamespace
        xpState = Self.loadXPState(defaults: defaults, decoder: decoder, namespace: storageNamespace)
        achievements = Self.loadAchievements(defaults: defaults, decoder: decoder, namespace: storageNamespace)
        latestLevelUp = nil
        latestAchievementUnlock = nil
        latestStreakMilestone = nil
        resetWeeklyProgressIfNeeded()
        persist()
    }

    func refreshForCurrentDate(streakSnapshot: StreakSnapshot? = nil, now: Date = .now) {
        if let streakSnapshot {
            syncStreakState(snapshot: streakSnapshot)
        }

        applyStreakFreezeIfNeeded(now: now)
        resetWeeklyProgressIfNeeded(now: now)
        checkForAchievements(streakSnapshot: latestStreakSnapshot, now: now)
        persist()
    }

    /// Replaces the confirmed Growth total with the server-authoritative
    /// ledger, then layers only still-unsynced local Growth events on top.
    func reconcileCanonicalGrowthXP(confirmedTotalXP: Int, unconfirmedLocalXP: Int = 0) {
        let resolved = max(confirmedTotalXP, 0) + max(unconfirmedLocalXP, 0)
        xpState.totalXP = resolved
        xpState.currentLevel = XPSystem.level(for: resolved)
        persist()
    }

    func syncStreakState(snapshot: StreakSnapshot) {
        latestStreakSnapshot = snapshot
        xpState.streakFreezeState.availableCount = snapshot.freezesRemaining

        guard snapshot.usedFreezeRecently, let protectedDate = snapshot.lastFreezeUsedDate else {
            return
        }

        if !xpState.streakFreezeState.recoveredDateKeys.contains(protectedDate) {
            xpState.streakFreezeState.recoveredDateKeys.insert(protectedDate)
            xpState.streakFreezeState.lastUsedDateKey = protectedDate
            _ = awardXP(
                reason: .streakFreezeRecovered,
                title: "Streak freeze recovery",
                baseAmount: 20,
                streakDays: snapshot.currentStreak,
                now: .now
            )
        }
    }

    @discardableResult
    func completeRoutineItem(
        stepID: String,
        title: String,
        completedCount: Int,
        totalCount: Int,
        streakSnapshot: StreakSnapshot?,
        now: Date = .now
    ) -> GamificationCompletionOutcome {
        refreshForCurrentDate(streakSnapshot: streakSnapshot, now: now)

        let dateKey = DailyCheckInStore.ymd(for: now)
        let itemKey = Self.routineItemKey(stepID: stepID, dateKey: dateKey)
        guard !xpState.completedRoutineItemKeys.contains(itemKey) else {
            return .empty
        }

        NotificationCenter.default.post(name: .aiscendActionCompleted, object: nil)

        let previousLevel = xpState.currentLevel
        xpState.completedRoutineItemKeys.insert(itemKey)
        xpState.totalCompletedRoutineItems += 1

        let event = awardXP(
            reason: .routineItemCompleted,
            title: title,
            baseAmount: XPSystem.baseXP(forRoutineItemID: stepID),
            routineItemID: stepID,
            streakDays: streakSnapshot?.currentStreak ?? 0,
            now: now
        )

        let didCompleteFullRoutine = completedCount >= max(totalCount, 1)
        let fullRoutineOutcome = didCompleteFullRoutine
            ? completeDailyRoutine(streakSnapshot: streakSnapshot, now: now)
            : .empty

        checkForStreakMilestone(streakSnapshot: streakSnapshot)
        let didLevelUp = checkForLevelUp(previousLevel: previousLevel)
        let unlocks = checkForAchievements(streakSnapshot: streakSnapshot, now: now)
        persist()

        return GamificationCompletionOutcome(
            xpEvents: [event] + fullRoutineOutcome.xpEvents,
            didCompleteDailyRoutine: didCompleteFullRoutine && fullRoutineOutcome.didCompleteDailyRoutine,
            didLevelUp: didLevelUp || fullRoutineOutcome.didLevelUp,
            unlockedAchievements: fullRoutineOutcome.unlockedAchievements + unlocks,
            streakMilestone: latestStreakMilestone
        )
    }

    @discardableResult
    func completeDailyRoutine(
        streakSnapshot: StreakSnapshot?,
        now: Date = .now
    ) -> GamificationCompletionOutcome {
        refreshForCurrentDate(streakSnapshot: streakSnapshot, now: now)

        let dateKey = DailyCheckInStore.ymd(for: now)
        guard !xpState.completedRoutineDayKeys.contains(dateKey) else {
            return .empty
        }

        let previousLevel = xpState.currentLevel
        xpState.completedRoutineDayKeys.insert(dateKey)
        xpState.totalCompletedRoutines += 1

        var events: [XPEvent] = [
            awardXP(
                reason: .dailyRoutineCompleted,
                title: "Today's mission complete",
                baseAmount: XPSystem.fullRoutineCompletionBonus,
                streakDays: streakSnapshot?.currentStreak ?? 0,
                now: now
            )
        ]

        if let weeklyEvent = awardWeeklyBonusIfAvailable(streakDays: streakSnapshot?.currentStreak ?? 0, now: now) {
            events.append(weeklyEvent)
        }

        checkForStreakMilestone(streakSnapshot: streakSnapshot)
        let didLevelUp = checkForLevelUp(previousLevel: previousLevel)
        let unlocks = checkForAchievements(streakSnapshot: streakSnapshot, now: now)
        persist()

        return GamificationCompletionOutcome(
            xpEvents: events,
            didCompleteDailyRoutine: true,
            didLevelUp: didLevelUp,
            unlockedAchievements: unlocks,
            streakMilestone: latestStreakMilestone
        )
    }

    @discardableResult
    func awardXP(
        reason: XPRewardReason,
        title: String,
        baseAmount: Int,
        routineItemID: String? = nil,
        streakDays: Int,
        now: Date = .now
    ) -> XPEvent {
        resetWeeklyProgressIfNeeded(now: now)

        let multiplier = XPSystem.streakMultiplier(for: streakDays)
        let awardedXP = max(Int((Double(baseAmount) * multiplier).rounded()), 0)
        let event = XPEvent(
            reason: reason,
            title: title,
            baseXP: baseAmount,
            multiplier: multiplier,
            awardedXP: awardedXP,
            createdAt: now,
            dateKey: DailyCheckInStore.ymd(for: now),
            routineItemID: routineItemID
        )

        xpState.totalXP += awardedXP
        xpState.weeklyXP += awardedXP
        xpState.currentLevel = XPSystem.level(for: xpState.totalXP)
        xpState.recentXPEvents.insert(event, at: 0)
        xpState.recentXPEvents = Array(xpState.recentXPEvents.prefix(30))
        lastXPEvents = [event]

        return event
    }

    @discardableResult
    func checkForLevelUp(previousLevel: Int? = nil) -> Bool {
        let previous = previousLevel ?? xpState.currentLevel
        let resolvedLevel = XPSystem.level(for: xpState.totalXP)
        xpState.currentLevel = resolvedLevel

        guard resolvedLevel > previous else {
            return false
        }

        latestLevelUp = XPSystem.definition(for: resolvedLevel)
        AIscendHaptics.success()

        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_800_000_000)
            if latestLevelUp?.level == resolvedLevel {
                latestLevelUp = nil
            }
        }

        return true
    }

    @discardableResult
    func checkForAchievements(streakSnapshot: StreakSnapshot? = nil, now: Date = .now) -> [UserAchievement] {
        if let streakSnapshot {
            latestStreakSnapshot = streakSnapshot
        }

        let unlocks = AchievementSystem.evaluateUnlocks(
            xpState: xpState,
            achievements: achievements,
            streakSnapshot: latestStreakSnapshot,
            now: now
        )

        guard !unlocks.isEmpty else {
            return []
        }

        achievements.append(contentsOf: unlocks)
        achievements.sort { $0.unlockedDate > $1.unlockedDate }

        if let firstUnlock = unlocks.first {
            latestAchievementUnlock = firstUnlock
            _ = awardXP(
                reason: .achievementUnlocked,
                title: AchievementSystem.definition(for: firstUnlock.id).title,
                baseAmount: 35,
                streakDays: latestStreakSnapshot?.currentStreak ?? 0,
                now: now
            )
            AIscendHaptics.success()

            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 2_800_000_000)
                if latestAchievementUnlock?.id == firstUnlock.id {
                    latestAchievementUnlock = nil
                }
            }
        }

        persist()
        return unlocks
    }

    func applyStreakFreezeIfNeeded(now: Date = .now) {
        let todayKey = DailyCheckInStore.ymd(for: now)
        xpState.lastReconciledDateKey = todayKey
    }

    func resetWeeklyProgressIfNeeded(now: Date = .now) {
        let weekStart = XPSystem.weekStartKey(for: now)
        guard xpState.weeklyXPWeekStart != weekStart else {
            return
        }

        xpState.weeklyXPWeekStart = weekStart
        xpState.weeklyXP = 0
    }

    private func awardWeeklyBonusIfAvailable(streakDays: Int, now: Date) -> XPEvent? {
        let completedDays = XPSystem.routineDayKeys(
            inWeekOf: now,
            completedRoutineDayKeys: xpState.completedRoutineDayKeys
        ).count

        guard
            let threshold = XPSystem.weeklyRewardThreshold(for: completedDays),
            let baseXP = XPSystem.weeklyBonusXP(for: completedDays)
        else {
            return nil
        }

        let weekKey = XPSystem.weekStartKey(for: now)
        let claimKey = "\(weekKey)-\(threshold)"
        guard !xpState.weeklyRewardClaimKeys.contains(claimKey) else {
            return nil
        }

        xpState.weeklyRewardClaimKeys.insert(claimKey)

        return awardXP(
            reason: .weeklyConsistencyBonus,
            title: "\(threshold)-day weekly bonus",
            baseAmount: baseXP,
            streakDays: streakDays,
            now: now
        )
    }

    private func checkForStreakMilestone(streakSnapshot: StreakSnapshot?) {
        guard let streak = streakSnapshot?.currentStreak else {
            return
        }

        let milestones = [7, KickstartChallenge.goalDays, 14, 30, 60, 100]
        guard milestones.contains(streak), !xpState.celebratedStreakMilestones.contains(streak) else {
            return
        }

        xpState.celebratedStreakMilestones.insert(streak)
        latestStreakMilestone = streak
        _ = awardXP(
            reason: .streakMilestone,
            title: "\(streak)-day streak milestone",
            baseAmount: 45,
            streakDays: streak
        )
        AIscendHaptics.success()

        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_800_000_000)
            if latestStreakMilestone == streak {
                latestStreakMilestone = nil
            }
        }
    }

    private func persist() {
        guard
            let encodedState = try? encoder.encode(xpState),
            let encodedAchievements = try? encoder.encode(achievements)
        else {
            return
        }

        defaults.set(encodedState, forKey: namespacedKey(Keys.xpState))
        defaults.set(encodedAchievements, forKey: namespacedKey(Keys.achievements))
    }

    private static func loadXPState(
        defaults: UserDefaults,
        decoder: JSONDecoder,
        namespace: String
    ) -> UserXPState {
        let key = namespacedKey(Keys.xpState, namespace: namespace)
        if let data = defaults.data(forKey: key),
           let decoded = try? decoder.decode(UserXPState.self, from: data) {
            return decoded
        }

        return UserXPState.initial()
    }

    private static func loadAchievements(
        defaults: UserDefaults,
        decoder: JSONDecoder,
        namespace: String
    ) -> [UserAchievement] {
        let key = namespacedKey(Keys.achievements, namespace: namespace)
        if let data = defaults.data(forKey: key),
           let decoded = try? decoder.decode([UserAchievement].self, from: data) {
            return decoded.sorted { $0.unlockedDate > $1.unlockedDate }
        }

        return []
    }

    private static func routineItemKey(stepID: String, dateKey: String) -> String {
        "\(dateKey):\(stepID)"
    }

    private func namespacedKey(_ key: String) -> String {
        Self.namespacedKey(key, namespace: storageNamespace)
    }

    private static func namespacedKey(_ key: String, namespace: String) -> String {
        "\(key).\(namespace)"
    }

    private static func namespace(for userID: String?) -> String {
        let trimmed = userID?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? "guest" : trimmed
    }
}

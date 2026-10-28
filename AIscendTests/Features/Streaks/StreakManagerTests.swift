//
//  StreakManagerTests.swift
//  AIscendTests
//
//  Created by Codex on 5/21/26.
//

import Foundation
import Testing
@testable import AIscend

@MainActor
struct StreakManagerTests {

    @Test func missedDayUsesFreezeAndPreservesCurrentStreak() throws {
        let manager = StreakManager()
        let now = try #require(DailyCheckInStore.date(from: "2026-05-20"))
        let state = StreakState(
            streak: 5,
            lastDate: "2026-05-18",
            longest: 5,
            freezes: 1
        )

        let result = manager.reconcile(state: state, now: now)

        #expect(result.usedFreezeRecently)
        #expect(result.state.streak == 5)
        #expect(result.state.freezes == 0)
        #expect(result.state.lastDate == "2026-05-19")
        #expect(result.state.freezeUsageHistory.first?.protectedDate == "2026-05-19")
        #expect(result.state.freezeUsageHistory.first?.streakPreserved == 5)
    }

    @Test func missedDayWithoutFreezeFallsBackToResetLogic() throws {
        let manager = StreakManager()
        let now = try #require(DailyCheckInStore.date(from: "2026-05-20"))
        let state = StreakState(
            streak: 5,
            lastDate: "2026-05-18",
            longest: 5,
            freezes: 0
        )

        let result = manager.reconcile(state: state, now: now)

        #expect(!result.usedFreezeRecently)
        #expect(result.state.streak == 0)
        #expect(result.state.lastDate == nil)
        #expect(result.state.freezes == 0)
        #expect(result.state.freezeUsageHistory.isEmpty)
    }

    @Test func weeklyRewardsCanOnlyBeClaimedOncePerWeek() throws {
        let manager = StreakManager()
        let now = try #require(DailyCheckInStore.date(from: "2026-05-21"))
        let records = records(for: ["2026-05-18", "2026-05-19", "2026-05-20"])
        let state = StreakState(
            streak: 3,
            lastDate: "2026-05-20",
            longest: 3,
            freezes: 1
        )

        let firstClaim = try #require(
            manager.claimWeeklyReward(
                state: state,
                records: records,
                tier: .small,
                now: now
            )
        )
        let duplicateClaim = manager.claimWeeklyReward(
            state: firstClaim.state,
            records: records,
            tier: .small,
            now: now
        )
        let lockedClaim = manager.claimWeeklyReward(
            state: firstClaim.state,
            records: records,
            tier: .medium,
            now: now
        )

        #expect(firstClaim.claim.weekStart == "2026-05-18")
        #expect(firstClaim.grantedFreezes == 1)
        #expect(firstClaim.state.weeklyRewardsClaimed.count == 1)
        #expect(duplicateClaim == nil)
        #expect(lockedClaim == nil)
    }

    @Test func perfectWeekRewardGrantsAFreeze() throws {
        let manager = StreakManager()
        let now = try #require(DailyCheckInStore.date(from: "2026-05-24"))
        let records = records(
            for: [
                "2026-05-18",
                "2026-05-19",
                "2026-05-20",
                "2026-05-21",
                "2026-05-22",
                "2026-05-23",
                "2026-05-24"
            ]
        )
        let state = StreakState(
            streak: 7,
            lastDate: "2026-05-24",
            longest: 7,
            freezes: 0
        )

        let claim = try #require(
            manager.claimWeeklyReward(
                state: state,
                records: records,
                tier: .full,
                now: now
            )
        )

        #expect(claim.claim.weekStart == "2026-05-18")
        #expect(claim.grantedFreezes == 1)
        #expect(claim.state.freezes == 1)
    }

    private func records(for keys: [String]) -> [String: DailyCheckInRecord] {
        keys.reduce(into: [:]) { partialResult, key in
            let createdAt = DailyCheckInStore.date(from: key) ?? .now
            partialResult[key] = DailyCheckInRecord(
                ymd: key,
                mood: .lockedIn,
                note: "",
                routineCompleted: true,
                selfCareCompleted: true,
                createdAt: createdAt
            )
        }
    }
}

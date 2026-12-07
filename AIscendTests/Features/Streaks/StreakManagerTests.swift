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

    // The 6 Dec 2026 report: action Wed 2 Dec, nothing Thu–Sat, back Sun 6 Dec with 2 freezes.
    // Two freezes can't cover a three-day gap, so the streak restarts and both freezes are kept.
    @Test func gapTooLongForFreezesKeepsThemAndRestarts() throws {
        let manager = StreakManager()
        let sunday = try #require(DailyCheckInStore.date(from: "2026-12-06"))
        let state = StreakState(streak: 1, lastDate: "2026-12-02", longest: 1, freezes: 2)

        let reconciled = manager.reconcile(state: state, now: sunday)

        #expect(!reconciled.usedFreezeRecently)
        #expect(reconciled.state.freezes == 2)
        #expect(reconciled.state.freezeUsageHistory.isEmpty)
        #expect(reconciled.state.streak == 0)

        let checkedIn = manager.recordCheckIn(state: reconciled.state, now: sunday)
        let snapshot = manager.makeSnapshot(
            from: records(for: ["2026-12-02", "2026-12-06"]),
            state: checkedIn,
            now: sunday
        )
        let week = snapshot.weeklyProgress

        #expect(snapshot.currentStreak == 1)
        #expect(snapshot.bestStreak == 1)
        #expect(snapshot.freezesRemaining == 2)
        #expect(week.weekStart == "2026-11-30")
        #expect(week.days.map(\.status) == [.missed, .missed, .completed, .missed, .missed, .missed, .completed])
        // The gift track counts days shown up this week (Wed + Sun), one short of the 3-day gift.
        #expect(week.completedDays == 2)
        #expect(week.rewards.first { $0.state == .locked }?.tier == .small)
    }

    // Same week, but the app was opened Fri and Sat: each freeze was spent while the streak
    // could still be saved, so those are kept even though Saturday was then missed.
    @Test func freezesSpentWhileStillSavableAreNotRefunded() throws {
        let manager = StreakManager()
        let friday = try #require(DailyCheckInStore.date(from: "2026-12-04"))
        let saturday = try #require(DailyCheckInStore.date(from: "2026-12-05"))
        let sunday = try #require(DailyCheckInStore.date(from: "2026-12-06"))
        let start = StreakState(streak: 1, lastDate: "2026-12-02", longest: 1, freezes: 2)

        let afterFriday = manager.reconcile(state: start, now: friday).state
        let afterSaturday = manager.reconcile(state: afterFriday, now: saturday).state
        #expect(afterSaturday.freezes == 0)
        #expect(afterSaturday.lastDate == "2026-12-04")
        #expect(afterSaturday.streak == 1)

        let afterSunday = manager.reconcile(state: afterSaturday, now: sunday).state
        #expect(afterSunday.streak == 0)
        #expect(afterSunday.freezes == 0)
        #expect(afterSunday.freezeUsageHistory.map(\.protectedDate) == ["2026-12-03", "2026-12-04"])
    }

    // What the old build left on the phone: both freezes spent on Sunday for Thu and Fri,
    // then reset in the same pass. They saved nothing, so they come back, once.
    @Test func freezesWastedByOldBuildAreRefundedOnce() throws {
        let manager = StreakManager()
        let sunday = try #require(DailyCheckInStore.date(from: "2026-12-06"))
        let spentAt = sunday.addingTimeInterval(9 * 3600)
        let state = StreakState(
            streak: 1,
            lastDate: "2026-12-06",
            longest: 1,
            freezes: 0,
            freezeUsageHistory: [
                StreakFreezeUsage(protectedDate: "2026-12-03", usedAt: spentAt, streakPreserved: 1),
                StreakFreezeUsage(protectedDate: "2026-12-04", usedAt: spentAt, streakPreserved: 1)
            ]
        )

        let first = manager.reconcile(state: state, now: sunday.addingTimeInterval(23 * 3600))
        #expect(first.state.freezes == 2)
        #expect(first.state.freezeUsageHistory.isEmpty)
        #expect(first.state.streak == 1)

        let second = manager.reconcile(state: first.state, now: sunday.addingTimeInterval(23 * 3600))
        #expect(second.state.freezes == 2)
    }

    @Test func freezesCoverAGapTheyCanFullyBridge() throws {
        let manager = StreakManager()
        let saturday = try #require(DailyCheckInStore.date(from: "2026-12-05"))
        let state = StreakState(streak: 4, lastDate: "2026-12-02", longest: 4, freezes: 2)

        let result = manager.reconcile(state: state, now: saturday)

        #expect(result.usedFreezeRecently)
        #expect(result.state.freezes == 0)
        #expect(result.state.streak == 4)
        #expect(result.state.lastDate == "2026-12-04")

        // Still saved by the refund pass: Saturday is today, so it can still be done.
        let again = manager.reconcile(state: result.state, now: saturday.addingTimeInterval(20 * 3600))
        #expect(again.state.freezes == 0)
        #expect(again.state.freezeUsageHistory.count == 2)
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

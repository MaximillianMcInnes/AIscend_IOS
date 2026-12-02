//
//  ReviewMomentsTests.swift
//  AIscendTests
//

import Foundation
import Testing
@testable import AIscend

struct ReviewMomentsTests {
    private let day: TimeInterval = 24 * 60 * 60
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    private func freshPolicy() -> ReviewMomentsPolicy {
        let policy = ReviewMomentsPolicy(defaults: UserDefaults(suiteName: "ReviewMomentsTests.\(UUID().uuidString)")!)
        policy.beginSession()
        return policy
    }

    @Test func asksOncePerMoment() {
        let policy = freshPolicy()
        #expect(policy.canAsk(.streak3, now: start))
        policy.recordAsk(.streak3, now: start)
        #expect(!policy.canAsk(.streak3, now: start.addingTimeInterval(400 * day)))
        #expect(policy.canAsk(.streak7, now: start.addingTimeInterval(400 * day)))
    }

    @Test func waitsThirtyDaysBetweenAsks() {
        let policy = freshPolicy()
        policy.recordAsk(.onboarding, now: start)
        #expect(!policy.canAsk(.firstTodayPlan, now: start.addingTimeInterval(29 * day)))
        #expect(policy.canAsk(.firstTodayPlan, now: start.addingTimeInterval(30 * day)))
    }

    @Test func capsAtThreeAsksAYear() {
        let policy = freshPolicy()
        policy.recordAsk(.onboarding, now: start)
        policy.recordAsk(.streak3, now: start.addingTimeInterval(31 * day))
        policy.recordAsk(.streak7, now: start.addingTimeInterval(62 * day))
        #expect(!policy.canAsk(.skinLabsScan, now: start.addingTimeInterval(200 * day)))
        // A year after the first ask, it no longer counts.
        #expect(policy.canAsk(.skinLabsScan, now: start.addingTimeInterval(366 * day)))
    }

    @Test func noAskInTheErrorSessionOrTheNextOne() {
        let policy = freshPolicy()
        policy.noteError()
        #expect(!policy.canAsk(.improvedRescan, now: start))
        policy.beginSession()
        #expect(!policy.canAsk(.improvedRescan, now: start))
        policy.beginSession()
        #expect(policy.canAsk(.improvedRescan, now: start))
    }

    @MainActor @Test func celebrateQueuesOneWinAndClaimRecordsIt() {
        let moments = ReviewMoments(policy: freshPolicy())
        moments.celebrateStreak(4)
        #expect(moments.pending == nil)
        moments.celebrateRescan(delta: -1)
        #expect(moments.pending == nil)
        moments.celebrateStreak(3)
        moments.celebrate(.skinLabsScan)
        #expect(moments.pending == .streak3)
        #expect(moments.claim(now: start) == .streak3)
        #expect(moments.pending == nil)
        // Spacing now blocks the next win, and streak3 is spent for good.
        moments.celebrate(.skinLabsScan, now: start.addingTimeInterval(day))
        #expect(moments.pending == nil)
        moments.celebrateStreak(3)
        #expect(moments.pending == nil)
    }

    @MainActor @Test func claimDropsAWinWhenAnErrorShowedMeanwhile() {
        let policy = freshPolicy()
        let moments = ReviewMoments(policy: policy)
        moments.celebrate(.firstTodayPlan, now: start)
        policy.noteError()
        #expect(moments.claim(now: start) == nil)
        #expect(moments.pending == nil)
    }

    @MainActor @Test func reviewPageShowsOnceAndCountsAsAnAsk() {
        let moments = ReviewMoments(policy: freshPolicy())
        #expect(moments.claimPage(.scanResultsRead, appArea: "test", now: start))
        // "Not now" or rate, the page never comes back, and it spaces out the next ask.
        #expect(!moments.claimPage(.scanResultsRead, appArea: "test", now: start.addingTimeInterval(400 * day)))
        #expect(!moments.claimPage(.onboarding, appArea: "test", now: start.addingTimeInterval(day)))
    }

    @Test func scanReadoutsRunInOrderAndAllFinishWithTheScan() {
        let fills = { (progress: Double) in ScanMeasurementReadout.all.indices.map { ScanMeasurementReadout.fill(index: $0, progress: progress) } }
        #expect(fills(0.05).allSatisfy { $0 == 0 })
        #expect(fills(0.4) == fills(0.4).sorted(by: >))
        #expect(fills(ScanAnalysisTiming.progress(phase: .analysing, elapsed: ScanAnalysisTiming.expectedDuration)).allSatisfy { $0 == 1 })
        #expect(fills(ScanAnalysisTiming.progress(phase: .complete, elapsed: 5)).allSatisfy { $0 == 1 })
    }
}

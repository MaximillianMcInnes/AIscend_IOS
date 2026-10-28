//
//  ScanProjectionEngineTests.swift
//  AIscendTests
//

import Foundation
import Testing
@testable import AIscend

struct ScanProjectionEngineTests {
    private let now = Date(timeIntervalSince1970: 1_790_000_000)

    private func daysAgo(_ days: Double) -> Date {
        now.addingTimeInterval(-days * 86_400)
    }

    @Test func noScansHasNoProjection() {
        #expect(ScanProjectionEngine.project(points: [], potential: 80, completionRate: 1, lifestyleFactor: nil, now: now) == nil)
    }

    @Test func singleScanUsesDefaultSlopeAndLowConfidence() throws {
        let projection = try #require(
            ScanProjectionEngine.project(points: [(now, 70)], potential: 90, completionRate: 1, lifestyleFactor: 1, now: now)
        )
        // 0.08/day × 30 days × (0.5 + 0.4 + 0.1) = 2.4
        #expect(projection.projectedScore == 72.4)
        #expect(projection.confidence == .low)
    }

    @Test func projectionNeverExceedsPotential() throws {
        let points: [(date: Date, score: Double)] = [(daysAgo(20), 60), (daysAgo(10), 70), (now, 80)]
        let projection = try #require(
            ScanProjectionEngine.project(points: points, potential: 82, completionRate: 1, lifestyleFactor: 1, now: now)
        )
        #expect(projection.projectedScore == 82)
    }

    @Test func steepTrendIsClampedToMaxSlope() throws {
        let points: [(date: Date, score: Double)] = [(daysAgo(10), 50), (daysAgo(5), 60), (now, 70)]
        let projection = try #require(
            ScanProjectionEngine.project(points: points, potential: 100, completionRate: 1, lifestyleFactor: 1, now: now)
        )
        // Raw slope is 2/day; clamped to 0.25 × 30 × 1.0 = 7.5.
        #expect(projection.projectedScore == 77.5)
        #expect(projection.confidence == .medium)
    }

    @Test func decliningTrendNeverProjectsBelowLatest() throws {
        let points: [(date: Date, score: Double)] = [(daysAgo(28), 75), (daysAgo(14), 72), (now, 70)]
        let projection = try #require(
            ScanProjectionEngine.project(points: points, potential: 85, completionRate: 0, lifestyleFactor: 0, now: now)
        )
        #expect(projection.projectedScore == 70)
    }

    @Test func consistencyRaisesProjection() throws {
        let points: [(date: Date, score: Double)] = [(daysAgo(30), 60), (daysAgo(15), 62), (now, 64)]
        let lazy = try #require(
            ScanProjectionEngine.project(points: points, potential: 90, completionRate: 0, lifestyleFactor: nil, now: now)
        )
        let consistent = try #require(
            ScanProjectionEngine.project(points: points, potential: 90, completionRate: 1, lifestyleFactor: nil, now: now)
        )
        #expect(consistent.projectedScore > lazy.projectedScore)
    }

    @Test func identicalTimestampsFallBackToDefaultSlope() throws {
        let projection = try #require(
            ScanProjectionEngine.project(points: [(now, 70), (now, 72)], potential: 90, completionRate: 1, lifestyleFactor: 1, now: now)
        )
        #expect(projection.projectedScore == 74.4)
    }

    @Test func sleepIntervalsAreMergedNotDoubleCounted() {
        let start = now
        let intervals = [
            DateInterval(start: start, duration: 3600 * 4),
            DateInterval(start: start.addingTimeInterval(3600 * 3), duration: 3600 * 3),
            DateInterval(start: start.addingTimeInterval(3600 * 8), duration: 3600)
        ]
        #expect(HealthDataManager.mergedDuration(of: intervals) == 3600 * 7)
    }
}

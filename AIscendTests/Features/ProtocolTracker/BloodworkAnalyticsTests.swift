//
//  BloodworkAnalyticsTests.swift
//  AIscendTests
//

import Foundation
import Testing
@testable import AIscend

struct BloodworkAnalyticsTests {
    @Test func markerFlagUsesEnteredReferenceRange() {
        #expect(BloodworkAnalytics.calculateMarkerFlag(value: 4, referenceMin: 5, referenceMax: 10) == .low)
        #expect(BloodworkAnalytics.calculateMarkerFlag(value: 7, referenceMin: 5, referenceMax: 10) == .normal)
        #expect(BloodworkAnalytics.calculateMarkerFlag(value: 12, referenceMin: 5, referenceMax: 10) == .high)
        #expect(BloodworkAnalytics.calculateMarkerFlag(value: 12, referenceMin: nil, referenceMax: 10) == .unknown)
    }

    @Test func trendAndPercentChangeHandleNewStableAndMovement() {
        #expect(BloodworkAnalytics.calculateTrend(current: 10, previous: nil) == .new)
        #expect(BloodworkAnalytics.calculateTrend(current: 10.05, previous: 10) == .stable)
        #expect(BloodworkAnalytics.calculateTrend(current: 12, previous: 10) == .up)
        #expect(BloodworkAnalytics.calculateTrend(current: 8, previous: 10) == .down)
        #expect(BloodworkAnalytics.calculatePercentChange(current: 12, previous: 10) == 20)
        #expect(BloodworkAnalytics.calculatePercentChange(current: 12, previous: 0) == nil)
    }

    @Test func outOfRangeMarkersOnlyReturnsLowAndHigh() {
        let test = BloodTest(
            id: "test",
            userId: "user",
            testName: "Panel",
            labName: "Lab",
            testDate: .now,
            createdAt: .now,
            updatedAt: .now,
            fastingStatus: .unknown,
            notes: "",
            source: .manual,
            status: .attention,
            markers: [
                marker("ALT", flag: .high),
                marker("HDL", flag: .low),
                marker("TSH", flag: .normal),
                marker("B12", flag: .unknown)
            ]
        )

        #expect(BloodworkAnalytics.getOutOfRangeMarkers(test).map(\.name) == ["ALT", "HDL"])
    }

    private func marker(_ name: String, flag: BloodMarkerFlag) -> BloodMarker {
        BloodMarker(
            markerId: BloodworkAnalytics.normalized(name),
            name: name,
            category: .other,
            value: 1,
            unit: "unit",
            referenceMin: 0,
            referenceMax: 2,
            referenceText: "",
            optimalMin: nil,
            optimalMax: nil,
            flag: flag,
            previousValue: nil,
            trend: .new,
            percentChange: nil,
            notes: ""
        )
    }
}

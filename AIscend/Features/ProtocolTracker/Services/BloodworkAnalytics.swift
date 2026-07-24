//
//  BloodworkAnalytics.swift
//  AIscend
//

import Foundation

enum BloodworkAnalytics {
    static func getPreviousMarkerValue(userId: String, markerName: String, before date: Date = .now, tests: [BloodTest]) -> Double? {
        tests
            .filter { $0.userId == userId && $0.testDate < date }
            .sorted { $0.testDate > $1.testDate }
            .compactMap { test in
                test.markers.first { normalized($0.name) == normalized(markerName) }?.value
            }
            .first
    }

    static func calculateMarkerFlag(value: Double, referenceMin: Double?, referenceMax: Double?) -> BloodMarkerFlag {
        guard let referenceMin, let referenceMax, referenceMax >= referenceMin else {
            return .unknown
        }

        if value < referenceMin { return .low }
        if value > referenceMax { return .high }
        return .normal
    }

    static func calculateTrend(current: Double, previous: Double?) -> BloodMarkerTrend {
        guard let previous else { return .new }
        let tolerance = max(abs(previous) * 0.01, 0.01)
        let delta = current - previous
        if abs(delta) <= tolerance { return .stable }
        return delta > 0 ? .up : .down
    }

    static func calculatePercentChange(current: Double, previous: Double?) -> Double? {
        guard let previous, previous != 0 else { return nil }
        return ((current - previous) / abs(previous)) * 100
    }

    static func groupMarkersByCategory(_ markers: [BloodMarker]) -> [(category: BloodworkCategory, markers: [BloodMarker])] {
        let grouped = Dictionary(grouping: markers, by: \.category)
        return BloodworkCategory.allCases.compactMap { category in
            guard let markers = grouped[category], !markers.isEmpty else { return nil }
            return (category, markers.sorted { $0.name < $1.name })
        }
    }

    static func getOutOfRangeMarkers(_ test: BloodTest) -> [BloodMarker] {
        test.markers.filter { $0.flag == .low || $0.flag == .high }
    }

    static func getImprovingMarkers(currentTest: BloodTest, previousTest: BloodTest?) -> [BloodMarker] {
        currentTest.markers.filter { marker in
            guard marker.previousValue != nil else { return false }
            if marker.flag == .normal { return true }
            guard let previous = previousTest?.markers.first(where: { normalized($0.name) == normalized(marker.name) }) else {
                return false
            }
            return previous.flag != .normal && marker.flag == .normal
        }
    }

    static func getWorseningMarkers(currentTest: BloodTest, previousTest: BloodTest?) -> [BloodMarker] {
        currentTest.markers.filter { marker in
            guard let previous = previousTest?.markers.first(where: { normalized($0.name) == normalized(marker.name) }) else {
                return marker.flag == .low || marker.flag == .high
            }
            return previous.flag == .normal && (marker.flag == .low || marker.flag == .high)
        }
    }

    static func hydratedMarkers(_ draftMarkers: [BloodMarker], previousTests: [BloodTest], testDate: Date, userId: String) -> [BloodMarker] {
        draftMarkers.map { marker in
            let previous = getPreviousMarkerValue(userId: userId, markerName: marker.name, before: testDate, tests: previousTests)
            var updated = marker
            updated.flag = calculateMarkerFlag(value: marker.value, referenceMin: marker.referenceMin, referenceMax: marker.referenceMax)
            updated.previousValue = previous
            updated.trend = calculateTrend(current: marker.value, previous: previous)
            updated.percentChange = calculatePercentChange(current: marker.value, previous: previous)
            return updated
        }
    }

    static func insights(for tests: [BloodTest]) -> [String] {
        guard let latest = tests.sorted(by: { $0.testDate > $1.testDate }).first else {
            return ["Your next blood test comparison will become more accurate after 2+ entries."]
        }

        let outOfRange = getOutOfRangeMarkers(latest).count
        var values: [String] = []

        if outOfRange > 0 {
            values.append("\(outOfRange) markers are outside the lab reference range.")
        } else {
            values.append("No markers in the latest test are outside the entered reference ranges.")
        }

        if let changed = latest.markers.first(where: { $0.trend == .up || $0.trend == .down }) {
            values.append("\(changed.name) has moved \(changed.trend == .up ? "up" : "down") compared with your previous test.")
        }

        let hormoneCount = latest.markers.filter { $0.category == .hormones }.count
        if hormoneCount > 0 {
            values.append("Your hormone panel has \(hormoneCount) tracked markers.")
        }

        if tests.count < 2 {
            values.append("Your next blood test comparison will become more accurate after 2+ entries.")
        }

        return values
    }

    static func normalized(_ value: String) -> String {
        value
            .lowercased()
            .replacingOccurrences(of: "[^a-z0-9]+", with: "", options: .regularExpression)
    }
}

//
//  ScanProjectionEngine.swift
//  AIscend
//
//  Projects where the overall score is heading 30 days out, from the scan trend,
//  routine consistency and (optionally) Apple Health sleep/steps. Pure so it can
//  be unit tested; the result is a motivational estimate, never above potential.
//

import Foundation

struct ScanProjection: Equatable {
    enum Confidence: String {
        case low
        case medium
        case high
    }

    let projectedScore: Double
    let projectedDate: Date
    let confidence: Confidence
}

enum ScanProjectionEngine {
    static let horizonDays = 30
    static let maxDailySlope = 0.25
    /// Used until there are two scans to draw a trend from.
    static let defaultDailySlope = 0.08
    static let trendWindow = 6

    /// - Parameters:
    ///   - points: scan dates and overall scores, any order.
    ///   - potential: the latest scan's potential score; the projection never exceeds it.
    ///   - completionRate: 0…1 share of recent days the routine was completed.
    ///   - lifestyleFactor: 0…1 sleep/steps score from Apple Health, nil when unavailable.
    static func project(
        points: [(date: Date, score: Double)],
        potential: Double?,
        completionRate: Double,
        lifestyleFactor: Double?,
        now: Date = .now
    ) -> ScanProjection? {
        let sorted = points.sorted { $0.date < $1.date }
        guard let latest = sorted.last else { return nil }

        let recent = Array(sorted.suffix(trendWindow))
        let slope: Double
        if recent.count >= 2, let fitted = leastSquaresSlopePerDay(recent) {
            slope = min(max(fitted, 0), maxDailySlope)
        } else {
            slope = defaultDailySlope
        }

        let consistency = min(max(completionRate, 0), 1)
        // Without Health data, assume an average lifestyle rather than penalising.
        let lifestyle = min(max(lifestyleFactor ?? 0.5, 0), 1)
        let multiplier = 0.5 + 0.4 * consistency + 0.1 * lifestyle

        let ceiling = max(potential ?? 100, latest.score)
        let projected = min(ceiling, min(100, latest.score + slope * Double(horizonDays) * multiplier))
        let projectedDate = Calendar.current.date(byAdding: .day, value: horizonDays, to: now) ?? now

        let confidence: ScanProjection.Confidence
        switch sorted.count {
        case ..<3: confidence = .low
        case 3..<5: confidence = .medium
        default: confidence = .high
        }

        return ScanProjection(
            projectedScore: (projected * 10).rounded() / 10,
            projectedDate: projectedDate,
            confidence: confidence
        )
    }

    /// Ordinary least-squares slope of score over days. Nil when all scans share a timestamp.
    static func leastSquaresSlopePerDay(_ points: [(date: Date, score: Double)]) -> Double? {
        guard let origin = points.first?.date, points.count >= 2 else { return nil }
        let xs = points.map { $0.date.timeIntervalSince(origin) / 86_400 }
        let ys = points.map(\.score)
        let n = Double(points.count)
        let meanX = xs.reduce(0, +) / n
        let meanY = ys.reduce(0, +) / n
        var numerator = 0.0
        var denominator = 0.0
        for (x, y) in zip(xs, ys) {
            numerator += (x - meanX) * (y - meanY)
            denominator += (x - meanX) * (x - meanX)
        }
        guard denominator > 0.0001 else { return nil }
        return numerator / denominator
    }
}

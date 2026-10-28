//
//  ScanResultCoverage.swift
//  AIscend
//

import Foundation

/// One-line report of which result sections a scan actually carries data for. Logged with
/// every decoded scan so an empty graph or missing value on a results page can be traced
/// to either the server response or the app's mapping of it.
enum ScanResultCoverage {
    static func summary(for record: PersistedScanRecord) -> String {
        let result = record.payload.result
        let scores = result.scores

        func flag(_ value: Double?) -> String {
            guard let value, value.isFinite else { return "-" }
            return String(format: "%.0f", value)
        }

        let supportedRatios = result.ratioRankings.filter(\.supported).count
        let parts = [
            "overall=\(flag(record.overallScoreValue))",
            "potential=\(flag(record.potentialScoreValue))",
            "eyes=\(flag(scores.eyes))",
            "jaw=\(flag(scores.jaw))",
            "side=\(flag(scores.sideProfile))",
            "skin=\(flag(scores.skin))",
            "landmark_overall=\(flag(result.landmarkAnalysis.overall.score))",
            "landmark_categories=\(result.landmarkAnalysis.categories.count)",
            "ratios=\(supportedRatios)/\(result.ratioRankings.count)",
            "facial_ratios=\(result.facialRatios.count)",
            "front_metrics=\(result.frontProfile.allMetrics.count)",
            "side_metrics=\(result.sideProfile.allMetrics.count)",
            "colour_metrics=\(result.colouring.metrics.count)",
            "skin_details=\(result.skinDetails.count)"
        ]
        return "coverage{" + parts.joined(separator: " ") + "}"
    }
}

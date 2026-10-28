//
//  SkinLabsPresentation.swift
//  AIscend
//

import CoreGraphics
import Foundation

enum SkinScoreStatusTone: String, Hashable, Sendable {
    case excellent
    case good
    case fair
    case attention
    case unavailable
}

struct SkinScoreStatus: Hashable, Sendable {
    let title: String
    let detail: String
    let symbol: String
    let tone: SkinScoreStatusTone
}

struct SkinScoreStatusConfiguration: Hashable, Sendable {
    var excellentMinimum = 90.0
    var goodMinimum = 75.0
    var fairMinimum = 60.0
}

struct SkinScoreStatusService: Sendable {
    let configuration: SkinScoreStatusConfiguration

    init(configuration: SkinScoreStatusConfiguration = SkinScoreStatusConfiguration()) {
        self.configuration = configuration
    }

    func status(for positivePercentage: Double?) -> SkinScoreStatus {
        guard let positivePercentage, positivePercentage.isFinite else {
            return SkinScoreStatus(
                title: "Score unavailable",
                detail: "No reliable metrics were available for an overall score.",
                symbol: "minus.circle",
                tone: .unavailable
            )
        }

        if positivePercentage >= configuration.excellentMinimum {
            return SkinScoreStatus(title: "Excellent", detail: "Your available skin signals are in a strong range.", symbol: "checkmark.seal.fill", tone: .excellent)
        }
        if positivePercentage >= configuration.goodMinimum {
            return SkinScoreStatus(title: "Good", detail: "Most available skin signals are tracking well.", symbol: "checkmark.circle.fill", tone: .good)
        }
        if positivePercentage >= configuration.fairMinimum {
            return SkinScoreStatus(title: "Fair", detail: "Your result highlights a few useful areas to focus on.", symbol: "scope", tone: .fair)
        }
        return SkinScoreStatus(title: "Needs attention", detail: "Your result highlights areas that may benefit from consistent care.", symbol: "exclamationmark.circle.fill", tone: .attention)
    }
}

/// A point supplied by the Vision crop pipeline. Coordinates are normalized to the
/// unmirrored cropped image: (0, 0) is top-left and (1, 1) is bottom-right.
struct SkinFaceRegionAnchor: Identifiable, Hashable, Sendable {
    let region: FaceSkinRegion
    let normalizedX: Double
    let normalizedY: Double
    let confidence: Double

    var id: String { region.backendKey }

    var isReliable: Bool {
        normalizedX.isFinite
            && normalizedY.isFinite
            && (0...1).contains(normalizedX)
            && (0...1).contains(normalizedY)
            && confidence.isFinite
            && confidence >= 0.5
    }
}

enum SkinFaceMapAnchorService {
    /// Keeps precise Vision landmarks when possible, then fills only scored regions with
    /// conservative positions so a transient Vision failure does not blank the face map.
    static func resolvedAnchors(
        detected: [SkinFaceRegionAnchor],
        results: [FaceRegionResult]
    ) -> [SkinFaceRegionAnchor] {
        let resultRegions = Set(results.map(\.region))
        var resolved: [FaceSkinRegion: SkinFaceRegionAnchor] = [:]
        for anchor in detected where anchor.isReliable && resultRegions.contains(anchor.region) {
            if anchor.confidence > (resolved[anchor.region]?.confidence ?? -.infinity) {
                resolved[anchor.region] = anchor
            }
        }

        for result in results where resolved[result.region] == nil {
            guard let point = fallbackPoint(for: result.region) else { continue }
            resolved[result.region] = SkinFaceRegionAnchor(
                region: result.region,
                normalizedX: point.x,
                normalizedY: point.y,
                confidence: 0.5
            )
        }

        return resolved.values.sorted { $0.region.backendKey < $1.region.backendKey }
    }

    private static func fallbackPoint(for region: FaceSkinRegion) -> (x: Double, y: Double)? {
        switch region {
        case .forehead: (0.50, 0.20)
        case .leftCheek: (0.67, 0.54)
        case .rightCheek: (0.33, 0.54)
        case .nose: (0.50, 0.50)
        case .chin: (0.50, 0.77)
        case .leftUnderEye: (0.61, 0.39)
        case .rightUnderEye: (0.39, 0.39)
        case .underEyes, .unknown: nil
        }
    }
}

enum SkinImageLayoutMode: Hashable, Sendable {
    case aspectFit
    case aspectFill
}

enum SkinNormalizedCoordinateMapper {
    static func point(
        for anchor: SkinFaceRegionAnchor,
        imageSize: CGSize,
        containerSize: CGSize,
        mode: SkinImageLayoutMode
    ) -> CGPoint? {
        guard anchor.isReliable,
              imageSize.width > 0,
              imageSize.height > 0,
              containerSize.width > 0,
              containerSize.height > 0
        else { return nil }

        let horizontalScale = containerSize.width / imageSize.width
        let verticalScale = containerSize.height / imageSize.height
        let scale = mode == .aspectFill
            ? max(horizontalScale, verticalScale)
            : min(horizontalScale, verticalScale)
        let renderedSize = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        let origin = CGPoint(
            x: (containerSize.width - renderedSize.width) / 2,
            y: (containerSize.height - renderedSize.height) / 2
        )
        let point = CGPoint(
            x: origin.x + (renderedSize.width * anchor.normalizedX),
            y: origin.y + (renderedSize.height * anchor.normalizedY)
        )

        guard point.x >= 0,
              point.y >= 0,
              point.x <= containerSize.width,
              point.y <= containerSize.height
        else { return nil }
        return point
    }
}

enum SkinComparisonLoadState: Hashable, Sendable {
    case idle
    case loading
    case loaded
    case noPreviousScan
    case failed(message: String)
}

struct SkinHistoryRowPresentation: Hashable, Sendable {
    let overallPercentage: Double?
    let skinAge: Int?
    let primaryConcern: SkinMetric?
    let comparisonSummary: String
}

enum SkinLabsPresentationService {
    static func primaryConcern(in scan: SavedSkinScan) -> SkinMetric? {
        SkinConcernRankingService().topConcerns(for: scan, maximumCount: 1).first
    }

    static func comparison(
        for metricType: SkinMetricType,
        in comparison: SkinScanComparison?
    ) -> SkinMetricComparison? {
        comparison?.metricComparisons.first { $0.metricType == metricType }
    }

    static func metric(for result: FaceRegionResult, in scan: SavedSkinScan) -> SkinMetric? {
        guard let concern = result.primaryConcern else { return nil }
        return scan.metrics.first { $0.type == concern }
    }

    static func previousRegionResult(
        for region: FaceSkinRegion,
        in previousScan: SavedSkinScan?
    ) -> FaceRegionResult? {
        guard let previousScan else { return nil }
        if let exact = previousScan.faceRegionResults.first(where: { $0.region == region }) {
            return exact
        }
        if region == .leftUnderEye || region == .rightUnderEye {
            return previousScan.faceRegionResults.first { $0.region == .underEyes }
        }
        return nil
    }

    static func historyRow(
        scan: SavedSkinScan,
        previousScan: SavedSkinScan?
    ) -> SkinHistoryRowPresentation {
        let overall = SkinOverallScoreService().overallPositivePercentage(for: scan)
        let comparison = previousScan.flatMap {
            SkinScanComparisonService().comparison(current: scan, previous: $0)
        }
        let improved = comparison?.metricComparisons.filter { $0.status == .improved }.count ?? 0
        let worsened = comparison?.metricComparisons.filter { $0.status == .worsened }.count ?? 0
        let summary: String
        if previousScan == nil {
            summary = "No prior comparison"
        } else if improved == 0 && worsened == 0 {
            summary = "No major metric changes"
        } else if improved >= worsened {
            summary = "\(improved) signal\(improved == 1 ? "" : "s") improved"
        } else {
            summary = "\(worsened) signal\(worsened == 1 ? "" : "s") needs attention"
        }
        return SkinHistoryRowPresentation(
            overallPercentage: overall,
            skinAge: scan.estimatedSkinAge.map { Int($0.rounded()) },
            primaryConcern: primaryConcern(in: scan),
            comparisonSummary: summary
        )
    }

    static func changeDescription(_ comparison: SkinMetricComparison?) -> String {
        guard let comparison else { return "No prior comparison available" }
        switch comparison.status {
        case .improved:
            let amount = abs(comparison.improvement ?? 0).formatted(.number.precision(.fractionLength(1)))
            return "Improved by \(amount) severity points"
        case .worsened:
            let amount = abs(comparison.improvement ?? 0).formatted(.number.precision(.fractionLength(1)))
            return "Increased by \(amount) severity points"
        case .unchanged:
            return "No major change since the previous scan"
        case .notComparable:
            return "Not comparable with the previous scan"
        }
    }
}

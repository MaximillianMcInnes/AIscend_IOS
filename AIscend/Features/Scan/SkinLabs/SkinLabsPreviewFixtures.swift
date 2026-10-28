//
//  SkinLabsPreviewFixtures.swift
//  AIscend
//

#if DEBUG
import SwiftUI

enum SkinLabsPreviewFixtures {
    static let previous = scan(
        id: "preview-previous",
        daysAgo: 35,
        metrics: [
            metric(.acne, raw: 7.0, severity: .severe),
            metric(.texture, raw: 6.1, severity: .moderate),
            metric(.redness, raw: 4.2, severity: .moderate),
            metric(.darkCircles, raw: 5.5, severity: .moderate)
        ],
        skinAge: 25,
        includeRegions: true
    )

    static let improved = scan(
        id: "preview-improved",
        daysAgo: 0,
        metrics: [
            metric(.acne, raw: 4.8, severity: .moderate),
            metric(.texture, raw: 4.7, severity: .moderate),
            metric(.redness, raw: 4.1, severity: .moderate),
            metric(.darkCircles, raw: 4.9, severity: .moderate),
            metric(.pores, raw: 3.4, severity: .mild)
        ],
        skinAge: 22,
        includeRegions: true
    )

    static let first = scan(
        id: "preview-first",
        daysAgo: 0,
        metrics: [
            metric(.acne, raw: 3.2, severity: .mild),
            metric(.texture, raw: 4.1, severity: .moderate),
            metric(.pores, raw: 4.8, severity: .moderate)
        ],
        skinAge: 23,
        includeRegions: true
    )

    static let worsening = scan(
        id: "preview-worsening",
        daysAgo: 0,
        metrics: [
            metric(.acne, raw: 8.2, severity: .severe),
            metric(.texture, raw: 6.8, severity: .severe),
            metric(.redness, raw: 5.4, severity: .moderate)
        ],
        skinAge: 27,
        includeRegions: true
    )

    static let partial = scan(
        id: "preview-partial",
        daysAgo: 0,
        metrics: [
            metric(.acne, raw: 4.2, severity: .moderate),
            SkinMetric(type: .pores, rawSeverityScore: nil, severity: .unknown("unavailable"), scorerFailed: true),
            metric(.redness, raw: 2.8, severity: .mild)
        ],
        skinAge: 22,
        includeRegions: true,
        warnings: [SkinScanWarning(code: "partial_scorer", message: "The pores scorer did not return a reliable result.")]
    )

    static let missingAge = scan(
        id: "preview-no-age",
        daysAgo: 0,
        metrics: improved.metrics,
        skinAge: nil,
        includeRegions: true
    )

    static let missingRegions = scan(
        id: "preview-no-regions",
        daysAgo: 0,
        metrics: improved.metrics,
        skinAge: 22,
        includeRegions: false
    )

    static var improvementComparison: SkinScanComparison? {
        SkinScanComparisonService().comparison(current: improved, previous: previous)
    }

    static var worseningComparison: SkinScanComparison? {
        SkinScanComparisonService().comparison(current: worsening, previous: previous)
    }

    static let anchors: [SkinFaceRegionAnchor] = [
        SkinFaceRegionAnchor(region: .forehead, normalizedX: 0.50, normalizedY: 0.20, confidence: 0.96),
        SkinFaceRegionAnchor(region: .leftCheek, normalizedX: 0.67, normalizedY: 0.52, confidence: 0.94),
        SkinFaceRegionAnchor(region: .rightCheek, normalizedX: 0.33, normalizedY: 0.52, confidence: 0.94),
        SkinFaceRegionAnchor(region: .nose, normalizedX: 0.50, normalizedY: 0.51, confidence: 0.98),
        SkinFaceRegionAnchor(region: .chin, normalizedX: 0.50, normalizedY: 0.77, confidence: 0.93),
        SkinFaceRegionAnchor(region: .leftUnderEye, normalizedX: 0.61, normalizedY: 0.40, confidence: 0.91),
        SkinFaceRegionAnchor(region: .rightUnderEye, normalizedX: 0.39, normalizedY: 0.40, confidence: 0.91)
    ]

    private static func metric(
        _ type: SkinMetricType,
        raw: Double,
        severity: SkinSeverity
    ) -> SkinMetric {
        let configuration = SkinMetricCatalog.configuration(for: type)
        return SkinMetric(
            type: type,
            rawSeverityScore: raw,
            severity: severity,
            coveragePercentage: raw * 2.1,
            confidence: 0.92,
            explanation: configuration.explanationFallback,
            recommendation: configuration.recommendationFallback
        )
    }

    private static func scan(
        id: String,
        daysAgo: Int,
        metrics: [SkinMetric],
        skinAge: Double?,
        includeRegions: Bool,
        warnings: [SkinScanWarning] = []
    ) -> SavedSkinScan {
        let acne = metrics.first { $0.type == .acne }
        let texture = metrics.first { $0.type == .texture }
        let regions: [FaceRegionResult] = includeRegions ? [
            FaceRegionResult(region: .forehead, primaryConcern: .texture, rawSeverityScore: texture?.rawSeverityScore, severity: texture?.severity ?? .unknown("unknown"), confidence: 0.92),
            FaceRegionResult(region: .leftCheek, primaryConcern: .acne, rawSeverityScore: acne?.rawSeverityScore, severity: acne?.severity ?? .unknown("unknown"), confidence: 0.93),
            FaceRegionResult(region: .rightCheek, primaryConcern: .redness, rawSeverityScore: metrics.first { $0.type == .redness }?.rawSeverityScore, severity: .moderate, confidence: 0.9),
            FaceRegionResult(region: .nose, primaryConcern: .pores, rawSeverityScore: metrics.first { $0.type == .pores }?.rawSeverityScore, severity: .mild, confidence: 0.88),
            FaceRegionResult(region: .chin, primaryConcern: .acne, rawSeverityScore: acne?.rawSeverityScore, severity: acne?.severity ?? .unknown("unknown"), confidence: 0.91),
            FaceRegionResult(region: .underEyes, primaryConcern: .darkCircles, rawSeverityScore: metrics.first { $0.type == .darkCircles }?.rawSeverityScore, severity: .moderate, confidence: 0.9)
        ] : []

        return SavedSkinScan(
            scanID: id,
            userUID: "preview-user",
            createdAt: Calendar.current.date(byAdding: .day, value: -daysAgo, to: .now) ?? .now,
            originalImageURL: nil,
            improvedImageURL: nil,
            metrics: metrics,
            estimatedSkinAge: skinAge,
            faceRegionResults: regions,
            warnings: warnings,
            modelVersions: [:],
            processingVersion: "preview",
            processingTimeMilliseconds: 1_200,
            appVersion: "preview",
            source: "development-preview",
            captureType: "preview"
        )
    }
}

private struct SkinLabsResultFixtureView: View {
    let scan: SavedSkinScan
    let previous: SavedSkinScan?
    let comparison: SkinScanComparison?
    let saveState: SkinScanSaveState
    var dynamicTypeSize: DynamicTypeSize = .large
    @State private var selectedRegion: FaceSkinRegion?

    var body: some View {
        SkinLabsResultContent(
            scan: scan,
            previousScan: previous,
            comparison: comparison,
            comparisonState: previous == nil ? .noPreviousScan : .loaded,
            saveState: saveState,
            actualAge: 24,
            facePresentation: nil,
            regionAnchors: SkinLabsPreviewFixtures.anchors,
            visionState: .ready,
            selectedRegion: $selectedRegion,
            userID: nil,
            isPastScan: false,
            onRetrySave: {},
            onStartScan: {},
            onOpenHistory: {},
            onOpenComparison: {},
            onOpenRoutine: {},
            onImageState: { _ in },
            onPreviewState: { _ in }
        )
        .environment(\.dynamicTypeSize, dynamicTypeSize)
        .preferredColorScheme(.dark)
    }
}

#Preview("1 — No scans") {
    ZStack {
        AIscendBackdrop()
        ScrollView {
            VStack(spacing: AIscendTheme.Spacing.large) {
                SkinLabsIdentityHeader()
                SkinLabsEmptyState()
            }
            .padding(AIscendTheme.Spacing.screenInset)
        }
    }
    .preferredColorScheme(.dark)
}

#Preview("2 — First scan") {
    SkinLabsResultFixtureView(scan: SkinLabsPreviewFixtures.first, previous: nil, comparison: nil, saveState: .saved)
}

#Preview("3 — Meaningful improvement") {
    SkinLabsResultFixtureView(scan: SkinLabsPreviewFixtures.improved, previous: SkinLabsPreviewFixtures.previous, comparison: SkinLabsPreviewFixtures.improvementComparison, saveState: .saved)
}

#Preview("4 — Worsening") {
    SkinLabsResultFixtureView(scan: SkinLabsPreviewFixtures.worsening, previous: SkinLabsPreviewFixtures.previous, comparison: SkinLabsPreviewFixtures.worseningComparison, saveState: .saved)
}

#Preview("5 — Partial scorer failure") {
    SkinLabsResultFixtureView(scan: SkinLabsPreviewFixtures.partial, previous: nil, comparison: nil, saveState: .saved)
}

#Preview("6 — Missing improved image") {
    ZStack {
        AIscendBackdrop()
        SkinLabsImageRevealComparison(originalURL: nil, previewURL: nil, onOriginalState: { _ in }, onPreviewState: { _ in })
            .padding()
    }
    .preferredColorScheme(.dark)
}

#Preview("7 — Missing skin age") {
    SkinLabsResultFixtureView(scan: SkinLabsPreviewFixtures.missingAge, previous: nil, comparison: nil, saveState: .saved)
}

#Preview("8 — Missing region results") {
    SkinLabsResultFixtureView(scan: SkinLabsPreviewFixtures.missingRegions, previous: nil, comparison: nil, saveState: .saved)
}

#Preview("9 — Saving") {
    ZStack {
        AIscendBackdrop()
        SkinLabsSaveStatus(state: .saving, onRetry: {}).padding()
    }
    .preferredColorScheme(.dark)
}

#Preview("10 — Save failure") {
    ZStack {
        AIscendBackdrop()
        SkinLabsSaveStatus(state: .failed(message: "Your result is visible, but it could not be saved."), onRetry: {}).padding()
    }
    .preferredColorScheme(.dark)
}

#Preview("11 — Dark mode home") {
    ZStack {
        AIscendBackdrop()
        ScrollView {
            SkinLabsHomeSummary(
                scan: SkinLabsPreviewFixtures.improved,
                previousScan: SkinLabsPreviewFixtures.previous,
                comparison: SkinLabsPreviewFixtures.improvementComparison,
                actualAge: 24,
                onViewResult: {}
            )
            .padding()
        }
    }
    .preferredColorScheme(.dark)
}

#Preview("12 — Large Dynamic Type") {
    SkinLabsResultFixtureView(
        scan: SkinLabsPreviewFixtures.improved,
        previous: SkinLabsPreviewFixtures.previous,
        comparison: SkinLabsPreviewFixtures.improvementComparison,
        saveState: .saved,
        dynamicTypeSize: .accessibility3
    )
}
#endif

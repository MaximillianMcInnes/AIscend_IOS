//
//  SkinLabsComponents.swift
//  AIscend
//

import SwiftUI
import UIKit

struct SkinLabsLoadingPanel: View {
    let title: String
    let detail: String
    let symbol: String

    var body: some View {
        DashboardGlassCard(tone: .subtle) {
            HStack(spacing: AIscendTheme.Spacing.medium) {
                SwiftUI.ProgressView()
                    .tint(AIscendTheme.Colors.accentMint)
                    .controlSize(.large)
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                    Label(title, systemImage: symbol)
                        .aiscendTextStyle(.cardTitle)
                    Text(detail)
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                }
            }
            .accessibilityElement(children: .combine)
        }
    }
}

struct SkinLabsIdentityHeader: View {
    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            AIscendBadge(title: "Skin intelligence", symbol: "scope", style: .accent)
            AIscendSectionHeader(
                title: "Skin Labs",
                subtitle: "A visual read of the skin signals measured by your AIscend scan—designed for progress, not diagnosis.",
                prominence: .hero
            )
        }
        .accessibilityElement(children: .combine)
    }
}

struct SkinLabsEmptyState: View {
    let onStartScan: () -> Void

    var body: some View {
        DashboardGlassCard(tone: .hero) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                AIscendIconOrb(symbol: "face.smiling.inverse", accent: .mint, size: 58)
                AIscendSectionHeader(
                    eyebrow: "Your baseline",
                    title: "See what your scan measures",
                    subtitle: "Skin Labs can organise available signals such as acne, texture, redness, pores, pigmentation and under-eye appearance into one private progress view."
                )
                Label("Your scan images and results stay linked to your authenticated account.", systemImage: "lock.shield.fill")
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                Button(action: onStartScan) {
                    AIscendButtonLabel(title: "Start Skin Scan", leadingSymbol: "camera.aperture", trailingSymbol: "arrow.right")
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
            }
        }
    }
}

struct SkinLabsHomeSummary: View {
    let scan: SavedSkinScan
    let previousScan: SavedSkinScan?
    let comparison: SkinScanComparison?
    let actualAge: Int?
    let onViewResult: () -> Void
    let onStartScan: () -> Void

    private var overall: Double? { SkinOverallScoreService().overallPositivePercentage(for: scan) }
    private var status: SkinScoreStatus { SkinScoreStatusService().status(for: overall) }
    private var concern: SkinMetric? { SkinLabsPresentationService.primaryConcern(in: scan) }
    private var improvement: SkinMetricImprovement? { comparison?.meaningfulImprovements.first }

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            DashboardGlassCard(tone: .hero) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                            Text("LATEST SCAN")
                                .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.accentGlow)
                            Text(scan.createdAt.formatted(date: .long, time: .omitted))
                                .aiscendTextStyle(.sectionTitle)
                            Label(status.title, systemImage: status.symbol)
                                .aiscendTextStyle(.secondaryBody, color: statusColor(status.tone))
                        }
                        Spacer(minLength: AIscendTheme.Spacing.small)
                        SkinLabsScoreRing(score: overall, size: 92)
                    }

                    SkinLabsSummaryBento(
                        scan: scan,
                        concern: concern,
                        improvement: improvement,
                        actualAge: actualAge
                    )

                    Button(action: onViewResult) {
                        AIscendButtonLabel(title: "View Full Analysis", leadingSymbol: "scope", trailingSymbol: "arrow.right")
                    }
                    .buttonStyle(AIscendButtonStyle(variant: .primary))

                    Button(action: onStartScan) {
                        AIscendButtonLabel(title: "Scan Again", leadingSymbol: "camera.aperture")
                    }
                    .buttonStyle(AIscendButtonStyle(variant: .secondary))
                }
            }
        }
    }
}

private struct SkinLabsSummaryBento: View {
    let scan: SavedSkinScan
    let concern: SkinMetric?
    let improvement: SkinMetricImprovement?
    let actualAge: Int?

    private let columns = [GridItem(.flexible()), GridItem(.flexible())]

    var body: some View {
        LazyVGrid(columns: columns, alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            summaryTile(
                eyebrow: "Skin age",
                value: scan.estimatedSkinAge.map { "\(Int($0.rounded()))" } ?? "—",
                detail: SkinAgePresentationService.wording(estimatedSkinAge: scan.estimatedSkinAge, actualAge: actualAge) ?? "Not available",
                symbol: "calendar.badge.clock"
            )
            summaryTile(
                eyebrow: "Main concern",
                value: concern.map { SkinMetricCatalog.configuration(for: $0.type).displayName } ?? "Unavailable",
                detail: concern?.severity.rawValue.capitalized ?? "No reliable signal",
                symbol: "scope"
            )
            .gridCellColumns(2)
            summaryTile(
                eyebrow: "Biggest improvement",
                value: improvement.map { SkinMetricCatalog.configuration(for: $0.metricType).displayName } ?? "No major change",
                detail: improvement.map { "\(Int($0.improvementPercentage.rounded()))% improvement" } ?? "Compare again after your next scan",
                symbol: improvement == nil ? "minus.circle" : "arrow.down.right.circle.fill"
            )
            .gridCellColumns(2)
        }
    }

    private func summaryTile(eyebrow: String, value: String, detail: String, symbol: String) -> some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
            Label(eyebrow, systemImage: symbol)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
            Text(value)
                .aiscendTextStyle(.cardTitle)
                .lineLimit(2)
                .minimumScaleFactor(0.82)
            Text(detail)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
        .padding(AIscendTheme.Spacing.medium)
        .aiscendPanel(.muted)
        .accessibilityElement(children: .combine)
    }
}

struct SkinLabsHistoryPreview: View {
    let scans: [SavedSkinScan]
    let onSelect: (SavedSkinScan) -> Void
    let onOpenHistory: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            DashboardSectionHeading(
                eyebrow: "Timeline",
                title: "Scan history",
                subtitle: "Revisit past scans or compare them with the scan immediately before."
            )
            ForEach(Array(scans.prefix(3).enumerated()), id: \.element.id) { index, scan in
                Button { onSelect(scan) } label: {
                    SkinLabsHistoryRow(
                        scan: scan,
                        previousScan: scans.dropFirst(index + 1).first
                    )
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens this historical skin scan")
            }
            Button(action: onOpenHistory) {
                AIscendButtonLabel(title: "View All Scans", leadingSymbol: "clock.arrow.circlepath", trailingSymbol: "arrow.right")
            }
            .buttonStyle(AIscendButtonStyle(variant: .secondary))
        }
    }
}

struct SkinLabsHistoryRow: View {
    let scan: SavedSkinScan
    let previousScan: SavedSkinScan?

    private var presentation: SkinHistoryRowPresentation {
        SkinLabsPresentationService.historyRow(scan: scan, previousScan: previousScan)
    }

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.medium) {
            SkinLabsThumbnail(url: scan.originalImageURL)
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                Text(scan.createdAt.formatted(date: .abbreviated, time: .omitted))
                    .aiscendTextStyle(.cardTitle)
                if let concern = presentation.primaryConcern {
                    Text("Focus: \(SkinMetricCatalog.configuration(for: concern.type).displayName)")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                }
                Text(presentation.comparisonSummary)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
            }
            Spacer(minLength: AIscendTheme.Spacing.xSmall)
            VStack(alignment: .trailing, spacing: AIscendTheme.Spacing.xxSmall) {
                Text(presentation.overallPercentage.map { "\(Int($0.rounded()))" } ?? "—")
                    .aiscendTextStyle(.metricCompact)
                    .monospacedDigit()
                Text("/ 100")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                if let skinAge = presentation.skinAge {
                    Text("Skin age \(skinAge)")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                }
            }
            Image(systemName: "chevron.right")
                .foregroundStyle(AIscendTheme.Colors.textMuted)
        }
        .padding(AIscendTheme.Spacing.medium)
        .aiscendPanel(.standard)
        .accessibilityElement(children: .combine)
    }
}

struct SkinLabsThumbnail: View {
    let url: URL?
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.small, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceMuted)
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Image(systemName: url == nil ? "photo.badge.exclamationmark" : "photo")
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
            }
        }
        .frame(width: 64, height: 76)
        .clipShape(RoundedRectangle(cornerRadius: AIscendTheme.Radius.small, style: .continuous))
        .accessibilityHidden(true)
        .task(id: url) {
            image = await SkinLabsImageLoading.load(url: url, maxPixelDimension: 320)
        }
    }
}

struct SkinLabsFaceHero: View {
    let scan: SavedSkinScan
    let saveState: SkinScanSaveState
    let facePresentation: ProcessedFacePresentation?
    let regionAnchors: [SkinFaceRegionAnchor]
    let visionState: SkinVisionProcessingState
    let comparison: SkinScanComparison?
    @Binding var selectedRegion: FaceSkinRegion?
    let onImageState: (SkinImageLoadingState) -> Void

    @State private var image: UIImage?

    private var presentedImage: UIImage? {
        facePresentation.map { UIImage(cgImage: $0.displayImage) } ?? image
    }

    private var visualResults: [FaceRegionResult] {
        SkinRegionPresentationService.visualResults(from: scan.faceRegionResults)
    }

    var body: some View {
        DashboardGlassCard(tone: .hero) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                        AIscendBadge(title: "Current scan", symbol: "scope", style: .accent)
                        Text(scan.createdAt.formatted(date: .long, time: .shortened))
                            .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    }
                    Spacer()
                    SkinLabsCompactSaveBadge(state: saveState)
                }

                InteractiveSkinFaceView(
                    image: presentedImage,
                    regionPoints: regionAnchors,
                    regionResults: visualResults,
                    comparison: comparison,
                    contentMode: .aspectFill,
                    sourceAvailable: scan.originalImageURL != nil,
                    selectedRegion: $selectedRegion
                )
                .aspectRatio(4.0 / 5.0, contentMode: .fit)
                .accessibilityLabel("Cropped face image from the current skin scan")

                SkinLabsVisionStatus(state: visionState, hasAnchors: regionAnchors.contains(where: \.isReliable))

                if regionAnchors.isEmpty && !visualResults.isEmpty {
                    SkinLabsRegionFallbackPicker(results: visualResults, selectedRegion: $selectedRegion)
                }
            }
        }
        .task(id: scan.originalImageURL) {
            guard facePresentation == nil else {
                onImageState(.loaded)
                return
            }
            guard let url = scan.originalImageURL else {
                onImageState(.missing)
                image = nil
                return
            }
            onImageState(.loading)
            image = await SkinLabsImageLoading.load(url: url, maxPixelDimension: 1_400)
            onImageState(image == nil ? .failed(message: "The analysis image could not be loaded.") : .loaded)
        }
    }
}

/// A presentation-only overlay. All Vision and image processing happens before this view receives data.
struct InteractiveSkinFaceView: View {
    let image: UIImage?
    let regionPoints: [SkinFaceRegionAnchor]
    let regionResults: [FaceRegionResult]
    let comparison: SkinScanComparison?
    let contentMode: SkinImageLayoutMode
    let sourceAvailable: Bool
    @Binding var selectedRegion: FaceSkinRegion?

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                    .fill(AIscendTheme.Colors.surfaceMuted)
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(contentMode: contentMode == .aspectFit ? .fit : .fill)
                        .frame(width: proxy.size.width, height: proxy.size.height)
                    ForEach(regionPoints.filter(\.isReliable)) { anchor in
                        if let result = regionResults.first(where: { $0.region == anchor.region }),
                           let point = SkinNormalizedCoordinateMapper.point(
                               for: anchor,
                               imageSize: image.size,
                               containerSize: proxy.size,
                               mode: contentMode
                           ) {
                            SkinLabsRegionDot(
                                result: result,
                                comparison: result.primaryConcern.flatMap {
                                    SkinLabsPresentationService.comparison(for: $0, in: comparison)
                                },
                                isSelected: selectedRegion == result.region
                            ) {
                                selectedRegion = selectedRegion == result.region ? nil : result.region
                            }
                            .position(point)
                        }
                    }
                } else if !sourceAvailable {
                    SkinLabsImageUnavailable(title: "Analysis image unavailable", symbol: "photo.badge.exclamationmark")
                } else {
                    SkinLabsLoadingLabel(title: "Preparing your scan", detail: "Loading the analysis image")
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous))
        }
    }
}

private struct SkinLabsRegionDot: View {
    let result: FaceRegionResult
    let comparison: SkinMetricComparison?
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .strokeBorder(.white.opacity(isSelected ? 1 : 0.8), lineWidth: isSelected ? 3 : 2)
                    .frame(width: 34, height: 34)
                Circle()
                    .fill(severityColor(result.severity))
                    .frame(width: 22, height: 22)
                Image(systemName: severitySymbol(result.severity))
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Color.black.opacity(0.74))
            }
            .frame(width: 44, height: 44)
            .background(Circle().fill(Color.black.opacity(isSelected ? 0.34 : 0.18)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(regionAccessibilityLabel(result: result, comparison: comparison))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityHint("Opens region details")
    }
}

private struct SkinLabsRegionFallbackPicker: View {
    let results: [FaceRegionResult]
    @Binding var selectedRegion: FaceSkinRegion?

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
            Text("REGION RESULTS")
                .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.textMuted)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: AIscendTheme.Spacing.xSmall) {
                    ForEach(results) { result in
                        Button {
                            selectedRegion = result.region
                        } label: {
                            Label(result.region.displayName, systemImage: severitySymbol(result.severity))
                                .frame(minHeight: 44)
                        }
                        .buttonStyle(AIscendButtonStyle(variant: selectedRegion == result.region ? .primary : .secondary))
                    }
                }
            }
        }
    }
}

struct SkinLabsScoreSummary: View {
    let scan: SavedSkinScan
    let actualAge: Int?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var overall: Double? { SkinOverallScoreService().overallPositivePercentage(for: scan) }
    private var status: SkinScoreStatus { SkinScoreStatusService().status(for: overall) }

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(spacing: AIscendTheme.Spacing.small) { summaryCells }
            } else {
                HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) { summaryCells }
            }
        }
    }

    @ViewBuilder
    private var summaryCells: some View {
        summaryCell(
            eyebrow: "Overall score",
            value: overall.map { "\(Int($0.rounded())) / 100" } ?? "Unavailable",
            detail: status.title,
            symbol: status.symbol
        )
        summaryCell(
            eyebrow: "Skin age",
            value: scan.estimatedSkinAge.map { "\(Int($0.rounded()))" } ?? "Unavailable",
            detail: SkinAgePresentationService.wording(estimatedSkinAge: scan.estimatedSkinAge, actualAge: actualAge) ?? "Not measured",
            symbol: "calendar.badge.clock"
        )
    }

    private func summaryCell(eyebrow: String, value: String, detail: String, symbol: String) -> some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
            Label(eyebrow, systemImage: symbol)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
            Text(value)
                .aiscendTextStyle(.metricCompact)
                .monospacedDigit()
                .minimumScaleFactor(0.72)
                .lineLimit(1)
            Text(detail)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .padding(AIscendTheme.Spacing.medium)
        .aiscendPanel(.standard)
        .accessibilityElement(children: .combine)
    }
}

struct SkinLabsPrimaryConcern: View {
    let scan: SavedSkinScan
    let comparison: SkinScanComparison?

    private var metric: SkinMetric? { SkinLabsPresentationService.primaryConcern(in: scan) }

    var body: some View {
        if let metric {
            let config = SkinMetricCatalog.configuration(for: metric.type)
            DashboardGlassCard(tone: .premium) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                    HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                        AIscendIconOrb(symbol: config.symbol, accent: .dawn, size: 48)
                        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                            Text("PRIMARY CONCERN")
                                .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.accentAmber)
                            Text(config.displayName)
                                .aiscendTextStyle(.sectionTitle)
                        }
                        Spacer()
                        SkinLabsPositiveScorePill(metric: metric)
                    }
                    Text(metric.explanation ?? config.explanationFallback)
                        .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                    HStack(spacing: AIscendTheme.Spacing.small) {
                        SkinLabsSeverityBadge(severity: metric.severity)
                        Text(metric.rawSeverityScore.map { "Raw severity \($0.formatted(.number.precision(.fractionLength(1)))) / 10" } ?? "Raw severity unavailable")
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                    }
                    Label(
                        SkinLabsPresentationService.changeDescription(
                            SkinLabsPresentationService.comparison(for: metric.type, in: comparison)
                        ),
                        systemImage: comparisonSymbol(
                            SkinLabsPresentationService.comparison(for: metric.type, in: comparison)?.status
                        )
                    )
                    .aiscendTextStyle(.secondaryBody, color: comparisonColor(
                        SkinLabsPresentationService.comparison(for: metric.type, in: comparison)?.status
                    ))
                    if let recommendation = metric.recommendation ?? Optional(config.recommendationFallback) {
                        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                            Text("USEFUL NEXT STEP")
                                .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.textMuted)
                            Text(recommendation)
                                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                        }
                    }
                }
            }
        }
    }
}

struct SkinLabsImprovementSection: View {
    let comparison: SkinScanComparison?
    let onOpenComparison: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            DashboardSectionHeading(
                eyebrow: "Progress",
                title: "Your biggest improvements",
                subtitle: "Only meaningful changes in concerns that previously ranked among your worst signals appear here."
            )
            if let improvements = comparison?.meaningfulImprovements, !improvements.isEmpty {
                ForEach(improvements.prefix(3)) { improvement in
                    SkinLabsImprovementRow(improvement: improvement)
                }
            } else {
                DashboardGlassCard(tone: .subtle) {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                        Label("No major change yet", systemImage: "minus.circle")
                            .aiscendTextStyle(.cardTitle)
                        Text("Skin changes can take time. Keep following your routine and compare again after your next scan.")
                            .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    }
                }
            }
            if comparison != nil, let onOpenComparison {
                Button(action: onOpenComparison) {
                    AIscendButtonLabel(title: "Open Comparison Detail", leadingSymbol: "arrow.left.arrow.right", trailingSymbol: "arrow.right")
                }
                .buttonStyle(AIscendButtonStyle(variant: .secondary))
            }
        }
    }
}

private struct SkinLabsImprovementRow: View {
    let improvement: SkinMetricImprovement

    var body: some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
            AIscendIconOrb(
                symbol: SkinMetricCatalog.configuration(for: improvement.metricType).symbol,
                accent: .mint,
                size: 44
            )
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                Text(SkinMetricCatalog.configuration(for: improvement.metricType).displayName)
                    .aiscendTextStyle(.cardTitle)
                Text("Severity reduced from \(improvement.previousRawSeverity.formatted(.number.precision(.fractionLength(1)))) to \(improvement.currentRawSeverity.formatted(.number.precision(.fractionLength(1))))")
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                Text("\(Int(improvement.improvementPercentage.rounded()))% improvement")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentMint)
            }
            Spacer()
            Image(systemName: "arrow.down.right.circle.fill")
                .foregroundStyle(AIscendTheme.Colors.accentMint)
        }
        .padding(AIscendTheme.Spacing.medium)
        .aiscendPanel(.standard)
        .accessibilityElement(children: .combine)
    }
}

struct SkinLabsConcernsSection: View {
    let metrics: [SkinMetric]
    let comparison: SkinScanComparison?

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            DashboardSectionHeading(
                eyebrow: "Current scan",
                title: "Top current concerns",
                subtitle: "Ranked by severity, confidence and configured display priority."
            )
            if metrics.isEmpty {
                AIscendLabStatusCard(
                    title: "No reliable concerns available",
                    detail: "Valid metrics remain visible below, but no reliable priority list could be created.",
                    symbol: "info.circle.fill",
                    accent: .sky
                )
            } else {
                ForEach(Array(metrics.prefix(3).enumerated()), id: \.element.id) { index, metric in
                    SkinLabsConcernRow(
                        rank: index + 1,
                        metric: metric,
                        comparison: SkinLabsPresentationService.comparison(for: metric.type, in: comparison)
                    )
                }
            }
        }
    }
}

private struct SkinLabsConcernRow: View {
    let rank: Int
    let metric: SkinMetric
    let comparison: SkinMetricComparison?

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            HStack(spacing: AIscendTheme.Spacing.medium) {
                Text("\(rank)")
                    .aiscendTextStyle(.cardTitle)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(AIscendTheme.Colors.surfaceHighlight))
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                    Text(SkinMetricCatalog.configuration(for: metric.type).displayName)
                        .aiscendTextStyle(.cardTitle)
                    Text(metric.explanation ?? SkinMetricCatalog.configuration(for: metric.type).explanationFallback)
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                        .lineLimit(2)
                }
                Spacer(minLength: AIscendTheme.Spacing.xSmall)
                SkinLabsPositiveScorePill(metric: metric)
            }
            if let progress = metric.positiveDisplayScore.map({ $0 / 10 }) {
                SkinLabsProgressBar(progress: progress, label: SkinMetricCatalog.configuration(for: metric.type).displayName)
            }
            HStack {
                SkinLabsSeverityBadge(severity: metric.severity)
                Spacer()
                Label(
                    SkinLabsPresentationService.changeDescription(comparison),
                    systemImage: comparisonSymbol(comparison?.status)
                )
                .aiscendTextStyle(.caption, color: comparisonColor(comparison?.status))
            }
        }
        .padding(AIscendTheme.Spacing.medium)
        .aiscendPanel(.standard)
        .accessibilityElement(children: .combine)
    }
}

struct SkinLabsImageRevealComparison: View {
    enum DisplayMode: String, CaseIterable, Identifiable {
        case original = "Original"
        case split = "Split view"
        case preview = "Preview"
        var id: String { rawValue }
    }

    let originalURL: URL?
    let previewURL: URL?
    let onOriginalState: (SkinImageLoadingState) -> Void
    let onPreviewState: (SkinImageLoadingState) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var originalImage: UIImage?
    @State private var previewImage: UIImage?
    @State private var mode: DisplayMode = .split
    @State private var splitFraction = 0.5

    var body: some View {
        DashboardGlassCard(tone: .premium) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                DashboardSectionHeading(
                    eyebrow: "Visual preview",
                    title: "Original versus preview",
                    subtitle: "Drag the handle to compare the two images."
                )

                Picker("Comparison view", selection: $mode) {
                    ForEach(DisplayMode.allCases) { mode in Text(mode.rawValue).tag(mode) }
                }
                .pickerStyle(.segmented)
                .accessibilityHint("Choose the original image, split comparison, or visual preview")

                comparisonCanvas

                Label("This preview illustrates a possible visual outcome and is not a guaranteed result.", systemImage: "info.circle.fill")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .task(id: originalURL) {
            guard let originalURL else {
                originalImage = nil
                onOriginalState(.missing)
                return
            }
            onOriginalState(.loading)
            originalImage = await SkinLabsImageLoading.load(url: originalURL, maxPixelDimension: 1_400)
            onOriginalState(originalImage == nil ? .failed(message: "Original image unavailable") : .loaded)
        }
        .task(id: previewURL) {
            guard let previewURL else {
                previewImage = nil
                onPreviewState(.missing)
                return
            }
            onPreviewState(.loading)
            previewImage = await SkinLabsImageLoading.load(url: previewURL, maxPixelDimension: 1_400)
            onPreviewState(previewImage == nil ? .failed(message: "Visual preview unavailable") : .loaded)
        }
    }

    @ViewBuilder
    private var comparisonCanvas: some View {
        if let originalImage {
            if previewURL == nil || previewImage == nil {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                    Image(uiImage: originalImage)
                        .resizable()
                        .scaledToFill()
                        .frame(maxWidth: .infinity)
                        .aspectRatio(0.86, contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous))
                        .accessibilityLabel("Original skin scan image")
                    Label(
                        previewURL == nil ? "A visual preview was not included with this scan." : "The visual preview could not be loaded.",
                        systemImage: "photo.badge.exclamationmark"
                    )
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                }
            } else if let previewImage {
                GeometryReader { proxy in
                    let visibleFraction = mode == .original ? 0 : (mode == .preview ? 1 : splitFraction)
                    ZStack(alignment: .leading) {
                        Image(uiImage: originalImage)
                            .resizable()
                            .scaledToFill()
                            .frame(width: proxy.size.width, height: proxy.size.height)
                        Image(uiImage: previewImage)
                            .resizable()
                            .scaledToFill()
                            .frame(width: proxy.size.width, height: proxy.size.height)
                            .mask(alignment: .leading) {
                                Rectangle().frame(width: proxy.size.width * visibleFraction)
                            }
                        comparisonLabels
                        if mode == .split {
                            SkinLabsRevealHandle()
                                .position(x: proxy.size.width * splitFraction, y: proxy.size.height / 2)
                                .gesture(
                                    DragGesture(minimumDistance: 0)
                                        .onChanged { value in
                                            splitFraction = min(max(value.location.x / max(proxy.size.width, 1), 0), 1)
                                        }
                                )
                        }
                    }
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0).onChanged { value in
                            guard mode == .split else { return }
                            splitFraction = min(max(value.location.x / max(proxy.size.width, 1), 0), 1)
                        }
                    )
                    .clipShape(RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous))
                    .animation(reduceMotion ? nil : AIscendTheme.Motion.soft, value: mode)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Original and visual preview image comparison")
                    .accessibilityValue("Preview visible \(Int(visibleFraction * 100)) percent")
                    .accessibilityAdjustableAction { direction in
                        guard mode == .split else { return }
                        switch direction {
                        case .increment: splitFraction = min(splitFraction + 0.1, 1)
                        case .decrement: splitFraction = max(splitFraction - 0.1, 0)
                        @unknown default: break
                        }
                    }
                }
                .aspectRatio(0.86, contentMode: .fit)
            }
        } else if originalURL == nil {
            SkinLabsImageUnavailable(title: "Original image unavailable", symbol: "photo.badge.exclamationmark")
                .frame(minHeight: 260)
        } else {
            SkinLabsLoadingLabel(title: "Preparing image comparison", detail: "Loading your scan images")
                .frame(minHeight: 260)
        }
    }

    private var comparisonLabels: some View {
        VStack {
            HStack {
                Text("Original")
                    .aiscendTextStyle(.caption)
                    .padding(.horizontal, AIscendTheme.Spacing.small)
                    .padding(.vertical, AIscendTheme.Spacing.xSmall)
                    .background(Capsule().fill(Color.black.opacity(0.62)))
                Spacer()
                Text("Visual preview")
                    .aiscendTextStyle(.caption)
                    .padding(.horizontal, AIscendTheme.Spacing.small)
                    .padding(.vertical, AIscendTheme.Spacing.xSmall)
                    .background(Capsule().fill(Color.black.opacity(0.62)))
            }
            Spacer()
        }
        .padding(AIscendTheme.Spacing.small)
        .accessibilityHidden(true)
    }
}

private struct SkinLabsRevealHandle: View {
    var body: some View {
        ZStack {
            Rectangle().fill(Color.white.opacity(0.9)).frame(width: 2)
            Circle()
                .fill(AIscendTheme.Colors.elevatedSurface)
                .frame(width: 44, height: 44)
                .overlay(Circle().stroke(Color.white.opacity(0.9), lineWidth: 2))
            Image(systemName: "arrow.left.and.right")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
        }
    }
}

struct SkinLabsMetricBreakdown: View {
    let metrics: [SkinMetric]
    let comparison: SkinScanComparison?

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            DashboardSectionHeading(
                eyebrow: "Detailed analysis",
                title: "All available metrics",
                subtitle: "Open a metric for its raw severity, confidence, explanation and previous comparison."
            )
            ForEach(metrics) { metric in
                SkinLabsMetricDisclosure(
                    metric: metric,
                    comparison: SkinLabsPresentationService.comparison(for: metric.type, in: comparison)
                )
            }
        }
    }
}

private struct SkinLabsMetricDisclosure: View {
    let metric: SkinMetric
    let comparison: SkinMetricComparison?
    @State private var isExpanded = false

    private var config: SkinMetricConfiguration { SkinMetricCatalog.configuration(for: metric.type) }

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                Text(metric.explanation ?? config.explanationFallback)
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                metricFacts
                if let recommendation = metric.recommendation ?? Optional(config.recommendationFallback) {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                        Text("RECOMMENDATION")
                            .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.textMuted)
                        Text(recommendation)
                            .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    }
                }
                Label(SkinLabsPresentationService.changeDescription(comparison), systemImage: comparisonSymbol(comparison?.status))
                    .aiscendTextStyle(.caption, color: comparisonColor(comparison?.status))
            }
            .padding(.top, AIscendTheme.Spacing.medium)
        } label: {
            HStack(spacing: AIscendTheme.Spacing.medium) {
                AIscendIconOrb(symbol: config.symbol, accent: metric.scorerFailed ? .dawn : .sky, size: 44)
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                    Text(config.displayName).aiscendTextStyle(.cardTitle)
                    Text(metric.scorerFailed ? "Scorer unavailable" : metric.severity.rawValue.capitalized)
                        .aiscendTextStyle(.caption, color: metric.scorerFailed ? AIscendTheme.Colors.accentAmber : AIscendTheme.Colors.textSecondary)
                }
                Spacer()
                SkinLabsPositiveScorePill(metric: metric)
            }
        }
        .tint(AIscendTheme.Colors.textPrimary)
        .padding(AIscendTheme.Spacing.medium)
        .aiscendPanel(.standard)
        .accessibilityHint(isExpanded ? "Collapses metric details" : "Expands metric details")
    }

    private var metricFacts: some View {
        VStack(spacing: AIscendTheme.Spacing.xSmall) {
            SkinLabsFactRow(label: "Positive score", value: metric.positiveDisplayScore.map { "\($0.formatted(.number.precision(.fractionLength(1)))) / 10" } ?? "Unavailable")
            SkinLabsFactRow(label: "Raw severity", value: metric.rawSeverityScore.map { "\($0.formatted(.number.precision(.fractionLength(1)))) / 10" } ?? "Unavailable")
            SkinLabsFactRow(label: "Severity", value: metric.severity.rawValue.capitalized)
            if let coverage = metric.coveragePercentage {
                SkinLabsFactRow(label: "Coverage", value: "\(coverage.formatted(.number.precision(.fractionLength(1))))%")
            }
            if let confidence = metric.confidence {
                SkinLabsFactRow(label: "Confidence", value: "\(Int((confidence * 100).rounded()))%")
            }
            if let previous = comparison?.previousRawSeverity {
                SkinLabsFactRow(label: "Previous severity", value: "\(previous.formatted(.number.precision(.fractionLength(1)))) / 10")
            }
        }
    }
}

struct SkinLabsFactRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label).aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
            Spacer()
            Text(value).aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary).monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }
}

struct SkinLabsPreviousContext: View {
    let previousScan: SavedSkinScan?
    let comparisonState: SkinComparisonLoadState
    let onOpenComparison: (() -> Void)?

    var body: some View {
        DashboardGlassCard(tone: .subtle) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                DashboardSectionHeading(
                    eyebrow: "Previous context",
                    title: previousScan == nil ? "No previous scan" : "Compared with your preceding scan",
                    subtitle: previousScan.map { "Captured \($0.createdAt.formatted(date: .abbreviated, time: .omitted))." }
                        ?? "Your next scan can become the first progress comparison."
                )
                switch comparisonState {
                case .loading:
                    SkinLabsLoadingLabel(title: "Building your comparison", detail: "Matching reliable metrics from both scans")
                case .failed(let message):
                    Label(message, systemImage: "exclamationmark.triangle.fill")
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.accentAmber)
                default:
                    if previousScan != nil, let onOpenComparison {
                        Button(action: onOpenComparison) {
                            AIscendButtonLabel(title: "View Comparison", leadingSymbol: "arrow.left.arrow.right", trailingSymbol: "arrow.right")
                        }
                        .buttonStyle(AIscendButtonStyle(variant: .secondary))
                    }
                }
            }
        }
    }
}

struct SkinLabsSaveStatus: View {
    let state: SkinScanSaveState
    let onRetry: () -> Void

    var body: some View {
        switch state {
        case .idle:
            EmptyView()
        case .saving:
            SkinLabsLoadingPanel(title: "Saving your results", detail: "Your result remains available while it is added to private scan history.", symbol: "icloud.and.arrow.up")
        case .saved:
            Label("Saved to your private scan history", systemImage: "checkmark.circle.fill")
                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.accentMint)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(AIscendTheme.Spacing.medium)
                .aiscendPanel(.muted)
        case .failed(let message):
            AIscendLabStatusCard(
                title: "Result not saved yet",
                detail: message,
                symbol: "exclamationmark.triangle.fill",
                accent: .dawn,
                actionTitle: "Retry Save",
                action: onRetry
            )
        }
    }
}

struct SkinLabsRegionDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    let result: FaceRegionResult
    let scan: SavedSkinScan
    let previousScan: SavedSkinScan?
    let comparison: SkinScanComparison?

    private var metric: SkinMetric? { SkinLabsPresentationService.metric(for: result, in: scan) }
    private var previousResult: FaceRegionResult? {
        SkinLabsPresentationService.previousRegionResult(for: result.region, in: previousScan)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AIscendBackdrop()
                ScrollView {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                        HStack(alignment: .top) {
                            AIscendIconOrb(symbol: "scope", accent: .sky, size: 52)
                            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                                Text("FACE REGION").aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.accentGlow)
                                Text(result.region.displayName).aiscendTextStyle(.sectionTitle)
                            }
                        }
                        DashboardGlassCard(tone: .premium) {
                            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                                if let concern = result.primaryConcern {
                                    Text(SkinMetricCatalog.configuration(for: concern).displayName)
                                        .aiscendTextStyle(.sectionTitle)
                                }
                                HStack {
                                    SkinLabsSeverityBadge(severity: result.severity)
                                    Spacer()
                                    Text(result.rawSeverityScore.map { "Raw \($0.formatted(.number.precision(.fractionLength(1)))) / 10" } ?? "Score unavailable")
                                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                                }
                                if let metric {
                                    Text(metric.explanation ?? SkinMetricCatalog.configuration(for: metric.type).explanationFallback)
                                        .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                                    Text(metric.recommendation ?? SkinMetricCatalog.configuration(for: metric.type).recommendationFallback)
                                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                                    Label(
                                        SkinLabsPresentationService.changeDescription(
                                            SkinLabsPresentationService.comparison(for: metric.type, in: comparison)
                                        ),
                                        systemImage: comparisonSymbol(
                                            SkinLabsPresentationService.comparison(for: metric.type, in: comparison)?.status
                                        )
                                    )
                                    .aiscendTextStyle(.secondaryBody, color: comparisonColor(
                                        SkinLabsPresentationService.comparison(for: metric.type, in: comparison)?.status
                                    ))
                                }
                                if let previousRaw = previousResult?.rawSeverityScore {
                                    SkinLabsFactRow(label: "Previous region severity", value: "\(previousRaw.formatted(.number.precision(.fractionLength(1)))) / 10")
                                }
                            }
                        }
                    }
                    .padding(AIscendTheme.Spacing.screenInset)
                }
            }
            .navigationTitle(result.region.displayName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } }
            }
        }
        .preferredColorScheme(.dark)
        .presentationDetents([.medium, .large])
    }
}

struct SkinLabsScoreRing: View {
    let score: Double?
    var size: CGFloat = 88

    var body: some View {
        ZStack {
            Circle().stroke(AIscendTheme.Colors.surfaceHighlight, lineWidth: 8)
            if let score {
                Circle()
                    .trim(from: 0, to: min(max(score / 100, 0), 1))
                    .stroke(AIscendTheme.Colors.accentMint, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            VStack(spacing: 0) {
                Text(score.map { "\(Int($0.rounded()))" } ?? "—")
                    .aiscendTextStyle(.metricCompact)
                    .monospacedDigit()
                Text("/ 100").aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
            }
        }
        .frame(width: size, height: size)
        .accessibilityLabel(score.map { "Overall positive skin score \(Int($0.rounded())) out of 100" } ?? "Overall score unavailable")
    }
}

struct SkinLabsProgressBar: View {
    let progress: Double
    let label: String

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(AIscendTheme.Colors.surfaceHighlight)
                Capsule()
                    .fill(AIscendTheme.Colors.accentMint)
                    .frame(width: proxy.size.width * min(max(progress, 0), 1))
            }
        }
        .frame(height: 9)
        .accessibilityLabel("\(label) positive score")
        .accessibilityValue("\(Int(min(max(progress, 0), 1) * 100)) percent")
    }
}

struct SkinLabsPositiveScorePill: View {
    let metric: SkinMetric

    var body: some View {
        VStack(alignment: .trailing, spacing: 0) {
            Text(metric.percentageDisplayScore.map { "\(Int($0.rounded()))" } ?? "—")
                .aiscendTextStyle(.metricCompact)
                .monospacedDigit()
            Text("/ 100")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(metric.percentageDisplayScore.map { "Positive score \(Int($0.rounded())) out of 100" } ?? "Positive score unavailable")
    }
}

struct SkinLabsSeverityBadge: View {
    let severity: SkinSeverity

    var body: some View {
        Label(severity.rawValue.capitalized, systemImage: severitySymbol(severity))
            .aiscendTextStyle(.caption, color: severityColor(severity))
            .padding(.horizontal, AIscendTheme.Spacing.small)
            .padding(.vertical, AIscendTheme.Spacing.xSmall)
            .background(Capsule().fill(severityColor(severity).opacity(0.12)))
            .overlay(Capsule().stroke(severityColor(severity).opacity(0.28), lineWidth: 1))
    }
}

private struct SkinLabsCompactSaveBadge: View {
    let state: SkinScanSaveState

    var body: some View {
        switch state {
        case .saving:
            Label("Saving", systemImage: "arrow.triangle.2.circlepath")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
        case .saved:
            Label("Saved", systemImage: "checkmark.circle.fill")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentMint)
        case .failed:
            Label("Not saved", systemImage: "exclamationmark.triangle.fill")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentAmber)
        case .idle:
            EmptyView()
        }
    }
}

private struct SkinLabsVisionStatus: View {
    let state: SkinVisionProcessingState
    let hasAnchors: Bool

    var body: some View {
        switch state {
        case .processing:
            SkinLabsLoadingLabel(title: "Mapping facial regions", detail: "Aligning reliable region points to the cropped image")
        case .failed(let message):
            Label(message, systemImage: "viewfinder.circle")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentAmber)
        case .unavailable where !hasAnchors:
            Label("Interactive region mapping is unavailable for this scan.", systemImage: "viewfinder.circle")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
        default:
            EmptyView()
        }
    }
}

private struct SkinLabsLoadingLabel: View {
    let title: String
    let detail: String

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            SwiftUI.ProgressView().tint(AIscendTheme.Colors.accentMint)
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                Text(title).aiscendTextStyle(.cardTitle)
                Text(detail).aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .accessibilityElement(children: .combine)
    }
}

private struct SkinLabsImageUnavailable: View {
    let title: String
    let symbol: String

    var body: some View {
        VStack(spacing: AIscendTheme.Spacing.small) {
            Image(systemName: symbol)
                .font(.system(size: 28, weight: .semibold))
            Text(title).aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
    }
}

enum SkinLabsImageLoading {
    static func load(url: URL?, maxPixelDimension: CGFloat) async -> UIImage? {
        guard let url else { return nil }
        return await AIscendImageLoader.cachedImage(
            localURL: url.isFileURL ? url : nil,
            remoteURL: url.isFileURL ? nil : url,
            maxPixelDimension: maxPixelDimension
        )
    }
}

func severityColor(_ severity: SkinSeverity) -> Color {
    switch severity {
    case .minimal: AIscendTheme.Colors.accentMint
    case .mild: AIscendTheme.Colors.accentCyan
    case .moderate: AIscendTheme.Colors.accentAmber
    case .severe: AIscendTheme.Colors.error
    case .unknown: AIscendTheme.Colors.textMuted
    }
}

func severitySymbol(_ severity: SkinSeverity) -> String {
    switch severity {
    case .minimal: "checkmark"
    case .mild: "circle.lefthalf.filled"
    case .moderate: "exclamationmark"
    case .severe: "exclamationmark.2"
    case .unknown: "questionmark"
    }
}

func comparisonColor(_ status: SkinMetricComparisonStatus?) -> Color {
    switch status {
    case .improved: AIscendTheme.Colors.accentMint
    case .worsened: AIscendTheme.Colors.accentAmber
    case .unchanged, .notComparable, nil: AIscendTheme.Colors.textMuted
    }
}

func comparisonSymbol(_ status: SkinMetricComparisonStatus?) -> String {
    switch status {
    case .improved: "arrow.down.right.circle.fill"
    case .worsened: "arrow.up.right.circle.fill"
    case .unchanged: "equal.circle.fill"
    case .notComparable, nil: "minus.circle"
    }
}

private func statusColor(_ tone: SkinScoreStatusTone) -> Color {
    switch tone {
    case .excellent, .good: AIscendTheme.Colors.accentMint
    case .fair: AIscendTheme.Colors.accentCyan
    case .attention: AIscendTheme.Colors.accentAmber
    case .unavailable: AIscendTheme.Colors.textMuted
    }
}

private func regionAccessibilityLabel(result: FaceRegionResult, comparison: SkinMetricComparison?) -> String {
    let concern = result.primaryConcern.map { SkinMetricCatalog.configuration(for: $0).displayName } ?? "No primary concern"
    let score = result.rawSeverityScore.map { "\($0.formatted(.number.precision(.fractionLength(1)))) out of 10 severity" } ?? "score unavailable"
    return "\(result.region.displayName). \(concern), \(score). \(result.severity.rawValue.capitalized) concern. \(SkinLabsPresentationService.changeDescription(comparison))."
}

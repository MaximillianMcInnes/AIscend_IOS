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
        AIscendSkeletonCard {
            HStack(spacing: AIscendTheme.Spacing.medium) {
                AIscendSkeletonBlock(cornerRadius: 24)
                    .frame(width: 48, height: 48)
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                    AIscendSkeletonLine(width: 184, height: 16)
                    AIscendSkeletonLine(height: 11)
                    AIscendSkeletonLine(width: 218, height: 11)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityHint(detail)
    }
}

struct SkinLabsDashboardSkeleton: View {
    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                AIscendSkeletonLine(width: 108, height: 11)
                AIscendSkeletonLine(width: 190, height: 22)
                AIscendSkeletonRows(count: 2, rowHeight: 60)
            }

            AIscendSkeletonCard(cornerRadius: 28) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                    HStack {
                        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                            AIscendSkeletonLine(width: 92, height: 11)
                            AIscendSkeletonLine(width: 174, height: 22)
                        }
                        Spacer()
                        AIscendSkeletonBlock(cornerRadius: 42)
                            .frame(width: 84, height: 84)
                    }
                    AIscendSkeletonBlock(cornerRadius: 20)
                        .frame(height: 112)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading Skin Labs")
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

struct SkinLabsScanActionCard: View {
    let allowance: SkinAnalysisWeeklyAllowance
    let onStartScan: () -> Void

    var body: some View {
        DashboardGlassCard(tone: .hero) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                    AIscendIconOrb(symbol: "face.dashed", accent: .mint, size: 52)

                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                        Text("START SKIN ANALYSIS")
                            .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.accentGlow)
                        Text("Check your visible skin signals")
                            .aiscendTextStyle(.cardTitle)
                        Text("Choose one clear, front-facing photo. AIscend checks for exactly one face before anything is uploaded.")
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                HStack(spacing: AIscendTheme.Spacing.small) {
                    Text(allowance.usageLabel)
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                    Spacer(minLength: AIscendTheme.Spacing.small)
                    AIscendBadge(title: "2× weekly", symbol: "calendar", style: .neutral)
                }

                HStack(spacing: AIscendTheme.Spacing.small) {
                    ForEach(0..<allowance.maximum, id: \.self) { index in
                        Capsule()
                            .fill(index < allowance.used ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.surfaceGlass)
                            .frame(height: 7)
                    }
                }
                .accessibilityHidden(true)

                Label(
                    allowance.availabilityMessage,
                    systemImage: allowance.canStartAnalysis ? "calendar.badge.checkmark" : "calendar.badge.exclamationmark"
                )
                .aiscendTextStyle(
                    .caption,
                    color: allowance.canStartAnalysis ? AIscendTheme.Colors.textSecondary : AIscendTheme.Colors.accentAmber
                )

                Button(action: onStartScan) {
                    AIscendButtonLabel(
                        title: allowance.canStartAnalysis ? "Start Skin Analysis" : "Weekly Limit Reached",
                        leadingSymbol: allowance.canStartAnalysis ? "camera.aperture" : "lock.fill",
                        trailingSymbol: allowance.canStartAnalysis ? "arrow.right" : nil
                    )
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
                .disabled(!allowance.canStartAnalysis)
                .accessibilityHint(
                    allowance.canStartAnalysis
                        ? "Opens the face photo check before skin analysis"
                        : allowance.availabilityMessage
                )
                .accessibilityIdentifier("skin-labs-start-analysis")
            }
        }
        .accessibilityElement(children: .contain)
    }
}

struct SkinLabsRoutineBuilderCard: View {
    let onBuildRoutine: () -> Void

    var body: some View {
        DashboardGlassCard(tone: .premium) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                    AIscendIconOrb(symbol: "wand.and.stars", accent: .mint, size: 52)

                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                        Text("NEXT STEP")
                            .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.accentGlow)
                        Text("Build Your Skin Care Routine")
                            .aiscendTextStyle(.sectionTitle)
                        Text("Create a clear morning, evening, and weekly plan, then keep it alongside the rest of your routine.")
                            .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                HStack(spacing: AIscendTheme.Spacing.xSmall) {
                    AIscendBadge(title: "Morning", symbol: "sun.max.fill", style: .neutral)
                    AIscendBadge(title: "Evening", symbol: "moon.stars.fill", style: .neutral)
                    AIscendBadge(title: "Weekly", symbol: "calendar", style: .neutral)
                }

                Button {
                    AIscendHaptics.softImpact()
                    onBuildRoutine()
                } label: {
                    AIscendButtonLabel(
                        title: "Build Your Skin Care Routine",
                        leadingSymbol: "list.bullet.clipboard.fill",
                        trailingSymbol: "arrow.right"
                    )
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
                .accessibilityHint("Opens the routine builder")
                .accessibilityIdentifier("skin-labs-build-skin-care-routine")
            }
        }
        .accessibilityElement(children: .contain)
    }
}

struct SkinLabsEmptyState: View {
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
                title: "Previous scans",
                subtitle: "Revisit past scans or compare them with the scan immediately before."
            )
            if scans.isEmpty {
                DashboardGlassCard(tone: .subtle) {
                    Label("Your completed Skin Labs scans will appear here.", systemImage: "clock.arrow.circlepath")
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                }
            } else {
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
                    AIscendButtonLabel(title: "View All Previous Scans", leadingSymbol: "clock.arrow.circlepath", trailingSymbol: "arrow.right")
                }
                .buttonStyle(AIscendButtonStyle(variant: .secondary))
                .accessibilityIdentifier("skin-labs-view-previous-scans")
            }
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
    @State private var loadState: SkinImageLoadingState = .idle

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.small, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceMuted)
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else if loadState == .idle || loadState == .loading {
                AIscendSkeletonBlock(cornerRadius: AIscendTheme.Radius.small)
            } else {
                Image(systemName: "photo.badge.exclamationmark")
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
            }
        }
        .frame(width: 60, height: 80)
        .clipShape(RoundedRectangle(cornerRadius: AIscendTheme.Radius.small, style: .continuous))
        .accessibilityHidden(true)
        .task(id: url) {
            image = nil
            guard let url else {
                loadState = .missing
                return
            }
            loadState = .loading
            image = await SkinLabsImageLoading.load(url: url, maxPixelDimension: 320)
            loadState = image == nil ? .failed(message: "Thumbnail unavailable") : .loaded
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
    @State private var imageState: SkinImageLoadingState = .idle

    private var presentedImage: UIImage? {
        facePresentation.map { UIImage(cgImage: $0.displayImage) } ?? image
    }

    private var visualResults: [FaceRegionResult] {
        SkinRegionPresentationService.visualResults(from: scan.faceRegionResults)
    }

    private var mapAnchors: [SkinFaceRegionAnchor] {
        SkinFaceMapAnchorService.resolvedAnchors(detected: regionAnchors, results: visualResults)
    }

    private var usesEstimatedAnchors: Bool {
        !mapAnchors.isEmpty && mapAnchors.contains { anchor in
            !regionAnchors.contains { $0.region == anchor.region && $0.isReliable }
        }
    }

    var body: some View {
        DashboardGlassCard(tone: .hero) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                        AIscendBadge(title: "Tap a landmark", symbol: "scope", style: .accent)
                        Text(scan.createdAt.formatted(date: .long, time: .shortened))
                            .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    }
                    Spacer()
                    SkinLabsCompactSaveBadge(state: saveState)
                }

                InteractiveSkinFaceView(
                    image: presentedImage,
                    regionPoints: mapAnchors,
                    regionResults: visualResults,
                    comparison: comparison,
                    contentMode: .aspectFill,
                    imageState: imageState,
                    selectedRegion: $selectedRegion
                )
                .aspectRatio(3.0 / 4.0, contentMode: .fit)
                .accessibilityLabel("Cropped face image from the current skin scan")

                SkinLabsVisionStatus(
                    state: visionState,
                    hasAnchors: !mapAnchors.isEmpty,
                    usesEstimatedAnchors: usesEstimatedAnchors
                )

                if regionAnchors.isEmpty && !visualResults.isEmpty {
                    SkinLabsRegionFallbackPicker(results: visualResults, selectedRegion: $selectedRegion)
                }
            }
        }
        .task(id: scan.originalImageURL) {
            guard facePresentation == nil else {
                updateImageState(.loaded)
                return
            }
            guard let url = scan.originalImageURL else {
                image = nil
                updateImageState(.missing)
                return
            }
            updateImageState(.loading)
            image = await SkinLabsImageLoading.load(url: url, maxPixelDimension: 1_400)
            updateImageState(image == nil ? .failed(message: "The analysis image could not be loaded.") : .loaded)
        }
    }

    private func updateImageState(_ state: SkinImageLoadingState) {
        imageState = state
        onImageState(state)
    }
}

/// A presentation-only overlay. All Vision and image processing happens before this view receives data.
struct InteractiveSkinFaceView: View {
    let image: UIImage?
    let regionPoints: [SkinFaceRegionAnchor]
    let regionResults: [FaceRegionResult]
    let comparison: SkinScanComparison?
    let contentMode: SkinImageLayoutMode
    let imageState: SkinImageLoadingState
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
                } else {
                    switch imageState {
                    case .idle, .loading:
                        SkinLabsImageSkeleton()
                    case .missing, .failed, .loaded:
                        SkinLabsImageUnavailable(title: "Analysis image unavailable", symbol: "photo.badge.exclamationmark")
                    }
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
            eyebrow: "Predicted skin age",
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
                                .lineLimit(1)
                                .minimumScaleFactor(0.65)
                                .allowsTightening(true)
                        }
                        .layoutPriority(1)
                        Spacer(minLength: 0)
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
                    Text(config.scaleExplanation)
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                    if let recommendation = metric.recommendation, !recommendation.isEmpty {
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
                SkinLabsRankBadge(rank: rank)
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                    Text(SkinMetricCatalog.configuration(for: metric.type).displayName)
                        .aiscendTextStyle(.cardTitle)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .allowsTightening(true)
                    Text(metric.explanation ?? SkinMetricCatalog.configuration(for: metric.type).explanationFallback)
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                        .lineLimit(2)
                }
                .layoutPriority(1)
                Spacer(minLength: AIscendTheme.Spacing.xSmall)
                SkinLabsConcernIndex(metric: metric)
            }
            if let progress = metric.concernDisplayScore.map({ $0 / 10 }) {
                SkinLabsConcernMeter(progress: progress, rank: rank, label: SkinMetricCatalog.configuration(for: metric.type).displayName)
            }
            HStack {
                SkinLabsSeverityBadge(severity: metric.severity)
                Spacer()
                Text(metric.percentageDisplayScore.map { "Health \(Int($0.rounded()))/100" } ?? "Health score unavailable")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                    .monospacedDigit()
            }
            HStack {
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

private struct SkinLabsRankBadge: View {
    let rank: Int

    var body: some View {
        VStack(spacing: 1) {
            Text("#\(String(format: "%02d", rank))")
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .monospacedDigit()
            Text("PRIORITY")
                .font(.system(size: 7, weight: .bold))
                .tracking(0.8)
        }
        .foregroundStyle(AIscendTheme.Colors.textPrimary)
        .frame(width: 58, height: 54)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.small, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [rankColor.opacity(0.46), AIscendTheme.Colors.surfaceInteractive],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.small, style: .continuous)
                .stroke(rankColor.opacity(0.5), lineWidth: 1)
        )
        .accessibilityLabel("Priority \(rank)")
    }

    private var rankColor: Color {
        switch rank {
        case 1: AIscendTheme.Colors.accentAmber
        case 2: AIscendTheme.Colors.accentGlow
        default: AIscendTheme.Colors.accentCyan
        }
    }
}

private struct SkinLabsConcernIndex: View {
    let metric: SkinMetric

    var body: some View {
        VStack(alignment: .trailing, spacing: 0) {
            Text(metric.concernDisplayScore.map { $0.formatted(.number.precision(.fractionLength(1))) } ?? "—")
                .aiscendTextStyle(.metricCompact)
                .monospacedDigit()
            Text("CONCERN / 10")
                .font(.system(size: 8, weight: .bold))
                .tracking(0.7)
                .foregroundStyle(AIscendTheme.Colors.textMuted)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct SkinLabsConcernMeter: View {
    let progress: Double
    let rank: Int
    let label: String

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(AIscendTheme.Colors.surfaceHighlight)
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [AIscendTheme.Colors.accentGlow, rank == 1 ? AIscendTheme.Colors.accentAmber : AIscendTheme.Colors.accentCyan],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: proxy.size.width * min(max(progress, 0), 1))
            }
        }
        .frame(height: 10)
        .accessibilityLabel("\(label) concern indicator")
        .accessibilityValue("\(Int(min(max(progress, 0), 1) * 100)) percent")
    }
}

/// Predicted skin age and the skin health a consistent routine could reach. Two
/// equal-sized tiles, then the top concerns with their current → potential health.
struct SkinLabsSkinOutlook: View {
    let scan: SavedSkinScan
    let actualAge: Int?

    private var overall: Double? { SkinOverallScoreService().overallPositivePercentage(for: scan) }

    /// A routine rarely closes the whole gap; assume about half of it over 8–12 weeks.
    static func potential(from current: Double) -> Double {
        min(95, current + (100 - current) * 0.5)
    }

    private var concerns: [SkinMetric] {
        Array(SkinConcernRankingService().topConcerns(for: scan).prefix(3))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
                tile(
                    eyebrow: "Predicted skin age",
                    symbol: "calendar.badge.clock",
                    value: scan.estimatedSkinAge.map { "\(Int($0.rounded()))" } ?? "—",
                    unit: "yrs",
                    detail: SkinAgePresentationService.wording(estimatedSkinAge: scan.estimatedSkinAge, actualAge: actualAge)
                        ?? "Not measured on this scan",
                    tint: AIscendTheme.Colors.accentCyan
                )
                tile(
                    eyebrow: "Potential skin health",
                    symbol: "sparkles",
                    value: overall.map { "\(Int(Self.potential(from: $0).rounded()))" } ?? "—",
                    unit: "/100",
                    detail: overall.map { "Up from \(Int($0.rounded())) today" } ?? "Score unavailable",
                    tint: AIscendTheme.Colors.accentMint
                )
            }

            if !concerns.isEmpty {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                    Text("Where the gains are")
                        .aiscendTextStyle(.cardTitle)
                    ForEach(concerns, id: \.id) { metric in
                        potentialRow(metric)
                    }
                    Text("Estimated with 8–12 weeks of a consistent routine. Not a guaranteed result.")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(AIscendTheme.Spacing.medium)
                .frame(maxWidth: .infinity, alignment: .leading)
                .aiscendPanel(.standard)
            }
        }
    }

    private func tile(eyebrow: String, symbol: String, value: String, unit: String, detail: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
            Label(eyebrow, systemImage: symbol)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value)
                    .font(.system(size: 34, weight: .heavy, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .monospacedDigit()
                Text(unit)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
            }
            Text(detail)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                .lineLimit(2, reservesSpace: true)
        }
        .frame(maxWidth: .infinity, minHeight: 120, alignment: .topLeading)
        .padding(AIscendTheme.Spacing.medium)
        .aiscendPanel(.standard)
        .accessibilityElement(children: .combine)
    }

    private func potentialRow(_ metric: SkinMetric) -> some View {
        let current = metric.percentageDisplayScore ?? 0
        let potential = Self.potential(from: current)
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(SkinMetricCatalog.configuration(for: metric.type).displayName)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 8)
                Text("\(Int(current.rounded())) → \(Int(potential.rounded()))")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.accentMint)
                    .monospacedDigit()
            }
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(AIscendTheme.Colors.surfaceHighlight)
                    Capsule()
                        .fill(AIscendTheme.Colors.accentMint.opacity(0.3))
                        .frame(width: proxy.size.width * potential / 100)
                    Capsule()
                        .fill(AIscendTheme.Colors.accentGlow)
                        .frame(width: proxy.size.width * current / 100)
                }
            }
            .frame(height: 8)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(SkinMetricCatalog.configuration(for: metric.type).displayName), health \(Int(current)) now, potential \(Int(potential))")
    }
}

struct SkinLabsImageRevealComparison: View {
    enum DisplayMode: String, CaseIterable, Identifiable {
        case original = "Before"
        case split = "Split view"
        case preview = "After"
        var id: String { rawValue }
    }

    let originalURL: URL?
    let previewURL: URL?
    var eyebrow = "Before & after"
    var title = "See your potential"
    var subtitle = "Drag the handle to reveal the modelled after preview."
    var beforeLabel = "Now"
    var afterLabel = "Potential"
    var footnote = "The after image is a modelled preview, not a guaranteed result."
    let onOriginalState: (SkinImageLoadingState) -> Void
    let onPreviewState: (SkinImageLoadingState) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var originalImage: UIImage?
    @State private var previewImage: UIImage?
    @State private var originalState: SkinImageLoadingState = .idle
    @State private var previewState: SkinImageLoadingState = .idle
    @State private var mode: DisplayMode = .split
    @State private var splitFraction = 0.5

    var body: some View {
        DashboardGlassCard(tone: .premium) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                DashboardSectionHeading(
                    eyebrow: eyebrow,
                    title: title,
                    subtitle: subtitle
                )

                Picker("Comparison view", selection: $mode) {
                    ForEach(DisplayMode.allCases) { mode in
                        Text(mode == .original ? beforeLabel : mode == .preview ? afterLabel : mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .accessibilityHint("Choose the original image, split comparison, or visual preview")

                comparisonCanvas

                Label(footnote, systemImage: "info.circle.fill")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .task(id: originalURL) {
            guard let originalURL else {
                originalImage = nil
                updateOriginalState(.missing)
                return
            }
            updateOriginalState(.loading)
            originalImage = await SkinLabsImageLoading.load(url: originalURL, maxPixelDimension: 1_400)
            updateOriginalState(originalImage == nil ? .failed(message: "Original image unavailable") : .loaded)
        }
        .task(id: previewURL) {
            guard let previewURL else {
                previewImage = nil
                updatePreviewState(.missing)
                return
            }
            updatePreviewState(.loading)
            previewImage = await SkinLabsImageLoading.load(url: previewURL, maxPixelDimension: 1_400)
            updatePreviewState(previewImage == nil ? .failed(message: "Visual preview unavailable") : .loaded)
        }
    }

    @ViewBuilder
    private var comparisonCanvas: some View {
        if let originalImage {
            if previewURL != nil && previewImage == nil && (previewState == .idle || previewState == .loading) {
                SkinLabsImageSkeleton()
                    .frame(minHeight: 320)
            } else if previewURL == nil || previewImage == nil {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                    Image(uiImage: originalImage)
                        .resizable()
                        .scaledToFill()
                        .frame(maxWidth: .infinity)
                        .aspectRatio(3.0 / 4.0, contentMode: .fit)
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
                .aspectRatio(3.0 / 4.0, contentMode: .fit)
            }
        } else if originalState == .idle || originalState == .loading {
            SkinLabsImageSkeleton()
                .frame(minHeight: 320)
        } else if originalURL == nil || originalState == .missing {
            SkinLabsImageUnavailable(title: "Original image unavailable", symbol: "photo.badge.exclamationmark")
                .frame(minHeight: 260)
        } else {
            SkinLabsImageUnavailable(title: "Original image could not be loaded", symbol: "arrow.clockwise.circle")
                .frame(minHeight: 260)
        }
    }

    private func updateOriginalState(_ state: SkinImageLoadingState) {
        originalState = state
        onOriginalState(state)
    }

    private func updatePreviewState(_ state: SkinImageLoadingState) {
        previewState = state
        onPreviewState(state)
    }

    private var comparisonLabels: some View {
        VStack {
            HStack {
                Text(beforeLabel)
                    .aiscendTextStyle(.caption)
                    .padding(.horizontal, AIscendTheme.Spacing.small)
                    .padding(.vertical, AIscendTheme.Spacing.xSmall)
                    .background(Capsule().fill(Color.black.opacity(0.62)))
                Spacer()
                Text(afterLabel)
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
    let skinType: SkinTypeResult?
    let comparison: SkinScanComparison?

    private var rankedMetrics: [(rank: Int, metric: SkinMetric)] {
        metrics.enumerated().map { (rank: $0.offset + 1, metric: $0.element) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            DashboardSectionHeading(
                eyebrow: "Detailed analysis",
                title: "Visible skin signals",
                subtitle: "Grouped by what each score describes. Open a metric for its scale and previous comparison."
            )
            if let skinType {
                SkinLabsSkinTypeCard(skinType: skinType)
            }
            ForEach(SkinMetricGroup.allCases) { group in
                let groupMetrics = rankedMetrics.filter { SkinMetricCatalog.group(for: $0.metric.type) == group }
                if !groupMetrics.isEmpty {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                        Text(group.title.uppercased())
                            .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.textMuted)
                        ForEach(groupMetrics, id: \.metric.id) { item in
                            SkinLabsMetricDisclosure(
                                rank: item.rank,
                                metric: item.metric,
                                comparison: SkinLabsPresentationService.comparison(for: item.metric.type, in: comparison)
                            )
                        }
                    }
                }
            }
        }
    }
}

private struct SkinLabsSkinTypeCard: View {
    let skinType: SkinTypeResult

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.medium) {
            AIscendIconOrb(symbol: "drop.halffull", accent: .sky, size: 44)
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                Text("Skin type").aiscendTextStyle(.cardTitle)
                Text(skinType.category.rawValue.capitalized)
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                Text("A modelled balance category—not a diagnosis or diagnostic confidence.")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(AIscendTheme.Spacing.medium)
        .aiscendPanel(.standard)
        .accessibilityElement(children: .combine)
    }
}

private struct SkinLabsMetricDisclosure: View {
    let rank: Int
    let metric: SkinMetric
    let comparison: SkinMetricComparison?
    @State private var isExpanded = false

    private var config: SkinMetricConfiguration { SkinMetricCatalog.configuration(for: metric.type) }

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                Text(metric.explanation ?? config.explanationFallback)
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                Text(config.scaleExplanation)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                metricFacts
                if let recommendation = metric.recommendation, !recommendation.isEmpty {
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
                VStack(spacing: 0) {
                    Text(String(format: "%02d", rank))
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .monospacedDigit()
                    Image(systemName: config.symbol)
                        .font(.system(size: 12, weight: .semibold))
                }
                .foregroundStyle(metric.scorerFailed ? AIscendTheme.Colors.accentAmber : AIscendTheme.Colors.accentCyan)
                .frame(width: 44, height: 48)
                .background(
                    RoundedRectangle(cornerRadius: AIscendTheme.Radius.small, style: .continuous)
                        .fill(AIscendTheme.Colors.surfaceHighlight)
                )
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
            SkinLabsFactRow(label: "Model value", value: metric.rawSeverityScore.map { "\($0.formatted(.number.precision(.fractionLength(1)))) / 10" } ?? "Unavailable")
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
                                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                                    Text("REGION SCORE")
                                        .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.textMuted)
                                    Text(metric?.positiveDisplayScore.map { "\($0.formatted(.number.precision(.fractionLength(1)))) / 10" }
                                        ?? result.rawSeverityScore.map { "\($0.formatted(.number.precision(.fractionLength(1)))) / 10" }
                                        ?? "Unavailable")
                                        .aiscendTextStyle(.metricCompact)
                                        .monospacedDigit()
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
                                    Text(SkinMetricCatalog.configuration(for: metric.type).scaleExplanation)
                                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                                    if let recommendation = metric.recommendation, !recommendation.isEmpty {
                                        Text(recommendation)
                                            .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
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
    let usesEstimatedAnchors: Bool

    var body: some View {
        if usesEstimatedAnchors {
            Label("Some markers use approximate zones because precise landmarks were unavailable.", systemImage: "scope")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentAmber)
        } else {
            status
        }
    }

    @ViewBuilder
    private var status: some View {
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

private struct SkinLabsImageSkeleton: View {
    var body: some View {
        ZStack(alignment: .bottomLeading) {
            AIscendSkeletonBlock(cornerRadius: AIscendTheme.Radius.large)
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                AIscendSkeletonLine(width: 146, height: 13)
                AIscendSkeletonLine(width: 214, height: 10)
            }
            .padding(AIscendTheme.Spacing.large)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading scan image")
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

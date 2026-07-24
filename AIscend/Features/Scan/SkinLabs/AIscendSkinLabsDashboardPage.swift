//
//  AIscendSkinLabsDashboardPage.swift
//  AIscend
//
//  Created by Codex on 7/3/26.
//

import SwiftUI

struct AIscendSkinLabsDashboardPage: View {
    let snapshot: SkinLabsSnapshot
    let onStartSkinScan: () -> Void

    init(
        snapshot: SkinLabsSnapshot = .placeholder,
        onStartSkinScan: @escaping () -> Void
    ) {
        self.snapshot = snapshot
        self.onStartSkinScan = onStartSkinScan
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            SkinLabsHeroCard(snapshot: snapshot, onStartSkinScan: onStartSkinScan)
            SkinLabsMetricGrid(metrics: snapshot.metrics)
            SkinLabsBeforeAfterSection(comparison: snapshot.comparison)
            SkinLabsRecommendationsSection(groups: snapshot.recommendationGroups)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("skin-labs-dashboard")
    }
}

struct AIscendSkinLabsRouteView: View {
    @State private var snapshot = SkinLabsSnapshot.placeholder
    @State private var latestRecord: PersistedScanRecord?
    @State private var isLoading = true

    private let repository: ScanResultsRepositoryProtocol
    private let onStartSkinScan: () -> Void

    init(
        repository: ScanResultsRepositoryProtocol = ScanResultsRepository(),
        onStartSkinScan: @escaping () -> Void = {}
    ) {
        self.repository = repository
        self.onStartSkinScan = onStartSkinScan
    }

    var body: some View {
        ZStack {
            AIscendBackdrop()
            DashboardAmbientLayer()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    AIscendLabCloseButton(label: "Close Skin Labs")
                    statusCard
                    AIscendSkinLabsDashboardPage(
                        snapshot: snapshot,
                        onStartSkinScan: onStartSkinScan
                    )
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, AIscendTheme.Spacing.large)
                .padding(.bottom, AIscendTheme.Layout.floatingTabBarClearance)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task {
            await loadSkinLabs()
        }
        .onReceive(NotificationCenter.default.publisher(for: .aiscendScanCompleted)) { notification in
            if let record = notification.object as? PersistedScanRecord {
                latestRecord = record
                snapshot = SkinLabsScanMapper.snapshot(from: record)
            }

            Task {
                await loadSkinLabs()
            }
        }
    }

    @ViewBuilder
    private var statusCard: some View {
        if isLoading {
            AIscendLabStatusCard(
                title: "Loading skin analysis",
                detail: "Checking the saved scan archive for skin scores, severity labels, and routine signals.",
                symbol: "arrow.triangle.2.circlepath",
                accent: .sky,
                isLoading: true
            )
        } else if latestRecord == nil {
            AIscendLabStatusCard(
                title: "No saved skin scan yet",
                detail: "AIScend is showing realistic placeholder data. Upload or scan a face to replace it with your skin analysis JSON.",
                symbol: "face.smiling.inverse",
                accent: .mint,
                actionTitle: "Start Skin Scan",
                action: onStartSkinScan
            )
        }
    }

    private func loadSkinLabs() async {
        let latest = await repository.loadLatestPersistedResult()

        await MainActor.run {
            latestRecord = latest
            snapshot = SkinLabsScanMapper.snapshot(from: latest)
            isLoading = false
        }
    }
}

struct SkinLabsSnapshot: Hashable {
    let overallScore: Int
    let scanStatus: String
    let scanDetail: String
    let metrics: [SkinLabsMetric]
    let comparison: SkinLabsComparison
    let recommendationGroups: [SkinLabsRecommendationGroup]

    static let placeholder = SkinLabsSnapshot(
        overallScore: 81,
        scanStatus: "Placeholder analysis",
        scanDetail: "Upload a fresh front-facing photo to replace these sample lab signals with your live skin map.",
        metrics: [
            SkinLabsMetric(
                title: "Acne",
                score: 82,
                state: "Low activity",
                detail: "Minor congestion around the T-zone.",
                symbol: "circle.grid.2x2.fill",
                accent: .mint
            ),
            SkinLabsMetric(
                title: "Redness",
                score: 74,
                state: "Mild",
                detail: "Cheek flush likely from irritation or heat.",
                symbol: "thermometer.medium",
                accent: .dawn
            ),
            SkinLabsMetric(
                title: "Texture",
                score: 68,
                state: "Uneven",
                detail: "Soft bumpiness across forehead and jaw.",
                symbol: "waveform.path.ecg",
                accent: .sky
            ),
            SkinLabsMetric(
                title: "Pores",
                score: 71,
                state: "Visible",
                detail: "Most visible around nose and inner cheek.",
                symbol: "scope",
                accent: .sky
            ),
            SkinLabsMetric(
                title: "Pigmentation",
                score: 78,
                state: "Balanced",
                detail: "Slight post-blemish marks on lower face.",
                symbol: "sun.max.fill",
                accent: .dawn
            ),
            SkinLabsMetric(
                title: "Oiliness",
                score: 63,
                state: "Elevated",
                detail: "Midday shine pattern suggests T-zone excess.",
                symbol: "drop.fill",
                accent: .mint
            ),
            SkinLabsMetric(
                title: "Hydration",
                score: 59,
                state: "Needs support",
                detail: "Fine dehydration lines near cheeks.",
                symbol: "drop.degreesign.fill",
                accent: .mint
            ),
            SkinLabsMetric(
                title: "Eye area",
                score: 72,
                state: "Watch",
                detail: "Mild under-eye shadow and dryness.",
                symbol: "eye.fill",
                accent: .sky
            ),
            SkinLabsMetric(
                title: "Overall skin",
                score: 81,
                state: "Strong base",
                detail: "Good clarity with hydration and texture upside.",
                symbol: "sparkles",
                accent: .dawn
            )
        ],
        comparison: SkinLabsComparison(
            beforeTitle: "Original",
            beforeDetail: "Visible shine, light redness, uneven cheek texture.",
            afterTitle: "Enhanced preview",
            afterDetail: "Tone balanced, pores softened, hydration glow lifted."
        ),
        recommendationGroups: [
            SkinLabsRecommendationGroup(
                title: "Skincare",
                symbol: "cross.case.fill",
                accent: .mint,
                items: [
                    "AM: gentle cleanse, niacinamide serum, SPF 50.",
                    "PM: barrier moisturizer, 0.2-0.3% retinoid two nights weekly.",
                    "Add salicylic acid once weekly only if congestion persists."
                ]
            ),
            SkinLabsRecommendationGroup(
                title: "Grooming",
                symbol: "mustache.fill",
                accent: .sky,
                items: [
                    "Use a fresh blade or guarded trimmer on irritation-prone areas.",
                    "Apply fragrance-free balm after shaving.",
                    "Keep hair products away from forehead and temples."
                ]
            ),
            SkinLabsRecommendationGroup(
                title: "Diet & lifestyle",
                symbol: "leaf.fill",
                accent: .mint,
                items: [
                    "Prioritize 2-3 liters water with electrolytes on training days.",
                    "Keep high-glycemic snacks lower during breakout windows.",
                    "Sleep target: 7.5+ hours for eye area recovery."
                ]
            ),
            SkinLabsRecommendationGroup(
                title: "Cosmetic options",
                symbol: "wand.and.stars",
                accent: .dawn,
                items: [
                    "Optional LED red light for redness support.",
                    "Consider light chemical peel consultation for texture.",
                    "Discuss persistent pigmentation with a licensed dermatologist."
                ]
            )
        ]
    )
}

struct SkinLabsMetric: Identifiable, Hashable {
    var id: String { title }
    let title: String
    let score: Int
    let state: String
    let detail: String
    let symbol: String
    let accent: RoutineAccent

    var normalizedScore: Double {
        min(max(Double(score) / 100, 0), 1)
    }
}

struct SkinLabsComparison: Hashable {
    let beforeTitle: String
    let beforeDetail: String
    let afterTitle: String
    let afterDetail: String
}

struct SkinLabsRecommendationGroup: Identifiable, Hashable {
    var id: String { title }
    let title: String
    let symbol: String
    let accent: RoutineAccent
    let items: [String]
}

private struct SkinLabsHeroCard: View {
    let snapshot: SkinLabsSnapshot
    let onStartSkinScan: () -> Void

    var body: some View {
        DashboardGlassCard(tone: .hero) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                        HStack(spacing: AIscendTheme.Spacing.xSmall) {
                            AIscendBadge(title: "Skin Labs", symbol: "face.smiling.inverse", style: .accent)
                            AIscendBadge(title: "AI preview", symbol: "sparkles", style: .neutral)
                        }

                        AIscendSectionHeader(
                            title: "Facial skin analysis",
                            subtitle: snapshot.scanDetail,
                            prominence: .standard
                        )
                    }

                    Spacer(minLength: AIscendTheme.Spacing.small)

                    SkinLabsScoreRing(score: snapshot.overallScore, size: 86)
                        .accessibilityLabel("Overall skin score \(snapshot.overallScore) out of 100")
                }

                SkinLabsUploadEntryCard(status: snapshot.scanStatus, onStartSkinScan: onStartSkinScan)
            }
        }
    }
}

private struct SkinLabsUploadEntryCard: View {
    let status: String
    let onStartSkinScan: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(alignment: .center, spacing: AIscendTheme.Spacing.medium) {
                AIscendIconOrb(symbol: "camera.viewfinder", accent: .sky, size: 54)

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                    Text("Upload or scan")
                        .aiscendTextStyle(.cardTitle)

                    Text(status)
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                }

                Spacer(minLength: AIscendTheme.Spacing.small)
            }

            Button(action: onStartSkinScan) {
                AIscendButtonLabel(
                    title: "Start Skin Scan",
                    leadingSymbol: "camera.aperture",
                    trailingSymbol: "arrow.right"
                )
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
            .accessibilityLabel("Start Skin Scan")
        }
        .padding(AIscendTheme.Spacing.mediumLarge)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.72))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: AIscendTheme.Stroke.thin)
        )
    }
}

private struct SkinLabsMetricGrid: View {
    let metrics: [SkinLabsMetric]

    private let columns = [
        GridItem(.adaptive(minimum: 154), spacing: AIscendTheme.Spacing.small)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            DashboardSectionHeading(
                eyebrow: "Analysis",
                title: "Skin signal cards",
                subtitle: "Nine key facial skin markers, using realistic sample values until backend data is available."
            )

            LazyVGrid(columns: columns, spacing: AIscendTheme.Spacing.small) {
                ForEach(metrics) { metric in
                    SkinLabsMetricCard(metric: metric)
                }
            }
        }
    }
}

private struct SkinLabsMetricCard: View {
    let metric: SkinLabsMetric

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
                AIscendIconOrb(symbol: metric.symbol, accent: metric.accent, size: 42)

                Spacer(minLength: AIscendTheme.Spacing.xSmall)

                Text("\(metric.score)")
                    .aiscendTextStyle(.metricCompact)
                    .monospacedDigit()
                    .minimumScaleFactor(0.72)
                    .lineLimit(1)
            }

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                Text(metric.title)
                    .aiscendTextStyle(.cardTitle)
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)

                Text(metric.state)
                    .aiscendTextStyle(.caption, color: metric.accent.tint)
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)

                Text(metric.detail)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            SkinLabsProgressBar(progress: metric.normalizedScore, tint: metric.accent.tint)
        }
        .frame(maxWidth: .infinity, minHeight: 178, alignment: .topLeading)
        .padding(AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            AIscendTheme.Colors.surfaceGlass.opacity(0.96),
                            AIscendTheme.Colors.cardGradientEnd.opacity(0.98)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: AIscendTheme.Stroke.thin)
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(metric.title), \(metric.score) out of 100, \(metric.state). \(metric.detail)")
    }
}

private struct SkinLabsBeforeAfterSection: View {
    let comparison: SkinLabsComparison

    var body: some View {
        DashboardGlassCard(tone: .premium) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                DashboardSectionHeading(
                    eyebrow: "Enhanced image",
                    title: "Before and after preview",
                    subtitle: "A sample enhancement pass showing how the skin map can visualize tone, clarity, and hydration changes."
                )

                HStack(spacing: AIscendTheme.Spacing.small) {
                    SkinLabsFacePreviewCard(
                        title: comparison.beforeTitle,
                        detail: comparison.beforeDetail,
                        isEnhanced: false
                    )

                    SkinLabsFacePreviewCard(
                        title: comparison.afterTitle,
                        detail: comparison.afterDetail,
                        isEnhanced: true
                    )
                }
            }
        }
    }
}

private struct SkinLabsFacePreviewCard: View {
    let title: String
    let detail: String
    let isEnhanced: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            ZStack {
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                    .fill(background)

                SkinLabsFaceMap(isEnhanced: isEnhanced)
                    .padding(AIscendTheme.Spacing.medium)

                VStack {
                    HStack {
                        AIscendBadge(
                            title: isEnhanced ? "After" : "Before",
                            symbol: isEnhanced ? "sparkles" : "camera.metering.center.weighted",
                            style: isEnhanced ? .accent : .neutral
                        )
                        Spacer(minLength: 0)
                    }
                    Spacer(minLength: 0)
                }
                .padding(AIscendTheme.Spacing.small)
            }
            .aspectRatio(0.78, contentMode: .fit)
            .frame(maxWidth: .infinity)
            .overlay(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                    .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: AIscendTheme.Stroke.thin)
            )

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                Text(title)
                    .aiscendTextStyle(.cardTitle)
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)

                Text(detail)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title). \(detail)")
    }

    private var background: LinearGradient {
        LinearGradient(
            colors: isEnhanced
                ? [
                    AIscendTheme.Colors.accentPrimary.opacity(0.36),
                    AIscendTheme.Colors.accentMint.opacity(0.18),
                    AIscendTheme.Colors.surfaceGlass.opacity(0.96)
                ]
                : [
                    AIscendTheme.Colors.surfaceMuted.opacity(0.98),
                    AIscendTheme.Colors.accentAmber.opacity(0.12),
                    AIscendTheme.Colors.cardGradientEnd.opacity(0.98)
                ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

private struct SkinLabsFaceMap: View {
    let isEnhanced: Bool

    var body: some View {
        ZStack {
            Ellipse()
                .fill(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(isEnhanced ? 0.28 : 0.18),
                            AIscendTheme.Colors.accentGlow.opacity(isEnhanced ? 0.20 : 0.10),
                            AIscendTheme.Colors.surfaceGlass.opacity(0.38)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    Ellipse()
                        .stroke(Color.white.opacity(isEnhanced ? 0.26 : 0.16), lineWidth: 1)
                )

            VStack(spacing: 16) {
                HStack(spacing: 28) {
                    Capsule()
                        .fill(AIscendTheme.Colors.textPrimary.opacity(0.64))
                        .frame(width: 18, height: 5)
                    Capsule()
                        .fill(AIscendTheme.Colors.textPrimary.opacity(0.64))
                        .frame(width: 18, height: 5)
                }

                Capsule()
                    .fill(AIscendTheme.Colors.textSecondary.opacity(0.42))
                    .frame(width: 8, height: 24)

                Capsule()
                    .stroke(AIscendTheme.Colors.textPrimary.opacity(0.58), lineWidth: 2)
                    .frame(width: 42, height: 16)
            }
            .offset(y: 4)

            skinSignal(x: -34, y: -18, size: 28, tint: AIscendTheme.Colors.error, opacity: isEnhanced ? 0.10 : 0.28)
            skinSignal(x: 34, y: -8, size: 34, tint: AIscendTheme.Colors.accentAmber, opacity: isEnhanced ? 0.08 : 0.22)
            skinSignal(x: -18, y: 38, size: 22, tint: AIscendTheme.Colors.accentCyan, opacity: isEnhanced ? 0.20 : 0.10)

            if isEnhanced {
                Image(systemName: "sparkles")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .offset(x: 42, y: -54)
            }
        }
    }

    private func skinSignal(x: CGFloat, y: CGFloat, size: CGFloat, tint: Color, opacity: Double) -> some View {
        Circle()
            .fill(tint.opacity(opacity))
            .frame(width: size, height: size)
            .blur(radius: isEnhanced ? 8 : 4)
            .offset(x: x, y: y)
    }
}

private struct SkinLabsRecommendationsSection: View {
    let groups: [SkinLabsRecommendationGroup]

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            DashboardSectionHeading(
                eyebrow: "Next actions",
                title: "Recommended protocol",
                subtitle: "Practical steps grouped by skincare, grooming, lifestyle, and optional cosmetic support."
            )

            VStack(spacing: AIscendTheme.Spacing.small) {
                ForEach(groups) { group in
                    SkinLabsRecommendationCard(group: group)
                }
            }
        }
    }
}

private struct SkinLabsRecommendationCard: View {
    let group: SkinLabsRecommendationGroup

    var body: some View {
        DashboardGlassCard(tone: .standard) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                HStack(alignment: .center, spacing: AIscendTheme.Spacing.small) {
                    AIscendIconOrb(symbol: group.symbol, accent: group.accent, size: 44)

                    Text(group.title)
                        .aiscendTextStyle(.cardTitle)

                    Spacer(minLength: 0)
                }

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                    ForEach(group.items, id: \.self) { item in
                        HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(group.accent.tint)
                                .padding(.top, 2)

                            Text(item)
                                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(group.title). \(group.items.joined(separator: " "))")
    }
}

private struct SkinLabsScoreRing: View {
    let score: Int
    let size: CGFloat

    private var progress: Double {
        min(max(Double(score) / 100, 0), 1)
    }

    var body: some View {
        ZStack {
            Circle()
                .stroke(AIscendTheme.Colors.surfaceHighlight.opacity(0.82), lineWidth: 8)

            Circle()
                .trim(from: 0, to: max(progress, 0.04))
                .stroke(
                    AngularGradient(
                        colors: [
                            AIscendTheme.Colors.accentMint,
                            AIscendTheme.Colors.accentGlow,
                            AIscendTheme.Colors.accentPrimary,
                            AIscendTheme.Colors.accentMint
                        ],
                        center: .center
                    ),
                    style: StrokeStyle(lineWidth: 8, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))

            VStack(spacing: 0) {
                Text("\(score)")
                    .aiscendTextStyle(.metricCompact)
                    .monospacedDigit()

                Text("skin")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
            }
        }
        .frame(width: size, height: size)
    }
}

private struct SkinLabsProgressBar: View {
    let progress: Double
    let tint: Color

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.76))

                Capsule(style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                tint.opacity(0.88),
                                AIscendTheme.Colors.accentGlow.opacity(0.86)
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: max(8, proxy.size.width * min(max(progress, 0), 1)))
            }
        }
        .frame(height: 8)
        .accessibilityHidden(true)
    }
}

#Preview {
    ZStack {
        AIscendBackdrop()
        DashboardAmbientLayer()

        ScrollView {
            AIscendSkinLabsDashboardPage {}
                .padding(AIscendTheme.Spacing.screenInset)
        }
    }
    .preferredColorScheme(.dark)
}

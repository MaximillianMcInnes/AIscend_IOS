//
//  RatingsResultsPage.swift
//  AIscend
//

import SwiftUI

struct RatingsResultsPage: View {
    let pageIndex: Int
    let totalPages: Int
    let title: String
    let subtitle: String
    let result: PersistedScanRecord?
    let scoreCards: [ResultsMetricCardModel]
    var showsOnlyOverallScore: Bool = false
    var continueTitle: String = "Continue to Placement"
    var isPaid: Bool = true
    var onUpgrade: () -> Void = {}
    let onSave: () -> Void
    let onShare: () -> Void
    let onContinue: () -> Void

    var body: some View {
        ResultsFullscreenShell(
            title: "Your results",
            subtitle: subtitle,
            step: pageIndex + 1,
            total: totalPages,
            showsBottomCTA: false,
            showsStepPill: false,
            topRight: {
                AIScendShareEntryActions(onSave: onSave, onShare: onShare)
            },
            bottomCTA: {
                EmptyView()
            }
        ) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                ResultsOverviewHero(result: result)

                ResultsBrandWatermarkBar()

                if let potential = potentialItem {
                    ResultsPotentialTile(item: potential, overall: result?.overallScoreValue)
                }

                if !overviewScores.isEmpty {
                    ResultsOverviewScoreGrid(items: overviewScores, onUpgrade: onUpgrade)
                }

                if !isPaid, let area = weakestLockedArea {
                    ResultsWeakestAreaRow(area: area, step: weakestAreaStep(area), onTap: onUpgrade)
                }

                if let insight = overviewInsight {
                    ResultsOverviewInsightPanel(insight: insight)
                }

                ResultsNextButton(
                    title: continueTitle,
                    action: onContinue
                )
            }
        }
    }

    private static let premiumLockedTitles: Set<String> = ["Jaw", "Side profile", "Skin"]

    private var weakestLockedArea: String? {
        guard let scores = result?.payload.result.scores else { return nil }
        // Lips and colour come back as descriptive traits with no score, so only jaw and side profile can be ranked.
        return ResultsWeakestLockedArea.pick([("jaw", scores.jaw), ("side profile", scores.sideProfile)])
    }

    /// One free thing to do about the weakest area, from this scan's findings; its measurements stay locked.
    private func weakestAreaStep(_ area: String) -> GlowupAction {
        let categories: Set<ScanRoutineTaskCategory> = area == "jaw" ? [.jaw] : [.sideProfile, .nose]
        let finding = result.flatMap { record in
            ScanGlowupFindings.findings(in: record.payload).first { $0.kind == .improve && categories.contains($0.category) && ($0.daily ?? $0.weekly) != nil }
        }
        return finding.flatMap { $0.daily ?? $0.weekly } ?? GlowupSharedAction.chinTucks
    }

    private var potentialItem: ResultsOverviewScoreItem? {
        result?.potentialScoreValue.map { ResultsOverviewScoreItem(title: "Potential", value: $0) }
    }

    /// Feature scores only: overall sits in the hero and potential has its own tile.
    private var overviewScores: [ResultsOverviewScoreItem] {
        return [
            result?.payload.result.scores.eyes.map { ResultsOverviewScoreItem(title: "Eyes", value: $0) },
            result?.payload.result.scores.jaw.map { ResultsOverviewScoreItem(title: "Jaw", value: $0) },
            result?.payload.result.scores.sideProfile.map { ResultsOverviewScoreItem(title: "Side profile", value: $0) },
            result?.payload.result.scores.skin.map { ResultsOverviewScoreItem(title: "Skin", value: $0) }
        ].compactMap { $0 }
            .map { item in
                var item = item
                item.isLocked = !isPaid && Self.premiumLockedTitles.contains(item.title)
                return item
            }
    }

    private var overviewInsight: ResultsOverviewInsight? {
        guard let result else { return nil }
        // Free accounts only see eyes, so the insight must not name a locked feature.
        let candidates = [
            result.payload.result.scores.eyes.map { ("Eyes", $0) },
            isPaid ? result.payload.result.scores.jaw.map { ("Jaw", $0) } : nil,
            isPaid ? result.payload.result.scores.sideProfile.map { ("Side profile", $0) } : nil,
            isPaid ? result.payload.result.scores.skin.map { ("Skin", $0) } : nil
        ].compactMap { $0 }
        let strongest = candidates.max { $0.1 < $1.1 }
        let summary = (isPaid ? result.payload.result.scores.combinedSummary : nil)
            ?? strongest.map { "\($0.0) is your strongest score in this scan. I break down exactly why on the next pages." }
        guard strongest != nil || summary != nil else { return nil }
        return ResultsOverviewInsight(strongestFeature: strongest?.0, summary: summary)
    }
}

private struct ResultsOverviewInsight {
    let strongestFeature: String?
    let summary: String?
}

enum ResultsWeakestLockedArea {
    /// The lowest-scoring locked area. Areas without a score are skipped; a tie goes to the earlier candidate.
    static func pick(_ candidates: [(name: String, score: Double?)]) -> String? {
        candidates
            .compactMap { candidate in candidate.score.flatMap { $0.isFinite ? (candidate.name, $0) : nil } }
            .min { $0.1 < $1.1 }?
            .0
    }
}

/// Free-only: names the weakest locked area with one free step; its numbers and full breakdown open the paywall.
private struct ResultsWeakestAreaRow: View {
    let area: String
    let step: GlowupAction
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            ResultsAuroraPanel(intensity: .quiet, cornerRadius: 26) {
                HStack(alignment: .center, spacing: AIscendTheme.Spacing.medium) {
                    CendiView(mood: .thinking, size: 46)

                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                        Text("LOWEST AREA")
                            .font(.system(size: 10, weight: .black, design: .rounded))
                            .tracking(1.3)
                            .foregroundStyle(AIscendTheme.Colors.accentGlow)
                        Text("Your \(area) is your lowest area")
                            .font(.system(size: 17, weight: .black, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                        Text("Try this free: \(step.title)")
                            .font(.system(size: 14, weight: .heavy, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.accentMint)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(step.howTo)
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Text("Premium shows the measurements behind it.")
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer(minLength: 0)

                    Image(systemName: "lock.open.fill")
                        .font(.system(size: 12, weight: .black))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .frame(width: 32, height: 32)
                        .background(
                            LinearGradient(colors: [AIscendTheme.Colors.accentPrimary, AIscendTheme.Colors.accentGlow], startPoint: .leading, endPoint: .trailing),
                            in: Circle()
                        )
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Your \(area) is your lowest area. Try this free: \(step.title). \(step.howTo)")
        .accessibilityHint("Opens Premium for the measurements behind it.")
    }
}

private struct ResultsOverviewInsightPanel: View {
    let insight: ResultsOverviewInsight

    var body: some View {
        ResultsAuroraPanel(intensity: .quiet, cornerRadius: 26) {
            HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                CendiView(mood: .proud, size: 50)
                    .padding(.top, 2)

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                    if let strongestFeature = insight.strongestFeature {
                        Text("STRONGEST FEATURE")
                            .font(.system(size: 10, weight: .black, design: .rounded))
                            .tracking(1.3)
                            .foregroundStyle(AIscendTheme.Colors.accentGlow)
                        Text(strongestFeature)
                            .font(.system(size: 22, weight: .black, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    }
                    if let summary = insight.summary {
                        Text(summary)
                            .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }
}

struct ResultsBrandWatermarkBar: View {
    var body: some View {
        // The rule sits *behind* the pill instead of beside it, so nothing in the
        // row can compete with the wordmark for width and wrap it onto new lines.
        ZStack {
            LinearGradient(
                colors: [
                    .clear,
                    Color.white.opacity(0.20),
                    AIscendTheme.Colors.accentGlow.opacity(0.38),
                    Color.white.opacity(0.20),
                    .clear
                ],
                startPoint: .leading,
                endPoint: .trailing
            )
            .frame(height: 1)

            brandPill
        }
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
    }

    private var brandPill: some View {
        HStack(spacing: 8) {
            Image("BrandMark")
                .resizable()
                .scaledToFit()
                .frame(width: 22, height: 22)
                .clipShape(Circle())

            Text(verbatim: "AIscend")
                .font(.system(size: 15, weight: .heavy, design: .rounded))
                .tracking(0.6)
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .lineLimit(1)
                .fixedSize()
        }
        .padding(.leading, 6)
        .padding(.trailing, 14)
        .padding(.vertical, 6)
        .background(
            Capsule(style: .continuous)
                // Opaque base so the rule never shows through the pill.
                .fill(Color(hex: "100C1E"))
                .overlay(Capsule(style: .continuous).fill(Color.white.opacity(0.05)))
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke(AIscendTheme.Colors.accentGlow.opacity(0.32), lineWidth: 1)
        )
        .fixedSize()
    }
}

private struct ResultsOverviewHero: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let result: PersistedScanRecord?
    @State private var appeared = false

    var body: some View {
        ResultsAuroraPanel(intensity: .hero, cornerRadius: 32) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                ResultsHeroScoreLockup(result: result)

                ResultsPhotoStrip(
                    frontRawValue: result?.meta.frontUrl,
                    sideRawValue: result?.meta.sideUrl
                )
                .resultsHeroPhotoEntrance()
            }
            .opacity(appeared ? 1 : 0)
            .offset(y: reduceMotion ? 0 : (appeared ? 0 : 16))
            .onAppear {
                withAnimation(ResultsMotion.animation(ResultsMotion.gentleSpring, reduceMotion: reduceMotion)) {
                    appeared = true
                }
            }
        }
    }
}

private struct ResultsHeroScoreLockup: View {
    let result: PersistedScanRecord?

    private var score: Double? {
        result?.overallScoreValue.map { min(max($0, 0), 100) }
    }

    private var potentialGain: Double? {
        guard let score, let potential = result?.potentialScoreValue, potential > score else { return nil }
        return potential - score
    }

    var body: some View {
        HStack(alignment: .center, spacing: AIscendTheme.Spacing.large) {
            if let score {
                AnimatedMetricRing(score: score, diameter: 124, lineWidth: 11)
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 12, weight: .bold))
                    Text(result?.tierTitle ?? "AIscend read")
                        .lineLimit(1)
                        .minimumScaleFactor(0.74)
                }
                .font(.system(size: 12, weight: .heavy, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.accentGlow)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(AIscendTheme.Colors.accentGlow.opacity(0.14), in: Capsule())

                Text("Overall score")
                    .font(.system(size: 22, weight: .black, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)

                if score == nil {
                    Text("Unavailable for this scan")
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                } else if let potentialGain {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 11, weight: .black))
                        Text("+\(ScanJSONValue.formatted(number: potentialGain.rounded())) to your potential")
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.accentMint)
                }
            }
            Spacer(minLength: 0)
        }
    }
}

private struct ResultsOverviewScoreGrid: View {
    let items: [ResultsOverviewScoreItem]
    let onUpgrade: () -> Void

    private let columns = [
        GridItem(.flexible(), spacing: AIscendTheme.Spacing.small),
        GridItem(.flexible(), spacing: AIscendTheme.Spacing.small)
    ]

    var body: some View {
        LazyVGrid(columns: columns, spacing: AIscendTheme.Spacing.small) {
            ForEach(items) { item in
                ResultsOverviewScoreTile(item: item, onUpgrade: onUpgrade)
            }
        }
    }
}

private struct ResultsOverviewScoreItem: Identifiable {
    let title: String
    let value: Double
    var isLocked: Bool = false

    var id: String { title }

    var clampedValue: Double {
        min(max(value.isFinite ? value : 0, 0), 100)
    }

    var displayValue: String {
        ScanJSONValue.formatted(number: clampedValue.rounded())
    }
}

private struct ResultsOverviewScoreTile: View {
    let item: ResultsOverviewScoreItem
    let onUpgrade: () -> Void

    var body: some View {
        if item.isLocked {
            Button(action: onUpgrade) { lockedTile }
                .buttonStyle(.plain)
                .accessibilityLabel("\(item.title). Premium. Unlock to view this score.")
        } else {
            tileContent
        }
    }

    private var lockedTile: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(item.title)
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Image(systemName: "lock.fill")
                    .font(.system(size: 10, weight: .black))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    .frame(width: 22, height: 22)
                    .background(AIscendTheme.Colors.accentGlow.opacity(0.16), in: Circle())
            }

            // A blurred stand-in number: the real score never renders for free accounts.
            Text("88")
                .font(.system(size: 34, weight: .black, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary.opacity(0.7))
                .blur(radius: 9)
                .accessibilityHidden(true)

            HStack(spacing: 5) {
                Image(systemName: "lock.open.fill")
                    .font(.system(size: 10, weight: .black))
                Text("Unlock")
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
            }
            .foregroundStyle(AIscendTheme.Colors.textPrimary)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                LinearGradient(colors: [AIscendTheme.Colors.accentPrimary, AIscendTheme.Colors.accentGlow], startPoint: .leading, endPoint: .trailing),
                in: Capsule()
            )
        }
        .frame(maxWidth: .infinity, minHeight: 118, alignment: .topLeading)
        .padding(AIscendTheme.Spacing.medium)
        .background(tileBackground(locked: true))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(AIscendTheme.Colors.accentGlow.opacity(0.22), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
        )
    }

    private var tileContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(item.title)
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 4)
                Text(scoreDescriptor)
                    .font(.system(size: 10, weight: .heavy, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.accentMint)
                    .lineLimit(1)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(AIscendTheme.Colors.accentMint.opacity(0.12), in: Capsule())
            }

            HStack(alignment: .firstTextBaseline, spacing: 2) {
                ResultsAnimatedScoreText(value: item.clampedValue.rounded(), fontSize: 34)
                Text("/100")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
            }

            ResultsScoreBar(value: item.clampedValue)
        }
        .frame(maxWidth: .infinity, minHeight: 118, alignment: .topLeading)
        .padding(AIscendTheme.Spacing.medium)
        .background(tileBackground(locked: false))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(Color.white.opacity(0.10), lineWidth: 1)
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(item.title), \(item.displayValue) out of 100, \(scoreDescriptor)")
    }

    private func tileBackground(locked: Bool) -> some View {
        RoundedRectangle(cornerRadius: 24, style: .continuous)
            .fill(
                LinearGradient(
                    colors: [
                        Color.white.opacity(0.07),
                        Color(hex: locked ? "2A1650" : "211033").opacity(0.72),
                        Color.white.opacity(0.03)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            // Shadow the shape only; shadowing the whole tile forces an
            // offscreen pass over the text on every scroll frame.
            .shadow(color: Color.black.opacity(0.18), radius: 16, x: 0, y: 10)
    }

    private var scoreDescriptor: String {
        ResultsOverviewScoreItem.descriptor(for: item.clampedValue)
    }
}

private extension ResultsOverviewScoreItem {
    static func descriptor(for value: Double) -> String {
        switch value {
        case 86...:
            "High signal"
        case 70..<86:
            "Strong base"
        case 50..<70:
            "Buildable"
        default:
            "Needs focus"
        }
    }
}

private struct ResultsScoreBar: View {
    let value: Double

    var body: some View {
        ZStack(alignment: .leading) {
            Capsule(style: .continuous)
                .fill(Color.white.opacity(0.10))

            Capsule(style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [AIscendTheme.Colors.accentMint, AIscendTheme.Colors.accentGlow],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .scaleEffect(x: CGFloat(min(max(value / 100, 0), 1)), y: 1, anchor: .leading)
        }
        .frame(height: 6)
    }
}

/// The score worth chasing: full width, glowing, with how far it sits above today.
private struct ResultsPotentialTile: View {
    let item: ResultsOverviewScoreItem
    let overall: Double?

    private var gain: Double? {
        guard let overall, item.clampedValue > overall else { return nil }
        return item.clampedValue - overall
    }

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.medium) {
            VStack(alignment: .leading, spacing: 6) {
                Text("YOUR POTENTIAL")
                    .font(.system(size: 10, weight: .black, design: .rounded))
                    .tracking(1.3)
                    .foregroundStyle(AIscendTheme.Colors.accentMint)
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    ResultsAnimatedScoreText(value: item.clampedValue.rounded(), fontSize: 40)
                    Text("/100")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                }
                ResultsScoreBar(value: item.clampedValue)
                    .frame(maxWidth: 180)
            }

            Spacer(minLength: 0)

            VStack(spacing: 6) {
                CendiView(mood: .celebrating, size: 58, showsHalo: false, isInteractive: false)
                if let gain {
                    Text("+\(ScanJSONValue.formatted(number: gain.rounded())) pts")
                        .font(.system(size: 13, weight: .black, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.accentMint)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(AIscendTheme.Colors.accentMint.opacity(0.14), in: Capsule())
                }
            }
        }
        .padding(AIscendTheme.Spacing.mediumLarge)
        .background(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(hex: "2B1758"), Color(hex: "1A0F35")],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .modifier(ResultsPotentialGlow())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Potential, \(item.displayValue) out of 100")
    }
}

/// Potential is the score we want people to chase, so its tile breathes with a purple glow.
private struct ResultsPotentialGlow: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var glows = false

    func body(content: Content) -> some View {
        content
            .overlay(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .stroke(
                        LinearGradient(
                            colors: [AIscendTheme.Colors.accentGlow, AIscendTheme.Colors.accentMint, AIscendTheme.Colors.accentGlow],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1.6
                    )
                    .opacity(glows ? 1 : 0.55)
            )
            .background(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(AIscendTheme.Colors.accentGlow.opacity(0.22))
                    .blur(radius: glows ? 22 : 12)
                    .scaleEffect(glows ? 1.04 : 0.98)
            )
            .onAppear {
                guard !reduceMotion else {
                    glows = true
                    return
                }
                withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) {
                    glows = true
                }
            }
    }
}

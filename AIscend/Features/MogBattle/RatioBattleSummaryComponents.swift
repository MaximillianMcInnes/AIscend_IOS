//
//  RatioBattleSummaryComponents.swift
//  AIscend
//

import SwiftUI
import UIKit

struct CategoryBattleScoreView: View {
    let score: CategoryBattleScore
    let personAName: String
    let personBName: String
    let revealed: Bool
    let reduceMotion: Bool

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            scoreSide(name: personAName, wins: score.personAWins, tint: MogBattleParticipantSlot.person1.accent)

            VStack(spacing: 2) {
                Text("—")
                    .font(.title2.weight(.black))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                Text("CATEGORY")
                    .font(.caption2.weight(.bold))
                    .tracking(1)
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
            }

            scoreSide(name: personBName, wins: score.personBWins, tint: MogBattleParticipantSlot.person2.accent)
        }
        .padding(AIscendTheme.Spacing.small)
        .background(RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium).fill(AIscendTheme.Colors.surfaceGlass))
        .overlay(RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium).stroke(AIscendTheme.Colors.borderSubtle))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Category score. \(personAName) \(score.personAWins), \(personBName) \(score.personBWins). \(score.ties) ties.")
    }

    private func scoreSide(name: String, wins: Int, tint: Color) -> some View {
        VStack(spacing: 2) {
            RatioBattleAnimatedNumber(
                value: revealed ? Double(wins) : 0,
                formatter: { String(Int($0.rounded())) },
                font: .system(size: 30, weight: .black, design: .rounded),
                color: tint
            )
            Text(name)
                .font(.caption.weight(.bold))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
    }
}

struct CategoryWinnerBanner: View {
    let score: CategoryBattleScore
    let category: RatioCategory
    let personAName: String
    let personBName: String

    private var presentation: (title: String, subtitle: String, symbol: String, tint: Color) {
        switch score.winner {
        case .personA:
            return ("\(personAName) wins \(category.rawValue)", methodText, "crown.fill", MogBattleParticipantSlot.person1.accent)
        case .personB:
            return ("\(personBName) wins \(category.rawValue)", methodText, "crown.fill", MogBattleParticipantSlot.person2.accent)
        case .tie:
            return ("Category tied", methodText, "equal.circle.fill", AIscendTheme.Colors.success)
        case .inconclusive, .unsupported:
            return ("Insufficient comparable measurements", "No category winner was assigned.", "questionmark.circle.fill", AIscendTheme.Colors.textMuted)
        }
    }

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            Image(systemName: presentation.symbol)
                .font(.headline.weight(.bold))
                .foregroundStyle(presentation.tint)
                .frame(width: 38, height: 38)
                .background(Circle().fill(presentation.tint.opacity(0.13)))

            VStack(alignment: .leading, spacing: 2) {
                Text(presentation.title)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                Text(presentation.subtitle)
                    .font(.caption2)
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
            }
            Spacer(minLength: 0)
        }
        .padding(AIscendTheme.Spacing.small)
        .background(RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium).fill(presentation.tint.opacity(0.09)))
        .overlay(RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium).stroke(presentation.tint.opacity(0.34)))
        .accessibilityElement(children: .combine)
    }

    private var methodText: String {
        switch score.method {
        case .weightedRatioWins: "Determined by weighted ratio wins."
        case .totalBackendPoints: "Weighted wins tied; backend points decided the category."
        case .finalTie: "Weighted wins and backend points remained level."
        case .noComparableRatios: "No supported comparison counted in this category."
        }
    }
}

struct CategoryMetricRecap: View {
    let comparison: RatioComparison

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: comparison.countsTowardTotal ? "checkmark.circle.fill" : "minus.circle")
                .foregroundStyle(comparison.countsTowardTotal ? RatioBattlePresentation.tint(for: comparison.category) : AIscendTheme.Colors.textMuted)
            Text(comparison.displayName)
                .lineLimit(1)
            Text(recapResult)
                .foregroundStyle(AIscendTheme.Colors.textMuted)
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(AIscendTheme.Colors.textSecondary)
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .background(Capsule().fill(Color.white.opacity(0.05)))
        .accessibilityElement(children: .combine)
    }

    private var recapResult: String {
        switch comparison.winner {
        case .personA: "A"
        case .personB: "B"
        case .tie: "Tie"
        case .inconclusive, .unsupported: "Excluded"
        }
    }
}

struct StrongestWinCard: View {
    let title: String
    let comparison: RatioComparison?
    let tint: Color

    var body: some View {
        summaryCard(
            title: title,
            value: comparison?.displayName ?? "No winning metric",
            detail: comparison.flatMap { RatioBattleFormatter.comparisonMargin($0) } ?? "—",
            symbol: "bolt.fill",
            tint: tint
        )
    }
}

struct ClosestBattleCard: View {
    let comparison: RatioComparison?

    var body: some View {
        summaryCard(
            title: "Closest battle",
            value: comparison?.displayName ?? "No comparable metric",
            detail: comparison.flatMap { RatioBattleFormatter.comparisonMargin($0) } ?? "—",
            symbol: "arrow.left.and.right",
            tint: AIscendTheme.Colors.success
        )
    }
}

private func summaryCard(
    title: String,
    value: String,
    detail: String,
    symbol: String,
    tint: Color
) -> some View {
    VStack(alignment: .leading, spacing: 4) {
        Label(title, systemImage: symbol)
            .font(.caption2.weight(.bold))
            .foregroundStyle(tint)
        Text(value)
            .font(.caption.weight(.semibold))
            .foregroundStyle(AIscendTheme.Colors.textPrimary)
            .lineLimit(2)
        Text(detail)
            .font(.caption2.monospacedDigit())
            .foregroundStyle(AIscendTheme.Colors.textMuted)
            .lineLimit(1)
    }
    .padding(9)
    .frame(maxWidth: .infinity, minHeight: 78, alignment: .topLeading)
    .background(RoundedRectangle(cornerRadius: AIscendTheme.Radius.small).fill(AIscendTheme.Colors.surfaceMuted.opacity(0.86)))
    .overlay(RoundedRectangle(cornerRadius: AIscendTheme.Radius.small).stroke(tint.opacity(0.24)))
    .accessibilityElement(children: .combine)
}

struct RatioBattleReviewIndex: View {
    let comparisons: [RatioComparison]
    let personAName: String
    let personBName: String
    let onSelect: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private var filtered: [RatioComparison] {
        guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return comparisons }
        return comparisons.filter {
            $0.displayName.localizedCaseInsensitiveContains(query)
                || $0.category.rawValue.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        NavigationStack {
            List(filtered) { comparison in
                Button {
                    dismiss()
                    onSelect(comparison.id)
                } label: {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text(comparison.displayName).font(.headline)
                            Spacer(minLength: 8)
                            Text(resultText(comparison.winner))
                                .font(.caption.weight(.bold))
                                .foregroundStyle(resultTint(comparison.winner))
                        }
                        Text(comparison.category.rawValue)
                            .font(.caption)
                            .foregroundStyle(RatioBattlePresentation.tint(for: comparison.category))
                        HStack {
                            Text("\(personAName): \(RatioBattleFormatter.measurement(comparison.personA))")
                            Spacer(minLength: 8)
                            Text("\(personBName): \(RatioBattleFormatter.measurement(comparison.personB))")
                        }
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    }
                    .padding(.vertical, 4)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Returns directly to this ratio slide")
                .accessibilityIdentifier("ratio-review-index-\(comparison.id)")
                .listRowBackground(AIscendTheme.Colors.surfaceMuted)
            }
            .scrollContentBackground(.hidden)
            .background(AIscendTheme.Colors.appBackground)
            .searchable(text: $query, prompt: "Search ratios or categories")
            .navigationTitle("Review Ratios")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func resultText(_ winner: RatioWinner) -> String {
        switch winner {
        case .personA: "A wins"
        case .personB: "B wins"
        case .tie: "Tie"
        case .inconclusive: "Inconclusive"
        case .unsupported: "Unsupported"
        }
    }

    private func resultTint(_ winner: RatioWinner) -> Color {
        switch winner {
        case .personA: MogBattleParticipantSlot.person1.accent
        case .personB: MogBattleParticipantSlot.person2.accent
        case .tie: AIscendTheme.Colors.success
        case .inconclusive, .unsupported: AIscendTheme.Colors.textMuted
        }
    }
}

struct RatioBattleScoreBreakdownSheet: View {
    let result: RatioBattleResult
    let personAName: String
    let personBName: String

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: AIscendTheme.Spacing.small) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("How the winner is picked")
                            .font(.headline)
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        Text(RatioBattleVerdict(result: result, personAName: personAName, personBName: personBName).methodExplanation)
                        Text("\(result.summary.totalExcluded) measurement\(result.summary.totalExcluded == 1 ? " was" : "s were") left out because they couldn't be read fairly on both photos. They never count for or against anyone.")
                    }
                    .font(.subheadline)
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(AIscendTheme.Spacing.medium)
                    .background(RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium).fill(AIscendTheme.Colors.surfaceGlass))

                    Text("BY AREA OF THE FACE")
                        .font(.caption2.weight(.bold))
                        .tracking(1.2)
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 6)

                    ForEach(result.summary.categoryScores.filter { $0.category != .unsupported }) { score in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(score.category.rawValue)
                                .font(.headline)
                                .foregroundStyle(RatioBattlePresentation.tint(for: score.category))
                            HStack {
                                Text("\(personAName) \(score.personAWins)")
                                Spacer()
                                Text("\(score.ties) ties")
                                Spacer()
                                Text("\(score.personBWins) \(personBName)")
                            }
                            .font(.subheadline.monospacedDigit().weight(.semibold))
                            Text(RatioBattlePresentation.categorySummary(score: score, personAName: personAName, personBName: personBName))
                                .font(.caption)
                                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        }
                        .padding(AIscendTheme.Spacing.medium)
                        .background(RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium).fill(AIscendTheme.Colors.surfaceGlass))
                    }
                }
                .padding(AIscendTheme.Spacing.screenInset)
            }
            .background(AIscendTheme.Colors.appBackground)
            .navigationTitle("How it's scored")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .preferredColorScheme(.dark)
    }
}

/// 9:16 story-ready result card. Rendered off-screen at 1080×1920.
struct RatioBattleShareCard: View {
    static let size = CGSize(width: 1080, height: 1920)

    let result: RatioBattleResult
    let personAName: String
    let personBName: String
    let personAImage: UIImage?
    let personBImage: UIImage?
    let includePhotos: Bool

    private var verdict: RatioBattleVerdict {
        RatioBattleVerdict(result: result, personAName: personAName, personBName: personBName)
    }

    var body: some View {
        let verdict = verdict
        ZStack {
            AIscendTheme.Colors.appBackground
            RadialGradient(
                colors: [verdict.winnerTint.opacity(0.42), .clear],
                center: .init(x: 0.5, y: 0.3),
                startRadius: 40,
                endRadius: 900
            )
            LinearGradient(
                colors: [.clear, AIscendTheme.Colors.accentDeep.opacity(0.45)],
                startPoint: .center,
                endPoint: .bottom
            )

            VStack(spacing: 0) {
                HStack {
                    Text("AISCEND")
                        .font(.system(size: 34, weight: .black))
                        .tracking(8)
                    Spacer()
                    Text("MOG BATTLE")
                        .font(.system(size: 26, weight: .heavy))
                        .tracking(4)
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                }
                .padding(.top, 40)

                Spacer(minLength: 60)

                portraits(verdict)

                Spacer(minLength: 50)

                VStack(spacing: 10) {
                    if let winnerName = verdict.winnerName {
                        Text(winnerName.uppercased())
                            .font(.system(size: 56, weight: .heavy, design: .rounded))
                            .tracking(4)
                            .foregroundStyle(verdict.winnerTint)
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)
                    }
                    Text(verdict.headline)
                        .font(.system(size: verdict.hasWinner ? 210 : 140, weight: .black, design: .rounded))
                        .foregroundStyle(LinearGradient(colors: [.white, verdict.winnerTint], startPoint: .top, endPoint: .bottom))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    if verdict.hasWinner || verdict.outcome == .tie {
                        RatioBattleMogLevelPill(level: verdict.mogLevel, tint: verdict.winnerTint)
                            .scaleEffect(2.4)
                            .padding(.top, 34)
                    }
                }

                Spacer(minLength: 70)

                if verdict.hasPillars {
                    VStack(spacing: 26) {
                        ForEach(verdict.pillars) { pillar in
                            pillarRow(pillar)
                        }
                    }
                    .padding(40)
                    .background(RoundedRectangle(cornerRadius: 44, style: .continuous).fill(Color.white.opacity(0.06)))
                    .overlay(RoundedRectangle(cornerRadius: 44, style: .continuous).stroke(Color.white.opacity(0.1), lineWidth: 2))
                } else {
                    ratioTally(verdict)
                }

                Spacer(minLength: 60)

                VStack(spacing: 12) {
                    Text("Who mogs you?")
                        .font(.system(size: 46, weight: .black, design: .rounded))
                    Text("Battle anyone on AIscend")
                        .font(.system(size: 30, weight: .semibold))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                }
                .padding(.bottom, 40)
            }
            .padding(.horizontal, 72)
        }
        .foregroundStyle(AIscendTheme.Colors.textPrimary)
    }

    private func portraits(_ verdict: RatioBattleVerdict) -> some View {
        HStack(alignment: .center, spacing: 36) {
            portrait(image: personAImage, name: personAName, side: .personA, verdict: verdict)
            portrait(image: personBImage, name: personBName, side: .personB, verdict: verdict)
        }
    }

    private func portrait(image: UIImage?, name: String, side: RatioBattleVerdict.Side, verdict: RatioBattleVerdict) -> some View {
        let isWinner = verdict.winnerSide == side
        let isLoser = verdict.hasWinner && !isWinner
        let tint = side == .personA ? MogBattleParticipantSlot.person1.accent : MogBattleParticipantSlot.person2.accent
        let width: CGFloat = isWinner ? 400 : (isLoser ? 300 : 360)

        return VStack(spacing: 22) {
            RatioBattlePhotoTile(image: includePhotos ? image : nil, name: name, cornerRadius: 48)
                .frame(width: width, height: width * 1.3)
                .grayscale(isLoser ? 0.9 : 0)
                .overlay(
                    RoundedRectangle(cornerRadius: 48, style: .continuous)
                        .stroke(isWinner ? tint : tint.opacity(0.4), lineWidth: isWinner ? 8 : 3)
                )
                .overlay {
                    if isLoser {
                        Text("MOGGED")
                            .font(.system(size: 64, weight: .black, design: .rounded))
                            .tracking(4)
                            .foregroundStyle(AIscendTheme.Colors.error)
                            .padding(.horizontal, 24)
                            .padding(.vertical, 8)
                            .background(RoundedRectangle(cornerRadius: 14).fill(Color.black.opacity(0.4)))
                            .overlay(RoundedRectangle(cornerRadius: 14).stroke(AIscendTheme.Colors.error, lineWidth: 8))
                            .rotationEffect(.degrees(-14))
                    }
                }
                .overlay(alignment: .top) {
                    if isWinner {
                        Image(systemName: "crown.fill")
                            .font(.system(size: 110, weight: .bold))
                            .foregroundStyle(LinearGradient(colors: [Color(hex: "FFE08A"), AIscendTheme.Colors.accentAmber], startPoint: .top, endPoint: .bottom))
                            .rotationEffect(.degrees(-8))
                            .offset(y: -96)
                    }
                }
                .shadow(color: isWinner ? tint.opacity(0.6) : .clear, radius: 60)

            Text(name)
                .font(.system(size: 36, weight: .bold))
                .foregroundStyle(isLoser ? AIscendTheme.Colors.textMuted : AIscendTheme.Colors.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .frame(maxWidth: width)
        }
    }

    private func pillarRow(_ pillar: RatioBattlePillarResult) -> some View {
        HStack(spacing: 24) {
            Text(pillar.pillar.title.uppercased())
                .font(.system(size: 28, weight: .heavy))
                .tracking(2)
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                .frame(width: 270, alignment: .leading)

            if pillar.isAvailable {
                Text(MogBattleValueFormatter.score(pillar.personA))
                    .font(.system(size: 38, weight: .black, design: .rounded).monospacedDigit())
                    .foregroundStyle(pillar.winner == .personA ? MogBattleParticipantSlot.person1.accent : AIscendTheme.Colors.textMuted)
                    .frame(width: 110, alignment: .trailing)
                GeometryReader { geometry in
                    let half = (geometry.size.width - 8) / 2
                    HStack(spacing: 8) {
                        ZStack(alignment: .trailing) {
                            Capsule().fill(Color.white.opacity(0.08))
                            Capsule().fill(MogBattleParticipantSlot.person1.accent.opacity(pillar.winner == .personA ? 1 : 0.4))
                                .frame(width: half * barFraction(pillar.personA))
                        }
                        .frame(width: half)
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.08))
                            Capsule().fill(MogBattleParticipantSlot.person2.accent.opacity(pillar.winner == .personB ? 1 : 0.4))
                                .frame(width: half * barFraction(pillar.personB))
                        }
                        .frame(width: half)
                    }
                }
                .frame(height: 22)
                Text(MogBattleValueFormatter.score(pillar.personB))
                    .font(.system(size: 38, weight: .black, design: .rounded).monospacedDigit())
                    .foregroundStyle(pillar.winner == .personB ? MogBattleParticipantSlot.person2.accent : AIscendTheme.Colors.textMuted)
                    .frame(width: 110, alignment: .leading)
            } else {
                Text("—")
                    .font(.system(size: 38, weight: .black))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private func ratioTally(_ verdict: RatioBattleVerdict) -> some View {
        HStack(spacing: 40) {
            Text("\(verdict.personARatioWins)")
                .foregroundStyle(MogBattleParticipantSlot.person1.accent)
            Text("–").foregroundStyle(AIscendTheme.Colors.textMuted)
            Text("\(verdict.personBRatioWins)")
                .foregroundStyle(MogBattleParticipantSlot.person2.accent)
        }
        .font(.system(size: 140, weight: .black, design: .rounded).monospacedDigit())
        .overlay(alignment: .bottom) {
            Text("RATIOS WON")
                .font(.system(size: 28, weight: .heavy))
                .tracking(4)
                .foregroundStyle(AIscendTheme.Colors.textMuted)
                .offset(y: 40)
        }
    }

    private func barFraction(_ value: Double?) -> CGFloat {
        CGFloat(min(max((value ?? 0) / 100, 0.04), 1))
    }
}

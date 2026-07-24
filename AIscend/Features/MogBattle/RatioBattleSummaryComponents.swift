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
            .navigationTitle("Score Breakdown")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .preferredColorScheme(.dark)
    }
}

struct RatioBattleShareOptionsSheet: View {
    let canIncludePhotos: Bool
    let onShare: (Bool) -> Void
    let onSave: (Bool) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var includePhotos = false

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                Label("Privacy-first share card", systemImage: "hand.raised.fill")
                    .font(.headline)
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)

                Text("The card includes display names, the final score, category score and winner. It never includes email addresses, user IDs or API metadata.")
                    .font(.subheadline)
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)

                Toggle("Include competitor photos", isOn: $includePhotos)
                    .disabled(!canIncludePhotos)
                    .tint(AIscendTheme.Colors.accentGlow)

                if !canIncludePhotos {
                    Text("Photos are unavailable for this battle.")
                        .font(.caption)
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                }

                Spacer()

                Button {
                    dismiss()
                    onShare(includePhotos && canIncludePhotos)
                } label: {
                    AIscendButtonLabel(title: "Share Result", leadingSymbol: "square.and.arrow.up")
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))

                Button {
                    dismiss()
                    onSave(includePhotos && canIncludePhotos)
                } label: {
                    AIscendButtonLabel(title: "Save Result", leadingSymbol: "square.and.arrow.down")
                }
                .buttonStyle(AIscendButtonStyle(variant: .secondary))
            }
            .padding(AIscendTheme.Spacing.screenInset)
            .background(AIscendTheme.Colors.appBackground)
            .navigationTitle("Share Options")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
        }
        .preferredColorScheme(.dark)
    }
}

struct RatioBattleShareCard: View {
    let result: RatioBattleResult
    let personAName: String
    let personBName: String
    let personAImage: UIImage?
    let personBImage: UIImage?
    let includePhotos: Bool

    var body: some View {
        ZStack {
            AIscendTheme.Colors.appBackground
            Circle()
                .fill(AIscendTheme.Colors.accentPrimary.opacity(0.2))
                .frame(width: 620, height: 620)
                .blur(radius: 100)
                .offset(x: 380, y: -500)

            VStack(spacing: 30) {
                HStack {
                    VStack(alignment: .leading, spacing: 7) {
                        Text("AISCEND").font(.system(size: 30, weight: .black)).tracking(6)
                        Text("RATIO BATTLE // RESULT")
                            .font(.system(size: 20, weight: .bold))
                            .tracking(2)
                            .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    }
                    Spacer()
                    Image(systemName: "shield.checkered")
                        .font(.system(size: 36, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                }

                Text(RatioBattlePresentation.overallWinnerTitle(result.summary.overallWinner, personAName: personAName, personBName: personBName))
                    .font(.system(size: 48, weight: .black, design: .rounded))
                    .multilineTextAlignment(.center)

                HStack(spacing: 26) {
                    shareCompetitor(name: personAName, image: includePhotos ? personAImage : nil, wins: result.summary.personAWins, categoryWins: result.summary.personACategoryWins)
                    Text("—").font(.system(size: 34, weight: .black)).foregroundStyle(AIscendTheme.Colors.textMuted)
                    shareCompetitor(name: personBName, image: includePhotos ? personBImage : nil, wins: result.summary.personBWins, categoryWins: result.summary.personBCategoryWins)
                }

                HStack(spacing: 12) {
                    shareStat("\(result.summary.ties)", "TIES")
                    shareStat("\(result.summary.totalExcluded)", "EXCLUDED")
                    shareStat(RatioBattlePresentation.overallMethodTitle(result.summary.overallMethod), "DECISION")
                }

                Spacer()
                Text("Based only on supported measurements available for this battle.")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
            }
            .padding(58)
        }
        .foregroundStyle(AIscendTheme.Colors.textPrimary)
    }

    private func shareCompetitor(name: String, image: UIImage?, wins: Int, categoryWins: Int) -> some View {
        VStack(spacing: 12) {
            Group {
                if let image { Image(uiImage: image).resizable().scaledToFill() }
                else { Image(systemName: "person.crop.circle.fill").resizable().scaledToFit().padding(24).foregroundStyle(AIscendTheme.Colors.textMuted) }
            }
            .frame(width: 210, height: 240)
            .background(AIscendTheme.Colors.surfaceGlass)
            .clipShape(RoundedRectangle(cornerRadius: 28))

            Text(name).font(.system(size: 26, weight: .bold)).lineLimit(1)
            Text("\(wins) ratio wins").font(.system(size: 22, weight: .black)).monospacedDigit()
            Text("\(categoryWins) category wins").font(.system(size: 17, weight: .semibold)).foregroundStyle(AIscendTheme.Colors.textSecondary)
        }
        .frame(maxWidth: .infinity)
    }

    private func shareStat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 6) {
            Text(value).font(.system(size: 22, weight: .black)).lineLimit(2).minimumScaleFactor(0.65)
            Text(label).font(.system(size: 14, weight: .bold)).tracking(1.2).foregroundStyle(AIscendTheme.Colors.textMuted)
        }
        .padding(18)
        .frame(maxWidth: .infinity, minHeight: 90)
        .background(RoundedRectangle(cornerRadius: 18).fill(AIscendTheme.Colors.surfaceGlass))
    }
}

//
//  RatioBattleResultsComponents.swift
//  AIscend
//

import SwiftUI
import UIKit

struct RatioBattleProgressSegment: Identifiable, Equatable {
    enum Kind: Equatable {
        case reveal
        case pillars
        case ratio
        case categorySummary
        case verdict
    }

    let id: String
    let category: RatioCategory?
    let kind: Kind
}

struct RatioBattleProgress: View {
    let current: Int
    let segments: [RatioBattleProgressSegment]

    @RatioBattleReduceMotionValue private var reduceMotion
    @State private var displayedCurrent = 0

    private var currentSegment: RatioBattleProgressSegment? {
        segments.indices.contains(current) ? segments[current] : nil
    }

    var body: some View {
        VStack(spacing: AIscendTheme.Spacing.xSmall) {
            HStack(spacing: AIscendTheme.Spacing.small) {
                Text(currentSegment?.category?.rawValue ?? progressLabel)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(currentSegment?.category.map(RatioBattlePresentation.tint(for:)) ?? AIscendTheme.Colors.textSecondary)
                    .lineLimit(1)

                Spacer(minLength: AIscendTheme.Spacing.small)

                Text("\(current + 1) of \(max(segments.count, 1))")
                    .font(.caption.monospacedDigit().weight(.semibold))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
            }

            HStack(spacing: 3) {
                ForEach(Array(segments.enumerated()), id: \.element.id) { index, segment in
                    Capsule()
                        .fill(segmentTint(segment, isComplete: index <= displayedCurrent))
                        .frame(height: segment.kind == .categorySummary ? 7 : 4)
                        .overlay {
                            if segment.kind == .categorySummary {
                                Capsule().stroke(Color.white.opacity(0.34), lineWidth: 0.5)
                            }
                        }
                        .scaleEffect(x: index <= displayedCurrent ? 1 : 0.72, anchor: .leading)
                        .accessibilityHidden(true)
                }
            }
        }
        .onAppear { displayedCurrent = current }
        .onChange(of: current) { _, newValue in
            if reduceMotion {
                displayedCurrent = newValue
            } else {
                withAnimation(.easeOut(duration: RatioBattleMotion.progressDrawDuration)) {
                    displayedCurrent = newValue
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Battle progress, page \(current + 1) of \(max(segments.count, 1)). \(progressLabel)")
    }

    private var progressLabel: String {
        switch currentSegment?.kind {
        case .categorySummary: "Category summary"
        case .pillars: "The four pillars"
        case .verdict: "The verdict"
        case .reveal, .ratio, nil: "Ratio breakdown"
        }
    }

    private func segmentTint(_ segment: RatioBattleProgressSegment, isComplete: Bool) -> Color {
        guard isComplete else { return AIscendTheme.Colors.surfaceInteractive }
        if segment.kind == .categorySummary { return AIscendTheme.Colors.accentGlow }
        return segment.category.map(RatioBattlePresentation.tint(for:)) ?? AIscendTheme.Colors.accentCyan
    }
}

struct RatioCompetitorPanel: View {
    let name: String
    let image: UIImage?
    let measurement: RatioMeasurement
    let idealDistance: Double?
    let accent: Color
    let isHighlighted: Bool
    let compact: Bool
    let animateValue: Bool

    @RatioBattleReduceMotionValue private var reduceMotion

    var body: some View {
        VStack(spacing: compact ? 6 : AIscendTheme.Spacing.xSmall) {
            competitorPhoto

            Text(name)
                .font((compact ? Font.caption : Font.subheadline).weight(.bold))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)

            if measurement.wasReturned, measurement.supported {
                RatioValueBadge(
                    measurement: measurement,
                    accent: accent,
                    compact: compact,
                    animateValue: animateValue
                )

                HStack(spacing: 5) {
                    RatioPointsBadge(points: measurement.points, compact: compact)
                    RatioRankBadge(rank: measurement.rank, compact: compact)
                }

                if let idealDistance {
                    Text("Distance from ideal: \(RatioBattleFormatter.decimalRatio(idealDistance))")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            } else {
                RatioUnsupportedState(
                    reason: measurement.unsupportedReason,
                    isMissing: !measurement.wasReturned,
                    compact: true
                )
            }
        }
        .padding(compact ? 9 : AIscendTheme.Spacing.small)
        .frame(maxWidth: .infinity)
        .frame(minHeight: compact ? 142 : 184)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                .fill(isHighlighted ? accent.opacity(0.12) : AIscendTheme.Colors.surfaceGlass.opacity(0.86))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                .stroke(isHighlighted ? accent.opacity(0.72) : AIscendTheme.Colors.borderSubtle, lineWidth: isHighlighted ? 1.5 : 1)
        )
        .shadow(color: isHighlighted ? accent.opacity(0.18) : .clear, radius: 8, y: 3)
        .scaleEffect(!reduceMotion && isHighlighted ? 1.01 : 1)
        .offset(y: !reduceMotion && isHighlighted ? -2 : 0)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(RatioBattlePresentation.competitorAccessibilityLabel(name: name, measurement: measurement))
    }

    @ViewBuilder
    private var competitorPhoto: some View {
        if let image {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: compact ? 42 : 56, height: compact ? 42 : 56)
                .clipShape(Circle())
                .overlay(Circle().stroke(accent.opacity(0.8), lineWidth: 2))
                .accessibilityHidden(true)
        } else {
            Image(systemName: "person.crop.circle.fill")
                .resizable()
                .scaledToFit()
                .foregroundStyle(AIscendTheme.Colors.textMuted)
                .frame(width: compact ? 42 : 56, height: compact ? 42 : 56)
                .accessibilityHidden(true)
        }
    }
}

struct RatioValueBadge: View {
    let measurement: RatioMeasurement
    let accent: Color
    let compact: Bool
    let animateValue: Bool

    var body: some View {
        VStack(spacing: 1) {
            RatioBattleAnimatedNumber(
                value: animateValue ? (measurement.value ?? 0) : 0,
                formatter: { RatioBattleFormatter.normalizedRaw($0) },
                font: .system(size: compact ? 20 : 26, weight: .black, design: .rounded)
            )
                .lineLimit(1)
                .minimumScaleFactor(0.68)

            Text(RatioBattlePresentation.unitText(measurement.unit))
                .font(.caption2.weight(.semibold))
                .foregroundStyle(accent)
                .lineLimit(1)
        }
    }
}

struct RatioPointsBadge: View {
    let points: Double?
    let compact: Bool

    var body: some View {
        Text(points.map(RatioBattleFormatter.points) ?? "No points")
            .font((compact ? Font.caption2 : Font.caption).weight(.semibold))
            .foregroundStyle(points == nil ? AIscendTheme.Colors.textMuted : AIscendTheme.Colors.textSecondary)
            .padding(.horizontal, compact ? 6 : 8)
            .padding(.vertical, 4)
            .background(Capsule().fill(Color.white.opacity(0.05)))
            .lineLimit(1)
            .minimumScaleFactor(0.75)
    }
}

struct RatioRankBadge: View {
    let rank: Int?
    let compact: Bool

    var body: some View {
        Text(rank.map { "Rank \($0)" } ?? "No rank")
            .font((compact ? Font.caption2 : Font.caption).weight(.semibold))
            .foregroundStyle(rank == nil ? AIscendTheme.Colors.textMuted : AIscendTheme.Colors.textSecondary)
            .padding(.horizontal, compact ? 6 : 8)
            .padding(.vertical, 4)
            .background(Capsule().fill(Color.white.opacity(0.05)))
            .lineLimit(1)
            .minimumScaleFactor(0.75)
    }
}

struct RatioComparisonScale: View {
    let comparison: RatioComparison
    let personAName: String
    let personBName: String
    let compact: Bool
    let animateOnFirstVisit: Bool
    let isActive: Bool

    @RatioBattleReduceMotionValue private var reduceMotion
    @State private var revealed = false
    @State private var referenceRevealed = false
    @State private var distanceLabelsRevealed = false

    private var model: RatioScalePresentation {
        RatioScalePresentation(comparison: comparison)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 6 : AIscendTheme.Spacing.xSmall) {
            HStack {
                Label(model.title, systemImage: model.symbol)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                Spacer(minLength: AIscendTheme.Spacing.small)
                Text(model.ruleLabel)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                    .multilineTextAlignment(.trailing)
                    .lineLimit(2)
            }

            if model.canPlot {
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(AIscendTheme.Colors.surfaceInteractive)
                            .frame(height: compact ? 8 : 10)

                        if let range = model.idealRangeFractions {
                            RatioIdealRangeBar(
                                lowerFraction: range.lower,
                                upperFraction: range.upper,
                                compact: compact
                            )
                            .opacity(referenceRevealed ? 1 : 0)
                        }

                        if let target = model.targetFraction {
                            Rectangle()
                                .fill(AIscendTheme.Colors.accentAmber)
                                .frame(width: 2, height: compact ? 24 : 30)
                                .offset(x: proxy.size.width * target - 1)
                                .opacity(referenceRevealed ? 1 : 0)
                                .accessibilityHidden(true)
                        }

                        marker(
                            fraction: model.personAFraction,
                            label: "A",
                            tint: MogBattleParticipantSlot.person1.accent,
                            width: proxy.size.width
                        )

                        marker(
                            fraction: model.personBFraction,
                            label: "B",
                            tint: MogBattleParticipantSlot.person2.accent,
                            width: proxy.size.width
                        )
                    }
                    .frame(maxHeight: .infinity)
                }
                .frame(height: compact ? 30 : 38)

                HStack {
                    Text(model.minimumLabel)
                    Spacer(minLength: 0)
                    if model.hasIdealReference {
                        Text(model.idealLabel)
                            .foregroundStyle(AIscendTheme.Colors.accentAmber)
                    }
                    Spacer(minLength: 0)
                    Text(model.maximumLabel)
                }
                .font(.caption2.monospacedDigit())
                .foregroundStyle(AIscendTheme.Colors.textMuted)

                if model.hasIdealReference, distanceLabelsRevealed {
                    HStack {
                        Text("A distance: \(distanceText(comparison.personAScoringValue))")
                        Spacer(minLength: 8)
                        Text("B distance: \(distanceText(comparison.personBScoringValue))")
                    }
                    .font(.caption2.monospacedDigit().weight(.semibold))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .transition(.opacity)
                }
            } else {
                Text("A comparable scale is unavailable for this measurement.")
                    .font(.caption)
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                    .frame(maxWidth: .infinity, minHeight: compact ? 28 : 36, alignment: .center)
            }
        }
        .padding(compact ? 10 : AIscendTheme.Spacing.small)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.small, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceMuted.opacity(0.78))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.small, style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle)
        )
        .onAppear { revealIfNeeded() }
        .onChange(of: isActive) { _, _ in revealIfNeeded() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(model.accessibilityLabel(personAName: personAName, personBName: personBName))
    }

    private func revealIfNeeded() {
        guard isActive, !revealed else { return }
        if reduceMotion || !animateOnFirstVisit {
            referenceRevealed = true
            revealed = true
            distanceLabelsRevealed = true
        } else {
            withAnimation(.easeOut(duration: 0.2)) {
                referenceRevealed = true
            }
            withAnimation(RatioBattleMotion.gentleSpring.delay(0.1)) {
                revealed = true
            }
            withAnimation(.easeOut(duration: 0.2).delay(0.3)) {
                distanceLabelsRevealed = true
            }
        }
    }

    private func marker(fraction: Double?, label: String, tint: Color, width: CGFloat) -> some View {
        Group {
            if let fraction {
                Text(label)
                    .font(.caption2.weight(.black))
                    .foregroundStyle(AIscendTheme.Colors.appBackground)
                    .frame(width: compact ? 22 : 26, height: compact ? 22 : 26)
                    .background(Circle().fill(tint))
                    .overlay(Circle().stroke(AIscendTheme.Colors.textPrimary.opacity(0.72), lineWidth: 1))
                    .offset(x: (revealed ? width * fraction : width / 2) - (compact ? 11 : 13))
            }
        }
    }

    private func distanceText(_ value: Double?) -> String {
        value.map(RatioBattleFormatter.normalizedRaw) ?? "—"
    }
}

struct RatioIdealRangeBar: View {
    let lowerFraction: Double
    let upperFraction: Double
    let compact: Bool

    var body: some View {
        GeometryReader { proxy in
            Capsule()
                .fill(AIscendTheme.Colors.success.opacity(0.38))
                .overlay(Capsule().stroke(AIscendTheme.Colors.success.opacity(0.82), lineWidth: 1))
                .frame(width: proxy.size.width * max(0.02, upperFraction - lowerFraction), height: compact ? 12 : 16)
                .offset(x: proxy.size.width * lowerFraction)
        }
        .frame(height: compact ? 12 : 16)
        .accessibilityHidden(true)
    }
}

struct RatioWinnerBanner: View {
    let comparison: RatioComparison
    let personAName: String
    let personBName: String
    let compact: Bool

    private var presentation: RatioWinnerPresentation {
        RatioBattlePresentation.winner(
            comparison: comparison,
            personAName: personAName,
            personBName: personBName
        )
    }

    var body: some View {
        HStack(spacing: compact ? 9 : AIscendTheme.Spacing.small) {
            Image(systemName: presentation.symbol)
                .font(.system(size: compact ? 17 : 21, weight: .bold))
                .foregroundStyle(presentation.tint)
                .frame(width: compact ? 32 : 40, height: compact ? 32 : 40)
                .background(Circle().fill(presentation.tint.opacity(0.12)))

            VStack(alignment: .leading, spacing: 2) {
                Text(presentation.title)
                    .font((compact ? Font.subheadline : Font.headline).weight(.bold))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                Text(presentation.subtitle)
                    .font(compact ? .caption2 : .caption)
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .lineLimit(compact ? 2 : 3)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)

            Image(systemName: comparison.countsTowardTotal ? "checkmark.seal.fill" : "minus.circle")
                .foregroundStyle(comparison.countsTowardTotal ? AIscendTheme.Colors.success : AIscendTheme.Colors.textMuted)
                .accessibilityHidden(true)
        }
        .padding(compact ? 10 : AIscendTheme.Spacing.small)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                .fill(presentation.tint.opacity(0.09))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                .stroke(presentation.tint.opacity(0.36), lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
    }
}

struct RatioMarginLabel: View {
    let comparison: RatioComparison

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.xSmall) {
            if let margin = comparison.margin {
                Label(RatioBattlePresentation.marginText(comparison, margin: margin), systemImage: "arrow.left.and.right")
            }

            if comparison.scoringMethod == .backendPoints,
               let margin = comparison.margin {
                Label("\(RatioBattleFormatter.points(margin)) difference", systemImage: "sum")
            }

            if let strength = comparison.marginStrength {
                Label(strength.rawValue.capitalized, systemImage: "gauge.with.dots.needle.33percent")
            }
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(AIscendTheme.Colors.textSecondary)
        .accessibilityElement(children: .combine)
    }
}

struct RatioTechnicalDisclosure: View {
    let comparison: RatioComparison
    let personAName: String
    let personBName: String
    let compact: Bool
    @Binding var isExpanded: Bool
    @RatioBattleReduceMotionValue private var reduceMotion

    private var details: [RatioTechnicalDetailItem] {
        RatioTechnicalDetailItem.make(
            comparison: comparison,
            personAName: personAName,
            personBName: personBName
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            Button {
                AIscendHaptics.selection()
                if reduceMotion { isExpanded.toggle() }
                else { withAnimation(RatioBattleMotion.standardSpring) { isExpanded.toggle() } }
            } label: {
                HStack(spacing: AIscendTheme.Spacing.xSmall) {
                    Image(systemName: "function")
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    Text("How it was scored")
                        .font(.subheadline.weight(.semibold))
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.bold))
                        .rotationEffect(.degrees(isExpanded ? 180 : 0))
                }
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")

            if isExpanded {
                Divider().overlay(AIscendTheme.Colors.divider)

                ScrollView(.vertical, showsIndicators: true) {
                    LazyVStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                        ForEach(details) { item in
                            HStack(alignment: .firstTextBaseline, spacing: AIscendTheme.Spacing.small) {
                                Text(item.label)
                                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                                Spacer(minLength: AIscendTheme.Spacing.small)
                                Text(item.value)
                                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                                    .multilineTextAlignment(.trailing)
                            }
                            .font(.caption)
                        }
                    }
                    .padding(.vertical, AIscendTheme.Spacing.xSmall)
                }
                .frame(maxHeight: compact ? 88 : 150)
                .transition(.opacity)
            }
        }
        .padding(.horizontal, AIscendTheme.Spacing.small)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.small, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceMuted.opacity(0.9))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.small, style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle)
        )
    }
}

struct RatioUnsupportedState: View {
    let reason: String?
    let isMissing: Bool
    var compact = false

    var body: some View {
        VStack(spacing: compact ? 4 : AIscendTheme.Spacing.xSmall) {
            Image(systemName: isMissing ? "questionmark.circle" : "ruler.fill")
                .foregroundStyle(AIscendTheme.Colors.textMuted)
            Text(isMissing ? "Not returned" : "Unsupported")
                .font(.caption.weight(.bold))
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
            if !compact, let reason, !reason.isEmpty {
                Text(reason)
                    .font(.caption)
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                    .multilineTextAlignment(.center)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct RatioWinnerPresentation {
    let title: String
    let subtitle: String
    let symbol: String
    let tint: Color
}

enum RatioBattlePresentation {
    static func tint(for category: RatioCategory) -> Color {
        switch category {
        case .eyesAndBrows: AIscendTheme.Colors.accentCyan
        case .jawAndLowerFace: AIscendTheme.Colors.accentAmber
        case .facialStructure: AIscendTheme.Colors.accentGlow
        case .midfaceAndNose: AIscendTheme.Colors.accentMint
        case .lipsAndMouth: AIscendTheme.Colors.error
        case .facialProportions: AIscendTheme.Colors.accentSoft
        case .sideProfile: AIscendTheme.Colors.success
        case .symmetry: AIscendTheme.Colors.accentPrimary
        case .unsupported: AIscendTheme.Colors.textMuted
        }
    }

    static func winner(
        comparison: RatioComparison,
        personAName: String,
        personBName: String
    ) -> RatioWinnerPresentation {
        switch comparison.winner {
        case .personA:
            return .init(
                title: "\(personAName) wins this ratio",
                subtitle: comparison.explanation,
                symbol: "crown.fill",
                tint: MogBattleParticipantSlot.person1.accent
            )
        case .personB:
            return .init(
                title: "\(personBName) wins this ratio",
                subtitle: comparison.explanation,
                symbol: "crown.fill",
                tint: MogBattleParticipantSlot.person2.accent
            )
        case .tie:
            return .init(
                title: "Tie",
                subtitle: comparison.explanation,
                symbol: "equal.circle.fill",
                tint: AIscendTheme.Colors.success
            )
        case .inconclusive:
            let complete = comparison.personA.wasReturned && comparison.personB.wasReturned
            return .init(
                title: complete ? "Too close to call" : "Not enough data",
                subtitle: comparison.explanation,
                symbol: complete ? "line.3.horizontal.decrease.circle" : "questionmark.circle.fill",
                tint: AIscendTheme.Colors.accentAmber
            )
        case .unsupported:
            return .init(
                title: "Not enough data",
                subtitle: comparison.explanation,
                symbol: "nosign",
                tint: AIscendTheme.Colors.textMuted
            )
        }
    }

    static func valueText(_ measurement: RatioMeasurement) -> String {
        guard measurement.wasReturned, measurement.supported else { return "—" }
        return RatioBattleFormatter.normalizedRaw(measurement.value)
    }

    static func unitText(_ unit: String?) -> String {
        guard let raw = unit?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return "Ratio"
        }
        switch raw.lowercased() {
        case "%", "percent", "percentage": return "Percent"
        case "degree", "degrees", "deg", "°": return "Degrees"
        case "ratio", "unitless", "decimal": return "Ratio"
        case "normalized": return "Normalized value"
        default: return raw.prefix(1).uppercased() + raw.dropFirst()
        }
    }

    static func marginText(_ comparison: RatioComparison, margin: Double) -> String {
        switch comparison.outcome.strategy {
        case .higherPointsWins:
            return "Margin \(RatioBattleFormatter.points(margin))"
        default:
            return "Margin \(RatioBattleFormatter.comparisonMargin(comparison))"
        }
    }

    static func competitorAccessibilityLabel(name: String, measurement: RatioMeasurement) -> String {
        guard measurement.wasReturned else {
            return "\(name), measurement not returned"
        }
        guard measurement.supported else {
            return "\(name), measurement unsupported. \(measurement.unsupportedReason ?? "No reason provided")"
        }
        var parts = ["\(name), \(RatioBattleFormatter.measurement(measurement))"]
        if let points = measurement.points { parts.append(RatioBattleFormatter.points(points)) }
        if let rank = measurement.rank { parts.append("rank \(rank)") }
        return parts.joined(separator: ", ")
    }

    static func strategyTitle(_ strategy: RatioComparisonStrategy) -> String {
        switch strategy {
        case .higherPointsWins: "Backend points"
        case .lowerDistanceFromIdealWins: "Distance from ideal"
        case .higherValueWins: "Higher value rule"
        case .lowerValueWins: "Lower value rule"
        case .backendDeclaredWinner: "Backend-declared result"
        case .notComparable: "No validated comparison rule"
        }
    }

    static func scoringMethodTitle(_ method: RatioScoringMethod) -> String {
        switch method {
        case .backendPoints: "Backend points"
        case .idealTarget: "Validated ideal target"
        case .idealRange: "Validated ideal range"
        case .explicitHigherValue: "Explicit higher-value rule"
        case .explicitLowerValue: "Explicit lower-value rule"
        case .backendDeclaredWinner: "Backend-declared winner"
        case .excluded: "Excluded"
        }
    }

    static func overallMethodTitle(_ method: RatioOverallScoringMethod) -> String {
        switch method {
        case .weightedRatioWins: "Weighted ratio wins"
        case .totalBackendPoints: "Backend points tie-break"
        case .clearOrDominantWins: "Decisive wins tie-break"
        case .landmarkOverallScore: "Overall facial score"
        case .finalTie: "All tie-breakers level"
        case .noComparableRatios: "No comparable ratios"
        }
    }

    static func overallWinnerTitle(
        _ winner: RatioWinner,
        personAName: String,
        personBName: String
    ) -> String {
        switch winner {
        case .personA: "\(personAName) wins the ratio battle"
        case .personB: "\(personBName) wins the ratio battle"
        case .tie: "The ratio battle is tied"
        case .inconclusive, .unsupported: "No overall winner"
        }
    }

    static func categorySummary(
        score: RatioCategoryScore,
        personAName: String,
        personBName: String
    ) -> String {
        switch score.winner {
        case .personA:
            if score.method == .totalBackendPoints {
                return "Weighted wins tied, so \(personAName) takes this category on backend points."
            }
            return "\(personAName) wins this category with \(score.personAWins) ratio win\(score.personAWins == 1 ? "" : "s")."
        case .personB:
            if score.method == .totalBackendPoints {
                return "Weighted wins tied, so \(personBName) takes this category on backend points."
            }
            return "\(personBName) wins this category with \(score.personBWins) ratio win\(score.personBWins == 1 ? "" : "s")."
        case .tie:
            return "This category is level after weighted wins and ties."
        case .inconclusive, .unsupported:
            return "This category does not contain enough countable comparisons for a winner."
        }
    }
}

struct RatioScalePresentation {
    let title: String
    let symbol: String
    let ruleLabel: String
    let minimum: Double?
    let maximum: Double?
    let personAValue: Double?
    let personBValue: Double?
    let idealTarget: Double?
    let idealLower: Double?
    let idealUpper: Double?

    init(comparison: RatioComparison) {
        let usesPoints = comparison.outcome.strategy == .higherPointsWins
        personAValue = usesPoints ? comparison.personAPoints : comparison.personA.value
        personBValue = usesPoints ? comparison.personBPoints : comparison.personB.value
        idealTarget = usesPoints ? nil : comparison.idealReference?.target
        idealLower = usesPoints ? nil : comparison.idealReference?.lowerBound
        idealUpper = usesPoints ? nil : comparison.idealReference?.upperBound

        switch comparison.outcome.strategy {
        case .higherPointsWins:
            title = "Points comparison"
            symbol = "sum"
            ruleLabel = "Higher points wins"
        case .lowerDistanceFromIdealWins:
            title = "Ideal reference"
            symbol = "scope"
            ruleLabel = comparison.idealReference?.isRange == true ? "Nearest valid range wins" : "Closest to target wins"
        case .higherValueWins:
            title = "Measurement comparison"
            symbol = "arrow.up"
            ruleLabel = "Backend says higher wins"
        case .lowerValueWins:
            title = "Measurement comparison"
            symbol = "arrow.down"
            ruleLabel = "Backend says lower wins"
        case .backendDeclaredWinner:
            title = "Backend result"
            symbol = "checkmark.shield"
            ruleLabel = "Winner supplied by backend"
        case .notComparable:
            title = "Measurement positions"
            symbol = "ruler"
            ruleLabel = "Position only—not a quality scale"
        }

        let candidates = [personAValue, personBValue, idealTarget, idealLower, idealUpper].compactMap { $0 }.filter(\.isFinite)
        if let low = candidates.min(), let high = candidates.max() {
            let span = max(high - low, max(abs(high), 1) * 0.12)
            minimum = low - span * 0.16
            maximum = high + span * 0.16
        } else {
            minimum = nil
            maximum = nil
        }
    }

    var canPlot: Bool {
        minimum != nil && maximum != nil && (personAValue != nil || personBValue != nil)
    }

    var personAFraction: Double? { fraction(personAValue) }
    var personBFraction: Double? { fraction(personBValue) }
    var targetFraction: Double? { fraction(idealTarget) }

    var idealRangeFractions: (lower: Double, upper: Double)? {
        guard let lower = fraction(idealLower), let upper = fraction(idealUpper) else { return nil }
        return (min(lower, upper), max(lower, upper))
    }

    var hasIdealReference: Bool { idealTarget != nil || (idealLower != nil && idealUpper != nil) }
    var minimumLabel: String { RatioBattleFormatter.normalizedRaw(minimum) }
    var maximumLabel: String { RatioBattleFormatter.normalizedRaw(maximum) }

    var idealLabel: String {
        if let idealTarget { return "Target \(RatioBattleFormatter.normalizedRaw(idealTarget))" }
        return "Ideal range"
    }

    func accessibilityLabel(personAName: String, personBName: String) -> String {
        guard canPlot else { return "Comparison scale unavailable" }
        let first = personAValue.map(RatioBattleFormatter.normalizedRaw) ?? "unavailable"
        let second = personBValue.map(RatioBattleFormatter.normalizedRaw) ?? "unavailable"
        return "\(title). \(personAName) \(first). \(personBName) \(second). \(ruleLabel)."
    }

    private func fraction(_ value: Double?) -> Double? {
        guard let value, let minimum, let maximum, maximum > minimum else { return nil }
        return max(0, min(1, (value - minimum) / (maximum - minimum)))
    }
}

struct RatioTechnicalDetailItem: Identifiable {
    let id: String
    let label: String
    let value: String

    static func make(
        comparison: RatioComparison,
        personAName: String,
        personBName: String
    ) -> [RatioTechnicalDetailItem] {
        var items: [RatioTechnicalDetailItem] = [
            .init(id: "strategy", label: "Scoring method", value: RatioBattlePresentation.strategyTitle(comparison.outcome.strategy)),
            .init(id: "method", label: "Method used", value: RatioBattlePresentation.scoringMethodTitle(comparison.scoringMethod)),
            .init(id: "scoring-confidence", label: "Scoring confidence", value: comparison.scoringConfidence.rawValue.capitalized),
            .init(id: "weight", label: "Metric weight", value: String(format: "%.2f×", comparison.metricWeight.rawValue)),
            .init(id: "counts", label: "Overall battle", value: comparison.countsTowardTotal ? "Counts toward total" : "Does not count"),
            .init(id: "a-source", label: "\(personAName) source", value: sourceName(comparison.personA.source)),
            .init(id: "b-source", label: "\(personBName) source", value: sourceName(comparison.personB.source))
        ]

        if let confidence = comparison.confidence {
            items.append(.init(id: "confidence", label: "Confidence", value: MogBattleValueFormatter.percent(confidence)))
        }
        if let reference = comparison.idealReference {
            items.append(.init(id: "ideal", label: "Ideal reference", value: idealText(reference)))
        }
        items += flatten(comparison.personADetails, prefix: personAName, idPrefix: "a")
        items += flatten(comparison.personBDetails, prefix: personBName, idPrefix: "b")
        return items
    }

    private static func flatten(
        _ object: [String: MogBattleJSONValue],
        prefix: String,
        idPrefix: String
    ) -> [RatioTechnicalDetailItem] {
        object.keys.sorted().flatMap { key -> [RatioTechnicalDetailItem] in
            guard let value = object[key] else { return [] }
            let readableKey = RatioMetricRegistry.displayName(for: key)
            return flatten(
                value,
                label: "\(prefix) · \(readableKey)",
                id: "\(idPrefix)-\(RatioMetricRegistry.stableID(for: key))"
            )
        }
    }

    private static func flatten(
        _ value: MogBattleJSONValue,
        label: String,
        id: String
    ) -> [RatioTechnicalDetailItem] {
        switch value {
        case .object(let nested):
            return nested.keys.sorted().flatMap { key -> [RatioTechnicalDetailItem] in
                guard let child = nested[key] else { return [] }
                return flatten(
                    child,
                    label: "\(label) · \(RatioMetricRegistry.displayName(for: key))",
                    id: "\(id)-\(RatioMetricRegistry.stableID(for: key))"
                )
            }
        case .array(let values):
            let rendered = values.compactMap(shortValue).joined(separator: ", ")
            return rendered.isEmpty ? [] : [.init(id: id, label: label, value: rendered)]
        default:
            guard let rendered = shortValue(value) else { return [] }
            return [.init(id: id, label: label, value: rendered)]
        }
    }

    private static func shortValue(_ value: MogBattleJSONValue) -> String? {
        switch value {
        case .string(let string): string
        case .number(let number): RatioBattleFormatter.normalizedRaw(number)
        case .bool(let bool): bool ? "Yes" : "No"
        case .null: nil
        case .array(let values): values.compactMap(shortValue).joined(separator: ", ")
        case .object(let object): "\(object.count) detail fields"
        }
    }

    private static func sourceName(_ source: RatioMeasurementSource) -> String {
        switch source {
        case .dataRatioRankings: "Ranked analysis"
        case .landmarkRatioRankings: "Landmark ranking fallback"
        case .dataRatios: "Raw analysis ratio"
        case .rootRatios: "Root ratio fallback"
        case .legacyMetricGroups: "Legacy metric fallback"
        case .missing: "Not returned"
        }
    }

    private static func idealText(_ reference: RatioIdealReference) -> String {
        if let target = reference.target {
            return "Target \(RatioBattleFormatter.normalizedRaw(target))"
        }
        if let lower = reference.lowerBound, let upper = reference.upperBound {
            return "\(RatioBattleFormatter.normalizedRaw(lower))–\(RatioBattleFormatter.normalizedRaw(upper))"
        }
        return "Unavailable"
    }
}

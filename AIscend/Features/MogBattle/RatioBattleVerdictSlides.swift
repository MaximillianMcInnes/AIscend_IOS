//
//  RatioBattleVerdictSlides.swift
//  AIscend
//
//  The three screens that frame a mog battle: the winner reveal (first),
//  the four pillars head-to-head (second) and the verdict (last). The
//  ratio-by-ratio deep dive sits between pillars and verdict.
//

import SwiftUI
import UIKit

// MARK: - Winner reveal

struct RatioBattleRevealSlide: View {
    let verdict: RatioBattleVerdict
    let personAImage: UIImage?
    let personBImage: UIImage?
    let compact: Bool
    let animateOnFirstVisit: Bool
    let onAnimationStarted: () -> Void
    let onShare: () -> Void
    let onContinue: () -> Void

    @RatioBattleReduceMotionValue private var reduceMotion
    @State private var revealed = false
    @State private var stamped = false
    @State private var detailsShown = false
    @State private var countedSoFar: Double = 0
    @State private var pulse = false
    @State private var started = false

    private var cardWidth: CGFloat { compact ? 128 : 156 }
    private var cardHeight: CGFloat { cardWidth * 1.3 }

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: compact ? 18 : 34)

            portraits
                .padding(.top, compact ? 18 : 26)

            Spacer(minLength: compact ? 14 : 24)

            headline
                .frame(minHeight: compact ? 120 : 150)

            Spacer(minLength: compact ? 10 : 18)

            statChips
                .opacity(detailsShown ? 1 : 0)
                .offset(y: reduceMotion || detailsShown ? 0 : 10)

            Spacer(minLength: compact ? 12 : 20)

            actions
                .opacity(detailsShown ? 1 : 0)
                .offset(y: reduceMotion || detailsShown ? 0 : 12)
                .allowsHitTesting(detailsShown)
        }
        .contentShape(Rectangle())
        .simultaneousGesture(TapGesture().onEnded { reveal() }, including: revealed ? .subviews : .all)
        .onAppear(perform: start)
        .accessibilityElement(children: .contain)
    }

    // MARK: Portraits

    private var portraits: some View {
        ZStack {
            HStack(spacing: compact ? 12 : 16) {
                portrait(personAImage, name: verdict.personAName, side: .personA)
                portrait(personBImage, name: verdict.personBName, side: .personB)
            }

            Text("VS")
                .font(.system(size: compact ? 15 : 17, weight: .black, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .frame(width: compact ? 44 : 52, height: compact ? 44 : 52)
                .background(Circle().fill(AIscendTheme.Colors.elevatedSurface))
                .overlay(Circle().stroke(AIscendTheme.Colors.accentGlow.opacity(0.7), lineWidth: 1.5))
                .shadow(color: AIscendTheme.Colors.accentGlow.opacity(pulse ? 0.7 : 0.15), radius: pulse ? 18 : 6)
                .scaleEffect(revealed ? 0.4 : (pulse ? 1.12 : 1))
                .opacity(revealed ? 0 : 1)
                .offset(y: -cardHeight * 0.08)
                .accessibilityHidden(true)
        }
    }

    private func portrait(_ image: UIImage?, name: String, side: RatioBattleVerdict.Side) -> some View {
        let isWinner = revealed && verdict.winnerSide == side
        let isLoser = revealed && verdict.hasWinner && verdict.winnerSide != side
        let tint = side == .personA ? MogBattleParticipantSlot.person1.accent : MogBattleParticipantSlot.person2.accent

        return VStack(spacing: 10) {
            ZStack(alignment: .top) {
                RatioBattlePhotoTile(image: image, name: name, cornerRadius: 22)
                    .frame(width: cardWidth, height: cardHeight)
                    .grayscale(isLoser ? 0.9 : 0)
                    .overlay {
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .stroke(tint.opacity(isWinner ? 0 : 0.45), lineWidth: 1.5)
                    }
                    .overlay {
                        if isWinner {
                            RatioBattleSpinningRing(tint: tint, cornerRadius: 22, lineWidth: 3.5, spinning: !reduceMotion)
                        }
                    }
                    .overlay {
                        if isLoser {
                            mogStamp
                        }
                    }
                    .shadow(color: isWinner ? tint.opacity(0.55) : .clear, radius: 26)

                if isWinner {
                    Image(systemName: "crown.fill")
                        .font(.system(size: compact ? 30 : 36, weight: .bold))
                        .foregroundStyle(
                            LinearGradient(
                                colors: [Color(hex: "FFE08A"), AIscendTheme.Colors.accentAmber],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .shadow(color: AIscendTheme.Colors.accentAmber.opacity(0.6), radius: 10)
                        .rotationEffect(.degrees(-8))
                        .offset(y: -(compact ? 30 : 36))
                        .transition(.asymmetric(
                            insertion: .offset(y: -40).combined(with: .opacity),
                            removal: .opacity
                        ))
                }

                if isWinner {
                    RatioBattleParticleBurst(tint: tint, enabled: !reduceMotion)
                        .frame(width: cardWidth, height: cardHeight)
                }
            }

            Text(name)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(isLoser ? AIscendTheme.Colors.textMuted : AIscendTheme.Colors.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: cardWidth)
        }
        .scaleEffect(isWinner ? 1.1 : (isLoser ? 0.84 : 1))
        .opacity(isLoser ? 0.78 : 1)
        .zIndex(isWinner ? 1 : 0)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isWinner ? "\(name), winner" : name)
    }

    private var mogStamp: some View {
        Text("MOGGED")
            .font(.system(size: compact ? 19 : 23, weight: .black, design: .rounded))
            .tracking(2)
            .foregroundStyle(AIscendTheme.Colors.error)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color.black.opacity(0.35)))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(AIscendTheme.Colors.error, lineWidth: 3))
            .rotationEffect(.degrees(-14))
            .scaleEffect(stamped ? 1 : 2.4)
            .opacity(stamped ? 1 : 0)
            .accessibilityHidden(true)
    }

    // MARK: Headline

    @ViewBuilder
    private var headline: some View {
        if revealed {
            revealedHeadline
                .transition(.scale(scale: 0.86).combined(with: .opacity))
        } else {
            VStack(spacing: 8) {
                Text("Who mogs who?")
                    .font(.system(size: compact ? 30 : 36, weight: .black, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                RatioBattleAnimatedNumber(
                    value: countedSoFar,
                    formatter: { "Comparing \(Int($0.rounded())) ratios…" },
                    font: .subheadline.monospacedDigit().weight(.semibold),
                    color: AIscendTheme.Colors.textSecondary
                )
            }
            .transition(.opacity)
        }
    }

    @ViewBuilder
    private var revealedHeadline: some View {
        VStack(spacing: compact ? 4 : 6) {
            if let winnerName = verdict.winnerName {
                Text(winnerName.uppercased())
                    .font(.system(size: compact ? 18 : 21, weight: .heavy, design: .rounded))
                    .tracking(2)
                    .foregroundStyle(verdict.winnerTint)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }

            Text(verdict.headline)
                .font(.system(size: verdict.hasWinner ? (compact ? 64 : 80) : (compact ? 44 : 54), weight: .black, design: .rounded))
                .foregroundStyle(
                    LinearGradient(
                        colors: [.white, verdict.winnerTint],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .shadow(color: verdict.winnerTint.opacity(0.45), radius: 22)
                .lineLimit(1)
                .minimumScaleFactor(0.6)

            if verdict.outcome == .inconclusive || verdict.outcome == .unsupported {
                Text(verdict.result.summary.overallExplanation)
                    .font(.footnote)
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
            } else {
                RatioBattleMogLevelPill(level: verdict.mogLevel, tint: verdict.winnerTint)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    // MARK: Stats + actions

    private var statChips: some View {
        HStack(spacing: 8) {
            if verdict.countedRatios > 0 {
                chip(
                    value: verdict.hasWinner
                        ? "\(verdict.winnerRatioWins)–\(verdict.loserRatioWins)"
                        : "\(verdict.personARatioWins)–\(verdict.personBRatioWins)",
                    label: "Ratios won"
                )
            }
            if verdict.hasPillars {
                let a = verdict.personAPillarWins
                let b = verdict.personBPillarWins
                chip(
                    value: verdict.winnerSide == .personB ? "\(b)–\(a)" : "\(a)–\(b)",
                    label: "Pillars"
                )
            }
            if let share = verdict.winnerShare {
                chip(value: "\(Int((share * 100).rounded()))%", label: "Win rate")
            }
        }
    }

    private func chip(value: String, label: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.system(size: compact ? 19 : 22, weight: .black, design: .rounded).monospacedDigit())
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
            Text(label.uppercased())
                .font(.system(size: 10, weight: .bold))
                .tracking(1)
                .foregroundStyle(AIscendTheme.Colors.textMuted)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, compact ? 9 : 12)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(AIscendTheme.Colors.surfaceGlass))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(AIscendTheme.Colors.borderSubtle))
        .accessibilityElement(children: .combine)
    }

    private var actions: some View {
        HStack(spacing: 10) {
            Button(action: onShare) {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .frame(width: 56, height: 56)
                    .background(RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous).fill(AIscendTheme.Colors.surfaceInteractive))
                    .overlay(RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous).stroke(AIscendTheme.Colors.borderStrong))
            }
            .buttonStyle(PressableScaleButtonStyle())
            .accessibilityLabel("Share result")
            .accessibilityIdentifier("ratio-battle-reveal-share-button")

            Button(action: onContinue) {
                AIscendButtonLabel(title: continueTitle, trailingSymbol: "arrow.right")
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
            .accessibilityIdentifier("ratio-battle-start-button")
        }
    }

    private var continueTitle: String {
        if let winnerName = verdict.winnerName, winnerName.count <= 12 {
            return "See why \(winnerName) won"
        }
        return "See the breakdown"
    }

    // MARK: Sequence

    private func start() {
        guard !started else { return }
        started = true
        onAnimationStarted()

        guard animateOnFirstVisit, !reduceMotion else {
            countedSoFar = Double(verdict.countedRatios)
            revealed = true
            stamped = true
            detailsShown = true
            return
        }

        withAnimation(.easeInOut(duration: 1.2)) { countedSoFar = Double(verdict.countedRatios) }
        withAnimation(.easeInOut(duration: 0.45).repeatForever(autoreverses: true)) { pulse = true }
        AIscendHaptics.selection()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { reveal() }
    }

    private func reveal() {
        guard !revealed else { return }
        withAnimation(.easeOut(duration: 0.2)) { pulse = false }
        withAnimation(.spring(response: 0.5, dampingFraction: 0.66)) { revealed = true }
        AIscendHaptics.mediumImpact()

        guard !reduceMotion else {
            stamped = true
            detailsShown = true
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.42) {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.55)) { stamped = true }
            if verdict.hasWinner { AIscendHaptics.mediumImpact() }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.75) {
            withAnimation(RatioBattleMotion.entrance(reduceMotion: false)) { detailsShown = true }
            AIscendHaptics.success()
        }
    }
}

// MARK: - Four pillars

struct RatioBattlePillarsSlide: View {
    let verdict: RatioBattleVerdict
    let compact: Bool
    let hasDeepDive: Bool
    let animateOnFirstVisit: Bool
    let onAnimationStarted: () -> Void
    let onContinue: () -> Void
    let onSkipToVerdict: () -> Void

    @RatioBattleReduceMotionValue private var reduceMotion
    @State private var headerRevealed = false
    @State private var revealedCount = 0
    @State private var started = false

    var body: some View {
        VStack(spacing: 10) {
            ScrollView(showsIndicators: false) {
                VStack(spacing: compact ? 8 : 10) {
                    header
                        .ratioBattleEntrance(revealed: headerRevealed, reduceMotion: reduceMotion, verticalOffset: 8)

                    if verdict.personAOverall != nil || verdict.personBOverall != nil {
                        overallStrip
                            .ratioBattleEntrance(revealed: headerRevealed, reduceMotion: reduceMotion, verticalOffset: 8)
                    }

                    ForEach(Array(verdict.pillars.enumerated()), id: \.element.id) { index, pillar in
                        RatioBattlePillarCard(
                            pillar: pillar,
                            personAName: verdict.personAName,
                            personBName: verdict.personBName,
                            compact: compact,
                            revealed: revealedCount > index
                        )
                    }
                }
                .padding(.bottom, 6)
            }

            if hasDeepDive {
                Button(action: onContinue) {
                    AIscendButtonLabel(title: "Ratio-by-ratio breakdown", trailingSymbol: "arrow.right")
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
                .accessibilityIdentifier("ratio-battle-pillars-continue-button")

                Button(action: onSkipToVerdict) {
                    Text("Skip to the verdict")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .frame(maxWidth: .infinity, minHeight: 36)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("ratio-battle-skip-to-verdict-button")
            } else {
                Button(action: onSkipToVerdict) {
                    AIscendButtonLabel(title: "See the verdict", trailingSymbol: "arrow.right")
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
                .accessibilityIdentifier("ratio-battle-pillars-continue-button")
            }
        }
        .onAppear(perform: start)
    }

    private var header: some View {
        VStack(spacing: 6) {
            Text("THE FOUR PILLARS")
                .font(.caption.weight(.bold))
                .tracking(1.6)
                .foregroundStyle(AIscendTheme.Colors.accentGlow)
            Text(verdict.hasPillars ? verdict.pillarsHeadline : "Pillars unavailable")
                .font(.system(size: compact ? 26 : 30, weight: .black, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
            if !verdict.hasPillars {
                Text("These photos didn't return pillar scores. The ratio breakdown still has the full story.")
                    .font(.footnote)
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(.top, compact ? 2 : 6)
        .accessibilityElement(children: .combine)
    }

    private var overallStrip: some View {
        HStack(spacing: 0) {
            overallValue(verdict.personAOverall, name: verdict.personAName, tint: MogBattleParticipantSlot.person1.accent, leads: (verdict.personAOverall ?? 0) > (verdict.personBOverall ?? 0))
            VStack(spacing: 2) {
                Text("OVERALL")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(1.2)
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                Text("vs")
                    .font(.caption.weight(.black))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
            }
            .frame(width: 70)
            overallValue(verdict.personBOverall, name: verdict.personBName, tint: MogBattleParticipantSlot.person2.accent, leads: (verdict.personBOverall ?? 0) > (verdict.personAOverall ?? 0))
        }
        .padding(.vertical, compact ? 6 : 8)
        .background(RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous).fill(AIscendTheme.Colors.surfaceGlass))
        .overlay(RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous).stroke(AIscendTheme.Colors.borderSubtle))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Overall score. \(verdict.personAName) \(MogBattleValueFormatter.score(verdict.personAOverall)), \(verdict.personBName) \(MogBattleValueFormatter.score(verdict.personBOverall)).")
    }

    private func overallValue(_ value: Double?, name: String, tint: Color, leads: Bool) -> some View {
        VStack(spacing: 2) {
            RatioBattleAnimatedNumber(
                value: headerRevealed ? (value ?? 0) : 0,
                formatter: { value == nil ? "—" : MogBattleValueFormatter.score($0) },
                font: .system(size: compact ? 22 : 26, weight: .black, design: .rounded),
                color: leads ? tint : AIscendTheme.Colors.textSecondary
            )
            Text(name)
                .font(.caption.weight(.semibold))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
    }

    private func start() {
        guard !started else { return }
        started = true
        onAnimationStarted()
        let count = verdict.pillars.count

        guard animateOnFirstVisit, !reduceMotion else {
            headerRevealed = true
            revealedCount = count
            return
        }

        withAnimation(RatioBattleMotion.entrance(reduceMotion: false)) { headerRevealed = true }
        for index in 0..<count {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35 + Double(index) * 0.32) {
                withAnimation(.spring(response: 0.5, dampingFraction: 0.82)) { revealedCount = index + 1 }
                if verdict.pillars[index].isAvailable { AIscendHaptics.selection() }
            }
        }
    }
}

struct RatioBattlePillarCard: View {
    let pillar: RatioBattlePillarResult
    let personAName: String
    let personBName: String
    let compact: Bool
    let revealed: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 8 : 10) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Image(systemName: pillar.pillar.symbol)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(pillar.isAvailable ? pillar.pillar.tint : AIscendTheme.Colors.textMuted)
                        .frame(width: 24, height: 24)
                        .background(Circle().fill((pillar.isAvailable ? pillar.pillar.tint : AIscendTheme.Colors.textMuted).opacity(0.16)))

                    Text(pillar.pillar.title)
                        .font(.headline.weight(.bold))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)

                    Spacer(minLength: 4)

                    badge
                        .opacity(revealed ? 1 : 0)
                        .scaleEffect(revealed ? 1 : 0.6)
                }

                Text(pillar.pillar.meaning)
                    .font(.caption)
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if pillar.isAvailable {
                tugOfWar
            } else {
                Text("Couldn't be measured on these photos")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, compact ? 10 : 12)
        .background(RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous).fill(AIscendTheme.Colors.surfaceGlass))
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                .stroke(revealed && winnerTint != nil ? winnerTint!.opacity(0.35) : AIscendTheme.Colors.borderSubtle)
        )
        .opacity(revealed ? 1 : 0.35)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var winnerTint: Color? {
        switch pillar.winner {
        case .personA: MogBattleParticipantSlot.person1.accent
        case .personB: MogBattleParticipantSlot.person2.accent
        default: nil
        }
    }

    @ViewBuilder
    private var badge: some View {
        switch pillar.winner {
        case .personA, .personB:
            let name = pillar.winner == .personA ? personAName : personBName
            HStack(spacing: 4) {
                Image(systemName: "crown.fill").font(.system(size: 10, weight: .bold))
                Text("\(name.count > 10 ? String(name.prefix(9)) + "…" : name) +\(MogBattleValueFormatter.score(pillar.gap))")
                    .font(.caption.weight(.heavy).monospacedDigit())
                    .lineLimit(1)
            }
            .foregroundStyle(winnerTint ?? AIscendTheme.Colors.textPrimary)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(Capsule().fill((winnerTint ?? .white).opacity(0.14)))
        case .tie:
            Text("Draw")
                .font(.caption.weight(.heavy))
                .foregroundStyle(AIscendTheme.Colors.success)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(Capsule().fill(AIscendTheme.Colors.success.opacity(0.14)))
        case .inconclusive, .unsupported:
            EmptyView()
        }
    }

    private var tugOfWar: some View {
        HStack(spacing: 8) {
            Text(MogBattleValueFormatter.score(pillar.personA))
                .font(.subheadline.weight(.black).monospacedDigit())
                .foregroundStyle(pillar.winner == .personA ? MogBattleParticipantSlot.person1.accent : AIscendTheme.Colors.textSecondary)
                .frame(width: 40, alignment: .leading)

            GeometryReader { geometry in
                let half = (geometry.size.width - 4) / 2
                HStack(spacing: 4) {
                    ZStack(alignment: .trailing) {
                        Capsule().fill(AIscendTheme.Colors.surfaceInteractive)
                        Capsule()
                            .fill(MogBattleParticipantSlot.person1.accent.opacity(pillar.winner == .personA ? 1 : 0.4))
                            .frame(width: revealed ? half * fraction(pillar.personA) : 0)
                    }
                    .frame(width: half)
                    ZStack(alignment: .leading) {
                        Capsule().fill(AIscendTheme.Colors.surfaceInteractive)
                        Capsule()
                            .fill(MogBattleParticipantSlot.person2.accent.opacity(pillar.winner == .personB ? 1 : 0.4))
                            .frame(width: revealed ? half * fraction(pillar.personB) : 0)
                    }
                    .frame(width: half)
                }
            }
            .frame(height: 10)

            Text(MogBattleValueFormatter.score(pillar.personB))
                .font(.subheadline.weight(.black).monospacedDigit())
                .foregroundStyle(pillar.winner == .personB ? MogBattleParticipantSlot.person2.accent : AIscendTheme.Colors.textSecondary)
                .frame(width: 40, alignment: .trailing)
        }
    }

    private func fraction(_ value: Double?) -> CGFloat {
        CGFloat(min(max((value ?? 0) / 100, 0.04), 1))
    }

    private var accessibilityText: String {
        guard pillar.isAvailable else { return "\(pillar.pillar.title). Not measurable." }
        let result: String
        switch pillar.winner {
        case .personA: result = "\(personAName) wins"
        case .personB: result = "\(personBName) wins"
        default: result = "Draw"
        }
        return "\(pillar.pillar.title). \(pillar.pillar.meaning) \(personAName) \(MogBattleValueFormatter.score(pillar.personA)), \(personBName) \(MogBattleValueFormatter.score(pillar.personB)). \(result)."
    }
}

// MARK: - Verdict

struct RatioBattleVerdictSlide: View {
    let verdict: RatioBattleVerdict
    let personAImage: UIImage?
    let personBImage: UIImage?
    let compact: Bool
    let animateOnFirstVisit: Bool
    let onAnimationStarted: () -> Void
    let onShare: () -> Void
    let onRunAnotherBattle: () -> Void
    let onReviewRatio: (String) -> Void
    let onDone: () -> Void

    @RatioBattleReduceMotionValue private var reduceMotion
    @State private var revealed = false
    @State private var showsReview = false
    @State private var showsBreakdown = false

    var body: some View {
        VStack(spacing: 10) {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: compact ? 14 : 18) {
                    header
                        .ratioBattleEntrance(revealed: revealed, reduceMotion: reduceMotion, verticalOffset: 8)
                    scoreboard
                        .ratioBattleEntrance(revealed: revealed, reduceMotion: reduceMotion, verticalOffset: 10)
                    reasonsSection
                        .ratioBattleEntrance(revealed: revealed, reduceMotion: reduceMotion, verticalOffset: 12)
                    links
                }
                .padding(.bottom, 6)
            }

            Button(action: onShare) {
                AIscendButtonLabel(title: "Share result", leadingSymbol: "square.and.arrow.up")
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
            .accessibilityIdentifier("ratio-battle-share-button")

            HStack(spacing: 10) {
                Button(action: onRunAnotherBattle) {
                    AIscendButtonLabel(title: "Rematch", leadingSymbol: "arrow.counterclockwise")
                }
                .buttonStyle(AIscendButtonStyle(variant: .secondary))
                .accessibilityIdentifier("ratio-battle-rematch-button")

                Button(action: onDone) {
                    AIscendButtonLabel(title: "Done", leadingSymbol: "checkmark")
                }
                .buttonStyle(AIscendButtonStyle(variant: .secondary))
                .accessibilityIdentifier("ratio-battle-done-button")
            }
        }
        .onAppear {
            guard !revealed else { return }
            onAnimationStarted()
            if reduceMotion || !animateOnFirstVisit { revealed = true }
            else { withAnimation(RatioBattleMotion.entrance(reduceMotion: false)) { revealed = true } }
        }
        .sheet(isPresented: $showsReview) {
            RatioBattleReviewIndex(
                comparisons: verdict.result.comparisons,
                personAName: verdict.personAName,
                personBName: verdict.personBName,
                onSelect: onReviewRatio
            )
        }
        .sheet(isPresented: $showsBreakdown) {
            RatioBattleScoreBreakdownSheet(
                result: verdict.result,
                personAName: verdict.personAName,
                personBName: verdict.personBName
            )
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 14) {
            if let side = verdict.winnerSide {
                RatioBattlePhotoTile(
                    image: side == .personA ? personAImage : personBImage,
                    name: verdict.winnerName ?? "",
                    cornerRadius: 18
                )
                .frame(width: 64, height: 80)
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(verdict.winnerTint, lineWidth: 2.5))
                .overlay(alignment: .top) {
                    Image(systemName: "crown.fill")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.accentAmber)
                        .offset(y: -14)
                }
            }

            VStack(alignment: .leading, spacing: 5) {
                Text("THE VERDICT")
                    .font(.caption.weight(.bold))
                    .tracking(1.6)
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                Text(verdict.shareTitle)
                    .font(.system(size: compact ? 24 : 28, weight: .black, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                if verdict.outcome == .personA || verdict.outcome == .personB || verdict.outcome == .tie {
                    RatioBattleMogLevelPill(level: verdict.mogLevel, tint: verdict.winnerTint)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.top, compact ? 10 : 14)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    // MARK: Scoreboard

    private var scoreboard: some View {
        VStack(spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                scoreColumn(name: verdict.personAName, wins: verdict.personARatioWins, tint: MogBattleParticipantSlot.person1.accent, alignment: .leading, leads: verdict.outcome == .personA)
                Spacer()
                Text("RATIOS WON")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(1.2)
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                Spacer()
                scoreColumn(name: verdict.personBName, wins: verdict.personBRatioWins, tint: MogBattleParticipantSlot.person2.accent, alignment: .trailing, leads: verdict.outcome == .personB)
            }

            GeometryReader { geometry in
                let total = max(verdict.personARatioWins + verdict.personBRatioWins, 1)
                let aWidth = geometry.size.width * CGFloat(verdict.personARatioWins) / CGFloat(total)
                HStack(spacing: 3) {
                    Capsule().fill(MogBattleParticipantSlot.person1.accent)
                        .frame(width: revealed ? max(aWidth - 1.5, 4) : geometry.size.width / 2)
                    Capsule().fill(MogBattleParticipantSlot.person2.accent)
                }
            }
            .frame(height: 8)
            .animation(reduceMotion ? nil : .spring(response: 0.7, dampingFraction: 0.85).delay(0.15), value: revealed)

            Text(verdict.methodExplanation)
                .font(.caption)
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous).fill(AIscendTheme.Colors.surfaceGlass))
        .overlay(RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous).stroke(AIscendTheme.Colors.borderSubtle))
        .accessibilityElement(children: .combine)
    }

    private func scoreColumn(name: String, wins: Int, tint: Color, alignment: HorizontalAlignment, leads: Bool) -> some View {
        VStack(alignment: alignment, spacing: 0) {
            RatioBattleAnimatedNumber(
                value: revealed ? Double(wins) : 0,
                formatter: { String(Int($0.rounded())) },
                font: .system(size: compact ? 38 : 44, weight: .black, design: .rounded),
                color: leads ? tint : AIscendTheme.Colors.textSecondary
            )
            Text(name)
                .font(.caption.weight(.semibold))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: 120, alignment: alignment == .leading ? .leading : .trailing)
    }

    // MARK: Reasons

    @ViewBuilder
    private var reasonsSection: some View {
        switch verdict.outcome {
        case .personA, .personB:
            if !verdict.winningReasons.isEmpty {
                section(title: "Why \(verdict.winnerName ?? "they") won") {
                    ForEach(verdict.winningReasons) { reason in
                        RatioBattleReasonRow(reason: reason, muted: false)
                    }
                }
            }
            if let fought = verdict.foughtBackReason {
                section(title: "Where \(verdict.loserName ?? "they") fought back") {
                    RatioBattleReasonRow(reason: fought, muted: true)
                }
            }
        case .tie:
            section(title: "Each side's edge") {
                ForEach(verdict.tieEdges, id: \.reason.id) { edge in
                    RatioBattleReasonRow(reason: edge.reason, muted: false)
                }
            }
        case .inconclusive, .unsupported:
            section(title: "Why there's no winner") {
                Text(verdict.result.summary.overallExplanation)
                    .font(.subheadline)
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func section<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.headline.weight(.bold))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .accessibilityAddTraits(.isHeader)
            content()
        }
    }

    private var links: some View {
        HStack(spacing: 8) {
            linkButton("All ratios", symbol: "list.bullet", identifier: "ratio-battle-review-button") { showsReview = true }
            linkButton("How it's scored", symbol: "info.circle", identifier: "ratio-battle-breakdown-button") { showsBreakdown = true }
        }
    }

    private func linkButton(_ title: String, symbol: String, identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                .frame(maxWidth: .infinity, minHeight: 40)
                .background(Capsule().fill(AIscendTheme.Colors.surfaceMuted))
                .overlay(Capsule().stroke(AIscendTheme.Colors.borderSubtle))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }
}

struct RatioBattleReasonRow: View {
    let reason: RatioBattleVerdictReason
    let muted: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: reason.symbol)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(muted ? AIscendTheme.Colors.textMuted : reason.tint)
                .frame(width: 34, height: 34)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill((muted ? AIscendTheme.Colors.textMuted : reason.tint).opacity(0.15)))

            VStack(alignment: .leading, spacing: 3) {
                Text(reason.title)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                Text(reason.detail)
                    .font(.caption)
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(muted ? AIscendTheme.Colors.surfaceMuted : AIscendTheme.Colors.surfaceGlass))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(AIscendTheme.Colors.borderSubtle))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Shared pieces

struct RatioBattleMogLevelPill: View {
    let level: RatioBattleMogLevel
    let tint: Color

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: level.symbol)
                .font(.system(size: 11, weight: .black))
            Text(level.title.uppercased())
                .font(.system(size: 12, weight: .heavy, design: .rounded))
                .tracking(1.2)
            if level.intensity > 0 {
                HStack(spacing: 2) {
                    ForEach(0..<5, id: \.self) { index in
                        Capsule()
                            .fill(Double(index) < level.intensity * 5 ? tint : tint.opacity(0.22))
                            .frame(width: 6, height: 10)
                    }
                }
            }
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Capsule().fill(tint.opacity(0.14)))
        .overlay(Capsule().stroke(tint.opacity(0.4)))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(level.title)
    }
}

struct RatioBattlePhotoTile: View {
    let image: UIImage?
    let name: String
    let cornerRadius: CGFloat

    var body: some View {
        ZStack {
            AIscendTheme.Colors.surfaceGlass
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Text(initials)
                    .font(.system(size: 34, weight: .black, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                    .minimumScaleFactor(0.4)
                    .padding(8)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }

    private var initials: String {
        let letters = name.split(separator: " ").prefix(2).compactMap(\.first)
        return letters.isEmpty ? "?" : String(letters).uppercased()
    }
}

struct RatioBattleSpinningRing: View {
    let tint: Color
    let cornerRadius: CGFloat
    let lineWidth: CGFloat
    let spinning: Bool

    @State private var angle: Double = 0

    var body: some View {
        GeometryReader { geometry in
            let side = max(geometry.size.width, geometry.size.height) * 1.6
            AngularGradient(
                colors: [tint, .white, tint.opacity(0.25), tint, Color(hex: "FFE08A"), tint],
                center: .center
            )
            .frame(width: side, height: side)
            .rotationEffect(.degrees(angle))
            .position(x: geometry.size.width / 2, y: geometry.size.height / 2)
        }
        .mask(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).strokeBorder(lineWidth: lineWidth))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear {
            guard spinning else { return }
            withAnimation(.linear(duration: 3).repeatForever(autoreverses: false)) { angle = 360 }
        }
    }
}

struct RatioBattleParticleBurst: View {
    let tint: Color
    let enabled: Bool

    @State private var fired = false

    private static let particles: [(angle: Double, distance: CGFloat, size: CGFloat, star: Bool)] = (0..<18).map { index in
        let angle = Double(index) / 18 * 2 * .pi + (index.isMultiple(of: 2) ? 0.12 : -0.08)
        let distance = CGFloat(110 + (index * 37) % 70)
        let size = CGFloat(4 + (index * 5) % 6)
        return (angle, distance, size, index % 3 == 0)
    }

    var body: some View {
        ZStack {
            if enabled {
                ForEach(Array(Self.particles.enumerated()), id: \.offset) { index, particle in
                    Group {
                        if particle.star {
                            Image(systemName: "sparkle")
                                .font(.system(size: particle.size * 2, weight: .bold))
                        } else {
                            Circle().frame(width: particle.size, height: particle.size)
                        }
                    }
                    .foregroundStyle(index.isMultiple(of: 4) ? Color(hex: "FFE08A") : tint)
                    .offset(
                        x: fired ? CGFloat(cos(particle.angle)) * particle.distance : 0,
                        y: fired ? CGFloat(sin(particle.angle)) * particle.distance : 0
                    )
                    .opacity(fired ? 0 : 1)
                    .scaleEffect(fired ? 0.5 : 1)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear {
            guard enabled, !fired else { return }
            withAnimation(.easeOut(duration: 1.1)) { fired = true }
        }
    }
}

// MARK: - Sharing

/// Live preview of the exact card that gets shared, with the photo toggle
/// right under it so the user sees what they're posting.
struct RatioBattleSharePreviewSheet: View {
    let result: RatioBattleResult
    let personAName: String
    let personBName: String
    let personAImage: UIImage?
    let personBImage: UIImage?

    @Environment(\.dismiss) private var dismiss
    @State private var includePhotos = true
    @State private var cardImage: UIImage?
    @State private var showsActivity = false
    @State private var showsSavedConfirmation = false

    private var canIncludePhotos: Bool { personAImage != nil || personBImage != nil }
    private var verdict: RatioBattleVerdict {
        RatioBattleVerdict(result: result, personAName: personAName, personBName: personBName)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: AIscendTheme.Spacing.medium) {
                Group {
                    if let cardImage {
                        Image(uiImage: cardImage)
                            .resizable()
                            .scaledToFit()
                    } else {
                        RoundedRectangle(cornerRadius: 18).fill(AIscendTheme.Colors.surfaceGlass)
                            .aspectRatio(9 / 16, contentMode: .fit)
                            .overlay(SwiftUI.ProgressView())
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .shadow(color: verdict.winnerTint.opacity(0.35), radius: 24)
                .frame(maxHeight: .infinity)

                if canIncludePhotos {
                    Toggle(isOn: $includePhotos) {
                        Label("Show photos on the card", systemImage: "person.2.fill")
                            .font(.subheadline.weight(.semibold))
                    }
                    .tint(AIscendTheme.Colors.accentGlow)
                }

                Button {
                    guard cardImage != nil else { return }
                    showsActivity = true
                    AIscendHaptics.softImpact()
                } label: {
                    AIscendButtonLabel(title: "Share", leadingSymbol: "square.and.arrow.up")
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
                .accessibilityIdentifier("ratio-battle-share-card-share")

                Button {
                    guard let cardImage else { return }
                    UIImageWriteToSavedPhotosAlbum(cardImage, nil, nil, nil)
                    showsSavedConfirmation = true
                    AIscendHaptics.success()
                } label: {
                    AIscendButtonLabel(title: "Save to Photos", leadingSymbol: "square.and.arrow.down")
                }
                .buttonStyle(AIscendButtonStyle(variant: .secondary))
            }
            .padding(.horizontal, AIscendTheme.Spacing.screenInset)
            .padding(.bottom, AIscendTheme.Spacing.small)
            .background(AIscendTheme.Colors.appBackground.ignoresSafeArea())
            .navigationTitle("Share your result")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
            }
            .sheet(isPresented: $showsActivity) {
                ShareSheet(activityItems: shareItems)
                    .presentationDetents([.medium, .large])
            }
            .alert("Saved to Photos", isPresented: $showsSavedConfirmation) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Post it to your story and see who wants a rematch.")
            }
        }
        .preferredColorScheme(.dark)
        .onAppear { render() }
        .onChange(of: includePhotos) { _, _ in render() }
    }

    private var shareItems: [Any] {
        var items: [Any] = [AIscendShareLinks.caption("\(verdict.shareTitle) 👑 Who mogs you?")]
        if let cardImage { items.append(cardImage) }
        return items
    }

    @MainActor
    private func render() {
        let card = RatioBattleShareCard(
            result: result,
            personAName: personAName,
            personBName: personBName,
            personAImage: personAImage,
            personBImage: personBImage,
            includePhotos: includePhotos && canIncludePhotos
        )
        .frame(width: RatioBattleShareCard.size.width, height: RatioBattleShareCard.size.height)
        .preferredColorScheme(.dark)
        let renderer = ImageRenderer(content: card)
        renderer.scale = 1
        cardImage = renderer.uiImage
    }
}

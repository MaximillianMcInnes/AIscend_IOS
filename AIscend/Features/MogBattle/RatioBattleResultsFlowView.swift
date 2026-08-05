//
//  RatioBattleResultsFlowView.swift
//  AIscend
//

import SwiftUI
import UIKit

struct RatioBattleResultsFlowView: View {
    let result: RatioBattleResult
    let personAImage: UIImage?
    let personBImage: UIImage?
    let personAName: String
    let personBName: String
    let battleID: String
    let initialSlideID: String?
    let onClose: () -> Void
    let onComplete: () -> Void
    let onRunAnotherBattle: () -> Void
    let onAskAI: (() -> Void)?

    @RatioBattleReduceMotionValue private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @SceneStorage("ratio-battle-results-flow-page") private var currentPage = 0
    @SceneStorage("ratio-battle-results-flow-id") private var storedBattleID = ""
    @SceneStorage("ratio-battle-results-flow-animated-slides") private var storedAnimatedSlideIDs = ""
    @State private var animatedSlideIDs: Set<String> = []

    private let slides: [RatioBattleFlowSlide]

    init(
        result: RatioBattleResult,
        personAImage: UIImage?,
        personBImage: UIImage?,
        personAName: String? = nil,
        personBName: String? = nil,
        battleID: String? = nil,
        initialSlideID: String? = nil,
        onClose: @escaping () -> Void,
        onComplete: @escaping () -> Void,
        onRunAnotherBattle: (() -> Void)? = nil,
        onAskAI: (() -> Void)? = nil
    ) {
        self.result = result
        self.personAImage = personAImage
        self.personBImage = personBImage
        self.personAName = personAName?.nilIfBlank ?? result.personA.displayName
        self.personBName = personBName?.nilIfBlank ?? result.personB.displayName
        self.battleID = battleID?.nilIfBlank
            ?? "\(result.personA.id)-\(result.personB.id)-\(result.comparisons.map(\.id).joined(separator: "|"))"
        self.initialSlideID = initialSlideID
        self.onClose = onClose
        self.onComplete = onComplete
        self.onRunAnotherBattle = onRunAnotherBattle ?? onComplete
        self.onAskAI = onAskAI
        slides = RatioBattleFlowSlide.make(from: result)
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                AIscendBackdrop()
                DashboardAmbientLayer()

                VStack(spacing: 0) {
                    navigationBar
                        .padding(.horizontal, horizontalInset(for: geometry.size.width))
                        .padding(.top, geometry.safeAreaInsets.top + AIscendTheme.Spacing.xSmall)

                    RatioBattleProgress(
                        current: currentPage,
                        segments: slides.map(\.progressSegment)
                    )
                    .padding(.horizontal, horizontalInset(for: geometry.size.width))
                    .padding(.top, AIscendTheme.Spacing.xSmall)

                    TabView(selection: $currentPage) {
                        ForEach(Array(slides.enumerated()), id: \.element.id) { index, slide in
                            slideView(slide, index: index, availableSize: geometry.size)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .padding(.horizontal, horizontalInset(for: geometry.size.width))
                                .padding(.top, AIscendTheme.Spacing.small)
                                .padding(.bottom, max(geometry.safeAreaInsets.bottom, AIscendTheme.Spacing.small))
                                .tag(index)
                                .opacity(index == currentPage ? 1 : 0.88)
                                .animation(
                                    reduceMotion || voiceOverEnabled ? nil : .easeOut(duration: 0.16),
                                    value: currentPage
                                )
                        }
                    }
                    .tabViewStyle(.page(indexDisplayMode: .never))
                    .indexViewStyle(.page(backgroundDisplayMode: .never))
                }
            }
            .ignoresSafeArea(edges: .top)
        }
        .preferredColorScheme(.dark)
        .onAppear {
            restoreOrResetPage()
        }
        .onChange(of: currentPage) { _, newValue in
            currentPage = max(0, min(newValue, slides.count - 1))
        }
    }

    private var navigationBar: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            Button(action: previousPage) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .frame(width: 42, height: 42)
                    .background(Circle().fill(AIscendTheme.Colors.surfaceGlass))
                    .overlay(Circle().stroke(AIscendTheme.Colors.borderStrong))
            }
            .buttonStyle(.plain)
            .disabled(currentPage == 0)
            .opacity(currentPage == 0 ? 0 : 1)
            .accessibilityLabel("Previous ratio battle page")
            .accessibilityIdentifier("ratio-battle-back-button")
            .accessibilityHidden(currentPage == 0)

            Spacer(minLength: 0)

            VStack(spacing: 1) {
                Text("RATIO BATTLE")
                    .font(.caption2.weight(.bold))
                    .tracking(1.4)
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                Text(slides[safe: currentPage]?.navigationTitle ?? "Results")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .lineLimit(1)
            }

            Spacer(minLength: 0)

            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .frame(width: 42, height: 42)
                    .background(Circle().fill(AIscendTheme.Colors.surfaceGlass))
                    .overlay(Circle().stroke(AIscendTheme.Colors.borderStrong))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close Ratio Battle")
            .accessibilityIdentifier("ratio-battle-close-button")
        }
        .frame(minHeight: 44)
    }

    @ViewBuilder
    private func slideView(
        _ slide: RatioBattleFlowSlide,
        index: Int,
        availableSize: CGSize
    ) -> some View {
        switch slide.content {
        case .intro:
            RatioBattleIntroSlide(
                result: result,
                personAImage: personAImage,
                personBImage: personBImage,
                personAName: personAName,
                personBName: personBName,
                compact: availableSize.height < 700,
                animateOnFirstVisit: shouldAnimate(slide),
                onAnimationStarted: { markAnimated(slide) },
                onStart: { move(to: min(index + 1, slides.count - 1)) }
            )

        case .comparison(let comparison, let ratioIndex, let ratioCount):
            RatioComparisonSlide(
                comparison: comparison,
                ratioIndex: ratioIndex,
                ratioCount: ratioCount,
                personAImage: personAImage,
                personBImage: personBImage,
                personAName: personAName,
                personBName: personBName,
                compact: availableSize.height < 735,
                animateOnFirstVisit: shouldAnimate(slide),
                onAnimationStarted: { markAnimated(slide) },
                onNext: { move(to: min(index + 1, slides.count - 1)) }
            )

        case .categorySummary(let category, let comparisons, let score):
            CategorySummarySlide(
                category: category,
                comparisons: comparisons,
                score: score,
                personAName: personAName,
                personBName: personBName,
                compact: availableSize.height < 700,
                animateOnFirstVisit: shouldAnimate(slide),
                onAnimationStarted: { markAnimated(slide) },
                onNext: { move(to: min(index + 1, slides.count - 1)) }
            )

        case .overall:
            OverallRatioWinnerSlide(
                result: result,
                personAImage: personAImage,
                personBImage: personBImage,
                personAName: personAName,
                personBName: personBName,
                compact: availableSize.height < 700,
                animateOnFirstVisit: shouldAnimate(slide),
                onAnimationStarted: { markAnimated(slide) },
                onRunAnotherBattle: onRunAnotherBattle,
                onAskAI: onAskAI,
                onReviewRatio: { metricID in move(toMetricID: metricID) },
                onNext: { move(to: min(index + 1, slides.count - 1)) }
            )

        case .complete:
            RatioBattleCompleteSlide(
                result: result,
                personAName: personAName,
                personBName: personBName,
                animateOnFirstVisit: shouldAnimate(slide),
                onAnimationStarted: { markAnimated(slide) },
                onComplete: onComplete
            )
        }
    }

    private func restoreOrResetPage() {
        if storedBattleID != battleID {
            storedBattleID = battleID
            currentPage = initialSlideID.flatMap { requested in slides.firstIndex { $0.id == requested } } ?? 0
            animatedSlideIDs = []
            storedAnimatedSlideIDs = ""
        } else {
            currentPage = max(0, min(currentPage, slides.count - 1))
            animatedSlideIDs = Set(storedAnimatedSlideIDs.split(separator: "\n").map(String.init))
        }
    }

    private func previousPage() {
        guard currentPage > 0 else { return }
        AIscendHaptics.selection()
        move(to: currentPage - 1)
    }

    private func move(to page: Int) {
        let update = { currentPage = max(0, min(page, slides.count - 1)) }
        AIscendHaptics.selection()
        if reduceMotion || voiceOverEnabled {
            update()
        } else {
            withAnimation(RatioBattleMotion.pageTransition, update)
        }
    }

    private func move(toMetricID metricID: String) {
        guard let index = slides.firstIndex(where: { $0.id == "ratio-\(metricID)" }) else { return }
        move(to: index)
    }

    private func horizontalInset(for width: CGFloat) -> CGFloat {
        width < 390 ? AIscendTheme.Spacing.medium : AIscendTheme.Spacing.screenInset
    }

    private func shouldAnimate(_ slide: RatioBattleFlowSlide) -> Bool {
        !animatedSlideIDs.contains(slide.id)
    }

    private func markAnimated(_ slide: RatioBattleFlowSlide) {
        animatedSlideIDs.insert(slide.id)
        storedAnimatedSlideIDs = animatedSlideIDs.sorted().joined(separator: "\n")
    }
}

struct RatioBattleIntroSlide: View {
    let result: RatioBattleResult
    let personAImage: UIImage?
    let personBImage: UIImage?
    let personAName: String
    let personBName: String
    let compact: Bool
    let animateOnFirstVisit: Bool
    let onAnimationStarted: () -> Void
    let onStart: () -> Void

    @RatioBattleReduceMotionValue private var reduceMotion
    @State private var revealed = false

    var body: some View {
        VStack(spacing: compact ? AIscendTheme.Spacing.medium : AIscendTheme.Spacing.large) {
            Spacer(minLength: compact ? 0 : AIscendTheme.Spacing.medium)

            VStack(spacing: AIscendTheme.Spacing.xSmall) {
                Text("Ratio Battle")
                    .font(.system(size: compact ? 34 : 44, weight: .black, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .multilineTextAlignment(.center)

                Text("One measurement at a time")
                    .font(.headline.weight(.medium))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
            }
            .ratioBattleEntrance(revealed: revealed, reduceMotion: reduceMotion, verticalOffset: 8)

            RatioBattlePortraitPair(
                personAImage: personAImage,
                personBImage: personBImage,
                personAName: personAName,
                personBName: personBName,
                compact: compact
            )
            .ratioBattleEntrance(revealed: revealed, reduceMotion: reduceMotion, verticalOffset: 8, scale: 0.97)

            HStack(spacing: AIscendTheme.Spacing.small) {
                RatioBattleStatTile(
                    value: "\(result.summary.countedComparisons)",
                    label: "Comparable ratios",
                    symbol: "checkmark.seal.fill",
                    tint: AIscendTheme.Colors.success
                )
                RatioBattleStatTile(
                    value: "\(result.summary.unsupported)",
                    label: "Unsupported",
                    symbol: "nosign",
                    tint: AIscendTheme.Colors.textMuted
                )
            }
            .ratioBattleEntrance(revealed: revealed, reduceMotion: reduceMotion, verticalOffset: 8)

            if !compact {
                RatioBattleCategoryPreview(comparisons: result.comparisons)
            }

            Spacer(minLength: 0)

            Button(action: onStart) {
                AIscendButtonLabel(title: "Start Ratio Battle", leadingSymbol: "play.fill")
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
            .accessibilityHint("Opens the first ratio comparison")
            .accessibilityIdentifier("ratio-battle-start-button")
        }
        .onAppear {
            guard !revealed else { return }
            onAnimationStarted()
            if reduceMotion || !animateOnFirstVisit { revealed = true }
            else { withAnimation(RatioBattleMotion.entrance(reduceMotion: false)) { revealed = true } }
        }
        .accessibilityElement(children: .contain)
    }
}

struct RatioComparisonSlide: View {
    let comparison: RatioComparison
    let ratioIndex: Int
    let ratioCount: Int
    let personAImage: UIImage?
    let personBImage: UIImage?
    let personAName: String
    let personBName: String
    let compact: Bool
    let animateOnFirstVisit: Bool
    let onAnimationStarted: () -> Void
    let onNext: () -> Void

    @RatioBattleReduceMotionValue private var reduceMotion
    @State private var technicalDetailsExpanded = false
    @State private var headerRevealed = false
    @State private var comparisonRevealed = false
    @State private var winnerRevealed = false

    var body: some View {
        VStack(spacing: compact ? 8 : AIscendTheme.Spacing.small) {
            SlideHeader(
                category: comparison.category,
                ratioIndex: ratioIndex,
                ratioCount: ratioCount,
                title: comparison.displayName,
                description: comparison.shortExplanation,
                compact: compact
            )
            .ratioBattleEntrance(revealed: headerRevealed, reduceMotion: reduceMotion, verticalOffset: 8)

            CompetitorComparison(
                comparison: comparison,
                personAImage: personAImage,
                personBImage: personBImage,
                personAName: personAName,
                personBName: personBName,
                compact: compact,
                revealed: comparisonRevealed,
                winnerRevealed: winnerRevealed,
                reduceMotion: reduceMotion
            )

            RatioVisualisation(
                comparison: comparison,
                personAName: personAName,
                personBName: personBName,
                compact: compact,
                animateOnFirstVisit: animateOnFirstVisit,
                isActive: comparisonRevealed
            )
            .ratioBattleEntrance(revealed: comparisonRevealed, reduceMotion: reduceMotion, verticalOffset: 5)

            WinnerResult(
                comparison: comparison,
                personAName: personAName,
                personBName: personBName,
                compact: compact
            )
            .ratioBattleEntrance(revealed: winnerRevealed, reduceMotion: reduceMotion, verticalOffset: 6, scale: 0.96)

            if !technicalDetailsExpanded {
                ComparisonExplanation(comparison: comparison, compact: compact)
                    .transition(.opacity)
            }

            TechnicalDetailsDisclosure(
                comparison: comparison,
                personAName: personAName,
                personBName: personBName,
                compact: compact,
                isExpanded: $technicalDetailsExpanded
            )

            Spacer(minLength: 0)

            Button(action: onNext) {
                AIscendButtonLabel(title: "Next", trailingSymbol: "arrow.right")
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
            .accessibilityIdentifier("ratio-battle-next-button")
        }
        .onAppear(perform: revealOnce)
    }

    private func revealOnce() {
        guard !headerRevealed else { return }
        onAnimationStarted()
        guard animateOnFirstVisit, !reduceMotion else {
            headerRevealed = true
            comparisonRevealed = true
            winnerRevealed = true
            return
        }
        withAnimation(RatioBattleMotion.entrance(reduceMotion: false)) { headerRevealed = true }
        withAnimation(RatioBattleMotion.gentleSpring.delay(RatioBattleMotion.staggerInterval)) { comparisonRevealed = true }
        withAnimation(RatioBattleMotion.gentleSpring.delay(RatioBattleMotion.winnerRevealDelay)) { winnerRevealed = true }
        switch comparison.winner {
        case .personA, .personB: AIscendHaptics.mediumImpact()
        case .tie: AIscendHaptics.selection()
        case .inconclusive, .unsupported: break
        }
    }
}

struct SlideHeader: View {
    let category: RatioCategory
    let ratioIndex: Int
    let ratioCount: Int
    let title: String
    let description: String
    let compact: Bool

    var body: some View {
        VStack(spacing: compact ? 3 : 5) {
            HStack {
                Text(category.rawValue.uppercased())
                    .font(.caption2.weight(.bold))
                    .tracking(1.2)
                    .foregroundStyle(RatioBattlePresentation.tint(for: category))
                Spacer(minLength: AIscendTheme.Spacing.small)
                Text("Ratio \(ratioIndex + 1) of \(ratioCount)")
                    .font(.caption.monospacedDigit().weight(.semibold))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
            }

            Text(title)
                .font((compact ? Font.title3 : Font.title2).weight(.bold))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .multilineTextAlignment(.center)
                .lineLimit(compact ? 1 : 2)
                .minimumScaleFactor(0.75)

            Text(description)
                .font(compact ? .caption : .subheadline)
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                .multilineTextAlignment(.center)
                .lineLimit(compact ? 1 : 2)
                .minimumScaleFactor(0.75)
        }
        .accessibilityElement(children: .combine)
    }
}

struct CompetitorComparison: View {
    let comparison: RatioComparison
    let personAImage: UIImage?
    let personBImage: UIImage?
    let personAName: String
    let personBName: String
    let compact: Bool
    let revealed: Bool
    let winnerRevealed: Bool
    let reduceMotion: Bool

    var body: some View {
        ZStack {
            HStack(spacing: compact ? 8 : AIscendTheme.Spacing.small) {
                RatioCompetitorPanel(
                    name: personAName,
                    image: personAImage,
                    measurement: comparison.personA,
                    idealDistance: idealDistance(comparison.personAScoringValue),
                    accent: MogBattleParticipantSlot.person1.accent,
                    isHighlighted: winnerRevealed && comparison.winner == .personA,
                    compact: compact,
                    animateValue: revealed
                )
                .ratioBattleEntrance(revealed: revealed, reduceMotion: reduceMotion, horizontalOffset: -14, verticalOffset: 0)

                RatioCompetitorPanel(
                    name: personBName,
                    image: personBImage,
                    measurement: comparison.personB,
                    idealDistance: idealDistance(comparison.personBScoringValue),
                    accent: MogBattleParticipantSlot.person2.accent,
                    isHighlighted: winnerRevealed && comparison.winner == .personB,
                    compact: compact,
                    animateValue: revealed
                )
                .ratioBattleEntrance(revealed: revealed, reduceMotion: reduceMotion, horizontalOffset: 14, verticalOffset: 0)
            }

            Text("VS")
                .font(.caption.weight(.black))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .frame(width: compact ? 32 : 38, height: compact ? 32 : 38)
                .background(Circle().fill(AIscendTheme.Colors.elevatedSurface))
                .overlay(Circle().stroke(AIscendTheme.Colors.accentGlow.opacity(0.5)))
                .accessibilityHidden(true)
        }
    }

    private func idealDistance(_ value: Double?) -> Double? {
        switch comparison.scoringMethod {
        case .idealTarget, .idealRange: value
        default: nil
        }
    }
}

struct RatioVisualisation: View {
    let comparison: RatioComparison
    let personAName: String
    let personBName: String
    let compact: Bool
    let animateOnFirstVisit: Bool
    let isActive: Bool

    var body: some View {
        RatioComparisonScale(
            comparison: comparison,
            personAName: personAName,
            personBName: personBName,
            compact: compact,
            animateOnFirstVisit: animateOnFirstVisit,
            isActive: isActive
        )
    }
}

struct WinnerResult: View {
    let comparison: RatioComparison
    let personAName: String
    let personBName: String
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            RatioWinnerBanner(
                comparison: comparison,
                personAName: personAName,
                personBName: personBName,
                compact: compact
            )
            RatioMarginLabel(comparison: comparison)
                .padding(.horizontal, AIscendTheme.Spacing.xSmall)
        }
    }
}

struct ComparisonExplanation: View {
    let comparison: RatioComparison
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("What this means")
                .font(.caption.weight(.bold))
                .foregroundStyle(AIscendTheme.Colors.accentGlow)
            Text(comparison.shortExplanation)
                .font(compact ? .caption2 : .caption)
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                .lineLimit(compact ? 2 : 3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, AIscendTheme.Spacing.xSmall)
    }
}

struct TechnicalDetailsDisclosure: View {
    let comparison: RatioComparison
    let personAName: String
    let personBName: String
    let compact: Bool
    @Binding var isExpanded: Bool

    var body: some View {
        RatioTechnicalDisclosure(
            comparison: comparison,
            personAName: personAName,
            personBName: personBName,
            compact: compact,
            isExpanded: $isExpanded
        )
    }
}

struct CategorySummarySlide: View {
    let category: RatioCategory
    let comparisons: [RatioComparison]
    let score: CategoryBattleScore
    let personAName: String
    let personBName: String
    let compact: Bool
    let animateOnFirstVisit: Bool
    let onAnimationStarted: () -> Void
    let onNext: () -> Void

    @RatioBattleReduceMotionValue private var reduceMotion
    @State private var titleRevealed = false
    @State private var scoreRevealed = false
    @State private var winnerRevealed = false
    @State private var recapsRevealed = false

    var body: some View {
        VStack(spacing: compact ? 8 : AIscendTheme.Spacing.small) {
            VStack(spacing: 4) {
                Text("CATEGORY COMPLETE")
                    .font(.caption.weight(.bold))
                    .tracking(1.5)
                    .foregroundStyle(RatioBattlePresentation.tint(for: category))
                Text(category.rawValue)
                    .font((compact ? Font.title2 : Font.title).weight(.black))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
            }
            .ratioBattleEntrance(revealed: titleRevealed, reduceMotion: reduceMotion, verticalOffset: 8)

            CategoryWinnerBanner(score: score, category: category, personAName: personAName, personBName: personBName)
                .ratioBattleEntrance(revealed: winnerRevealed, reduceMotion: reduceMotion, verticalOffset: 6, scale: 0.96)

            CategoryBattleScoreView(
                score: score,
                personAName: personAName,
                personBName: personBName,
                revealed: scoreRevealed,
                reduceMotion: reduceMotion
            )
            .ratioBattleEntrance(revealed: scoreRevealed, reduceMotion: reduceMotion, verticalOffset: 8)

            HStack(spacing: 6) {
                compactStat(title: "Ties", value: "\(score.ties)", symbol: "equal.circle.fill")
                compactStat(title: "Excluded", value: "\(score.excluded)", symbol: "minus.circle")
                compactStat(
                    title: "Backend points",
                    value: "\(pointsText(score.personATotalBackendPoints)) / \(pointsText(score.personBTotalBackendPoints))",
                    symbol: "sum"
                )
            }
            .ratioBattleEntrance(revealed: scoreRevealed, reduceMotion: reduceMotion, verticalOffset: 8)

            HStack(spacing: 6) {
                StrongestWinCard(title: "\(personAName) strongest", comparison: comparison(score.strongestPersonAMetricID), tint: MogBattleParticipantSlot.person1.accent)
                StrongestWinCard(title: "\(personBName) strongest", comparison: comparison(score.strongestPersonBMetricID), tint: MogBattleParticipantSlot.person2.accent)
                ClosestBattleCard(comparison: comparison(score.closestMetricID))
            }
            .ratioBattleEntrance(revealed: recapsRevealed, reduceMotion: reduceMotion, verticalOffset: 8)

            VStack(alignment: .leading, spacing: 5) {
                Text("RATIOS COMPLETED")
                    .font(.caption2.weight(.bold))
                    .tracking(1.1)
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 6) {
                        ForEach(Array(comparisons.enumerated()), id: \.element.id) { index, comparison in
                            CategoryMetricRecap(comparison: comparison)
                                .ratioBattleEntrance(revealed: recapsRevealed, reduceMotion: reduceMotion, verticalOffset: 5)
                                .animation(
                                    RatioBattleMotion.entrance(
                                        reduceMotion: reduceMotion,
                                        delay: RatioBattleMotion.staggerDelay(index: index)
                                    ),
                                    value: recapsRevealed
                                )
                        }
                    }
                }
            }
            .ratioBattleEntrance(revealed: recapsRevealed, reduceMotion: reduceMotion, verticalOffset: 8)

            Spacer(minLength: 0)

            Button(action: onNext) {
                AIscendButtonLabel(title: "Next category", trailingSymbol: "arrow.right")
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
            .accessibilityIdentifier("ratio-battle-next-category-button")
        }
        .onAppear(perform: revealOnce)
        .accessibilityElement(children: .contain)
    }

    private func compactStat(title: String, value: String, symbol: String) -> some View {
        VStack(spacing: 3) {
            Label(title, systemImage: symbol)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(value)
                .font(.caption.monospacedDigit().weight(.bold))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
        }
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: AIscendTheme.Radius.small).fill(AIscendTheme.Colors.surfaceMuted))
    }

    private func comparison(_ id: String?) -> RatioComparison? {
        guard let id else { return nil }
        return comparisons.first { $0.id == id }
    }

    private func pointsText(_ value: Double?) -> String {
        value.map { RatioBattleFormatter.points($0).replacingOccurrences(of: " pts", with: "") } ?? "—"
    }

    private func revealOnce() {
        guard !titleRevealed else { return }
        onAnimationStarted()
        guard animateOnFirstVisit, !reduceMotion else {
            titleRevealed = true
            scoreRevealed = true
            winnerRevealed = true
            recapsRevealed = true
            return
        }
        withAnimation(RatioBattleMotion.entrance(reduceMotion: false)) { titleRevealed = true }
        withAnimation(RatioBattleMotion.gentleSpring.delay(RatioBattleMotion.staggerInterval)) { scoreRevealed = true }
        withAnimation(RatioBattleMotion.gentleSpring.delay(RatioBattleMotion.categoryRevealDelay)) { winnerRevealed = true }
        withAnimation(RatioBattleMotion.gentleSpring.delay(RatioBattleMotion.categoryRevealDelay + RatioBattleMotion.staggerInterval)) { recapsRevealed = true }
        if score.winner == .personA || score.winner == .personB { AIscendHaptics.softImpact() }
    }
}

struct OverallRatioWinnerSlide: View {
    let result: RatioBattleResult
    let personAImage: UIImage?
    let personBImage: UIImage?
    let personAName: String
    let personBName: String
    let compact: Bool
    let animateOnFirstVisit: Bool
    let onAnimationStarted: () -> Void
    let onRunAnotherBattle: () -> Void
    let onAskAI: (() -> Void)?
    let onReviewRatio: (String) -> Void
    let onNext: () -> Void

    @RatioBattleReduceMotionValue private var reduceMotion
    @State private var contentRevealed = false
    @State private var winnerRevealed = false
    @State private var showsReview = false
    @State private var showsBreakdown = false
    @State private var showsShareOptions = false
    @State private var showsActivity = false
    @State private var shareItems: [Any] = []
    @State private var showsSavedConfirmation = false

    var body: some View {
        ScrollView(showsIndicators: false) {
            LazyVStack(spacing: compact ? 10 : AIscendTheme.Spacing.medium) {
                winnerHero
                    .ratioBattleEntrance(revealed: winnerRevealed, reduceMotion: reduceMotion, verticalOffset: 8, scale: 0.97)

                finalScore
                    .ratioBattleEntrance(revealed: contentRevealed, reduceMotion: reduceMotion, verticalOffset: 8)

                coreAttributeScorecard
                    .ratioBattleEntrance(revealed: contentRevealed, reduceMotion: reduceMotion, verticalOffset: 8)

                categoryScoreboard
                    .ratioBattleEntrance(revealed: contentRevealed, reduceMotion: reduceMotion, verticalOffset: 8)

                decidingFactors
                    .ratioBattleEntrance(revealed: contentRevealed, reduceMotion: reduceMotion, verticalOffset: 8)

                fairnessDisclosure
                    .ratioBattleEntrance(revealed: contentRevealed, reduceMotion: reduceMotion, verticalOffset: 8)

                actionGrid

                Button(action: onNext) {
                    AIscendButtonLabel(title: "Continue", trailingSymbol: "arrow.right")
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
            }
            .padding(.bottom, AIscendTheme.Spacing.small)
        }
        .onAppear(perform: revealOnce)
        .sheet(isPresented: $showsReview) {
            RatioBattleReviewIndex(
                comparisons: result.comparisons,
                personAName: personAName,
                personBName: personBName,
                onSelect: onReviewRatio
            )
        }
        .sheet(isPresented: $showsBreakdown) {
            RatioBattleScoreBreakdownSheet(result: result, personAName: personAName, personBName: personBName)
        }
        .sheet(isPresented: $showsShareOptions) {
            RatioBattleShareOptionsSheet(
                canIncludePhotos: personAImage != nil || personBImage != nil,
                onShare: prepareShare,
                onSave: saveShareCard
            )
            .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showsActivity) {
            ShareSheet(activityItems: shareItems)
                .presentationDetents([.medium, .large])
        }
        .alert("Result saved", isPresented: $showsSavedConfirmation) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("The privacy-conscious ratio battle card was saved to Photos.")
        }
    }

    private var winnerHero: some View {
        VStack(spacing: 7) {
            ZStack {
                RatioBattleVictoryShimmer(tint: winnerTint, revealed: winnerRevealed && hasWinner, reduceMotion: reduceMotion)
                RatioBattlePortraitPair(
                    personAImage: personAImage,
                    personBImage: personBImage,
                    personAName: personAName,
                    personBName: personBName,
                    compact: true,
                    winner: result.summary.overallWinner
                )
            }
            Text(overallTitle)
                .font(.system(size: compact ? 29 : 36, weight: .black, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .multilineTextAlignment(.center)
            Text(result.summary.overallExplanation)
                .font(.caption)
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                .multilineTextAlignment(.center)
        }
    }

    private var finalScore: some View {
        HStack(alignment: .top, spacing: 8) {
            overallCompetitorCard(
                name: personAName,
                wins: result.summary.personAWins,
                losses: result.summary.personALosses,
                weighted: result.summary.personAWeightedWinScore,
                points: result.summary.personATotalPoints,
                categoryWins: result.summary.personACategoryWins,
                landmark: result.summary.personALandmarkOverall,
                tint: MogBattleParticipantSlot.person1.accent
            )
            overallCompetitorCard(
                name: personBName,
                wins: result.summary.personBWins,
                losses: result.summary.personBLosses,
                weighted: result.summary.personBWeightedWinScore,
                points: result.summary.personBTotalPoints,
                categoryWins: result.summary.personBCategoryWins,
                landmark: result.summary.personBLandmarkOverall,
                tint: MogBattleParticipantSlot.person2.accent
            )
        }
    }

    private func overallCompetitorCard(
        name: String,
        wins: Int,
        losses: Int,
        weighted: Double,
        points: Double?,
        categoryWins: Int,
        landmark: Double?,
        tint: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(name).font(.subheadline.weight(.bold)).foregroundStyle(tint).lineLimit(1)
            animatedScoreRow("Ratio wins", value: Double(wins), formatter: { String(Int($0.rounded())) })
            animatedScoreRow("Losses", value: Double(losses), formatter: { String(Int($0.rounded())) })
            animatedScoreRow("Ties", value: Double(result.summary.ties), formatter: { String(Int($0.rounded())) })
            animatedScoreRow("Excluded", value: Double(result.summary.totalExcluded), formatter: { String(Int($0.rounded())) })
            animatedScoreRow("Weighted", value: weighted, formatter: { RatioBattleFormatter.normalizedRaw($0) })
            animatedScoreRow("Backend pts", value: points, formatter: { RatioBattleFormatter.points($0) })
            animatedScoreRow("Category wins", value: Double(categoryWins), formatter: { String(Int($0.rounded())) })
            animatedScoreRow("Landmark", value: landmark, formatter: { RatioBattleFormatter.normalizedRaw($0) })
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium).fill(AIscendTheme.Colors.surfaceGlass))
        .overlay(RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium).stroke(tint.opacity(0.32)))
        .accessibilityElement(children: .combine)
    }

    private func animatedScoreRow(
        _ label: String,
        value: Double?,
        formatter: @escaping (Double) -> String
    ) -> some View {
        HStack(spacing: 5) {
            Text(label).foregroundStyle(AIscendTheme.Colors.textMuted)
            Spacer(minLength: 2)
            if let value {
                RatioBattleAnimatedNumber(
                    value: contentRevealed ? value : 0,
                    formatter: formatter,
                    font: .caption2.monospacedDigit().weight(.semibold)
                )
                .lineLimit(1)
                .minimumScaleFactor(0.65)
            } else {
                Text("—").foregroundStyle(AIscendTheme.Colors.textMuted)
            }
        }
        .font(.caption2.weight(.semibold))
    }

    private var coreAttributeScorecard: some View {
        VStack(alignment: .leading, spacing: 7) {
            sectionTitle("Core scores", symbol: "chart.bar.fill")

            HStack(spacing: 8) {
                Text("Score")
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(personAName)
                    .foregroundStyle(MogBattleParticipantSlot.person1.accent)
                    .frame(width: 74, alignment: .trailing)
                Text(personBName)
                    .foregroundStyle(MogBattleParticipantSlot.person2.accent)
                    .frame(width: 74, alignment: .trailing)
            }
            .font(.caption2.weight(.bold))
            .lineLimit(1)
            .minimumScaleFactor(0.7)

            coreScoreRow(
                "Overall",
                personA: result.personAAttributeScores?.overall ?? result.summary.personALandmarkOverall,
                personB: result.personBAttributeScores?.overall ?? result.summary.personBLandmarkOverall
            )
            coreScoreRow(
                "Dimorphism",
                personA: result.personAAttributeScores?.dimorphism,
                personB: result.personBAttributeScores?.dimorphism
            )
            coreScoreRow(
                "Symmetry",
                personA: result.personAAttributeScores?.symmetry,
                personB: result.personBAttributeScores?.symmetry
            )
            coreScoreRow(
                "Angularity",
                personA: result.personAAttributeScores?.angularity,
                personB: result.personBAttributeScores?.angularity
            )
        }
        .summaryPanel()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("ratio-battle-core-scores")
    }

    private func coreScoreRow(
        _ label: String,
        personA: Double?,
        personB: Double?
    ) -> some View {
        HStack(spacing: 8) {
            Text(label)
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            animatedCoreScore(personA)
            animatedCoreScore(personB)
        }
        .font(.caption.weight(.semibold))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "\(label). \(personAName) \(MogBattleValueFormatter.score(personA)). \(personBName) \(MogBattleValueFormatter.score(personB))."
        )
    }

    @ViewBuilder
    private func animatedCoreScore(_ value: Double?) -> some View {
        if let value {
            RatioBattleAnimatedNumber(
                value: contentRevealed ? value : 0,
                formatter: { MogBattleValueFormatter.score($0) },
                font: .caption.monospacedDigit().weight(.bold)
            )
            .foregroundStyle(AIscendTheme.Colors.textPrimary)
            .frame(width: 74, alignment: .trailing)
        } else {
            Text("—")
                .foregroundStyle(AIscendTheme.Colors.textMuted)
                .frame(width: 74, alignment: .trailing)
        }
    }

    private var categoryScoreboard: some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionTitle("Category scoreboard", symbol: "square.grid.2x2.fill")
            ForEach(Array(result.summary.categoryScores.filter { $0.category != .unsupported }.enumerated()), id: \.element.id) { index, score in
                HStack(spacing: 7) {
                    Circle().fill(RatioBattlePresentation.tint(for: score.category)).frame(width: 7, height: 7)
                    Text(score.category.rawValue).lineLimit(1)
                    Spacer(minLength: 4)
                    Text("\(score.personAWins) — \(score.personBWins)").monospacedDigit()
                    Text(categoryWinnerShort(score.winner))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                }
                .font(.caption.weight(.semibold))
                .opacity(contentRevealed ? 1 : 0)
                .offset(y: reduceMotion || contentRevealed ? 0 : 5)
                .animation(RatioBattleMotion.entrance(reduceMotion: reduceMotion, delay: RatioBattleMotion.staggerDelay(index: index)), value: contentRevealed)
            }
        }
        .summaryPanel()
    }

    private var decidingFactors: some View {
        VStack(alignment: .leading, spacing: 7) {
            sectionTitle("Deciding factors", symbol: "scope")
            recapList(title: "Largest winning margins", comparisons: largestWinningMargins)
            recapList(title: "Closest ratios", comparisons: closestRatios)
            if let strongestCategory {
                Label("Strongest category: \(strongestCategory.category.rawValue)", systemImage: "bolt.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(RatioBattlePresentation.tint(for: strongestCategory.category))
            }
            Label("Final method: \(RatioBattlePresentation.overallMethodTitle(result.summary.overallMethod))", systemImage: "list.number")
                .font(.caption.weight(.semibold))
                .foregroundStyle(AIscendTheme.Colors.accentGlow)
        }
        .summaryPanel()
    }

    private var fairnessDisclosure: some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionTitle("Fairness and coverage", symbol: "checkmark.shield.fill")
            Text("\(result.summary.countedComparisons) supported comparisons counted; \(result.summary.totalExcluded) were excluded.")
            Text("Methods used: \(scoringMethodsText).")
            Text("This result reflects available measurements only. Unsupported and inconclusive ratios never affect the total.")
        }
        .font(.caption)
        .foregroundStyle(AIscendTheme.Colors.textSecondary)
        .summaryPanel()
    }

    private var actionGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
            actionButton("Review Ratios", symbol: "magnifyingglass") { showsReview = true }
            actionButton("View Score Breakdown", symbol: "chart.bar.xaxis") { showsBreakdown = true }
            actionButton("Run Another Battle", symbol: "arrow.counterclockwise", action: onRunAnotherBattle)
            actionButton("Save Result", symbol: "square.and.arrow.down") { showsShareOptions = true }
            actionButton("Share Result", symbol: "square.and.arrow.up") { showsShareOptions = true }
            actionButton("Ask AI About This Battle", symbol: "message.fill", action: askAI)
        }
    }

    private func actionButton(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.caption.weight(.bold))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(RoundedRectangle(cornerRadius: AIscendTheme.Radius.small).fill(AIscendTheme.Colors.surfaceInteractive))
                .overlay(RoundedRectangle(cornerRadius: AIscendTheme.Radius.small).stroke(AIscendTheme.Colors.borderSubtle))
        }
        .buttonStyle(.plain)
    }

    private func sectionTitle(_ title: String, symbol: String) -> some View {
        Label(title, systemImage: symbol)
            .font(.caption.weight(.bold))
            .foregroundStyle(AIscendTheme.Colors.accentGlow)
    }

    private func recapList(title: String, comparisons: [RatioComparison]) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title.uppercased()).font(.caption2.weight(.bold)).tracking(0.8).foregroundStyle(AIscendTheme.Colors.textMuted)
            if comparisons.isEmpty {
                Text("No qualifying comparisons").font(.caption2).foregroundStyle(AIscendTheme.Colors.textMuted)
            } else {
                ForEach(comparisons) { comparison in
                    HStack {
                        Text(comparison.displayName).lineLimit(1)
                        Spacer(minLength: 5)
                        Text(RatioBattleFormatter.comparisonMargin(comparison)).monospacedDigit()
                    }
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                }
            }
        }
    }

    private var largestWinningMargins: [RatioComparison] {
        Array(result.comparisons
            .filter { ($0.winner == .personA || $0.winner == .personB) && $0.normalizedMargin != nil }
            .sorted { ($0.normalizedMargin ?? 0) > ($1.normalizedMargin ?? 0) }
            .prefix(3))
    }

    private var closestRatios: [RatioComparison] {
        Array(result.comparisons
            .filter { $0.countsTowardTotal && $0.normalizedMargin != nil }
            .sorted { ($0.normalizedMargin ?? .greatestFiniteMagnitude) < ($1.normalizedMargin ?? .greatestFiniteMagnitude) }
            .prefix(3))
    }

    private var strongestCategory: CategoryBattleScore? {
        result.summary.categoryScores
            .filter { $0.winner == .personA || $0.winner == .personB }
            .max { abs($0.personAWeightedScore - $0.personBWeightedScore) < abs($1.personAWeightedScore - $1.personBWeightedScore) }
    }

    private var scoringMethodsText: String {
        var values: [String] = []
        for comparison in result.comparisons where comparison.countsTowardTotal {
            let value = RatioBattlePresentation.scoringMethodTitle(comparison.scoringMethod)
            if !values.contains(value) { values.append(value) }
        }
        return values.isEmpty ? "none" : values.joined(separator: ", ")
    }

    private var overallTitle: String {
        switch result.summary.overallWinner {
        case .personA: "\(personAName) Wins"
        case .personB: "\(personBName) Wins"
        case .tie: "Ratio Battle Tied"
        case .inconclusive, .unsupported: "Not Enough Data"
        }
    }

    private var winnerTint: Color {
        switch result.summary.overallWinner {
        case .personA: MogBattleParticipantSlot.person1.accent
        case .personB: MogBattleParticipantSlot.person2.accent
        case .tie: AIscendTheme.Colors.success
        case .inconclusive, .unsupported: AIscendTheme.Colors.textMuted
        }
    }

    private var hasWinner: Bool { result.summary.overallWinner == .personA || result.summary.overallWinner == .personB }

    private func categoryWinnerShort(_ winner: RatioWinner) -> String {
        switch winner {
        case .personA: "A"
        case .personB: "B"
        case .tie: "Tie"
        case .inconclusive, .unsupported: "—"
        }
    }

    private func revealOnce() {
        guard !contentRevealed else { return }
        onAnimationStarted()
        guard animateOnFirstVisit, !reduceMotion else {
            contentRevealed = true
            winnerRevealed = true
            return
        }
        withAnimation(RatioBattleMotion.entrance(reduceMotion: false)) { contentRevealed = true }
        withAnimation(RatioBattleMotion.gentleSpring.delay(RatioBattleMotion.overallRevealDelay)) { winnerRevealed = true }
        AIscendHaptics.success()
    }

    @MainActor
    private func renderShareCard(includePhotos: Bool) -> UIImage? {
        let card = RatioBattleShareCard(
            result: result,
            personAName: personAName,
            personBName: personBName,
            personAImage: personAImage,
            personBImage: personBImage,
            includePhotos: includePhotos
        )
        .frame(width: 1080, height: 1350)
        .preferredColorScheme(.dark)
        let renderer = ImageRenderer(content: card)
        renderer.scale = 1
        return renderer.uiImage
    }

    @MainActor
    private func prepareShare(includePhotos: Bool) {
        guard let image = renderShareCard(includePhotos: includePhotos) else { return }
        shareItems = ["AIscend Ratio Battle: \(overallTitle).", image]
        showsActivity = true
        AIscendHaptics.softImpact()
    }

    @MainActor
    private func saveShareCard(includePhotos: Bool) {
        guard let image = renderShareCard(includePhotos: includePhotos) else { return }
        UIImageWriteToSavedPhotosAlbum(image, nil, nil, nil)
        showsSavedConfirmation = true
        AIscendHaptics.success()
    }

    private func askAI() {
        if let onAskAI {
            onAskAI()
        } else {
            let prompt = "Explain this ratio battle fairly: \(overallTitle). \(result.summary.overallExplanation) Counted comparisons: \(result.summary.countedComparisons); excluded: \(result.summary.totalExcluded)."
            shareItems = [prompt]
            showsActivity = true
        }
    }
}

private extension View {
    func summaryPanel() -> some View {
        padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium).fill(AIscendTheme.Colors.surfaceGlass))
            .overlay(RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium).stroke(AIscendTheme.Colors.borderSubtle))
    }
}

struct RatioBattleCompleteSlide: View {
    let result: RatioBattleResult
    let personAName: String
    let personBName: String
    let animateOnFirstVisit: Bool
    let onAnimationStarted: () -> Void
    let onComplete: () -> Void

    @RatioBattleReduceMotionValue private var reduceMotion
    @State private var revealed = false

    var body: some View {
        VStack(spacing: AIscendTheme.Spacing.large) {
            Spacer(minLength: AIscendTheme.Spacing.large)

            ZStack {
                Circle()
                    .fill(AIscendTheme.Colors.success.opacity(0.12))
                    .frame(width: 118, height: 118)
                Circle()
                    .trim(from: 0, to: revealed ? 1 : 0)
                    .stroke(AIscendTheme.Colors.success, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: 98, height: 98)
                Image(systemName: "checkmark")
                    .font(.system(size: 42, weight: .black))
                    .foregroundStyle(AIscendTheme.Colors.success)
                    .scaleEffect(revealed ? 1 : 0.86)
                    .opacity(revealed ? 1 : 0)
            }

            VStack(spacing: AIscendTheme.Spacing.xSmall) {
                Text("Ratio Battle complete")
                    .font(.title.weight(.bold))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .multilineTextAlignment(.center)
                Text("You reviewed \(result.comparisons.count) measurements for \(personAName) and \(personBName).")
                    .font(.subheadline)
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            RatioBattleStatTile(
                value: "\(result.summary.countedComparisons)",
                label: "Ratios counted",
                symbol: "checkmark.seal.fill",
                tint: AIscendTheme.Colors.success
            )
            .frame(maxWidth: 220)

            Spacer(minLength: 0)

            Button(action: onComplete) {
                AIscendButtonLabel(title: "Done", leadingSymbol: "checkmark")
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
        }
        .onAppear {
            guard !revealed else { return }
            onAnimationStarted()
            if reduceMotion || !animateOnFirstVisit {
                revealed = true
            } else {
                withAnimation(.easeOut(duration: 0.64)) {
                    revealed = true
                }
            }
            if animateOnFirstVisit { AIscendHaptics.success() }
        }
    }
}

struct RatioBattlePortraitPair: View {
    let personAImage: UIImage?
    let personBImage: UIImage?
    let personAName: String
    let personBName: String
    let compact: Bool
    var winner: RatioWinner? = nil

    @RatioBattleReduceMotionValue private var reduceMotion

    private var hasDeclaredWinner: Bool { winner == .personA || winner == .personB }

    var body: some View {
        ZStack {
            HStack(spacing: compact ? AIscendTheme.Spacing.medium : AIscendTheme.Spacing.large) {
                portrait(
                    personAImage,
                    name: personAName,
                    tint: MogBattleParticipantSlot.person1.accent,
                    highlighted: winner == .personA,
                    secondary: hasDeclaredWinner && winner != .personA
                )
                portrait(
                    personBImage,
                    name: personBName,
                    tint: MogBattleParticipantSlot.person2.accent,
                    highlighted: winner == .personB,
                    secondary: hasDeclaredWinner && winner != .personB
                )
            }

            Text("VS")
                .font(.system(size: compact ? 14 : 17, weight: .black, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .frame(width: compact ? 40 : 48, height: compact ? 40 : 48)
                .background(Circle().fill(AIscendTheme.Colors.elevatedSurface))
                .overlay(Circle().stroke(AIscendTheme.Colors.accentGlow.opacity(0.5)))
        }
    }

    private func portrait(
        _ image: UIImage?,
        name: String,
        tint: Color,
        highlighted: Bool,
        secondary: Bool
    ) -> some View {
        VStack(spacing: AIscendTheme.Spacing.xSmall) {
            Group {
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    Image(systemName: "person.crop.square.fill").resizable().scaledToFit().padding(20)
                }
            }
            .foregroundStyle(AIscendTheme.Colors.textMuted)
            .frame(width: compact ? 108 : 142, height: compact ? 132 : 176)
            .background(AIscendTheme.Colors.surfaceGlass)
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                    .stroke(highlighted ? tint : tint.opacity(0.52), lineWidth: highlighted ? 3 : 1.5)
            )

            Text(name)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .opacity(secondary ? 0.72 : 1)
        .scaleEffect(!reduceMotion && highlighted ? 1.025 : 1)
        .offset(y: !reduceMotion && highlighted ? -4 : 0)
        .accessibilityElement(children: .combine)
    }
}

struct RatioBattleStatTile: View {
    let value: String
    let label: String
    let symbol: String
    let tint: Color

    var body: some View {
        VStack(spacing: 5) {
            Image(systemName: symbol)
                .font(.caption.weight(.bold))
                .foregroundStyle(tint)
            Text(value)
                .font(.title2.monospacedDigit().weight(.black))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
            Text(label)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
        }
        .padding(.vertical, AIscendTheme.Spacing.small)
        .padding(.horizontal, AIscendTheme.Spacing.xSmall)
        .frame(maxWidth: .infinity, minHeight: 88)
        .background(RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium).fill(AIscendTheme.Colors.surfaceGlass))
        .overlay(RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium).stroke(tint.opacity(0.26)))
        .accessibilityElement(children: .combine)
    }
}

private struct RatioBattleCategoryPreview: View {
    let comparisons: [RatioComparison]

    private var categories: [(RatioCategory, Int)] {
        RatioCategory.allCases.compactMap { category in
            let count = comparisons.filter { $0.category == category }.count
            return count > 0 ? (category, count) : nil
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
            Text("BATTLE CATEGORIES")
                .font(.caption2.weight(.bold))
                .tracking(1.2)
                .foregroundStyle(AIscendTheme.Colors.textMuted)

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: AIscendTheme.Spacing.xSmall) {
                ForEach(categories, id: \.0.id) { category, count in
                    HStack(spacing: 7) {
                        Circle().fill(RatioBattlePresentation.tint(for: category)).frame(width: 7, height: 7)
                        Text(category.rawValue).lineLimit(1)
                        Spacer(minLength: 3)
                        Text("\(count)").monospacedDigit()
                    }
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 7)
                    .background(Capsule().fill(Color.white.opacity(0.045)))
                }
            }
        }
    }
}

struct RatioBattleFlowSlide: Identifiable {
    enum Content {
        case intro
        case comparison(RatioComparison, ratioIndex: Int, ratioCount: Int)
        case categorySummary(RatioCategory, [RatioComparison], RatioCategoryScore)
        case overall
        case complete
    }

    let id: String
    let content: Content

    var category: RatioCategory? {
        switch content {
        case .comparison(let comparison, _, _): comparison.category
        case .categorySummary(let category, _, _): category
        case .intro, .overall, .complete: nil
        }
    }

    var navigationTitle: String {
        switch content {
        case .intro: "Introduction"
        case .comparison(let comparison, _, _): comparison.displayName
        case .categorySummary(let category, _, _): category.rawValue
        case .overall: "Overall result"
        case .complete: "Complete"
        }
    }

    var progressSegment: RatioBattleProgressSegment {
        let kind: RatioBattleProgressSegment.Kind
        switch content {
        case .intro: kind = .intro
        case .comparison: kind = .ratio
        case .categorySummary: kind = .categorySummary
        case .overall: kind = .overall
        case .complete: kind = .complete
        }
        return RatioBattleProgressSegment(id: id, category: category, kind: kind)
    }

    static func make(from result: RatioBattleResult) -> [RatioBattleFlowSlide] {
        var slides: [RatioBattleFlowSlide] = [.init(id: "intro", content: .intro)]
        let orderedComparisons = result.comparisons.sorted {
            if $0.displayOrder == $1.displayOrder { return $0.displayName < $1.displayName }
            return $0.displayOrder < $1.displayOrder
        }
        var ratioIndex = 0

        for category in RatioCategory.allCases where category != .unsupported {
            let comparisons = orderedComparisons.filter { $0.category == category }
            guard !comparisons.isEmpty else { continue }

            for comparison in comparisons {
                slides.append(.init(
                    id: "ratio-\(comparison.id)",
                    content: .comparison(comparison, ratioIndex: ratioIndex, ratioCount: orderedComparisons.count)
                ))
                ratioIndex += 1
            }

            if let categoryScore = result.summary.categoryScores.first(where: { $0.category == category }) {
                slides.append(.init(
                    id: "category-\(category.id)",
                    content: .categorySummary(category, comparisons, categoryScore)
                ))
            }
        }

        for comparison in orderedComparisons where comparison.category == .unsupported {
            slides.append(.init(
                id: "ratio-\(comparison.id)",
                content: .comparison(comparison, ratioIndex: ratioIndex, ratioCount: orderedComparisons.count)
            ))
            ratioIndex += 1
        }

        slides.append(.init(id: "overall", content: .overall))
        slides.append(.init(id: "complete", content: .complete))
        return slides
    }
}

private extension String {
    var nilIfBlank: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

private extension Collection {
    subscript(safe index: Index) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}

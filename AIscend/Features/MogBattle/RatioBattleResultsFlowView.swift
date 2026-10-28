//
//  RatioBattleResultsFlowView.swift
//  AIscend
//
//  Story order: winner reveal → four pillars → ratio-by-ratio deep dive
//  (skippable) → verdict. The headline lands first; detail is opt-in.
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

    @RatioBattleReduceMotionValue private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @SceneStorage("ratio-battle-results-flow-page") private var currentPage = 0
    @SceneStorage("ratio-battle-results-flow-id") private var storedBattleID = ""
    @SceneStorage("ratio-battle-results-flow-animated-slides") private var storedAnimatedSlideIDs = ""
    @State private var animatedSlideIDs: Set<String> = []
    @State private var showsShare = false

    private let slides: [RatioBattleFlowSlide]
    private let verdict: RatioBattleVerdict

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
        onRunAnotherBattle: (() -> Void)? = nil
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
        slides = RatioBattleFlowSlide.make(from: result)
        verdict = RatioBattleVerdict(result: result, personAName: self.personAName, personBName: self.personBName)
    }

    private var currentSlide: RatioBattleFlowSlide? { slides[safe: currentPage] }

    private var isDeepDive: Bool {
        switch currentSlide?.content {
        case .comparison, .categorySummary: true
        default: false
        }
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

                    if isDeepDive {
                        RatioBattleProgress(
                            current: currentPage,
                            segments: slides.map(\.progressSegment)
                        )
                        .padding(.horizontal, horizontalInset(for: geometry.size.width))
                        .padding(.top, AIscendTheme.Spacing.xSmall)
                        .transition(.opacity)
                    }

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
                .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: isDeepDive)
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
        .sheet(isPresented: $showsShare) {
            RatioBattleSharePreviewSheet(
                result: result,
                personAName: personAName,
                personBName: personBName,
                personAImage: personAImage,
                personBImage: personBImage
            )
            .presentationDetents([.large])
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
            .accessibilityLabel("Previous page")
            .accessibilityIdentifier("ratio-battle-back-button")
            .accessibilityHidden(currentPage == 0)

            Spacer(minLength: 0)

            VStack(spacing: 1) {
                Text("MOG BATTLE")
                    .font(.caption2.weight(.bold))
                    .tracking(1.4)
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                Text(currentSlide?.navigationTitle ?? "Results")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .lineLimit(1)
            }

            Spacer(minLength: 0)

            if isDeepDive {
                Button(action: skipToVerdict) {
                    HStack(spacing: 4) {
                        Text("Verdict")
                        Image(systemName: "forward.end.fill")
                    }
                    .font(.caption.weight(.bold))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .padding(.horizontal, 12)
                    .frame(height: 42)
                    .background(Capsule().fill(AIscendTheme.Colors.surfaceGlass))
                    .overlay(Capsule().stroke(AIscendTheme.Colors.borderStrong))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Skip to the verdict")
                .accessibilityIdentifier("ratio-battle-nav-skip-button")
                .transition(.opacity)
            }

            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .frame(width: 42, height: 42)
                    .background(Circle().fill(AIscendTheme.Colors.surfaceGlass))
                    .overlay(Circle().stroke(AIscendTheme.Colors.borderStrong))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close Mog Battle")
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
        case .reveal:
            RatioBattleRevealSlide(
                verdict: verdict,
                personAImage: personAImage,
                personBImage: personBImage,
                compact: availableSize.height < 760,
                animateOnFirstVisit: shouldAnimate(slide),
                onAnimationStarted: { markAnimated(slide) },
                onShare: { showsShare = true },
                onContinue: { move(to: min(index + 1, slides.count - 1)) }
            )

        case .pillars:
            RatioBattlePillarsSlide(
                verdict: verdict,
                compact: availableSize.height < 760,
                hasDeepDive: slides.contains { if case .comparison = $0.content { true } else { false } },
                animateOnFirstVisit: shouldAnimate(slide),
                onAnimationStarted: { markAnimated(slide) },
                onContinue: { move(to: min(index + 1, slides.count - 1)) },
                onSkipToVerdict: skipToVerdict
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

        case .verdict:
            RatioBattleVerdictSlide(
                verdict: verdict,
                personAImage: personAImage,
                personBImage: personBImage,
                compact: availableSize.height < 760,
                animateOnFirstVisit: shouldAnimate(slide),
                onAnimationStarted: { markAnimated(slide) },
                onShare: { showsShare = true },
                onRunAnotherBattle: onRunAnotherBattle,
                onReviewRatio: { metricID in move(toMetricID: metricID) },
                onDone: onComplete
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

    private func skipToVerdict() {
        guard let index = slides.firstIndex(where: { $0.id == RatioBattleFlowSlide.verdictID }) else { return }
        move(to: index)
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

    private func comparison(_ id: String?) -> RatioComparison? {
        guard let id else { return nil }
        return comparisons.first { $0.id == id }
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

struct RatioBattleFlowSlide: Identifiable {
    enum Content {
        case reveal
        case pillars
        case comparison(RatioComparison, ratioIndex: Int, ratioCount: Int)
        case categorySummary(RatioCategory, [RatioComparison], RatioCategoryScore)
        case verdict
    }

    static let revealID = "reveal"
    static let pillarsID = "pillars"
    /// Kept as "overall" so saved scene state and test launch arguments still resolve.
    static let verdictID = "overall"

    let id: String
    let content: Content

    var category: RatioCategory? {
        switch content {
        case .comparison(let comparison, _, _): comparison.category
        case .categorySummary(let category, _, _): category
        case .reveal, .pillars, .verdict: nil
        }
    }

    var navigationTitle: String {
        switch content {
        case .reveal: "Result"
        case .pillars: "The four pillars"
        case .comparison(let comparison, _, _): comparison.displayName
        case .categorySummary(let category, _, _): category.rawValue
        case .verdict: "The verdict"
        }
    }

    var progressSegment: RatioBattleProgressSegment {
        let kind: RatioBattleProgressSegment.Kind
        switch content {
        case .reveal: kind = .reveal
        case .pillars: kind = .pillars
        case .comparison: kind = .ratio
        case .categorySummary: kind = .categorySummary
        case .verdict: kind = .verdict
        }
        return RatioBattleProgressSegment(id: id, category: category, kind: kind)
    }

    /// Only comparisons that produced a result get a slide. Measurements with
    /// no comparison rule (or missing on one side) would otherwise pad the
    /// flow with dozens of "inconclusive" pages; they stay in Review Ratios.
    static func isSlideWorthy(_ comparison: RatioComparison) -> Bool {
        [.personA, .personB, .tie].contains(comparison.winner)
    }

    static func make(from result: RatioBattleResult) -> [RatioBattleFlowSlide] {
        var slides: [RatioBattleFlowSlide] = [
            .init(id: revealID, content: .reveal),
            .init(id: pillarsID, content: .pillars)
        ]
        let orderedComparisons = result.comparisons
            .filter(isSlideWorthy)
            .sorted {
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

        slides.append(.init(id: verdictID, content: .verdict))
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

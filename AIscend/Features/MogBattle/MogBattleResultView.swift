//
//  MogBattleResultView.swift
//  AIscend
//

import SwiftUI
import UIKit

struct MogBattleResultsPage: View {
    let submission: MogBattleScanSubmission
    let ratioBattle: ArchivedRatioBattleRecord?
    let person1: MogBattleImageSelection
    let person2: MogBattleImageSelection
    let reduceMotion: Bool
    let onRematch: () -> Void
    let onNewBattle: () -> Void
    let onDone: () -> Void

    @ViewBuilder
    var body: some View {
        if let ratioBattle {
            ArchivedRatioBattleFlowView(
                record: ratioBattle,
                onClose: onDone,
                onRunAnotherBattle: onNewBattle
            )
        } else {
            MogBattleResultView(
                result: submission.result,
                participant1Image: person1.image,
                participant2Image: person2.image,
                reduceMotion: reduceMotion,
                onBack: onDone,
                onBattleAgain: onNewBattle
            )
        }
    }
}

struct MogBattleResultView: View {
    @StateObject private var viewModel: MogBattleResultViewModel

    let participant1Image: UIImage?
    let participant2Image: UIImage?
    let reduceMotion: Bool
    let onBack: () -> Void
    let onBattleAgain: () -> Void

    @State private var revealed = false
    @State private var expandedCategories: Set<String> = []
    @State private var expandedSymmetry: Set<String> = []
    @State private var showsFullTechnicalData = false
    @State private var showsShareSheet = false
    @State private var shareItems: [Any] = []

    init(
        result: MogBattleResult,
        participant1Image: UIImage?,
        participant2Image: UIImage?,
        reduceMotion: Bool,
        onBack: @escaping () -> Void,
        onBattleAgain: @escaping () -> Void
    ) {
        _viewModel = StateObject(wrappedValue: MogBattleResultViewModel(
            result: result,
            hasParticipant1Image: participant1Image != nil,
            hasParticipant2Image: participant2Image != nil
        ))
        self.participant1Image = participant1Image
        self.participant2Image = participant2Image
        self.reduceMotion = reduceMotion
        self.onBack = onBack
        self.onBattleAgain = onBattleAgain
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                AIscendBackdrop()
                DashboardAmbientLayer()

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                        MogBattleCompactHeader(onBack: onBack, onShare: prepareShare)
                            .padding(.top, geometry.safeAreaInsets.top + AIscendTheme.Spacing.xSmall)

                        resultContent
                    }
                    .frame(maxWidth: 760)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, geometry.size.width < 390 ? AIscendTheme.Spacing.medium : AIscendTheme.Spacing.screenInset)
                    .padding(.bottom, max(geometry.safeAreaInsets.bottom, AIscendTheme.Spacing.large) + AIscendTheme.Spacing.xLarge)
                    .opacity(revealed || reduceMotion ? 1 : 0)
                    .offset(y: revealed || reduceMotion ? 0 : 12)
                }
            }
            .ignoresSafeArea(edges: .top)
        }
        .preferredColorScheme(.dark)
        .onAppear {
            guard !revealed else { return }
            if reduceMotion {
                revealed = true
            } else {
                withAnimation(.spring(response: 0.48, dampingFraction: 0.88)) {
                    revealed = true
                }
            }
            AIscendHaptics.success()
            UIAccessibility.post(notification: .screenChanged, argument: viewModel.winnerTitle)
        }
        .sheet(isPresented: $showsShareSheet) {
            ShareSheet(activityItems: shareItems)
                .presentationDetents([.medium, .large])
        }
        .accessibilityIdentifier("mog-battle-results-page")
    }

    @ViewBuilder
    private var resultContent: some View {
        switch viewModel.state {
        case .loading:
            MogBattleResultStateCard(
                title: "Building battle result",
                message: "Comparing both participants and preparing the full breakdown.",
                symbol: "sparkles",
                showsProgress: true
            )
        case .invalidResult:
            stateAndAction(
                title: "Result unavailable",
                message: "The response did not contain enough participant data to build a comparison.",
                symbol: "exclamationmark.triangle.fill"
            )
        case .retryableNetworkError(let message):
            stateAndAction(title: "Connection interrupted", message: message, symbol: "wifi.exclamationmark")
        case .nonRetryableError(let message):
            stateAndAction(title: "Battle unavailable", message: message, symbol: "xmark.octagon.fill")
        case .success, .partiallyDecoded, .missingImage(_):
            successContent
        }
    }

    private var successContent: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            BattleWinnerHero(
                viewModel: viewModel,
                participant1Image: participant1Image,
                participant2Image: participant2Image,
                revealed: revealed,
                reduceMotion: reduceMotion
            )

            if viewModel.state == .partiallyDecoded {
                BattleNoticeCard(
                    symbol: "doc.text.magnifyingglass",
                    title: "Partial technical result",
                    message: "The reliable fields are shown below. Missing backend sections are marked unavailable."
                )
            }

            if case .missingImage(let participant) = viewModel.state {
                BattleNoticeCard(
                    symbol: "person.crop.square.dashed",
                    title: "Image \(participant) preview unavailable",
                    message: "The score result is intact, but that participant photo could not be displayed."
                )
            }

            scoringMethodCard
            mainScoresSection
            categorySection

            if !viewModel.insights.isEmpty {
                insightsSection
            }

            technicalSection
            bottomActions
        }
    }

    private var mainScoresSection: some View {
        BattleResultSection(
            eyebrow: "Scorecard",
            title: "How the score is built",
            subtitle: "The table-weighted score uses 40% reference fit, 30% symmetry, 15% angularity, and 15% dimorphism."
        ) {
            VStack(spacing: 0) {
                let displayedScores = viewModel.scoreComparisons.filter { $0.id != "total_points" }
                ForEach(displayedScores) { comparison in
                    BattleScoreComparisonRow(comparison: comparison, revealed: revealed, reduceMotion: reduceMotion)
                    if comparison.id != displayedScores.last?.id {
                        Divider().overlay(AIscendTheme.Colors.divider)
                            .padding(.horizontal, AIscendTheme.Spacing.medium)
                    }
                }
            }
            .background(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                    .fill(AIscendTheme.Colors.surfaceGlass)
            )
            .overlay(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                    .stroke(AIscendTheme.Colors.borderSubtle)
            )
        }
    }

    private var categorySection: some View {
        BattleResultSection(
            eyebrow: "Anatomical areas",
            title: "Where each image leads",
            subtitle: "Five non-overlapping areas are scored independently, then given equal weight. Higher means closer to the reference center."
        ) {
            VStack(spacing: AIscendTheme.Spacing.small) {
                ForEach(viewModel.categories) { category in
                    BattleCategoryCard(
                        category: category,
                        isExpanded: expandedCategories.contains(category.id),
                        reduceMotion: reduceMotion,
                        onToggle: {
                            AIscendHaptics.selection()
                            toggle(category.id, in: &expandedCategories)
                        }
                    )
                }
            }
        }
    }

    private var scoringMethodCard: some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
            Image(systemName: "scope")
                .font(.body.weight(.semibold))
                .foregroundStyle(AIscendTheme.Colors.accentGlow)
                .frame(width: 38, height: 38)
                .background(Circle().fill(AIscendTheme.Colors.accentGlow.opacity(0.10)))

            VStack(alignment: .leading, spacing: 5) {
                Text("Reference-centered scoring")
                    .font(.headline)
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                Text("Both images use the same shared midpoint from the reference table. Distance is normalized by the ideal band’s width—never by an invented population standard deviation.")
                    .font(.footnote)
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(AIscendTheme.Spacing.mediumLarge)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceMuted.opacity(0.94))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(AIscendTheme.Colors.accentGlow.opacity(0.20))
        )
        .accessibilityElement(children: .combine)
    }

    private var insightsSection: some View {
        BattleResultSection(
            eyebrow: "Battle notes",
            title: "Payload-driven insights",
            subtitle: "Deterministic observations generated on device from this result."
        ) {
            LazyVStack(spacing: AIscendTheme.Spacing.small) {
                ForEach(viewModel.insights) { insight in
                    BattleInsightCard(insight: insight)
                }
            }
        }
    }

    private var technicalSection: some View {
        VStack(spacing: AIscendTheme.Spacing.small) {
            Button {
                withOptionalAnimation {
                    showsFullTechnicalData.toggle()
                }
            } label: {
                HStack(spacing: AIscendTheme.Spacing.small) {
                    Image(systemName: "waveform.path.ecg.rectangle")
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Technical Analysis")
                            .font(.headline)
                        Text("Symmetry measurements and nested details")
                            .font(.caption)
                            .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.down")
                        .rotationEffect(.degrees(showsFullTechnicalData ? 180 : 0))
                }
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .frame(minHeight: 48)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(showsFullTechnicalData ? "Expanded" : "Collapsed")

            if showsFullTechnicalData {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                    Text("Raw measurements are supporting context. Lower geometric error generally indicates better symmetry; the backend score remains authoritative.")
                        .font(.footnote)
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)

                    if !viewModel.symmetryComparisons.isEmpty {
                        Text("SYMMETRY MEASUREMENTS")
                            .font(.caption.weight(.bold))
                            .tracking(1.2)
                            .foregroundStyle(AIscendTheme.Colors.textMuted)

                        LazyVStack(spacing: AIscendTheme.Spacing.small) {
                            ForEach(viewModel.symmetryComparisons) { comparison in
                                BattleSymmetryCard(
                                    comparison: comparison,
                                    isExpanded: expandedSymmetry.contains(comparison.id),
                                    reduceMotion: reduceMotion,
                                    onToggle: { toggle(comparison.id, in: &expandedSymmetry) }
                                )
                            }
                        }
                    }

                    Text("PARTICIPANT SUMMARY")
                        .font(.caption.weight(.bold))
                        .tracking(1.2)
                        .foregroundStyle(AIscendTheme.Colors.textMuted)

                    BattleParticipantTechnicalView(title: "Image 1", participant: viewModel.result.participant1)
                    BattleParticipantTechnicalView(title: "Image 2", participant: viewModel.result.participant2)
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(AIscendTheme.Spacing.mediumLarge)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceMuted.opacity(0.94))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle)
        )
    }

    private var bottomActions: some View {
        VStack(spacing: AIscendTheme.Spacing.small) {
            Button(action: prepareShare) {
                AIscendButtonLabel(title: "Share Result", leadingSymbol: "square.and.arrow.up")
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
            .accessibilityHint("Creates a clean battle result card to share")

            Button(action: battleAgain) {
                AIscendButtonLabel(title: "Battle Again", leadingSymbol: "arrow.counterclockwise")
            }
            .buttonStyle(AIscendButtonStyle(variant: .secondary))
            .accessibilityHint("Returns to participant image selection")
        }
    }

    private func stateAndAction(title: String, message: String, symbol: String) -> some View {
        VStack(spacing: AIscendTheme.Spacing.medium) {
            MogBattleResultStateCard(title: title, message: message, symbol: symbol, showsProgress: false)
            Button(action: battleAgain) {
                AIscendButtonLabel(title: "Battle Again", leadingSymbol: "arrow.counterclockwise")
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
        }
    }

    @MainActor
    private func prepareShare() {
        let content = BattleShareCard(
            winnerTitle: viewModel.winnerTitle,
            winnerSubtitle: viewModel.winnerSubtitle,
            confidenceLabel: viewModel.confidence.label,
            confidencePercent: MogBattleValueFormatter.percent(viewModel.result.confidence),
            participant1Image: participant1Image,
            participant2Image: participant2Image,
            participant1Score: viewModel.battleScores.participant1,
            participant2Score: viewModel.battleScores.participant2,
            outcome: viewModel.outcome,
            categories: Array(viewModel.categories.sorted {
                abs(($0.participant1ReferenceScore ?? 0) - ($0.participant2ReferenceScore ?? 0))
                    > abs(($1.participant1ReferenceScore ?? 0) - ($1.participant2ReferenceScore ?? 0))
            }.prefix(3)),
            dateText: Date.now.formatted(date: .abbreviated, time: .omitted)
        )
        .frame(width: 1080, height: 1350)
        .preferredColorScheme(.dark)

        let renderer = ImageRenderer(content: content)
        renderer.scale = 1
        guard let image = renderer.uiImage else { return }
        shareItems = [AIscendShareLinks.caption("AIscend Mog Battle: \(viewModel.winnerTitle). Run yours and find out who mogs."), image]
        showsShareSheet = true
        AIscendHaptics.softImpact()
    }

    private func toggle(_ id: String, in set: inout Set<String>) {
        withOptionalAnimation {
            if set.contains(id) { set.remove(id) }
            else { set.insert(id) }
        }
    }

    private func battleAgain() {
        AIscendHaptics.mediumImpact()
        onBattleAgain()
    }

    private func withOptionalAnimation(_ update: () -> Void) {
        if reduceMotion { update() }
        else { withAnimation(.easeInOut(duration: 0.24), update) }
    }
}

private struct MogBattleCompactHeader: View {
    let onBack: () -> Void
    let onShare: () -> Void

    var body: some View {
        ZStack {
            Text("Mog Battle")
                .font(.headline)
                .foregroundStyle(AIscendTheme.Colors.textPrimary)

            HStack {
                headerButton(symbol: "chevron.left", label: "Back", action: onBack)
                Spacer(minLength: 0)
                headerButton(symbol: "square.and.arrow.up", label: "Share Result", action: onShare)
            }
        }
        .frame(minHeight: 48)
    }

    private func headerButton(symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .frame(width: 44, height: 44)
                .background(Circle().fill(AIscendTheme.Colors.surfaceGlass))
                .overlay(Circle().stroke(AIscendTheme.Colors.borderSubtle))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

private struct BattleWinnerHero: View {
    @ObservedObject var viewModel: MogBattleResultViewModel
    let participant1Image: UIImage?
    let participant2Image: UIImage?
    let revealed: Bool
    let reduceMotion: Bool
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(spacing: AIscendTheme.Spacing.mediumLarge) {
            VStack(spacing: AIscendTheme.Spacing.xSmall) {
                Text("FINAL RESULT")
                    .font(.caption.weight(.bold))
                    .tracking(1.8)
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                Text(viewModel.winnerTitle)
                    .font(.title.weight(.bold))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Text(viewModel.winnerSubtitle)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            ViewThatFits(in: .vertical) {
                ZStack {
                    HStack(spacing: AIscendTheme.Spacing.small) {
                        BattlePortraitCard(
                            label: "Image 1",
                            image: participant1Image,
                            score: viewModel.battleScores.participant1,
                            isWinner: viewModel.outcome == .participant1,
                            accent: MogBattleParticipantSlot.person1.accent,
                            revealed: revealed,
                            reduceMotion: reduceMotion
                        )
                        BattlePortraitCard(
                            label: "Image 2",
                            image: participant2Image,
                            score: viewModel.battleScores.participant2,
                            isWinner: viewModel.outcome == .participant2,
                            accent: MogBattleParticipantSlot.person2.accent,
                            revealed: revealed,
                            reduceMotion: reduceMotion
                        )
                    }

                    BattleVersusIndicator(revealed: revealed, reduceMotion: reduceMotion)
                }
            }

            BattleConfidenceBadge(
                confidence: viewModel.result.confidence,
                presentation: viewModel.confidence
            )

            if viewModel.confidence.isCautionary {
                Label(viewModel.confidence.detail, systemImage: "info.circle.fill")
                    .font(.footnote)
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(AIscendTheme.Spacing.small)
                    .background(
                        RoundedRectangle(cornerRadius: AIscendTheme.Radius.small, style: .continuous)
                            .fill(AIscendTheme.Colors.accentGlow.opacity(0.06))
                    )
                    .accessibilityLabel("Confidence note. \(viewModel.confidence.detail)")
            }
        }
        .padding(dynamicTypeSize.isAccessibilitySize ? AIscendTheme.Spacing.small : AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceGlass.opacity(0.96))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(AIscendTheme.Colors.borderStrong)
        )
        .accessibilityElement(children: .contain)
    }
}

private struct BattleVersusIndicator: View {
    let revealed: Bool
    let reduceMotion: Bool

    var body: some View {
        ZStack {
            Capsule()
                .fill(AIscendTheme.Colors.accentGlow.opacity(0.28))
                .frame(width: 1, height: revealed ? 72 : 18)

            Text("VS")
                .font(.caption2.weight(.black))
                .tracking(1)
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .frame(width: 40, height: 40)
                .background(Circle().fill(AIscendTheme.Colors.appBackground))
                .overlay(Circle().stroke(AIscendTheme.Colors.accentGlow.opacity(0.55), lineWidth: 1))
                .scaleEffect(revealed ? 1 : 0.72)
        }
        .shadow(color: AIscendTheme.Colors.accentPrimary.opacity(revealed ? 0.28 : 0), radius: 12)
        .animation(reduceMotion ? nil : .spring(response: 0.55, dampingFraction: 0.78).delay(0.08), value: revealed)
        .accessibilityHidden(true)
    }
}

private struct BattlePortraitCard: View {
    let label: String
    let image: UIImage?
    let score: Double?
    let isWinner: Bool
    let accent: Color
    let revealed: Bool
    let reduceMotion: Bool

    var body: some View {
        VStack(spacing: AIscendTheme.Spacing.xSmall) {
            ZStack(alignment: .topLeading) {
                Group {
                    if let image {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                    } else {
                        ZStack {
                            AIscendTheme.Colors.surfaceMuted
                            Image(systemName: "person.crop.square.dashed")
                                .font(.largeTitle)
                                .foregroundStyle(AIscendTheme.Colors.textMuted)
                        }
                    }
                }
                .aspectRatio(ScanPhotoLayout.portraitAspectRatio, contentMode: .fit)
                .clipped()

                if isWinner {
                    Label("Winner", systemImage: "checkmark.seal.fill")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(Color.black)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(AIscendTheme.Colors.accentGlow))
                        .padding(8)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                    .stroke(isWinner ? accent.opacity(0.9) : AIscendTheme.Colors.borderStrong, lineWidth: isWinner ? 2 : 1)
            )
            .shadow(color: isWinner && revealed ? accent.opacity(0.25) : .clear, radius: reduceMotion ? 8 : 16)

            VStack(spacing: 1) {
                Text(label.uppercased())
                    .font(.caption2.weight(.bold))
                    .tracking(0.8)
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                HStack(alignment: .firstTextBaseline) {
                    Text(MogBattleValueFormatter.score(score))
                        .font(.title2.weight(.bold))
                        .monospacedDigit()
                    Text("battle score")
                        .font(.caption2)
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                }
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
            }
        }
        .scaleEffect(isWinner && revealed && !reduceMotion ? 1 : 0.985)
        .animation(reduceMotion ? nil : .spring(response: 0.55, dampingFraction: 0.8), value: revealed)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label), \(isWinner ? "winner, " : "")weighted battle score \(MogBattleValueFormatter.score(score))")
    }
}

private struct BattleConfidenceBadge: View {
    let confidence: Double?
    let presentation: MogBattleConfidencePresentation

    var body: some View {
        Label {
            Text("\(presentation.label) · \(MogBattleValueFormatter.percent(confidence))")
        } icon: {
            Image(systemName: presentation.isCautionary ? "info.circle.fill" : "checkmark.shield.fill")
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(presentation.isCautionary ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.success)
        .padding(.horizontal, AIscendTheme.Spacing.small)
        .padding(.vertical, AIscendTheme.Spacing.xSmall)
        .background(Capsule().fill(Color.white.opacity(0.06)))
        .overlay(Capsule().stroke(Color.white.opacity(0.10)))
        .accessibilityLabel("\(presentation.label), \(MogBattleValueFormatter.percent(confidence))")
        .accessibilityHint(presentation.detail)
    }
}

private struct BattleResultSection<Content: View>: View {
    let eyebrow: String
    let title: String
    let subtitle: String
    let content: Content

    init(
        eyebrow: String,
        title: String,
        subtitle: String,
        @ViewBuilder content: () -> Content
    ) {
        self.eyebrow = eyebrow
        self.title = title
        self.subtitle = subtitle
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                Text(eyebrow.uppercased())
                    .font(.caption.weight(.bold))
                    .tracking(1.4)
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                Text(title)
                    .font(.title2.weight(.bold))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            content
        }
    }
}

private struct BattleScoreComparisonRow: View {
    let comparison: BattleScoreComparison
    let revealed: Bool
    let reduceMotion: Bool
    var isSecondary = false

    var body: some View {
        VStack(spacing: AIscendTheme.Spacing.small) {
            HStack(alignment: .firstTextBaseline) {
                scoreValue(comparison.participant1, participant: 1)
                Spacer(minLength: AIscendTheme.Spacing.small)
                VStack(spacing: 2) {
                    Text(isSecondary ? "Model points" : comparison.title)
                        .font((isSecondary ? Font.caption : Font.subheadline).weight(.semibold))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    Text(isSecondary ? "Unbounded scoring value" : comparison.note ?? differenceText)
                        .font(.caption2)
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: 150)
                Spacer(minLength: AIscendTheme.Spacing.small)
                scoreValue(comparison.participant2, participant: 2)
            }

            BattleCenteredComparisonBar(
                participant1: comparison.participant1,
                participant2: comparison.participant2,
                kind: comparison.kind,
                revealed: revealed,
                reduceMotion: reduceMotion
            )
        }
        .padding(AIscendTheme.Spacing.medium)
        .opacity(isSecondary ? 0.82 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var differenceText: String {
        guard let difference = comparison.difference else { return "Unavailable" }
        if comparison.winner == .draw { return "No differentiation" }
        return "Δ \(MogBattleValueFormatter.score(difference))"
    }

    private var accessibilityText: String {
        let winner: String = switch comparison.winner {
        case .participant1: "Image 1 leads"
        case .participant2: "Image 2 leads"
        case .draw: "draw"
        case .unavailable: "comparison unavailable"
        }
        return "\(comparison.title). Image 1 \(MogBattleValueFormatter.score(comparison.participant1)). Image 2 \(MogBattleValueFormatter.score(comparison.participant2)). \(winner). \(differenceText)."
    }

    private func scoreValue(_ value: Double?, participant: Int) -> some View {
        VStack(alignment: participant == 1 ? .leading : .trailing, spacing: 2) {
            Text("Image \(participant)")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
            HStack(spacing: 4) {
                if comparison.winner.participantIndex == participant {
                    Image(systemName: "arrowtriangle.up.fill")
                        .font(.caption2)
                        .foregroundStyle(AIscendTheme.Colors.success)
                }
                BattleAnimatedNumberText(
                    value: value,
                    kind: comparison.kind,
                    revealed: revealed,
                    reduceMotion: reduceMotion
                )
                    .font(.title3.weight(.bold))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .monospacedDigit()
            }
        }
        .frame(minWidth: 74, alignment: participant == 1 ? .leading : .trailing)
    }
}

private struct BattleAnimatedNumberText: View {
    let value: Double?
    let kind: BattleScoreComparison.Kind
    let revealed: Bool
    let reduceMotion: Bool

    var body: some View {
        if let value {
            Color.clear
                .frame(width: 0, height: 0)
                .modifier(BattleNumberCountModifier(
                    value: revealed ? value : 0,
                    kind: kind
                ))
                .animation(reduceMotion ? nil : .easeOut(duration: 0.7), value: revealed)
        } else {
            Text("—")
        }
    }
}

private struct BattleNumberCountModifier: AnimatableModifier {
    var value: Double
    let kind: BattleScoreComparison.Kind

    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    func body(content: Content) -> some View {
        Text(kind == .totalPoints ? MogBattleValueFormatter.points(value) : MogBattleValueFormatter.score(value))
    }
}

private struct BattleCenteredComparisonBar: View {
    let participant1: Double?
    let participant2: Double?
    let kind: BattleScoreComparison.Kind
    let revealed: Bool
    let reduceMotion: Bool

    var body: some View {
        VStack(spacing: 4) {
            GeometryReader { proxy in
                let half = max(0, (proxy.size.width - 4) / 2)
                HStack(spacing: 4) {
                    ZStack(alignment: .trailing) {
                        Capsule().fill(Color.white.opacity(0.07))
                        segment(value: participant1, accent: MogBattleParticipantSlot.person1.accent)
                            .frame(width: revealed ? half * progress(participant1) : 0)
                    }
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.07))
                        segment(value: participant2, accent: MogBattleParticipantSlot.person2.accent)
                            .frame(width: revealed ? half * progress(participant2) : 0)
                    }
                }
            }
            .frame(height: 8)

            if kind == .totalPoints && ((participant1 ?? 0) < 0 || (participant2 ?? 0) < 0) {
                HStack {
                    if (participant1 ?? 0) < 0 { Label("negative", systemImage: "minus.circle").frame(maxWidth: .infinity, alignment: .leading) }
                    Spacer(minLength: 0)
                    if (participant2 ?? 0) < 0 { Label("negative", systemImage: "minus.circle").frame(maxWidth: .infinity, alignment: .trailing) }
                }
                .font(.caption2)
                .foregroundStyle(AIscendTheme.Colors.warning)
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.65), value: revealed)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func segment(value: Double?, accent: Color) -> some View {
        if (value ?? 0) < 0 {
            Capsule()
                .fill(AIscendTheme.Colors.warning.opacity(0.08))
                .overlay(Capsule().stroke(AIscendTheme.Colors.warning, style: StrokeStyle(lineWidth: 1.5, dash: [3, 2])))
        } else {
            Capsule().fill(accent)
        }
    }

    private func progress(_ value: Double?) -> Double {
        guard let value else { return 0 }
        if kind == .standardScore { return min(max(value / 100, 0), 1) }
        let maximum = max(max(abs(participant1 ?? 0), abs(participant2 ?? 0)), 1)
        return min(abs(value) / maximum, 1)
    }
}

private struct BattleCategoryCard: View {
    let category: BattleCategorySummary
    let isExpanded: Bool
    let reduceMotion: Bool
    let onToggle: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Button(action: onToggle) {
                VStack(spacing: AIscendTheme.Spacing.medium) {
                    HStack(alignment: .center, spacing: AIscendTheme.Spacing.small) {
                        Image(systemName: categorySymbol)
                            .font(.body.weight(.semibold))
                            .foregroundStyle(categoryAccent)
                            .frame(width: 38, height: 38)
                            .background(Circle().fill(categoryAccent.opacity(0.10)))

                        VStack(alignment: .leading, spacing: 4) {
                            Text(category.title)
                                .font(.headline)
                                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                            Text(summaryText)
                                .font(.caption)
                                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.down")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(AIscendTheme.Colors.textMuted)
                            .rotationEffect(.degrees(isExpanded ? 180 : 0))
                    }

                    HStack(spacing: AIscendTheme.Spacing.small) {
                        BattleWinnerPill(winner: category.winner)
                        Text(marginText)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        Spacer(minLength: 0)
                        Text(isExpanded ? "Hide metrics" : "View metrics")
                            .font(.caption)
                            .foregroundStyle(AIscendTheme.Colors.textMuted)
                    }

                    HStack {
                        total(
                            category.participant1ReferenceScore,
                            wins: category.participant1MetricWins,
                            label: "Image 1",
                            alignment: .leading
                        )
                        Spacer(minLength: AIscendTheme.Spacing.medium)
                        total(
                            category.participant2ReferenceScore,
                            wins: category.participant2MetricWins,
                            label: "Image 2",
                            alignment: .trailing
                        )
                    }
                    BattleCenteredComparisonBar(
                        participant1: category.participant1ReferenceScore,
                        participant2: category.participant2ReferenceScore,
                        kind: .standardScore,
                        revealed: true,
                        reduceMotion: reduceMotion
                    )
                }
                .contentShape(Rectangle())
                .padding(AIscendTheme.Spacing.mediumLarge)
            }
            .buttonStyle(.plain)
            .frame(minHeight: 48)
            .accessibilityLabel(categoryAccessibilityLabel)
            .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")

            if isExpanded {
                Divider().overlay(AIscendTheme.Colors.divider)
                if category.metrics.isEmpty {
                    Text("No supported metrics were available for this category.")
                        .font(.subheadline)
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(AIscendTheme.Spacing.mediumLarge)
                } else {
                    LazyVStack(spacing: AIscendTheme.Spacing.small) {
                        ForEach(category.metrics) { metric in
                            BattleMetricRow(comparison: metric)
                        }
                    }
                    .padding(AIscendTheme.Spacing.small)
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
        }
        .background(RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous).fill(AIscendTheme.Colors.surfaceGlass))
        .overlay(RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous).stroke(AIscendTheme.Colors.borderSubtle))
        .clipShape(RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous))
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.24), value: isExpanded)
    }

    private var summaryText: String {
        if !category.hasParticipant1Data && !category.hasParticipant2Data { return "No supported metrics" }
        return "\(category.scoredMetricCount) scored metrics · equal area weight"
    }

    private var marginText: String {
        guard let first = category.participant1ReferenceScore,
              let second = category.participant2ReferenceScore else { return "Margin unavailable" }
        let margin = abs(first - second)
        return category.winner == .draw ? "Within tie range" : "\(MogBattleValueFormatter.score(margin)) fit margin"
    }

    private var categorySymbol: String {
        switch category.key.mogBattleNormalizedKey {
        case "eyes": "eye.fill"
        case "face": "person.crop.square.fill"
        case "midface": "nose"
        case "jaw_area", "jaw": "angle"
        case "lips": "mouth.fill"
        default: "square.grid.2x2.fill"
        }
    }

    private var categoryAccent: Color {
        switch category.key.mogBattleNormalizedKey {
        case "eyes": AIscendTheme.Colors.accentGlow
        case "face": AIscendTheme.Colors.success
        case "midface": AIscendTheme.Colors.accentPrimary
        case "jaw_area", "jaw": AIscendTheme.Colors.warning
        case "lips": MogBattleParticipantSlot.person2.accent
        default: AIscendTheme.Colors.textSecondary
        }
    }

    private var categoryAccessibilityLabel: String {
        "\(category.title). Image 1 reference fit \(MogBattleValueFormatter.score(category.participant1ReferenceScore)) and \(category.participant1MetricWins) metric wins. Image 2 reference fit \(MogBattleValueFormatter.score(category.participant2ReferenceScore)) and \(category.participant2MetricWins) metric wins."
    }

    private func total(_ value: Double?, wins: Int, label: String, alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 2) {
            Text(label).font(.caption2).foregroundStyle(AIscendTheme.Colors.textMuted)
            Text(MogBattleValueFormatter.score(value))
                .font(.title3.weight(.bold))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .monospacedDigit()
            Text("reference fit")
                .font(.caption2)
                .foregroundStyle(AIscendTheme.Colors.textMuted)
            Text("\(wins) metric \(wins == 1 ? "win" : "wins")")
                .font(.caption2.weight(.medium))
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
        }
    }
}

private struct BattleWinnerPill: View {
    let winner: BattleComparisonWinner

    var body: some View {
        Text(text)
            .font(.caption2.weight(.bold))
            .foregroundStyle(color)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(Capsule().fill(color.opacity(0.12)))
            .overlay(Capsule().stroke(color.opacity(0.25)))
    }

    private var text: String {
        switch winner {
        case .participant1: "IMAGE 1"
        case .participant2: "IMAGE 2"
        case .draw: "DRAW"
        case .unavailable: "N/A"
        }
    }

    private var color: Color {
        switch winner {
        case .participant1: MogBattleParticipantSlot.person1.accent
        case .participant2: MogBattleParticipantSlot.person2.accent
        case .draw: AIscendTheme.Colors.success
        case .unavailable: AIscendTheme.Colors.textMuted
        }
    }
}

private struct BattleMetricRow: View {
    let comparison: BattleMetricComparison
    @State private var showsDetails = false
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
                Text(comparison.title)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: AIscendTheme.Spacing.small)
                BattleMetricOutcomeLabel(winner: comparison.winner)
            }

            HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
                metricColumn(
                    comparison.participant1,
                    assessment: comparison.participant1Assessment,
                    label: "Image 1",
                    isWinner: comparison.winner == .participant1
                )
                Divider().overlay(AIscendTheme.Colors.divider)
                metricColumn(
                    comparison.participant2,
                    assessment: comparison.participant2Assessment,
                    label: "Image 2",
                    isWinner: comparison.winner == .participant2
                )
            }

            if hasDetails {
                Button {
                    if systemReduceMotion { showsDetails.toggle() }
                    else { withAnimation(.easeInOut(duration: 0.2)) { showsDetails.toggle() } }
                } label: {
                    Label(showsDetails ? "Hide measurement details" : "Show measurement details", systemImage: "chevron.down")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                        .frame(minHeight: 44)
                }
                .buttonStyle(.plain)

                if showsDetails {
                    BattlePairedDetailsView(
                        participant1: comparison.participant1?.details,
                        participant2: comparison.participant2?.details
                    )
                }
            }
        }
        .padding(AIscendTheme.Spacing.medium)
        .background(RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous).fill(Color.white.opacity(0.035)))
        .overlay(RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous).stroke(Color.white.opacity(0.06)))
        .accessibilityElement(children: .contain)
    }

    private var hasDetails: Bool {
        comparison.participant1?.details?.hasDisplayContent == true || comparison.participant2?.details?.hasDisplayContent == true
    }

    private func metricColumn(
        _ metric: BattleMetric?,
        assessment: MogBattleMetricAssessment?,
        label: String,
        isWinner: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 4) {
                Text(label).font(.caption2.weight(.bold))
                if isWinner { Image(systemName: "checkmark.seal.fill").font(.caption2) }
            }
            .foregroundStyle(isWinner ? AIscendTheme.Colors.success : AIscendTheme.Colors.textMuted)

            if let metric, metric.supported {
                Text(MogBattleValueFormatter.score(assessment?.fitScore))
                    .font(.title3.weight(.bold))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .monospacedDigit()
                Text("reference fit")
                    .font(.caption2)
                    .foregroundStyle(AIscendTheme.Colors.textMuted)

                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.07))
                        Capsule()
                            .fill(isWinner ? AIscendTheme.Colors.success : AIscendTheme.Colors.accentPrimary)
                            .frame(
                                width: proxy.size.width * min(max((assessment?.fitScore ?? 0) / 100, 0), 1)
                            )
                    }
                }
                .frame(height: 6)
                .accessibilityHidden(true)

                Text("Measured \(MogBattleValueFormatter.rawValue(metric.value, unit: metric.unit))")
                    .font(.caption)
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                    .monospacedDigit()

                if let assessment {
                    Text(assessment.referenceLabel)
                        .font(.caption2)
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(assessment.method.label)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                }

                Text("\(MogBattleTierConfiguration.label(for: metric.tier)) · \(MogBattleValueFormatter.points(metric.points)) rubric pts")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Color.white.opacity(0.055)))
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("Unavailable")
                    .font(.subheadline)
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
            }
        }
        .foregroundStyle(AIscendTheme.Colors.textPrimary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

private struct BattleMetricOutcomeLabel: View {
    let winner: BattleComparisonWinner

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: winner == .draw ? "equal" : winner == .unavailable ? "minus" : "checkmark")
            Text(text)
        }
        .font(.caption2.weight(.bold))
        .foregroundStyle(AIscendTheme.Colors.textSecondary)
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .background(Capsule().fill(Color.white.opacity(0.05)))
    }

    private var text: String {
        switch winner {
        case .participant1: "Image 1"
        case .participant2: "Image 2"
        case .draw: "Draw"
        case .unavailable: "N/A"
        }
    }
}

private struct BattleSymmetryCard: View {
    let comparison: BattleSymmetryComparison
    let isExpanded: Bool
    let reduceMotion: Bool
    let onToggle: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Button(action: onToggle) {
                HStack(spacing: AIscendTheme.Spacing.small) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(comparison.title).font(.headline)
                        Text("Image 1 \(MogBattleValueFormatter.score(comparison.participant1Score))  ·  Image 2 \(MogBattleValueFormatter.score(comparison.participant2Score))")
                            .font(.caption)
                            .foregroundStyle(AIscendTheme.Colors.textSecondary)
                            .monospacedDigit()
                    }
                    Spacer(minLength: 0)
                    BattleWinnerPill(winner: comparison.winner)
                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                        .rotationEffect(.degrees(isExpanded ? 180 : 0))
                }
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .padding(AIscendTheme.Spacing.mediumLarge)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .frame(minHeight: 48)
            .accessibilityLabel(accessibilityText)
            .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")

            if isExpanded {
                Divider().overlay(AIscendTheme.Colors.divider)
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                    Text("The backend score decides this comparison. For raw geometric errors below, lower generally means more symmetric.")
                        .font(.caption)
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    BattlePairedDetailsView(
                        participant1: .object(comparison.participant1Details),
                        participant2: .object(comparison.participant2Details)
                    )
                }
                .padding(AIscendTheme.Spacing.mediumLarge)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .background(RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous).fill(AIscendTheme.Colors.surfaceGlass))
        .overlay(RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous).stroke(AIscendTheme.Colors.borderSubtle))
        .clipShape(RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous))
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.24), value: isExpanded)
    }

    private var accessibilityText: String {
        "\(comparison.title). Image 1 score \(MogBattleValueFormatter.score(comparison.participant1Score)). Image 2 score \(MogBattleValueFormatter.score(comparison.participant2Score)). Difference \(MogBattleValueFormatter.score(comparison.difference))."
    }
}

private struct BattlePairedDetailsView: View {
    let participant1: MogBattleJSONValue?
    let participant2: MogBattleJSONValue?

    var body: some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
            details(title: "Image 1", value: participant1)
            details(title: "Image 2", value: participant2)
        }
    }

    private func details(title: String, value: MogBattleJSONValue?) -> some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
            Text(title)
                .font(.caption.weight(.bold))
                .foregroundStyle(AIscendTheme.Colors.accentGlow)
            if let value, value.hasDisplayContent {
                BattleJSONDetailsView(value: value)
            } else {
                Text("No extra detail")
                    .font(.caption)
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct BattleJSONDetailsView: View {
    let value: MogBattleJSONValue

    var body: some View {
        switch value {
        case .object(let object):
            VStack(alignment: .leading, spacing: 7) {
                ForEach(object.keys.sorted(), id: \.self) { key in
                    if let child = object[key], child.hasDisplayContent {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(MogBattleDisplayName.title(for: key))
                                .font(.caption2)
                                .foregroundStyle(AIscendTheme.Colors.textMuted)
                            if child.isCollection {
                                BattleJSONDetailsView(value: child)
                                    .padding(.leading, AIscendTheme.Spacing.xSmall)
                            } else if let display = MogBattleValueFormatter.technical(child) {
                                Text(display)
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                                    .monospacedDigit()
                            }
                        }
                    }
                }
            }
        case .array(let array):
            VStack(alignment: .leading, spacing: 5) {
                ForEach(Array(array.enumerated()), id: \.offset) { index, child in
                    if child.isCollection {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Value \(index + 1)").font(.caption2).foregroundStyle(AIscendTheme.Colors.textMuted)
                            BattleJSONDetailsView(value: child).padding(.leading, AIscendTheme.Spacing.xSmall)
                        }
                    } else if let display = MogBattleValueFormatter.technical(child) {
                        Text(display).font(.caption).foregroundStyle(AIscendTheme.Colors.textPrimary)
                    }
                }
            }
        default:
            if let display = MogBattleValueFormatter.technical(value) {
                Text(display).font(.caption).foregroundStyle(AIscendTheme.Colors.textPrimary)
            }
        }
    }
}

private struct BattleInsightCard: View {
    let insight: BattleInsight

    var body: some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
            Image(systemName: insight.symbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(insight.isWarning ? AIscendTheme.Colors.warning : AIscendTheme.Colors.accentGlow)
                .frame(width: 28)
            Text(insight.text)
                .font(.subheadline)
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                .fill((insight.isWarning ? AIscendTheme.Colors.warning : AIscendTheme.Colors.accentPrimary).opacity(0.08))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                .stroke((insight.isWarning ? AIscendTheme.Colors.warning : AIscendTheme.Colors.accentGlow).opacity(0.18))
        )
    }
}

private struct BattleNoticeCard: View {
    let symbol: String
    let title: String
    let message: String

    var body: some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
            Image(systemName: symbol).foregroundStyle(AIscendTheme.Colors.warning)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(message).font(.subheadline).foregroundStyle(AIscendTheme.Colors.textSecondary)
            }
        }
        .foregroundStyle(AIscendTheme.Colors.textPrimary)
        .padding(AIscendTheme.Spacing.medium)
        .background(RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium).fill(AIscendTheme.Colors.warning.opacity(0.08)))
        .overlay(RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium).stroke(AIscendTheme.Colors.warning.opacity(0.2)))
    }
}

private struct MogBattleResultStateCard: View {
    let title: String
    let message: String
    let symbol: String
    let showsProgress: Bool

    var body: some View {
        DashboardGlassCard(tone: .hero) {
            VStack(spacing: AIscendTheme.Spacing.medium) {
                if showsProgress {
                    SwiftUI.ProgressView().tint(AIscendTheme.Colors.accentGlow)
                } else {
                    Image(systemName: symbol)
                        .font(.largeTitle)
                        .foregroundStyle(AIscendTheme.Colors.warning)
                }
                Text(title).font(.title2.weight(.bold)).foregroundStyle(AIscendTheme.Colors.textPrimary)
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
        }
    }
}

private struct BattleParticipantTechnicalView: View {
    let title: String
    let participant: BattleParticipant

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            Text(title).font(.headline).foregroundStyle(AIscendTheme.Colors.textPrimary)
            if let gender = participant.genderProfile, !gender.isEmpty {
                technicalRow(label: "Gender Profile", value: MogBattleDisplayName.title(for: gender))
            }
            technicalRow(label: "Overall", value: MogBattleValueFormatter.score(participant.scores.overall))
            technicalRow(label: "Total Points", value: MogBattleValueFormatter.points(participant.scores.totalPoints))
            technicalRow(label: "Metric Groups", value: "\(participant.metricGroups.count)")
            technicalRow(label: "Symmetry Components", value: "\(participant.symmetryBreakdown.count)")

            ForEach(participant.metricGroups.keys.sorted(), id: \.self) { groupKey in
                if let metrics = participant.metricGroups[groupKey] {
                    Text("\(MogBattleDisplayName.title(for: groupKey)) · \(metrics.count) metrics")
                        .font(.caption)
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                }
            }
        }
        .padding(AIscendTheme.Spacing.medium)
        .background(RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium).fill(Color.white.opacity(0.035)))
    }

    private func technicalRow(label: String, value: String) -> some View {
        HStack {
            Text(label).font(.caption).foregroundStyle(AIscendTheme.Colors.textMuted)
            Spacer(minLength: 0)
            Text(value).font(.caption.weight(.semibold)).foregroundStyle(AIscendTheme.Colors.textPrimary).monospacedDigit()
        }
    }
}

private struct BattleShareCard: View {
    let winnerTitle: String
    let winnerSubtitle: String
    let confidenceLabel: String
    let confidencePercent: String
    let participant1Image: UIImage?
    let participant2Image: UIImage?
    let participant1Score: Double?
    let participant2Score: Double?
    let outcome: MogBattleOutcome
    let categories: [BattleCategorySummary]
    let dateText: String

    var body: some View {
        ZStack {
            AIscendTheme.Colors.appBackground
            Circle()
                .fill(AIscendTheme.Colors.accentPrimary.opacity(0.16))
                .frame(width: 620, height: 620)
                .blur(radius: 100)
                .offset(x: 420, y: -540)

            VStack(spacing: 30) {
                HStack {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("AISCEND")
                            .font(.system(size: 30, weight: .black))
                            .tracking(6)
                        Text("MOG BATTLE // RESULT")
                            .font(.system(size: 22, weight: .bold))
                            .tracking(2)
                            .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    }
                    Spacer()
                    Text(dateText.uppercased())
                        .font(.system(size: 19, weight: .semibold))
                        .tracking(1.2)
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                }

                ZStack {
                    HStack(spacing: 24) {
                        sharePortrait(image: participant1Image, label: "IMAGE 1", score: participant1Score, winner: outcome == .participant1)
                        sharePortrait(image: participant2Image, label: "IMAGE 2", score: participant2Score, winner: outcome == .participant2)
                    }
                    Text("VS")
                        .font(.system(size: 20, weight: .black))
                        .frame(width: 70, height: 70)
                        .background(Circle().fill(AIscendTheme.Colors.appBackground))
                        .overlay(Circle().stroke(AIscendTheme.Colors.accentGlow.opacity(0.7), lineWidth: 2))
                }

                VStack(spacing: 9) {
                    Label("BATTLE WINNER", systemImage: "checkmark.seal.fill")
                        .font(.system(size: 18, weight: .bold))
                        .tracking(1.5)
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    Text(winnerTitle)
                        .font(.system(size: 48, weight: .bold))
                        .multilineTextAlignment(.center)
                    Text(winnerSubtitle)
                        .font(.system(size: 23, weight: .medium))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                }

                VStack(spacing: 0) {
                    ForEach(categories) { category in
                        HStack(spacing: 18) {
                            Text(category.title)
                                .font(.system(size: 22, weight: .semibold))
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Text(MogBattleValueFormatter.score(category.participant1ReferenceScore))
                                .font(.system(size: 22, weight: .bold, design: .rounded))
                                .monospacedDigit()
                            Rectangle()
                                .fill(AIscendTheme.Colors.borderStrong)
                                .frame(width: 1, height: 22)
                            Text(MogBattleValueFormatter.score(category.participant2ReferenceScore))
                                .font(.system(size: 22, weight: .bold, design: .rounded))
                                .monospacedDigit()
                            Text(categoryMargin(category))
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                                .frame(width: 120, alignment: .trailing)
                        }
                        .padding(.horizontal, 24)
                        .padding(.vertical, 17)

                        if category.id != categories.last?.id {
                            Divider().overlay(AIscendTheme.Colors.divider)
                        }
                    }
                }
                .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color.white.opacity(0.045)))
                .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Color.white.opacity(0.08)))

                HStack {
                    Label("\(confidenceLabel) · \(confidencePercent)", systemImage: "checkmark.shield.fill")
                    Spacer()
                    Text("SCORE MARGIN  \(scoreMargin)")
                }
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.textSecondary)

                Spacer(minLength: 0)

                HStack {
                    Text("Reference-centered comparison")
                    Spacer()
                    Text("Scores are context, not personal worth")
                }
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
            }
            .foregroundStyle(AIscendTheme.Colors.textPrimary)
            .padding(64)
        }
    }

    private var scoreMargin: String {
        guard let participant1Score, let participant2Score else { return "—" }
        return MogBattleValueFormatter.score(abs(participant1Score - participant2Score))
    }

    private func categoryMargin(_ category: BattleCategorySummary) -> String {
        guard let first = category.participant1ReferenceScore,
              let second = category.participant2ReferenceScore else { return "N/A" }
        return category.winner == .draw
            ? "DRAW"
            : "Δ \(MogBattleValueFormatter.score(abs(first - second)))"
    }

    private func sharePortrait(image: UIImage?, label: String, score: Double?, winner: Bool) -> some View {
        VStack(spacing: 14) {
            ZStack(alignment: .topLeading) {
                Group {
                    if let image {
                        Image(uiImage: image).resizable().scaledToFill()
                    } else {
                        ZStack {
                            AIscendTheme.Colors.surfaceMuted
                            Image(systemName: "person.crop.square.dashed")
                                .font(.system(size: 64, weight: .medium))
                                .foregroundStyle(AIscendTheme.Colors.textMuted)
                        }
                    }
                }
                .frame(width: 444, height: 440)
                .clipped()

                if winner {
                    Label("WINNER", systemImage: "checkmark.seal.fill")
                        .font(.system(size: 16, weight: .black))
                        .foregroundStyle(Color.black)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(Capsule().fill(AIscendTheme.Colors.accentGlow))
                        .padding(18)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 30, style: .continuous).stroke(winner ? AIscendTheme.Colors.accentGlow.opacity(0.9) : Color.white.opacity(0.14), lineWidth: winner ? 3 : 2))

            HStack(alignment: .firstTextBaseline) {
                Text(label).font(.system(size: 19, weight: .bold)).foregroundStyle(AIscendTheme.Colors.textMuted)
                Spacer()
                Text(MogBattleValueFormatter.score(score))
                    .font(.system(size: 42, weight: .bold, design: .rounded))
                    .monospacedDigit()
            }
        }
        .frame(width: 444)
    }
}

private extension MogBattleJSONValue {
    var hasDisplayContent: Bool {
        switch self {
        case .null: false
        case .string(let value): !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .object(let object): object.values.contains(where: \.hasDisplayContent)
        case .array(let array): array.contains(where: \.hasDisplayContent)
        case .number, .bool: true
        }
    }

    var isCollection: Bool {
        switch self {
        case .object, .array: true
        default: false
        }
    }
}

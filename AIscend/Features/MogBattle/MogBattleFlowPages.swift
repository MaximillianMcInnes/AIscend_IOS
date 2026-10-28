//
//  MogBattleFlowPages.swift
//  AIscend
//

import SwiftUI
import UIKit

struct MogBattleFullScreenTopBar: View {
    let eyebrow: String
    let title: String
    let trailingSymbol: String
    let onBack: (() -> Void)?
    let onClose: () -> Void

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            if let onBack {
                Button(action: onBack) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .frame(width: 42, height: 42)
                        .background(Circle().fill(AIscendTheme.Colors.surfaceGlass))
                        .overlay(Circle().stroke(AIscendTheme.Colors.borderStrong, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Previous step")
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(eyebrow)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                Text(title)
                    .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)
            }

            Spacer(minLength: 0)

            Image(systemName: trailingSymbol)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.accentGlow)
                .accessibilityHidden(true)

            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .frame(width: 42, height: 42)
                    .background(Circle().fill(AIscendTheme.Colors.surfaceGlass))
                    .overlay(Circle().stroke(AIscendTheme.Colors.borderStrong, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close Mog Battle")
        }
    }
}

struct MogBattleAnalysisLoadingPage: View {
    let stage: MogBattleRunStage
    let person1: MogBattleImageSelection
    let person2: MogBattleImageSelection
    let reduceMotion: Bool
    var onCancel: (() -> Void)? = nil

    @State private var pulse = false
    @State private var orbit = false
    @State private var battleStartedAt = Date()

    private var progress: Double {
        switch stage {
        case .preparing:
            0.12
        case .uploading:
            0.34
        case .comparing:
            0.68
        case .revealing:
            0.92
        }
    }

    var body: some View {
        ZStack {
            AIscendBackdrop()
            DashboardAmbientLayer()

            GeometryReader { geometry in
                let horizontalPadding = geometry.size.width < 390
                    ? AIscendTheme.Spacing.medium
                    : AIscendTheme.Spacing.large
                let contentWidth = min(560, max(0, geometry.size.width - (horizontalPadding * 2)))
                let graphicWidth = min(360, contentWidth)
                let minimumHeight = max(0, geometry.size.height - geometry.safeAreaInsets.top - geometry.safeAreaInsets.bottom)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: AIscendTheme.Spacing.large) {
                        coreGraphic
                            .frame(width: graphicWidth)

                        VStack(spacing: AIscendTheme.Spacing.small) {
                            HStack(spacing: AIscendTheme.Spacing.xSmall) {
                                Image(systemName: "bolt.horizontal.fill")
                                    .font(.system(size: 14, weight: .bold))
                                Text("Battle engine")
                                    .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.accentGlow)
                            }

                            Text(stage.battleLoadingTitle)
                                .font(.system(size: 31, weight: .bold, design: .rounded))
                                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                                .multilineTextAlignment(.center)

                            Text(stage.battleLoadingDetail)
                                .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        progressPanel

                        Label("You can switch apps and return to this progress screen", systemImage: "lock.shield.fill")
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                            .multilineTextAlignment(.center)

                        if let onCancel {
                            Button(action: onCancel) {
                                Label("Cancel battle", systemImage: "xmark.circle.fill")
                                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, AIscendTheme.Spacing.medium)
                                    .background(Capsule().fill(AIscendTheme.Colors.surfaceGlass.opacity(0.72)))
                                    .overlay(Capsule().stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("mog-battle-cancel-button")
                        }
                    }
                    .frame(width: contentWidth)
                    .frame(minHeight: minimumHeight, alignment: .center)
                    .padding(.horizontal, horizontalPadding)
                    .padding(.vertical, AIscendTheme.Spacing.xLarge)
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .onAppear {
            battleStartedAt = Date()
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.8).repeatForever(autoreverses: true)) {
                pulse = true
            }
            withAnimation(.linear(duration: 3.2).repeatForever(autoreverses: false)) {
                orbit = true
            }
        }
        .onChange(of: stage) { _, _ in
            battleStartedAt = Date()
        }
        // `.contain` (not `.combine`) so VoiceOver can still reach the cancel button.
        .accessibilityElement(children: .contain)
        .accessibilityLabel(stage.battleLoadingTitle)
        .accessibilityIdentifier("mog-battle-loading-page")
    }

    private var coreGraphic: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            AIscendTheme.Colors.surfaceHighlight.opacity(0.92),
                            AIscendTheme.Colors.surfaceGlass.opacity(0.72),
                            AIscendTheme.Colors.accentDeep.opacity(0.24)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 30, style: .continuous)
                        .stroke(
                            LinearGradient(
                                colors: [
                                    AIscendTheme.Colors.borderStrong,
                                    AIscendTheme.Colors.accentGlow.opacity(0.42),
                                    AIscendTheme.Colors.borderSubtle
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1
                        )
                )

            VStack(spacing: AIscendTheme.Spacing.medium) {
                ZStack {
                    Circle()
                        .fill(AIscendTheme.Colors.accentPrimary.opacity(0.12))
                        .frame(width: 174, height: 174)
                        .scaleEffect(pulse ? 1.05 : 0.94)

                    Circle()
                        .stroke(AIscendTheme.Colors.accentGlow.opacity(0.20), lineWidth: 16)
                        .frame(width: 168, height: 168)
                        .scaleEffect(pulse ? 1.14 : 0.90)
                        .opacity(pulse ? 0.20 : 0.72)

                    Circle()
                        .trim(from: 0.06, to: max(0.18, progress))
                        .stroke(
                            LinearGradient(
                                colors: [AIscendTheme.Colors.accentGlow, AIscendTheme.Colors.accentCyan, AIscendTheme.Colors.accentMint],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            style: StrokeStyle(lineWidth: 10, lineCap: .round)
                        )
                        .frame(width: 144, height: 144)
                        .rotationEffect(.degrees(orbit ? 360 : 0))

                    HStack(spacing: -14) {
                        faceThumbnail(person1.image, accent: MogBattleParticipantSlot.person1.accent)

                        Text("VS")
                            .font(.system(size: 18, weight: .black, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            .frame(width: 44, height: 44)
                            .background(Circle().fill(AIscendTheme.Colors.elevatedSurface))
                            .overlay(Circle().stroke(AIscendTheme.Colors.accentGlow.opacity(0.38), lineWidth: 1))
                            .zIndex(2)

                        faceThumbnail(person2.image, accent: MogBattleParticipantSlot.person2.accent)
                    }
                }

                HStack(spacing: AIscendTheme.Spacing.small) {
                    signalPill(title: "P1", value: "locked", symbol: "checkmark.seal.fill", tint: AIscendTheme.Colors.accentGlow)
                    signalPill(title: "P2", value: "locked", symbol: "checkmark.seal.fill", tint: AIscendTheme.Colors.accentCyan)
                    signalPill(title: "Model", value: "active", symbol: "waveform.path.ecg", tint: AIscendTheme.Colors.accentAmber)
                }
            }
            .padding(AIscendTheme.Spacing.large)
        }
        .fixedSize(horizontal: false, vertical: true)
        .shadow(color: AIscendTheme.Colors.accentPrimary.opacity(0.16), radius: 18, y: 12)
    }

    private func faceThumbnail(_ image: UIImage, accent: Color) -> some View {
        Image(uiImage: image)
            .resizable()
            .scaledToFill()
            .frame(width: 78, height: 104)
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(accent.opacity(0.72), lineWidth: 2))
    }

    private func signalPill(title: String, value: String, symbol: String, tint: Color) -> some View {
        VStack(spacing: 4) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(tint)
            Text(title)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
            Text(value)
                .font(.system(size: 9, weight: .semibold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 9)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.045)))
    }

    private var progressPanel: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                    Text("Facial comparison")
                        .aiscendTextStyle(.cardTitle)
                    Text("Stage \((MogBattleRunStage.allCases.firstIndex(of: stage) ?? 0) + 1) of \(MogBattleRunStage.allCases.count)")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                }
                Spacer(minLength: AIscendTheme.Spacing.small)
                TimelineView(.periodic(from: battleStartedAt, by: 1)) { context in
                    Text(MogBattleAnalysisTiming.etaLabel(
                        stage: stage,
                        elapsed: context.date.timeIntervalSince(battleStartedAt)
                    ))
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    .monospacedDigit()
                    .accessibilityLabel("Estimated time remaining, \(MogBattleAnalysisTiming.etaLabel(stage: stage, elapsed: context.date.timeIntervalSince(battleStartedAt)))")
                }
            }

            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(AIscendTheme.Colors.surfaceMuted.opacity(0.82))
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [AIscendTheme.Colors.accentGlow, AIscendTheme.Colors.accentCyan, AIscendTheme.Colors.accentMint],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(16, proxy.size.width * progress))
                }
            }
            .frame(height: 10)

            VStack(spacing: AIscendTheme.Spacing.xSmall) {
                ForEach(MogBattleRunStage.allCases, id: \.self) { rowStage in
                    loadingRow(rowStage)
                }
            }
        }
        .padding(AIscendTheme.Spacing.large)
        .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(AIscendTheme.Colors.surfaceGlass.opacity(0.86)))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1))
    }

    private func loadingRow(_ rowStage: MogBattleRunStage) -> some View {
        let currentIndex = MogBattleRunStage.allCases.firstIndex(of: stage) ?? 0
        let rowIndex = MogBattleRunStage.allCases.firstIndex(of: rowStage) ?? 0
        let isComplete = rowIndex < currentIndex
        let isActive = rowIndex == currentIndex
        let tint = isComplete ? AIscendTheme.Colors.success : (isActive ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.textMuted)

        return HStack(spacing: AIscendTheme.Spacing.small) {
            Image(systemName: isComplete ? "checkmark" : (isActive ? "bolt.fill" : "circle"))
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 30, height: 30)
                .background(Circle().fill(tint.opacity(0.14)))

            Text(rowStage.battleQueueTitle)
                .aiscendTextStyle(.secondaryBody, color: isActive || isComplete ? AIscendTheme.Colors.textPrimary : AIscendTheme.Colors.textMuted)

            Spacer(minLength: 0)

            if isActive {
                SwiftUI.ProgressView().controlSize(.small).tint(tint)
            } else if isComplete {
                Text("Done").aiscendTextStyle(.caption, color: tint)
            }
        }
        .padding(.horizontal, AIscendTheme.Spacing.small)
        .padding(.vertical, 9)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(isActive ? tint.opacity(0.08) : Color.white.opacity(0.025)))
    }
}

enum MogBattleAnalysisTiming {
    static func etaLabel(stage: MogBattleRunStage, elapsed: TimeInterval) -> String {
        let baseline: TimeInterval
        switch stage {
        case .preparing:
            baseline = 55
        case .uploading:
            baseline = 45
        case .comparing:
            baseline = 30
        case .revealing:
            return "Almost ready"
        }

        let remaining = max(8, Int((baseline - min(elapsed, baseline * 0.72)).rounded()))
        return remaining >= 60 ? "About 1 min" : "~\(remaining)s left"
    }
}

private struct MogBattleLegacyResultsPage: View {
    let submission: MogBattleScanSubmission
    let person1: MogBattleImageSelection
    let person2: MogBattleImageSelection
    let reduceMotion: Bool
    let onRematch: () -> Void
    let onNewBattle: () -> Void
    let onDone: () -> Void

    @State private var revealed = false

    private var result: MogBattleResult { submission.result }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                AIscendBackdrop()
                DashboardAmbientLayer()

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                        MogBattleFullScreenTopBar(
                            eyebrow: "Mog Battle",
                            title: "Head-to-head results",
                            trailingSymbol: "crown.fill",
                            onBack: nil,
                            onClose: onDone
                        )
                        .padding(.top, geometry.safeAreaInsets.top + AIscendTheme.Spacing.small)

                        winnerHero
                        contenderComparison
                        scoreComparison

                        if !metricComparisons.isEmpty {
                            metricBreakdown
                        }

                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: AIscendTheme.Spacing.small) {
                                actionButtons
                            }
                            VStack(spacing: AIscendTheme.Spacing.small) {
                                actionButtons
                            }
                        }
                    }
                    .frame(maxWidth: 680)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                    .padding(.bottom, max(geometry.safeAreaInsets.bottom, AIscendTheme.Spacing.large) + AIscendTheme.Spacing.xLarge)
                    .opacity(revealed || reduceMotion ? 1 : 0)
                    .offset(y: revealed || reduceMotion ? 0 : 14)
                }
            }
        }
        .onAppear {
            if reduceMotion {
                revealed = true
            } else {
                withAnimation(.spring(response: 0.48, dampingFraction: 0.86)) {
                    revealed = true
                }
            }
        }
        .accessibilityIdentifier("mog-battle-results-page")
    }

    private var winnerHero: some View {
        DashboardGlassCard(tone: .hero) {
            HStack(alignment: .center, spacing: AIscendTheme.Spacing.medium) {
                Image(systemName: "crown.fill")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(Color.black)
                    .frame(width: 54, height: 54)
                    .background(Circle().fill(AIscendTheme.Colors.accentGlow))
                    .shadow(color: AIscendTheme.Colors.accentGlow.opacity(0.28), radius: 18)

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                    Text(winnerTitle)
                        .aiscendTextStyle(.sectionTitle)
                    Text(resultSummary)
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)
            }
        }
    }

    private var contenderComparison: some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
            contenderCard(title: "Person 1", image: person1.image, score: score(for: .person1), isWinner: winnerSlot == .person1, accent: MogBattleParticipantSlot.person1.accent)
            contenderCard(title: "Person 2", image: person2.image, score: score(for: .person2), isWinner: winnerSlot == .person2, accent: MogBattleParticipantSlot.person2.accent)
        }
    }

    private func contenderCard(title: String, image: UIImage, score: Double?, isWinner: Bool, accent: Color) -> some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            ZStack(alignment: .bottomLeading) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()

                LinearGradient(colors: [.clear, Color.black.opacity(0.76)], startPoint: .center, endPoint: .bottom)

                HStack {
                    Text(title)
                        .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)
                    Spacer(minLength: 0)
                    if isWinner {
                        Image(systemName: "crown.fill").foregroundStyle(AIscendTheme.Colors.accentGlow)
                    }
                }
                .padding(AIscendTheme.Spacing.small)
            }
            .frame(maxWidth: .infinity)
            .aspectRatio(ScanPhotoLayout.portraitAspectRatio, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous))

            Text(score.map(MogBattleNumberFormatter.score) ?? "—")
                .font(.system(size: 30, weight: .bold, design: .rounded))
                .foregroundStyle(isWinner ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.textPrimary)
                .monospacedDigit()
        }
        .padding(AIscendTheme.Spacing.small)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous).fill(isWinner ? accent.opacity(0.13) : AIscendTheme.Colors.surfaceGlass.opacity(0.76)))
        .overlay(RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous).stroke(isWinner ? accent.opacity(0.42) : AIscendTheme.Colors.borderSubtle, lineWidth: 1))
        .accessibilityElement(children: .combine)
    }

    private var scoreComparison: some View {
        DashboardGlassCard(tone: .standard) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                Text("Overall comparison")
                    .aiscendTextStyle(.cardTitle)

                comparisonBar(title: "Person 1", value: score(for: .person1), tint: MogBattleParticipantSlot.person1.accent, isWinner: winnerSlot == .person1)
                comparisonBar(title: "Person 2", value: score(for: .person2), tint: MogBattleParticipantSlot.person2.accent, isWinner: winnerSlot == .person2)

                HStack(spacing: AIscendTheme.Spacing.small) {
                    summaryPill(title: "Difference", value: result.scoreDifference.map { MogBattleNumberFormatter.score(abs($0)) } ?? "—", symbol: "arrow.left.and.right")
                    summaryPill(title: "Confidence", value: result.confidence.map(MogBattleNumberFormatter.percent) ?? "—", symbol: "checkmark.shield.fill")
                }
            }
        }
    }

    private func comparisonBar(title: String, value: Double?, tint: Color, isWinner: Bool) -> some View {
        let number = value ?? 0
        let progress = number <= 1 ? max(0, min(number, 1)) : max(0, min(number / 100, 1))

        return VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text(title).aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                if isWinner {
                    Image(systemName: "crown.fill").font(.system(size: 11)).foregroundStyle(AIscendTheme.Colors.accentGlow)
                }
                Spacer(minLength: 0)
                Text(value.map(MogBattleNumberFormatter.score) ?? "—")
                    .aiscendTextStyle(.cardTitle)
                    .monospacedDigit()
            }

            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.09))
                    Capsule().fill(tint).frame(width: max(value == nil ? 0 : 8, proxy.size.width * progress))
                }
            }
            .frame(height: 9)
        }
    }

    private func summaryPill(title: String, value: String, symbol: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Label(title, systemImage: symbol)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
            Text(value)
                .aiscendTextStyle(.cardTitle)
                .monospacedDigit()
        }
        .padding(AIscendTheme.Spacing.small)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: AIscendTheme.Radius.small, style: .continuous).fill(Color.white.opacity(0.045)))
    }

    private var metricBreakdown: some View {
        DashboardGlassCard(tone: .standard) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                Text("Category breakdown")
                    .aiscendTextStyle(.cardTitle)

                ForEach(metricComparisons) { metric in
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                        Text(metric.title)
                            .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textPrimary)
                        HStack {
                            Text("P1  \(MogBattleNumberFormatter.score(metric.person1))")
                                .aiscendTextStyle(.caption, color: MogBattleParticipantSlot.person1.accent)
                            Spacer(minLength: 0)
                            Text("P2  \(MogBattleNumberFormatter.score(metric.person2))")
                                .aiscendTextStyle(.caption, color: MogBattleParticipantSlot.person2.accent)
                        }
                    }
                    .padding(AIscendTheme.Spacing.small)
                    .background(RoundedRectangle(cornerRadius: AIscendTheme.Radius.small, style: .continuous).fill(Color.white.opacity(0.04)))
                }
            }
        }
    }

    @ViewBuilder
    private var actionButtons: some View {
        Button(action: onRematch) {
            AIscendButtonLabel(title: "Rematch", leadingSymbol: "bolt.fill")
        }
        .buttonStyle(AIscendButtonStyle(variant: .primary))

        Button(action: onNewBattle) {
            AIscendButtonLabel(title: "New People", leadingSymbol: "person.2.fill")
        }
        .buttonStyle(AIscendButtonStyle(variant: .secondary))
    }

    private var winnerSlot: MogBattleParticipantSlot? {
        let winner = result.winner.lowercased().replacingOccurrences(of: "-", with: "_")
        if ["image_1", "person1", "person_1", "p1"].contains(winner) || winner.contains("person 1") {
            return .person1
        }
        if ["image_2", "person2", "person_2", "p2"].contains(winner) || winner.contains("person 2") {
            return .person2
        }
        return nil
    }

    private var winnerTitle: String {
        switch winnerSlot {
        case .person1:
            "Person 1 wins"
        case .person2:
            "Person 2 wins"
        case .none:
            result.winner.mogBattleResultTitle
        }
    }

    private var resultSummary: String {
        var parts: [String] = []
        if let difference = result.scoreDifference {
            parts.append("\(MogBattleNumberFormatter.score(abs(difference))) point gap")
        }
        if let confidence = result.confidence {
            parts.append("\(MogBattleNumberFormatter.percent(confidence)) confidence")
        }
        return parts.isEmpty ? "The model finished the head-to-head comparison." : parts.joined(separator: " · ")
    }

    private func score(for slot: MogBattleParticipantSlot) -> Double? {
        let aliases: [String]
        switch slot {
        case .person1:
            aliases = ["image_1", "image1", "person_1", "person1", "p1"]
        case .person2:
            aliases = ["image_2", "image2", "person_2", "person2", "p2"]
        }

        let normalized = result.displayScores.reduce(into: [String: Double]()) { values, entry in
            values[entry.key.mogBattleNormalizedKey] = entry.value
        }

        if let match = aliases.compactMap({ normalized[$0] }).first {
            return match
        }

        let sorted = result.displayScores.sorted { $0.key.localizedCaseInsensitiveCompare($1.key) == .orderedAscending }
        guard sorted.count == 2 else { return nil }
        return slot == .person1 ? sorted[0].value : sorted[1].value
    }

    private var metricComparisons: [MogBattleMetricComparison] {
        guard case .object(let object) = result.comparisonBreakdown else { return [] }

        return object.compactMap { key, value in
            guard case .object(let values) = value,
                  let person1 = comparisonNumber(in: values, aliases: ["image_1", "person_1", "person1", "p1"]),
                  let person2 = comparisonNumber(in: values, aliases: ["image_2", "person_2", "person2", "p2"])
            else {
                return nil
            }

            return MogBattleMetricComparison(title: key.mogBattleResultTitle, person1: person1, person2: person2)
        }
        .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        .prefix(8)
        .map { $0 }
    }

    private func comparisonNumber(in values: [String: MogBattleJSONValue], aliases: [String]) -> Double? {
        let normalized = values.reduce(into: [String: MogBattleJSONValue]()) { normalizedValues, entry in
            normalizedValues[entry.key.mogBattleNormalizedKey] = entry.value
        }
        return aliases.compactMap { normalized[$0]?.doubleValue }.first
    }
}

private struct MogBattleMetricComparison: Identifiable {
    let title: String
    let person1: Double
    let person2: Double

    var id: String { title }
}

private extension MogBattleRunStage {
    var battleLoadingTitle: String {
        switch self {
        case .preparing:
            "Locking both contenders"
        case .uploading:
            "Sending the matchup securely"
        case .comparing:
            "Comparing facial structure"
        case .revealing:
            "Calculating the final edge"
        }
    }

    var battleLoadingDetail: String {
        switch self {
        case .preparing:
            "Re-checking face framing and image quality for both contenders before analysis."
        case .uploading:
            "Uploading the two confirmed portraits together as one protected matchup."
        case .comparing:
            "Comparing facial landmarks, symmetry, proportions, definition, and overall model scores."
        case .revealing:
            "Turning the model output into a clear Person 1 versus Person 2 verdict."
        }
    }

    var battleQueueTitle: String {
        switch self {
        case .preparing:
            "Locking Person 1 and Person 2"
        case .uploading:
            "Uploading the confirmed matchup"
        case .comparing:
            "Comparing structure and scores"
        case .revealing:
            "Preparing head-to-head results"
        }
    }
}

private extension String {
    var mogBattleResultTitle: String {
        let spaced = replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: "-", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard !spaced.isEmpty else { return self }
        return spaced
            .split(separator: " ")
            .map { $0.prefix(1).uppercased() + $0.dropFirst().lowercased() }
            .joined(separator: " ")
    }
}

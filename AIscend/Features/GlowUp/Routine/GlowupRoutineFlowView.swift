//
//  GlowupRoutineFlowView.swift
//  AIscend
//

import SwiftUI

struct GlowupRoutineFlowView: View {
    let scanResult: PersistedScanRecord?
    let authenticatedUserID: String?
    let onOpenChat: () -> Void
    let onFinish: () -> Void
    let onDismiss: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("aiscend.glowupRoutineIntroCompleted") private var hasCompletedIntro = false
    @StateObject private var generationStore = GlowupRoutineGenerationStore()
    @State private var currentPageIndex = 0
    @State private var shouldShowIntroThisRun = false
    @State private var completionConfettiEvent: GlowupRoutineCompletionConfettiEvent?

    init(
        scanResult: PersistedScanRecord?,
        authenticatedUserID: String?,
        onOpenChat: @escaping () -> Void,
        onFinish: @escaping () -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.scanResult = scanResult
        self.authenticatedUserID = authenticatedUserID
        self.onOpenChat = onOpenChat
        self.onFinish = onFinish
        self.onDismiss = onDismiss
    }

    var body: some View {
        ZStack {
            AIscendBackdrop()
            DashboardAmbientLayer()
            content

            if let completionConfettiEvent {
                GlowupRoutineCompletionConfettiOverlay(
                    event: completionConfettiEvent,
                    reduceMotion: reduceMotion
                )
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
                .zIndex(3)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if shouldShowBottomControls {
                bottomControls
            }
        }
        .task(id: taskKey) {
            await generationStore.load(
                freshScanResult: scanResult,
                uid: authenticatedUserID
            )

            if !generationStore.sections.isEmpty {
                shouldShowIntroThisRun = !hasCompletedIntro
                currentPageIndex = 0
            }
        }
        .onChange(of: currentPageIndex) { _, _ in
            AIscendHaptics.selection()
            playCompletionFeedbackIfNeeded()
        }
        .preferredColorScheme(.dark)
    }

    @ViewBuilder
    private var content: some View {
        switch generationStore.loadState {
        case .idle, .loading:
            GlowupRoutineLoadingState()
        case .empty:
            GlowupRoutineEmptyState(onDismiss: onFinish)
        case .error(let message):
            GlowupRoutineErrorState(message: message, onDismiss: onFinish)
        case .loaded:
            routinePager
        }
    }

    private var routinePager: some View {
        TabView(selection: $currentPageIndex) {
            if shouldShowIntroThisRun {
                GlowupIntroOverviewPage(
                    detail: generationStore.detail,
                    saveState: generationStore.state
                )
                    .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                    .tag(0)
            }

            ForEach(Array(generationStore.sections.enumerated()), id: \.element.id) { index, section in
                GlowupRoutineSectionPage(section: section)
                    .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                    .tag(introPageCount + index)
            }

            GlowupRoutineDonePage(onOpenChat: onOpenChat)
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .tag(donePageIndex)
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
    }

    private var bottomControls: some View {
        VStack(spacing: AIscendTheme.Spacing.small) {
            GlowupDotsBar(totalPages: totalPageCount, currentPage: currentPageIndex)

            HStack(spacing: AIscendTheme.Spacing.small) {
                Button(action: goBack) {
                    AIscendButtonLabel(title: "Back", leadingSymbol: "chevron.left")
                }
                .buttonStyle(AIscendButtonStyle(variant: .secondary))
                .disabled(currentPageIndex == 0)
                .opacity(currentPageIndex == 0 ? 0.45 : 1)

                Button(action: goForwardOrFinish) {
                    AIscendButtonLabel(
                        title: currentPageIndex == donePageIndex ? "Finish" : "Continue",
                        trailingSymbol: currentPageIndex == donePageIndex ? "checkmark" : "chevron.right"
                    )
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
            }
        }
        .padding(.horizontal, AIscendTheme.Spacing.screenInset)
        .padding(.top, AIscendTheme.Spacing.small)
        .padding(.bottom, AIscendTheme.Spacing.small)
        .background(
            LinearGradient(
                colors: [
                    AIscendTheme.Colors.appBackground.opacity(0),
                    AIscendTheme.Colors.appBackground.opacity(0.84),
                    AIscendTheme.Colors.appBackground.opacity(0.99)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        )
    }

    private var shouldShowBottomControls: Bool {
        generationStore.loadState == .loaded && totalPageCount > 0
    }

    private var totalPageCount: Int {
        introPageCount + generationStore.sections.count + 1
    }

    private var introPageCount: Int {
        shouldShowIntroThisRun ? 1 : 0
    }

    private var donePageIndex: Int {
        max(0, totalPageCount - 1)
    }

    private var taskKey: String {
        scanResult?.meta.scanId ?? scanResult?.saveFingerprint ?? "saved-glowup-routine"
    }

    private func goBack() {
        guard currentPageIndex > 0 else { return }
        AIscendHaptics.softImpact()
        updatePage(currentPageIndex - 1)
    }

    private func goForwardOrFinish() {
        if currentPageIndex == donePageIndex {
            AIscendHaptics.mediumImpact()
        } else {
            AIscendHaptics.softImpact()
        }

        guard currentPageIndex < donePageIndex else {
            hasCompletedIntro = true
            onFinish()
            return
        }

        if shouldShowIntroThisRun, currentPageIndex == 0 {
            hasCompletedIntro = true
        }

        updatePage(currentPageIndex + 1)
    }

    private func playCompletionFeedbackIfNeeded() {
        guard currentPageIndex == donePageIndex else {
            return
        }

        AIscendHaptics.success()
        AIscendRoutineFeedbackSound.completion.play(enabled: isSoundFeedbackEnabled)
        showCompletionConfetti()
    }

    private var isSoundFeedbackEnabled: Bool {
        let trimmedUserID = authenticatedUserID?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let namespace = trimmedUserID.isEmpty ? "guest" : trimmedUserID
        let key = "aiscend.routineIntelligence.soundFeedbackEnabled.\(namespace)"

        guard UserDefaults.standard.object(forKey: key) != nil else {
            return true
        }

        return UserDefaults.standard.bool(forKey: key)
    }

    private func showCompletionConfetti() {
        let event = GlowupRoutineCompletionConfettiEvent(accent: .mint)

        withAnimation(.easeOut(duration: 0.12)) {
            completionConfettiEvent = event
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
            guard completionConfettiEvent?.id == event.id else {
                return
            }

            withAnimation(.easeOut(duration: 0.2)) {
                completionConfettiEvent = nil
            }
        }
    }

    private func updatePage(_ index: Int) {
        guard index >= 0, index < totalPageCount else {
            return
        }

        if reduceMotion {
            currentPageIndex = index
        } else {
            withAnimation(.spring(response: 0.48, dampingFraction: 0.90)) {
                currentPageIndex = index
            }
        }
    }
}

private struct GlowupRoutineCompletionConfettiEvent: Identifiable {
    let id = UUID()
    let accent: RoutineAccent
}

private struct GlowupRoutineCompletionConfettiOverlay: View {
    let event: GlowupRoutineCompletionConfettiEvent
    let reduceMotion: Bool

    @State private var isExpanded = false

    var body: some View {
        ZStack {
            if reduceMotion {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 30, weight: .bold))
                    .foregroundStyle(event.accent.tint)
            } else {
                ForEach(Array(Self.pieces.enumerated()), id: \.offset) { index, piece in
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(color(for: index))
                        .frame(width: piece.width, height: piece.height)
                        .rotationEffect(.degrees(isExpanded ? piece.rotation : 0))
                        .offset(x: isExpanded ? piece.x : 0, y: isExpanded ? piece.y : -4)
                        .opacity(isExpanded ? 0 : 1)
                        .animation(.easeOut(duration: 0.58).delay(piece.delay), value: isExpanded)
                }
            }
        }
        .frame(width: 120, height: 92)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(.top, 124)
        .allowsHitTesting(false)
        .id(event.id)
        .onAppear {
            guard !reduceMotion else {
                return
            }

            isExpanded = false
            withAnimation(.easeOut(duration: 0.58)) {
                isExpanded = true
            }
        }
    }

    private func color(for index: Int) -> Color {
        switch index % 3 {
        case 0:
            event.accent.tint
        case 1:
            AIscendTheme.Colors.accentGlow
        default:
            Color.white.opacity(0.86)
        }
    }

    private static let pieces: [GlowupRoutineConfettiPiece] = [
        GlowupRoutineConfettiPiece(x: -44, y: -24, rotation: -38, width: 5, height: 14, delay: 0.00),
        GlowupRoutineConfettiPiece(x: -24, y: -42, rotation: 30, width: 5, height: 11, delay: 0.03),
        GlowupRoutineConfettiPiece(x: -8, y: -50, rotation: -16, width: 4, height: 15, delay: 0.05),
        GlowupRoutineConfettiPiece(x: 12, y: -48, rotation: 22, width: 5, height: 12, delay: 0.02),
        GlowupRoutineConfettiPiece(x: 32, y: -38, rotation: -32, width: 5, height: 11, delay: 0.04),
        GlowupRoutineConfettiPiece(x: 46, y: -22, rotation: 42, width: 5, height: 14, delay: 0.00)
    ]
}

private struct GlowupRoutineConfettiPiece {
    let x: CGFloat
    let y: CGFloat
    let rotation: Double
    let width: CGFloat
    let height: CGFloat
    let delay: Double
}

struct FurtherRecommendations: View {
    let section: GlowupRoutineSection

    var body: some View {
        RoutineSectionCard(section: section)
    }
}

struct EyebrowRecommendations: View {
    let section: GlowupRoutineSection

    var body: some View {
        RoutineSectionCard(section: section)
    }
}

struct JawAreaRecommendationsSimple: View {
    let section: GlowupRoutineSection

    var body: some View {
        RoutineSectionCard(section: section)
    }
}

struct LipRecommendations: View {
    let section: GlowupRoutineSection

    var body: some View {
        RoutineSectionCard(section: section)
    }
}

struct SideProfileGlowUpCard: View {
    let section: GlowupRoutineSection

    var body: some View {
        RoutineSectionCard(section: section)
    }
}

struct SkinCareRecommendations: View {
    let section: GlowupRoutineSection

    var body: some View {
        WeeklySkinCareTreatmentCard(section: section)
    }
}

private struct WeeklySkinCareTreatmentCard: View {
    let section: GlowupRoutineSection

    var body: some View {
        DashboardGlassCard(tone: .standard) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                    AIscendIconOrb(symbol: section.symbol, accent: section.accent, size: 48)

                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                        Text(section.title)
                            .font(.system(size: 24, weight: .bold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)

                        Text(section.goal)
                            .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                VStack(spacing: 0) {
                    ForEach(section.goals) { treatment in
                        WeeklyTreatmentRow(treatment: treatment, tint: section.accent.tint)

                        if treatment.id != section.goals.last?.id {
                            Divider()
                                .overlay(AIscendTheme.Colors.borderSubtle)
                        }
                    }
                }

                if !section.avoid.isEmpty {
                    WeeklyTreatmentSafetyList(items: section.avoid, tint: AIscendTheme.Colors.accentAmber)
                }
            }
        }
    }
}

private struct WeeklyTreatmentRow: View {
    let treatment: GlowupGoalSubSection
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
            HStack(alignment: .firstTextBaseline, spacing: AIscendTheme.Spacing.small) {
                Text(treatment.title)
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: AIscendTheme.Spacing.small)

                if !treatment.goal.isEmpty {
                    Text(treatment.goal)
                        .aiscendTextStyle(.caption, color: tint)
                        .multilineTextAlignment(.trailing)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if let note = treatment.actions.first {
                Text(note)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if isTonguePosture {
                MewingTongueAnimationView(accent: tint)
                    .frame(maxWidth: 280)
                    .frame(maxWidth: .infinity)
                    .padding(.top, AIscendTheme.Spacing.small)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, AIscendTheme.Spacing.medium)
    }

    private var isTonguePosture: Bool {
        treatment.title.lowercased().contains("mewing")
            || treatment.actions.contains { $0.lowercased().contains("mewing") }
    }
}

private struct WeeklyTreatmentSafetyList: View {
    let items: [String]
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            HStack(spacing: AIscendTheme.Spacing.xSmall) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(tint)

                Text("Safety")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
            }

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                ForEach(items, id: \.self) { item in
                    Text(item)
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

struct GeneralGlowupRecommendations: View {
    let section: GlowupRoutineSection

    var body: some View {
        RoutineSectionCard(section: section)
    }
}

struct RoutineSectionCard: View {
    let section: GlowupRoutineSection

    var body: some View {
        DashboardGlassCard(tone: section.key == .general ? .premium : .standard) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                    AIscendIconOrb(symbol: section.symbol, accent: section.accent, size: 52)

                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                        Text(section.title)
                            .font(.system(size: 25, weight: .bold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)

                        Text(section.goal)
                            .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                if !section.snapshotChips.isEmpty {
                    snapshotChips
                }

                if !section.goals.isEmpty {
                    goalsList
                } else if !section.actions.isEmpty {
                    routineList(
                        title: "Actions",
                        symbol: "checkmark.circle.fill",
                        tint: section.accent.tint,
                        items: section.actions
                    )
                }

                if section.goals.isEmpty, !section.personalisedTips.isEmpty {
                    routineList(
                        title: "Personalised tips",
                        symbol: "sparkles",
                        tint: AIscendTheme.Colors.accentGlow,
                        items: section.personalisedTips
                    )
                }

                if !section.observedSignals.isEmpty {
                    signalPanel
                }

                if !section.avoid.isEmpty {
                    routineList(
                        title: "Keep clean",
                        symbol: "exclamationmark.triangle.fill",
                        tint: AIscendTheme.Colors.accentAmber,
                        items: section.avoid
                    )
                }
            }
        }
    }

    private var goalsList: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            HStack(spacing: AIscendTheme.Spacing.xSmall) {
                Image(systemName: "target")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(section.accent.tint)

                Text("Routine goals")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
            }

            VStack(spacing: AIscendTheme.Spacing.small) {
                ForEach(section.goals) { goal in
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                        Text(goal.title)
                            .font(.system(size: 17, weight: .bold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)

                        Text(goal.goal)
                            .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)

                        if !goal.actions.isEmpty {
                            compactBulletList(items: goal.actions, symbol: "checkmark.circle.fill", tint: section.accent.tint)
                        }

                        if !goal.personalisedTips.isEmpty {
                            compactBulletList(items: goal.personalisedTips, symbol: "sparkles", tint: AIscendTheme.Colors.accentGlow)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(AIscendTheme.Spacing.medium)
                    .background(
                        RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                            .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.42))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                            .stroke(section.accent.tint.opacity(0.14), lineWidth: 1)
                    )
                }
            }
        }
    }

    private var snapshotChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: AIscendTheme.Spacing.small) {
                ForEach(section.snapshotChips, id: \.self) { chip in
                    Text(chip)
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
                        .lineLimit(1)
                        .padding(.horizontal, AIscendTheme.Spacing.medium)
                        .padding(.vertical, AIscendTheme.Spacing.small)
                        .background(Capsule().fill(section.accent.tint.opacity(0.14)))
                        .overlay(Capsule().stroke(section.accent.tint.opacity(0.24), lineWidth: 1))
                }
            }
        }
    }

    private var signalPanel: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            Text("Scan snapshot")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)

            VStack(spacing: AIscendTheme.Spacing.xSmall) {
                ForEach(section.observedSignals) { signal in
                    HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
                        Circle()
                            .fill(section.accent.tint)
                            .frame(width: 6, height: 6)
                            .padding(.top, 7)

                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(signal.label): \(signal.value)")
                                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textPrimary)
                            if let detail = signal.detail {
                                Text(detail)
                                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                                    .lineLimit(2)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(AIscendTheme.Spacing.medium)
            .background(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                    .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.54))
            )
            .overlay(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                    .stroke(section.accent.tint.opacity(0.16), lineWidth: 1)
            )
        }
    }

    private func routineList(title: String, symbol: String, tint: Color, items: [String]) -> some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            HStack(spacing: AIscendTheme.Spacing.xSmall) {
                Image(systemName: symbol)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(tint)

                Text(title)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
            }

            VStack(spacing: AIscendTheme.Spacing.xSmall) {
                ForEach(items, id: \.self) { item in
                    Text(item)
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(AIscendTheme.Spacing.medium)
                        .background(
                            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.42))
                        )
                }
            }
        }
    }

    private func compactBulletList(items: [String], symbol: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
            ForEach(items, id: \.self) { item in
                HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
                    Image(systemName: symbol)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(tint)
                        .padding(.top, 2)

                    Text(item)
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

private struct GlowupRoutineSectionPage: View {
    let section: GlowupRoutineSection

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                topBar

                switch section.key {
                case .haircut:
                    FurtherRecommendations(section: section)
                case .eyebrow:
                    EyebrowRecommendations(section: section)
                case .jaw:
                    JawAreaRecommendationsSimple(section: section)
                case .lip:
                    LipRecommendations(section: section)
                case .side:
                    SideProfileGlowUpCard(section: section)
                case .skin:
                    SkinCareRecommendations(section: section)
                case .general:
                    GeneralGlowupRecommendations(section: section)
                }
            }
            .padding(.top, AIscendTheme.Spacing.large)
            .padding(.bottom, 150)
        }
    }

    private var topBar: some View {
        HStack {
            AIscendBadge(title: "Glow-Up", symbol: "scope", style: .accent)
            Spacer()
            AIscendBadge(title: section.key.rawValue.capitalized, symbol: section.symbol, style: .neutral)
        }
    }
}

private struct GlowupIntroOverviewPage: View {
    let detail: String
    let saveState: GlowupRoutineGenerationStore.SaveState

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                HStack {
                    AIscendBadge(title: "Glow-Up", symbol: "scope", style: .accent)
                    Spacer()
                    AIscendBadge(title: "One-time setup", symbol: "checkmark.seal.fill", style: .neutral)
                }

                DashboardGlassCard(tone: .premium) {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                        HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                            AIscendIconOrb(symbol: "sparkles.rectangle.stack.fill", accent: .sky, size: 64)

                            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                                Text("Your routine is saved from the scan.")
                                    .font(.system(size: 28, weight: .black, design: .rounded))
                                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                                    .fixedSize(horizontal: false, vertical: true)

                                Text(detail)
                                    .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }

                        VStack(spacing: AIscendTheme.Spacing.small) {
                            GlowupIntroFactRow(
                                symbol: "tray.full.fill",
                                title: saveState.title,
                                detail: "The routine tab can load these saved sections after the scan."
                            )

                            GlowupIntroFactRow(
                                symbol: "number.circle.fill",
                                title: "Feature scores are attached",
                                detail: "Overall, potential, eyes, jaw, side profile, and skin are saved beside the routine JSON."
                            )

                            GlowupIntroFactRow(
                                symbol: "arrow.triangle.2.circlepath",
                                title: "New scans refresh it",
                                detail: "Future scans overwrite the routine with newer feature signals."
                            )
                        }
                    }
                }

                Spacer(minLength: 150)
            }
            .padding(.top, AIscendTheme.Spacing.large)
        }
    }
}

private struct GlowupIntroFactRow: View {
    let symbol: String
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.accentGlow)
                .frame(width: 26, height: 26)
                .background(Circle().fill(AIscendTheme.Colors.accentGlow.opacity(0.13)))

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)

                Text(detail)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.48))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }
}

private struct GlowupRoutineDonePage: View {
    let onOpenChat: () -> Void

    var body: some View {
        VStack(spacing: AIscendTheme.Spacing.large) {
            Spacer(minLength: AIscendTheme.Spacing.large)

            DashboardGlassCard(tone: .hero) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    AIscendIconOrb(symbol: "checkmark.seal.fill", accent: .mint, size: 82)

                    AIscendSectionHeader(
                        eyebrow: "Routine ready",
                        title: "Your routine is ready.",
                        subtitle: "You can return to this Glow-Up routine from the dashboard. Each completed scan can refresh the plan with newer saved sections.",
                        prominence: .hero
                    )

                    Button(action: onOpenChat) {
                        AIscendButtonLabel(title: "Ask AI About This Routine", leadingSymbol: "message.fill")
                    }
                    .buttonStyle(AIscendButtonStyle(variant: .secondary))
                }
            }

            Spacer(minLength: 150)
        }
    }
}

private struct GlowupRoutineLoadingState: View {
    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                HStack {
                    AIscendSkeletonBlock(cornerRadius: 22)
                        .frame(width: 44, height: 44)
                    Spacer()
                    AIscendSkeletonLine(width: 86, height: 26)
                }

                AIscendSkeletonCard(cornerRadius: 30) {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.mediumLarge) {
                        AIscendSkeletonLine(width: 128, height: 12)
                        AIscendSkeletonLine(width: 264, height: 28)
                        AIscendSkeletonLine(height: 12)
                        AIscendSkeletonLine(width: 232, height: 12)
                        AIscendSkeletonBlock(cornerRadius: 22)
                            .frame(maxWidth: .infinity)
                            .frame(height: 150)
                    }
                }

                AIscendSkeletonRows(count: 3, rowHeight: 58)
            }
            .frame(maxWidth: 620, alignment: .leading)
            .padding(AIscendTheme.Spacing.screenInset)
            .frame(maxWidth: .infinity)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Building your glow-up routine")
    }
}

private struct GlowupRoutineEmptyState: View {
    let onDismiss: () -> Void

    var body: some View {
        VStack(spacing: AIscendTheme.Spacing.large) {
            Spacer()
            DashboardGlassCard(tone: .hero) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    AIscendIconOrb(symbol: "camera.aperture", accent: .sky, size: 72)
                    AIscendSectionHeader(
                        eyebrow: "No routine yet",
                        title: "Complete a scan to build your Glow-Up routine.",
                        subtitle: "Once your scan finishes, AIscend saves personalised sections here so you can return to them from the dashboard.",
                        prominence: .hero
                    )
                    Button(action: onDismiss) {
                        AIscendButtonLabel(title: "Back to Dashboard", leadingSymbol: "house.fill")
                    }
                    .buttonStyle(AIscendButtonStyle(variant: .primary))
                }
            }
            Spacer()
        }
        .padding(AIscendTheme.Spacing.screenInset)
    }
}

private struct GlowupRoutineErrorState: View {
    let message: String
    let onDismiss: () -> Void

    var body: some View {
        VStack(spacing: AIscendTheme.Spacing.large) {
            Spacer()
            DashboardGlassCard(tone: .subtle) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    AIscendIconOrb(symbol: "exclamationmark.triangle.fill", accent: .dawn, size: 72)
                    AIscendSectionHeader(
                        eyebrow: "Routine unavailable",
                        title: "Could not load the routine",
                        subtitle: message,
                        prominence: .hero
                    )
                    Button(action: onDismiss) {
                        AIscendButtonLabel(title: "Back to Dashboard", leadingSymbol: "house.fill")
                    }
                    .buttonStyle(AIscendButtonStyle(variant: .primary))
                }
            }
            Spacer()
        }
        .padding(AIscendTheme.Spacing.screenInset)
    }
}

private struct GlowupDotsBar: View {
    let totalPages: Int
    let currentPage: Int

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<totalPages, id: \.self) { index in
                Capsule(style: .continuous)
                    .fill(index == currentPage ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.borderSubtle)
                    .frame(width: index == currentPage ? 22 : 7, height: 7)
                    .animation(.easeOut(duration: 0.2), value: currentPage)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityLabel("Glow-Up page \(currentPage + 1) of \(totalPages)")
    }
}

#Preview {
    GlowupRoutineFlowView(
        scanResult: .previewPremium,
        authenticatedUserID: nil,
        onOpenChat: {},
        onFinish: {},
        onDismiss: {}
    )
}

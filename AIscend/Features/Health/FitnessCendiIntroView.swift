//
//  FitnessCendiIntroView.swift
//  AIscend
//
//  Fitness Cendi, once per account on the first Routine visit: how body fat, training and
//  sleep change how the face reads, an Apple Health ask, then 2-3 starting goals picked
//  from the user's own numbers. DEBUG preview: `--fitness-cendi-preview`.
//

import SwiftUI

/// shortcut: flat mascot in the sweatband until the rig's `.fitness` outfit (cendi-expressions)
/// lands on main; then make this `CendiCharacter(size: size, cue: CendiCue(.role(.fitness)), outfit: .fitness)`.
struct FitnessCendi: View {
    var size: CGFloat
    var event: CendiEvent?

    var body: some View {
        CendiView(mood: .happy, size: size, outfit: .training, event: event)
    }
}

struct FitnessCendiIntroView: View {
    let onFinish: () -> Void

    @ObservedObject private var health = HealthDataManager.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum Step { case intro, goals }
    @State private var step = Step.intro
    @State private var isConnecting = false
    @State private var picks: [FitnessGoalPick] = []
    @State private var selected: Set<String> = []
    @State private var usedHealthData = false
    @State private var cendiEvent: CendiEvent?

    var body: some View {
        ZStack {
            AIscendBackdrop()
                .ignoresSafeArea()

            VStack(spacing: 0) {
                topBar
                ScrollView {
                    Group {
                        switch step {
                        case .intro: intro
                        case .goals: goals
                        }
                    }
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .trailing)))
                    .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                    .padding(.bottom, AIscendTheme.Spacing.large)
                }
                // Never scroll content under the status bar.
                .clipped()
                .scrollBounceBehavior(.basedOnSize)

                actions
                    .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                    .padding(.bottom, AIscendTheme.Spacing.medium)
            }
        }
        .preferredColorScheme(.dark)
    }

    // MARK: - Pieces

    private var topBar: some View {
        HStack {
            Spacer()
            Button(action: skip) {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Color.white.opacity(0.08)).padding(5))
            }
            .accessibilityLabel("Close")
        }
        .padding(.horizontal, AIscendTheme.Spacing.medium)
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            HStack(alignment: .center, spacing: AIscendTheme.Spacing.small) {
                FitnessCendi(size: 104, event: cendiEvent)
                CendiBubble(text: "I'm Fitness Cendi. Your face sits on your body, so how you move, train and sleep shows up in it.")
            }

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                lever("flame.fill", "Less body fat", "Your jaw and cheekbones show more clearly.", AIscendTheme.Colors.error)
                lever("dumbbell.fill", "Training", "Shoulders and neck frame your face, and you stand taller.", AIscendTheme.Colors.accentGlow)
                lever("moon.zzz.fill", "Sleep", "Less puffiness and fewer dark circles in the morning.", AIscendTheme.Colors.accentCyan)
            }
            .padding(AIscendTheme.Spacing.medium)
            .aiscendPanel()

            Text("This works over weeks, not days. It shows the structure you have; it doesn't change bone.")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func lever(_ symbol: String, _ title: String, _ detail: String, _ tint: Color) -> some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                Text(detail)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var goals: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            HStack(alignment: .center, spacing: AIscendTheme.Spacing.small) {
                FitnessCendi(size: 104, event: cendiEvent)
                CendiBubble(text: goalsLine)
            }

            if !picks.isEmpty {
                VStack(spacing: AIscendTheme.Spacing.small) {
                    ForEach(picks) { goalCard($0) }
                }
            }
        }
    }

    private var goalsLine: String {
        if picks.isEmpty { return "Your fitness plan is still coming together. I'll bring it to your routine soon." }
        if usedHealthData { return "Here's where you start, built from your real days. Small steps that add up." }
        return "No Health data yet, so here are solid starting points. You can connect Apple Health later in More."
    }

    private func goalCard(_ pick: FitnessGoalPick) -> some View {
        let isOn = selected.contains(pick.id)
        return Button {
            AIscendHaptics.selection()
            if isOn { selected.remove(pick.id) } else { selected.insert(pick.id) }
        } label: {
            HStack(spacing: AIscendTheme.Spacing.small) {
                Image(systemName: pick.symbol)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(AIscendTheme.Colors.accentGlow.opacity(0.14)))
                VStack(alignment: .leading, spacing: 3) {
                    Text(pick.task.title)
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Text(pick.reason)
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                Spacer(minLength: 0)
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 22))
                    .foregroundStyle(isOn ? AIscendTheme.Colors.success : AIscendTheme.Colors.textMuted)
            }
            .padding(AIscendTheme.Spacing.medium)
            .frame(maxWidth: .infinity, alignment: .leading)
            .aiscendPanel()
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(pick.task.title). \(pick.reason)")
        .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
    }

    @ViewBuilder
    private var actions: some View {
        switch step {
        case .intro:
            VStack(spacing: AIscendTheme.Spacing.xSmall) {
                Button(action: connect) {
                    AIscendButtonLabel(title: connectTitle, leadingSymbol: health.isAvailable ? "heart.fill" : nil)
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
                .disabled(isConnecting)

                if health.isAvailable && !health.isConnected {
                    Button { showGoals(usingHealth: false) } label: {
                        AIscendButtonLabel(title: "Not now")
                    }
                    .buttonStyle(AIscendButtonStyle(variant: .ghost))
                    .disabled(isConnecting)
                }
            }
        case .goals:
            Button(action: start) {
                AIscendButtonLabel(title: picks.isEmpty ? "Done" : "Start", trailingSymbol: "arrow.right")
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
            .disabled(!picks.isEmpty && selected.isEmpty)
        }
    }

    private var connectTitle: String {
        if !health.isAvailable { return "Pick my starting goals" }
        if isConnecting { return "Connecting…" }
        return health.isConnected ? "Use my Health data" : "Connect Apple Health"
    }

    // MARK: - Flow

    private func connect() {
        guard health.isAvailable else { return showGoals(usingHealth: false) }
        isConnecting = true
        Task {
            // A denied sheet still returns here; HealthKit then reads back empty and we fall back.
            if health.isConnected { await health.refresh(force: true) } else { await health.connect() }
            isConnecting = false
            showGoals(usingHealth: true)
        }
    }

    private func showGoals(usingHealth: Bool) {
        let snapshot = usingHealth ? FitnessHealthSnapshot(health: health) : .empty
        picks = FitnessGoalPicker.pick(snapshot)
        selected = Set(picks.map(\.id))
        usedHealthData = snapshot.hasData
        withAnimation(reduceMotion ? .easeInOut(duration: 0.25) : .spring(response: 0.45, dampingFraction: 0.85)) {
            step = .goals
        }
        cendiEvent = CendiEvent(picks.isEmpty ? .encourage : .smallSuccess)
    }

    private func start() {
        let ids = picks.map(\.id).filter(selected.contains)
        FitnessGoalsStore.pickedTaskIDs = ids
        AnalyticsManager.logEvent("fitness_cendi_finished", parameters: [
            "goals": ids.count,
            "used_health_data": usedHealthData
        ])
        AIscendHaptics.success()
        onFinish()
    }

    private func skip() {
        AnalyticsManager.logEvent("fitness_cendi_skipped", parameters: ["step": step == .intro ? "intro" : "goals"])
        onFinish()
    }
}

#Preview {
    FitnessCendiIntroView(onFinish: {})
}

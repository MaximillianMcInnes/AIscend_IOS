//
//  FitnessCendiIntroView.swift
//  AIscend
//
//  Fitness Cendi: how body fat, training and sleep change how the face reads, an Apple
//  Health ask, then 2-3 starting goals picked from the user's own numbers. Runs as a page
//  of the pre-scan onboarding (`isEmbedded`); accounts that skipped it get it once on the
//  first Routine visit. DEBUG preview: `--fitness-cendi-preview`.
//

import SwiftUI

/// The `.fitness` rig role (sweatband, tank, dumbbell, trainer voice) landed on main;
/// `role:` wins over `outfit:` in `CendiView`, so this always draws the real rig costume.
struct FitnessCendi: View {
    var size: CGFloat
    var mood: AIscendMascot.Mood = .happy
    var event: CendiEvent?

    var body: some View {
        CendiView(mood: mood, size: size, role: .fitness, event: event)
    }
}

struct FitnessCendiIntroView: View {
    /// Inside the onboarding flow: no backdrop or close button (the flow has its own).
    var isEmbedded = false
    let onFinish: () -> Void

    private static let shownInOnboardingKey = "aiscend.fitnessCendi.shownInOnboarding.v1"

    /// Set when onboarding ran this page, so the signed-in Routine visit doesn't repeat it.
    static func markShownInOnboarding() {
        UserDefaults.standard.set(true, forKey: shownInOnboardingKey)
    }

    /// Hands the onboarding run over to the account once there is one (post sign-in).
    static func adoptOnboardingRun(for userID: String) {
        guard !userID.isEmpty, UserDefaults.standard.bool(forKey: shownInOnboardingKey) else { return }
        FitnessGoalsStore.markSeen(for: userID)
        UserDefaults.standard.removeObject(forKey: shownInOnboardingKey)
    }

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
            if !isEmbedded {
                AIscendBackdrop()
                    .ignoresSafeArea()
            }

            VStack(spacing: 0) {
                if !isEmbedded { topBar }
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
        VStack(spacing: AIscendTheme.Spacing.medium) {
            hero(size: 132, mood: isConnecting ? .thinking : .happy)

            VStack(spacing: 6) {
                Text("FITNESS CENDI")
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .tracking(1.6)
                    .foregroundStyle(Self.coral)
                Text("Your body shows in your face")
                    .font(.system(size: 26, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
            }

            CendiBubble(text: "How you move, train and sleep shows up in your face. Three levers:", tint: Self.coral, fontSize: 16, tailEdge: .top, alignment: .center)
                .frame(maxWidth: .infinity)

            VStack(spacing: 8) {
                lever("flame.fill", "Less body fat", "Jaw and cheekbones show more clearly.", Self.coral)
                lever("dumbbell.fill", "Training", "Shoulders and neck frame your face; you stand taller.", AIscendTheme.Colors.accentGlow)
                lever("moon.zzz.fill", "Sleep", "Less puffiness, fewer dark circles.", AIscendTheme.Colors.accentCyan)
            }

            Text("This works over weeks, not days. It shows the structure you have; it doesn't change bone.")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, AIscendTheme.Spacing.small)
    }

    private static let coral = Color(hex: "FF7A90")

    /// Fitness Cendi on a soft spotlight, so he reads as the page's subject, not an avatar.
    private func hero(size: CGFloat, mood: AIscendMascot.Mood) -> some View {
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [Self.coral.opacity(0.32), AIscendTheme.Colors.accentGlow.opacity(0.12), .clear], center: .center, startRadius: 4, endRadius: size * 0.85))
                .frame(width: size * 1.7, height: size * 1.7)
            Ellipse()
                .fill(Color.black.opacity(0.35))
                .frame(width: size * 0.7, height: size * 0.12)
                .blur(radius: 6)
                .offset(y: size * 0.52)
            FitnessCendi(size: size, mood: mood, event: cendiEvent)
        }
        .frame(height: size * 1.25)
        .accessibilityHidden(true)
    }

    private func lever(_ symbol: String, _ title: String, _ detail: String, _ tint: Color) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 44, height: 44)
                .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(tint.opacity(0.16)))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 16, weight: .heavy, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                Text(detail)
                    .font(.system(size: 13.5, weight: .medium, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(LinearGradient(colors: [tint.opacity(0.13), Color.white.opacity(0.04)], startPoint: .leading, endPoint: .trailing))
        )
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(tint.opacity(0.24), lineWidth: 1))
        .accessibilityElement(children: .combine)
    }

    private var goals: some View {
        VStack(spacing: AIscendTheme.Spacing.medium) {
            hero(size: 104, mood: usedHealthData ? .celebrating : .happy)
            CendiBubble(text: goalsLine, tint: Self.coral, fontSize: 16, tailEdge: .top, alignment: .center)
                .frame(maxWidth: .infinity)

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
                AIscendButtonLabel(title: selected.isEmpty ? "Done" : "Start", trailingSymbol: "arrow.right")
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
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

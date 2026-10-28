//
//  ProtocolTrackerIntroView.swift
//  AIscend
//

import SwiftUI

private enum ProtocolTrackerIntroStep: Int, CaseIterable {
    case welcome
    case goals
    case howItWorks
}

/// First-run walkthrough so new users meet the tracker one idea at a time instead of a full dashboard.
struct ProtocolTrackerIntroView: View {
    @ObservedObject var stackStore: ProtocolStackPreferenceStore
    let onFinish: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var step: ProtocolTrackerIntroStep = .welcome
    @State private var isForward = true
    @State private var selectedGoalIDs: Set<String> = []

    var body: some View {
        ZStack {
            ProtocolTrackerTheme.background.opacity(0.98).ignoresSafeArea()

            VStack(spacing: 0) {
                topBar

                ZStack {
                    stepContent
                        .id(step)
                        .transition(stepTransition)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                footer
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 20)
        }
        .onAppear {
            selectedGoalIDs = stackStore.followedStackIDs
        }
        .accessibilityIdentifier("protocol-tracker-intro")
    }

    private var stepTransition: AnyTransition {
        if reduceMotion { return .opacity }
        return .asymmetric(
            insertion: .opacity.combined(with: .offset(x: isForward ? 40 : -40)),
            removal: .opacity.combined(with: .offset(x: isForward ? -40 : 40))
        )
    }

    private var topBar: some View {
        HStack {
            HStack(spacing: 6) {
                ForEach(ProtocolTrackerIntroStep.allCases, id: \.self) { item in
                    Capsule(style: .continuous)
                        .fill(item == step ? ProtocolTrackerTheme.accentBlue : Color.white.opacity(0.15))
                        .frame(width: item == step ? 22 : 7, height: 7)
                }
            }
            .animation(ProtocolTrackerMotion.snappy, value: step)

            Spacer()

            Button("Skip", action: onFinish)
                .font(.system(size: 13, weight: .black))
                .foregroundStyle(ProtocolTrackerTheme.textSecondary)
                .buttonStyle(.plain)
                .accessibilityIdentifier("protocol-tracker-intro-skip")
        }
        .frame(height: 44)
        .padding(.top, 8)
    }

    @ViewBuilder
    private var stepContent: some View {
        switch step {
        case .welcome:
            welcomeStep
        case .goals:
            goalsStep
        case .howItWorks:
            howItWorksStep
        }
    }

    // MARK: Steps

    private var welcomeStep: some View {
        VStack(spacing: 28) {
            Spacer()
            PulsingOrb()
                .staggeredAppear(index: 0)

            VStack(spacing: 10) {
                Text("Your protocol HQ")
                    .font(.system(size: 32, weight: .black))
                    .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                    .staggeredAppear(index: 2)

                Text("Log what you take, see how levels build over time, and keep everything in one place.")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(ProtocolTrackerTheme.textSecondary)
                    .multilineTextAlignment(.center)
                    .staggeredAppear(index: 3)
            }
            Spacer()
            Spacer()
        }
    }

    private var goalsStep: some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 8) {
                Text("What are you focused on?")
                    .font(.system(size: 28, weight: .black))
                    .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                Text("Pick any. We'll build your daily checklist around them. You can change this anytime.")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(ProtocolTrackerTheme.textSecondary)
            }
            .staggeredAppear(index: 0)
            .padding(.top, 24)

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                ForEach(Array(ProtocolStackTemplate.all.enumerated()), id: \.element.id) { index, template in
                    goalChip(template)
                        .staggeredAppear(index: index + 1)
                }
            }

            Spacer()
        }
    }

    private func goalChip(_ template: ProtocolStackTemplate) -> some View {
        let isSelected = selectedGoalIDs.contains(template.id)
        let tint = template.accent.tint

        return Button {
            withAnimation(ProtocolTrackerMotion.snappy) {
                if isSelected {
                    selectedGoalIDs.remove(template.id)
                } else {
                    selectedGoalIDs.insert(template.id)
                }
            }
        } label: {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Image(systemName: template.symbol)
                        .font(.system(size: 20, weight: .black))
                        .foregroundStyle(tint)
                        .frame(width: 42, height: 42)
                        .background(Circle().fill(tint.opacity(isSelected ? 0.26 : 0.12)))
                        .symbolEffect(.bounce, value: isSelected)

                    Spacer()

                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(isSelected ? tint : ProtocolTrackerTheme.textMuted)
                        .contentTransition(.symbolEffect(.replace))
                }

                Text(template.goal.title)
                    .font(.system(size: 15, weight: .black))
                    .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 112, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(isSelected ? tint.opacity(0.12) : Color.white.opacity(0.04))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(isSelected ? tint.opacity(0.7) : Color.white.opacity(0.08), lineWidth: isSelected ? 1.5 : 1)
            )
            .shadow(color: isSelected ? tint.opacity(0.35) : .clear, radius: 14)
            .scaleEffect(isSelected ? 1.02 : 1)
        }
        .buttonStyle(.pressable)
        .accessibilityLabel(template.goal.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var howItWorksStep: some View {
        VStack(alignment: .leading, spacing: 22) {
            Text("How it works")
                .font(.system(size: 28, weight: .black))
                .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                .staggeredAppear(index: 0)
                .padding(.top, 24)

            VStack(spacing: 14) {
                howRow(index: 1, symbol: "plus.circle.fill", title: "Add what you're tracking", detail: "Pick from the catalogue or enter your own schedule.")
                howRow(index: 2, symbol: "checkmark.circle.fill", title: "Log it daily", detail: "Tick doses and quick check-ins from your Today list.")
                howRow(index: 3, symbol: "waveform.path.ecg", title: "Watch the trends", detail: "Active levels, bodyweight, and bloodwork build up over time.")
            }

            Label("Educational tracking only — not medical advice.", systemImage: "info.circle")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(ProtocolTrackerTheme.textMuted)
                .staggeredAppear(index: 5)

            Spacer()
        }
    }

    private func howRow(index: Int, symbol: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 19, weight: .black))
                .foregroundStyle(ProtocolTrackerTheme.accentBlue)
                .frame(width: 44, height: 44)
                .background(Circle().fill(ProtocolTrackerTheme.accentBlue.opacity(0.12)))

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 16, weight: .black))
                    .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                Text(detail)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(ProtocolTrackerTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.04)))
        .staggeredAppear(index: index + 1)
    }

    // MARK: Footer

    private var footer: some View {
        HStack(spacing: 12) {
            if step != .welcome {
                Button {
                    go(to: ProtocolTrackerIntroStep(rawValue: step.rawValue - 1) ?? .welcome)
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 16, weight: .black))
                        .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                        .frame(width: 54, height: 54)
                        .background(Circle().fill(Color.white.opacity(0.07)))
                }
                .buttonStyle(.pressable)
                .transition(.scale.combined(with: .opacity))
                .accessibilityLabel("Back")
            }

            Button(action: advance) {
                Text(primaryTitle)
                    .font(.system(size: 16, weight: .black))
                    .foregroundStyle(.white)
                    .contentTransition(.opacity)
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .background(
                        Capsule(style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [ProtocolTrackerTheme.accentPurple, ProtocolTrackerTheme.accentBlue],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                    )
                    .shadow(color: ProtocolTrackerTheme.accentGlow.opacity(0.4), radius: 16, y: 6)
            }
            .buttonStyle(.pressable)
            .accessibilityIdentifier("protocol-tracker-intro-continue")
        }
        .animation(ProtocolTrackerMotion.spring, value: step)
    }

    private var primaryTitle: String {
        switch step {
        case .welcome:
            "Get started"
        case .goals:
            selectedGoalIDs.isEmpty ? "Skip for now" : "Continue (\(selectedGoalIDs.count))"
        case .howItWorks:
            "Let's go"
        }
    }

    private func advance() {
        guard let next = ProtocolTrackerIntroStep(rawValue: step.rawValue + 1) else {
            applyGoalSelection()
            onFinish()
            return
        }
        go(to: next)
    }

    private func go(to target: ProtocolTrackerIntroStep) {
        isForward = target.rawValue > step.rawValue
        withAnimation(ProtocolTrackerMotion.spring) {
            step = target
        }
    }

    private func applyGoalSelection() {
        for template in ProtocolStackTemplate.all where selectedGoalIDs.contains(template.id) != stackStore.isFollowing(template) {
            stackStore.toggle(template)
        }
    }
}

private struct PulsingOrb: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if !reduceMotion {
                ForEach(0..<3, id: \.self) { ring in
                    Circle()
                        .stroke(ProtocolTrackerTheme.accentBlue.opacity(0.35), lineWidth: 1.5)
                        .frame(width: 120, height: 120)
                        .phaseAnimator([false, true]) { view, expanded in
                            view
                                .scaleEffect(expanded ? 2.0 : 1)
                                .opacity(expanded ? 0 : 0.8)
                        } animation: { expanded in
                            expanded ? .easeOut(duration: 2.4).delay(Double(ring) * 0.8) : .linear(duration: 0)
                        }
                }
            }

            Circle()
                .fill(
                    RadialGradient(
                        colors: [ProtocolTrackerTheme.accentGlow.opacity(0.55), .clear],
                        center: .center,
                        startRadius: 10,
                        endRadius: 110
                    )
                )
                .frame(width: 220, height: 220)

            AIscendIconOrb(symbol: "atom", accent: .sky, size: 110)
                .phaseAnimator([false, true]) { view, rotated in
                    view.rotationEffect(.degrees(rotated && !reduceMotion ? 8 : -8))
                } animation: { _ in
                    .easeInOut(duration: 2.6)
                }
        }
        .frame(height: 240)
        .accessibilityHidden(true)
    }
}

#Preview {
    ProtocolTrackerIntroView(stackStore: ProtocolStackPreferenceStore(userId: "preview"), onFinish: {})
}

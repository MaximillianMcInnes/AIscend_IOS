//
//  CendiIntroView.swift
//  AIscend
//
//  The one-time hello from Cendi after sign in: who it is, what it does, and one
//  real choice (the user's focus, prefilled from onboarding when they already
//  answered). Users who met Cendi on the first onboarding screen get a "you made
//  it" welcome instead of a second introduction. Three taps, skippable at any
//  point, and it hands straight into a first action.
//

import SwiftUI
import UIKit

struct CendiIntroView: View {
    let initialFocus: EntryOutcomeGoal?
    let name: String?
    /// `startsFirstAction` is false when the user skipped.
    let onFinish: (_ focus: EntryOutcomeGoal?, _ startsFirstAction: Bool) -> Void

    private enum Moment: Int, CaseIterable {
        case hello
        case role
        case focus
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var moment: Moment = .hello
    @State private var focus: EntryOutcomeGoal?
    @State private var mood: AIscendMascot.Mood = .happy
    @State private var tapCount = 0
    @State private var tapLine: String?
    @State private var moodTask: Task<Void, Never>?
    @State private var appeared = false
    @State private var showsRolePoints = false
    /// True when Cendi already said hi on the first onboarding screen.
    private let metBefore = CendiCompanionStore.metDuringOnboarding()

    private struct RolePoint: Identifiable {
        let symbol: String
        let title: String
        let detail: String
        var id: String { title }
    }

    private static let rolePoints = [
        RolePoint(symbol: "checkmark.circle.fill", title: "One small step a day", detail: "I’ll point you at the easiest win first. No guilt trips."),
        RolePoint(symbol: "sparkles", title: "Real wins only", detail: "I cheer for what you actually do, never made-up progress."),
        RolePoint(symbol: "camera.viewfinder", title: "Progress you can see", detail: "Your scans and photos, side by side over time.")
    ]

    private let columns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]

    init(
        initialFocus: EntryOutcomeGoal?,
        name: String? = nil,
        onFinish: @escaping (_ focus: EntryOutcomeGoal?, _ startsFirstAction: Bool) -> Void
    ) {
        self.initialFocus = initialFocus
        let trimmedName = name?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.name = trimmedName?.isEmpty == false ? trimmedName : nil
        self.onFinish = onFinish
        _focus = State(initialValue: initialFocus)
    }

    var body: some View {
        ZStack {
            AIscendBackdrop()
                .ignoresSafeArea()
            RadialGradient(
                colors: [AIscendTheme.Colors.accentPrimary.opacity(0.28), .clear],
                center: .center,
                startRadius: 10,
                endRadius: 280
            )
            .offset(y: moment == .focus ? -250 : -110)
            .ignoresSafeArea()
            .allowsHitTesting(false)

            VStack(spacing: 0) {
                topBar
                Spacer(minLength: 12)

                CendiView(
                    mood: mood,
                    size: mascotSize,
                    wavesOnAppear: true,
                    onTap: cendiTapped
                )
                .accessibilityIdentifier("cendi-intro-mascot")

                tapReply
                    .frame(height: 30)

                copy
                    .id(moment)
                    .transition(textTransition)

                if moment == .role {
                    rolePointList
                        .padding(.top, 20)
                        .transition(.opacity)
                }

                if moment == .focus {
                    focusPicker
                        .padding(.top, 18)
                        .transition(.opacity)
                }

                Spacer(minLength: 16)
                primaryButton
            }
            .padding(.horizontal, AIscendTheme.Spacing.screenInset)
            .padding(.bottom, 12)
            .opacity(appeared ? 1 : 0)
        }
        .preferredColorScheme(.dark)
        .accessibilityAddTraits(.isModal)
        .accessibilityIdentifier("cendi-intro")
        .onAppear {
            withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .easeOut(duration: 0.45)) {
                appeared = true
            }
            if metBefore {
                // Reunion: Cendi is clearly pleased you made it through sign in.
                setMood(.celebrating, thenHappyAfter: 1.6)
            }
        }
        .onDisappear { moodTask?.cancel() }
    }

    // MARK: - Pieces

    private var topBar: some View {
        HStack {
            HStack(spacing: 6) {
                ForEach(Moment.allCases, id: \.self) { item in
                    Capsule()
                        .fill(item.rawValue <= moment.rawValue ? AIscendTheme.Colors.accentGlow : Color.white.opacity(0.16))
                        .frame(width: item == moment ? 22 : 8, height: 8)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Step \(moment.rawValue + 1) of \(Moment.allCases.count)")

            Spacer()

            Button("Skip") {
                AIscendHaptics.lightTap()
                onFinish(focus, false)
            }
            .font(.system(size: 15, weight: .semibold, design: .rounded))
            .foregroundStyle(AIscendTheme.Colors.textSecondary)
            .frame(minWidth: 44, minHeight: 44)
            .accessibilityHint("Closes the introduction")
            .accessibilityIdentifier("cendi-intro-skip")
        }
        .padding(.top, 8)
    }

    @ViewBuilder
    private var tapReply: some View {
        if let tapLine {
            Text(tapLine)
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.accentGlow)
                .transition(.opacity)
                .id(tapLine)
        }
    }

    @ViewBuilder
    private var copy: some View {
        switch moment {
        case .hello:
            if metBefore {
                textBlock(
                    title: name.map { "You made it, \($0)!" } ?? "You made it!",
                    subtitle: "Your account’s set, so now I can remember every win with you."
                )
            } else {
                textBlock(title: "Hey, I’m Cendi.", subtitle: "Small companion. Big plans for you.")
            }
        case .role:
            textBlock(
                title: "Here’s how I’ll help.",
                subtitle: "Your goals, turned into little daily wins."
            )
        case .focus:
            textBlock(
                title: "What are we working toward first?",
                subtitle: initialFocus == nil
                    ? "Pick the one that matters most right now."
                    : "You picked this earlier. Keep it or switch."
            )
        }
    }

    private var mascotSize: CGFloat {
        switch moment {
        case .hello: 168
        case .role: 116
        case .focus: 104
        }
    }

    private var rolePointList: some View {
        VStack(spacing: 10) {
            ForEach(Array(Self.rolePoints.enumerated()), id: \.element.id) { index, point in
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: point.symbol)
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(AIscendTheme.Colors.accentPrimary.opacity(0.18)))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(point.title)
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        Text(point.detail)
                            .font(.system(size: 14, weight: .medium, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .padding(12)
                .background(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(Color.white.opacity(0.06))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
                )
                .opacity(showsRolePoints ? 1 : 0)
                .offset(y: showsRolePoints || reduceMotion ? 0 : 14)
                .animation(
                    reduceMotion
                        ? .easeOut(duration: 0.2)
                        : .spring(response: 0.5, dampingFraction: 0.82).delay(0.15 + Double(index) * 0.12),
                    value: showsRolePoints
                )
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: 420)
        .onAppear { showsRolePoints = true }
        .onDisappear { showsRolePoints = false }
    }

    private var titleSize: CGFloat {
        switch moment {
        case .hello: 32
        case .role: 28
        case .focus: 26
        }
    }

    private func textBlock(title: String, subtitle: String) -> some View {
        VStack(spacing: 10) {
            Text(title)
                .font(.system(size: titleSize, weight: .heavy, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
            Text(subtitle)
                .font(.system(size: 17, weight: .medium, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: 360)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private var focusPicker: some View {
        VStack(spacing: 14) {
            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(EntryOutcomeGoal.allCases) { goal in
                    focusChip(goal)
                }
            }

            if let focus {
                VStack(alignment: .leading, spacing: 6) {
                    Text(CendiDialogue.focusResponse(focus))
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    Label("First up: one small step from today’s routine.", systemImage: "arrow.forward.circle.fill")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .background(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(Color.white.opacity(0.07))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(AIscendTheme.Colors.accentGlow.opacity(0.3), lineWidth: 1)
                )
                .id(focus)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Cendi: \(CendiDialogue.focusResponse(focus)) First up: one small step from today’s routine.")
            }
        }
    }

    private func focusChip(_ goal: EntryOutcomeGoal) -> some View {
        let isSelected = focus == goal
        return Button {
            choose(goal)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: goal.symbol)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(isSelected ? .white : AIscendTheme.Colors.accentGlow)
                    .frame(width: 18)
                Text(goal.shortTitle)
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 50)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(isSelected ? AnyShapeStyle(EntryOnboardingStyle.primaryGradient) : AnyShapeStyle(Color.white.opacity(0.06)))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(isSelected ? Color.white.opacity(0.25) : AIscendTheme.Colors.borderSubtle, lineWidth: 1)
            )
        }
        .buttonStyle(PressableScaleButtonStyle())
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("cendi-focus-\(goal.rawValue)")
    }

    private var primaryButton: some View {
        let title: String = switch moment {
        case .hello: metBefore ? "Let’s go" : "Hey, Cendi"
        case .role: "Let’s do this"
        case .focus: "Start with Cendi"
        }
        let isEnabled = moment != .focus || focus != nil

        return Button(action: advance) {
            Text(title)
                .font(.system(size: 19, weight: .bold, design: .rounded))
                .foregroundStyle(.white.opacity(isEnabled ? 1 : 0.5))
                .frame(maxWidth: .infinity)
                .frame(height: 60)
                .background(
                    Capsule(style: .continuous)
                        .fill(isEnabled ? EntryOnboardingStyle.primaryGradient : EntryOnboardingStyle.disabledGradient)
                        .shadow(color: EntryOnboardingStyle.purple.opacity(isEnabled ? 0.4 : 0), radius: 22, y: 10)
                )
                .overlay(Capsule(style: .continuous).stroke(Color.white.opacity(0.16), lineWidth: 1))
                .contentTransition(.opacity)
        }
        .buttonStyle(PressableScaleButtonStyle())
        .disabled(!isEnabled)
        .animation(.easeOut(duration: 0.2), value: isEnabled)
        .accessibilityIdentifier("cendi-intro-primary")
    }

    private var textTransition: AnyTransition {
        reduceMotion
            ? .opacity
            : .asymmetric(
                insertion: .opacity.combined(with: .offset(y: 14)),
                removal: .opacity.combined(with: .offset(y: -10))
            )
    }

    // MARK: - Actions

    private func advance() {
        switch moment {
        case .hello:
            AIscendHaptics.selection()
            go(to: .role)
            // Cendi thinks for a beat before explaining what it's for.
            setMood(.thinking, thenHappyAfter: 0.9)
        case .role:
            AIscendHaptics.selection()
            go(to: .focus)
            if focus != nil { setMood(.celebrating, thenHappyAfter: 1.1) }
        case .focus:
            guard let focus else { return }
            AIscendHaptics.success()
            onFinish(focus, true)
        }
    }

    private func choose(_ goal: EntryOutcomeGoal) {
        guard focus != goal else { return }
        AIscendHaptics.selection()
        withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.38, dampingFraction: 0.82)) {
            focus = goal
        }
        setMood(.celebrating, thenHappyAfter: 1.1)
    }

    private func go(to next: Moment) {
        tapLine = nil
        withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.5, dampingFraction: 0.86)) {
            moment = next
        }
    }

    private func setMood(_ newMood: AIscendMascot.Mood, thenHappyAfter delay: Double) {
        moodTask?.cancel()
        mood = newMood
        moodTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            mood = .happy
        }
    }

    private func cendiTapped() {
        let line = CendiDialogue.tapLine(tapCount)
        tapCount += 1
        withAnimation(.easeOut(duration: 0.2)) { tapLine = line }
        UIAccessibility.post(notification: .announcement, argument: line)
    }
}

#Preview {
    CendiIntroView(initialFocus: .confidence) { _, _ in }
}

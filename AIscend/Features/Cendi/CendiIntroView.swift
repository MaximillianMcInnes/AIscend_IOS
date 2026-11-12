//
//  CendiIntroView.swift
//  AIscend
//
//  The one-time hello from Cendi after sign in: who it is, what it can actually
//  help with (tied to the goals picked in onboarding), how data is handled, and
//  one real choice (the focus, prefilled from onboarding). Users who met Cendi on
//  the first onboarding screen get a "you made it" welcome instead of a second
//  introduction. Four taps, skippable at any point, ending in a first action.
//
//  Every privacy line below was checked against the code on 2026-11-03
//  (sleep backup line 2026-11-12): sleep logs live in UserDefaults and are copied
//  to Users/{uid}/localBackups by AccountBackup; Cendi's memory stays in
//  UserDefaults only; face photos upload
//  only after the scan consent sheet (ScanFaceDataConsentCopy); Apple Health
//  reads stay on device (HealthDataManager); sleep screens pause session replay.
//  Change the copy if any of those change. No claims about encryption.
//

import SwiftUI
import UIKit

/// Where the intro hands off. Nil when the user skipped.
enum CendiIntroFirstAction: String {
    case routine
    case sleep
}

struct CendiIntroView: View {
    let initialFocus: EntryOutcomeGoal?
    let name: String?
    /// Every outcome goal picked in onboarding.
    let goals: [EntryOutcomeGoal]
    /// The face areas picked in onboarding (skin, jawline…).
    let focusAreas: [AnalysisGoal]
    let onFinish: (_ focus: EntryOutcomeGoal?, _ firstAction: CendiIntroFirstAction?) -> Void

    private enum Moment: Int, CaseIterable {
        case hello
        case role
        case privacy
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
        /// The onboarding goal this helps with, when the user picked one it fits.
        var linkedGoal: String?
        var id: String { title }
    }

    /// What Cendi can really do today. Nutrition is Apple Health calories only, so it says so.
    private var rolePoints: [RolePoint] {
        let areas = focusAreas.prefix(2).map(\.title).joined(separator: " and ")
        let appearanceGoal = goals.first { $0 == .appearance || $0 == .dating }
        let habitGoal = goals.first { [.confidence, .career, .socialLife, .overallLife].contains($0) }
        return [
            RolePoint(
                symbol: "checkmark.circle.fill",
                title: "Daily habits",
                detail: "Today’s routine in small steps. I cheer for what you actually do, never made-up progress.",
                linkedGoal: habitGoal?.shortTitle
            ),
            RolePoint(
                symbol: "face.smiling.inverse",
                title: "Aesthetics",
                detail: areas.isEmpty
                    ? "Face scans and a skin care routine built from your photos. Some parts are Premium."
                    : "Face scans focused on \(areas), plus skin care. Some parts are Premium.",
                linkedGoal: appearanceGoal?.shortTitle
            ),
            RolePoint(
                symbol: "moon.zzz.fill",
                title: "Sleep",
                detail: "Log your nights, plan a wind-down, and turn on bedtime reminders if you want them."
            ),
            RolePoint(
                symbol: "book.fill",
                title: "Learn",
                detail: "Short lessons on sleep, skin, smile care and grooming, sources linked. I’m an app character, not a doctor or dentist."
            ),
            RolePoint(
                symbol: "fork.knife",
                title: "Nutrition",
                detail: "Calories from Apple Health if you connect it. I don’t track meals myself."
            )
        ]
    }

    private struct PrivacyPoint: Identifiable {
        let symbol: String
        let text: String
        var id: String { text }
    }

    private static let privacyPoints = [
        PrivacyPoint(symbol: "iphone", text: "Sleep logs, notes and your sleep schedule are saved on this iPhone and backed up to your AIscend account, so they come back on a new phone. What I remember about you stays on this iPhone."),
        PrivacyPoint(symbol: "camera.fill", text: "Face scan photos are uploaded for analysis only after you agree on the consent screen. Some are checked by OpenAI to make sure they’re real."),
        PrivacyPoint(symbol: "heart.fill", text: "Apple Health is read only if you allow it, and isn’t sent to AIscend’s servers."),
        PrivacyPoint(symbol: "chart.bar.fill", text: "AIscend collects usage analytics, like which features you use, to improve the app. Sleep times and notes aren’t included."),
        PrivacyPoint(symbol: "trash.fill", text: "You can delete sleep data and its backup in Sleep, or your whole account in Profile.")
    ]

    private let columns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]

    init(
        initialFocus: EntryOutcomeGoal?,
        name: String? = nil,
        goals: [EntryOutcomeGoal] = [],
        focusAreas: [AnalysisGoal] = [],
        onFinish: @escaping (_ focus: EntryOutcomeGoal?, _ firstAction: CendiIntroFirstAction?) -> Void
    ) {
        self.initialFocus = initialFocus
        self.goals = goals
        self.focusAreas = focusAreas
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

                // Scrolls only when the text is large or the phone is small.
                if moment == .role {
                    ScrollView(showsIndicators: false) { rolePointList }
                        .scrollBounceBehavior(.basedOnSize)
                        .padding(.top, 16)
                        .transition(.opacity)
                }

                if moment == .privacy {
                    ScrollView(showsIndicators: false) { privacyList }
                        .scrollBounceBehavior(.basedOnSize)
                        .padding(.top, 16)
                        .transition(.opacity)
                }

                if moment == .focus {
                    focusPicker
                        .padding(.top, 18)
                        .transition(.opacity)
                }

                Spacer(minLength: 16)
                primaryButton
                if moment == .focus {
                    Button {
                        AIscendHaptics.selection()
                        onFinish(focus, .sleep)
                    } label: {
                        Text("Or set up sleep with me first")
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.accentGlow)
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("cendi-intro-sleep")
                }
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
                onFinish(focus, nil)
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
                subtitle: goals.isEmpty
                    ? "Your goals, turned into little daily wins."
                    : "You told me: \(goals.prefix(3).map(\.shortTitle).joined(separator: ", ")). Here’s what I can do about it."
            )
        case .privacy:
            textBlock(
                title: "Your data, plainly.",
                subtitle: "What stays on your phone and what doesn’t."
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
        case .role, .privacy: 84
        case .focus: 104
        }
    }

    private var rolePointList: some View {
        VStack(spacing: 10) {
            ForEach(Array(rolePoints.enumerated()), id: \.element.id) { index, point in
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: point.symbol)
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(AIscendTheme.Colors.accentPrimary.opacity(0.18)))
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(point.title)
                                .font(.system(size: 16, weight: .bold, design: .rounded))
                                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            if let linkedGoal = point.linkedGoal {
                                Text("For \(linkedGoal.lowercased())")
                                    .font(.system(size: 11, weight: .bold, design: .rounded))
                                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(AIscendTheme.Colors.accentPrimary.opacity(0.22)))
                                    .lineLimit(1)
                            }
                        }
                        Text(point.detail)
                            .font(.system(size: 14, weight: .medium, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .padding(10)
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

    private var privacyList: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Self.privacyPoints) { point in
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: point.symbol)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(AIscendTheme.Colors.accentPrimary.opacity(0.18)))
                        .accessibilityHidden(true)
                    Text(point.text)
                        .font(.system(size: 14, weight: .medium, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
            }
            if let url = URL(string: "https://aiscend.co.uk/privacy") {
                Link(destination: url) {
                    Label("Read the full Privacy Policy", systemImage: "arrow.up.right.square")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                        .frame(minHeight: 44)
                }
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.06)))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1))
        .frame(maxWidth: 420)
        .accessibilityIdentifier("cendi-intro-privacy")
    }

    private var titleSize: CGFloat {
        switch moment {
        case .hello: 32
        case .role, .privacy: 26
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
        case .role: "Sounds good"
        case .privacy: "Got it"
        case .focus: "Start today’s routine"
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
            go(to: .privacy)
            setMood(.curious, thenHappyAfter: 1.2)
        case .privacy:
            AIscendHaptics.selection()
            go(to: .focus)
            if focus != nil { setMood(.celebrating, thenHappyAfter: 1.1) }
        case .focus:
            guard let focus else { return }
            AIscendHaptics.success()
            onFinish(focus, .routine)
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
    CendiIntroView(initialFocus: .confidence, goals: [.confidence, .appearance], focusAreas: [.skin, .jawline]) { _, _ in }
}

//
//  ActionFirstGrowthOnboarding.swift
//  AIscend
//

import SwiftUI

enum StarterGrowthActionCatalog {
    static func actions(for goal: AnalysisGoal?) -> [GrowthAction] {
        actions(for: nil, analysisGoal: goal)
    }

    static func actions(
        for outcomeGoal: EntryOutcomeGoal?,
        analysisGoal: AnalysisGoal?
    ) -> [GrowthAction] {
        let recommended: StarterDefinition = if let outcomeGoal {
            switch outcomeGoal {
            case .confidence:
                StarterDefinition(id: "presence_reset", domain: .facialAesthetics, title: "Complete a presence reset", detail: "Stand tall, let your shoulders settle, take five slow breaths, and name one thing you handled well today.", seconds: 90)
            case .appearance:
                StarterDefinition(id: "grooming_reset", domain: .style, title: "Complete one grooming reset", detail: "Choose one visible detail you control today and finish it with care.", seconds: 90)
            case .dating:
                StarterDefinition(id: "photo_signal_check", domain: .style, title: "Improve one photo signal", detail: "Check one recent photo for clear light, relaxed posture, and a clean background. Pick one controllable change.", seconds: 90)
            case .socialLife:
                StarterDefinition(id: "social_presence_reset", domain: .facialAesthetics, title: "Practice a social presence reset", detail: "Relax your posture, look up from the screen, and rehearse one warm opening question you can use today.", seconds: 90)
            case .career:
                StarterDefinition(id: "professional_signal_reset", domain: .style, title: "Sharpen one professional signal", detail: "Choose one controllable detail—outfit, grooming, posture, or workspace—and make it intentional.", seconds: 120)
            case .overallLife:
                StarterDefinition(id: "environment_reset", domain: .style, title: "Prepare tomorrow’s first step", detail: "Put one item you need for your routine beside its cue.", seconds: 90)
            }
        } else {
            switch analysisGoal {
        case .skin:
            StarterDefinition(id: "skin_reset", domain: .skin, title: "Do a gentle skin reset", detail: "Rinse or gently cleanse, then use your usual simple moisturiser if it already suits you.", seconds: 120)
        case .hair:
            StarterDefinition(id: "hair_reset", domain: .hair, title: "Set your hair for today", detail: "Comb or arrange your hair, then note one change that makes it easier to repeat.", seconds: 90)
        case .eyes:
            StarterDefinition(id: "eye_break", domain: .facialAesthetics, title: "Take a focused eye break", detail: "Look into the distance, blink gently, and relax screen tension for one minute.", seconds: 60)
        case .jawline:
            StarterDefinition(id: "posture_reset", domain: .facialAesthetics, title: "Reset posture and jaw tension", detail: "Stand tall, let your shoulders settle, and keep your jaw comfortably relaxed.", seconds: 90)
        case .symmetry:
            StarterDefinition(id: "alignment_reset", domain: .facialAesthetics, title: "Practice a balanced posture reset", detail: "Set both feet evenly, relax your shoulders, and take five slow breaths.", seconds: 90)
        case .overallAttractiveness, nil:
            StarterDefinition(id: "grooming_reset", domain: .style, title: "Complete one grooming reset", detail: "Choose one visible detail you control today and finish it with care.", seconds: 90)
            }
        }
        let alternatives = [
            StarterDefinition(id: "posture_reset", domain: .facialAesthetics, title: "Reset posture and jaw tension", detail: "Let your shoulders settle and keep your jaw relaxed. Rest your tongue gently without pressing or clenching; stop if uncomfortable.", seconds: 60),
            StarterDefinition(id: "water_setup", domain: .nutrition, title: "Prepare your next glass of water", detail: "Fill a glass or bottle and place it where your next routine begins.", seconds: 60),
            StarterDefinition(id: "environment_reset", domain: .style, title: "Prepare tomorrow’s first step", detail: "Put one item you need for your routine beside its cue.", seconds: 90)
        ]
        return ([recommended] + alternatives)
            .reduce(into: [StarterDefinition]()) { values, item in
                if !values.contains(where: { $0.id == item.id }) { values.append(item) }
            }
            .prefix(3)
            .map(makeAction)
    }

    private struct StarterDefinition {
        let id: String
        let domain: GrowthDomain
        let title: String
        let detail: String
        let seconds: Int
    }

    private static func makeAction(_ value: StarterDefinition) -> GrowthAction {
        let criteria = GrowthCompletionCriteria(kind: .acknowledgement)
        let variant = GrowthActionVariant(
            title: "Starter action",
            description: value.detail,
            estimatedDurationSeconds: value.seconds,
            completionCriteria: criteria
        )
        return GrowthAction(
            id: "starter|\(value.id)",
            userID: "pending",
            domain: value.domain,
            title: value.title,
            description: value.detail,
            estimatedDurationSeconds: value.seconds,
            priority: .core,
            difficulty: .veryLow,
            actionType: .routine,
            completionCriteria: criteria,
            source: "action_first_onboarding",
            reason: "A short, meaningful action creates real evidence before account creation.",
            minimumVersion: variant,
            lightVersion: variant,
            fullVersion: variant,
            xpReward: 10,
            countsTowardDailyContinuity: true,
            isMeaningfulGrowthAction: true
        )
    }
}

struct EntryGrowthIntroPage: View {
    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 24) {
                AIscendBadge(title: "Your first win", symbol: "bolt.fill", style: .accent)
                Text("Finish with something real")
                    .font(.system(size: 38, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
                Text("We’ll use your answers, connect one useful action to a cue you already encounter, and complete it before sign in.")
                    .font(.title3)
                    .foregroundStyle(Color.white.opacity(0.72))
                    .fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: 14) {
                    introRow("A cue you choose", symbol: "location.circle.fill")
                    introRow("A small meaningful response", symbol: "checkmark.circle.fill")
                    introRow("Truthful progress and a clear next action", symbol: "chart.line.uptrend.xyaxis")
                }
                .padding(20)
                .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            }
            .padding(.horizontal, 24)
            .padding(.top, 36)
        }
    }

    private func introRow(_ title: String, symbol: String) -> some View {
        Label(title, systemImage: symbol)
            .font(.headline)
            .foregroundStyle(.white)
            .frame(minHeight: 44)
    }
}

struct EntryStarterActionPage: View {
    let actions: [GrowthAction]
    @Binding var selectedAction: GrowthAction?
    @Binding var isCompleted: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The one mirror check the user copies; no option list to pick from. Three taps, so the
    /// whole action fits in about 20 seconds.
    private let mirrorSteps: [(symbol: String, text: String)] = [
        ("mouth", "Lips closed, teeth lightly together"),
        ("arrow.up.to.line", "Press your whole tongue to the roof of your mouth"),
        ("eye", "Check your jaw and chin in the mirror")
    ]

    /// Steps ticked off while copying the demo. All four completes the action.
    @State private var checked: Set<Int> = []

    private var nextStep: Int? {
        mirrorSteps.indices.first { !checked.contains($0) }
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Fix your tongue posture")
                        .font(.system(size: 31, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Grab a mirror. Watch once, then copy it. About 20 seconds.")
                        .font(.system(size: 16, weight: .medium, design: .rounded))
                        .foregroundStyle(Color.white.opacity(0.66))
                        .fixedSize(horizontal: false, vertical: true)
                }

                EntryMewingDemoCard(isComplete: isCompleted)

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Label(isCompleted ? "Done. Hold it through the day" : "Now copy it", systemImage: isCompleted ? "checkmark.seal.fill" : "hand.tap.fill")
                            .font(.system(size: 15, weight: .heavy, design: .rounded))
                            .foregroundStyle(isCompleted ? EntryOnboardingStyle.mint : .white)
                        Spacer(minLength: 0)
                        Text("\(checked.count)/\(mirrorSteps.count)")
                            .font(.system(size: 13, weight: .black, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(Color.white.opacity(0.5))
                            .fallingDigits()
                    }
                    .padding(.horizontal, 4)
                    .padding(.bottom, 2)

                    ForEach(Array(mirrorSteps.enumerated()), id: \.offset) { index, step in
                        stepRow(index: index, step: step)
                    }
                }
                .padding(14)
                .background(Color.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(isCompleted ? EntryOnboardingStyle.mint.opacity(0.4) : Color.white.opacity(0.08))
                )
            }
            .padding(.horizontal, 22)
            .padding(.top, 14)
            // Clears the footer's fade, so the last step never sits under it.
            .padding(.bottom, 56)
        }
        .scrollBounceBehavior(.basedOnSize)
        .onAppear {
            if isCompleted { checked = Set(mirrorSteps.indices) }
        }
        .task {
            // The page is now the tongue-posture action only; record that one.
            let posture = actions.first { $0.title.localizedCaseInsensitiveContains("posture") } ?? actions.first
            if selectedAction?.id != posture?.id {
                selectedAction = posture
            }
        }
    }

    private func stepRow(index: Int, step: (symbol: String, text: String)) -> some View {
        let isDone = checked.contains(index)
        let isNext = index == nextStep
        return Button {
            toggle(index)
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(isDone ? EntryOnboardingStyle.mint : EntryOnboardingStyle.purple.opacity(isNext ? 0.32 : 0.16))
                    if isDone {
                        Image(systemName: "checkmark")
                            .font(.system(size: 13, weight: .black))
                            .foregroundStyle(Color(hex: "100822"))
                            .transition(.scale(scale: 0.4).combined(with: .opacity))
                    } else {
                        Image(systemName: step.symbol)
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(EntryOnboardingStyle.purpleSoft)
                    }
                }
                .frame(width: 36, height: 36)

                Text(step.text)
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(.white.opacity(isDone ? 0.6 : 1))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(isNext ? EntryOnboardingStyle.purple.opacity(0.12) : .clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(isNext ? EntryOnboardingStyle.purpleSoft.opacity(0.45) : .clear, lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(EntryOnboardingTactileButtonStyle())
        .disabled(isCompleted)
        .accessibilityLabel("Step \(index + 1): \(step.text)")
        .accessibilityValue(isDone ? "Done" : "Not done")
        .accessibilityHint(isCompleted ? "" : "Marks this step as done")
        .accessibilityIdentifier(index == mirrorSteps.count - 1 ? "growth-onboarding-complete-action" : "growth-onboarding-step-\(index)")
    }

    private func toggle(_ index: Int) {
        guard selectedAction != nil, !isCompleted else { return }
        withAnimation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.75)) {
            if checked.contains(index) { checked.remove(index) } else { checked.insert(index) }
        }
        guard checked.count == mirrorSteps.count else {
            EntryOnboardingHaptics.selection()
            return
        }
        withAnimation(reduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.75)) { isCompleted = true }
        EntryOnboardingHaptics.success()
    }
}

struct EntryStarterProgressPage: View {
    let action: GrowthAction?
    let onFinished: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var celebrates = false

    var body: some View {
        ZStack {
            EntryCelebrationConfetti(isActive: celebrates && !reduceMotion)

            VStack(spacing: 24) {
                Spacer()
                CendiView(mood: .celebrating, size: 170, event: celebrates ? CendiEvent(.routineComplete, id: "first-step") : nil, isInteractive: false)
                    .scaleEffect(celebrates || reduceMotion ? 1 : 0.76)
                    .accessibilityHidden(true)
                Text("You’ve taken your first step to a newer you!")
                    .font(.system(size: 32, weight: .black, design: .rounded))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.white)
                Text("Tongue posture fixed")
                    .font(.headline)
                    .foregroundStyle(Color.white.opacity(0.78))
                    .multilineTextAlignment(.center)
                Text("Keep it there through the day. Next, tell us what you think of your first AIscend experience.")
                    .font(.body)
                    .foregroundStyle(Color.white.opacity(0.62))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
            }
            .padding(.horizontal, 28)
        }
        .task {
            if reduceMotion {
                celebrates = true
            } else {
                withAnimation(.spring(response: 0.52, dampingFraction: 0.72)) {
                    celebrates = true
                }
            }

            try? await Task.sleep(for: .seconds(2.6))
            guard !Task.isCancelled else { return }
            onFinished()
        }
    }
}

/// The real mewing cross-section, framed as the first action's demonstration.
private struct EntryMewingDemoCard: View {
    let isComplete: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Matches the animation's own clock (it starts when it appears), so the caption and the
    /// tongue stay on the same step.
    @State private var startDate: Date?

    /// One caption at a time: the shared animation's own caption cross-fades two lines on top
    /// of each other, so it's hidden here and the current step is swapped in without a fade.
    private var stageCaption: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { timeline in
            let index = stageIndex(at: timeline.date)
            let stage = MewingTongueAnimationView.stages[index]
            VStack(spacing: 3) {
                Text("\(index + 1) · \(stage.caption)")
                    .font(.system(size: 14, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Text(stage.detail)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.6))
            }
            .multilineTextAlignment(.center)
            .lineLimit(2)
            .minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity, minHeight: 44)
            .transaction { $0.animation = nil }
        }
        .onAppear { startDate = .now }
        .onDisappear { startDate = nil }
        .accessibilityHidden(true)
    }

    private func stageIndex(at date: Date) -> Int {
        let cycle = MewingTongueAnimationView.cycleDuration
        guard !reduceMotion, let startDate else {
            return MewingTongueAnimationView.state(at: reduceMotion ? cycle * 0.6 : 0).stageIndex
        }
        let time = max(date.timeIntervalSince(startDate) - MewingTongueAnimationView.startDelay, 0)
        return MewingTongueAnimationView.state(at: time).stageIndex
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: isComplete ? "checkmark.seal.fill" : "play.circle.fill")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(isComplete ? EntryOnboardingStyle.mint : EntryOnboardingStyle.purpleSoft)
                Text(isComplete ? "Hold it like this through the day" : "Watch, then copy it")
                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Spacer(minLength: 0)
                Text("Mewing")
                    .font(.system(size: 11, weight: .black, design: .rounded))
                    .tracking(1.2)
                    .foregroundStyle(EntryOnboardingStyle.purpleSoft)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(EntryOnboardingStyle.purple.opacity(0.18)))
            }

            MewingTongueAnimationView(accent: EntryOnboardingStyle.purpleSoft, showsCaption: false)
                .frame(maxWidth: 240)
                .frame(maxWidth: .infinity)

            stageCaption
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(LinearGradient(colors: [EntryOnboardingStyle.purple.opacity(0.14), Color.white.opacity(0.04)], startPoint: .top, endPoint: .bottom))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(isComplete ? EntryOnboardingStyle.mint.opacity(0.4) : Color.white.opacity(0.08))
        )
    }
}

private struct EntryCelebrationConfetti: View {
    let isActive: Bool

    var body: some View {
        GeometryReader { proxy in
            ForEach(0..<22, id: \.self) { index in
                Capsule(style: .continuous)
                    .fill(confettiColor(index))
                    .frame(width: index.isMultiple(of: 3) ? 7 : 5, height: 13)
                    .rotationEffect(.degrees(isActive ? Double(index * 47 + 220) : Double(index * 11)))
                    .position(
                        x: proxy.size.width * CGFloat((index * 37) % 100) / 100,
                        y: isActive ? proxy.size.height + 24 : -24
                    )
                    .animation(
                        .easeIn(duration: 1.7 + Double(index % 4) * 0.18)
                            .delay(Double(index % 7) * 0.05),
                        value: isActive
                    )
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func confettiColor(_ index: Int) -> Color {
        switch index % 4 {
        case 0: EntryOnboardingStyle.purpleSoft
        case 1: EntryOnboardingStyle.cyan
        case 2: EntryOnboardingStyle.mint
        default: .white
        }
    }
}

/// A concise, personalized payoff after the longer setup journey. This
/// replaces the former six-page action-first ending without inventing scores
/// or outcomes before the user's first scan.
struct EntryPersonalizedValueRevealPage: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let name: String
    let outcomeGoals: Set<EntryOutcomeGoal>
    let analysisGoals: [AnalysisGoal]
    let dedicationMinutes: Int

    @State private var reveal = false
    @State private var orbiting = false

    private var title: String {
        name.isEmpty ? "Your Ascension starts here" : "\(name), your Ascension starts here"
    }

    private var focusSummary: String {
        let outcomes = outcomeGoals.ordered.prefix(2).map(\.shortTitle)
        if !outcomes.isEmpty {
            return outcomes.joined(separator: " + ")
        }

        let focuses = analysisGoals.prefix(2).map(\.shortTitle)
        return focuses.isEmpty ? "Your priorities" : focuses.joined(separator: " + ")
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 14) {
                hero

                VStack(spacing: 8) {
                    valueRow(
                        symbol: "viewfinder",
                        tint: EntryOnboardingStyle.cyan,
                        title: "See your real baseline",
                        detail: "A private scan finds your starting focus."
                    )
                    valueRow(
                        symbol: "wand.and.stars",
                        tint: EntryOnboardingStyle.purpleSoft,
                        title: "Know what to do next",
                        detail: "Follow a realistic \(max(dedicationMinutes, 5))-minute framework."
                    )
                    valueRow(
                        symbol: "chart.line.uptrend.xyaxis",
                        tint: EntryOnboardingStyle.mint,
                        title: "Turn effort into proof",
                        detail: "Compare real changes over time."
                    )
                }
                .opacity(reveal ? 1 : 0)
                .offset(y: reveal ? 0 : 20)

                HStack(spacing: 8) {
                    Image(systemName: "lock.shield.fill")
                        .foregroundStyle(EntryOnboardingStyle.mint)
                        .accessibilityHidden(true)
                    Text("Your photos stay private and you choose what to share.")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(Color.white.opacity(0.60))
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 1)
                .opacity(reveal ? 1 : 0)
            }
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 22)
            .padding(.top, 6)
            .padding(.bottom, 18)
        }
        .scrollBounceBehavior(.basedOnSize)
        .accessibilityIdentifier("entry-onboarding-value-reveal")
        .onAppear(perform: startReveal)
    }

    private var hero: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(EntryOnboardingStyle.purple.opacity(0.20))
                    .frame(width: 92, height: 92)
                    .blur(radius: 10)

                Circle()
                    .stroke(
                        AngularGradient(
                            colors: [
                                EntryOnboardingStyle.purpleSoft.opacity(0.16),
                                EntryOnboardingStyle.cyan,
                                EntryOnboardingStyle.mint,
                                EntryOnboardingStyle.purpleSoft.opacity(0.16)
                            ],
                            center: .center
                        ),
                        style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [3, 9])
                    )
                    .frame(width: 82, height: 82)
                    .rotationEffect(.degrees(orbiting ? 360 : 0))

                Circle()
                    .fill(
                        LinearGradient(
                            colors: [Color.white.opacity(0.18), EntryOnboardingStyle.purple.opacity(0.20)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 58, height: 58)
                    .overlay(Circle().stroke(Color.white.opacity(0.16), lineWidth: 1))

                Image(systemName: "arrow.up.right")
                    .font(.system(size: 24, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .shadow(color: EntryOnboardingStyle.purpleSoft.opacity(0.70), radius: 12)
            }
            .scaleEffect(reveal ? 1 : 0.82)
            .opacity(reveal ? 1 : 0)
            .accessibilityHidden(true)

            VStack(spacing: 6) {
                Text("YOUR PERSONAL ASCENSION")
                    .font(.system(size: 11, weight: .black, design: .rounded))
                    .tracking(1.8)
                    .foregroundStyle(EntryOnboardingStyle.purpleSoft)

                Text(title)
                    .font(.system(size: 27, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                Text("Scan privately. Know what to do. See what changes.")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.64))
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .opacity(reveal ? 1 : 0)
            .offset(y: reveal ? 0 : 14)

            Text(focusSummary)
                .font(.system(size: 12, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .padding(.horizontal, 15)
                .frame(minHeight: 30)
                .background(
                    Capsule(style: .continuous)
                        .fill(EntryOnboardingStyle.purple.opacity(0.18))
                )
                .overlay(
                    Capsule(style: .continuous)
                        .stroke(EntryOnboardingStyle.purpleSoft.opacity(0.38), lineWidth: 1)
                )
                .opacity(reveal ? 1 : 0)
        }
        .padding(.vertical, 13)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color.white.opacity(0.085), EntryOnboardingStyle.purple.opacity(0.08)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .stroke(
                    LinearGradient(
                        colors: [Color.white.opacity(0.20), EntryOnboardingStyle.purpleSoft.opacity(0.22), Color.white.opacity(0.04)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        )
        .shadow(color: EntryOnboardingStyle.purple.opacity(0.18), radius: 30, y: 14)
    }

    private func valueRow(symbol: String, tint: Color, title: String, detail: String) -> some View {
        HStack(spacing: 11) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 36, height: 36)
                .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 14, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Text(detail)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.56))
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
        .background(Color.white.opacity(0.052), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.white.opacity(0.065), lineWidth: 1))
        .accessibilityElement(children: .combine)
    }

    private func startReveal() {
        reveal = false
        orbiting = false

        if reduceMotion {
            reveal = true
            return
        }

        withAnimation(.spring(response: 0.62, dampingFraction: 0.84).delay(0.06)) {
            reveal = true
        }
        withAnimation(.linear(duration: 14).repeatForever(autoreverses: false)) {
            orbiting = true
        }
    }
}

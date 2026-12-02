//
//  CendiLearnLoopView.swift
//  AIscend
//
//  "How AIscend works", right before the five pillars: Cendi walks the loop one step at a
//  time (Learn → Improve → Become better → Come back), each step lighting up as he says it,
//  then the arrow back to the top. Tapping hurries the next step. "Continue" appears at the end.
//

import SwiftUI

struct CendiLearnLoopView: View {
    let onContinue: () -> Void

    struct Step: Equatable {
        let title: String
        let detail: String
        let symbol: String
        let line: String
        let outfit: CendiOutfit
    }

    static let steps: [Step] = [
        Step(title: "Learn", detail: "The why behind each habit, with real sources.", symbol: "book.fill",
             line: "First you learn why something works. I always show my sources.", outfit: .chat),
        Step(title: "Improve", detail: "A few minutes a day from your plan: skin, sleep, training.", symbol: "checkmark.circle.fill",
             line: "Then you do it. Small steps from your plan, every day.", outfit: .fitness),
        Step(title: "Become better", detail: "Daily photos and rescans show what really changed.", symbol: "chart.line.uptrend.xyaxis",
             line: "Your photos and rescans show what actually changed. No guessing.", outfit: .none),
        Step(title: "Come back", detail: "Cendi picks your next step from what worked.", symbol: "arrow.counterclockwise",
             line: "Then you come back, and I pick your next step. Round again.", outfit: .none)
    ]

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// -1 before the first step, `steps.count` once the loop has closed.
    @State private var active = -1
    @State private var cue: CendiCue?
    @State private var line = "Here’s how this works. It’s a loop, not a quiz."
    @State private var isTalking = false
    @State private var hurry = false
    @State private var appeared = false
    @State private var didContinue = false

    private var isDone: Bool { active >= Self.steps.count }

    var body: some View {
        GeometryReader { geometry in
            // Title, Cendi, bubble, four rows and the button need ~720 pt at full size.
            let compact = geometry.size.height < 800

            ZStack {
                AIscendBackdrop()

                VStack(spacing: compact ? 12 : 16) {
                    VStack(spacing: 6) {
                        Text("HOW AISCEND WORKS")
                            .font(.system(size: 11, weight: .black, design: .rounded))
                            .tracking(1.8)
                            .foregroundStyle(EntryOnboardingStyle.purpleSoft)
                        Text("One loop, every day")
                            .font(.system(size: compact ? 28 : 31, weight: .black, design: .rounded))
                            .foregroundStyle(.white)
                            .multilineTextAlignment(.center)
                            .accessibilityAddTraits(.isHeader)
                    }
                    .padding(.top, 8) // Content already sits inside the safe area; only the backdrop ignores it.
                    .overlay(alignment: .topTrailing) {
                        // Same as the Cendi welcome: a way out from the first frame.
                        if !isDone {
                            Button("Skip", action: finish)
                                .font(.system(size: 15, weight: .semibold, design: .rounded))
                                .foregroundStyle(Color.white.opacity(0.6))
                                .frame(minWidth: 44, minHeight: 44)
                                .offset(x: 8, y: -4)
                                .accessibilityIdentifier("post-sign-in-learn-loop-skip")
                        }
                    }

                    CendiCharacter(
                        size: compact ? 112 : 140,
                        cue: cue,
                        expression: .happiness,
                        outfit: Self.steps.indices.contains(active) ? Self.steps[active].outfit : .none,
                        isTalking: isTalking
                    )

                    CendiBubble(text: line, fontSize: compact ? 15 : 16, tailEdge: .top, alignment: .center)
                        .id(line)
                        .accessibilityLabel("Cendi: \(line)")

                    loop(compact: compact)

                    Spacer(minLength: 0)

                    continueButton
                        .opacity(isDone ? 1 : 0)
                        .allowsHitTesting(isDone)
                        .padding(.bottom, 12)
                }
                .frame(maxWidth: 440)
                .padding(.horizontal, 24)
                .opacity(appeared ? 1 : 0)
            }
            .contentShape(Rectangle())
            .onTapGesture { hurry = true }
        }
        .preferredColorScheme(.dark)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("post-sign-in-learn-loop")
        .task { await perform() }
    }

    // MARK: Loop

    private func loop(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(Self.steps.enumerated()), id: \.offset) { index, step in
                stepRow(step, index: index, compact: compact)
                if index < Self.steps.count - 1 {
                    Rectangle()
                        .fill(index < active ? EntryOnboardingStyle.purple : Color.white.opacity(0.12))
                        .frame(width: 2, height: compact ? 8 : 12)
                        .padding(.leading, 21)
                }
            }
            // The loop closes: back to Learn, one step further.
            HStack(spacing: 8) {
                Image(systemName: "arrow.uturn.up")
                    .font(.system(size: 14, weight: .heavy))
                Text("Back to Learn, one step further")
                    .font(.system(size: 13, weight: .heavy, design: .rounded))
            }
            .foregroundStyle(EntryOnboardingStyle.purpleSoft)
            .padding(.leading, 12)
            .padding(.top, 10)
            .opacity(isDone ? 1 : 0)
            .offset(y: isDone || reduceMotion ? 0 : -6)
            .accessibilityHidden(!isDone)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func stepRow(_ step: Step, index: Int, compact: Bool) -> some View {
        let isActive = index == active
        let isPast = index < active
        return HStack(spacing: 12) {
            Image(systemName: isPast ? "checkmark" : step.symbol)
                .font(.system(size: 17, weight: .heavy))
                .foregroundStyle(isActive || isPast ? .white : Color.white.opacity(0.5))
                .frame(width: 44, height: 44)
                .background(
                    Circle().fill(isActive ? AnyShapeStyle(EntryOnboardingStyle.primaryGradient)
                                  : AnyShapeStyle(isPast ? EntryOnboardingStyle.purple.opacity(0.35) : Color.white.opacity(0.06)))
                )
                .scaleEffect(isActive && !reduceMotion ? 1.08 : 1)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(index + 1). \(step.title)")
                    .font(.system(size: compact ? 17 : 18, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Text(step.detail)
                    .font(.system(size: compact ? 13 : 14, weight: .medium, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.72))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, compact ? 6 : 8)
        .padding(.horizontal, 10)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(isActive ? EntryOnboardingStyle.purple.opacity(0.16) : Color.clear)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(isActive ? EntryOnboardingStyle.purple.opacity(0.6) : Color.clear, lineWidth: 1)
        )
        .opacity(index <= active ? 1 : 0.35)
        .accessibilityElement(children: .combine)
    }

    private var continueButton: some View {
        Button(action: finish) {
            HStack(spacing: 10) {
                Text("Continue")
                Image(systemName: "arrow.right")
            }
            .font(.system(size: 18, weight: .heavy, design: .rounded))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 58)
            .background(EntryOnboardingStyle.primaryGradient, in: Capsule(style: .continuous))
            .overlay(Capsule(style: .continuous).stroke(Color.white.opacity(0.24), lineWidth: 1))
            .shadow(color: EntryOnboardingStyle.purple.opacity(0.34), radius: 22, y: 10)
        }
        .buttonStyle(EntryOnboardingTactileButtonStyle())
        .accessibilityIdentifier("post-sign-in-learn-loop-continue")
    }

    private func finish() {
        guard !didContinue else { return }
        didContinue = true
        EntryOnboardingHaptics.advance()
        onContinue()
    }

    // MARK: Performance

    @MainActor
    private func perform() async {
        withAnimation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.75)) { appeared = true }
        guard !reduceMotion else {
            active = Self.steps.count
            line = "Learn, improve, see it change, come back. That’s the whole app."
            return
        }
        cue = CendiCue(.wave, then: .happiness, id: "learn-loop-hello")
        guard await speak(line, hold: 1.2) else { return }

        for (index, step) in Self.steps.enumerated() {
            withAnimation(.spring(response: 0.45, dampingFraction: 0.72)) { active = index }
            AIscendHaptics.softImpact()
            cue = CendiCue(step.outfit == .none ? .acknowledge : .role(step.outfit), id: "learn-loop-\(index)")
            line = step.line
            guard await speak(step.line, hold: 1.4) else { return }
        }

        withAnimation(.spring(response: 0.5, dampingFraction: 0.75)) { active = Self.steps.count }
        cue = CendiCue(.celebrate, then: .happiness, id: "learn-loop-done")
        line = "Learn, improve, see it change, come back. That’s the whole app."
        _ = await speak(line, hold: 0)
    }

    /// Mouth moves while the bubble types, then a short hold. A tap cuts the wait short.
    @MainActor
    private func speak(_ text: String, hold: Double) async -> Bool {
        hurry = false
        isTalking = true
        let typing = Double(text.count) / CendiTypewriterText.defaultSpeed
        let finished = await wait(typing)
        isTalking = false
        guard finished else { return false }
        return await wait(hold)
    }

    @MainActor
    private func wait(_ seconds: Double) async -> Bool {
        var left = seconds
        while left > 0, !hurry {
            try? await Task.sleep(for: .seconds(0.1))
            if Task.isCancelled { return false }
            left -= 0.1
        }
        return !Task.isCancelled
    }
}

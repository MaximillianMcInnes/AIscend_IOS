//
//  SkinCareStepTimerView.swift
//  AIscend
//
//  Guided timer for one skincare step: apply → wait → wash off. Timings come
//  from the product type (a cleanser needs a rinse, a mask needs a long wait,
//  a serum only needs to absorb). Every phase change has a sound and haptic so
//  the phone can sit on the counter while the user follows along.
//

import SwiftUI

struct SkinCareStepTimerPlan: Equatable, Identifiable {
    struct Phase: Equatable, Identifiable {
        enum Kind: Equatable {
            case apply, wait, washOff, massage, cool
        }

        let kind: Kind
        let seconds: Int
        let instruction: String
        /// Overrides the kind's default title, e.g. "Jaw sweep" for a massage phase.
        var label: String? = nil

        var id: String { "\(kind)-\(label ?? "")" }

        var title: String {
            if let label { return label }
            switch kind {
            case .apply: return "Apply"
            case .wait: return "Wait"
            case .washOff: return "Wash off"
            case .massage: return "Massage"
            case .cool: return "Cool"
            }
        }

        var symbol: String {
            switch kind {
            case .apply: "hand.point.up.left.fill"
            case .wait: "hourglass"
            case .washOff: "drop.fill"
            case .massage: "hand.raised.fingers.spread.fill"
            case .cool: "snowflake"
            }
        }

        var tint: Color {
            switch kind {
            case .apply: AIscendTheme.Colors.accentGlow
            case .wait: AIscendTheme.Colors.accentAmber
            case .washOff: AIscendTheme.Colors.accentCyan
            case .massage: AIscendTheme.Colors.accentMint
            case .cool: AIscendTheme.Colors.accentCyan
            }
        }
    }

    let productName: String
    let phases: [Phase]

    var id: String { productName }

    var totalSeconds: Int { phases.reduce(0) { $0 + $1.seconds } }

    /// Picks timings from the product's name and slot. Leave-on products have no rinse.
    static func plan(for productName: String, slot: String = "") -> SkinCareStepTimerPlan {
        let text = (productName + " " + slot).lowercased()
        func has(_ words: String...) -> Bool { words.contains { text.contains($0) } }

        let phases: [Phase]
        if has("mask", "clay", "mud") {
            phases = [
                Phase(kind: .apply, seconds: 60, instruction: "Spread an even layer over clean skin, avoiding eyes and lips."),
                Phase(kind: .wait, seconds: 10 * 60, instruction: "Relax and let it work. Don’t let clay masks crack dry."),
                Phase(kind: .washOff, seconds: 60, instruction: "Rinse with lukewarm water and pat dry.")
            ]
        } else if has("cleanse", "wash", "foam") {
            phases = [
                Phase(kind: .apply, seconds: 60, instruction: "Massage over damp skin in small circles for a full minute."),
                Phase(kind: .washOff, seconds: 30, instruction: "Rinse with lukewarm water and pat dry — don’t rub.")
            ]
        } else if has("exfoliant", "exfoliator", "scrub", "peel", "aha", "bha", "glycolic", "salicylic") {
            if has("scrub", "peel") {
                phases = [
                    Phase(kind: .apply, seconds: 45, instruction: "Work gently over damp skin. Light pressure only."),
                    Phase(kind: .wait, seconds: 60, instruction: "Leave it briefly. Stop if it stings."),
                    Phase(kind: .washOff, seconds: 30, instruction: "Rinse thoroughly and pat dry.")
                ]
            } else {
                phases = [
                    Phase(kind: .apply, seconds: 30, instruction: "Apply a thin layer to dry skin."),
                    Phase(kind: .wait, seconds: 2 * 60, instruction: "Let it absorb before your next layer.")
                ]
            }
        } else if has("retinol", "retinoid", "tretinoin", "adapalene", "retinal") {
            phases = [
                Phase(kind: .apply, seconds: 30, instruction: "Pea-sized amount on fully dry skin, avoiding the corners of eyes and mouth."),
                Phase(kind: .wait, seconds: 20 * 60, instruction: "Wait before moisturiser to limit irritation.")
            ]
        } else if has("spf", "sunscreen", "sun screen", "sunblock") {
            phases = [
                Phase(kind: .apply, seconds: 60, instruction: "Two finger-lengths for face and neck, as the last step."),
                Phase(kind: .wait, seconds: 15 * 60, instruction: "Let it set before you head outside.")
            ]
        } else {
            // Serums, toners, moisturisers, eye creams.
            phases = [
                Phase(kind: .apply, seconds: 30, instruction: "Press gently into the skin."),
                Phase(kind: .wait, seconds: 60, instruction: "Let it absorb before the next layer.")
            ]
        }

        return SkinCareStepTimerPlan(productName: productName, phases: phases)
    }
}

struct SkinCareStepTimerView: View {
    let plan: SkinCareStepTimerPlan
    let onClose: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var phaseIndex = 0
    @State private var remaining: Int = 0
    @State private var isRunning = false
    @State private var isFinished = false
    @State private var hasStarted = false
    /// Wall-clock end of the current phase, so time keeps counting if the app is backgrounded.
    @State private var phaseEndDate: Date?
    @State private var tickTask: Task<Void, Never>?

    private var phase: SkinCareStepTimerPlan.Phase {
        plan.phases[min(phaseIndex, plan.phases.count - 1)]
    }

    private var progress: Double {
        guard phase.seconds > 0 else { return 1 }
        return 1 - Double(remaining) / Double(phase.seconds)
    }

    var body: some View {
        ZStack {
            AIscendBackdrop()

            VStack(spacing: AIscendTheme.Spacing.large) {
                header
                phaseTrack
                Spacer(minLength: 0)
                dial
                instruction
                Spacer(minLength: 0)
                controls
            }
            .padding(.horizontal, AIscendTheme.Spacing.screenInset)
            .padding(.vertical, AIscendTheme.Spacing.medium)
        }
        .preferredColorScheme(.dark)
        .accessibilityIdentifier("skin-step-timer")
        .onAppear {
            remaining = plan.phases.first?.seconds ?? 0
        }
        .onDisappear { tickTask?.cancel() }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active { syncWithClock() }
        }
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text("SKIN LABS TIMER")
                    .font(.system(size: 12, weight: .black, design: .rounded))
                    .tracking(1.6)
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                Text(plan.productName)
                    .font(.system(size: 22, weight: .black, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
            Spacer()
            Button {
                AIscendHaptics.lightTap()
                onClose()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Color.white.opacity(0.1)))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close timer")
        }
    }

    private var phaseTrack: some View {
        HStack(spacing: 8) {
            ForEach(Array(plan.phases.enumerated()), id: \.element.id) { index, item in
                let isCurrent = index == phaseIndex && !isFinished
                let isDone = index < phaseIndex || isFinished
                HStack(spacing: 6) {
                    Image(systemName: isDone ? "checkmark.circle.fill" : item.symbol)
                        .font(.system(size: 12, weight: .bold))
                    Text(item.title)
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .lineLimit(1)
                }
                .foregroundStyle(isCurrent || isDone ? .white : AIscendTheme.Colors.textMuted)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity)
                .background(
                    Capsule().fill(isCurrent ? item.tint.opacity(0.35) : (isDone ? Color.white.opacity(0.1) : Color.white.opacity(0.05)))
                )
                .overlay(Capsule().stroke(isCurrent ? item.tint : Color.clear, lineWidth: 1))
            }
        }
    }

    private var dial: some View {
        ZStack {
            // Breathing glow while the timer runs, matching the Routine session timer.
            Circle()
                .fill(RadialGradient(colors: [phase.tint.opacity(0.32), .clear], center: .center, startRadius: 10, endRadius: 170))
                .scaleEffect(isRunning && !reduceMotion ? 1.12 : 0.96)
                .opacity(isRunning ? 1 : 0.45)
                .animation(
                    isRunning && !reduceMotion
                        ? .easeInOut(duration: 1.6).repeatForever(autoreverses: true)
                        : .easeOut(duration: 0.3),
                    value: isRunning
                )
                .allowsHitTesting(false)
            Circle()
                .stroke(Color.white.opacity(0.08), lineWidth: 18)
            Circle()
                .trim(from: 0, to: isFinished ? 1 : progress)
                .stroke(
                    AngularGradient(colors: [phase.tint.opacity(0.4), phase.tint, .white], center: .center),
                    style: StrokeStyle(lineWidth: 18, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .shadow(color: phase.tint.opacity(0.6), radius: 14)
                .animation(reduceMotion ? nil : .linear(duration: 1), value: remaining)

            VStack(spacing: 6) {
                if isFinished {
                    CendiView(mood: .celebrating, size: 110, showsHalo: false, outfit: .skincare)
                    Text("Step done")
                        .font(.system(size: 22, weight: .black, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                } else {
                    Image(systemName: phase.symbol)
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(phase.tint)
                        .symbolEffect(.bounce, value: phaseIndex)
                    Text(Self.clock(remaining))
                        .font(.system(size: 60, weight: .black, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .contentTransition(.numericText(countsDown: true))
                    Text(phase.title.uppercased())
                        .font(.system(size: 13, weight: .black, design: .rounded))
                        .tracking(1.4)
                        .foregroundStyle(phase.tint)
                }
            }
        }
        .frame(width: 270, height: 270)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isFinished ? "Step done" : "\(phase.title), \(remaining) seconds left")
    }

    private var instruction: some View {
        Text(isFinished ? "Move on to your next product." : phase.instruction)
            .font(.system(size: 16, weight: .semibold, design: .rounded))
            .foregroundStyle(AIscendTheme.Colors.textSecondary)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(minHeight: 48)
    }

    private var controls: some View {
        VStack(spacing: AIscendTheme.Spacing.xSmall) {
            if isFinished {
                Button {
                    AIscendHaptics.lightTap()
                    onClose()
                } label: {
                    AIscendButtonLabel(title: "Done", leadingSymbol: "checkmark")
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
            } else {
                Button(action: toggleRunning) {
                    AIscendButtonLabel(
                        title: isRunning ? "Pause" : (hasStarted ? "Resume" : "Start"),
                        leadingSymbol: isRunning ? "pause.fill" : "play.fill"
                    )
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
                .accessibilityIdentifier("skin-step-timer-toggle")

                Button {
                    AIscendHaptics.selection()
                    advancePhase()
                } label: {
                    Text(phaseIndex == plan.phases.count - 1 ? "Finish step" : "Skip to \(plan.phases[phaseIndex + 1].title.lowercased())")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .frame(maxWidth: .infinity, minHeight: 40)
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Timing

    private func toggleRunning() {
        if isRunning {
            isRunning = false
            tickTask?.cancel()
            phaseEndDate = nil
            AIscendHaptics.lightTap()
        } else {
            AIscendHaptics.mediumImpact()
            start()
        }
    }

    private func start() {
        hasStarted = true
        isRunning = true
        phaseEndDate = Date.now.addingTimeInterval(TimeInterval(remaining))
        tickTask?.cancel()
        tickTask = Task { @MainActor in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(250))
                guard !Task.isCancelled else { return }
                syncWithClock()
            }
        }
    }

    private func syncWithClock() {
        guard isRunning, let phaseEndDate else { return }
        let left = max(Int(ceil(phaseEndDate.timeIntervalSinceNow)), 0)
        if left != remaining {
            withAnimation(.snappy) { remaining = left }
            if (1...3).contains(left) {
                AIscendSound.timerTick.play()
            }
        }
        if left == 0 {
            advancePhase()
        }
    }

    private func advancePhase() {
        if phaseIndex >= plan.phases.count - 1 {
            tickTask?.cancel()
            isRunning = false
            phaseEndDate = nil
            withAnimation(.spring(response: 0.5, dampingFraction: 0.75)) { isFinished = true }
            AIscendSound.timerDone.play()
            AIscendHaptics.success()
            return
        }

        phaseIndex += 1
        remaining = phase.seconds
        AIscendSound.timerPhase.play()
        AIscendHaptics.mediumImpact()
        if isRunning {
            phaseEndDate = Date.now.addingTimeInterval(TimeInterval(remaining))
        }
    }

    private static func clock(_ seconds: Int) -> String {
        String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}

/// Small "Timer" pill that opens the step timer for one product.
struct SkinCareStepTimerButton: View {
    let productName: String
    var slot: String = ""

    @State private var plan: SkinCareStepTimerPlan?

    var body: some View {
        Button {
            AIscendHaptics.lightTap()
            plan = .plan(for: productName, slot: slot)
        } label: {
            Label("Timer", systemImage: "timer")
                .font(.system(size: 12, weight: .heavy, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Capsule().fill(AIscendTheme.Colors.accentPrimary.opacity(0.32)))
                .overlay(Capsule().stroke(AIscendTheme.Colors.accentGlow.opacity(0.4), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Start apply, wait and wash-off timer for \(productName)")
        .fullScreenCover(item: $plan) { plan in
            SkinCareStepTimerView(plan: plan) { self.plan = nil }
        }
    }
}

//
//  SkinCareStepTimerView.swift
//  AIscend
//
//  Guided timer for one skincare step. Phases come from `SkinCareStepTimerPlan`:
//  a countdown only where there is a real time (a massage, a known mask's contact
//  limit), and "at your pace" with a Done button for leave-on steps. Each phase shows
//  its technique as a looping demo. Every phase change has a sound and haptic so
//  the phone can sit on the counter while the user follows along.
//

import SwiftUI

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
        guard phase.isTimed else { return 0 }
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
                    SkinCareTechniqueAnimation(technique: phase.technique, tint: phase.tint, size: phase.isTimed ? 92 : 150)
                        .id(phaseIndex)
                    if phase.isTimed {
                        Text(Self.clock(remaining))
                            .font(.system(size: 48, weight: .black, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            .contentTransition(.numericText(countsDown: true))
                    }
                    Text((phase.isTimed ? phase.title : "\(phase.title) · your pace").uppercased())
                        .font(.system(size: 13, weight: .black, design: .rounded))
                        .tracking(1.4)
                        .foregroundStyle(phase.tint)
                }
            }
        }
        .frame(width: 270, height: 270)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isFinished ? "Step done" : (phase.isTimed ? "\(phase.title), \(remaining) seconds left" : "\(phase.title), at your own pace"))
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
            } else if !phase.isTimed {
                // Leave-on steps have no honest countdown: the user says when it's done.
                Button {
                    AIscendHaptics.mediumImpact()
                    hasStarted = true
                    advancePhase()
                } label: {
                    AIscendButtonLabel(title: phaseIndex == plan.phases.count - 1 ? "Done" : "Done, next", leadingSymbol: "checkmark")
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
                .accessibilityIdentifier("skin-step-timer-toggle")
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
        if !phase.isTimed {
            // Waits for the user's Done instead of counting down from zero.
            isRunning = false
            tickTask?.cancel()
            phaseEndDate = nil
        } else if isRunning {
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

    @State private var plan: SkinCareStepTimerPlan?

    var body: some View {
        Button {
            AIscendHaptics.lightTap()
            plan = .plan(for: productName)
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
        .accessibilityLabel("Open the step timer for \(productName)")
        .fullScreenCover(item: $plan) { plan in
            SkinCareStepTimerView(plan: plan) { self.plan = nil }
        }
    }
}

//
//  FollowAlongSessionView.swift
//  AIscend
//
//  The shared player for care and movement sessions. An overview first (what it
//  is for, what you need, when to stop, sources), then one step per screen with
//  instructions that are readable without starting anything. Timers only run
//  when tapped; previous, replay and next are always on screen. The owner
//  persists progress and the single completion record.
//

import SwiftUI

struct FollowAlongSessionView: View {
    let session: CareSession
    /// Steps already finished today, from an interrupted run.
    let initialStepsFinished: Int
    let onProgress: (Int) -> Void
    /// Returns whether the owning store recorded it.
    let onComplete: () -> Bool
    let onClose: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var index: Int?
    @State private var timerEnd: Date?
    @State private var pausedRemaining: Int?
    @State private var repsDone = 0
    @State private var stepTimerFinished = false
    @State private var showingSources = false
    @State private var finished = false
    @State private var saveFailed = false

    private var step: CareSessionStep? { index.map { session.steps[$0] } }
    private var isLast: Bool { index == session.steps.count - 1 }

    var body: some View {
        ZStack {
            AIscendBackdrop()
            VStack(spacing: 0) {
                topBar
                    .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                    .padding(.top, AIscendTheme.Spacing.small)
                if finished {
                    finishedView
                } else if let step, let index {
                    stepPage(step, index: index)
                        .id(step.id)
                        .transition(reduceMotion ? .opacity : .asymmetric(
                            insertion: .move(edge: .trailing).combined(with: .opacity),
                            removal: .opacity
                        ))
                } else {
                    overview
                }
            }
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showingSources) {
            CareSourcesSheet(session: session)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .task(id: timerEnd) {
            guard let end = timerEnd else { return }
            let wait = end.timeIntervalSinceNow
            if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
            guard !Task.isCancelled, timerEnd == end else { return }
            timerFinished()
        }
        .onChange(of: scenePhase) { _, phase in
            // A timer that ran out while the app was in the background finishes on return.
            if phase == .active, let end = timerEnd, end <= .now { timerFinished() }
        }
        .accessibilityIdentifier("follow-along-\(session.id)")
    }

    // MARK: Top bar

    private var topBar: some View {
        VStack(spacing: AIscendTheme.Spacing.small) {
            HStack {
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(Color.white.opacity(0.08)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(index == nil ? "Close" : "Close. Finished steps are saved.")
                .accessibilityIdentifier("follow-along-close")
                Spacer()
                VStack(spacing: 1) {
                    Text(session.title)
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .lineLimit(1)
                    if let index, !finished {
                        Text("Step \(index + 1) of \(session.steps.count)")
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(AIscendTheme.Colors.textMuted)
                    }
                }
                .accessibilityElement(children: .combine)
                Spacer()
                Button { showingSources = true } label: {
                    Image(systemName: "book.pages")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(Color.white.opacity(0.08)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Sources for this session")
            }
            GlowPlanProgressBar(progress: finished ? 1 : Double(index ?? 0) / Double(max(session.steps.count, 1)))
                .accessibilityHidden(true)
        }
    }

    // MARK: Overview

    private var overview: some View {
        VStack(spacing: 0) {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                    HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
                        CendiView(mood: .happy, size: 56, outfit: session.category == .mobility ? .training : .none, isInteractive: false)
                            .accessibilityHidden(true)
                        CendiBubble(text: session.cendiIntro)
                    }
                    Text(session.purpose)
                        .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if session.isOptional {
                        Label("Optional. You added this; it isn't a universal recommendation.", systemImage: "plus.circle")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(AIscendTheme.Colors.textMuted)
                    }
                    section("You'll need", symbol: "checklist", lines: session.preparation)
                    section("Stop if", symbol: "exclamationmark.shield", lines: session.stopConditions, tint: AIscendTheme.Colors.accentAmber)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("The steps")
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        ForEach(Array(session.steps.enumerated()), id: \.element.id) { offset, item in
                            HStack(spacing: 8) {
                                Image(systemName: offset < initialStepsFinished ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(offset < initialStepsFinished ? AIscendTheme.Colors.success : AIscendTheme.Colors.textMuted)
                                    .accessibilityHidden(true)
                                Text(item.title)
                                    .font(.system(size: 14))
                                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                                Spacer(minLength: 0)
                                if let seconds = item.timerSeconds {
                                    Text(item.repetitions > 1 ? "\(item.repetitions) × \(seconds)s" : Self.clock(seconds))
                                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                                        .monospacedDigit()
                                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                                }
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                    Button { showingSources = true } label: {
                        Label("Where this guidance comes from", systemImage: "book.pages")
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.vertical, AIscendTheme.Spacing.large)
            }
            VStack(spacing: AIscendTheme.Spacing.xSmall) {
                let resume = min(initialStepsFinished, session.steps.count - 1)
                Button { go(to: resume) } label: {
                    AIscendButtonLabel(title: resume > 0 ? "Continue at step \(resume + 1)" : "Start", leadingSymbol: "play.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
                .accessibilityIdentifier("follow-along-start")
                if resume > 0 {
                    Button("Start from the beginning") { go(to: 0) }
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .frame(minHeight: 44)
                        .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, AIscendTheme.Spacing.screenInset)
            .padding(.bottom, AIscendTheme.Spacing.medium)
        }
    }

    private func section(_ title: String, symbol: String, lines: [String], tint: Color = AIscendTheme.Colors.textMuted) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: symbol)
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(tint == AIscendTheme.Colors.textMuted ? AIscendTheme.Colors.textPrimary : tint)
            ForEach(lines, id: \.self) { line in
                Text(line)
                    .font(.system(size: 13.5))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(AIscendTheme.Spacing.medium)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous))
    }

    // MARK: Step

    private func stepPage(_ step: CareSessionStep, index: Int) -> some View {
        VStack(spacing: 0) {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                    Text(step.title)
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    Text(step.purpose)
                        .font(.system(size: 14))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)

                    demo(step)

                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(Array(step.instructions.enumerated()), id: \.offset) { number, line in
                            HStack(alignment: .top, spacing: 8) {
                                Text("\(number + 1).")
                                    .font(.system(size: 14, weight: .bold, design: .rounded))
                                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                                    .accessibilityHidden(true)
                                Text(line)
                                    .font(.system(size: 15))
                                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }

                    if let seconds = step.timerSeconds {
                        timerCard(seconds: seconds, repetitions: step.repetitions)
                    }

                    ForEach(step.tips, id: \.self) { tip in
                        Label { Text(tip).fixedSize(horizontal: false, vertical: true) } icon: { Image(systemName: "lightbulb") }
                            .font(.system(size: 12.5))
                            .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    }
                    ForEach(step.cautions, id: \.self) { caution in
                        Label { Text(caution).fixedSize(horizontal: false, vertical: true) } icon: { Image(systemName: "exclamationmark.shield") }
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(AIscendTheme.Colors.accentAmber)
                    }
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.vertical, AIscendTheme.Spacing.large)
            }
            controls(index: index)
        }
    }

    /// A symbol cue plus the written description, which is what carries the technique.
    private func demo(_ step: CareSessionStep) -> some View {
        HStack(spacing: AIscendTheme.Spacing.medium) {
            Image(systemName: step.demoSymbol)
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(AIscendTheme.Colors.accentGlow)
                .symbolEffect(.pulse, options: .repeating, isActive: timerEnd != nil && !reduceMotion)
                .frame(width: 64, height: 64)
                .background(Circle().fill(AIscendTheme.Colors.accentGlow.opacity(0.12)))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("What it looks like")
                    .font(.system(size: 11.5, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                Text(step.demoDescription)
                    .font(.system(size: 13.5))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(AIscendTheme.Spacing.medium)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private func timerCard(seconds: Int, repetitions: Int) -> some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { context in
            let remaining = timerEnd.map { max(Int(ceil($0.timeIntervalSince(context.date))), 0) } ?? pausedRemaining ?? seconds
            HStack(spacing: AIscendTheme.Spacing.medium) {
                ZStack {
                    RoutineHomeRing(
                        progress: stepTimerFinished ? 1 : 1 - Double(remaining) / Double(max(seconds, 1)),
                        tint: stepTimerFinished ? AIscendTheme.Colors.success : AIscendTheme.Colors.accentGlow,
                        lineWidth: 6
                    )
                    Text(stepTimerFinished ? "Done" : Self.clock(remaining))
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .lineLimit(1)
                        .fixedSize()
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                }
                .frame(width: 72, height: 72)
                VStack(alignment: .leading, spacing: 3) {
                    Text(timerTitle(repetitions: repetitions))
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    Text(timerDetail(repetitions: repetitions))
                        .font(.system(size: 12))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .combine)
            .accessibilityValue(stepTimerFinished ? "Finished" : "\(remaining) seconds left")
        }
        .padding(AIscendTheme.Spacing.medium)
        .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous))
    }

    private func timerTitle(repetitions: Int) -> String {
        if repetitions > 1 {
            return stepTimerFinished ? "All \(repetitions) done" : "Hold \(min(repsDone + 1, repetitions)) of \(repetitions)"
        }
        return stepTimerFinished ? "Time's up" : (timerEnd == nil ? "Timer" : "Timer running")
    }

    private func timerDetail(repetitions: Int) -> String {
        if stepTimerFinished { return "Tap Next when you're ready." }
        if repetitions > 1, repsDone > 0, timerEnd == nil { return "Back to the start position, then tap play for the next hold." }
        return timerEnd == nil ? "Read the steps first. Tap play when you're in position." : "Pause any time."
    }

    // MARK: Controls

    private func controls(index: Int) -> some View {
        let step = session.steps[index]
        return VStack(spacing: AIscendTheme.Spacing.small) {
            if saveFailed {
                Label("That didn't save. Try again.", systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(AIscendTheme.Colors.error)
            }
            HStack(spacing: AIscendTheme.Spacing.medium) {
                controlButton("backward.end.fill", label: "Previous step", enabled: index > 0) { go(to: index - 1) }
                controlButton("arrow.counterclockwise", label: "Replay this step", enabled: true) { replay() }
                if step.timerSeconds != nil {
                    Button { toggleTimer(step) } label: {
                        Image(systemName: timerEnd != nil ? "pause.fill" : "play.fill")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundStyle(Color.black)
                            .frame(width: 60, height: 60)
                            .background(Circle().fill(stepTimerFinished ? Color.white.opacity(0.3) : AIscendTheme.Colors.accentGlow))
                    }
                    .buttonStyle(.plain)
                    .disabled(stepTimerFinished)
                    .accessibilityLabel(timerEnd != nil ? "Pause timer" : (pausedRemaining != nil ? "Resume timer" : "Start timer"))
                    .accessibilityIdentifier("follow-along-timer")
                }
                controlButton("forward.end.fill", label: "Next step", enabled: !isLast) { go(to: index + 1) }
            }
            Button {
                isLast ? finish() : go(to: index + 1)
            } label: {
                AIscendButtonLabel(title: isLast ? "Finish session" : "Next step", leadingSymbol: isLast ? "checkmark" : nil)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
            .accessibilityIdentifier(isLast ? "follow-along-finish" : "follow-along-next")
        }
        .padding(.horizontal, AIscendTheme.Spacing.screenInset)
        .padding(.top, AIscendTheme.Spacing.small)
        .padding(.bottom, AIscendTheme.Spacing.medium)
    }

    private func controlButton(_ symbol: String, label: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(enabled ? AIscendTheme.Colors.textPrimary : AIscendTheme.Colors.textMuted.opacity(0.5))
                .frame(width: 48, height: 48)
                .background(Circle().fill(Color.white.opacity(0.08)))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(label)
    }

    // MARK: Finished

    private var finishedView: some View {
        VStack(spacing: AIscendTheme.Spacing.large) {
            Spacer()
            CendiView(mood: .celebrating, size: 120, outfit: session.category == .mobility ? .training : .none, isInteractive: false)
                .accessibilityHidden(true)
            Text("\(session.title): done")
                .font(.system(size: 26, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .multilineTextAlignment(.center)
            Text("Ticked off in today's plan.")
                .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
            Spacer()
            Button(action: onClose) {
                AIscendButtonLabel(title: "Back to today").frame(maxWidth: .infinity)
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
            .padding(.horizontal, AIscendTheme.Spacing.screenInset)
            .padding(.bottom, AIscendTheme.Spacing.large)
            .accessibilityIdentifier("follow-along-close-finished")
        }
        .padding(.horizontal, AIscendTheme.Spacing.screenInset)
    }

    // MARK: Logic

    private func go(to target: Int, autoStart: Bool = false) {
        guard session.steps.indices.contains(target) else { return }
        resetTimer()
        AIscendHaptics.selection()
        withAnimation(reduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.88)) {
            index = target
        }
        onProgress(target)
        if autoStart, let seconds = session.steps[target].timerSeconds {
            timerEnd = .now.addingTimeInterval(TimeInterval(seconds))
        }
    }

    private func replay() {
        resetTimer()
        AIscendHaptics.selection()
    }

    private func toggleTimer(_ step: CareSessionStep) {
        guard let seconds = step.timerSeconds else { return }
        AIscendHaptics.selection()
        if let end = timerEnd {
            pausedRemaining = max(Int(ceil(end.timeIntervalSinceNow)), 0)
            timerEnd = nil
        } else {
            timerEnd = .now.addingTimeInterval(TimeInterval(pausedRemaining ?? seconds))
            pausedRemaining = nil
        }
    }

    private func timerFinished() {
        guard let index else { return }
        let step = session.steps[index]
        timerEnd = nil
        pausedRemaining = nil
        repsDone += 1
        AIscendSound.timerDone.play()
        AIscendHaptics.success()
        guard repsDone >= step.repetitions else { return }
        stepTimerFinished = true
        // Back-to-back single blocks (brushing sections) flow into each other.
        if !isLast, step.repetitions == 1, session.steps[index + 1].timerSeconds != nil, session.steps[index + 1].repetitions == 1 {
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(700))
                guard self.index == index, stepTimerFinished else { return }
                go(to: index + 1, autoStart: true)
            }
        }
    }

    private func resetTimer() {
        timerEnd = nil
        pausedRemaining = nil
        repsDone = 0
        stepTimerFinished = false
    }

    private func finish() {
        resetTimer()
        if onComplete() {
            saveFailed = false
            AIscendHaptics.success()
            AIscendSound.success.play()
            withAnimation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.86)) { finished = true }
        } else {
            saveFailed = true
            AIscendHaptics.error()
        }
    }

    static func clock(_ seconds: Int) -> String {
        String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}

// MARK: - Sources

struct CareSourcesSheet: View {
    let session: CareSession
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("These pages back specific instructions in this session. They don't review or endorse AIscend or your routine as a whole.")
                        .font(.system(size: 13))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                }
                ForEach(session.sources) { source in
                    Section {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(source.title)
                                .font(.system(size: 15, weight: .bold, design: .rounded))
                            HStack(spacing: 6) {
                                ForEach(source.backs, id: \.self) { backs in
                                    Text(backs.label)
                                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(Color.white.opacity(0.08), in: Capsule())
                                }
                            }
                            Text("Used for: \(source.usedFor)")
                                .font(.system(size: 13))
                                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                            Text("Checked \(source.checked)")
                                .font(.system(size: 11.5))
                                .foregroundStyle(AIscendTheme.Colors.textMuted)
                            if let url = URL(string: source.url) {
                                Link("Open page", destination: url)
                                    .font(.system(size: 13, weight: .bold, design: .rounded))
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(AIscendBackdrop())
            .navigationTitle("Sources")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .preferredColorScheme(.dark)
    }
}

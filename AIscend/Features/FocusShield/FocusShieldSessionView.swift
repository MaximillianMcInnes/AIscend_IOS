//
//  FocusShieldSessionView.swift
//  AIscend
//

import SwiftUI

struct FocusShieldSessionView: View {
    let config: FocusShieldConfig
    var onFinish: (_ completed: Bool) -> Void

    @StateObject private var engine: FocusShieldEngine
    @State private var showingStopConfirmation = false
    @Environment(\.dismiss) private var dismiss

    init(config: FocusShieldConfig, onFinish: @escaping (_ completed: Bool) -> Void) {
        self.config = config
        self.onFinish = onFinish
        _engine = StateObject(wrappedValue: FocusShieldEngine(config: config))
    }

    var body: some View {
        ZStack {
            AIscendBackdrop()
            DashboardAmbientLayer()

            ScrollView(showsIndicators: false) {
                VStack(spacing: AIscendTheme.Spacing.xLarge) {
                    header
                    ringSection
                    controls
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, AIscendTheme.Spacing.large)
                .padding(.bottom, AIscendTheme.Spacing.xxLarge)
            }
        }
        .onAppear {
            engine.start()
        }
        .confirmationDialog(
            "Stop this focus session?",
            isPresented: $showingStopConfirmation,
            titleVisibility: .visible
        ) {
            Button("Stop & exit", role: .destructive) {
                engine.stopEarly()
                onFinish(false)
                dismiss()
            }
            Button("Keep going", role: .cancel) {}
        }
        .preferredColorScheme(.dark)
    }

    private var header: some View {
        VStack(spacing: AIscendTheme.Spacing.small) {
            AIscendBadge(title: "Focus Shield: \(statusLabel)", symbol: "shield.checkerboard", style: .accent)

            Text(config.taskTitle)
                .font(.system(size: 28, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            Text("\(config.durationMinutes) min focus")
                .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
        }
    }

    private var ringSection: some View {
        VStack(spacing: AIscendTheme.Spacing.small) {
            FocusRingView(
                progress: engine.progress,
                centerLabel: timeLabel(engine.remainingSeconds),
                caption: engine.phase == .resting ? "resting" : "left",
                accent: config.accent,
                lineWidth: 16,
                diameter: 200
            )
            .scaleEffect(engine.phase == .paused ? 0.97 : 1)
            .opacity(engine.phase == .paused ? 0.7 : 1)

            Text(captionCopy)
                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textMuted)
                .multilineTextAlignment(.center)
        }
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel(.hero)
    }

    private var controls: some View {
        VStack(spacing: AIscendTheme.Spacing.small) {
            HStack(spacing: AIscendTheme.Spacing.small) {
                Button {
                    engine.phase == .paused ? engine.resume() : engine.pause()
                } label: {
                    AIscendButtonLabel(
                        title: engine.phase == .paused ? "Resume" : "Pause",
                        leadingSymbol: engine.phase == .paused ? "play.fill" : "pause.fill"
                    )
                }
                .buttonStyle(AIscendButtonStyle(variant: .secondary))
                .disabled(engine.phase == .completed)

                if config.restSeconds > 0 {
                    Button {
                        engine.beginRest()
                    } label: {
                        AIscendButtonLabel(title: "Rest", leadingSymbol: "cup.and.saucer.fill")
                    }
                    .buttonStyle(AIscendButtonStyle(variant: .secondary))
                    .disabled(engine.phase == .completed || engine.phase == .resting)
                }
            }

            Button {
                engine.complete()
                onFinish(true)
                dismiss()
            } label: {
                AIscendButtonLabel(title: "I completed this task", leadingSymbol: "checkmark.circle.fill")
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))

            Button("Stop & exit") {
                showingStopConfirmation = true
            }
            .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textMuted)
        }
    }

    private var statusLabel: String {
        switch engine.phase {
        case .idle, .running:
            "Active"
        case .paused:
            "Paused"
        case .resting:
            "Resting"
        case .completed:
            "Complete"
        }
    }

    private var captionCopy: String {
        switch engine.phase {
        case .idle, .running:
            "One small step still counts."
        case .paused:
            "Paused. Resume when you're ready."
        case .resting:
            "Recover, then get back to it."
        case .completed:
            "Nice work. Session complete."
        }
    }

    private func timeLabel(_ seconds: Int) -> String {
        String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }
}

#Preview {
    FocusShieldSessionView(
        config: FocusShieldConfig(taskTitle: "Clear 5 items from your desk", durationMinutes: 5, restSeconds: 60),
        onFinish: { _ in }
    )
}

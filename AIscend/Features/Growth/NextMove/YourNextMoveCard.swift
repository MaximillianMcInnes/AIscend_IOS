//
//  YourNextMoveCard.swift
//  AIscend
//

import SwiftUI

struct YourNextMoveCard: View {
    let phase: NextMoveHomeController.Phase
    let feedback: NextMoveHomeController.CompletionFeedback?
    let syncWarning: String?
    let onStart: (NextMove) -> Void
    let onSkip: (NextMove) -> Void
    let onAlternative: (NextMoveAlternative) -> Void
    let onRetry: () -> Void
    let onDismissFeedback: () -> Void

    @State private var showsWhy = false

    var body: some View {
        DashboardGlassCard(tone: .hero) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.mediumLarge) {
                header
                content
                if let syncWarning {
                    Label(syncWarning, systemImage: "icloud.slash")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityLabel("Sync notice. \(syncWarning)")
                }
            }
        }
        .accessibilityElement(children: .contain)
    }

    private var header: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            Image(systemName: "arrow.up.forward.circle.fill")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.accentGlow)

            Text("YOUR NEXT MOVE")
                .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.accentGlow)

            Spacer(minLength: 0)

            Text("RIGHT NOW")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
        }
    }

    @ViewBuilder
    private var content: some View {
        if let feedback {
            completionFeedback(feedback)
        }

        switch phase {
        case .loading:
            loadingState
        case .ready(let move):
            readyState(move)
        case .caughtUp(let nextCheckIn):
            caughtUpState(nextCheckIn: nextCheckIn)
        case .failed(let message):
            errorState(message: message)
        }
    }

    private var loadingState: some View {
        HStack(spacing: AIscendTheme.Spacing.medium) {
            SwiftUI.ProgressView()
                .tint(AIscendTheme.Colors.accentGlow)
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                Text("Finding the best useful action…")
                    .aiscendTextStyle(.cardTitle)
                Text("Checking timing, priority, and your current plan.")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityLabel("Loading your next move")
    }

    private func readyState(_ move: NextMove) -> some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.mediumLarge) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                Text(move.action.title)
                    .aiscendTextStyle(.sectionTitle, color: AIscendTheme.Colors.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                Label(durationLabel(move.estimatedDuration), systemImage: "clock.fill")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentMint)

                Text(move.reason)
                    .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Button {
                onStart(move)
            } label: {
                Label("START", systemImage: "play.fill")
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 44)
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
            .accessibilityHint("Opens this action directly")

            DisclosureGroup(isExpanded: $showsWhy) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                    Text(move.contextualExplanation)
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)

                    if !move.alternativeActions.isEmpty {
                        Text("OTHER USEFUL MOVES")
                            .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.textMuted)

                        ForEach(move.alternativeActions) { alternative in
                            Button {
                                onAlternative(alternative)
                            } label: {
                                HStack(spacing: AIscendTheme.Spacing.small) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(alternative.action.title)
                                            .aiscendTextStyle(.body, color: AIscendTheme.Colors.textPrimary)
                                        Text(durationLabel(alternative.estimatedDuration))
                                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                                    }
                                    Spacer(minLength: 0)
                                    Image(systemName: "arrow.up.right")
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                                }
                                .frame(minHeight: 44)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityHint("Selects and starts this alternative")
                        }
                    }

                    Button("Skip for now") {
                        onSkip(move)
                    }
                    .buttonStyle(.plain)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                    .frame(minHeight: 44, alignment: .leading)
                    .accessibilityHint("Shows the next ranked action")
                }
                .padding(.top, AIscendTheme.Spacing.small)
            } label: {
                Text("Why this?")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
            }
            .tint(AIscendTheme.Colors.accentGlow)
        }
    }

    private func caughtUpState(nextCheckIn: Date?) -> some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 28, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.accentMint)

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                Text("You're caught up.")
                    .aiscendTextStyle(.cardTitle)
                if let nextCheckIn {
                    Text("Next check-in at \(nextCheckIn.formatted(date: .omitted, time: .shortened)).")
                        .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                } else {
                    Text("AIscend will surface the next useful action when it is ready.")
                        .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func errorState(message: String) -> some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            Label("Next move unavailable", systemImage: "exclamationmark.triangle.fill")
                .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)
            Text(message)
                .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
            Button("Try Again", action: onRetry)
                .buttonStyle(AIscendButtonStyle(variant: .secondary))
        }
    }

    private func completionFeedback(_ value: NextMoveHomeController.CompletionFeedback) -> some View {
        HStack(spacing: AIscendTheme.Spacing.medium) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.accentMint)
            VStack(alignment: .leading, spacing: 2) {
                Text(value.title)
                    .aiscendTextStyle(.body, color: AIscendTheme.Colors.textPrimary)
                Text(value.xpGained > 0 ? "+\(value.xpGained) XP • \(value.detail)" : value.detail)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
            }
            Spacer(minLength: 0)
            Button(action: onDismissFeedback) {
                Image(systemName: "xmark")
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss completion feedback")
        }
        .padding(AIscendTheme.Spacing.medium)
        .background(AIscendTheme.Colors.accentMint.opacity(0.10), in: RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium))
    }

    private func durationLabel(_ seconds: Int) -> String {
        if seconds < 60 { return "Under 1 min" }
        let minutes = max(Int((Double(seconds) / 60).rounded()), 1)
        return "\(minutes) min"
    }
}

struct NextMoveActionView: View {
    let move: NextMove
    let isCompleting: Bool
    let onComplete: () -> Void
    let onRemindLater: (() -> Void)?
    let onClose: () -> Void

    var body: some View {
        ZStack {
            AIscendBackdrop()
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xLarge) {
                HStack {
                    Text("YOUR NEXT MOVE")
                        .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.accentGlow)
                    Spacer()
                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.system(size: 15, weight: .bold))
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Close action")
                }

                Spacer(minLength: 0)

                Image(systemName: move.action.extensionData["symbol"] ?? "arrow.up.forward.circle.fill")
                    .font(.system(size: 42, weight: .semibold))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                    Text(move.action.title)
                        .aiscendTextStyle(.heroTitle)
                        .fixedSize(horizontal: false, vertical: true)
                    Label(durationLabel, systemImage: "clock.fill")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentMint)
                    Text(instructions)
                        .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)

                Button(action: onComplete) {
                    HStack {
                        if isCompleting { SwiftUI.ProgressView().tint(.white) }
                        Text(isCompleting ? "SAVING…" : "COMPLETE ACTION")
                    }
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 48)
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
                .disabled(isCompleting)
                .accessibilityHint("Marks this meaningful action complete")

                if let onRemindLater {
                    Button("Remind me later", action: onRemindLater)
                        .buttonStyle(.plain)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .accessibilityHint("Schedules one task-specific reminder and closes this action")
                }
            }
            .padding(.horizontal, AIscendTheme.Spacing.screenInset)
            .padding(.vertical, AIscendTheme.Spacing.xLarge)
        }
        .preferredColorScheme(.dark)
    }

    private var instructions: String {
        switch move.mode {
        case .minimum: move.action.minimumVersion.description
        case .light: move.action.lightVersion.description
        default: move.action.fullVersion.description
        }
    }

    private var durationLabel: String {
        if move.estimatedDuration < 60 { return "Under 1 min" }
        return "\(max(Int((Double(move.estimatedDuration) / 60).rounded()), 1)) min"
    }
}

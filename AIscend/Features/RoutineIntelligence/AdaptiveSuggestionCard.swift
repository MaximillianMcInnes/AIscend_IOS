//
//  AdaptiveSuggestionCard.swift
//  AIscend
//
//  Created by Codex on 5/22/26.
//

import SwiftUI

struct PersonalisedInsightSection: View {
    let insights: [RoutinePersonalisationInsight]
    let suggestions: [RoutineSuggestion]
    let notificationState: NotificationManager.AuthorizationState
    var onApply: (RoutineSuggestion) -> Void
    var onDismiss: (RoutineSuggestion) -> Void
    var onEnableReminders: (RoutineSuggestion) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            AIscendSectionHeader(
                eyebrow: "AI Personalisation",
                title: "Adaptive routine intelligence",
                subtitle: "Goal, timing, reminder, and difficulty suggestions shaped by your weekly rhythm."
            )

            RoutinePersonalisationStatusStrip(
                suggestions: suggestions,
                notificationState: notificationState
            )

            if insights.isEmpty && suggestions.isEmpty {
                emptyState
            } else {
                ForEach(insights) { insight in
                    RoutineInsightRow(insight: insight)
                }

                ForEach(suggestions) { suggestion in
                    if suggestion.type == .addReminder || suggestion.type == .enableNotifications {
                        SmartReminderSuggestionCard(
                            suggestion: suggestion,
                            notificationState: notificationState,
                            onEnable: { onEnableReminders(suggestion) },
                            onDismiss: { onDismiss(suggestion) }
                        )
                    } else {
                        AdaptiveSuggestionCard(
                            suggestion: suggestion,
                            onApply: { onApply(suggestion) },
                            onDismiss: { onDismiss(suggestion) }
                        )
                    }
                }
            }
        }
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel(.elevated)
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            AIscendIconOrb(symbol: "sparkles", accent: .sky, size: 44)

            Text("Complete your first mission to unlock insights.")
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)

            Text("AIscend will start spotting your strongest windows, weak categories, and difficulty readiness after a little routine history builds up.")
                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.62))
        )
    }
}

private struct RoutinePersonalisationStatusStrip: View {
    let suggestions: [RoutineSuggestion]
    let notificationState: NotificationManager.AuthorizationState

    private var hasDifficultySuggestion: Bool {
        suggestions.contains { suggestion in
            suggestion.type == .increaseDifficulty || suggestion.type == .reduceDifficulty || suggestion.type == .simplifyRoutine
        }
    }

    private var hasSmartReminderSuggestion: Bool {
        suggestions.contains { suggestion in
            suggestion.type == .addReminder || suggestion.type == .enableNotifications || suggestion.recommendedWindow != nil
        }
    }

    private var adaptiveSuggestionCount: Int {
        suggestions.filter { suggestion in
            suggestion.type == .moveHabitEarlier
                || suggestion.type == .focusWeakestArea
                || suggestion.type == .celebrateStrongestArea
                || suggestion.type == .addNewChallenge
        }.count
    }

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            statusPill(
                title: "Difficulty",
                value: hasDifficultySuggestion ? "Scaling" : "Watching",
                symbol: "dial.medium.fill",
                isActive: hasDifficultySuggestion
            )

            statusPill(
                title: "Reminders",
                value: notificationState == .enabled ? "Smart" : (hasSmartReminderSuggestion ? "Suggested" : "Ready"),
                symbol: "bell.badge.fill",
                isActive: notificationState == .enabled || hasSmartReminderSuggestion
            )

            statusPill(
                title: "Suggestions",
                value: adaptiveSuggestionCount > 0 ? "\(adaptiveSuggestionCount) live" : "Learning",
                symbol: "wand.and.stars",
                isActive: adaptiveSuggestionCount > 0
            )
        }
    }

    private func statusPill(
        title: String,
        value: String,
        symbol: String,
        isActive: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(isActive ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.textMuted)

            Text(value)
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.74)

            Text(title)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AIscendTheme.Spacing.small)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(isActive ? 0.74 : 0.52))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(isActive ? AIscendTheme.Colors.accentGlow.opacity(0.24) : AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }
}

struct AdaptiveSuggestionCard: View {
    let suggestion: RoutineSuggestion
    var onApply: () -> Void
    var onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                AIscendIconOrb(symbol: suggestion.category?.symbol ?? "wand.and.stars", accent: .sky, size: 44)

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                    HStack(spacing: AIscendTheme.Spacing.xSmall) {
                        if let category = suggestion.category {
                            RoutineCategoryPill(category: category)
                        }

                        if let window = suggestion.recommendedWindow {
                            AIscendBadge(title: window.title, symbol: "clock.fill", style: .neutral)
                        }
                    }

                    Text(suggestion.title)
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(suggestion.detail)
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            HStack(spacing: AIscendTheme.Spacing.small) {
                Button(action: onApply) {
                    AIscendButtonLabel(title: suggestion.primaryActionTitle, leadingSymbol: "checkmark")
                }
                .buttonStyle(AISmallCapsuleButtonStyle(variant: .primary))

                Button(action: onDismiss) {
                    Text("Dismiss")
                }
                .buttonStyle(AISmallCapsuleButtonStyle(variant: .secondary))
            }
        }
        .padding(AIscendTheme.Spacing.medium)
        .background(cardFill)
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(AIscendTheme.Colors.accentGlow.opacity(0.20), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous))
    }

    private var cardFill: some View {
        RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
            .fill(
                LinearGradient(
                    colors: [
                        AIscendTheme.Colors.surfaceHighlight.opacity(0.86),
                        AIscendTheme.Colors.accentDeep.opacity(0.18),
                        AIscendTheme.Colors.surfaceMuted.opacity(0.78)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
    }
}

struct SmartReminderSuggestionCard: View {
    let suggestion: RoutineSuggestion
    let notificationState: NotificationManager.AuthorizationState
    var onEnable: () -> Void
    var onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                AIscendIconOrb(symbol: "bell.badge.fill", accent: .dawn, size: 44)

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                    HStack(spacing: AIscendTheme.Spacing.xSmall) {
                        AIscendBadge(title: "Smart reminder", symbol: "bell.fill", style: .accent)
                        AIscendBadge(title: notificationState.badgeTitle, symbol: "shield.lefthalf.filled", style: .neutral)
                    }

                    Text(suggestion.title)
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)

                    Text(suggestion.detail)
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                }
            }

            HStack(spacing: AIscendTheme.Spacing.small) {
                Button(action: onEnable) {
                    AIscendButtonLabel(title: "Enable", leadingSymbol: "bell.fill")
                }
                .buttonStyle(AISmallCapsuleButtonStyle(variant: .primary))

                Button(action: onDismiss) {
                    Text("Not now")
                }
                .buttonStyle(AISmallCapsuleButtonStyle(variant: .secondary))
            }
        }
        .padding(AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.76))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(AIscendTheme.Colors.accentAmber.opacity(0.28), lineWidth: 1)
        )
    }
}

private struct RoutineInsightRow: View {
    let insight: RoutinePersonalisationInsight

    var body: some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
            AIscendIconOrb(symbol: insight.category?.symbol ?? "sparkles", accent: .mint, size: 38)

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                Text(insight.title)
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)

                Text(insight.detail)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .padding(AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.58))
        )
    }
}

struct RoutineCategoryPill: View {
    let category: RoutineHabitCategory

    var body: some View {
        AIscendBadge(title: category.title, symbol: category.symbol, style: .neutral)
    }
}

private struct AISmallCapsuleButtonStyle: ButtonStyle {
    let variant: AIscendButtonVariant
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .bold, design: .rounded))
            .foregroundStyle(variant.foreground)
            .padding(.horizontal, AIscendTheme.Spacing.medium)
            .padding(.vertical, AIscendTheme.Spacing.small)
            .background(
                Capsule(style: .continuous)
                    .fill(variant.background)
            )
            .overlay(
                Capsule(style: .continuous)
                    .stroke(variant.border, lineWidth: 1)
            )
            .scaleEffect(reduceMotion ? 1 : (configuration.isPressed ? 0.97 : 1))
            .animation(reduceMotion ? nil : AIscendTheme.Motion.press, value: configuration.isPressed)
    }
}

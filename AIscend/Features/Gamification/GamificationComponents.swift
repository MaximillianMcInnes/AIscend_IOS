//
//  GamificationComponents.swift
//  AIscend
//
//  Created by Codex on 5/22/26.
//

import SwiftUI

struct StreakFreezePill: View {
    let count: Int

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.xSmall) {
            Image(systemName: "shield.lefthalf.filled")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.accentCyan)

            Text("\(count) freeze\(count == 1 ? "" : "s")")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
                .lineLimit(1)
        }
        .padding(.horizontal, AIscendTheme.Spacing.small)
        .padding(.vertical, AIscendTheme.Spacing.xSmall)
        .background(
            Capsule(style: .continuous)
                .fill(AIscendTheme.Colors.accentCyan.opacity(0.12))
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke(AIscendTheme.Colors.accentCyan.opacity(0.30), lineWidth: 1)
        )
    }
}

struct WeeklyRewardCard: View {
    let xpState: UserXPState

    private var completedDays: Int {
        XPSystem.routineDayKeys(
            inWeekOf: .now,
            completedRoutineDayKeys: xpState.completedRoutineDayKeys
        ).count
    }

    private var nextThreshold: Int {
        if completedDays < 3 { return 3 }
        if completedDays < 5 { return 5 }
        if completedDays < 7 { return 7 }
        return 7
    }

    private var progress: Double {
        min(max(Double(completedDays) / Double(nextThreshold), 0), 1)
    }

    private var title: String {
        completedDays >= 7 ? "Perfect week secured" : "\(nextThreshold)-day bonus loading"
    }

    private var detail: String {
        if completedDays >= 7 {
            return "The strongest weekly XP bonus is in the bank."
        }

        return "\(max(nextThreshold - completedDays, 0)) more full routine day\(nextThreshold - completedDays == 1 ? "" : "s") to unlock the next bonus."
    }

    var body: some View {
        DashboardGlassCard(tone: .standard) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                    AIscendIconOrb(symbol: "calendar.circle.fill", accent: .mint, size: 44)

                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                        Text(title)
                            .font(.system(size: 20, weight: .bold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)

                        Text(detail)
                            .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    }

                    Spacer(minLength: 0)

                    Text("\(completedDays)/7")
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .monospacedDigit()
                }

                XPProgressBar(progress: progress, height: 10)

                HStack(spacing: AIscendTheme.Spacing.small) {
                    WeeklyRewardChip(title: "3 days", xp: 45, isActive: completedDays >= 3)
                    WeeklyRewardChip(title: "5 days", xp: 90, isActive: completedDays >= 5)
                    WeeklyRewardChip(title: "7 days", xp: 150, isActive: completedDays >= 7)
                }
            }
        }
    }
}

private struct WeeklyRewardChip: View {
    let title: String
    let xp: Int
    let isActive: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .aiscendTextStyle(.caption, color: isActive ? AIscendTheme.Colors.textPrimary : AIscendTheme.Colors.textMuted)

            Text("+\(xp) XP")
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(isActive ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.textMuted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AIscendTheme.Spacing.small)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(isActive ? 0.88 : 0.48))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(isActive ? AIscendTheme.Colors.accentGlow.opacity(0.24) : AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }
}

struct RewardUnlockedConfig: Equatable {
    let eyebrow: String
    let symbol: String
    let accent: RoutineAccent
    let title: String
    let subtitle: String
    let primaryCTATitle: String
    let secondaryCTATitle: String?

    init(
        eyebrow: String = "Reward unlocked",
        symbol: String,
        accent: RoutineAccent,
        title: String,
        subtitle: String,
        primaryCTATitle: String = "Okay",
        secondaryCTATitle: String? = nil
    ) {
        self.eyebrow = eyebrow
        self.symbol = symbol
        self.accent = accent
        self.title = title
        self.subtitle = subtitle
        self.primaryCTATitle = primaryCTATitle
        self.secondaryCTATitle = secondaryCTATitle
    }
}

struct RewardUnlockedOverlay: View {
    let config: RewardUnlockedConfig
    var onPrimary: () -> Void
    var onSecondary: (() -> Void)? = nil
    var onDismissBackdrop: () -> Void = {}

    @State private var appears = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            // Opaque enough that the page underneath never reads through the card.
            Rectangle()
                .fill(.ultraThinMaterial)
                .overlay(Color.black.opacity(0.55))
                .ignoresSafeArea()
                .opacity(appears ? 1 : 0)
                .onTapGesture(perform: onDismissBackdrop)

            VStack(spacing: AIscendTheme.Spacing.small) {
                ZStack {
                    PremiumParticleBurst(isActive: appears, color: config.accent.tint)
                        .scaleEffect(0.62)
                    Circle()
                        .fill(config.accent.tint.opacity(0.16))
                        .frame(width: 64, height: 64)
                    Image(systemName: config.symbol)
                        .font(.system(size: 30, weight: .bold))
                        .foregroundStyle(config.accent.gradient)
                }
                .frame(width: 96, height: 84)

                if config.eyebrow.caseInsensitiveCompare(config.title) != .orderedSame {
                    Text(config.eyebrow)
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .tracking(1.2)
                        .foregroundStyle(config.accent.tint)
                        .textCase(.uppercase)
                }

                Text(config.title)
                    .font(.system(size: 22, weight: .heavy, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)

                Text(config.subtitle)
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                Button(action: onPrimary) {
                    AIscendButtonLabel(title: config.primaryCTATitle)
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
                .padding(.top, AIscendTheme.Spacing.small)

                if let secondaryCTATitle = config.secondaryCTATitle, let onSecondary {
                    Button(action: onSecondary) {
                        Text(secondaryCTATitle)
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textMuted)
                            .frame(maxWidth: .infinity, minHeight: 36)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, AIscendTheme.Spacing.large)
            .padding(.top, AIscendTheme.Spacing.medium)
            .padding(.bottom, AIscendTheme.Spacing.large)
            .frame(maxWidth: 300)
            .background(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(AIscendTheme.Colors.secondaryBackground)
                    .overlay(
                        RoundedRectangle(cornerRadius: 28, style: .continuous)
                            .fill(AIscendPanelStyle.hero.fill)
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .stroke(config.accent.tint.opacity(0.3), lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.45), radius: 24, x: 0, y: 14)
            .padding(.horizontal, AIscendTheme.Spacing.large)
            .opacity(appears ? 1 : 0)
            .scaleEffect(appears ? 1 : 0.94)
        }
        .onAppear {
            AIscendHaptics.success()
            let animation = reduceMotion ? AIscendTheme.Motion.soft : AIscendTheme.Motion.reveal
            withAnimation(animation) {
                appears = true
            }
        }
    }
}

struct PremiumParticleBurst: View {
    let isActive: Bool
    let color: Color

    private let angles: [Double] = [0, 32, 76, 118, 166, 214, 252, 304]

    var body: some View {
        ZStack {
            ForEach(Array(angles.enumerated()), id: \.offset) { index, angle in
                Capsule(style: .continuous)
                    .fill(color.opacity(index.isMultiple(of: 2) ? 0.9 : 0.56))
                    .frame(width: 5, height: index.isMultiple(of: 2) ? 28 : 18)
                    .offset(y: isActive ? -62 : -22)
                    .rotationEffect(.degrees(angle))
                    .opacity(isActive ? 0.96 : 0)
                    .animation(.easeOut(duration: 0.58).delay(Double(index) * 0.025), value: isActive)
            }
        }
    }
}

struct PremiumRoutineCard: View {
    let step: RoutineStep
    let category: RoutineHabitCategory
    let difficulty: RoutineDifficultyLevel
    let estimatedMinutes: Int
    let xpReward: Int
    let action: () -> Void

    @State private var pulse = false

    var body: some View {
        Button {
            action()
            if !step.isComplete {
                withAnimation(.spring(response: 0.24, dampingFraction: 0.68)) {
                    pulse = true
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) {
                    withAnimation(.easeOut(duration: 0.18)) {
                        pulse = false
                    }
                }
            }
        } label: {
            HStack(alignment: .center, spacing: AIscendTheme.Spacing.medium) {
                ZStack {
                    AIscendIconOrb(symbol: step.isComplete ? "checkmark" : step.symbol, accent: step.accent, size: 44)
                        .opacity(step.isComplete ? 0.92 : 1)

                    if pulse || step.isComplete {
                        RoutineCompletionBurst(accent: step.accent)
                    }
                }

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                    HStack(spacing: AIscendTheme.Spacing.xSmall) {
                        AIscendBadge(title: category.title, symbol: category.symbol, style: .subtle)
                        AIscendBadge(title: difficulty.title, symbol: "dial.medium.fill", style: .neutral)
                    }

                    Text(step.title)
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .lineLimit(2)

                    Text(step.detail)
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                        .lineLimit(2)

                    HStack(spacing: AIscendTheme.Spacing.xSmall) {
                        AIscendBadge(title: "\(estimatedMinutes)m", symbol: "clock.fill", style: .subtle)
                        AIscendBadge(title: "+\(xpReward) XP", symbol: "bolt.fill", style: .subtle)
                    }
                }

                Spacer(minLength: 0)

                Image(systemName: step.isComplete ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(step.isComplete ? step.accent.tint : AIscendTheme.Colors.textMuted)
            }
            .padding(AIscendTheme.Spacing.medium)
            .background(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                    .fill(AIscendTheme.Colors.surfaceHighlight.opacity(step.isComplete ? 0.76 : 0.58))
            )
            .overlay(RoutineCompletionGlow(isActive: step.isComplete))
            .overlay(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                    .stroke(step.accent.tint.opacity(step.isComplete ? 0.32 : 0.14), lineWidth: 1)
            )
            .scaleEffect(pulse ? 1.012 : 1)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(step.title), \(step.isComplete ? "complete" : "not complete")")
    }
}

struct RoutineCompletionGlow: View {
    let isActive: Bool

    var body: some View {
        RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
            .fill(
                LinearGradient(
                    colors: [
                        AIscendTheme.Colors.accentGlow.opacity(isActive ? 0.16 : 0),
                        AIscendTheme.Colors.accentMint.opacity(isActive ? 0.08 : 0),
                        .clear
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .allowsHitTesting(false)
    }
}

struct RoutineCompletionBurst: View {
    let accent: RoutineAccent

    var body: some View {
        PremiumParticleBurst(isActive: true, color: accent.tint)
            .frame(width: 26, height: 26)
            .allowsHitTesting(false)
    }
}

enum RoutineDurationEstimator {
    static func estimatedDuration(for stepID: String, category: RoutineHabitCategory) -> Int {
        let searchable = stepID.lowercased()

        if searchable.contains("deep") || category == .focus {
            return 12
        }

        switch category {
        case .skincare, .grooming, .hydration:
            return 3
        case .movement, .nutrition:
            return 8
        case .recovery:
            return 6
        case .mindset, .planning, .reflection:
            return 4
        case .focus:
            return 12
        }
    }
}

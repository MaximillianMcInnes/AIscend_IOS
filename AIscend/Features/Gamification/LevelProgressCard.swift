//
//  LevelProgressCard.swift
//  AIscend
//
//  Created by Codex on 5/22/26.
//

import SwiftUI

struct XPProgressBar: View {
    let progress: Double
    var height: CGFloat = 12

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.72))

                Capsule(style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                AIscendTheme.Colors.accentMint,
                                AIscendTheme.Colors.accentCyan,
                                AIscendTheme.Colors.accentGlow
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: max(height, geometry.size.width * min(max(progress, 0), 1)))
                    .shadow(color: AIscendTheme.Colors.accentGlow.opacity(0.38), radius: 14, x: 0, y: 0)
            }
        }
        .frame(height: height)
        .animation(AIscendTheme.Motion.reveal, value: progress)
    }
}

struct LevelProgressCard: View {
    let xpState: UserXPState

    var body: some View {
        DashboardGlassCard(tone: .premium) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                    AIscendIconOrb(symbol: "sparkles.rectangle.stack.fill", accent: .sky, size: 48)

                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                        Text(xpState.currentLevelDefinition.identityText)
                            .font(.system(size: 22, weight: .bold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            .lineLimit(2)

                        Text("\(xpState.totalXP) total XP")
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                            .monospacedDigit()
                    }

                    Spacer(minLength: 0)

                    VStack(alignment: .trailing, spacing: 2) {
                        Text("LVL \(xpState.currentLevel)")
                            .font(.system(size: 24, weight: .black, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            .monospacedDigit()

                        Text("\(xpState.weeklyXP) this week")
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentGlow)
                            .monospacedDigit()
                    }
                }

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                    HStack {
                        Text("Next level")
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)

                        Spacer(minLength: 0)

                        Text("\(xpState.xpIntoCurrentLevel)/\(xpState.xpRequiredForNextLevel) XP")
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
                            .monospacedDigit()
                    }

                    XPProgressBar(progress: xpState.levelProgress)
                }
            }
        }
    }
}

struct LevelUpOverlay: View {
    let level: LevelDefinition
    var onDismiss: () -> Void = {}

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appears = false

    var body: some View {
        ZStack {
            Color.black.opacity(0.42)
                .ignoresSafeArea()
                .onTapGesture(perform: onDismiss)

            VStack(spacing: AIscendTheme.Spacing.medium) {
                ZStack {
                    Circle()
                        .fill(AIscendTheme.Colors.accentGlow.opacity(appears ? 0.28 : 0.08))
                        .frame(width: 170, height: 170)
                        .blur(radius: 20)

                    PremiumParticleBurst(isActive: appears, color: AIscendTheme.Colors.accentGlow)

                    AIscendIconOrb(symbol: "arrow.up.forward.circle.fill", accent: .sky, size: 88)
                        .scaleEffect(appears && !reduceMotion ? 1.05 : 0.88)
                }

                VStack(spacing: AIscendTheme.Spacing.xSmall) {
                    Text("Level Up")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentGlow)
                        .textCase(.uppercase)

                    Text(level.identityText)
                        .font(.system(size: 30, weight: .black, design: .rounded))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)

                    Text("Consistency is compounding.")
                        .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                }

                Button(action: onDismiss) {
                    AIscendButtonLabel(title: "Keep Going", leadingSymbol: "sparkles")
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
            }
            .padding(AIscendTheme.Spacing.xLarge)
            .frame(maxWidth: 340)
            .background(
                RoundedRectangle(cornerRadius: 34, style: .continuous)
                    .fill(AIscendPanelStyle.hero.fill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 34, style: .continuous)
                    .stroke(AIscendTheme.Colors.accentGlow.opacity(0.36), lineWidth: 1)
            )
            .shadow(color: AIscendTheme.Colors.accentGlow.opacity(0.28), radius: 34, x: 0, y: 18)
            .scaleEffect(appears && !reduceMotion ? 1 : 0.92)
            .opacity(appears ? 1 : 0)
        }
        .onAppear {
            AIscendHaptics.success()
            withAnimation(AIscendTheme.Motion.reveal) {
                appears = true
            }
        }
    }
}

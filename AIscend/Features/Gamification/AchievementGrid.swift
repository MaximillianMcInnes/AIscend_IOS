//
//  AchievementGrid.swift
//  AIscend
//
//  Created by Codex on 5/22/26.
//

import SwiftUI

struct AchievementGrid: View {
    let items: [AchievementDisplayItem]

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            AIscendSectionHeader(
                eyebrow: "Achievements",
                title: "Badge collection",
                subtitle: "Locked badges still show the path so progress has somewhere to land."
            )

            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 148), spacing: AIscendTheme.Spacing.small)],
                spacing: AIscendTheme.Spacing.small
            ) {
                ForEach(items) { item in
                    AchievementBadgeCard(item: item)
                }
            }
        }
    }
}

struct AchievementBadgeCard: View {
    let item: AchievementDisplayItem

    private var accent: RoutineAccent {
        switch item.definition.rarity {
        case .common, .uncommon:
            .mint
        case .rare, .epic:
            .sky
        case .legendary:
            .dawn
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
                ZStack {
                    Circle()
                        .fill(accent.gradient)
                        .opacity(item.isUnlocked ? 0.24 : 0.08)
                        .frame(width: 44, height: 44)

                    Image(systemName: item.definition.icon)
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(item.isUnlocked ? AIscendTheme.Colors.textPrimary : AIscendTheme.Colors.textMuted)
                }
                .blur(radius: item.isUnlocked ? 0 : 0.6)

                Spacer(minLength: 0)

                Text(item.definition.rarity.title)
                    .aiscendTextStyle(.caption, color: item.isUnlocked ? accent.tint : AIscendTheme.Colors.textMuted)
            }

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                Text(item.definition.title)
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(item.isUnlocked ? AIscendTheme.Colors.textPrimary : AIscendTheme.Colors.textSecondary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.82)

                Text(item.definition.description)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                    .lineLimit(3)
            }

            XPProgressBar(progress: item.progress, height: 7)
                .opacity(item.isUnlocked ? 1 : 0.54)

            Text(item.progressLabel)
                .aiscendTextStyle(.caption, color: item.isUnlocked ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.textMuted)
        }
        .frame(maxWidth: .infinity, minHeight: 184, alignment: .topLeading)
        .padding(AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            AIscendTheme.Colors.surfaceHighlight.opacity(item.isUnlocked ? 0.88 : 0.42),
                            AIscendTheme.Colors.surfaceMuted.opacity(item.isUnlocked ? 0.82 : 0.50)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(item.isUnlocked ? accent.tint.opacity(0.26) : AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
        .shadow(color: item.isUnlocked ? accent.glow.opacity(0.22) : .clear, radius: 18, x: 0, y: 10)
        .saturation(item.isUnlocked ? 1 : 0.45)
        .opacity(item.isUnlocked ? 1 : 0.72)
    }
}

struct AchievementUnlockOverlay: View {
    let achievement: UserAchievement
    var onDismiss: () -> Void = {}

    @State private var appears = false

    private var definition: AchievementDefinition {
        AchievementSystem.definition(for: achievement.id)
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.38)
                .ignoresSafeArea()
                .onTapGesture(perform: onDismiss)

            VStack(spacing: AIscendTheme.Spacing.medium) {
                ZStack {
                    PremiumParticleBurst(isActive: appears, color: AIscendTheme.Colors.accentGlow)
                    AIscendIconOrb(symbol: definition.icon, accent: .dawn, size: 86)
                }
                .frame(width: 150, height: 130)

                VStack(spacing: AIscendTheme.Spacing.xSmall) {
                    Text("Badge Unlocked")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentGlow)
                        .textCase(.uppercase)

                    Text(definition.title)
                        .font(.system(size: 28, weight: .black, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .multilineTextAlignment(.center)

                    Text(definition.description)
                        .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                        .multilineTextAlignment(.center)
                }

                Button(action: onDismiss) {
                    AIscendButtonLabel(title: "Nice", leadingSymbol: "medal.fill")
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
                    .stroke(AIscendTheme.Colors.accentGlow.opacity(0.34), lineWidth: 1)
            )
            .shadow(color: AIscendTheme.Colors.accentGlow.opacity(0.28), radius: 34, x: 0, y: 18)
            .opacity(appears ? 1 : 0)
            .scaleEffect(appears ? 1 : 0.92)
        }
        .onAppear {
            AIscendHaptics.success()
            withAnimation(AIscendTheme.Motion.reveal) {
                appears = true
            }
        }
    }
}

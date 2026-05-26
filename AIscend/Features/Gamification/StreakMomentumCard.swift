//
//  StreakMomentumCard.swift
//  AIscend
//
//  Created by Codex on 5/22/26.
//

import SwiftUI

struct StreakMomentumCard: View {
    let snapshot: StreakSnapshot
    let xpState: UserXPState
    var onOpenConsistency: () -> Void = {}

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var glow = false

    private var isHot: Bool {
        snapshot.currentStreak >= 7
    }

    private var weeklyCount: Int {
        snapshot.weeklyProgress.completedDays
    }

    var body: some View {
        Button(action: onOpenConsistency) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                        AIscendBadge(
                            title: snapshot.statusTitle,
                            symbol: snapshot.checkedInToday ? "checkmark.seal.fill" : "flame.fill",
                            style: .accent
                        )

                        Text("\(snapshot.currentStreak)")
                            .font(.system(size: 54, weight: .black, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            .monospacedDigit()

                        Text(snapshot.currentStreak == 1 ? "day streak" : "days streak")
                            .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textSecondary)
                    }

                    Spacer(minLength: 0)

                    ZStack {
                        Circle()
                            .fill(AIscendTheme.Colors.accentAmber.opacity(glow && !reduceMotion ? 0.28 : 0.14))
                            .frame(width: 92, height: 92)
                            .blur(radius: isHot ? 16 : 10)

                        Image(systemName: isHot ? "flame.fill" : "flame")
                            .font(.system(size: 44, weight: .black))
                            .foregroundStyle(
                                LinearGradient(
                                    colors: [
                                        AIscendTheme.Colors.accentAmber,
                                        isHot ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.accentAmber.opacity(0.72)
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .scaleEffect(glow && isHot && !reduceMotion ? 1.08 : 1)
                    }
                }

                Text(snapshot.motivationalLine)
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                XPProgressBar(progress: snapshot.progressToNextMilestone, height: 9)

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: AIscendTheme.Spacing.small) {
                        StreakMetric(title: "Best", value: "\(snapshot.bestStreak)d", symbol: "crown.fill")
                        StreakMetric(title: "Week", value: "\(weeklyCount)/7", symbol: "calendar")
                        StreakMetric(title: "Next", value: "\(snapshot.nextMilestone)d", symbol: "target")
                        StreakFreezePill(count: xpState.streakFreezeState.availableCount)
                    }

                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                        HStack(spacing: AIscendTheme.Spacing.small) {
                            StreakMetric(title: "Best", value: "\(snapshot.bestStreak)d", symbol: "crown.fill")
                            StreakMetric(title: "Week", value: "\(weeklyCount)/7", symbol: "calendar")
                        }
                        HStack(spacing: AIscendTheme.Spacing.small) {
                            StreakMetric(title: "Next", value: "\(snapshot.nextMilestone)d", symbol: "target")
                            StreakFreezePill(count: xpState.streakFreezeState.availableCount)
                        }
                    }
                }
            }
            .padding(AIscendTheme.Spacing.xLarge)
            .background(cardBackground)
            .clipShape(RoundedRectangle(cornerRadius: AIscendTheme.Radius.extraLarge, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.extraLarge, style: .continuous)
                    .stroke(
                        isHot ? AIscendTheme.Colors.accentAmber.opacity(0.34) : AIscendTheme.Colors.borderSubtle,
                        lineWidth: 1
                    )
            )
            .shadow(color: AIscendTheme.Colors.accentAmber.opacity(isHot ? 0.18 : 0.08), radius: isHot ? 26 : 16, x: 0, y: 14)
        }
        .buttonStyle(.plain)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.9).repeatForever(autoreverses: true)) {
                glow = true
            }
        }
        .accessibilityLabel("Open streak momentum")
    }

    private var cardBackground: some View {
        ZStack {
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.extraLarge, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            AIscendTheme.Colors.cardGradientStart.opacity(0.98),
                            isHot ? AIscendTheme.Colors.accentDeep.opacity(0.40) : AIscendTheme.Colors.surfaceMuted.opacity(0.96),
                            AIscendTheme.Colors.cardGradientEnd.opacity(0.98)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            RadialGradient(
                colors: [
                    AIscendTheme.Colors.accentAmber.opacity(isHot ? 0.20 : 0.10),
                    .clear
                ],
                center: .topTrailing,
                startRadius: 4,
                endRadius: 260
            )

            RadialGradient(
                colors: [
                    AIscendTheme.Colors.accentGlow.opacity(isHot ? 0.12 : 0.05),
                    .clear
                ],
                center: .bottomLeading,
                startRadius: 0,
                endRadius: 220
            )
        }
    }
}

private struct StreakMetric: View {
    let title: String
    let value: String
    let symbol: String

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.xSmall) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.accentGlow)

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                    .lineLimit(1)

                Text(value)
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .monospacedDigit()
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, AIscendTheme.Spacing.small)
        .padding(.vertical, AIscendTheme.Spacing.small)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.72))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }
}

//
//  ChallengeDashboardCard.swift
//  AIscend
//

import SwiftUI

struct ChallengeDashboardCard: View {
    @ObservedObject var manager: ChallengeManager
    let isPremium: Bool
    var onOpen: () -> Void

    @State private var didTrackView = false
    @State private var glow = false

    private var participant: ChallengeParticipant? {
        manager.participant
    }

    private var points: Int {
        participant?.totalPoints ?? 0
    }

    private var rankLabel: String {
        if let rank = participant?.rank, rank > 0 {
            return "#\(rank)"
        }

        return "--"
    }

    private var progress: Double {
        let target = max(points, 0) < 5_000 ? 5_000 : 12_000
        return min(Double(points) / Double(target), 1)
    }

    var body: some View {
        Button {
            AIscendHaptics.softImpact()
            onOpen()
        } label: {
            DashboardGlassCard(tone: .premium) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.mediumLarge) {
                    HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                            HStack(spacing: AIscendTheme.Spacing.xSmall) {
                                Image(systemName: isPremium ? "crown.fill" : "sparkles")
                                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                                Text(manager.challenge.title)
                                    .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.accentGlow)
                            }

                            Text("Earn up to \(manager.challenge.rewardDisplayAmount)")
                                .font(.system(size: 28, weight: .bold))
                                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.78)

                            Text("Complete summer glow-up missions, build streaks, refer friends, and climb the leaderboard before August ends.")
                                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)

                            Text(isPremium ? "Premium boost active: 3x points." : "Open to everyone. Premium earns 3x points.")
                                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentAmber)
                        }

                        Spacer(minLength: AIscendTheme.Spacing.small)

                        VStack(alignment: .trailing, spacing: AIscendTheme.Spacing.xxSmall) {
                            Text(rankLabel)
                                .font(.system(size: 24, weight: .bold))
                                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                                .monospacedDigit()
                            Text(manager.challenge.daysLeft == 1 ? "1 day left" : "\(manager.challenge.daysLeft)d left")
                                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                        }
                    }

                    HStack(spacing: AIscendTheme.Spacing.small) {
                        ChallengeCardPill(symbol: "sparkles", title: "\(points)", subtitle: "points")
                        ChallengeCardPill(symbol: "person.2.fill", title: "\(participant?.referralCount ?? 0)", subtitle: "referrals")
                        ChallengeCardPill(symbol: "flame.fill", title: "\(participant?.currentStreak ?? 0)d", subtitle: "streak")
                    }

                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                        GeometryReader { proxy in
                            ZStack(alignment: .leading) {
                                Capsule()
                                    .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.8))
                                Capsule()
                                    .fill(
                                        LinearGradient(
                                            colors: [
                                                AIscendTheme.Colors.accentGlow,
                                                AIscendTheme.Colors.accentPrimary,
                                                AIscendTheme.Colors.accentCyan
                                            ],
                                            startPoint: .leading,
                                            endPoint: .trailing
                                        )
                                    )
                                    .frame(width: max(10, proxy.size.width * progress))
                                    .shadow(color: AIscendTheme.Colors.accentGlow.opacity(glow ? 0.46 : 0.18), radius: 14)
                            }
                        }
                        .frame(height: 8)

                        Text(ChallengeRules.eligibilityDisclaimer)
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .buttonStyle(PressableScaleButtonStyle(pressedScale: 0.985, pressedOpacity: 0.98))
        .onAppear {
            guard !didTrackView else { return }
            didTrackView = true
            AIScendPaywallAnalytics.track("challenge_card_viewed")
            withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) {
                glow.toggle()
            }
        }
    }
}

private struct ChallengeCardPill: View {
    let symbol: String
    let title: String
    let subtitle: String

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.xSmall) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(AIscendTheme.Colors.accentGlow)

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .monospacedDigit()
                    .lineLimit(1)
                Text(subtitle)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, AIscendTheme.Spacing.small)
        .padding(.vertical, AIscendTheme.Spacing.xSmall)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.76))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }
}

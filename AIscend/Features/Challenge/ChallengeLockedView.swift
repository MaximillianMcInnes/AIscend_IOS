//
//  ChallengeLockedView.swift
//  AIscend
//

import SwiftUI

struct ChallengeLockedView: View {
    var onUnlockChallenge: () -> Void

    var body: some View {
        ZStack {
            AIscendBackdrop()
            DashboardAmbientLayer()

            ScrollView(showsIndicators: false) {
                VStack(spacing: AIscendTheme.Spacing.large) {
                    DashboardGlassCard(tone: .hero) {
                        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.mediumLarge) {
                            HStack {
                                Image(systemName: "bolt.fill")
                                    .font(.system(size: 18, weight: .bold))
                                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                                    .frame(width: 42, height: 42)
                                    .background(Circle().fill(AIscendTheme.Colors.accentGlow.opacity(0.14)))

                                Spacer()

                                Text("3x points")
                                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentGlow)
                                    .padding(.horizontal, AIscendTheme.Spacing.small)
                                    .padding(.vertical, AIscendTheme.Spacing.xxSmall)
                                    .background(Capsule().fill(AIscendTheme.Colors.accentGlow.opacity(0.14)))
                            }

                            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                                Text("Premium Challenge Boost")
                                    .aiscendTextStyle(.screenTitle, color: AIscendTheme.Colors.textPrimary)

                                Text("The challenge is open to everyone. Premium gives you 3x challenge points, badges, and a faster climb on the leaderboard.")
                                    .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }

                            Button {
                                AIScendPaywallAnalytics.track("challenge_paywall_tapped")
                                AIscendHaptics.mediumImpact()
                                onUnlockChallenge()
                            } label: {
                                AIscendButtonLabel(title: "Unlock 3x Points", leadingSymbol: "crown.fill", trailingSymbol: "arrow.right")
                            }
                            .buttonStyle(AIscendButtonStyle(variant: .primary))
                        }
                    }

                    DashboardGlassCard {
                        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                            Text("What Premium boosts")
                                .aiscendTextStyle(.sectionTitle, color: AIscendTheme.Colors.textPrimary)

                            ChallengeBenefitRow(symbol: "sparkles", title: "3x challenge points", detail: "Triple points from verified XP, streaks, referrals, scans, and routine consistency.")
                            ChallengeBenefitRow(symbol: "chart.line.uptrend.xyaxis", title: "Climb the leaderboard", detail: "See your rank and point split without exposing private email addresses.")
                            ChallengeBenefitRow(symbol: "number", title: "Social visibility bonus", detail: "Public #aiscend glow-up posts can be reviewed as a weighting signal based on views and engagement.")
                            ChallengeBenefitRow(symbol: "checkmark.seal.fill", title: "Verified rewards", detail: ChallengeRules.eligibilityDisclaimer)
                        }
                    }
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, AIscendTheme.Spacing.xLarge)
                .padding(.bottom, AIscendTheme.Layout.floatingTabBarClearance)
            }
        }
        .navigationTitle("Challenge")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            AIScendPaywallAnalytics.track("challenge_locked_viewed")
        }
        .preferredColorScheme(.dark)
    }
}

private struct ChallengeBenefitRow: View {
    let symbol: String
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(AIscendTheme.Colors.accentGlow)
                .frame(width: 30, height: 30)
                .background(Circle().fill(AIscendTheme.Colors.accentGlow.opacity(0.12)))

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                Text(title)
                    .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)
                Text(detail)
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

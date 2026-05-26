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
                                Image(systemName: "lock.fill")
                                    .font(.system(size: 18, weight: .bold))
                                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                                    .frame(width: 42, height: 42)
                                    .background(Circle().fill(AIscendTheme.Colors.accentGlow.opacity(0.14)))

                                Spacer()

                                Text("Premium")
                                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentGlow)
                                    .padding(.horizontal, AIscendTheme.Spacing.small)
                                    .padding(.vertical, AIscendTheme.Spacing.xxSmall)
                                    .background(Capsule().fill(AIscendTheme.Colors.accentGlow.opacity(0.14)))
                            }

                            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                                Text("Premium Challenge")
                                    .aiscendTextStyle(.screenTitle, color: AIscendTheme.Colors.textPrimary)

                                Text("Upgrade to Premium to enter the AIscend $100 Challenge, earn XP, unlock badges, and compete on the leaderboard.")
                                    .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }

                            Button {
                                AIScendPaywallAnalytics.track("challenge_paywall_tapped")
                                AIscendHaptics.mediumImpact()
                                onUnlockChallenge()
                            } label: {
                                AIscendButtonLabel(title: "Unlock Challenge", leadingSymbol: "crown.fill", trailingSymbol: "arrow.right")
                            }
                            .buttonStyle(AIscendButtonStyle(variant: .primary))
                        }
                    }

                    DashboardGlassCard {
                        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                            Text("What Premium unlocks")
                                .aiscendTextStyle(.sectionTitle, color: AIscendTheme.Colors.textPrimary)

                            ChallengeBenefitRow(symbol: "sparkles", title: "Earn up to $100", detail: "Compete through verified XP, streaks, referrals, scans, and routine consistency.")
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

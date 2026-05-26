//
//  ChallengeLeaderboardView.swift
//  AIscend
//

import SwiftUI

struct ChallengeLeaderboardView: View {
    let participants: [ChallengeParticipant]
    let currentUserID: String?

    private var topThree: [ChallengeParticipant] {
        Array(participants.prefix(3))
    }

    private var remaining: [ChallengeParticipant] {
        Array(participants.dropFirst(3))
    }

    private var currentUser: ChallengeParticipant? {
        guard let currentUserID else { return nil }
        return participants.first { $0.uid == currentUserID }
    }

    var body: some View {
        DashboardGlassCard {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.mediumLarge) {
                HStack {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                        Text("Leaderboard")
                            .aiscendTextStyle(.sectionTitle, color: AIscendTheme.Colors.textPrimary)
                        Text("Public names only. Emails stay private.")
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                    }

                    Spacer()

                    Image(systemName: "chart.bar.xaxis")
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                }

                if participants.isEmpty {
                    Text("Be the first premium climber on the board.")
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, AIscendTheme.Spacing.medium)
                } else {
                    ChallengePodium(participants: topThree)

                    if let currentUser, !topThree.contains(where: { $0.uid == currentUser.uid }) {
                        ChallengeLeaderboardRow(
                            participant: currentUser,
                            fallbackRank: currentUser.rank ?? 0,
                            isCurrentUser: true
                        )
                    }

                    VStack(spacing: AIscendTheme.Spacing.small) {
                        ForEach(Array(remaining.enumerated()), id: \.element.uid) { index, participant in
                            ChallengeLeaderboardRow(
                                participant: participant,
                                fallbackRank: index + 4,
                                isCurrentUser: participant.uid == currentUserID
                            )
                        }
                    }
                }
            }
        }
        .onAppear {
            AIScendPaywallAnalytics.track("challenge_leaderboard_viewed")
        }
    }
}

private struct ChallengePodium: View {
    let participants: [ChallengeParticipant]

    var body: some View {
        HStack(alignment: .bottom, spacing: AIscendTheme.Spacing.small) {
            podiumSlot(index: 1, height: 128)
            podiumSlot(index: 0, height: 158)
            podiumSlot(index: 2, height: 108)
        }
    }

    @ViewBuilder
    private func podiumSlot(index: Int, height: CGFloat) -> some View {
        if participants.indices.contains(index) {
            let participant = participants[index]
            VStack(spacing: AIscendTheme.Spacing.xSmall) {
                Image(systemName: index == 0 ? "crown.fill" : "medal.fill")
                    .foregroundStyle(index == 0 ? AIscendTheme.Colors.accentAmber : AIscendTheme.Colors.accentGlow)
                    .font(.system(size: 20, weight: .bold))
                Text(participant.publicDisplayName)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text("\(participant.totalPoints)")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    .monospacedDigit()
                Text("#\(participant.rank ?? index + 1)")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
            }
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .padding(AIscendTheme.Spacing.small)
            .background(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                    .fill(AIscendTheme.Colors.surfaceHighlight.opacity(index == 0 ? 0.94 : 0.66))
            )
            .overlay(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                    .stroke(index == 0 ? AIscendTheme.Colors.accentGlow.opacity(0.42) : AIscendTheme.Colors.borderSubtle, lineWidth: 1)
            )
        } else {
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.34))
                .frame(maxWidth: .infinity)
                .frame(height: height)
        }
    }
}

private struct ChallengeLeaderboardRow: View {
    let participant: ChallengeParticipant
    let fallbackRank: Int
    let isCurrentUser: Bool

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            Text("#\(participant.rank ?? fallbackRank)")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(isCurrentUser ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.textMuted)
                .monospacedDigit()
                .frame(width: 42, alignment: .leading)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: AIscendTheme.Spacing.xSmall) {
                    Text(participant.publicDisplayName)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .lineLimit(1)
                    if participant.currentStreak >= 7 {
                        ChallengeMiniBadge(symbol: "flame.fill")
                    }
                    if participant.referralCount >= 3 {
                        ChallengeMiniBadge(symbol: "person.2.fill")
                    }
                }

                Text("\(participant.currentStreak)d streak - \(participant.referralCount) referrals")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                    .lineLimit(1)
            }

            Spacer(minLength: AIscendTheme.Spacing.small)

            Text("\(participant.totalPoints)")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .monospacedDigit()
        }
        .padding(AIscendTheme.Spacing.small)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                .fill(isCurrentUser ? AIscendTheme.Colors.accentPrimary.opacity(0.16) : AIscendTheme.Colors.surfaceHighlight.opacity(0.52))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                .stroke(isCurrentUser ? AIscendTheme.Colors.accentGlow.opacity(0.38) : AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }
}

private struct ChallengeMiniBadge: View {
    let symbol: String

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 9, weight: .bold))
            .foregroundStyle(AIscendTheme.Colors.accentGlow)
            .padding(4)
            .background(Circle().fill(AIscendTheme.Colors.accentGlow.opacity(0.14)))
    }
}

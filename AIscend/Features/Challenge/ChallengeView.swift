//
//  ChallengeView.swift
//  AIscend
//

import SwiftUI

struct ChallengeView: View {
    @ObservedObject var manager: ChallengeManager
    let isPremium: Bool
    var onUnlockChallenge: () -> Void
    var onCompleteRoutine: () -> Void
    var onInviteFriends: () -> Void
    var onUploadProgressPhoto: () -> Void
    var onStartScan: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var animatedPoints = 0
    @State private var showConfetti = false
    @State private var heroGlows = false

    private var participant: ChallengeParticipant? {
        manager.participant
    }

    private var totalPoints: Int {
        participant?.totalPoints ?? 0
    }

    var body: some View {
        challengeDashboard
        .task {
            await manager.loadCurrentChallenge()
            await manager.loadParticipant()
            await manager.loadLeaderboard()
        }
        .onAppear {
            AIScendPaywallAnalytics.track("challenge_opened", params: ["is_premium": isPremium])
            animatedPoints = totalPoints
            withAnimation(.easeInOut(duration: 1.8).repeatForever(autoreverses: true)) {
                heroGlows.toggle()
            }
        }
        .onChange(of: manager.lastEarnedEvent) { _, event in
            guard let event else { return }
            animatePoints(to: totalPoints)
            if event.points >= 100 || event.eventType.pointBucket == .streak {
                triggerMilestoneFeedback(event)
            }
        }
    }

    private var challengeDashboard: some View {
        ZStack {
            AIscendBackdrop()
            DashboardAmbientLayer()

            ScrollView(showsIndicators: false) {
                VStack(spacing: AIscendTheme.Spacing.large) {
                    heroCard

                    if !manager.isJoined {
                        joinCard
                    }

                    premiumBoostCard
                    metricsGrid
                    breakdownCard
                    rewardProgressCard
                    ctaGrid
                    socialBoostCard
                    ChallengeLeaderboardView(participants: manager.leaderboard, currentUserID: participant?.uid)
                    ChallengeRulesView(challenge: manager.challenge)
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, AIscendTheme.Spacing.xLarge)
                .padding(.bottom, AIscendTheme.Layout.floatingTabBarClearance)
            }

            if showConfetti {
                ChallengeConfettiBurst()
                    .transition(.opacity)
                    .allowsHitTesting(false)
            }
        }
        .navigationTitle("Challenge")
        .navigationBarTitleDisplayMode(.inline)
        .preferredColorScheme(.dark)
    }

    private var heroCard: some View {
        DashboardGlassCard(tone: .hero) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.mediumLarge) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                        Text(manager.challenge.title)
                            .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.accentGlow)
                        Text("Earn up to \(manager.challenge.rewardDisplayAmount)")
                            .font(.system(size: 38, weight: .bold))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.72)
                        Text("Complete your summer glow-up missions, build streaks, refer friends, and climb the AIscend leaderboard before August ends.")
                            .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer(minLength: AIscendTheme.Spacing.small)

                    ZStack {
                        Circle()
                            .fill(AIscendTheme.Colors.accentGlow.opacity(heroGlows ? 0.24 : 0.12))
                            .frame(width: 76, height: 76)
                            .blur(radius: 8)
                        Image(systemName: "crown.fill")
                            .font(.system(size: 28, weight: .bold))
                            .foregroundStyle(AIscendTheme.Colors.accentAmber)
                    }
                }

                HStack(spacing: AIscendTheme.Spacing.medium) {
                    ChallengeHeroMetric(title: "Rank", value: participant?.rank.map { "#\($0)" } ?? "--")
                    ChallengeHeroMetric(title: "Points", value: "\(animatedPoints)")
                    ChallengeHeroMetric(title: "Days left", value: "\(manager.challenge.daysLeft)")
                }

                Text(ChallengeRules.eligibilityDisclaimer)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var joinCard: some View {
        DashboardGlassCard(tone: .premium) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                Text("Join the summer challenge")
                    .aiscendTextStyle(.sectionTitle, color: AIscendTheme.Colors.textPrimary)
                Text("Free and premium users can enter. Your challenge events are saved as audit records and rechecked server-side before any reward eligibility is confirmed.")
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    Task { await manager.joinChallenge() }
                } label: {
                    AIscendButtonLabel(title: "Join Challenge", leadingSymbol: "sparkles", trailingSymbol: "arrow.right")
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
            }
        }
    }

    private var premiumBoostCard: some View {
        DashboardGlassCard(tone: .premium) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                HStack(spacing: AIscendTheme.Spacing.small) {
                    Image(systemName: "bolt.fill")
                        .foregroundStyle(AIscendTheme.Colors.accentAmber)
                    Text(isPremium ? "Premium boost active" : "Premium boost")
                        .aiscendTextStyle(.sectionTitle, color: AIscendTheme.Colors.textPrimary)
                }

                Text(isPremium ? "You are earning 3x challenge points on routines, streaks, scans, referrals, and synced XP." : "Challenge access is free. Premium users earn 3x points to climb faster.")
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                if !isPremium {
                    Button {
                        AIScendPaywallAnalytics.track("challenge_premium_boost_tapped")
                        onUnlockChallenge()
                    } label: {
                        AIscendButtonLabel(title: "Unlock 3x Points", leadingSymbol: "crown.fill", trailingSymbol: "arrow.right")
                    }
                    .buttonStyle(AIscendButtonStyle(variant: .secondary))
                }
            }
        }
    }

    private var metricsGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: AIscendTheme.Spacing.small) {
            ChallengeMetricTile(symbol: "flame.fill", title: "Current streak", value: "\(participant?.currentStreak ?? 0)d")
            ChallengeMetricTile(symbol: "person.2.fill", title: "Referrals", value: "\(participant?.referralCount ?? 0)")
            ChallengeMetricTile(symbol: "checkmark.circle.fill", title: "Routines", value: "\(participant?.routinesCompleted ?? 0)")
            ChallengeMetricTile(symbol: "camera.viewfinder", title: "Scans", value: "\(participant?.scansCompleted ?? 0)")
        }
    }

    private var breakdownCard: some View {
        DashboardGlassCard {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                Text("XP breakdown")
                    .aiscendTextStyle(.sectionTitle, color: AIscendTheme.Colors.textPrimary)

                ChallengeBreakdownRow(title: "XP points", value: participant?.xpPoints ?? 0, color: AIscendTheme.Colors.accentCyan)
                ChallengeBreakdownRow(title: "Referral points", value: participant?.referralPoints ?? 0, color: AIscendTheme.Colors.accentAmber)
                ChallengeBreakdownRow(title: "Streak points", value: participant?.streakPoints ?? 0, color: AIscendTheme.Colors.accentGlow)
                ChallengeBreakdownRow(title: "Routine points", value: participant?.routinePoints ?? 0, color: AIscendTheme.Colors.success)
                ChallengeBreakdownRow(title: "Scan points", value: participant?.scanPoints ?? 0, color: AIscendTheme.Colors.accentMint)
            }
        }
    }

    private var rewardProgressCard: some View {
        DashboardGlassCard(tone: .premium) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                HStack {
                    Text("Reward tier progress")
                        .aiscendTextStyle(.sectionTitle, color: AIscendTheme.Colors.textPrimary)
                    Spacer()
                    Text("up to \(manager.challenge.rewardDisplayAmount)")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentGlow)
                }

                ForEach(ChallengeRewardTier.all) { tier in
                    ChallengeTierRow(tier: tier, rank: participant?.rank)
                }
            }
        }
    }

    private var ctaGrid: some View {
        VStack(spacing: AIscendTheme.Spacing.small) {
            Button(action: onCompleteRoutine) {
                AIscendButtonLabel(title: "Complete Today's Routine", leadingSymbol: "checkmark.seal.fill")
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))

            HStack(spacing: AIscendTheme.Spacing.small) {
                Button {
                    AIScendPaywallAnalytics.track("challenge_invite_tapped")
                    onInviteFriends()
                } label: {
                    AIscendButtonLabel(title: "Invite Friends", leadingSymbol: "person.badge.plus")
                }
                .buttonStyle(AIscendButtonStyle(variant: .secondary))

                Button(action: onStartScan) {
                    AIscendButtonLabel(title: "Start Scan", leadingSymbol: "camera.aperture")
                }
                .buttonStyle(AIscendButtonStyle(variant: .secondary))
            }

            Button(action: onUploadProgressPhoto) {
                AIscendButtonLabel(title: "Upload Progress Photo", leadingSymbol: "photo.badge.plus")
            }
            .buttonStyle(AIscendButtonStyle(variant: .ghost))
        }
    }

    private var socialBoostCard: some View {
        DashboardGlassCard(tone: .subtle) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                HStack(spacing: AIscendTheme.Spacing.small) {
                    Image(systemName: "number")
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    Text("Social visibility bonus")
                        .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)
                }

                Text("Post real glow-up progress with #aiscend on TikTok, Instagram, YouTube, or similar platforms. Public views and engagement may improve reward weighting during verification, but rewards are never guaranteed.")
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func animatePoints(to value: Int) {
        guard !reduceMotion else {
            animatedPoints = value
            return
        }

        withAnimation(.spring(response: 0.42, dampingFraction: 0.82)) {
            animatedPoints = value
        }
    }

    private func triggerMilestoneFeedback(_ event: ChallengeEvent) {
        AIScendPaywallAnalytics.track(
            "challenge_reward_tier_reached",
            params: [
                "event_type": event.eventType.rawValue,
                "points": event.points
            ]
        )

        guard !reduceMotion else { return }
        withAnimation(.easeOut(duration: 0.18)) {
            showConfetti = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.25) {
            withAnimation(.easeOut(duration: 0.22)) {
                showConfetti = false
            }
        }
    }
}

private struct ChallengeHeroMetric: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
            Text(value)
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .monospacedDigit()
                .lineLimit(1)
            Text(title)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AIscendTheme.Spacing.small)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.62))
        )
    }
}

private struct ChallengeMetricTile: View {
    let symbol: String
    let title: String
    let value: String

    var body: some View {
        DashboardGlassCard(tone: .subtle) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                Image(systemName: symbol)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                Text(value)
                    .font(.system(size: 26, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                Text(title)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                    .lineLimit(1)
            }
        }
    }
}

private struct ChallengeBreakdownRow: View {
    let title: String
    let value: Int
    let color: Color

    private var progress: Double {
        min(Double(value) / 5_000, 1)
    }

    var body: some View {
        VStack(spacing: AIscendTheme.Spacing.xSmall) {
            HStack {
                Text(title)
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                Spacer()
                Text("\(value)")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .monospacedDigit()
            }
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.7))
                    Capsule()
                        .fill(color)
                        .frame(width: max(6, proxy.size.width * progress))
                }
            }
            .frame(height: 6)
        }
    }
}

private struct ChallengeTierRow: View {
    let tier: ChallengeRewardTier
    let rank: Int?

    private var isReached: Bool {
        guard let rank, rank > 0 else { return false }
        return rank <= tier.rankThreshold
    }

    var body: some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
            Image(systemName: tier.accentSymbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(isReached ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.textMuted)
                .frame(width: 30, height: 30)
                .background(Circle().fill((isReached ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.surfaceHighlight).opacity(0.14)))

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                Text(tier.title)
                    .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)
                Text(tier.detail)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
            }

            Spacer()

            Image(systemName: isReached ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(isReached ? AIscendTheme.Colors.success : AIscendTheme.Colors.textMuted)
        }
    }
}

private struct ChallengeConfettiBurst: View {
    @State private var animate = false

    private let pieces: [ChallengeConfettiPiece] = [
        .init(x: -120, y: -210, delay: 0.00, color: AIscendTheme.Colors.accentGlow),
        .init(x: -74, y: -176, delay: 0.04, color: AIscendTheme.Colors.accentCyan),
        .init(x: -30, y: -232, delay: 0.08, color: AIscendTheme.Colors.accentAmber),
        .init(x: 22, y: -190, delay: 0.02, color: AIscendTheme.Colors.success),
        .init(x: 72, y: -238, delay: 0.06, color: AIscendTheme.Colors.accentGlow),
        .init(x: 118, y: -174, delay: 0.10, color: AIscendTheme.Colors.accentMint),
        .init(x: -96, y: -110, delay: 0.12, color: AIscendTheme.Colors.accentAmber),
        .init(x: 96, y: -108, delay: 0.14, color: AIscendTheme.Colors.accentCyan)
    ]

    var body: some View {
        ZStack {
            ForEach(pieces) { piece in
                Circle()
                    .fill(piece.color)
                    .frame(width: 8, height: 8)
                    .offset(x: animate ? piece.x : 0, y: animate ? piece.y : 0)
                    .opacity(animate ? 0 : 1)
                    .scaleEffect(animate ? 0.65 : 1.2)
                    .animation(.easeOut(duration: 0.95).delay(piece.delay), value: animate)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            animate = true
        }
    }
}

private struct ChallengeConfettiPiece: Identifiable {
    let id = UUID()
    let x: CGFloat
    let y: CGFloat
    let delay: Double
    let color: Color
}

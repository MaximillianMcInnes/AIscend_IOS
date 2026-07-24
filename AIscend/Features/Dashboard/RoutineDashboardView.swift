//
//  RoutineDashboardView.swift
//  AIscend
//
//  Created by Codex on 4/7/26.
//

import Foundation
import SwiftUI
import UIKit

struct RoutineDashboardView: View {
    @Bindable var model: AppModel
    let session: AuthSessionStore
    @ObservedObject var dailyCheckInStore: DailyCheckInStore
    @ObservedObject var dailyPhotoStore: DailyPhotoStore
    @ObservedObject var hydrationStore: HydrationTrackingStore
    @ObservedObject var electrolyteStore: ElectrolyteTrackingStore
    @ObservedObject var badgeManager: BadgeManager
    @ObservedObject var gamificationStore: GamificationStore
    @ObservedObject var routineIntelligenceStore: RoutineIntelligenceStore
    @ObservedObject var challengeManager: ChallengeManager
    let isPremium: Bool
    @StateObject private var scanTrendStore = DashboardScanTrendStore()
    @StateObject private var referralViewModel = ReferralViewModel()
    var onOpenAdvisor: () -> Void = {}
    var onOpenHydrationChat: (String) -> Void = { _ in }
    var onOpenRoutine: () -> Void = {}
    var onOpenCheckIn: () -> Void = {}
    var onOpenConsistency: () -> Void = {}
    var onOpenDailyPhoto: () -> Void = {}
    var onCaptureDailyPhoto: () -> Void = {}
    var onOpenScan: () -> Void = {}
    var onOpenSkinLabs: () -> Void = {}
    var onOpenLookalike: () -> Void = {}
    var onOpenStyle: () -> Void = {}
    var onOpenVoiceMaxxing: () -> Void = {}
    var onOpenMogBattle: () -> Void = {}
    var onOpenGlowUpRoutine: () -> Void = {}
    var onOpenHydration: () -> Void = {}
    var onOpenAccount: () -> Void = {}
    var onOpenReferrals: () -> Void = {}
    var onOpenChallenge: () -> Void = {}
    var onOpenProgress: () -> Void = {}
    var onRequestPremiumFeature: (AIScendPremiumFeature, String) -> Void = { _, _ in }
    var onRefine: () -> Void = {}

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEEE, d MMM"
        return formatter
    }()

    private var snapshot: DashboardSnapshot {
        DashboardSnapshot.live(from: model)
    }

    private var dashboardStreakSnapshot: StreakSnapshot {
        dailyCheckInStore.snapshot
    }

    private var dashboardXPState: UserXPState {
        gamificationStore.xpState
    }

    private var dashboardTrendPhase: DashboardScanTrendPhase {
        scanTrendStore.phase
    }

    private var firstName: String {
        let sourceName = (session.user?.displayName ?? model.profile.displayName)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard !sourceName.isEmpty else {
            return "Climber"
        }

        return sourceName.split(separator: " ").first.map(String.init) ?? sourceName
    }

    private var avatarInitials: String {
        if let sessionInitials = session.user?.initials, !sessionInitials.isEmpty {
            return sessionInitials
        }

        let parts = model.profile.displayName
            .split(separator: " ")
            .map(String.init)

        if parts.count >= 2 {
            return String(parts.prefix(2).compactMap(\.first)).uppercased()
        }

        let fallback = String(model.profile.displayName.prefix(2)).uppercased()
        return fallback.isEmpty ? "AI" : fallback
    }

    private var avatarRemoteURL: URL? {
        session.user?.photoURL
    }

    private var avatarLocalURL: URL? {
        model.profileAvatarURL
    }

    private var liveStreakDays: Int {
        dashboardStreakSnapshot.currentStreak
    }

    private var checkedInToday: Bool {
        dashboardStreakSnapshot.checkedInToday
    }

    private var todayLabel: String {
        Self.dateFormatter.string(from: .now)
    }

    private var liveTrendModel: DashboardScanTrendModel? {
        if case .loaded(let model) = dashboardTrendPhase {
            return model
        }

        return nil
    }

    private var routineAnalyticsSnapshot: RoutineAnalyticsSnapshot {
        RoutineAnalyticsEngine.makeSnapshot(
            records: routineIntelligenceStore.completionRecords,
            routineSections: model.dailyRoutineSections,
            streakSnapshot: dashboardStreakSnapshot
        )
    }

    private var dashboardCurrentScore: Double? {
        liveTrendModel?.latestScore
    }

    private var dashboardPredictedScore: Double? {
        liveTrendModel?.predictedScore
    }

    private var currentScoreDetail: String {
        liveTrendModel == nil ? "Save a scan to unlock score" : "Score"
    }

    private var currentScoreTitle: String {
        liveTrendModel == nil ? "Current score" : "Latest saved scan"
    }

    private var predictedScoreDetail: String {
        liveTrendModel == nil ? "Save scans to unlock projections" : "Graph projection"
    }

    private var featuredDailyPhotoEntry: DailyPhotoEntry? {
        dailyPhotoStore.todayEntry ?? dailyPhotoStore.recentEntries(limit: 1).first
    }

    private var dailyPhotoArchiveLabel: String {
        dailyPhotoStore.captureCount == 1 ? "1 day saved" : "\(dailyPhotoStore.captureCount) days saved"
    }

    private var dailyPhotoStatusLabel: String {
        dailyPhotoStore.hasPhotoToday ? "Captured" : "Open"
    }

    private var dailyPhotoHeadline: String {
        dailyPhotoStore.hasPhotoToday ? "Today's photo is already in." : "Today's photo is still waiting."
    }

    private var dailyPhotoDetail: String {
        if dailyPhotoStore.hasPhotoToday {
            return dailyPhotoStore.captureCount > 1
                ? "Retake it if you want a sharper frame, or open the archive to compare the run."
                : "Your first frame is saved. Keep the ritual moving or open the archive to review it."
        }

        return "Use the in-app camera to snap a clean frame now, then let the archive build itself day by day."
    }

    private var dailyPhotoPrimaryActionTitle: String {
        dailyPhotoStore.hasPhotoToday ? "Retake Today's Photo" : "Take Today's Photo"
    }

    private var dailyPhotoSecondaryActionTitle: String {
        dailyPhotoStore.captureCount > 0 ? "Open Daily Photos" : "View Archive"
    }

    var body: some View {
        ZStack {
            AIscendBackdrop()
            reportAmbientLayer

            GeometryReader { geometry in
                ScrollView(showsIndicators: false) {
                    dashboardContent(in: geometry)
                        .frame(maxWidth: .infinity)
                }
                .safeAreaInset(edge: .bottom) {
                    Color.clear
                        .frame(
                            height: AIscendTheme.Layout.floatingTabBarClearance
                            + AIscendTheme.Spacing.large
                        )
                }
            }
        }
        .task(id: session.user?.id) {
            await scanTrendStore.loadScans(for: session.user)
            await referralViewModel.loadReferralDashboard()
            await challengeManager.recordReferralProgress(
                referralCount: referralViewModel.qualifiedCount,
                premiumReferralCount: referralViewModel.hasPremium ? referralViewModel.qualifiedCount : 0
            )
        }
        .onChange(of: referralViewModel.qualifiedCount) { _, count in
            Task {
                await challengeManager.recordReferralProgress(
                    referralCount: count,
                    premiumReferralCount: referralViewModel.hasPremium ? count : 0
                )
            }
        }
        .preferredColorScheme(.dark)
    }

    private func dashboardContent(in geometry: GeometryProxy) -> some View {
        let outerPadding = geometry.size.width >= 760
            ? AIscendTheme.Spacing.xxLarge
            : AIscendTheme.Spacing.screenInset

        let centeredMaxWidth: CGFloat = geometry.size.width >= 1100
            ? 900
            : geometry.size.width >= 760
            ? 760
            : max(0, geometry.size.width - (outerPadding * 2))

        return VStack(spacing: 0) {
            HStack(spacing: 0) {
                Spacer(minLength: 0)

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    reportHeader
                    DailyStreakSection(
                        snapshot: dashboardStreakSnapshot,
                        onOpenConsistency: onOpenConsistency
                    )
                    reportScoreRow
                    referralWidget

                    ChartSection(
                        snapshot: snapshot,
                        trendPhase: dashboardTrendPhase,
                        onOpenScan: onOpenScan,
                        onOpenProgress: onOpenProgress
                    )

                    ChallengeDashboardCard(
                        manager: challengeManager,
                        isPremium: isPremium,
                        onOpen: onOpenChallenge
                    )

                    aestheticLabsSection
                    routineActionGrid
                    glowUpRoutineWidget
                    dailyPhotosAccessWidget

                }
                .frame(maxWidth: centeredMaxWidth, alignment: .leading)
                .padding(.horizontal, outerPadding)
                .padding(.top, AIscendTheme.Spacing.xLarge)
                .padding(.bottom, AIscendTheme.Spacing.large)

                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity)
        }
        .frame(maxWidth: .infinity, alignment: .top)
    }

    private var referralWidget: some View {
        Button(action: onOpenReferrals) {
            HStack(alignment: .center, spacing: AIscendTheme.Spacing.medium) {
                ZStack {
                    Circle()
                        .fill(AIscendTheme.Colors.accentGlow.opacity(0.18))
                        .frame(width: 52, height: 52)

                    Image(systemName: "gift.fill")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                }

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                    Text("Earn Premium")
                        .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)

                    Text("\(referralViewModel.qualifiedCount) referrals • \(dashboardReferralNextReward)")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                        .lineLimit(2)
                }

                Spacer(minLength: AIscendTheme.Spacing.small)

                Image(systemName: "chevron.right")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
            }
            .padding(AIscendTheme.Spacing.large)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                AIscendTheme.Colors.surfaceGlass.opacity(0.96),
                                AIscendTheme.Colors.accentDeep.opacity(0.22)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                    .stroke(AIscendTheme.Colors.accentGlow.opacity(0.18), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private var dashboardReferralNextReward: String {
        guard let next = ReferralMilestone.all.first(where: { referralViewModel.qualifiedCount < $0.count }) else {
            return "Ambassador tier unlocked"
        }

        return "Next: \(next.title)"
    }

    private var reportAmbientLayer: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(hex: "120425").opacity(0.82),
                    AIscendTheme.Colors.appBackground,
                    Color(hex: "0A0614").opacity(0.96)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            Circle()
                .fill(
                    LinearGradient(
                        colors: [
                            AIscendTheme.Colors.accentPrimary.opacity(0.54),
                            AIscendTheme.Colors.accentDeep.opacity(0.24),
                            .clear
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: 420, height: 420)
                .blur(radius: 36)
                .offset(x: 120, y: -220)

            Circle()
                .fill(AIscendTheme.Colors.accentDeep.opacity(0.28))
                .frame(width: 360, height: 360)
                .blur(radius: 42)
                .offset(x: 170, y: 60)

            Circle()
                .fill(AIscendTheme.Colors.accentGlow.opacity(0.14))
                .frame(width: 280, height: 280)
                .blur(radius: 28)
                .offset(x: -150, y: -120)
        }
        .ignoresSafeArea()
    }

    private var routineCommandHero: some View {
        DashboardGlassCard(tone: .hero) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: AIscendTheme.Spacing.large) {
                        routineHeroCopy
                        Spacer(minLength: AIscendTheme.Spacing.medium)
                        routineHeroScore
                    }

                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                        routineHeroCopy
                        routineHeroScore
                    }
                }

                StreakMomentumCard(
                    snapshot: dashboardStreakSnapshot,
                    xpState: dashboardXPState,
                    onOpenConsistency: onOpenConsistency
                )
            }
        }
    }

    private var routineHeroCopy: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(alignment: .center, spacing: AIscendTheme.Spacing.small) {
                AIscendBadge(
                    title: todayLabel,
                    symbol: "calendar",
                    style: .accent
                )

                Spacer(minLength: AIscendTheme.Spacing.small)

                reportHeaderActions
            }

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                Text("\(model.greeting), \(firstName)")
                    .font(.system(size: 32, weight: .black, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                Text("Today's routine command center")
                    .font(.system(size: 18, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)

                Text(snapshot.headerSubtitle)
                    .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var routineHeroScore: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(alignment: .firstTextBaseline, spacing: AIscendTheme.Spacing.small) {
                Text(dashboardCurrentScore.map(scoreText) ?? "Scan needed")
                    .font(.system(size: 48, weight: .black, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .monospacedDigit()

                Text("now")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
            }

            HStack(spacing: AIscendTheme.Spacing.small) {
                routineMiniMetric(
                    title: "Projected",
                    value: dashboardPredictedScore.map(scoreText) ?? "Scan needed",
                    symbol: "chart.line.uptrend.xyaxis",
                    accent: .mint
                )

                routineMiniMetric(
                    title: "Streak",
                    value: "\(liveStreakDays)d",
                    symbol: checkedInToday ? "checkmark.seal.fill" : "flame.fill",
                    accent: .dawn
                )
            }

            Button(action: onOpenScan) {
                AIscendButtonLabel(
                    title: "Start New Scan",
                    leadingSymbol: "camera.aperture"
                )
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
        }
        .frame(minWidth: 240, maxWidth: .infinity, alignment: .leading)
        .padding(AIscendTheme.Spacing.large)
        .background(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(Color.black.opacity(0.22))
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .stroke(AIscendTheme.Colors.borderStrong, lineWidth: 1)
        )
    }

    private var routineActionGrid: some View {
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: 150), spacing: AIscendTheme.Spacing.small)],
            spacing: AIscendTheme.Spacing.small
        ) {
            RoutineQuickActionTile(
                title: "Mog Battle",
                detail: "Compare faces",
                symbol: "person.2.fill",
                accent: .dawn,
                action: onOpenMogBattle
            )

            RoutineQuickActionTile(
                title: "Glow-Up",
                detail: isPremium ? "Saved plan" : "Premium",
                symbol: isPremium ? "sparkles" : "lock.fill",
                accent: .dawn,
                action: onOpenGlowUpRoutine
            )

            RoutineQuickActionTile(
                title: "Daily photo",
                detail: dailyPhotoStatusLabel,
                symbol: dailyPhotoStore.hasPhotoToday ? "checkmark.seal.fill" : "camera.aperture",
                accent: .mint,
                action: onCaptureDailyPhoto
            )

            RoutineQuickActionTile(
                title: "Hydration",
                detail: "Log intake",
                symbol: "drop.fill",
                accent: .sky,
                action: onOpenHydration
            )
        }
    }

    private var aestheticLabsSection: some View {
        DashboardGlassCard(tone: .premium) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                AIscendSectionHeader(
                    eyebrow: "AIscend Labs",
                    title: "Face-led dashboards",
                    subtitle: "Jump into skin analysis, celebrity reference matching, or practical style guidance from your latest scan."
                )

                VStack(spacing: 0) {
                    RoutineLabShortcutRow(
                        title: "Skin Labs",
                        detail: "Skin score, texture signals, before and after preview.",
                        symbol: "face.smiling.inverse",
                        accent: .mint,
                        action: onOpenSkinLabs
                    )

                    Divider()
                        .overlay(AIscendTheme.Colors.borderSubtle)

                    RoutineLabShortcutRow(
                        title: "Celebrity Lookalike",
                        detail: "Ranked style references for entertainment and inspiration.",
                        symbol: "person.2.fill",
                        accent: .dawn,
                        action: onOpenLookalike
                    )

                    Divider()
                        .overlay(AIscendTheme.Colors.borderSubtle)

                    RoutineLabShortcutRow(
                        title: "AIscend Style",
                        detail: "Palette, materials, hair, accessories, and outfit rules.",
                        symbol: "tshirt.fill",
                        accent: .sky,
                        action: onOpenStyle
                    )

                    Divider()
                        .overlay(AIscendTheme.Colors.borderSubtle)

                    RoutineLabShortcutRow(
                        title: "VoiceMaxxing",
                        detail: "Record, measure, train, and track your speaking voice.",
                        symbol: "waveform.and.mic",
                        accent: .mint,
                        action: onOpenVoiceMaxxing
                    )
                }
            }
        }
    }

    private func routineMiniMetric(title: String, value: String, symbol: String, accent: RoutineAccent) -> some View {
        HStack(spacing: AIscendTheme.Spacing.xSmall) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(accent.tint)

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                    .lineLimit(1)

                Text(value)
                    .font(.system(size: 16, weight: .bold, design: .rounded))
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
                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.64))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(accent.tint.opacity(0.22), lineWidth: 1)
        )
    }

    private var reportHeader: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                    reportHeaderCopy
                    Spacer(minLength: AIscendTheme.Spacing.small)
                    reportHeaderActions
                }

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                    reportHeaderCopy
                    reportHeaderActions
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var reportHeaderCopy: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            AIscendBadge(
                title: todayLabel,
                symbol: "calendar",
                style: .neutral
            )

            Text("Today")
                .font(.system(size: 42, weight: .black, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)

            Text(checkedInToday ? "Protected today" : "\(model.greeting), \(firstName)")
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundStyle(checkedInToday ? AIscendTheme.Colors.textSecondary : AIscendTheme.Colors.accentGlow)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var reportHeaderActions: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            AIscendTopBarButton(symbol: "camera.aperture", highlighted: true, action: onOpenScan)
            headerStreakPill

            Button(action: onOpenAccount) {
                ProfileAvatarView(
                    localURL: avatarLocalURL,
                    remoteURL: avatarRemoteURL,
                    initials: avatarInitials,
                    size: 44
                )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Open account")
        }
    }

    private var headerStreakPill: some View {
        Button(action: onOpenConsistency) {
            HStack(spacing: AIscendTheme.Spacing.xSmall) {
                Image(systemName: checkedInToday ? "flame.fill" : "flame")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)

                Text("\(liveStreakDays) days")
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)

                Image(systemName: snapshotHasFreeze ? "shield.fill" : "shield")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.accentCyan)
            }
            .foregroundStyle(AIscendTheme.Colors.textPrimary)
            .padding(.horizontal, AIscendTheme.Spacing.medium)
            .frame(height: 44)
            .background(
                Capsule(style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.16),
                                AIscendTheme.Colors.accentDeep.opacity(0.34)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .background(.ultraThinMaterial, in: Capsule(style: .continuous))
            )
            .overlay(
                Capsule(style: .continuous)
                    .stroke(AIscendTheme.Colors.accentGlow.opacity(0.20), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(liveStreakDays) day streak")
    }

    private var snapshotHasFreeze: Bool {
        dashboardStreakSnapshot.freezesRemaining > 0
    }

    private var reportScoreRow: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
                reportMetricCard(
                    title: currentScoreTitle,
                    value: dashboardCurrentScore.map(scoreText) ?? "Scan needed",
                    detail: currentScoreDetail,
                    highlighted: false
                )

                reportMetricCard(
                    title: "Predicted score",
                    value: dashboardPredictedScore.map(scoreText) ?? "Scan needed",
                    detail: predictedScoreDetail,
                    highlighted: true
                )
            }

            VStack(spacing: AIscendTheme.Spacing.small) {
                reportMetricCard(
                    title: currentScoreTitle,
                    value: dashboardCurrentScore.map(scoreText) ?? "Scan needed",
                    detail: currentScoreDetail,
                    highlighted: false
                )

                reportMetricCard(
                    title: "Predicted score",
                    value: dashboardPredictedScore.map(scoreText) ?? "Scan needed",
                    detail: predictedScoreDetail,
                    highlighted: true
                )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var glowUpRoutineWidget: some View {
        DashboardGlassCard(tone: .hero) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                        AIscendBadge(
                            title: isPremium ? "Saved Glow-Up" : "Premium Glow-Up",
                            symbol: isPremium ? "sparkles" : "lock.shield.fill",
                            style: .accent
                        )

                        Text(isPremium ? "Glow-Up routine" : "Unlock Glow-Up routine")
                            .font(.system(size: 28, weight: .bold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)

                        Text(isPremium ? "Open the scan-generated plan saved to your profile, with sections for haircut, brows, jaw, lips, side profile, skin, and general actions." : "Premium opens the scan-generated plan so you can act on haircut, brows, jaw, lips, side profile, skin, and general actions.")
                            .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer(minLength: 0)

                    AIscendIconOrb(symbol: "wand.and.stars", accent: .dawn, size: 54)
                }

                Button {
                    UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                    onOpenGlowUpRoutine()
                } label: {
                    AIscendButtonLabel(
                        title: isPremium ? "Open Glow-Up Routine" : "Unlock Glow-Up Routine",
                        leadingSymbol: isPremium ? "sparkles.rectangle.stack.fill" : "lock.fill"
                    )
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
            }
        }
    }

    private var dailyPhotosAccessWidget: some View {
        DashboardGlassCard(tone: .hero) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                        AIscendBadge(
                            title: dailyPhotoStore.hasPhotoToday ? "Captured today" : "Open today",
                            symbol: dailyPhotoStore.hasPhotoToday ? "checkmark.seal.fill" : "camera.aperture",
                            style: .accent
                        )

                        Text("Today's photo")
                            .font(.system(size: 28, weight: .bold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.82)

                        Text(dailyPhotoHeadline)
                            .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer(minLength: 0)

                    AIscendTopBarButton(symbol: "arrow.up.right", highlighted: true, action: onOpenDailyPhoto)
                }

                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                        DailyPhotosWidgetPreviewCard(
                            store: dailyPhotoStore,
                            entry: featuredDailyPhotoEntry,
                            isTodayCaptured: dailyPhotoStore.hasPhotoToday
                        )
                        .frame(width: 210)

                        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                            Text(dailyPhotoDetail)
                                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)

                            VStack(spacing: AIscendTheme.Spacing.small) {
                                DailyPhotosWidgetMetaPill(
                                    title: "Saved",
                                    value: dailyPhotoArchiveLabel,
                                    symbol: "photo.stack.fill"
                                )
                                DailyPhotosWidgetMetaPill(
                                    title: "Run",
                                    value: "\(dailyPhotoStore.currentStreakDays())d",
                                    symbol: "sparkles.rectangle.stack.fill"
                                )
                                DailyPhotosWidgetMetaPill(
                                    title: "Status",
                                    value: dailyPhotoStatusLabel,
                                    symbol: dailyPhotoStore.hasPhotoToday ? "checkmark.circle.fill" : "sun.max.fill"
                                )
                            }

                            VStack(spacing: AIscendTheme.Spacing.small) {
                                Button(action: onCaptureDailyPhoto) {
                                    AIscendButtonLabel(
                                        title: dailyPhotoPrimaryActionTitle,
                                        leadingSymbol: dailyPhotoStore.hasPhotoToday ? "camera.fill" : "camera.aperture"
                                    )
                                }
                                .buttonStyle(AIscendButtonStyle(variant: .primary))

                                Button(action: onOpenDailyPhoto) {
                                    AIscendButtonLabel(
                                        title: dailyPhotoSecondaryActionTitle,
                                        leadingSymbol: "square.grid.2x2.fill"
                                    )
                                }
                                .buttonStyle(AIscendButtonStyle(variant: .secondary))
                            }
                        }
                        .frame(minWidth: 260, alignment: .leading)
                    }

                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                        DailyPhotosWidgetPreviewCard(
                            store: dailyPhotoStore,
                            entry: featuredDailyPhotoEntry,
                            isTodayCaptured: dailyPhotoStore.hasPhotoToday
                        )
                        .frame(maxWidth: 320)
                        .frame(maxWidth: .infinity, alignment: .center)

                        Text(dailyPhotoDetail)
                            .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)

                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: AIscendTheme.Spacing.small) {
                                DailyPhotosWidgetMetaPill(
                                    title: "Saved",
                                    value: dailyPhotoArchiveLabel,
                                    symbol: "photo.stack.fill"
                                )
                                .frame(minWidth: 108, maxWidth: .infinity)

                                DailyPhotosWidgetMetaPill(
                                    title: "Run",
                                    value: "\(dailyPhotoStore.currentStreakDays())d",
                                    symbol: "sparkles.rectangle.stack.fill"
                                )
                                .frame(minWidth: 96, maxWidth: .infinity)

                                DailyPhotosWidgetMetaPill(
                                    title: "Status",
                                    value: dailyPhotoStatusLabel,
                                    symbol: dailyPhotoStore.hasPhotoToday ? "checkmark.circle.fill" : "sun.max.fill"
                                )
                                .frame(minWidth: 108, maxWidth: .infinity)
                            }

                            VStack(spacing: AIscendTheme.Spacing.small) {
                                DailyPhotosWidgetMetaPill(
                                    title: "Saved",
                                    value: dailyPhotoArchiveLabel,
                                    symbol: "photo.stack.fill"
                                )

                                DailyPhotosWidgetMetaPill(
                                    title: "Run",
                                    value: "\(dailyPhotoStore.currentStreakDays())d",
                                    symbol: "sparkles.rectangle.stack.fill"
                                )

                                DailyPhotosWidgetMetaPill(
                                    title: "Status",
                                    value: dailyPhotoStatusLabel,
                                    symbol: dailyPhotoStore.hasPhotoToday ? "checkmark.circle.fill" : "sun.max.fill"
                                )
                            }
                        }

                        VStack(spacing: AIscendTheme.Spacing.small) {
                            Button(action: onCaptureDailyPhoto) {
                                AIscendButtonLabel(
                                    title: dailyPhotoPrimaryActionTitle,
                                    leadingSymbol: dailyPhotoStore.hasPhotoToday ? "camera.fill" : "camera.aperture"
                                )
                            }
                            .buttonStyle(AIscendButtonStyle(variant: .primary))

                            Button(action: onOpenDailyPhoto) {
                                AIscendButtonLabel(
                                    title: dailyPhotoSecondaryActionTitle,
                                    leadingSymbol: "square.grid.2x2.fill"
                                )
                            }
                            .buttonStyle(AIscendButtonStyle(variant: .secondary))
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity)
    }

    private func reportMetricCard(title: String, value: String, detail: String, highlighted: Bool) -> some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            Text(title)
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(Color.white.opacity(highlighted ? 0.88 : 0.62))
                .lineLimit(1)
                .minimumScaleFactor(0.82)

            Text(value)
                .font(.system(size: 44, weight: .black, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.78)

            Text(detail)
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(Color.white.opacity(highlighted ? 0.80 : 0.70))
                .lineLimit(1)
                .minimumScaleFactor(0.78)
        }
        .frame(maxWidth: .infinity, minHeight: 128, alignment: .leading)
        .padding(AIscendTheme.Spacing.large)
        .background(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(
                    highlighted
                    ? AnyShapeStyle(
                        LinearGradient(
                            colors: [
                                AIscendTheme.Colors.accentSoft,
                                AIscendTheme.Colors.accentPrimary,
                                AIscendTheme.Colors.accentDeep
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    : AnyShapeStyle(
                        LinearGradient(
                            colors: [
                                Color(hex: "11131C").opacity(0.98),
                                Color(hex: "171021").opacity(0.98)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                )
        )
        .shadow(
            color: highlighted ? AIscendTheme.Colors.accentPrimary.opacity(0.30) : Color.black.opacity(0.32),
            radius: 22,
            x: 0,
            y: 12
        )
        .overlay(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .stroke(highlighted ? Color.white.opacity(0.16) : AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }

    private func scoreText(_ value: Double) -> String {
        String(format: "%.1f", value)
    }
}

private struct RoutineQuickActionTile: View {
    let title: String
    let detail: String
    let symbol: String
    let accent: RoutineAccent
    let action: () -> Void

    var body: some View {
        Button {
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            action()
        } label: {
            HStack(spacing: AIscendTheme.Spacing.small) {
                AIscendIconOrb(symbol: symbol, accent: accent, size: 42)

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                    Text(title)
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.78)

                    Text(detail)
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.78)
                }

                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
            .padding(AIscendTheme.Spacing.medium)
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(AIscendTheme.Colors.surfaceGlass.opacity(0.92))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(accent.tint.opacity(0.22), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}

private struct RoutineLabShortcutRow: View {
    let title: String
    let detail: String
    let symbol: String
    let accent: RoutineAccent
    let action: () -> Void

    var body: some View {
        Button {
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            action()
        } label: {
            HStack(alignment: .center, spacing: AIscendTheme.Spacing.medium) {
                AIscendIconOrb(symbol: symbol, accent: accent, size: 44)

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                    Text(title)
                        .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.78)

                    Text(detail)
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: AIscendTheme.Spacing.small)

                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
            }
            .frame(maxWidth: .infinity, minHeight: 78, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct DailyPhotosWidgetMetaPill: View {
    let title: String
    let value: String
    let symbol: String

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            ZStack {
                Circle()
                    .fill(AIscendTheme.Colors.surfaceInteractive.opacity(0.86))
                    .frame(width: 30, height: 30)

                Image(systemName: symbol)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                    .lineLimit(1)

                Text(value)
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.76)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, AIscendTheme.Spacing.small)
        .padding(.vertical, AIscendTheme.Spacing.small)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.82))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }
}

private struct DailyPhotosWidgetPreviewCard: View {
    @ObservedObject var store: DailyPhotoStore
    let entry: DailyPhotoEntry?
    let isTodayCaptured: Bool

    private var surfaceShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 22, style: .continuous)
    }

    private var previewLabel: String {
        if isTodayCaptured {
            return "Saved today"
        }

        return entry == nil ? "Camera ready" : "Latest saved"
    }

    private var title: String {
        guard let entry else {
            return "Take one clean frame"
        }

        if isTodayCaptured {
            return entry.createdAt.formatted(date: .omitted, time: .shortened)
        }

        if let date = DailyPhotoStore.date(from: entry.ymd) {
            return date.formatted(.dateTime.month(.abbreviated).day())
        }

        return entry.ymd
    }

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            surfaceShape
                .fill(
                    LinearGradient(
                        colors: [
                            AIscendTheme.Colors.surfaceHighlight.opacity(0.96),
                            AIscendTheme.Colors.surfaceMuted.opacity(0.98)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            if let entry, let url = store.imageURL(for: entry) {
                AIscendCachedImage(localURL: url, maxPixelDimension: 900, contentMode: .fill) {
                    placeholderContent
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
            } else {
                placeholderContent
            }

            LinearGradient(
                colors: [
                    Color.clear,
                    AIscendTheme.Colors.overlayDark.opacity(0.88)
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                Text(previewLabel.uppercased())
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentGlow)

                Text(title)
                    .font(.system(size: 21, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
            }
            .padding(AIscendTheme.Spacing.mediumLarge)
        }
        .frame(maxWidth: .infinity)
        .aspectRatio(3.0 / 4.0, contentMode: .fit)
        .clipShape(surfaceShape)
    }

    private var placeholderContent: some View {
        ZStack {
            LinearGradient(
                colors: [
                    AIscendTheme.Colors.accentDeep.opacity(0.40),
                    AIscendTheme.Colors.surfaceMuted.opacity(0.96)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                AIscendIconOrb(symbol: "camera.aperture", accent: .sky, size: 48)

                Text("No photo yet")
                    .aiscendTextStyle(.cardTitle)

                Text("Save one clean frame to start the timeline.")
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    .lineLimit(2)
            }
            .padding(AIscendTheme.Spacing.mediumLarge)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

#Preview {
    RoutineDashboardView(
        model: {
            let model = AppModel()
            model.profile.name = "Max Voss"
            model.profile.intention = "Sharpen lower-face structure, protect presentation quality, and keep the total read moving upward."
            model.profile.focusTrack = .mastery
            model.profile.anchors = [.movement, .planning, .reflection]
            model.analysisGoals = [.jawline, .skin, .symmetry]
            model.toggleStep("mission")
            model.toggleStep("deep-work")
            return model
        }(),
        session: AuthSessionStore(),
        dailyCheckInStore: DailyCheckInStore(),
        dailyPhotoStore: DailyPhotoStore(),
        hydrationStore: HydrationTrackingStore(),
        electrolyteStore: ElectrolyteTrackingStore(),
        badgeManager: BadgeManager(),
        gamificationStore: GamificationStore(),
        routineIntelligenceStore: RoutineIntelligenceStore(),
        challengeManager: ChallengeManager(),
        isPremium: false
    )
}

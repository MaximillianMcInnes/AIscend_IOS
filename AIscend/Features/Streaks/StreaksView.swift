//
//  StreaksView.swift
//  AIscend
//
//  Created by Codex on 4/8/26.
//

import SwiftUI

struct StreaksView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @ObservedObject var dailyCheckInStore: DailyCheckInStore
    @ObservedObject var badgeManager: BadgeManager
    @ObservedObject var notificationManager: NotificationManager

    let onOpenCheckIn: () -> Void
    let onDismiss: () -> Void

    @StateObject private var shareCoordinator = ShareCoordinator()
    @State private var lastRenderedStreak = 0
    @State private var streakPulse = false
    @State private var sparkBurstID = 0
    @State private var showsSparkBurst = false
    @State private var claimedRewardOutcome: WeeklyRewardClaimOutcome?

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 7)

    private var snapshot: StreakSnapshot {
        dailyCheckInStore.snapshot
    }

    private var todayRecord: DailyCheckInRecord? {
        dailyCheckInStore.record(for: .now)
    }

    private var earnedHighlights: [AIScendBadge] {
        Array(badgeManager.earnedBadges.prefix(4))
    }

    private var nextLockedHighlights: [AIScendBadge] {
        badgeManager.nextLockedBadges
    }

    private var nextMilestoneDistance: Int {
        max(snapshot.nextMilestone - snapshot.currentStreak, 0)
    }

    private var heroWeek: [StreakDayModel] {
        snapshot.weeklyProgress.days
    }

    private var visualState: StreakVisualState {
        if snapshot.checkedInToday {
            return .completed
        }

        if snapshot.currentStreak > 0 {
            return .atRisk
        }

        return .waiting
    }

    var body: some View {
        ZStack {
            AIscendBackdrop()
            DashboardAmbientLayer()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xLarge) {
                    topBar
                    heroCard
                    streakSummaryCard
                    StreakWeeklyRewardsPanel(
                        progress: snapshot.weeklyProgress,
                        onClaim: claimWeeklyReward
                    )
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, AIscendTheme.Spacing.large)
                .padding(.bottom, AIscendTheme.Spacing.xxLarge)
            }
        }
        .task {
            await notificationManager.refreshAuthorizationStatus()
            lastRenderedStreak = snapshot.currentStreak
        }
        .onChange(of: snapshot.checkedInToday) { _, checkedInToday in
            guard checkedInToday else { return }
            triggerMomentumMoment(for: snapshot.currentStreak)
        }
        .onChange(of: snapshot.currentStreak) { oldValue, newValue in
            guard newValue > max(oldValue, lastRenderedStreak) else {
                lastRenderedStreak = newValue
                return
            }

            lastRenderedStreak = newValue
            triggerMomentumMoment(for: newValue)
        }
        .sheet(item: $shareCoordinator.activePayload) { payload in
            SharePreviewView(
                payload: payload,
                onDismiss: { shareCoordinator.dismiss() }
            )
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
        .overlay(alignment: .top) {
            if let badge = badgeManager.latestUnlockedBadge {
                StreaksBadgeUnlockBanner(badge: badge)
                    .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                    .padding(.top, 92)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .overlay {
            if showsSparkBurst && !reduceMotion {
                StreakSparkBurst()
                    .id(sparkBurstID)
                    .allowsHitTesting(false)
            }
        }
        .overlay(alignment: .center) {
            if let claimedRewardOutcome {
                StreakWeeklyRewardCelebration(
                    outcome: claimedRewardOutcome,
                    onDismiss: { self.claimedRewardOutcome = nil }
                )
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .transition(.scale(scale: 0.96).combined(with: .opacity))
            }
        }
        .preferredColorScheme(.dark)
    }

    private var topBar: some View {
        HStack {
            AIscendBadge(
                title: "Daily streak",
                symbol: "flame.fill",
                style: .accent
            )

            Spacer()

            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .frame(width: 38, height: 38)
                    .background(
                        Circle()
                            .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.88))
                    )
                    .overlay(
                        Circle()
                            .stroke(AIscendTheme.Colors.borderStrong, lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)
        }
    }

    private var heroCard: some View {
        DashboardGlassCard(tone: .hero) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                        StreakStatePill(state: visualState)

                        Text(visualState.heroTitle)
                            .aiscendTextStyle(.sectionTitle)
                            .lineLimit(2)
                            .minimumScaleFactor(0.86)

                        Text(snapshot.motivationalLine)
                            .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer(minLength: AIscendTheme.Spacing.small)

                    StreakFlameNumber(
                        streakDays: snapshot.currentStreak,
                        state: visualState,
                        pulses: streakPulse
                    )
                    .frame(width: 148, height: 148)
                }

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: AIscendTheme.Spacing.small) {
                        StreakHeroMetricTile(
                            title: "Current streak",
                            value: "\(snapshot.currentStreak)d",
                            detail: snapshot.checkedInToday ? "Protected today" : "Needs today",
                            state: visualState,
                            isPrimary: true
                        )
                        StreakHeroMetricTile(
                            title: "Best streak",
                            value: "\(snapshot.bestStreak)d",
                            detail: "\(snapshot.totalCheckIns) total check-ins",
                            state: .neutral
                        )
                        StreakHeroMetricTile(
                            title: "Today",
                            value: visualState.todayValue,
                            detail: visualState.todayDetail,
                            state: visualState
                        )
                    }

                    VStack(spacing: AIscendTheme.Spacing.small) {
                        StreakHeroMetricTile(
                            title: "Current streak",
                            value: "\(snapshot.currentStreak)d",
                            detail: snapshot.checkedInToday ? "Protected today" : "Needs today",
                            state: visualState,
                            isPrimary: true
                        )
                        HStack(spacing: AIscendTheme.Spacing.small) {
                            StreakHeroMetricTile(
                                title: "Best streak",
                                value: "\(snapshot.bestStreak)d",
                                detail: "\(snapshot.totalCheckIns) total",
                                state: .neutral
                            )
                            StreakHeroMetricTile(
                                title: "Today",
                                value: visualState.todayValue,
                                detail: visualState.todayDetail,
                                state: visualState
                            )
                        }
                    }
                }

                StreakHeroWeekRow(
                    days: heroWeek,
                    completedCount: snapshot.weeklyProgress.completedDays,
                    state: visualState
                )

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: AIscendTheme.Spacing.small) {
                        Button(action: onOpenCheckIn) {
                            AIscendButtonLabel(
                                title: snapshot.checkedInToday ? "Review Check-In" : "Check In",
                                leadingSymbol: "calendar.badge.checkmark"
                            )
                        }
                        .buttonStyle(AIscendButtonStyle(variant: .primary))

                        Button {
                            shareCoordinator.present(
                                .streakMilestone(snapshot: snapshot)
                            )
                        } label: {
                            AIscendButtonLabel(title: "Share", leadingSymbol: "square.and.arrow.up")
                        }
                        .buttonStyle(AIscendButtonStyle(variant: .secondary))
                    }

                    VStack(spacing: AIscendTheme.Spacing.small) {
                        Button(action: onOpenCheckIn) {
                            AIscendButtonLabel(
                                title: snapshot.checkedInToday ? "Review Check-In" : "Check In",
                                leadingSymbol: "calendar.badge.checkmark"
                            )
                        }
                        .buttonStyle(AIscendButtonStyle(variant: .primary))

                        Button {
                            shareCoordinator.present(
                                .streakMilestone(snapshot: snapshot)
                            )
                        } label: {
                            AIscendButtonLabel(title: "Share", leadingSymbol: "square.and.arrow.up")
                        }
                        .buttonStyle(AIscendButtonStyle(variant: .secondary))
                    }
                }
            }
        }
    }

    private var streakSummaryCard: some View {
        DashboardGlassCard {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.mediumLarge) {
                AIscendSectionHeader(
                    eyebrow: "Check-in status",
                    title: snapshot.checkedInToday ? "Today's check-in is locked" : "Protect today's chain",
                    subtitle: snapshot.checkedInToday
                    ? "Your daily streak is protected. Refresh the note only if you want a cleaner reflection."
                    : "A quick check-in keeps the streak alive and makes the progress feel real."
                )

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: AIscendTheme.Spacing.small) {
                        StreaksMetricChip(title: "Current", value: "\(snapshot.currentStreak)d", state: visualState, highlighted: true)
                        StreaksMetricChip(title: "Best", value: "\(snapshot.bestStreak)d")
                        StreaksMetricChip(title: "Freezes", value: "\(snapshot.freezesRemaining)")
                        StreaksMetricChip(title: "Today", value: visualState.todayValue, state: visualState)
                    }

                    VStack(spacing: AIscendTheme.Spacing.small) {
                        StreaksMetricChip(title: "Current", value: "\(snapshot.currentStreak)d", state: visualState, highlighted: true)
                        HStack(spacing: AIscendTheme.Spacing.small) {
                            StreaksMetricChip(title: "Best", value: "\(snapshot.bestStreak)d")
                            StreaksMetricChip(title: "Freezes", value: "\(snapshot.freezesRemaining)")
                            StreaksMetricChip(title: "Today", value: visualState.todayValue, state: visualState)
                        }
                    }
                }

                StreakFreezeStatusPanel(snapshot: snapshot, state: visualState)

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                    HStack {
                        Text(snapshot.milestoneLabel)
                            .aiscendTextStyle(.cardTitle)

                        Spacer()

                        Text(nextMilestoneDistance == 0 ? "Ready now" : "\(nextMilestoneDistance)d left")
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentGlow)
                    }

                    StreakMilestoneProgressBar(progress: snapshot.progressToNextMilestone)
                }

                HStack(spacing: AIscendTheme.Spacing.small) {
                    StreaksMetricChip(title: "Next goal", value: "\(snapshot.nextMilestone)d")
                    StreaksMetricChip(title: "Badges", value: "\(badgeManager.earnedCount)")
                    StreaksMetricChip(title: "7-day rate", value: "\(Int((snapshot.recentCompletionRate * 100).rounded()))%")
                }

                if snapshot.usedFreezeRecently {
                    HStack(spacing: AIscendTheme.Spacing.small) {
                        Image(systemName: "shield.fill")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(AIscendTheme.Colors.accentGlow)

                        Text("A freeze protected the streak recently. \(snapshot.freezesRemaining) remaining.")
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                    }
                    .padding(AIscendTheme.Spacing.medium)
                    .background(
                        RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                            .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.72))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                            .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
                    )
                }
            }
        }
    }

    private func claimWeeklyReward(_ tier: WeeklyStreakRewardTier) {
        guard let outcome = dailyCheckInStore.claimWeeklyReward(tier) else {
            AIscendHaptics.warning()
            return
        }

        badgeManager.recordWeeklyRewardClaim(outcome.claim)
        AIscendHaptics.success()
        claimedRewardOutcome = outcome
        triggerRewardMoment()
    }

    private func triggerRewardMoment() {
        guard !reduceMotion else { return }

        sparkBurstID += 1
        showsSparkBurst = true

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.95) {
            showsSparkBurst = false
        }
    }

    private func triggerMomentumMoment(for streak: Int) {
        guard !reduceMotion else { return }

        withAnimation(.spring(response: 0.24, dampingFraction: 0.62)) {
            streakPulse = true
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) {
            withAnimation(.easeOut(duration: 0.22)) {
                streakPulse = false
            }
        }

        if snapshot.checkedInToday || [3, 7].contains(streak) {
            sparkBurstID += 1
            showsSparkBurst = true

            DispatchQueue.main.asyncAfter(deadline: .now() + 0.95) {
                showsSparkBurst = false
            }
        }
    }

    private func streakCountBlock(numberSize: CGFloat, labelSize: CGFloat) -> some View {
        VStack(spacing: AIscendTheme.Spacing.xxSmall) {
            Text("\(snapshot.currentStreak)")
                .font(.system(size: numberSize, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(AIscendTheme.Colors.accentAmber)
                .lineLimit(1)
                .minimumScaleFactor(0.72)

            Text(snapshot.currentStreak == 1 ? "day streak" : "days streak")
                .font(.system(size: labelSize, weight: .medium, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.accentAmber)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }

    private var todayStatusCard: some View {
        DashboardGlassCard {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.mediumLarge) {
                AIscendSectionHeader(
                    eyebrow: "Today",
                    title: snapshot.checkedInToday ? "Today's chain is protected" : "Today's chain is still open",
                    subtitle: snapshot.checkedInToday
                    ? "Your consistency loop is live for today. Refresh it if you want a cleaner note."
                    : "A fast check-in closes the day and keeps the run psychologically intact."
                )

                HStack(spacing: AIscendTheme.Spacing.small) {
                    StreaksMetricChip(title: "Check-ins", value: "\(snapshot.totalCheckIns)")
                    StreaksMetricChip(title: "Badges", value: "\(badgeManager.earnedCount)")
                    StreaksMetricChip(title: "Next", value: "\(snapshot.nextMilestone)d")
                }

                if snapshot.usedFreezeRecently {
                    HStack(spacing: AIscendTheme.Spacing.small) {
                        Image(systemName: "shield.fill")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(AIscendTheme.Colors.accentGlow)

                        Text("A streak freeze was used automatically. \(snapshot.freezesRemaining) remaining.")
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                    }
                    .padding(AIscendTheme.Spacing.medium)
                    .background(
                        RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                            .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.72))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                            .stroke(AIscendTheme.Colors.accentGlow.opacity(0.18), lineWidth: 1)
                    )
                }

                if let todayRecord {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                        Text(todayRecord.mood.title)
                            .aiscendTextStyle(.cardTitle)

                        Text(todayRecord.note.isEmpty ? "No note logged. Clean signal, minimal noise." : todayRecord.note)
                            .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)

                        HStack(spacing: AIscendTheme.Spacing.small) {
                            StreakStatusPill(
                                title: todayRecord.routineCompleted ? "Routine handled" : "Routine not marked",
                                symbol: todayRecord.routineCompleted ? "checkmark.seal.fill" : "circle",
                                accent: todayRecord.routineCompleted ? .sky : .dawn
                            )
                            StreakStatusPill(
                                title: todayRecord.selfCareCompleted ? "Self-care handled" : "Self-care not marked",
                                symbol: todayRecord.selfCareCompleted ? "sparkles" : "circle",
                                accent: todayRecord.selfCareCompleted ? .mint : .dawn
                            )
                        }
                    }
                    .padding(AIscendTheme.Spacing.medium)
                    .background(
                        RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                            .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.72))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                            .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
                    )
                }

                Button(action: onOpenCheckIn) {
                    AIscendButtonLabel(
                        title: snapshot.checkedInToday ? "Review Today's Check-In" : "Complete Daily Check-In",
                        leadingSymbol: "calendar.badge.checkmark"
                    )
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
            }
        }
    }

    private var streakHistoryCard: some View {
        DashboardGlassCard {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.mediumLarge) {
                AIscendSectionHeader(
                    eyebrow: "History",
                    title: "Don't break the chain",
                    subtitle: "AIScend keeps recent check-ins visible so discipline feels real and dropping the run feels expensive."
                )

                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(snapshot.recentDays) { day in
                        StreakHistoryTile(day: day)
                    }
                }

                HStack(spacing: AIscendTheme.Spacing.small) {
                    StreakLegendDot(color: AIscendTheme.Colors.accentPrimary.opacity(0.88), title: "Checked in")
                    StreakLegendDot(color: AIscendTheme.Colors.surfaceHighlight.opacity(0.88), title: "Open")
                    StreakLegendDot(color: Color(hex: "181218"), title: "Missed")
                }
            }
        }
    }

    private var achievementCard: some View {
        DashboardGlassCard {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.mediumLarge) {
                AIscendSectionHeader(
                    eyebrow: "Badges",
                    title: "Status markers",
                    subtitle: "Earned markers reinforce follow-through without turning AIScend into cheap gamification."
                )

                if earnedHighlights.isEmpty {
                    Text("Run your first check-in and first scan result to start populating the badge vault.")
                        .aiscendTextStyle(.body)
                } else {
                    LazyVStack(spacing: AIscendTheme.Spacing.small) {
                        ForEach(earnedHighlights) { badge in
                            StreakBadgeRow(
                                badge: badge,
                                buttonTitle: "Share",
                                onTap: {
                                    shareCoordinator.present(
                                        .badgeUnlock(
                                            badge: badge,
                                            totalBadges: badgeManager.earnedCount,
                                            currentStreak: snapshot.currentStreak
                                        )
                                    )
                                }
                            )
                        }
                    }
                }

                if !nextLockedHighlights.isEmpty {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                        Text("Coming next")
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentGlow)

                        ForEach(nextLockedHighlights) { badge in
                            StreakBadgeRow(
                                badge: badge,
                                buttonTitle: "Target",
                                onTap: {}
                            )
                            .opacity(0.84)
                        }
                    }
                    .padding(.top, AIscendTheme.Spacing.small)
                }
            }
        }
    }

    private var reminderCard: some View {
        DashboardGlassCard(tone: .premium) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.mediumLarge) {
                AIscendSectionHeader(
                    eyebrow: "Retention reminders",
                    title: "Keep the system quietly active",
                    subtitle: notificationManager.authorizationState.detail
                )

                HStack(spacing: AIscendTheme.Spacing.small) {
                    AIscendBadge(
                        title: notificationManager.authorizationState.badgeTitle,
                        symbol: "bell.badge.fill",
                        style: notificationManager.authorizationState == .enabled ? .success : .neutral
                    )

                    StreaksMetricChip(title: "Live", value: "\(notificationManager.preferences.enabledCount)")
                }

                VStack(spacing: AIscendTheme.Spacing.small) {
                    ForEach(AIScendReminderKind.allCases) { kind in
                        StreakReminderToggleRow(
                            kind: kind,
                            isEnabled: notificationManager.isEnabled(kind)
                        ) { isEnabled in
                            Task {
                                await notificationManager.setReminderEnabled(isEnabled, for: kind)
                            }
                        }
                    }
                }

                if notificationManager.authorizationState != .enabled {
                    Button {
                        Task {
                            if notificationManager.preferences.anyEnabled {
                                await notificationManager.scheduleDefaultAIScendReminders()
                            } else {
                                await notificationManager.enableAllReminders()
                            }
                        }
                    } label: {
                        AIscendButtonLabel(title: "Enable Notifications", leadingSymbol: "bell.badge.fill")
                    }
                    .buttonStyle(AIscendButtonStyle(variant: .secondary))
                }
            }
        }
    }
}

private enum StreakVisualState: Equatable {
    case completed
    case atRisk
    case waiting
    case neutral

    var accent: Color {
        switch self {
        case .completed:
            AIscendTheme.Colors.success
        case .atRisk:
            AIscendTheme.Colors.accentAmber
        case .waiting:
            AIscendTheme.Colors.accentGlow
        case .neutral:
            AIscendTheme.Colors.accentCyan
        }
    }

    var glow: Color {
        switch self {
        case .completed:
            AIscendTheme.Colors.success.opacity(0.28)
        case .atRisk:
            AIscendTheme.Colors.accentAmber.opacity(0.30)
        case .waiting:
            AIscendTheme.Colors.accentGlow.opacity(0.20)
        case .neutral:
            AIscendTheme.Colors.accentCyan.opacity(0.16)
        }
    }

    var symbol: String {
        switch self {
        case .completed:
            "checkmark.seal.fill"
        case .atRisk:
            "exclamationmark.triangle.fill"
        case .waiting:
            "flame"
        case .neutral:
            "scope"
        }
    }

    var pillTitle: String {
        switch self {
        case .completed:
            "Protected today"
        case .atRisk:
            "Streak at risk"
        case .waiting:
            "Ready to start"
        case .neutral:
            "Streak"
        }
    }

    var heroTitle: String {
        switch self {
        case .completed:
            "Today's momentum is locked"
        case .atRisk:
            "Protect the chain before today closes"
        case .waiting:
            "Start the next clean run"
        case .neutral:
            "Consistency"
        }
    }

    var todayValue: String {
        switch self {
        case .completed:
            "Done"
        case .atRisk:
            "Open"
        case .waiting:
            "Ready"
        case .neutral:
            "--"
        }
    }

    var todayDetail: String {
        switch self {
        case .completed:
            "Check-in complete"
        case .atRisk:
            "Complete check-in"
        case .waiting:
            "No active run yet"
        case .neutral:
            "Tracked daily"
        }
    }
}

private struct StreakStatePill: View {
    let state: StreakVisualState

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.xSmall) {
            Image(systemName: state.symbol)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(state.accent)

            Text(state.pillTitle)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
        }
        .padding(.horizontal, AIscendTheme.Spacing.small)
        .padding(.vertical, AIscendTheme.Spacing.xSmall)
        .background(
            Capsule(style: .continuous)
                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.86))
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke(state.accent.opacity(0.34), lineWidth: 1)
        )
        .shadow(color: state.glow, radius: 12, x: 0, y: 0)
    }
}

private struct StreakFlameNumber: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let streakDays: Int
    let state: StreakVisualState
    let pulses: Bool

    @State private var breathes = false

    var body: some View {
        ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            state.accent.opacity(breathes && !reduceMotion ? 0.36 : 0.22),
                            AIscendTheme.Colors.accentDeep.opacity(0.18),
                            .clear
                        ],
                        center: .center,
                        startRadius: 8,
                        endRadius: 78
                    )
                )
                .scaleEffect(breathes && !reduceMotion ? 1.08 : 0.96)

            Circle()
                .stroke(state.accent.opacity(0.22), lineWidth: 1)
                .padding(13)

            Image(systemName: state == .completed ? "flame.fill" : "flame")
                .font(.system(size: 76, weight: .bold))
                .foregroundStyle(
                    LinearGradient(
                        colors: [
                            AIscendTheme.Colors.accentAmber,
                            state.accent
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .opacity(state == .waiting ? 0.34 : 0.52)
                .scaleEffect(breathes && !reduceMotion ? 1.03 : 0.97)
                .shadow(color: state.glow, radius: breathes && !reduceMotion ? 26 : 16, x: 0, y: 0)

            VStack(spacing: 0) {
                Text("\(streakDays)")
                    .font(.system(size: 48, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.68)

                Text(streakDays == 1 ? "day" : "days")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
            }
            .scaleEffect(pulses && !reduceMotion ? 1.08 : 1)
        }
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.9).repeatForever(autoreverses: true)) {
                breathes = true
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(streakDays) day streak")
    }
}

private struct StreakHeroMetricTile: View {
    let title: String
    let value: String
    let detail: String
    let state: StreakVisualState
    var isPrimary = false

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
            Text(title)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)

            Text(value)
                .font(.system(size: isPrimary ? 30 : 24, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.76)

            Text(detail)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                .lineLimit(2)
                .minimumScaleFactor(0.82)
        }
        .frame(maxWidth: .infinity, minHeight: 92, alignment: .leading)
        .padding(AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(isPrimary ? 0.92 : 0.68))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(state.accent.opacity(isPrimary ? 0.34 : 0.18), lineWidth: 1)
        )
        .shadow(color: isPrimary ? state.glow : .clear, radius: 14, x: 0, y: 0)
    }
}

private struct StreakHeroWeekRow: View {
    let days: [StreakDayModel]
    let completedCount: Int
    let state: StreakVisualState

    private var progress: CGFloat {
        guard !days.isEmpty else { return 0 }
        return CGFloat(completedCount) / CGFloat(days.count)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            HStack {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                    Text("Weekly progress")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)

                    Text("\(completedCount) of \(max(days.count, 1)) routine days")
                        .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)
                        .monospacedDigit()
                }

                Spacer()

                Text(state.todayDetail)
                    .aiscendTextStyle(.caption, color: state.accent)
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)
            }

            GeometryReader { proxy in
                Capsule(style: .continuous)
                    .fill(AIscendTheme.Colors.surfaceInteractive.opacity(0.56))
                    .overlay(alignment: .leading) {
                        Capsule(style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [state.accent, AIscendTheme.Colors.accentGlow],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: max(10, proxy.size.width * progress))
                            .shadow(color: state.glow, radius: 10, x: 0, y: 0)
                    }
            }
            .frame(height: 8)

            HStack(spacing: AIscendTheme.Spacing.small) {
                ForEach(days) { day in
                    VStack(spacing: AIscendTheme.Spacing.xxSmall) {
                        Text(String(day.weekdayLabel.prefix(1)))
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)

                        ZStack {
                            Circle()
                                .fill(fillColor(for: day))
                                .frame(width: 30, height: 30)

                            if day.status == .completed {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(Color(hex: "1A1410"))
                            } else if day.status == .protected {
                                Image(systemName: "shield.fill")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(AIscendTheme.Colors.accentCyan)
                            } else if day.status == .pending {
                                Circle()
                                    .stroke(AIscendTheme.Colors.accentAmber.opacity(0.45), lineWidth: 1.5)
                                    .frame(width: 30, height: 30)
                            } else if day.status == .missed {
                                Image(systemName: "minus")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(Color.white.opacity(0.03))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }

    private func fillColor(for day: StreakDayModel) -> Color {
        switch day.status {
        case .completed:
            AIscendTheme.Colors.accentAmber
        case .protected:
            AIscendTheme.Colors.accentCyan.opacity(0.24)
        case .pending:
            Color.clear
        case .missed:
            Color(hex: "231A15")
        case .future:
            Color(hex: "181616")
        }
    }
}

private struct StreakFreezeStatusPanel: View {
    let snapshot: StreakSnapshot
    let state: StreakVisualState

    private var title: String {
        if snapshot.usedFreezeRecently {
            return "Freeze protected the chain"
        }

        if snapshot.freezesRemaining > 0 {
            return "Freeze available"
        }

        return "No freezes left"
    }

    private var detail: String {
        if snapshot.usedFreezeRecently, let protectedDate = snapshot.lastFreezeUsedDate {
            return "\(protectedDate) was marked protected. Miss again without a freeze and the streak resets."
        }

        if snapshot.freezesRemaining > 0 {
            return "If you miss one day, AIscend spends a freeze automatically so the current streak survives."
        }

        return "Complete today's routine to keep the streak alive and work toward a perfect-week freeze."
    }

    private var accent: Color {
        if snapshot.usedFreezeRecently || snapshot.freezesRemaining > 0 {
            return AIscendTheme.Colors.accentCyan
        }

        return AIscendTheme.Colors.accentAmber
    }

    var body: some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
            ZStack {
                Circle()
                    .fill(accent.opacity(0.16))
                    .frame(width: 46, height: 46)

                Image(systemName: snapshot.freezesRemaining > 0 ? "shield.lefthalf.filled" : "shield.slash")
                    .font(.system(size: 19, weight: .bold))
                    .foregroundStyle(accent)
            }

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                HStack(spacing: AIscendTheme.Spacing.xSmall) {
                    Text(title)
                        .aiscendTextStyle(.cardTitle)

                    Text("\(snapshot.freezesRemaining)")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .padding(.horizontal, AIscendTheme.Spacing.xSmall)
                        .padding(.vertical, 3)
                        .background(Capsule(style: .continuous).fill(accent.opacity(0.18)))
                }

                Text(detail)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .padding(AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.72))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(accent.opacity(snapshot.usedFreezeRecently ? 0.30 : 0.18), lineWidth: 1)
        )
        .shadow(color: state.glow.opacity(snapshot.freezesRemaining > 0 ? 1 : 0), radius: 12, x: 0, y: 0)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Streak freezes are used automatically after one missed day when available.")
    }

}

private struct StreakWeeklyRewardsPanel: View {
    let progress: WeeklyCompletionProgress
    let onClaim: (WeeklyStreakRewardTier) -> Void

    var body: some View {
        DashboardGlassCard(tone: .premium) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.mediumLarge) {
                AIscendSectionHeader(
                    eyebrow: "Weekly rewards",
                    title: weeklyTitle,
                    subtitle: "Complete routines Monday through Sunday. Claim each reward once per week."
                )

                HStack(spacing: AIscendTheme.Spacing.small) {
                    StreaksMetricChip(title: "This week", value: "\(progress.completedDays)/7", highlighted: true)
                    StreaksMetricChip(title: "Window", value: "\(progress.weekStart.suffix(5))")
                    StreaksMetricChip(title: "Available", value: "\(progress.availableRewards.count)")
                }

                StreakHeroWeekRow(
                    days: progress.days,
                    completedCount: progress.completedDays,
                    state: progress.availableRewards.isEmpty ? .neutral : .completed
                )

                VStack(spacing: AIscendTheme.Spacing.small) {
                    ForEach(progress.rewards) { reward in
                        StreakRewardMilestoneRow(
                            reward: reward,
                            onClaim: { onClaim(reward.tier) }
                        )
                    }
                }
            }
        }
    }

    private var weeklyTitle: String {
        if let reward = progress.claimableReward {
            return "\(reward.tier.title) is ready"
        }

        if progress.rewards.allSatisfy({ $0.state == .claimed }) {
            return "Weekly rewards claimed"
        }

        return "Build this week's run"
    }
}

private struct StreakRewardMilestoneRow: View {
    let reward: WeeklyStreakRewardStatus
    let onClaim: () -> Void

    private var accent: Color {
        switch reward.state {
        case .locked:
            AIscendTheme.Colors.textMuted
        case .available:
            AIscendTheme.Colors.accentGlow
        case .claimed:
            AIscendTheme.Colors.success
        }
    }

    private var trailingTitle: String {
        switch reward.state {
        case .locked:
            "\(reward.tier.rawValue)d"
        case .available:
            "Claim"
        case .claimed:
            "Claimed"
        }
    }

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.medium) {
            ZStack {
                Circle()
                    .fill(accent.opacity(reward.state == .locked ? 0.08 : 0.16))
                    .frame(width: 42, height: 42)

                Image(systemName: reward.tier.symbol)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(accent)
            }

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                Text(reward.tier.title)
                    .aiscendTextStyle(.cardTitle)

                Text(reward.tier.detail)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                    .lineLimit(2)
            }

            Spacer(minLength: AIscendTheme.Spacing.small)

            Button(action: onClaim) {
                Text(trailingTitle)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
                    .padding(.horizontal, AIscendTheme.Spacing.small)
                    .padding(.vertical, AIscendTheme.Spacing.xSmall)
                    .background(
                        Capsule(style: .continuous)
                            .fill(reward.state == .available ? accent.opacity(0.22) : AIscendTheme.Colors.surfaceHighlight.opacity(0.72))
                    )
                    .overlay(
                        Capsule(style: .continuous)
                            .stroke(accent.opacity(reward.state == .locked ? 0.12 : 0.30), lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)
            .disabled(reward.state != .available)
        }
        .padding(AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.58))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(accent.opacity(reward.state == .available ? 0.24 : 0.10), lineWidth: 1)
        )
    }
}

private struct StreakWeeklyRewardCelebration: View {
    let outcome: WeeklyRewardClaimOutcome
    let onDismiss: () -> Void

    var body: some View {
        VStack(spacing: AIscendTheme.Spacing.medium) {
            ZStack {
                Circle()
                    .fill(AIscendTheme.Colors.accentGlow.opacity(0.18))
                    .frame(width: 74, height: 74)
                    .blur(radius: 8)

                Image(systemName: outcome.claim.tier.symbol)
                    .font(.system(size: 34, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
            }

            VStack(spacing: AIscendTheme.Spacing.xSmall) {
                Text(outcome.claim.tier.title)
                    .aiscendTextStyle(.sectionTitle)

                Text(outcome.grantedFreezes > 0 ? "+\(outcome.grantedFreezes) streak freeze added" : "Reward claimed for this week")
                    .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                    .multilineTextAlignment(.center)
            }

            Button(action: onDismiss) {
                AIscendButtonLabel(title: "Done", leadingSymbol: "checkmark")
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
        }
        .padding(AIscendTheme.Spacing.large)
        .frame(maxWidth: 360)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.extraLarge, style: .continuous)
                .fill(AIscendTheme.Colors.elevatedSurface.opacity(0.98))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.extraLarge, style: .continuous)
                .stroke(AIscendTheme.Colors.accentGlow.opacity(0.24), lineWidth: 1)
        )
        .shadow(color: AIscendTheme.Colors.accentDeep.opacity(0.38), radius: 28, x: 0, y: 18)
    }
}

private struct StreaksMetricChip: View {
    let title: String
    let value: String
    var state: StreakVisualState = .neutral
    var highlighted = false

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
            Text(value)
                .aiscendTextStyle(.cardTitle)

            Text(title)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
        }
        .padding(.horizontal, AIscendTheme.Spacing.medium)
        .padding(.vertical, AIscendTheme.Spacing.small)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(highlighted ? 0.92 : 0.78))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                .stroke(highlighted ? state.accent.opacity(0.30) : AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
        .shadow(color: highlighted ? state.glow : .clear, radius: 12, x: 0, y: 0)
    }
}

private struct StreakSparkBurst: View {
    @State private var exploded = false

    private let sparks: [(angle: Double, distance: CGFloat, size: CGFloat)] = [
        (-78, 82, 4),
        (-42, 104, 3),
        (-12, 90, 5),
        (24, 112, 3),
        (58, 86, 4),
        (110, 100, 3),
        (158, 74, 4),
        (214, 96, 3)
    ]

    var body: some View {
        ZStack {
            ForEach(sparks.indices, id: \.self) { index in
                let spark = sparks[index]
                Circle()
                    .fill(sparkFill(index: index))
                    .frame(width: spark.size, height: spark.size)
                    .offset(offset(for: spark))
                    .scaleEffect(exploded ? 0.15 : 1)
                    .opacity(exploded ? 0 : 0.92)
                    .animation(.easeOut(duration: 0.82).delay(Double(index) * 0.025), value: exploded)
            }
        }
        .onAppear {
            exploded = true
        }
    }

    private func offset(for spark: (angle: Double, distance: CGFloat, size: CGFloat)) -> CGSize {
        guard exploded else { return .zero }

        let radians = spark.angle * .pi / 180
        return CGSize(
            width: cos(radians) * spark.distance,
            height: sin(radians) * spark.distance
        )
    }

    private func sparkFill(index: Int) -> LinearGradient {
        LinearGradient(
            colors: index.isMultiple(of: 2)
            ? [AIscendTheme.Colors.accentAmber, AIscendTheme.Colors.accentGlow]
            : [AIscendTheme.Colors.accentMint, AIscendTheme.Colors.accentCyan],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

private struct StreakStatusPill: View {
    let title: String
    let symbol: String
    let accent: RoutineAccent

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.xSmall) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(accent.tint)

            Text(title)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
        }
        .padding(.horizontal, AIscendTheme.Spacing.small)
        .padding(.vertical, AIscendTheme.Spacing.xSmall)
        .background(
            Capsule(style: .continuous)
                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.84))
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }
}

private struct StreakMilestoneProgressBar: View {
    let progress: Double

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.84))

                Capsule(style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                AIscendTheme.Colors.accentGlow,
                                AIscendTheme.Colors.accentPrimary
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: max(proxy.size.width * progress, 16))
                    .shadow(color: AIscendTheme.Colors.accentPrimary.opacity(0.24), radius: 12, x: 0, y: 0)
            }
        }
        .frame(height: 10)
    }
}

private struct StreakHistoryTile: View {
    let day: StreakDayModel

    var body: some View {
        VStack(spacing: 6) {
            Text(day.weekdayLabel)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)

            Text(day.dayNumber)
                .aiscendTextStyle(.cardTitle, color: foreground)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, AIscendTheme.Spacing.small)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                .fill(fill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                .stroke(border, lineWidth: 1)
        )
    }

    private var fill: Color {
        switch day.status {
        case .completed:
            AIscendTheme.Colors.accentPrimary.opacity(0.30)
        case .protected:
            AIscendTheme.Colors.accentCyan.opacity(0.18)
        case .pending:
            AIscendTheme.Colors.surfaceHighlight.opacity(0.86)
        case .missed:
            Color(hex: "181218").opacity(0.92)
        case .future:
            AIscendTheme.Colors.secondaryBackground.opacity(0.84)
        }
    }

    private var border: Color {
        switch day.status {
        case .completed:
            AIscendTheme.Colors.accentGlow.opacity(0.42)
        case .protected:
            AIscendTheme.Colors.accentCyan.opacity(0.36)
        case .pending:
            AIscendTheme.Colors.borderStrong
        case .missed, .future:
            AIscendTheme.Colors.borderSubtle
        }
    }

    private var foreground: Color {
        switch day.status {
        case .completed:
            AIscendTheme.Colors.textPrimary
        case .protected:
            AIscendTheme.Colors.accentCyan
        case .pending:
            AIscendTheme.Colors.accentGlow
        case .missed:
            AIscendTheme.Colors.textMuted
        case .future:
            AIscendTheme.Colors.textSecondary
        }
    }
}

private struct StreakLegendDot: View {
    let color: Color
    let title: String

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.xSmall) {
            Circle()
                .fill(color)
                .frame(width: 9, height: 9)

            Text(title)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
        }
    }
}

private struct StreakBadgeRow: View {
    let badge: AIScendBadge
    let buttonTitle: String
    let onTap: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
            AIscendIconOrb(symbol: badge.symbol, accent: badge.accent, size: 44)

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                Text(badge.title)
                    .aiscendTextStyle(.cardTitle)

                Text(buttonTitle == "Target" ? badge.unlockHint : badge.detail)
                    .aiscendTextStyle(.body)

                Text(buttonTitle == "Target" ? "Next unlock" : badge.category.title)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentGlow)
            }

            Spacer(minLength: 0)

            Button(action: onTap) {
                Text(buttonTitle)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
                    .padding(.horizontal, AIscendTheme.Spacing.small)
                    .padding(.vertical, AIscendTheme.Spacing.xSmall)
                    .background(
                        Capsule(style: .continuous)
                            .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.84))
                    )
                    .overlay(
                        Capsule(style: .continuous)
                            .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)
            .disabled(buttonTitle == "Target")
        }
        .padding(AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.72))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }
}

private struct StreakReminderToggleRow: View {
    let kind: AIScendReminderKind
    let isEnabled: Bool
    let onChange: (Bool) -> Void

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.medium) {
            AIscendIconOrb(symbol: symbol, accent: accent, size: 40)

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                Text(kind.title)
                    .aiscendTextStyle(.cardTitle)

                Text(kind.subtitle)
                    .aiscendTextStyle(.secondaryBody)
            }

            Spacer()

            Toggle("", isOn: Binding(
                get: { isEnabled },
                set: onChange
            ))
            .labelsHidden()
            .tint(AIscendTheme.Colors.accentPrimary)
        }
        .padding(AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.72))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }

    private var symbol: String {
        switch kind {
        case .dailyCheckIn:
            "calendar.badge.checkmark"
        case .streakProtection:
            "flame.fill"
        case .routine:
            "checkmark.seal.fill"
        case .waterTracking:
            "drop.fill"
        case .electrolyteTracking:
            "bolt.heart.fill"
        }
    }

    private var accent: RoutineAccent {
        switch kind {
        case .dailyCheckIn:
            .sky
        case .streakProtection:
            .mint
        case .routine:
            .dawn
        case .waterTracking:
            .sky
        case .electrolyteTracking:
            .mint
        }
    }
}

private struct StreaksBadgeUnlockBanner: View {
    let badge: AIScendBadge

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.medium) {
            AIscendIconOrb(symbol: badge.symbol, accent: badge.accent, size: 44)

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                Text("Badge unlocked")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentGlow)

                Text(badge.title)
                    .aiscendTextStyle(.cardTitle)

                Text(badge.detail)
                    .aiscendTextStyle(.secondaryBody)
                    .lineLimit(2)
            }

            Spacer(minLength: 0)
        }
        .padding(AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(Color(hex: "11151C").opacity(0.92))
                .overlay(
                    RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                        .fill(.ultraThinMaterial)
                        .opacity(0.30)
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(AIscendTheme.Colors.borderStrong, lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.32), radius: 18, x: 0, y: 10)
    }
}

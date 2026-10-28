//
//  StreaksView.swift
//  AIscend
//
//  Created by Codex on 4/8/26.
//

import SwiftUI

/// Pink "on fire" palette for the streak screen.
private enum StreakPalette {
    static let flameTop = Color(hex: "FFA6F6")
    static let flame = Color(hex: "F272EA")
    static let flameDeep = Color(hex: "D94FD6")
    static let flameCore = Color(hex: "FFC8FA")
    static let text = Color(hex: "EE82EC")
    static let run = Color(hex: "4A2448")
    static let background = AIscendTheme.Colors.appBackground
    static let card = Color(hex: "1D1436")
    static let cardStroke = Color.white.opacity(0.08)
    static let idleCircle = Color(hex: "2A2045")
    static let muted = Color.white.opacity(0.42)
    static let ink = Color(hex: "1A0C19")
}

struct StreaksView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @ObservedObject var dailyCheckInStore: DailyCheckInStore
    @ObservedObject var badgeManager: BadgeManager
    @ObservedObject var notificationManager: NotificationManager

    let onCompleteAction: () -> Void
    let onDismiss: () -> Void

    @StateObject private var shareCoordinator = ShareCoordinator()
    @State private var lastRenderedStreak = 0
    @State private var streakPulse = false
    @State private var sparkBurstID = 0
    @State private var showsSparkBurst = false
    @State private var claimedGift: StreakOpenedGift?
    @ObservedObject private var premiumAccess = PremiumAccessManager.shared

    private var snapshot: StreakSnapshot {
        dailyCheckInStore.snapshot
    }

    private var isLit: Bool {
        snapshot.checkedInToday
    }

    private var isPremium: Bool {
        premiumAccess.isPremium
    }

    private var weekMessage: String {
        let streak = snapshot.currentStreak

        if snapshot.checkedInToday {
            if snapshot.weeklyProgress.claimableReward != nil {
                return "you earned a gift 🎁 – open it below"
            }
            if streak >= 3 {
                return "you're on fire! 🔥 – today's action is locked in, see you tomorrow"
            }
            return "streak locked 🔒 – complete an action tomorrow to keep it burning"
        }

        if snapshot.usedFreezeRecently {
            return "a freeze saved your streak 🧊 – complete an action today to keep it going"
        }

        if streak > 0 {
            return "complete one action today to keep your \(streak)-day streak alive 🔥"
        }

        return "complete any action today to light your first flame 🔥"
    }

    var body: some View {
        ZStack {
            background

            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    topBar

                    StreakFlameHero(isLit: isLit, pulses: streakPulse)
                        .frame(width: 220, height: 190)
                        .padding(.top, AIscendTheme.Spacing.small)

                    streakCount

                    StreakWeekCard(
                        days: snapshot.weeklyProgress.days,
                        message: weekMessage
                    )
                    .padding(.top, AIscendTheme.Spacing.large)

                    primaryAction
                        .padding(.top, AIscendTheme.Spacing.large)

                    StreakGiftTrack(
                        progress: snapshot.weeklyProgress,
                        isPremium: isPremium
                    )
                    .padding(.top, AIscendTheme.Spacing.large)

                    statsLine
                        .padding(.top, AIscendTheme.Spacing.medium)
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
            triggerMomentumMoment()
        }
        .onChange(of: snapshot.currentStreak) { oldValue, newValue in
            guard newValue > max(oldValue, lastRenderedStreak) else {
                lastRenderedStreak = newValue
                return
            }

            lastRenderedStreak = newValue
            triggerMomentumMoment()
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
            if let badge = badgeManager.latestUnlockedBadge, claimedGift == nil {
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
        .overlay {
            if let claimedGift {
                StreakGiftReveal(
                    gift: claimedGift,
                    onDismiss: {
                        withAnimation(.easeOut(duration: 0.2)) { self.claimedGift = nil }
                    }
                )
                .transition(.opacity)
            }
        }
        .preferredColorScheme(.dark)
    }

    private var background: some View {
        ZStack {
            StreakPalette.background

            RadialGradient(
                colors: [
                    StreakPalette.flameDeep.opacity(isLit ? 0.34 : 0.14),
                    StreakPalette.flameDeep.opacity(isLit ? 0.08 : 0.03),
                    .clear
                ],
                center: UnitPoint(x: 0.5, y: 0.16),
                startRadius: 0,
                endRadius: 360
            )
        }
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 0.6), value: isLit)
    }

    private var topBar: some View {
        HStack {
            Spacer()

            StreakCircleButton(symbol: "xmark", accessibilityLabel: "Close", action: onDismiss)
        }
    }

    private var streakCount: some View {
        VStack(spacing: 0) {
            Text("\(snapshot.currentStreak)")
                .font(.system(size: 96, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(
                    LinearGradient(
                        colors: [StreakPalette.flameTop, StreakPalette.flame],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .contentTransition(.numericText(value: Double(snapshot.currentStreak)))
                .scaleEffect(streakPulse && !reduceMotion ? 1.08 : 1)
                .lineLimit(1)
                .minimumScaleFactor(0.6)

            Text(snapshot.currentStreak == 1 ? "day streak" : "days streak")
                .font(.system(size: 30, weight: .bold, design: .rounded))
                .foregroundStyle(StreakPalette.text)
                .offset(y: -10)
        }
        .opacity(isLit || snapshot.currentStreak > 0 ? 1 : 0.7)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            isLit
            ? "\(snapshot.currentStreak) day streak, locked today"
            : "\(snapshot.currentStreak) day streak, complete an action today to keep it"
        )
    }

    @ViewBuilder
    private var primaryAction: some View {
        if isLit, snapshot.weeklyProgress.claimableReward != nil {
            StreakPrimaryButton(title: "Open your gift", symbol: "gift.fill", glows: true, action: openGifts)
        } else if !isLit {
            StreakPrimaryButton(title: "Complete an action", symbol: "bolt.fill", action: onCompleteAction)
        } else {
            StreakPrimaryButton(title: "Share my streak", symbol: "square.and.arrow.up") {
                shareCoordinator.present(.streakMilestone(snapshot: snapshot))
            }
        }
    }

    private var statsLine: some View {
        HStack(spacing: AIscendTheme.Spacing.medium) {
            Label("Best \(snapshot.bestStreak)d", systemImage: "trophy.fill")
            Label(
                snapshot.freezesRemaining == 1 ? "1 freeze" : "\(snapshot.freezesRemaining) freezes",
                systemImage: "snowflake"
            )
        }
        .font(.system(size: 13, weight: .semibold, design: .rounded))
        .foregroundStyle(StreakPalette.muted)
        .labelStyle(StreakStatLabelStyle())
    }

    /// Opens every gift this week has unlocked at once, so there's only ever one reveal.
    private func openGifts() {
        let tiers = snapshot.weeklyProgress.availableRewards.map(\.tier).sorted { $0.rawValue < $1.rawValue }
        let outcomes = tiers.compactMap { dailyCheckInStore.claimWeeklyReward($0, isPremium: isPremium) }
        guard let top = outcomes.last else {
            AIscendHaptics.warning()
            return
        }

        outcomes.forEach { badgeManager.recordWeeklyRewardClaim($0.claim) }
        AIscendHaptics.success()
        withAnimation(.easeOut(duration: 0.2)) {
            claimedGift = StreakOpenedGift(
                tier: top.claim.tier,
                freezes: outcomes.reduce(0) { $0 + $1.grantedFreezes },
                bonusScans: outcomes.reduce(0) { $0 + $1.grantedBonusScans }
            )
        }
        triggerSparkBurst()
    }

    private func triggerSparkBurst() {
        guard !reduceMotion else { return }

        sparkBurstID += 1
        showsSparkBurst = true

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.95) {
            showsSparkBurst = false
        }
    }

    private func triggerMomentumMoment() {
        guard !reduceMotion else { return }

        withAnimation(.spring(response: 0.24, dampingFraction: 0.62)) {
            streakPulse = true
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) {
            withAnimation(.easeOut(duration: 0.22)) {
                streakPulse = false
            }
        }

        triggerSparkBurst()
    }
}

// MARK: - Flame

private struct StreakFlameHero: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let isLit: Bool
    let pulses: Bool

    @State private var breathes = false

    private let embers: [(x: CGFloat, y: CGFloat, size: CGFloat, delay: Double)] = [
        (-18, -92, 9, 0.0),
        (26, -104, 7, 0.6),
        (-66, -24, 8, 0.3),
        (70, -8, 9, 0.9),
        (-40, -70, 6, 1.2)
    ]

    var body: some View {
        ZStack {
            Ellipse()
                .fill(
                    RadialGradient(
                        colors: [StreakPalette.flame.opacity(isLit ? 0.55 : 0.12), .clear],
                        center: .center,
                        startRadius: 0,
                        endRadius: 90
                    )
                )
                .frame(width: 200, height: 70)
                .offset(y: 62)
                .blur(radius: 10)

            if isLit {
                ForEach(embers.indices, id: \.self) { index in
                    StreakEmber(size: embers[index].size, delay: embers[index].delay)
                        .offset(x: embers[index].x, y: embers[index].y)
                }
            }

            ZStack {
                Image(systemName: "flame.fill")
                    .font(.system(size: 118, weight: .regular))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [StreakPalette.flameTop, StreakPalette.flame, StreakPalette.flameDeep],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )

                Image(systemName: "flame.fill")
                    .font(.system(size: 54, weight: .regular))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [StreakPalette.flameCore, StreakPalette.flameTop],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .offset(y: 22)
            }
            .saturation(isLit ? 1 : 0.15)
            .opacity(isLit ? 1 : 0.42)
            .shadow(color: StreakPalette.flame.opacity(isLit ? 0.75 : 0), radius: breathes ? 34 : 22)
            .scaleEffect(pulses && !reduceMotion ? 1.1 : (breathes && isLit && !reduceMotion ? 1.03 : 1))
        }
        .animation(.easeInOut(duration: 0.5), value: isLit)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.8).repeatForever(autoreverses: true)) {
                breathes = true
            }
        }
        .accessibilityHidden(true)
    }
}

private struct StreakEmber: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let size: CGFloat
    let delay: Double

    @State private var rises = false

    var body: some View {
        Image(systemName: "drop.fill")
            .font(.system(size: size, weight: .bold))
            .foregroundStyle(StreakPalette.flame)
            .shadow(color: StreakPalette.flame.opacity(0.8), radius: 4)
            .offset(y: rises ? -14 : 4)
            .opacity(rises ? 0.2 : 0.85)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(
                    .easeInOut(duration: 1.6)
                    .repeatForever(autoreverses: true)
                    .delay(delay)
                ) {
                    rises = true
                }
            }
    }
}

// MARK: - Week card

private struct StreakWeekCard: View {
    let days: [StreakDayModel]
    let message: String

    private let todayKey = DailyCheckInStore.ymd(for: .now)

    var body: some View {
        VStack(spacing: AIscendTheme.Spacing.medium) {
            HStack(spacing: 0) {
                ForEach(days) { day in
                    Text(String(day.weekdayLabel.prefix(1)))
                        .font(.system(size: 13, weight: day.id == todayKey ? .bold : .medium))
                        .foregroundStyle(day.id == todayKey ? Color.white.opacity(0.9) : StreakPalette.muted)
                        .frame(maxWidth: .infinity)
                }
            }

            HStack(spacing: 0) {
                ForEach(days.indices, id: \.self) { index in
                    StreakWeekDayCell(
                        day: days[index],
                        isToday: days[index].id == todayKey,
                        joinsPrevious: index > 0 && isInRun(days[index]) && isInRun(days[index - 1]),
                        joinsNext: index < days.count - 1 && isInRun(days[index]) && isInRun(days[index + 1])
                    )
                    .frame(maxWidth: .infinity)
                }
            }

            Rectangle()
                .fill(StreakPalette.cardStroke)
                .frame(height: 1)
                .padding(.top, AIscendTheme.Spacing.xSmall)

            Text(message)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.9))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
                .padding(.bottom, AIscendTheme.Spacing.xxSmall)
        }
        .padding(.horizontal, AIscendTheme.Spacing.medium)
        .padding(.vertical, AIscendTheme.Spacing.mediumLarge)
        .streakCardBackground()
        .accessibilityElement(children: .combine)
    }

    private func isInRun(_ day: StreakDayModel) -> Bool {
        day.status == .completed || day.status == .protected
    }
}

private struct StreakWeekDayCell: View {
    let day: StreakDayModel
    let isToday: Bool
    let joinsPrevious: Bool
    let joinsNext: Bool

    private let diameter: CGFloat = 30

    var body: some View {
        ZStack {
            HStack(spacing: 0) {
                Rectangle()
                    .fill(joinsPrevious ? StreakPalette.run : .clear)
                Rectangle()
                    .fill(joinsNext ? StreakPalette.run : .clear)
            }
            .frame(height: diameter)

            marker
        }
        .frame(height: diameter)
        .accessibilityLabel(accessibilityText)
    }

    @ViewBuilder
    private var marker: some View {
        switch day.status {
        case .completed where isToday:
            ZStack {
                Circle()
                    .fill(StreakPalette.flame)
                    .shadow(color: StreakPalette.flame.opacity(0.7), radius: 8)
                Image(systemName: "checkmark")
                    .font(.system(size: 13, weight: .heavy))
                    .foregroundStyle(StreakPalette.ink)
            }
            .frame(width: diameter, height: diameter)
        case .completed:
            ZStack {
                Circle().fill(StreakPalette.run)
                Image(systemName: "checkmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(StreakPalette.text)
            }
            .frame(width: diameter, height: diameter)
        case .protected:
            ZStack {
                Circle().fill(StreakPalette.run)
                Image(systemName: "snowflake")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.accentCyan)
            }
            .frame(width: diameter, height: diameter)
        case .pending:
            Text(day.dayNumber)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(StreakPalette.text)
                .frame(width: diameter, height: diameter)
                .overlay(
                    Circle()
                        .stroke(
                            StreakPalette.flame.opacity(0.8),
                            style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])
                        )
                )
        case .future:
            Text(day.dayNumber)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.78))
                .frame(width: diameter, height: diameter)
                .background(Circle().fill(StreakPalette.idleCircle))
        case .missed:
            Text(day.dayNumber)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(StreakPalette.muted.opacity(0.6))
                .frame(width: diameter, height: diameter)
        }
    }

    private var accessibilityText: String {
        switch day.status {
        case .completed: "\(day.weekdayLabel), action completed"
        case .protected: "\(day.weekdayLabel), protected by freeze"
        case .pending: "\(day.weekdayLabel), today, no action yet"
        case .future: "\(day.weekdayLabel), upcoming"
        case .missed: "\(day.weekdayLabel), missed"
        }
    }
}

// MARK: - Controls

private struct StreakPrimaryButton: View {
    let title: String
    let symbol: String
    var glows = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: AIscendTheme.Spacing.xSmall) {
                Image(systemName: symbol)
                    .font(.system(size: 15, weight: .bold))
                Text(title)
                    .font(.system(size: 17, weight: .bold, design: .rounded))
            }
            .foregroundStyle(StreakPalette.ink)
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .background(
                Capsule(style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [StreakPalette.flameTop, StreakPalette.flame],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
            )
            .shadow(color: StreakPalette.flame.opacity(glows ? 0.75 : 0.4), radius: glows ? 24 : 16, x: 0, y: 8)
        }
        .buttonStyle(.plain)
    }
}

private struct StreakCircleButton: View {
    let symbol: String
    let accessibilityLabel: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Color.white.opacity(0.9))
                .frame(width: 38, height: 38)
                .background(Circle().fill(StreakPalette.card))
                .overlay(Circle().stroke(StreakPalette.cardStroke, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
    }
}

private struct StreakStatLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 5) {
            configuration.icon.foregroundStyle(StreakPalette.text)
            configuration.title
        }
    }
}

private extension View {
    func streakCardBackground() -> some View {
        background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(StreakPalette.card.opacity(0.92))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(StreakPalette.cardStroke, lineWidth: 1)
        )
    }
}

// MARK: - Weekly gifts

/// What one tap on "Open your gift" gave, across every tier it opened.
struct StreakOpenedGift: Identifiable, Equatable {
    let id = UUID()
    let tier: WeeklyStreakRewardTier
    let freezes: Int
    let bonusScans: Int

    var prizes: [WeeklyRewardPrize] {
        var prizes: [WeeklyRewardPrize] = []
        if freezes > 0 { prizes.append(.freezes(freezes)) }
        if bonusScans > 0 { prizes.append(.bonusScans(bonusScans)) }
        return prizes
    }
}

/// The week as a track: one dot per action day, a gift at 3, 5 and 7.
private struct StreakGiftTrack: View {
    let progress: WeeklyCompletionProgress
    let isPremium: Bool

    private var nextLocked: WeeklyStreakRewardStatus? {
        progress.rewards.first { $0.state == .locked }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(alignment: .firstTextBaseline) {
                Text("This week's gifts")
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.white)
                Spacer(minLength: AIscendTheme.Spacing.small)
                Text("\(progress.completedDays)/7 days")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(StreakPalette.text)
            }

            HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
                ForEach(progress.rewards) { reward in
                    StreakGiftNode(reward: reward, isPremium: isPremium)
                }
            }

            if let nextLocked {
                let left = max(nextLocked.tier.rawValue - progress.completedDays, 0)
                Text("\(left) more \(left == 1 ? "day" : "days") to unlock \(nextLocked.tier.prizes(isPremium: isPremium).map(\.title).joined(separator: " + ").lowercased())")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(StreakPalette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            } else if progress.rewards.allSatisfy({ $0.state == .claimed }) {
                Text("Every gift opened this week. New ones on Monday.")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(StreakPalette.muted)
            }
        }
        .padding(AIscendTheme.Spacing.medium)
        .streakCardBackground()
    }
}

private struct StreakGiftNode: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let reward: WeeklyStreakRewardStatus
    let isPremium: Bool

    @State private var wiggles = false

    private var prizes: [WeeklyRewardPrize] { reward.tier.prizes(isPremium: isPremium) }

    var body: some View {
        VStack(spacing: AIscendTheme.Spacing.xSmall) {
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(fill)
                    .frame(height: 64)
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(reward.state == .available ? StreakPalette.flameTop.opacity(0.9) : StreakPalette.cardStroke, lineWidth: 1)
                    )
                    .shadow(color: StreakPalette.flame.opacity(reward.state == .available ? 0.55 : 0), radius: 14)

                Image(systemName: icon)
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(iconColor)
                    .rotationEffect(.degrees(wiggles ? 8 : -8))
            }

            Text("\(reward.tier.rawValue) days")
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(reward.state == .locked ? StreakPalette.muted : Color.white)

            VStack(spacing: 2) {
                ForEach(prizes, id: \.self) { prize in
                    Label(prize.title, systemImage: prize.symbol)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(StreakPalette.muted)
                        .labelStyle(StreakStatLabelStyle())
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .onAppear {
            guard reward.state == .available, !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.18).repeatForever(autoreverses: true)) { wiggles = true }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var fill: Color {
        switch reward.state {
        case .available: StreakPalette.flameDeep.opacity(0.55)
        case .claimed: StreakPalette.run
        case .locked: StreakPalette.idleCircle
        }
    }

    private var icon: String {
        switch reward.state {
        case .available: "gift.fill"
        case .claimed: "checkmark"
        case .locked: "gift"
        }
    }

    private var iconColor: Color {
        switch reward.state {
        case .available: StreakPalette.flameCore
        case .claimed: StreakPalette.text
        case .locked: StreakPalette.muted
        }
    }

    private var accessibilityText: String {
        let what = prizes.map(\.title).joined(separator: " and ")
        switch reward.state {
        case .available: return "\(reward.tier.rawValue) day gift ready to open: \(what)"
        case .claimed: return "\(reward.tier.rawValue) day gift opened: \(what)"
        case .locked: return "\(reward.tier.rawValue) day gift, locked: \(what)"
        }
    }
}

/// Full-screen reveal: the gift pops, then each prize slides in.
private struct StreakGiftReveal: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let gift: StreakOpenedGift
    let onDismiss: () -> Void

    @State private var opened = false
    @State private var showsPrizes = false

    var body: some View {
        ZStack {
            Color.black.opacity(0.72)
                .ignoresSafeArea()
                .onTapGesture(perform: onDismiss)

            VStack(spacing: AIscendTheme.Spacing.large) {
                ZStack {
                    Circle()
                        .fill(StreakPalette.flame.opacity(0.35))
                        .frame(width: 170, height: 170)
                        .blur(radius: 30)
                        .scaleEffect(opened ? 1.15 : 0.6)

                    Image(systemName: opened ? "gift.fill" : "gift")
                        .font(.system(size: 84, weight: .bold))
                        .foregroundStyle(
                            LinearGradient(
                                colors: [StreakPalette.flameCore, StreakPalette.flame],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .scaleEffect(opened ? 1 : 0.4)
                        .rotationEffect(.degrees(opened ? 0 : -18))
                }
                .frame(height: 170)

                VStack(spacing: 6) {
                    Text(gift.tier.title)
                        .font(.system(size: 30, weight: .heavy, design: .rounded))
                        .foregroundStyle(Color.white)
                    Text("You earned this")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.7))
                }

                VStack(spacing: AIscendTheme.Spacing.small) {
                    ForEach(Array(gift.prizes.enumerated()), id: \.offset) { index, prize in
                        HStack(spacing: AIscendTheme.Spacing.medium) {
                            Image(systemName: prize.symbol)
                                .font(.system(size: 18, weight: .bold))
                                .foregroundStyle(prize.symbol == "snowflake" ? AIscendTheme.Colors.accentCyan : StreakPalette.flameTop)
                                .frame(width: 44, height: 44)
                                .background(Circle().fill(Color.white.opacity(0.08)))
                            VStack(alignment: .leading, spacing: 2) {
                                Text("+ \(prize.title)")
                                    .font(.system(size: 17, weight: .bold, design: .rounded))
                                    .foregroundStyle(Color.white)
                                Text(prize.detail)
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(StreakPalette.muted)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(AIscendTheme.Spacing.medium)
                        .streakCardBackground()
                        .opacity(showsPrizes ? 1 : 0)
                        .offset(y: showsPrizes ? 0 : 18)
                        .animation(
                            reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.8).delay(Double(index) * 0.12),
                            value: showsPrizes
                        )
                    }
                }

                StreakPrimaryButton(title: "Nice", symbol: "checkmark", action: onDismiss)
                    .opacity(showsPrizes ? 1 : 0)
            }
            .padding(.horizontal, AIscendTheme.Spacing.screenInset + 8)
            .frame(maxWidth: 440)
        }
        .onAppear {
            if reduceMotion {
                opened = true
                showsPrizes = true
                return
            }
            withAnimation(.spring(response: 0.5, dampingFraction: 0.55)) { opened = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                AIscendHaptics.success()
                withAnimation(.easeOut(duration: 0.25)) { showsPrizes = true }
            }
        }
        .accessibilityAddTraits(.isModal)
    }
}

// MARK: - Effects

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
                    .fill(index.isMultiple(of: 2) ? StreakPalette.flameTop : StreakPalette.flame)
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
}

private struct StreaksBadgeUnlockBanner: View {
    let badge: AIScendBadge

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.medium) {
            AIscendIconOrb(symbol: badge.symbol, accent: badge.accent, size: 44)

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                Text("Badge unlocked")
                    .aiscendTextStyle(.caption, color: StreakPalette.text)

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

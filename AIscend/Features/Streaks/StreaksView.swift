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
    @State private var freezePulse = false
    @State private var cendiEvent: CendiEvent?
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

    private var hasGiftReady: Bool {
        isLit && snapshot.weeklyProgress.claimableReward != nil
    }

    /// Cendi's one line on the sheet; replaces the old week message.
    private var cendiLine: String {
        let streak = snapshot.currentStreak

        if hasGiftReady {
            return "You earned a gift. Open it!"
        }
        if isLit {
            return streak >= 3
                ? "\(streak) days running. Today's locked in."
                : "Today's locked in. See you tomorrow."
        }
        if snapshot.usedFreezeRecently {
            return "A freeze saved your streak. Keep it going today."
        }
        if streak > 0 {
            return "One action today keeps your \(streak)-day streak."
        }
        return "One action today lights your first flame."
    }

    private var cendiMood: AIscendMascot.Mood {
        if hasGiftReady { return .celebrating }
        if isLit { return .proud }
        return snapshot.currentStreak > 0 ? .curious : .happy
    }

    var body: some View {
        ZStack {
            background

            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    topBar

                    hero
                        .padding(.top, AIscendTheme.Spacing.xSmall)

                    cendiRow
                        .padding(.top, AIscendTheme.Spacing.medium)

                    StreakWeekCard(days: snapshot.weeklyProgress.days)
                        .padding(.top, AIscendTheme.Spacing.large)

                    StreakGiftTrack(
                        progress: snapshot.weeklyProgress,
                        isPremium: isPremium
                    )
                    .padding(.top, AIscendTheme.Spacing.medium)

                    primaryAction
                        .padding(.top, AIscendTheme.Spacing.large)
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
        // Its own full-screen moment, so nothing on the sheet shows through.
        .fullScreenCover(item: $claimedGift) { gift in
            StreakGiftReveal(gift: gift, onDismiss: closeReveal)
                .presentationBackground(.clear)
        }
        .preferredColorScheme(.dark)
    }

    private var background: some View {
        ZStack {
            AIscendBackdrop()

            RadialGradient(
                colors: [
                    StreakPalette.flameDeep.opacity(isLit ? 0.30 : 0.12),
                    StreakPalette.flameDeep.opacity(isLit ? 0.07 : 0.03),
                    .clear
                ],
                center: UnitPoint(x: 0.5, y: 0.14),
                startRadius: 0,
                endRadius: 340
            )
        }
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 0.6), value: isLit)
    }

    /// Best and freezes live up here as chips, so the page below has fewer lines.
    private var topBar: some View {
        HStack(spacing: AIscendTheme.Spacing.xSmall) {
            StreakStatChip(symbol: "trophy.fill", text: "Best \(snapshot.bestStreak)d", tint: StreakPalette.text)
            StreakStatChip(
                symbol: "snowflake",
                text: snapshot.freezesRemaining == 1 ? "1 freeze" : "\(snapshot.freezesRemaining) freezes",
                tint: AIscendTheme.Colors.accentCyan,
                value: snapshot.freezesRemaining,
                pulses: freezePulse
            )

            Spacer(minLength: 0)

            StreakCircleButton(symbol: "xmark", accessibilityLabel: "Close", action: onDismiss)
        }
    }

    /// Flame and number as one unit: the number sits on the flame's glow.
    private var hero: some View {
        VStack(spacing: -34) {
            StreakFlameHero(isLit: isLit, pulses: streakPulse)
                .frame(width: 200, height: 170)

            VStack(spacing: -6) {
                Text("\(snapshot.currentStreak)")
                    .font(.system(size: 104, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(
                        LinearGradient(
                            colors: [Color.white, StreakPalette.flameTop],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .shadow(color: StreakPalette.flame.opacity(isLit ? 0.65 : 0.2), radius: 18)
                    .contentTransition(.numericText(value: Double(snapshot.currentStreak)))
                    .scaleEffect(streakPulse && !reduceMotion ? 1.08 : 1)
                    .lineLimit(1)
                    .fixedSize()

                Text("day streak")
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundStyle(StreakPalette.text)
            }
        }
        .opacity(isLit || snapshot.currentStreak > 0 ? 1 : 0.7)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            isLit
            ? "\(snapshot.currentStreak) day streak, locked today"
            : "\(snapshot.currentStreak) day streak, complete an action today to keep it"
        )
    }

    private var cendiRow: some View {
        HStack(alignment: .center, spacing: AIscendTheme.Spacing.small) {
            CendiView(mood: cendiMood, size: 64, event: cendiEvent)
                .frame(width: 72, height: 72)

            CendiBubble(text: cendiLine, tint: StreakPalette.flame, fontSize: 16)
                .id(cendiLine)
        }
    }

    @ViewBuilder
    private var primaryAction: some View {
        if hasGiftReady {
            StreakPrimaryButton(title: "Open your gift", symbol: "gift.fill", glows: true, action: openGifts)
        } else if !isLit {
            StreakPrimaryButton(title: "Complete an action", symbol: "bolt.fill", action: onCompleteAction)
        } else {
            StreakPrimaryButton(title: "Share my streak", symbol: "square.and.arrow.up") {
                shareCoordinator.present(.streakMilestone(snapshot: snapshot))
            }
        }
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
        // The reveal fades itself in; skip the cover's slide-up.
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            claimedGift = StreakOpenedGift(
                tier: top.claim.tier,
                freezes: outcomes.reduce(0) { $0 + $1.grantedFreezes },
                bonusScans: outcomes.reduce(0) { $0 + $1.grantedBonusScans },
                freezesAfter: top.snapshot.freezesRemaining
            )
        }
    }

    /// Back on the sheet the new freeze lands in the chip and Cendi cheers once.
    private func closeReveal() {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { claimedGift = nil }

        cendiEvent = CendiEvent(.smallSuccess)
        guard !reduceMotion else { return }
        withAnimation(.spring(response: 0.3, dampingFraction: 0.5).delay(0.25)) { freezePulse = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
            withAnimation(.easeOut(duration: 0.25)) { freezePulse = false }
        }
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
        cendiEvent = CendiEvent(.smallSuccess)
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
        (-8, -80, 9, 0.0),
        (34, -78, 7, 0.6),
        (-66, -24, 8, 0.3),
        (70, -8, 9, 0.9),
        (-40, -70, 6, 1.2)
    ]

    var body: some View {
        ZStack {
            if isLit {
                StreakSunburst()
                    .frame(width: 340, height: 340)
                    .offset(y: 6)
                    .transition(.opacity.combined(with: .scale(scale: 0.6)))
            }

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
        Image(systemName: "sparkle")
            .font(.system(size: size + 3, weight: .bold))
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


/// Slow-turning rays behind a lit flame, so a locked-in day feels like a win.
private struct StreakSunburst: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var turns = false

    var body: some View {
        ZStack {
            ForEach(0..<12, id: \.self) { index in
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [StreakPalette.flameTop.opacity(0.45), .clear],
                            startPoint: .bottom,
                            endPoint: .top
                        )
                    )
                    .frame(width: 20, height: 150)
                    .offset(y: -82)
                    .rotationEffect(.degrees(Double(index) * 30))
            }
        }
        .mask(RadialGradient(colors: [.white, .white.opacity(0.4), .clear], center: .center, startRadius: 30, endRadius: 170))
        .rotationEffect(.degrees(turns ? 30 : 0))
        .blur(radius: 1.5)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.linear(duration: 14).repeatForever(autoreverses: false)) { turns = true }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Week card

private struct StreakWeekCard: View {
    let days: [StreakDayModel]

    private let todayKey = DailyCheckInStore.ymd(for: .now)

    var body: some View {
        VStack(spacing: AIscendTheme.Spacing.small) {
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
        }
        .padding(.horizontal, AIscendTheme.Spacing.small)
        .padding(.vertical, AIscendTheme.Spacing.medium)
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

    private let diameter: CGFloat = 34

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

private extension View {
    func streakCardBackground() -> some View {
        background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(hex: "2A1A44"), StreakPalette.card.opacity(0.95)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(
                    LinearGradient(
                        colors: [StreakPalette.flameTop.opacity(0.28), StreakPalette.cardStroke],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1
                )
        )
    }
}

private struct StreakStatChip: View {
    let symbol: String
    let text: String
    let tint: Color
    var value = 0
    var pulses = false

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(tint)
            Text(text)
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(Color.white.opacity(0.88))
                .contentTransition(.numericText(value: Double(value)))
                .lineLimit(1)
                .fixedSize()
        }
        .padding(.horizontal, 12)
        .frame(height: 32)
        .background(Capsule().fill(pulses ? tint.opacity(0.3) : StreakPalette.card))
        .overlay(Capsule().stroke(pulses ? tint : StreakPalette.cardStroke, lineWidth: 1))
        .scaleEffect(pulses ? 1.12 : 1)
        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: value)
    }
}

// MARK: - Weekly gifts

/// What one tap on "Open your gift" gave, across every tier it opened.
struct StreakOpenedGift: Identifiable, Equatable {
    let id = UUID()
    let tier: WeeklyStreakRewardTier
    let freezes: Int
    let bonusScans: Int
    /// Freeze count after the claim, so the reveal can tick it up from the old one.
    var freezesAfter = 0

    var freezesBefore: Int { max(freezesAfter - freezes, 0) }

    var prizes: [WeeklyRewardPrize] {
        var prizes: [WeeklyRewardPrize] = []
        if freezes > 0 { prizes.append(.freezes(freezes)) }
        if bonusScans > 0 { prizes.append(.bonusScans(bonusScans)) }
        return prizes
    }
}

/// The week as a ladder: a bar that fills one notch per action day, with gifts at 3, 5 and 7.
private struct StreakGiftTrack: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let progress: WeeklyCompletionProgress
    let isPremium: Bool

    private let nodeSize: CGFloat = 40

    private var nextLocked: WeeklyStreakRewardStatus? {
        progress.rewards.first { $0.state == .locked }
    }

    private var hasReady: Bool {
        progress.rewards.contains { $0.state == .available }
    }

    private var headline: (label: String, title: String, trailing: String?) {
        if hasReady {
            return ("Gift ready", "Open it below", nil)
        }
        if let nextLocked {
            let left = max(nextLocked.tier.rawValue - progress.completedDays, 0)
            let prize = nextLocked.tier.prizes(isPremium: isPremium).map(\.title).joined(separator: " + ")
            return ("Next gift", prize, left == 1 ? "1 more day" : "\(left) more days")
        }
        return ("All opened", "New gifts on Monday", nil)
    }

    /// A plain day on the track: lit once that day's action is done.
    private func dayPip(_ day: Int) -> some View {
        let done = day <= progress.completedDays
        return VStack(spacing: 5) {
            Circle()
                .fill(done ? StreakPalette.flameCore : StreakPalette.card)
                .overlay(Circle().stroke(done ? StreakPalette.flameTop : StreakPalette.muted.opacity(0.5), lineWidth: 1.5))
                .shadow(color: StreakPalette.flame.opacity(done ? 0.7 : 0), radius: 5)
                .frame(width: 12, height: 12)
                .frame(height: nodeSize)
            Text("\(day)")
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(done ? StreakPalette.text : StreakPalette.muted.opacity(0.7))
        }
        .accessibilityHidden(true)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(alignment: .center, spacing: AIscendTheme.Spacing.small) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(headline.label.uppercased())
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .tracking(1.2)
                        .foregroundStyle(StreakPalette.text)
                    Text(headline.title)
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .foregroundStyle(Color.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }

                Spacer(minLength: 0)

                if let trailing = headline.trailing {
                    Text(trailing)
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(StreakPalette.ink)
                        .lineLimit(1)
                        .fixedSize()
                        .padding(.horizontal, 10)
                        .frame(height: 26)
                        .background(Capsule().fill(StreakPalette.flameTop))
                }
            }

            // Seven equal columns, one per action day, so pips and gifts share one grid.
            HStack(alignment: .top, spacing: 0) {
                ForEach(1...7, id: \.self) { day in
                    Group {
                        if let reward = progress.rewards.first(where: { $0.tier.rawValue == day }) {
                            StreakGiftNode(reward: reward, isPremium: isPremium, size: nodeSize)
                        } else {
                            dayPip(day)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .background(alignment: .top) {
                GeometryReader { geo in
                    let column = geo.size.width / 7
                    let center = { (day: Int) in column * (CGFloat(day) - 0.5) }
                    let filled = min(max(progress.completedDays, 0), 7)

                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(StreakPalette.idleCircle)
                            .frame(width: center(7) - center(1), height: 6)

                        if filled > 0 {
                            Capsule()
                                .fill(
                                    LinearGradient(
                                        colors: [StreakPalette.flameDeep, StreakPalette.flameTop],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .frame(width: max(center(filled) - center(1), 6), height: 6)
                                .shadow(color: StreakPalette.flame.opacity(0.6), radius: 6)
                        }
                    }
                    .offset(x: center(1), y: nodeSize / 2 - 3)
                }
                .frame(height: nodeSize)
            }
            .animation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.8), value: progress.completedDays)

            // The track counts days shown up this week, not the streak, so say so.
            Text("\(progress.completedDays) of 7 days this week. Resets Monday.")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(StreakPalette.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityHidden(true)
        }
        .padding(AIscendTheme.Spacing.medium)
        .streakCardBackground()
        .accessibilityElement(children: .contain)
        .accessibilityLabel("This week's gifts, \(progress.completedDays) of 7 action days")
    }
}

private struct StreakGiftNode: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let reward: WeeklyStreakRewardStatus
    let isPremium: Bool
    let size: CGFloat

    @State private var wiggles = false

    private var prizes: [WeeklyRewardPrize] { reward.tier.prizes(isPremium: isPremium) }

    var body: some View {
        VStack(spacing: 5) {
            ZStack {
                Circle()
                    .fill(fill)
                    .overlay(
                        Circle().stroke(reward.state == .available ? StreakPalette.flameTop : StreakPalette.cardStroke, lineWidth: 1.5)
                    )
                    .shadow(color: StreakPalette.flame.opacity(reward.state == .available ? 0.7 : 0), radius: 12)

                Image(systemName: icon)
                    .font(.system(size: size * 0.42, weight: .bold))
                    .foregroundStyle(iconColor)
                    .rotationEffect(.degrees(reward.state == .available && !reduceMotion ? (wiggles ? 9 : -9) : 0))
            }
            .frame(width: size, height: size)

            HStack(spacing: 3) {
                Text("\(reward.tier.rawValue)d")
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .foregroundStyle(reward.state == .locked ? StreakPalette.muted : Color.white)
                ForEach(prizes, id: \.self) { prize in
                    Image(systemName: prize.symbol)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(prize.symbol == "snowflake" ? AIscendTheme.Colors.accentCyan : StreakPalette.flameTop)
                }
            }
            .lineLimit(1)
            .fixedSize()
        }
        .onAppear {
            guard reward.state == .available, !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.18).repeatForever(autoreverses: true)) { wiggles = true }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var fill: Color {
        switch reward.state {
        case .available: StreakPalette.flameDeep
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

/// Full-screen reward: the box shakes, the lid pops, the prize rises out, Cendi cheers,
/// and the new freeze ticks into the count. Opaque, so nothing behind it shows through.
private struct StreakGiftReveal: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let gift: StreakOpenedGift
    let onDismiss: () -> Void

    /// 0 hidden, 1 backdrop + closed box shaking, 2 lid off + prize out, 3 cards in, 4 freeze lands.
    @State private var stage = 0
    @State private var shakes = false
    @State private var cendiEvent: CendiEvent?
    @State private var sparkID = 0

    private var cendiLine: String {
        switch gift.tier {
        case .small: "Three days this week. That's a habit starting."
        case .medium: "Five days! You're making this look easy."
        case .full: "A perfect week. I'm so proud of you."
        }
    }

    var body: some View {
        ZStack {
            backdrop
                .opacity(stage >= 1 ? 1 : 0)

            if stage >= 2 && !reduceMotion {
                StreakSparkBurst()
                    .id(sparkID)
                    .offset(y: -150)
                    .allowsHitTesting(false)
            }

            VStack(spacing: AIscendTheme.Spacing.large) {
                Spacer(minLength: AIscendTheme.Spacing.large)

                StreakGiftBox(opened: stage >= 2, shakes: shakes && stage == 1, prizeSymbols: gift.prizes.map(\.symbol))
                    .frame(height: 210)
                    .scaleEffect(stage >= 1 ? 1 : 0.5)
                    .opacity(stage >= 1 ? 1 : 0)

                Text(gift.tier.title)
                    .font(.system(size: 34, weight: .heavy, design: .rounded))
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .opacity(stage >= 2 ? 1 : 0)
                    .offset(y: stage >= 2 ? 0 : 12)

                HStack(alignment: .center, spacing: AIscendTheme.Spacing.small) {
                    CendiView(mood: .celebrating, size: 64, event: cendiEvent)
                        .frame(width: 72, height: 72)
                    if stage >= 2 {
                        CendiBubble(text: cendiLine, tint: StreakPalette.flame, fontSize: 16)
                    } else {
                        Spacer(minLength: 0)
                    }
                }
                .frame(minHeight: 72)
                .opacity(stage >= 1 ? 1 : 0)

                VStack(spacing: AIscendTheme.Spacing.small) {
                    ForEach(Array(gift.prizes.enumerated()), id: \.offset) { index, prize in
                        prizeCard(prize)
                            .opacity(stage >= 3 ? 1 : 0)
                            .offset(y: stage >= 3 ? 0 : 18)
                            .animation(
                                reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.8).delay(Double(index) * 0.12),
                                value: stage
                            )
                    }
                }

                Spacer(minLength: AIscendTheme.Spacing.medium)

                StreakPrimaryButton(title: "Keep it going", symbol: "flame.fill", glows: true, action: close)
                    .opacity(stage >= 3 ? 1 : 0)
                    .disabled(stage < 3)
            }
            .padding(.horizontal, AIscendTheme.Spacing.screenInset + 4)
            .padding(.bottom, AIscendTheme.Spacing.large)
            .frame(maxWidth: 460)
        }
        .task { await play() }
        .accessibilityAddTraits(.isModal)
    }

    private var backdrop: some View {
        ZStack {
            AIscendBackdrop()
            RadialGradient(
                colors: [StreakPalette.flameDeep.opacity(0.45), StreakPalette.flameDeep.opacity(0.1), .clear],
                center: UnitPoint(x: 0.5, y: 0.26),
                startRadius: 0,
                endRadius: 380
            )
        }
        .ignoresSafeArea()
    }

    @ViewBuilder
    private func prizeCard(_ prize: WeeklyRewardPrize) -> some View {
        let isFreeze = prize.symbol == "snowflake"
        HStack(spacing: AIscendTheme.Spacing.medium) {
            Image(systemName: prize.symbol)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(isFreeze ? AIscendTheme.Colors.accentCyan : StreakPalette.flameTop)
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

            if isFreeze {
                // The freeze lands: the count ticks from the old total to the new one.
                let shown = stage >= 4 ? gift.freezesAfter : gift.freezesBefore
                VStack(spacing: 0) {
                    Text("\(shown)")
                        .font(.system(size: 26, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(AIscendTheme.Colors.accentCyan)
                        .contentTransition(.numericText(value: Double(shown)))
                        .scaleEffect(stage >= 4 && !reduceMotion ? 1.1 : 1)
                    Text("saved")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(StreakPalette.muted)
                }
                .lineLimit(1)
                .fixedSize()
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(gift.freezesAfter) freezes saved")
            }
        }
        .padding(AIscendTheme.Spacing.medium)
        .streakCardBackground()
    }

    private func play() async {
        if reduceMotion {
            stage = 4
            return
        }
        withAnimation(.easeOut(duration: 0.25)) { stage = 1 }
        withAnimation(.easeInOut(duration: 0.09).repeatForever(autoreverses: true)) { shakes = true }
        try? await Task.sleep(for: .milliseconds(750))
        guard !Task.isCancelled else { return }

        AIscendHaptics.success()
        sparkID += 1
        cendiEvent = CendiEvent(.routineComplete)
        withAnimation(.spring(response: 0.5, dampingFraction: 0.6)) { stage = 2 }
        try? await Task.sleep(for: .milliseconds(450))
        guard !Task.isCancelled else { return }

        withAnimation(.easeOut(duration: 0.25)) { stage = 3 }
        try? await Task.sleep(for: .milliseconds(650))
        guard !Task.isCancelled else { return }

        AIscendHaptics.selection()
        withAnimation(.spring(response: 0.35, dampingFraction: 0.55)) { stage = 4 }
    }

    private func close() {
        guard !reduceMotion else { return onDismiss() }
        withAnimation(.easeIn(duration: 0.2)) { stage = 0 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: onDismiss)
    }
}

/// A drawn gift box: body, ribbon and a lid that pops off to let the prizes rise out.
private struct StreakGiftBox: View {
    let opened: Bool
    let shakes: Bool
    let prizeSymbols: [String]

    private var boxFill: LinearGradient {
        LinearGradient(colors: [StreakPalette.flameTop, StreakPalette.flameDeep], startPoint: .top, endPoint: .bottom)
    }

    var body: some View {
        ZStack {
            Circle()
                .fill(StreakPalette.flame.opacity(0.4))
                .frame(width: 190, height: 190)
                .blur(radius: 36)
                .scaleEffect(opened ? 1.2 : 0.8)

            // Prizes rise out of the box once the lid is off.
            HStack(spacing: 14) {
                ForEach(Array(prizeSymbols.enumerated()), id: \.offset) { _, symbol in
                    Image(systemName: symbol)
                        .font(.system(size: 26, weight: .bold))
                        .foregroundStyle(symbol == "snowflake" ? AIscendTheme.Colors.accentCyan : StreakPalette.flameCore)
                        .frame(width: 54, height: 54)
                        .background(Circle().fill(Color(hex: "241640")))
                        .overlay(Circle().stroke(Color.white.opacity(0.2), lineWidth: 1))
                        .shadow(color: Color.white.opacity(0.25), radius: 10)
                }
            }
            .offset(y: opened ? -62 : 20)
            .scaleEffect(opened ? 1 : 0.3)
            .opacity(opened ? 1 : 0)

            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(boxFill)
                    .frame(width: 112, height: 82)
                Rectangle()
                    .fill(StreakPalette.flameCore.opacity(0.9))
                    .frame(width: 18, height: 82)
            }
            .offset(y: 46)

            // Lid with bow.
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(boxFill)
                    .frame(width: 128, height: 28)
                Rectangle()
                    .fill(StreakPalette.flameCore)
                    .frame(width: 18, height: 28)
                HStack(spacing: 4) {
                    Capsule().stroke(StreakPalette.flameCore, lineWidth: 7).frame(width: 30, height: 22).rotationEffect(.degrees(-20))
                    Capsule().stroke(StreakPalette.flameCore, lineWidth: 7).frame(width: 30, height: 22).rotationEffect(.degrees(20))
                }
                .offset(y: -22)
            }
            .offset(x: opened ? 70 : 0, y: opened ? -60 : -8)
            .rotationEffect(.degrees(opened ? 28 : 0))
            .opacity(opened ? 0 : 1)
        }
        .rotationEffect(.degrees(shakes ? 5 : (opened ? 0 : -5)))
        .shadow(color: StreakPalette.flame.opacity(0.5), radius: 20)
        .accessibilityHidden(true)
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

#if DEBUG
/// `--streak-playground`: the streak sheet on throwaway data (3 action days this week,
/// gift ready, 1 freeze) so the sheet and the reward can be checked without touching real streaks.
struct StreaksPlaygroundView: View {
    @StateObject private var store: DailyCheckInStore
    @StateObject private var badges: BadgeManager
    @StateObject private var notifications: NotificationManager
    @State private var showsSheet = false

    init() {
        let suite = UserDefaults(suiteName: "aiscend.streakPlayground")!
        suite.removePersistentDomain(forName: "aiscend.streakPlayground")

        let calendar = Calendar(identifier: .iso8601)
        let today = calendar.startOfDay(for: .now)
        let monday = calendar.dateInterval(of: .weekOfYear, for: today)?.start ?? today
        let days = (0...6).compactMap { calendar.date(byAdding: .day, value: $0, to: monday) }.filter { $0 <= today }
        var records: [String: DailyCheckInRecord] = [:]
        for day in days.suffix(3) {
            let key = DailyCheckInStore.ymd(for: day)
            records[key] = DailyCheckInRecord(ymd: key, mood: .lockedIn, note: "", routineCompleted: true, selfCareCompleted: false, createdAt: day)
        }
        var state = StreakState(streak: records.count, lastDate: DailyCheckInStore.ymd(for: today), longest: records.count, freezes: 1)
        // `--streak-playground-broken-week`: the 6 Dec report, shifted to end today. An action
        // 4 days ago, then an old build spent both freezes on a 3-day gap and reset anyway.
        if ProcessInfo.processInfo.arguments.contains("--streak-playground-broken-week") {
            records = [:]
            let key = { (offset: Int) in DailyCheckInStore.ymd(for: calendar.date(byAdding: .day, value: -offset, to: today) ?? today) }
            for offset in [4, 0] {
                records[key(offset)] = DailyCheckInRecord(ymd: key(offset), mood: .lockedIn, note: "", routineCompleted: true, selfCareCompleted: false, createdAt: today)
            }
            state = StreakState(
                streak: 1,
                lastDate: key(0),
                longest: 1,
                freezes: 0,
                freezeUsageHistory: [3, 2].map { StreakFreezeUsage(protectedDate: key($0), usedAt: today, streakPreserved: 1) }
            )
        }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        suite.set(try? encoder.encode(records), forKey: "aiscend.dailyCheckIn.records")
        suite.set(try? encoder.encode(state), forKey: "aiscend.dailyCheckIn.streakState")

        _store = StateObject(wrappedValue: DailyCheckInStore(defaults: suite))
        _badges = StateObject(wrappedValue: BadgeManager(defaults: suite))
        _notifications = StateObject(wrappedValue: NotificationManager(defaults: suite))
    }

    var body: some View {
        AIscendBackdrop()
            .ignoresSafeArea()
            .onTapGesture { showsSheet = true }
            .task {
                // A sheet asked for before the window is up never shows.
                try? await Task.sleep(for: .milliseconds(400))
                showsSheet = true
            }
            .sheet(isPresented: $showsSheet) {
                StreaksView(
                    dailyCheckInStore: store,
                    badgeManager: badges,
                    notificationManager: notifications,
                    onCompleteAction: {},
                    onDismiss: { showsSheet = false }
                )
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
            }
    }
}
#endif

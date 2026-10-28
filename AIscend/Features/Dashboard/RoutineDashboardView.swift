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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Bindable var model: AppModel
    let session: AuthSessionStore
    @ObservedObject var dailyCheckInStore: DailyCheckInStore
    @ObservedObject var dailyPhotoStore: DailyPhotoStore
    let isPremium: Bool
    @StateObject private var scanTrendStore = DashboardScanTrendStore()
    /// Nil until WidgetKit answers, so the widgets card never flashes in for people who
    /// already have one installed.
    @State private var hasInstalledWidget: Bool?
    @ObservedObject private var premiumWelcomeStore = PremiumWelcomeStore.shared
    @ObservedObject private var cendi = CendiCompanionStore.shared
    @State private var cendiEvent: CendiEvent?
    /// Recorded full-routine days this week; nil until read, so no claim is made early.
    @State private var cendiFullDaysThisWeek: Int?
    @State private var cendiTapReply: String?
    @State private var cendiTapCount = 0
    @State private var cendiTapReplyTask: Task<Void, Never>?
    @ObservedObject private var cendiCheckIns = CendiCheckInStore.shared
    @State private var weeklyRecap: WeeklyRecap?
    @State private var recapAvailable = false
    var onOpenAdvisor: () -> Void = {}
    var onOpenRoutine: () -> Void = {}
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
    var onOpenProgress: () -> Void = {}
    var onRequestPremiumFeature: (AIScendPremiumFeature, String) -> Void = { _, _ in }
    var onOpenPremiumPillar: (PremiumPillar) -> Void = { _ in }
    var onOpenHealth: () -> Void = {}
    var onOpenWidgets: () -> Void = {}
    var gamificationStore: GamificationStore? = nil

    private var snapshot: DashboardSnapshot {
        DashboardSnapshot.live(from: model)
    }

    private var dashboardStreakSnapshot: StreakSnapshot {
        dailyCheckInStore.snapshot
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

    private var liveTrendModel: DashboardScanTrendModel? {
        if case .loaded(let model) = dashboardTrendPhase {
            return model
        }

        return nil
    }

    /// Free users only see the first routine section in the Routine tab, so progress mirrors that.
    private var routineSteps: [RoutineStep] {
        let sections = isPremium
            ? model.dailyRoutineSections
            : Array(model.dailyRoutineSections.prefix(1))
        return sections.flatMap(\.steps)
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
                .aiscendPausesAnimationsWhileScrolling()
                .safeAreaInset(edge: .bottom) {
                    Color.clear
                        .frame(
                            height: AIscendTheme.Layout.floatingTabBarClearance
                            + AIscendTheme.Spacing.large
                        )
                }
            }
        }
        .task {
            let installed = await HomeWidgetsCard.isAnyWidgetInstalled()
            withAnimation(.smooth(duration: 0.3)) { hasInstalledWidget = installed }
        }
        .task(id: session.user?.id) {
            refreshRecapAvailability()
        }
        .fullScreenCover(item: Binding(
            get: { weeklyRecap.map(WeeklyRecapPresentation.init) },
            set: { if $0 == nil { weeklyRecap = nil } }
        )) { presentation in
            WeeklyRecapView(
                recap: presentation.recap,
                onCapturePhoto: {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                        onCaptureDailyPhoto()
                    }
                },
                onClose: { weeklyRecap = nil }
            )
        }
        .task(id: session.user?.id) {
            premiumWelcomeStore.reload()

            await scanTrendStore.loadCachedScans(for: session.user)
            guard !Task.isCancelled else { return }

            await scanTrendStore.refreshScans(for: session.user)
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

                // No full-page skeleton: the scan chart shows its own loading state, so Home
                // renders straight away after launch instead of holding a placeholder.
                Group {
                        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                            dashboardHeader
                            mascotCoachCard
                            if recapAvailable {
                                WeeklyRecapHomeCard(onOpen: openWeeklyRecap)
                                    .transition(.opacity.combined(with: .move(edge: .top)))
                            }
                            CendiCheckInCard(store: cendiCheckIns)
                            if !dailyCheckInStore.hasCheckedInToday {
                                DashboardStreakReminderCard(
                                    streakDays: dailyCheckInStore.snapshot.currentStreak,
                                    onCheckIn: onOpenConsistency
                                )
                                .transition(.move(edge: .top).combined(with: .opacity))
                            }
                            if isPremium && premiumWelcomeStore.isChecklistVisible {
                                PremiumChecklistCard(store: premiumWelcomeStore, onOpen: onOpenPremiumPillar)
                                    .transition(.opacity)
                            }
                            if isPremium {
                                PremiumPlanUpgradeCard()
                                    .transition(.opacity)
                            }
                            routineProgressCard
                            if hasInstalledWidget == false {
                                HomeWidgetsCard(isPremium: isPremium, onOpen: onOpenWidgets)
                            }
                            if !isPremium {
                                ValueLeftOnTableBanner(onUnlock: {
                                    onRequestPremiumFeature(.fullScanReport, "home_value_left_on_table")
                                })
                            }
                            DailyStreakSection(
                                snapshot: dashboardStreakSnapshot,
                                onOpenConsistency: onOpenConsistency
                            )
                            AscendSprintsCard(
                                checkIns: dailyCheckInStore,
                                photos: dailyPhotoStore,
                                gamification: gamificationStore,
                                isPremium: isPremium,
                                onUpgrade: {
                                    onRequestPremiumFeature(.challenge, "ascend_sprint_detail")
                                }
                            )
                            HealthTodayCard(onConnect: onOpenHealth)

                            ChartSection(
                                snapshot: snapshot,
                                trendPhase: dashboardTrendPhase,
                                onOpenScan: onOpenScan,
                                onOpenProgress: onOpenProgress
                            )

                            dailyPhotoCard
                            if isPremium {
                                glowUpPlanRow
                            } else {
                                premiumUpgradeCard
                            }
                            quickActionsSection
                            ShareAIscendCard(source: "home")
                        }
                }
                .frame(maxWidth: centeredMaxWidth, alignment: .leading)
                .padding(.horizontal, outerPadding)
                .padding(.top, AIscendTheme.Spacing.large)
                .padding(.bottom, AIscendTheme.Layout.floatingTabBarClearance + AIscendTheme.Spacing.large)

                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity)
        }
        .frame(maxWidth: .infinity, alignment: .top)
    }

    // MARK: - Header

    private var dashboardHeader: some View {
        HStack(alignment: .center, spacing: AIscendTheme.Spacing.medium) {
            Button(action: onOpenAccount) {
                neonAvatar
            }
            .buttonStyle(PressableScaleButtonStyle())
            .accessibilityLabel("Open profile")

            VStack(alignment: .leading, spacing: 2) {
                Text("\(model.greeting),")
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)

                Text(firstName)
                    .font(.system(size: 30, weight: .black, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }

            Spacer(minLength: AIscendTheme.Spacing.small)

            StreakFlameBadge(
                streakDays: dashboardStreakSnapshot.currentStreak,
                isLitToday: dailyCheckInStore.hasCheckedInToday,
                action: onOpenConsistency
            )

            AIscendTopBarButton(symbol: "gearshape.fill", action: onOpenAccount)
                .accessibilityLabel("Settings")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Cendi talks to the user about today, from real state only: their routine,
    /// streak milestones, or a warm hello after a break. Tapping Cendi gets a reply;
    /// tapping the bubble opens the routine.
    private var mascotCoachCard: some View {
        let line = cendiHomeLine

        return HStack(alignment: .center, spacing: 10) {
            CendiView(mood: line.mood, size: 72, event: cendiEvent, onTap: replyToCendiTap)
            Button(action: onOpenRoutine) {
                CendiBubble(text: cendiTapReply ?? line.text)
            }
            .buttonStyle(PressableScaleButtonStyle())
            .accessibilityLabel("Cendi: \(cendiTapReply ?? line.text)")
            .accessibilityHint("Opens your routine")
        }
        .animation(.easeOut(duration: 0.2), value: cendiTapReply)
        .onAppear(perform: greetFromCendi)
        .onDisappear { cendiTapReplyTask?.cancel() }
        .onReceive(NotificationCenter.default.publisher(for: .aiscendRoutineStateChanged)) { _ in
            refreshCendiWeek()
        }
        .accessibilityIdentifier("home-mascot-coach")
    }

    private var cendiHomeLine: CendiLine {
        let steps = routineSteps
        return CendiDialogue.homeLine(
            memory: cendi.memory,
            context: .init(
                firstName: firstName,
                totalSteps: steps.count,
                remainingSteps: steps.filter { !$0.isComplete }.count,
                currentStreak: dashboardStreakSnapshot.currentStreak,
                checkedInToday: dailyCheckInStore.hasCheckedInToday,
                nextStepTitle: steps.first { !$0.isComplete }?.title,
                fullDaysThisWeek: cendiFullDaysThisWeek
            )
        )
    }

    /// A warm welcome back once per session after a real break, otherwise the
    /// greeting once a day. Never on every tab switch.
    private func greetFromCendi() {
        refreshCendiWeek()
        let isWelcomeBack = cendi.memory.welcomeBackDay == DailyCheckInStore.ymd(for: .now)
            && !dailyCheckInStore.hasCheckedInToday
        if isWelcomeBack {
            if cendi.claimSessionReaction(.welcomeBack) {
                cendiEvent = CendiEvent(.welcomeBack)
            }
        } else if cendi.claimGreetingWave(), cendi.claimSessionReaction(.greeting) {
            cendiEvent = CendiEvent(.greeting)
        }
    }

    private func refreshCendiWeek() {
        cendiFullDaysThisWeek = TodayRoutineStore.fullyCompletedDays(userID: session.user?.id)
    }

    // MARK: - Weekly recap

    private func refreshRecapAvailability(now: Date = .now) {
        guard let userID = session.user?.id else {
            recapAvailable = false
            return
        }
        let available = WeeklyRecapSchedule.isRecapDay(now)
            && !WeeklyRecapSchedule.wasOpened(userID: userID, on: now)
            && (dailyCheckInStore.completionCount(days: 7, now: now) > 0
                || !dailyPhotoStore.entriesByDay.isEmpty
                || !cendiCheckIns.records(inLast: 7, now: now).isEmpty
                || ProcessInfo.processInfo.arguments.contains("--uitest-weekly-recap"))
        withAnimation(.smooth(duration: 0.3)) { recapAvailable = available }
    }

    private func openWeeklyRecap() {
        AIscendHaptics.softImpact()
        Task { @MainActor in
            // Local archive only: opening the recap never waits on the network.
            let scans = await ScanResultsRepository().loadCachedPersistedArchive()
            weeklyRecap = WeeklyRecapBuilder.build(
                dailyCheckInStore: dailyCheckInStore,
                dailyPhotoStore: dailyPhotoStore,
                checkInStore: cendiCheckIns,
                scans: scans
            )
            if let userID = session.user?.id {
                WeeklyRecapSchedule.markOpened(userID: userID)
            }
            AnalyticsManager.logEvent("weekly_recap_opened")
            withAnimation(.smooth(duration: 0.3)) { recapAvailable = false }
        }
    }

    private func replyToCendiTap() {
        cendiTapReply = CendiDialogue.tapLine(cendiTapCount)
        cendiTapCount += 1
        cendiTapReplyTask?.cancel()
        cendiTapReplyTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.6))
            guard !Task.isCancelled else { return }
            cendiTapReply = nil
        }
    }

    private var neonAvatar: some View {
        ProfileAvatarView(
            localURL: model.profileAvatarURL,
            remoteURL: session.user?.photoURL,
            initials: avatarInitials,
            size: 52
        )
        .padding(3)
        .overlay(
            Circle()
                .stroke(
                    AngularGradient(
                        colors: [
                            AIscendTheme.Colors.accentGlow,
                            AIscendTheme.Colors.accentPrimary,
                            AIscendTheme.Colors.accentSoft,
                            AIscendTheme.Colors.accentGlow
                        ],
                        center: .center
                    ),
                    lineWidth: 2.5
                )
        )
        .shadow(color: AIscendTheme.Colors.accentPrimary.opacity(0.8), radius: 10)
        .shadow(color: AIscendTheme.Colors.accentGlow.opacity(0.45), radius: 22)
    }

    // MARK: - Routine progress

    private var routineProgressCard: some View {
        let steps = routineSteps
        let completed = steps.filter(\.isComplete).count
        let remaining = steps.count - completed
        let progress = steps.isEmpty ? 0 : Double(completed) / Double(steps.count)
        let percent = Int((progress * 100).rounded())

        let statusLine: String
        if steps.isEmpty {
            statusLine = "Build today's plan in Routine."
        } else if let next = steps.first(where: { !$0.isComplete }) {
            statusLine = "Next up: \(next.title)"
        } else {
            statusLine = "Every step done. Today is protected."
        }

        return Button {
            GrowthAnalytics.log(.homeCardStarted, ["card": "routine_progress"])
            AIscendHaptics.softImpact()
            onOpenRoutine()
        } label: {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                HStack(spacing: AIscendTheme.Spacing.small) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)

                    Text("Routine progress")
                        .font(.system(size: 19, weight: .semibold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .lineLimit(1)

                    Text("Daily Ascend")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .overlay(Capsule().stroke(AIscendTheme.Colors.borderStrong, lineWidth: 1))
                        .lineLimit(1)

                    Spacer(minLength: 0)
                }

                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text("\(percent)")
                        .font(.system(size: 60, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .contentTransition(.numericText())

                    Text("%")
                        .font(.system(size: 42, weight: .semibold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                }

                RoutineGlowProgressBar(
                    progress: progress,
                    trailingLabel: steps.isEmpty ? "No steps yet" : (remaining == 0 ? "All done" : "\(remaining) left")
                )

                Text(statusLine)
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    .lineLimit(1)

                HStack(alignment: .center, spacing: AIscendTheme.Spacing.small) {
                    RoutineStepIconRow(steps: steps)

                    Spacer(minLength: AIscendTheme.Spacing.small)

                    HStack(spacing: 6) {
                        Text("Open routine")
                        Image(systemName: "arrow.right")
                    }
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .padding(.horizontal, AIscendTheme.Spacing.medium)
                    .frame(height: 42)
                    .background(
                        Capsule(style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [Color.white.opacity(0.12), Color.white.opacity(0.04)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                    )
                    .overlay(Capsule(style: .continuous).stroke(Color.white.opacity(0.22), lineWidth: 1))
                }
            }
            .padding(AIscendTheme.Spacing.large)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(elevatedCardBackground(cornerRadius: 32))
        }
        .buttonStyle(PressableScaleButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Routine progress, \(percent) percent. \(statusLine)")
        .accessibilityHint("Opens your routine")
    }

    /// Raised charcoal surface with a glossy top edge and a soft purple under-glow.
    private func elevatedCardBackground(cornerRadius: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return shape
            .fill(
                LinearGradient(
                    colors: [Color(hex: "2B2640"), Color(hex: "17131F")],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .overlay(
                shape.stroke(
                    LinearGradient(
                        colors: [Color.white.opacity(0.22), Color.white.opacity(0.04)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1
                )
            )
            .shadow(color: Color.black.opacity(0.5), radius: 26, x: 0, y: 18)
            .shadow(color: AIscendTheme.Colors.accentPrimary.opacity(0.22), radius: 28, x: 0, y: 6)
    }

    // MARK: - Daily photo

    private var dailyPhotoCard: some View {
        let todayEntry = dailyPhotoStore.todayEntry
        let previous = Array(
            dailyPhotoStore.recentEntries(limit: 5)
                .filter { $0.ymd != todayEntry?.ymd }
                .prefix(4)
                .reversed()
        )
        let runDays = dailyPhotoStore.currentStreakDays()

        return VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(alignment: .center, spacing: AIscendTheme.Spacing.small) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Daily photo")
                        .font(.system(size: 19, weight: .semibold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)

                    Text(
                        dailyPhotoStore.captureCount == 0
                            ? "One frame a day builds your timeline"
                            : "\(runDays)-day run · \(dailyPhotoStore.captureCount) saved"
                    )
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                }

                Spacer(minLength: AIscendTheme.Spacing.small)

                AIscendTopBarButton(symbol: "arrow.up.right", action: onOpenDailyPhoto)
                    .accessibilityLabel("Open photo timeline")
            }

            HStack(spacing: AIscendTheme.Spacing.xSmall) {
                ForEach(0..<(4 - previous.count), id: \.self) { _ in
                    DailyPhotoStripSlot(store: dailyPhotoStore, entry: nil, isToday: false)
                }

                ForEach(previous) { entry in
                    Button(action: onOpenDailyPhoto) {
                        DailyPhotoStripSlot(store: dailyPhotoStore, entry: entry, isToday: false)
                    }
                    .buttonStyle(PressableScaleButtonStyle())
                }

                Button(action: onCaptureDailyPhoto) {
                    DailyPhotoStripSlot(store: dailyPhotoStore, entry: todayEntry, isToday: true)
                }
                .buttonStyle(PressableScaleButtonStyle())
                .accessibilityLabel(todayEntry == nil ? "Take today's photo" : "Retake today's photo")
            }

            if todayEntry == nil {
                Button(action: onCaptureDailyPhoto) {
                    AIscendButtonLabel(title: "Snap today's photo", leadingSymbol: "camera.fill")
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
            } else {
                Label("Today's photo is saved. Tap it to retake.", systemImage: "checkmark.seal.fill")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.success)
            }
        }
        .padding(AIscendTheme.Spacing.large)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(elevatedCardBackground(cornerRadius: 28))
    }

    // MARK: - Premium

    private var premiumGoalsText: String {
        let titles = model.analysisGoals.prefix(3).map { $0.title.lowercased() }
        guard !titles.isEmpty else {
            return "jaw, skin, brows, and hair"
        }
        guard titles.count > 1 else {
            return titles[0]
        }
        return titles.dropLast().joined(separator: ", ") + " and " + (titles.last ?? "")
    }

    private var premiumUpgradeCard: some View {
        Button {
            AIScendPaywallAnalytics.track("dashboard_premium_card_tapped", params: ["source": "dashboard"])
            AIscendHaptics.softImpact()
            onRequestPremiumFeature(.glowUpRoutine, "dashboard_premium_card")
        } label: {
            ZStack(alignment: .topTrailing) {
                Image(systemName: "wand.and.stars")
                    .font(.system(size: 96, weight: .bold))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [Color.white.opacity(0.55), Color.white.opacity(0.05)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .rotationEffect(.degrees(-12))
                    .offset(x: 18, y: -10)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                    Label("AIscend Premium", systemImage: "crown.fill")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(Color.white.opacity(0.18)))

                    Text("Get your full\nglow-up plan")
                        .font(.system(size: 28, weight: .black, design: .rounded))
                        .foregroundStyle(Color.white)
                        .fixedSize(horizontal: false, vertical: true)

                    Text("Step-by-step fixes for your \(premiumGoalsText), built from your scan.")
                        .font(.system(size: 15, weight: .medium, design: .rounded))
                        .foregroundStyle(Color.white.opacity(0.82))
                        .fixedSize(horizontal: false, vertical: true)

                    if let trend = liveTrendModel, trend.predictedScore > trend.latestScore {
                        HStack(spacing: 6) {
                            Image(systemName: "chart.line.uptrend.xyaxis")
                            Text(String(format: "%.1f now → %.1f projected", trend.latestScore, trend.predictedScore))
                                .monospacedDigit()
                        }
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(Color(hex: "D9FBE9"))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Color.black.opacity(0.22)))
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        premiumPerk("Full scan report and every routine")
                        premiumPerk("Unlimited AI coach")
                        premiumPerk("Glow-up progress tracking")
                    }
                    .padding(.top, 4)

                    HStack(spacing: 8) {
                        Text("Try Premium")
                        Image(systemName: "arrow.right")
                    }
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.accentDeep)
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .background(Capsule(style: .continuous).fill(Color.white))
                    .shadow(color: Color.white.opacity(0.35), radius: 14, x: 0, y: 0)
                    .padding(.top, AIscendTheme.Spacing.small)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(AIscendTheme.Spacing.large)
            .background(
                ZStack {
                    LinearGradient(
                        colors: [Color(hex: "9B6BFF"), AIscendTheme.Colors.accentPrimary, Color(hex: "3B1C7A")],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    RadialGradient(
                        colors: [Color.white.opacity(0.28), .clear],
                        center: .topTrailing,
                        startRadius: 0,
                        endRadius: 260
                    )
                }
            )
            .clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 32, style: .continuous)
                    .stroke(Color.white.opacity(0.24), lineWidth: 1)
            )
            .shadow(color: AIscendTheme.Colors.accentPrimary.opacity(0.5), radius: 28, x: 0, y: 14)
        }
        .buttonStyle(PressableScaleButtonStyle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens AIscend Premium")
    }

    private func premiumPerk(_ text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(Color.white)
            Text(text)
                .foregroundStyle(Color.white.opacity(0.9))
        }
        .font(.system(size: 14, weight: .semibold, design: .rounded))
    }

    private var glowUpPlanRow: some View {
        Button {
            AIscendHaptics.softImpact()
            onOpenGlowUpRoutine()
        } label: {
            HStack(spacing: AIscendTheme.Spacing.medium) {
                AIscendIconOrb(symbol: "wand.and.stars", accent: .sky, size: 48)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Your glow-up plan")
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    Text("Haircut, brows, jaw, skin, and more")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 0)

                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
            }
            .padding(AIscendTheme.Spacing.medium)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(elevatedCardBackground(cornerRadius: 24))
        }
        .buttonStyle(PressableScaleButtonStyle())
    }

    // MARK: - Quick actions

    private var quickActionsSection: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            Text("Quick actions")
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)

            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(), spacing: AIscendTheme.Spacing.small), count: 3),
                spacing: AIscendTheme.Spacing.small
            ) {
                QuickActionTile(title: "New scan", symbol: "camera.aperture", tint: AIscendTheme.Colors.accentGlow, action: onOpenScan)
                QuickActionTile(title: "Mog battle", symbol: "person.2.fill", tint: AIscendTheme.Colors.accentAmber, action: onOpenMogBattle)
                QuickActionTile(title: "Hydration", symbol: "drop.fill", tint: AIscendTheme.Colors.accentCyan, action: onOpenHydration)
                QuickActionTile(title: "AI coach", symbol: "bubble.left.and.text.bubble.right.fill", tint: AIscendTheme.Colors.accentSoft, action: onOpenAdvisor)
                QuickActionTile(title: "Skin labs", symbol: "face.smiling.inverse", tint: AIscendTheme.Colors.accentMint, action: onOpenSkinLabs)
                QuickActionTile(title: "Style", symbol: "tshirt.fill", tint: AIscendTheme.Colors.error, action: onOpenStyle)
            }

            Menu {
                Button(action: onOpenLookalike) {
                    Label("Celebrity lookalike", systemImage: "star.circle.fill")
                }
            } label: {
                HStack(spacing: AIscendTheme.Spacing.small) {
                    Image(systemName: "square.grid.2x2.fill")
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    Text("More tools")
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                }
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .padding(.horizontal, AIscendTheme.Spacing.medium)
                .frame(height: 50)
                .background(elevatedCardBackground(cornerRadius: 18))
            }
        }
    }

    // MARK: - Ambient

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
}

// MARK: - Components

private struct RoutineGlowProgressBar: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let progress: Double
    let trailingLabel: String

    var body: some View {
        GeometryReader { proxy in
            let clamped = min(max(progress, 0), 1)
            let fillWidth = clamped == 0 ? 0 : max(proxy.size.height, proxy.size.width * clamped)
            let labelFitsInTrack = proxy.size.width - fillWidth >= 84

            ZStack(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(Color.white.opacity(0.09))
                    .overlay(Capsule(style: .continuous).stroke(Color.white.opacity(0.10), lineWidth: 1))

                Capsule(style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                AIscendTheme.Colors.accentPrimary,
                                AIscendTheme.Colors.accentSoft,
                                AIscendTheme.Colors.accentGlow
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: fillWidth)
                    .shadow(color: AIscendTheme.Colors.accentSoft.opacity(0.85), radius: 12)
                    .shadow(color: AIscendTheme.Colors.accentGlow.opacity(0.5), radius: 24)

                Text(trailingLabel)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(labelFitsInTrack ? AIscendTheme.Colors.textSecondary : Color.white)
                    .lineLimit(1)
                    .padding(.horizontal, AIscendTheme.Spacing.medium)
                    .frame(
                        width: labelFitsInTrack ? proxy.size.width - fillWidth : fillWidth,
                        alignment: labelFitsInTrack ? .center : .trailing
                    )
                    .offset(x: labelFitsInTrack ? fillWidth : 0)
            }
        }
        .frame(height: 46)
        .animation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.85), value: progress)
        .accessibilityHidden(true)
    }
}

private struct RoutineStepIconRow: View {
    let steps: [RoutineStep]
    private let maxVisible = 4

    var body: some View {
        HStack(spacing: -6) {
            ForEach(steps.prefix(maxVisible)) { step in
                Image(systemName: step.isComplete ? "checkmark" : step.symbol)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(step.isComplete ? Color.white : AIscendTheme.Colors.textSecondary)
                    .frame(width: 36, height: 36)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(
                                step.isComplete
                                    ? AnyShapeStyle(
                                        LinearGradient(
                                            colors: [AIscendTheme.Colors.accentSoft, AIscendTheme.Colors.accentPrimary],
                                            startPoint: .top,
                                            endPoint: .bottom
                                        )
                                    )
                                    : AnyShapeStyle(Color(hex: "241F33"))
                            )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(Color(hex: "17131F"), lineWidth: 2.5)
                    )
            }

            if steps.count > maxVisible {
                Text("+\(steps.count - maxVisible)")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .frame(width: 36, height: 36)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(hex: "241F33")))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(Color(hex: "17131F"), lineWidth: 2.5)
                    )
            }
        }
        .accessibilityHidden(true)
    }
}

private struct DailyPhotoStripSlot: View {
    @ObservedObject var store: DailyPhotoStore
    let entry: DailyPhotoEntry?
    let isToday: Bool

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
    }

    private var label: String? {
        if isToday {
            return "Today"
        }
        guard let entry, let date = DailyPhotoStore.date(from: entry.ymd) else {
            return nil
        }
        return date.formatted(.dateTime.weekday(.abbreviated))
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            shape.fill(Color.white.opacity(entry == nil && !isToday ? 0.04 : 0.07))

            if let entry, let url = store.imageURL(for: entry) {
                AIscendCachedImage(localURL: url, maxPixelDimension: 300, contentMode: .fill) {
                    Color.clear
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()

                LinearGradient(colors: [.clear, Color.black.opacity(0.6)], startPoint: .center, endPoint: .bottom)
            } else if isToday {
                Image(systemName: "camera.fill")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            if let label {
                Text(label)
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(isToday ? AIscendTheme.Colors.accentGlow : Color.white.opacity(0.85))
                    .padding(.bottom, 6)
            }
        }
        .frame(maxWidth: .infinity)
        .aspectRatio(3.0 / 4.0, contentMode: .fit)
        .clipShape(shape)
        .overlay {
            if isToday {
                shape.stroke(
                    AIscendTheme.Colors.accentGlow,
                    style: StrokeStyle(lineWidth: 1.5, dash: entry == nil ? [5, 4] : [])
                )
            }
        }
        .shadow(color: isToday ? AIscendTheme.Colors.accentPrimary.opacity(0.45) : .clear, radius: 10)
    }
}

private struct QuickActionTile: View {
    let title: String
    let symbol: String
    let tint: Color
    let action: () -> Void

    var body: some View {
        Button {
            AIscendHaptics.softImpact()
            action()
        } label: {
            VStack(spacing: AIscendTheme.Spacing.xSmall) {
                Image(systemName: symbol)
                    .font(.system(size: 19, weight: .bold))
                    .foregroundStyle(tint)
                    .frame(width: 46, height: 46)
                    .background(Circle().fill(tint.opacity(0.16)))
                    .overlay(Circle().stroke(tint.opacity(0.35), lineWidth: 1))
                    .shadow(color: tint.opacity(0.45), radius: 10)

                Text(title)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 108)
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: "2B2640"), Color(hex: "17131F")],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .stroke(
                                LinearGradient(
                                    colors: [Color.white.opacity(0.22), Color.white.opacity(0.04)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                ),
                                lineWidth: 1
                            )
                    )
                    .shadow(color: Color.black.opacity(0.5), radius: 16, x: 0, y: 12)
            )
        }
        .buttonStyle(PressableScaleButtonStyle(pressedScale: 0.94))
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
        isPremium: false
    )
}

/// Top-of-home nudge while today's check-in is still open: how long the streak has
/// left and one tap to keep it.
private struct DashboardStreakReminderCard: View {
    let streakDays: Int
    let onCheckIn: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var flickers = false

    private var headline: String {
        streakDays > 0
            ? "Keep your \(streakDays)-day streak alive"
            : "Start your streak today"
    }

    var body: some View {
        Button {
            AIscendHaptics.mediumImpact()
            onCheckIn()
        } label: {
            HStack(spacing: AIscendTheme.Spacing.medium) {
                ZStack {
                    Circle()
                        .fill(AIscendTheme.Colors.accentAmber.opacity(0.18))
                        .frame(width: 52, height: 52)
                    Image(systemName: "flame.fill")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(
                            LinearGradient(
                                colors: [AIscendTheme.Colors.accentAmber, AIscendTheme.Colors.error],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .scaleEffect(flickers ? 1.08 : 0.94)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(headline)
                        .font(.system(size: 16, weight: .heavy, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    TimelineView(.periodic(from: .now, by: 60)) { context in
                        Text(streakDays > 0
                             ? "Check in within \(Self.timeLeft(from: context.date)) or it resets."
                             : "One check-in today starts the count.")
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    }
                }

                Spacer(minLength: 0)

                Text("Check in")
                    .font(.system(size: 13, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(AIscendTheme.Colors.accentPrimary))
            }
            .padding(AIscendTheme.Spacing.medium)
            .background(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [AIscendTheme.Colors.accentAmber.opacity(0.16), Color.white.opacity(0.04)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(AIscendTheme.Colors.accentAmber.opacity(0.4), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("dashboard-streak-reminder")
        .accessibilityHint("Opens today's check-in")
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
                flickers = true
            }
        }
    }

    private static func timeLeft(from date: Date) -> String {
        let calendar = Calendar.current
        let midnight = calendar.startOfDay(for: date).addingTimeInterval(24 * 60 * 60)
        let minutes = max(Int(midnight.timeIntervalSince(date) / 60), 1)
        let hours = minutes / 60
        return hours > 0 ? "\(hours)h \(minutes % 60)m" : "\(minutes)m"
    }
}

private struct WeeklyRecapPresentation: Identifiable {
    let recap: WeeklyRecap
    var id: String { recap.weekKey }
}

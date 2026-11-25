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
    @ObservedObject private var premiumWelcomeStore = PremiumWelcomeStore.shared
    @ObservedObject private var cendi = CendiCompanionStore.shared
    @State private var cendiEvent: CendiEvent?
    /// Recorded full-routine days this week; nil until read, so no claim is made early.
    @State private var cendiFullDaysThisWeek: Int?
    @State private var cendiTapReply: String?
    @State private var cendiTapCount = 0
    @State private var cendiTapReplyTask: Task<Void, Never>?
    @ObservedObject private var cendiCheckIns = CendiCheckInStore.shared
    @AppStorage(CendiChatter.enabledKey) private var cendiChatterEnabled = true
    /// Today's plan as Routine last saved it; nil until Routine builds today's plan.
    @State private var todayPlan: WidgetTodayPlanSnapshot?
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

    /// Onboarding name first, then the auth name; nil when neither reads like a real name.
    private var firstName: String? {
        GreetingName.resolve(model.profile.name, session.user?.displayName)
    }

    private var avatarInitials: String {
        firstName.map { String($0.prefix(1)) } ?? ""
    }

    private var liveTrendModel: DashboardScanTrendModel? {
        if case .loaded(let model) = dashboardTrendPhase {
            return model
        }

        return nil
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
                            // Home = Cendi's one next step, then at most one time-bound card.
                            // Streak lives in the header chip; widgets, sprints and Health live in More.
                            cendiTodayCard
                            if recapAvailable {
                                WeeklyRecapHomeCard(onOpen: openWeeklyRecap)
                                    .transition(.opacity.combined(with: .move(edge: .top)))
                            } else if isPremium && premiumWelcomeStore.isChecklistVisible {
                                PremiumChecklistCard(store: premiumWelcomeStore, onOpen: onOpenPremiumPillar)
                                    .transition(.opacity)
                            } else if cendiChatterEnabled, cendiCheckIns.todayRecord() == nil {
                                CendiCheckInCard(store: cendiCheckIns)
                            }

                            ChartSection(
                                snapshot: snapshot,
                                trendPhase: dashboardTrendPhase,
                                onOpenScan: onOpenScan,
                                onOpenProgress: onOpenProgress
                            )

                            dailyPhotoCard
                            if isPremium { glowUpPlanRow }
                            quickActionsSection
                            // Upgrades stay findable but never sit between the user and their shortcuts.
                            if isPremium {
                                PremiumPlanUpgradeCard()
                            } else {
                                premiumUpgradeCard
                            }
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
                Text(firstName == nil ? Date.now.formatted(.dateTime.weekday(.wide).day().month(.wide)) : "\(model.greeting),")
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)

                Text(firstName ?? model.greeting)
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
    /// The one thing to do next, said by Cendi, with one button.
    private var cendiTodayCard: some View {
        let line = cendiHomeLine
        let next = homeNextAction
        let plan = todayPlan

        return VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(alignment: .center, spacing: 10) {
                CendiView(
                    mood: line.mood,
                    size: 96,
                    outfit: plan?.nextOutfit.flatMap(AIscendMascot.Outfit.init(rawValue:)) ?? .none,
                    event: cendiEvent,
                    onTap: replyToCendiTap
                )
                if cendiChatterEnabled {
                    CendiBubble(text: cendiTapReply ?? line.text)
                        .accessibilityLabel("Cendi: \(cendiTapReply ?? line.text)")
                } else {
                    Text(line.text)
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if let plan, plan.totalCount > 0 {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("TODAY'S PLAN")
                            .font(.system(size: 12, weight: .heavy, design: .rounded))
                            .tracking(1.4)
                            .foregroundStyle(AIscendTheme.Colors.accentGlow)
                        Spacer(minLength: 8)
                        Text(plan.doneCount == plan.totalCount ? "All done" : "\(plan.totalCount - plan.doneCount) to go")
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textSecondary)
                            .lineLimit(1)
                    }
                    RoutineGlowProgressBar(progress: Double(plan.doneCount) / Double(plan.totalCount))
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(plan.doneCount) of \(plan.totalCount) steps done today")
            }

            heroStats(plan: plan)

            Button {
                GrowthAnalytics.log(.homeCardStarted, ["card": next.analyticsName])
                AIscendHaptics.softImpact()
                next.action()
            } label: {
                AIscendButtonLabel(title: next.title, leadingSymbol: next.symbol)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
            .accessibilityIdentifier("home-next-action")
        }
        .padding(AIscendTheme.Spacing.large)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(elevatedCardBackground(cornerRadius: 32))
        .animation(.easeOut(duration: 0.2), value: cendiTapReply)
        .onAppear {
            greetFromCendi()
            todayPlan = Self.readTodayPlan()
        }
        .onDisappear { cendiTapReplyTask?.cancel() }
        .onReceive(NotificationCenter.default.publisher(for: .aiscendRoutineStateChanged)) { _ in
            refreshCendiWeek()
            todayPlan = Self.readTodayPlan()
        }
        .accessibilityIdentifier("home-mascot-coach")
    }

    /// Today's plan as the Routine tab last wrote it, so Home and Routine count the same steps.
    /// Nil until Routine has built today's plan.
    private static func readTodayPlan() -> WidgetTodayPlanSnapshot? {
        let today = AIscendWidgetStore.readSnapshot().today
        return today?.dateKey == AIscendWidgetDateKey.today() ? today : nil
    }

    /// Today at a glance: real numbers only, whole numbers, one line each.
    private func heroStats(plan: WidgetTodayPlanSnapshot?) -> some View {
        HStack(spacing: 8) {
            if let plan, plan.totalCount > 0 {
                heroStat(value: "\(plan.doneCount)/\(plan.totalCount)", label: "Steps", symbol: "checkmark.circle.fill")
            }
            if let score = liveTrendModel?.latestScore {
                heroStat(value: "\(Int(score.rounded()))", label: "Latest scan", symbol: "viewfinder")
            }
            if let full = cendiFullDaysThisWeek, full > 0 {
                heroStat(value: "\(full)", label: full == 1 ? "Full day" : "Full days", symbol: "calendar")
            }
        }
    }

    private func heroStat(value: String, label: String, symbol: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 5) {
                Image(systemName: symbol)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                Text(value)
                    .font(.system(size: 20, weight: .black, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
            }
            Text(label)
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.06)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(AIscendTheme.Colors.accentGlow.opacity(0.16), lineWidth: 1))
        .accessibilityElement(children: .combine)
    }

    private struct HomeNextAction {
        let title: String
        let symbol: String
        let analyticsName: String
        let action: () -> Void
    }

    /// Scan first, then today's plan, then the daily photo, then progress.
    private var homeNextAction: HomeNextAction {
        if case .empty = dashboardTrendPhase {
            return HomeNextAction(title: "Take my face scan", symbol: "viewfinder", analyticsName: "home_next_scan", action: onOpenScan)
        }
        guard let plan = todayPlan else {
            return HomeNextAction(title: "Open today's plan", symbol: "play.fill", analyticsName: "home_next_plan", action: onOpenRoutine)
        }
        if plan.doneCount < plan.totalCount {
            return HomeNextAction(
                title: plan.doneCount == 0 ? "Start today's plan" : "Continue today's plan",
                symbol: "play.fill",
                analyticsName: "home_next_plan",
                action: onOpenRoutine
            )
        }
        if dailyPhotoStore.todayEntry == nil {
            return HomeNextAction(title: "Snap today's photo", symbol: "camera.fill", analyticsName: "home_next_photo", action: onCaptureDailyPhoto)
        }
        return HomeNextAction(title: "See my progress", symbol: "chart.line.uptrend.xyaxis", analyticsName: "home_next_progress", action: onOpenProgress)
    }

    private var cendiHomeLine: CendiLine {
        let plan = todayPlan
        return CendiDialogue.homeLine(
            memory: cendi.memory,
            context: .init(
                firstName: firstName ?? "",
                totalSteps: plan?.totalCount ?? 0,
                remainingSteps: plan.map { $0.totalCount - $0.doneCount } ?? 0,
                currentStreak: dashboardStreakSnapshot.currentStreak,
                checkedInToday: dailyCheckInStore.hasCheckedInToday,
                nextStepTitle: plan?.nextTitle,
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
                            Text("\(Int(trend.latestScore.rounded())) now → \(Int(trend.predictedScore.rounded())) projected")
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

            // Scan and AI coach are already the Scan and Chat tabs, so no tiles repeat them.
            // Every tool is one tap away; the old "More tools" menu hid two of them.
            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(), spacing: AIscendTheme.Spacing.small), count: 2),
                spacing: AIscendTheme.Spacing.small
            ) {
                QuickActionTile(title: "Hydration", subtitle: "Log a drink", symbol: "drop.fill", tint: AIscendTheme.Colors.accentCyan, action: onOpenHydration)
                QuickActionTile(title: "Skin labs", subtitle: "Read your skin", symbol: "face.smiling.inverse", tint: AIscendTheme.Colors.accentMint, action: onOpenSkinLabs)
                QuickActionTile(title: "Mog battle", subtitle: "Face off a friend", symbol: "person.2.fill", tint: AIscendTheme.Colors.accentAmber, action: onOpenMogBattle)
                QuickActionTile(title: "Style", subtitle: "Colours & outfits", symbol: "tshirt.fill", tint: Color(hex: "F27EA9"), action: onOpenStyle)
            }

            QuickActionTile(
                title: "Celebrity lookalike",
                subtitle: "Find your famous twin",
                symbol: "star.circle.fill",
                tint: AIscendTheme.Colors.accentGlow,
                isWide: true,
                action: onOpenLookalike
            )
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

    var body: some View {
        GeometryReader { proxy in
            let clamped = min(max(progress, 0), 1)
            let fillWidth = clamped == 0 ? 0 : max(proxy.size.height, proxy.size.width * clamped)

            ZStack(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(Color.white.opacity(0.09))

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
                    .shadow(color: AIscendTheme.Colors.accentSoft.opacity(0.85), radius: 8)
            }
        }
        .frame(height: 10)
        .animation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.85), value: progress)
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
    let subtitle: String
    let symbol: String
    let tint: Color
    var isWide = false
    let action: () -> Void

    private let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)

    var body: some View {
        Button {
            AIscendHaptics.softImpact()
            action()
        } label: {
            Group {
                if isWide {
                    HStack(spacing: AIscendTheme.Spacing.small) {
                        icon
                        labels
                        Spacer(minLength: 0)
                        arrow
                    }
                    .frame(minHeight: 64)
                } else {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(alignment: .top) {
                            icon
                            Spacer(minLength: 0)
                            arrow
                        }
                        Spacer(minLength: AIscendTheme.Spacing.small)
                        labels
                    }
                    .frame(minHeight: 90)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, isWide ? 0 : 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(background)
            .contentShape(shape)
        }
        .buttonStyle(PressableScaleButtonStyle(pressedScale: 0.95))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityHint(subtitle)
        .accessibilityAddTraits(.isButton)
    }

    private var icon: some View {
        Image(systemName: symbol)
            .font(.system(size: 18, weight: .bold))
            .foregroundStyle(tint)
            .frame(width: 42, height: 42)
            .background(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(tint.opacity(0.16))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .stroke(tint.opacity(0.4), lineWidth: 1)
            )
            .shadow(color: tint.opacity(0.4), radius: 10)
    }

    private var labels: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
            Text(subtitle)
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var arrow: some View {
        Image(systemName: "arrow.up.right")
            .font(.system(size: 12, weight: .heavy))
            .foregroundStyle(tint.opacity(0.9))
            .frame(width: 26, height: 26)
            .background(Circle().fill(Color.white.opacity(0.06)))
    }

    private var background: some View {
        shape
            .fill(
                LinearGradient(
                    colors: [Color(hex: "241C3D"), Color(hex: "150F24")],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .overlay(
                // A soft wash of the tool's colour from the icon corner.
                shape.fill(
                    RadialGradient(
                        colors: [tint.opacity(0.22), .clear],
                        center: isWide ? .leading : .topLeading,
                        startRadius: 0,
                        endRadius: isWide ? 180 : 150
                    )
                )
            )
            .overlay(
                shape.stroke(
                    LinearGradient(
                        colors: [tint.opacity(0.35), Color.white.opacity(0.04)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
            )
            .shadow(color: Color.black.opacity(0.45), radius: 14, x: 0, y: 10)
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

private struct WeeklyRecapPresentation: Identifiable {
    let recap: WeeklyRecap
    var id: String { recap.weekKey }
}

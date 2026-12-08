//
//  AppShellView.swift
//  AIscend
//
//  Created by Codex on 4/7/26.
//

import Foundation
import PhotosUI
import SwiftUI

struct AppShellView: View {
    @Bindable var model: AppModel
    @Bindable var session: AuthSessionStore

    var body: some View {
        MainTabContainer(model: model, session: session)
    }
}

private enum RoutineSectionDestination: String, CaseIterable, Identifiable {
    case today
    case plan
    case progress

    var id: String { rawValue }

    var title: String {
        switch self {
        case .today: "Today"
        case .plan: "Plan"
        case .progress: "Tracking"
        }
    }
}

private enum RoutinePlanDetail: String, Identifiable {
    case daily
    case skinCare
    case weekly

    var id: String { rawValue }
}

private enum RoutineQuickLogDestination: String, Identifiable {
    case hydration
    case electrolytes

    var id: String { rawValue }
}


struct RoutineCleanSlateView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Bindable var model: AppModel
    @ObservedObject var dailyCheckInStore: DailyCheckInStore
    @ObservedObject var hydrationStore: HydrationTrackingStore
    @ObservedObject var electrolyteStore: ElectrolyteTrackingStore
    @ObservedObject var badgeManager: BadgeManager
    @ObservedObject var gamificationStore: GamificationStore
    @ObservedObject var routineIntelligenceStore: RoutineIntelligenceStore
    @ObservedObject var notificationManager: NotificationManager
    @ObservedObject var growthJourneyCoordinator: GrowthJourneyCoordinator
    @ObservedObject private var healthData = HealthDataManager.shared
    let growthSystemService: GrowthSystemService
    let authenticatedUserID: String?
    let isPremium: Bool
    @Binding var isProtocolTrackerPresented: Bool
    @Binding var pendingSkinCareSession: SkinCareSessionPeriod?
    let onOpenCheckIn: () -> Void
    let onOpenConsistency: () -> Void
    let onOpenHydrationChat: (String) -> Void
    let onOpenGlowUpRoutine: () -> Void
    let onOpenScan: () -> Void
    let hydrationNavigationRequest: Int
    let onRequestPremiumFeature: (AIScendPremiumFeature, String) -> Void
    let onRefine: () -> Void
    @Binding var showsScheduleReveal: Bool
    @Binding var pendingSkinCarePlanOpen: Bool
    var onBuildSkinCareRoutine: () -> Void = {}
    var onRetakeScheduleQuiz: () -> Void = {}
    var onStartSkinScan: () -> Void = {}
    @ObservedObject var glowPlanStore: GlowPlanStore
    var onOpenGlowPlan: () -> Void = {}
    var onUnlockGlowPlan: () -> Void = {}
    var onOpenLearn: () -> Void = {}

    @State private var showingGlowPlanIntake = false
    @State private var selectedTab: RoutineSectionDestination = .today
    @State private var showingScheduleSettings = false
    @State private var selectedDailySectionID: String?
    @State private var selectedWeeklySectionID: String?
    @State private var showingJawTraining = false
    @State private var focusShieldConfig: FocusShieldConfig?
    @State private var showingRoutineAnalytics = false
    @State private var routineConfettiEvent: RoutineCompletionConfettiEvent?
    @State private var selectedPlanDetail: RoutinePlanDetail?
    @State private var quickLogDestination: RoutineQuickLogDestination?
    @StateObject private var jawTrainingStore = JawTrainingStore()
    @StateObject private var scanRoutineTaskStore = ScanGeneratedRoutineTaskStore()
    @StateObject private var todayRoutineStore = TodayRoutineStore()
    @StateObject private var routineLongTermStore = RoutineLongTermStore()
    @StateObject private var presentationModel = RoutinePresentationModel()
    @State private var longTermScanArchive: [PersistedScanRecord] = []
    private let longTermScanRepository = ScanResultsRepository()
    @State private var showingElectrolytesFromHydration = false
    @State private var activeSkinCareSession: SkinCareSessionPeriod?
    @State private var showingReminders = false
    @StateObject private var reminderStore = RoutineReminderStore()
    @AppStorage("aiscend.skinCare.completedStepIDs") private var completedSkinCareStepIDsData = ""
    @AppStorage("aiscend.weeklyRoutine.completedStepIDs") private var completedWeeklyRoutineStepIDsData = ""
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var todayPlanStore = TodayPlanStore()
    @State private var guidedSession: TodayGuidedSession?
    @State private var feedbackItem: TodayStep?
    @State private var showingPlanSettings = false
    @State private var showingWeeklyPlanReview = false
    @State private var todayCendiEvent: CendiEvent?
    @State private var hasLoadedScanArchive = false
    /// Bumped at midnight and on returning to the app so "today" is re-read.
    @State private var dayRolloverToken = 0
    @ObservedObject private var careStore = CareRoutineStore.shared
    @ObservedObject private var facialTrainingStore = FacialTrainingStore.shared
    @StateObject private var knowledgeStore = KnowledgeTaskStore()
    @ObservedObject private var wakeUpStore = WakeUpStore.shared
    @State private var activeCareLaunch: CareSessionLaunch?
    @State private var facialSessionRoutine: FacialRoutine?
    @State private var showingWakeUpSession = false
    @State private var showingLearning = false
    @State private var showingActivities = false
    @State private var skinCareGuidePeriod: SkinCareSessionPeriod?
    var onAskCoach: (String) -> Void = { _ in }
    /// Saved progress photos, nil while unknown. Feeds the progress overview only.
    var progressPhotoCount: Int?
    var onOpenProgressPhotos: () -> Void = {}
    var onCaptureProgressPhoto: () -> Void = {}
    @ObservedObject var supplementStore: SupplementStore
    @ObservedObject var dailyPhotoStore: DailyPhotoStore
    var onOpenSleep: () -> Void = {}
    var onOpenSupplements: () -> Void = {}
    @StateObject private var sleepStore = SleepLogStore()
    @AppStorage(TrackerLayout.storageKey) private var trackerLayoutStored = ""
    @AppStorage(RestartGently.completedDayKey) private var restartGentlyDay = ""
    @State private var showingTrackerLayout = false
    @State private var showingRestartGently = false
    @State private var celebratingMilestone: TrackingMilestone?
    @State private var trackingDetail: TrackingDetail?
    @StateObject private var loopStore = SixtyDayLoopStore()
    @StateObject private var weeklyCheckIn = WeeklyCheckInStore()
    @StateObject private var myRoutine = MyRoutineStore()
    @State private var loopPathActive = false
    /// Done + skipped count when the current leg of the path opened.
    @State private var loopLegMark = 0
    @State private var showingLoopPhoto = false
    @State private var showingLoopDone = false
    @State private var showingLoopRundown = false
    @State private var showingMyPlan = false
    @State private var showingFacialTraining = false
    @AppStorage("aiscend.loop60.shortPathDay") private var loopShortPathDay = ""

    private var hydrationDrinkSummary: HydrationDaySummary {
        hydrationStore.todayHydrationSummary
    }

    private var hydrationElectrolyteSummary: ElectrolyteDailySummary {
        hydrationStore.todayElectrolyteSummary
    }

    private var hydrationWaterSummary: WaterDailySummary {
        hydrationStore.waterSummary()
    }

    private var hydrationCompletionCount: Int {
        [
            hydrationWaterSummary.hydrationState == .optimal || hydrationWaterSummary.hydrationState == .high,
            hydrationElectrolyteSummary.balanceState == .balanced
        ]
        .filter { $0 }
        .count
    }

    private var hydrationHeroTitle: String {
        if hydrationWaterSummary.totalWaterMl == 0 {
            return "Hydration ready"
        }

        return "\(HydrationTrackingEngine.formatWater(hydrationWaterSummary.totalWaterMl)) logged"
    }

    private var hydrationHeroDetail: String {
        hydrationStore.combinedInsight()
    }

    private var hydrationBalanceMetricDetail: String {
        hydrationElectrolyteSummary.balanceState == .unknown
            ? "Log electrolytes to score"
            : "\(hydrationCompletionCount)/2 signals aligned"
    }

    private var routineSectionsForAnalytics: [RoutineSection] {
        // Non-skincare scan actions now live in the glow-up plan, which tracks its own completion.
        let generatedSections = ScanRoutineTaskCategory.allCases.filter(\.isSkincare).compactMap { category -> RoutineSection? in
            let tasks = scanRoutineTaskStore.tasks
                .filter { $0.category == category }
                .sorted { lhs, rhs in
                    if lhs.frequency.rawValue != rhs.frequency.rawValue {
                        return lhs.frequency.rawValue < rhs.frequency.rawValue
                    }

                    return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
                }
                .map(\.routineStep)

            guard !tasks.isEmpty else {
                return nil
            }

            return RoutineSection(
                id: "scan-generated-\(category.rawValue)",
                title: category.title,
                subtitle: "Generated from scan",
                accent: category.accent,
                steps: tasks
            )
        }

        return model.dailyRoutineSections + generatedSections
    }

    private var routineAnalyticsSnapshot: RoutineAnalyticsSnapshot {
        RoutineAnalyticsEngine.makeSnapshot(
            records: routineIntelligenceStore.completionRecords,
            routineSections: routineSectionsForAnalytics,
            streakSnapshot: dailyCheckInStore.snapshot
        )
    }

    private var activeRoutineGoals: [RoutineGoal] {
        RoutineGoal.goals(from: model.analysisGoals)
    }

    private var personalisationInsights: [RoutinePersonalisationInsight] {
        RoutinePersonalisationEngine.generateInsights(
            analytics: routineAnalyticsSnapshot,
            records: routineIntelligenceStore.completionRecords,
            activeGoals: activeRoutineGoals
        )
    }

    private var routineSuggestions: [RoutineSuggestion] {
        let suggestions = RoutinePersonalisationEngine.generateSuggestions(
            analytics: routineAnalyticsSnapshot,
            records: routineIntelligenceStore.completionRecords,
            activeGoals: activeRoutineGoals,
            dismissedSuggestionIDs: routineIntelligenceStore.dismissedSuggestionIDs,
            notificationAuthorization: notificationManager.authorizationState
        )
        let allowsRoutineReminder = AdaptiveNotificationService().shouldSchedule(
            category: AIScendNotificationCategory.routineReminder.rawValue,
            events: notificationManager.effectivenessEvents
        )
        return suggestions.filter {
            allowsRoutineReminder || ($0.type != .addReminder && $0.type != .enableNotifications)
        }
    }

    private var goalAdaptedDailySections: [RoutineSection] {
        model.dailyRoutineSections
            .enumerated()
            .map { index, section in
                (index: index, section: section, score: goalAdaptationScore(for: section))
            }
            .sorted { lhs, rhs in
                if lhs.score != rhs.score {
                    return lhs.score > rhs.score
                }

                return lhs.index < rhs.index
            }
            .map(\.section)
    }

    private var availableDailyRoutineSections: [RoutineSection] {
        isPremium ? goalAdaptedDailySections : Array(goalAdaptedDailySections.prefix(1))
    }

    private var dailyDisplaySections: [RoutineDisplaySection] {
        // Scan-derived grooming and style actions are scheduled by the glow-up plan instead.
        availableDailyRoutineSections.map(routineDisplaySection)
    }

    private var selectedDailyDisplaySection: RoutineDisplaySection? {
        selectedDisplaySection(in: dailyDisplaySections, selectedID: selectedDailySectionID)
    }

    private var weeklyDisplaySections: [RoutineDisplaySection] {
        [weeklyReviewDisplaySection]
    }

    private var weeklyNavigationItems: [RoutineSectionJumpItem] {
        var items = weeklyDisplaySections.map(RoutineSectionJumpItem.init(section:))
        if routineAnalyticsSnapshot.hasEnoughData {
            items.append(
                RoutineSectionJumpItem(
                    id: "weekly-analytics",
                    title: "Analytics",
                    symbol: "chart.xyaxis.line",
                    accent: .sky,
                    completedCount: routineAnalyticsSnapshot.weeklySummary.fullRoutineCompletionDays,
                    totalCount: 7
                )
            )
        }
        items.append(
            RoutineSectionJumpItem(
                id: "weekly-actions",
                title: "Actions",
                symbol: "slider.horizontal.3",
                accent: .dawn,
                completedCount: dailyCheckInStore.hasCheckedInToday ? 1 : 0,
                totalCount: 2
            )
        )
        return items
    }

    private var selectedWeeklyDisplaySection: RoutineDisplaySection? {
        selectedDisplaySection(in: weeklyDisplaySections, selectedID: selectedWeeklySectionID)
    }

    var body: some View {
        ZStack {
            AIscendBackdrop()
            DashboardAmbientLayer()
            todayPlanPresentationHost
            loopPresentationHost

            ScrollView(showsIndicators: false) {
                // Concept E: one 60-day loop, no Today/Plan/Tracking switch. Tracking lives in My plan.
                LazyVStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    loopHomeContent
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
            }
            .aiscendPausesAnimationsWhileScrolling()
            .contentMargins(.top, AIscendTheme.Spacing.large, for: .scrollContent)
            .safeAreaPadding(.top, AIscendTheme.Spacing.medium)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                Color.clear
                    .frame(
                        height: AIscendTheme.Layout.floatingTabBarClearance
                            + AIscendTheme.Spacing.large
                    )
            }

            // Outside the ScrollView: its safeAreaPadding starts it below the clock.
            AIscendStatusBarScrim()

            if let routineConfettiEvent {
                RoutineCompletionConfettiOverlay(
                    event: routineConfettiEvent,
                    reduceMotion: reduceMotion
                )
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
                .zIndex(3)
            }

            if let popup = activeGamificationPopup {
                RewardUnlockedOverlay(
                    config: popup.rewardConfig,
                    onPrimary: { dismissGamificationPopup(popup) },
                    onSecondary: popup.secondaryCTATitle != nil
                        ? {
                            dismissGamificationPopup(popup)
                            selectedPlanDetail = .daily
                        }
                        : nil,
                    onDismissBackdrop: { dismissGamificationPopup(popup) }
                )
                .transition(.opacity)
                .zIndex(4)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(isPresented: $showingMyPlan) { loopMyPlanPage }
        // Training is finished but not launched yet; both entry points show a
        // "coming soon" screen with a live preview of the posture demo.
        .sheet(isPresented: $showingJawTraining) {
            ComingSoonFeatureView(
                title: "Jaw Training",
                detail: "Guided jaw, neck and tongue-posture sessions with streaks and progress tracking.",
                symbol: "waveform.path.ecg",
                highlights: [
                    "Daily 5–10 minute guided sessions",
                    "Tongue posture (mewing) coaching",
                    "Streaks that feed your routine score"
                ],
                preview: AnyView(MewingTongueAnimationView()),
                onClose: { showingJawTraining = false }
            )
        }
        .fullScreenCover(item: $focusShieldConfig) { config in
            FocusShieldSessionView(config: config) { completed in
                if completed, let routineTaskID = config.routineTaskID {
                    completeTodayTask(byID: routineTaskID)
                }
                focusShieldConfig = nil
            }
        }
        .sheet(isPresented: $showingGlowPlanIntake) {
            GlowPlanIntakeView(initial: glowPlanStore.preferences) { preferences in
                glowPlanStore.savePreferences(preferences)
                showingGlowPlanIntake = false
            } onCancel: {
                showingGlowPlanIntake = false
            }
        }
        .sheet(isPresented: $showingRoutineAnalytics) {
            RoutineWeeklySummaryView(snapshot: routineAnalyticsSnapshot) {
                RoutineTodayAnalytics.track(
                    .weeklyReviewCompleted,
                    routine: resolvedTodayRoutine,
                    extra: [
                        "week_number": routineMaturitySnapshot.weeklyReview.weekNumber,
                        "routine_adherence": routineMaturitySnapshot.weeklyReview.adherence,
                        "meaningful_actions": routineMaturitySnapshot.weeklyReview.meaningfulActions,
                        "scan_due": routineMaturitySnapshot.weeklyReview.scanIsDue
                    ]
                )
                showingRoutineAnalytics = false
            }
        }
        .sheet(item: $selectedPlanDetail) { detail in
            routinePlanDetail(detail)
        }
        .sheet(item: $quickLogDestination, onDismiss: { showingElectrolytesFromHydration = false }) { destination in
            routineQuickLog(destination)
        }
        .sheet(isPresented: $showingScheduleSettings) {
            RoutineScheduleSettingsSheet(
                lifestyle: model.profile.lifestyle,
                onSave: applyRoutineSchedule,
                onRetakeQuiz: onRetakeScheduleQuiz
            )
        }
        .sheet(isPresented: $showingReminders) {
            RoutineRemindersSheet(
                preferences: $reminderStore.preferences,
                authorizationState: notificationManager.authorizationState,
                onRequestPermission: requestReminderPermission
            )
        }
        .fullScreenCover(item: $activeSkinCareSession, onDismiss: loopLegClosed) { period in
            let section = skinCareSessionSection(for: period)
            SkinCareSessionView(
                period: period,
                steps: section.steps.map { step in
                    SkinCareSessionStep(
                        id: step.id,
                        title: step.title,
                        detail: step.detail,
                        symbol: step.symbol,
                        timeLabel: step.timeLabel,
                        isComplete: step.isComplete,
                        guide: step.guide
                    )
                },
                brief: section.steps.contains(where: \.isGenerated) ? nil : skinCareRoutinePlan(for: period).brief,
                isPersonalised: skinCareSessionIsPersonalised(period),
                onToggleStep: { sessionStep in
                    let current = skinCareSessionSection(for: period)
                    guard let step = current.steps.first(where: { $0.id == sessionStep.id }) else { return }
                    toggleSkinCareStep(step, section: current)
                },
                onPersonalise: {
                    activeSkinCareSession = nil
                    if isPremium {
                        // The routine personalises from the face scan.
                        onOpenScan()
                    } else {
                        onRequestPremiumFeature(.routineSkinCare, "routine-skincare-session")
                    }
                },
                isPremium: isPremium,
                onUnlockWidgets: {
                    activeSkinCareSession = nil
                    onRequestPremiumFeature(.glowUpProgress, "routine-widget-picker")
                },
                eveningNightPlan: skinCareSessionSection(for: .evening).steps.contains(where: \.isGenerated)
                    ? nil : skinCareRoutinePlan(for: .evening).brief.nightPlan,
                userID: authenticatedUserID,
                notificationManager: notificationManager,
                onClose: { activeSkinCareSession = nil }
            )
        }
        .task(id: reminderPlan) {
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            await notificationManager.rescheduleRoutineReminders(reminderPlan)
        }
        .onAppear(perform: openPendingSkinCareSession)
        .onChange(of: pendingSkinCareSession) { _, _ in
            openPendingSkinCareSession()
        }
        .onAppear(perform: openSkinCarePlanIfRequested)
        .onChange(of: pendingSkinCarePlanOpen) { _, _ in
            openSkinCarePlanIfRequested()
        }
        .onChange(of: showsScheduleReveal) { _, isRevealing in
            // The reveal follows a fresh scan; its tasks are generated server-side
            // after the scan saves, so pull them in now instead of on next launch.
            guard isRevealing else { return }
            Task {
                await scanRoutineTaskStore.load(userId: authenticatedUserID)
                refreshLongTermSummary()
            }
        }
        .task(id: authenticatedUserID) {
            // Nil only while sign-out or deletion tears the shell down; skip the reload.
            guard authenticatedUserID != nil else { return }
            todayRoutineStore.applyAuthenticatedUserID(authenticatedUserID)
            todayPlanStore.applyAuthenticatedUserID(authenticatedUserID)
            careStore.applyAuthenticatedUserID(authenticatedUserID)
            facialTrainingStore.applyAuthenticatedUserID(authenticatedUserID)
            knowledgeStore.applyAuthenticatedUserID(authenticatedUserID)
            routineLongTermStore.applyAuthenticatedUserID(authenticatedUserID)
            loopStore.applyAuthenticatedUserID(authenticatedUserID)
            weeklyCheckIn.notifier = notificationManager
            MotionReminders.shared.notifier = notificationManager
            weeklyCheckIn.applyAuthenticatedUserID(authenticatedUserID)
            myRoutine.applyAuthenticatedUserID(authenticatedUserID)
            refreshLongTermSummary()
            gamificationStore.refreshForCurrentDate(streakSnapshot: dailyCheckInStore.snapshot)

            async let generatedRoutineLoad: Void = scanRoutineTaskStore.load(userId: authenticatedUserID)
            async let cachedArchiveLoad = longTermScanRepository.loadCachedPersistedArchive()
            async let notificationLoad: Void = notificationManager.refreshAuthorizationStatus()
            let (_, cachedArchive, _) = await (
                generatedRoutineLoad,
                cachedArchiveLoad,
                notificationLoad
            )
            longTermScanArchive = cachedArchive
            hasLoadedScanArchive = true
            loopStore.claimAnchorIfNeeded(latestScanDate: loopLatestScanDate)
            refreshLongTermSummary()
            await scanRoutineTaskStore.loadGenericSkinCareCompletion()
            reconcileGenericSkinCareCompletion()
            await notificationManager.updateSleepAccountability(
                for: model.profile.lifestyle,
                requestsPermission: false
            )
        }
        .onAppear {
            gamificationStore.refreshForCurrentDate(streakSnapshot: dailyCheckInStore.snapshot)
            openHydrationTrackerIfRequested(hydrationNavigationRequest)
        }
        .onChange(of: hydrationNavigationRequest) { _, newValue in
            openHydrationTrackerIfRequested(newValue)
        }
        // Widgets and Cendi's reminders read the same plan the Today tab shows.
        .onChange(of: todayPlanSummary, initial: true) { _, summary in
            WidgetBridge.shared.updateToday(summary)
        }
        .onAppear(perform: startPendingNextStep)
        .task(id: "\(todayDateKey)|\(hasLoadedScanArchive)") { applyLoopShortPathIfNeeded() }
        .onReceive(NotificationCenter.default.publisher(for: .aiscendStartNextStepRequested)) { _ in
            startPendingNextStep()
        }
        .onChange(of: selectedTab) { _, destination in
            RoutineTodayAnalytics.track(
                .routineSectionSelected,
                routine: resolvedTodayRoutine,
                extra: ["destination": destination.rawValue]
            )
        }
        // A new local day starts a fresh plan without needing a relaunch.
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in
            dayRolloverToken &+= 1
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            dayRolloverToken &+= 1
        }
    }

    @ViewBuilder
    private var routineScheduleSection: some View {
        if showsScheduleReveal {
            RoutineScheduleRevealCard(
                lifestyle: model.profile.lifestyle,
                onBuildSkinCare: {
                    AnalyticsManager.logRaw("skincare_builder_opened_from_routine", parameters: [
                        "source_screen": "routine_schedule_reveal"
                    ])
                    showsScheduleReveal = false
                    onBuildSkinCareRoutine()
                },
                onDismiss: {
                    withAnimation(AIscendTheme.Motion.reveal) { showsScheduleReveal = false }
                }
            )
            .transition(.opacity.combined(with: .move(edge: .top)))
        }
    }

    // MARK: Today home

    /// Cendi's hero, the day's steps in up to three parts of the day, and one "More"
    /// menu for everything else (water, short version, guides, settings, review).
    @ViewBuilder
    private var todayHomeContent: some View {
        let summary = todayPlanSummary

        TodayPlanSyncNotice(issue: todayPlanSyncIssue, onRetry: retryTodayPlanSaving)

        TodayCendiHero(
            summary: summary,
            hasScan: !hasLoadedScanArchive || !longTermScanArchive.isEmpty || glowPlanStore.scanStatus != .none,
            isWeeklyReviewDue: routineMaturitySnapshot.weeklyReview.isDue,
            cendiEvent: todayCendiEvent,
            onStart: { startGuidedRoutine(at: nil) },
            onSetUp: { showingPlanSettings = true },
            onStartScan: onOpenScan,
            onOpenWeeklyReview: openWeeklyPlanReview
        )

        if summary.totalCount > 0 {
            TodayStepsList(summary: summary, actions: todayPlanActions)
        }

        todayMoreMenu(summary)

        routineScheduleSection
    }

    private func todayMoreMenu(_ summary: TodayPlanSummary) -> some View {
        Menu {
            Section {
                Button("Add \(HydrationTrackingEngine.formatWater(waterGlassMl)) of water", systemImage: "drop.fill", action: addWaterGlass)
                Button(
                    "Water: \(HydrationTrackingEngine.formatWater(hydrationWaterSummary.totalWaterMl)) of \(HydrationTrackingEngine.formatWater(hydrationWaterSummary.targetWaterMl))",
                    systemImage: "waterbottle"
                ) { openQuickLog(.hydration) }
            }
            Section {
                if summary.isShortVersion || (summary.items.contains(where: \.survivesShortVersion)
                    && summary.items.contains(where: { $0.isOpen && !$0.survivesShortVersion })) {
                    Button(
                        summary.isShortVersion ? "Back to the full routine" : "Short on time? Essentials only",
                        systemImage: "bolt.heart.fill",
                        action: toggleShortVersion
                    )
                }
                if routineMaturitySnapshot.weeklyReview.isDue {
                    Button("This week's review", systemImage: "calendar", action: openWeeklyPlanReview)
                }
                if model.profile.lifestyle.sleepAccountability?.needsNudge == true {
                    Button("Fix my sleep schedule", systemImage: "moon.zzz.fill") { showingScheduleSettings = true }
                }
            }
            // Setup and learning live on Plan; one shortcut there instead of copies here.
            Section {
                Button("Edit plan, guides and activities", systemImage: "slider.horizontal.3") {
                    withAnimation(AIscendTheme.Motion.soft) { selectedTab = .plan }
                }
            }
        } label: {
            HStack(spacing: AIscendTheme.Spacing.small) {
                Image(systemName: "ellipsis.circle")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                Text("More for today")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                Spacer(minLength: 0)
                Text("Water, Essentials only")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .padding(.horizontal, AIscendTheme.Spacing.medium)
            .frame(minHeight: 50)
            .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous).stroke(Color.white.opacity(0.055), lineWidth: 1))
            .contentShape(Rectangle())
        }
        .accessibilityLabel("More for today")
        .accessibilityHint("Log water, switch to Essentials only, or go to your plan")
        .accessibilityIdentifier("today-more-menu")
    }

    private var suggestedSkinCarePeriod: SkinCareSessionPeriod? {
        switch RoutineTaskTimeWindow.current(at: .now) {
        case .morning: .morning
        case .evening: .evening
        case .today, .flexible: nil
        }
    }

    /// A product routine from Skin Labs wins for premium users. Otherwise the session runs
    /// the face-scan routine (premium) or the general routine.
    private func skinCareSessionSection(for period: SkinCareSessionPeriod) -> SkinCareSimpleSection {
        let sectionID = period == .morning ? "skincare-am" : "skincare-pm"
        if isPremium,
           let section = skinCareRoutineSections.first(where: { $0.id == sectionID }),
           section.steps.contains(where: { $0.sourceTask?.linkedFeature == Self.skinLabsRoutineFeature }) {
            return section
        }

        return SkinCareSimpleSection(
            id: sectionID,
            title: period == .morning ? "AM Skin Care" : "PM Skin Care",
            subtitle: period == .morning ? "Morning steps, kept light." : "Evening reset and recovery.",
            cadence: period == .morning ? "AM" : "PM",
            symbol: period.symbol,
            accent: period == .morning ? .sky : .mint,
            steps: period == .morning ? morningSkinCareFallbackSteps : eveningSkinCareFallbackSteps
        )
    }

    private static let skinLabsRoutineFeature = "skin.skincare_routine"

    private func skinCareSessionIsPersonalised(_ period: SkinCareSessionPeriod) -> Bool {
        skinCareSessionSection(for: period).steps.contains(where: \.isGenerated)
            || skinCareRoutinePlan(for: period).brief.isPersonalised
    }

    private func openSkinCareSession(_ period: SkinCareSessionPeriod) {
        AIscendHaptics.mediumImpact()
        AnalyticsManager.logRaw("skincare_session_opened", parameters: [
            "period": period.rawValue,
            "personalised": skinCareSessionIsPersonalised(period) ? "true" : "false"
        ])
        activeSkinCareSession = period
    }

    /// The Cendi "Next step" widget: open Today and start the guided flow at the next step.
    private func startPendingNextStep() {
        guard PendingNextStepLaunch.take() else { return }
        selectedTab = .today
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            startGuidedRoutine(at: nil)
        }
    }

    private func openPendingSkinCareSession() {
        guard let period = pendingSkinCareSession else { return }
        pendingSkinCareSession = nil
        selectedTab = .today
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            activeSkinCareSession = period
        }
    }

    // MARK: Water

    /// The user's own first bottle size, the same one the Tracking bottle's "+" adds.
    private var waterGlassMl: Int {
        WaterDisplayPreferences.load().primaryServingMl
    }

    private var electrolyteTargetProgress: Double {
        let summary = hydrationElectrolyteSummary
        let progress = summary.targets.progress(
            sodiumMg: summary.totalSodiumMg,
            potassiumMg: summary.totalPotassiumMg,
            magnesiumMg: summary.totalMagnesiumMg
        )
        return (min(progress.sodium, 1) + min(progress.potassium, 1) + min(progress.magnesium, 1)) / 3
    }

    private func addWaterGlass() {
        hydrationStore.addWater(amountMl: waterGlassMl)
        AIscendHaptics.lightTap()
        if hydrationStore.todayHydrationSummary.hasReachedGoal {
            RoutineFeedbackService.progressImproved(
                preferences: .standard(soundEnabled: routineIntelligenceStore.isSoundFeedbackEnabled)
            )
            completeWaterPlanStep()
        }
    }

    // MARK: Week progress

    private var routineWeekProgress: [RoutineWeekDayProgress] {
        let calendar = Calendar.current
        return routineWeekDates.map { date in
            if calendar.isDateInToday(date) {
                return RoutineWeekDayProgress(date: date, progress: todayPlanSummary.progress)
            }
            guard date < .now,
                  let day = todayRoutineStore.state.daysByKey[RoutineDateKey.value(for: date)],
                  day.totalScheduledTaskCount > 0
            else {
                return RoutineWeekDayProgress(date: date, progress: 0)
            }
            let progress = Double(day.completedMeaningfulTaskCount) / Double(day.totalScheduledTaskCount)
            return RoutineWeekDayProgress(date: date, progress: min(progress, 1))
        }
    }

    // MARK: Reminders

    private var reminderPlan: RoutineReminderPlan {
        let morning = skinCareSessionSection(for: .morning)
        let evening = skinCareSessionSection(for: .evening)
        let todayKey = RoutineDateKey.value(for: .now)
        let laterDates = todayRoutineStore.state.daysByKey[todayKey]?.reminderDates ?? [:]
        let laterTasks = resolvedTodayRoutine.tasks.compactMap { task -> RoutineReminderPlan.LaterTask? in
            guard !task.isComplete, let fireDate = laterDates[task.id] else { return nil }
            return RoutineReminderPlan.LaterTask(id: task.id, title: task.title, fireDate: fireDate)
        }

        return RoutineReminderPlan(
            preferences: reminderStore.preferences,
            morning: .init(
                stepCount: morning.steps.count,
                firstStepTitle: morning.steps.first(where: { !$0.isComplete })?.title ?? morning.steps.first?.title,
                isCompleteToday: !morning.steps.isEmpty && morning.completedCount == morning.steps.count
            ),
            evening: .init(
                stepCount: evening.steps.count,
                firstStepTitle: evening.steps.first(where: { !$0.isComplete })?.title ?? evening.steps.first?.title,
                isCompleteToday: !evening.steps.isEmpty && evening.completedCount == evening.steps.count
            ),
            waterTargetMl: hydrationWaterSummary.targetWaterMl,
            waterGoalMetToday: hydrationDrinkSummary.hasReachedGoal,
            laterTasks: laterTasks.sorted { $0.fireDate < $1.fireDate }
        )
    }

    private func seedReminderPreferencesIfNeeded() {
        guard !reminderStore.preferences.hasConfigured else { return }
        var preferences = RoutineReminderPreferences.suggested(
            wakeMinutes: model.profile.lifestyle.wakeMinutes,
            bedMinutes: model.profile.lifestyle.bedMinutes
        )
        preferences.taskRemindersEnabled = reminderStore.preferences.taskRemindersEnabled
        reminderStore.preferences = preferences
    }

    private func enableSuggestedReminders() {
        seedReminderPreferencesIfNeeded()
        withAnimation(AIscendTheme.Motion.reveal) {
            reminderStore.preferences.hasConfigured = true
            reminderStore.preferences.skinCareMorningEnabled = true
            reminderStore.preferences.skinCareEveningEnabled = true
            reminderStore.preferences.waterEnabled = true
        }
        AIscendHaptics.success()
        requestReminderPermission()
    }

    private func setWaterReminder(_ enabled: Bool) {
        seedReminderPreferencesIfNeeded()
        reminderStore.preferences.hasConfigured = true
        reminderStore.preferences.waterEnabled = enabled
        // `.task(id: reminderPlan)` reschedules on any change; turning on also asks for permission.
        if enabled { requestReminderPermission() }
    }

    private func requestReminderPermission() {
        Task {
            guard await notificationManager.requestPermission() else { return }
            await notificationManager.rescheduleRoutineReminders(reminderPlan)
        }
    }

    private func applyRoutineSchedule(_ lifestyle: RoutineLifestyleProfile) {
        model.profile.applySchedule(lifestyle)
        Task { await notificationManager.updateSleepAccountability(for: lifestyle) }
    }

    private func openSkinCarePlanIfRequested() {
        guard pendingSkinCarePlanOpen else { return }
        pendingSkinCarePlanOpen = false
        selectedTab = .plan
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            selectedPlanDetail = .skinCare
        }
    }

    private var routineTabBar: some View {
        RoutineWorkspaceToggle(selection: $selectedTab)
    }

    @ViewBuilder
    private var selectedRoutineContent: some View {
        switch selectedTab {
        case .today:
            todayHomeContent
        case .plan:
            habitFirstPlanTab
        case .progress:
            habitFirstProgressTab
        }
    }

    private var routineWeekDates: [Date] {
        let calendar = Calendar.current
        let startOfToday = calendar.startOfDay(for: .now)
        let startOfWeek = calendar.dateInterval(of: .weekOfYear, for: startOfToday)?.start ?? startOfToday

        return (0..<7).compactMap { offset in
            calendar.date(byAdding: .day, value: offset, to: startOfWeek)
        }
    }

    private var routineWeekStrip: some View {
        HStack(spacing: AIscendTheme.Spacing.xSmall) {
            ForEach(routineWeekDates, id: \.self) { date in
                RoutineDayPill(
                    date: date,
                    isToday: Calendar.current.isDateInToday(date)
                )
            }
        }
    }

    private var dailyProgressSubtitle: String {
        if combinedRoutineProgress >= 1 {
            return "Daily routine complete."
        }

        if combinedCompletedRoutineCount == 0 {
            return "Start with one clean action."
        }

        return "\(combinedCompletedRoutineCount)/\(max(combinedRoutineCount, 1)) complete."
    }

    private var weeklyProgressSubtitle: String {
        let summary = routineAnalyticsSnapshot.weeklySummary

        if summary.fullRoutineCompletionDays > 0 {
            return "\(summary.fullRoutineCompletionDays) full routine days logged."
        }

        if summary.totalCompletedRoutineItems > 0 {
            return "\(summary.totalCompletedRoutineItems) routine actions logged."
        }

        return "Build the week one simple action at a time."
    }

    private var skinCareRoutineSections: [SkinCareSimpleSection] {
        var sections = [
            skinCareRoutineSection(
                id: "skincare-am",
                title: "AM Skin Care",
                subtitle: "Morning steps, kept light.",
                frequency: .am,
                symbol: "sun.max.fill",
                accent: .sky,
                fallbackSteps: morningSkinCareFallbackSteps
            ),
            skinCareRoutineSection(
                id: "skincare-pm",
                title: "PM Skin Care",
                subtitle: "Evening reset and recovery.",
                frequency: .pm,
                symbol: "moon.stars.fill",
                accent: .mint,
                fallbackSteps: eveningSkinCareFallbackSteps
            ),
            skinCareRoutineSection(
                id: "skincare-weekly",
                title: "Weekly Skin Care",
                subtitle: "Lower-frequency checks and tune-ups.",
                frequency: .weekly,
                symbol: "calendar.badge.clock",
                accent: .dawn,
                fallbackSteps: weeklySkinCareFallbackSteps
            )
        ]

        if let insightSection = skinCareInsightSection {
            sections.append(insightSection)
        }

        return sections
    }

    private var trackableSkinCareSteps: [SkinCareSimpleStep] {
        skinCareRoutineSections
            .flatMap(\.steps)
            .filter { $0.completionKey != nil }
    }

    private var skinCareRoutineProgress: Double {
        let steps = trackableSkinCareSteps
        guard !steps.isEmpty else {
            return 0
        }

        let completedSteps = steps.filter(\.isComplete).count
        return Double(completedSteps) / Double(max(steps.count, 1))
    }

    private var skinCareProgressSubtitle: String {
        let steps = trackableSkinCareSteps
        guard !steps.isEmpty else {
            return "No skin care steps yet."
        }

        let completedSteps = steps.filter(\.isComplete).count
        if completedSteps == steps.count {
            return "Skin care routine complete."
        }

        return "\(completedSteps)/\(steps.count) skin care steps complete."
    }

    private func skinCareRoutineSection(
        id: String,
        title: String,
        subtitle: String,
        frequency: ScanRoutineTaskFrequency,
        symbol: String,
        accent: RoutineAccent,
        fallbackSteps: [SkinCareSimpleStep]
    ) -> SkinCareSimpleSection {
        let generatedSteps = scanRoutineTaskStore.tasks
            .filter { $0.category.isSkincare && $0.frequency == frequency }
            .sorted(by: skinCareTaskSort)
            .flatMap(skinCareSteps)

        return SkinCareSimpleSection(
            id: id,
            title: title,
            subtitle: subtitle,
            cadence: frequency.title,
            symbol: symbol,
            accent: accent,
            steps: generatedSteps.isEmpty ? fallbackSteps : generatedSteps
        )
    }

    private var skinCareInsightSection: SkinCareSimpleSection? {
        let insightSteps = scanRoutineTaskStore.recommendations
            .filter { $0.category.isSkincare }
            .sorted { lhs, rhs in
                if lhs.priority.sortRank != rhs.priority.sortRank {
                    return lhs.priority.sortRank < rhs.priority.sortRank
                }

                return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
            }
            .map { recommendation in
                SkinCareSimpleStep(
                    id: recommendation.id,
                    title: recommendation.title,
                    detail: recommendation.description,
                    symbol: "sparkles.rectangle.stack.fill",
                    accent: recommendation.category.accent,
                    isComplete: false,
                    sourceTask: nil,
                    sourceStepCount: 1,
                    completionKey: nil
                )
            }

        guard !insightSteps.isEmpty else {
            return nil
        }

        return SkinCareSimpleSection(
            id: "skincare-insights",
            title: "Skin Insights",
            subtitle: "Scan notes to keep the routine calm.",
            cadence: "Insight",
            symbol: "sparkles.rectangle.stack.fill",
            accent: .mint,
            steps: insightSteps
        )
    }

    private func skinCareSteps(from task: ScanGeneratedRoutineTask) -> [SkinCareSimpleStep] {
        let titles = parsedSkinCareStepTitles(from: task)
        return titles.enumerated().map { offset, title in
            let completionKey = skinCareCompletionKey(for: task, stepIndex: offset)
            return SkinCareSimpleStep(
                id: "\(task.id)-step-\(offset)",
                title: title,
                detail: skinCareStepDetail(for: task, stepIndex: offset + 1),
                symbol: skinCareStepSymbol(for: title, frequency: task.frequency),
                accent: skinCareStepAccent(for: title, frequency: task.frequency),
                isComplete: skinCareStepIsComplete(
                    task: task,
                    completionKey: completionKey,
                    sourceStepCount: titles.count
                ),
                sourceTask: task,
                sourceStepCount: titles.count,
                completionKey: completionKey
            )
        }
    }

    private func parsedSkinCareStepTitles(from task: ScanGeneratedRoutineTask) -> [String] {
        let numberedSteps = task.description
            .split(whereSeparator: \.isNewline)
            .compactMap { line -> String? in
                let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
                let stripped = trimmed.replacingOccurrences(
                    of: #"^\d+[\.)]\s*"#,
                    with: "",
                    options: .regularExpression
                )

                guard stripped != trimmed else {
                    return nil
                }

                return stripped.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
            }

        if !numberedSteps.isEmpty {
            return numberedSteps
        }

        let titleSteps = splitCompositeSkinCareSteps(task.title)
        if titleSteps.count > 1 {
            return titleSteps
        }

        let descriptionSteps = splitCompositeSkinCareSteps(task.description)
        if descriptionSteps.count > 1 {
            return descriptionSteps
        }

        return [task.title]
    }

    private func splitCompositeSkinCareSteps(_ text: String) -> [String] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let candidate = trimmed.trimmingCharacters(in: CharacterSet(charactersIn: "."))
        guard
            !candidate.isEmpty,
            !candidate.contains("."),
            candidate.contains(",") || candidate.contains(";")
        else {
            return [trimmed].filter { !$0.isEmpty }
        }

        let separators = CharacterSet(charactersIn: ",;")
        let steps = candidate
            .components(separatedBy: separators)
            .map {
                $0.trimmingCharacters(in: .whitespacesAndNewlines)
                    .replacingOccurrences(
                        of: #"^(and|then)\s+"#,
                        with: "",
                        options: [.regularExpression, .caseInsensitive]
                    )
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            }
            .filter { !$0.isEmpty }

        return steps.isEmpty ? [candidate] : steps
    }

    private func skinCareStepIsComplete(
        task: ScanGeneratedRoutineTask,
        completionKey: String,
        sourceStepCount: Int
    ) -> Bool {
        if completedSkinCareStepIDs().contains(completionKey) {
            return true
        }

        return sourceStepCount == 1 && task.isCompleteForCurrentCadence
    }

    private func skinCareCompletionKey(for task: ScanGeneratedRoutineTask, stepIndex: Int) -> String {
        "\(task.id)|\(skinCareCompletionBucket(for: task))|\(stepIndex)"
    }

    private func skinCareCompletionBucket(for task: ScanGeneratedRoutineTask) -> String {
        switch task.frequency {
        case .am, .pm, .daily:
            return ScanGeneratedRoutineTask.todayKey()
        case .weekly:
            return ScanGeneratedRoutineTask.currentWeekDateKeys().first ?? ScanGeneratedRoutineTask.todayKey()
        case .insight:
            return "insight"
        }
    }

    private func completedSkinCareStepIDs() -> Set<String> {
        Set(
            completedSkinCareStepIDsData
                .split(separator: "\n")
                .map(String.init)
        )
    }

    private func storeCompletedSkinCareStepIDs(_ ids: Set<String>) {
        completedSkinCareStepIDsData = ids.sorted().suffix(300).joined(separator: "\n")
    }

    private func skinCareStepDetail(for task: ScanGeneratedRoutineTask, stepIndex: Int) -> String {
        let cadence: String
        switch task.frequency {
        case .am:
            cadence = "AM"
        case .pm:
            cadence = "PM"
        case .weekly:
            cadence = "Weekly"
        case .daily:
            cadence = "Daily"
        case .insight:
            cadence = "Insight"
        }

        if let trigger = task.triggerValue.nilIfEmpty {
            return "\(cadence) step \(stepIndex). Personalised from \(trigger)."
        }

        return "\(cadence) step \(stepIndex). Personalised from your latest scan."
    }

    private func skinCareTaskSort(_ lhs: ScanGeneratedRoutineTask, _ rhs: ScanGeneratedRoutineTask) -> Bool {
        let lhsRank = skinCareStepSortRank(lhs)
        let rhsRank = skinCareStepSortRank(rhs)
        if lhsRank != rhsRank {
            return lhsRank < rhsRank
        }

        return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
    }

    private func skinCareStepSortRank(_ task: ScanGeneratedRoutineTask) -> Int {
        skinCareStepSortRank(for: "\(task.title) \(task.description)")
    }

    private func skinCareStepSortRank(for text: String) -> Int {
        let normalized = text.lowercased()

        if normalized.contains("cleanser") || normalized.contains("cleanse") {
            return 0
        }

        if normalized.contains("shave prep") {
            return 1
        }

        if normalized.contains("moisturiser") || normalized.contains("moisturizer") {
            return 2
        }

        if normalized.contains("spf") {
            return 3
        }

        if normalized.contains("avoid") {
            return 4
        }

        if normalized.contains("progress skin photo") || normalized.contains("progress photo") {
            return 10
        }

        if normalized.contains("blade replacement") || normalized.contains("shave hygiene") {
            return 11
        }

        if normalized.contains("trigger review") {
            return 12
        }

        if normalized.contains("recovery night") || normalized.contains("barrier recovery") {
            return 13
        }

        return 20
    }

    private func skinCareStepSymbol(for title: String, frequency: ScanRoutineTaskFrequency) -> String {
        let normalized = title.lowercased()

        if normalized.contains("spf") {
            return "sun.max.fill"
        }

        if normalized.contains("cleanser") || normalized.contains("cleanse") {
            return "drop.fill"
        }

        if normalized.contains("moisturiser") || normalized.contains("moisturizer") || normalized.contains("barrier") {
            return "shield.lefthalf.filled"
        }

        if normalized.contains("photo") {
            return "photo.on.rectangle.angled"
        }

        if normalized.contains("shave") || normalized.contains("blade") {
            return "scissors"
        }

        if normalized.contains("avoid") || normalized.contains("trigger") {
            return "exclamationmark.triangle.fill"
        }

        switch frequency {
        case .am:
            return "sun.max.fill"
        case .pm:
            return "moon.stars.fill"
        case .weekly:
            return "calendar.badge.clock"
        case .daily:
            return "checkmark.seal.fill"
        case .insight:
            return "sparkles.rectangle.stack.fill"
        }
    }

    private func skinCareStepAccent(for title: String, frequency: ScanRoutineTaskFrequency) -> RoutineAccent {
        let normalized = title.lowercased()

        if normalized.contains("spf") || normalized.contains("weekly") || normalized.contains("trigger") {
            return .dawn
        }

        if frequency == .am {
            return .sky
        }

        return .mint
    }

    private var skinCareWakeHour: Int { model.profile.wakeUpHour }
    private var skinCareWakeMinute: Int { model.profile.wakeUpMinute }
    private var skinCareBedHour: Int { model.profile.lifestyle.bedTimeHour ?? 22 }
    private var skinCareBedMinute: Int { model.profile.lifestyle.bedTimeMinute ?? 30 }

    private var skinCareWakeLabel: String {
        skinCareTimeLabel(hour: skinCareWakeHour, minute: skinCareWakeMinute, offsetMinutes: 0)
    }

    private var skinCareBedLabel: String {
        skinCareTimeLabel(hour: skinCareBedHour, minute: skinCareBedMinute, offsetMinutes: 0)
    }

    private var skinCareTodayDateLabel: String {
        Self.skinCareDateFormatter.string(from: .now)
    }

    private static let skinCareDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEEE, d MMMM"
        return formatter
    }()

    private var skinCareCompletionSummary: String {
        let steps = trackableSkinCareSteps
        guard !steps.isEmpty else {
            return "Nothing to complete yet"
        }

        let completed = steps.filter(\.isComplete).count
        if completed == steps.count {
            return "All \(steps.count) complete"
        }

        return "\(completed) of \(steps.count) complete"
    }

    private var skinCarePriorityHighlight: (title: String, detail: String)? {
        guard let insight = skinCareInsightSection?.steps.first else {
            return nil
        }

        return (insight.title, insight.detail)
    }

    private var morningSkinCareFallbackSteps: [SkinCareSimpleStep] {
        plannedSkinCareSteps(skinCareRoutinePlan(for: .morning))
    }

    private var eveningSkinCareFallbackSteps: [SkinCareSimpleStep] {
        plannedSkinCareSteps(skinCareRoutinePlan(for: .evening))
    }

    /// Premium users get a routine built from their latest face scan; everyone else
    /// gets the general routine under the same step ids.
    private func skinCareRoutinePlan(for period: SkinCareSessionPeriod) -> SkinCareRoutinePlan {
        let payload = isPremium ? LatestCompletedScanSelector.latest(in: longTermScanArchive)?.payload : nil
        return SkinCareRoutinePlanner.plan(for: period, payload: payload)
    }

    private func plannedSkinCareSteps(_ plan: SkinCareRoutinePlan) -> [SkinCareSimpleStep] {
        plan.steps.map { step in
            staticSkinCareStep(
                id: step.id,
                timeLabel: plan.period == .morning
                    ? skinCareTimeLabel(hour: skinCareWakeHour, minute: skinCareWakeMinute, offsetMinutes: step.offsetMinutes)
                    : skinCareTimeLabel(hour: skinCareBedHour, minute: skinCareBedMinute, offsetMinutes: step.offsetMinutes - 30),
                title: step.title,
                detail: step.detail,
                symbol: step.symbol,
                accent: step.accent,
                guide: step.guide
            )
        }
    }

    private var weeklySkinCareFallbackSteps: [SkinCareSimpleStep] {
        let weekBucket = ScanGeneratedRoutineTask.currentWeekDateKeys().first ?? ScanGeneratedRoutineTask.todayKey()
        return [
            staticSkinCareStep(
                id: "fallback-weekly-review",
                title: "Progress review",
                detail: "Check texture, redness, shave irritation, and product reactions once a week.",
                symbol: "calendar.badge.clock",
                accent: .dawn,
                completionBucket: weekBucket
            ),
            staticSkinCareStep(
                id: "fallback-weekly-recovery",
                title: "Recovery night",
                detail: "Keep one night simple if the skin feels dry or irritated.",
                symbol: "leaf.fill",
                accent: .mint,
                completionBucket: weekBucket
            )
        ]
    }

    private func staticSkinCareStep(
        id: String,
        timeLabel: String? = nil,
        title: String,
        detail: String,
        symbol: String,
        accent: RoutineAccent,
        completionBucket: String = ScanGeneratedRoutineTask.todayKey(),
        guide: SkinCareStepGuide? = nil
    ) -> SkinCareSimpleStep {
        let completionKey = "\(id)|\(completionBucket)"
        return SkinCareSimpleStep(
            id: id,
            title: title,
            detail: detail,
            symbol: symbol,
            accent: accent,
            isComplete: completedSkinCareStepIDs().contains(completionKey),
            sourceTask: nil,
            sourceStepCount: 1,
            completionKey: completionKey,
            timeLabel: timeLabel,
            guide: guide
        )
    }

    private func skinCareTimeLabel(hour: Int, minute: Int, offsetMinutes: Int) -> String {
        let totalMinutes = hour * 60 + minute + offsetMinutes
        let normalized = ((totalMinutes % 1440) + 1440) % 1440
        let date = Calendar.current.date(
            from: DateComponents(calendar: .current, hour: normalized / 60, minute: normalized % 60)
        ) ?? .now
        return Self.skinCareTimeFormatter.string(from: date)
    }

    private static let skinCareTimeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "h:mm a"
        return formatter
    }()

    private var baseTodayRoutine: Routine {
        let now = Date.now
        let tasks = dailyDisplaySections.flatMap { section in
            section.steps.compactMap { todayRoutineTask(from: $0, section: section, now: now) }
        }

        return Routine(
            id: "today-\(authenticatedUserID ?? "guest")-\(RoutineDateKey.value(for: now))",
            userID: authenticatedUserID ?? "guest",
            journeyDay: currentJourneyDay,
            scheduledDate: Calendar.current.startOfDay(for: now),
            goals: activeRoutineGoals.map { goal in
                AscensionGoal(
                    id: goal.id,
                    title: goal.title,
                    category: goal.rawValue,
                    relevanceWeight: 1,
                    source: "routine_profile"
                )
            },
            schedule: .standard,
            mode: .standard,
            tasks: tasks
        )
    }

    private var currentJourneyDay: Int {
        max(
            max(
            dailyCheckInStore.snapshot.totalCheckIns + 1,
                RetentionAnalyticsManager.shared.daysSinceInstall + 1
            ),
            1
        )
    }

    private var resolvedTodayRoutine: Routine {
        todayRoutineStore.resolvedRoutine(from: executionTodayRoutine)
    }

    private var executionTodayRoutine: Routine {
        var routine = baseTodayRoutine
        let recovery = RoutineRecoveryService().state(
            lastActivityAt: routineLongTermStore.summary.lastActivityAt
        )
        guard recovery != .active else { return routine }
        routine.tasks = RoutineLifecycleService().lightweightRecoveryTasks(
            from: routine.tasks,
            maximumCount: 3
        )
        return routine
    }

    private var nextTodayTask: RoutineTask? {
        NextAscensionTaskEngine().nextTask(in: resolvedTodayRoutine)
    }

    private var minimumRoutineCandidates: [RoutineTask] {
        MinimumRoutineEngine().tasks(from: resolvedTodayRoutine)
    }

    private var routineMaturitySnapshot: RoutineMaturitySnapshot {
        let journeyDay = currentJourneyDay
        let phaseService = HabitPhaseService()
        let scanPoints = ProgressService().points(from: longTermScanArchive)
        let ninetyDayProgress = ProgressService().comparison(
            points: scanPoints,
            window: .ninetyDays
        )
        let latestScanDate = scanPoints.map(\.date).max()
        let daysSinceScan = latestScanDate.map {
            Calendar.current.dateComponents([.day], from: $0, to: .now).day ?? 0
        }
        let scanIsDue = daysSinceScan.map { $0 >= 14 } ?? true
        let weeklyReview = WeeklyRoutineReviewService().review(
            from: routineAnalyticsSnapshot,
            journeyDay: journeyDay,
            scanIsDue: scanIsDue
        )
        let recovery = RoutineRecoveryService().state(
            lastActivityAt: routineLongTermStore.summary.lastActivityAt
        )
        let nextAction = NextBestActionService().action(
            routine: resolvedTodayRoutine,
            nextRoutineTask: nextTodayTask,
            recoveryState: recovery,
            weeklyReview: weeklyReview,
            scanIsDue: scanIsDue,
            hasUnreviewedProgress: longTermScanArchive.count >= 2
        )
        let nextCheck = Calendar.current.nextDate(
            after: .now,
            matching: DateComponents(weekday: 1),
            matchingPolicy: .nextTime
        ) ?? .now.addingTimeInterval(7 * 86_400)

        return RoutineMaturitySnapshot(
            journeyDay: journeyDay,
            phase: phaseService.phase(onJourneyDay: journeyDay),
            gamificationIntensity: phaseService.gamificationIntensity(onJourneyDay: journeyDay),
            history: routineLongTermStore.summary,
            ninetyDayStatistics: RoutineHistoryService().statistics(
                for: .ninetyDays,
                summary: routineLongTermStore.summary
            ),
            weeklyReview: weeklyReview,
            recoveryState: recovery,
            nextBestAction: nextAction,
            ninetyDayScoreDelta: ninetyDayProgress?.overallDelta,
            nextCheckDate: nextCheck,
            newlyReachedMilestones: routineLongTermStore.latestMilestones
        )
    }

    private func refreshLongTermSummary() {
        routineLongTermStore.ingest(
            days: Array(todayRoutineStore.state.daysByKey.values),
            journeyDay: currentJourneyDay,
            longestStreak: todayRoutineStore.streakHistory.longestStreak
        )
    }

    private func todayRoutineTask(
        from step: RoutineDisplayStep,
        section: RoutineDisplaySection,
        now: Date
    ) -> RoutineTask? {
        switch step.action {
        case .routineStep(let routineStep, let routineSection):
            let category = RoutineAnalyticsEngine.category(for: routineStep, section: routineSection)
            let minutes = RoutineDurationEstimator.estimatedDuration(for: routineStep.id, category: category)
            let priority: RoutineTaskPriority = activeRoutineGoals.contains(category.goal) ? .high : .medium
            return RoutineTask(
                id: todayTaskID(for: step.action),
                sourceTaskID: routineStep.id,
                title: routineStep.title,
                description: routineStep.detail,
                category: category.rawValue,
                reason: routineStep.detail,
                estimatedDuration: max(minutes * 60, 20),
                scheduledDate: Calendar.current.startOfDay(for: now),
                timeWindow: todayTimeWindow(forSectionID: routineSection.id),
                priority: priority,
                status: routineStep.isComplete ? .completed : .available,
                completionTimestamp: nil,
                source: .appRoutine,
                goalID: category.goal.id,
                optionalDeepLink: nil,
                xpValue: XPSystem.baseXP(forRoutineItemID: routineStep.id),
                isMinimumRoutineEligible: minutes <= 5,
                dependencyIDs: [],
                goalRelevance: priority == .high ? 1 : 0.65,
                isCurrentlyAppropriate: true
            )
        case .scanTask(let scanTask):
            let source: RoutineTaskSource = scanTask.linkedFeature.hasPrefix("ascension_plan.")
                ? .ascensionPlan
                : .scanGenerated
            let priority: RoutineTaskPriority
            switch scanTask.priority {
            case .high: priority = .high
            case .medium: priority = .medium
            case .low: priority = .low
            }
            let window: RoutineTaskTimeWindow
            switch scanTask.frequency {
            case .am: window = .morning
            case .pm: window = .evening
            case .daily, .weekly, .insight: window = .today
            }
            return RoutineTask(
                id: todayTaskID(for: step.action),
                sourceTaskID: scanTask.id,
                title: scanTask.title,
                description: scanTask.description,
                category: scanTask.category.rawValue,
                reason: scanTask.description,
                estimatedDuration: max(scanTask.estimatedMinutes * 60, 20),
                scheduledDate: Calendar.current.startOfDay(for: now),
                timeWindow: window,
                priority: priority,
                status: scanTask.isCompleteForCurrentCadence ? .completed : .available,
                completionTimestamp: nil,
                source: source,
                goalID: scanTask.linkedFeature,
                optionalDeepLink: nil,
                xpValue: scanTask.xpReward,
                isMinimumRoutineEligible: scanTask.estimatedMinutes <= 5,
                dependencyIDs: [],
                goalRelevance: priority == .high ? 1 : 0.75,
                isCurrentlyAppropriate: scanTask.frequency != .insight
            )
        case .weeklyStatic:
            return nil
        }
    }

    private func todayTaskID(for action: RoutineDisplayAction) -> String {
        switch action {
        case .routineStep(let step, _): "app|\(step.id)"
        case .scanTask(let task): "scan|\(task.id)"
        case .weeklyStatic(let key): "weekly|\(key)"
        }
    }

    private func todayTimeWindow(forSectionID sectionID: String) -> RoutineTaskTimeWindow {
        let key = sectionID.lowercased()
        if key.contains("morning") || key.contains("launch") { return .morning }
        if key.contains("evening") || key.contains("recovery") || key.contains("wind") { return .evening }
        return .today
    }

    private func sourceDisplayStep(for task: RoutineTask) -> RoutineDisplayStep? {
        dailyDisplaySections
            .flatMap(\.steps)
            .first { todayTaskID(for: $0.action) == task.id }
    }

    private func completeTodayTask(byID taskID: String) {
        guard let task = resolvedTodayRoutine.tasks.first(where: { $0.id == taskID }) else {
            return
        }
        completeTodayTask(task)
    }

    private func completeTodayTask(_ task: RoutineTask, mode: TodayPlanAnalytics.Mode = .checklist) {
        let sourceStep = sourceDisplayStep(for: task)
        guard let outcome = todayRoutineStore.complete(taskID: task.id, in: executionTodayRoutine) else {
            return
        }

        if let sourceStep, outcome.didCreateCompletion {
            handleRoutineDisplayStep(sourceStep, providesFeedback: false)
        }

        guard outcome.didCreateCompletion else { return }
        RoutineTodayAnalytics.track(.taskCompleted, task: task, routine: resolvedTodayRoutine, extra: ["mode": mode.rawValue])
        RoutineTodayAnalytics.track(
            .nextBestActionCompleted,
            task: task,
            routine: resolvedTodayRoutine,
            extra: ["next_best_action_type": NextBestActionKind.routineTask.rawValue]
        )
        RetentionAnalyticsManager.shared.recordMeaningfulAction(
            category: task.category,
            usedMinimumRoutine: resolvedTodayRoutine.mode == .minimum
        )
        notificationManager.recordMeaningfulActionCompleted(
            wasPrompted: notificationManager.wasRecentlyPrompted(category: .routineReminder)
        )
        refreshLongTermSummary()
        let preferences = RoutineFeedbackPreferences.standard(
            soundEnabled: routineIntelligenceStore.isSoundFeedbackEnabled
        )
        if outcome.didCompleteRoutine {
            RoutineFeedbackService.routineComplete(preferences: preferences)
            RoutineTodayAnalytics.track(.dailyRoutineCompleted, task: task, routine: resolvedTodayRoutine)
            RoutineTodayAnalytics.track(.streakExtended, task: task, routine: resolvedTodayRoutine)
            if resolvedTodayRoutine.mode == .minimum {
                RoutineTodayAnalytics.track(.minimumRoutineCompleted, task: task, routine: resolvedTodayRoutine)
            }
            showRoutineCompletionConfetti(accent: sourceStep?.accent ?? .sky)
        } else {
            RoutineFeedbackService.taskComplete(preferences: preferences)
        }
        // Cendi reacts beside the list (small success or, once a day, the big celebration),
        // so there's no blocking "reward" popup here any more.
    }

    private func skipTodayTask(_ task: RoutineTask, mode: TodayPlanAnalytics.Mode = .checklist) {
        todayRoutineStore.skip(taskID: task.id, in: executionTodayRoutine)
        if let source = sourceDisplayStep(for: task),
           case .routineStep(let step, let section) = source.action {
            routineIntelligenceStore.recordSkippedOrRemoved(step: step, section: section)
        }
        RoutineTodayAnalytics.track(.taskSkipped, task: task, routine: resolvedTodayRoutine, extra: ["mode": mode.rawValue])
        refreshLongTermSummary()
        AIscendHaptics.selection()
    }

    private func remindTodayTaskLater(_ task: RoutineTask) {
        let reminderDate = Calendar.current.date(byAdding: .hour, value: 1, to: .now)
            ?? .now.addingTimeInterval(3_600)
        todayRoutineStore.remindLater(
            taskID: task.id,
            in: executionTodayRoutine,
            reminderDate: reminderDate
        )
        RoutineTodayAnalytics.track(
            .taskRemindLater,
            task: task,
            routine: resolvedTodayRoutine,
            extra: ["reminder_delay_minutes": 60]
        )
        AIscendHaptics.selection()
    }


    private func openQuickLog(_ destination: RoutineQuickLogDestination) {
        RoutineTodayAnalytics.track(
            .routineQuickLogOpened,
            routine: resolvedTodayRoutine,
            extra: ["tracker": destination.rawValue]
        )
        quickLogDestination = destination
    }

    private var habitFirstPlanTab: some View {
        LazyVStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            GlowPlanTodaySection(
                store: glowPlanStore,
                onStartScan: onOpenScan,
                onUnlock: onUnlockGlowPlan,
                onOpenFullPlan: onOpenGlowPlan,
                onOpenIntake: { showingGlowPlanIntake = true },
                showsDailyHabits: false
            )

            // The plans that feed Today, as one list rather than a card per row.
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                RoutineHomeSectionTitle(title: "Plans")
                RoutinePlanList {
                    planButton(
                        title: "Edit plan",
                        detail: "Priority, schedule, products and goals.",
                        symbol: "slider.horizontal.3",
                        action: { showingPlanSettings = true }
                    )
                    RoutinePlanDivider()
                    planButton(
                        title: "Daily plan",
                        detail: "Review every action and refine your daily structure.",
                        symbol: "checklist",
                        action: { selectedPlanDetail = .daily }
                    )
                    RoutinePlanDivider()
                    planButton(
                        title: "Skin Care",
                        detail: isPremium ? skinCareProgressSubtitle : "Premium, personalised from your scan",
                        symbol: isPremium ? "sparkles" : "lock.fill"
                    ) {
                        if isPremium {
                            selectedPlanDetail = .skinCare
                        } else {
                            onRequestPremiumFeature(.routineSkinCare, "routine-plan-skin-care")
                        }
                    }
                    RoutinePlanDivider()
                    planButton(
                        title: "Weekly plan",
                        detail: isPremium ? weeklyProgressSubtitle : "Premium, review and tune your week",
                        symbol: isPremium ? "calendar.badge.clock" : "lock.fill"
                    ) {
                        if isPremium {
                            selectedPlanDetail = .weekly
                        } else {
                            onRequestPremiumFeature(.routineWeekly, "routine-plan-weekly")
                        }
                    }
                }
            }

            // Learning and training sit behind one row; Lessons and Protocol Tracker are also in More.
            NavigationLink {
                routineToolsList
            } label: {
                RoutinePlanRow(
                    title: "Tools and guides",
                    detail: "Guides, activities, Focus Shield and more.",
                    symbol: "square.grid.2x2"
                )
            }
            .buttonStyle(.plain)
        }
        .accessibilityIdentifier("routine-plan-content")
    }

    private var routineToolsList: some View {
        ScrollView {
            RoutinePlanList {
                planButton(
                    title: "Guides and lessons",
                    detail: "Why each step is here, sources and lessons.",
                    symbol: "book.pages.fill",
                    action: { showingLearning = true }
                )
                RoutinePlanDivider()
                planButton(
                    title: "Activities",
                    detail: careActivityCount == 0 ? "Add oral care, neck mobility or a wake-up." : "\(careActivityCount) added. Change what's in your day.",
                    symbol: "figure.walk",
                    action: { showingActivities = true }
                )
                RoutinePlanDivider()
                // Jaw and Facial Training are finished but unlaunched; their
                // "coming soon" entry points stay hidden for App Review (2.1).
                planButton(
                    title: "Focus Shield",
                    detail: "Lock in on one task behind a distraction shield.",
                    symbol: "shield.checkerboard",
                    action: {
                        focusShieldConfig = FocusShieldConfig(
                            taskTitle: "Deep focus block",
                            durationMinutes: 25,
                            restSeconds: 300
                        )
                    }
                )
                RoutinePlanDivider()
                planButton(
                    title: "Glow-Up routine",
                    detail: isPremium ? "Open your saved scan-generated plan." : "Your starter plan. Personalised with Premium.",
                    symbol: "scope",
                    action: onOpenGlowUpRoutine
                )
                RoutinePlanDivider()
                NavigationLink {
                    ProtocolTrackerRootView(
                        authenticatedUserID: authenticatedUserID,
                        userDisplayName: model.profile.displayName,
                        notificationManager: notificationManager
                    )
                    .onAppear { isProtocolTrackerPresented = true }
                    .onDisappear { isProtocolTrackerPresented = false }
                } label: {
                    RoutinePlanRow(
                        title: "Protocol Tracker",
                        detail: "Open active protocols, inventory, journal, and health metrics.",
                        symbol: "cross.case.fill"
                    )
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, AIscendTheme.Spacing.screenInset)
            .padding(.top, AIscendTheme.Spacing.medium)
        }
        .background(AIscendBackdrop().ignoresSafeArea())
        .navigationTitle("Tools and guides")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
    }

    private func planButton(
        title: String,
        detail: String,
        symbol: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            RoutinePlanRow(
                title: title,
                detail: detail,
                symbol: symbol
            )
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens \(title)")
    }

    fileprivate enum TrackingDetail: String, Identifiable {
        case sleep, calories, steps, progress, rewards
        var id: String { rawValue }
    }

    /// Overview first: today, the trackers the user turned on as one-line rows,
    /// then one progress card. Charts, history and explanations open as details.
    private var habitFirstProgressTab: some View {
        let maturity = routineMaturitySnapshot
        let activity = weeklyPlanActivity
        let milestoneInput = trackingMilestoneInput(routineActions: maturity.history.meaningfulActions)
        let reached = TrackingMilestones.earned(milestoneInput, celebrated: TrackingMilestoneLedger.celebrated(userID: authenticatedUserID))
        let showsRestart = RestartGently.shouldOffer(
            recovery: maturity.recoveryState,
            isWelcomeBackDay: CendiCompanionStore.shared.memory.welcomeBackDay == DailyCheckInStore.ymd(for: .now),
            completedDay: restartGentlyDay
        )
        let layout = TrackerLayout(stored: trackerLayoutStored)

        return LazyVStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            if showsRestart {
                RestartGentlyCard(daysAway: maturity.recoveryState.daysAway) { showingRestartGently = true }
            }

            TrackingTodayCard(
                summary: todayPlanSummary,
                goals: trackingGoals,
                activeDays: activity.activeDays,
                onOpenToday: { withAnimation(AIscendTheme.Motion.reveal) { selectedTab = .today } }
            )

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                HStack {
                    Text("Trackers").routineText(.section)
                    Spacer()
                    Button("Edit") { showingTrackerLayout = true }
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                        .frame(minHeight: 44)
                        .accessibilityLabel("Choose and reorder trackers")
                        .accessibilityIdentifier("tracking-edit-trackers")
                }
                VStack(spacing: 0) {
                    SleepTrackingCard(
                        store: sleepStore,
                        profileWakeMinutes: model.profile.lifestyle.wakeMinutes,
                        profileBedMinutes: model.profile.lifestyle.bedMinutes,
                        onOpenCoach: onOpenSleep,
                        onOpenDetails: { trackingDetail = .sleep }
                    )
                    ForEach(layout.visible) { kind in
                        TrackingRowDivider()
                        trackerRow(kind)
                    }
                    if !layout.hidden.isEmpty {
                        TrackingRowDivider()
                        TrackingSummaryRow(
                            symbol: "plus.circle.fill",
                            tint: AIscendTheme.Colors.textSecondary,
                            title: "Add tracker",
                            value: layout.hidden.map(\.title).joined(separator: ", "),
                            onOpen: { showingTrackerLayout = true },
                            identifier: "tracking-add-tracker"
                        )
                    }
                }
                .routineHomeCard(padding: 0)
            }

            TrackingProgressOverviewCard(
                routineActiveDays: activity.activeDays,
                routineStepsDone: activity.totalDone,
                trackerDays: trackerLoggingDays,
                level: gamificationStore.xpState.currentLevel,
                milestonesEarned: reached.count,
                celebrating: celebratingMilestone,
                onDismissCelebration: { withAnimation(AIscendTheme.Motion.soft) { celebratingMilestone = nil } },
                onOpenProgress: { trackingDetail = .progress },
                onOpenRewards: { trackingDetail = .rewards }
            )
            .task(id: reached.map(\.id).joined(separator: ",")) {
                evaluateMilestoneCelebration(reached)
            }

            if !showsRestart {
                Button("Restart gently") { showingRestartGently = true }
                    .font(.system(.subheadline, design: .rounded, weight: .semibold))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .accessibilityHint("Review your goal, lighten the plan and pick one thing. History is kept.")
                    .accessibilityIdentifier("tracking-restart-gently-link")
            }
        }
        .accessibilityIdentifier("routine-progress-content")
        .task(id: authenticatedUserID) { sleepStore.applyAuthenticatedUserID(authenticatedUserID) }
        .task { await healthData.refresh() }
        .sheet(isPresented: $showingTrackerLayout) {
            TrackerLayoutSheet(stored: $trackerLayoutStored)
        }
        .sheet(item: $trackingDetail) { detail in
            trackingDetailView(detail)
        }
        .sheet(isPresented: $showingRestartGently) {
            RestartGentlySheet(
                historyLine: restartHistoryLine(maturity),
                initialFocus: CendiCompanionStore.shared.memory.focus ?? CendiCompanionStore.onboardingGoals().first,
                initialShortVersion: todayPlanSummary.isShortVersion,
                choices: restartChoices,
                lifestyle: model.profile.lifestyle,
                onSaveSchedule: applyRoutineSchedule,
                onFinish: finishRestartGently
            )
        }
    }

    // MARK: Tracking page

    /// One line per tracker; tapping opens the full tracker. Values come straight
    /// from each store, unchanged.
    @ViewBuilder
    private func trackerRow(_ kind: TrackerKind) -> some View {
        switch kind {
        case .water:
            let summary = hydrationStore.todayHydrationSummary
            let unit = WaterDisplayPreferences.load().unit
            TrackingSummaryRow(
                symbol: kind.symbol,
                tint: RoutineHomePalette.water,
                title: kind.title,
                value: "\(WaterUnitFormatter.format(ml: summary.hydrationCreditMl, unit: unit)) of \(WaterUnitFormatter.format(ml: summary.targetHydrationMl, unit: unit))",
                detail: summary.hasReachedGoal ? "Target reached" : nil,
                actionTitle: "+ Glass",
                actionLabel: "Log a glass, \(WaterUnitFormatter.format(ml: waterGlassMl, unit: unit))",
                action: addWaterGlass,
                onOpen: { openQuickLog(.hydration) },
                identifier: "tracker-row-water"
            )
        case .supplements:
            let slots = supplementStore.slots()
            TrackingSummaryRow(
                symbol: kind.symbol,
                tint: RoutineHomePalette.routinePurpleLight,
                title: kind.title,
                value: supplementStore.active.isEmpty
                    ? "None added yet"
                    : slots.isEmpty ? "Nothing scheduled today" : "\(slots.filter { $0.log != nil }.count) of \(slots.count) logged today",
                actionTitle: supplementStore.active.isEmpty ? "Add" : nil,
                actionLabel: "Add a supplement",
                action: supplementStore.active.isEmpty ? onOpenSupplements : nil,
                onOpen: onOpenSupplements,
                identifier: "tracker-row-supplements"
            )
        case .electrolytes:
            TrackingSummaryRow(
                symbol: kind.symbol,
                tint: RoutineHomePalette.electrolyte,
                title: kind.title,
                value: hydrationElectrolyteSummary.balanceState == .unknown
                    ? "Nothing logged today"
                    : "\(hydrationElectrolyteSummary.balanceState.title) · avg of 3 targets \(Int((electrolyteTargetProgress * 100).rounded()))%",
                actionTitle: "Add",
                actionLabel: "Add \(electrolyteStore.defaultPreset.title)",
                action: {
                    electrolyteStore.addPreset(electrolyteStore.defaultPreset)
                    AIscendHaptics.lightTap()
                },
                onOpen: { openQuickLog(.electrolytes) },
                identifier: "tracker-row-electrolytes"
            )
        case .calories:
            TrackingSummaryRow(
                symbol: kind.symbol,
                tint: RoutineHomePalette.nutrition,
                title: kind.title,
                value: !healthData.isAvailable ? "Apple Health isn’t available here"
                    : !healthData.isConnected ? "Apple Health not connected"
                    : "\(healthData.dietaryEnergyToday.map { "\(Int($0.rounded())) eaten" } ?? "No food in Health") · \(Int(healthData.totalEnergyBurnedToday.rounded())) burned kcal",
                actionTitle: healthData.isAvailable && !healthData.isConnected ? "Continue" : nil,
                actionLabel: "Connect Apple Health for calories",
                action: healthData.isAvailable && !healthData.isConnected ? connectHealthForCalories : nil,
                onOpen: { trackingDetail = .calories },
                identifier: "tracker-row-calories"
            )
        case .steps:
            TrackingSummaryRow(
                symbol: kind.symbol,
                tint: AIscendTheme.Colors.success,
                title: kind.title,
                // Health when connected, else the motion sensor.
                value: healthData.hasSteps ? "\(healthData.steps.formatted()) of \(healthData.stepGoal.formatted()) today"
                    : !healthData.isAvailable ? "Apple Health isn’t available here"
                    : "Apple Health not connected",
                actionTitle: healthData.isAvailable && !healthData.hasSteps ? "Continue" : nil,
                actionLabel: "Connect Apple Health for steps",
                action: healthData.isAvailable && !healthData.hasSteps ? { Task { await healthData.connect() } } : nil,
                onOpen: { trackingDetail = .steps },
                identifier: "tracker-row-steps"
            )
        case .gym:
            // Not offered (TrackerKind.isAvailable); an old stored layout can't reach here.
            EmptyView()
        }
    }

    private func connectHealthForCalories() {
        RoutineTodayAnalytics.track(.routineQuickLogOpened, routine: resolvedTodayRoutine, extra: ["tracker": "health_calories"])
        Task { await healthData.connect() }
    }

    /// Two sheets can't stack on this view, so a detail closes before the next one opens.
    private func afterClosingTrackingDetail(_ action: @escaping () -> Void) {
        guard trackingDetail != nil else { return action() }
        trackingDetail = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45, execute: action)
    }

    @ViewBuilder
    private func trackingDetailView(_ detail: TrackingDetail) -> some View {
        switch detail {
        case .sleep:
            RoutineDrillDownShell(title: "Sleep") {
                SleepTrackingCard(
                    store: sleepStore,
                    profileWakeMinutes: model.profile.lifestyle.wakeMinutes,
                    profileBedMinutes: model.profile.lifestyle.bedMinutes,
                    onOpenCoach: { afterClosingTrackingDetail(onOpenSleep) }
                )
            }
        case .calories:
            RoutineDrillDownShell(title: "Calories") {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                    RoutineHealthCaloriesRow(
                        isConnected: healthData.isConnected,
                        isAvailable: healthData.isAvailable,
                        eaten: Int((healthData.dietaryEnergyToday ?? 0).rounded()),
                        burned: Int(healthData.totalEnergyBurnedToday.rounded()),
                        onConnect: connectHealthForCalories
                    )
                    Text("Logging food in AIscend is coming soon. For now I show what Apple Health has.")
                        .routineText(.metadata)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .routineHomeCard()
            }
        case .steps:
            RoutineDrillDownShell(title: "Steps") {
                HealthStepInsightsCard()
            }
        case .progress:
            RoutineDrillDownShell(title: "Progress") {
                TrackingWeekCard(
                    days: routineWeekProgress,
                    routineActiveDays: weeklyPlanActivity.activeDays,
                    routineStepsDone: weeklyPlanActivity.totalDone,
                    trackerDays: trackerLoggingDays
                )
                honestProgressOverview
                if routineAnalyticsSnapshot.hasEnoughData {
                    RoutineConsistencyGraph(days: routineAnalyticsSnapshot.daySummaries)
                }
                routineAnalyticsEntryCard
                skinCareInsightCard
                routineLongTermProgressCard
            }
        case .rewards:
            let input = trackingMilestoneInput(routineActions: routineMaturitySnapshot.history.meaningfulActions)
            RoutineDrillDownShell(title: "Rewards") {
                LevelProgressCard(xpState: gamificationStore.xpState)
                TrackingMilestonesCard(
                    reached: TrackingMilestones.earned(input, celebrated: TrackingMilestoneLedger.celebrated(userID: authenticatedUserID)),
                    upcoming: TrackingMilestones.upcoming(input),
                    celebrating: celebratingMilestone,
                    onDismissCelebration: { withAnimation(AIscendTheme.Motion.soft) { celebratingMilestone = nil } }
                )
                Button { afterClosingTrackingDetail(onOpenConsistency) } label: {
                    AIscendButtonLabel(title: "Streaks & badges", leadingSymbol: "flame.fill")
                }
                .buttonStyle(AIscendButtonStyle(variant: .secondary))
                .accessibilityIdentifier("tracking-rewards-streaks")
            }
        }
    }

    /// Reaching the water target ticks the plan's hydration check, if today's plan has one.
    private func completeWaterPlanStep() {
        guard resolvedTodayRoutine.tasks.contains(where: { $0.id == "hydration-check" && !$0.isComplete }) else { return }
        completeTodayTask(byID: "hydration-check")
    }

    private var trackingGoals: [EntryOutcomeGoal] {
        var goals = CendiCompanionStore.shared.memory.focus.map { [$0] } ?? []
        for goal in CendiCompanionStore.onboardingGoals() where !goals.contains(goal) { goals.append(goal) }
        return goals
    }

    private var trackerLoggingDays: [TrackingConsistency.TrackerDays] {
        let keys = TrackingConsistency.dayKeys()
        let layout = TrackerLayout(stored: trackerLayoutStored)
        var rows = [TrackingConsistency.TrackerDays(title: "Sleep", days: TrackingConsistency.loggedDays(in: keys, loggedKeys: Set(sleepStore.entries.map(\.wakeDayKey))))]
        if layout.isVisible(.water) {
            let waterKeys = Set(hydrationStore.drinkLogsByDay.filter { !$0.value.isEmpty }.keys)
            rows.append(.init(title: "Water", days: TrackingConsistency.loggedDays(in: keys, loggedKeys: waterKeys)))
        }
        if layout.isVisible(.supplements), !supplementStore.active.isEmpty {
            rows.append(.init(title: "Supplements", days: TrackingConsistency.loggedDays(in: keys, loggedKeys: supplementStore.loggedDayKeys)))
        }
        return rows
    }

    private func trackingMilestoneInput(routineActions: Int) -> TrackingMilestoneInput {
        // Water target days over the last 60 days with logs; older days rarely change the count.
        let waterDays = hydrationStore.drinkLogsByDay.keys.sorted().suffix(60).filter { key in
            guard let date = TrackingDayKey.date(from: key) else { return false }
            return hydrationStore.hydrationSummary(for: date).hasReachedGoal
        }.count
        return TrackingMilestoneInput(
            sleepNightsLogged: sleepStore.entries.count,
            waterTargetDays: waterDays,
            supplementDaysLogged: supplementStore.loggedDayKeys.count,
            routineActions: routineActions
        )
    }

    private func evaluateMilestoneCelebration(_ reached: [TrackingMilestone]) {
        guard !reached.isEmpty else { return }
        let celebrated = TrackingMilestoneLedger.celebrated(userID: authenticatedUserID)
        if let milestone = TrackingMilestones.toCelebrate(reached: reached, celebrated: celebrated) {
            celebratingMilestone = milestone
            AnalyticsManager.logEvent("tracking_milestone_reached", parameters: ["milestone": milestone.id])
        }
        TrackingMilestoneLedger.mark(reached.map(\.id), userID: authenticatedUserID)
    }

    private func restartHistoryLine(_ maturity: RoutineMaturitySnapshot) -> String {
        var parts = ["\(maturity.history.meaningfulActions) routine steps done"]
        if !sleepStore.entries.isEmpty { parts.append("\(sleepStore.entries.count) nights logged") }
        if !supplementStore.logs.isEmpty { parts.append("\(supplementStore.logs.count) supplement entries") }
        return "Your history is safe: \(parts.joined(separator: ", ")). Nothing has been reset and there’s nothing to catch up on. Today starts from here."
    }

    private var restartChoices: [RestartGentlyChoice] {
        var choices: [RestartGentlyChoice] = []
        if let next = todayPlanSummary.items.first(where: \.isOpen) {
            choices.append(RestartGentlyChoice(id: "step", title: next.title, detail: "The next step in today’s plan.", symbol: "checkmark.circle"))
        }
        choices.append(RestartGentlyChoice(
            id: "water",
            title: "Log a glass of water",
            detail: "\(WaterUnitFormatter.format(ml: waterGlassMl, unit: WaterDisplayPreferences.load().unit)) into today’s bottle.",
            symbol: "drop.fill"
        ))
        choices.append(RestartGentlyChoice(
            id: "sleep",
            title: sleepStore.coach == nil ? "Plan tonight’s sleep" : "Check in on sleep",
            detail: sleepStore.coach == nil ? "Pick a wake time and I’ll suggest a bedtime." : "Log last night or look at tonight’s plan.",
            symbol: "moon.fill"
        ))
        if !supplementStore.active.isEmpty {
            choices.append(RestartGentlyChoice(id: "supplements", title: "Open my supplement log", detail: "Record anything you’ve taken today.", symbol: "pills.fill"))
        }
        return choices
    }

    private func finishRestartGently(focus: EntryOutcomeGoal?, shortVersion: Bool, choiceID: String) {
        restartGentlyDay = PlanDay.key(for: .now)
        if let focus, CendiCompanionStore.shared.memory.introCompleted {
            CendiCompanionStore.shared.completeIntro(focus: focus)
        }
        if shortVersion != todayPlanStore.isShortVersion(on: todayDateKey) { toggleShortVersion() }
        // The growth system's own fresh start discards stale backlog; history stays.
        if let userID = authenticatedUserID, growthJourneyCoordinator.newChapterOffer?.shouldOffer == true {
            Task { _ = try? await growthJourneyCoordinator.startNewChapter(userID: userID, goals: [], reason: "restart_gently") }
        }
        AnalyticsManager.logEvent("restart_gently_completed", parameters: ["choice": choiceID, "short_version": shortVersion])
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            switch choiceID {
            case "step": withAnimation(AIscendTheme.Motion.reveal) { selectedTab = .today }
            case "water": addWaterGlass()
            case "sleep": onOpenSleep()
            case "supplements": onOpenSupplements()
            default: break
            }
        }
    }

    private var skinCareInsightCard: some View {
        let morning = skinCareSessionSection(for: .morning)
        let evening = skinCareSessionSection(for: .evening)
        let streak = scanRoutineTaskStore.genericSkinCareCompletion.currentStreak
        let longest = scanRoutineTaskStore.genericSkinCareCompletion.longestStreak

        return VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            RoutineHomeSectionTitle(title: "Skin care", detail: streak > 0 ? "\(streak)d streak" : nil)

            HStack(spacing: AIscendTheme.Spacing.small) {
                progressMetric("Morning today", "\(morning.completedCount)/\(morning.steps.count)")
                progressMetric("Evening today", "\(evening.completedCount)/\(evening.steps.count)")
                progressMetric("Best streak", "\(max(longest, streak))d")
            }

            Text(skinCarePriorityHighlight.map { "Priority from your scan: \($0.title). \($0.detail)" }
                ?? "Finishing both sessions on the same day extends your skin care streak.")
                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .routineHomeCard(padding: AIscendTheme.Spacing.mediumLarge)
    }

    private var routineLongTermProgressCard: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(routineMaturitySnapshot.phase.userFacingTitle)
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                    Text("Long-term momentum")
                        .aiscendTextStyle(.cardTitle)
                }
                Spacer()
                Text("DAY \(routineMaturitySnapshot.journeyDay)")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
            }

            ViewThatFits(in: .horizontal) {
                HStack(spacing: AIscendTheme.Spacing.small) {
                    progressMetric("90-day", "\(Int((routineMaturitySnapshot.ninetyDayStatistics.adherence * 100).rounded()))%")
                    progressMetric("Actions (all time)", "\(routineMaturitySnapshot.history.meaningfulActions)")
                    progressMetric("Next check", routineMaturitySnapshot.nextCheckDate.formatted(.dateTime.weekday(.abbreviated)))
                }
                VStack(spacing: AIscendTheme.Spacing.small) {
                    progressMetric("90-day adherence", "\(Int((routineMaturitySnapshot.ninetyDayStatistics.adherence * 100).rounded()))%")
                    progressMetric("Actions (all time)", "\(routineMaturitySnapshot.history.meaningfulActions)")
                    progressMetric("Next check", routineMaturitySnapshot.nextCheckDate.formatted(.dateTime.weekday(.abbreviated)))
                }
            }
        }
        .routineHomeCard(padding: AIscendTheme.Spacing.mediumLarge)
    }

    private func progressMetric(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(value)
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .monospacedDigit()
            Text(title)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
        }
        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
        .padding(.horizontal, AIscendTheme.Spacing.small)
        .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    @ViewBuilder
    private func routinePlanDetail(_ detail: RoutinePlanDetail) -> some View {
        RoutineDrillDownShell(
            title: detail == .daily ? "Daily Plan" : detail == .skinCare ? "Skin Care" : "Weekly Plan"
        ) {
            switch detail {
            case .daily:
                fullDailyPlanContent
            case .skinCare:
                skinCareRoutineTab
            case .weekly:
                weeklyRoutineTab
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private var fullDailyPlanContent: some View {
        LazyVStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            routineWeekStrip
            RoutineSimpleProgressCard(
                title: "Daily Progress",
                subtitle: dailyProgressSubtitle,
                progress: combinedRoutineProgress,
                percentText: "\(Int((combinedRoutineProgress * 100).rounded()))%",
                accent: .sky
            )
            RoutineSectionJumpBar(
                items: dailyDisplaySections.map(RoutineSectionJumpItem.init(section:)),
                selectedID: selectedDailyDisplaySection?.id
            ) { selectedDailySectionID = $0 }
            if let section = selectedDailyDisplaySection {
                RoutineDisplaySectionCard(section: section) { step in
                    handleRoutineDisplayStep(step)
                }
            }
            if !isPremium && goalAdaptedDailySections.count > availableDailyRoutineSections.count {
                routinePremiumGate(
                    feature: .dailyRoutineAdvanced,
                    source: "routine-daily-advanced",
                    eyebrow: "Premium daily stack",
                    title: "Unlock the rest of Daily",
                    subtitle: "Premium opens the remaining daily sections and deeper habit structure.",
                    symbol: "lock.shield.fill",
                    accent: .sky
                )
            }
        }
    }

    @ViewBuilder
    private func routineQuickLog(_ destination: RoutineQuickLogDestination) -> some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                Group {
                    switch destination {
                    case .hydration:
                        hydrationTrackerCard
                    case .electrolytes:
                        electrolyteTrackerCard
                    }
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, AIscendTheme.Spacing.medium)
                .padding(.bottom, AIscendTheme.Spacing.xxLarge)
            }
            .navigationTitle(destination == .hydration ? "Hydration" : "Electrolytes")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(isPresented: $showingElectrolytesFromHydration) {
                ScrollView(showsIndicators: false) {
                    electrolyteTrackerCard
                        .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                        .padding(.vertical, AIscendTheme.Spacing.medium)
                }
                .navigationTitle("Electrolytes")
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private var routinePersonalisationSection: some View {
        PersonalisedInsightSection(
            insights: personalisationInsights,
            suggestions: routineSuggestions,
            notificationState: notificationManager.authorizationState,
            onApply: applyRoutineSuggestion,
            onDismiss: dismissRoutineSuggestion,
            onEnableReminders: enableRoutineReminderSuggestion
        )
    }

    private func selectedDisplaySection(
        in sections: [RoutineDisplaySection],
        selectedID: String?
    ) -> RoutineDisplaySection? {
        if let selectedID, let section = sections.first(where: { $0.id == selectedID }) {
            return section
        }

        return sections.first
    }

    private func routineDisplaySection(_ section: RoutineSection) -> RoutineDisplaySection {
        RoutineDisplaySection(
            id: "routine-\(section.id)",
            title: section.title,
            subtitle: section.subtitle,
            cadence: "Daily",
            symbol: section.steps.first?.symbol ?? "checklist",
            accent: section.accent,
            steps: section.steps.map { step in
                RoutineDisplayStep(
                    id: step.id,
                    title: step.title,
                    detail: step.detail,
                    symbol: step.symbol,
                    accent: step.accent,
                    isComplete: step.isComplete,
                    action: .routineStep(step, section)
                )
            }
        )
    }

    private var weeklyReviewDisplaySection: RoutineDisplaySection {
        RoutineDisplaySection(
            id: "weekly-review",
            title: "Review",
            subtitle: "Weekly checks, kept short and confirmable.",
            cadence: "Weekly",
            symbol: "calendar.badge.clock",
            accent: .dawn,
            steps: [
                weeklyDisplayStep(
                    id: "progress-photo-review",
                    title: "Progress photo review",
                    detail: "Compare lighting, angles, and notes once this week.",
                    symbol: "photo.on.rectangle.angled",
                    accent: .sky
                ),
                weeklyDisplayStep(
                    id: "de-puff-reset",
                    title: "De-puff reset",
                    detail: "Pick one lower-sodium, higher-potassium day if the week ran heavy.",
                    symbol: "leaf.fill",
                    accent: .mint
                ),
                weeklyDisplayStep(
                    id: "routine-tune-up",
                    title: "Routine tune-up",
                    detail: "Adjust your anchors around what actually happened this week.",
                    symbol: "slider.horizontal.3",
                    accent: .dawn
                )
            ]
        )
    }

    private func weeklyDisplayStep(
        id: String,
        title: String,
        detail: String,
        symbol: String,
        accent: RoutineAccent
    ) -> RoutineDisplayStep {
        let completionKey = weeklyCompletionKey(for: id)
        return RoutineDisplayStep(
            id: completionKey,
            title: title,
            detail: detail,
            symbol: symbol,
            accent: accent,
            isComplete: completedWeeklyRoutineStepIDs().contains(completionKey),
            action: .weeklyStatic(completionKey)
        )
    }

    private func handleRoutineDisplayStep(
        _ step: RoutineDisplayStep,
        providesFeedback: Bool = true
    ) {
        switch step.action {
        case .routineStep(let routineStep, let section):
            toggleRoutineStep(routineStep, section: section, providesFeedback: providesFeedback)
        case .scanTask(let task):
            toggleScanGeneratedTask(task, providesFeedback: providesFeedback)
        case .weeklyStatic(let completionKey):
            toggleWeeklyRoutineStep(completionKey)
        }
    }

    private func weeklyCompletionKey(for id: String) -> String {
        let weekKey = ScanGeneratedRoutineTask.currentWeekDateKeys().first ?? ScanGeneratedRoutineTask.todayKey()
        return "\(weekKey)|\(id)"
    }

    private func completedWeeklyRoutineStepIDs() -> Set<String> {
        Set(
            completedWeeklyRoutineStepIDsData
                .split(separator: "\n")
                .map(String.init)
        )
    }

    private func storeCompletedWeeklyRoutineStepIDs(_ ids: Set<String>) {
        completedWeeklyRoutineStepIDsData = ids.sorted().suffix(300).joined(separator: "\n")
    }

    private func toggleWeeklyRoutineStep(_ completionKey: String) {
        var completedIDs = completedWeeklyRoutineStepIDs()
        let wasComplete = completedIDs.contains(completionKey)

        if wasComplete {
            completedIDs.remove(completionKey)
            AIscendHaptics.selection()
            playRoutineSound(.undo)
        } else {
            completedIDs.insert(completionKey)
            playRoutineCompletionFeedback(accent: .sky)
        }

        storeCompletedWeeklyRoutineStepIDs(completedIDs)
    }

    private var routineAnalyticsEntryCard: some View {
        TrackingSummaryRow(
            symbol: "chart.xyaxis.line",
            tint: AIscendTheme.Colors.accentGlow,
            title: "Routine analytics",
            value: "This week: \(Int((routineAnalyticsSnapshot.weeklySummary.completionRate * 100).rounded()))% of plan done",
            // The engine's empty text says "unlock"; nothing is locked, so it's only shown with data.
            detail: routineAnalyticsSnapshot.hasEnoughData ? routineAnalyticsSnapshot.insightText : nil,
            onOpen: {
                AIscendHaptics.mediumImpact()
                playRoutineSound(.selection)
                afterClosingTrackingDetail { showingRoutineAnalytics = true }
            },
            identifier: "tracking-open-analytics"
        )
        .routineHomeCard(padding: 0)
    }

    private func routinePremiumGate(
        feature: AIScendPremiumFeature,
        source: String,
        eyebrow: String,
        title: String,
        subtitle: String,
        symbol: String,
        accent: RoutineAccent
    ) -> some View {
        Button {
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
            onRequestPremiumFeature(feature, source)
        } label: {
            HStack(alignment: .center, spacing: AIscendTheme.Spacing.medium) {
                AIscendIconOrb(symbol: symbol, accent: accent, size: 56)

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                    AIscendBadge(title: eyebrow, symbol: "lock.fill", style: .accent)

                    Text(title)
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .multilineTextAlignment(.leading)

                    Text(subtitle)
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                        .multilineTextAlignment(.leading)
                }

                Spacer(minLength: 0)

                Image(systemName: "arrow.up.right")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
            }
            .padding(AIscendTheme.Spacing.large)
            .background(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.extraLarge, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                AIscendTheme.Colors.cardGradientStart.opacity(0.98),
                                AIscendTheme.Colors.accentDeep.opacity(0.32),
                                AIscendTheme.Colors.cardGradientEnd.opacity(0.98)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.extraLarge, style: .continuous)
                    .stroke(AIscendTheme.Colors.accentGlow.opacity(0.26), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private var skinCareRoutineTab: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            VStack(alignment: .leading, spacing: 2) {
                Text(skinCareTodayDateLabel)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)

                Text(skinCareCompletionSummary)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
            }

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                ForEach(skinCareRoutineSections.filter { $0.id != "skincare-insights" && !$0.steps.isEmpty }) { section in
                    RoutineProtocolSection(title: section.title, steps: section.steps) { step in
                        toggleSkinCareStep(step, section: section)
                    }
                }
            }

            if let highlight = skinCarePriorityHighlight {
                Divider().overlay(AIscendTheme.Colors.borderSubtle)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Priority")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)

                    Text(highlight.title)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)

                    Text(highlight.detail)
                        .font(.system(size: 13, weight: .regular))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var weeklyRoutineTab: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            routineWeekStrip

            RoutineSimpleProgressCard(
                title: "Weekly Progress",
                subtitle: weeklyProgressSubtitle,
                progress: routineAnalyticsSnapshot.weeklySummary.completionRate,
                percentText: "\(Int((routineAnalyticsSnapshot.weeklySummary.completionRate * 100).rounded()))%",
                accent: .dawn
            )

            RoutineSectionJumpBar(
                items: weeklyNavigationItems,
                selectedID: selectedWeeklySectionID ?? weeklyNavigationItems.first?.id
            ) { id in
                selectedWeeklySectionID = id
            }

            switch selectedWeeklySectionID ?? weeklyNavigationItems.first?.id {
            case .some("weekly-analytics"):
                RoutineConsistencyGraph(days: routineAnalyticsSnapshot.daySummaries)
                RoutineCompletionHeatmap(days: routineAnalyticsSnapshot.daySummaries)
                weeklyHabitInsightStack
                HabitCategoryBreakdownView(stats: routineAnalyticsSnapshot.categoryStats)
            case .some("weekly-actions"):
                Button(action: onOpenCheckIn) {
                    AIscendButtonLabel(
                        title: dailyCheckInStore.hasCheckedInToday ? "Review Daily Check-In" : "Complete Daily Check-In",
                        leadingSymbol: "calendar.badge.checkmark"
                    )
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))

                Button(action: onRefine) {
                    AIscendButtonLabel(title: "Refine Plan", leadingSymbol: "slider.horizontal.3")
                }
                .buttonStyle(AIscendButtonStyle(variant: .secondary))
            default:
                if let section = selectedWeeklyDisplaySection {
                    RoutineDisplaySectionCard(section: section) { step in
                        handleRoutineDisplayStep(step)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var weeklyHabitInsightStack: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            if let best = routineAnalyticsSnapshot.weeklySummary.bestHabit {
                HabitInsightCard(
                    title: "\(best.title) is your strongest lane",
                    detail: "Keep this setup stable. It is the clearest consistency signal in this week's routine.",
                    category: best,
                    accent: .mint
                )
            }

            if let weakest = routineAnalyticsSnapshot.weeklySummary.weakestArea {
                HabitInsightCard(
                    title: "\(weakest.title) needs less friction",
                    detail: "Try an earlier time, shorter version, or reminder before you change the whole routine.",
                    category: weakest,
                    accent: .sky
                )
            }
        }
    }

    private var hydrationTrackerCard: some View {
        HydrationTrackingView(
            store: hydrationStore,
            electrolyteStore: electrolyteStore,
            onOpenElectrolytes: { showingElectrolytesFromHydration = true },
            onOpenChat: onOpenHydrationChat,
            waterReminderEnabled: reminderStore.preferences.waterEnabled,
            onSetWaterReminder: setWaterReminder,
            onReachedTarget: completeWaterPlanStep
        )
    }

    private var electrolyteTrackerCard: some View {
        ElectrolyteTrackingView(
            store: electrolyteStore,
            onOpenChat: onOpenHydrationChat
        )
    }

    /// Average of sodium, potassium and magnesium against today's (activity-adjusted) targets.
    private var electrolyteProgress: Double {
        let summary = hydrationElectrolyteSummary
        return summary.targets.overallProgress(
            sodiumMg: summary.totalSodiumMg,
            potassiumMg: summary.totalPotassiumMg,
            magnesiumMg: summary.totalMagnesiumMg
        )
    }

    private func scanGeneratedRoutineGroupedSections(
        allowedFrequencies: Set<ScanRoutineTaskFrequency>? = nil,
        allowedCategoryKeys: Set<String>? = nil
    ) -> some View {
        let sections = scanRoutineTaskStore.groupedSections.compactMap { section in
            filteredScanGeneratedSection(
                section,
                allowedFrequencies: allowedFrequencies,
                allowedCategoryKeys: allowedCategoryKeys
            )
        }

        return VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            if sections.isEmpty {
                scanGeneratedEmptyState
            } else {
                ForEach(sections) { section in
                    scanGeneratedMainSection(section)
                }
            }
        }
    }

    private func filteredScanGeneratedSection(
        _ section: ScanGeneratedRoutineMainSection,
        allowedFrequencies: Set<ScanRoutineTaskFrequency>?,
        allowedCategoryKeys: Set<String>?
    ) -> ScanGeneratedRoutineMainSection? {
        if let allowedFrequencies, !allowedFrequencies.contains(section.frequency) {
            return nil
        }

        let categoryGroups = section.categoryGroups.filter { group in
            guard let allowedCategoryKeys else {
                return true
            }

            return allowedCategoryKeys.contains(group.categoryKey)
        }

        guard !categoryGroups.isEmpty else {
            return nil
        }

        return ScanGeneratedRoutineMainSection(
            id: section.id,
            title: section.title,
            subtitle: section.subtitle,
            frequency: section.frequency,
            categoryGroups: categoryGroups
        )
    }

    private func scanGeneratedMainSection(_ section: ScanGeneratedRoutineMainSection) -> some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            scanGeneratedSectionHeader(
                title: section.title,
                subtitle: section.subtitle,
                symbol: scanGeneratedSymbol(for: section.frequency),
                accent: scanGeneratedAccent(for: section.frequency)
            )

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                ForEach(section.categoryGroups) { group in
                    scanGeneratedCategoryGroup(group)
                }
            }
        }
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel(.elevated)
    }

    private func scanGeneratedCategoryGroup(_ group: ScanGeneratedRoutineCategoryGroup) -> some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(spacing: AIscendTheme.Spacing.small) {
                Image(systemName: group.icon)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(group.accent.tint)
                    .frame(width: 24, height: 24)
                    .background(
                        Circle()
                            .fill(group.accent.tint.opacity(0.14))
                    )

                Text(group.title)
                    .aiscendTextStyle(.cardTitle)
            }

            VStack(spacing: AIscendTheme.Spacing.small) {
                ForEach(group.tasks) { task in
                    ScanGeneratedRoutineCard(task: task) {
                        toggleScanGeneratedTask(task)
                    }
                }

                ForEach(group.recommendations) { recommendation in
                    ScanGeneratedRecommendationCard(recommendation: recommendation)
                }
            }
        }
    }

    private func scanGeneratedSymbol(for frequency: ScanRoutineTaskFrequency) -> String {
        switch frequency {
        case .am:
            "sun.max.fill"
        case .pm:
            "moon.stars.fill"
        case .daily:
            "calendar.badge.checkmark"
        case .weekly:
            "calendar.badge.clock"
        case .insight:
            "sparkles.rectangle.stack.fill"
        }
    }

    private func scanGeneratedAccent(for frequency: ScanRoutineTaskFrequency) -> RoutineAccent {
        switch frequency {
        case .am, .pm, .daily:
            .mint
        case .weekly:
            .dawn
        case .insight:
            .sky
        }
    }

    private func scanGeneratedSectionHeader(
        title: String,
        subtitle: String,
        symbol: String,
        accent: RoutineAccent
    ) -> some View {
        HStack(alignment: .center, spacing: AIscendTheme.Spacing.medium) {
            AIscendIconOrb(symbol: symbol, accent: accent, size: 42)

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                Text(title)
                    .aiscendTextStyle(.cardTitle)

                Text(subtitle)
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var scanGeneratedEmptyState: some View {
        Text("Complete a scan to generate your personalised routine.")
            .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(AIscendTheme.Spacing.medium)
            .background(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                    .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.42))
            )
            .overlay(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                    .stroke(AIscendTheme.Colors.accentGlow.opacity(0.16), lineWidth: 1)
            )
    }

    private func toggleSkinCareStep(_ step: SkinCareSimpleStep, section: SkinCareSimpleSection) {
        guard let completionKey = step.completionKey else {
            return
        }

        guard let task = step.sourceTask else {
            toggleGenericSkinCareStep(step, completionKey: completionKey)
            return
        }

        let wasComplete = step.isComplete
        let routineStep = RoutineStep(
            id: step.id,
            title: step.title,
            detail: step.detail,
            symbol: step.symbol,
            accent: step.accent,
            isComplete: !wasComplete
        )
        let routineSection = RoutineSection(
            id: section.id,
            title: section.title,
            subtitle: section.subtitle,
            accent: section.accent,
            steps: section.steps.map {
                RoutineStep(
                    id: $0.id,
                    title: $0.title,
                    detail: $0.detail,
                    symbol: $0.symbol,
                    accent: $0.accent,
                    isComplete: $0.id == step.id ? !wasComplete : $0.isComplete
                )
            }
        )

        if wasComplete {
            var completedIDs = completedSkinCareStepIDs()
            completedIDs.remove(completionKey)
            storeCompletedSkinCareStepIDs(completedIDs)
            routineIntelligenceStore.recordSkippedOrRemoved(step: routineStep, section: routineSection)
            AIscendHaptics.selection()
            playRoutineSound(.undo)
            syncSkinCareSourceTask(task, from: section, completedIDs: completedIDs)
            badgeManager.recordRoutineProgress(
                progress: combinedRoutineProgress,
                streak: dailyCheckInStore.snapshot.currentStreak
            )
            NotificationCenter.default.post(name: .aiscendRoutineStateChanged, object: nil)
            return
        }

        // Saved locally first, so the step is done the moment it's ticked. The growth
        // call below only awards XP and syncs; it dedupes a same-day redo after an undo,
        // which used to leave the step unticked.
        var completedIDs = completedSkinCareStepIDs()
        guard !completedIDs.contains(completionKey) else { return }
        completedIDs.insert(completionKey)
        storeCompletedSkinCareStepIDs(completedIDs)
        routineIntelligenceStore.recordCompletion(step: routineStep, section: routineSection)
        playRoutineCompletionFeedback(accent: step.accent)
        syncSkinCareSourceTask(task, from: section, completedIDs: completedIDs)
        badgeManager.recordRoutineProgress(
            progress: combinedRoutineProgress,
            streak: dailyCheckInStore.snapshot.currentStreak
        )
        NotificationCenter.default.post(name: .aiscendRoutineStateChanged, object: nil)

        let action = growthAction(from: routineStep, section: routineSection, sectionIndex: 1)
        Task {
            await completeGrowthAction(action, sourceSurface: "routine_skin_care") { _ in
                let result = gamificationStore.completeRoutineItem(
                    stepID: step.id,
                    title: step.title,
                    completedCount: combinedCompletedRoutineCount,
                    totalCount: combinedRoutineCount,
                    streakSnapshot: dailyCheckInStore.snapshot
                )
                return result.xpEvents.reduce(0) { $0 + $1.awardedXP }
            }
        }
    }

    private func toggleGenericSkinCareStep(_ step: SkinCareSimpleStep, completionKey: String) {
        var completedIDs = completedSkinCareStepIDs()
        let wasComplete = completedIDs.contains(completionKey)

        if wasComplete {
            completedIDs.remove(completionKey)
        } else {
            completedIDs.insert(completionKey)
        }

        storeCompletedSkinCareStepIDs(completedIDs)
        AIscendHaptics.selection()

        if wasComplete {
            playRoutineSound(.undo)
        } else {
            playRoutineCompletionFeedback(accent: step.accent)
        }

        badgeManager.recordRoutineProgress(
            progress: combinedRoutineProgress,
            streak: dailyCheckInStore.snapshot.currentStreak
        )
        NotificationCenter.default.post(name: .aiscendRoutineStateChanged, object: nil)
        persistGenericSkinCareCompletion(completedIDs)
    }

    private func persistGenericSkinCareCompletion(_ completedIDs: Set<String>) {
        guard authenticatedUserID != nil else {
            return
        }

        let todayKey = ScanGeneratedRoutineTask.todayKey()
        let todaysStepKeys = (skinCareSessionSection(for: .morning).steps + skinCareSessionSection(for: .evening).steps)
            .filter { !$0.isGenerated }
            .compactMap(\.completionKey)
        let allCompleteToday = !todaysStepKeys.isEmpty && todaysStepKeys.allSatisfy { completedIDs.contains($0) }

        var state = scanRoutineTaskStore.genericSkinCareCompletion
        state.dateKey = todayKey
        state.completedStepIDs = completedIDs.filter { $0.hasSuffix("|\(todayKey)") }.sorted()

        if allCompleteToday, state.lastCompletedDateKey != todayKey {
            let calendar = Calendar.current
            let today = calendar.startOfDay(for: .now)
            if let yesterday = calendar.date(byAdding: .day, value: -1, to: today),
               state.lastCompletedDateKey == RoutineDateKey.value(for: yesterday) {
                state.currentStreak += 1
            } else {
                state.currentStreak = 1
            }
            state.longestStreak = max(state.longestStreak, state.currentStreak)
            state.lastCompletedDateKey = todayKey
        }

        Task {
            await scanRoutineTaskStore.setGenericSkinCareCompletion(state)
        }
    }

    private func reconcileGenericSkinCareCompletion() {
        let remoteState = scanRoutineTaskStore.genericSkinCareCompletion
        guard remoteState.dateKey == ScanGeneratedRoutineTask.todayKey(), !remoteState.completedStepIDs.isEmpty else {
            return
        }

        var completedIDs = completedSkinCareStepIDs()
        let countBefore = completedIDs.count
        completedIDs.formUnion(remoteState.completedStepIDs)
        guard completedIDs.count != countBefore else {
            return
        }

        storeCompletedSkinCareStepIDs(completedIDs)
    }

    private func syncSkinCareSourceTask(
        _ task: ScanGeneratedRoutineTask,
        from section: SkinCareSimpleSection,
        completedIDs: Set<String>
    ) {
        let sourceStepKeys = section.steps
            .filter { $0.sourceTask?.id == task.id }
            .compactMap(\.completionKey)
        let shouldCompleteTask = !sourceStepKeys.isEmpty && sourceStepKeys.allSatisfy { completedIDs.contains($0) }

        guard shouldCompleteTask != task.isCompleteForCurrentCadence else {
            return
        }

        Task {
            _ = await scanRoutineTaskStore.toggleCompletion(task)
        }
    }

    private func toggleScanGeneratedTask(
        _ task: ScanGeneratedRoutineTask,
        providesFeedback: Bool = true
    ) {
        let wasComplete = task.isCompleteForCurrentCadence

        Task {
            let step = task.routineStep
            let section = RoutineSection(
                id: "scan-generated-\(task.category.rawValue)",
                title: task.category.title,
                subtitle: "Generated from scan",
                accent: task.accent,
                steps: [step]
            )

            if wasComplete {
                let updatedTask = await scanRoutineTaskStore.toggleCompletion(task)
                routineIntelligenceStore.recordSkippedOrRemoved(step: updatedTask.routineStep, section: section)
                AIscendHaptics.selection()
                playRoutineSound(.undo)
                badgeManager.recordRoutineProgress(
                    progress: combinedRoutineProgress,
                    streak: dailyCheckInStore.snapshot.currentStreak
                )
                NotificationCenter.default.post(name: .aiscendRoutineStateChanged, object: nil)
                return
            }

            let action = growthAction(from: step, section: section, sectionIndex: 1)
            await completeGrowthAction(action, sourceSurface: "routine_scan_generated") { _ in
                let updatedTask = await scanRoutineTaskStore.toggleCompletion(task)
                let completedStep = updatedTask.routineStep
                routineIntelligenceStore.recordCompletion(step: completedStep, section: section)
                let result = gamificationStore.completeRoutineItem(
                    stepID: updatedTask.id,
                    title: updatedTask.title,
                    completedCount: combinedCompletedRoutineCount,
                    totalCount: combinedRoutineCount,
                    streakSnapshot: dailyCheckInStore.snapshot
                )
                if providesFeedback {
                    playRoutineCompletionFeedback(accent: updatedTask.accent)
                }
                badgeManager.recordRoutineProgress(
                    progress: combinedRoutineProgress,
                    streak: dailyCheckInStore.snapshot.currentStreak
                )
                NotificationCenter.default.post(name: .aiscendRoutineStateChanged, object: nil)
                return result.xpEvents.reduce(0) { $0 + $1.awardedXP }
            }
        }
    }

    private var combinedCompletedRoutineCount: Int {
        model.completedRoutineCount
        + generatedSkinCareSteps.filter(\.isComplete).count
    }

    private var combinedRoutineCount: Int {
        model.totalRoutineCount + generatedSkinCareSteps.count
    }

    private var generatedSkinCareSteps: [SkinCareSimpleStep] {
        skinCareRoutineSections
            .flatMap(\.steps)
            .filter(\.isGenerated)
    }

    private var combinedRoutineProgress: Double {
        guard combinedRoutineCount > 0 else {
            return 0
        }

        return Double(combinedCompletedRoutineCount) / Double(combinedRoutineCount)
    }

    private func sectionProgress(_ section: RoutineSection) -> Double {
        guard !section.steps.isEmpty else {
            return 0
        }

        return Double(section.steps.filter(\.isComplete).count) / Double(section.steps.count)
    }

    private func goalAdaptationScore(for section: RoutineSection) -> Int {
        section.steps.reduce(0) { score, step in
            let category = RoutineAnalyticsEngine.category(for: step, section: section)
            return score + (activeRoutineGoals.contains(category.goal) ? 1 : 0)
        }
    }

    private func adaptiveDifficulty(for step: RoutineStep, section: RoutineSection) -> RoutineDifficultyLevel {
        let category = RoutineAnalyticsEngine.category(for: step, section: section)
        let base = RoutineDifficultyLevel.inferred(stepID: step.id, category: category)

        if let stat = routineAnalyticsSnapshot.categoryStats.first(where: { $0.category == category }),
           stat.expected >= 2 {
            if stat.completionRate < 0.45 {
                return .beginner
            }

            if stat.completionRate >= 0.78 {
                return .advanced
            }
        }

        if activeRoutineGoals.contains(category.goal), base == .beginner {
            return .standard
        }

        return base
    }

    private func playRoutineSound(_ sound: AIscendRoutineFeedbackSound) {
        sound.play(enabled: routineIntelligenceStore.isSoundFeedbackEnabled)
    }

    private func playRoutineCompletionFeedback(accent: RoutineAccent) {
        let preferences = RoutineFeedbackPreferences.standard(
            soundEnabled: routineIntelligenceStore.isSoundFeedbackEnabled
        )
        if combinedRoutineProgress >= 1 {
            RoutineFeedbackService.routineComplete(preferences: preferences)
            showRoutineCompletionConfetti(accent: accent)
        } else {
            RoutineFeedbackService.taskComplete(preferences: preferences)
        }
    }

    private func showRoutineCompletionConfetti(accent: RoutineAccent) {
        guard !reduceMotion else {
            return
        }

        let event = RoutineCompletionConfettiEvent(accent: accent)
        withAnimation(.easeOut(duration: 0.12)) {
            routineConfettiEvent = event
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
            guard routineConfettiEvent?.id == event.id else {
                return
            }

            withAnimation(.easeOut(duration: 0.2)) {
                routineConfettiEvent = nil
            }
        }
    }

    private func routineChecklistRow(_ step: RoutineStep, section: RoutineSection) -> some View {
        let category = RoutineAnalyticsEngine.category(for: step, section: section)

        return PremiumRoutineCard(
            step: step,
            category: category,
            difficulty: adaptiveDifficulty(for: step, section: section),
            estimatedMinutes: RoutineDurationEstimator.estimatedDuration(for: step.id, category: category),
            xpReward: XPSystem.baseXP(forRoutineItemID: step.id)
        ) {
            toggleRoutineStep(step, section: section)
        }
    }

    private func toggleRoutineStep(
        _ step: RoutineStep,
        section: RoutineSection,
        providesFeedback: Bool = true
    ) {
        let wasComplete = step.isComplete
        if wasComplete {
            withAnimation(AIscendTheme.Motion.reveal) {
                model.toggleStep(step.id)
            }
            routineIntelligenceStore.recordSkippedOrRemoved(step: step, section: section)
            AIscendHaptics.selection()
            playRoutineSound(.undo)
            badgeManager.recordRoutineProgress(
                progress: combinedRoutineProgress,
                streak: dailyCheckInStore.snapshot.currentStreak
            )
            NotificationCenter.default.post(name: .aiscendRoutineStateChanged, object: nil)
            return
        }

        let sectionIndex = model.dailyRoutineSections.firstIndex(where: { $0.id == section.id }) ?? 1
        let action = growthAction(from: step, section: section, sectionIndex: sectionIndex)
        Task {
            await completeGrowthAction(action, sourceSurface: "routine_daily") { _ in
                guard model.dailyRoutineSections
                    .flatMap(\.steps)
                    .first(where: { $0.id == step.id })?.isComplete != true
                else { return 0 }
                withAnimation(AIscendTheme.Motion.reveal) {
                    model.toggleStep(step.id)
                }
                routineIntelligenceStore.recordCompletion(step: step, section: section)
                let result = gamificationStore.completeRoutineItem(
                    stepID: step.id,
                    title: step.title,
                    completedCount: combinedCompletedRoutineCount,
                    totalCount: combinedRoutineCount,
                    streakSnapshot: dailyCheckInStore.snapshot
                )
                if providesFeedback {
                    playRoutineCompletionFeedback(accent: step.accent)
                }
                badgeManager.recordRoutineProgress(
                    progress: combinedRoutineProgress,
                    streak: dailyCheckInStore.snapshot.currentStreak
                )
                NotificationCenter.default.post(name: .aiscendRoutineStateChanged, object: nil)
                return result.xpEvents.reduce(0) { $0 + $1.awardedXP }
            }
        }
    }

    private func growthAction(
        from step: RoutineStep,
        section: RoutineSection,
        sectionIndex: Int
    ) -> GrowthAction {
        NextMoveRoutineAdapter.action(
            from: step,
            section: section,
            sectionIndex: sectionIndex,
            userID: authenticatedUserID ?? "signed-out",
            timeZoneIdentifier: TimeZone.current.identifier
        )
    }

    private func completeGrowthAction(
        _ action: GrowthAction,
        sourceSurface: String,
        projectLocal: @MainActor @Sendable (GrowthActionCompletion) async throws -> Int
    ) async {
        guard let userID = authenticatedUserID, !userID.isEmpty else { return }
        let timeZoneIdentifier = GrowthCalendar.validatedTimeZoneIdentifier(TimeZone.current.identifier)
        let now = Date.now
        let dateKey = GrowthCalendar(timeZoneIdentifier: timeZoneIdentifier).dateKey(for: now)
        let request = GrowthCompletionRequest(
            userID: userID,
            action: action,
            planID: dateKey,
            plannedOpportunityID: action.extensionData["plannedOpportunityID"],
            timeZoneIdentifier: timeZoneIdentifier,
            timestamp: now,
            mode: .full,
            initiatedFromPushNotification: false,
            initiatedUnprompted: true,
            appOpenedAt: nil,
            sourceSurface: sourceSurface,
            outcomeMetadata: ["routine_step_id": action.extensionData["routineStepID"] ?? action.id],
            xpGained: nil
        )

        do {
            let outcome = try await GrowthCompletionCoordinator.shared.complete(
                request,
                service: growthSystemService,
                projectLocal: projectLocal
            )
            if let canonicalTotalXP = outcome.canonicalTotalXP {
                gamificationStore.reconcileCanonicalGrowthXP(confirmedTotalXP: canonicalTotalXP)
            }
            if outcome.didProjectLocally {
                notificationManager.cancelIntelligentNotification(opportunityID: request.idempotencyKey)
                notificationManager.cancelIntelligentNotification(opportunityID: action.id)
            }
            await growthJourneyCoordinator.reconcile(
                trigger: .completion,
                userID: userID,
                service: growthSystemService,
                notificationManager: notificationManager,
                gamificationStore: gamificationStore,
                currentActions: [action],
                now: now,
                timeZoneIdentifier: timeZoneIdentifier
            )
        } catch {
            #if DEBUG
            print("AIscend routine Growth completion failed:", error.localizedDescription)
            #endif
        }
    }

    private func applyRoutineSuggestion(_ suggestion: RoutineSuggestion) {
        routineIntelligenceStore.applySuggestion(suggestion)
        AIscendHaptics.success()
        playRoutineSound(.apply)
    }

    private func dismissRoutineSuggestion(_ suggestion: RoutineSuggestion) {
        routineIntelligenceStore.dismissSuggestion(suggestion)
        AIscendHaptics.selection()
        playRoutineSound(.selection)
    }

    private func enableRoutineReminderSuggestion(_ suggestion: RoutineSuggestion) {
        Task {
            let schedule = smartRoutineReminderSchedule(for: suggestion)
            await notificationManager.setRoutineReminderSchedule(
                hour: schedule.hour,
                minute: schedule.minute,
                title: schedule.title,
                body: schedule.body
            )

            routineIntelligenceStore.applySuggestion(suggestion)
            AIscendHaptics.success()
            playRoutineSound(.apply)
        }
    }

    private func smartRoutineReminderSchedule(
        for suggestion: RoutineSuggestion
    ) -> (hour: Int, minute: Int, title: String, body: String) {
        let time: (hour: Int, minute: Int)
        switch suggestion.recommendedWindow ?? .morning {
        case .morning:
            time = (8, 15)
        case .midday:
            time = (12, 10)
        case .evening:
            time = (18, 0)
        case .night:
            time = (21, 0)
        case .unknown:
            time = (9, 15)
        }

        let categoryTitle = suggestion.category?.title ?? "Routine"
        let title = "\(categoryTitle) reminder"
        let body: String
        if let category = suggestion.category {
            body = "\(category.title) has been the routine lane to protect this week. Open AIscend and make the next version lighter."
        } else {
            body = "Open AIscend for a quick routine nudge shaped around your recent completion rhythm."
        }

        return (time.hour, time.minute, title, body)
    }

    private func openHydrationTrackerIfRequested(_ request: Int) {
        guard request > 0 else {
            return
        }

        withAnimation(AIscendTheme.Motion.reveal) {
            selectedTab = .today
            quickLogDestination = .hydration
        }
    }

    private var activeGamificationPopup: RoutineGamificationPopup? {
        if let level = gamificationStore.latestLevelUp {
            return .level(level)
        }

        if let achievement = gamificationStore.latestAchievementUnlock {
            return .achievement(achievement)
        }

        if let milestone = gamificationStore.latestStreakMilestone {
            return .milestone(milestone)
        }

        return nil
    }

    private func dismissGamificationPopup(_ popup: RoutineGamificationPopup) {
        switch popup {
        case .level:
            gamificationStore.latestLevelUp = nil
        case .achievement:
            gamificationStore.latestAchievementUnlock = nil
        case .milestone:
            gamificationStore.latestStreakMilestone = nil
        }
    }

}

// MARK: - Today plan

/// Builds Today's unified plan from the lifestyle routine, skin care and glow-up plan,
/// and routes every tick, skip and undo back to the store that owns that item.
extension RoutineCleanSlateView {
    fileprivate var todayDateKey: String {
        _ = dayRolloverToken
        return RoutineDateKey.value(for: .now)
    }

    fileprivate var todayPlanSummary: TodayPlanSummary {
        _ = dayRolloverToken
        let allItems = todayRoutinePlanItems + todaySkinCarePlanItems + todayGlowPlanItems
            + todayCarePlanItems + todayFacialTrainingPlanItems + todayKnowledgePlanItems
        let curated = TodayPlanCuration.curate(
            allItems,
            goals: model.analysisGoals,
            minuteBudget: glowPlanStore.preferences.dailyMinutes
        )
        return TodayPlanSummary.make(
            items: curated,
            shortVersion: todayPlanStore.isShortVersion(on: todayDateKey)
        )
    }

    // MARK: Items

    private static func planStatus(_ status: RoutineTaskStatus) -> TodayStepStatus {
        switch status {
        case .completed: .done
        case .skipped: .skipped
        case .upcoming, .available, .inProgress: .open
        }
    }

    /// Personalised steps are titled "7:00 AM - Wake + hydrate"; show the time separately.
    private static func splitTimeLabel(_ title: String) -> (String?, String) {
        let parts = title.components(separatedBy: " - ")
        guard parts.count >= 2, let first = parts.first, first.contains(where: \.isNumber), first.count <= 18 else {
            return (nil, title)
        }
        return (first, parts.dropFirst().joined(separator: " - "))
    }

    private var todayRoutinePlanItems: [TodayStep] {
        let routine = resolvedTodayRoutine
        let lifestyle = model.profile.lifestyle
        let minimumIDs = Set(routine.activeMinimumTaskIDs)
        return routine.tasks.enumerated().map { index, task in
            let (timeLabel, title) = Self.splitTimeLabel(task.title)
            let isAnchor = LifestyleRoutineRationale.isScheduleAnchor(stepID: task.sourceTaskID)
            let why = task.source == .appRoutine
                ? LifestyleRoutineRationale.why(stepID: task.sourceTaskID, lifestyle: lifestyle)
                : TodayPlanWhy(basis: .scan, text: "Added to your routine from your latest scan.")
            let essential = routine.mode == .minimum && !minimumIDs.isEmpty
                ? minimumIDs.contains(task.id)
                : task.isMinimumRoutineEligible
            return TodayStep(
                id: "routine:\(task.id)",
                kind: .routine,
                sourceID: task.id,
                title: title,
                summary: task.description,
                instructions: [],
                why: why,
                period: TodayPlanPeriod(task.timeWindow),
                order: index,
                estimatedSeconds: task.estimatedDuration,
                timerSeconds: nil,
                status: Self.planStatus(task.status),
                analyticsCategory: task.category,
                timeLabel: timeLabel,
                isEssential: essential,
                isScheduleAnchor: isAnchor,
                focusAreas: TodayPlanFocusAreas.lifestyle(
                    sourceID: task.sourceTaskID,
                    section: TodayPlanSection.movementRoutineIDs.contains(task.sourceTaskID) ? .movement : .habits
                ),
                section: TodayPlanSection.movementRoutineIDs.contains(task.sourceTaskID) ? .movement : .habits
            )
        }
    }

    private var todaySkinCarePlanItems: [TodayStep] {
        let dateKey = todayDateKey
        return SkinCareSessionPeriod.allCases.flatMap { period -> [TodayStep] in
            let section = skinCareSessionSection(for: period)
            let brief = skinCareRoutinePlan(for: period).brief
            return section.steps.enumerated().map { index, step in
                todaySkinCareItem(step, period: period, index: index, brief: brief, dateKey: dateKey)
            }
        }
    }

    private func todaySkinCareItemID(_ step: SkinCareSimpleStep, period: SkinCareSessionPeriod) -> String {
        "skin:\(period.rawValue):\(step.id)"
    }

    private func todaySkinCareItem(
        _ step: SkinCareSimpleStep,
        period: SkinCareSessionPeriod,
        index: Int,
        brief: SkinCareRoutineBrief,
        dateKey: String
    ) -> TodayStep {
        let id = todaySkinCareItemID(step, period: period)
        let guide = step.guide
        let caveat = "Photo lighting and angle can change a reading, and a scan isn't a diagnosis."
        let why: TodayPlanWhy
        if let task = step.sourceTask {
            let trigger = task.triggerValue.trimmingCharacters(in: .whitespacesAndNewlines)
            why = TodayPlanWhy(
                basis: .scan,
                text: "Added to your skin care from your latest scan.",
                evidence: trigger.isEmpty ? [] : ["Linked scan reading: \(trigger). \(caveat)"],
                review: "Compare progress photos taken in the same light every couple of weeks, not day to day."
            )
        } else if let guide, brief.isPersonalised,
                  let focus = guide.focusID.flatMap({ focusID in brief.focuses.first { $0.id == focusID } }) {
            why = TodayPlanWhy(
                basis: .scan,
                text: guide.why,
                evidence: ["Scan reading: \(focus.reading). \(caveat)"],
                review: "Compare progress photos taken in the same light every couple of weeks, not day to day."
            )
        } else {
            why = TodayPlanWhy(
                basis: .general,
                text: guide?.why ?? "A core step most skin care routines share. It isn't based on your scan."
            )
        }

        let isOptional = guide?.isOptional ?? false
        let isTreatment = step.id.contains("treat") && guide != nil && !isOptional
        let status: TodayStepStatus = step.isComplete
            ? .done
            : (todayPlanStore.isSkipped(id, on: dateKey) ? .skipped : .open)

        return TodayStep(
            id: id,
            kind: .skinCare,
            sourceID: step.id,
            title: step.title,
            summary: step.detail,
            instructions: guide?.howTo ?? [],
            why: why,
            period: period == .morning ? .morning : .evening,
            order: index,
            estimatedSeconds: guide?.timer.totalSeconds ?? 60,
            timerSeconds: guide?.timer.totalSeconds,
            status: status,
            analyticsCategory: "skin_care",
            groupTitle: "\(period.shortTitle) skin care",
            timeLabel: step.timeLabel,
            amount: guide?.amount,
            isEssential: !isOptional,
            isTreatment: isTreatment,
            isOptional: isOptional,
            safetyNote: isTreatment ? brief.safetyNote : nil,
            productKind: TodayProductKind.inferred(from: step.title),
            focusAreas: [.skin],
            section: .skinCare
        )
    }

    private var todayGlowPlanItems: [TodayStep] {
        _ = glowPlanStore.tick
        guard let plan = glowPlanStore.plan else { return [] }
        return glowPlanStore.occurrences(on: glowPlanStore.todayKey).enumerated().compactMap { index, occurrence in
            guard GlowPlanTodayFilter.isSimpleHabit(occurrence, in: plan),
                  let action = plan.action(occurrence.actionID),
                  let template = GlowPlanCatalogue.template(action.templateID) else { return nil }

            let basis: TodayPlanBasis
            switch action.basis {
            case .scanAndPreference: basis = .scanAndPreference
            case .preference: basis = .preference
            case .general: basis = .general
            }
            let evidence: [String] = action.observationIDs.compactMap { id in
                guard let observation = plan.assessment?.observation(id: id) else { return nil }
                var line = "From your scan"
                if let scanned = plan.assessment?.scannedAt {
                    line += " on \(scanned.formatted(date: .abbreviated, time: .omitted))"
                }
                return line + ": \(observation.label.lowercased()) read as “\(observation.value)”. Lighting, angle and distance can affect this reading."
            }
            let period: TodayPlanPeriod
            switch occurrence.slot {
            case .morning: period = .morning
            case .evening: period = .evening
            case .daytime, .appointment: period = .daytime
            }
            let status: TodayStepStatus
            switch occurrence.status {
            case .completed: status = .done
            case .skipped: status = .skipped
            default: status = .open
            }
            var summaryLines: [String] = []
            if let note = action.personalNote { summaryLines.append(note) }
            summaryLines.append("Done when: \(template.completionCriterion)")

            return TodayStep(
                id: "glow:\(occurrence.id)",
                kind: .glowPlan,
                sourceID: occurrence.id,
                title: template.title,
                summary: summaryLines.joined(separator: "\n"),
                instructions: action.tailoredSteps ?? template.steps,
                why: TodayPlanWhy(basis: basis, text: action.reason, evidence: evidence, review: template.reviewCriteria),
                period: period,
                order: index,
                estimatedSeconds: max(action.estimatedMinutes, 1) * 60,
                timerSeconds: nil,
                status: status,
                analyticsCategory: template.category.rawValue,
                groupTitle: "Glow-up plan",
                isEssential: action.estimatedMinutes <= 5,
                materials: template.materials,
                noPurchaseAlternative: template.noPurchaseAlternative,
                safetyNote: template.safety,
                hasEasierOption: template.easierAlternativeID != nil,
                productKind: TodayProductKind.inferred(from: template.materials.joined(separator: " ")),
                focusAreas: TodayPlanFocusAreas.glowPlan(category: template.category),
                section: TodayPlanSection.forGlowPlan(category: template.category.rawValue)
            )
        }
    }

    /// Catalogue tasks for the weakest pillars and readings. Scan-based picks are Premium,
    /// like the scan-built skin care routine; goal-based and safety picks are for everyone.
    private var todayKnowledgePlanItems: [TodayStep] {
        _ = knowledgeStore.state
        let dateKey = todayDateKey
        let finished = knowledgeStore.oneOffsFinished(before: dateKey)
        let fitnessIDs = FitnessGoalsStore.pickedTaskIDs
        let input = KnowledgeTodaySteps.input(
            scan: isPremium ? LatestCompletedScanSelector.latest(in: longTermScanArchive)?.payload.result : nil,
            analysisGoals: model.analysisGoals,
            isUnder18: glowPlanStore.preferences.isMinor,
            excludedTaskIDs: finished.union(fitnessIDs),
            seed: authenticatedUserID ?? "guest"
        )
        let fitness = KnowledgeTodaySteps.fitnessPicks(ids: fitnessIDs, finished: finished, on: .now)
        let picks = fitness + KnowledgePlanPicker.picks(for: input, on: .now)
        return KnowledgeTodaySteps.steps(picks: picks, store: knowledgeStore, dateKey: dateKey)
    }

    // MARK: Care and movement

    fileprivate var careActivityCount: Int {
        let p = careStore.preferences
        return [wakeUpStore.preferences.enabled, p.neckMobilityEnabled, p.chinTucksEnabled, p.brushingEnabled, p.flossEnabled, p.waterFlossEnabled, p.whiteningEnabled]
            .filter { $0 }.count
    }

    private var todayCarePlanItems: [TodayStep] {
        let dateKey = todayDateKey
        let wakeUp = wakeUpStore.preferences
        let preferences = careStore.preferences
        return careStore.occurrences(on: .now, wakeUpScheduled: wakeUp.isScheduled(on: .now)).compactMap { occurrence in
            let status: TodayStepStatus = careStore.isDone(occurrence.id, on: dateKey)
                ? .done
                : (careStore.isSkipped(occurrence.id, on: dateKey) ? .skipped : .open)
            if occurrence.id == CareRoutineStore.wakeUpOccurrenceID {
                return TodayStep(
                    id: "care:\(occurrence.id)",
                    kind: .care,
                    sourceID: occurrence.id,
                    title: "Morning wake-up",
                    summary: wakeUp.task.detail,
                    instructions: [],
                    why: TodayPlanWhy(basis: .preference, text: "You set a \(wakeUp.timeLabel) wake-up with \(wakeUp.task.title.lowercased()). It's a way to get up and moving, not a fitness test."),
                    period: occurrence.period,
                    order: occurrence.order,
                    estimatedSeconds: 120,
                    timerSeconds: nil,
                    status: status,
                    analyticsCategory: "movement",
                    timeLabel: wakeUp.timeLabel,
                    isEssential: false,
                    focusAreas: TodayPlanFocusAreas.care(section: .movement),
                    section: .movement
                )
            }
            guard let session = CareSessionCatalogue.session(id: occurrence.sessionID, whiteningMinutes: preferences.whiteningMinutes) else {
                return nil
            }
            let finished = careStore.stepsFinished(occurrence.id, on: dateKey)
            var summary = session.purpose
            if status == .open, finished > 0 {
                summary = "Paused at step \(finished + 1) of \(session.steps.count). " + summary
            }
            return TodayStep(
                id: "care:\(occurrence.id)",
                kind: .care,
                sourceID: occurrence.id,
                title: occurrence.id == "oral.brush@pm" ? "Brush before bed" : session.title,
                summary: summary,
                instructions: session.steps.map(\.title),
                why: TodayPlanWhy(
                    basis: .preference,
                    text: "You added this in Activities. " + session.purpose,
                    evidence: session.sources.map { "Source: \($0.title)" }
                ),
                period: occurrence.period,
                order: occurrence.order,
                estimatedSeconds: session.estimatedSeconds,
                timerSeconds: nil,
                status: status,
                analyticsCategory: session.category == .oralCare ? "oral_care" : "movement",
                isEssential: !session.isOptional,
                isOptional: session.isOptional,
                materials: [],
                safetyNote: session.stopConditions.first,
                focusAreas: TodayPlanFocusAreas.care(
                    section: session.category == .oralCare ? .oralCare : .movement
                ),
                section: session.category == .oralCare ? .oralCare : .movement
            )
        }
    }

    /// Today's session from the 6-week plan in More › Facial Training, once there is a plan.
    private var todayFacialTrainingPlanItems: [TodayStep] {
        guard let routine = facialTrainingStore.todayRoutine else { return [] }
        let id = FacialTrainingStore.todayOccurrenceID
        let status: TodayStepStatus = facialTrainingStore.hasCompletedToday
            ? .done
            : (careStore.isSkipped(id, on: todayDateKey) ? .skipped : .open)
        var summary = routine.focus
        if status == .open, let resume = facialTrainingStore.resumePoint(for: routine) {
            summary = "Paused at move \(resume.index + 1) of \(routine.prescriptions.count). " + summary
        }
        let reminder = facialTrainingStore.reminder
        let period: TodayPlanPeriod = !reminder.enabled ? .daytime
            : reminder.minutesOfDay < 12 * 60 ? .morning
            : reminder.minutesOfDay < 17 * 60 ? .daytime : .evening
        return [TodayStep(
            id: "care:\(id)",
            kind: .care,
            sourceID: id,
            title: "Facial training",
            summary: summary,
            instructions: routine.prescriptions.map(\.exercise.name),
            why: TodayPlanWhy(
                basis: .preference,
                text: "Week \(routine.weekIndex), day \(routine.dayIndex + 1) of the 6-week plan you set up in Facial Training: \(routine.title.lowercased())."
            ),
            period: period,
            order: 40,
            estimatedSeconds: routine.estimatedDurationSeconds,
            timerSeconds: nil,
            status: status,
            analyticsCategory: "movement",
            isEssential: false,
            isOptional: true,
            safetyNote: "Skip loaded neck or chewing work if you have pain, jaw (TMJ) symptoms, dizziness or headaches.",
            focusAreas: TodayPlanFocusAreas.care(section: .movement),
            section: .movement
        )]
    }

    /// Save the routine the player actually ran, then update the Today plan for a new completion.
    fileprivate func completeFacialTraining(_ routine: FacialRoutine) -> UUID? {
        let id = "care:\(FacialTrainingStore.todayOccurrenceID)"
        let before = todayPlanSummary
        let item = before.item(id: id) ?? before.setAside.first(where: { $0.id == id })
        guard let completionID = facialTrainingStore.recordCompletion(routine: routine) else { return nil }
        if careStore.isSkipped(FacialTrainingStore.todayOccurrenceID, on: todayDateKey) {
            careStore.reopen(FacialTrainingStore.todayOccurrenceID, on: todayDateKey)
        }
        guard let item, item.status != .done else { return completionID }
        noteRoutineStarted(mode: .guided, summary: before)
        TodayPlanAnalytics.step(.taskCompleted, item: item, mode: .guided, summary: before)
        reactToTodayCompletion(item, previousProgress: before.progress)
        return completionID
    }

    fileprivate func openCareSession(_ item: TodayStep) {
        AIscendHaptics.mediumImpact()
        if item.sourceID == FacialTrainingStore.todayOccurrenceID {
            facialSessionRoutine = facialTrainingStore.todayRoutine
            return
        }
        if item.sourceID == CareRoutineStore.wakeUpOccurrenceID {
            showingWakeUpSession = true
            return
        }
        guard let occurrence = careStore.occurrences(on: .now, wakeUpScheduled: false).first(where: { $0.id == item.sourceID }),
              let session = CareSessionCatalogue.session(id: occurrence.sessionID, whiteningMinutes: careStore.preferences.whiteningMinutes)
        else { return }
        activeCareLaunch = CareSessionLaunch(occurrenceID: occurrence.id, session: session)
    }

    /// The wake-up and care sessions record through the same path as a checklist tick,
    /// so a completion is counted once whichever way it happens.
    fileprivate func completeCare(_ occurrenceID: String) -> Bool {
        if let item = todayPlanSummary.items.first(where: { $0.kind == .care && $0.sourceID == occurrenceID }) {
            return completeTodayPlanItem(item, mode: .guided)
        }
        // Not on today's plan (opened on a day it isn't scheduled): store it anyway.
        careStore.complete(occurrenceID, on: todayDateKey)
        return careStore.isDone(occurrenceID, on: todayDateKey)
    }

    private func skinCareSessionSteps(for period: SkinCareSessionPeriod) -> [SkinCareSessionStep] {
        skinCareSessionSection(for: period).steps.map { step in
            SkinCareSessionStep(
                id: step.id,
                title: step.title,
                detail: step.detail,
                symbol: step.symbol,
                timeLabel: step.timeLabel,
                isComplete: step.isComplete,
                guide: step.guide
            )
        }
    }

    /// Product routines from Skin Labs have no planner guide.
    fileprivate var hasSkinCareGuide: Bool {
        !SkinCareSessionPeriod.allCases.contains { skinCareSessionSection(for: $0).steps.contains(where: \.isGenerated) }
    }

    // MARK: Actions

    fileprivate var todayPlanActions: TodayPlanActions {
        TodayPlanActions(
            complete: { item, mode in completeTodayPlanItem(item, mode: mode) },
            skip: { item, mode in skipTodayPlanItem(item, mode: mode) },
            reopen: { item in reopenTodayPlanItem(item) },
            startGuided: { item in startGuidedRoutine(at: item) },
            openFeedback: { item in feedbackItem = item },
            askCoach: { request in askCoach(request) },
            openSkinCareSession: { period in openSkinCareSession(period) },
            isMissingProduct: { item in todayPlanStore.isMissing(item.productKind) },
            remindLater: { item in remindTodayPlanItemLater(item) }
        )
    }

    private func glowOccurrence(for item: TodayStep) -> GlowPlanOccurrence? {
        glowPlanStore.occurrences(on: glowPlanStore.todayKey).first { $0.id == item.sourceID }
    }

    private func skinCareStep(for item: TodayStep) -> (SkinCareSimpleStep, SkinCareSimpleSection)? {
        let period: SkinCareSessionPeriod = item.period == .evening ? .evening : .morning
        let section = skinCareSessionSection(for: period)
        guard let step = section.steps.first(where: { todaySkinCareItemID($0, period: period) == item.id }) else {
            return nil
        }
        return (step, section)
    }

    /// Returns whether the owning store now holds the completion, read back after writing.
    @discardableResult
    fileprivate func completeTodayPlanItem(_ item: TodayStep, mode: TodayPlanAnalytics.Mode) -> Bool {
        let before = todayPlanSummary
        guard let current = before.item(id: item.id) ?? before.setAside.first(where: { $0.id == item.id }) else {
            return false
        }
        guard current.status != .done else { return true }
        noteRoutineStarted(mode: mode, summary: before)

        let saved: Bool
        switch item.kind {
        case .routine:
            guard let task = resolvedTodayRoutine.tasks.first(where: { $0.id == item.sourceID }) else { return false }
            completeTodayTask(task, mode: mode)
            saved = resolvedTodayRoutine.tasks.first(where: { $0.id == item.sourceID })?.isComplete == true
        case .skinCare:
            guard let match = skinCareStep(for: item), let key = match.0.completionKey else { return false }
            todayPlanStore.unskip(item.id, on: todayDateKey)
            if !match.0.isComplete {
                toggleSkinCareStep(match.0, section: match.1)
            }
            saved = completedSkinCareStepIDs().contains(key)
            if saved { TodayPlanAnalytics.step(.taskCompleted, item: item, mode: mode, summary: before) }
        case .glowPlan:
            guard let occurrence = glowOccurrence(for: item) else { return false }
            glowPlanStore.complete(occurrence)
            saved = glowPlanStore.plan?.records[occurrence.id]?.status == .completed
            if saved { TodayPlanAnalytics.step(.taskCompleted, item: item, mode: mode, summary: before) }
        case .care where item.sourceID == FacialTrainingStore.todayOccurrenceID:
            if careStore.isSkipped(item.sourceID, on: todayDateKey) { careStore.reopen(item.sourceID, on: todayDateKey) }
            saved = facialTrainingStore.completeToday()
            if saved { TodayPlanAnalytics.step(.taskCompleted, item: item, mode: mode, summary: before) }
        case .care:
            careStore.complete(item.sourceID, on: todayDateKey)
            saved = careStore.isDone(item.sourceID, on: todayDateKey)
            if saved { TodayPlanAnalytics.step(.taskCompleted, item: item, mode: mode, summary: before) }
        case .knowledge:
            knowledgeStore.complete(item.sourceID, on: todayDateKey)
            saved = knowledgeStore.isDone(item.sourceID, on: todayDateKey)
            if saved { TodayPlanAnalytics.step(.taskCompleted, item: item, mode: mode, summary: before) }
        }

        guard saved else { return false }
        reactToTodayCompletion(item, previousProgress: before.progress)
        return true
    }

    fileprivate func skipTodayPlanItem(_ item: TodayStep, mode: TodayPlanAnalytics.Mode) {
        let summary = todayPlanSummary
        guard summary.item(id: item.id)?.isOpen == true else { return }
        noteRoutineStarted(mode: mode, summary: summary)
        switch item.kind {
        case .routine:
            guard let task = resolvedTodayRoutine.tasks.first(where: { $0.id == item.sourceID }) else { return }
            skipTodayTask(task, mode: mode)
        case .skinCare:
            todayPlanStore.skip(item.id, on: todayDateKey)
            TodayPlanAnalytics.step(.taskSkipped, item: item, mode: mode, summary: summary)
        case .glowPlan:
            guard let occurrence = glowOccurrence(for: item) else { return }
            glowPlanStore.skip(occurrence)
            TodayPlanAnalytics.step(.taskSkipped, item: item, mode: mode, summary: summary)
        case .care:
            careStore.skip(item.sourceID, on: todayDateKey)
            TodayPlanAnalytics.step(.taskSkipped, item: item, mode: mode, summary: summary)
        case .knowledge:
            knowledgeStore.skip(item.sourceID, on: todayDateKey)
            TodayPlanAnalytics.step(.taskSkipped, item: item, mode: mode, summary: summary)
        }
        refreshLongTermSummary()
    }

    /// Undo for a tick or a skip. The item is simply open again today.
    fileprivate func reopenTodayPlanItem(_ item: TodayStep) {
        switch item.kind {
        case .routine:
            todayRoutineStore.reopen(taskID: item.sourceID, in: executionTodayRoutine)
            if item.status == .done,
               let source = dailyDisplaySections.flatMap(\.steps).first(where: { todayTaskID(for: $0.action) == item.sourceID }),
               case .routineStep(let step, let section) = source.action,
               step.isComplete {
                toggleRoutineStep(step, section: section)
            }
            refreshLongTermSummary()
        case .skinCare:
            if item.status == .skipped {
                todayPlanStore.unskip(item.id, on: todayDateKey)
            } else if let match = skinCareStep(for: item), match.0.isComplete {
                toggleSkinCareStep(match.0, section: match.1)
            }
        case .glowPlan:
            if let occurrence = glowOccurrence(for: item) {
                glowPlanStore.reopen(occurrence)
            }
        case .care:
            careStore.reopen(item.sourceID, on: todayDateKey)
            if item.sourceID == FacialTrainingStore.todayOccurrenceID, item.status == .done {
                facialTrainingStore.undoToday()
            }
        case .knowledge:
            knowledgeStore.reopen(item.sourceID, on: todayDateKey)
        }
    }

    private func remindTodayPlanItemLater(_ item: TodayStep) {
        switch item.kind {
        case .routine:
            if let task = resolvedTodayRoutine.tasks.first(where: { $0.id == item.sourceID }) {
                remindTodayTaskLater(task)
            }
        case .glowPlan:
            if let occurrence = glowOccurrence(for: item) {
                glowPlanStore.snooze(occurrence)
                AIscendHaptics.selection()
            }
        case .skinCare, .care, .knowledge:
            break
        }
    }

    fileprivate func startGuidedRoutine(at item: TodayStep?) {
        let summary = todayPlanSummary
        guard summary.openCount > 0 else { return }
        noteRoutineStarted(mode: .guided, summary: summary)
        // Skin care always runs in the full session with its big step graphics.
        let target = item.flatMap { $0.isOpen ? $0 : nil } ?? summary.nextItem
        if let target, target.kind == .skinCare {
            openSkinCareSession(target.period == .evening ? .evening : .morning)
            return
        }
        if let target, target.kind == .care {
            openCareSession(target)
            return
        }
        AIscendHaptics.mediumImpact()
        guidedSession = TodayGuidedSession(startItemID: item?.id)
    }

    /// Once per local day, whichever mode the user starts in.
    private func noteRoutineStarted(mode: TodayPlanAnalytics.Mode, summary: TodayPlanSummary) {
        guard todayPlanStore.claimRoutineStarted(on: todayDateKey) else { return }
        TodayPlanAnalytics.routineStarted(mode: mode, summary: summary)
    }

    /// Runs only after a completion the store actually recorded (never on undo or a
    /// failed save). The big celebration needs progress to go from under 100% to 100%
    /// and is claimed once a day; the event id stops re-renders replaying it.
    private func reactToTodayCompletion(_ item: TodayStep, previousProgress: Double) {
        let summary = todayPlanSummary
        if summary.isComplete, todayPlanStore.claimPlanCompleted(on: todayDateKey) {
            TodayPlanAnalytics.planCompleted(summary: summary)
            ReviewMoments.shared.celebrate(.firstTodayPlan)
        }
        let reachedFull = previousProgress < 1 && summary.progress >= 1
        let level = CendiReminderSettingsStore.celebration
        guard level != .minimal else { return }
        let celebrate = level == .full && reachedFull && CendiCompanionStore.shared.claimRoutineCelebration()
        todayCendiEvent = CendiEvent(celebrate ? .routineComplete : .smallSuccess, id: "\(todayDateKey)|\(item.id)")
    }

    fileprivate func toggleShortVersion() {
        let key = todayDateKey
        let enable = !todayPlanStore.isShortVersion(on: key)
        todayPlanStore.setShortVersion(enable, on: key)
        // The lifestyle store's minimum mode keeps streak rules fair on a short day.
        if enable {
            _ = todayRoutineStore.startMinimumRoutine(in: executionTodayRoutine)
        } else {
            todayRoutineStore.exitMinimumRoutine(in: executionTodayRoutine)
        }
        TodayPlanAnalytics.shortVersion(enabled: enable, summary: todayPlanSummary)
        AIscendHaptics.selection()
    }

    /// A device save failure outranks an account one: only then is progress not safe here.
    fileprivate var todayPlanSyncIssue: TodayPlanSyncIssue? {
        if todayPlanStore.lastSaveFailed || careStore.lastSaveFailed { return .localSaveFailed }
        if todayRoutineStore.hasSyncProblem || glowPlanStore.hasSyncProblem { return .notSynced }
        return nil
    }

    /// Saves locally first, then re-sends pending days and the plan. Writes go to fixed
    /// document ids with merge, so repeating this never duplicates a record.
    fileprivate func retryTodayPlanSaving() async -> Bool {
        AIscendHaptics.selection()
        if todayPlanStore.lastSaveFailed { todayPlanStore.retrySave() }
        if careStore.lastSaveFailed { careStore.retrySave() }
        let routineSent = await todayRoutineStore.retrySync()
        let planSent = await glowPlanStore.retrySync()
        return routineSent && planSent && todayPlanSyncIssue == nil
    }

    /// Logged from the tap that opens it, so re-renders never count as views.
    fileprivate func openWeeklyPlanReview() {
        RoutineTodayAnalytics.track(
            .weeklyReviewViewed,
            routine: resolvedTodayRoutine,
            extra: [
                "week_number": routineMaturitySnapshot.weeklyReview.weekNumber,
                "has_proposal": weeklyPlanProposal != nil
            ]
        )
        if let proposal = weeklyPlanProposal, !todayPlanStore.isProposalResolved(for: currentWeekKey) {
            AnalyticsManager.log(.routineAdaptationProposed, parameters: [
                "adaptation": proposal.kind.analyticsName,
                "app_area": "routine"
            ])
        }
        showingWeeklyPlanReview = true
    }

    private var weeklyProposalInput: WeeklyPlanProposalEngine.Input {
        let plan = glowPlanStore.plan
        let easierIDs = Set((plan?.activeActions ?? []).filter {
            GlowPlanCatalogue.template($0.templateID)?.easierAlternativeID != nil
        }.map(\.id))
        let reminders = reminderStore.preferences
        return WeeklyPlanProposalEngine.Input(
            skipped: weeklyPlanActivity.skipped,
            easierActionIDs: easierIDs,
            difficulty: todayPlanStore.weeklyDifficulty(for: currentWeekKey),
            feedbackReasons: todayPlanStore.feedback(on: Set(lastSevenDateKeys)).map(\.reason),
            hasGlowPlan: plan != nil,
            dailyMinutes: glowPlanStore.preferences.dailyMinutes,
            budget: glowPlanStore.preferences.budget,
            remindersOn: reminders.hasConfigured && (reminders.skinCareMorningEnabled || reminders.skinCareEveningEnabled)
        )
    }

    fileprivate var weeklyPlanProposal: WeeklyPlanProposal? {
        WeeklyPlanProposalEngine.proposal(for: weeklyProposalInput)
    }

    /// Changes the plan only after the user taps "Make this change".
    private func acceptWeeklyProposal(_ proposal: WeeklyPlanProposal) {
        switch proposal.kind {
        case .easierOption(let actionID):
            glowPlanStore.replaceWithEasier(actionID: actionID)
        case .lowerDailyMinutes(let minutes):
            var preferences = glowPlanStore.preferences
            preferences.dailyMinutes = minutes
            preferences.capacity = .low
            glowPlanStore.savePreferences(preferences, markIntakeComplete: false)
        case .enableReminders:
            enableSuggestedReminders()
        case .freeStepsOnly:
            var preferences = glowPlanStore.preferences
            preferences.budget = GlowPlanBudget.none
            glowPlanStore.savePreferences(preferences, markIntakeComplete: false)
        }
        todayPlanStore.resolveProposal(for: currentWeekKey)
        AnalyticsManager.log(.routineAdaptationApplied, parameters: [
            "adaptation": proposal.kind.analyticsName,
            "source": "weekly_review",
            "app_area": "routine"
        ])
        AIscendHaptics.success()
    }

    private func keepPlan(after proposal: WeeklyPlanProposal) {
        todayPlanStore.resolveProposal(for: currentWeekKey)
        AnalyticsManager.logRaw("routine_adaptation_dismissed", parameters: [
            "adaptation": proposal.kind.analyticsName,
            "app_area": "routine"
        ])
        AIscendHaptics.selection()
    }

    private var weeklyPlanReviewSheet: some View {
        let input = weeklyProposalInput
        let weekKey = currentWeekKey
        let keys = Set(lastSevenDateKeys)
        return WeeklyPlanReviewView(
            activity: weeklyPlanActivity,
            reported: WeeklyReportedChanges.topics(from: CendiCheckInStore.shared.records(inLast: 7)),
            flagged: todayPlanStore.feedback(on: keys),
            difficulty: todayPlanStore.weeklyDifficulty(for: weekKey),
            proposal: WeeklyPlanProposalEngine.proposal(for: input),
            proposalResolved: todayPlanStore.isProposalResolved(for: weekKey),
            mentionsDiscomfort: WeeklyPlanProposalEngine.mentionsDiscomfort(input),
            onAnswer: { answer in
                todayPlanStore.setWeeklyDifficulty(answer, for: weekKey)
                AnalyticsManager.log(.weeklyReviewCompleted, parameters: [
                    "difficulty": answer.rawValue,
                    "app_area": "routine"
                ])
                AIscendHaptics.selection()
            },
            onAccept: acceptWeeklyProposal,
            onKeepPlan: keepPlan(after:),
            onAskCoach: {
                showingWeeklyPlanReview = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { askCoach(.adjustPlan) }
            },
            onOpenCharts: {
                showingWeeklyPlanReview = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { showingRoutineAnalytics = true }
            },
            onClose: { showingWeeklyPlanReview = false }
        )
    }

    fileprivate var honestProgressOverview: some View {
        HonestProgressOverviewCard(
            activity: weeklyPlanActivity,
            reportedCount: CendiCheckInStore.shared.records(inLast: 7).count,
            photoCount: progressPhotoCount,
            scanCount: ProgressService().points(from: longTermScanArchive).count,
            scanDelta: routineMaturitySnapshot.ninetyDayScoreDelta,
            // Shown inside the Progress detail sheet, so each route closes it first.
            onOpenWeeklyReview: { afterClosingTrackingDetail(openWeeklyPlanReview) },
            onOpenPhotos: { afterClosingTrackingDetail(onOpenProgressPhotos) },
            onCapturePhoto: { afterClosingTrackingDetail(onCaptureProgressPhoto) },
            onStartScan: { afterClosingTrackingDetail(onOpenScan) }
        )
    }

    // MARK: Coach

    fileprivate func askCoach(_ request: TodayCoachRequest) {
        let prompt: String
        let entryPoint: String
        switch request {
        case .explainFinding(let item):
            prompt = TodayCoachPrompt.explainFinding(item)
            entryPoint = "explain_finding"
        case .helpWithStep(let item):
            prompt = TodayCoachPrompt.helpWithStep(item)
            entryPoint = "help_with_step"
        case .adjustPlan:
            let preferences = glowPlanStore.preferences
            let stated = preferences.completedIntake || preferences.budget != nil || !preferences.priorities.isEmpty
            prompt = TodayCoachPrompt.adjustPlan(
                summary: todayPlanSummary,
                preferences: stated ? preferences : nil,
                oftenSkipped: oftenSkippedTitlesThisWeek,
                difficulty: todayPlanStore.weeklyDifficulty(for: currentWeekKey)
            )
            entryPoint = "adjust_plan"
        }
        AnalyticsManager.log(.routineCoachOpened, parameters: [
            "entry_point": entryPoint,
            "app_area": "routine",
            "source_screen": guidedSession == nil ? "routine_today" : "routine_guided"
        ])
        let wasPresenting = guidedSession != nil || feedbackItem != nil || showingPlanSettings
        guidedSession = nil
        feedbackItem = nil
        showingPlanSettings = false
        // Let any cover or sheet finish closing before the tab switches to chat.
        DispatchQueue.main.asyncAfter(deadline: .now() + (wasPresenting ? 0.45 : 0)) {
            onAskCoach(prompt)
        }
    }

    // MARK: Week

    fileprivate var currentWeekKey: String {
        let calendar = Calendar.current
        let start = calendar.dateInterval(of: .weekOfYear, for: .now)?.start ?? calendar.startOfDay(for: .now)
        return RoutineDateKey.value(for: start, calendar: calendar)
    }

    /// The last seven local dates, today included.
    fileprivate var lastSevenDateKeys: [String] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        return (0..<7).compactMap { offset in
            calendar.date(byAdding: .day, value: -offset, to: today).map { RoutineDateKey.value(for: $0, calendar: calendar) }
        }
    }

    /// Titles of steps skipped on two or more of the last seven days, most-skipped first.
    fileprivate var oftenSkippedTitlesThisWeek: [String] {
        Array(weeklyPlanActivity.skipped.filter { $0.count >= 2 }.map(\.title).prefix(3))
    }

    /// Completions and skips over the last seven days, read from each source store.
    fileprivate var weeklyPlanActivity: WeeklyPlanActivity {
        let keys = lastSevenDateKeys
        let keySet = Set(keys)
        var titles: [String: String] = [:]
        for item in todayPlanSummary.items + todayPlanSummary.setAside {
            titles[item.id] = item.title
        }

        var doneByDay: [String: Int] = [:]
        var skipCounts: [String: Int] = [:]

        // Lifestyle routine
        for key in keys {
            guard let day = todayRoutineStore.state.daysByKey[key] else { continue }
            doneByDay[key, default: 0] += day.completions.count
            for taskID in day.skippedTaskIDs {
                skipCounts["routine:\(taskID)", default: 0] += 1
            }
        }
        // Skin care: completion keys end with "|yyyy-MM-dd" (static) or contain "|yyyy-MM-dd|n" (generated).
        for completion in completedSkinCareStepIDs() {
            let parts = completion.split(separator: "|").map(String.init)
            guard let date = parts.first(where: { keySet.contains($0) }) else { continue }
            doneByDay[date, default: 0] += 1
        }
        for (id, count) in todayPlanStore.skipCounts(on: keySet) {
            skipCounts[id, default: 0] += count
        }
        // Glow-up plan
        if let plan = glowPlanStore.plan {
            for record in plan.records.values where keySet.contains(record.localDate) {
                switch record.status {
                case .completed: doneByDay[record.localDate, default: 0] += 1
                case .skipped:
                    let actionKey = "glowAction:\(record.actionID)"
                    skipCounts[actionKey, default: 0] += 1
                    if titles[actionKey] == nil {
                        titles[actionKey] = GlowPlanCatalogue.template(plan.action(record.actionID)?.templateID ?? "")?.title
                    }
                default: break
                }
            }
        }

        let skipped = skipCounts
            .filter { $0.value > 0 }
            .compactMap { id, count -> WeeklyPlanActivity.Skipped? in
                guard let title = titles[id] else { return nil }
                return WeeklyPlanActivity.Skipped(id: id, title: title, count: count)
            }
            .sorted { $0.count != $1.count ? $0.count > $1.count : $0.title < $1.title }

        return WeeklyPlanActivity(
            dateKeys: keys,
            doneByDay: doneByDay,
            skipped: skipped
        )
    }

    // MARK: Presentations

    /// Sheets and covers for the Today plan, attached to an invisible view so the
    /// main body's long modifier chain stays easy for the compiler.
    fileprivate var todayPlanPresentationHost: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
            .fullScreenCover(item: $guidedSession, onDismiss: loopLegClosed) { session in
                TodayGuidedRoutineView(
                    summary: loopSummary,
                    startItemID: session.startItemID,
                    actions: todayPlanActions,
                    feedbackContent: { item, dismiss in
                        AnyView(todayFeedbackSheet(for: item, mode: .guided, dismiss: dismiss))
                    },
                    onClose: { guidedSession = nil }
                )
            }
            .sheet(item: $feedbackItem) { item in
                todayFeedbackSheet(for: item, mode: .checklist, dismiss: { feedbackItem = nil })
            }
            .fullScreenCover(item: $activeCareLaunch, onDismiss: loopLegClosed) { launch in
                FollowAlongSessionView(
                    session: launch.session,
                    initialStepsFinished: careStore.stepsFinished(launch.occurrenceID, on: todayDateKey),
                    onProgress: { careStore.setStepsFinished($0, for: launch.occurrenceID, on: todayDateKey) },
                    onComplete: { completeCare(launch.occurrenceID) },
                    onClose: { activeCareLaunch = nil }
                )
            }
            .fullScreenCover(item: $facialSessionRoutine, onDismiss: loopLegClosed) { routine in
                FacialTrainingSessionView(routine: routine, store: facialTrainingStore, onCompleted: completeFacialTraining)
            }
            .fullScreenCover(isPresented: $showingWakeUpSession) {
                WakeUpSessionView(
                    onComplete: { completeCare(CareRoutineStore.wakeUpOccurrenceID) },
                    onClose: { showingWakeUpSession = false }
                )
            }
            .sheet(isPresented: $showingLearning) {
                RoutineLearningSheet(
                    onOpenSkinCareGuide: hasSkinCareGuide
                        ? { period in
                            showingLearning = false
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { skinCareGuidePeriod = period }
                        }
                        : nil,
                    onOpenActivities: {
                        showingLearning = false
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { showingActivities = true }
                    },
                    onOpenLessons: {
                        showingLearning = false
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { onOpenLearn() }
                    }
                )
            }
            .sheet(isPresented: $showingActivities) {
                CareActivitiesSheet(appNotificationsEnabled: notificationManager.preferences.notificationsEnabled)
            }
            .fullScreenCover(item: $skinCareGuidePeriod) { period in
                ZStack {
                    AIscendBackdrop()
                    SkinCareRoutineGuideView(
                        period: period,
                        brief: skinCareRoutinePlan(for: period).brief,
                        steps: skinCareSessionSteps(for: period),
                        onUnlock: {
                            skinCareGuidePeriod = nil
                            if !isPremium { onRequestPremiumFeature(.routineSkinCare, "routine-learning-guide") }
                        },
                        onStart: {
                            // The guide was just read, so the session goes straight to step one.
                            UserDefaults.standard.set(skinCareRoutinePlan(for: period).brief.signature, forKey: "aiscend.skincare.guideSeen.\(period.rawValue)")
                            skinCareGuidePeriod = nil
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { openSkinCareSession(period) }
                        }
                    )
                }
                .preferredColorScheme(.dark)
            }
            .sheet(isPresented: $showingWeeklyPlanReview) {
                weeklyPlanReviewSheet
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
            }
            .sheet(isPresented: $showingPlanSettings) {
                TodayPlanSettingsSheet(
                    initialPreferences: glowPlanStore.preferences,
                    initialOwnedProducts: todayPlanStore.ownedProducts,
                    onSave: { preferences, owned in
                        if preferences != glowPlanStore.preferences {
                            glowPlanStore.savePreferences(preferences, markIntakeComplete: false)
                        }
                        if let owned {
                            todayPlanStore.setOwnedProducts(owned)
                        }
                    },
                    onOpenGlowUpQuestions: {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { showingGlowPlanIntake = true }
                    },
                    onOpenSchedule: { DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { showingScheduleSettings = true } },
                    onClose: { showingPlanSettings = false }
                )
            }
    }

    private func todayFeedbackSheet(
        for item: TodayStep,
        mode: TodayPlanAnalytics.Mode,
        dismiss: @escaping () -> Void
    ) -> some View {
        TodayStepFeedbackSheet(
            item: item,
            isShortVersion: todayPlanStore.isShortVersion(on: todayDateKey),
            onRecord: { reason in
                todayPlanStore.recordFeedback(TodayStepFeedbackRecord(
                    itemID: item.id,
                    title: item.title,
                    reason: reason,
                    dateKey: todayDateKey
                ))
                TodayPlanAnalytics.feedback(reason, item: item)
            },
            onSkipToday: { skipTodayPlanItem(item, mode: mode) },
            onUseShortVersion: {
                if !todayPlanStore.isShortVersion(on: todayDateKey) { toggleShortVersion() }
            },
            onEasierOption: item.kind == .glowPlan && item.hasEasierOption
                ? {
                    if let occurrence = glowOccurrence(for: item) {
                        glowPlanStore.replaceWithEasier(actionID: occurrence.actionID)
                        AnalyticsManager.log(.routineAdaptationApplied, parameters: [
                            "adaptation": "easier_option",
                            "source": "step_feedback",
                            "app_area": "routine"
                        ])
                    }
                }
                : nil,
            onMarkNotOwned: item.productKind == nil ? nil : { product in todayPlanStore.markNotOwned(product) },
            onAskCoach: { askCoach(.helpWithStep(item)) },
            onOpenSettings: {
                guidedSession = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { showingPlanSettings = true }
            },
            onClose: dismiss
        )
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }
}

struct CareSessionLaunch: Identifiable {
    let occurrenceID: String
    let session: CareSession
    var id: String { occurrenceID }
}

/// What the user actually did over the last seven days, across every source.
struct WeeklyPlanActivity: Equatable {
    struct Skipped: Equatable, Identifiable {
        let id: String
        let title: String
        let count: Int
    }

    let dateKeys: [String]
    let doneByDay: [String: Int]
    let skipped: [Skipped]

    var totalDone: Int { doneByDay.values.reduce(0, +) }
    var activeDays: Int { doneByDay.values.filter { $0 > 0 }.count }
}

private struct ScanGeneratedRoutineCard: View {
    let task: ScanGeneratedRoutineTask
    let action: () -> Void

    @State private var pulse = false

    var body: some View {
        Button {
            AIscendHaptics.lightTap()
            action()
        } label: {
            HStack(alignment: .center, spacing: AIscendTheme.Spacing.medium) {
                statusIcon

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                    HStack(spacing: AIscendTheme.Spacing.xSmall) {
                        AIscendBadge(title: "Generated from scan", symbol: "viewfinder", style: .accent)
                        ScanGeneratedTaskPill(title: task.frequency.title, symbol: "repeat")
                    }

                    Text(task.title)
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .strikethrough(task.isCompleteForCurrentCadence, color: AIscendTheme.Colors.textMuted.opacity(0.8))
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(task.description)
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                        .lineLimit(task.category.isSkincare ? 8 : 3)
                        .fixedSize(horizontal: false, vertical: true)

                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: AIscendTheme.Spacing.xSmall) {
                            ScanGeneratedTaskPill(title: task.category.title, symbol: task.category.symbol)
                            ScanGeneratedTaskPill(title: task.priority.title, symbol: "dial.medium.fill")
                            ScanGeneratedTaskPill(title: "+\(task.xpReward) XP", symbol: "sparkles")
                            ScanGeneratedTaskPill(title: "\(task.estimatedMinutes)m", symbol: "clock.fill")
                        }

                        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                            HStack(spacing: AIscendTheme.Spacing.xSmall) {
                                ScanGeneratedTaskPill(title: task.category.title, symbol: task.category.symbol)
                                ScanGeneratedTaskPill(title: task.priority.title, symbol: "dial.medium.fill")
                            }

                            HStack(spacing: AIscendTheme.Spacing.xSmall) {
                                ScanGeneratedTaskPill(title: "+\(task.xpReward) XP", symbol: "sparkles")
                                ScanGeneratedTaskPill(title: "\(task.estimatedMinutes)m", symbol: "clock.fill")
                            }
                        }
                    }
                }

                Spacer(minLength: 0)
            }
            .padding(AIscendTheme.Spacing.medium)
            .background(cardBackground)
            .overlay(RoutineCompletionGlow(isActive: task.isCompleteForCurrentCadence))
            .overlay(cardBorder)
            .overlay(alignment: .topTrailing) {
                if pulse && task.isCompleteForCurrentCadence {
                    RoutineCompletionBurst(accent: task.accent)
                        .padding(.top, -8)
                        .padding(.trailing, 10)
                }
            }
            .shadow(
                color: task.isCompleteForCurrentCadence ? task.accent.glow.opacity(0.28) : .clear,
                radius: 16,
                x: 0,
                y: 8
            )
            .scaleEffect(pulse ? 1.012 : 1)
        }
        .buttonStyle(PressableScaleButtonStyle())
        .onChange(of: task.isCompleteForCurrentCadence) { _, isComplete in
            guard isComplete else { return }
            withAnimation(.spring(response: 0.24, dampingFraction: 0.62)) {
                pulse = true
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) {
                withAnimation(.easeOut(duration: 0.18)) {
                    pulse = false
                }
            }
        }
    }

    private var statusIcon: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(
                    task.isCompleteForCurrentCadence
                    ? AnyShapeStyle(task.accent.gradient)
                    : AnyShapeStyle(AIscendTheme.Colors.surfaceHighlight.opacity(0.82))
                )
                .frame(width: 38, height: 38)
                .shadow(
                    color: task.isCompleteForCurrentCadence ? task.accent.glow.opacity(pulse ? 0.42 : 0.22) : .clear,
                    radius: pulse ? 18 : 8,
                    x: 0,
                    y: 0
                )

            Image(systemName: task.isCompleteForCurrentCadence ? "checkmark" : task.symbol)
                .font(.system(size: task.isCompleteForCurrentCadence ? 14 : 15, weight: .bold))
                .foregroundStyle(task.isCompleteForCurrentCadence ? .white : task.accent.tint)
                .contentTransition(.symbolEffect(.replace))
        }
    }

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
            .fill(
                LinearGradient(
                    colors: [
                        AIscendTheme.Colors.surfaceHighlight.opacity(task.isCompleteForCurrentCadence ? 0.94 : 0.70),
                        task.accent.tint.opacity(task.isCompleteForCurrentCadence ? 0.15 : 0.06),
                        AIscendTheme.Colors.surfaceMuted.opacity(0.74)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
    }

    private var cardBorder: some View {
        RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
            .stroke(
                LinearGradient(
                    colors: [
                        task.isCompleteForCurrentCadence ? task.accent.tint.opacity(0.50) : task.accent.tint.opacity(0.20),
                        AIscendTheme.Colors.borderSubtle,
                        AIscendTheme.Colors.accentGlow.opacity(task.isCompleteForCurrentCadence ? 0.24 : 0.10)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 1
            )
    }
}

private struct ScanGeneratedRecommendationCard: View {
    let recommendation: ScanGeneratedRoutineRecommendation

    var body: some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.82))
                    .frame(width: 38, height: 38)

                Image(systemName: recommendation.symbol)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(recommendation.accent.tint)
            }

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                HStack(spacing: AIscendTheme.Spacing.xSmall) {
                    AIscendBadge(title: "Generated from scan", symbol: "viewfinder", style: .accent)
                    ScanGeneratedTaskPill(title: recommendation.priority.title, symbol: "dial.medium.fill")
                }

                Text(recommendation.title)
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)

                Text(recommendation.description)
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    .lineLimit(4)
                    .fixedSize(horizontal: false, vertical: true)

                ScanGeneratedTaskPill(title: recommendation.category.title, symbol: recommendation.category.symbol)
            }

            Spacer(minLength: 0)
        }
        .padding(AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            AIscendTheme.Colors.surfaceHighlight.opacity(0.70),
                            recommendation.accent.tint.opacity(0.07),
                            AIscendTheme.Colors.surfaceMuted.opacity(0.74)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(
                    LinearGradient(
                        colors: [
                            recommendation.accent.tint.opacity(0.22),
                            AIscendTheme.Colors.borderSubtle,
                            AIscendTheme.Colors.accentGlow.opacity(0.10)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        )
    }
}

private struct ScanGeneratedTaskPill: View {
    let title: String
    let symbol: String

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .bold))

            Text(title)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.82)
        }
        .foregroundStyle(AIscendTheme.Colors.textSecondary)
        .padding(.horizontal, AIscendTheme.Spacing.small)
        .padding(.vertical, AIscendTheme.Spacing.xSmall)
        .background(
            Capsule(style: .continuous)
                .fill(AIscendTheme.Colors.surfaceMuted.opacity(0.72))
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }
}

private enum RoutineGamificationPopup: Identifiable, Equatable {
    case level(LevelDefinition)
    case achievement(UserAchievement)
    case milestone(Int)

    var id: String {
        switch self {
        case .level(let level):
            "level-\(level.level)"
        case .achievement(let achievement):
            "achievement-\(achievement.id.rawValue)"
        case .milestone(let milestone):
            "milestone-\(milestone)"
        }
    }

    var title: String {
        switch self {
        case .level(let level):
            level.identityText
        case .achievement(let achievement):
            AchievementSystem.definition(for: achievement.id).title
        case .milestone(let milestone):
            milestone == KickstartChallenge.goalDays ? "Kickstart complete" : "\(milestone)-day streak"
        }
    }

    var eyebrow: String {
        switch self {
        case .level:
            "Level up"
        case .achievement:
            "Badge unlocked"
        case .milestone:
            "Streak milestone"
        }
    }

    var detail: String {
        switch self {
        case .level:
            "Your routine XP moved you into the next level."
        case .achievement(let achievement):
            AchievementSystem.definition(for: achievement.id).description
        case .milestone(let milestone):
            milestone == KickstartChallenge.goalDays
                ? "\(milestone) days straight. You earned a streak freeze. Next target: 14 days."
                : "Your consistency streak hit a new marker."
        }
    }

    var symbol: String {
        switch self {
        case .level:
            "arrow.up.forward.circle.fill"
        case .achievement(let achievement):
            AchievementSystem.definition(for: achievement.id).icon
        case .milestone:
            "flame.fill"
        }
    }

    var accent: RoutineAccent {
        switch self {
        case .level:
            .sky
        case .achievement:
            .dawn
        case .milestone:
            .mint
        }
    }

    var primaryCTATitle: String {
        "Continue"
    }

    var secondaryCTATitle: String? {
        nil
    }

    var rewardConfig: RewardUnlockedConfig {
        RewardUnlockedConfig(
            eyebrow: eyebrow,
            symbol: symbol,
            accent: accent,
            title: title,
            subtitle: detail,
            primaryCTATitle: primaryCTATitle,
            secondaryCTATitle: secondaryCTATitle
        )
    }
}

private struct RoutineDayPill: View {
    let date: Date
    let isToday: Bool

    private var weekday: String {
        let symbols = Calendar.current.shortWeekdaySymbols
        let index = max(Calendar.current.component(.weekday, from: date) - 1, 0)
        return String(symbols[min(index, symbols.count - 1)].prefix(3))
    }

    private var dayNumber: Int {
        Calendar.current.component(.day, from: date)
    }

    var body: some View {
        VStack(spacing: 4) {
            Text(weekday)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(isToday ? AIscendTheme.Colors.textPrimary : AIscendTheme.Colors.textMuted)
                .lineLimit(1)

            Text("\(dayNumber)")
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(isToday ? AIscendTheme.Colors.textPrimary : AIscendTheme.Colors.textSecondary)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity)
        .frame(height: 52)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                .fill(isToday ? RoutineAccent.sky.gradient : LinearGradient(
                    colors: [
                        AIscendTheme.Colors.surfaceHighlight.opacity(0.70),
                        AIscendTheme.Colors.surfaceMuted.opacity(0.54)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                .stroke(isToday ? AIscendTheme.Colors.accentGlow.opacity(0.28) : AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }
}

struct RoutineProgressRing: View {
    let progress: Double
    let valueText: String
    let label: String
    let size: CGFloat
    let lineWidth: CGFloat

    private var clampedProgress: Double {
        min(max(progress, 0), 1)
    }

    var body: some View {
        ZStack {
            Circle()
                .stroke(AIscendTheme.Colors.surfaceHighlight.opacity(0.80), lineWidth: lineWidth)

            Circle()
                .trim(from: 0, to: clampedProgress)
                .stroke(
                    LinearGradient(
                        colors: [
                            AIscendTheme.Colors.accentMint,
                            AIscendTheme.Colors.accentGlow
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))

            VStack(spacing: 1) {
                Text(valueText)
                    .font(.system(size: max(13, size * 0.22), weight: .black, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .monospacedDigit()
                    .minimumScaleFactor(0.72)

                if !label.isEmpty {
                    Text(label.uppercased())
                        .font(.system(size: max(8, size * 0.09), weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                }
            }
            .padding(lineWidth + 4)
        }
        .frame(width: size, height: size)
        .accessibilityLabel("\(valueText) \(label)")
    }
}

private struct RoutineSimpleProgressCard: View {
    let title: String
    let subtitle: String
    let progress: Double
    let percentText: String
    let accent: RoutineAccent

    var body: some View {
        HStack(alignment: .center, spacing: AIscendTheme.Spacing.medium) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                Text(title)
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)

                Text(subtitle)
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    .lineLimit(2)
            }

            Spacer(minLength: AIscendTheme.Spacing.small)

            RoutineProgressRing(
                progress: progress,
                valueText: percentText,
                label: "",
                size: 86,
                lineWidth: 9
            )
            .accessibilityHidden(true)
        }
        .padding(AIscendTheme.Spacing.large)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceMuted.opacity(0.78))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(accent.tint.opacity(0.20), lineWidth: 1)
        )
    }
}

private struct RoutineDisplaySection: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let cadence: String
    let symbol: String
    let accent: RoutineAccent
    let steps: [RoutineDisplayStep]

    var completedCount: Int {
        steps.filter(\.isComplete).count
    }
}

private struct RoutineDisplayStep: Identifiable {
    let id: String
    let title: String
    let detail: String
    let symbol: String
    let accent: RoutineAccent
    let isComplete: Bool
    let action: RoutineDisplayAction
}

private struct RoutineCompletionConfettiEvent: Identifiable {
    let id = UUID()
    let accent: RoutineAccent
}

private struct RoutineCompletionConfettiOverlay: View {
    let event: RoutineCompletionConfettiEvent
    let reduceMotion: Bool

    @State private var isExpanded = false

    var body: some View {
        ZStack {
            if reduceMotion {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 30, weight: .bold))
                    .foregroundStyle(event.accent.tint)
            } else {
                ForEach(Array(Self.pieces.enumerated()), id: \.offset) { index, piece in
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(color(for: index))
                        .frame(width: piece.width, height: piece.height)
                        .rotationEffect(.degrees(isExpanded ? piece.rotation : 0))
                        .offset(
                            x: isExpanded ? piece.x : 0,
                            y: isExpanded ? piece.y : -4
                        )
                        .opacity(isExpanded ? 0 : 1)
                        .animation(.easeOut(duration: 0.62).delay(piece.delay), value: isExpanded)
                }
            }
        }
        .frame(width: 138, height: 108)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(.top, 118)
        .allowsHitTesting(false)
        .id(event.id)
        .onAppear {
            guard !reduceMotion else {
                return
            }

            isExpanded = false
            withAnimation(.easeOut(duration: 0.62)) {
                isExpanded = true
            }
        }
    }

    private func color(for index: Int) -> Color {
        switch index % 3 {
        case 0:
            event.accent.tint
        case 1:
            AIscendTheme.Colors.accentGlow
        default:
            Color.white.opacity(0.86)
        }
    }

    private static let pieces: [RoutineConfettiPiece] = [
        RoutineConfettiPiece(x: -52, y: -30, rotation: -42, width: 5, height: 16, delay: 0.00),
        RoutineConfettiPiece(x: -32, y: -48, rotation: 34, width: 6, height: 12, delay: 0.03),
        RoutineConfettiPiece(x: -12, y: -58, rotation: -18, width: 4, height: 18, delay: 0.05),
        RoutineConfettiPiece(x: 12, y: -58, rotation: 22, width: 5, height: 14, delay: 0.02),
        RoutineConfettiPiece(x: 34, y: -46, rotation: -34, width: 6, height: 12, delay: 0.04),
        RoutineConfettiPiece(x: 54, y: -28, rotation: 46, width: 5, height: 16, delay: 0.00),
        RoutineConfettiPiece(x: -42, y: -8, rotation: 78, width: 4, height: 11, delay: 0.06),
        RoutineConfettiPiece(x: 42, y: -8, rotation: -72, width: 4, height: 11, delay: 0.06)
    ]
}

private struct RoutineConfettiPiece {
    let x: CGFloat
    let y: CGFloat
    let rotation: Double
    let width: CGFloat
    let height: CGFloat
    let delay: Double
}

private enum RoutineDisplayAction {
    case routineStep(RoutineStep, RoutineSection)
    case scanTask(ScanGeneratedRoutineTask)
    case weeklyStatic(String)
}

private struct RoutineSectionJumpItem: Identifiable {
    let id: String
    let title: String
    let symbol: String
    let accent: RoutineAccent
    let completedCount: Int
    let totalCount: Int

    init(
        id: String,
        title: String,
        symbol: String,
        accent: RoutineAccent,
        completedCount: Int,
        totalCount: Int
    ) {
        self.id = id
        self.title = title
        self.symbol = symbol
        self.accent = accent
        self.completedCount = completedCount
        self.totalCount = totalCount
    }

    init(section: RoutineDisplaySection) {
        self.init(
            id: section.id,
            title: section.title,
            symbol: section.symbol,
            accent: section.accent,
            completedCount: section.completedCount,
            totalCount: section.steps.count
        )
    }
}

private struct RoutineSectionJumpBar: View {
    let items: [RoutineSectionJumpItem]
    let selectedID: String?
    let onSelect: (String) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: AIscendTheme.Spacing.small) {
                ForEach(items) { item in
                    Button {
                        AIscendHaptics.selection()
                        withAnimation(AIscendTheme.Motion.reveal) {
                            onSelect(item.id)
                        }
                    } label: {
                        HStack(spacing: AIscendTheme.Spacing.xSmall) {
                            Image(systemName: item.symbol)
                                .font(.system(size: 12, weight: .bold))

                            Text(item.title)
                                .font(.system(size: 13, weight: .bold, design: .rounded))
                                .lineLimit(1)

                            if item.totalCount > 0 {
                                Text("\(item.completedCount)/\(item.totalCount)")
                                    .font(.system(size: 11, weight: .bold, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(selectedID == item.id ? .white.opacity(0.86) : AIscendTheme.Colors.textMuted)
                            }
                        }
                        .foregroundStyle(selectedID == item.id ? .white : AIscendTheme.Colors.textSecondary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(
                            Capsule(style: .continuous)
                                .fill(selectedID == item.id ? item.accent.tint.opacity(0.90) : AIscendTheme.Colors.surfaceHighlight.opacity(0.62))
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .stroke(item.accent.tint.opacity(selectedID == item.id ? 0.32 : 0.16), lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 1)
        }
    }
}

private struct RoutineDisplaySectionCard: View {
    let section: RoutineDisplaySection
    let onToggle: (RoutineDisplayStep) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                AIscendIconOrb(symbol: section.symbol, accent: section.accent, size: 42)

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                    AIscendBadge(
                        title: "\(section.completedCount)/\(max(section.steps.count, 1)) complete",
                        symbol: "checkmark.seal.fill",
                        style: .neutral
                    )

                    Text(section.title)
                        .aiscendTextStyle(.cardTitle)

                    Text(section.subtitle)
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                        .lineLimit(2)
                }

                Spacer(minLength: 0)

                Text(section.cadence)
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(section.accent.tint)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(
                        Capsule(style: .continuous)
                            .fill(section.accent.tint.opacity(0.12))
                    )
            }

            Divider()
                .overlay(AIscendTheme.Colors.borderSubtle)

            VStack(spacing: AIscendTheme.Spacing.small) {
                ForEach(section.steps) { step in
                    RoutineSimpleStepRow(
                        title: step.title,
                        detail: step.detail,
                        symbol: step.symbol,
                        accent: step.accent,
                        isComplete: step.isComplete
                    ) {
                        onToggle(step)
                    }
                }
            }
        }
        .padding(AIscendTheme.Spacing.large)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceMuted.opacity(0.70))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(section.accent.tint.opacity(0.14), lineWidth: 1)
        )
    }
}

private struct RoutineSimpleBreakdownCard: View {
    let section: RoutineSection
    let onToggle: (RoutineStep) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                Text(section.title)
                    .aiscendTextStyle(.cardTitle)

                Text(section.subtitle)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                    .lineLimit(2)
            }

            Divider()
                .overlay(AIscendTheme.Colors.borderSubtle)

            VStack(spacing: AIscendTheme.Spacing.small) {
                ForEach(section.steps) { step in
                    RoutineSimpleStepRow(
                        title: step.title,
                        detail: step.detail,
                        symbol: step.symbol,
                        accent: step.accent,
                        isComplete: step.isComplete
                    ) {
                        onToggle(step)
                    }
                }
            }
        }
        .padding(AIscendTheme.Spacing.large)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceMuted.opacity(0.70))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(section.accent.tint.opacity(0.14), lineWidth: 1)
        )
    }
}

private struct RoutineSimpleStaticItem: Identifiable {
    let title: String
    let detail: String
    let symbol: String
    let accent: RoutineAccent
    let isComplete: Bool

    var id: String { title }
}

private struct SkinCareSimpleSection: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let cadence: String
    let symbol: String
    let accent: RoutineAccent
    let steps: [SkinCareSimpleStep]

    var completedCount: Int {
        steps.filter(\.isComplete).count
    }
}

private struct SkinCareSimpleStep: Identifiable {
    let id: String
    let title: String
    let detail: String
    let symbol: String
    let accent: RoutineAccent
    let isComplete: Bool
    let sourceTask: ScanGeneratedRoutineTask?
    let sourceStepCount: Int
    let completionKey: String?
    var timeLabel: String? = nil
    /// Reason, technique and timer phases for the guided session.
    var guide: SkinCareStepGuide? = nil

    var isGenerated: Bool {
        sourceTask != nil
    }
}

private struct RoutineProtocolSection: View {
    let title: String
    let steps: [SkinCareSimpleStep]
    let onToggle: (SkinCareSimpleStep) -> Void

    private var completedCount: Int {
        steps.filter(\.isComplete).count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(title.uppercased())
                    .font(.system(size: 12, weight: .semibold))
                    .tracking(0.6)
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)

                Spacer(minLength: AIscendTheme.Spacing.small)

                Text("\(completedCount)/\(steps.count)")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                    .monospacedDigit()
            }
            .padding(.bottom, AIscendTheme.Spacing.small)

            Divider().overlay(AIscendTheme.Colors.borderSubtle)

            VStack(spacing: 0) {
                ForEach(Array(steps.enumerated()), id: \.element.id) { index, step in
                    RoutineProtocolStepRow(
                        title: step.title,
                        detail: step.detail,
                        isComplete: step.isComplete,
                        timeLabel: step.timeLabel,
                        action: step.completionKey != nil ? { onToggle(step) } : nil
                    )

                    if index < steps.count - 1 {
                        Divider().overlay(AIscendTheme.Colors.borderSubtle.opacity(0.6))
                    }
                }
            }
        }
    }
}

private struct RoutineProtocolStepRow: View {
    let title: String
    let detail: String
    let isComplete: Bool
    let timeLabel: String?
    let action: (() -> Void)?

    var body: some View {
        Group {
            if let action {
                Button(action: action) { content }
                    .buttonStyle(.plain)
            } else {
                content
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var content: some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(isComplete ? AIscendTheme.Colors.textMuted : AIscendTheme.Colors.textPrimary)
                    .strikethrough(isComplete, pattern: .solid, color: AIscendTheme.Colors.textMuted)
                    .lineLimit(1)

                HStack(spacing: 5) {
                    if let timeLabel {
                        Text(timeLabel)
                            .monospacedDigit()
                        Text("·")
                    }

                    Text(detail)
                        .lineLimit(2)
                }
                .font(.system(size: 13))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
            }

            Spacer(minLength: AIscendTheme.Spacing.small)

            Image(systemName: isComplete ? "checkmark" : "circle")
                .font(.system(size: isComplete ? 14 : 16, weight: .semibold))
                .foregroundStyle(isComplete ? AIscendTheme.Colors.textPrimary : AIscendTheme.Colors.textMuted.opacity(0.45))
                .frame(width: 20)
        }
        .padding(.vertical, 11)
        .contentShape(Rectangle())
    }
}

private struct RoutineSimpleStaticBreakdownCard: View {
    let title: String
    let subtitle: String
    let accent: RoutineAccent
    let items: [RoutineSimpleStaticItem]

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                Text(title)
                    .aiscendTextStyle(.cardTitle)

                Text(subtitle)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
            }

            Divider()
                .overlay(AIscendTheme.Colors.borderSubtle)

            VStack(spacing: AIscendTheme.Spacing.small) {
                ForEach(items) { item in
                    RoutineSimpleStepRow(
                        title: item.title,
                        detail: item.detail,
                        symbol: item.symbol,
                        accent: item.accent,
                        isComplete: item.isComplete,
                        action: nil
                    )
                }
            }
        }
        .padding(AIscendTheme.Spacing.large)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceMuted.opacity(0.70))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(accent.tint.opacity(0.14), lineWidth: 1)
        )
    }
}

private struct RoutineSimpleStepRow: View {
    let title: String
    let detail: String
    let symbol: String
    let accent: RoutineAccent
    let isComplete: Bool
    let timeLabel: String?
    let action: (() -> Void)?

    init(
        title: String,
        detail: String,
        symbol: String,
        accent: RoutineAccent,
        isComplete: Bool,
        timeLabel: String? = nil,
        action: (() -> Void)? = nil
    ) {
        self.title = title
        self.detail = detail
        self.symbol = symbol
        self.accent = accent
        self.isComplete = isComplete
        self.timeLabel = timeLabel
        self.action = action
    }

    var body: some View {
        Group {
            if let action {
                Button(action: action) {
                    content
                }
                .buttonStyle(.plain)
            } else {
                content
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var content: some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
            Image(systemName: isComplete ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(isComplete ? accent.tint : AIscendTheme.Colors.textMuted)
                .frame(width: 28)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: AIscendTheme.Spacing.xSmall) {
                    Text(title)
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                        .foregroundStyle(isComplete ? AIscendTheme.Colors.textPrimary : AIscendTheme.Colors.textSecondary)
                        .lineLimit(2)

                    if let timeLabel {
                        Text(timeLabel)
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundStyle(accent.tint)
                            .monospacedDigit()
                    }
                }

                Text(detail)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                    .lineLimit(2)
            }

            Spacer(minLength: 0)

            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(accent.tint.opacity(isComplete ? 0.86 : 0.50))
                .frame(width: 18)
        }
        .padding(.vertical, AIscendTheme.Spacing.xSmall)
    }
}

private extension String {
    var nilIfEmpty: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

private struct RoutineQuickLogButton: View {
    let title: String
    let value: String
    let symbol: String
    let accent: RoutineAccent
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 7) {
                Image(systemName: symbol)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(accent.tint)
                Text(value)
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text(title)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, minHeight: 78, alignment: .leading)
            .padding(AIscendTheme.Spacing.small)
            .background(
                Color.white.opacity(0.045),
                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(accent.tint.opacity(0.14), lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title), \(value)")
        .accessibilityHint("Opens \(title) logging")
    }
}

private struct RoutinePlanRow: View {
    let title: String
    let detail: String
    let symbol: String

    private var isLocked: Bool { symbol == "lock.fill" }

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.medium) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(isLocked ? AIscendTheme.Colors.textMuted : AIscendTheme.Colors.accentGlow)
                .frame(width: 40, height: 40)
                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                Text(detail)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                    .lineLimit(2)
            }

            Spacer(minLength: 0)

            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
        }
        .padding(.horizontal, AIscendTheme.Spacing.medium)
        .padding(.vertical, AIscendTheme.Spacing.small)
        .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// Grouped surface for plan rows: one panel, rows split by hairlines.
private struct RoutinePlanList<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) {
            content
        }
        .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                .stroke(Color.white.opacity(0.07), lineWidth: 1)
        )
    }
}

private struct RoutinePlanDivider: View {
    var body: some View {
        Rectangle()
            .fill(AIscendTheme.Colors.divider)
            .frame(height: 1)
            .padding(.leading, 72)
    }
}

private struct RoutineDrillDownShell<Content: View>: View {
    @Environment(\.dismiss) private var dismiss

    let title: String
    private let content: Content

    init(title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AIscendBackdrop()
                ScrollView(showsIndicators: false) {
                    LazyVStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                        content
                    }
                    .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                    .padding(.top, AIscendTheme.Spacing.medium)
                    .padding(.bottom, AIscendTheme.Spacing.extraLarge)
                }
                .safeAreaInset(edge: .bottom) {
                    Color.clear.frame(height: AIscendTheme.Spacing.large)
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

private struct RoutineWorkspaceToggle: View {
    @Binding var selection: RoutineSectionDestination

    var body: some View {
        HStack(spacing: 6) {
            ForEach(RoutineSectionDestination.allCases) { tab in
                Button {
                    guard selection != tab else {
                        return
                    }
                    AIscendHaptics.selection()
                    withAnimation(AIscendTheme.Motion.reveal) {
                        selection = tab
                    }
                } label: {
                    Text(tab.title)
                        .aiscendTextStyle(.caption, color: selection == tab ? .white : AIscendTheme.Colors.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.78)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .padding(.horizontal, AIscendTheme.Spacing.xxSmall)
                        .background(
                            Capsule(style: .continuous)
                                .fill(
                                    selection == tab
                                        ? AnyShapeStyle(RoutineAccent.sky.gradient)
                                        : AnyShapeStyle(Color.clear)
                                )
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .stroke(
                                    selection == tab ? AIscendTheme.Colors.accentGlow.opacity(0.5) : Color.clear,
                                    lineWidth: 1
                                )
                        )
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("routine-section-\(tab.rawValue)")
                .accessibilityValue(selection == tab ? "Selected" : "")
            }
        }
        .padding(5)
        .background(
            Capsule(style: .continuous)
                .fill(Color.black.opacity(0.24))
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }
}

struct MoreHubView: View {
    @Bindable var model: AppModel
    @Bindable var session: AuthSessionStore
    @ObservedObject var dailyCheckInStore: DailyCheckInStore
    @ObservedObject var badgeManager: BadgeManager
    @ObservedObject var notificationManager: NotificationManager
    @ObservedObject var growthJourneyCoordinator: GrowthJourneyCoordinator
    let growthSystemService: GrowthSystemService
    let isPremium: Bool
    @Binding var isProtocolTrackerPresented: Bool
    let onStartFaceScan: () -> Void
    let onStartSkinScan: () -> Void
    let onStartLookalikeScan: () -> Void
    let onStartStyleScan: () -> Void
    let onBuildSkinCareRoutine: () -> Void
    let onStartGrowthAction: () -> Void
    let onOpenPreferences: () -> Void
    let onOpenNotifications: () -> Void
    let onOpenWidgets: () -> Void
    let onOpenLearn: () -> Void
    @State private var isVoiceMaxxingPresented = false
    @State private var isFacialTrainingPresented = false
    // Shared with Routine › Today. Its one-time import of the old Firestore copy only runs
    // when Facial Training opens, so the More tab costs no Firestore read.
    @ObservedObject private var facialTrainingStore = FacialTrainingStore.shared
    @AppStorage(AppPath.storageKey) private var appPathRaw = AppPath.face.rawValue

    private var isSkinPath: Bool {
        _ = appPathRaw
        return AppPath.current() == .skin
    }

    /// The skin path keeps only sections with no face scores or ratings in them.
    private var featureTabs: [MoreHubTab] {
        isSkinPath ? MoreHubTab.availableTabs.filter { [.learn, .sleep].contains($0) } : MoreHubTab.availableTabs
    }

    var body: some View {
        ZStack {
            AIscendBackdrop()
            DashboardAmbientLayer()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    HStack(alignment: .center, spacing: AIscendTheme.Spacing.medium) {
                        AIscendBrandMark(size: 48)

                        Spacer(minLength: 0)

                        AIscendBadge(title: "Menu", symbol: "square.grid.2x2.fill", style: .neutral)
                    }

                    // Both mention scores, which the skin path never shows.
                    if !isPremium, !isSkinPath {
                        ValueLeftOnTableBanner()
                    }

                    if !isSkinPath {
                        Button(action: onStartFaceScan) {
                            MoreFaceScanShortcut()
                        }
                        .buttonStyle(PressableScaleButtonStyle(pressedScale: 0.985, pressedOpacity: 0.96))
                        .accessibilityLabel("Start Face Scan")
                        .accessibilityHint("Opens the camera and begins a new facial scan")
                        .accessibilityIdentifier("more-start-face-scan")

                        ShareAIscendCard(source: "more")
                    }

                    VStack(spacing: AIscendTheme.Spacing.small) {
                        NavigationLink {
                            destinationView(for: .profile)
                        } label: {
                            MoreHubTabChip(tab: .profile)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("more-profile")
                    }

                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                        MoreHubGroupLabel(title: "Your settings")

                        AppPathSwitchRow()

                        ForEach(MoreHubTab.settingsTabs) { tab in
                            Button {
                                AIscendHaptics.selection()
                                openSetting(tab)
                            } label: {
                                MoreHubTabChip(tab: tab)
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier(tab.accessibilityIdentifier)
                        }
                    }

                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                        MoreHubGroupLabel(title: "Features")

                        ForEach(featureTabs) { tab in
                            if tab.isComingSoon {
                                Button(action: {}) {
                                    MoreHubTabChip(tab: tab, isDisabled: true)
                                }
                                .buttonStyle(.plain)
                                .disabled(true)
                                .accessibilityLabel("\(tab.rawValue), coming soon")
                                .accessibilityHint("This feature is currently unavailable")
                                .accessibilityIdentifier(tab.accessibilityIdentifier)
                            } else if tab == .voiceMaxxing {
                                Button {
                                    isVoiceMaxxingPresented = true
                                } label: {
                                    MoreHubTabChip(tab: tab, isPremiumLocked: !isPremium)
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("more-voice-maxxing")
                            } else if tab == .facialTraining {
                                Button {
                                    isFacialTrainingPresented = true
                                } label: {
                                    MoreHubTabChip(tab: tab)
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier(tab.accessibilityIdentifier)
                            } else if tab == .learn {
                                Button(action: onOpenLearn) {
                                    MoreHubTabChip(tab: tab)
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier(tab.accessibilityIdentifier)
                            } else if tab == .peptideTracking {
                                Button {
                                    isProtocolTrackerPresented = true
                                } label: {
                                    MoreHubTabChip(tab: tab)
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("more-peptide-tracking")
                            } else {
                                NavigationLink {
                                    destinationView(for: tab)
                                } label: {
                                    MoreHubTabChip(tab: tab, isPremiumLocked: !isPremium && tab.isPremiumSection)
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier(tab.accessibilityIdentifier)
                            }
                        }
                    }
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, AIscendTheme.Spacing.xLarge)
                .padding(.bottom, AIscendTheme.Layout.floatingTabBarClearance)
            }
            .aiscendPausesAnimationsWhileScrolling()
        }
        .toolbar(.hidden, for: .navigationBar)
        .fullScreenCover(isPresented: $isVoiceMaxxingPresented) {
            MoreVoiceMaxxingRouteView(
                userID: session.user?.id ?? "local-user",
                notificationManager: notificationManager
            )
        }
        .fullScreenCover(isPresented: $isFacialTrainingPresented) {
            FacialTrainingView(store: facialTrainingStore, notificationManager: notificationManager) {
                isFacialTrainingPresented = false
            }
            .task {
                facialTrainingStore.applyAuthenticatedUserID(session.user?.id)
                await facialTrainingStore.importLegacyRemoteIfNeeded()
            }
        }
        .fullScreenCover(isPresented: $isProtocolTrackerPresented) {
            ProtocolTrackerRootView(
                authenticatedUserID: session.user?.id,
                userDisplayName: session.user?.displayName ?? model.profile.displayName,
                notificationManager: notificationManager
            )
        }
    }

    private func openSetting(_ tab: MoreHubTab) {
        switch tab {
        case .preferences:
            onOpenPreferences()
        case .notifications:
            onOpenNotifications()
        case .widgets:
            onOpenWidgets()
        case .connectedApps:
            // MainTabContainer presents it from the deep link, like the widget/notification routes.
            if let url = URL(string: "aiscend://connected-apps") { UIApplication.shared.open(url) }
        default:
            break
        }
    }

    @ViewBuilder
    private func destinationView(for tab: MoreHubTab) -> some View {
        switch tab {
        case .growth:
            GrowthHubView(
                userID: session.user?.id ?? "local-user",
                journey: growthJourneyCoordinator,
                service: growthSystemService,
                notificationManager: notificationManager,
                onStartNextAction: onStartGrowthAction
            )
        case .profile:
            AccountView(
                model: model,
                session: session,
                dailyCheckInStore: dailyCheckInStore,
                badgeManager: badgeManager,
                notificationManager: notificationManager
            )
        case .skinLabs:
            AIscendSkinLabsRouteView(
                authenticatedUserUID: session.user?.id,
                onStartSkinScan: onStartSkinScan,
                onBuildSkinCareRoutine: onBuildSkinCareRoutine
            )
        case .lookalike:
            CelebrityLookalikeView(onStartScan: onStartLookalikeScan)
        case .style:
            PremiumFeatureLockGate(feature: .styleAnalysis, content: .style) {
                AIscendStyleDashboardView(onStartScan: onStartStyleScan)
            }
        case .sleep:
            SleepCoachView(
                notificationManager: notificationManager,
                userID: session.user?.id,
                profileWakeMinutes: model.profile.lifestyle.wakeMinutes,
                profileBedMinutes: model.profile.lifestyle.bedMinutes
            )
        case .peptideTracking, .gymaxxing, .hormones:
            EmptyView()
        case .ratings:
            PremiumFeatureLockGate(feature: .advancedRatings, content: .ratings) {
                RatingsView()
            }
        case .voiceMaxxing, .preferences, .notifications, .widgets, .connectedApps, .learn, .facialTraining:
            EmptyView()
        }
    }
}

private struct MoreHubGroupLabel: View {
    let title: String

    var body: some View {
        Text(title.uppercased())
            .font(.system(size: 11, weight: .bold, design: .rounded))
            .tracking(1.1)
            .foregroundStyle(AIscendTheme.Colors.textMuted)
            .padding(.leading, AIscendTheme.Spacing.xSmall)
            .padding(.top, AIscendTheme.Spacing.xSmall)
    }
}

private struct MoreFaceScanShortcut: View {
    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.medium) {
            ZStack {
                RoundedRectangle(cornerRadius: 17, style: .continuous)
                    .fill(Color.white.opacity(0.14))

                Image(systemName: "viewfinder.circle.fill")
                    .font(.system(size: 23, weight: .semibold))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
            }
            .frame(width: 50, height: 50)

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                HStack(spacing: AIscendTheme.Spacing.xSmall) {
                    Text("Start Face Scan")
                        .aiscendTextStyle(.cardTitle)

                    AIscendBadge(
                        title: "Shortcut",
                        symbol: "bolt.fill",
                        style: .accent
                    )
                }

                Text("Open the camera and begin a new facial analysis.")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: AIscendTheme.Spacing.small)

            Image(systemName: "arrow.up.right")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .frame(width: 34, height: 34)
                .background(Color.white.opacity(0.10), in: Circle())
        }
        .padding(AIscendTheme.Spacing.mediumLarge)
        .frame(maxWidth: .infinity, minHeight: 92, alignment: .leading)
        .background(
            LinearGradient(
                colors: [
                    AIscendTheme.Colors.accentPrimary.opacity(0.58),
                    AIscendTheme.Colors.accentDeep.opacity(0.42),
                    AIscendTheme.Colors.surfaceMuted.opacity(0.96)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(AIscendTheme.Colors.accentGlow.opacity(0.34), lineWidth: 1)
        )
        .shadow(color: AIscendTheme.Colors.accentPrimary.opacity(0.18), radius: 18, x: 0, y: 9)
    }
}

private enum MoreHubTab: String, CaseIterable, Identifiable {
    case profile = "Profile"
    case growth = "Growth"
    case skinLabs = "Skin Labs"
    case lookalike = "Lookalike"
    case style = "Style"
    case peptideTracking = "Peptide Tracking"
    case sleep = "Sleep"
    case facialTraining = "Facial Training"
    case learn = "Learn"
    case ratings = "Ratings"
    case voiceMaxxing = "Voice Maxxing"
    case gymaxxing = "Gymaxxing"
    case hormones = "Hormones"
    case preferences = "Preferences"
    case notifications = "Notifications"
    case widgets = "Widgets"
    case connectedApps = "Connected apps"

    var id: String { rawValue }

    /// Opened as sheets from the "Your settings" group, not pushed.
    static let settingsTabs: [MoreHubTab] = [.preferences, .notifications, .widgets, .connectedApps]

    static var availableTabs: [MoreHubTab] {
        // Unreleased sections stay hidden: App Review rejects "coming soon"
        // placeholders (Guideline 2.1). Flip `isComingSoon` to ship one.
        [.learn, .sleep, .facialTraining, .growth, .skinLabs, .ratings, .voiceMaxxing, .gymaxxing, .hormones, .peptideTracking, .style, .lookalike]
            .filter { !$0.isComingSoon }
    }

    var accessibilityIdentifier: String {
        "more-\(rawValue.lowercased().replacingOccurrences(of: " ", with: "-"))"
    }

    var isPremiumSection: Bool {
        switch self {
        case .style, .ratings, .voiceMaxxing:
            true
        default:
            false
        }
    }

    var isComingSoon: Bool {
        switch self {
        // Ratings and Voice Maxxing are closed for now, so `availableTabs` hides them.
        case .lookalike, .gymaxxing, .hormones, .ratings, .voiceMaxxing:
            true
        default:
            false
        }
    }

    var symbol: String {
        switch self {
        case .growth:
            "arrow.up.right.circle.fill"
        case .profile:
            "person.crop.circle.fill"
        case .skinLabs:
            "face.dashed"
        case .lookalike:
            "person.2.fill"
        case .style:
            "tshirt.fill"
        case .peptideTracking:
            "waveform.path.ecg.rectangle.fill"
        case .sleep:
            "moon.zzz.fill"
        case .facialTraining:
            "face.smiling"
        case .learn:
            "book.fill"
        case .ratings:
            "rectangle.split.2x1.fill"
        case .voiceMaxxing:
            "waveform.and.mic"
        case .gymaxxing:
            "dumbbell.fill"
        case .hormones:
            "cross.case.fill"
        case .preferences:
            "slider.horizontal.3"
        case .notifications:
            "bell.badge.fill"
        case .widgets:
            "square.grid.2x2.fill"
        case .connectedApps:
            "link"
        }
    }

    var subtitle: String {
        switch self {
        case .growth:
            "Timeline, Weekly Ascend, habit plans, automaticity, recovery, and private accountability."
        case .profile:
            "Account, privacy, subscription, and routine controls."
        case .skinLabs:
            "Run up to two skin analyses each week and revisit previous results."
        case .lookalike:
            "Celebrity matching is temporarily unavailable."
        case .style:
            "Palette, grooming, and outfit guidance from face analysis."
        case .sleep:
            "Log nights, see your rhythm, and plan a wind-down with Cendi."
        case .facialTraining:
            "Facial exercises and lymphatic massage with animated form guides."
        case .learn:
            "Two-minute lessons with Cendi, sources linked."
        case .peptideTracking:
            "Peptides, doses, inventory, active levels, bloodwork, documents, and daily notes inside AIscend."
        case .ratings:
            "Community ratings are closed for now."
        case .voiceMaxxing:
            "Voice training is locked for now while we rebuild it."
        case .gymaxxing:
            "Training, strength, recovery, and physique progress in one focused space."
        case .hormones:
            "A clear place for hormone education, bloodwork context, and health tracking."
        case .preferences:
            "Goals, focus, schedule, body and sounds. Change any onboarding answer."
        case .notifications:
            "Pick which reminders you get, when they arrive and how many."
        case .widgets:
            "Put your scan progress, streak and water on your Home and Lock Screen."
        case .connectedApps:
            "Apple Health and your calorie or fitness app. Read-only, stays on your iPhone."
        }
    }

    var statusLabel: String {
        isComingSoon ? "Coming soon" : "Open"
    }

    var accentColor: Color {
        switch self {
        case .growth:
            AIscendTheme.Colors.accentGlow
        case .profile:
            Color(hex: "8B9CFF")
        case .skinLabs:
            Color(hex: "2DD4BF")
        case .ratings:
            Color(hex: "FACC15")
        case .voiceMaxxing:
            Color(hex: "38BDF8")
        case .gymaxxing:
            Color(hex: "A3E635")
        case .hormones:
            Color(hex: "FB7185")
        case .peptideTracking:
            Color(hex: "F472B6")
        case .sleep:
            Color(hex: "8DA2FF")
        case .facialTraining:
            Color(hex: "34D399")
        case .learn:
            Color(hex: "F0ABFC")
        case .style:
            Color(hex: "FB923C")
        case .lookalike:
            Color(hex: "C084FC")
        case .preferences:
            Color(hex: "A78BFA")
        case .notifications:
            Color(hex: "F59E0B")
        case .widgets:
            Color(hex: "22D3EE")
        case .connectedApps:
            Color(hex: "34D399")
        }
    }
}

private struct MoreHubTabChip: View {
    let tab: MoreHubTab
    var isDisabled = false
    var isPremiumLocked = false

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.medium) {
            ZStack {
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .fill(tab.accentColor.opacity(isDisabled ? 0.11 : 0.17))
                    .overlay(
                        RoundedRectangle(cornerRadius: 15, style: .continuous)
                            .stroke(tab.accentColor.opacity(isDisabled ? 0.25 : 0.40), lineWidth: 1)
                    )

                Image(systemName: tab.symbol)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(tab.accentColor.opacity(isDisabled ? 0.74 : 1))
            }
            .frame(width: 44, height: 44)

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                HStack(spacing: AIscendTheme.Spacing.xSmall) {
                    Text(tab.rawValue)
                        .aiscendTextStyle(
                            .cardTitle,
                            color: isDisabled ? AIscendTheme.Colors.textMuted : AIscendTheme.Colors.textPrimary
                        )
                        .lineLimit(1)

                    if isPremiumLocked {
                        AIscendBadge(title: "Premium", symbol: "crown.fill", style: .accent)
                    } else {
                        AIscendBadge(
                            title: tab.statusLabel,
                            symbol: isDisabled ? "clock.fill" : "checkmark.circle.fill",
                            style: .neutral
                        )
                    }
                }

                Text(tab.subtitle)
                    .aiscendTextStyle(
                        .caption,
                        color: isDisabled ? AIscendTheme.Colors.textMuted : AIscendTheme.Colors.textSecondary
                    )
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: AIscendTheme.Spacing.small)

            Image(systemName: isDisabled || isPremiumLocked ? "lock.fill" : "chevron.right")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(tab.accentColor.opacity(isDisabled ? 0.72 : 0.92))
        }
        .padding(AIscendTheme.Spacing.mediumLarge)
        .frame(maxWidth: .infinity, minHeight: 88, alignment: .leading)
        .background(
            LinearGradient(
                colors: [
                    tab.accentColor.opacity(isDisabled ? 0.12 : 0.17),
                    AIscendTheme.Colors.surfaceMuted.opacity(0.94)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(tab.accentColor.opacity(isDisabled ? 0.22 : 0.32), lineWidth: 1)
        )
        .shadow(color: tab.accentColor.opacity(isDisabled ? 0.04 : 0.09), radius: 12, x: 0, y: 7)
    }
}

private struct MoreVoiceMaxxingRouteView: View {
    @Environment(\.dismiss) private var dismiss

    let userID: String
    @ObservedObject var notificationManager: NotificationManager

    var body: some View {
        PremiumFeatureLockGate(
            feature: .voiceMaxxing,
            content: .voiceMaxxing,
            onClose: { dismiss() }
        ) {
            voiceDashboard
        }
    }

    private var voiceDashboard: some View {
        VoiceMaxxingDashboardView(
            userId: userID,
            notificationManager: notificationManager
        )
        .safeAreaInset(edge: .top, spacing: 0) {
            HStack {
                Button {
                    dismiss()
                } label: {
                    Label("Back", systemImage: "chevron.left")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .padding(.horizontal, AIscendTheme.Spacing.medium)
                        .frame(height: 40)
                        .background(
                            Capsule(style: .continuous)
                                .fill(AIscendTheme.Colors.surfaceGlass.opacity(0.96))
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Back to More")

                Spacer()
            }
            .padding(.horizontal, AIscendTheme.Spacing.screenInset)
            .padding(.vertical, AIscendTheme.Spacing.xSmall)
            .background(AIscendTheme.Colors.appBackground.opacity(0.94))
        }
    }
}

private enum MoreHubSection: String, CaseIterable, Identifiable {
    case profile = "Profile"
    case leaderboard = "Leaderboard"
    case lookalike = "Lookalike"
    case skinLab = "Skin Lab"
    case peptideTracking = "Peptide Tracking"
    case threeDLab = "3D Lab"

    var id: String { rawValue }

    var title: String { rawValue }

    var symbol: String {
        switch self {
        case .profile:
            "person.crop.circle.fill"
        case .leaderboard:
            "trophy.fill"
        case .lookalike:
            "person.2.fill"
        case .skinLab:
            "sparkles"
        case .peptideTracking:
            "waveform.path.ecg.rectangle.fill"
        case .threeDLab:
            "cube.fill"
        }
    }

    var accent: RoutineAccent {
        switch self {
        case .profile:
            .sky
        case .leaderboard:
            .dawn
        case .lookalike:
            .dawn
        case .skinLab:
            .mint
        case .peptideTracking:
            .sky
        case .threeDLab:
            .sky
        }
    }

    var heroEyebrow: String {
        switch self {
        case .profile:
            "Profile"
        case .leaderboard:
            "Leaderboard"
        case .lookalike:
            "Instant match"
        case .skinLab:
            "Skin diagnostics"
        case .peptideTracking:
            "Peptide tracker"
        case .threeDLab:
            "Spatial read"
        }
    }

    var heroTitle: String {
        switch self {
        case .profile:
            "Profile"
        case .leaderboard:
            "Leaderboard"
        case .lookalike:
            "Celebrity Lookalike"
        case .skinLab:
            "Skin Lab"
        case .peptideTracking:
            "AIscend Peptide Tracking"
        case .threeDLab:
            "3D Lab"
        }
    }

    var heroSubtitle: String {
        switch self {
        case .profile:
            "Your private AIscend workspace"
        case .leaderboard:
            "A low-pressure XP board for consistency, streaks, and routine completion is being prepared inside More."
        case .lookalike:
            "Fast similarity matching, reference stacks, and aesthetic inspiration boards are being shaped into a one-tap experience."
        case .skinLab:
            "Texture reads, clarity tracking, and routine-response visuals are being built as a calmer diagnostics layer."
        case .peptideTracking:
            "Track peptides, doses, metrics, and progress in one control centre."
        case .threeDLab:
            "Depth-guided face maps, angle replay, and structure overlays are on deck for a more spatial read of progress."
        }
    }

    var modeLabel: String {
        switch self {
        case .profile:
            "Live"
        case .leaderboard:
            "Soon"
        case .lookalike:
            "Style"
        case .skinLab:
            "Analysis"
        case .peptideTracking:
            "Tracking"
        case .threeDLab:
            "Depth"
        }
    }

    var rootSummary: String {
        switch self {
        case .profile:
            "Open your full profile page with account identity, routine settings, and workspace controls."
        case .leaderboard:
            "Preview the coming-soon leaderboard space for XP, consistency rank, and streak comparison."
        case .lookalike:
            "Preview the future similarity and reference engine as its own dedicated lab page."
        case .skinLab:
            "Open the upcoming skin diagnostics surface with cleaner tracking and visual feedback."
        case .peptideTracking:
            "Open the Peptide Tracking control centre for doses, metrics, bloodwork, documents, and journal context."
        case .threeDLab:
            "Step into the future 3D structure page for depth, angle, and symmetry experiments."
        }
    }

    var previewTitle: String {
        switch self {
        case .profile:
            "Profile"
        case .leaderboard:
            "A leaderboard designed around consistency without making progress feel noisy"
        case .lookalike:
            "A fast celebrity-reference layer without turning the app into a gimmick"
        case .skinLab:
            "A cleaner diagnostics board for tone, texture, and routine feedback"
        case .peptideTracking:
            "A careful coming-soon page for peptide schedules and personal notes"
        case .threeDLab:
            "A spatial lab for structure, angles, and 3D-style visual context"
        }
    }

    var previewBody: String {
        switch self {
        case .profile:
            "Profile"
        case .leaderboard:
            "The board is planned as a quiet routine surface: XP movement, weekly rank, streak context, and comparison that stays opt-in rather than crowding the daily plan."
        case .lookalike:
            "The goal is instant visual payoff: take a scan, surface strong public-reference matches, and translate them into styling ideas that still feel aligned with your own face."
        case .skinLab:
            "This lab is aimed at clearer skin-quality reads, not louder dashboards. Expect cleaner scoring, visual overlays, and easier before-and-after comparisons."
        case .peptideTracking:
            "This section is planned as a simple tracker, not medical advice: log dates, doses, notes, and reminders while keeping safety context clear and easy to review."
        case .threeDLab:
            "3D Lab is being designed as a premium-feeling structure surface with depth-aware comparisons, rotation previews, and a more architectural read of change over time."
        }
    }

    var teasers: [MoreHubTeaser] {
        switch self {
        case .profile:
            return []
        case .leaderboard:
            return [
                MoreHubTeaser(title: "XP ladder", detail: "See level movement from routine completion, hydration, and check-ins.", symbol: "chart.line.uptrend.xyaxis", accent: .dawn),
                MoreHubTeaser(title: "Consistency rank", detail: "Compare steady weekly execution without turning every day into a contest.", symbol: "list.number", accent: .sky),
                MoreHubTeaser(title: "Streak context", detail: "Keep streak pressure readable with freeze and recovery context nearby.", symbol: "flame.fill", accent: .mint)
            ]
        case .lookalike:
            return [
                MoreHubTeaser(title: "Instant match", detail: "One-tap celebrity similarity board with ranked visual matches.", symbol: "bolt.fill", accent: .dawn),
                MoreHubTeaser(title: "Reference wall", detail: "Swipe through styling references that echo your strongest facial cues.", symbol: "square.stack.fill", accent: .sky),
                MoreHubTeaser(title: "Vibe transfer", detail: "Translate public looks into grounded haircut, beard, or framing ideas.", symbol: "sparkles", accent: .mint)
            ]
        case .skinLab:
            return [
                MoreHubTeaser(title: "Texture map", detail: "See surface changes with cleaner visual emphasis instead of noisy charts.", symbol: "waveform.path.ecg", accent: .mint),
                MoreHubTeaser(title: "Barrier read", detail: "Track recovery, irritation risk, and support signals in one place.", symbol: "shield.fill", accent: .sky),
                MoreHubTeaser(title: "Routine response", detail: "Understand what products and habits are actually moving the skin.", symbol: "drop.fill", accent: .dawn)
            ]
        case .peptideTracking:
            return [
                MoreHubTeaser(title: "Dose log", detail: "Track schedule, dose notes, and cycle timing in one clean timeline.", symbol: "calendar.badge.clock", accent: .sky),
                MoreHubTeaser(title: "Reminder stack", detail: "Plan check-ins, refill dates, and consistency nudges without clutter.", symbol: "bell.badge.fill", accent: .mint),
                MoreHubTeaser(title: "Progress notes", detail: "Attach subjective notes and routine context beside each entry.", symbol: "note.text", accent: .dawn)
            ]
        case .threeDLab:
            return [
                MoreHubTeaser(title: "Depth mesh", detail: "Preview a more dimensional read of face structure and volume.", symbol: "cube.fill", accent: .sky),
                MoreHubTeaser(title: "Angle replay", detail: "Spin through saved viewpoints and compare them more naturally.", symbol: "rotate.right.fill", accent: .dawn),
                MoreHubTeaser(title: "Symmetry volume", detail: "Spot asymmetry and structural balance with a stronger spatial frame.", symbol: "square.grid.3x3.fill", accent: .mint)
            ]
        }
    }
}

private struct MoreHubTeaser: Identifiable {
    let title: String
    let detail: String
    let symbol: String
    let accent: RoutineAccent

    var id: String { title }
}

private struct MoreHubSectionChip: View {
    let section: MoreHubSection
    let isSelected: Bool

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            Image(systemName: section.symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(isSelected ? AIscendTheme.Colors.textPrimary : AIscendTheme.Colors.textSecondary)

            Text(section.title)
                .aiscendTextStyle(.caption, color: isSelected ? AIscendTheme.Colors.textPrimary : AIscendTheme.Colors.textSecondary)
        }
        .padding(.horizontal, AIscendTheme.Spacing.medium)
        .padding(.vertical, AIscendTheme.Spacing.small)
        .background(
            Capsule(style: .continuous)
                .fill(
                    isSelected
                    ? AnyShapeStyle(section.accent.gradient)
                    : AnyShapeStyle(AIscendTheme.Colors.surfaceHighlight.opacity(0.72))
                )
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke(
                    isSelected ? section.accent.tint.opacity(0.20) : AIscendTheme.Colors.borderSubtle,
                    lineWidth: 1
                )
        )
        .shadow(color: isSelected ? section.accent.glow : .clear, radius: 18, x: 0, y: 8)
    }
}

private struct MoreHubTeaserCard: View {
    let teaser: MoreHubTeaser

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(alignment: .top) {
                AIscendIconOrb(symbol: teaser.symbol, accent: teaser.accent, size: 42)

                Spacer(minLength: 0)

                AIscendBadge(title: "Soon", symbol: "clock.fill", style: .neutral)
            }

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                Text(teaser.title)
                    .aiscendTextStyle(.cardTitle)

                Text(teaser.detail)
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 176, alignment: .topLeading)
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel(.elevated)
    }
}

private struct MoreHubDestinationCard: View {
    let section: MoreHubSection

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.medium) {
            AIscendIconOrb(symbol: section.symbol, accent: section.accent, size: 48)

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                HStack(spacing: AIscendTheme.Spacing.xSmall) {
                    Text(section.title)
                        .aiscendTextStyle(.cardTitle)

                    if section != .profile {
                        AIscendBadge(title: "Preview", symbol: "clock.fill", style: .neutral)
                    }
                }

                Text(section.rootSummary)
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: AIscendTheme.Spacing.small)

            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
        }
        .padding(AIscendTheme.Spacing.large)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.extraLarge, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceMuted.opacity(0.94))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.extraLarge, style: .continuous)
                .stroke(section.accent.tint.opacity(0.14), lineWidth: 1)
        )
    }
}

private struct MoreLabDetailView: View {
    @Environment(\.dismiss) private var dismiss
    let section: MoreHubSection

    var body: some View {
        ZStack {
            AIscendBackdrop()
            DashboardAmbientLayer()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    HStack {
                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                                .frame(width: 40, height: 40)
                                .background(
                                    Circle()
                                        .fill(AIscendTheme.Colors.surfaceGlass)
                                )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Close \(section.title)")

                        Spacer(minLength: 0)
                    }

                    AIscendEditorialHeroCard(
                        eyebrow: section.heroEyebrow,
                        title: section.heroTitle,
                        subtitle: section.heroSubtitle,
                        accent: section.accent
                    ) {
                        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                            AIscendBadge(
                                title: "Coming soon",
                                symbol: "clock.fill",
                                style: .accent
                            )

                            ViewThatFits(in: .horizontal) {
                                HStack(spacing: AIscendTheme.Spacing.small) {
                                    AIscendStatChip(title: "Status", value: "Preview", symbol: "sparkles", accent: section.accent)
                                    AIscendStatChip(title: "Mode", value: section.modeLabel, symbol: section.symbol, accent: section.accent)
                                    AIscendStatChip(title: "Launch", value: "Soon", symbol: "arrow.up.right", accent: .dawn)
                                }

                                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                                    AIscendStatChip(title: "Status", value: "Preview", symbol: "sparkles", accent: section.accent)
                                    AIscendStatChip(title: "Mode", value: section.modeLabel, symbol: section.symbol, accent: section.accent)
                                    AIscendStatChip(title: "Launch", value: "Soon", symbol: "arrow.up.right", accent: .dawn)
                                }
                            }
                        }
                    }

                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: AIscendTheme.Spacing.small) {
                        ForEach(section.teasers) { teaser in
                            MoreHubTeaserCard(teaser: teaser)
                        }
                    }

                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                        AIscendBadge(
                            title: "Early preview",
                            symbol: "square.stack.fill",
                            style: .neutral
                        )

                        Text(section.previewTitle)
                            .aiscendTextStyle(.sectionTitle)

                        Text(section.previewBody)
                            .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                    }
                    .padding(AIscendTheme.Spacing.large)
                    .aiscendPanel(.hero)
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, AIscendTheme.Spacing.large)
                .padding(.bottom, AIscendTheme.Layout.floatingTabBarClearance)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
    }
}

private struct RoutineSlateMetric: View {
    let title: String
    let value: String
    let detail: String
    let accent: RoutineAccent

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
            Text(title)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)

            Text(value)
                .font(.system(size: 24, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)

            Text(detail)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.82))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(accent.tint.opacity(0.18), lineWidth: 1)
        )
    }
}

struct RoutineBlueprintView: View {
    @Bindable var model: AppModel
    @ObservedObject var dailyCheckInStore: DailyCheckInStore
    @ObservedObject var badgeManager: BadgeManager
    let onOpenCheckIn: () -> Void
    let onOpenConsistency: () -> Void

    var body: some View {
        ZStack {
            AIscendBackdrop()
            DashboardAmbientLayer()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xLarge) {
                    blueprintHero
                    consistencyPanel
                    intentionPanel
                    anchorPanel
                    routineSections
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, AIscendTheme.Spacing.large)
                .padding(.bottom, AIscendTheme.Layout.floatingTabBarClearance)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private var consistencyPanel: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            AIscendSectionHeader(
                eyebrow: "Consistency",
                title: dailyCheckInStore.hasCheckedInToday ? "Today's chain is protected" : "Today's chain is still open",
                subtitle: "AIscend keeps the routine tied to a daily accountability loop so the plan feels lived, not just admired."
            )

            HStack(spacing: AIscendTheme.Spacing.small) {
                AIscendMetricCard(
                    title: "Current streak",
                    value: "\(dailyCheckInStore.snapshot.currentStreak)d",
                    detail: dailyCheckInStore.snapshot.motivationalLine,
                    symbol: dailyCheckInStore.hasCheckedInToday ? "checkmark.seal.fill" : "flame.fill",
                    accent: .sky,
                    highlighted: true
                )
                AIscendMetricCard(
                    title: "Badges",
                    value: "\(badgeManager.earnedCount)",
                    detail: "Quiet status markers earned through follow-through.",
                    symbol: "sparkles",
                    accent: .mint
                )
            }

            HStack(spacing: AIscendTheme.Spacing.small) {
                Button(action: onOpenCheckIn) {
                    AIscendButtonLabel(
                        title: dailyCheckInStore.hasCheckedInToday ? "Review Daily Check-In" : "Complete Daily Check-In",
                        leadingSymbol: "calendar.badge.checkmark"
                    )
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))

                Button(action: onOpenConsistency) {
                    AIscendButtonLabel(title: "Open Streaks", leadingSymbol: "flame.fill")
                }
                .buttonStyle(AIscendButtonStyle(variant: .secondary))
            }

        }
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel(.elevated)
    }

    private var blueprintHero: some View {
        AIscendEditorialHeroCard(
            eyebrow: "Routine blueprint",
            title: "Your current operating structure",
            subtitle: "AIscend is applying the following routine model. Change it any time from Preferences.",
            accent: .sky
        ) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: AIscendTheme.Spacing.small) {
                    AIscendStatChip(title: "Focus", value: model.profile.focusTrack.title, symbol: model.profile.focusTrack.symbol, accent: .sky)
                    AIscendStatChip(title: "Wake", value: model.profile.wakeLabel, symbol: "alarm.fill", accent: .dawn)
                    AIscendStatChip(title: "Anchors", value: "\(max(model.profile.anchors.count, 1)) active", symbol: "sparkles.rectangle.stack", accent: .mint)
                }

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                    AIscendStatChip(title: "Focus", value: model.profile.focusTrack.title, symbol: model.profile.focusTrack.symbol, accent: .sky)
                    AIscendStatChip(title: "Wake", value: model.profile.wakeLabel, symbol: "alarm.fill", accent: .dawn)
                    AIscendStatChip(title: "Anchors", value: "\(max(model.profile.anchors.count, 1)) active", symbol: "sparkles.rectangle.stack", accent: .mint)
                }
            }
        }
    }

    private var intentionPanel: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            AIscendSectionHeader(
                eyebrow: "Intent",
                title: "What the system is optimized around",
                subtitle: model.profile.intention
            )

            HStack(spacing: AIscendTheme.Spacing.small) {
                compactMetric(
                    title: "Identity",
                    value: model.profile.displayName,
                    symbol: "figure.hiking"
                )
                compactMetric(
                    title: "Wake-up",
                    value: model.profile.wakeLabel,
                    symbol: "clock.fill"
                )
            }
        }
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel(.elevated)
    }

    private var anchorPanel: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            AIscendSectionHeader(
                eyebrow: "Anchors",
                title: "Stability drivers",
                subtitle: "These are the habit anchors currently supporting the operating model."
            )

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: AIscendTheme.Spacing.small) {
                ForEach(model.profile.anchors, id: \.self) { anchor in
                    AIscendCapsule(title: anchor.title, symbol: anchor.symbol, isActive: true)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, AIscendTheme.Spacing.xSmall)
                }
            }

            if model.profile.anchors.isEmpty {
                Text("No anchors are active yet.")
                    .aiscendTextStyle(.secondaryBody)
            }
        }
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel(.standard)
    }

    private var routineSections: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            AIscendSectionHeader(
                eyebrow: "Flow",
                title: "How the day is sequenced",
                subtitle: "Each section below maps the current operating mode into a concrete cadence."
            )

            ForEach(model.routineSections) { section in
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                    HStack {
                        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                            Text(section.title)
                                .aiscendTextStyle(.sectionTitle)

                            Text(section.subtitle)
                                .aiscendTextStyle(.body)
                        }

                        Spacer()

                        AIscendBadge(
                            title: "\(section.steps.count) steps",
                            symbol: "list.number",
                            style: .neutral
                        )
                    }

                    ForEach(Array(section.steps.enumerated()), id: \.element.id) { index, step in
                        routineStepRow(
                            step: step,
                            index: index + 1,
                            isLast: index == section.steps.count - 1
                        )
                    }
                }
                .padding(AIscendTheme.Spacing.large)
                .aiscendPanel(.standard)
            }
        }
    }

    private func compactMetric(title: String, value: String, symbol: String) -> some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            AIscendIconOrb(symbol: symbol, accent: .dawn, size: 38)

            Text(title)
                .aiscendTextStyle(.caption)

            Text(value)
                .aiscendTextStyle(.cardTitle)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AIscendTheme.Spacing.mediumLarge)
        .aiscendPanel(.muted)
    }

    private func routineStepRow(step: RoutineStep, index: Int, isLast: Bool) -> some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
            VStack(spacing: 0) {
                ZStack {
                    Circle()
                        .fill(step.accent.gradient.opacity(0.24))
                        .frame(width: 34, height: 34)

                    Text("\(index)")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
                }

                if !isLast {
                    RoundedRectangle(cornerRadius: 999, style: .continuous)
                        .fill(step.accent.tint.opacity(0.22))
                        .frame(width: 2, height: 34)
                        .padding(.top, AIscendTheme.Spacing.xSmall)
                }
            }

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                HStack(spacing: AIscendTheme.Spacing.small) {
                    AIscendIconOrb(symbol: step.symbol, accent: step.accent, size: 38)

                    Text(step.title)
                        .aiscendTextStyle(.cardTitle)
                }

                Text(step.detail)
                    .aiscendTextStyle(.body)
            }

            Spacer()
        }
        .padding(AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.68))
                .overlay(
                    RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                        .fill(Color.white.opacity(0.02))
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }
}

struct AccountView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var model: AppModel
    @Bindable var session: AuthSessionStore
    @ObservedObject var dailyCheckInStore: DailyCheckInStore
    @ObservedObject var badgeManager: BadgeManager
    @ObservedObject var notificationManager: NotificationManager
    @State private var draftName = ""
    @State private var hasHydratedNameDraft = false
    @State private var selectedAvatarItem: PhotosPickerItem?
    @State private var profileMessage: String?
    @State private var isDeletingAccount = false
    @State private var showingAccountExitForm = false
    @State private var showingFaceDataDisclosure = false
    @State private var showingNotificationSettings = false
    @State private var showingReferralDashboard = false
    @State private var showingFeatureBoard = false
    @State private var showingPersonalization = false
    @State private var showingScheduleSettings = false
    @State private var showingSubscriptionDetail = false
    @State private var showingManageSubscriptions = false
    @State private var showingRefundRequest = false
    /// Apple subscription on this Apple ID; nil hides the refund button (web plan, or bought on another Apple ID).
    @State private var appleSubscription: AppleSubscriptionSnapshot?
    @State private var showingHealthConnect = false
    @State private var showingMyFitnessPalGuide = false
    @State private var showingWidgetGallery = false
    @ObservedObject private var healthDataManager = HealthDataManager.shared
    @State private var subscriptionQuota: AIscendChatQuota = .unknown
    @State private var isLoadingSubscription = true
    @State private var scanArchive: [PersistedScanRecord] = []
    @State private var isLoadingScanStats = true
    @State private var activePremiumPaywall: AIScendPremiumPaywallPresentation?
    @State private var settingsQuery = ""
    @StateObject private var premiumAccessManager = PremiumAccessManager.shared

    var body: some View {
        ZStack {
            AIscendBackdrop()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    topBar
                    profileHeaderCard
                    settingsSearchField
                    settingsGroup(title: "Account", items: accountSettingsItems)
                    settingsGroup(title: "Privacy & reset", items: privacySettingsItems)
                    if settingsMatches("Delete account danger zone remove erase") {
                        dangerZoneGroup
                    }
                    if isFilteringSettings, !hasAnySettingsMatch {
                        Text("No settings match “\(settingsQuery)”.")
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.vertical, AIscendTheme.Spacing.small)
                    }
                    if !isFilteringSettings {
                        profileLogoutSection
                    }

                    if let errorMessage = session.errorMessage {
                        messagePanel(title: "Auth status", message: errorMessage)
                    } else if let configurationMessage = session.configurationMessage {
                        messagePanel(title: "Firebase setup", message: configurationMessage)
                    }
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, AIscendTheme.Spacing.large)
                .padding(.bottom, AIscendTheme.Layout.floatingTabBarClearance)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task {
            hydrateNameDraftIfNeeded()
            async let notificationRefresh: Void = notificationManager.refreshAuthorizationStatus()
            async let premiumRefresh: Void = premiumAccessManager.refresh(userID: session.user?.id, email: session.user?.email)
            async let statusRefresh: Void = refreshProfileStatus()
            _ = await (notificationRefresh, premiumRefresh, statusRefresh)
        }
        .onChange(of: selectedAvatarItem) { _, newValue in
            guard let newValue else {
                return
            }

            Task {
                await importAvatar(from: newValue)
            }
        }
        .sheet(isPresented: $showingPersonalization) {
            PreferencesView(model: model, notificationManager: notificationManager)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showingSubscriptionDetail) {
            subscriptionDetailSheet
                .task(id: showingManageSubscriptions) {
                    // Re-read after Apple's sheet closes so the refund button follows the real subscription.
                    guard !showingManageSubscriptions else { return }
                    appleSubscription = await AppleSubscriptionSnapshot.current()
                }
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showingFaceDataDisclosure) {
            FaceDataDisclosureView(
                onRequestDeletion: {
                    showingFaceDataDisclosure = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
                        showingAccountExitForm = true
                    }
                }
            )
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showingNotificationSettings) {
            NotificationSettingsView(notificationManager: notificationManager)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showingHealthConnect) {
            HealthConnectView(onDismiss: { showingHealthConnect = false })
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showingMyFitnessPalGuide) {
            MyFitnessPalLinkGuideView(onDismiss: { showingMyFitnessPalGuide = false })
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showingWidgetGallery) {
            WidgetGalleryView(
                isPremium: hasPremiumAccess,
                onUnlock: {
                    showingWidgetGallery = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                        activePremiumPaywall = PaywallRouter.shared.makePresentation(
                            feature: .glowUpProgress,
                            placement: .widgetUnlock,
                            source: "widget_gallery"
                        )
                    }
                },
                onDismiss: { showingWidgetGallery = false }
            )
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showingScheduleSettings) {
            RoutineScheduleSettingsSheet(lifestyle: model.profile.lifestyle) { lifestyle in
                model.profile.applySchedule(lifestyle)
                Task { await notificationManager.updateSleepAccountability(for: lifestyle) }
                profileMessage = "Schedule updated."
            }
        }
        .fullScreenCover(isPresented: $showingReferralDashboard) {
            ReferralDashboardView()
        }
        .fullScreenCover(isPresented: $showingFeatureBoard) {
            FeatureBoardView()
        }
        .fullScreenCover(isPresented: $showingAccountExitForm) {
            AccountExitFormView(
                isPremium: hasPremiumAccess,
                currentPlanDetail: currentPlanDetail,
                primaryEmail: primaryEmail,
                isDeletingAccount: isDeletingAccount,
                onOpenSubscriptionManagement: {
                    if premiumAccessManager.isWebSubscriber {
                        premiumAccessManager.openWebBilling()
                    } else {
                        premiumAccessManager.openManageSubscriptions()
                    }
                },
                onDeleteAccount: {
                    await deleteAccount()
                }
            )
            .preferredColorScheme(.dark)
        }
        .fullScreenCover(item: $activePremiumPaywall) { presentation in
            AIScendPremiumPaywallView(
                presentation: presentation,
                onDismiss: {
                    activePremiumPaywall = nil
                },
                onPurchase: { productId in
                    if await premiumAccessManager.purchase(productID: productId) {
                        await refreshProfileStatus()
                        return true
                    }
                    return false
                },
                onRestore: {
                    if await premiumAccessManager.restorePurchases() {
                        await refreshProfileStatus()
                        return true
                    }
                    await refreshProfileStatus()
                    return false
                },
                onActivation: { action, _ in
                    activePremiumPaywall = nil
                    if action == .openToday {
                        PremiumPurchaseSuccessRouting.openToday()
                    }
                }
            )
        }
    }

    private var topBar: some View {
        HStack(alignment: .center, spacing: AIscendTheme.Spacing.small) {
            AIscendTopBarButton(symbol: "chevron.left", action: { dismiss() })

            AIscendBadge(
                title: "Profile",
                symbol: "person.crop.circle.fill",
                style: .neutral
            )

            Spacer(minLength: 0)
        }
    }

    /// The name they gave in onboarding, falling back to the sign-in name.
    private var welcomeName: String {
        let entered = model.profile.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let source = entered.isEmpty ? (session.user?.displayName ?? "") : entered
        return source.split(separator: " ").first.map(String.init) ?? ""
    }

    private var profileHeaderCard: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            VStack(alignment: .leading, spacing: 2) {
                Text(welcomeName.isEmpty ? "Welcome to AIscend" : "Welcome, \(welcomeName)")
                    .font(.system(size: 28, weight: .black, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("profile-welcome")
                Text("Your account, plan and settings")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
            }

            HStack(alignment: .center, spacing: AIscendTheme.Spacing.mediumLarge) {
                avatarWithEditBadge

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                    TextField("Your name", text: $draftName)
                        .textInputAutocapitalization(.words)
                        .disableAutocorrection(true)
                        .font(.system(size: 19, weight: .semibold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .submitLabel(.done)
                        .onSubmit { saveDisplayName() }

                    Text(primaryEmail)
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                        .lineLimit(1)

                    ProfileStatusPill(
                        title: session.user == nil ? "Local profile" : "Signed in",
                        symbol: session.user == nil ? "iphone" : "checkmark.seal.fill",
                        accent: session.user == nil ? .dawn : .mint
                    )
                }

                Spacer(minLength: 0)
            }

            if let profileMessage {
                Text(profileMessage)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentGlow)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            Divider().overlay(Color.white.opacity(0.08))

            profileStatStrip
        }
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel(.hero)
    }

    private var avatarWithEditBadge: some View {
        ZStack(alignment: .bottomTrailing) {
            ProfileAvatarView(
                localURL: model.profileAvatarURL,
                remoteURL: session.user?.photoURL,
                initials: session.user?.initials ?? String(model.profile.displayName.prefix(2)).uppercased(),
                size: 64
            )

            Menu {
                PhotosPicker(selection: $selectedAvatarItem, matching: .images) {
                    Label("Change Photo", systemImage: "photo.badge.plus")
                }

                if model.profileAvatarURL != nil {
                    Button(role: .destructive) {
                        model.removeProfileAvatar()
                        profileMessage = "Profile photo removed."
                    } label: {
                        Label("Remove Photo", systemImage: "trash")
                    }
                }
            } label: {
                Image(systemName: "pencil")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Color.black)
                    .frame(width: 24, height: 24)
                    .background(AIscendTheme.Colors.accentGlow, in: Circle())
                    .overlay(Circle().stroke(AIscendTheme.Colors.appBackground, lineWidth: 2))
            }
            .accessibilityLabel("Edit profile photo")
        }
    }

    private var profileStatStrip: some View {
        HStack(alignment: .center, spacing: 0) {
            profileStatItem(value: "\(dailyCheckInStore.snapshot.currentStreak)", label: "Day streak")

            profileStatDivider

            profileStatItem(value: isLoadingScanStats ? "—" : "\(scanArchive.count)", label: "Scans")

            profileStatDivider

            profileStatItem(value: model.progressLabel, label: "Routine")

            profileStatDivider

            profileStatItem(value: "\(badgeManager.earnedCount)", label: "Badges")
        }
    }

    private var profileStatDivider: some View {
        Rectangle()
            .fill(Color.white.opacity(0.08))
            .frame(width: 1)
            .padding(.vertical, 2)
    }

    private func profileStatItem(value: String, label: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            Text(label)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Settings (filterable)

    private struct SettingsItem: Identifiable {
        let id: String
        let title: String
        let detail: String?
        let symbol: String
        /// Extra words people might search for.
        var keywords: String = ""
        var showsChevron = true
        let action: () -> Void
    }

    private var accountSettingsItems: [SettingsItem] {
        [
            SettingsItem(
                id: "plan",
                title: hasPremiumAccess ? "Premium" : "Free plan",
                detail: isLoadingSubscription ? "Loading…" : subscriptionQuota.compactLabel,
                symbol: hasPremiumAccess ? "crown.fill" : "lock.open.fill",
                keywords: "subscription premium billing upgrade restore weekly monthly yearly",
                action: { showingSubscriptionDetail = true }
            ),
            SettingsItem(
                id: "preferences",
                title: "Preferences",
                detail: "\(model.profile.wakeLabel) · \(model.profile.focusTrack.title)",
                symbol: "slider.horizontal.3",
                keywords: "focus goals routine preferences onboarding answers height weight units sounds personalize",
                action: { showingPersonalization = true }
            ),
            SettingsItem(
                id: "schedule",
                title: "Schedule & sleep",
                detail: scheduleSettingsDetail,
                symbol: "moon.zzz.fill",
                keywords: "wake bedtime sleep time",
                action: { showingScheduleSettings = true }
            ),
            SettingsItem(
                id: "health",
                title: "Apple Health",
                detail: healthDataManager.isConnected ? "Connected" : "Not connected",
                symbol: "heart.fill",
                keywords: "healthkit steps sleep connect",
                action: { showingHealthConnect = true }
            ),
            SettingsItem(
                id: "myfitnesspal",
                title: "Link MyFitnessPal",
                detail: "Via Apple Health",
                symbol: "fork.knife",
                keywords: "nutrition food calories",
                action: { showingMyFitnessPalGuide = true }
            ),
            SettingsItem(
                id: "widgets",
                title: "Home Screen widgets",
                detail: hasPremiumAccess ? "All unlocked" : "3 free · 6 Premium",
                symbol: "square.grid.2x2.fill",
                keywords: "widget home screen lock screen",
                action: { showingWidgetGallery = true }
            ),
            SettingsItem(
                id: "notifications",
                title: "Notifications",
                detail: "\(notificationManager.preferences.enabledCount) active",
                symbol: "bell.badge.fill",
                keywords: "reminders alerts push",
                action: { showingNotificationSettings = true }
            ),
            SettingsItem(
                id: "invite",
                title: "Invite friends",
                detail: nil,
                symbol: "gift.fill",
                keywords: "referral share friends",
                action: { showingReferralDashboard = true }
            ),
            SettingsItem(
                id: "features",
                title: "Feature board",
                detail: "Suggest & vote on ideas",
                symbol: "lightbulb.fill",
                keywords: "feedback ideas vote",
                action: { showingFeatureBoard = true }
            )
        ]
    }

    private var privacySettingsItems: [SettingsItem] {
        [
            SettingsItem(
                id: "face-data",
                title: "AI data sharing",
                detail: nil,
                symbol: "faceid",
                keywords: "privacy data consent face openai ai sharing withdraw",
                action: { showingFaceDataDisclosure = true }
            ),
            SettingsItem(
                id: "reset-today",
                title: "Reset today's progress",
                detail: nil,
                symbol: "arrow.counterclockwise",
                keywords: "reset progress clear today",
                showsChevron: false,
                action: {
                    withAnimation(AIscendTheme.Motion.reveal) {
                        model.resetRoutineProgress()
                    }
                }
            )
        ]
    }

    private var isFilteringSettings: Bool {
        !settingsQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var hasAnySettingsMatch: Bool {
        (accountSettingsItems + privacySettingsItems).contains { settingsMatches($0) }
            || settingsMatches("Delete account danger zone remove erase")
    }

    private func settingsMatches(_ item: SettingsItem) -> Bool {
        settingsMatches("\(item.title) \(item.detail ?? "") \(item.keywords)")
    }

    /// Every word typed must appear somewhere in the row's text.
    private func settingsMatches(_ haystack: String) -> Bool {
        let words = settingsQuery.lowercased().split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return true }
        let text = haystack.lowercased()
        return words.allSatisfy { text.contains($0) }
    }

    private var settingsSearchField: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
            TextField("Search settings", text: $settingsQuery)
                .textInputAutocapitalization(.never)
                .disableAutocorrection(true)
                .submitLabel(.search)
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .accessibilityIdentifier("profile-settings-search")
            if isFilteringSettings {
                Button {
                    settingsQuery = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, AIscendTheme.Spacing.medium)
        .frame(height: 46)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.06)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 1))
    }

    @ViewBuilder
    private func settingsGroup(title: String, items: [SettingsItem]) -> some View {
        let visible = items.filter { settingsMatches($0) }
        if !visible.isEmpty {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                ProfileGroupLabel(title: title)

                ProfileRowGroup {
                    ForEach(Array(visible.enumerated()), id: \.element.id) { index, item in
                        if index > 0 {
                            Divider().overlay(Color.white.opacity(0.08))
                        }
                        Button(action: item.action) {
                            ProfileSettingsRow(
                                title: item.title,
                                detail: item.detail,
                                symbol: item.symbol,
                                accent: .sky,
                                showsChevron: item.showsChevron
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("profile-setting-\(item.id)")
                    }
                }
            }
        }
    }

    private var dangerZoneGroup: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            ProfileGroupLabel(title: "Danger zone")

            ProfileRowGroup {
                Button { showingAccountExitForm = true } label: {
                    ProfileSettingsRow(
                        title: isDeletingAccount ? "Deleting account" : "Delete account",
                        detail: nil,
                        symbol: "trash.fill",
                        isDestructive: true
                    )
                }
                .buttonStyle(.plain)
                .disabled(isDeletingAccount || session.isPerformingAuthAction)
                .accessibilityIdentifier("profile-delete-account-button")
            }
        }
    }

    private var subscriptionDetailSheet: some View {
        ZStack {
            AIscendBackdrop()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    AIscendSectionHeader(
                        eyebrow: "Subscription",
                        title: hasPremiumAccess ? "Premium layer active" : "Free layer",
                        subtitle: subscriptionDetail,
                        prominence: .hero
                    )

                    if isLoadingSubscription {
                        ProfileLoadingRows()
                    } else {
                        ProfileMetricTile(
                            title: "Advisor",
                            value: subscriptionQuota.compactLabel,
                            detail: subscriptionQuota.sourceDescription ?? "Current account limits",
                            symbol: "message.fill",
                            accent: .mint
                        )

                        subscriptionPlanSummary
                    }

                    VStack(spacing: AIscendTheme.Spacing.small) {
                        premiumActionButtons
                    }

                    #if DEBUG
                    debugEntitlementStateCard
                    #endif

                    Button {
                        showingSubscriptionDetail = false
                    } label: {
                        AIscendButtonLabel(title: "Done", leadingSymbol: "checkmark.circle.fill")
                    }
                    .buttonStyle(AIscendButtonStyle(variant: .primary))
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.vertical, AIscendTheme.Spacing.xxLarge)
            }
        }
        .preferredColorScheme(.dark)
    }

    private var premiumActionButtons: some View {
        Group {
            if premiumAccessManager.isWebSubscriber {
                Text("You subscribed on aiscend.co.uk, so your plan is billed and managed there, not by Apple.")
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                Button {
                    premiumAccessManager.openWebBilling()
                } label: {
                    AIscendButtonLabel(title: "Manage Web Plan", leadingSymbol: "globe")
                }
                .buttonStyle(AIscendButtonStyle(variant: .secondary))
            } else {
            Button {
                activePremiumPaywall = PaywallRouter.shared.makePresentation(
                    feature: .glowUpProgress,
                    placement: .profileUpgrade,
                    source: "profile_upgrade"
                )
                AIScendPaywallAnalytics.track(
                    hasPremiumAccess ? "settings_change_premium_plan" : "settings_upgrade_to_premium",
                    params: ["access_plan": hasPremiumAccess ? "premium" : "free"]
                )
            } label: {
                AIscendButtonLabel(
                    title: hasPremiumAccess ? "Change Plan" : "Choose Premium Plan",
                    leadingSymbol: hasPremiumAccess ? "arrow.triangle.2.circlepath" : "crown.fill"
                )
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))

            if hasPremiumAccess {
                Button {
                    AIScendPaywallAnalytics.track("settings_manage_subscription_tapped")
                    showingManageSubscriptions = true
                } label: {
                    AIscendButtonLabel(title: "Manage or cancel subscription", leadingSymbol: "person.crop.circle.badge.checkmark")
                }
                .buttonStyle(AIscendButtonStyle(variant: .secondary))
                .manageSubscriptionsSheet(isPresented: $showingManageSubscriptions)
                .accessibilityIdentifier("settings-manage-subscription")

                if let transactionID = appleSubscription?.transactionID {
                    Button {
                        AIScendPaywallAnalytics.track("settings_refund_request_tapped")
                        showingRefundRequest = true
                    } label: {
                        AIscendButtonLabel(title: "Request a refund from Apple", leadingSymbol: "arrow.uturn.backward.circle")
                    }
                    .buttonStyle(AIscendButtonStyle(variant: .ghost))
                    .refundRequestSheet(for: transactionID, isPresented: $showingRefundRequest) { result in
                        let outcome = switch result {
                        case .success(.success): "submitted"
                        case .success(.userCancelled): "cancelled"
                        case .success: "unknown"
                        case .failure: "failed"
                        }
                        AIScendPaywallAnalytics.track("settings_refund_request_closed", params: ["outcome": outcome])
                    }
                    .accessibilityIdentifier("settings-refund-request")

                    Text("Apple decides refunds, not AIscend. They usually reply by email within 48 hours.")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            }

            if hasPremiumAccess {
                Button {
                    showingAccountExitForm = true
                } label: {
                    AIscendButtonLabel(title: "Cancel Subscription", leadingSymbol: "xmark.circle.fill")
                }
                .buttonStyle(AIscendButtonStyle(variant: .ghost))
            }

            Button {
                Task {
                    _ = await premiumAccessManager.restorePurchases()
                    await refreshProfileStatus()
                }
            } label: {
                AIscendButtonLabel(title: "Restore Purchases", leadingSymbol: "arrow.clockwise")
            }
            .buttonStyle(AIscendButtonStyle(variant: .ghost))
        }
    }

    private var subscriptionPlanSummary: some View {
        VStack(spacing: AIscendTheme.Spacing.small) {
            ProfileInfoRow(
                title: "Current plan",
                detail: currentPlanDetail,
                symbol: hasPremiumAccess ? "crown.fill" : "lock.open.fill",
                accent: hasPremiumAccess ? .sky : .dawn
            )

            if hasPremiumAccess {
                ProfileInfoRow(
                    title: "Renews",
                    detail: premiumRenewalDetail,
                    symbol: "calendar.badge.clock",
                    accent: .mint
                )
            }
        }
    }

    #if DEBUG
    private var debugEntitlementStateCard: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            Text("DEBUG Entitlement")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentGlow)

            ProfileInfoRow(
                title: "StoreKit",
                detail: "\(premiumAccessManager.subscriptionStatus.rawValue) · \(premiumAccessManager.isPremium ? "Premium" : "Free")",
                symbol: "shippingbox.fill",
                accent: .sky
            )

            ProfileInfoRow(
                title: "Product",
                detail: premiumAccessManager.premiumProductID ?? "No verified entitlement",
                symbol: "tag.fill",
                accent: .mint
            )

            ProfileInfoRow(
                title: "Scans left",
                detail: premiumAccessManager.scansLeft.map(String.init) ?? "Unknown",
                symbol: "viewfinder",
                accent: .dawn
            )
        }
        .padding(AIscendTheme.Spacing.medium)
        .aiscendPanel(.muted)
    }
    #endif


    private var profileLogoutSection: some View {
        Button {
            session.signOut()
        } label: {
            HStack(spacing: AIscendTheme.Spacing.medium) {
                Image(systemName: "rectangle.portrait.and.arrow.right")
                    .font(.system(size: 17, weight: .bold))

                Text("Log out")
                    .aiscendTextStyle(.buttonLabel, color: AIscendTheme.Colors.textPrimary)

                Spacer()
            }
            .padding(AIscendTheme.Spacing.large)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                    .fill(AIscendTheme.Colors.error.opacity(0.14))
            )
            .overlay(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                    .stroke(AIscendTheme.Colors.error.opacity(0.32), lineWidth: AIscendTheme.Stroke.thin)
            )
        }
        .buttonStyle(.plain)
    }

    private var primaryEmail: String {
        let value = session.user?.email ?? ""
        let trimmedValue = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedValue.isEmpty ? "Local profile mode" : trimmedValue
    }

    private var hasPremiumAccess: Bool {
        premiumAccessManager.isPremium
    }

    private var subscriptionDetail: String {
        if isLoadingSubscription {
            return "Checking account access..."
        }

        return hasPremiumAccess
            ? "Full advisor and results access is active."
            : "Preview access is active with upgrade paths available."
    }

    private var currentPlanDetail: String {
        guard hasPremiumAccess else {
            return "Free preview access. Choose a weekly, monthly or yearly Premium plan when you are ready."
        }

        let planName = readablePremiumPlanName(from: premiumAccessManager.premiumProductID)
        let status = premiumAccessManager.subscriptionStatus.rawValue.capitalized
        return "\(planName) · \(status)"
    }

    private var premiumRenewalDetail: String {
        guard let expiresAt = premiumAccessManager.premiumExpiresAt else {
            return "Managed by Apple. Open plan management to change, cancel, or confirm billing."
        }

        return "Next billing checkpoint \(expiresAt.formatted(date: .abbreviated, time: .omitted))."
    }

    private func readablePremiumPlanName(from productID: String?) -> String {
        guard let productID else {
            return "Premium"
        }

        switch StoreProductID(rawValue: productID) {
        case .weekly: return "Premium Weekly"
        case .monthly, .monthly199: return "Premium Monthly"
        case .yearly, .yearly1499: return "Premium Yearly"
        case .singleReport, nil: break
        }

        let normalizedProductID = productID.lowercased()
        if normalizedProductID.contains("year") {
            return "Premium Yearly"
        }

        if normalizedProductID.contains("week") {
            return "Premium Weekly"
        }

        if normalizedProductID.contains("month") {
            return "Premium Monthly"
        }

        return "Premium"
    }

    private func refreshProfileStatus() async {
        // Performance: profile data is fetched from task scope instead of from body/onAppear loops.
        async let archive = ScanResultsRepository().loadPersistedArchive()
        async let repositoryQuota = AIscendChatRepository().loadQuota(
            for: session.user?.email,
            userID: session.user?.id
        )
        async let authQuota = AIscendChatService().loadAuthQuotaSnapshot()

        let loadedArchive = await archive
            .filter(\.isDisplayable)
            .sorted { lhs, rhs in
                (lhs.savedAt ?? .distantPast) > (rhs.savedAt ?? .distantPast)
            }
        let resolvedQuota = mergeQuota(repository: await repositoryQuota, auth: await authQuota)

        scanArchive = loadedArchive
        subscriptionQuota = resolvedQuota
        if premiumAccessManager.isPremium {
            subscriptionQuota.isPremium = true
        }
        isLoadingScanStats = false
        isLoadingSubscription = false
    }

    private func mergeQuota(repository: AIscendChatQuota, auth: AIscendChatQuota) -> AIscendChatQuota {
        var merged = repository
        merged.isPremium = premiumAccessManager.isPremium

        if merged.remainingChats == nil {
            merged.remainingChats = auth.remainingChats
        }

        if merged.monthlyLimit == nil {
            merged.monthlyLimit = auth.monthlyLimit
        }

        if merged.usedChats == nil {
            merged.usedChats = auth.usedChats
        }

        merged.trialEligible = repository.trialEligible && auth.trialEligible

        if merged.sourceDescription == nil {
            merged.sourceDescription = auth.sourceDescription
        }

        return merged
    }

    private func messagePanel(title: String, message: String) -> some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            AIscendBadge(title: title, symbol: "info.circle.fill", style: .neutral)

            Text(message)
                .aiscendTextStyle(.body)
        }
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel(.muted)
    }

    private func hydrateNameDraftIfNeeded() {
        guard !hasHydratedNameDraft else {
            return
        }

        draftName = model.profile.name
        hasHydratedNameDraft = true
    }

    private func saveDisplayName() {
        let trimmedName = draftName.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !trimmedName.isEmpty else {
            profileMessage = "Add a name before saving."
            draftName = model.profile.name
            return
        }

        guard trimmedName != model.profile.name else {
            return
        }

        model.profile.name = trimmedName

        Task {
            if session.user != nil {
                await session.updateDisplayName(trimmedName)
            }

            if let errorMessage = session.errorMessage, !errorMessage.isEmpty {
                profileMessage = errorMessage
            } else {
                profileMessage = "Name updated."
            }
        }
    }

    private var scheduleSettingsDetail: String {
        let lifestyle = model.profile.lifestyle
        guard let sleep = lifestyle.sleepAccountability else {
            return "Set wake and bed times"
        }
        return "\(lifestyle.wakeLabel) wake · \(sleep.plannedLabel) sleep"
    }

    private func deleteAccount() async -> Bool {
        isDeletingAccount = true
        defer { isDeletingAccount = false }

        guard session.user != nil else {
            ScanLocalAccountDataStore.clear(user: session.user)
            model.clearLocalAccountData()
            profileMessage = "Local account data cleared."
            return true
        }

        let deletingUser = session.user
        let didDelete = await session.deleteAccount {
            // Wipe local data before the session flips, while this screen is still showing.
            ScanLocalAccountDataStore.clear(user: deletingUser)
            SleepLogStore.clearStoredData(userID: deletingUser?.id)
            LearnProgressStore.clearStoredData(userID: deletingUser?.id)
            SleepReminderScheduler.cancelAll()
            SupplementStore.clearStoredData(userID: deletingUser?.id)
            Task { await SupplementReminderScheduler.cancelAll() }
            FacialTrainingStore.clearStoredData(userID: deletingUser?.id)
            FacialTrainingReminderScheduler.cancelAll()
            model.clearLocalAccountData()
        }
        if didDelete {
            profileMessage = "Account deleted. You have been signed out."
            return true
        } else if let errorMessage = session.errorMessage, !errorMessage.isEmpty {
            profileMessage = errorMessage
        } else {
            profileMessage = "Account deletion could not be completed right now."
        }

        return false
    }

    private func importAvatar(from item: PhotosPickerItem) async {
        do {
            guard let data = try await item.loadTransferable(type: Data.self) else {
                profileMessage = "That photo could not be loaded."
                return
            }

            guard let compressedData = await Task.detached(priority: .userInitiated, operation: {
                UIImage(data: data)?.jpegData(compressionQuality: 0.86)
            }).value else {
                profileMessage = "That photo format is not supported."
                return
            }

            try model.saveProfileAvatar(data: compressedData)
            profileMessage = "Profile photo updated."
        } catch {
            profileMessage = error.localizedDescription
        }
    }
}

private struct ProfileGroupLabel: View {
    let title: String

    var body: some View {
        Text(title.uppercased())
            .font(.system(size: 11, weight: .bold, design: .rounded))
            .tracking(1.1)
            .foregroundStyle(AIscendTheme.Colors.textMuted)
            .padding(.leading, AIscendTheme.Spacing.xSmall)
    }
}

private struct ProfileRowGroup<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) {
            content
        }
        .padding(.horizontal, AIscendTheme.Spacing.medium)
        .background(Color.white.opacity(0.035), in: RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }
}

private struct ProfileSettingsRow: View {
    let title: String
    let detail: String?
    let symbol: String
    var accent: RoutineAccent = .sky
    var isDestructive: Bool = false
    var showsChevron: Bool = true

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.medium) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(isDestructive ? AIscendTheme.Colors.error : accent.tint)
                .frame(width: 28)

            Text(title)
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundStyle(isDestructive ? AIscendTheme.Colors.error : AIscendTheme.Colors.textPrimary)
                .lineLimit(1)

            Spacer(minLength: AIscendTheme.Spacing.small)

            if let detail {
                Text(detail)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                    .lineLimit(1)
            }

            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
            }
        }
        .padding(.vertical, 13)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

private enum AccountExitIntent: String, CaseIterable, Identifiable {
    case cancelSubscription
    case deleteAccount

    var id: String { rawValue }

    var title: String {
        switch self {
        case .cancelSubscription:
            "Cancel subscription"
        case .deleteAccount:
            "Delete account"
        }
    }

    var detail: String {
        switch self {
        case .cancelSubscription:
            "Stop future Apple billing while keeping your AIscend profile."
        case .deleteAccount:
            "Remove your account and clear account data from this device."
        }
    }

    var symbol: String {
        switch self {
        case .cancelSubscription:
            "creditcard.trianglebadge.exclamationmark.fill"
        case .deleteAccount:
            "trash.fill"
        }
    }
}

private enum PremiumCancelReason: String, CaseIterable, Identifiable {
    case tooExpensive
    case notUsingEnough
    case noResults
    case technicalIssue
    case other

    var id: String { rawValue }

    var title: String {
        switch self {
        case .tooExpensive: "Too expensive"
        case .notUsingEnough: "Not using it enough"
        case .noResults: "Not seeing results"
        case .technicalIssue: "Something isn't working"
        case .other: "Other"
        }
    }
}

/// Wraps chips onto as many rows as they need.
private struct AccountExitChipFlow: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(subviews, maxWidth: proposal.width ?? .infinity)
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(rows.count - 1, 0))
        let width = rows.map(\.width).max() ?? 0
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(subviews, maxWidth: bounds.width) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private func arrange(_ subviews: Subviews, maxWidth: CGFloat) -> [(indices: [Int], width: CGFloat, height: CGFloat)] {
        var rows: [(indices: [Int], width: CGFloat, height: CGFloat)] = []
        var current: (indices: [Int], width: CGFloat, height: CGFloat) = ([], 0, 0)
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let proposedWidth = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            if proposedWidth > maxWidth, !current.indices.isEmpty {
                rows.append(current)
                current = ([index], size.width, size.height)
            } else {
                current = (current.indices + [index], proposedWidth, max(current.height, size.height))
            }
        }
        if !current.indices.isEmpty { rows.append(current) }
        return rows
    }
}

private struct AccountDeletionProgressOverlay: View {
    var body: some View {
        ZStack {
            Color.black.opacity(0.62)
                .ignoresSafeArea()

            VStack(spacing: AIscendTheme.Spacing.medium) {
                AIscendBrandMark(size: 56, showsWordmark: false)

                Text("Deleting your account")
                    .aiscendTextStyle(.sectionTitle)
                    .multilineTextAlignment(.center)

                Text("This can take a few seconds. Please keep the app open.")
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                AIscendSweepBar(width: 160)
            }
            .padding(AIscendTheme.Spacing.xLarge)
            .frame(maxWidth: 320)
            .aiscendPanel(.muted)
            .padding(.horizontal, AIscendTheme.Spacing.screenInset)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Deleting your account. Please keep the app open.")
        .accessibilityIdentifier("account-deletion-progress")
    }
}

private struct AccountExitFormView: View {
    @Environment(\.dismiss) private var dismiss

    let isPremium: Bool
    let currentPlanDetail: String
    let primaryEmail: String
    let isDeletingAccount: Bool
    let onOpenSubscriptionManagement: () -> Void
    let onDeleteAccount: () async -> Bool

    @State private var selectedIntent: AccountExitIntent
    @State private var cancelReason: PremiumCancelReason?
    @State private var didSwitchToYearly = false
    @ObservedObject private var premium = PremiumAccessManager.shared
    @State private var typedConfirmation = ""
    @State private var understandsAppleBilling = false
    @State private var statusMessage: String?
    /// Set the moment deletion is confirmed so the loader appears immediately,
    /// rather than waiting for the parent's state to flow back into this cover.
    @State private var isDeletingLocally = false

    private var showsDeletingState: Bool {
        isDeletingAccount || isDeletingLocally
    }

    init(
        isPremium: Bool,
        currentPlanDetail: String,
        primaryEmail: String,
        isDeletingAccount: Bool,
        onOpenSubscriptionManagement: @escaping () -> Void,
        onDeleteAccount: @escaping () async -> Bool
    ) {
        self.isPremium = isPremium
        self.currentPlanDetail = currentPlanDetail
        self.primaryEmail = primaryEmail
        self.isDeletingAccount = isDeletingAccount
        self.onOpenSubscriptionManagement = onOpenSubscriptionManagement
        self.onDeleteAccount = onDeleteAccount
        self._selectedIntent = State(initialValue: isPremium ? .cancelSubscription : .deleteAccount)
    }

    var body: some View {
        ZStack {
            AIscendBackdrop()
            DashboardAmbientLayer()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    header
                    accountSummary
                    intentSection
                    selectedIntentGuidance
                    finalActions
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, AIscendTheme.Spacing.xxLarge)
                .padding(.bottom, AIscendTheme.Spacing.xxLarge)
            }
            .allowsHitTesting(!showsDeletingState)

            if showsDeletingState {
                AccountDeletionProgressOverlay()
                    .transition(.opacity)
                    .zIndex(10)
            }
        }
        .animation(.smooth(duration: 0.24), value: showsDeletingState)
        .interactiveDismissDisabled(showsDeletingState)
    }

    /// Typing DELETE is the confirmation; a second dialog on top of it just felt broken.
    private func startDeletion() {
        guard canDeleteAccount, !showsDeletingState else { return }
        isDeletingLocally = true
        Task {
            let didDelete = await onDeleteAccount()
            // On success the app returns to sign-in and this cover goes away with it.
            guard !didDelete else { return }
            isDeletingLocally = false
            statusMessage = "Account deletion couldn't finish. Sign in again, then retry."
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack {
                AIscendIconOrb(symbol: selectedIntent.symbol, accent: selectedIntent == .deleteAccount ? .dawn : .sky, size: 52)

                Spacer()

                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .frame(width: 38, height: 38)
                        .background(Circle().fill(AIscendTheme.Colors.surfaceInteractive.opacity(0.72)))
                        .overlay(Circle().stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close account cancellation form")
            }

            AIscendSectionHeader(
                eyebrow: "Account",
                title: "Manage your account",
                subtitle: "Cancel Premium or delete your account. They're separate."
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel(.hero)
    }

    private var accountSummary: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            ProfileInfoRow(
                title: "Account",
                detail: primaryEmail,
                symbol: "person.crop.circle.fill",
                accent: .mint
            )

            ProfileInfoRow(
                title: "Plan",
                detail: currentPlanDetail,
                symbol: isPremium ? "crown.fill" : "lock.open.fill",
                accent: isPremium ? .sky : .dawn
            )
        }
    }

    private var intentSection: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            AIscendSectionHeader(
                eyebrow: "Request type",
                title: "What do you want to do?",
                subtitle: "Subscription cancellation and account deletion are separate actions."
            )

            VStack(spacing: AIscendTheme.Spacing.small) {
                ForEach(AccountExitIntent.allCases) { intent in
                    Button {
                        withAnimation(AIscendTheme.Motion.reveal) {
                            selectedIntent = intent
                            statusMessage = nil
                        }
                    } label: {
                        AccountExitIntentRow(
                            intent: intent,
                            isSelected: selectedIntent == intent,
                            isPremium: isPremium
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel(.standard)
    }

    @ViewBuilder
    private var selectedIntentGuidance: some View {
        switch selectedIntent {
        case .cancelSubscription:
            subscriptionCancellationGuidance
        case .deleteAccount:
            accountDeletionGuidance
        }
    }

    private var subscriptionCancellationGuidance: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            AIscendSectionHeader(
                eyebrow: "Apple billing",
                title: "Cancel Premium",
                subtitle: premium.isWebSubscriber
                    ? "You subscribed on our website, so billing changes happen on aiscend.co.uk."
                    : "AIscend can take you to Apple's subscription screen. Apple completes billing changes."
            )

            if isPremium {
                AccountExitBulletCard(
                    symbol: "lock.fill",
                    accent: .dawn,
                    title: "What you'll lose when Premium ends",
                    bullets: [
                        "Your full scan report: jaw, side profile, lips, harmony and colour analysis.",
                        "Your personalised glow-up and Skin Labs routines.",
                        "Unlimited AI coach chats and progress comparisons between scans."
                    ]
                )

                cancelReasonPicker

                if let cancelReason {
                    cancelReasonResponse(for: cancelReason)
                        .transition(.opacity)
                }
            }

            AccountExitBulletCard(
                symbol: "checkmark.seal.fill",
                accent: .mint,
                title: "What stays",
                bullets: [
                    "Your AIscend account can remain active.",
                    "Local profile settings and progress stay on this device.",
                    "Premium access may continue until Apple's current paid period ends."
                ]
            )

            AccountExitCheckbox(
                title: premium.isWebSubscriber
                    ? "I understand my web subscription is cancelled on aiscend.co.uk."
                    : "I understand Apple manages the active subscription and final cancellation.",
                isOn: $understandsAppleBilling
            )
        }
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel(.standard)
    }

    private var cancelReasonPicker: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            Text("Why are you thinking of cancelling?")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentGlow)

            AccountExitChipFlow(spacing: 8) {
                ForEach(PremiumCancelReason.allCases) { reason in
                Button {
                    AIscendHaptics.selection()
                    withAnimation(AIscendTheme.Motion.reveal) { cancelReason = reason }
                    AIScendPaywallAnalytics.track(
                        "cancel_reason_selected",
                        params: ["reason": reason.rawValue, "product_id": premium.premiumProductID ?? "unknown"]
                    )
                } label: {
                    Text(reason.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 40)
                        .background(
                            Capsule().fill(cancelReason == reason
                                ? AIscendTheme.Colors.accentGlow.opacity(0.34)
                                : Color.white.opacity(0.07))
                        )
                        .overlay(
                            Capsule().stroke(cancelReason == reason
                                ? AIscendTheme.Colors.accentGlow
                                : Color.white.opacity(0.12), lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(cancelReason == reason ? .isSelected : [])
                }
            }
        }
    }

    @ViewBuilder
    private func cancelReasonResponse(for reason: PremiumCancelReason) -> some View {
        switch reason {
        case .tooExpensive:
            if didSwitchToYearly {
                Text("Done. You're on yearly now and Apple credits what was left of your old plan.")
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.accentMint)
                    .fixedSize(horizontal: false, vertical: true)
            } else if let offer = PremiumPlanUpgradeOffer.make(
                currentProductID: premium.premiumProductID,
                products: premium.products
            ) {
                PremiumPlanSaveOfferCard(offer: offer) {
                    withAnimation(AIscendTheme.Motion.reveal) { didSwitchToYearly = true }
                }
            }
        case .notUsingEnough:
            cancelSaveNote(
                symbol: "bell.badge.fill",
                text: "Five minutes a day is enough. The Premium checklist on Home shows where to start, and you can set a daily reminder in Notifications."
            )
        case .noResults:
            cancelSaveNote(
                symbol: "chart.line.uptrend.xyaxis",
                text: "Visible changes usually take several weeks of consistency. Take a new scan and compare it with your first one before you decide."
            )
        case .technicalIssue, .other:
            EmptyView()
        }
    }

    private func cancelSaveNote(symbol: String, text: String) -> some View {
        Label {
            Text(text)
                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: symbol)
                .foregroundStyle(AIscendTheme.Colors.accentMint)
        }
        .padding(AIscendTheme.Spacing.medium)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var accountDeletionGuidance: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            AIscendSectionHeader(
                eyebrow: "Deletion",
                title: "Delete your account",
                subtitle: "This can't be undone. You'll be signed out straight away."
            )

            AccountExitBulletCard(
                symbol: "exclamationmark.triangle.fill",
                accent: .dawn,
                title: "What gets deleted",
                bullets: [
                    "Your account, scans, photos and progress.",
                    "Everything AIscend saved on this device.",
                    "An Apple subscription is not cancelled by this. Cancel it in Apple settings."
                ]
            )

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                Text("Type DELETE to confirm")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentGlow)

                TextField("DELETE", text: $typedConfirmation)
                    .textInputAutocapitalization(.characters)
                    .disableAutocorrection(true)
                    .aiscendInputField()
                    .accessibilityLabel("Type DELETE to confirm account deletion")
            }
        }
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel(.standard)
    }

    private var finalActions: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            if let statusMessage {
                Text(statusMessage)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentGlow)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.bottom, AIscendTheme.Spacing.xSmall)
            }

            if selectedIntent == .cancelSubscription {
                Button {
                    AIScendPaywallAnalytics.track(
                        "cancel_opened_apple_settings",
                        params: ["reason": cancelReason?.rawValue ?? "none", "product_id": premium.premiumProductID ?? "unknown"]
                    )
                    onOpenSubscriptionManagement()
                    statusMessage = premium.isWebSubscriber
                        ? "aiscend.co.uk opened. Return here when you are done."
                        : "Apple subscription settings opened. Return here when you are done."
                } label: {
                    AIscendButtonLabel(
                        title: premium.isWebSubscriber ? "Manage Plan on aiscend.co.uk" : "Open Apple Subscription Settings",
                        leadingSymbol: "arrow.up.right.square.fill"
                    )
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
                .disabled(!understandsAppleBilling)
            } else {
                Button(role: .destructive) {
                    startDeletion()
                } label: {
                    AIscendButtonLabel(
                        title: showsDeletingState ? "Deleting account…" : "Delete my account",
                        leadingSymbol: "trash.fill"
                    )
                }
                .buttonStyle(AIscendButtonStyle(variant: .destructive))
                .disabled(!canDeleteAccount || showsDeletingState)
                .opacity(canDeleteAccount ? 1 : 0.45)
            }

            Button {
                if selectedIntent == .cancelSubscription && isPremium {
                    AIScendPaywallAnalytics.track(
                        "cancel_kept_premium",
                        params: ["reason": cancelReason?.rawValue ?? "none", "switched_to_yearly": didSwitchToYearly ? "true" : "false"]
                    )
                }
                dismiss()
            } label: {
                AIscendButtonLabel(
                    title: selectedIntent == .cancelSubscription && isPremium ? "Keep Premium" : "Keep Account",
                    leadingSymbol: "checkmark.circle.fill"
                )
            }
            .buttonStyle(AIscendButtonStyle(variant: .secondary))
        }
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel(.elevated)
    }

    private var canDeleteAccount: Bool {
        typedConfirmation.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() == "DELETE"
    }
}

private struct AccountExitIntentRow: View {
    let intent: AccountExitIntent
    let isSelected: Bool
    let isPremium: Bool

    var body: some View {
        HStack(alignment: .center, spacing: AIscendTheme.Spacing.medium) {
            AIscendIconOrb(
                symbol: intent.symbol,
                accent: intent == .deleteAccount ? .dawn : .sky,
                size: 40
            )

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                Text(intent.title)
                    .aiscendTextStyle(.buttonLabel, color: AIscendTheme.Colors.textPrimary)

                Text(intent == .cancelSubscription && !isPremium ? "No active Premium plan was detected. You can still open Apple settings to verify." : intent.detail)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: AIscendTheme.Spacing.small)

            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(isSelected ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.textMuted)
        }
        .padding(AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(isSelected ? AIscendTheme.Colors.accentPrimary.opacity(0.16) : AIscendTheme.Colors.surfaceHighlight.opacity(0.66))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(isSelected ? AIscendTheme.Colors.accentGlow.opacity(0.36) : AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }
}

private struct AccountExitBulletCard: View {
    let symbol: String
    let accent: RoutineAccent
    let title: String
    let bullets: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(spacing: AIscendTheme.Spacing.medium) {
                AIscendIconOrb(symbol: symbol, accent: accent, size: 38)

                Text(title)
                    .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)
            }

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                ForEach(bullets, id: \.self) { bullet in
                    HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(accent.tint)
                            .padding(.top, 2)

                        Text(bullet)
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .padding(AIscendTheme.Spacing.medium)
        .aiscendPanel(.muted)
    }
}

private struct AccountExitCheckbox: View {
    let title: String
    @Binding var isOn: Bool

    var body: some View {
        Button {
            isOn.toggle()
        } label: {
            HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
                Image(systemName: isOn ? "checkmark.square.fill" : "square")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(isOn ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.textMuted)

                Text(title)
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 0)
            }
            .padding(AIscendTheme.Spacing.medium)
            .background(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                    .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.72))
            )
            .overlay(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                    .stroke(isOn ? AIscendTheme.Colors.accentGlow.opacity(0.36) : AIscendTheme.Colors.borderSubtle, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}

/// Lets people see and withdraw the photo and chat data permissions they granted.
private struct AIDataSharingPermissionsCard: View {
    @State private var photoConsent = ScanFaceDataConsentStore.hasValidConsent(for: nil)
    @State private var chatConsent = AIscendChatDataConsentStore.hasValidConsent

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            Label("AI data sharing", systemImage: "cpu.fill")
                .font(.system(size: 16, weight: .heavy, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)

            Text("AIscend asks before uploading photos or sending chat messages. Face scan photos go to OpenAI, a third-party AI provider, to check they're real and not AI-generated or spam, and your Best Version photo goes to OpenAI to generate your Best Version image. Withdraw permission here and you'll be asked again before anything else is sent.")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            permissionRow(
                title: "Photos & scan measurements",
                detail: "Face scan, Skin Labs, Best Version, Mog Battle",
                isAllowed: photoConsent
            ) {
                ScanFaceDataConsentStore.withdrawConsent()
                photoConsent = false
            }

            permissionRow(
                title: "AI Coach messages",
                detail: "Your chat messages and the scan context added to them",
                isAllowed: chatConsent
            ) {
                AIscendChatDataConsentStore.withdrawConsent()
                chatConsent = false
            }
        }
        .padding(AIscendTheme.Spacing.large)
        .frame(maxWidth: .infinity, alignment: .leading)
        .aiscendPanel(.standard)
        .onAppear {
            photoConsent = ScanFaceDataConsentStore.hasValidConsent(for: nil)
            chatConsent = AIscendChatDataConsentStore.hasValidConsent
        }
    }

    private func permissionRow(title: String, detail: String, isAllowed: Bool, onWithdraw: @escaping () -> Void) -> some View {
        HStack(alignment: .center, spacing: AIscendTheme.Spacing.small) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                Text(isAllowed ? "Allowed · \(detail)" : "Not allowed · asked before next use")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            if isAllowed {
                Button("Withdraw", role: .destructive) {
                    AIscendHaptics.selection()
                    onWithdraw()
                }
                .font(.system(size: 13, weight: .heavy))
                .buttonStyle(.bordered)
            }
        }
    }
}

private struct FaceDataDisclosureView: View {
    @Environment(\.dismiss) private var dismiss

    let onRequestDeletion: () -> Void

    private let privacyPolicyURL = URL(string: "https://aiscend.co.uk/privacy")
    private let termsURL = URL(string: "https://aiscend.co.uk/privacy/terms")

    var body: some View {
        ZStack {
            AIscendBackdrop()
            DashboardAmbientLayer()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    header
                    disclosureSections
                    actions
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, AIscendTheme.Spacing.xxLarge)
                .padding(.bottom, AIscendTheme.Spacing.xxLarge)
            }
        }
        .preferredColorScheme(.dark)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            AIscendIconOrb(symbol: "faceid", accent: .mint, size: 52)

            AIscendSectionHeader(
                eyebrow: "Privacy",
                title: "Facial Data, Scan Images & Biometric-Related Information",
                subtitle: "AIscend shows this disclosure in-app so scan processing is clear before face images are uploaded.",
                prominence: .hero
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel(.hero)
    }

    private var disclosureSections: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            AIDataSharingPermissionsCard()

            FaceDataDisclosureCard(
                title: "Scan consent wording",
                symbol: "photo.stack.fill",
                detail: ScanFaceDataConsentCopy.requiredDisclosure,
                bullets: [
                    ScanFaceDataConsentCopy.storageDisclosure,
                    ScanFaceDataConsentCopy.consentLabel
                ]
            )

            FaceDataDisclosureCard(
                title: "Why it is collected",
                symbol: "sparkles",
                detail: "AIscend uses face data to provide the requested scan result, display analysis inside the app, maintain scan history where enabled, operate app functionality, protect security, debug issues, and meet legal obligations.",
                bullets: [
                    "Generating user-requested facial scan analysis",
                    "Displaying results and saved scan history",
                    "Supporting account functionality, security, debugging, and reliability"
                ]
            )

            FaceDataDisclosureCard(
                title: "Storage and processing",
                symbol: "icloud.fill",
                detail: ScanFaceDataConsentCopy.storageDisclosure,
                bullets: [
                    "Firebase Storage",
                    "Firebase Firestore",
                    "AIscend backend infrastructure",
                    "Google Cloud Run / Google Cloud infrastructure"
                ]
            )

            FaceDataDisclosureCard(
                title: "Third-party AI",
                symbol: "cpu.fill",
                detail: ScanFaceDataConsentCopy.thirdPartyAIDisclosure,
                bullets: [
                    "OpenAI: checks face scan photos are real, not AI-generated or spam",
                    "OpenAI: generates your Best Version image from your photo and goals",
                    "Not sent to OpenAI: Skin Labs, Mog Battle or chat",
                    "Asked before your first photo is uploaded"
                ]
            )

            FaceDataDisclosureCard(
                title: "What AIscend does not do",
                symbol: "hand.raised.fill",
                detail: ScanFaceDataConsentCopy.limitsDisclosure,
                bullets: [
                    "No identity verification, authentication, or surveillance",
                    "No matching users against external databases",
                    "No sale of face data"
                ]
            )

            FaceDataDisclosureCard(
                title: "Retention and deletion",
                symbol: "trash.fill",
                detail: ScanFaceDataConsentCopy.deletionDisclosure,
                bullets: [
                    "Facial photos, scan records, and derived facial analysis outputs are included",
                    "Delete scans/account data from Settings > Account > Delete Account",
                    "Deletion requests can also be sent to maxmcinnes08@gmail.com"
                ]
            )
        }
    }

    private var actions: some View {
        VStack(spacing: AIscendTheme.Spacing.small) {
            if let privacyPolicyURL {
                Link(destination: privacyPolicyURL) {
                    AIscendButtonLabel(title: "Open Privacy Policy", leadingSymbol: "lock.doc.fill", trailingSymbol: "arrow.up.right")
                }
                .buttonStyle(AIscendButtonStyle(variant: .secondary))
            }

            if let termsURL {
                Link(destination: termsURL) {
                    AIscendButtonLabel(title: "Open Terms of Use", leadingSymbol: "doc.text.fill", trailingSymbol: "arrow.up.right")
                }
                .buttonStyle(AIscendButtonStyle(variant: .ghost))
            }

            Button(role: .destructive, action: onRequestDeletion) {
                AIscendButtonLabel(title: "Delete Account Data", leadingSymbol: "trash.fill")
            }
            .buttonStyle(AIscendButtonStyle(variant: .destructive))

            Button {
                dismiss()
            } label: {
                AIscendButtonLabel(title: "Done", leadingSymbol: "checkmark.circle.fill")
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
        }
    }
}

private struct FaceDataDisclosureCard: View {
    let title: String
    let symbol: String
    let detail: String
    let bullets: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                AIscendIconOrb(symbol: symbol, accent: .mint, size: 38)

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                    Text(title)
                        .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)

                    Text(detail)
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                ForEach(bullets, id: \.self) { bullet in
                    HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(AIscendTheme.Colors.accentGlow)
                            .padding(.top, 2)

                        Text(bullet)
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel(.standard)
    }
}

private struct ProfileStatusPill: View {
    let title: String
    let symbol: String
    let accent: RoutineAccent

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.xSmall) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .bold))

            Text(title)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
        }
        .foregroundStyle(AIscendTheme.Colors.textPrimary)
        .padding(.horizontal, AIscendTheme.Spacing.small)
        .padding(.vertical, 8)
        .background(Capsule(style: .continuous).fill(accent.tint.opacity(0.18)))
        .overlay(Capsule(style: .continuous).stroke(accent.tint.opacity(0.30), lineWidth: 1))
    }
}

private struct ProfileLoadingRows: View {
    var body: some View {
        VStack(spacing: AIscendTheme.Spacing.small) {
            ForEach(0..<3, id: \.self) { _ in
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                    .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.62))
                    .frame(height: 48)
                    .redacted(reason: .placeholder)
            }
        }
    }
}

private struct ProfileEmptyState: View {
    let title: String
    let detail: String
    let symbol: String

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            AIscendIconOrb(symbol: symbol, accent: .sky, size: 42)

            Text(title)
                .aiscendTextStyle(.cardTitle)

            Text(detail)
                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AIscendTheme.Spacing.medium)
        .aiscendPanel(.muted)
    }
}

private struct ProfileMetricTile: View {
    let title: String
    let value: String
    let detail: String
    let symbol: String
    let accent: RoutineAccent

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            AIscendIconOrb(symbol: symbol, accent: accent, size: 36)

            Text(title)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)

            Text(value)
                .aiscendTextStyle(.cardTitle)
                .lineLimit(1)
                .minimumScaleFactor(0.72)

            Text(detail)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AIscendTheme.Spacing.medium)
        .aiscendPanel(.muted)
    }
}

private struct ProfileInfoRow<Trailing: View>: View {
    let title: String
    let detail: String
    let symbol: String
    let accent: RoutineAccent
    @ViewBuilder let trailing: Trailing

    init(
        title: String,
        detail: String,
        symbol: String,
        accent: RoutineAccent,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.title = title
        self.detail = detail
        self.symbol = symbol
        self.accent = accent
        self.trailing = trailing()
    }

    init(
        title: String,
        detail: String,
        symbol: String,
        accent: RoutineAccent
    ) where Trailing == EmptyView {
        self.init(title: title, detail: detail, symbol: symbol, accent: accent) {
            EmptyView()
        }
    }

    var body: some View {
        HStack(alignment: .center, spacing: AIscendTheme.Spacing.medium) {
            AIscendIconOrb(symbol: symbol, accent: accent, size: 38)

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                Text(title)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)

                Text(detail)
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: AIscendTheme.Spacing.small)

            trailing
        }
        .padding(AIscendTheme.Spacing.medium)
        .aiscendPanel(.muted)
    }
}

struct ProfileAvatarView: View {
    let localURL: URL?
    let remoteURL: URL?
    let initials: String
    var size: CGFloat = 88

    var body: some View {
        ZStack {
            Circle()
                .fill(AIscendTheme.Colors.accentPrimary.opacity(0.18))
                .frame(width: size, height: size)
                .overlay(
                    Circle()
                        .stroke(AIscendTheme.Colors.accentGlow.opacity(0.34), lineWidth: AIscendTheme.Stroke.thin)
                )

            if localURL != nil || remoteURL != nil {
                AIscendCachedImage(
                    localURL: localURL,
                    remoteURL: remoteURL,
                    maxPixelDimension: size * 3
                ) {
                    fallbackInitials
                }
                    .frame(width: size, height: size)
                    .clipShape(Circle())
            } else {
                fallbackInitials
            }
        }
        .frame(width: size, height: size)
    }

    private var fallbackInitials: some View {
        Text(initials.isEmpty ? "AI" : initials)
            .font(.system(size: max(13, size * 0.3), weight: .bold, design: .rounded))
            .foregroundStyle(AIscendTheme.Colors.textPrimary)
    }
}

#Preview {
    AppShellView(model: AppModel(), session: AuthSessionStore())
}

// MARK: - 60-day loop

/// Concept E: the Routine tab is one plan. The path runs today's unlocked steps (skin care in
/// its own session), offers a progress photo only when due, then shows the done screen.
extension RoutineCleanSlateView {
    fileprivate var loopLatestScanDate: Date? {
        longTermScanArchive.compactMap(\.savedAt).max()
    }

    fileprivate var loop: SixtyDayLoop {
        _ = dayRolloverToken
        if let plan = glowPlanStore.plan,
           let start = GlowPlanDates.date(from: plan.startDate, calendar: glowPlanStore.calendar) {
            return SixtyDayLoop(
                anchor: start,
                today: .now,
                lastScanDate: loopLatestScanDate,
                calendar: glowPlanStore.calendar
            )
        }
        return loopStore.loop(latestScanDate: loopLatestScanDate)
    }

    private var loopAllGroups: [LoopFocusGroup] {
        LoopFocusPlan.groups(items: todayPlanSummary.items, goals: model.analysisGoals, isPremium: isPremium)
    }

    /// Today's plan without locked areas; the guided flow and the path both run this.
    fileprivate var loopSummary: TodayPlanSummary {
        let summary = todayPlanSummary
        return TodayPlanSummary.make(items: LoopFocusPlan.unlockedItems(loopAllGroups), shortVersion: summary.isShortVersion)
    }

    /// Open steps up to the current part of the day; later ones wait for their time.
    private var loopPathQueue: [TodayStep] {
        let summary = loopSummary
        return summary.guidedQueue.filter {
            !$0.isOptional && $0.period.sortRank <= summary.currentPeriod.sortRank
        }
    }

    fileprivate var loopMissedDay: LoopMissedDay {
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: .now) ?? .now
        let key = DailyCheckInStore.ymd(for: yesterday)
        let status = dailyCheckInStore.snapshot.recentDays.first { $0.id == key }?.status
        return LoopMissedDay(yesterday: status, day: loop.day)
    }

    private var loopIsDayDone: Bool {
        loopPathQueue.isEmpty
    }

    private var loopPrimaryAction: LoopPrimaryAction {
        let loop = loop
        if loop.isRescanDue { return .rescan }
        if let key = loop.checkpointKey, loop.hasRescannedForCheckpoint,
           loopStore.answers(for: key).count < LoopFocusPlan.areas(from: model.analysisGoals).count {
            return .rundown
        }
        let queue = loopPathQueue
        if !queue.isEmpty {
            let seconds = queue.filter { !$0.isScheduleAnchor }.reduce(0) { $0 + $1.estimatedSeconds }
            let minutes = max(Int((Double(seconds) / 60).rounded(.up)), 1)
            let summary = loopSummary
            let title: String
            if !summary.hasStarted {
                title = "Start today"
            } else if summary.currentPeriod == .evening {
                title = "Start evening"
            } else {
                title = "Keep going"
            }
            return .start(title: title, minutes: minutes)
        }
        if loopPhotoDue { return weeklyCheckIn.schedule == nil ? .photo : .checkIn }
        return .seeToday
    }

    /// Day 1 and the re-scan days always ask for a photo; in between, the weekly check-in
    /// day does once it's set up, otherwise the loop's every-seventh-day prompt.
    private var loopPhotoDue: Bool {
        guard !dailyPhotoStore.hasPhotoToday else { return false }
        guard weeklyCheckIn.schedule != nil else { return loop.isProgressPhotoDue }
        return !loop.isPastEnd && (loop.day == 1 || SixtyDayLoop.checkpoints.contains(loop.day))
            || weeklyCheckIn.isDue(photoDays: Set(dailyPhotoStore.entriesByDay.keys))
    }

    private var loopFirstPhoto: DailyPhotoEntry? {
        let startKey = DailyPhotoStore.ymd(for: loop.cycleStart)
        let entries = dailyPhotoStore.sortedEntries(order: .oldestFirst)
        return entries.first { $0.ymd >= startKey } ?? entries.first
    }

    private var loopGiftLine: (text: String, isReady: Bool)? {
        let progress = dailyCheckInStore.snapshot.weeklyProgress
        if let ready = progress.claimableReward {
            return ("Your \(ready.tier.title) gift is ready. Tap to open", true)
        }
        guard let next = progress.rewards.first(where: { $0.state == .locked }) else { return nil }
        let left = max(next.tier.rawValue - progress.completedDays, 1)
        let prizes = next.tier.prizes(isPremium: isPremium).map(\.title).joined(separator: " + ")
        guard !prizes.isEmpty else { return nil }
        return ("\(left) more \(left == 1 ? "day" : "days") to a \(prizes.lowercased())", false)
    }

    @ViewBuilder
    fileprivate var loopHomeContent: some View {
        let summary = todayPlanSummary
        let current = summary.currentPeriod.sortRank
        let unlockedIDs = Set(loopSummary.items.map(\.id))
        let loop = loop
        let areas = LoopFocusPlan.areas(from: model.analysisGoals)

        TodayPlanSyncNotice(issue: todayPlanSyncIssue, onRetry: retryTodayPlanSaving)
        WeeklyCheckInHomeCard(store: weeklyCheckIn, photoStore: dailyPhotoStore, isPremium: isPremium)

        LoopHomeView(
            loop: loop,
            cendiLine: LoopCendiLine.make(
                loop: loop,
                missed: loopMissedDay,
                streak: dailyCheckInStore.snapshot.currentStreak,
                isDayDone: loopIsDayDone,
                firstArea: areas[0]
            ),
            cendiEvent: todayCendiEvent,
            groups: LoopFocusPlan.groups(
                items: summary.items.filter {
                    // Steps past the minute budget still show; only open schedule anchors stay hidden.
                    $0.period.sortRank >= current && !($0.isScheduleAnchor && $0.isOpen)
                },
                goals: model.analysisGoals,
                isPremium: isPremium
            ),
            earlierItems: summary.items.filter {
                $0.period.sortRank < current
                    && unlockedIDs.contains($0.id)
                    && !($0.isScheduleAnchor && $0.isOpen)
            },
            primary: loopPrimaryAction,
            onPrimary: runLoopPrimary,
            onOpenItem: { startGuidedRoutine(at: $0) },
            onUnlock: { onRequestPremiumFeature(.glowUpRoutine, "routine-60day-plan") },
            onOpenMyPlan: { showingMyPlan = true }
        )

        loopRoutinesSection

        SleepTrackingCard(
            store: sleepStore,
            profileWakeMinutes: model.profile.lifestyle.wakeMinutes,
            profileBedMinutes: model.profile.lifestyle.bedMinutes,
            onOpenCoach: onOpenSleep
        )

        routineScheduleSection
    }

    /// Skin care, facial training, tracking and the guide, one tap from the Routine page
    /// rather than two levels down in My plan.
    private var loopRoutinesSection: some View {
        let period: SkinCareSessionPeriod = todayPlanSummary.currentPeriod == .morning ? .morning : .evening
        let skinSteps = skinCareSessionSection(for: period).steps
        let facial = facialTrainingStore.todayRoutine
        return VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            Text("Your routines").routineText(.section)
            RoutinePlanList {
                planButton(
                    title: period.title,
                    detail: "\(skinSteps.filter(\.isComplete).count) of \(skinSteps.count) steps done. Built from your skin guide.",
                    symbol: period.symbol,
                    action: { openSkinCareSession(period) }
                )
                RoutinePlanDivider()
                planButton(
                    title: "Facial training",
                    detail: facial.map { "Week \($0.weekIndex), day \($0.dayIndex + 1): \($0.title)" }
                        ?? "Jaw, face massage and posture. Set up your 6-week plan.",
                    symbol: "face.smiling",
                    action: { showingFacialTraining = true }
                )
                RoutinePlanDivider()
                NavigationLink {
                    ZStack {
                        AIscendBackdrop()
                        ScrollView(showsIndicators: false) {
                            habitFirstProgressTab
                                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                                .padding(.vertical, AIscendTheme.Spacing.medium)
                                .padding(.bottom, AIscendTheme.Layout.floatingTabBarClearance)
                        }
                    }
                    .navigationTitle("Tracking")
                    .toolbar(.visible, for: .navigationBar)
                } label: {
                    RoutinePlanRow(title: "Tracking", detail: "Sleep, water, steps and supplements.", symbol: "chart.bar.fill")
                }
                .buttonStyle(.plain)
                RoutinePlanDivider()
                planButton(
                    title: "Looksmaxxing guide",
                    detail: "Lessons on skin, jaw, sleep and more, with sources.",
                    symbol: "book.pages.fill",
                    action: { showingLearning = true }
                )
            }
        }
        .accessibilityIdentifier("loop-routines")
    }

    private func runLoopPrimary() {
        switch loopPrimaryAction {
        case .rescan:
            AnalyticsManager.logRaw("loop_rescan_tapped", parameters: ["day": loop.day])
            onOpenScan()
        case .rundown:
            showingLoopRundown = true
        case .start:
            AnalyticsManager.logRaw("loop_path_started", parameters: ["day": loop.day, "missed": loopMissedDay != .none])
            loopPathActive = true
            runNextLoopLeg()
        case .photo, .checkIn:
            loopPathActive = true
            showingLoopPhoto = true
        case .seeToday:
            showingLoopDone = true
        }
    }

    /// Opens the next step's session, or the photo once the path is empty.
    private func runNextLoopLeg() {
        let summary = loopSummary
        loopLegMark = summary.doneCount + summary.skippedCount
        guard let next = loopPathQueue.first else {
            if loopPhotoDue {
                showingLoopPhoto = true
            } else {
                loopPathActive = false
                showingLoopDone = true
            }
            return
        }
        startGuidedRoutine(at: next)
    }

    /// A session closed. Carry on if it moved the day forward; closing without doing
    /// anything means the user stepped out, so the path stops there.
    fileprivate func loopLegClosed() {
        guard loopPathActive else { return }
        let summary = loopSummary
        guard summary.doneCount + summary.skippedCount > loopLegMark else {
            loopPathActive = false
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { runNextLoopLeg() }
    }

    private func loopPhotoClosed() {
        guard loopPathActive else { return }
        loopPathActive = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { showingLoopDone = true }
    }

    /// A missed day runs the short version, once, so turning it back off sticks.
    fileprivate func applyLoopShortPathIfNeeded() {
        guard loopMissedDay.usesShortPath, loopShortPathDay != todayDateKey else { return }
        loopShortPathDay = todayDateKey
        if !todayPlanStore.isShortVersion(on: todayDateKey) { toggleShortVersion() }
    }

    fileprivate var loopMyPlanPage: some View {
        let next = loopSummary.guidedQueue.first { !$0.isScheduleAnchor }
        return LoopMyPlanView(
            loop: loop,
            groups: loopAllGroups,
            first: loopFirstPhoto,
            latest: dailyPhotoStore.sortedEntries().first,
            photoStore: dailyPhotoStore,
            isPremium: isPremium,
            guides: LoopGuidesSection(
                weeklyCheckIn: weeklyCheckIn,
                myRoutine: myRoutine,
                photoStore: dailyPhotoStore,
                scans: longTermScanArchive,
                isPremium: isPremium,
                onUnlock: { onRequestPremiumFeature(.glowUpRoutine, "routine-guides") }
            ),
            nextItem: next,
            canStartNext: next.map { item in loopPathQueue.contains { $0.id == item.id } } ?? false,
            onStartNext: { if let next { startGuidedRoutine(at: next) } },
            onEditPlan: { showingPlanSettings = true },
            onOpenPhotos: onOpenProgressPhotos,
            onUnlock: { onRequestPremiumFeature(.glowUpRoutine, "routine-60day-myplan") },
            tracking: { habitFirstProgressTab },
            tools: { routineToolsList }
        )
    }

    fileprivate var loopPresentationHost: some View {
        let loop = loop
        let areas = LoopFocusPlan.areas(from: model.analysisGoals)
        return Color.clear
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
            .fullScreenCover(isPresented: $showingFacialTraining) {
                FacialTrainingView(store: facialTrainingStore, notificationManager: notificationManager) {
                    showingFacialTraining = false
                }
                .task { await facialTrainingStore.importLegacyRemoteIfNeeded() }
            }
            .fullScreenCover(isPresented: $showingLoopPhoto, onDismiss: loopPhotoClosed) {
                DailyPhotoCaptureSheet(store: dailyPhotoStore, onDismiss: { showingLoopPhoto = false })
            }
            .fullScreenCover(isPresented: $showingLoopDone) {
                LoopDoneView(
                    day: loop.day,
                    first: loopFirstPhoto,
                    today: dailyPhotoStore.todayEntry,
                    store: dailyPhotoStore,
                    giftLine: loopGiftLine?.text,
                    onOpenGift: loopGiftLine?.isReady == true
                        ? {
                            showingLoopDone = false
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { onOpenConsistency() }
                        }
                        : nil,
                    onClose: { showingLoopDone = false }
                )
            }
            .fullScreenCover(isPresented: $showingLoopRundown) {
                let key = loop.checkpointKey ?? "c\(loop.cycle)-d\(loop.day)"
                LoopRundownView(
                    day: loop.day,
                    areas: areas,
                    first: loopFirstPhoto,
                    today: dailyPhotoStore.todayEntry ?? dailyPhotoStore.sortedEntries().first,
                    photoStore: dailyPhotoStore,
                    answers: loopStore.answers(for: key),
                    onAnswer: { area, answer in loopStore.setAnswer(answer, area: area, checkpointKey: key) },
                    onClose: { showingLoopRundown = false }
                )
            }
    }
}

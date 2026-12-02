//
//  MainTabContainer.swift
//  AIscend
//
//  Created by Codex on 4/8/26.
//

import SwiftUI
import UIKit

enum MainTabDestination: String, CaseIterable, Identifiable {
    case home
    case routine
    case scan
    case chat
    case more

    var id: String { rawValue }

    var title: String {
        switch self {
        case .home:
            "Dashboard"
        case .routine:
            "Routine"
        case .scan:
            "Scan"
        case .chat:
            "Chat"
        case .more:
            "More"
        }
    }

    var symbol: String {
        switch self {
        case .home:
            "house.fill"
        case .routine:
            "square.grid.2x2.fill"
        case .scan:
            "viewfinder"
        case .chat:
            "message.fill"
        case .more:
            "ellipsis.circle.fill"
        }
    }
}

struct MainTabContainer: View {
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("aiscend.streak.lastCelebratedDay")
    private var lastStreakCelebrationDay = ""

    @Bindable var model: AppModel
    @Bindable var session: AuthSessionStore

    @State private var selectedTab: MainTabDestination = Self.resolveInitialSelectedTab()
    @AppStorage(CendiAppTour.doneKey) private var appTourDone = false
    @State private var showingAppTour = false
    @State private var appTourStartTab: MainTabDestination = .home
    @State private var homePath: [HomeDestination] = []
    @State private var showingDailyPhotoCapture = false
    @State private var showingDailyPhotoArchive = false
    @State private var showingDailyCheckIn = false
    @State private var showingStreaks = false
    @State private var postSignInActivationStage: PostSignInActivationStage?
    @State private var pendingActivationDestination: (() -> Void)?
    @State private var showingScanCapture = false
    @State private var showingSkinAnalysis = false
    @State private var showingScanResults = Self.debugResultsPreviewPage != nil
    @State private var showingGlowUpTracker = false
    @State private var activeGlowUpRoutine: GlowupRoutinePresentation?
    @State private var showingScheduleQuiz = false
    /// Set when a scan hands off to the routine; run once the scan cover has
    /// fully dismissed so the next screen is never presented mid-animation.
    @State private var pendingPostScanRoutineHandoff = false
    @State private var showsRoutineScheduleReveal = false
    @State private var showingPostQuizSkinCareBuilder = false
    @State private var postQuizSkinScan: SavedSkinScan?
    @State private var pendingSkinCarePlanOpen = false
    @State private var pendingSkinCareSession: SkinCareSessionPeriod?
    @State private var activePremiumPaywall: AIScendPremiumPaywallPresentation?
    @State private var pendingPremiumAction: (() -> Void)?
    @State private var showingMogBattle = false
    /// Face or skin path. The skin path never shows a face score, rating or Mog Battle.
    @AppStorage(AppPath.storageKey) private var appPathRaw = AppPath.face.rawValue
    @ObservedObject private var skinMaps = SkinMapStore.shared
    @State private var isProtocolTrackerPresented = false
    @State private var routineHydrationNavigationRequest = 0
    @State private var pendingChatPrompt: String?
    @State private var isKeyboardPresented = false
    @State private var usesQuickFadeSelection = false
    @State private var subscriptionQuota: AIscendChatQuota = .unknown
    @State private var showingContextualNotificationChoice = false
    @State private var contextualNotificationPrompt = ""
    @State private var ratioBattleUITestConfiguration = RatioBattleUITestConfiguration.current()
    @State private var showingHealthConnect = false
    @State private var showingFitnessCendi = false
    @State private var showingWidgetGallery = false
    @State private var showingDontRenewPrompt = false
    @State private var showingManageSubscriptions = false
    @State private var showingPreferences = false
    @State private var showingSleepCoach = false
    @State private var showingSupplements = false
    @State private var showingWakeUpSession = false
    @State private var showingLearn = false
    @State private var showingNotificationSettings = false
    @State private var showingConnectedApps = false
    /// Covers the shell after launch until home has rendered and the main thread settles.
    @State private var isSettingUpAfterLaunch = AppLaunchSetupGate.shouldShowOverlay
    @State private var showingCendiIntro = false
    /// True while the five-pillars explainer's full-screen cover is up. Tracked here (not just
    /// inside its own modifier) so it joins `isPresentingBlockingModal` and can't race the app
    /// tour: whichever one claims the shell first blocks the other from starting underneath it.
    @State private var showingPillarsExplainer = false
    /// Set from the moment the first scan hands off to Skin Labs until its cover is up, so the
    /// tab tour, Cendi's intro and the pillars don't slip into the gap between the two covers.
    @State private var pendingSkinLabsPresentation = false
    @State private var showingMotionStepsPrimer = false
    @ObservedObject private var cendi = CendiCompanionStore.shared
    @StateObject private var premiumAccessManager = PremiumAccessManager.shared
    @StateObject private var badgeManager = BadgeManager()
    @StateObject private var gamificationStore = GamificationStore()
    @StateObject private var dailyCheckInStore = DailyCheckInStore()
    @StateObject private var dailyPhotoStore = DailyPhotoStore()
    @StateObject private var hydrationStore = HydrationTrackingStore()
    @StateObject private var supplementStore = SupplementStore()
    @StateObject private var routineIntelligenceStore = RoutineIntelligenceStore()
    @StateObject private var notificationManager = NotificationManager()
    @StateObject private var growthJourneyCoordinator = GrowthJourneyCoordinator()
    @StateObject private var glowPlanStore = GlowPlanStore()
    private let growthSystemService = GrowthSystemService()
    @Namespace private var tabNamespace

    init(model: AppModel, session: AuthSessionStore) {
        let userID = session.user?.id
        let presentsActivation = userID.map {
            !$0.isEmpty
                && AppPath.current() == .face
                && model.hasCompletedEntryOnboarding
                && PostSignInActivationProgressStore.requiresActivation(for: $0)
        } ?? false

        self.model = model
        self.session = session
        _selectedTab = State(initialValue: presentsActivation ? .scan : Self.resolveInitialSelectedTab())
        let initialActivationStage = userID.flatMap { resolvedUserID in
            presentsActivation
                ? PostSignInActivationProgressStore.stage(for: resolvedUserID)
                : nil
        }
        _postSignInActivationStage = State(initialValue: initialActivationStage)
        if let placement = Self.resolvePaywallUITestPlacement() {
            _activePremiumPaywall = State(
                initialValue: PaywallRouter.shared.makePresentation(
                    feature: placement.defaultFeature,
                    placement: placement,
                    source: "ui_test_contextual_gate"
                )
            )
        }
    }

    var body: some View {
        presentations(for: bodyCore)
            .reviewMomentHost(isPaused: !canShowCendiToast || cendi.pendingToast() != nil || showingCendiIntro || showingAppTour || showingPillarsExplainer)
    }

    @ViewBuilder
    private var bodyCore: some View {
        featureEventHandlers(for: eventHandlers(for: lifecycle(for: layoutCore)))
    }

    @ViewBuilder
    private var layoutCore: some View {
        ZStack {
            if let postSignInActivationStage {
                postSignInActivationContent(for: postSignInActivationStage)
                    .transition(.opacity)
                    .zIndex(10)
            } else {
                GeometryReader { geometry in
                    ZStack {
                        selectedTabContent

                        if shouldShowTabBar {
                            // Content scrolling under the floating tab bar fades into the
                            // canvas instead of showing around and below it.
                            LinearGradient(
                                stops: [
                                    .init(color: AIscendTheme.Colors.canvasBottom.opacity(0), location: 0),
                                    .init(color: AIscendTheme.Colors.canvasBottom.opacity(0.94), location: 0.4),
                                    .init(color: AIscendTheme.Colors.canvasBottom, location: 0.55)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                            .frame(height: 120)
                            .frame(maxHeight: .infinity, alignment: .bottom)
                            .ignoresSafeArea(edges: .bottom)
                            .allowsHitTesting(false)
                            .transition(.opacity)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .background(Color.clear)
                    .safeAreaInset(edge: .bottom, spacing: 0) {
                        if shouldShowTabBar {
                            GlassTabBar(
                                selectedTab: selectedTab,
                                usesQuickFadeSelection: usesQuickFadeSelection,
                                namespace: tabNamespace,
                                bottomInset: geometry.safeAreaInsets.bottom,
                                onSelect: select
                            )
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                        }
                    }
                    .overlayPreferenceValue(CendiAppTour.TabAnchors.self) { anchors in
                        if showingAppTour {
                            GeometryReader { proxy in
                                CendiAppTourView(tabFrames: anchors.mapValues { proxy[$0] }, onStep: showAppTourTab, onFinish: finishAppTour)
                            }
                            .transition(.opacity)
                        }
                    }
                }
            }

            if postSignInActivationStage == nil, showingContextualNotificationChoice {
                AIscendCenteredDecisionPopup(
                    eyebrow: "OPTIONAL REMINDER",
                    symbol: "bell.badge.fill",
                    title: "A reminder for your cue?",
                    message: contextualNotificationPrompt,
                    primaryTitle: "Allow contextual reminders",
                    primarySymbol: "bell.fill",
                    secondaryTitle: nil,
                    secondarySymbol: nil,
                    cancelTitle: "Not now",
                    onPrimary: {
                        dismissContextualNotificationPopup()
                        Task { await notificationManager.requestPermissionAfterMeaningfulActionIfNeeded() }
                    },
                    onSecondary: {},
                    onCancel: dismissContextualNotificationPopup
                )
                .transition(.opacity.combined(with: .scale(scale: 0.94)))
                .zIndex(30)
            }

            if showingMotionStepsPrimer {
                MotionStepsPrimerView(
                    onAllow: { finishMotionStepsPrimer(allow: true) },
                    onNotNow: { finishMotionStepsPrimer(allow: false) }
                )
                .transition(.opacity)
                .zIndex(41)
            }

            if showingCendiIntro {
                CendiIntroView(
                    initialFocus: cendi.memory.focus,
                    name: model.profile.name,
                    goals: CendiCompanionStore.onboardingGoals(),
                    focusAreas: model.analysisGoals,
                    onFinish: finishCendiIntro
                )
                    .transition(.opacity)
                    .zIndex(40)
            } else if canShowCendiToast, let line = cendi.pendingToast() {
                CendiToast(line: line) {
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.86)) { cendi.dismissToast() }
                }
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .frame(maxHeight: .infinity, alignment: .top)
                .transition(.move(edge: .top).combined(with: .opacity))
                .id(line.text)
                .zIndex(35)
            }

            if isSettingUpAfterLaunch {
                AppSetupLoadingView()
                    .transition(.opacity)
                    .zIndex(50)
                    .task {
                        await AppLaunchSetupGate.waitUntilMainThreadSettles()
                        withAnimation(.easeOut(duration: 0.4)) {
                            isSettingUpAfterLaunch = false
                        }
                    }
            }
        }
    }

    private func lifecycle<Content: View>(for content: Content) -> some View {
        content
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color.clear)
        .animation(.easeOut(duration: 0.22), value: shouldShowTabBar)
        .animation(.spring(response: 0.36, dampingFraction: 0.88), value: showingContextualNotificationChoice)
        .animation(.spring(response: 0.42, dampingFraction: 0.86), value: cendi.pendingToast())
        .animation(.easeInOut(duration: 0.3), value: showingCendiIntro)
        .task(id: scenePhase) {
            // Occasional Premium pop-up for free users (max twice a day), once they have
            // settled on a tab with nothing else open.
            guard scenePhase == .active, !hasPremiumAccess, PremiumNudgeScheduler.shouldShow() else { return }
            try? await Task.sleep(for: PremiumNudgeScheduler.settleDelay)
            guard !Task.isCancelled, scenePhase == .active, !hasPremiumAccess,
                  !isPresentingBlockingModal, !isKeyboardPresented,
                  PremiumNudgeScheduler.shouldShow() else { return }
            let feature = PremiumNudgeScheduler.recordShown()
            presentPremiumPaywall(for: feature, source: "daily_nudge", placement: .dailyNudge)
        }
        .task(id: session.user?.id) {
            guard session.user != nil else { return }
            await resumeInterruptedScanFlow()
        }
        .task(id: glowPlanConfigurationKey) {
            // Sign-in, entitlement and goals are separate inputs; the plan derives its state from all of them.
            glowPlanStore.configure(
                userID: session.user?.id,
                isEntitled: hasPremiumAccess,
                onboardingGoals: model.analysisGoals
            )
            await glowPlanStore.loadLatestScan()
        }
        .task(id: session.user?.id) {
            // This container only exists while signed in. A nil user means sign-out
            // or deletion is tearing it down, so reloading every store into the
            // signed-out namespace here is wasted main-thread work mid-transition.
            guard session.user != nil else { return }
            if let userID = session.user?.id {
                EntryCompoundUsePreferenceStore.claimPending(for: userID)
            }
            cendi.configure(userID: session.user?.id)
            skinMaps.configure(userID: session.user?.id)
            CendiCheckInStore.shared.configure(userID: session.user?.id)
            dailyPhotoStore.applyAuthenticatedUserID(session.user?.id)
            hydrationStore.applyAuthenticatedUserID(session.user?.id)
            supplementStore.applyAuthenticatedUserID(session.user?.id)
            hydrationStore.applyBodyMetrics(heightCm: model.profile.heightCm, weightKg: model.profile.weightKg)
            CalorieReminderCleanup.removeLegacyReminders()
            routineIntelligenceStore.applyAuthenticatedUserID(session.user?.id)
            dailyCheckInStore.applyAuthenticatedUserID(session.user?.id)
            gamificationStore.applyAuthenticatedUserID(session.user?.id)
            WidgetBridge.shared.drainPendingHydrationActions(hydrationStore: hydrationStore)
            model.refreshForCurrentDate()
            dailyCheckInStore.refreshForCurrentDate()
            gamificationStore.refreshForCurrentDate(streakSnapshot: dailyCheckInStore.snapshot)
            Task { await hydrationStore.refreshFromCloud() }
            Task { await AccountBackup.shared.restoreIfNeeded(userID: session.user?.id) }
            refreshHealthAndScanWidgets()
            if let userID = session.user?.id, userID != "ui-test-user" {
                let legacyGrowthSnapshot = LegacyGrowthProfileSnapshot(
                    userID: userID,
                    analysisGoals: model.analysisGoals,
                    routineProfile: model.profile,
                    // Reaching the authenticated app shell means entry onboarding is complete.
                    // The legacy `hasCompletedOnboarding` flag belongs to an older in-app flow
                    // and must not incorrectly mark established users as growth-onboarding incomplete.
                    onboardingComplete: model.hasCompletedEntryOnboarding,
                    notificationPreferences: notificationManager.preferences,
                    dailyCheckInRecords: Array(dailyCheckInStore.recordsByDay.values),
                    streakSnapshot: dailyCheckInStore.snapshot,
                    xpState: gamificationStore.xpState,
                    daysSinceInstall: RetentionAnalyticsManager.shared.daysSinceInstall,
                    timeZoneIdentifier: TimeZone.current.identifier
                )
                let growthProfile = GrowthLegacyProfileMigrator().makeProfile(from: legacyGrowthSnapshot)
                // The bootstrap only fills fields that are missing, so once it has run for this
                // schema it is a transaction read on every launch for nothing. Re-check daily.
                let bootstrapKey = "aiscend.growth.bootstrapCheckedAt.\(userID).\(UserGrowthProfile.schemaVersion).\(UserGrowthProfile.migrationVersion)"
                let lastBootstrap = UserDefaults.standard.double(forKey: bootstrapKey)
                if lastBootstrap == 0 || Date().timeIntervalSince1970 - lastBootstrap > 24 * 60 * 60 {
                    do {
                        try await growthSystemService.bootstrapProfileIfNeeded(growthProfile)
                        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: bootstrapKey)
                    } catch {
                        #if DEBUG
                        print("AIscend growth profile bootstrap failed:", error.localizedDescription)
                        #endif
                    }
                }
                // Progress made before signing in always belongs to the signed-in account.
                if let envelope = try? await GrowthLifecycleLocalStore.shared.pendingOnboardingEnvelope(),
                   envelope.completedAt != nil,
                   envelope.claimedUserID == nil {
                    await attachPendingGrowthProgress()
                }
            }
            try? await Task.sleep(nanoseconds: 120_000_000)
            guard !Task.isCancelled else {
                return
            }

            if session.user != nil {
                await notificationManager.activateRemindersForSignedInUser()
                await rescheduleNotificationsForCurrentContext()
                if let userID = session.user?.id, userID != "ui-test-user" {
                    await growthJourneyCoordinator.reconcile(
                        trigger: .signIn,
                        userID: userID,
                        service: growthSystemService,
                        notificationManager: notificationManager,
                        gamificationStore: gamificationStore,
                        timeZoneIdentifier: TimeZone.current.identifier
                    )
                }
            }
            await premiumAccessManager.start(userID: session.user?.id, email: session.user?.email)
            WidgetBridge.shared.updatePremium(hasPremiumAccess)
            await refreshSubscriptionStatus()
            if !beginPostSignInActivationIfNeeded() {
                if !maybePresentCendiIntro(), !maybeStartAppTour(), !maybePresentMotionStepsPrimer() {
                    maybePresentDailyPhotoPrompt(.firstOpen)
                }
                maybePresentStreakCelebrationIfNeeded()
            }
        }
    }

    private func eventHandlers<Content: View>(for content: Content) -> some View {
        content
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .background { AccountBackup.shared.flushNow() }
            if newPhase == .active {
                cendi.noteVisit()
                WidgetBridge.shared.drainPendingHydrationActions(hydrationStore: hydrationStore)
                model.refreshForCurrentDate()
                dailyCheckInStore.refreshForCurrentDate()
                gamificationStore.refreshForCurrentDate(streakSnapshot: dailyCheckInStore.snapshot)
                refreshHealthAndScanWidgets()
                maybePresentDailyPhotoPrompt(.engagement)
                maybePresentStreakCelebrationIfNeeded()
                Task {
                    await rescheduleNotificationsForCurrentContext()
                    if let userID = session.user?.id, userID != "ui-test-user" {
                        await growthJourneyCoordinator.reconcile(
                            trigger: .foreground,
                            userID: userID,
                            service: growthSystemService,
                            notificationManager: notificationManager,
                            gamificationStore: gamificationStore,
                            timeZoneIdentifier: TimeZone.current.identifier
                        )
                    }
                }
            }
        }
        .onChange(of: selectedTab) { oldValue, newValue in
            if oldValue != newValue {
                if newValue == .routine { maybePresentFitnessCendi() }
                maybePresentDailyPhotoPrompt(.engagement)
            }
        }
        .onReceive(dailyCheckInStore.$snapshot) { snapshot in
            notificationManager.updateStreakStatus(snapshot)
        }
        .onChange(of: dailyCheckInStore.snapshot.checkedInToday) { _, lockedToday in
            guard lockedToday else { return }
            Task { await rescheduleNotificationsForCurrentContext() }
            // Let the task-completion feedback (haptics / confetti) land before the streak screen rises.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                maybePresentStreakCelebrationIfNeeded()
            }
        }
        .onChange(of: isPresentingBlockingModal) { _, isBlocked in
            guard !isBlocked else { return }
            // Closing a paywall, Apple's manage sheet or onboarding can change the subscription.
            Task { await syncRenewalReminder() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                if !maybePresentDontRenewPrompt(), !maybePresentCendiIntro(), !maybeStartAppTour(),
                   !maybePresentMotionStepsPrimer() {
                    maybePresentStreakCelebrationIfNeeded()
                }
            }
        }
        .onChange(of: isSettingUpAfterLaunch) { _, isSettingUp in
            guard !isSettingUp else { return }
            if !maybePresentDontRenewPrompt(), !maybePresentCendiIntro(), !maybeStartAppTour(),
               !maybePresentMotionStepsPrimer() {
                maybePresentDailyPhotoPrompt(.firstOpen)
            }
        }
        .onChange(of: hasPremiumAccess) { _, isPremium in
            AIScendPaywallAnalytics.updateSubscriptionStatus(isPremium: isPremium)
            WidgetBridge.shared.updatePremium(isPremium)
            Task { await syncRenewalReminder() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .aiscendReminderSettingsChanged)) { _ in
            Task { await syncSleepSchedule() }
        }
        .onChange(of: showingSleepCoach) { _, isShowing in
            // A schedule saved in the coach reaches the bedtime widget straight away.
            guard !isShowing else { return }
            Task { await syncSleepSchedule() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .aiscendHealthDataRefreshed)) { _ in
            let health = HealthDataManager.shared
            hydrationStore.applyHealthData(
                weightKg: health.latestWeightKg,
                workoutDayKeys: health.workoutDayKeys,
                activeKcalToday: health.isConnected ? health.activeEnergyToday : nil
            )
            publishScanWidget()
        }
        .onOpenURL(perform: handleDeepLink)
        .onReceive(NotificationCenter.default.publisher(for: .aiscendDeepLinkRequested)) { notification in
            guard let url = notification.object as? URL else { return }
            handleDeepLink(url)
        }
        .onReceive(NotificationCenter.default.publisher(for: PremiumReminderHandoff.chosen)) { notification in
            guard let time = PremiumReminderHandoff.time(from: notification) else { return }
            Task {
                _ = await notificationManager.requestAuthorizationIfNeeded()
                await notificationManager.setPreferredReminderTime(hour: time.hour, minute: time.minute)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            withAnimation(.easeOut(duration: 0.22)) {
                isKeyboardPresented = true
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            withAnimation(.easeOut(duration: 0.22)) {
                isKeyboardPresented = false
            }
        }
    }

    /// Belt and braces: the face scan and Mog Battle show scores, so on the skin path
    /// any route into them lands on the close-up map or Skin home instead.
    private func skinPathGuards<Content: View>(for content: Content) -> some View {
        content
            .onChange(of: showingMogBattle) { _, isShowing in
                if isShowing, isSkinPath { showingMogBattle = false }
            }
            .onChange(of: showingScanCapture) { _, isShowing in
                if isShowing, isSkinPath { showingScanCapture = false; select(.scan) }
            }
    }

    // Second half of the event handlers, split so the type checker stays fast.
    private func featureEventHandlers<Content: View>(for content: Content) -> some View {
        skinPathGuards(for: content)
        .onReceive(NotificationCenter.default.publisher(for: .aiscendRoutineStateChanged)) { _ in
            Task {
                await handleRoutineNotificationChange()
            }
        }
        .onChange(of: selectedTab) { _, tab in
            if tab == .chat, !showingAppTour { markPremiumPillarExplored(.aiCoach) }
        }
        .onChange(of: homePath) { _, path in
            switch path.last {
            case .skinLabs: markPremiumPillarExplored(.skinLabs)
            case .style, .voiceMaxxing: markPremiumPillarExplored(.styleAndVoice)
            default: break
            }
        }
        .onChange(of: showingSkinAnalysis) { _, isShowing in
            if isShowing { markPremiumPillarExplored(.skinLabs) }
        }
        .onChange(of: showingMogBattle) { _, isShowing in
            if isShowing, !isSkinPath { markPremiumPillarExplored(.battlesAndRatings) }
        }
        .onChange(of: isProtocolTrackerPresented) { _, isShowing in
            if isShowing { markPremiumPillarExplored(.protocols) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .aiscendScanCompleted)) { _ in
            markPremiumPillarExplored(.scanReport)
            cendi.record(.scanLogged)
        }
        .onReceive(NotificationCenter.default.publisher(for: .aiscendActionCompleted)) { _ in
            cendi.record(.firstAction)
        }
        .onReceive(NotificationCenter.default.publisher(for: .aiscendDailyPhotoTaken)) { _ in
            markPremiumPillarExplored(.progressTracking)
            cendi.record(.firstProgressPhoto)
        }
        .onReceive(NotificationCenter.default.publisher(for: .aiscendHydrationLogged)) { _ in
            Task {
                await handleHydrationNotificationChange()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .aiscendDailyPhotoTaken)) { _ in
            Task {
                await handleDailyPhotoNotificationChange()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .aiscendScanCompleted)) { _ in
            Task {
                await handleScanNotificationChange()
            }
        }
        .onChange(of: model.profile.heightCm) { _, _ in
            // Preferences can change these; water targets are sized from them.
            hydrationStore.applyBodyMetrics(heightCm: model.profile.heightCm, weightKg: model.profile.weightKg)
        }
        .onChange(of: model.profile.weightKg) { _, _ in
            hydrationStore.applyBodyMetrics(heightCm: model.profile.heightCm, weightKg: model.profile.weightKg)
        }
    }

    // Split from `body` so the type checker can handle the long modifier chain.
    private func presentations<Content: View>(for content: Content) -> some View {
        content
        .fullScreenCover(isPresented: $showingDailyPhotoCapture) {
            DailyPhotoCaptureSheet(
                store: dailyPhotoStore,
                onDismiss: { showingDailyPhotoCapture = false }
            )
        }
        .fullScreenCover(isPresented: $showingDailyPhotoArchive) {
            DailyPhotoArchiveView(
                store: dailyPhotoStore,
                isPremium: hasPremiumAccess,
                onRequestPremiumFeature: { feature, source in
                    presentPremiumPaywall(for: feature, source: source)
                },
                onDismiss: { showingDailyPhotoArchive = false }
            )
        }
        .sheet(isPresented: $showingDailyCheckIn) {
            DailyCheckInView(
                dailyCheckInStore: dailyCheckInStore,
                badgeManager: badgeManager,
                notificationManager: notificationManager,
                isPremium: hasPremiumAccess,
                onComplete: {},
                onRequestPremiumFeature: { feature, source in
                    presentPremiumPaywall(for: feature, source: source)
                },
                onDismiss: { showingDailyCheckIn = false }
            )
            .presentationDetents([.height(520)])
            .presentationDragIndicator(.visible)
        }
        .fullScreenCover(isPresented: $showingFitnessCendi) {
            FitnessCendiIntroView(onFinish: { showingFitnessCendi = false })
        }
        .sheet(isPresented: $showingHealthConnect) {
            HealthConnectView(onDismiss: { showingHealthConnect = false })
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showingDontRenewPrompt) {
            ZStack {
                AIscendBackdrop()
                PremiumDontRenewCard()
                    .padding(.horizontal, AIscendTheme.Spacing.screenInset)
            }
            .presentationDetents([.medium])
            .presentationDragIndicator(.visible)
        }
        .manageSubscriptionsSheet(isPresented: $showingManageSubscriptions)
        .sheet(isPresented: $showingWidgetGallery) {
            WidgetGalleryView(
                isPremium: hasPremiumAccess,
                onUnlock: {
                    showingWidgetGallery = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                        presentPremiumPaywall(for: .glowUpProgress, source: "widget_gallery", placement: .widgetUnlock)
                    }
                },
                onDismiss: { showingWidgetGallery = false }
            )
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
        .fullScreenCover(isPresented: $showingWakeUpSession) {
            WakeUpSessionView(
                onComplete: {
                    let store = CareRoutineStore.shared
                    let today = RoutineDateKey.value(for: .now)
                    store.complete(CareRoutineStore.wakeUpOccurrenceID, on: today)
                    return store.isDone(CareRoutineStore.wakeUpOccurrenceID, on: today)
                },
                onClose: { showingWakeUpSession = false }
            )
        }
        .fullScreenCover(isPresented: $showingSleepCoach) {
            NavigationStack {
                SleepCoachView(
                    notificationManager: notificationManager,
                    userID: session.user?.id,
                    profileWakeMinutes: model.profile.lifestyle.wakeMinutes,
                    profileBedMinutes: model.profile.lifestyle.bedMinutes
                )
            }
        }
        .fullScreenCover(isPresented: $showingSupplements) {
            SupplementTrackerView(store: supplementStore, notificationManager: notificationManager)
        }
        .fullScreenCover(isPresented: $showingLearn) {
            LearnView(
                model: model,
                notificationManager: notificationManager,
                userID: session.user?.id,
                onOpen: openFromLearn,
                onUpgrade: { feature, source in
                    showingLearn = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                        presentPremiumPaywall(for: feature, source: source)
                    }
                }
            )
        }
        .sheet(isPresented: $showingPreferences) {
            PreferencesView(model: model, notificationManager: notificationManager)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showingConnectedApps) {
            ConnectedAppsView()
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showingNotificationSettings) {
            NotificationSettingsView(notificationManager: notificationManager)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showingStreaks) {
            StreaksView(
                dailyCheckInStore: dailyCheckInStore,
                badgeManager: badgeManager,
                notificationManager: notificationManager,
                onCompleteAction: {
                    showingStreaks = false
                    select(.routine)
                },
                onDismiss: { showingStreaks = false }
            )
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
        .fullScreenCover(isPresented: $showingScanCapture, onDismiss: runPendingPostScanRoutineHandoff) {
            ScanCaptureFlowView(
                session: session,
                badgeManager: badgeManager,
                dailyCheckInStore: dailyCheckInStore,
                notificationManager: notificationManager,
                isPremium: hasPremiumAccess,
                onOpenRoutine: {
                    pendingPostScanRoutineHandoff = true
                    select(.routine)
                    showingScanCapture = false
                },
                onOpenGlowUpPlan: { result in
                    presentGlowUpRoutine(from: result, dismissing: .scanCapture)
                },
                onOpenChat: {
                    select(.chat)
                    showingScanCapture = false
                },
                onReturnHome: {
                    select(.home)
                    showingScanCapture = false
                },
                onDismiss: {
                    showingScanCapture = false
                },
                onOpenSkinLabs: {
                    showingScanCapture = false
                    presentSkinLabsScanAfterCoverCloses()
                }
            )
        }
        .fullScreenCover(isPresented: $showingSkinAnalysis) {
            SkinLabsScanEntryView(
                userID: session.user?.id,
                onOpenRoutine: {
                    showingSkinAnalysis = false
                    select(.routine)
                },
                onDismiss: { showingSkinAnalysis = false }
            )
        }
        // Last of the first-run order: tab tour → Cendi's intro → the five pillars.
        .pillarsExplainerAfterFirstScan(
            userID: session.user?.id,
            isBlocked: isPresentingBlockingModal || !appTourDone || cendi.needsIntro,
            isPresenting: $showingPillarsExplainer
        )
        .fullScreenCover(isPresented: $showingScanResults, onDismiss: runPendingPostScanRoutineHandoff) {
            ScanResultsFlowView(
                session: session,
                initialResult: Self.debugResultsPreviewPage == nil ? nil : ScanResultsPreviewFixtures.fullResponse,
                badgeManager: badgeManager,
                dailyCheckInStore: dailyCheckInStore,
                notificationManager: notificationManager,
                isUserPremium: hasPremiumAccess,
                initialPageIndex: Self.debugResultsPreviewPage,
                onOpenScan: {
                    select(.scan)
                    showingScanResults = false
                },
                onOpenRoutine: {
                    pendingPostScanRoutineHandoff = true
                    select(.routine)
                    showingScanResults = false
                },
                onOpenGlowUpPlan: { result in
                    presentGlowUpRoutine(from: result, dismissing: .scanResults)
                },
                onOpenChat: {
                    select(.chat)
                    showingScanResults = false
                },
                onReturnHome: {
                    select(.home)
                    showingScanResults = false
                },
                onDismiss: {
                    showingScanResults = false
                },
                onOpenSkinLabs: {
                    showingScanResults = false
                    presentSkinLabsScanAfterCoverCloses()
                }
            )
        }
        .fullScreenCover(isPresented: $showingGlowUpTracker) {
            GlowUpTrackerView(
                userID: session.user?.id,
                onNextMove: {
                    showingGlowUpTracker = false
                    select(.home)
                },
                onDismiss: { showingGlowUpTracker = false }
            )
        }
        .fullScreenCover(isPresented: $showingScheduleQuiz) {
            RoutineScheduleQuizView(
                initialLifestyle: model.profile.lifestyle,
                fallbackWakeHour: model.profile.wakeUpHour,
                fallbackWakeMinute: model.profile.wakeUpMinute,
                onComplete: { lifestyle in
                    model.profile.applySchedule(lifestyle)
                    Task { await notificationManager.updateSleepAccountability(for: lifestyle) }
                    select(.routine)
                    showsRoutineScheduleReveal = true
                    showingScheduleQuiz = false
                },
                onDismiss: {
                    showingScheduleQuiz = false
                    select(.routine)
                }
            )
        }
        .fullScreenCover(
            isPresented: $showingPostQuizSkinCareBuilder,
            onDismiss: { postQuizSkinScan = nil }
        ) {
            SkinCareRoutineBuilderFlowView(
                scan: postQuizSkinScan,
                userID: session.user?.id,
                onContinue: {
                    showingPostQuizSkinCareBuilder = false
                    select(.routine)
                    pendingSkinCarePlanOpen = true
                },
                onDismiss: { showingPostQuizSkinCareBuilder = false }
            )
        }
        .fullScreenCover(item: $activeGlowUpRoutine) { _ in
            GlowPlanScreen(
                store: glowPlanStore,
                onStartScan: {
                    activeGlowUpRoutine = nil
                    select(.scan)
                },
                onUnlock: {
                    activeGlowUpRoutine = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                        presentPremiumPaywall(for: .glowUpRoutine, source: "glow-plan-screen")
                    }
                },
                onClose: {
                    activeGlowUpRoutine = nil
                }
            )
        }
        .fullScreenCover(item: $activePremiumPaywall) { presentation in
            AIScendPremiumPaywallView(
                presentation: presentation,
                onDismiss: {
                    activePremiumPaywall = nil
                    pendingPremiumAction = nil
                },
                onPurchase: { productId in
                    if await premiumAccessManager.purchase(productID: productId) {
                        AIscendHaptics.success()
                        await refreshSubscriptionStatus()
                        return true
                    } else {
                        AIscendHaptics.error()
                        return false
                    }
                },
                onRestore: {
                    if await premiumAccessManager.restorePurchases() {
                        AIscendHaptics.success()
                        await refreshSubscriptionStatus()
                        return true
                    } else {
                        AIscendHaptics.error()
                        await refreshSubscriptionStatus()
                        return false
                    }
                },
                onActivation: { action, _ in
                    let pendingAction = pendingPremiumAction
                    pendingPremiumAction = nil
                    activePremiumPaywall = nil

                    switch action {
                    case .continueToUnlockedFeature:
                        pendingAction?()
                    case .openToday:
                        select(.routine)
                    }
                }
            )
        }
        .fullScreenCover(isPresented: $showingMogBattle) {
            NavigationStack {
                MogBattleView(session: session) {
                    HStack {
                        Button {
                            showingMogBattle = false
                        } label: {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                                .frame(width: 42, height: 42)
                                .background(Circle().fill(AIscendTheme.Colors.surfaceGlass))
                                .overlay(Circle().stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Close Mog Battle")

                        Spacer(minLength: 0)
                    }
                }
                .toolbar(.hidden, for: .navigationBar)
            }
        }
        .modifier(RatioBattleUITestPresentationModifier(configuration: $ratioBattleUITestConfiguration))
        .preferredColorScheme(.dark)
    }

    @ViewBuilder
    private func postSignInActivationContent(for stage: PostSignInActivationStage) -> some View {
        switch stage {
        case .featureTour:
            PostSignInFeatureTourView(
                firstName: activationFirstName,
                goalTitles: model.analysisGoals.map(\.shortTitle),
                generatedBestVersion: session.user.map {
                    PostSignInBestVersionGateStore.didGeneratePreview(for: $0.id)
                } ?? false,
                onComplete: { advanceAfterFeatureTour() }
            )

        case .premiumTour:
            PostSignInPremiumTourView(
                firstName: activationFirstName,
                onSkip: { advanceToPremiumUpsellOrScan() },
                onComplete: { advanceToPremiumUpsellOrScan() }
            )

        case .premiumUpsell:
            ActivationPaywallFlowView(
                firstName: activationFirstName,
                goalTitles: model.analysisGoals.map(\.shortTitle),
                onPurchased: { advancePostSignInActivation(to: .pillarsIntro) },
                onDismiss: { advancePostSignInActivation(to: .pillarsIntro) }
            )
            .task {
                if hasPremiumAccess { advancePostSignInActivation(to: .pillarsIntro) }
            }
            .accessibilityIdentifier("post-sign-in-premium-upsell")

        case .pillarsIntro:
            PostSignInPillarsIntroView(firstName: activationFirstName) {
                advancePostSignInActivation(to: .firstFaceScan)
            }
            // Container first, or this id overwrites the Skip / Start buttons' own ids.
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("post-sign-in-pillars-intro")

        case .reviewMoment, .paywall:
            // Legacy persisted stages are normalized by the progress store. Keep a
            // defensive in-memory bridge so neither retired interruption can flash.
            ZStack {
                AIscendBackdrop()
                SwiftUI.ProgressView()
                    .tint(EntryOnboardingStyle.purpleSoft)
                    .controlSize(.large)
            }
            .ignoresSafeArea()
            .task { advancePostSignInActivation(to: .firstFaceScan) }
            .accessibilityIdentifier("post-sign-in-activation-legacy-bridge")

        case .firstFaceScan:
            ScanCaptureFlowView(
                session: session,
                badgeManager: badgeManager,
                dailyCheckInStore: dailyCheckInStore,
                notificationManager: notificationManager,
                isPremium: hasPremiumAccess,
                onOpenRoutine: {
                    finishFirstScan { select(.routine) }
                },
                onOpenGlowUpPlan: { result in
                    finishFirstScan { presentGlowUpRoutine(from: result, dismissing: .scanCapture) }
                },
                onOpenChat: {
                    finishFirstScan { select(.chat) }
                },
                onReturnHome: {
                    finishFirstScan { select(.home) }
                },
                onDismiss: { finishFirstScan(then: nil) },
                onOpenSkinLabs: {
                    finishFirstScan { presentSkinLabsScanAfterCoverCloses() }
                }
            )
            .accessibilityIdentifier("post-sign-in-first-face-scan")

        case .finalUpsell:
            ActivationFinalUpsellView(
                firstName: activationFirstName,
                onPurchased: completeActivationAfterFinalUpsell,
                onContinueFree: completeActivationAfterFinalUpsell
            )
            .task {
                if hasPremiumAccess { completeActivationAfterFinalUpsell() }
            }
            .accessibilityIdentifier("post-sign-in-final-upsell")

        case .completed:
            ZStack {
                AIscendBackdrop()
                SwiftUI.ProgressView()
                    .tint(EntryOnboardingStyle.purpleSoft)
            }
            .task { completePostSignInActivation() }
            .accessibilityIdentifier("post-sign-in-activation-completing")
        }
    }

    @ViewBuilder
    private var selectedTabContent: some View {
        switch selectedTab {
        case .home:
            homeTab.aiscendScreen("home")
        case .routine:
            routineTab.aiscendScreen("routine")
        case .scan:
            scanTab.aiscendScreen("scan")
        case .chat:
            chatTab.aiscendScreen("chat")
        case .more:
            moreTab.aiscendScreen("more")
        }
    }

    private var isSkinPath: Bool {
        _ = appPathRaw
        return AppPath.current() == .skin
    }

    @ViewBuilder
    private var homeTab: some View {
        if isSkinPath {
            NavigationStack {
                SkinPathHomeView(
                    store: skinMaps,
                    isPremium: hasPremiumAccess || AppPath.previewsSkinPremium,
                    onNewMap: { select(.scan) },
                    onUpgrade: { presentPremiumPaywall(for: .personalisedSkinRoutine, source: "skin-path-home") }
                )
                .toolbar(.hidden, for: .navigationBar)
            }
        } else {
            faceHomeTab
        }
    }

    private var faceHomeTab: some View {
        NavigationStack(path: $homePath) {
            RoutineDashboardView(
                model: model,
                session: session,
                dailyCheckInStore: dailyCheckInStore,
                dailyPhotoStore: dailyPhotoStore,
                isPremium: hasPremiumAccess,
                onOpenAdvisor: { select(.chat) },
                onOpenRoutine: { select(.routine) },
                onOpenConsistency: { showingStreaks = true },
                onOpenDailyPhoto: {
                    showingDailyPhotoArchive = true
                },
                onCaptureDailyPhoto: {
                    showingDailyPhotoCapture = true
                },
                onOpenScan: { select(.scan) },
                onOpenSkinLabs: {
                    homePath.append(.skinLabs)
                },
                onOpenLookalike: {
                    homePath.append(.lookalike)
                },
                onOpenStyle: {
                    homePath.append(.style)
                },
                onOpenVoiceMaxxing: {
                    homePath.append(.voiceMaxxing)
                },
                onOpenMogBattle: {
                    AIScendPaywallAnalytics.track("mog_battle_opened", params: ["source": "dashboard_quick_action"])
                    showingMogBattle = true
                },
                onOpenGlowUpRoutine: {
                    openSavedGlowUpRoutine()
                },
                onOpenHydration: openRoutineHydration,
                onOpenAccount: openHomeProfile,
                onOpenProgress: {
                    homePath.append(.progress)
                },
                onRequestPremiumFeature: { feature, source in
                    presentPremiumPaywall(for: feature, source: source)
                },
                onOpenPremiumPillar: openPremiumPillar,
                onOpenHealth: { showingHealthConnect = true },
                onOpenWidgets: { showingWidgetGallery = true },
                gamificationStore: gamificationStore
            )
            .navigationDestination(for: HomeDestination.self) { destination in
                switch destination {
                case .profile:
                    AccountView(
                        model: model,
                        session: session,
                        dailyCheckInStore: dailyCheckInStore,
                        badgeManager: badgeManager,
                        notificationManager: notificationManager
                    )
                case .progress:
                    ProgressView(
                        dailyPhotoStore: dailyPhotoStore,
                        isPremium: hasPremiumAccess,
                        onRequestPremiumFeature: { feature, source in
                            presentPremiumPaywall(for: feature, source: source)
                        },
                        onDismiss: {
                            if !homePath.isEmpty {
                                homePath.removeLast()
                            }
                        }
                    )
                case .growth:
                    GrowthHubView(
                        userID: session.user?.id ?? "local-user",
                        journey: growthJourneyCoordinator,
                        service: growthSystemService,
                        notificationManager: notificationManager,
                        onStartNextAction: { select(.routine) }
                    )
                case .referrals:
                    ReferralDashboardView()
                case .skinLabs:
                    AIscendSkinLabsRouteView(
                        authenticatedUserUID: session.user?.id,
                        onStartSkinScan: { showingSkinAnalysis = true },
                        onBuildSkinCareRoutine: { select(.routine) }
                    )
                case .lookalike:
                    CelebrityLookalikeView(onStartScan: {
                        showingScanCapture = true
                    })
                case .style:
                    PremiumFeatureLockGate(
                        feature: .styleAnalysis,
                        content: .style,
                        onClose: { if !homePath.isEmpty { homePath.removeLast() } }
                    ) {
                        AIscendStyleDashboardView(onStartScan: {
                            showingScanCapture = true
                        })
                    }
                case .voiceMaxxing:
                    PremiumFeatureLockGate(
                        feature: .voiceMaxxing,
                        content: .voiceMaxxing,
                        onClose: { if !homePath.isEmpty { homePath.removeLast() } }
                    ) {
                        VoiceMaxxingDashboardView(userId: session.user?.id ?? "local-user", notificationManager: notificationManager)
                    }
                case .previousBattles(let initialBattleID):
                    PreviousBattlesRouteView(
                        session: session,
                        initialBattleID: initialBattleID,
                        onRunAnotherBattle: {
                            homePath.removeAll()
                            showingMogBattle = true
                        }
                    )
                }
            }
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    private var routineTab: some View {
        NavigationStack {
            RoutineCleanSlateView(
                model: model,
                dailyCheckInStore: dailyCheckInStore,
                hydrationStore: hydrationStore,
                electrolyteStore: hydrationStore.electrolytes,
                badgeManager: badgeManager,
                gamificationStore: gamificationStore,
                routineIntelligenceStore: routineIntelligenceStore,
                notificationManager: notificationManager,
                growthJourneyCoordinator: growthJourneyCoordinator,
                growthSystemService: growthSystemService,
                authenticatedUserID: session.user?.id,
                isPremium: hasPremiumAccess,
                isProtocolTrackerPresented: $isProtocolTrackerPresented,
                pendingSkinCareSession: $pendingSkinCareSession,
                onOpenCheckIn: { showingDailyCheckIn = true },
                onOpenConsistency: { showingStreaks = true },
                onOpenHydrationChat: openHydrationChat,
                onOpenGlowUpRoutine: {
                    openSavedGlowUpRoutine()
                },
                onOpenScan: { select(.scan) },
                hydrationNavigationRequest: routineHydrationNavigationRequest,
                onRequestPremiumFeature: { feature, source in
                    presentPremiumPaywall(for: feature, source: source)
                },
                onRefine: { showingPreferences = true },
                showsScheduleReveal: $showsRoutineScheduleReveal,
                pendingSkinCarePlanOpen: $pendingSkinCarePlanOpen,
                onBuildSkinCareRoutine: presentPostQuizSkinCareBuilder,
                onRetakeScheduleQuiz: {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                        showingScheduleQuiz = true
                    }
                },
                onStartSkinScan: { showingSkinAnalysis = true },
                glowPlanStore: glowPlanStore,
                onOpenGlowPlan: { activeGlowUpRoutine = .saved },
                onUnlockGlowPlan: {
                    presentPremiumPaywall(for: .glowUpRoutine, source: "glow-plan-value-card")
                },
                onOpenLearn: { showingLearn = true },
                // Opens the existing AI Coach with the step or finding prefilled for the user to review.
                onAskCoach: openHydrationChat,
                progressPhotoCount: dailyPhotoStore.entriesByDay.count,
                onOpenProgressPhotos: { showingDailyPhotoArchive = true },
                onCaptureProgressPhoto: { showingDailyPhotoCapture = true },
                supplementStore: supplementStore,
                dailyPhotoStore: dailyPhotoStore,
                onOpenSleep: { showingSleepCoach = true },
                onOpenSupplements: { showingSupplements = true }
            )
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    @ViewBuilder
    private var scanTab: some View {
        if isSkinPath {
            NavigationStack {
                SkinMapCaptureView(
                    store: skinMaps,
                    isPremium: hasPremiumAccess || AppPath.previewsSkinPremium,
                    onDone: { select(.home) },
                    onUpgrade: { presentPremiumPaywall(for: .personalisedSkinRoutine, source: "skin-path-new-map") }
                )
                .toolbar(.hidden, for: .navigationBar)
            }
        } else {
            faceScanTab
        }
    }

    private var faceScanTab: some View {
        NavigationStack {
            AIscendScanStudioView(
                model: model,
                session: session,
                badgeManager: badgeManager,
                dailyCheckInStore: dailyCheckInStore,
                notificationManager: notificationManager,
                isPremium: hasPremiumAccess,
                onOpenChat: { select(.chat) },
                onOpenRoutine: { select(.routine) },
                onOpenRoutineAfterFaceScan: beginPostScanRoutineSetup,
                onOpenGlowUpPlan: { result in
                    presentGlowUpRoutine(from: result, dismissing: .none)
                },
                onOpenGlowUpTracker: {
                    requirePremium(.glowUpProgress, source: "scan-archive-tracker") {
                        showingGlowUpTracker = true
                    }
                },
                onRequestPremiumFeature: { feature, source in
                    presentPremiumPaywall(for: feature, source: source)
                }
            )
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    private var chatTab: some View {
        NavigationStack {
            AIscendChatScreenContainer(
                session: session,
                pendingDraft: $pendingChatPrompt,
                onPremiumUpsell: {
                    presentPremiumPaywall(for: .chatQuota, source: "chat-quota")
                }
            )
                .toolbar(.hidden, for: .navigationBar)
        }
    }

    private var moreTab: some View {
        NavigationStack {
            MoreHubView(
                model: model,
                session: session,
                dailyCheckInStore: dailyCheckInStore,
                badgeManager: badgeManager,
                notificationManager: notificationManager,
                growthJourneyCoordinator: growthJourneyCoordinator,
                growthSystemService: growthSystemService,
                isPremium: hasPremiumAccess,
                isProtocolTrackerPresented: $isProtocolTrackerPresented,
                onStartFaceScan: {
                    showingScanCapture = true
                },
                onStartSkinScan: {
                    showingSkinAnalysis = true
                },
                onStartLookalikeScan: {
                    showingScanCapture = true
                },
                onStartStyleScan: {
                    showingScanCapture = true
                },
                onBuildSkinCareRoutine: { select(.routine) },
                onStartGrowthAction: { select(.routine) },
                onOpenPreferences: { showingPreferences = true },
                onOpenNotifications: { showingNotificationSettings = true },
                onOpenWidgets: { showingWidgetGallery = true },
                onOpenLearn: { showingLearn = true }
            )
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    private var isPresentingBlockingModal: Bool {
        showingDailyPhotoCapture
            || showingDailyPhotoArchive
            || showingDailyCheckIn
            || showingStreaks
            || postSignInActivationStage != nil
            || showingScanCapture
            || showingSkinAnalysis
            || pendingSkinLabsPresentation
            || showingScanResults
            || showingGlowUpTracker
            || activeGlowUpRoutine != nil
            || activePremiumPaywall != nil
            || showingMogBattle
            || showingPreferences
            || showingSleepCoach
            || showingSupplements
            || showingWakeUpSession
            || showingLearn
            || showingNotificationSettings
            || showingConnectedApps
            || showingWidgetGallery
            || showingContextualNotificationChoice
            || isProtocolTrackerPresented
            || showingCendiIntro
            || showingFitnessCendi
            || showingAppTour
            || showingPillarsExplainer
            || showingMotionStepsPrimer
            || showingDontRenewPrompt
            || showingManageSubscriptions
    }

    private var hasPremiumAccess: Bool {
        premiumAccessManager.isPremium
    }

    private var glowPlanConfigurationKey: String {
        [session.user?.id ?? "", hasPremiumAccess ? "premium" : "free", model.analysisGoals.map(\.rawValue).joined(separator: ",")]
            .joined(separator: "|")
    }

    private var activationFirstName: String? {
        model.profile.name
            .split(whereSeparator: { $0.isWhitespace })
            .first
            .map(String.init)
    }

    private func dismissContextualNotificationPopup() {
        AIscendHaptics.softImpact()
        withAnimation(.spring(response: 0.3, dampingFraction: 0.9)) {
            showingContextualNotificationChoice = false
        }
    }

    private var accessPlan: AIScendUserAccessPlan {
        let isPremium = premiumAccessManager.isPremium
        return isPremium ? .premium : .free
    }

    private enum GlowUpPresentationDismissal {
        case none
        case scanCapture
        case scanResults
    }

    /// After a face scan: switch to Routine, then ask for the user's schedule before showing the routine.
    private func runPendingPostScanRoutineHandoff() {
        Task { await glowPlanStore.loadLatestScan() }
        guard pendingPostScanRoutineHandoff else { return }
        pendingPostScanRoutineHandoff = false
        beginPostScanRoutineSetup()
    }

    /// Called once the scan screen is gone. The routine tab is already underneath,
    /// so the user lands straight on it. Only ask for a schedule if onboarding
    /// never captured one; otherwise reveal the refreshed routine immediately.
    private func beginPostScanRoutineSetup() {
        select(.routine)
        AIscendHaptics.success()

        if model.profile.lifestyle.hasRequiredSchedule {
            withAnimation(AIscendTheme.Motion.reveal) {
                showsRoutineScheduleReveal = true
            }
        } else {
            showingScheduleQuiz = true
        }
    }

    private func presentPostQuizSkinCareBuilder() {
        Task { @MainActor in
            postQuizSkinScan = session.user == nil
                ? nil
                : try? await FirestoreSkinScanRepository().fetchLatestScan()
            showingPostQuizSkinCareBuilder = true
        }
    }

    private func presentGlowUpRoutine(from result: PersistedScanRecord, dismissing dismissal: GlowUpPresentationDismissal) {
        // Generate and persist the plan from this exact scan before showing it.
        glowPlanStore.ingest(result, isFreshScan: true)
        select(.routine)

        switch dismissal {
        case .none:
            activeGlowUpRoutine = GlowupRoutinePresentation(scanResult: result)
        case .scanCapture:
            showingScanCapture = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) {
                activeGlowUpRoutine = GlowupRoutinePresentation(scanResult: result)
            }
        case .scanResults:
            showingScanResults = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) {
                activeGlowUpRoutine = GlowupRoutinePresentation(scanResult: result)
            }
        }
    }

    private func handleDeepLink(_ url: URL) {
        PendingNotificationDeepLink.markHandled(url)
        if isSkinPath, RatioBattleDeepLink.parse(url) != nil || url.host?.lowercased() == "mog-battle" {
            select(.home)
            return
        }
        if let route = RatioBattleDeepLink.parse(url) {
            showingMogBattle = false
            select(.home)
            switch route {
            case .history:
                homePath = [.previousBattles(initialBattleID: nil)]
            case .result(let id):
                homePath = [.previousBattles(initialBattleID: id)]
            }
            return
        }

        guard url.scheme?.lowercased() == "aiscend" else { return }
        let route = ([url.host].compactMap { $0 } + url.pathComponents.filter { $0 != "/" })
            .map { $0.lowercased() }
        guard !route.isEmpty else { return }

        switch route {
        case ["growth", "next-move"], ["growth", "home"]:
            select(.home)
            homePath.removeAll()
        case ["growth", "routine"], ["routine"]:
            select(.routine)
        case ["routine", "skincare", "am"]:
            select(.routine)
            pendingSkinCareSession = .morning
        case ["routine", "skincare", "pm"]:
            select(.routine)
            pendingSkinCareSession = .evening
        case ["routine", "water"]:
            openRoutineHydration()
        case ["routine", "next"]:
            // Cendi's "Next step" widget: start the guided flow at the next open step.
            select(.routine)
            PendingNextStepLaunch.request()
        case let components where components.starts(with: ["growth", "weekly-report"]):
            select(.home)
            homePath = [.growth]
        case let components where components.starts(with: ["growth", "progress"])
            || components.starts(with: ["growth", "timeline"])
            || components.starts(with: ["growth", "interventions"])
            || components.starts(with: ["growth", "recheck"]):
            select(.home)
            homePath = [.growth]
        case let components where components.starts(with: ["growth", "opportunity"]):
            select(.routine)
        case ["skin-labs", "resume"]:
            openSkinLabsFlowForResume()
        case ["scan", "resume"]:
            openFaceScanFlowForResume()
        case ["skin-labs"], ["growth", "skin-labs"]:
            select(.home)
            homePath = [.skinLabs]
        case ["scan"], ["growth", "scan"]:
            select(.scan)
        case ["mog-battle"]:
            // From the battle Live Activity or its "verdict is in" alert. The battle
            // cover is usually still up with the result; only open it if it isn't.
            if !showingMogBattle {
                showingMogBattle = true
            }
        case ["premium"]:
            // Locked widgets deep-link here; premium users just land in the app.
            guard !hasPremiumAccess else { return }
            let source = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems?.first { $0.name == "source" }?.value ?? "widget"
            presentPremiumPaywall(for: .glowUpProgress, source: source, placement: .widgetUnlock)
        case ["chat"]:
            select(.chat)
        case ["style"]:
            select(.home)
            homePath = [.style]
        case ["nutrition"], ["health"]:
            // Old calorie reminders still point at nutrition; calories now come from Apple Health.
            showingHealthConnect = true
        case ["connected-apps"]:
            showingConnectedApps = true
        case ["widgets"]:
            showingWidgetGallery = true
        case ["sleep"]:
            // Wind-down and bedtime notifications open Cendi's sleep coach.
            showingSleepCoach = true
        case ["subscription"]:
            // Renewal reminder: straight to Apple's manage sheet, or the website for web plans.
            if premiumAccessManager.isWebSubscriber {
                premiumAccessManager.openWebBilling()
            } else if hasPremiumAccess {
                showingManageSubscriptions = true
            }
        case ["supplements"]:
            // Supplement reminders open the user's own supplement log.
            showingSupplements = true
        case ["wakeup"]:
            // The wake-up alarm's Start button or its reminder notification.
            CareRoutineStore.shared.applyAuthenticatedUserID(session.user?.id)
            showingWakeUpSession = true
        case ["learn"]:
            showingLearn = true
        default:
            AnalyticsManager.logRaw(
                "deep_link_unhandled",
                parameters: ["route": route.joined(separator: "/"), "app_area": "growth_system"]
            )
        }
    }

    /// Reopens a scan flow that iOS closed mid-way (or that a notification
    /// tapped at launch points to) at the stage it had reached.
    @MainActor
    private func resumeInterruptedScanFlow() async {
        // Present over a settled home screen, not the launch overlay.
        while isSettingUpAfterLaunch {
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }
        }
        if let url = PendingNotificationDeepLink.take() {
            handleDeepLink(url)
            return
        }
        let userID = session.user?.id
        if ScanFlowResumeStore.faceStage(for: userID) != nil {
            openFaceScanFlowForResume()
        } else if ScanFlowResumeStore.skinLabsState(for: userID)?.isOnScreen == true {
            openSkinLabsFlowForResume()
        }
    }

    /// The face scan flow restores its own stage (photos, running analysis or
    /// results page) when it opens, so this only has to put it on screen.
    private func openFaceScanFlowForResume() {
        // Already open (possibly under its results): it is showing the latest state.
        guard !ScanFlowPresence.isOnScreen(.faceScan) else { return }
        // First-scan activation hosts the flow itself and restores it the same way.
        guard postSignInActivationStage == nil,
              ScanFlowResumeStore.faceStage(for: session.user?.id) != nil,
              !isPresentingBlockingModal
        else {
            select(.scan)
            return
        }
        showingScanCapture = true
    }

    /// Opens Skin Labs with the analysis on top, which picks the server job
    /// back up or shows the finished report.
    private func openSkinLabsFlowForResume() {
        guard !ScanFlowPresence.isOnScreen(.skinLabs) else { return }
        select(.home)
        homePath = [.skinLabs]
        guard ScanFlowResumeStore.skinLabsState(for: session.user?.id) != nil,
              postSignInActivationStage == nil,
              !isPresentingBlockingModal
        else { return }
        Task { @MainActor in
            // Premium status loads after launch; the free flow must not flash first.
            for _ in 0..<25 where !hasPremiumAccess {
                try? await Task.sleep(for: .milliseconds(200))
            }
            guard hasPremiumAccess, !isPresentingBlockingModal,
                  !ScanFlowPresence.isOnScreen(.skinLabs) else { return }
            showingSkinAnalysis = true
        }
    }

    @MainActor
    private func attachPendingGrowthProgress() async {
        guard let userID = session.user?.id,
              let envelope = try? await GrowthLifecycleLocalStore.shared.claimPendingOnboarding(for: userID)
        else { return }
        var action = envelope.starterAction
        action.userID = userID
        let context = envelope.contextPlan
        action.contextAnchor = GrowthContextAnchor(
            id: context.anchor?.rawValue ?? "onboarding_custom_cue",
            title: context.anchorPhrase,
            detail: context.anchorPhrase,
            source: "action_first_onboarding"
        )
        action.scheduledWindow = GrowthScheduledWindow(
            start: context.approximateTime,
            timeZoneIdentifier: TimeZone.current.identifier,
            weekdayNumbers: context.activeRoutineWeekdays,
            anchorID: action.contextAnchor?.id
        )
        let completedAt = envelope.completedAt ?? .now
        let calendar = GrowthCalendar(timeZoneIdentifier: TimeZone.current.identifier)
        let dateKey = calendar.dateKey(for: completedAt)
        let plan = DailyGrowthPlan(
            id: dateKey,
            dateKey: dateKey,
            userID: userID,
            timeZoneIdentifier: TimeZone.current.identifier,
            generatedActionIDs: [action.id],
            coreActionIDs: [action.id],
            recommendedActionIDs: [],
            optionalActionIDs: [],
            completedActionIDs: [],
            completionState: .notStarted,
            mode: .minimum,
            generatedAt: completedAt,
            generatedBy: "action_first_onboarding",
            generationVersion: "growth-v2"
        )
        do {
            try? await growthSystemService.persistGeneratedPlan(plan, actions: [action])
            let request = GrowthCompletionRequest(
                userID: userID,
                action: action,
                planID: dateKey,
                plannedOpportunityID: "onboarding|\(envelope.anonymousID)",
                timeZoneIdentifier: TimeZone.current.identifier,
                timestamp: completedAt,
                mode: .minimum,
                initiatedFromPushNotification: false,
                initiatedUnprompted: true,
                appOpenedAt: nil,
                sourceSurface: "action_first_onboarding_claim",
                outcomeMetadata: ["context_anchor_id": action.contextAnchor?.id ?? "custom"],
                xpGained: action.xpReward
            )
            let completionOutcome = try await GrowthCompletionCoordinator.shared.complete(
                request,
                service: growthSystemService
            ) { _ in
                let outcome = gamificationStore.completeRoutineItem(
                    stepID: action.id,
                    title: action.title,
                    completedCount: 1,
                    totalCount: 1,
                    streakSnapshot: dailyCheckInStore.snapshot
                )
                return outcome.xpEvents.reduce(0) { $0 + $1.awardedXP }
            }
            if let canonicalTotalXP = completionOutcome.canonicalTotalXP {
                gamificationStore.reconcileCanonicalGrowthXP(confirmedTotalXP: canonicalTotalXP)
            }
            try? await GrowthLifecycleLocalStore.shared.discardPendingOnboarding()
            contextualNotificationPrompt = context.notificationPrompt
            showingContextualNotificationChoice = true
            await growthJourneyCoordinator.reconcile(
                trigger: .completion,
                userID: userID,
                service: growthSystemService,
                notificationManager: notificationManager,
                gamificationStore: gamificationStore,
                currentActions: [action],
                now: .now,
                timeZoneIdentifier: TimeZone.current.identifier
            )
        } catch {
            // The claim is already account-scoped and the coordinator outbox is
            // durable. Reconciliation will finish cloud writes after relaunch.
            contextualNotificationPrompt = context.notificationPrompt
            showingContextualNotificationChoice = true
        }
    }

    private func refreshSubscriptionStatus() async {
        async let repositoryQuota = AIscendChatRepository().loadQuota(
            for: session.user?.email,
            userID: session.user?.id
        )
        async let authQuota = AIscendChatService().loadAuthQuotaSnapshot()

        subscriptionQuota = mergeQuota(repository: await repositoryQuota, auth: await authQuota)
        if premiumAccessManager.isPremium {
            subscriptionQuota.isPremium = true
        }
        AIScendPaywallAnalytics.updateSubscriptionStatus(isPremium: hasPremiumAccess)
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

    private var shouldShowTabBar: Bool {
        !(selectedTab == .chat && isKeyboardPresented)
            && postSignInActivationStage == nil
            && !isProtocolTrackerPresented
            && !showingCendiIntro
    }

    private func tabIndex(for tab: MainTabDestination) -> Int {
        MainTabDestination.allCases.firstIndex(of: tab) ?? 0
    }

    private func tabDistance(from source: MainTabDestination, to destination: MainTabDestination) -> Int {
        abs(tabIndex(for: destination) - tabIndex(for: source))
    }

    private func maybePresentDailyPhotoPrompt(_ trigger: DailyPhotoPromptTrigger) {
        guard !Self.shouldDisableDailyPhotoPromptsForUITests() else {
            return
        }

        guard !isPresentingBlockingModal, !isSettingUpAfterLaunch, !dailyPhotoStore.hasPhotoToday else { return }

        // Let launch, foregrounding and tab switches settle, then only show it if nothing else
        // (including sheets child screens present) is up. The slot is spent only when it shows.
        Task { @MainActor in
            await AIscendPresentationGate.waitUntilIdle(minimumDelay: 2.5)
            guard UIApplication.shared.applicationState == .active, !isPresentingBlockingModal,
                  !isSettingUpAfterLaunch, !AIscendPresentationGate.hasPresentedController,
                  dailyPhotoStore.shouldPresentPrompt(for: trigger) else { return }
            showingDailyPhotoCapture = true
        }
    }

    /// Fitness Cendi, once per account on a tab switch to Routine. A switch made while a cover
    /// is up (the post-scan hand-off, the Cendi intro) is skipped, so it never shares the scan beat.
    private func maybePresentFitnessCendi() {
        guard let userID = session.user?.id, !isPresentingBlockingModal, !isSettingUpAfterLaunch,
              FitnessGoalsStore.shouldPresent(for: userID) else { return }
        // Same settle as the daily photo prompt; this lands first, so that prompt then stands down.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            guard selectedTab == .routine, !isPresentingBlockingModal, !showingScheduleQuiz else { return }
            FitnessGoalsStore.markSeen(for: userID)
            showingFitnessCendi = true
        }
    }

    private var canShowCendiToast: Bool {
        postSignInActivationStage == nil && !isPresentingBlockingModal && !isSettingUpAfterLaunch
            && CendiChatter.isEnabled()
    }

    /// Meets Cendi once per account, in the app proper: after the guided tab tour, activation,
    /// the launch loader and any open cover, so it never stacks on another screen.
    @discardableResult
    private func maybePresentCendiIntro() -> Bool {
        let arguments = ProcessInfo.processInfo.arguments
        let isUITest = arguments.contains { $0.hasPrefix("--uitest") }
        guard !isUITest || arguments.contains("--uitest-cendi-intro") else { return false }
        guard isUITest || appTourDone, cendi.needsIntro, !showingCendiIntro, !isSettingUpAfterLaunch,
              !isPresentingBlockingModal, model.hasCompletedEntryOnboarding else { return false }
        withAnimation(.easeInOut(duration: 0.3)) { showingCendiIntro = true }
        return true
    }

    private func finishCendiIntro(focus: EntryOutcomeGoal?, firstAction: CendiIntroFirstAction?) {
        cendi.completeIntro(focus: focus)
        AnalyticsManager.logEvent("cendi_intro_finished", parameters: [
            "focus": focus?.rawValue ?? "none",
            "skipped": firstAction == nil,
            "first_action": firstAction?.rawValue ?? "none"
        ])
        // The first real action: today's routine, where every small win is tracked, or
        // the sleep schedule. Switch while the intro still covers the shell, so tab-change
        // prompts stay quiet.
        switch firstAction {
        case .routine:
            select(.routine)
        case .sleep:
            showingSleepCoach = true
        case nil:
            // No pick here: open what they chose to start with on the welcome screen, once.
            if let route = CendiWelcomeRole.takePendingRoute() { handleDeepLink(route) }
        }
        if firstAction != nil { _ = CendiWelcomeRole.takePendingRoute() }
        withAnimation(.easeInOut(duration: 0.3)) { showingCendiIntro = false }
    }

    @MainActor private static var forcedAppTourShown = false

    /// The guided tour of the tabs, once per install, first thing once every first-run scan
    /// is done and nothing else is open. Cendi's intro follows it.
    @discardableResult
    private func maybeStartAppTour() -> Bool {
        let arguments = ProcessInfo.processInfo.arguments
        let isUITest = arguments.contains { $0.hasPrefix("--uitest") }
        let forced = arguments.contains("--uitest-app-tour") && !Self.forcedAppTourShown
        guard !isUITest || forced else { return false }
        guard forced || !appTourDone, shouldShowTabBar,
              !isSettingUpAfterLaunch, !isPresentingBlockingModal else { return false }
        if forced { Self.forcedAppTourShown = true }
        AnalyticsManager.logEvent("app_tour_started", parameters: [:])
        appTourStartTab = selectedTab
        withAnimation(.easeInOut(duration: 0.3)) { showingAppTour = true }
        return true
    }

    /// Asks for Motion & Fitness once, after the whole first run (tab tour, Cendi's intro, the
    /// pillars) and with nothing open, so steps count without Apple Health. Never during onboarding.
    @discardableResult
    private func maybePresentMotionStepsPrimer() -> Bool {
        guard !ProcessInfo.processInfo.arguments.contains(where: { $0.hasPrefix("--uitest") }),
              !MotionStepsPrimerStore.wasAsked, model.hasCompletedEntryOnboarding,
              appTourDone, !cendi.needsIntro, !PillarsExplainerGate.isPending(for: session.user?.id),
              !isPresentingBlockingModal, !isSettingUpAfterLaunch,
              HealthDataManager.shared.canAskForMotionSteps else { return false }
        MotionStepsPrimerStore.markAsked()
        withAnimation(.easeInOut(duration: 0.3)) { showingMotionStepsPrimer = true }
        return true
    }

    private func finishMotionStepsPrimer(allow: Bool) {
        AnalyticsManager.logEvent("motion_steps_primer_answered", parameters: ["allow": allow])
        withAnimation(.easeInOut(duration: 0.3)) { showingMotionStepsPrimer = false }
        guard allow else { return }
        Task { await HealthDataManager.shared.requestMotionSteps() }
    }

    /// The skin path's Scan tab is the live skin-map camera, so the tour only spotlights it there.
    private func showAppTourTab(_ tab: MainTabDestination) {
        select(tab == .scan && isSkinPath ? selectedTab : tab)
    }

    private func finishAppTour(skipped: Bool) {
        appTourDone = true
        AnalyticsManager.logEvent("app_tour_finished", parameters: ["skipped": skipped])
        select(appTourStartTab)
        withAnimation(.easeInOut(duration: 0.3)) { showingAppTour = false }
    }

    @discardableResult
    private func beginPostSignInActivationIfNeeded() -> Bool {
        guard let userID = session.user?.id, !userID.isEmpty,
              model.hasCompletedEntryOnboarding,
              PostSignInActivationProgressStore.requiresActivation(for: userID)
        else {
            return false
        }

        if postSignInActivationStage == nil {
            postSignInActivationStage = PostSignInActivationProgressStore.stage(for: userID)
        }

        return true
    }

    private func advancePostSignInActivation(to stage: PostSignInActivationStage) {
        guard let userID = session.user?.id, !userID.isEmpty else { return }
        if stage == .firstFaceScan, EntryOnboardingVariant.current == .streamlined {
            FirstScanPhotoHandoff.seedIfNeeded(userID: userID)
        }
        PostSignInActivationProgressStore.advance(to: stage, for: userID)

        withAnimation(.easeInOut(duration: 0.24)) {
            postSignInActivationStage = stage
        }
    }

    /// Free: Pro upsell, then the five pillars. Pro: straight to the five pillars. Both then scan.
    private func advanceToPremiumUpsellOrScan() {
        advancePostSignInActivation(to: hasPremiumAccess ? .pillarsIntro : .premiumUpsell)
    }

    /// The streamlined journey runs one tour: its last slide already leads into
    /// Pro, so the separate gold Pro tour is skipped.
    private func advanceAfterFeatureTour() {
        if EntryOnboardingVariant.current == .streamlined {
            advanceToPremiumUpsellOrScan()
        } else {
            advancePostSignInActivation(to: .premiumTour)
        }
    }

    /// Routes every exit from the first scan through the final upsell for free
    /// users, then runs the chosen destination once activation completes.
    /// Skin Labs opens as its own cover, so wait for the scan cover to finish closing.
    private func presentSkinLabsScanAfterCoverCloses() {
        // The scan screens (and their nested results cover) can take longer than
        // a fixed delay to close; presenting early is silently dropped by UIKit.
        pendingSkinLabsPresentation = true
        Task { @MainActor in
            await AIscendPresentationGate.waitUntilIdle()
            showingSkinAnalysis = true
            pendingSkinLabsPresentation = false
        }
    }

    private func finishFirstScan(then destination: (() -> Void)?) {
        PillarsExplainerGate.markPending(for: session.user?.id)
        guard !hasPremiumAccess else {
            completePostSignInActivation()
            destination?()
            return
        }
        pendingActivationDestination = destination
        advancePostSignInActivation(to: .finalUpsell)
    }

    private func completeActivationAfterFinalUpsell() {
        guard postSignInActivationStage == .finalUpsell else { return }
        let destination = pendingActivationDestination
        pendingActivationDestination = nil
        completePostSignInActivation()
        destination?()
    }

    private func completePostSignInActivation() {
        guard let userID = session.user?.id, !userID.isEmpty else { return }
        PostSignInActivationProgressStore.complete(for: userID)
        model.completeOnboarding()
        withAnimation(.easeOut(duration: 0.20)) {
            postSignInActivationStage = nil
        }
    }

    /// Shows the streak screen once per day, right after the first completed action locks the streak.
    private func maybePresentStreakCelebrationIfNeeded(now: Date = .now) {
        guard !Self.shouldDisableDailyStreakPromptsForUITests() else {
            return
        }

        guard dailyCheckInStore.snapshot.checkedInToday else {
            return
        }

        guard !isPresentingBlockingModal else {
            return
        }

        let todayKey = DailyCheckInStore.ymd(for: now)
        guard lastStreakCelebrationDay != todayKey else {
            return
        }

        lastStreakCelebrationDay = todayKey
        showingStreaks = true
    }

    private func select(_ tab: MainTabDestination) {
        guard tab != selectedTab else {
            return
        }

        if selectedTab == .home && tab != .home {
            homePath.removeAll()
        }

        AIscendHaptics.selection()

        let shouldQuickFade = tabDistance(from: selectedTab, to: tab) > 2
        usesQuickFadeSelection = shouldQuickFade

        // Performance: keep the tab-bar highlight animated while the large tab content swaps without inherited animation.
        selectedTab = tab
    }

    private func openHomeProfile() {
        guard homePath.last != .profile else {
            return
        }

        homePath.append(.profile)
    }

    /// Opens the planner for everyone: it shows the starter, a real preview or the full plan
    /// depending on scan and access, so no paywall is needed just to see it.
    private func openSavedGlowUpRoutine() {
        if hasPremiumAccess {
            markPremiumPillarExplored(.glowUpRoutine)
        }
        activeGlowUpRoutine = .saved
    }

    /// A lesson's "Try this" or offer preview: close Learn, then open the place it names.
    private func openFromLearn(_ link: LearnLink) {
        showingLearn = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            switch link {
            case .sleep: showingSleepCoach = true
            case .glowPlan: openSavedGlowUpRoutine()
            case .routine: select(.routine)
            }
        }
    }

    /// Routes a Home premium checklist row to the feature it teaches.
    private func openPremiumPillar(_ pillar: PremiumPillar) {
        AIScendPaywallAnalytics.track("premium_checklist_opened_item", params: ["pillar": pillar.rawValue])
        switch pillar {
        case .scanReport:
            showingScanCapture = true
        case .skinLabs:
            homePath.append(.skinLabs)
        case .glowUpRoutine:
            openSavedGlowUpRoutine()
        case .progressTracking:
            showingDailyPhotoCapture = true
        case .aiCoach:
            select(.chat)
        case .battlesAndRatings:
            showingMogBattle = true
        case .styleAndVoice:
            homePath.append(.style)
        case .protocols:
            select(.more)
            isProtocolTrackerPresented = true
        }
    }

    private func markPremiumPillarExplored(_ pillar: PremiumPillar) {
        guard hasPremiumAccess else { return }
        PremiumWelcomeStore.shared.markCompleted(pillar)
    }

    private func requirePremium(
        _ feature: AIScendPremiumFeature,
        source: String,
        action: @escaping () -> Void
    ) {
        guard accessPlan.canOpen(feature) else {
            AIscendHaptics.warning()
            pendingPremiumAction = action
            presentPremiumPaywall(for: feature, source: source)
            return
        }

        pendingPremiumAction = nil
        action()
    }

    /// Pulls fresh Apple Health data (which republishes itself) and the scan snapshot.
    private func refreshHealthAndScanWidgets() {
        publishScanWidget()
        Task { await HealthDataManager.shared.refresh() }
    }

    private func publishScanWidget() {
        ScanWidgetPublisher.routineCompletionRate = Double(dailyCheckInStore.routineCompletionCount(days: 14)) / 14
        Task { await ScanWidgetPublisher.publishFromCache() }
    }

    private func presentPremiumPaywall(
        for feature: AIScendPremiumFeature,
        source: String,
        placement: PaywallPlacement? = nil,
        isDismissable: Bool = true
    ) {
        _ = isDismissable
        print("Unlock Premium tapped")
        // Every paywall on the skin path sells the skin product, never scores or battles.
        let feature = isSkinPath ? .personalisedSkinRoutine : feature

        activePremiumPaywall = PaywallRouter.shared.makePresentation(
            feature: feature,
            placement: placement,
            source: source,
            valueContext: PremiumValueContextFactory.contextual(
                feature: feature,
                goalTitles: model.analysisGoals.map(\.shortTitle)
            )
        )
        AIscendHaptics.softImpact()
    }

    private func openHydrationChat(_ prompt: String) {
        pendingChatPrompt = prompt
        if selectedTab != .chat {
            select(.chat)
        }
    }

    private func openRoutineHydration() {
        routineHydrationNavigationRequest += 1
        if selectedTab != .routine {
            select(.routine)
        }
    }

    private func currentNotificationContext(
        daysSinceLastScan: Int? = nil,
        latestOverallScore: Int? = nil,
        bestOverallScore: Int? = nil
    ) -> AIScendNotificationContext {
        let totalRoutineCount = max(model.totalRoutineCount, 1)
        let hasCompletedRoutine = model.completedRoutineCount >= totalRoutineCount
        let hasLoggedWater = hydrationStore.todayHydrationSummary.waterOnlyMl > 0
        let latestRoutineActivity = routineIntelligenceStore.completionRecords
            .compactMap(\.completedAt)
            .max()
        let inactiveDayCount = latestRoutineActivity.map {
            max(Calendar.current.dateComponents(
                [.day],
                from: Calendar.current.startOfDay(for: $0),
                to: Calendar.current.startOfDay(for: .now)
            ).day ?? 0, 0)
        } ?? 0

        return AIScendNotificationContext(
            currentStreak: dailyCheckInStore.snapshot.currentStreak,
            hasCompletedTodayRoutine: hasCompletedRoutine,
            hasLoggedWaterToday: hasLoggedWater,
            hasTakenDailyPhoto: dailyPhotoStore.hasPhotoToday,
            daysSinceLastScan: daysSinceLastScan,
            bestOverallScore: bestOverallScore,
            latestOverallScore: latestOverallScore,
            routineCompletionRate: model.progress,
            userGoal: model.profile.focusTrack.title,
            missedYesterday: inactiveDayCount >= 2,
            inactiveDayCount: inactiveDayCount,
            oftenCompletesAtNight: true
        )
    }

    private func rescheduleNotificationsForCurrentContext() async {
        await notificationManager.rescheduleSmartNotifications(context: currentNotificationContext())
        await syncSleepSchedule()
        await syncRenewalReminder()
    }

    private var isAppleSubscriber: Bool {
        hasPremiumAccess && !premiumAccessManager.isWebSubscriber
    }

    private func syncRenewalReminder() async {
        await notificationManager.syncRenewalReminder(isAppleSubscriber: isAppleSubscriber)
    }

    /// The one "Don't renew?" prompt for buyers who skipped the paywall's welcome tour
    /// (onboarding, scan unlock). Waits until nothing else is on screen.
    @discardableResult
    private func maybePresentDontRenewPrompt() -> Bool {
        guard DontRenewPrompt.isPending, isAppleSubscriber,
              !isPresentingBlockingModal, !isSettingUpAfterLaunch else { return false }
        showingDontRenewPrompt = true
        return true
    }

    /// Publishes tonight's bedtime to widgets and re-applies the sleep coach's own
    /// reminders, which a pause cancels and smart rescheduling leaves alone.
    private func syncSleepSchedule() async {
        let store = SleepLogStore(userID: session.user?.id)
        if let coach = store.coach {
            WidgetBridge.shared.updateBedtime(
                bedMinutesByWeekday: (1...7).map { coach.bedMinutes(eveningOf: $0, goalMinutes: store.goalMinutes) },
                windDownMinutes: coach.windDownMinutes
            )
        } else if let bed = model.profile.lifestyle.bedMinutes {
            WidgetBridge.shared.updateBedtime(bedMinutesByWeekday: Array(repeating: bed, count: 7), windDownMinutes: 30)
        } else {
            WidgetBridge.shared.updateBedtime(bedMinutesByWeekday: nil, windDownMinutes: 0)
        }
        guard !notificationManager.cendiSettings.isPaused(at: .now) else { return }
        _ = await SleepReminderScheduler.apply(
            preferences: store.coach,
            goalMinutes: store.goalMinutes,
            appNotificationsEnabled: notificationManager.preferences.notificationsEnabled,
            loggedMornings: Set(store.entries.map(\.wakeDayKey))
        )
        // Pausing all reminders clears supplement ones too; resuming brings them back here.
        _ = await SupplementReminderScheduler.apply(
            supplementStore.supplements,
            appNotificationsEnabled: notificationManager.preferences.notificationsEnabled
        )
    }

    private func handleRoutineNotificationChange() async {
        let context = currentNotificationContext()
        // Never interrupt a guided routine step with the system prompt; closing the
        // guided flow posts another change, so the request happens then instead.
        if !TodayGuidedPresence.isActive {
            await notificationManager.requestPermissionAfterMeaningfulActionIfNeeded(context: context)
        }

        if context.hasCompletedTodayRoutine {
            notificationManager.cancelSameDayRoutineAndStreakNotifications()
        }

        await notificationManager.rescheduleSmartNotifications(context: context)
    }

    private func handleHydrationNotificationChange() async {
        let summary = hydrationStore.todayHydrationSummary
        model.syncHydrationHabits(
            waterGoalMet: summary.hasReachedGoal,
            electrolytesBalanced: summary.electrolyteBalanceStatus == .balanced
        )
        let context = currentNotificationContext()
        await notificationManager.requestPermissionAfterMeaningfulActionIfNeeded(context: context)
        notificationManager.cancelHydrationReminder()
        await notificationManager.rescheduleSmartNotifications(context: context)
    }

    private func handleDailyPhotoNotificationChange() async {
        let context = currentNotificationContext()
        await notificationManager.requestPermissionAfterMeaningfulActionIfNeeded(context: context)
        notificationManager.cancelDailyPhotoReminder()
        await notificationManager.rescheduleSmartNotifications(context: context)
    }

    private func handleScanNotificationChange() async {
        let context = currentNotificationContext(daysSinceLastScan: 0)
        await notificationManager.requestPermissionAfterMeaningfulActionIfNeeded(context: context)
        await notificationManager.scheduleScanProgressReminder(context: context)
    }
}

private extension MainTabContainer {
    /// DEBUG: `--uitest-scan-results-page=N` opens the scan results flow on fixture data at page N.
    static var debugResultsPreviewPage: Int? {
        #if DEBUG
        ProcessInfo.processInfo.arguments
            .first { $0.hasPrefix("--uitest-scan-results-page=") }
            .flatMap { Int($0.dropFirst("--uitest-scan-results-page=".count)) }
        #else
        nil
        #endif
    }

    static func resolveInitialSelectedTab(
        arguments: [String] = ProcessInfo.processInfo.arguments
    ) -> MainTabDestination {
        guard let configuredTab = arguments.first(where: { $0.hasPrefix("--uitest-start-tab=") }) else {
            return .home
        }

        let rawValue = String(configuredTab.dropFirst("--uitest-start-tab=".count))
        return MainTabDestination(rawValue: rawValue) ?? .home
    }

    static func shouldDisableDailyPhotoPromptsForUITests(
        arguments: [String] = ProcessInfo.processInfo.arguments
    ) -> Bool {
        arguments.contains("--uitest-disable-daily-photo-prompts")
    }

    static func shouldDisableDailyStreakPromptsForUITests(
        arguments: [String] = ProcessInfo.processInfo.arguments
    ) -> Bool {
        arguments.contains("--uitest-disable-daily-streak-prompts")
    }

    static func resolvePaywallUITestPlacement(
        arguments: [String] = ProcessInfo.processInfo.arguments
    ) -> PaywallPlacement? {
        guard let configuredPlacement = arguments.first(where: { $0.hasPrefix("--uitest-paywall=") }) else {
            return nil
        }

        let rawValue = String(configuredPlacement.dropFirst("--uitest-paywall=".count))
        return PaywallPlacement(rawValue: rawValue)
    }

    enum HomeDestination: Hashable {
        case profile
        case growth
        case progress
        case referrals
        case skinLabs
        case lookalike
        case style
        case voiceMaxxing
        case previousBattles(initialBattleID: String?)
    }
}

private struct PostSignInWelcomeView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let isPremium: Bool
    let onPremium: () -> Void
    let onContinue: () -> Void

    @State private var appeared = false
    @State private var scanLineMoves = false
    @State private var markBreathes = false
    @State private var currentPage = 0
    @State private var visualProgress = 0.0

    private let pages = PostSignInWelcomePage.pages

    private var activePage: PostSignInWelcomePage {
        pages[min(currentPage, pages.count - 1)]
    }

    private var isLastPage: Bool {
        currentPage >= pages.count - 1
    }

    var body: some View {
        GeometryReader { geometry in
            let isCompact = geometry.size.height < 760

            ZStack {
                AIscendBackdrop()

                LinearGradient(
                    colors: [
                        AIscendTheme.Colors.accentGlow.opacity(0.16),
                        .clear,
                        AIscendTheme.Colors.accentPrimary.opacity(0.10)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .ignoresSafeArea()

                VStack(spacing: 0) {
                    Spacer(minLength: isCompact ? 20 : 40)

                    welcomeVisual
                        .frame(height: isCompact ? 232 : 284)
                        .padding(.bottom, isCompact ? 18 : 28)

                    VStack(spacing: 10) {
                        Text(activePage.eyebrow.uppercased())
                            .font(.system(size: 12, weight: .black, design: .rounded))
                            .tracking(1.8)
                            .foregroundStyle(AIscendTheme.Colors.accentGlow.opacity(0.86))

                        Text(activePage.title)
                            .font(.system(size: isCompact ? 32 : 38, weight: .heavy, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                            .minimumScaleFactor(0.78)

                        Text(activePage.subtitle)
                            .font(.system(size: isCompact ? 16 : 18, weight: .semibold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textSecondary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .id(currentPage)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
                    .padding(.horizontal, 24)

                    welcomeProgress
                        .padding(.horizontal, 56)
                        .padding(.top, isCompact ? 18 : 24)

                    Spacer(minLength: isCompact ? 18 : 30)

                    actionButtons
                        .padding(.horizontal, 24)
                        .padding(.bottom, max(geometry.safeAreaInsets.bottom, 18))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                .opacity(appeared ? 1 : 0)
                .offset(y: appeared ? 0 : 18)
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            startMotion()
        }
        .onChange(of: currentPage) { _, _ in
            animateActiveVisual()
        }
    }

    @ViewBuilder
    private var welcomeVisual: some View {
        VStack(spacing: 22) {
            AIscendBrandMark(size: 64, showsWordmark: false)
                .scaleEffect(markBreathes ? 1.04 : 0.98)
                .shadow(color: AIscendTheme.Colors.accentGlow.opacity(markBreathes ? 0.38 : 0.18), radius: 28, y: 12)

            switch activePage.visual {
            case .welcome:
                PostSignInFaceStage(scanLineMoves: scanLineMoves)
                    .frame(width: 196, height: 196)
            case .projection:
                PostSignInProjectionStage(progress: visualProgress)
                    .frame(maxWidth: 350)
                    .frame(height: 196)
            case .impact:
                PostSignInImpactStage(progress: visualProgress)
                    .frame(maxWidth: 350)
                    .frame(height: 196)
            case .toolkit:
                PostSignInToolkitStage(progress: visualProgress)
                    .frame(maxWidth: 350)
                    .frame(height: 196)
            case .premium:
                PostSignInPremiumStage(isPremium: isPremium, progress: visualProgress)
                    .frame(maxWidth: 350)
                    .frame(height: 196)
            }
        }
        .id("visual-\(currentPage)")
        .transition(.scale(scale: 0.96).combined(with: .opacity))
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, alignment: .center)
    }

    private var welcomeProgress: some View {
        HStack(spacing: 8) {
            ForEach(pages.indices, id: \.self) { index in
                Capsule(style: .continuous)
                    .fill(index <= currentPage ? AIscendTheme.Colors.accentGlow : Color.white.opacity(0.14))
                    .frame(maxWidth: .infinity)
                    .frame(height: 6)
            }
        }
        .accessibilityLabel("Intro page \(currentPage + 1) of \(pages.count)")
    }

    @ViewBuilder
    private var actionButtons: some View {
        if isLastPage && !isPremium {
            VStack(spacing: 10) {
                welcomeButton(title: "Unlock AIscend Premium", symbol: "crown.fill", action: onPremium)

                Button {
                    AIscendHaptics.softImpact()
                    onContinue()
                } label: {
                    Text("Continue with free scan")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 42)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Skips Premium and opens the first scan")
            }
        } else {
            welcomeButton(
                title: isLastPage ? "Start My First Scan" : "Continue",
                symbol: isLastPage ? "viewfinder" : "arrow.right",
                action: advance
            )
        }
    }

    private func welcomeButton(title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button {
            AIscendHaptics.mediumImpact()
            action()
        } label: {
            HStack(spacing: 12) {
                Text(title)
                    .font(.system(size: 18, weight: .heavy, design: .rounded))

                Image(systemName: symbol)
                    .font(.system(size: 16, weight: .black))
            }
            .foregroundStyle(.black)
            .frame(maxWidth: .infinity)
            .frame(height: 60)
            .background(Capsule(style: .continuous).fill(AIscendTheme.Colors.accentGlow))
            .overlay(Capsule(style: .continuous).stroke(Color.white.opacity(0.34), lineWidth: 1))
            .shadow(color: AIscendTheme.Colors.accentGlow.opacity(0.30), radius: 22, y: 10)
        }
        .buttonStyle(.plain)
    }

    private func advance() {
        if isLastPage {
            onContinue()
            return
        }

        withAnimation(.spring(response: 0.46, dampingFraction: 0.86)) {
            currentPage += 1
        }
    }

    private func startMotion() {
        if reduceMotion {
            appeared = true
            markBreathes = true
            scanLineMoves = true
            visualProgress = 1
            return
        }

        withAnimation(.spring(response: 0.58, dampingFraction: 0.86)) {
            appeared = true
        }
        withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) {
            markBreathes = true
        }
        withAnimation(.easeInOut(duration: 1.35).repeatForever(autoreverses: true)) {
            scanLineMoves = true
        }
        animateActiveVisual()
    }

    private func animateActiveVisual() {
        guard !reduceMotion else {
            visualProgress = 1
            return
        }

        visualProgress = 0
        withAnimation(.easeOut(duration: 0.9).delay(0.12)) {
            visualProgress = 1
        }
    }
}

private struct PostSignInFaceStage: View {
    let scanLineMoves: Bool

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 44, style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle.opacity(0.78), lineWidth: 1)
                .background(
                    RoundedRectangle(cornerRadius: 44, style: .continuous)
                        .fill(Color.white.opacity(0.045))
                )

            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(AIscendTheme.Colors.accentGlow.opacity(0.76), lineWidth: 3)
                .frame(width: 124, height: 158)
                .shadow(color: AIscendTheme.Colors.accentGlow.opacity(0.32), radius: 22)

            Image(systemName: "faceid")
                .font(.system(size: 74, weight: .semibold))
                .foregroundStyle(.white.opacity(0.94))

            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            .clear,
                            AIscendTheme.Colors.accentGlow.opacity(0.86),
                            .clear
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .frame(width: 154, height: 4)
                .offset(y: scanLineMoves ? 72 : -72)
        }
    }
}

private struct PostSignInProjectionStage: View {
    let progress: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("YOUR MOMENTUM")
                        .font(.system(size: 10, weight: .black, design: .rounded))
                        .tracking(1.4)
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                    Text("Baseline → best self")
                        .font(.system(size: 17, weight: .heavy, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                }

                Spacer()

                Text("+\(Int(22 * progress))")
                    .font(.system(size: 23, weight: .black, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    .contentTransition(.numericText())
            }

            GeometryReader { proxy in
                ZStack(alignment: .bottomLeading) {
                    VStack(spacing: 0) {
                        ForEach(0..<4, id: \.self) { _ in
                            Divider().overlay(Color.white.opacity(0.08))
                            Spacer()
                        }
                    }

                    PostSignInProjectionLine()
                        .trim(from: 0, to: progress)
                        .stroke(
                            LinearGradient(
                                colors: [AIscendTheme.Colors.accentPrimary, AIscendTheme.Colors.accentGlow],
                                startPoint: .leading,
                                endPoint: .trailing
                            ),
                            style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round)
                        )
                        .shadow(color: AIscendTheme.Colors.accentGlow.opacity(0.42), radius: 8)

                    Circle()
                        .fill(AIscendTheme.Colors.accentGlow)
                        .frame(width: 10, height: 10)
                        .shadow(color: AIscendTheme.Colors.accentGlow, radius: 8)
                        .position(x: proxy.size.width * 0.94, y: proxy.size.height * 0.14)
                        .opacity(progress > 0.9 ? 1 : 0)
                }
            }

            HStack {
                Text("TODAY")
                Spacer()
                Text("12 WEEKS")
            }
            .font(.system(size: 9, weight: .black, design: .rounded))
            .tracking(1)
            .foregroundStyle(AIscendTheme.Colors.textMuted)
        }
        .padding(18)
        .background(PostSignInCardBackground())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Example progress projection rising over twelve weeks")
    }
}

private struct PostSignInProjectionLine: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let points = [
            CGPoint(x: rect.width * 0.02, y: rect.height * 0.84),
            CGPoint(x: rect.width * 0.18, y: rect.height * 0.76),
            CGPoint(x: rect.width * 0.34, y: rect.height * 0.66),
            CGPoint(x: rect.width * 0.50, y: rect.height * 0.57),
            CGPoint(x: rect.width * 0.65, y: rect.height * 0.39),
            CGPoint(x: rect.width * 0.79, y: rect.height * 0.30),
            CGPoint(x: rect.width * 0.94, y: rect.height * 0.14)
        ]
        guard let first = points.first else { return path }
        path.move(to: first)
        points.dropFirst().forEach { path.addLine(to: $0) }
        return path
    }
}

private struct PostSignInImpactStage: View {
    let progress: Double

    private let metrics: [(String, String, Double)] = [
        ("Dating profile", "heart.fill", 0.86),
        ("First impression", "eye.fill", 0.74),
        ("Career presence", "briefcase.fill", 0.62)
    ]

    var body: some View {
        VStack(spacing: 12) {
            ForEach(Array(metrics.enumerated()), id: \.offset) { index, metric in
                HStack(spacing: 10) {
                    Image(systemName: metric.1)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(AIscendTheme.Colors.accentGlow.opacity(0.12)))

                    VStack(alignment: .leading, spacing: 6) {
                        Text(metric.0)
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)

                        GeometryReader { geometry in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.white.opacity(0.08))
                                Capsule()
                                    .fill(
                                        LinearGradient(
                                            colors: [AIscendTheme.Colors.accentPrimary, AIscendTheme.Colors.accentGlow],
                                            startPoint: .leading,
                                            endPoint: .trailing
                                        )
                                    )
                                    .frame(width: geometry.size.width * metric.2 * progress)
                            }
                        }
                        .frame(height: 7)
                    }
                }
                .opacity(progress == 0 ? 0.38 : 1)
                .offset(x: progress == 0 ? 12 : 0)
                .animation(.easeOut(duration: 0.55).delay(Double(index) * 0.10), value: progress)
            }

            Text("Presentation is one input—not a guarantee of salary, matches, or how others respond.")
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(18)
        .background(PostSignInCardBackground())
        .accessibilityElement(children: .combine)
    }
}

private struct PostSignInPremiumStage: View {
    let isPremium: Bool
    let progress: Double

    private let features = [
        ("Full scan analysis", "viewfinder"),
        ("Personalized action plan", "list.bullet.clipboard.fill"),
        ("Progress forecasts", "chart.line.uptrend.xyaxis")
    ]

    var body: some View {
        HStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(AIscendTheme.Colors.accentGlow.opacity(0.12))
                    .frame(width: 84, height: 84)
                    .scaleEffect(0.82 + (0.18 * progress))
                Circle()
                    .stroke(AIscendTheme.Colors.accentGlow.opacity(0.42), lineWidth: 1)
                    .frame(width: 66, height: 66)
                Image(systemName: isPremium ? "checkmark.seal.fill" : "crown.fill")
                    .font(.system(size: 31, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
            }

            VStack(alignment: .leading, spacing: 10) {
                Text(isPremium ? "PREMIUM ACTIVE" : "UNLOCK THE FULL LOOP")
                    .font(.system(size: 10, weight: .black, design: .rounded))
                    .tracking(1.2)
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)

                ForEach(Array(features.enumerated()), id: \.offset) { _, feature in
                    HStack(spacing: 8) {
                        Image(systemName: feature.1)
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(AIscendTheme.Colors.accentGlow)
                            .frame(width: 18)
                        Text(feature.0)
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    }
                }
            }

            Spacer(minLength: 0)
        }
        .padding(20)
        .background(PostSignInCardBackground())
        .accessibilityElement(children: .combine)
    }
}

private struct PostSignInToolkitStage: View {
    let progress: Double

    private let features = [
        ("Skin Labs", "Cosmetic skin signals—not a diagnosis", "sparkles", Color(red: 0.38, green: 0.88, blue: 0.78)),
        ("Routine & timers", "Daily actions, mewing, and skincare timers", "timer", Color(red: 1.00, green: 0.72, blue: 0.35)),
        ("Protocol Tracker", "Log peptides, supplements, and wellbeing", "waveform.path.ecg.rectangle.fill", AIscendTheme.Colors.accentGlow)
    ]

    var body: some View {
        VStack(spacing: 9) {
            ForEach(Array(features.enumerated()), id: \.offset) { index, feature in
                HStack(spacing: 12) {
                    Image(systemName: feature.2)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(feature.3)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(feature.3.opacity(0.13)))

                    VStack(alignment: .leading, spacing: 3) {
                        Text(feature.0)
                            .font(.system(size: 14, weight: .heavy, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        Text(feature.1)
                            .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textMuted)
                            .lineLimit(1)
                            .minimumScaleFactor(0.82)
                    }

                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 13)
                .frame(maxWidth: .infinity, minHeight: 47, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.045)))
                .opacity(progress == 0 ? 0 : 1)
                .offset(y: progress == 0 ? 10 : 0)
                .animation(.easeOut(duration: 0.48).delay(Double(index) * 0.09), value: progress)
            }

            Text("Tracking is educational only—AIscend never prescribes compounds.")
                .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
                .multilineTextAlignment(.center)
        }
        .padding(15)
        .background(PostSignInCardBackground())
        .accessibilityElement(children: .combine)
    }
}

private struct PostSignInCardBackground: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 28, style: .continuous)
            .fill(Color.white.opacity(0.055))
            .overlay(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .stroke(
                        LinearGradient(
                            colors: [Color.white.opacity(0.18), AIscendTheme.Colors.accentGlow.opacity(0.22)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
            )
    }
}

private struct AIscendCenteredDecisionPopup: View {
    let eyebrow: String
    let symbol: String
    let title: String
    let message: String
    let primaryTitle: String
    let primarySymbol: String
    let secondaryTitle: String?
    let secondarySymbol: String?
    let cancelTitle: String
    let onPrimary: () -> Void
    let onSecondary: () -> Void
    let onCancel: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.66)
                .ignoresSafeArea()
                .accessibilityHidden(true)

            VStack(spacing: AIscendTheme.Spacing.mediumLarge) {
                Image(systemName: symbol)
                    .font(.system(size: 28, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    .frame(width: 62, height: 62)
                    .background(
                        Circle()
                            .fill(AIscendTheme.Colors.accentPrimary.opacity(0.20))
                    )
                    .overlay(
                        Circle()
                            .stroke(AIscendTheme.Colors.accentGlow.opacity(0.25), lineWidth: 1)
                    )

                VStack(spacing: AIscendTheme.Spacing.small) {
                    Text(eyebrow)
                        .font(.system(size: 11, weight: .black, design: .rounded))
                        .tracking(1.5)
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)

                    Text(title)
                        .font(.system(size: 27, weight: .heavy, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(message)
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }

                VStack(spacing: AIscendTheme.Spacing.small) {
                    Button(action: onPrimary) {
                        Label(primaryTitle, systemImage: primarySymbol)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(AIscendButtonStyle(variant: .primary))

                    if let secondaryTitle, let secondarySymbol {
                        Button(action: onSecondary) {
                            Label(secondaryTitle, systemImage: secondarySymbol)
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(AIscendButtonStyle(variant: .secondary))
                    }

                    Button(cancelTitle, action: onCancel)
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }
            }
            .padding(.horizontal, AIscendTheme.Spacing.large)
            .padding(.vertical, AIscendTheme.Spacing.xLarge)
            .frame(maxWidth: 410)
            .background(
                RoundedRectangle(cornerRadius: 32, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                AIscendTheme.Colors.elevatedSurface,
                                AIscendTheme.Colors.secondaryBackground
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 32, style: .continuous)
                            .stroke(
                                LinearGradient(
                                    colors: [
                                        Color.white.opacity(0.22),
                                        AIscendTheme.Colors.accentGlow.opacity(0.28),
                                        Color.white.opacity(0.08)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 1
                            )
                    )
            )
            .shadow(color: AIscendTheme.Shadow.modal, radius: 38, x: 0, y: 24)
            .padding(.horizontal, AIscendTheme.Spacing.mediumLarge)
            .padding(.vertical, AIscendTheme.Spacing.xxLarge)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("aiscend-centered-decision-popup")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        .ignoresSafeArea()
    }
}

private enum PostSignInWelcomeVisual {
    case welcome
    case projection
    case impact
    case toolkit
    case premium
}

private struct PostSignInWelcomePage {
    let eyebrow: String
    let title: String
    let subtitle: String
    let visual: PostSignInWelcomeVisual

    static let pages = [
        PostSignInWelcomePage(
            eyebrow: "You’re in",
            title: "Welcome to AIscend",
            subtitle: "Your journey begins today. One scan turns where you are now into a clear path forward.",
            visual: .welcome
        ),
        PostSignInWelcomePage(
            eyebrow: "Your potential",
            title: "See where you can go",
            subtitle: "AIscend maps your baseline, builds a focused routine, and tracks the signals that move over time.",
            visual: .projection
        ),
        PostSignInWelcomePage(
            eyebrow: "Real-world signal",
            title: "First impressions compound",
            subtitle: "Stronger presentation can influence dating, social, and professional perception. You control the inputs.",
            visual: .impact
        ),
        PostSignInWelcomePage(
            eyebrow: "Your toolkit",
            title: "Know what each tool does",
            subtitle: "Explore cosmetic skin signals, guided routines, and educational protocol tracking—with the limits made clear.",
            visual: .toolkit
        ),
        PostSignInWelcomePage(
            eyebrow: "AIscend Premium",
            title: "Make every scan count",
            subtitle: "Go beyond a preview with deeper analysis, a personal plan, and progress you can actually follow.",
            visual: .premium
        )
    ]
}

#Preview {
    MainTabContainer(model: AppModel(), session: AuthSessionStore())
}

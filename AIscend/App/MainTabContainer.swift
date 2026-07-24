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
            "plus"
        case .chat:
            "message.fill"
        case .more:
            "ellipsis.circle.fill"
        }
    }
}

struct MainTabContainer: View {
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("aiscend.dailyCheckIn.lastRoutineStreakPromptDay")
    private var lastRoutineStreakPromptDay = ""
    @AppStorage("aiscend.onboarding.didAutoOpenInitialScanUserID")
    private var didAutoOpenInitialScanUserID = ""

    @Bindable var model: AppModel
    @Bindable var session: AuthSessionStore

    @State private var selectedTab: MainTabDestination = Self.resolveInitialSelectedTab()
    @State private var homePath: [HomeDestination] = []
    @State private var showingDailyPhotoCapture = false
    @State private var showingDailyPhotoArchive = false
    @State private var showingDailyCheckIn = false
    @State private var showingStreaks = false
    @State private var showingInitialWelcome = false
    @State private var showingScanCapture = false
    @State private var showingScanResults = false
    @State private var showingGlowUpTracker = false
    @State private var activeGlowUpRoutine: GlowupRoutinePresentation?
    @State private var activePremiumPaywall: AIScendPremiumPaywallPresentation?
    @State private var showingMogBattle = false
    @State private var showingNutrition = false
    @State private var isProtocolTrackerPresented = false
    @State private var routineHydrationNavigationRequest = 0
    @State private var pendingChatPrompt: String?
    @State private var isKeyboardPresented = false
    @State private var usesQuickFadeSelection = false
    @State private var subscriptionQuota: AIscendChatQuota = .unknown
    @State private var didPresentAppOpenPaywallThisSession = false
    @State private var ratioBattleUITestConfiguration = RatioBattleUITestConfiguration.current()
    @StateObject private var premiumAccessManager = PremiumAccessManager.shared
    @StateObject private var badgeManager = BadgeManager()
    @StateObject private var gamificationStore = GamificationStore()
    @StateObject private var dailyCheckInStore = DailyCheckInStore()
    @StateObject private var dailyPhotoStore = DailyPhotoStore()
    @StateObject private var hydrationStore = HydrationTrackingStore()
    @StateObject private var electrolyteStore = ElectrolyteTrackingStore()
    @StateObject private var nutritionStore = NutritionStore()
    @StateObject private var routineIntelligenceStore = RoutineIntelligenceStore()
    @StateObject private var notificationManager = NotificationManager()
    @StateObject private var challengeManager = ChallengeManager()
    @Namespace private var tabNamespace

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                selectedTabContent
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
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color.clear)
        .animation(.easeOut(duration: 0.22), value: shouldShowTabBar)
        .task(id: session.user?.id) {
            dailyPhotoStore.applyAuthenticatedUserID(session.user?.id)
            hydrationStore.applyAuthenticatedUserID(session.user?.id)
            electrolyteStore.applyAuthenticatedUserID(session.user?.id)
            nutritionStore.applyAuthenticatedUserID(session.user?.id)
            routineIntelligenceStore.applyAuthenticatedUserID(session.user?.id)
            dailyCheckInStore.applyAuthenticatedUserID(session.user?.id)
            gamificationStore.applyAuthenticatedUserID(session.user?.id)
            model.refreshForCurrentDate()
            dailyCheckInStore.refreshForCurrentDate()
            gamificationStore.refreshForCurrentDate(streakSnapshot: dailyCheckInStore.snapshot)
            hydrationStore.importLegacyIfNeeded(
                waterCups: model.trackerState.waterIntake,
                waterGoalCups: model.trackerState.waterGoal
            )
            electrolyteStore.importLegacyIfNeeded(servings: model.trackerState.electrolyteIntake)

            try? await Task.sleep(nanoseconds: 120_000_000)
            guard !Task.isCancelled else {
                return
            }

            if session.user != nil {
                await notificationManager.activateRemindersForSignedInUser()
                await rescheduleNotificationsForCurrentContext()
            }
            await premiumAccessManager.start(userID: session.user?.id, email: session.user?.email)
            await refreshSubscriptionStatus()
            await refreshChallengeContext()
            if maybePresentAppOpenPaywallAfterSignIn() {
                return
            }

            if !queueInitialScanFlowAfterSignUpIfNeeded() {
                maybePresentDailyPhotoPrompt(.firstOpen)
                maybePresentRoutineStreakPromptIfNeeded()
            }
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                model.refreshForCurrentDate()
                dailyCheckInStore.refreshForCurrentDate()
                gamificationStore.refreshForCurrentDate(streakSnapshot: dailyCheckInStore.snapshot)
                maybePresentDailyPhotoPrompt(.engagement)
                maybePresentRoutineStreakPromptIfNeeded()
                Task {
                    await rescheduleNotificationsForCurrentContext()
                }
            }
        }
        .onChange(of: selectedTab) { oldValue, newValue in
            if oldValue != newValue {
                maybePresentDailyPhotoPrompt(.engagement)
                if newValue == .routine {
                    maybePresentRoutineStreakPromptIfNeeded()
                }
            }
        }
        .onChange(of: hasPremiumAccess) { _, isPremium in
            AIScendPaywallAnalytics.updateSubscriptionStatus(isPremium: isPremium)
            Task {
                await refreshChallengeContext()
            }
        }
        .onOpenURL(perform: handleDeepLink)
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
        .onReceive(NotificationCenter.default.publisher(for: .aiscendRoutineStateChanged)) { _ in
            Task {
                await handleRoutineNotificationChange()
            }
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
        .onReceive(NotificationCenter.default.publisher(for: .aiscendScanCompleted)) { notification in
            Task {
                let scanID = (notification.object as? PersistedScanRecord)?.meta.scanId
                await handleScanNotificationChange(scanID: scanID)
            }
        }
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
        .sheet(isPresented: $showingStreaks) {
            StreaksView(
                dailyCheckInStore: dailyCheckInStore,
                badgeManager: badgeManager,
                notificationManager: notificationManager,
                onOpenCheckIn: {
                    showingStreaks = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
                        showingDailyCheckIn = true
                    }
                },
                onDismiss: { showingStreaks = false }
            )
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
        .fullScreenCover(isPresented: $showingInitialWelcome) {
            PostSignInWelcomeView {
                showingInitialWelcome = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) {
                    select(.scan)
                    showingScanCapture = true
                }
            }
            .interactiveDismissDisabled(true)
        }
        .fullScreenCover(isPresented: $showingScanCapture) {
            ScanCaptureFlowView(
                session: session,
                badgeManager: badgeManager,
                dailyCheckInStore: dailyCheckInStore,
                notificationManager: notificationManager,
                isPremium: hasPremiumAccess,
                onOpenRoutine: {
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
                }
            )
        }
        .fullScreenCover(isPresented: $showingScanResults) {
            ScanResultsFlowView(
                session: session,
                badgeManager: badgeManager,
                dailyCheckInStore: dailyCheckInStore,
                notificationManager: notificationManager,
                isUserPremium: hasPremiumAccess,
                onOpenScan: {
                    select(.scan)
                    showingScanResults = false
                },
                onOpenRoutine: {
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
                }
            )
        }
        .fullScreenCover(isPresented: $showingGlowUpTracker) {
            GlowUpTrackerView {
                showingGlowUpTracker = false
            }
        }
        .fullScreenCover(item: $activeGlowUpRoutine) { presentation in
            GlowupRoutineFlowView(
                scanResult: presentation.scanResult,
                authenticatedUserID: session.user?.id,
                onOpenChat: {
                    activeGlowUpRoutine = nil
                    select(.chat)
                },
                onFinish: {
                    activeGlowUpRoutine = nil
                    select(.home)
                },
                onDismiss: {
                    activeGlowUpRoutine = nil
                    select(.home)
                }
            )
        }
        .fullScreenCover(item: $activePremiumPaywall) { presentation in
            AIScendPremiumPaywallView(
                variant: presentation.variant,
                offer: presentation.offer,
                baseplate: presentation.baseplate,
                isDismissable: presentation.isDismissable,
                onDismiss: {
                    activePremiumPaywall = nil
                },
                onPurchase: { productId in
                    if await premiumAccessManager.purchase(productID: productId) {
                        AIscendHaptics.success()
                        activePremiumPaywall = nil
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
                        activePremiumPaywall = nil
                        await refreshSubscriptionStatus()
                        return true
                    } else {
                        AIscendHaptics.error()
                        await refreshSubscriptionStatus()
                        return false
                    }
                }
            )
        }
        .fullScreenCover(isPresented: $showingNutrition) {
            NutritionDashboardView(store: nutritionStore) {
                showingNutrition = false
            }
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
    private var selectedTabContent: some View {
        switch selectedTab {
        case .home:
            homeTab
        case .routine:
            routineTab
        case .scan:
            scanTab
        case .chat:
            chatTab
        case .more:
            moreTab
        }
    }

    private var homeTab: some View {
        NavigationStack(path: $homePath) {
            RoutineDashboardView(
                model: model,
                session: session,
                dailyCheckInStore: dailyCheckInStore,
                dailyPhotoStore: dailyPhotoStore,
                hydrationStore: hydrationStore,
                electrolyteStore: electrolyteStore,
                badgeManager: badgeManager,
                gamificationStore: gamificationStore,
                routineIntelligenceStore: routineIntelligenceStore,
                challengeManager: challengeManager,
                isPremium: hasPremiumAccess,
                onOpenAdvisor: { select(.chat) },
                onOpenHydrationChat: openHydrationChat,
                onOpenRoutine: { select(.routine) },
                onOpenCheckIn: { showingDailyCheckIn = true },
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
                onOpenReferrals: {
                    homePath.append(.referrals)
                },
                onOpenChallenge: {
                    AIScendPaywallAnalytics.track("challenge_opened", params: ["source": "dashboard_card"])
                    homePath.append(.challenge)
                },
                onOpenProgress: {
                    homePath.append(.progress)
                },
                onRequestPremiumFeature: { feature, source in
                    presentPremiumPaywall(for: feature, source: source)
                },
                onRefine: { model.resetOnboarding() }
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
                case .referrals:
                    ReferralDashboardView()
                case .challenge:
                    ChallengeView(
                        manager: challengeManager,
                        isPremium: hasPremiumAccess,
                        onUnlockChallenge: {
                            presentPremiumPaywall(for: .challenge, source: "challenge_locked")
                        },
                        onCompleteRoutine: {
                            homePath.removeAll()
                            select(.routine)
                        },
                        onInviteFriends: {
                            homePath.append(.referrals)
                        },
                        onUploadProgressPhoto: {
                            showingDailyPhotoCapture = true
                        },
                        onStartScan: {
                            homePath.removeAll()
                            select(.scan)
                        }
                    )
                case .skinLabs:
                    AIscendSkinLabsRouteView(onStartSkinScan: {
                        showingScanCapture = true
                    })
                case .lookalike:
                    CelebrityLookalikeView(onStartScan: {
                        showingScanCapture = true
                    })
                case .style:
                    AIscendStyleDashboardView(onStartScan: {
                        showingScanCapture = true
                    })
                case .voiceMaxxing:
                    VoiceMaxxingDashboardView(userId: session.user?.id ?? "local-user", notificationManager: notificationManager)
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
                electrolyteStore: electrolyteStore,
                badgeManager: badgeManager,
                gamificationStore: gamificationStore,
                routineIntelligenceStore: routineIntelligenceStore,
                notificationManager: notificationManager,
                authenticatedUserID: session.user?.id,
                isPremium: hasPremiumAccess,
                isProtocolTrackerPresented: $isProtocolTrackerPresented,
                onOpenCheckIn: { showingDailyCheckIn = true },
                onOpenConsistency: { showingStreaks = true },
                onOpenHydrationChat: openHydrationChat,
                onOpenNutrition: {
                    requirePremium(.nutritionStrategy, source: "routine-nutrition") {
                        showingNutrition = true
                    }
                },
                onOpenGlowUpRoutine: {
                    openSavedGlowUpRoutine()
                },
                hydrationNavigationRequest: routineHydrationNavigationRequest,
                onRequestPremiumFeature: { feature, source in
                    presentPremiumPaywall(for: feature, source: source)
                },
                onRefine: { model.resetOnboarding() }
            )
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    private var scanTab: some View {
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
                isPremium: hasPremiumAccess,
                isProtocolTrackerPresented: $isProtocolTrackerPresented,
                onStartSkinScan: {
                    showingScanCapture = true
                },
                onStartLookalikeScan: {
                    showingScanCapture = true
                }
            )
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    private var isPresentingBlockingModal: Bool {
        showingDailyPhotoCapture
            || showingDailyPhotoArchive
            || showingDailyCheckIn
            || showingStreaks
            || showingInitialWelcome
            || showingScanCapture
            || showingScanResults
            || showingGlowUpTracker
            || activeGlowUpRoutine != nil
            || activePremiumPaywall != nil
            || showingMogBattle
            || showingNutrition
    }

    private var hasPremiumAccess: Bool {
        premiumAccessManager.isPremium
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

    private func presentGlowUpRoutine(from result: PersistedScanRecord, dismissing dismissal: GlowUpPresentationDismissal) {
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
        guard let route = RatioBattleDeepLink.parse(url) else { return }
        showingMogBattle = false
        select(.home)
        switch route {
        case .history:
            homePath = [.previousBattles(initialBattleID: nil)]
        case .result(let id):
            homePath = [.previousBattles(initialBattleID: id)]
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

    private func refreshChallengeContext() async {
        await challengeManager.configure(
            userID: session.user?.id,
            email: session.user?.email,
            displayName: session.user?.displayName ?? model.profile.displayName,
            photoURL: session.user?.photoURL,
            isPremium: hasPremiumAccess
        )
        challengeManager.seedBaselines(
            routinesCompleted: model.completedRoutineCount,
            referralCount: 0,
            premiumReferralCount: 0,
            scansCompleted: challengeManager.participant?.scansCompleted ?? 0,
            progressPhotosUploaded: dailyPhotoStore.captureCount
        )
        await challengeManager.syncXPPoints(gamificationStore.xpState.totalXP)
    }

    private func mergeQuota(repository: AIscendChatQuota, auth: AIscendChatQuota) -> AIscendChatQuota {
        var merged = repository
        merged.isPremium = repository.isPremium || auth.isPremium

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
            && !showingInitialWelcome
            && !isProtocolTrackerPresented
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

        guard !isPresentingBlockingModal else {
            return
        }

        guard dailyPhotoStore.shouldPresentPrompt(for: trigger) else {
            return
        }

        showingDailyPhotoCapture = true
    }

    @discardableResult
    private func maybePresentAppOpenPaywallAfterSignIn() -> Bool {
        guard !Self.shouldDisableAppOpenPaywallForUITests() else {
            return false
        }

        guard session.user != nil else {
            didPresentAppOpenPaywallThisSession = false
            return false
        }

        guard !hasPremiumAccess else {
            return false
        }

        guard !didPresentAppOpenPaywallThisSession else {
            return false
        }

        guard !isPresentingBlockingModal else {
            return false
        }

        didPresentAppOpenPaywallThisSession = true
        let isPostOnboardingGate = model.hasCompletedEntryOnboarding && !model.hasCompletedOnboarding
        let source = isPostOnboardingGate ? "post-onboarding-free-user" : "app-open-free-user"
        let isDismissable = isPostOnboardingGate
            ? !Self.isInPostOnboardingHardPaywallCohort(userID: session.user?.id)
            : true

        presentPremiumPaywall(for: .scanTransformation, source: source, isDismissable: isDismissable)
        return true
    }

    private func queueInitialScanFlowAfterSignUpIfNeeded() -> Bool {
        guard let userID = session.user?.id, !userID.isEmpty else {
            return false
        }

        guard model.hasCompletedEntryOnboarding, !model.hasCompletedOnboarding else {
            return false
        }

        guard didAutoOpenInitialScanUserID != userID else {
            return false
        }

        didAutoOpenInitialScanUserID = userID

        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 520_000_000)
            guard session.user?.id == userID, !isPresentingBlockingModal else {
                return
            }

            showingInitialWelcome = true
        }

        return true
    }

    private func maybePresentRoutineStreakPromptIfNeeded(now: Date = .now) {
        guard !Self.shouldDisableDailyStreakPromptsForUITests() else {
            return
        }

        guard selectedTab == .routine else {
            return
        }

        guard !isPresentingBlockingModal else {
            return
        }

        let todayKey = DailyCheckInStore.ymd(for: now)
        guard lastRoutineStreakPromptDay != todayKey else {
            return
        }

        lastRoutineStreakPromptDay = todayKey
        showingDailyCheckIn = true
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

    private func openSavedGlowUpRoutine() {
        requirePremium(.glowUpRoutine, source: "saved-glowup-routine") {
            activeGlowUpRoutine = .saved
        }
    }

    private func requirePremium(
        _ feature: AIScendPremiumFeature,
        source: String,
        action: () -> Void
    ) {
        guard accessPlan.canOpen(feature) else {
            AIscendHaptics.warning()
            presentPremiumPaywall(for: feature, source: source)
            return
        }

        action()
    }

    private func presentPremiumPaywall(
        for feature: AIScendPremiumFeature,
        source: String,
        isDismissable: Bool = true
    ) {
        print("Unlock Premium tapped")
        AIScendPaywallAnalytics.trackPaywallRequest(
            feature: feature,
            accessPlan: accessPlan,
            source: source
        )
        AIScendPaywallAnalytics.trackPlacementIfKnown(source, feature: feature, accessPlan: accessPlan)

        activePremiumPaywall = AIScendPremiumPaywallPresentation(
            variant: feature.paywallVariant,
            offer: feature.paywallOffer,
            isDismissable: isDismissable
        )
        AIscendHaptics.softImpact()
    }

    private static func isInPostOnboardingHardPaywallCohort(userID: String?) -> Bool {
        let cohortID = userID.flatMap { $0.isEmpty ? nil : $0 } ?? "guest"
        let key = "aiscend.onboarding.postPaywallHardCohort.\(cohortID)"
        let defaults = UserDefaults.standard

        if defaults.object(forKey: key) != nil {
            return defaults.bool(forKey: key)
        }

        let seed = userID.flatMap { $0.isEmpty ? nil : $0 } ?? UUID().uuidString
        let isHardCohort = stableParityHash(seed).isMultiple(of: 2)
        defaults.set(isHardCohort, forKey: key)
        return isHardCohort
    }

    private static func stableParityHash(_ value: String) -> UInt64 {
        value.utf8.reduce(5_381) { hash, byte in
            ((hash << 5) &+ hash) &+ UInt64(byte)
        }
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
            missedYesterday: false,
            inactiveDayCount: 0,
            oftenCompletesAtNight: true
        )
    }

    private func rescheduleNotificationsForCurrentContext() async {
        await notificationManager.rescheduleSmartNotifications(context: currentNotificationContext())
    }

    private func handleRoutineNotificationChange() async {
        let context = currentNotificationContext()
        await notificationManager.requestPermissionAfterMeaningfulActionIfNeeded(context: context)

        if context.hasCompletedTodayRoutine {
            notificationManager.cancelSameDayRoutineAndStreakNotifications()
        }

        await notificationManager.rescheduleSmartNotifications(context: context)
        await challengeManager.syncXPPoints(gamificationStore.xpState.totalXP)
        await challengeManager.recordRoutineProgress(
            completedCount: model.completedRoutineCount,
            totalCount: model.totalRoutineCount,
            streakDays: dailyCheckInStore.snapshot.currentStreak,
            longestStreak: dailyCheckInStore.snapshot.bestStreak
        )
    }

    private func handleHydrationNotificationChange() async {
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
        await challengeManager.recordProgressPhotoUploaded()
    }

    private func handleScanNotificationChange(scanID: String? = nil) async {
        let context = currentNotificationContext(daysSinceLastScan: 0)
        await notificationManager.requestPermissionAfterMeaningfulActionIfNeeded(context: context)
        await notificationManager.scheduleScanProgressReminder(context: context)
        await challengeManager.recordWeeklyScanCompleted(scanID: scanID)
    }
}

private extension MainTabContainer {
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

    static func shouldDisableAppOpenPaywallForUITests(
        arguments: [String] = ProcessInfo.processInfo.arguments
    ) -> Bool {
        arguments.contains("--uitest-disable-app-open-paywall")
    }

    enum HomeDestination: Hashable {
        case profile
        case progress
        case referrals
        case challenge
        case skinLabs
        case lookalike
        case style
        case voiceMaxxing
        case previousBattles(initialBattleID: String?)
    }
}

private struct PostSignInWelcomeView: View {
    let onContinue: () -> Void

    @State private var appeared = false
    @State private var scanLineMoves = false
    @State private var markBreathes = false
    @State private var currentPage = 0

    private let pages = PostSignInWelcomePage.pages

    private var activePage: PostSignInWelcomePage {
        pages[min(currentPage, pages.count - 1)]
    }

    private var isLastPage: Bool {
        currentPage >= pages.count - 1
    }

    var body: some View {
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
                Spacer(minLength: 44)

                welcomeVisual
                    .padding(.bottom, 34)

                VStack(spacing: 12) {
                    Text(activePage.title)
                        .font(.system(size: 39, weight: .heavy, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.82)

                    Text(activePage.subtitle)
                        .font(.system(size: 21, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .id(currentPage)
                .transition(.move(edge: .trailing).combined(with: .opacity))
                .padding(.horizontal, 24)

                welcomeProgress
                    .padding(.horizontal, 56)
                    .padding(.top, 28)

                Spacer(minLength: 34)

                Button {
                    AIscendHaptics.mediumImpact()
                    if isLastPage {
                        onContinue()
                    } else {
                        withAnimation(.spring(response: 0.46, dampingFraction: 0.86)) {
                            currentPage += 1
                        }
                    }
                } label: {
                    HStack(spacing: 12) {
                        Text(isLastPage ? "Enter AIScend" : "Continue")
                            .font(.system(size: 19, weight: .heavy, design: .rounded))

                        Image(systemName: "arrow.right")
                            .font(.system(size: 17, weight: .black))
                    }
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity)
                    .frame(height: 62)
                    .background(
                        Capsule(style: .continuous)
                            .fill(AIscendTheme.Colors.accentGlow)
                    )
                    .overlay(
                        Capsule(style: .continuous)
                            .stroke(Color.white.opacity(0.34), lineWidth: 1)
                    )
                    .shadow(color: AIscendTheme.Colors.accentGlow.opacity(0.32), radius: 24, y: 12)
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 24)
                .padding(.bottom, 28)
            }
            .opacity(appeared ? 1 : 0)
            .offset(y: appeared ? 0 : 18)
        }
        .preferredColorScheme(.dark)
        .onAppear {
            withAnimation(.spring(response: 0.58, dampingFraction: 0.86)) {
                appeared = true
            }

            withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) {
                markBreathes = true
            }

            withAnimation(.easeInOut(duration: 1.35).repeatForever(autoreverses: true)) {
                scanLineMoves = true
            }
        }
    }

    @ViewBuilder
    private var welcomeVisual: some View {
        VStack(spacing: 34) {
            AIscendBrandMark(size: 64, showsWordmark: false)
                .scaleEffect(markBreathes ? 1.04 : 0.98)
                .shadow(color: AIscendTheme.Colors.accentGlow.opacity(markBreathes ? 0.38 : 0.18), radius: 28, y: 12)

            if currentPage == 0 {
                PostSignInFaceStage(scanLineMoves: scanLineMoves)
                    .frame(width: 214, height: 214)
                    .transition(.scale(scale: 0.96).combined(with: .opacity))
            } else {
                PostSignInFeatureStage(page: activePage)
                    .frame(width: 214, height: 214)
                    .transition(.scale(scale: 0.96).combined(with: .opacity))
            }
        }
        .id("visual-\(currentPage)")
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

private struct PostSignInFeatureStage: View {
    let page: PostSignInWelcomePage

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 44, style: .continuous)
                .fill(Color.white.opacity(0.045))
                .overlay(
                    RoundedRectangle(cornerRadius: 44, style: .continuous)
                        .stroke(AIscendTheme.Colors.borderSubtle.opacity(0.78), lineWidth: 1)
                )

            VStack(spacing: 16) {
                AIscendIconOrb(symbol: page.symbol, accent: page.accent, size: 76)

                VStack(spacing: 8) {
                    ForEach(page.cues, id: \.self) { cue in
                        HStack(spacing: 8) {
                            Image(systemName: "checkmark")
                                .font(.system(size: 11, weight: .black))
                                .foregroundStyle(Color.black)
                                .frame(width: 18, height: 18)
                                .background(Circle().fill(AIscendTheme.Colors.accentGlow))

                            Text(cue)
                                .font(.system(size: 13, weight: .bold, design: .rounded))
                                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                                .lineLimit(1)

                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(Color.black.opacity(0.18))
                        )
                    }
                }
            }
            .padding(20)
        }
    }
}

private struct PostSignInWelcomePage {
    let title: String
    let subtitle: String
    let symbol: String
    let accent: RoutineAccent
    let cues: [String]

    static let pages = [
        PostSignInWelcomePage(
            title: "Welcome to AIScend",
            subtitle: "Your glowup starts here.",
            symbol: "faceid",
            accent: .sky,
            cues: []
        ),
        PostSignInWelcomePage(
            title: "Track the face",
            subtitle: "Scan, save daily photos, and watch the progress graph move over time.",
            symbol: "chart.line.uptrend.xyaxis",
            accent: .mint,
            cues: ["Face scans", "Daily photos", "Score trend"]
        ),
        PostSignInWelcomePage(
            title: "Follow the plan",
            subtitle: "AIScend turns your scan into routines, Glow-Up actions, and coach prompts.",
            symbol: "sparkles",
            accent: .dawn,
            cues: ["Glow-Up routine", "Daily actions", "AI coach"]
        )
    ]
}

#Preview {
    MainTabContainer(model: AppModel(), session: AuthSessionStore())
}

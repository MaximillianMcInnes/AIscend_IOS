//
//  ScanResultsFlowView.swift
//  AIscend
//
//  Created by Codex on 4/8/26.
//

import SwiftUI

struct ScanResultsFlowView: View {
    let initialResult: PersistedScanRecord?
    let isUserPremium: Bool
    let onOpenScan: () -> Void
    let onOpenRoutine: () -> Void
    let onOpenGlowUpPlan: (PersistedScanRecord) -> Void
    let onOpenChat: () -> Void
    let onReturnHome: () -> Void
    let onDismiss: () -> Void
    let allowsPostResultActions: Bool
    let showsArchiveChrome: Bool

    @ObservedObject private var badgeManager: BadgeManager
    @ObservedObject private var dailyCheckInStore: DailyCheckInStore
    @ObservedObject private var notificationManager: NotificationManager
    @StateObject private var viewModel: ScanResultsViewModel
    @StateObject private var paywallCoordinator = PaywallCoordinator()
    @StateObject private var shareCoordinator = ShareCoordinator()
    @StateObject private var premiumAccessManager = PremiumAccessManager.shared
    @State private var showingDailyCheckIn = false
    @State private var showingStreakHub = false
    @State private var didPlayResultsReadyHaptic = false
    @State private var didTrackAssessmentCompletion = false

    init(
        session: AuthSessionStore,
        initialResult: PersistedScanRecord? = nil,
        badgeManager: BadgeManager,
        dailyCheckInStore: DailyCheckInStore,
        notificationManager: NotificationManager,
        repository: ScanResultsRepositoryProtocol = ScanResultsRepository(),
        isUserPremium: Bool = false,
        allowsPostResultActions: Bool = true,
        showsArchiveChrome: Bool = false,
        onOpenScan: @escaping () -> Void = {},
        onOpenRoutine: @escaping () -> Void = {},
        onOpenGlowUpPlan: @escaping (PersistedScanRecord) -> Void = { _ in },
        onOpenChat: @escaping () -> Void = {},
        onReturnHome: @escaping () -> Void = {},
        onDismiss: @escaping () -> Void = {}
    ) {
        self.initialResult = initialResult
        self.isUserPremium = isUserPremium
        self.onOpenScan = onOpenScan
        self.onOpenRoutine = onOpenRoutine
        self.onOpenGlowUpPlan = onOpenGlowUpPlan
        self.onOpenChat = onOpenChat
        self.onReturnHome = onReturnHome
        self.onDismiss = onDismiss
        self.allowsPostResultActions = allowsPostResultActions
        self.showsArchiveChrome = showsArchiveChrome
        self._badgeManager = ObservedObject(wrappedValue: badgeManager)
        self._dailyCheckInStore = ObservedObject(wrappedValue: dailyCheckInStore)
        self._notificationManager = ObservedObject(wrappedValue: notificationManager)
        _viewModel = StateObject(
            wrappedValue: ScanResultsViewModel(
                session: session,
                repository: repository
            )
        )
    }

    var body: some View {
        ZStack {
            AIscendBackdrop()
            ResultsAmbientLayer()

            content
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if viewModel.loadState == .ready {
                bottomChrome
            }
        }
        .sheet(item: $shareCoordinator.activePayload) { payload in
            SharePreviewView(
                payload: payload,
                onDismiss: { shareCoordinator.dismiss() }
            )
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showingDailyCheckIn, content: dailyCheckInSheet)
        .sheet(isPresented: $showingStreakHub, content: streakHubSheet)
        .fullScreenCover(item: $paywallCoordinator.activePresentation) { presentation in
            AIScendPremiumPaywallView(
                variant: presentation.variant.aiscendPremiumVariant,
                offer: .threeDayTrial,
                baseplate: presentation.baseplate,
                isDismissable: presentation.isDismissable,
                onDismiss: {
                    paywallCoordinator.dismiss()
                },
                onPurchase: { productId in
                    if await premiumAccessManager.purchase(productID: productId) {
                        AIscendHaptics.success()
                        paywallCoordinator.dismiss()
                        return true
                    } else {
                        AIscendHaptics.error()
                        return false
                    }
                },
                onRestore: {
                    if await premiumAccessManager.restorePurchases() {
                        AIscendHaptics.success()
                        paywallCoordinator.dismiss()
                        return true
                    } else {
                        AIscendHaptics.error()
                        return false
                    }
                }
            )
        }
        .task(id: initialResult?.meta.scanId ?? initialResult?.saveFingerprint ?? "latest-scan-result") {
            viewModel.configureAccess(isUserPremium: effectivePremiumAccess)
            await viewModel.load(initialResult: initialResult)
            viewModel.configureAccess(isUserPremium: effectivePremiumAccess)
            await notificationManager.refreshAuthorizationStatus()

            if allowsPostResultActions, let result = viewModel.result {
                if !didTrackAssessmentCompletion {
                    didTrackAssessmentCompletion = true
                    AnalyticsManager.noteAssessmentCompleted()
                    AnalyticsManager.log(.assessmentCompleted, parameters: [
                        "access_level": result.accessLevel.rawValue
                    ])
                    RetentionAnalyticsManager.shared.recordScanCompleted()
                }
                badgeManager.recordResultsViewed(accessLevel: result.accessLevel)
                await scheduleScanProgressReminder(for: result)
                if !didPlayResultsReadyHaptic {
                    didPlayResultsReadyHaptic = true
                    AIscendHaptics.success()
                }
            }
        }
        .onChange(of: viewModel.currentPageIndex) { oldValue, newValue in
            viewModel.handlePageChange(from: oldValue, to: newValue)

            if allowsPostResultActions, !effectivePremiumAccess, viewModel.currentPageID == .premiumPush {
                AIscendHaptics.softImpact()
                paywallCoordinator.present(
                    .rewardLoop,
                    dismissable: true,
                    sourceKey: "reward-loop-\(viewModel.result?.saveFingerprint ?? "latest")"
                )
            }
        }
        .onChange(of: effectivePremiumAccess) { _, isPremium in
            viewModel.configureAccess(isUserPremium: isPremium)
        }
        .overlay {
            if showsArchiveChrome {
                GeometryReader { geometry in
                    VStack {
                        HStack {
                            Button {
                                showingStreakHub = true
                            } label: {
                                ResultsMomentumCapsule(
                                    streakDays: dailyCheckInStore.snapshot.currentStreak,
                                    badgeCount: badgeManager.earnedBadges.count,
                                    checkedInToday: dailyCheckInStore.hasCheckedInToday
                                )
                            }
                            .buttonStyle(.plain)

                            Spacer(minLength: AIscendTheme.Spacing.small)

                            ResultsCloseButton(action: onDismiss)
                        }
                        .padding(.top, geometry.safeAreaInsets.top + AIscendTheme.Spacing.small)
                        .padding(.horizontal, AIscendTheme.Spacing.screenInset)

                        Spacer()
                    }
                }
                .allowsHitTesting(true)
            }
        }
        .overlay(alignment: .top) {
            if allowsPostResultActions, let badge = badgeManager.latestUnlockedBadge {
                ResultsBadgeUnlockBanner(badge: badge)
                    .padding(.top, 106)
                    .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .preferredColorScheme(.dark)
    }

    @ViewBuilder
    private var content: some View {
        switch viewModel.loadState {
        case .loading:
            ScanResultsLoadingState()
        case .empty:
            ScanResultsEmptyState(onOpenScan: onOpenScan)
        case .ready:
            resultsPager
        }
    }

    private var resultsPager: some View {
        TabView(selection: $viewModel.currentPageIndex) {
            ForEach(Array(viewModel.pages.enumerated()), id: \.element.id) { index, page in
                ScanResultsPageHost(
                    page: page,
                    pageIndex: index,
                    viewModel: viewModel,
                    badgeManager: badgeManager,
                    dailyCheckInStore: dailyCheckInStore,
                    onShare: { page in
                        presentShare(for: page)
                    },
                    onPresentPaywall: { variant, dismissable, sourceKey, force in
                        presentPaywall(
                            variant,
                            dismissable: dismissable,
                            sourceKey: sourceKey,
                            force: force
                        )
                    },
                    allowsPostResultActions: allowsPostResultActions,
                    isUserPremium: effectivePremiumAccess,
                    onOpenRoutine: onOpenRoutine,
                    onOpenGlowUpPlan: onOpenGlowUpPlan,
                    onOpenChat: onOpenChat,
                    onOpenCheckIn: {
                        guard allowsPostResultActions else { return }
                        showingDailyCheckIn = true
                    },
                    onOpenStreakHub: {
                        guard allowsPostResultActions else { return }
                        showingStreakHub = true
                    },
                    onReturnHome: onReturnHome,
                    showsBackToOverviewAction: showsArchiveChrome
                )
                    .resultsPageMotion(
                        pageIndex: index,
                        currentPage: viewModel.currentPageIndex
                    )
                    .tag(index)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
    }

    private var bottomChrome: some View {
        VStack(spacing: 6) {
            if let syncWarningLine {
                ResultsSyncCapsule(
                    text: syncWarningLine,
                    state: viewModel.autoSaveState
                )
            }

            ResultsDotsBar(
                totalPages: viewModel.pageCount,
                currentPage: viewModel.currentPageIndex,
                onTap: viewModel.goToPage
            )
        }
        .frame(maxWidth: 390)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, AIscendTheme.Spacing.screenInset)
        .padding(.top, 6)
        .padding(.bottom, 8)
        .background(
            AIscendTheme.Colors.appBackground.opacity(0.92)
                .background(.ultraThinMaterial)
        )
    }

    private var syncWarningLine: String? {
        guard case .failed(let message) = viewModel.autoSaveState else {
            return nil
        }
        return message
    }

    private func presentPaywall(
        _ variant: PaywallVariant,
        dismissable: Bool,
        sourceKey: String?,
        force: Bool
    ) {
        guard allowsPostResultActions else {
            return
        }

        if !effectivePremiumAccess {
            print("Unlock Premium tapped")
            AIScendPaywallAnalytics.trackPaywallRequest(
                feature: variant.premiumFeature,
                accessPlan: .free,
                source: sourceKey
            )
            AIScendPaywallAnalytics.trackPlacementIfKnown(
                sourceKey,
                feature: variant.premiumFeature,
                accessPlan: .free
            )
        }

        paywallCoordinator.present(
            variant,
            dismissable: dismissable,
            sourceKey: sourceKey,
            force: force
        )
        AIscendHaptics.softImpact()
    }

    private func presentShare(for page: ScanResultsPageID) {
        guard let payload = viewModel.sharePayload(for: page) else {
            return
        }

        AIscendHaptics.softImpact()
        shareCoordinator.present(payload)
    }

    @ViewBuilder
    private func dailyCheckInSheet() -> some View {
        if allowsPostResultActions {
            DailyCheckInView(
                dailyCheckInStore: dailyCheckInStore,
                badgeManager: badgeManager,
                notificationManager: notificationManager,
                isPremium: effectivePremiumAccess,
                onComplete: {},
                onRequestPremiumFeature: { _, source in
                    presentPaywall(.rewardLoop, dismissable: true, sourceKey: source, force: false)
                },
                onDismiss: { showingDailyCheckIn = false }
            )
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
    }

    @ViewBuilder
    private func streakHubSheet() -> some View {
        if allowsPostResultActions {
            StreakHubView(
                dailyCheckInStore: dailyCheckInStore,
                badgeManager: badgeManager,
                notificationManager: notificationManager,
                onOpenCheckIn: {
                    showingStreakHub = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
                        showingDailyCheckIn = true
                    }
                },
                onDismiss: { showingStreakHub = false }
            )
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
    }
}

private extension ScanResultsFlowView {
    var effectivePremiumAccess: Bool {
        isUserPremium || premiumAccessManager.isPremium
    }

    func scheduleScanProgressReminder(for result: PersistedScanRecord) async {
        let calendar = Calendar.current
        let savedAt = result.savedAt ?? .now
        let daysSinceScan = calendar.dateComponents(
            [.day],
            from: calendar.startOfDay(for: savedAt),
            to: calendar.startOfDay(for: .now)
        ).day ?? 0
        let roundedScore = Int(result.overallScore.rounded())
        let context = AIScendNotificationContext(
            currentStreak: dailyCheckInStore.snapshot.currentStreak,
            hasCompletedTodayRoutine: dailyCheckInStore.hasCheckedInToday,
            hasLoggedWaterToday: false,
            hasTakenDailyPhoto: false,
            daysSinceLastScan: max(daysSinceScan, 0),
            bestOverallScore: roundedScore,
            latestOverallScore: roundedScore,
            routineCompletionRate: dailyCheckInStore.hasCheckedInToday ? 1 : 0,
            userGoal: nil,
            missedYesterday: false,
            inactiveDayCount: 0,
            oftenCompletesAtNight: true
        )

        await notificationManager.scheduleScanProgressReminder(context: context)
    }
}

private extension PaywallVariant {
    var aiscendPremiumVariant: AIScendPremiumPaywallVariant {
        switch self {
        case .lockedInsight, .deepReport:
            .diagnostics
        case .rewardLoop:
            .transformation
        case .glowUpGate:
            .progress
        }
    }

    var premiumFeature: AIScendPremiumFeature {
        switch self {
        case .lockedInsight, .deepReport:
            .lockedScanDiagnostics
        case .rewardLoop:
            .scanTransformation
        case .glowUpGate:
            .glowUpRoutine
        }
    }
}

#Preview("Premium Result") {
    ScanResultsFlowView(
        session: AuthSessionStore(),
        initialResult: .previewPremium,
        badgeManager: BadgeManager(),
        dailyCheckInStore: DailyCheckInStore(),
        notificationManager: NotificationManager()
    )
}

#Preview("Free Result") {
    ScanResultsFlowView(
        session: AuthSessionStore(),
        initialResult: .previewFree,
        badgeManager: BadgeManager(),
        dailyCheckInStore: DailyCheckInStore(),
        notificationManager: NotificationManager()
    )
}

#Preview("Full backend response") {
    ScanResultsFlowView(
        session: AuthSessionStore(),
        initialResult: ScanResultsPreviewFixtures.fullResponse,
        badgeManager: BadgeManager(),
        dailyCheckInStore: DailyCheckInStore(),
        notificationManager: NotificationManager(),
        isUserPremium: true
    )
}

#Preview("Structured landmark result") {
    ScanResultsFlowView(
        session: AuthSessionStore(),
        initialResult: ScanResultsPreviewFixtures.structuredLandmarkResponse,
        badgeManager: BadgeManager(),
        dailyCheckInStore: DailyCheckInStore(),
        notificationManager: NotificationManager(),
        isUserPremium: true
    )
}

#Preview("Low-confidence landmark result") {
    ScanResultsFlowView(
        session: AuthSessionStore(),
        initialResult: ScanResultsPreviewFixtures.lowConfidenceLandmarkResponse,
        badgeManager: BadgeManager(),
        dailyCheckInStore: DailyCheckInStore(),
        notificationManager: NotificationManager(),
        isUserPremium: true
    )
}

#Preview("High landmark result") {
    ScanResultsFlowView(
        session: AuthSessionStore(),
        initialResult: ScanResultsPreviewFixtures.highScoreLandmarkResponse,
        badgeManager: BadgeManager(),
        dailyCheckInStore: DailyCheckInStore(),
        notificationManager: NotificationManager(),
        isUserPremium: true
    )
}

#Preview("Invalid symmetry result") {
    ScanResultsFlowView(
        session: AuthSessionStore(),
        initialResult: ScanResultsPreviewFixtures.invalidSymmetryResponse,
        badgeManager: BadgeManager(),
        dailyCheckInStore: DailyCheckInStore(),
        notificationManager: NotificationManager(),
        isUserPremium: true
    )
}

#Preview("Structured result · small phone") {
    ScanResultsFlowView(
        session: AuthSessionStore(),
        initialResult: ScanResultsPreviewFixtures.structuredLandmarkResponse,
        badgeManager: BadgeManager(),
        dailyCheckInStore: DailyCheckInStore(),
        notificationManager: NotificationManager(),
        isUserPremium: true
    )
    .previewDevice("iPhone SE (3rd generation)")
}

#Preview("Partial backend response") {
    ScanResultsFlowView(
        session: AuthSessionStore(),
        initialResult: ScanResultsPreviewFixtures.partialResponse,
        badgeManager: BadgeManager(),
        dailyCheckInStore: DailyCheckInStore(),
        notificationManager: NotificationManager(),
        isUserPremium: true
    )
}

#Preview("Unsupported ratios") {
    ScanResultsFlowView(
        session: AuthSessionStore(),
        initialResult: ScanResultsPreviewFixtures.unsupportedRatios,
        badgeManager: BadgeManager(),
        dailyCheckInStore: DailyCheckInStore(),
        notificationManager: NotificationManager(),
        isUserPremium: true
    )
}

#Preview("Empty skin response") {
    ScanResultsFlowView(
        session: AuthSessionStore(),
        initialResult: ScanResultsPreviewFixtures.emptySkinResponse,
        badgeManager: BadgeManager(),
        dailyCheckInStore: DailyCheckInStore(),
        notificationManager: NotificationManager(),
        isUserPremium: true
    )
}

#Preview("Missing side profile") {
    ScanResultsFlowView(
        session: AuthSessionStore(),
        initialResult: ScanResultsPreviewFixtures.missingSideProfileResponse,
        badgeManager: BadgeManager(),
        dailyCheckInStore: DailyCheckInStore(),
        notificationManager: NotificationManager(),
        isUserPremium: true
    )
}

//
//  ScanResultsFlowView.swift
//  AIscend
//
//  Created by Codex on 4/8/26.
//

import SwiftUI
import UIKit

struct ScanResultsFlowView: View {
    private enum PostScanExperience: Equatable {
        case report
        /// The one full-page App Store ask, once, after the first fresh report is read.
        case reviewAsk
        /// "Well done, you've taken another step" between the report and the routine builder.
        case affirmation
        case ascensionPlan
    }

    let initialResult: PersistedScanRecord?
    let authenticatedUserID: String?
    let isUserPremium: Bool
    let onOpenScan: () -> Void
    let onOpenRoutine: () -> Void
    let onOpenGlowUpPlan: (PersistedScanRecord) -> Void
    let onOpenChat: () -> Void
    let onReturnHome: () -> Void
    let onDismiss: () -> Void
    let onOpenSkinLabs: (() -> Void)?
    let userFirstName: String
    let allowsPostResultActions: Bool
    let showsArchiveChrome: Bool
    /// Page to open on, e.g. when a scan flow is restored after the app closed.
    let initialPageIndex: Int?
    let onPageChange: ((Int) -> Void)?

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
    @State private var isSavingShareCard = false
    @State private var shareSaveAlert: ResultsShareSaveAlert?
    @State private var shareSaveToast: String?
    @State private var postScanExperience: PostScanExperience = .report
    @State private var shouldOpenRoutineAfterPaywall = false
    @State private var showsResultsReadyGate = false
    /// A fresh scan always continues into "Well done" → routine builder once the report
    /// is read, instead of leaving the user on the last page with only a close button.
    @State private var didStartPostScanFlow = false
    /// Runs once the current paywall closes (purchased or dismissed), so guided
    /// flows continue where they left off.
    @State private var afterPaywall: (() -> Void)?

    private let shareExportService = ShareExportService()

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
        initialPageIndex: Int? = nil,
        onPageChange: ((Int) -> Void)? = nil,
        onOpenScan: @escaping () -> Void = {},
        onOpenRoutine: @escaping () -> Void = {},
        onOpenGlowUpPlan: @escaping (PersistedScanRecord) -> Void = { _ in },
        onOpenChat: @escaping () -> Void = {},
        onReturnHome: @escaping () -> Void = {},
        onDismiss: @escaping () -> Void = {},
        onOpenSkinLabs: (() -> Void)? = nil
    ) {
        self.initialResult = initialResult
        self.onOpenSkinLabs = onOpenSkinLabs
        let displayName = session.user?.displayName ?? ""
        let firstWord = displayName.split(separator: " ").first.map(String.init) ?? ""
        self.userFirstName = firstWord.contains("@") ? "" : firstWord
        self.authenticatedUserID = session.user?.id
        self.isUserPremium = isUserPremium
        self.onOpenScan = onOpenScan
        self.onOpenRoutine = onOpenRoutine
        self.onOpenGlowUpPlan = onOpenGlowUpPlan
        self.onOpenChat = onOpenChat
        self.onReturnHome = onReturnHome
        self.onDismiss = onDismiss
        self.allowsPostResultActions = allowsPostResultActions
        self.showsArchiveChrome = showsArchiveChrome
        self.initialPageIndex = initialPageIndex
        self.onPageChange = onPageChange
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
        screenBody.aiscendScreen("scan_results")
    }

    @ViewBuilder
    private var screenBody: some View {
        ZStack {
            AIscendBackdrop()
            ResultsAmbientLayer()

            content
        }
        .background(AIscendTheme.Colors.appBackground.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if viewModel.loadState == .ready, postScanExperience == .report, !showsResultsReadyGate {
                bottomChrome
            }
        }
        .overlay {
            if showsResultsReadyGate, let record = viewModel.result {
                ScanResultsReadyGateView(record: record) {
                    // The reveal goes straight into the report; Pro slides only open from locked taps.
                    withAnimation(.easeOut(duration: 0.35)) { showsResultsReadyGate = false }
                }
                .transition(.opacity)
                .zIndex(40)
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
        .alert(item: $shareSaveAlert) { alert in
            Alert(
                title: Text(alert.title),
                message: Text(alert.message),
                dismissButton: .default(Text("Close"))
            )
        }
        .sheet(isPresented: $showingDailyCheckIn, content: dailyCheckInSheet)
        .sheet(isPresented: $showingStreakHub, content: streakHubSheet)
        .fullScreenCover(item: $paywallCoordinator.activePresentation, onDismiss: runAfterPaywall) { presentation in
            AIScendPremiumPaywallView(
                presentation: presentation,
                onDismiss: {
                    shouldOpenRoutineAfterPaywall = false
                    paywallCoordinator.dismiss()
                },
                onPurchase: { productId in
                    if await premiumAccessManager.purchase(productID: productId) {
                        AIscendHaptics.success()
                        return true
                    } else {
                        AIscendHaptics.error()
                        return false
                    }
                },
                onRestore: {
                    if await premiumAccessManager.restorePurchases() {
                        AIscendHaptics.success()
                        return true
                    } else {
                        AIscendHaptics.error()
                        return false
                    }
                },
                onActivation: { action, _ in
                    // A guided flow (results gate, routine builder) continues on its own.
                    let opensRoutine = afterPaywall == nil && (action == .openToday || shouldOpenRoutineAfterPaywall)
                    shouldOpenRoutineAfterPaywall = false
                    paywallCoordinator.dismiss()
                    if opensRoutine {
                        onOpenRoutine()
                    }
                }
            )
        }
        .task(id: initialResult?.meta.scanId ?? initialResult?.saveFingerprint ?? "latest-scan-result") {
            viewModel.configureAccess(isUserPremium: effectivePremiumAccess)
            await viewModel.load(initialResult: initialResult)
            keepReportIfSubscribed()
            viewModel.configureAccess(isUserPremium: effectivePremiumAccess)
            if let initialPageIndex, initialPageIndex > 0, viewModel.pageCount > 0 {
                viewModel.currentPageIndex = min(initialPageIndex, viewModel.pageCount - 1)
            }
            if !effectivePremiumAccess, !showsArchiveChrome, allowsPostResultActions,
               initialResult?.isFreshScanCandidate == true, viewModel.result != nil {
                showsResultsReadyGate = true
            }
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
            onPageChange?(newValue)

            if runsGuidedPostScanFlow, !didStartPostScanFlow,
               viewModel.pages.indices.contains(newValue), viewModel.pages[newValue] == .done {
                // Let the swipe settle before the report hands over to the plan.
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 450_000_000)
                    guard viewModel.currentPageIndex == newValue else { return }
                    startPostScanFlow()
                }
            }
        }
        .onChange(of: effectivePremiumAccess) { _, isPremium in
            keepReportIfSubscribed()
            viewModel.configureAccess(isUserPremium: isPremium)
        }
        .overlay {
            if showsArchiveChrome {
                GeometryReader { geometry in
                    VStack {
                        HStack {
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
        .overlay(alignment: .bottom) {
            if let shareSaveToast {
                ResultsShareSaveToast(message: shareSaveToast)
                    .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                    .padding(.bottom, 76)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .overlay(alignment: .top) {
            if viewModel.showsOfflineBadge {
                ScanOfflineStatusBadge(isShowingSavedData: viewModel.hasSavedResult)
                    .padding(.top, showsArchiveChrome ? 68 : 12)
                    .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.22), value: viewModel.showsOfflineBadge)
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
            readyContent
        }
    }

    @ViewBuilder
    private var readyContent: some View {
        switch postScanExperience {
        case .report:
            resultsPager
                .transition(Self.stepTransition)
        case .reviewAsk:
            ScanReviewAskPage(moment: .scanResultsRead) {
                withAnimation(Self.stepAnimation) { postScanExperience = .affirmation }
            }
            .transition(Self.stepTransition)
        case .affirmation:
            ScanStepAffirmationView(
                name: userFirstName,
                onBuildRoutine: {
                    withAnimation(Self.stepAnimation) {
                        postScanExperience = .ascensionPlan
                    }
                }
            )
            .transition(Self.stepTransition)
        case .ascensionPlan:
            if let result = viewModel.result {
                PostScanAscensionFlowView(
                    result: result,
                    userID: ascensionUserID,
                    isPremium: effectivePremiumAccess,
                    onViewReport: {
                        withAnimation(Self.stepAnimation) {
                            postScanExperience = .report
                        }
                    },
                    onRequestPremium: { continuation in
                        presentGuidedPaywall(.glowUpGate, sourceKey: "routine-builder-carousel", then: continuation)
                    },
                    onOpenSkinLabs: onOpenSkinLabs.map { open -> () -> Void in
                        {
                            // Skin Labs starts with this scan's front photo.
                            SkinLabsFaceScanHandoff.requestHandoff(frontRawValue: result.meta.frontUrl)
                            open()
                        }
                    },
                    onEnterRoutine: onOpenRoutine
                )
                .transition(Self.stepTransition)
            } else {
                resultsPager
            }
        }
    }

    private var runsGuidedPostScanFlow: Bool {
        allowsPostResultActions && !showsArchiveChrome && initialResult?.isFreshScanCandidate == true
    }

    private func startPostScanFlow() {
        didStartPostScanFlow = true
        AIscendHaptics.mediumImpact()
        let asksForReview = ReviewMoments.shared.claimPage(.scanResultsRead, appArea: "scan_results")
        withAnimation(Self.stepAnimation) { postScanExperience = asksForReview ? .reviewAsk : .affirmation }
    }

    /// Report → "Well done" → routine builder share one soft cross-fade.
    private static let stepAnimation = Animation.easeInOut(duration: 0.5)
    private static let stepTransition = AnyTransition.asymmetric(
        insertion: .opacity.combined(with: .scale(scale: 0.97)),
        removal: .opacity.combined(with: .scale(scale: 1.02))
    )

    /// Opens the paywall from a guided flow and continues it once the paywall closes.
    /// If no paywall could be shown, the flow continues straight away instead of stalling.
    private func presentGuidedPaywall(_ variant: PaywallVariant, sourceKey: String, then continuation: @escaping () -> Void) {
        afterPaywall = continuation
        presentPaywall(variant, dismissable: true, sourceKey: sourceKey, force: true)
        if paywallCoordinator.activePresentation == nil {
            runAfterPaywall()
        }
    }

    private func runAfterPaywall() {
        let action = afterPaywall
        afterPaywall = nil
        action?()
    }

    private var resultsPager: some View {
        TabView(selection: $viewModel.currentPageIndex) {
            ForEach(Array(viewModel.pages.enumerated()), id: \.element.id) { index, page in
                // Only the current page and its neighbours are built at first (building all
                // eleven heavy pages up front made opening results lag). Each page keeps the
                // same identity and stays built once made: swapping a page between a
                // placeholder and the real view mid-swipe made the pager jump under a finger.
                ResultsLazyPage(isNear: abs(index - viewModel.currentPageIndex) <= 1) {
                ScanResultsPageHost(
                    page: page,
                    pageIndex: index,
                    viewModel: viewModel,
                    badgeManager: badgeManager,
                    dailyCheckInStore: dailyCheckInStore,
                    onSave: { page in
                        saveShareCard(for: page)
                    },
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
                    onOpenRoutine: startPostScanFlow,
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
                    onReturnHome: {
                        // Closing a fresh report still runs the plan step once.
                        if runsGuidedPostScanFlow, !didStartPostScanFlow {
                            startPostScanFlow()
                        } else {
                            onReturnHome()
                        }
                    },
                    showsBackToOverviewAction: showsArchiveChrome,
                    contentRevision: viewModel.contentRevision
                )
                // Performance: a page only re-renders when its content changes, not on
                // every swipe. Without this, each page change rebuilt every page's
                // presentation model on the main thread and fast swiping froze the pager.
                .equatable()
                }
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
        .background(AIscendTheme.Colors.appBackground.opacity(0.98).ignoresSafeArea(edges: .bottom))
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
        }

        paywallCoordinator.present(
            variant,
            dismissable: dismissable,
            sourceKey: sourceKey,
            force: force,
            valueContext: scanPremiumValueContext(for: variant)
        )
        AIscendHaptics.softImpact()
    }

    private func scanPremiumValueContext(for variant: PaywallVariant) -> PremiumValueContext? {
        guard let result = viewModel.result, let overall = result.overallScoreValue else {
            return PremiumValueContextFactory.contextual(feature: variant.premiumFeature)
        }

        let rounded = Int(overall.rounded())
        var context = PremiumValueContextFactory.contextual(
            feature: variant.premiumFeature,
            realSignals: [
                PremiumValueSignal(
                    id: "scan-visible-score",
                    title: "Your score today",
                    value: "\(rounded)/100",
                    detail: "Straight from your scan. Premium shows what's behind it.",
                    symbol: "checkmark.seal.fill"
                ),
                PremiumValueSignal(
                    id: "scan-free-preview",
                    title: "Still locked",
                    value: "Jaw, profile, lips + more",
                    detail: "Already measured from your photos, waiting to be revealed.",
                    symbol: "lock.open.fill"
                )
            ],
            sourceKind: .savedScan
        )
        if let potential = result.potentialScoreValue, potential.isFinite, (0...100).contains(potential) {
            context?.projection = PremiumScanProjection(baseline: overall, potential: potential)
        }
        return context
    }

    private var ascensionUserID: String {
        let trimmed = authenticatedUserID?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? "guest" : trimmed
    }

    private func presentShare(for page: ScanResultsPageID) {
        guard let payload = viewModel.sharePayload(for: page) else {
            return
        }

        AIscendHaptics.softImpact()
        shareCoordinator.present(payload)
    }

    private func saveShareCard(for page: ScanResultsPageID) {
        guard !isSavingShareCard else {
            return
        }

        guard let payload = viewModel.sharePayload(for: page) else {
            shareSaveAlert = ResultsShareSaveAlert(
                title: "Save Unavailable",
                message: "This result page does not have enough visible data to create a share card yet."
            )
            return
        }

        isSavingShareCard = true
        AIscendHaptics.softImpact()

        Task { @MainActor in
            defer { isSavingShareCard = false }

            do {
                let image = try shareExportService.renderImage(
                    payload: payload,
                    template: payload.recommendedTemplate,
                    privacyMode: .privateMode
                )
                try await shareExportService.saveToPhotos(image)
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                showShareSaveToast("Result card saved to Photos")
            } catch {
                UINotificationFeedbackGenerator().notificationOccurred(.error)
                shareSaveAlert = ResultsShareSaveAlert(
                    title: "Save Failed",
                    message: error.localizedDescription
                )
            }
        }
    }

    private func showShareSaveToast(_ message: String) {
        withAnimation(.easeInOut(duration: 0.22)) {
            shareSaveToast = message
        }

        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            guard shareSaveToast == message else { return }
            withAnimation(.easeInOut(duration: 0.22)) {
                shareSaveToast = nil
            }
        }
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
                onCompleteAction: {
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

private struct ResultsShareSaveAlert: Identifiable {
    let id = UUID()
    let title: String
    let message: String
}

private struct ResultsShareSaveToast: View {
    let message: String

    var body: some View {
        Label(message, systemImage: "checkmark.circle.fill")
            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
            .padding(.horizontal, AIscendTheme.Spacing.medium)
            .padding(.vertical, AIscendTheme.Spacing.small)
            .background(
                Capsule(style: .continuous)
                    .fill(AIscendTheme.Colors.appBackground.opacity(0.96))
            )
            .overlay(
                Capsule(style: .continuous)
                    .stroke(AIscendTheme.Colors.accentGlow.opacity(0.34), lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.32), radius: 14, x: 0, y: 8)
            .accessibilityAddTraits(.isStaticText)
    }
}

private extension ScanResultsFlowView {
    var effectivePremiumAccess: Bool {
        isAccountPremium || KeptReports.contains(viewModel.result?.meta.scanId ?? initialResult?.meta.scanId)
    }

    private var isAccountPremium: Bool {
        isUserPremium || premiumAccessManager.isPremium
    }

    /// A report opened while subscribed is kept unlocked for good (see KeptReports).
    private func keepReportIfSubscribed() {
        guard isAccountPremium else { return }
        KeptReports.keep(viewModel.result?.meta.scanId)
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

/// Builds a results page the first time it is next to the visible one, then keeps it.
private struct ResultsLazyPage<Content: View>: View {
    let isNear: Bool
    @ViewBuilder let content: () -> Content
    @State private var hasBuilt = false

    var body: some View {
        ZStack {
            if hasBuilt || isNear {
                content()
            } else {
                Color.clear
            }
        }
        .onAppear { if isNear { hasBuilt = true } }
        .onChange(of: isNear) { _, near in
            if near { hasBuilt = true }
        }
    }
}

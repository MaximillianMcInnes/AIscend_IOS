//
//  AIscendSkinLabsDashboardPage.swift
//  AIscend
//

import SwiftUI

struct AIscendSkinLabsDashboardPage: View {
    @StateObject private var premiumAccess = PremiumAccessManager.shared
    @State private var showsFreeScan = false
    @State private var premiumOffer: AIScendPremiumPaywallPresentation?
    @StateObject private var viewModel: SkinLabsViewModel
    @State private var showsLatestResult = false
    @State private var showsHistory = false
    @State private var selectedHistoricalScan: SavedSkinScan?

    private let authenticatedUserUID: String?
    private let actualAge: Int?
    private let repository: SkinScanRepositoryProtocol
    private let onStartSkinScan: () -> Void
    private let onBuildSkinCareRoutine: () -> Void

    init(
        authenticatedUserUID: String? = nil,
        actualAge: Int? = nil,
        repository: SkinScanRepositoryProtocol = FirestoreSkinScanRepository(),
        onStartSkinScan: @escaping () -> Void,
        onBuildSkinCareRoutine: @escaping () -> Void = {}
    ) {
        self.authenticatedUserUID = authenticatedUserUID
        self.actualAge = actualAge
        self.repository = repository
        self.onStartSkinScan = onStartSkinScan
        self.onBuildSkinCareRoutine = onBuildSkinCareRoutine
        self._viewModel = StateObject(wrappedValue: SkinLabsViewModel(repository: repository))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            SkinLabsIdentityHeader()
            if premiumAccess.isPremium {
            SkinLabsScanActionCard(
                allowance: viewModel.weeklyAllowance,
                onStartScan: onStartSkinScan
            )
            if viewModel.state == .idle || viewModel.state == .loading {
                SkinLabsDashboardSkeleton()
            } else {
                stateContent
            }
            } else {
                SkinLabsFreeEntryCard(
                    onStartScan: { showsFreeScan = true },
                    onUnlock: {
                        premiumOffer = PaywallRouter.shared.makePresentation(feature: .personalisedSkinRoutine, placement: AIScendPremiumFeature.personalisedSkinRoutine.canonicalPaywallPlacement, source: "skin_labs_entry")
                    }
                )
                SkinLabsGenericRoutineCard()
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("skin-labs-dashboard")
        .task(id: premiumAccess.isPremium) {
            guard premiumAccess.isPremium else { return }
            // Picks up an analysis left running (e.g. opened from its notification
            // after iOS closed the app); the result arrives via the completion post.
            SkinAnalysisFlowViewModel.shared.resumeIfNeeded()
            await viewModel.load()
        }
        .fullScreenCover(isPresented: $showsFreeScan) {
            SkinLabsFreeScanFlowView(userID: authenticatedUserUID,
                onOpenRoutine: { showsFreeScan = false; onBuildSkinCareRoutine() },
                onDismiss: { showsFreeScan = false })
        }
        .fullScreenCover(item: $premiumOffer) { presentation in
            AIScendPremiumPaywallView(presentation: presentation, onDismiss: { premiumOffer = nil },
                onPurchase: { id in
                    await premiumAccess.purchase(productID: id)
                }, onRestore: {
                    await premiumAccess.restorePurchases()
                })
        }
        .onReceive(NotificationCenter.default.publisher(for: .aiscendSkinAnalysisCompleted)) { notification in
            guard let scan = notification.object as? SavedSkinScan else { return }
            Task { await viewModel.accept(scan: scan) }
        }
        .fullScreenCover(isPresented: $showsLatestResult) {
            if let scan = viewModel.currentScan {
                SkinLabsResultFlowScreen(
                    scan: scan,
                    previousScan: viewModel.previousScan,
                    firstScan: viewModel.history.last { $0.scanID != scan.scanID && $0.createdAt < scan.createdAt },
                    comparison: viewModel.comparison,
                    comparisonState: viewModel.comparisonState,
                    saveState: viewModel.saveState,
                    actualAge: actualAge,
                    facePresentation: viewModel.facePresentation,
                    regionAnchors: viewModel.regionAnchors,
                    visionState: viewModel.visionProcessingState,
                    repository: repository,
                    userID: authenticatedUserUID,
                    isPastScan: false,
                    onRetrySave: { Task { await viewModel.retrySave() } },
                    onStartScan: {
                        showsLatestResult = false
                        onStartSkinScan()
                    },
                    onOpenRoutine: {
                        showsLatestResult = false
                        onBuildSkinCareRoutine()
                    },
                    onImageState: { viewModel.setImageState($0, improved: false) },
                    onPreviewState: { viewModel.setImageState($0, improved: true) }
                )
                .task { await viewModel.processFacePresentation(for: scan) }
            }
        }
        .fullScreenCover(isPresented: $showsHistory) {
            SkinLabsHistoryFlowScreen(repository: repository)
        }
        .fullScreenCover(item: $selectedHistoricalScan) { scan in
            SkinLabsHistoricalRootScreen(scan: scan, repository: repository)
        }
    }

    @ViewBuilder
    private var stateContent: some View {
        switch viewModel.state {
        case .idle, .loading:
            SkinLabsLoadingPanel(
                title: "Loading your Skin Labs",
                detail: "Retrieving saved scans and the latest reliable comparison.",
                symbol: "clock.arrow.circlepath"
            )
        case .empty:
            SkinLabsHistoryPreview(
                scans: [],
                onSelect: { selectedHistoricalScan = $0 },
                onOpenHistory: { showsHistory = true }
            )
            SkinLabsEmptyState()
        case .failed(let message):
            AIscendLabStatusCard(
                title: "Skin Labs is unavailable",
                detail: message,
                symbol: "exclamationmark.triangle.fill",
                accent: .dawn,
                actionTitle: "Try Again",
                action: { Task { await viewModel.retryLoad() } }
            )
        case .loaded(let scan):
            SkinLabsHistoryPreview(
                scans: viewModel.history,
                onSelect: { selectedHistoricalScan = $0 },
                onOpenHistory: { showsHistory = true }
            )
            SkinLabsHomeSummary(
                scan: scan,
                previousScan: viewModel.previousScan,
                comparison: viewModel.comparison,
                actualAge: actualAge,
                onViewResult: { showsLatestResult = true }
            )
        }
    }
}

struct AIscendSkinLabsRouteView: View {
    let authenticatedUserUID: String?
    let onStartSkinScan: () -> Void
    let onBuildSkinCareRoutine: () -> Void

    init(
        authenticatedUserUID: String? = nil,
        onStartSkinScan: @escaping () -> Void = {},
        onBuildSkinCareRoutine: @escaping () -> Void = {}
    ) {
        self.authenticatedUserUID = authenticatedUserUID
        self.onStartSkinScan = onStartSkinScan
        self.onBuildSkinCareRoutine = onBuildSkinCareRoutine
    }

    var body: some View {
        ZStack {
            AIscendBackdrop()
            DashboardAmbientLayer()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    AIscendLabCloseButton(label: "Close Skin Labs")
                    AIscendSkinLabsDashboardPage(
                        authenticatedUserUID: authenticatedUserUID,
                        onStartSkinScan: onStartSkinScan,
                        onBuildSkinCareRoutine: onBuildSkinCareRoutine
                    )
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, AIscendTheme.Spacing.large)
                .padding(.bottom, AIscendTheme.Layout.floatingTabBarClearance)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
    }
}

private enum SkinLabsFlowRoute: Hashable {
    case history
    case historical(SavedSkinScan)
    case comparison(current: SavedSkinScan, previous: SavedSkinScan)
}

enum SkinLabsResultPage: Int, CaseIterable, Identifiable {
    case beforeAfter
    case results

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .beforeAfter: "Before & After"
        case .results: "Results"
        }
    }

    var symbol: String {
        switch self {
        case .beforeAfter: "slider.horizontal.below.rectangle"
        case .results: "list.bullet.rectangle"
        }
    }
}

private struct SkinLabsResultFlowScreen: View {
    @Environment(\.dismiss) private var dismiss
    @State private var path: [SkinLabsFlowRoute] = []
    @State private var selectedRegion: FaceSkinRegion?

    let scan: SavedSkinScan
    let previousScan: SavedSkinScan?
    let firstScan: SavedSkinScan?
    let comparison: SkinScanComparison?
    let comparisonState: SkinComparisonLoadState
    let saveState: SkinScanSaveState
    let actualAge: Int?
    let facePresentation: ProcessedFacePresentation?
    let regionAnchors: [SkinFaceRegionAnchor]
    let visionState: SkinVisionProcessingState
    let repository: SkinScanRepositoryProtocol
    let userID: String?
    let isPastScan: Bool
    let onRetrySave: () -> Void
    let onStartScan: () -> Void
    let onOpenRoutine: () -> Void
    let onImageState: (SkinImageLoadingState) -> Void
    let onPreviewState: (SkinImageLoadingState) -> Void

    var body: some View {
        NavigationStack(path: $path) {
            SkinLabsResultContent(
                scan: scan,
                previousScan: previousScan,
                firstScan: firstScan,
                comparison: comparison,
                comparisonState: comparisonState,
                saveState: saveState,
                actualAge: actualAge,
                facePresentation: facePresentation,
                regionAnchors: regionAnchors,
                visionState: visionState,
                selectedRegion: $selectedRegion,
                userID: userID,
                isPastScan: isPastScan,
                onRetrySave: onRetrySave,
                onStartScan: onStartScan,
                onOpenHistory: { path.append(.history) },
                onOpenComparison: {
                    if let previousScan { path.append(.comparison(current: scan, previous: previousScan)) }
                },
                onOpenRoutine: onOpenRoutine,
                onImageState: onImageState,
                onPreviewState: onPreviewState
            )
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .top, spacing: 0) {
                HStack {
                    Text(isPastScan ? "Past scan" : "Your skin report")
                        .font(.system(size: 20, weight: .heavy, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            .frame(width: 40, height: 40)
                            .background(Circle().fill(AIscendTheme.Colors.surfaceGlass))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Close skin report")
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, AIscendTheme.Spacing.small)
            }
            .navigationDestination(for: SkinLabsFlowRoute.self) { route in
                destination(for: route)
            }
        }
        .preferredColorScheme(.dark)
    }

    @ViewBuilder
    private func destination(for route: SkinLabsFlowRoute) -> some View {
        switch route {
        case .history:
            SkinLabsHistoryScreen(repository: repository)
        case .historical(let scan):
            SkinLabsHistoricalDetailScreen(scan: scan, repository: repository)
        case .comparison(let current, let previous):
            SkinLabsComparisonDetailScreen(current: current, previous: previous)
        }
    }
}

struct SkinLabsResultContent: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var premiumAccessManager = PremiumAccessManager.shared

    let scan: SavedSkinScan
    let previousScan: SavedSkinScan?
    /// The user's oldest earlier scan, used as the "before" photo for progress.
    var firstScan: SavedSkinScan? = nil
    let comparison: SkinScanComparison?
    let comparisonState: SkinComparisonLoadState
    let saveState: SkinScanSaveState
    let actualAge: Int?
    let facePresentation: ProcessedFacePresentation?
    let regionAnchors: [SkinFaceRegionAnchor]
    let visionState: SkinVisionProcessingState
    @Binding var selectedRegion: FaceSkinRegion?
    let userID: String?
    let isPastScan: Bool
    let onRetrySave: () -> Void
    let onStartScan: () -> Void
    let onOpenHistory: () -> Void
    let onOpenComparison: () -> Void
    let onOpenRoutine: () -> Void
    let onImageState: (SkinImageLoadingState) -> Void
    let onPreviewState: (SkinImageLoadingState) -> Void

    @State private var page: SkinLabsResultPage = .beforeAfter
    @State private var comparesProgress = false
    @State private var transitionEdge: Edge = .trailing
    @State private var showsRoutineBuilder = false
    @State private var opensRoutineAfterBuilderDismissal = false

    private var visualRegions: [FaceRegionResult] {
        SkinRegionPresentationService.visualResults(from: scan.faceRegionResults)
    }

    var body: some View {
        ZStack {
            AIscendBackdrop()
            DashboardAmbientLayer()
            VStack(spacing: 0) {
                SkinLabsResultPagePicker(page: page, onSelect: selectPage)
                    .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                    .padding(.vertical, AIscendTheme.Spacing.small)

                ZStack {
                    resultPage
                        .id(page)
                        .transition(pageTransition)
                }
                .clipped()

                SkinLabsResultPageControls(page: page, onSelect: selectPage)
                    .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                    .padding(.top, AIscendTheme.Spacing.xSmall)
                    .padding(.bottom, AIscendTheme.Spacing.medium)
            }
        }
        .sheet(item: $selectedRegion) { region in
            if let result = visualRegions.first(where: { $0.region == region }) {
                SkinLabsRegionDetailSheet(
                    result: result,
                    scan: scan,
                    previousScan: previousScan,
                    comparison: comparison
                )
            }
        }
        .fullScreenCover(
            isPresented: $showsRoutineBuilder,
            onDismiss: {
                guard opensRoutineAfterBuilderDismissal else { return }
                opensRoutineAfterBuilderDismissal = false
                onOpenRoutine()
            }
        ) {
            SkinCareRoutineBuilderFlowView(
                scan: scan,
                userID: userID,
                onContinue: {
                    opensRoutineAfterBuilderDismissal = true
                    showsRoutineBuilder = false
                },
                onDismiss: { showsRoutineBuilder = false }
            )
        }
    }

    private var resultPage: some View {
        ScrollView(showsIndicators: false) {
            LazyVStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                switch page {
                case .beforeAfter:
                    if isPastScan {
                        AIscendBadge(title: "Past scan", symbol: "clock.arrow.circlepath", style: .neutral)
                    }
                    SkinLabsResultPageHeading(
                        eyebrow: scan.createdAt.formatted(date: .abbreviated, time: .omitted),
                        title: "Before & after",
                        subtitle: firstScan == nil
                            ? "Drag across your photo to see your skin's potential."
                            : "Compare against your first scan, or see your skin's potential."
                    )
                    if let firstScan {
                        Picker("Comparison", selection: $comparesProgress) {
                            Text("Potential").tag(false)
                            Text("Since first scan").tag(true)
                        }
                        .pickerStyle(.segmented)
                        .accessibilityIdentifier("skin-labs-compare-mode")

                        if comparesProgress {
                            SkinLabsImageRevealComparison(
                                originalURL: firstScan.originalImageURL,
                                previewURL: scan.originalImageURL,
                                eyebrow: "Your progress",
                                title: "First scan vs now",
                                subtitle: "Drag the handle from \(firstScan.createdAt.formatted(date: .abbreviated, time: .omitted)) to today.",
                                beforeLabel: "First scan",
                                afterLabel: "Now",
                                footnote: "Lighting and angle change between photos, so compare the overall look.",
                                onOriginalState: { _ in },
                                onPreviewState: { _ in }
                            )
                            .id("progress")
                        }
                    }
                    if firstScan == nil || !comparesProgress {
                        SkinLabsImageRevealComparison(
                            originalURL: scan.originalImageURL,
                            previewURL: scan.improvedImageURL,
                            onOriginalState: onImageState,
                            onPreviewState: onPreviewState
                        )
                        .id("potential")
                    }
                    SkinLabsSkinOutlook(scan: scan, actualAge: actualAge)

                case .results:
                    SkinLabsResultPageHeading(
                        eyebrow: "Full analysis",
                        title: "Results & improvement",
                        subtitle: "See what changed, your current concerns, and every available skin signal."
                    )
                    SkinLabsPrimaryConcern(scan: scan, comparison: comparison)

                    // One clear next step, straight after the main finding.
                    if premiumAccessManager.isPremium {
                        if !isPastScan {
                            SkinLabsRoutineBuilderCard(onBuildRoutine: { showsRoutineBuilder = true })
                            SkinLabsAnalysisActionCard(
                                scan: scan,
                                previousScan: previousScan,
                                userID: userID
                            )
                        }
                        SkinLabsImprovementSection(
                            comparison: comparison,
                            onOpenComparison: previousScan == nil ? nil : onOpenComparison
                        )
                        SkinLabsConcernsSection(
                            metrics: SkinConcernRankingService().topConcerns(for: scan),
                            comparison: comparison
                        )
                        SkinLabsMetricBreakdown(metrics: scan.metrics, skinType: scan.skinType, comparison: comparison)
                    } else {
                        PremiumLockedCard(
                            feature: .personalisedSkinRoutine,
                            title: "Your personalised skin plan is ready",
                            detail: "Unlock recommendations tied to this scan, the complete visible-issue breakdown, routine optimisation, and comparison insights.",
                            ctaTitle: "Unlock Personal Skin Plan",
                            onUnlock: { showsRoutineBuilder = true }
                        )
                        SkinLabsGenericRoutineCard()
                    }
                    SkinLabsPreviousContext(
                        previousScan: previousScan,
                        comparisonState: comparisonState,
                        onOpenComparison: previousScan == nil ? nil : onOpenComparison
                    )
                    if !scan.warnings.isEmpty {
                        AIscendLabStatusCard(
                            title: "Analysis notes",
                            detail: scan.warnings.map(\.message).joined(separator: "\n"),
                            symbol: "info.circle.fill",
                            accent: .sky
                        )
                    }
                    SkinLabsSaveStatus(state: saveState, onRetry: onRetrySave)
                    VStack(spacing: AIscendTheme.Spacing.small) {
                        if !isPastScan {
                            Button(action: onStartScan) {
                                AIscendButtonLabel(title: "Run Another Scan", leadingSymbol: "camera.aperture", trailingSymbol: "arrow.right")
                            }
                            .buttonStyle(AIscendButtonStyle(variant: .secondary))
                        }
                        Button(action: onOpenHistory) {
                            AIscendButtonLabel(title: "Open Scan History", leadingSymbol: "clock.arrow.circlepath", trailingSymbol: "arrow.right")
                        }
                        .buttonStyle(AIscendButtonStyle(variant: .ghost))
                    }
                    AIscendLabStatusCard(
                        title: "Cosmetic analysis only",
                        detail: "This analysis identifies visible cosmetic characteristics from one photograph. It is not a medical diagnosis and may be affected by lighting, camera quality, makeup, and skin tone. Seek professional advice for persistent, painful, changing, or concerning symptoms.",
                        symbol: "cross.case.fill",
                        accent: .sky
                    )
                }
            }
            .padding(.horizontal, AIscendTheme.Spacing.screenInset)
            .padding(.top, AIscendTheme.Spacing.small)
            .padding(.bottom, AIscendTheme.Spacing.large)
        }
        .accessibilityIdentifier("skin-labs-result-\(page.rawValue + 1)")
    }

    private var pageTransition: AnyTransition {
        guard !reduceMotion else { return .opacity }
        let removalEdge: Edge = transitionEdge == .trailing ? .leading : .trailing
        return .asymmetric(
            insertion: .move(edge: transitionEdge).combined(with: .opacity),
            removal: .move(edge: removalEdge).combined(with: .opacity)
        )
    }

    private func selectPage(_ nextPage: SkinLabsResultPage) {
        guard nextPage != page else { return }
        transitionEdge = nextPage.rawValue > page.rawValue ? .trailing : .leading
        withAnimation(reduceMotion ? .easeOut(duration: 0.14) : AIscendTheme.Motion.soft) {
            page = nextPage
        }
    }
}

/// Free-tier Skin Labs entry in the AIscend look: the scanning face, what the scan
/// gives you, and the two ways in.
private struct SkinLabsFreeEntryCard: View {
    let onStartScan: () -> Void
    let onUnlock: () -> Void

    var body: some View {
        DashboardGlassCard(tone: .hero) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                HStack(alignment: .center, spacing: AIscendTheme.Spacing.medium) {
                    AIscendMascot(mood: .scanning, size: 84, tint: AIscendTheme.Colors.accentCyan)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("SKIN LABS")
                            .font(.system(size: 11, weight: .black, design: .rounded))
                            .tracking(1.6)
                            .foregroundStyle(AIscendTheme.Colors.accentCyan)
                        Text("Scan your skin")
                            .font(.system(size: 26, weight: .black, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    }
                }

                Text("Run a Skin Labs scan, then get a starter routine built around your budget and preferences — with apply, wait and wash-off timers for every step.")
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: AIscendTheme.Spacing.xSmall) {
                    AIscendBadge(title: "Before & after", symbol: "slider.horizontal.below.rectangle", style: .neutral)
                    AIscendBadge(title: "Routine", symbol: "wand.and.stars", style: .neutral)
                    AIscendBadge(title: "Timers", symbol: "timer", style: .neutral)
                }

                Button(action: onStartScan) {
                    AIscendButtonLabel(title: "Start free skin scan", leadingSymbol: "camera.aperture", trailingSymbol: "arrow.right")
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
                .accessibilityIdentifier("skin-labs-free-scan-start")

                Button(action: onUnlock) {
                    AIscendButtonLabel(title: "Unlock full Skin Labs", leadingSymbol: "lock.open.fill")
                }
                .buttonStyle(AIscendButtonStyle(variant: .secondary))
            }
        }
    }
}

private struct SkinLabsGenericRoutineCard: View {
    private let morning = ["Gentle cleanser", "Moisturiser", "Broad-spectrum SPF"]
    private let evening = ["Gentle cleanser", "Moisturiser"]

    var body: some View {
        DashboardGlassCard(tone: .standard) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                AIscendSectionHeader(
                    eyebrow: "Free essentials",
                    title: "Simple skin routine",
                    subtitle: "A generic cosmetic routine using broad categories. It is not personalised to your scan."
                )
                routine(title: "AM", symbol: "sun.max.fill", steps: morning)
                routine(title: "PM", symbol: "moon.stars.fill", steps: evening)
                Text("Patch-test new products and seek professional advice for persistent, painful, or changing concerns.")
                    .aiscendTextStyle(.caption)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityIdentifier("skin-labs-generic-routine")
    }

    private func routine(title: String, symbol: String, steps: [String]) -> some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
            Label(title, systemImage: symbol)
                .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.accentGlow)
            ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                HStack {
                    Text("\(index + 1). \(step)")
                        .aiscendTextStyle(.secondaryBody)
                    Spacer(minLength: 0)
                    SkinCareStepTimerButton(productName: step)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AIscendTheme.Spacing.medium)
        .background(AIscendTheme.Colors.surfaceMuted.opacity(0.7), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

private struct SkinLabsResultPageHeading: View {
    let eyebrow: String
    let title: String
    let subtitle: String

    var body: some View {
        AIscendSectionHeader(eyebrow: eyebrow, title: title, subtitle: subtitle)
    }
}

private struct SkinLabsResultPagePicker: View {
    let page: SkinLabsResultPage
    let onSelect: (SkinLabsResultPage) -> Void

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.xSmall) {
            ForEach(SkinLabsResultPage.allCases) { item in
                Button {
                    onSelect(item)
                } label: {
                    VStack(spacing: AIscendTheme.Spacing.xxSmall) {
                        Image(systemName: item.symbol)
                            .font(.system(size: 14, weight: .semibold))
                        Text(item.title)
                            .font(.system(size: 11, weight: .semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                    .foregroundStyle(page == item ? AIscendTheme.Colors.textPrimary : AIscendTheme.Colors.textMuted)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(
                        RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                            .fill(page == item ? AIscendTheme.Colors.surfaceHighlight : Color.clear)
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Page \(item.rawValue + 1) of \(SkinLabsResultPage.allCases.count), \(item.title)")
                .accessibilityAddTraits(page == item ? .isSelected : [])
            }
        }
        .padding(AIscendTheme.Spacing.xxSmall)
        .aiscendPanel(.standard)
    }
}

private struct SkinLabsResultPageControls: View {
    let page: SkinLabsResultPage
    let onSelect: (SkinLabsResultPage) -> Void

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            if page != .beforeAfter {
                Button {
                    move(by: -1)
                } label: {
                    Label("Back", systemImage: "arrow.left")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(AIscendButtonStyle(variant: .secondary))
            }

            if page != .results {
                Button {
                    move(by: 1)
                } label: {
                    AIscendButtonLabel(
                        title: "View Results",
                        trailingSymbol: "arrow.right"
                    )
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
                .accessibilityIdentifier("skin-labs-next-page")
            }
        }
    }

    private func move(by offset: Int) {
        guard let next = SkinLabsResultPage(rawValue: page.rawValue + offset) else { return }
        onSelect(next)
    }
}

private struct SkinLabsHistoryFlowScreen: View {
    @Environment(\.dismiss) private var dismiss
    @State private var path: [SkinLabsFlowRoute] = []
    let repository: SkinScanRepositoryProtocol

    var body: some View {
        NavigationStack(path: $path) {
            SkinLabsHistoryScreen(repository: repository)
                .navigationTitle("Skin Scan History")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } }
                }
                .navigationDestination(for: SkinLabsFlowRoute.self) { route in
                    switch route {
                    case .historical(let scan):
                        SkinLabsHistoricalDetailScreen(scan: scan, repository: repository)
                    case .comparison(let current, let previous):
                        SkinLabsComparisonDetailScreen(current: current, previous: previous)
                    case .history:
                        EmptyView()
                    }
                }
        }
        .preferredColorScheme(.dark)
    }
}

private struct SkinLabsHistoryScreen: View {
    @StateObject private var viewModel: SkinScanHistoryViewModel
    @State private var pendingDelete: SavedSkinScan?

    init(repository: SkinScanRepositoryProtocol) {
        self._viewModel = StateObject(wrappedValue: SkinScanHistoryViewModel(repository: repository))
    }

    var body: some View {
        ZStack {
            AIscendBackdrop()
            historyContent
        }
        .task { await viewModel.load() }
        .refreshable { await viewModel.load() }
        .confirmationDialog(
            "Delete this skin scan?",
            isPresented: Binding(
                get: { pendingDelete != nil },
                set: { if !$0 { pendingDelete = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Delete Scan", role: .destructive) {
                guard let scan = pendingDelete else { return }
                pendingDelete = nil
                Task { await viewModel.delete(scan: scan) }
            }
            Button("Cancel", role: .cancel) { pendingDelete = nil }
        } message: {
            Text("This removes the saved Skin Labs result. This action cannot be undone.")
        }
        .alert("History update", isPresented: Binding(
            get: { viewModel.errorMessage != nil },
            set: { if !$0 { viewModel.clearError() } }
        )) {
            Button("OK") { viewModel.clearError() }
        } message: {
            Text(viewModel.errorMessage ?? "An unexpected error occurred.")
        }
    }

    @ViewBuilder
    private var historyContent: some View {
        switch viewModel.state {
        case .idle, .loading:
            SkinLabsLoadingPanel(
                title: "Loading scan history",
                detail: "Retrieving chronological Skin Labs results.",
                symbol: "clock.arrow.circlepath"
            )
            .padding(AIscendTheme.Spacing.screenInset)
        case .empty:
            AIscendLabStatusCard(
                title: "No saved skin scans",
                detail: "Successful skin analyses will appear here without sample or fabricated results.",
                symbol: "clock.arrow.circlepath",
                accent: .sky
            )
            .padding(AIscendTheme.Spacing.screenInset)
        case .failed(let message):
            AIscendLabStatusCard(
                title: "History unavailable",
                detail: message,
                symbol: "exclamationmark.triangle.fill",
                accent: .dawn,
                actionTitle: "Try Again",
                action: { Task { await viewModel.retry() } }
            )
            .padding(AIscendTheme.Spacing.screenInset)
        case .loaded:
            ScrollView(showsIndicators: false) {
                LazyVStack(spacing: AIscendTheme.Spacing.small) {
                    ForEach(viewModel.scans) { scan in
                        NavigationLink(value: SkinLabsFlowRoute.historical(scan)) {
                            SkinLabsHistoryRow(
                                scan: scan,
                                previousScan: viewModel.previousScan(for: scan)
                            )
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button(role: .destructive) { pendingDelete = scan } label: {
                                Label("Delete Scan", systemImage: "trash")
                            }
                        }
                        .overlay(alignment: .topTrailing) {
                            Button { pendingDelete = scan } label: {
                                Image(systemName: "ellipsis")
                                    .frame(width: 44, height: 44)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("More actions for scan from \(scan.createdAt.formatted(date: .abbreviated, time: .omitted))")
                        }
                    }
                }
                .padding(AIscendTheme.Spacing.screenInset)
            }
        }
    }
}

private struct SkinLabsHistoricalRootScreen: View {
    @Environment(\.dismiss) private var dismiss
    @State private var path: [SkinLabsFlowRoute] = []
    let scan: SavedSkinScan
    let repository: SkinScanRepositoryProtocol

    var body: some View {
        NavigationStack(path: $path) {
            SkinLabsHistoricalDetailScreen(scan: scan, repository: repository)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) { Button("Close") { dismiss() } }
                }
                .navigationDestination(for: SkinLabsFlowRoute.self) { route in
                    switch route {
                    case .comparison(let current, let previous):
                        SkinLabsComparisonDetailScreen(current: current, previous: previous)
                    case .history:
                        SkinLabsHistoryScreen(repository: repository)
                    case .historical(let scan):
                        SkinLabsHistoricalDetailScreen(scan: scan, repository: repository)
                    }
                }
        }
        .preferredColorScheme(.dark)
    }
}

private struct SkinLabsHistoricalDetailScreen: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var viewModel: SkinScanDetailViewModel
    @State private var confirmsDelete = false
    @State private var showsComparison = false
    @State private var showsHistory = false
    private let repository: SkinScanRepositoryProtocol

    init(scan: SavedSkinScan, repository: SkinScanRepositoryProtocol) {
        self.repository = repository
        self._viewModel = StateObject(wrappedValue: SkinScanDetailViewModel(scan: scan, repository: repository))
    }

    var body: some View {
        Group {
            switch viewModel.state {
            case .loaded(let scan):
                SkinLabsResultContent(
                    scan: scan,
                    previousScan: viewModel.previousScan,
                    comparison: viewModel.comparison,
                    comparisonState: viewModel.comparisonState,
                    saveState: .saved,
                    actualAge: nil,
                    facePresentation: viewModel.facePresentation,
                    regionAnchors: viewModel.regionAnchors,
                    visionState: viewModel.visionProcessingState,
                    selectedRegion: $viewModel.selectedRegion,
                    userID: nil,
                    isPastScan: true,
                    onRetrySave: {},
                    onStartScan: {},
                    onOpenHistory: { showsHistory = true },
                    onOpenComparison: { showsComparison = true },
                    onOpenRoutine: {},
                    onImageState: { viewModel.setImageState($0, improved: false) },
                    onPreviewState: { viewModel.setImageState($0, improved: true) }
                )
            case .idle, .loading:
                ZStack {
                    AIscendBackdrop()
                    SkinLabsLoadingPanel(title: "Loading past scan", detail: "Retrieving its images, metrics and preceding comparison.", symbol: "clock.arrow.circlepath")
                        .padding(AIscendTheme.Spacing.screenInset)
                }
            case .empty:
                ZStack {
                    AIscendBackdrop()
                    AIscendLabStatusCard(title: "Scan unavailable", detail: "This past scan is no longer available.", symbol: "doc.questionmark", accent: .sky)
                        .padding(AIscendTheme.Spacing.screenInset)
                }
            case .failed(let message):
                ZStack {
                    AIscendBackdrop()
                    AIscendLabStatusCard(title: "Past scan unavailable", detail: message, symbol: "exclamationmark.triangle.fill", accent: .dawn, actionTitle: "Try Again", action: { Task { await viewModel.load() } })
                        .padding(AIscendTheme.Spacing.screenInset)
                }
            }
        }
        .navigationTitle("Past Scan")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(role: .destructive) { confirmsDelete = true } label: {
                    Image(systemName: "trash")
                }
                .disabled(viewModel.isDeleting)
                .accessibilityLabel("Delete past scan")
            }
        }
        .confirmationDialog("Delete this past scan?", isPresented: $confirmsDelete, titleVisibility: .visible) {
            Button("Delete Scan", role: .destructive) {
                Task { if await viewModel.delete() { dismiss() } }
            }
            Button("Cancel", role: .cancel) {}
        }
        .navigationDestination(isPresented: $showsComparison) {
            if case .loaded(let current) = viewModel.state,
               let previous = viewModel.previousScan {
                SkinLabsComparisonDetailScreen(current: current, previous: previous)
            }
        }
        .navigationDestination(isPresented: $showsHistory) {
            SkinLabsHistoryScreen(repository: repository)
        }
        .task { await viewModel.load() }
    }
}

private struct SkinLabsComparisonDetailScreen: View {
    let current: SavedSkinScan
    let previous: SavedSkinScan

    private var comparison: SkinScanComparison? {
        SkinScanComparisonService().comparison(current: current, previous: previous)
    }

    var body: some View {
        ZStack {
            AIscendBackdrop()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    AIscendSectionHeader(
                        eyebrow: "Comparison detail",
                        title: "What changed",
                        subtitle: "\(previous.createdAt.formatted(date: .abbreviated, time: .omitted)) to \(current.createdAt.formatted(date: .abbreviated, time: .omitted))"
                    )
                    SkinLabsImprovementSection(comparison: comparison, onOpenComparison: nil)
                    if let comparison {
                        ForEach(comparison.metricComparisons) { item in
                            SkinLabsComparisonMetricRow(comparison: item)
                        }
                    } else {
                        AIscendLabStatusCard(
                            title: "Comparison unavailable",
                            detail: "These scans cannot be compared in chronological order.",
                            symbol: "arrow.left.arrow.right",
                            accent: .sky
                        )
                    }
                }
                .padding(AIscendTheme.Spacing.screenInset)
                .padding(.bottom, AIscendTheme.Spacing.xxLarge)
            }
        }
        .navigationTitle("Comparison")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct SkinLabsComparisonMetricRow: View {
    let comparison: SkinMetricComparison

    private var config: SkinMetricConfiguration {
        SkinMetricCatalog.configuration(for: comparison.metricType)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(spacing: AIscendTheme.Spacing.medium) {
                AIscendIconOrb(symbol: config.symbol, accent: comparison.status == .improved ? .mint : .sky, size: 44)
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                    Text(config.displayName).aiscendTextStyle(.cardTitle)
                    Label(SkinLabsPresentationService.changeDescription(comparison), systemImage: comparisonSymbol(comparison.status))
                        .aiscendTextStyle(.caption, color: comparisonColor(comparison.status))
                }
                Spacer()
                Text(comparison.status.rawValue.capitalized)
                    .aiscendTextStyle(.caption, color: comparisonColor(comparison.status))
            }
            SkinLabsFactRow(
                label: "Previous raw severity",
                value: comparison.previousRawSeverity.map { "\($0.formatted(.number.precision(.fractionLength(1)))) / 10" } ?? "Unavailable"
            )
            SkinLabsFactRow(
                label: "Current raw severity",
                value: comparison.currentRawSeverity.map { "\($0.formatted(.number.precision(.fractionLength(1)))) / 10" } ?? "Unavailable"
            )
            if let percentage = comparison.improvementPercentage, comparison.status != .notComparable {
                SkinLabsFactRow(label: "Relative improvement", value: "\(percentage.formatted(.number.precision(.fractionLength(1))))%")
            }
        }
        .padding(AIscendTheme.Spacing.medium)
        .aiscendPanel(.standard)
        .accessibilityElement(children: .combine)
    }
}

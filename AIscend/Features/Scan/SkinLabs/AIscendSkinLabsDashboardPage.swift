//
//  AIscendSkinLabsDashboardPage.swift
//  AIscend
//

import SwiftUI

struct AIscendSkinLabsDashboardPage: View {
    @StateObject private var viewModel: SkinLabsViewModel
    @State private var showsLatestResult = false
    @State private var showsHistory = false
    @State private var selectedHistoricalScan: SavedSkinScan?

    private let authenticatedUserUID: String?
    private let actualAge: Int?
    private let repository: SkinScanRepositoryProtocol
    private let onStartSkinScan: () -> Void

    init(
        authenticatedUserUID: String? = nil,
        actualAge: Int? = nil,
        repository: SkinScanRepositoryProtocol = FirestoreSkinScanRepository(),
        onStartSkinScan: @escaping () -> Void
    ) {
        self.authenticatedUserUID = authenticatedUserUID
        self.actualAge = actualAge
        self.repository = repository
        self.onStartSkinScan = onStartSkinScan
        self._viewModel = StateObject(wrappedValue: SkinLabsViewModel(repository: repository))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            SkinLabsIdentityHeader()
            stateContent
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("skin-labs-dashboard")
        .task { await viewModel.load() }
        .onReceive(NotificationCenter.default.publisher(for: .aiscendScanCompleted)) { notification in
            guard let record = notification.object as? PersistedScanRecord else { return }
            Task {
                await viewModel.accept(scanRecord: record, authenticatedUserUID: authenticatedUserUID)
                if viewModel.currentScan != nil { showsLatestResult = true }
            }
        }
        .fullScreenCover(isPresented: $showsLatestResult) {
            if let scan = viewModel.currentScan {
                SkinLabsResultFlowScreen(
                    scan: scan,
                    previousScan: viewModel.previousScan,
                    comparison: viewModel.comparison,
                    comparisonState: viewModel.comparisonState,
                    saveState: viewModel.saveState,
                    actualAge: actualAge,
                    facePresentation: viewModel.facePresentation,
                    regionAnchors: viewModel.regionAnchors,
                    visionState: viewModel.visionProcessingState,
                    repository: repository,
                    isPastScan: false,
                    onRetrySave: { Task { await viewModel.retrySave() } },
                    onStartScan: {
                        showsLatestResult = false
                        onStartSkinScan()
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
            SkinLabsEmptyState(onStartScan: onStartSkinScan)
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
            SkinLabsHomeSummary(
                scan: scan,
                previousScan: viewModel.previousScan,
                comparison: viewModel.comparison,
                actualAge: actualAge,
                onViewResult: { showsLatestResult = true },
                onStartScan: onStartSkinScan
            )
            SkinLabsHistoryPreview(
                scans: viewModel.history,
                onSelect: { selectedHistoricalScan = $0 },
                onOpenHistory: { showsHistory = true }
            )
        }
    }
}

struct AIscendSkinLabsRouteView: View {
    let authenticatedUserUID: String?
    let onStartSkinScan: () -> Void

    init(authenticatedUserUID: String? = nil, onStartSkinScan: @escaping () -> Void = {}) {
        self.authenticatedUserUID = authenticatedUserUID
        self.onStartSkinScan = onStartSkinScan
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
                        onStartSkinScan: onStartSkinScan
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

private struct SkinLabsResultFlowScreen: View {
    @Environment(\.dismiss) private var dismiss
    @State private var path: [SkinLabsFlowRoute] = []
    @State private var selectedRegion: FaceSkinRegion?

    let scan: SavedSkinScan
    let previousScan: SavedSkinScan?
    let comparison: SkinScanComparison?
    let comparisonState: SkinComparisonLoadState
    let saveState: SkinScanSaveState
    let actualAge: Int?
    let facePresentation: ProcessedFacePresentation?
    let regionAnchors: [SkinFaceRegionAnchor]
    let visionState: SkinVisionProcessingState
    let repository: SkinScanRepositoryProtocol
    let isPastScan: Bool
    let onRetrySave: () -> Void
    let onStartScan: () -> Void
    let onImageState: (SkinImageLoadingState) -> Void
    let onPreviewState: (SkinImageLoadingState) -> Void

    var body: some View {
        NavigationStack(path: $path) {
            SkinLabsResultContent(
                scan: scan,
                previousScan: previousScan,
                comparison: comparison,
                comparisonState: comparisonState,
                saveState: saveState,
                actualAge: actualAge,
                facePresentation: facePresentation,
                regionAnchors: regionAnchors,
                visionState: visionState,
                selectedRegion: $selectedRegion,
                isPastScan: isPastScan,
                onRetrySave: onRetrySave,
                onStartScan: onStartScan,
                onOpenHistory: { path.append(.history) },
                onOpenComparison: {
                    if let previousScan { path.append(.comparison(current: scan, previous: previousScan)) }
                },
                onImageState: onImageState,
                onPreviewState: onPreviewState
            )
            .navigationTitle(isPastScan ? "Past Scan" : "Skin Analysis")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Close") { dismiss() } }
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
    let scan: SavedSkinScan
    let previousScan: SavedSkinScan?
    let comparison: SkinScanComparison?
    let comparisonState: SkinComparisonLoadState
    let saveState: SkinScanSaveState
    let actualAge: Int?
    let facePresentation: ProcessedFacePresentation?
    let regionAnchors: [SkinFaceRegionAnchor]
    let visionState: SkinVisionProcessingState
    @Binding var selectedRegion: FaceSkinRegion?
    let isPastScan: Bool
    let onRetrySave: () -> Void
    let onStartScan: () -> Void
    let onOpenHistory: () -> Void
    let onOpenComparison: () -> Void
    let onImageState: (SkinImageLoadingState) -> Void
    let onPreviewState: (SkinImageLoadingState) -> Void

    private var visualRegions: [FaceRegionResult] {
        SkinRegionPresentationService.visualResults(from: scan.faceRegionResults)
    }

    var body: some View {
        ZStack {
            AIscendBackdrop()
            DashboardAmbientLayer()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    if isPastScan {
                        AIscendBadge(title: "Past scan", symbol: "clock.arrow.circlepath", style: .neutral)
                    }
                    SkinLabsFaceHero(
                        scan: scan,
                        saveState: saveState,
                        facePresentation: facePresentation,
                        regionAnchors: regionAnchors,
                        visionState: visionState,
                        comparison: comparison,
                        selectedRegion: $selectedRegion,
                        onImageState: onImageState
                    )
                    SkinLabsScoreSummary(scan: scan, actualAge: actualAge)
                    SkinLabsPrimaryConcern(scan: scan, comparison: comparison)
                    SkinLabsImprovementSection(
                        comparison: comparison,
                        onOpenComparison: previousScan == nil ? nil : onOpenComparison
                    )
                    SkinLabsImageRevealComparison(
                        originalURL: scan.originalImageURL,
                        previewURL: scan.improvedImageURL,
                        onOriginalState: onImageState,
                        onPreviewState: onPreviewState
                    )
                    SkinLabsConcernsSection(
                        metrics: SkinConcernRankingService().topConcerns(for: scan),
                        comparison: comparison
                    )
                    SkinLabsMetricBreakdown(metrics: scan.metrics, comparison: comparison)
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
                    Button(action: onOpenHistory) {
                        AIscendButtonLabel(title: "Open Scan History", leadingSymbol: "clock.arrow.circlepath", trailingSymbol: "arrow.right")
                    }
                    .buttonStyle(AIscendButtonStyle(variant: .secondary))
                    SkinLabsSaveStatus(state: saveState, onRetry: onRetrySave)
                    if !isPastScan {
                        Button(action: onStartScan) {
                            AIscendButtonLabel(title: "Run Another Scan", leadingSymbol: "camera.aperture", trailingSymbol: "arrow.right")
                        }
                        .buttonStyle(AIscendButtonStyle(variant: .primary))
                    }
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, AIscendTheme.Spacing.large)
                .padding(.bottom, AIscendTheme.Spacing.xxLarge)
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
                    isPastScan: true,
                    onRetrySave: {},
                    onStartScan: {},
                    onOpenHistory: { showsHistory = true },
                    onOpenComparison: { showsComparison = true },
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

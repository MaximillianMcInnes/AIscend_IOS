//
//  AIscendStyleDashboardView.swift
//  AIscend
//

import SwiftUI

@MainActor
struct AIscendStyleDashboardView: View {
    @StateObject private var viewModel: StyleRecommendationsViewModel
    @StateObject private var favorites: StyleFavoritesStore
    @State private var selectedColor: StyleColorSwatch?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let onStartScan: () -> Void
    private let loadsOnAppear: Bool

    init(onStartScan: @escaping () -> Void = {}) {
        _viewModel = StateObject(wrappedValue: StyleRecommendationsViewModel())
        _favorites = StateObject(wrappedValue: StyleFavoritesStore())
        self.onStartScan = onStartScan
        self.loadsOnAppear = true
    }

    init(
        viewModel: StyleRecommendationsViewModel,
        favorites: StyleFavoritesStore? = nil,
        onStartScan: @escaping () -> Void = {},
        loadsOnAppear: Bool = true
    ) {
        _viewModel = StateObject(wrappedValue: viewModel)
        _favorites = StateObject(wrappedValue: favorites ?? StyleFavoritesStore())
        self.onStartScan = onStartScan
        self.loadsOnAppear = loadsOnAppear
    }

    var body: some View {
        ZStack {
            AIscendBackdrop()
            DashboardAmbientLayer()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    AIscendLabCloseButton(label: "Close Style Profile")
                    header
                    stateContent

                    if let recommendations = viewModel.recommendations {
                        recommendationContent(recommendations)
                            .transition(.opacity.combined(with: .move(edge: .bottom)))
                    }
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, AIscendTheme.Spacing.large)
                .padding(.bottom, AIscendTheme.Layout.floatingTabBarClearance)
            }
            .refreshable { recalculate() }
        }
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(for: StyleDashboardDestination.self) { destination in
            if let recommendations = viewModel.recommendations {
                StyleDashboardDestinationView(
                    destination: destination,
                    recommendations: recommendations,
                    favorites: favorites,
                    mappingDiagnostics: viewModel.mappingDiagnostics,
                    latestScanDate: latestScanDate
                )
            }
        }
        .sheet(item: $selectedColor) { color in
            StyleColourDetailSheet(
                color: color,
                isSaved: favorites.contains(color: color),
                suitableNearFace: isSuitableNearFace(color),
                onToggleSaved: { favorites.toggle(color: color) }
            )
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
        .task {
            await favorites.load()
            if loadsOnAppear {
                await viewModel.load()
            }
            AnalyticsManager.logRaw(
                "style_screen_opened",
                parameters: ["state": analyticsState, "source_screen": "style"]
            )
        }
        .onReceive(NotificationCenter.default.publisher(for: .aiscendScanCompleted)) { _ in
            guard loadsOnAppear else { return }
            Task { await viewModel.load() }
        }
        .onDisappear { viewModel.cancel() }
        .animation(reduceMotion ? nil : AIscendTheme.Motion.soft, value: viewModel.state)
    }

    private var header: some View {
        DashboardGlassCard(tone: .hero) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.mediumLarge) {
                HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                        AIscendBadge(
                            title: viewModel.recommendations == nil ? "Style analysis" : "Based on your completed scan",
                            symbol: "paintpalette.fill",
                            style: .accent
                        )
                        Text("Your Colour Profile")
                            .font(.system(size: 34, weight: .bold))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)

                        if let recommendations = viewModel.recommendations {
                            Text(recommendations.season.primary)
                                .font(.system(size: 25, weight: .bold))
                                .foregroundStyle(AIscendTheme.Colors.accentGlow)
                            HStack(spacing: 6) {
                                Image(systemName: "checkmark.seal.fill")
                                Text("\(Int((recommendations.season.confidence * 100).rounded()))% match")
                            }
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(AIscendTheme.Colors.accentMint)
                        } else {
                            Text("A simpler home for your palette, outfits and personal style guidance.")
                                .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                        }
                    }
                    Spacer(minLength: 0)
                    AIscendIconOrb(symbol: "swatchpalette.fill", accent: .dawn, size: 58)
                }

                HStack(spacing: AIscendTheme.Spacing.small) {
                    AIscendBadge(title: latestScanDate, symbol: "calendar", style: .neutral)
                    Spacer(minLength: 4)
                    Button(action: recalculate) {
                        Label("Recalculate", systemImage: "arrow.clockwise")
                            .font(.system(size: 13, weight: .semibold))
                            .padding(.horizontal, 12)
                            .frame(height: 40)
                            .background(Capsule().fill(AIscendTheme.Colors.surfaceHighlight))
                    }
                    .buttonStyle(.plain)
                    .disabled(viewModel.isRefreshing || viewModel.latestScan == nil)
                    .opacity(viewModel.isRefreshing ? 0.55 : 1)
                    .accessibilityLabel("Refresh or recalculate colour profile")
                }
            }
        }
    }

    @ViewBuilder
    private var stateContent: some View {
        switch viewModel.state {
        case .idle where viewModel.recommendations == nil,
             .loading where viewModel.recommendations == nil:
            AIscendLabStatusCard(
                title: "Loading your colour profile",
                detail: "Checking your latest completed face scan and saved recommendation.",
                symbol: "arrow.triangle.2.circlepath",
                accent: .sky,
                isLoading: true
            )
        case .generating where viewModel.recommendations == nil:
            AIscendLabStatusCard(
                title: "Calculating your palette",
                detail: "Matching your undertone, depth, saturation and contrast with the clothing-colour catalogue.",
                symbol: "sparkles",
                accent: .dawn,
                isLoading: true
            )
        case .empty:
            emptyState
        case .error:
            failureState
        case .outdated:
            outdatedState
        default:
            if viewModel.isShowingCachedData {
                AIscendLabStatusCard(
                    title: "Showing your saved profile",
                    detail: "Your profile is ready while cloud sync completes.",
                    symbol: "internaldrive.fill",
                    accent: .mint,
                    isLoading: true
                )
            }
            if let message = viewModel.errorMessage {
                AIscendLabStatusCard(
                    title: "Cloud sync paused",
                    detail: message,
                    symbol: "icloud.slash.fill",
                    accent: .dawn
                )
            }
        }
    }

    private var emptyState: some View {
        DashboardGlassCard(tone: .premium) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                AIscendIconOrb(symbol: "viewfinder", accent: .mint, size: 52)
                Text("Complete or select a face scan")
                    .aiscendTextStyle(.sectionTitle)
                Text("Your colour profile is created only from a completed scan. Open the existing scan flow to capture one or choose a completed result.")
                    .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                Button(action: onStartScan) {
                    Label("Complete or select a scan", systemImage: "camera.viewfinder")
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
                .accessibilityHint("Opens the existing AIscend face scan flow")
            }
        }
    }

    private var failureState: some View {
        DashboardGlassCard(tone: .standard) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                AIscendIconOrb(symbol: "exclamationmark.triangle.fill", accent: .dawn, size: 50)
                Text("Recommendation generation failed").aiscendTextStyle(.sectionTitle)
                Text(viewModel.errorMessage ?? "We could not generate a colour profile from the completed scan.")
                    .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                Button(action: recalculate) {
                    Label("Try again", systemImage: "arrow.clockwise")
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
                Button(action: onStartScan) {
                    Label("Choose another scan", systemImage: "photo.on.rectangle")
                }
                .buttonStyle(AIscendButtonStyle(variant: .secondary))
            }
        }
    }

    private var outdatedState: some View {
        AIscendLabStatusCard(
            title: "A newer scan is available",
            detail: "The profile below belongs to an earlier scan. Recalculate to update every colour and outfit formula from your newest result.",
            symbol: "clock.badge.exclamationmark.fill",
            accent: .dawn
        )
    }

    @ViewBuilder
    private func recommendationContent(_ recommendations: StyleRecommendations) -> some View {
        StylePaletteSnapshot(
            recommendations: recommendations,
            onSelect: select
        )

        if !recommendations.explanation.warnings.isEmpty {
            NavigationLink(value: StyleDashboardDestination.profile) {
                StyleDashboardNotice(
                    title: "Profile note",
                    detail: "Some scan signals need context. Review the details in your profile.",
                    symbol: "exclamationmark.triangle.fill"
                )
            }
            .buttonStyle(.plain)
        }

        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            AIscendSectionHeader(
                eyebrow: "Your style",
                title: "Explore",
                subtitle: "Open one area at a time."
            )

            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: AIscendTheme.Spacing.small),
                    GridItem(.flexible(), spacing: AIscendTheme.Spacing.small)
                ],
                spacing: AIscendTheme.Spacing.small
            ) {
                ForEach(StyleDashboardDestination.allCases) { destination in
                    NavigationLink(value: destination) {
                        StyleDashboardSectionCard(
                            destination: destination,
                            count: destination.itemCount(
                                recommendations: recommendations,
                                savedColors: favorites.colors.count,
                                savedFormulas: favorites.formulas.count
                            )
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func select(_ color: StyleColorSwatch) {
        selectedColor = color
        AnalyticsManager.logRaw(
            "colour_selected",
            parameters: ["colour_id": color.id, "role": color.roles.first ?? "palette"]
        )
    }

    private func recalculate() {
        guard viewModel.latestScan != nil else { return }
        AnalyticsManager.logRaw(
            "style_recalculated",
            parameters: ["was_outdated": viewModel.isOutdated]
        )
        viewModel.refreshManually()
    }

    private func isSuitableNearFace(_ color: StyleColorSwatch) -> Bool {
        viewModel.recommendations?.palette.bestColors.contains { $0.id == color.id } == true
            && viewModel.recommendations?.palette.colorsToLimit.contains { $0.id == color.id } != true
    }

    private var latestScanDate: String {
        guard let date = viewModel.latestScan?.savedAt
            ?? viewModel.recommendations?.metadata.generatedAt
            ?? viewModel.phenotype?.createdAt
        else {
            return "No completed scan"
        }
        return "Latest scan \(Self.dateFormatter.string(from: date))"
    }

    private var analyticsState: String {
        switch viewModel.state {
        case .idle: "idle"
        case .loading: "loading"
        case .showingCache: "cached"
        case .generating: "generating"
        case .outdated: "outdated"
        case .ready: "available"
        case .empty: "no_scan"
        case .error: "failed"
        }
    }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter
    }()
}

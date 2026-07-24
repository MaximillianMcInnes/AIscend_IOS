//
//  AIscendStyleDashboardView.swift
//  AIscend
//

import SwiftUI

@MainActor
struct AIscendStyleDashboardView: View {
    @StateObject private var viewModel: StyleRecommendationsViewModel
    private let onStartScan: () -> Void

    init(onStartScan: @escaping () -> Void = {}) {
        _viewModel = StateObject(wrappedValue: StyleRecommendationsViewModel())
        self.onStartScan = onStartScan
    }

    init(
        viewModel: StyleRecommendationsViewModel,
        onStartScan: @escaping () -> Void = {}
    ) {
        _viewModel = StateObject(wrappedValue: viewModel)
        self.onStartScan = onStartScan
    }

    var body: some View {
        ZStack {
            AIscendBackdrop()
            DashboardAmbientLayer()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    AIscendLabCloseButton(label: "Close Style Profile")
                    heroCard
                    statusContent

                    if let phenotype = viewModel.phenotype,
                       let recommendations = viewModel.recommendations {
                        phenotypeCard(phenotype)
                        paletteCard(recommendations)
                        recommendationSection(
                            eyebrow: "Colour strategy",
                            title: "Best colours",
                            subtitle: "High-confidence shades to repeat near the face.",
                            symbol: "paintpalette.fill",
                            recommendations: recommendations.bestColors
                        )
                        recommendationSection(
                            eyebrow: "Use carefully",
                            title: "Colours to avoid",
                            subtitle: "These can still work, but usually need more deliberate balancing.",
                            symbol: "circle.slash.fill",
                            recommendations: recommendations.avoidColors
                        )
                        recommendationSection(
                            eyebrow: "Wardrobe",
                            title: "Clothing",
                            subtitle: "Silhouette, contrast, and fabric choices informed by the scan.",
                            symbol: "tshirt.fill",
                            recommendations: recommendations.clothing
                        )
                        recommendationSection(
                            eyebrow: "Grooming",
                            title: "Hairstyles",
                            subtitle: "Shape and texture guidance built around facial geometry.",
                            symbol: "comb.fill",
                            recommendations: recommendations.hairstyles
                        )
                        recommendationSection(
                            eyebrow: "Grooming",
                            title: "Facial hair",
                            subtitle: "Optional ways to support the lower third without hiding it.",
                            symbol: "mustache.fill",
                            recommendations: recommendations.facialHair
                        )
                        recommendationSection(
                            eyebrow: "Finishing",
                            title: "Accessories",
                            subtitle: "Frames, metals, and details that reinforce the palette.",
                            symbol: "eyeglasses",
                            recommendations: recommendations.accessories
                        )
                        recommendationSection(
                            eyebrow: "Presentation",
                            title: "Photography",
                            subtitle: "Lighting and background choices for a cleaner visual read.",
                            symbol: "camera.fill",
                            recommendations: recommendations.photography
                        )
                    }
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, AIscendTheme.Spacing.large)
                .padding(.bottom, AIscendTheme.Layout.floatingTabBarClearance)
            }
            .refreshable {
                viewModel.refreshManually()
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task {
            await viewModel.load()
        }
        .onReceive(NotificationCenter.default.publisher(for: .aiscendScanCompleted)) { _ in
            Task { await viewModel.load() }
        }
        .onDisappear {
            viewModel.cancel()
        }
    }

    private var heroCard: some View {
        DashboardGlassCard(tone: .hero) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.mediumLarge) {
                HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                        AIscendBadge(
                            title: "Based on your latest scan",
                            symbol: "checkmark.seal.fill",
                            style: .accent
                        )

                        Text("Your Style")
                            .font(.system(size: 34, weight: .bold))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)

                        Text(viewModel.recommendations?.summary ?? "A personal palette, wardrobe, grooming, and presentation profile generated from your latest completed scan.")
                            .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer(minLength: 0)
                    AIscendIconOrb(symbol: "sparkles.rectangle.stack.fill", accent: .dawn, size: 62)
                }

                HStack(spacing: AIscendTheme.Spacing.small) {
                    AIscendBadge(
                        title: latestScanDate,
                        symbol: "calendar",
                        style: .neutral
                    )

                    Spacer(minLength: 0)

                    Button(action: viewModel.refreshManually) {
                        Label("Refresh", systemImage: "arrow.clockwise")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            .padding(.horizontal, 13)
                            .frame(height: 38)
                            .background(Capsule().fill(AIscendTheme.Colors.surfaceHighlight))
                            .overlay(Capsule().stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .disabled(viewModel.isRefreshing || viewModel.latestScan == nil)
                    .opacity(viewModel.isRefreshing ? 0.55 : 1)
                    .accessibilityLabel("Refresh style recommendations")
                }
            }
        }
    }

    @ViewBuilder
    private var statusContent: some View {
        if viewModel.state == .loading && viewModel.recommendations == nil {
            AIscendLabStatusCard(
                title: "Loading your style profile",
                detail: "Checking the local cache, latest completed scan, and cloud profile.",
                symbol: "arrow.triangle.2.circlepath",
                accent: .sky,
                isLoading: true
            )
        } else if viewModel.state == .generating && viewModel.recommendations == nil {
            AIscendLabStatusCard(
                title: "Generating recommendations",
                detail: "Translating colouring and facial geometry into structured guidance.",
                symbol: "sparkles",
                accent: .dawn,
                isLoading: true
            )
        } else if viewModel.state == .empty {
            DashboardGlassCard(tone: .premium) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                    AIscendIconOrb(symbol: "viewfinder", accent: .mint, size: 50)
                    Text("Complete a facial scan to generate your personalised style profile.")
                        .aiscendTextStyle(.sectionTitle)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Only a successfully completed scan updates this page. Failed or cancelled scans leave your previous profile untouched.")
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)

                    Button(action: onStartScan) {
                        Label("Start face scan", systemImage: "camera.viewfinder")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(Color.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 50)
                            .background(
                                RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                                    .fill(AIscendTheme.Colors.accentPrimary)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Opens the existing facial scan flow")
                }
            }
        } else if viewModel.state == .error {
            AIscendLabStatusCard(
                title: "Style profile unavailable",
                detail: viewModel.errorMessage ?? "The latest scan data could not be translated into recommendations.",
                symbol: "exclamationmark.triangle.fill",
                accent: .dawn
            )
        } else {
            if viewModel.isShowingCachedData {
                AIscendLabStatusCard(
                    title: "Showing saved recommendations",
                    detail: "Your cached profile is ready while AIScend refreshes the cloud copy.",
                    symbol: "internaldrive.fill",
                    accent: .mint,
                    isLoading: true
                )
            }

            if let errorMessage = viewModel.errorMessage {
                AIscendLabStatusCard(
                    title: "Cloud refresh paused",
                    detail: errorMessage,
                    symbol: "icloud.slash.fill",
                    accent: .dawn
                )
            }
        }
    }

    private func phenotypeCard(_ phenotype: UserPhenotype) -> some View {
        DashboardGlassCard(tone: .standard) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                AIscendSectionHeader(
                    eyebrow: "Phenotype summary",
                    title: phenotype.hasStyleSignals ? "Your scan signals" : "Partial scan signals",
                    subtitle: phenotype.hasStyleSignals
                        ? "Only attributes present in the latest backend result are shown."
                        : "Available signals are used; missing fields do not block recommendations."
                )

                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 142), spacing: AIscendTheme.Spacing.small)],
                    spacing: AIscendTheme.Spacing.small
                ) {
                    ForEach(phenotypeSignals(phenotype), id: \.label) { signal in
                        StyleSignalTile(label: signal.label, value: signal.value, symbol: signal.symbol)
                    }
                }
            }
        }
    }

    private func paletteCard(_ recommendations: StyleRecommendations) -> some View {
        DashboardGlassCard(tone: .premium) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                AIscendSectionHeader(
                    eyebrow: "Colour palette",
                    title: "Wear these near the face",
                    subtitle: "A compact palette generated from the colouring signals in the latest scan."
                )

                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 92), spacing: AIscendTheme.Spacing.small)],
                    spacing: AIscendTheme.Spacing.medium
                ) {
                    ForEach(recommendations.paletteSwatches) { swatch in
                        StyleSwatchView(swatch: swatch)
                    }
                }
            }
        }
    }

    private func recommendationSection(
        eyebrow: String,
        title: String,
        subtitle: String,
        symbol: String,
        recommendations: [StyleRecommendationItem]
    ) -> some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                AIscendIconOrb(symbol: symbol, accent: .sky, size: 42)
                AIscendSectionHeader(eyebrow: eyebrow, title: title, subtitle: subtitle)
            }

            LazyVStack(spacing: AIscendTheme.Spacing.small) {
                ForEach(recommendations) { recommendation in
                    StyleRecommendationCard(recommendation: recommendation)
                }
            }
        }
    }

    private var latestScanDate: String {
        guard let date = viewModel.latestScan?.savedAt ?? viewModel.phenotype?.createdAt else {
            return "Awaiting scan"
        }
        return Self.scanDateFormatter.string(from: date)
    }

    private func phenotypeSignals(_ phenotype: UserPhenotype) -> [(label: String, value: String, symbol: String)] {
        [
            ("Season", phenotype.seasonalPalette, "leaf.fill"),
            ("Undertone", phenotype.undertone, "paintpalette.fill"),
            ("Contrast", phenotype.contrastLevel, "circle.lefthalf.filled"),
            ("Saturation", phenotype.saturationLevel, "slider.horizontal.3"),
            ("Face shape", phenotype.faceShape, "hexagon.fill"),
            ("Skin tone", phenotype.skinTone, "circle.fill"),
            ("Eyes", phenotype.eyeColor, "eye.fill"),
            ("Hair", phenotype.hairColor, "comb.fill"),
            ("Jaw", phenotype.jawDefinition, "triangle.bottomhalf.filled"),
            ("Cheekbones", phenotype.cheekboneProminence, "diamond.fill")
        ].compactMap { label, value, symbol in
            guard let value, !value.isEmpty else { return nil }
            return (label, value, symbol)
        }
    }

    private static let scanDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter
    }()
}

private struct StyleSignalTile: View {
    let label: String
    let value: String
    let symbol: String

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(AIscendTheme.Colors.accentGlow)
                .frame(width: 28, height: 28)
                .background(Circle().fill(AIscendTheme.Colors.surfaceHighlight))

            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                Text(value)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
                    .lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
        .padding(AIscendTheme.Spacing.small)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.56))
        )
        .accessibilityElement(children: .combine)
    }
}

private struct StyleSwatchView: View {
    let swatch: StyleColorSwatch

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                .fill(Color(hex: swatch.hex))
                .frame(height: 74)
                .overlay(
                    RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                        .stroke(Color.white.opacity(0.20), lineWidth: 1)
                )

            Text(swatch.name)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
                .lineLimit(2)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Colour swatch, \(swatch.name)")
    }
}

private struct StyleRecommendationCard: View {
    let recommendation: StyleRecommendationItem

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            HStack(alignment: .firstTextBaseline, spacing: AIscendTheme.Spacing.small) {
                Text(recommendation.title)
                    .aiscendTextStyle(.cardTitle)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Text(recommendation.priority.label)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(priorityColor)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(priorityColor.opacity(0.12)))
                    .overlay(Capsule().stroke(priorityColor.opacity(0.24), lineWidth: 1))
            }

            Text(recommendation.explanation)
                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            if let attribute = recommendation.relevantAttribute,
               !attribute.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Label(attribute, systemImage: "scope")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                    .lineLimit(2)
            }
        }
        .padding(AIscendTheme.Spacing.mediumLarge)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.extraLarge, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceMuted.opacity(0.76))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.extraLarge, style: .continuous)
                .stroke(priorityColor.opacity(0.18), lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
    }

    private var priorityColor: Color {
        switch recommendation.priority {
        case .high: AIscendTheme.Colors.accentMint
        case .medium: AIscendTheme.Colors.accentGlow
        case .low: AIscendTheme.Colors.textMuted
        }
    }
}

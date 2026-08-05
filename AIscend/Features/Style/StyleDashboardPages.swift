//
//  StyleDashboardPages.swift
//  AIscend
//

import SwiftUI

enum StyleDashboardDestination: String, CaseIterable, Hashable, Identifiable {
    case palette
    case outfits
    case colourCheck
    case guide
    case saved
    case profile

    var id: String { rawValue }

    var title: String {
        switch self {
        case .palette: "Palette"
        case .outfits: "Outfits"
        case .colourCheck: "Colour Check"
        case .guide: "Style Guide"
        case .saved: "Saved"
        case .profile: "Profile"
        }
    }

    var subtitle: String {
        switch self {
        case .palette: "Best, neutral and accent shades"
        case .outfits: "Ready-to-use combinations"
        case .colourCheck: "Test any colour"
        case .guide: "Contrast, prints and accessories"
        case .saved: "Your colours and looks"
        case .profile: "Why your palette works"
        }
    }

    var symbol: String {
        switch self {
        case .palette: "paintpalette.fill"
        case .outfits: "tshirt.fill"
        case .colourCheck: "eyedropper.halffull"
        case .guide: "book.pages.fill"
        case .saved: "bookmark.fill"
        case .profile: "person.crop.circle.fill"
        }
    }

    var tint: Color {
        switch self {
        case .palette: AIscendTheme.Colors.accentGlow
        case .outfits: AIscendTheme.Colors.accentMint
        case .colourCheck: AIscendTheme.Colors.accentCyan
        case .guide: AIscendTheme.Colors.accentAmber
        case .saved: AIscendTheme.Colors.error
        case .profile: AIscendTheme.Colors.textSecondary
        }
    }

    func itemCount(
        recommendations: StyleRecommendations,
        savedColors: Int,
        savedFormulas: Int
    ) -> String? {
        switch self {
        case .palette:
            let total = recommendations.palette.bestColors.count
                + recommendations.palette.bestNeutrals.count
                + recommendations.palette.accentColors.count
            return "\(total) colours"
        case .outfits:
            return "\(StyleOutfitFormulaBuilder.formulas(from: recommendations).count) formulas"
        case .colourCheck:
            return nil
        case .guide:
            return "5 topics"
        case .saved:
            return "\(savedColors + savedFormulas) items"
        case .profile:
            return "\(Int((recommendations.season.confidence * 100).rounded()))% match"
        }
    }
}

struct StyleDashboardSectionCard: View {
    let destination: StyleDashboardDestination
    let count: String?

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            HStack(alignment: .top) {
                Image(systemName: destination.symbol)
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(destination.tint)
                    .frame(width: 42, height: 42)
                    .background(
                        Circle()
                            .fill(destination.tint.opacity(0.12))
                    )

                Spacer(minLength: 4)

                Image(systemName: "arrow.up.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
            }

            Text(destination.title)
                .aiscendTextStyle(.cardTitle)

            Text(destination.subtitle)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)

            if let count {
                Text(count.uppercased())
                    .font(.system(size: 10, weight: .bold))
                    .tracking(0.7)
                    .foregroundStyle(destination.tint)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 148, alignment: .topLeading)
        .padding(AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceInteractive.opacity(0.76))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(destination.tint.opacity(0.14), lineWidth: 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens \(destination.title)")
    }
}

struct StylePaletteSnapshot: View {
    let recommendations: StyleRecommendations
    let onSelect: (StyleColorSwatch) -> Void

    private var previewColors: [StyleColorSwatch] {
        Array(recommendations.palette.bestColors.prefix(5))
    }

    var body: some View {
        DashboardGlassCard(tone: .premium) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("YOUR PALETTE")
                            .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.accentGlow)
                        Text("Start with these")
                            .aiscendTextStyle(.sectionTitle)
                    }

                    Spacer(minLength: 8)

                    NavigationLink(value: StyleDashboardDestination.palette) {
                        Label("See all", systemImage: "arrow.right")
                            .labelStyle(.titleAndIcon)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    }
                }

                HStack(spacing: AIscendTheme.Spacing.xSmall) {
                    ForEach(previewColors) { color in
                        Button { onSelect(color) } label: {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color(hex: color.hex))
                                .frame(maxWidth: .infinity)
                                .frame(height: 72)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .stroke(Color.white.opacity(0.22), lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(color.name), \(color.hex). Open details.")
                    }
                }

                Text(recommendations.outfitGuidance.nearFaceGuidance)
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    .lineLimit(2)
            }
        }
    }
}

struct StyleDashboardNotice: View {
    let title: String
    let detail: String
    let symbol: String

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.medium) {
            Image(systemName: symbol)
                .foregroundStyle(AIscendTheme.Colors.accentAmber)
                .frame(width: 40, height: 40)
                .background(Circle().fill(AIscendTheme.Colors.accentAmber.opacity(0.12)))

            VStack(alignment: .leading, spacing: 3) {
                Text(title).aiscendTextStyle(.cardTitle)
                Text(detail)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
            }

            Spacer(minLength: 4)

            Image(systemName: "chevron.right")
                .font(.caption.bold())
                .foregroundStyle(AIscendTheme.Colors.textMuted)
        }
        .padding(AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceMuted.opacity(0.82))
        )
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens profile details")
    }
}

@MainActor
struct StyleDashboardDestinationView: View {
    let destination: StyleDashboardDestination
    let recommendations: StyleRecommendations
    @ObservedObject var favorites: StyleFavoritesStore
    let mappingDiagnostics: PhenotypeMappingDiagnostics?
    let latestScanDate: String

    var body: some View {
        Group {
            switch destination {
            case .palette:
                StylePalettePage(recommendations: recommendations, favorites: favorites)
            case .outfits:
                StyleOutfitsPage(recommendations: recommendations, favorites: favorites)
            case .colourCheck:
                StyleColourCheckPage(recommendations: recommendations)
            case .guide:
                StyleGuidePage(recommendations: recommendations)
            case .saved:
                StyleSavedPage(recommendations: recommendations, favorites: favorites)
            case .profile:
                StyleProfilePage(
                    recommendations: recommendations,
                    mappingDiagnostics: mappingDiagnostics,
                    latestScanDate: latestScanDate
                )
            }
        }
        .task {
            AnalyticsManager.logRaw(
                "style_section_opened",
                parameters: ["section": destination.rawValue]
            )
        }
    }
}

private struct StylePageShell<Content: View>: View {
    let eyebrow: String
    let title: String
    let subtitle: String
    let content: Content

    init(
        eyebrow: String,
        title: String,
        subtitle: String,
        @ViewBuilder content: () -> Content
    ) {
        self.eyebrow = eyebrow
        self.title = title
        self.subtitle = subtitle
        self.content = content()
    }

    var body: some View {
        ZStack {
            AIscendBackdrop()
            DashboardAmbientLayer()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    AIscendSectionHeader(
                        eyebrow: eyebrow,
                        title: title,
                        subtitle: subtitle,
                        prominence: .hero
                    )
                    content
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, AIscendTheme.Spacing.medium)
                .padding(.bottom, AIscendTheme.Layout.floatingTabBarClearance)
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
    }
}

private enum StylePaletteSection: String, CaseIterable, Identifiable {
    case best = "Best"
    case neutrals = "Neutrals"
    case accents = "Accents"
    case limit = "Limit"

    var id: String { rawValue }
}

@MainActor
private struct StylePalettePage: View {
    let recommendations: StyleRecommendations
    @ObservedObject var favorites: StyleFavoritesStore
    @State private var section: StylePaletteSection = .best
    @State private var selectedColor: StyleColorSwatch?

    var body: some View {
        StylePageShell(
            eyebrow: "Colour wardrobe",
            title: "Your Palette",
            subtitle: "Choose a group to keep the list focused."
        ) {
            Picker("Palette group", selection: $section) {
                ForEach(StylePaletteSection.allCases) { section in
                    Text(section.rawValue).tag(section)
                }
            }
            .pickerStyle(.segmented)

            StyleSwatchGrid(
                title: sectionTitle,
                subtitle: sectionSubtitle,
                colors: colors,
                compact: section != .best,
                isFavorite: favorites.contains(color:),
                onSelect: { selectedColor = $0 }
            )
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
    }

    private var colors: [StyleColorSwatch] {
        switch section {
        case .best: recommendations.palette.bestColors
        case .neutrals: recommendations.palette.bestNeutrals
        case .accents: recommendations.palette.accentColors
        case .limit: recommendations.palette.colorsToLimit
        }
    }

    private var sectionTitle: String {
        switch section {
        case .best: "Best Colours"
        case .neutrals: "Best Neutrals"
        case .accents: "Accent Colours"
        case .limit: "Colours to Limit"
        }
    }

    private var sectionSubtitle: String {
        switch section {
        case .best: "Your strongest options, especially near the face."
        case .neutrals: "Reliable foundations for everyday outfits."
        case .accents: "Use one as the focal point of a look."
        case .limit: "Better away from the face or balanced with a best colour."
        }
    }

    private func isSuitableNearFace(_ color: StyleColorSwatch) -> Bool {
        recommendations.palette.bestColors.contains { $0.id == color.id }
            && !recommendations.palette.colorsToLimit.contains { $0.id == color.id }
    }
}

private enum StyleOutfitSection: String, CaseIterable, Identifiable {
    case formulas = "Formulas"
    case method = "How to wear"

    var id: String { rawValue }
}

@MainActor
private struct StyleOutfitsPage: View {
    let recommendations: StyleRecommendations
    @ObservedObject var favorites: StyleFavoritesStore
    @State private var section: StyleOutfitSection = .formulas

    private var formulas: [StyleOutfitFormula] {
        StyleOutfitFormulaBuilder.formulas(from: recommendations)
    }

    var body: some View {
        StylePageShell(
            eyebrow: "Practical combinations",
            title: "Outfits",
            subtitle: "Build a look from one repeatable formula."
        ) {
            Picker("Outfit section", selection: $section) {
                ForEach(StyleOutfitSection.allCases) { section in
                    Text(section.rawValue).tag(section)
                }
            }
            .pickerStyle(.segmented)

            if section == .formulas {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                    AIscendSectionHeader(
                        title: "Choose a formula",
                        subtitle: "Save the combinations you want to try."
                    )
                    ForEach(formulas) { formula in
                        StyleOutfitFormulaCard(
                            formula: formula,
                            isSaved: favorites.contains(formula: formula),
                            onToggleSaved: { favorites.toggle(formula: formula) }
                        )
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                    AIscendSectionHeader(
                        title: "The simple method",
                        subtitle: "Three rules are enough to get started."
                    )
                    StyleGuidanceCard(
                        title: "Start with a neutral",
                        text: "Use one of your best neutrals as the largest part of the outfit.",
                        symbol: "circle.fill"
                    )
                    StyleGuidanceCard(
                        title: "Match your contrast",
                        text: "Aim for \(recommendations.outfitGuidance.preferredContrast) separation between your main pieces.",
                        symbol: "circle.lefthalf.filled"
                    )
                    StyleGuidanceCard(
                        title: "Add one focal colour",
                        text: "Choose a best or accent colour for the piece you want noticed first.",
                        symbol: "sparkles"
                    )
                }
            }
        }
    }
}

private struct StyleColourCheckPage: View {
    let recommendations: StyleRecommendations

    var body: some View {
        StylePageShell(
            eyebrow: "Colour tool",
            title: "Colour Check",
            subtitle: "Test one shade before you buy or wear it."
        ) {
            StyleColourExplorer(recommendations: recommendations)
        }
    }
}

private enum StyleGuideSection: String, CaseIterable, Identifiable {
    case clothing = "Clothing"
    case details = "Details"

    var id: String { rawValue }
}

private struct StyleGuidePage: View {
    let recommendations: StyleRecommendations
    @State private var section: StyleGuideSection = .clothing

    var body: some View {
        StylePageShell(
            eyebrow: "Personal playbook",
            title: "Style Guide",
            subtitle: "Short guidance for the part of your look you are choosing."
        ) {
            Picker("Guide section", selection: $section) {
                ForEach(StyleGuideSection.allCases) { section in
                    Text(section.rawValue).tag(section)
                }
            }
            .pickerStyle(.segmented)

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                if section == .clothing {
                    StyleGuidanceCard(
                        title: "Near your face",
                        text: recommendations.outfitGuidance.nearFaceGuidance,
                        symbol: "person.crop.circle"
                    )
                    StyleGuidanceCard(
                        title: "Contrast",
                        text: "Your preferred contrast is \(recommendations.outfitGuidance.preferredContrast). Keep that level of separation between the largest garments.",
                        symbol: "circle.lefthalf.filled"
                    )
                    StyleGuidanceCard(
                        title: "Patterns and prints",
                        text: recommendations.outfitGuidance.printGuidance,
                        symbol: "circle.grid.cross.fill"
                    )
                } else {
                    StyleGuidanceCard(
                        title: "Metals and hardware",
                        text: metalGuidance,
                        symbol: "sparkle"
                    )
                    StyleGuidanceCard(
                        title: "Colours to limit",
                        text: limitedColorGuidance,
                        symbol: "circle.slash.fill"
                    )
                }
            }
        }
    }

    private var metalGuidance: String {
        let metals = recommendations.palette.metalColors.map(\.name).joined(separator: ", ")
        return metals.isEmpty
            ? "Repeat your palette temperature in jewellery, frames, watches and hardware."
            : "Prioritise \(metals) in jewellery, frames, watches and hardware."
    }

    private var limitedColorGuidance: String {
        let names = recommendations.palette.colorsToLimit.map(\.name).joined(separator: ", ")
        return names.isEmpty
            ? "No specific limits were found. Keep your outfit aligned with your recommended contrast."
            : "Use \(names) away from the face or pair them with one of your best colours."
    }
}

private enum StyleSavedSection: String, CaseIterable, Identifiable {
    case colours = "Colours"
    case outfits = "Outfits"

    var id: String { rawValue }
}

@MainActor
private struct StyleSavedPage: View {
    let recommendations: StyleRecommendations
    @ObservedObject var favorites: StyleFavoritesStore
    @State private var section: StyleSavedSection = .colours
    @State private var selectedColor: StyleColorSwatch?

    var body: some View {
        StylePageShell(
            eyebrow: "Your collection",
            title: "Saved",
            subtitle: "Keep only the ideas you want to use again."
        ) {
            Picker("Saved section", selection: $section) {
                ForEach(StyleSavedSection.allCases) { section in
                    Text(section.rawValue).tag(section)
                }
            }
            .pickerStyle(.segmented)

            if section == .colours {
                if favorites.colors.isEmpty {
                    emptyState(
                        title: "No saved colours yet",
                        detail: "Open your Palette and tap a colour to save it.",
                        symbol: "paintpalette"
                    )
                } else {
                    StyleSwatchGrid(
                        title: "Saved Colours",
                        subtitle: "Tap a colour to view or remove it.",
                        colors: favorites.colors,
                        compact: true,
                        isFavorite: { _ in true },
                        onSelect: { selectedColor = $0 }
                    )
                }
            } else if favorites.formulas.isEmpty {
                emptyState(
                    title: "No saved outfits yet",
                    detail: "Open Outfits and bookmark a formula you want to try.",
                    symbol: "tshirt"
                )
            } else {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                    AIscendSectionHeader(title: "Saved Outfits")
                    ForEach(favorites.formulas) { formula in
                        StyleOutfitFormulaCard(
                            formula: formula,
                            isSaved: true,
                            onToggleSaved: { favorites.toggle(formula: formula) }
                        )
                    }
                }
            }

            if let message = favorites.syncMessage {
                Label(message, systemImage: "icloud.slash")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentAmber)
            }
        }
        .sheet(item: $selectedColor) { color in
            StyleColourDetailSheet(
                color: color,
                isSaved: true,
                suitableNearFace: isSuitableNearFace(color),
                onToggleSaved: { favorites.toggle(color: color) }
            )
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
    }

    private func emptyState(title: String, detail: String, symbol: String) -> some View {
        DashboardGlassCard(tone: .subtle) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                Image(systemName: symbol)
                    .font(.title2)
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                Text(title).aiscendTextStyle(.cardTitle)
                Text(detail)
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
            }
        }
    }

    private func isSuitableNearFace(_ color: StyleColorSwatch) -> Bool {
        recommendations.palette.bestColors.contains { $0.id == color.id }
            && !recommendations.palette.colorsToLimit.contains { $0.id == color.id }
    }
}

private struct StyleProfilePage: View {
    let recommendations: StyleRecommendations
    let mappingDiagnostics: PhenotypeMappingDiagnostics?
    let latestScanDate: String

    var body: some View {
        StylePageShell(
            eyebrow: "Your analysis",
            title: "Style Profile",
            subtitle: "\(recommendations.season.primary) · \(Int((recommendations.season.confidence * 100).rounded()))% match"
        ) {
            DashboardGlassCard(tone: .premium) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                    Label(latestScanDate, systemImage: "calendar")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentMint)
                    Text(recommendations.explanation.summary)
                        .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                }
            }

            StyleProfileOverview(recommendations: recommendations)

            StyleExpandableSection(
                title: "Why it works",
                symbol: "sparkles",
                items: recommendations.explanation.whyItWorks
            )

            if !recommendations.explanation.warnings.isEmpty {
                StyleExpandableSection(
                    title: "Profile notes",
                    symbol: "exclamationmark.triangle.fill",
                    items: recommendations.explanation.warnings.map(userFacingWarning)
                )
            }

            StyleExpandableSection(
                title: "How it was calculated",
                symbol: "function",
                items: [
                    "AIscend maps completed-scan signals for undertone, depth, saturation and contrast to a seasonal clothing palette.",
                    "Missing inputs reduce confidence instead of inventing values."
                ]
            )

            #if DEBUG
            if let mappingDiagnostics {
                StyleExpandableSection(
                    title: "Diagnostics · DEBUG",
                    symbol: "wrench.and.screwdriver.fill",
                    items: [
                        "Source scan: \(mappingDiagnostics.sourceScanID)",
                        "Engine: \(recommendations.metadata.engineVersion)",
                        "Fields used: \(mappingDiagnostics.fieldsUsed.joined(separator: ", "))",
                        "Ignored: \(mappingDiagnostics.ignoredFields.isEmpty ? "None" : mappingDiagnostics.ignoredFields.joined(separator: ", "))",
                        "Inferred: \(mappingDiagnostics.inferredValues.isEmpty ? "None" : mappingDiagnostics.inferredValues.joined(separator: ", "))"
                    ]
                )
            }
            #endif
        }
    }

    private func userFacingWarning(_ warning: String) -> String {
        [
            ("skin_rgb", "skin colour sample"),
            ("hair_rgb", "hair colour sample"),
            ("eye_rgb", "eye colour sample"),
            ("brow_rgb", "eyebrow colour sample"),
            ("lip_rgb", "lip colour sample")
        ].reduce(warning) { text, replacement in
            text.replacingOccurrences(of: replacement.0, with: replacement.1)
        }
    }
}

private struct StyleExpandableSection: View {
    let title: String
    let symbol: String
    let items: [String]
    @State private var isExpanded = false

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
                        Circle()
                            .fill(AIscendTheme.Colors.accentGlow)
                            .frame(width: 5, height: 5)
                            .padding(.top, 7)
                        Text(item)
                            .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    }
                }
            }
            .padding(.top, AIscendTheme.Spacing.medium)
        } label: {
            Label(title, systemImage: symbol)
                .aiscendTextStyle(.cardTitle)
        }
        .tint(AIscendTheme.Colors.accentGlow)
        .padding(AIscendTheme.Spacing.mediumLarge)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceMuted.opacity(0.78))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }
}

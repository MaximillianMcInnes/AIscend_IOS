//
//  StyleComponents.swift
//  AIscend
//

import SwiftUI

#if canImport(UIKit)
import UIKit
#endif

struct StyleProfileOverview: View {
    let recommendations: StyleRecommendations

    var body: some View {
        DashboardGlassCard(tone: .standard) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                AIscendSectionHeader(
                    eyebrow: "Profile overview",
                    title: "Your colour dimensions",
                    subtitle: "The characteristics used to select and balance your palette."
                )
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 132), spacing: AIscendTheme.Spacing.small)],
                    spacing: AIscendTheme.Spacing.small
                ) {
                    tile("Undertone", recommendations.profile.undertone, "thermometer.medium")
                    tile("Skin depth", recommendations.profile.depth, "circle.lefthalf.filled")
                    tile("Saturation", recommendations.profile.saturation, "drop.degreesign.fill")
                    tile("Contrast", recommendations.profile.contrast, "circle.righthalf.filled")
                    tile("Season", recommendations.season.primary, "leaf.fill")
                    if let closest = recommendations.season.closestMissingSeason {
                        tile("Closest missing season", closest, "arrow.triangle.branch")
                    }
                }
            }
        }
    }

    private func tile(_ label: String, _ value: String, _ symbol: String) -> some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            Image(systemName: symbol)
                .foregroundStyle(AIscendTheme.Colors.accentGlow)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(label).aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                Text(value.capitalized).aiscendTextStyle(.cardTitle)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
        .padding(AIscendTheme.Spacing.small)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.55))
        )
        .accessibilityElement(children: .combine)
    }
}

struct StyleSwatchGrid: View {
    let title: String
    let subtitle: String
    let colors: [StyleColorSwatch]
    let compact: Bool
    let isFavorite: (StyleColorSwatch) -> Bool
    let onSelect: (StyleColorSwatch) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            AIscendSectionHeader(eyebrow: "Your palette", title: title, subtitle: subtitle)
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: compact ? 104 : 138), spacing: AIscendTheme.Spacing.small)],
                spacing: AIscendTheme.Spacing.small
            ) {
                ForEach(colors) { color in
                    Button { onSelect(color) } label: {
                        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                            ZStack(alignment: .topTrailing) {
                                RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                                    .fill(Color(hex: color.hex))
                                    .frame(height: compact ? 68 : 94)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                                            .stroke(Color.white.opacity(0.24), lineWidth: 1)
                                    )
                                if isFavorite(color) {
                                    Image(systemName: "heart.fill")
                                        .font(.caption)
                                        .foregroundStyle(.white)
                                        .padding(7)
                                        .background(Circle().fill(Color.black.opacity(0.38)))
                                        .padding(6)
                                }
                            }
                            Text(color.name)
                                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
                                .lineLimit(2)
                            Text(color.hex)
                                .font(.system(size: 11, weight: .medium, design: .monospaced))
                                .foregroundStyle(AIscendTheme.Colors.textMuted)
                            if !compact {
                                Text(color.roles.first?.capitalized ?? "Palette")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                        .background(
                            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                                .fill(AIscendTheme.Colors.surfaceMuted.opacity(0.65))
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(
                        "\(color.name), \(color.hex), role \(color.roles.joined(separator: ", ")). Tap for explanation."
                    )
                    .accessibilityValue(isFavorite(color) ? "Saved to favourites" : "Not saved")
                }
            }
        }
    }
}

struct StyleOutfitFormulaCard: View {
    let formula: StyleOutfitFormula
    let isSaved: Bool
    let onToggleSaved: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(formula.title).aiscendTextStyle(.cardTitle)
                    Text(formula.explanation)
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Button(action: onToggleSaved) {
                    Label(
                        isSaved ? "Remove" : "Save",
                        systemImage: isSaved ? "bookmark.fill" : "bookmark"
                    )
                    .labelStyle(.iconOnly)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(AIscendTheme.Colors.surfaceHighlight))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isSaved ? "Remove outfit formula from favourites" : "Save outfit formula")
            }
            HStack(spacing: 7) {
                ForEach(formula.pieces) { piece in
                    VStack(alignment: .leading, spacing: 5) {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color(hex: piece.color.hex))
                            .frame(height: 50)
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(Color.white.opacity(0.2), lineWidth: 1)
                            )
                        Text(piece.garment)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            .lineLimit(2)
                        Text(piece.color.name)
                            .font(.system(size: 10))
                            .foregroundStyle(AIscendTheme.Colors.textMuted)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("\(piece.garment): \(piece.color.name), \(piece.color.hex)")
                }
            }
        }
        .padding(AIscendTheme.Spacing.mediumLarge)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.extraLarge, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceMuted.opacity(0.72))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.extraLarge, style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }
}

struct StyleColourDetailSheet: View {
    let color: StyleColorSwatch
    let suitableNearFace: Bool
    let onToggleSaved: () -> Void
    @State private var isSaved: Bool
    @Environment(\.dismiss) private var dismiss

    init(
        color: StyleColorSwatch,
        isSaved: Bool,
        suitableNearFace: Bool,
        onToggleSaved: @escaping () -> Void
    ) {
        self.color = color
        self.suitableNearFace = suitableNearFace
        self.onToggleSaved = onToggleSaved
        _isSaved = State(initialValue: isSaved)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AIscendBackdrop()
                ScrollView {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                        RoundedRectangle(cornerRadius: AIscendTheme.Radius.extraLarge, style: .continuous)
                            .fill(Color(hex: color.hex))
                            .frame(height: 220)
                            .overlay(alignment: .bottomLeading) {
                                Text(color.name)
                                    .font(.system(size: 28, weight: .bold))
                                    .foregroundStyle(StyleColorScience.lightness(ofHex: color.hex) ?? 50 > 58 ? Color.black : Color.white)
                                    .padding()
                            }
                            .accessibilityLabel("Large colour swatch, \(color.name), \(color.hex)")

                        LazyVGrid(
                            columns: [GridItem(.adaptive(minimum: 130), spacing: 10)],
                            spacing: 10
                        ) {
                            detail("Hex", color.hex)
                            detail("Family", color.family)
                            detail("Temperature", color.temperature)
                            detail("Value", color.value)
                            detail("Chroma", color.chroma)
                            detail("Near the face", suitableNearFace ? "Recommended" : "Use with care")
                        }

                        guidance("Why it suits you", color.reason, "sparkles")
                        guidance("Recommended uses", uses, "tshirt.fill")

                        Button {
                            isSaved.toggle()
                            onToggleSaved()
                        } label: {
                            Label(
                                isSaved ? "Remove from favourites" : "Save to favourites",
                                systemImage: isSaved ? "heart.slash.fill" : "heart.fill"
                            )
                        }
                        .buttonStyle(AIscendButtonStyle(variant: .primary))
                    }
                    .padding(AIscendTheme.Spacing.screenInset)
                    .padding(.bottom, 32)
                }
            }
            .navigationTitle("Colour Details")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private var uses: String {
        let roleText = color.roles.map(\.capitalized).joined(separator: ", ")
        return suitableNearFace
            ? "\(roleText). Strong for tops, knitwear, scarves, jackets, frames or accessories near the face."
            : "\(roleText). Prefer trousers, shoes, bags or smaller accents, balanced with a recommended near-face colour."
    }

    private func detail(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
            Text(value.capitalized).aiscendTextStyle(.cardTitle)
        }
        .frame(maxWidth: .infinity, minHeight: 62, alignment: .leading)
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 14).fill(AIscendTheme.Colors.surfaceMuted))
        .accessibilityElement(children: .combine)
    }

    private func guidance(_ title: String, _ text: String, _ symbol: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: symbol).aiscendTextStyle(.cardTitle)
            Text(text).aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
        }
    }
}

struct StyleGuidanceCard: View {
    let title: String
    let text: String
    let symbol: String

    var body: some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
            AIscendIconOrb(symbol: symbol, accent: .sky, size: 40)
            VStack(alignment: .leading, spacing: 5) {
                Text(title).aiscendTextStyle(.cardTitle)
                Text(text)
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(AIscendTheme.Spacing.mediumLarge)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.extraLarge, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceMuted.opacity(0.72))
        )
        .accessibilityElement(children: .combine)
    }
}

struct StyleColourExplorer: View {
    let recommendations: StyleRecommendations
    @State private var hex = "#2F6FD6"
    @State private var pickerColor = Color(hex: "#2F6FD6")
    @State private var result: StyleColourExplorerResult?
    @State private var errorMessage: String?

    var body: some View {
        DashboardGlassCard(tone: .premium) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                AIscendSectionHeader(
                    eyebrow: "Explore colour",
                    title: "Will this colour work?",
                    subtitle: "Compare any colour with your profile using deterministic LAB/LCH distance and palette rules."
                )
                HStack(spacing: 10) {
                    TextField("#RRGGBB", text: $hex)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .font(.system(.body, design: .monospaced))
                        .padding(.horizontal, 14)
                        .frame(height: 50)
                        .background(RoundedRectangle(cornerRadius: 14).fill(AIscendTheme.Colors.surfaceMuted))
                        .accessibilityLabel("Hex colour value")
                    ColorPicker("Choose colour", selection: $pickerColor, supportsOpacity: false)
                        .labelsHidden()
                        .frame(width: 50, height: 50)
                        .accessibilityLabel("Choose a colour")
                }
                .onChange(of: pickerColor) { _, newValue in
                    if let selectedHex = newValue.styleHex {
                        hex = selectedHex
                    }
                }

                Button {
                    compare()
                } label: {
                    Label("Compare with my profile", systemImage: "scale.3d")
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))

                if let errorMessage {
                    Label(errorMessage, systemImage: "exclamationmark.circle.fill")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(AIscendTheme.Colors.accentAmber)
                }
                if let result {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: result.rating.symbol)
                            .font(.title2)
                            .foregroundStyle(ratingColor(result.rating))
                        VStack(alignment: .leading, spacing: 6) {
                            Text(result.rating.title).aiscendTextStyle(.sectionTitle)
                            Text(result.explanation)
                                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                            HStack(spacing: 8) {
                                Circle().fill(Color(hex: result.nearestAlternative.hex)).frame(width: 24, height: 24)
                                Text("Try \(result.nearestAlternative.name) (\(result.nearestAlternative.hex))")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            }
                            .accessibilityElement(children: .combine)
                            .accessibilityLabel(
                                "Nearest more flattering alternative: \(result.nearestAlternative.name), \(result.nearestAlternative.hex)"
                            )
                        }
                    }
                    .padding(14)
                    .background(RoundedRectangle(cornerRadius: 16).fill(AIscendTheme.Colors.surfaceHighlight))
                    .accessibilityElement(children: .contain)
                }
            }
        }
    }

    private func compare() {
        do {
            result = try StyleColourExplorerService().evaluate(hex: hex, recommendations: recommendations)
            errorMessage = nil
            if let result {
                AnalyticsManager.logRaw(
                    "colour_explorer_used",
                    parameters: ["rating": result.rating.rawValue, "season": recommendations.season.primary]
                )
            }
        } catch {
            result = nil
            errorMessage = error.localizedDescription
        }
    }

    private func ratingColor(_ rating: StyleColourCompatibilityRating) -> Color {
        switch rating {
        case .excellent: AIscendTheme.Colors.accentMint
        case .good: AIscendTheme.Colors.accentGlow
        case .workable: AIscendTheme.Colors.accentAmber
        case .difficult: AIscendTheme.Colors.error
        }
    }
}

private extension Color {
    var styleHex: String? {
        #if canImport(UIKit)
        let color = UIColor(self)
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        guard color.getRed(&red, green: &green, blue: &blue, alpha: &alpha) else { return nil }
        return String(
            format: "#%02X%02X%02X",
            Int(round(red * 255)),
            Int(round(green * 255)),
            Int(round(blue * 255))
        )
        #else
        return nil
        #endif
    }
}

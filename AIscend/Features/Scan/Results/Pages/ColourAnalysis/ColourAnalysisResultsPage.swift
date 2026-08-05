//
//  ColourAnalysisResultsPage.swift
//  AIscend
//

import SwiftUI

struct ColourAnalysisResultsPage: View {
    private let analysis: ColourAnalysis?
    private let isPaid: Bool
    private let step: Int
    private let total: Int
    private let goNext: () -> Void
    private let onUpgrade: () -> Void

    init(analysis: ColourAnalysis?, isPaid: Bool, step: Int, total: Int, goNext: @escaping () -> Void, onUpgrade: @escaping () -> Void) {
        self.analysis = analysis
        self.isPaid = isPaid
        self.step = step
        self.total = total
        self.goNext = goNext
        self.onUpgrade = onUpgrade
    }

    var body: some View {
        ResultsFullscreenShell(
            title: "Colour Analysis",
            subtitle: "Observed colouring and captured-image samples",
            step: step,
            total: total,
            topRight: { ScanResultsAccessPill(isPaid: isPaid, onUpgrade: onUpgrade) },
            bottomCTA: { ResultsNextButton(title: "Continue", systemImage: "arrow.right", action: goNext) }
        ) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                ResultsAnimatedPageHero(
                    title: "Your colour read",
                    copy: "These values describe colours observed in this image. Lighting and camera processing can change the samples; they do not indicate ethnicity.",
                    systemImage: "paintpalette.fill",
                    score: nil
                )
                .resultsCardEntrance(index: 0)

                if !classificationMetrics.isEmpty {
                    ResultsAuroraPanel(intensity: .standard, cornerRadius: 28) {
                        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                            Text("Colour characteristics")
                                .aiscendTextStyle(.sectionTitle, color: AIscendTheme.Colors.textPrimary)

                            ForEach(classificationMetrics) { metric in
                                ResultsTraitRow(label: metric.title, value: metric.value, status: .neutral) {
                                    ResultsMetricExplanation(metric: metric)
                                }
                            }
                        }
                    }
                    .resultsCardEntrance(index: 1)
                }

                if !swatches.isEmpty {
                    ColourSwatchPanel(swatches: swatches)
                        .resultsCardEntrance(index: 2)
                }

                if !stylingImplications.isEmpty {
                    ResultsAuroraPanel(intensity: .quiet, cornerRadius: 28) {
                        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                            Text("Styling implications")
                                .aiscendTextStyle(.sectionTitle, color: AIscendTheme.Colors.textPrimary)

                            ForEach(stylingImplications, id: \.self) { implication in
                                Label(implication, systemImage: "sparkles")
                                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                            }
                        }
                    }
                    .resultsCardEntrance(index: 3)
                }
            }
        }
    }

    private var classificationMetrics: [PageOwnedMetric] {
        guard let analysis else { return [] }
        let entries: [(String, String, String?, String)] = [
            ("skin_tone", "Skin tone", analysis.skinTone, "The broad visible lightness range of the sampled skin region."),
            ("undertone", "Undertone", analysis.undertone, "The warm, cool, or neutral tendency inferred from the sampled skin colour."),
            ("skin_saturation", "Saturation", analysis.skinSaturation, "The observed intensity or mutedness of the sampled colouring."),
            ("contrast", "Contrast", analysis.contrast, "The visible difference between sampled skin, hair, eyes, and brows."),
            ("seasonal_colour", "Seasonal colour", analysis.seasonalColour, "A styling-oriented palette label derived from the observed colour relationship."),
            ("hair_colour", "Hair colour", analysis.hairColour, "The broad hair colour observed in the captured image.")
        ]
        return entries.compactMap { id, title, value, explanation in
            guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { return nil }
            return PageOwnedMetric(
                id: id,
                section: "Colour characteristics",
                title: title,
                value: value,
                technicalValue: nil,
                explanation: explanation,
                measurementExplanation: "The backend samples relevant pixels from the scan image and classifies the resulting colour under the captured lighting.",
                supported: true,
                unsupportedReason: nil,
                details: [],
                technicalNumber: nil
            )
        }
    }

    private var swatches: [ColourSampleSwatch] {
        guard let samples = analysis?.samples else { return [] }
        let order = ["skin_rgb", "hair_rgb", "eye_rgb", "brow_rgb"]
        return order.compactMap { key in
            guard let values = samples[key], values.count >= 3 else { return nil }
            return ColourSampleSwatch(
                id: key,
                title: ScanDisplayNameFormatter.displayName(for: key.replacingOccurrences(of: "_rgb", with: "")),
                red: values[0],
                green: values[1],
                blue: values[2]
            )
        }
    }

    private var stylingImplications: [String] {
        guard let analysis else { return [] }
        var output: [String] = []
        if let season = analysis.seasonalColour, !season.isEmpty {
            output.append("Use the \(season) palette as a starting point and verify colours in neutral daylight.")
        }
        if let contrast = analysis.contrast?.lowercased(), !contrast.isEmpty {
            output.append(contrast.contains("low")
                ? "Lower-contrast combinations may echo the observed feature contrast more closely."
                : "Clearer light-to-dark separation may echo the observed feature contrast more closely.")
        }
        if let saturation = analysis.skinSaturation?.lowercased(), saturation.contains("muted") {
            output.append("Muted colours may coordinate more naturally than highly saturated accents.")
        }
        return output
    }
}

private struct ColourSampleSwatch: Identifiable {
    let id: String
    let title: String
    let red: Double
    let green: Double
    let blue: Double

    var colour: Color {
        Color(
            red: min(max(red / 255, 0), 1),
            green: min(max(green / 255, 0), 1),
            blue: min(max(blue / 255, 0), 1)
        )
    }

    var rgbLabel: String {
        "RGB \(Int(red.rounded())), \(Int(green.rounded())), \(Int(blue.rounded()))"
    }
}

private struct ColourSwatchPanel: View {
    let swatches: [ColourSampleSwatch]

    private let columns = [GridItem(.adaptive(minimum: 138), spacing: AIscendTheme.Spacing.small)]

    var body: some View {
        ResultsAuroraPanel(intensity: .standard, cornerRadius: 28) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                Text("Captured colour samples")
                    .aiscendTextStyle(.sectionTitle, color: AIscendTheme.Colors.textPrimary)

                LazyVGrid(columns: columns, spacing: AIscendTheme.Spacing.small) {
                    ForEach(Array(swatches.enumerated()), id: \.element.id) { index, swatch in
                        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .fill(swatch.colour)
                                .frame(height: 74)
                                .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color.white.opacity(0.18), lineWidth: 1))

                            Text(swatch.title)
                                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
                            Text(swatch.rgbLabel)
                                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                                .monospacedDigit()
                        }
                        .padding(AIscendTheme.Spacing.small)
                        .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .resultsCardEntrance(index: index, verticalOffset: 10)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(swatch.title) sample, \(swatch.rgbLabel)")
                    }
                }
            }
        }
    }
}

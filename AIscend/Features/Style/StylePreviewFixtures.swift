//
//  StylePreviewFixtures.swift
//  AIscend
//

#if DEBUG
import Foundation
import SwiftUI

enum StylePreviewFixtures {
    static func phenotype(for season: StyleSeasonID) -> UserPhenotype {
        UserPhenotype(
            id: "preview-\(season.rawValue)",
            scanId: "preview-scan",
            createdAt: Date(timeIntervalSince1970: 1_780_000_000),
            skinTone: season.expectedValue,
            undertone: season.expectedTemperature,
            contrastLevel: season.expectedContrast,
            saturationLevel: season.expectedChroma,
            seasonalPalette: season.rawValue,
            eyeColor: "Scan-derived",
            hairColor: "Scan-derived"
        )
    }

    static func recommendations(
        for season: StyleSeasonID,
        warnings: [String] = []
    ) -> StyleRecommendations {
        let palette = ClothingColorCatalog.definition(for: season).palette
        let date = Date(timeIntervalSince1970: 1_780_000_000)
        let profile = StyleRecommendationProfile(
            undertone: season.expectedTemperature,
            depth: season.expectedValue,
            saturation: season.expectedChroma,
            contrast: season.expectedContrast
        )
        let explanation = StyleRecommendationExplanation(
            summary: "A \(season.rawValue) palette that repeats your scan-derived temperature, depth, clarity and contrast.",
            whyItWorks: ["The palette repeats the dominant dimensions in your completed scan."],
            inputSignalsUsed: ["colouring.undertone", "colouring.depth", "colouring.saturation", "colouring.contrast"],
            warnings: warnings
        )
        return StyleRecommendations(
            season: StyleSeasonSelection(primary: season.rawValue, closestMissingSeason: nil, confidence: warnings.isEmpty ? 0.91 : 0.64),
            profile: profile,
            palette: palette,
            outfitGuidance: StyleOutfitGuidance(
                preferredContrast: season.expectedContrast,
                recommendedFormulas: ["Neutral + neutral + accent", "Light + deep", "Tonal three-colour outfit"],
                printGuidance: "Choose prints that repeat your palette temperature and \(season.expectedContrast) contrast.",
                nearFaceGuidance: "Keep your most harmonious colours in tops, collars, scarves, eyewear and jackets near the face."
            ),
            explanation: explanation,
            metadata: StyleRecommendationMetadata(engineVersion: StyleRecommendationEngine.currentVersion, generatedAt: date, scanId: "preview-scan"),
            generatedAt: date,
            scanId: "preview-scan",
            summary: explanation.summary,
            paletteSwatches: palette.bestColors,
            bestColors: [],
            avoidColors: [],
            clothing: [],
            hairstyles: [],
            facialHair: [],
            accessories: [],
            photography: []
        )
    }

    @MainActor
    static func viewModel(
        for season: StyleSeasonID,
        warnings: [String] = []
    ) -> StyleRecommendationsViewModel {
        StyleRecommendationsViewModel(
            previewPhenotype: phenotype(for: season),
            previewRecommendations: recommendations(for: season, warnings: warnings),
            previewState: .ready
        )
    }

    @MainActor
    static var emptyViewModel: StyleRecommendationsViewModel {
        StyleRecommendationsViewModel(
            previewPhenotype: nil,
            previewRecommendations: nil,
            previewState: .empty
        )
    }

    @MainActor
    static func stateViewModel(
        _ state: StyleProfileLoadingState,
        error: String? = nil
    ) -> StyleRecommendationsViewModel {
        StyleRecommendationsViewModel(
            previewPhenotype: nil,
            previewRecommendations: nil,
            previewState: state,
            previewErrorMessage: error
        )
    }
}

#Preview("Bright Winter") {
    NavigationStack {
        AIscendStyleDashboardView(
            viewModel: StylePreviewFixtures.viewModel(for: .brightWinter),
            loadsOnAppear: false
        )
    }
    .preferredColorScheme(.dark)
}

#Preview("Dark Autumn") {
    NavigationStack {
        AIscendStyleDashboardView(
            viewModel: StylePreviewFixtures.viewModel(for: .darkAutumn),
            loadsOnAppear: false
        )
    }
    .preferredColorScheme(.dark)
}

#Preview("Light Summer") {
    NavigationStack {
        AIscendStyleDashboardView(
            viewModel: StylePreviewFixtures.viewModel(for: .lightSummer),
            loadsOnAppear: false
        )
    }
    .preferredColorScheme(.dark)
}

#Preview("Empty State") {
    NavigationStack {
        AIscendStyleDashboardView(
            viewModel: StylePreviewFixtures.emptyViewModel,
            loadsOnAppear: false
        )
    }
    .preferredColorScheme(.dark)
}

#Preview("Conflicting Input Warning") {
    NavigationStack {
        AIscendStyleDashboardView(
            viewModel: StylePreviewFixtures.viewModel(
                for: .brightWinter,
                warnings: [
                    "Bright Winter normally leans cool, but the scan reports a warm undertone. The stored season remains primary.",
                    "The reported muted saturation conflicts with the season’s expected clarity."
                ]
            ),
            loadsOnAppear: false
        )
    }
    .preferredColorScheme(.dark)
}

#Preview("Loading State") {
    NavigationStack {
        AIscendStyleDashboardView(
            viewModel: StylePreviewFixtures.stateViewModel(.loading),
            loadsOnAppear: false
        )
    }
    .preferredColorScheme(.dark)
}

#Preview("Error State") {
    NavigationStack {
        AIscendStyleDashboardView(
            viewModel: StylePreviewFixtures.stateViewModel(
                .error,
                error: "The recommendation could not be loaded while offline."
            ),
            loadsOnAppear: false
        )
    }
    .preferredColorScheme(.dark)
}
#endif

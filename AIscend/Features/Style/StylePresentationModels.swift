//
//  StylePresentationModels.swift
//  AIscend
//

import Foundation

struct StyleOutfitPiece: Codable, Identifiable, Equatable, Sendable {
    let id: String
    let garment: String
    let color: StyleColorSwatch
}

struct StyleOutfitFormula: Codable, Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let explanation: String
    let pieces: [StyleOutfitPiece]

    var colors: [StyleColorSwatch] { pieces.map(\.color) }
}

enum StyleOutfitFormulaBuilder {
    static func formulas(from recommendations: StyleRecommendations) -> [StyleOutfitFormula] {
        let palette = recommendations.palette
        let neutrals = palette.bestNeutrals
        let accents = palette.accentColors
        let lights = palette.lightShades
        let deeps = palette.deepShades
        let specifications: [(String, String, [StyleColorSwatch], [String])] = [
            (
                "Neutral + neutral + accent",
                "Build a calm base, then add one clear focal colour from your palette.",
                [at(neutrals, 0), at(neutrals, 2), at(accents, 0)].compactMap { $0 },
                ["Top", "Trousers", "Jacket or accessory"]
            ),
            (
                "Light + deep",
                "Use your recommended contrast level with one lighter piece and one anchoring deep shade.",
                [at(lights, 0), at(deeps, 0)].compactMap { $0 },
                ["Top", "Trousers or jacket"]
            ),
            (
                "Tonal three-colour outfit",
                "Keep the colours related in depth for an intentional, lengthening line.",
                [at(neutrals, 1), at(lights, 1), at(deeps, 1)].compactMap { $0 },
                ["Top", "Trousers", "Outer layer"]
            ),
            (
                "Neutral + vivid focal colour",
                "Let one flattering accent do the visual work against a dependable neutral.",
                [at(neutrals, 0), at(accents, 1)].compactMap { $0 },
                ["Base outfit", "Top or jacket"]
            )
        ]

        return specifications.compactMap { title, explanation, colors, garments in
            guard colors.count >= 2 else { return nil }
            let pieces = zip(colors.prefix(3), garments).enumerated().map { index, pair in
                StyleOutfitPiece(
                    id: "\(slug(title))-\(index)",
                    garment: pair.1,
                    color: pair.0
                )
            }
            return StyleOutfitFormula(
                id: slug(title),
                title: title,
                explanation: "\(explanation) \(recommendations.outfitGuidance.preferredContrast.capitalized) contrast will look most harmonious.",
                pieces: pieces
            )
        }
    }

    private static func at(_ colors: [StyleColorSwatch], _ index: Int) -> StyleColorSwatch? {
        guard !colors.isEmpty else { return nil }
        return colors[index % colors.count]
    }

    private static func slug(_ value: String) -> String {
        value.lowercased()
            .replacingOccurrences(of: " + ", with: "-")
            .replacingOccurrences(of: " ", with: "-")
    }
}

enum StyleColourCompatibilityRating: String, Codable, CaseIterable, Sendable {
    case excellent
    case good
    case workable
    case difficult

    var title: String { rawValue.capitalized }

    var symbol: String {
        switch self {
        case .excellent: "checkmark.seal.fill"
        case .good: "checkmark.circle.fill"
        case .workable: "wrench.and.screwdriver.fill"
        case .difficult: "exclamationmark.triangle.fill"
        }
    }
}

struct StyleColourExplorerResult: Equatable, Sendable {
    let inputHex: String
    let rating: StyleColourCompatibilityRating
    let explanation: String
    let nearestAlternative: StyleColorSwatch
}

enum StyleColourExplorerError: LocalizedError, Equatable {
    case invalidHex
    case emptyPalette

    var errorDescription: String? {
        switch self {
        case .invalidHex: "Enter a six-digit hex value, for example #2F6FD6."
        case .emptyPalette: "A completed colour profile is needed before comparing colours."
        }
    }
}

struct StyleColourExplorerService: Sendable {
    func evaluate(
        hex: String,
        recommendations: StyleRecommendations
    ) throws -> StyleColourExplorerResult {
        guard let normalized = StyleColorScience.normalizedHex(hex),
              let input = StyleColorScience.lab(fromHex: normalized)
        else {
            throw StyleColourExplorerError.invalidHex
        }

        let candidates = recommendations.palette.bestColors.compactMap { swatch -> (StyleColorSwatch, StyleLabColor)? in
            guard let lab = StyleColorScience.lab(fromHex: swatch.hex) else { return nil }
            return (swatch, lab)
        }
        guard let nearest = candidates.min(by: { input.distance(to: $0.1) < input.distance(to: $1.1) }) else {
            throw StyleColourExplorerError.emptyPalette
        }

        var compatibilityDistance = input.distance(to: nearest.1)
        var notes: [String] = []

        if valueBand(for: input.lightness) != recommendations.profile.depth,
           abs(input.lightness - nearest.1.lightness) > 22 {
            compatibilityDistance += 5
            notes.append("its depth is further from your most harmonious range")
        }
        if chromaBand(for: input.chroma) != recommendations.profile.saturation,
           abs(input.chroma - nearest.1.chroma) > 24 {
            compatibilityDistance += 5
            notes.append("its intensity needs more deliberate balancing")
        }
        if temperature(for: input) != recommendations.profile.undertone,
           temperature(for: input) != "neutral",
           recommendations.profile.undertone != "neutral" {
            compatibilityDistance += 4
            notes.append("its temperature contrasts with your undertone")
        }

        let rating: StyleColourCompatibilityRating
        switch compatibilityDistance {
        case ...14: rating = .excellent
        case ...27: rating = .good
        case ...42: rating = .workable
        default: rating = .difficult
        }

        let explanation: String
        switch rating {
        case .excellent:
            explanation = "This colour closely matches the temperature, depth and clarity of your palette."
        case .good:
            explanation = "This colour sits comfortably beside your recommended palette and should be easy to wear."
        case .workable:
            explanation = "This colour can work away from the face or when paired with one of your best colours."
        case .difficult:
            explanation = "This colour is a larger LAB/LCH shift from your palette and may compete with your natural colouring."
        }

        let qualifier = notes.isEmpty ? "" : " In particular, \(notes.joined(separator: " and "))."
        return StyleColourExplorerResult(
            inputHex: normalized,
            rating: rating,
            explanation: explanation + qualifier,
            nearestAlternative: nearest.0
        )
    }

    private func valueBand(for lightness: Double) -> String {
        if lightness >= 72 { return "light" }
        if lightness <= 36 { return "deep" }
        return "medium"
    }

    private func chromaBand(for chroma: Double) -> String {
        if chroma >= 55 { return "vibrant" }
        if chroma <= 24 { return "muted" }
        return "balanced"
    }

    private func temperature(for lab: StyleLabColor) -> String {
        guard lab.chroma >= 10 else { return "neutral" }
        return (20 ... 115).contains(lab.hue) ? "warm" : "cool"
    }
}

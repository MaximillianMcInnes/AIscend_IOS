//
//  StyleRecommendationService.swift
//  AIscend
//

import Foundation

protocol StyleRecommendationServiceProtocol: Sendable {
    func generateRecommendations(from phenotype: UserPhenotype) async throws -> StyleRecommendations
}

struct LocalStyleRecommendationService: StyleRecommendationServiceProtocol, Sendable {
    private let now: @Sendable () -> Date

    init(now: @escaping @Sendable () -> Date = { .now }) {
        self.now = now
    }

    func generateRecommendations(from phenotype: UserPhenotype) async throws -> StyleRecommendations {
        try Task.checkCancellation()

        let season = normalized(phenotype.seasonalPalette)
        let undertone = normalized(phenotype.undertone)
        let contrast = normalized(phenotype.contrastLevel)
        let saturation = normalized(phenotype.saturationLevel)
        let faceShape = normalized(phenotype.faceShape)
        let jaw = normalized(phenotype.jawDefinition)

        let palette = palette(for: season, undertone: undertone)
        var clothing = [StyleRecommendationItem]()
        var hairstyles = [StyleRecommendationItem]()
        var facialHair = [StyleRecommendationItem]()
        var accessories = [StyleRecommendationItem]()
        var photography = [StyleRecommendationItem]()

        if contrast.containsAny("high", "strong", "deep") {
            clothing.append(item(
                phenotype,
                category: "clothing",
                key: "high-contrast-separation",
                title: "Use defined light-dark separation",
                explanation: "Your higher contrast level is supported by a dark anchor with one crisp lighter layer near the face.",
                priority: .high,
                attribute: phenotype.contrastLevel
            ))
            accessories.append(item(
                phenotype,
                category: "accessories",
                key: "defined-accessories",
                title: "Choose defined accessories",
                explanation: "Frames, watch faces, and hardware with a clear outline echo your stronger natural contrast.",
                priority: .medium,
                attribute: phenotype.contrastLevel
            ))
        } else if contrast.containsAny("low", "soft") {
            clothing.append(item(
                phenotype,
                category: "clothing",
                key: "tonal-transitions",
                title: "Build tonal outfits",
                explanation: "Your lower contrast level is complemented by neighbouring shades and softer transitions instead of stark blocks.",
                priority: .high,
                attribute: phenotype.contrastLevel
            ))
        } else {
            clothing.append(item(
                phenotype,
                category: "clothing",
                key: "balanced-contrast",
                title: "Keep contrast balanced",
                explanation: "Use one anchor shade and one softer supporting shade so the outfit frames your face without dominating it.",
                priority: .medium,
                attribute: phenotype.contrastLevel
            ))
        }

        clothing.append(item(
            phenotype,
            category: "clothing",
            key: saturation.containsAny("muted", "soft") ? "matte-texture" : "clean-texture",
            title: saturation.containsAny("muted", "soft") ? "Prefer matte, textured fabrics" : "Prefer clean, compact fabrics",
            explanation: saturation.containsAny("muted", "soft")
                ? "Muted saturation gains depth from brushed cotton, merino, suede, and soft wool without added shine."
                : "Clearer saturation is supported by crisp cotton, smooth merino, and compact knits that keep colour precise.",
            priority: .medium,
            attribute: phenotype.saturationLevel
        ))

        if faceShape.contains("round") {
            hairstyles.append(item(
                phenotype,
                category: "hair",
                key: "round-height",
                title: "Add height with controlled sides",
                explanation: "A little structure on top and less width at the sides creates a cleaner vertical frame for a round face shape.",
                priority: .high,
                attribute: phenotype.faceShape
            ))
            facialHair.append(item(
                phenotype,
                category: "facial-hair",
                key: "round-chin-emphasis",
                title: "Keep more definition through the chin",
                explanation: "If you wear facial hair, tighter sides and modest chin emphasis can add vertical structure without excess bulk.",
                priority: .medium,
                attribute: phenotype.faceShape
            ))
        } else if faceShape.containsAny("square", "broad") {
            hairstyles.append(item(
                phenotype,
                category: "hair",
                key: "square-soft-edges",
                title: "Use texture to soften the edges",
                explanation: "Movement on top and a clean taper complement a square frame without repeating its width too rigidly.",
                priority: .high,
                attribute: phenotype.faceShape
            ))
        } else if faceShape.containsAny("oblong", "long", "rectangle") {
            hairstyles.append(item(
                phenotype,
                category: "hair",
                key: "oblong-side-volume",
                title: "Keep top height moderate",
                explanation: "Some controlled width through the sides balances a longer face while avoiding extra vertical length.",
                priority: .high,
                attribute: phenotype.faceShape
            ))
        } else {
            hairstyles.append(item(
                phenotype,
                category: "hair",
                key: "balanced-texture",
                title: "Prioritise balanced texture",
                explanation: "A tidy perimeter with natural movement keeps the hairstyle adaptable while letting facial structure remain the focus.",
                priority: .medium,
                attribute: phenotype.faceShape
            ))
        }

        facialHair.append(item(
            phenotype,
            category: "facial-hair",
            key: jaw.containsAny("defined", "good", "sharp") ? "reveal-jaw" : "light-contour",
            title: jaw.containsAny("defined", "good", "sharp") ? "Keep the jawline visible" : "Use light contouring",
            explanation: jaw.containsAny("defined", "good", "sharp")
                ? "Shorter density and clean cheek lines preserve the jaw definition already present in your scan."
                : "Light, even stubble can add lower-third definition without creating a heavy outline.",
            priority: .medium,
            attribute: phenotype.jawDefinition
        ))

        let warm = undertone.containsAny("warm", "gold", "olive") || season.containsAny("autumn", "spring")
        accessories.append(item(
            phenotype,
            category: "accessories",
            key: warm ? "warm-metals" : "cool-metals",
            title: warm ? "Try warm metals and tortoise" : "Try cool metals and dark acetate",
            explanation: warm
                ? "Gold, bronze, and tortoise details sit naturally beside the warmer cues in your undertone."
                : "Silver, gunmetal, and dark acetate reinforce a cooler or neutral palette close to the face.",
            priority: .medium,
            attribute: phenotype.undertone
        ))

        photography.append(item(
            phenotype,
            category: "photography",
            key: contrast.containsAny("high", "strong", "deep") ? "defined-light" : "soft-light",
            title: contrast.containsAny("high", "strong", "deep") ? "Use directional, controlled light" : "Use broad, soft light",
            explanation: contrast.containsAny("high", "strong", "deep")
                ? "A controlled key light preserves facial definition while a gentle fill prevents shadows from becoming too severe."
                : "Window light or a large diffused source keeps transitions soft and aligned with your lower-contrast colouring.",
            priority: .high,
            attribute: phenotype.contrastLevel
        ))
        photography.append(item(
            phenotype,
            category: "photography",
            key: "palette-background",
            title: "Choose a palette-aware background",
            explanation: "Use a quieter version of one recommended colour behind you so clothing and facial colouring remain separated.",
            priority: .medium,
            attribute: phenotype.seasonalPalette
        ))

        let recommendations = StyleRecommendations(
            generatedAt: now(),
            scanId: phenotype.scanId,
            summary: summary(for: phenotype),
            paletteSwatches: palette.swatches,
            bestColors: palette.best.map { colorItem($0, phenotype: phenotype, avoid: false) },
            avoidColors: palette.avoid.map { colorItem($0, phenotype: phenotype, avoid: true) },
            clothing: clothing,
            hairstyles: hairstyles,
            facialHair: facialHair,
            accessories: accessories,
            photography: photography
        )

        StyleProfileLogger.event("style_recommendations_generated", scanID: phenotype.scanId)
        return recommendations
    }
}

private extension LocalStyleRecommendationService {
    struct PaletteDefinition {
        let swatches: [StyleColorSwatch]
        let best: [(name: String, reason: String)]
        let avoid: [(name: String, reason: String)]
    }

    func palette(for season: String, undertone: String) -> PaletteDefinition {
        if season.contains("winter") {
            return definition(
                names: [("Black", "111114"), ("Charcoal", "30343B"), ("Navy", "15253D"), ("Crisp white", "F7F7F3"), ("Burgundy", "6F1D35"), ("Emerald", "126B5A")],
                bestReason: "These clear, deep shades support a Winter palette's cool depth and clean separation.",
                avoid: [
                    ("Dusty beige", "Its muted warmth can reduce the clarity of a Winter palette near the face."),
                    ("Muddy orange", "The warm, softened quality can compete with cooler Winter colouring."),
                    ("Weak warm pastels", "Low-intensity warm pastels may look less defined against Winter contrast.")
                ]
            )
        }

        if season.contains("autumn") {
            return definition(
                names: [("Olive", "596343"), ("Camel", "B58A5A"), ("Chocolate", "4A2D24"), ("Cream", "E8D9C3"), ("Rust", "A94F2D"), ("Forest green", "274E3B")],
                bestReason: "These grounded, warm shades reinforce an Autumn palette's richness without becoming harsh.",
                avoid: [
                    ("Icy pastels", "Their cool lightness can feel disconnected from Autumn's warmer depth."),
                    ("Optic white", "A softer cream usually integrates more naturally than a very stark white."),
                    ("Electric blue", "Highly cool saturation can overpower Autumn's earthier balance.")
                ]
            )
        }

        if season.contains("summer") {
            return definition(
                names: [("Slate blue", "65758B"), ("Soft navy", "35445C"), ("Rose", "A76F7C"), ("Mauve", "96778E"), ("Cool taupe", "8B827E"), ("Soft white", "E9E8E5")],
                bestReason: "These cool, softened colours maintain Summer harmony with restrained contrast.",
                avoid: [("Harsh black", "Soft navy usually creates a smoother transition for Summer colouring."), ("Neon orange", "Intense warm chroma can dominate a muted cool palette.")]
            )
        }

        if season.contains("spring") {
            return definition(
                names: [("Warm navy", "253D57"), ("Coral", "D66A5E"), ("Camel", "BD9064"), ("Leaf green", "698451"), ("Ivory", "F1E6D1"), ("Aqua", "55A7A0")],
                bestReason: "These warm, clear colours support Spring brightness while keeping the overall effect fresh.",
                avoid: [("Muddy brown", "Very muted depth can weigh down Spring clarity."), ("Icy lavender", "Cool, greyed pastels may sit apart from a warm clear palette.")]
            )
        }

        if undertone.containsAny("warm", "gold", "olive") {
            return definition(
                names: [("Espresso", "2A1C18"), ("Olive", "596343"), ("Camel", "B58A5A"), ("Cream", "E8D9C3"), ("Terracotta", "B35C3E")],
                bestReason: "These warm neutrals and natural accents follow the undertone cues available in your scan.",
                avoid: [("Icy grey", "Very cool greys may feel separate from a warmer undertone."), ("Blue white", "A softer cream may integrate more naturally near the face.")]
            )
        }

        return definition(
            names: [("Soft black", "17171B"), ("Slate", "46505E"), ("Taupe", "8D8172"), ("Bone", "DDD3C2"), ("Muted teal", "4F7C78")],
            bestReason: "These balanced neutrals are a dependable starting point while the available scan signals remain partial.",
            avoid: [("Extreme neon", "Very intense colour can overpower the limited colouring signals available."), ("Head-to-toe muddy beige", "Some separation helps keep the face from blending into the outfit.")]
        )
    }

    func definition(
        names: [(String, String)],
        bestReason: String,
        avoid: [(String, String)]
    ) -> PaletteDefinition {
        PaletteDefinition(
            swatches: names.map { StyleColorSwatch(id: slug($0.0), name: $0.0, hex: $0.1) },
            best: names.map { ($0.0, bestReason) },
            avoid: avoid
        )
    }

    func colorItem(
        _ color: (name: String, reason: String),
        phenotype: UserPhenotype,
        avoid: Bool
    ) -> StyleRecommendationItem {
        item(
            phenotype,
            category: avoid ? "avoid-color" : "best-color",
            key: slug(color.name),
            title: color.name,
            explanation: color.reason,
            priority: avoid ? .medium : .high,
            attribute: phenotype.seasonalPalette ?? phenotype.undertone
        )
    }

    func item(
        _ phenotype: UserPhenotype,
        category: String,
        key: String,
        title: String,
        explanation: String,
        priority: RecommendationPriority,
        attribute: String?
    ) -> StyleRecommendationItem {
        StyleRecommendationItem(
            id: "\(phenotype.scanId)-\(category)-\(key)",
            title: title,
            explanation: explanation,
            priority: priority,
            relevantAttribute: attribute
        )
    }

    func summary(for phenotype: UserPhenotype) -> String {
        let signals = [
            phenotype.seasonalPalette,
            phenotype.undertone,
            phenotype.contrastLevel,
            phenotype.faceShape
        ].compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }

        guard !signals.isEmpty else {
            return "Your scan contains limited style signals, so this profile starts with adaptable, balanced guidance and will sharpen after a richer scan."
        }
        return "Your recommendations combine \(signals.joined(separator: ", ")) to keep colour, clothing, grooming, and presentation working in one direction."
    }

    func normalized(_ value: String?) -> String {
        value?.lowercased().trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    func slug(_ value: String) -> String {
        value.lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .joined(separator: "-")
    }
}

private extension String {
    func containsAny(_ values: String...) -> Bool {
        values.contains { contains($0) }
    }
}

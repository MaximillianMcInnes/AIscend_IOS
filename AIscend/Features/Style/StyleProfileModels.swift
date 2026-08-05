//
//  StyleProfileModels.swift
//  AIscend
//

import Foundation

enum StyleRecommendationEngine {
    static let currentVersion = "1.0"
}

struct UserPhenotype: Codable, Identifiable, Equatable, Sendable {
    let id: String
    let scanId: String
    let createdAt: Date

    let faceShape: String?
    let skinTone: String?
    let undertone: String?
    let contrastLevel: String?
    let saturationLevel: String?
    let seasonalPalette: String?

    let eyeColor: String?
    let hairColor: String?
    let eyebrowColor: String?
    let facialHairColor: String?
    let apparentAge: Int?

    let jawDefinition: String?
    let cheekboneProminence: String?
    let facialProportions: String?

    let lipColor: String?
    let rgbSamples: [String: [Double]]?

    init(
        id: String,
        scanId: String,
        createdAt: Date,
        faceShape: String? = nil,
        skinTone: String? = nil,
        undertone: String? = nil,
        contrastLevel: String? = nil,
        saturationLevel: String? = nil,
        seasonalPalette: String? = nil,
        eyeColor: String? = nil,
        hairColor: String? = nil,
        eyebrowColor: String? = nil,
        facialHairColor: String? = nil,
        apparentAge: Int? = nil,
        jawDefinition: String? = nil,
        cheekboneProminence: String? = nil,
        facialProportions: String? = nil,
        lipColor: String? = nil,
        rgbSamples: [String: [Double]]? = nil
    ) {
        self.id = id
        self.scanId = scanId
        self.createdAt = createdAt
        self.faceShape = faceShape
        self.skinTone = skinTone
        self.undertone = undertone
        self.contrastLevel = contrastLevel
        self.saturationLevel = saturationLevel
        self.seasonalPalette = seasonalPalette
        self.eyeColor = eyeColor
        self.hairColor = hairColor
        self.eyebrowColor = eyebrowColor
        self.facialHairColor = facialHairColor
        self.apparentAge = apparentAge
        self.jawDefinition = jawDefinition
        self.cheekboneProminence = cheekboneProminence
        self.facialProportions = facialProportions
        self.lipColor = lipColor
        self.rgbSamples = rgbSamples
    }

    var hasStyleSignals: Bool {
        [
            faceShape,
            skinTone,
            undertone,
            contrastLevel,
            saturationLevel,
            seasonalPalette,
            eyeColor,
            hairColor,
            eyebrowColor,
            lipColor,
            jawDefinition,
            cheekboneProminence,
            facialProportions
        ].contains { $0?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false }
            || rgbSamples?.isEmpty == false
    }
}

enum RecommendationPriority: String, Codable, CaseIterable, Sendable {
    case high
    case medium
    case low

    var label: String { rawValue.capitalized }
}

struct StyleRecommendationItem: Codable, Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let explanation: String
    let priority: RecommendationPriority
    let relevantAttribute: String?
}

/// Canonical persisted colour record. The original three fields remain available
/// to the SwiftUI dashboard while the additional fields make the output portable.
struct StyleColorSwatch: Codable, Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let hex: String
    let family: String
    let temperature: String
    let value: String
    let chroma: String
    let roles: [String]
    let reason: String

    init(
        id: String,
        name: String,
        hex: String,
        family: String,
        temperature: String,
        value: String,
        chroma: String,
        roles: [String],
        reason: String
    ) {
        self.id = id
        self.name = name
        self.hex = StyleColorScience.normalizedHex(hex) ?? "#000000"
        self.family = family
        self.temperature = temperature
        self.value = value
        self.chroma = chroma
        self.roles = roles
        self.reason = reason
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case hex
        case family
        case temperature
        case value
        case chroma
        case roles
        case reason
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let decodedHex = try container.decode(String.self, forKey: .hex)
        guard let normalizedHex = StyleColorScience.normalizedHex(decodedHex) else {
            throw DecodingError.dataCorruptedError(
                forKey: .hex,
                in: container,
                debugDescription: "Style colour hex must contain exactly six hexadecimal digits."
            )
        }
        id = try container.decode(String.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        hex = normalizedHex
        family = try container.decode(String.self, forKey: .family)
        temperature = try container.decode(String.self, forKey: .temperature)
        value = try container.decode(String.self, forKey: .value)
        chroma = try container.decode(String.self, forKey: .chroma)
        roles = try container.decode([String].self, forKey: .roles)
        reason = try container.decode(String.self, forKey: .reason)
    }
}

struct StyleSeasonSelection: Codable, Equatable, Sendable {
    let primary: String
    let closestMissingSeason: String?
    let confidence: Double

    private enum CodingKeys: String, CodingKey {
        case primary
        case closestMissingSeason = "closest_missing_season"
        case confidence
    }
}

struct StyleRecommendationProfile: Codable, Equatable, Sendable {
    let undertone: String
    let depth: String
    let saturation: String
    let contrast: String
}

struct StylePaletteResult: Codable, Equatable, Sendable {
    let bestColors: [StyleColorSwatch]
    let bestNeutrals: [StyleColorSwatch]
    let accentColors: [StyleColorSwatch]
    let lightShades: [StyleColorSwatch]
    let deepShades: [StyleColorSwatch]
    let metalColors: [StyleColorSwatch]
    let colorsToLimit: [StyleColorSwatch]

    private enum CodingKeys: String, CodingKey {
        case bestColors = "best_colours"
        case bestNeutrals = "best_neutrals"
        case accentColors = "accent_colours"
        case lightShades = "light_shades"
        case deepShades = "deep_shades"
        case metalColors = "metal_colours"
        case colorsToLimit = "colours_to_limit"
    }
}

struct StyleOutfitGuidance: Codable, Equatable, Sendable {
    let preferredContrast: String
    let recommendedFormulas: [String]
    let printGuidance: String
    let nearFaceGuidance: String

    private enum CodingKeys: String, CodingKey {
        case preferredContrast = "preferred_contrast"
        case recommendedFormulas = "recommended_formulas"
        case printGuidance = "print_guidance"
        case nearFaceGuidance = "near_face_guidance"
    }
}

struct StyleRecommendationExplanation: Codable, Equatable, Sendable {
    let summary: String
    let whyItWorks: [String]
    let inputSignalsUsed: [String]
    let warnings: [String]
    let confidenceAdjustments: [String]

    init(
        summary: String,
        whyItWorks: [String],
        inputSignalsUsed: [String],
        warnings: [String],
        confidenceAdjustments: [String] = []
    ) {
        self.summary = summary
        self.whyItWorks = whyItWorks
        self.inputSignalsUsed = inputSignalsUsed
        self.warnings = warnings
        self.confidenceAdjustments = confidenceAdjustments
    }

    private enum CodingKeys: String, CodingKey {
        case summary
        case whyItWorks = "why_it_works"
        case inputSignalsUsed = "input_signals_used"
        case warnings
        case confidenceAdjustments = "confidence_adjustments"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        summary = try container.decode(String.self, forKey: .summary)
        whyItWorks = try container.decode([String].self, forKey: .whyItWorks)
        inputSignalsUsed = try container.decode([String].self, forKey: .inputSignalsUsed)
        warnings = try container.decode([String].self, forKey: .warnings)
        confidenceAdjustments = try container.decodeIfPresent(
            [String].self,
            forKey: .confidenceAdjustments
        ) ?? []
    }
}

struct StyleRecommendationMetadata: Codable, Equatable, Sendable {
    let engineVersion: String
    let generatedAt: Date
    let scanId: String
    let ownerUserId: String?
    let sourceScanSavedAt: Date?

    init(
        engineVersion: String,
        generatedAt: Date,
        scanId: String,
        ownerUserId: String? = nil,
        sourceScanSavedAt: Date? = nil
    ) {
        self.engineVersion = engineVersion
        self.generatedAt = generatedAt
        self.scanId = scanId
        self.ownerUserId = ownerUserId
        self.sourceScanSavedAt = sourceScanSavedAt
    }

    private enum CodingKeys: String, CodingKey {
        case engineVersion = "engine_version"
        case generatedAt = "generated_at"
        case scanId = "scan_id"
        case ownerUserId = "owner_user_id"
        case sourceScanSavedAt = "source_scan_saved_at"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        engineVersion = try container.decode(String.self, forKey: .engineVersion)
        generatedAt = try container.decode(Date.self, forKey: .generatedAt)
        scanId = try container.decode(String.self, forKey: .scanId)
        ownerUserId = try container.decodeIfPresent(String.self, forKey: .ownerUserId)
        sourceScanSavedAt = try container.decodeIfPresent(Date.self, forKey: .sourceScanSavedAt)
    }
}

struct StyleRecommendationGenerationKey: Hashable, Sendable {
    let userID: String
    let scanID: String
    let engineVersion: String
}

struct StyleRecommendations: Codable, Equatable, Sendable {
    let season: StyleSeasonSelection
    let profile: StyleRecommendationProfile
    let palette: StylePaletteResult
    let outfitGuidance: StyleOutfitGuidance
    let explanation: StyleRecommendationExplanation
    let metadata: StyleRecommendationMetadata

    // Compatibility fields consumed by the current Style dashboard.
    let generatedAt: Date
    let scanId: String
    let summary: String
    let paletteSwatches: [StyleColorSwatch]
    let bestColors: [StyleRecommendationItem]
    let avoidColors: [StyleRecommendationItem]
    let clothing: [StyleRecommendationItem]
    let hairstyles: [StyleRecommendationItem]
    let facialHair: [StyleRecommendationItem]
    let accessories: [StyleRecommendationItem]
    let photography: [StyleRecommendationItem]

    func isStale(comparedWith latestScanId: String) -> Bool {
        scanId != latestScanId || metadata.engineVersion != StyleRecommendationEngine.currentVersion
    }

    func isValid(for key: StyleRecommendationGenerationKey) -> Bool {
        metadata.scanId == key.scanID
            && metadata.engineVersion == key.engineVersion
            && (metadata.ownerUserId == nil || metadata.ownerUserId == key.userID)
    }

    func owned(by userID: String) -> StyleRecommendations {
        StyleRecommendations(
            season: season,
            profile: profile,
            palette: palette,
            outfitGuidance: outfitGuidance,
            explanation: explanation,
            metadata: StyleRecommendationMetadata(
                engineVersion: metadata.engineVersion,
                generatedAt: metadata.generatedAt,
                scanId: metadata.scanId,
                ownerUserId: userID,
                sourceScanSavedAt: metadata.sourceScanSavedAt
            ),
            generatedAt: generatedAt,
            scanId: scanId,
            summary: summary,
            paletteSwatches: paletteSwatches,
            bestColors: bestColors,
            avoidColors: avoidColors,
            clothing: clothing,
            hairstyles: hairstyles,
            facialHair: facialHair,
            accessories: accessories,
            photography: photography
        )
    }

    private enum CodingKeys: String, CodingKey {
        case season
        case profile
        case palette
        case outfitGuidance = "outfit_guidance"
        case explanation
        case metadata
        case generatedAt
        case scanId
        case summary
        case paletteSwatches
        case bestColors
        case avoidColors
        case clothing
        case hairstyles
        case facialHair
        case accessories
        case photography
    }
}

enum StyleProfileLoadingState: Equatable, Sendable {
    case idle
    case loading
    case showingCache
    case generating
    case outdated
    case ready
    case empty
    case error
}

enum ScanStyleProfileCompletion: Sendable {
    case succeeded
    case failed
    case cancelled
}

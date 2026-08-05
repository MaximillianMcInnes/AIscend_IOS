//
//  StyleRecommendationService.swift
//  AIscend
//

import Foundation

protocol StyleRecommendationServiceProtocol: Sendable {
    func generateRecommendations(from phenotype: UserPhenotype) async throws -> StyleRecommendations
}

enum StyleRecommendationServiceError: LocalizedError {
    case missingScanID

    var errorDescription: String? {
        switch self {
        case .missingScanID:
            "A source scan ID is required to generate and persist style recommendations."
        }
    }
}

struct LocalStyleRecommendationService: StyleRecommendationServiceProtocol, Sendable {
    private let now: @Sendable () -> Date

    init(now: @escaping @Sendable () -> Date = { .now }) {
        self.now = now
    }

    func generateRecommendations(from phenotype: UserPhenotype) async throws -> StyleRecommendations {
        try Task.checkCancellation()
        let scanID = phenotype.scanId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !scanID.isEmpty else {
            throw StyleRecommendationServiceError.missingScanID
        }

        var analysis = analyze(phenotype)
        let rgb = analyzeRGB(phenotype.rgbSamples, profile: analysis.profile)
        analysis.warnings.append(contentsOf: rgb.warnings)
        analysis.inputSignalsUsed.append(contentsOf: rgb.inputSignalsUsed)
        analysis.confidence += rgb.confidenceAdjustment

        let catalog = ClothingColorCatalog.definition(for: analysis.season)
        let palette = refined(
            catalog.palette,
            undertone: analysis.profile.undertone,
            saturation: analysis.profile.saturation,
            depth: analysis.profile.depth,
            season: analysis.season
        )
        let outfitGuidance = outfitGuidance(for: analysis.profile, palette: palette)
        let generatedAt = now()
        let confidence = roundedConfidence(analysis.confidence)
        let explanation = explanation(
            phenotype: phenotype,
            analysis: analysis,
            rgb: rgb,
            confidence: confidence
        )
        let summary = explanation.summary

        let bestItems = palette.bestColors.map {
            colorItem($0, phenotype: phenotype, avoid: false)
        }
        let avoidItems = palette.colorsToLimit.map {
            colorItem($0, phenotype: phenotype, avoid: true)
        }
        let clothing = clothingItems(
            phenotype: phenotype,
            profile: analysis.profile,
            guidance: outfitGuidance
        )
        let grooming = groomingItems(for: phenotype)
        let accessories = accessoryItems(
            phenotype: phenotype,
            metals: palette.metalColors,
            contrast: analysis.profile.contrast
        )
        let photography = photographyItems(
            phenotype: phenotype,
            contrast: analysis.profile.contrast,
            nearFaceGuidance: outfitGuidance.nearFaceGuidance
        )

        let metadata = StyleRecommendationMetadata(
            engineVersion: StyleRecommendationEngine.currentVersion,
            generatedAt: generatedAt,
            scanId: scanID,
            sourceScanSavedAt: phenotype.createdAt
        )
        let recommendations = StyleRecommendations(
            season: StyleSeasonSelection(
                primary: analysis.season.rawValue,
                closestMissingSeason: analysis.closestMissingSeason,
                confidence: confidence
            ),
            profile: analysis.profile,
            palette: palette,
            outfitGuidance: outfitGuidance,
            explanation: explanation,
            metadata: metadata,
            generatedAt: generatedAt,
            scanId: scanID,
            summary: summary,
            paletteSwatches: palette.bestColors,
            bestColors: bestItems,
            avoidColors: avoidItems,
            clothing: clothing,
            hairstyles: grooming.hairstyles,
            facialHair: grooming.facialHair,
            accessories: accessories,
            photography: photography
        )

        StyleProfileLogger.event("style_recommendations_generated", scanID: scanID)
        return recommendations
    }
}

private extension LocalStyleRecommendationService {
    enum Undertone: String {
        case warm
        case neutral
        case cool
    }

    enum Depth: String {
        case light
        case medium
        case deep
    }

    enum Saturation: String {
        case muted
        case balanced
        case vibrant
    }

    enum Contrast: String {
        case low
        case medium
        case high
    }

    struct Analysis {
        let season: StyleSeasonID
        let closestMissingSeason: String?
        let profile: StyleRecommendationProfile
        var confidence: Double
        var inputSignalsUsed: [String]
        var warnings: [String]
        var confidenceAdjustments: [String]
    }

    struct RGBAnalysis {
        let samples: [String: StyleLabColor]
        let confidenceAdjustment: Double
        let inputSignalsUsed: [String]
        let warnings: [String]
    }

    struct GroomingItems {
        let hairstyles: [StyleRecommendationItem]
        let facialHair: [StyleRecommendationItem]
    }

    func analyze(_ phenotype: UserPhenotype) -> Analysis {
        var warnings: [String] = []
        var used: [String] = []
        var adjustments: [String] = []

        let undertone = parsedUndertone(phenotype.undertone)
        let depth = parsedDepth(phenotype.skinTone)
        let saturation = parsedSaturation(phenotype.saturationLevel)
        let contrast = parsedContrast(phenotype.contrastLevel)

        validate(
            raw: phenotype.undertone,
            parsed: undertone,
            field: "colouring.undertone",
            accepted: "warm, neutral, or cool",
            warnings: &warnings,
            used: &used
        )
        validate(
            raw: phenotype.skinTone,
            parsed: depth,
            field: "colouring.skin_tone",
            accepted: "light, medium, or deep",
            warnings: &warnings,
            used: &used
        )
        validate(
            raw: phenotype.saturationLevel,
            parsed: saturation,
            field: "colouring.skin_saturation",
            accepted: "muted, balanced, or vibrant",
            warnings: &warnings,
            used: &used
        )
        validate(
            raw: phenotype.contrastLevel,
            parsed: contrast,
            field: "colouring.contrast",
            accepted: "low, medium, or high",
            warnings: &warnings,
            used: &used
        )

        let resolvedUndertone = undertone ?? .neutral
        let resolvedDepth = depth ?? .medium
        let resolvedSaturation = saturation ?? .balanced
        let resolvedContrast = contrast ?? .medium
        let profile = StyleRecommendationProfile(
            undertone: resolvedUndertone.rawValue,
            depth: resolvedDepth.rawValue,
            saturation: resolvedSaturation.rawValue,
            contrast: resolvedContrast.rawValue
        )

        let storedSeason = StyleSeasonID.parse(phenotype.seasonalPalette)
        var selection: (season: StyleSeasonID, missing: String?, confidence: Double)
        if let storedSeason {
            used.append("colouring.seasonal_colour=\(storedSeason.rawValue)")
            selection = (storedSeason, nil, 0.82)
        } else {
            if let rawSeason = phenotype.seasonalPalette?.trimmedNonEmpty {
                warnings.append(
                    "Unsupported seasonal colour '\(rawSeason)'; the closest supported palette was inferred from the remaining scan signals."
                )
            } else {
                warnings.append(
                    "Seasonal colour is missing; the palette was inferred from undertone, saturation, contrast, and depth."
                )
            }
            selection = inferSeason(
                undertone: resolvedUndertone,
                depth: resolvedDepth,
                saturation: resolvedSaturation,
                contrast: resolvedContrast,
                phenotype: phenotype
            )
        }

        var confidence = selection.confidence
        if storedSeason != nil {
            applyConflictChecks(
                season: selection.season,
                undertone: undertone,
                depth: depth,
                saturation: saturation,
                contrast: contrast,
                confidence: &confidence,
                warnings: &warnings,
                adjustments: &adjustments
            )
        }

        if let eye = phenotype.eyeColor?.trimmedNonEmpty {
            used.append("colouring.eye_colour=\(eye)")
            confidence += 0.01
            adjustments.append("Eye colour signal +0.01")
        }
        if let hair = phenotype.hairColor?.trimmedNonEmpty {
            used.append("colouring.hair_colour=\(hair)")
            confidence += 0.01
            adjustments.append("Hair colour signal +0.01")
        }
        if let brow = phenotype.eyebrowColor?.trimmedNonEmpty {
            used.append("front_profile.eyes.eyebrows_colour=\(brow)")
            confidence += 0.005
            adjustments.append("Eyebrow colour signal +0.005")
        }
        if let lip = phenotype.lipColor?.trimmedNonEmpty {
            used.append("front_profile.lips.colour=\(lip)")
            confidence += 0.01
            adjustments.append("Lip colour signal +0.01")
        }

        return Analysis(
            season: selection.season,
            closestMissingSeason: selection.missing,
            profile: profile,
            confidence: confidence,
            inputSignalsUsed: unique(used),
            warnings: unique(warnings),
            confidenceAdjustments: adjustments
        )
    }

    func inferSeason(
        undertone: Undertone,
        depth: Depth,
        saturation: Saturation,
        contrast: Contrast,
        phenotype: UserPhenotype
    ) -> (season: StyleSeasonID, missing: String?, confidence: Double) {
        let tie = tieBreakerDirection(for: phenotype)
        let validSignalCount = [
            phenotype.undertone,
            phenotype.skinTone,
            phenotype.saturationLevel,
            phenotype.contrastLevel
        ].compactMap { $0?.trimmedNonEmpty }.count
        let confidence = min(0.76, 0.54 + Double(validSignalCount) * 0.05)

        switch undertone {
        case .warm:
            if saturation == .vibrant, depth != .light {
                return (.brightSpring, "True Spring", confidence)
            }
            if depth == .light, contrast != .high {
                return (.lightSpring, nil, confidence)
            }
            if saturation == .muted, contrast == .low {
                return (.trueAutumn, "Soft Autumn", confidence)
            }
            if depth == .deep || contrast == .high {
                return (.darkAutumn, nil, confidence)
            }
            if saturation == .vibrant {
                return (.brightSpring, nil, confidence)
            }
            return (.trueAutumn, nil, confidence)

        case .cool:
            if depth == .deep, contrast == .high {
                return (.trueWinter, "Dark Winter", confidence)
            }
            if saturation == .vibrant || contrast == .high {
                return (.brightWinter, nil, confidence)
            }
            if depth == .light, contrast == .low {
                return (.lightSummer, nil, confidence)
            }
            if saturation == .muted, contrast == .low {
                return (.softSummer, nil, confidence)
            }
            return (.trueSummer, nil, confidence)

        case .neutral:
            if saturation == .vibrant {
                return tie == .warm
                    ? (.brightSpring, nil, confidence - 0.02)
                    : (.brightWinter, nil, confidence - 0.02)
            }
            if depth == .deep, contrast == .high {
                return tie == .warm
                    ? (.darkAutumn, nil, confidence - 0.02)
                    : (.trueWinter, "Dark Winter", confidence - 0.02)
            }
            if depth == .light {
                return tie == .warm
                    ? (.lightSpring, nil, confidence - 0.02)
                    : (.lightSummer, nil, confidence - 0.02)
            }
            if saturation == .muted, contrast == .low {
                return tie == .warm
                    ? (.trueAutumn, "Soft Autumn", confidence - 0.02)
                    : (.softSummer, nil, confidence - 0.02)
            }
            return tie == .warm
                ? (.trueAutumn, nil, confidence - 0.03)
                : (.trueSummer, nil, confidence - 0.03)
        }
    }

    func applyConflictChecks(
        season: StyleSeasonID,
        undertone: Undertone?,
        depth: Depth?,
        saturation: Saturation?,
        contrast: Contrast?,
        confidence: inout Double,
        warnings: inout [String],
        adjustments: inout [String]
    ) {
        if let undertone, undertone != .neutral, undertone.rawValue != season.expectedTemperature {
            warnings.append(
                "\(season.rawValue) normally leans \(season.expectedTemperature), but the scan reports a \(undertone.rawValue) undertone. The stored season remains primary."
            )
            confidence -= 0.12
            adjustments.append("Stored season and undertone conflict -0.12")
        }
        if let saturation,
           (season.expectedChroma == "vibrant" && saturation == .muted)
            || (season.expectedChroma == "muted" && saturation == .vibrant)
            || (season == .trueWinter && saturation == .muted)
        {
            warnings.append(
                "\(season.rawValue) and the reported \(saturation.rawValue) saturation point in different clarity directions."
            )
            confidence -= 0.08
            adjustments.append("Stored season and saturation conflict -0.08")
        }
        if let contrast,
           (season.expectedContrast == "high" && contrast == .low)
            || (season.expectedContrast == "low" && contrast == .high)
        {
            warnings.append(
                "\(season.rawValue) usually uses \(season.expectedContrast) contrast, while the scan reports \(contrast.rawValue) contrast."
            )
            confidence -= 0.08
            adjustments.append("Stored season and contrast conflict -0.08")
        }
        if let depth,
           (season.expectedValue == "light" && depth == .deep)
            || (season.expectedValue == "deep" && depth == .light)
        {
            warnings.append(
                "The reported \(depth.rawValue) skin depth differs from \(season.rawValue)'s usual \(season.expectedValue) value range; shade depth was adjusted without changing undertone."
            )
            confidence -= 0.04
            adjustments.append("Stored season and depth conflict -0.04")
        }
    }

    func analyzeRGB(
        _ rawSamples: [String: [Double]]?,
        profile: StyleRecommendationProfile
    ) -> RGBAnalysis {
        guard let rawSamples, !rawSamples.isEmpty else {
            return RGBAnalysis(samples: [:], confidenceAdjustment: 0, inputSignalsUsed: [], warnings: [])
        }

        let orderedKeys = ["skin_rgb", "hair_rgb", "eye_rgb", "brow_rgb", "lip_rgb"]
        var samples: [String: StyleLabColor] = [:]
        var warnings: [String] = []
        var used: [String] = []
        var adjustment = 0.0

        for key in orderedKeys where rawSamples[key] != nil {
            guard let values = rawSamples[key] else { continue }
            switch StyleColorScience.validateAndConvert(values) {
            case .valid(let lab):
                samples[key] = lab
                used.append("colouring.samples.\(key) (CIELAB)")
            case .malformed:
                warnings.append(
                    "The \(key) sample is malformed; RGB samples must contain exactly three finite values from 0 through 255."
                )
                adjustment -= 0.03
            }
        }

        if let skin = samples["skin_rgb"] {
            let depthAgreement: Bool
            switch profile.depth {
            case "light":
                depthAgreement = skin.lightness >= 58
            case "deep":
                depthAgreement = skin.lightness < 55
            default:
                depthAgreement = (40 ... 78).contains(skin.lightness)
            }
            if depthAgreement {
                adjustment += 0.025
            } else {
                warnings.append(
                    "Skin RGB lightness does not strongly support the reported \(profile.depth) depth; the semantic skin-tone class remains primary."
                )
                adjustment -= 0.04
            }

            let featureLightness = ["hair_rgb", "eye_rgb", "brow_rgb"].compactMap {
                samples[$0]?.lightness
            }
            if !featureLightness.isEmpty {
                let averageGap = featureLightness
                    .map { abs(skin.lightness - $0) }
                    .reduce(0, +) / Double(featureLightness.count)
                let measuredContrast = averageGap >= 33 ? "high" : (averageGap < 18 ? "low" : "medium")
                if measuredContrast == profile.contrast {
                    adjustment += 0.03
                } else if (measuredContrast == "high" && profile.contrast == "low")
                            || (measuredContrast == "low" && profile.contrast == "high")
                {
                    warnings.append(
                        "CIELAB feature lightness suggests \(measuredContrast) contrast, while the semantic scan class reports \(profile.contrast); outfit guidance follows the semantic class."
                    )
                    adjustment -= 0.05
                }
            }
        }

        let chromaSamples = ["skin_rgb", "eye_rgb"].compactMap { samples[$0]?.chroma }
        if !chromaSamples.isEmpty {
            let averageChroma = chromaSamples.reduce(0, +) / Double(chromaSamples.count)
            let measuredSaturation = averageChroma >= 35 ? "vibrant" : (averageChroma < 18 ? "muted" : "balanced")
            if measuredSaturation == profile.saturation {
                adjustment += 0.02
            } else if (measuredSaturation == "vibrant" && profile.saturation == "muted")
                        || (measuredSaturation == "muted" && profile.saturation == "vibrant")
            {
                warnings.append(
                    "CIELCH chroma suggests \(measuredSaturation) colouring, while the semantic scan class reports \(profile.saturation); the semantic class remains primary."
                )
                adjustment -= 0.04
            }
        }

        return RGBAnalysis(
            samples: samples,
            confidenceAdjustment: adjustment,
            inputSignalsUsed: used,
            warnings: unique(warnings)
        )
    }

    func refined(
        _ palette: StylePaletteResult,
        undertone: String,
        saturation: String,
        depth: String,
        season: StyleSeasonID
    ) -> StylePaletteResult {
        let targetTemperature = undertone == "neutral" ? season.expectedTemperature : undertone
        let ranked = palette.bestColors.enumerated().sorted { lhs, rhs in
            let left = modifierScore(
                lhs.element,
                targetTemperature: targetTemperature,
                saturation: saturation,
                depth: depth
            )
            let right = modifierScore(
                rhs.element,
                targetTemperature: targetTemperature,
                saturation: saturation,
                depth: depth
            )
            return left == right ? lhs.offset < rhs.offset : left > right
        }.map(\.element)

        return StylePaletteResult(
            bestColors: Array(ranked.prefix(16)),
            bestNeutrals: palette.bestNeutrals,
            accentColors: palette.accentColors,
            lightShades: palette.lightShades,
            deepShades: palette.deepShades,
            metalColors: palette.metalColors,
            colorsToLimit: palette.colorsToLimit
        )
    }

    func modifierScore(
        _ color: StyleColorSwatch,
        targetTemperature: String,
        saturation: String,
        depth: String
    ) -> Int {
        var score = 0
        if color.temperature == targetTemperature { score += 5 }
        if color.temperature == "neutral" { score += 2 }
        if color.chroma == saturation { score += 4 }
        if color.value == depth { score += 4 }
        if depth == "medium", color.value != "medium" { score += 1 }
        if color.roles.contains("accent") { score += 1 }
        return score
    }

    func outfitGuidance(
        for profile: StyleRecommendationProfile,
        palette: StylePaletteResult
    ) -> StyleOutfitGuidance {
        let neutral = palette.bestNeutrals.first?.name ?? "best neutral"
        let secondNeutral = palette.bestNeutrals.dropFirst().first?.name ?? "supporting neutral"
        let accent = palette.accentColors.first?.name ?? "accent colour"
        let secondAccent = palette.accentColors.dropFirst().first?.name ?? "second accent"
        let light = palette.lightShades.first?.name ?? "light shade"
        let deep = palette.deepShades.first?.name ?? "deep shade"
        let nearFace = palette.bestColors.prefix(3).map(\.name).joined(separator: ", ")

        switch profile.contrast {
        case "high":
            return StyleOutfitGuidance(
                preferredContrast: "high",
                recommendedFormulas: [
                    "\(deep) + \(light) + \(accent)",
                    "\(neutral) + \(accent) + a crisp light detail",
                    "\(secondNeutral) + \(secondAccent) colour blocking",
                    "Two deep neutrals + one vivid \(accent) accent",
                    "\(light) top + \(deep) outer layer"
                ],
                printGuidance: "Choose defined geometric, colour-blocked, or clearly separated prints with a visible light-dark jump.",
                nearFaceGuidance: "Lead near the face with \(nearFace). Crisp collars and distinct light-dark separation will echo the scan's high contrast."
            )
        case "low":
            return StyleOutfitGuidance(
                preferredContrast: "low",
                recommendedFormulas: [
                    "\(neutral) + a neighbouring tonal neutral",
                    "\(light) + a softened version of \(accent)",
                    "\(accent) knit + \(secondNeutral) layer in a similar value",
                    "Monochrome \(secondAccent) with gentle texture"
                ],
                printGuidance: "Use small-scale, blended, watercolour, or softly spaced prints whose colours sit close in value.",
                nearFaceGuidance: "Keep \(nearFace) near the face in tonal layers. Avoid abrupt black-white edges that overpower softer feature contrast."
            )
        default:
            return StyleOutfitGuidance(
                preferredContrast: "medium",
                recommendedFormulas: [
                    "\(neutral) + \(accent) focal piece",
                    "\(deep) + \(secondNeutral) + one \(light) detail",
                    "\(secondAccent) top + grounded neutral trousers",
                    "Two related neutrals + one distinct accent"
                ],
                printGuidance: "Use medium-scale prints with one clear focal colour and supporting neutrals rather than extreme light-dark blocks.",
                nearFaceGuidance: "Use \(nearFace) near the face, supported by one quieter neutral so the outfit stays defined without becoming stark."
            )
        }
    }

    func explanation(
        phenotype: UserPhenotype,
        analysis: Analysis,
        rgb: RGBAnalysis,
        confidence: Double
    ) -> StyleRecommendationExplanation {
        var why = [
            "\(analysis.season.rawValue) supplies the base colour family because the engine always prioritises a valid stored season before modifiers.",
            "\(analysis.profile.undertone.capitalized) undertone refines hue temperature; \(analysis.profile.saturation) saturation controls clarity.",
            "\(analysis.profile.contrast.capitalized) contrast determines outfit separation, while \(analysis.profile.depth) skin depth only shifts shade value."
        ]
        if let missing = analysis.closestMissingSeason {
            why.append(
                "The profile overlaps the currently unsupported \(missing) class, so \(analysis.season.rawValue) is used as the closest stored palette."
            )
        }
        if !rgb.samples.isEmpty {
            why.append(
                "Valid RGB samples were converted from sRGB to CIELAB/CIELCH and used only to validate lightness, chroma, and feature contrast."
            )
        }

        let actualSignals = [
            phenotype.seasonalPalette,
            phenotype.undertone,
            phenotype.saturationLevel,
            phenotype.contrastLevel,
            phenotype.skinTone
        ].compactMap { $0?.trimmedNonEmpty }
        let signalSummary = actualSignals.isEmpty
            ? "the available partial scan"
            : actualSignals.joined(separator: ", ")
        let summary = "Your \(analysis.season.rawValue) recommendations translate \(signalSummary) into a \(analysis.profile.contrast)-contrast, \(analysis.profile.saturation) palette with \(analysis.profile.depth)-aware shade depth."

        return StyleRecommendationExplanation(
            summary: summary,
            whyItWorks: why,
            inputSignalsUsed: unique(analysis.inputSignalsUsed),
            warnings: unique(analysis.warnings),
            confidenceAdjustments: analysis.confidenceAdjustments + (
                abs(rgb.confidenceAdjustment) > 0.000_1
                    ? ["Validated RGB/LAB signals \(String(format: "%+.3f", rgb.confidenceAdjustment))"]
                    : []
            )
        )
    }

    func clothingItems(
        phenotype: UserPhenotype,
        profile: StyleRecommendationProfile,
        guidance: StyleOutfitGuidance
    ) -> [StyleRecommendationItem] {
        var items = guidance.recommendedFormulas.prefix(5).enumerated().map { index, formula in
            item(
                phenotype,
                category: "outfit-formula",
                key: "\(profile.contrast)-\(index)",
                title: formula,
                explanation: "A ready-to-use \(profile.contrast)-contrast formula built from your recommended palette.",
                priority: index == 0 ? .high : .medium,
                attribute: phenotype.contrastLevel
            )
        }
        items.append(item(
            phenotype,
            category: "clothing",
            key: "print-guidance",
            title: "Match prints to your contrast",
            explanation: guidance.printGuidance,
            priority: .medium,
            attribute: phenotype.contrastLevel
        ))
        return items
    }

    func groomingItems(for phenotype: UserPhenotype) -> GroomingItems {
        let face = normalized(phenotype.faceShape)
        let jaw = normalized(phenotype.jawDefinition)
        let hairstyle: StyleRecommendationItem
        if face.contains("round") {
            hairstyle = item(
                phenotype,
                category: "hair",
                key: "round-height",
                title: "Add height with controlled sides",
                explanation: "A little structure on top and less width at the sides creates a cleaner vertical frame for a round face.",
                priority: .high,
                attribute: phenotype.faceShape
            )
        } else if face.containsAny("square", "broad") {
            hairstyle = item(
                phenotype,
                category: "hair",
                key: "square-soft-edges",
                title: "Use texture to soften the edges",
                explanation: "Movement on top and a clean taper complement a square frame without repeating its width too rigidly.",
                priority: .high,
                attribute: phenotype.faceShape
            )
        } else {
            hairstyle = item(
                phenotype,
                category: "hair",
                key: "balanced-texture",
                title: "Prioritise balanced texture",
                explanation: "A tidy perimeter with natural movement keeps the hairstyle adaptable while facial structure remains the focus.",
                priority: .medium,
                attribute: phenotype.faceShape
            )
        }

        let facialHair = item(
            phenotype,
            category: "facial-hair",
            key: jaw.containsAny("defined", "good", "sharp") ? "reveal-jaw" : "light-contour",
            title: jaw.containsAny("defined", "good", "sharp") ? "Keep the jawline visible" : "Use light contouring",
            explanation: jaw.containsAny("defined", "good", "sharp")
                ? "Shorter density and clean cheek lines preserve the jaw definition already present in your scan."
                : "Light, even stubble can add lower-third definition without creating a heavy outline.",
            priority: .medium,
            attribute: phenotype.jawDefinition
        )
        return GroomingItems(hairstyles: [hairstyle], facialHair: [facialHair])
    }

    func accessoryItems(
        phenotype: UserPhenotype,
        metals: [StyleColorSwatch],
        contrast: String
    ) -> [StyleRecommendationItem] {
        let names = metals.map(\.name).joined(separator: ", ")
        return [
            item(
                phenotype,
                category: "accessories",
                key: "palette-metals",
                title: "Use \(names)",
                explanation: "These metal colours follow the palette's temperature and work well in jewellery, frames, watch hardware, and buckles.",
                priority: .medium,
                attribute: phenotype.undertone
            ),
            item(
                phenotype,
                category: "accessories",
                key: "\(contrast)-definition",
                title: contrast == "high" ? "Choose defined accessory edges" : "Keep accessory contrast controlled",
                explanation: contrast == "high"
                    ? "Clear outlines and deliberate hardware echo stronger natural contrast."
                    : "Medium-weight frames and quieter hardware keep accessories from overpowering the face.",
                priority: .medium,
                attribute: phenotype.contrastLevel
            )
        ]
    }

    func photographyItems(
        phenotype: UserPhenotype,
        contrast: String,
        nearFaceGuidance: String
    ) -> [StyleRecommendationItem] {
        [
            item(
                phenotype,
                category: "photography",
                key: contrast == "high" ? "defined-light" : "soft-light",
                title: contrast == "high" ? "Use directional, controlled light" : "Use broad, soft light",
                explanation: contrast == "high"
                    ? "A controlled key light preserves facial definition while gentle fill keeps shadows usable."
                    : "Window light or a large diffused source keeps facial transitions aligned with softer contrast.",
                priority: .high,
                attribute: phenotype.contrastLevel
            ),
            item(
                phenotype,
                category: "photography",
                key: "near-face-palette",
                title: "Keep the background palette-aware",
                explanation: nearFaceGuidance,
                priority: .medium,
                attribute: phenotype.seasonalPalette
            )
        ]
    }

    func colorItem(
        _ color: StyleColorSwatch,
        phenotype: UserPhenotype,
        avoid: Bool
    ) -> StyleRecommendationItem {
        item(
            phenotype,
            category: avoid ? "limit-color" : "best-color",
            key: color.id,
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

    func parsedUndertone(_ raw: String?) -> Undertone? {
        let value = normalized(raw)
        if value.containsAny("warm", "gold", "olive") { return .warm }
        if value.containsAny("cool", "pink", "blue") { return .cool }
        if value.contains("neutral") { return .neutral }
        return nil
    }

    func parsedDepth(_ raw: String?) -> Depth? {
        let value = normalized(raw)
        if value.containsAny("light", "fair", "pale") { return .light }
        if value.containsAny("deep", "dark") { return .deep }
        if value.containsAny("medium", "mid") { return .medium }
        return nil
    }

    func parsedSaturation(_ raw: String?) -> Saturation? {
        let value = normalized(raw)
        if value.containsAny("muted", "soft", "greyed", "grayed", "desaturated") { return .muted }
        if value.containsAny("vibrant", "bright", "clear", "saturated") { return .vibrant }
        if value.containsAny("balanced", "medium", "moderate") { return .balanced }
        return nil
    }

    func parsedContrast(_ raw: String?) -> Contrast? {
        let value = normalized(raw)
        if value.containsAny("high", "strong") { return .high }
        if value.containsAny("low", "soft") { return .low }
        if value.containsAny("medium", "balanced", "moderate") { return .medium }
        return nil
    }

    func tieBreakerDirection(for phenotype: UserPhenotype) -> Undertone {
        let values = [
            phenotype.eyeColor,
            phenotype.hairColor,
            phenotype.eyebrowColor,
            phenotype.lipColor
        ].compactMap { $0?.lowercased() }.joined(separator: " ")
        let warmScore = [
            "ginger", "gold", "copper", "coral", "peach", "brick", "brownish",
            "beige brown", "warm pink", "warm burgundy"
        ].filter(values.contains).count
        let coolScore = [
            "blue", "gray", "grey", "plum", "burgundy", "pale pink", "soft pink", "rose"
        ].filter(values.contains).count
        return warmScore > coolScore ? .warm : .cool
    }

    func validate<T>(
        raw: String?,
        parsed: T?,
        field: String,
        accepted: String,
        warnings: inout [String],
        used: inout [String]
    ) {
        guard let raw = raw?.trimmedNonEmpty else {
            warnings.append("\(field) is missing; \(accepted.components(separatedBy: ",").first ?? "a balanced value") defaults were used.")
            return
        }
        guard parsed != nil else {
            warnings.append("Invalid \(field) value '\(raw)'; expected \(accepted).")
            return
        }
        used.append("\(field)=\(raw)")
    }

    func roundedConfidence(_ value: Double) -> Double {
        let clamped = min(0.96, max(0.35, value))
        return (clamped * 100).rounded() / 100
    }

    func normalized(_ value: String?) -> String {
        value?.lowercased().trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    func unique(_ values: [String]) -> [String] {
        values.reduce(into: [String]()) { result, value in
            if !result.contains(value) {
                result.append(value)
            }
        }
    }
}

private extension String {
    var trimmedNonEmpty: String? {
        let value = trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }

    func containsAny(_ values: String...) -> Bool {
        values.contains { contains($0) }
    }
}

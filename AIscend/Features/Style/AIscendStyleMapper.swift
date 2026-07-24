//
//  AIscendStyleMapper.swift
//  AIscend
//
//  Created by Codex on 7/3/26.
//

import Foundation

struct AIscendStyleSnapshot: Hashable, Sendable {
    var sourceLabel: String
    var scanDetail: String
    var archetype: AIscendStyleArchetype
    var palette: [AIscendStyleSwatch]
    var clothing: [AIscendStyleRecommendation]
    var materials: [AIscendStyleRecommendation]
    var hairstyles: [AIscendStyleRecommendation]
    var facialHair: [AIscendStyleRecommendation]
    var accessories: [AIscendStyleRecommendation]
    var outfitRules: AIscendOutfitRules
    var signals: [AIscendStyleSignal]
    var isPlaceholder: Bool

    static let placeholder = AIscendStyleMapper.snapshot(from: nil)
}

struct AIscendStyleInput: Hashable, Sendable {
    var skinTone: String?
    var undertone: String?
    var season: String?
    var contrast: String?
    var saturation: String?
    var faceShape: String?
    var jaw: String?
    var cheekbones: String?
    var hairColour: String?
    var eyeColour: String?
    var aestheticTags: [String]

    var hasSignals: Bool {
        skinTone != nil
            || undertone != nil
            || season != nil
            || contrast != nil
            || saturation != nil
            || faceShape != nil
            || jaw != nil
            || cheekbones != nil
            || hairColour != nil
            || eyeColour != nil
            || !aestheticTags.isEmpty
    }

    static let editorialDefault = AIscendStyleInput(
        skinTone: "medium",
        undertone: "neutral warm",
        season: "deep autumn",
        contrast: "medium high",
        saturation: "muted rich",
        faceShape: "oval square",
        jaw: "defined",
        cheekbones: "prominent",
        hairColour: "dark brown",
        eyeColour: "green gray",
        aestheticTags: ["classic", "polished", "minimal"]
    )
}

struct AIscendStyleArchetype: Hashable, Sendable {
    let title: String
    let subtitle: String
    let detail: String
    let tags: [String]
}

struct AIscendStyleSwatch: Identifiable, Hashable, Sendable {
    let name: String
    let hex: String
    let role: String

    var id: String { "\(name)-\(hex)" }
}

struct AIscendStyleRecommendation: Identifiable, Hashable, Sendable {
    let title: String
    let detail: String
    let symbol: String
    let accent: RoutineAccent

    var id: String { title }
}

struct AIscendOutfitRules: Hashable, Sendable {
    let dos: [String]
    let donts: [String]
}

struct AIscendStyleSignal: Identifiable, Hashable, Sendable {
    let title: String
    let value: String
    let symbol: String

    var id: String { title }
}

enum AIscendStyleMapper {
    static func snapshot(from record: PersistedScanRecord?) -> AIscendStyleSnapshot {
        guard let record else {
            return snapshot(
                input: .editorialDefault,
                sourceLabel: "Style preview",
                scanDetail: "Add a face scan to personalize palette, grooming, and wardrobe recommendations.",
                isPlaceholder: true
            )
        }

        let input = styleInput(from: record.payload)
        let resolvedInput = input.hasSignals ? input : .editorialDefault

        return snapshot(
            input: resolvedInput,
            sourceLabel: input.hasSignals ? "Latest scan style" : "Style preview",
            scanDetail: input.hasSignals
                ? "AIScend translated your saved face analysis into practical style guidance."
                : "The saved scan is missing style signals, so AIScend filled the dashboard with refined defaults.",
            isPlaceholder: !input.hasSignals
        )
    }

    static func snapshot(
        input: AIscendStyleInput,
        sourceLabel: String = "Latest scan style",
        scanDetail: String = "AIScend translated your saved face analysis into practical style guidance.",
        isPlaceholder: Bool = false
    ) -> AIscendStyleSnapshot {
        AIscendStyleSnapshot(
            sourceLabel: sourceLabel,
            scanDetail: scanDetail,
            archetype: archetype(for: input),
            palette: palette(for: input),
            clothing: clothingRecommendations(for: input),
            materials: materialRecommendations(for: input),
            hairstyles: hairstyleRecommendations(for: input),
            facialHair: facialHairRecommendations(for: input),
            accessories: accessoryRecommendations(for: input),
            outfitRules: outfitRules(for: input),
            signals: signals(for: input),
            isPlaceholder: isPlaceholder
        )
    }

    private static func styleInput(from payload: ScanPayload) -> AIscendStyleInput {
        let raw = payload.raw
        let jsonData = raw["json_data"]?.objectValue
            ?? raw["jsonData"]?.objectValue
            ?? raw
        let style = jsonData["style"]?.objectValue
            ?? jsonData["Style"]?.objectValue
            ?? jsonData["styleAttributes"]?.objectValue
            ?? jsonData["StyleAttributes"]?.objectValue
            ?? [:]
        let colouring = jsonData["colouring"]?.objectValue
            ?? jsonData["coloring"]?.objectValue
            ?? jsonData["Colouring"]?.objectValue
            ?? jsonData["Coloring"]?.objectValue
            ?? jsonData["colouringAttributes"]?.objectValue
            ?? jsonData["coloringAttributes"]?.objectValue
            ?? [:]
        let faceAttributes = jsonData["FaceAttributes"]?.objectValue
            ?? jsonData["faceAttributes"]?.objectValue
            ?? jsonData["face_attributes"]?.objectValue
            ?? jsonData["Face_Attributes"]?.objectValue
            ?? [:]
        let facialRatings = jsonData["facial_ratings"]?.objectValue
            ?? jsonData["FacialRatings"]?.objectValue
            ?? jsonData["facialRatings"]?.objectValue
            ?? jsonData["ratings"]?.objectValue
            ?? jsonData["Ratings"]?.objectValue
            ?? raw["Scores"]?.objectValue
            ?? raw["scores"]?.objectValue
            ?? [:]
        let frontProfile = payload.frontProfile
        let face = frontProfile["face"]?.objectValue ?? [:]
        let jawArea = frontProfile["jaw_area"]?.objectValue
            ?? frontProfile["jawArea"]?.objectValue
            ?? [:]
        let eyes = frontProfile["eyes"]?.objectValue ?? [:]
        let phenotype = frontProfile["Phenotype"]?.objectValue
            ?? frontProfile["phenotype"]?.objectValue
            ?? [:]
        let skin = frontProfile["skin"]?.objectValue
            ?? jsonData["skin"]?.objectValue
            ?? jsonData["SkinAttributes"]?.objectValue
            ?? [:]

        return AIscendStyleInput(
            skinTone: firstString(in: [style, colouring, skin, phenotype, faceAttributes, raw], for: ["skin_tone", "skinTone", "tone", "complexion", "skin"]),
            undertone: firstString(in: [style, colouring, skin, phenotype, faceAttributes, raw], for: ["undertone", "skin_undertone", "skinUndertone"]),
            season: firstString(in: [style, colouring, phenotype, raw], for: ["season", "colour_season", "color_season", "colourSeason", "colorSeason", "seasonal_palette", "paletteSeason"]),
            contrast: firstString(in: [style, colouring, phenotype, faceAttributes, facialRatings, raw], for: ["contrast", "facial_contrast", "facialContrast", "palette_contrast", "paletteContrast"]),
            saturation: firstString(in: [style, colouring, phenotype, faceAttributes, raw], for: ["saturation", "chroma", "colour_saturation", "color_saturation", "colorSaturation"]),
            faceShape: firstString(in: [style, faceAttributes, face, raw], for: ["face_shape", "faceShape", "shape"]),
            jaw: joinedSignals([
                firstString(in: [style, faceAttributes, jawArea, face, payload.sideProfile["face"]?.objectValue ?? [:], facialRatings], for: ["jaw", "jawline", "jaw_width", "jawWidth", "visibility", "jaw_visibility", "jaw_rating", "jawRating"]),
                firstString(in: [faceAttributes, jawArea], for: ["chin", "chin_width", "chinWidth"])
            ]),
            cheekbones: firstString(in: [style, faceAttributes, face, facialRatings], for: ["cheekbones", "cheekbone_prominence", "cheekboneProminence", "cheekbone_rating", "cheekboneRating"]),
            hairColour: firstString(in: [style, colouring, phenotype, faceAttributes, raw], for: ["hair_colour", "hairColor", "hair", "hair_color"]),
            eyeColour: firstString(in: [style, colouring, phenotype, eyes, faceAttributes], for: ["eye_colour", "eyeColor", "eyes", "eye_color", "colour", "color"]),
            aestheticTags: firstStrings(in: [style, faceAttributes, colouring, raw, face, eyes], for: ["aesthetic_tags", "aestheticTags", "style_tags", "styleTags", "tags", "features"])
        )
    }

    private static func archetype(for input: AIscendStyleInput) -> AIscendStyleArchetype {
        let tags = normalizedTags(input.aestheticTags)
        let isSharp = containsAny(input.jaw, ["sharp", "defined", "projected"]) || containsAny(input.cheekbones, ["prominent", "high", "angular"])
        let isWarm = containsAny(input.undertone, ["warm", "gold", "olive"]) || containsAny(input.hairColour, ["brown", "dark", "black"])
        let isDeepSeason = containsAny(input.season, ["deep", "dark", "winter", "autumn"])

        if tags.contains("editorial") || tags.contains("artful") || containsAny(input.faceShape, ["long", "oval"]) {
            return AIscendStyleArchetype(
                title: "Modern Editorial",
                subtitle: "Clean shapes, deliberate texture, and controlled contrast.",
                detail: "Your features support outfits with one elevated focal point: textured knitwear, structured outerwear, or a sharper collar balanced by simple grooming.",
                tags: ["textured", "minimal", "structured"]
            )
        }

        if isSharp && (isWarm || isDeepSeason) {
            return AIscendStyleArchetype(
                title: "Polished Contrast",
                subtitle: "Strong grooming, rich neutrals, and crisp silhouettes.",
                detail: "Defined facial structure reads best with cleaner lines, deeper colours, and pieces that frame the face without fighting it.",
                tags: ["tailored", "rich neutrals", "clean grooming"]
            )
        }

        return AIscendStyleArchetype(
            title: "Refined Minimal",
            subtitle: "Quiet luxury basics with practical, face-led styling.",
            detail: "The safest lane is simple but intentional: quality layers, restrained accessories, and grooming that keeps attention on the face.",
            tags: ["quiet", "premium", "versatile"]
        )
    }

    private static func palette(for input: AIscendStyleInput) -> [AIscendStyleSwatch] {
        let isCool = containsAny(input.undertone, ["cool", "pink", "blue"])
        let isWarm = containsAny(input.undertone, ["warm", "gold", "olive"])
        let highContrast = containsAny(input.contrast, ["high", "deep", "strong"])
        let muted = containsAny(input.saturation, ["muted", "soft", "desaturated"])
        let season = input.season?.lowercased() ?? ""

        if isCool || season.contains("winter") || season.contains("summer") {
            return [
                AIscendStyleSwatch(name: "Ink navy", hex: "101827", role: "anchor"),
                AIscendStyleSwatch(name: "Charcoal", hex: "252A33", role: "tailoring"),
                AIscendStyleSwatch(name: "Cool stone", hex: "B8BCC6", role: "neutral"),
                AIscendStyleSwatch(name: "Icy blue", hex: "9CB7D8", role: "accent"),
                AIscendStyleSwatch(name: highContrast ? "Burgundy" : "Dusty mauve", hex: highContrast ? "6F1D2A" : "A5798B", role: "depth")
            ]
        }

        if isWarm || season.contains("autumn") || season.contains("spring") {
            return [
                AIscendStyleSwatch(name: "Espresso", hex: "211814", role: "anchor"),
                AIscendStyleSwatch(name: "Olive", hex: "556044", role: "utility"),
                AIscendStyleSwatch(name: "Camel", hex: "B4885A", role: "neutral"),
                AIscendStyleSwatch(name: muted ? "Burnt rose" : "Terracotta", hex: muted ? "A65F57" : "B65A32", role: "accent"),
                AIscendStyleSwatch(name: "Cream", hex: "E8D9C3", role: "lift")
            ]
        }

        return [
            AIscendStyleSwatch(name: "Soft black", hex: "111114", role: "anchor"),
            AIscendStyleSwatch(name: "Slate", hex: "3E4854", role: "neutral"),
            AIscendStyleSwatch(name: "Taupe", hex: "8D8172", role: "bridge"),
            AIscendStyleSwatch(name: "Bone", hex: "DCD3C2", role: "lift"),
            AIscendStyleSwatch(name: "Muted teal", hex: "4F7C78", role: "accent")
        ]
    }

    private static func materialRecommendations(for input: AIscendStyleInput) -> [AIscendStyleRecommendation] {
        let muted = containsAny(input.saturation, ["muted", "soft", "desaturated"])
        let highContrast = containsAny(input.contrast, ["high", "deep", "strong"])
        let warm = containsAny(input.undertone, ["warm", "gold", "olive"]) || containsAny(input.season, ["autumn", "spring"])

        return [
            AIscendStyleRecommendation(
                title: muted ? "Brushed and matte texture" : "Clean compact texture",
                detail: muted
                    ? "Suede, brushed cotton, merino, garment-dyed twill, and soft wool add depth without looking shiny."
                    : "Crisp cotton, smooth merino, technical nylon, and compact knits keep the look cleaner near the face.",
                symbol: "swatchpalette.fill",
                accent: .sky
            ),
            AIscendStyleRecommendation(
                title: highContrast ? "Visible weave, low shine" : "Soft tonal fabrics",
                detail: highContrast
                    ? "Use denim, hopsack, ribbed knits, or matte leather to hold contrast without glare."
                    : "Use jersey, flannel, brushed wool, and soft twill so outfits read cohesive rather than stark.",
                symbol: "square.grid.3x3.fill",
                accent: .mint
            ),
            AIscendStyleRecommendation(
                title: warm ? "Natural finishes" : "Cool polished finishes",
                detail: warm
                    ? "Tortoise, aged brass, olive canvas, and warm leather will usually harmonize with the palette."
                    : "Gunmetal, black acetate, silver hardware, and cool technical fabrics keep the styling sharper.",
                symbol: "sparkles",
                accent: .dawn
            )
        ]
    }

    private static func clothingRecommendations(for input: AIscendStyleInput) -> [AIscendStyleRecommendation] {
        let sharpStructure = containsAny(input.jaw, ["sharp", "defined", "projected"]) || containsAny(input.cheekbones, ["prominent", "high"])
        let highContrast = containsAny(input.contrast, ["high", "deep", "strong"])

        return [
            AIscendStyleRecommendation(
                title: sharpStructure ? "Structured top layers" : "Soft-structured layers",
                detail: sharpStructure
                    ? "Lean into overshirts, cropped jackets, and clean blazers that echo jaw and cheekbone definition."
                    : "Use knit polos, chore jackets, and relaxed overshirts to add frame without harsh lines.",
                symbol: "jacket.fill",
                accent: .sky
            ),
            AIscendStyleRecommendation(
                title: highContrast ? "Dark anchor, light lift" : "Tonal low-contrast outfits",
                detail: highContrast
                    ? "Build outfits around black, espresso, navy, or charcoal, then add one lighter layer near the face."
                    : "Keep shirt, jacket, and trouser values closer together for a calmer, more expensive read.",
                symbol: "square.split.2x1.fill",
                accent: .dawn
            ),
            AIscendStyleRecommendation(
                title: "Face-framing necklines",
                detail: "Crew necks, clean open collars, and quarter-zips work well; avoid busy collars fighting the face.",
                symbol: "rectangle.roundedtop.fill",
                accent: .mint
            )
        ]
    }

    private static func hairstyleRecommendations(for input: AIscendStyleInput) -> [AIscendStyleRecommendation] {
        let longFace = containsAny(input.faceShape, ["long", "rectangle", "oblong"])
        let squareFace = containsAny(input.faceShape, ["square", "broad"])

        return [
            AIscendStyleRecommendation(
                title: longFace ? "Controlled side volume" : "Lifted texture",
                detail: longFace
                    ? "Keep top height moderate and add soft width through the sides so the face does not read longer."
                    : "A textured top with controlled lift supports cheekbones and keeps the profile sharper.",
                symbol: "comb.fill",
                accent: .dawn
            ),
            AIscendStyleRecommendation(
                title: squareFace ? "Softened corners" : "Clean perimeter",
                detail: squareFace
                    ? "Avoid boxy temples; use a cleaner taper with movement on top to soften strong facial geometry."
                    : "Keep edges tidy and let the top carry the personality.",
                symbol: "scissors",
                accent: .sky
            )
        ]
    }

    private static func facialHairRecommendations(for input: AIscendStyleInput) -> [AIscendStyleRecommendation] {
        let definedJaw = containsAny(input.jaw, ["defined", "sharp", "projected", "good"])
        let roundFace = containsAny(input.faceShape, ["round", "soft"])

        return [
            AIscendStyleRecommendation(
                title: definedJaw ? "Short boxed precision" : "Light contour stubble",
                detail: definedJaw
                    ? "Keep cheek lines clean and density short so facial hair sharpens without hiding structure."
                    : "Use light stubble to create lower-third definition without adding bulk.",
                symbol: "mustache.fill",
                accent: .mint
            ),
            AIscendStyleRecommendation(
                title: roundFace ? "Vertical chin emphasis" : "Balanced neckline",
                detail: roundFace
                    ? "Keep sides tighter and slightly strengthen the chin area to lengthen the lower face."
                    : "Set the neckline cleanly above the Adam's apple and avoid over-carving.",
                symbol: "line.diagonal",
                accent: .sky
            )
        ]
    }

    private static func accessoryRecommendations(for input: AIscendStyleInput) -> [AIscendStyleRecommendation] {
        let warm = containsAny(input.undertone, ["warm", "gold", "olive"])
        let faceShape = input.faceShape?.lowercased() ?? ""

        return [
            AIscendStyleRecommendation(
                title: warm ? "Warm metal accents" : "Cool metal accents",
                detail: warm
                    ? "Gold, bronze, and tortoise details will usually harmonize better near the face."
                    : "Silver, gunmetal, black acetate, and cool-toned frames keep the palette cleaner.",
                symbol: "sparkle.magnifyingglass",
                accent: .dawn
            ),
            AIscendStyleRecommendation(
                title: faceShape.contains("round") ? "Angular frames" : "Balanced frames",
                detail: faceShape.contains("round")
                    ? "Choose rectangular or softly angular eyewear to add structure."
                    : "Try medium-width frames that do not overpower cheekbones or brows.",
                symbol: "eyeglasses",
                accent: .sky
            )
        ]
    }

    private static func outfitRules(for input: AIscendStyleInput) -> AIscendOutfitRules {
        let highContrast = containsAny(input.contrast, ["high", "deep", "strong"])

        return AIscendOutfitRules(
            dos: [
                highContrast ? "Use one dark anchor piece near the face." : "Keep outfit values tonal and close together.",
                "Repeat one palette colour in shoes, belt, or watch strap.",
                "Keep collars clean and intentional; the face should stay the focal point.",
                "Use texture when the outfit is simple: knit, suede, brushed cotton, wool."
            ],
            donts: [
                "Do not stack more than one loud colour near the face.",
                "Avoid stretched necklines, tired black tees, or flimsy collars.",
                "Do not hide strong cheekbones or jawline with bulky hoods every day.",
                "Avoid accessories that are shinier than the outfit itself."
            ]
        )
    }

    private static func signals(for input: AIscendStyleInput) -> [AIscendStyleSignal] {
        [
            AIscendStyleSignal(title: "Undertone", value: input.undertone ?? "Neutral", symbol: "paintpalette.fill"),
            AIscendStyleSignal(title: "Season", value: input.season ?? "Balanced", symbol: "leaf.fill"),
            AIscendStyleSignal(title: "Contrast", value: input.contrast ?? "Medium", symbol: "circle.lefthalf.filled"),
            AIscendStyleSignal(title: "Face shape", value: input.faceShape ?? "Balanced", symbol: "hexagon.fill"),
            AIscendStyleSignal(title: "Hair", value: input.hairColour ?? "Natural", symbol: "comb.fill")
        ]
    }

    private static func firstString(in objects: [[String: ScanJSONValue]], for keys: [String]) -> String? {
        for object in objects {
            for key in keys {
                if let value = object[key]?.stringValue {
                    return value
                }
            }
        }

        return nil
    }

    private static func firstStrings(in objects: [[String: ScanJSONValue]], for keys: [String]) -> [String] {
        for object in objects {
            for key in keys {
                guard let value = object[key] else {
                    continue
                }

                if let array = value.arrayValue {
                    let values = array.compactMap(\.stringValue)
                    if !values.isEmpty {
                        return values
                    }
                }

                if let string = value.stringValue {
                    let values = string
                        .split(separator: ",")
                        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                        .filter { !$0.isEmpty }
                    if !values.isEmpty {
                        return values
                    }
                }
            }
        }

        return []
    }

    private static func joinedSignals(_ values: [String?]) -> String? {
        let joined = values
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")

        return joined.isEmpty ? nil : joined
    }

    private static func containsAny(_ value: String?, _ needles: [String]) -> Bool {
        guard let value else {
            return false
        }

        let lowered = value.lowercased()
        return needles.contains { lowered.contains($0) }
    }

    private static func normalizedTags(_ tags: [String]) -> Set<String> {
        Set(tags.map { $0.lowercased().trimmingCharacters(in: .whitespacesAndNewlines) })
    }
}

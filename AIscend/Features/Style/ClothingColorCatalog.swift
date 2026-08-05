//
//  ClothingColorCatalog.swift
//  AIscend
//

import Foundation

enum StyleSeasonID: String, CaseIterable, Codable, Sendable {
    case brightSpring = "Bright Spring"
    case lightSpring = "Light Spring"
    case trueAutumn = "True Autumn"
    case darkAutumn = "Dark Autumn"
    case brightWinter = "Bright Winter"
    case trueWinter = "True Winter"
    case lightSummer = "Light Summer"
    case trueSummer = "True Summer"
    case softSummer = "Soft Summer"

    var expectedTemperature: String {
        switch self {
        case .brightSpring, .lightSpring, .trueAutumn, .darkAutumn:
            "warm"
        case .brightWinter, .trueWinter, .lightSummer, .trueSummer, .softSummer:
            "cool"
        }
    }

    var expectedChroma: String {
        switch self {
        case .brightSpring, .brightWinter:
            "vibrant"
        case .trueAutumn, .lightSummer, .trueSummer, .softSummer:
            "muted"
        case .lightSpring, .darkAutumn, .trueWinter:
            "balanced"
        }
    }

    var expectedValue: String {
        switch self {
        case .lightSpring, .lightSummer:
            "light"
        case .darkAutumn:
            "deep"
        default:
            "medium"
        }
    }

    var expectedContrast: String {
        switch self {
        case .brightSpring, .darkAutumn, .brightWinter, .trueWinter:
            "high"
        case .trueAutumn, .trueSummer:
            "medium"
        case .lightSpring, .lightSummer, .softSummer:
            "low"
        }
    }

    static func parse(_ value: String?) -> StyleSeasonID? {
        guard let normalized = value?.styleNormalized else { return nil }
        return allCases.first { $0.rawValue.styleNormalized == normalized }
    }
}

struct StyleSeasonDefinition: Sendable {
    let season: StyleSeasonID
    let palette: StylePaletteResult
}

enum ClothingColorCatalog {
    static func definition(for season: StyleSeasonID) -> StyleSeasonDefinition {
        let blueprint = blueprint(for: season)
        let neutrals = records(blueprint.neutrals, role: "neutral", season: season)
        let accents = records(blueprint.accents, role: "accent", season: season)
        let lights = records(blueprint.lights, role: "light", season: season)
        let deeps = records(blueprint.deeps, role: "deep", season: season)
        let metals = records(blueprint.metals, role: "metal", season: season)
        let limits = records(blueprint.limits, role: "limit", season: season)
        let best = mergeRoles(neutrals + accents + lights + deeps)

        return StyleSeasonDefinition(
            season: season,
            palette: StylePaletteResult(
                bestColors: best,
                bestNeutrals: neutrals,
                accentColors: accents,
                lightShades: lights,
                deepShades: deeps,
                metalColors: metals,
                colorsToLimit: limits
            )
        )
    }
}

private extension ClothingColorCatalog {
    struct Seed: Sendable {
        let name: String
        let hex: String
    }

    struct Blueprint: Sendable {
        let neutrals: [Seed]
        let accents: [Seed]
        let lights: [Seed]
        let deeps: [Seed]
        let metals: [Seed]
        let limits: [Seed]
    }

    static func blueprint(for season: StyleSeasonID) -> Blueprint {
        switch season {
        case .brightSpring:
            Blueprint(
                neutrals: seeds([
                    ("Warm Navy", "#23405A"), ("Camel", "#B78A5A"), ("Warm Taupe", "#9C8069"),
                    ("Soft White", "#F7F0DF"), ("Chocolate", "#5A3825")
                ]),
                accents: seeds([
                    ("Clear Bright Blue", "#1688E8"), ("Sharp Yellow", "#F6D743"), ("Vivid Coral", "#F26B5E"),
                    ("True Red", "#E5342F"), ("Lively Green", "#35A853"), ("Bright Warm Pink", "#F24F8A")
                ]),
                lights: seeds([
                    ("Clear Aqua", "#72D7D0"), ("Fresh Peach", "#F7B58D"),
                    ("Primrose", "#F8E57B"), ("Warm Sky Blue", "#7AC4E8")
                ]),
                deeps: seeds([
                    ("Deep Teal", "#096B72"), ("Petrol Blue", "#176A86"),
                    ("Warm Burgundy", "#7D2735"), ("Espresso", "#3B241B")
                ]),
                metals: seeds([
                    ("Bright Gold", "#D9A928"), ("Rose Gold", "#C98D7B"), ("Polished Bronze", "#A66B38")
                ]),
                limits: seeds([
                    ("Dusty Mauve", "#9B7D91"), ("Cool Charcoal", "#3E424B"), ("Muddy Brown", "#715B42"),
                    ("Blue Grey", "#758792"), ("Icy Lavender", "#D7D3ED")
                ])
            )

        case .lightSpring:
            Blueprint(
                neutrals: seeds([
                    ("Dove Grey", "#B9B4AA"), ("Soft White", "#F7F1E4"), ("Light Camel", "#C9A77E"),
                    ("Warm Stone", "#B8A895"), ("Light Warm Navy", "#52677A")
                ]),
                accents: seeds([
                    ("Pale Warm Pink", "#F3B6BE"), ("Mint", "#A8DDB5"), ("Light Aqua", "#8AD9D2"),
                    ("Rose Pink", "#DF8FA2"), ("Grass Green", "#79B85A"), ("Warm Apricot", "#F2B17B")
                ]),
                lights: seeds([
                    ("Buttercream", "#F5E6A8"), ("Peach Tint", "#F9D2BA"),
                    ("Warm Powder Blue", "#AED6E5"), ("Pale Coral", "#F6B0A4")
                ]),
                deeps: seeds([
                    ("Soft Teal", "#4D8B86"), ("Rosewood", "#8E5962"),
                    ("Warm Denim", "#58758A"), ("Milk Chocolate", "#80604A")
                ]),
                metals: seeds([
                    ("Light Gold", "#D8B75A"), ("Champagne Gold", "#D9C394"), ("Soft Rose Gold", "#CCA493")
                ]),
                limits: seeds([
                    ("True Black", "#111114"), ("Optic White", "#FFFFFF"), ("Deep Burgundy", "#5C1729"),
                    ("Neon Magenta", "#FF1493"), ("Icy Charcoal", "#454B57")
                ])
            )

        case .trueAutumn:
            Blueprint(
                neutrals: seeds([
                    ("Camel", "#B58A5A"), ("Tan", "#A8794F"), ("Warm Brown", "#6A4330"),
                    ("Cream", "#E7D2B2"), ("Olive Neutral", "#6E7048")
                ]),
                accents: seeds([
                    ("Olive", "#717A3D"), ("Moss", "#59633B"), ("Golden Yellow", "#D5A21E"),
                    ("Rust", "#A84E2C"), ("Terracotta", "#B85F42"), ("Warm Tomato Red", "#B9432F")
                ]),
                lights: seeds([
                    ("Warm Sand", "#D3B486"), ("Buttermilk", "#EAD79A"),
                    ("Apricot", "#DEA170"), ("Sage", "#A8A67A")
                ]),
                deeps: seeds([
                    ("Forest Green", "#334B31"), ("Chocolate", "#4D2D22"),
                    ("Auburn", "#773A28"), ("Deep Olive", "#40462C")
                ]),
                metals: seeds([
                    ("Antique Gold", "#B08D3B"), ("Copper", "#B66A3C"), ("Bronze", "#8C633D")
                ]),
                limits: seeds([
                    ("Icy Pink", "#EACFE0"), ("Electric Blue", "#1769FF"), ("Optic White", "#FFFFFF"),
                    ("Cool Fuchsia", "#C52883"), ("Blue Charcoal", "#364153")
                ])
            )

        case .darkAutumn:
            Blueprint(
                neutrals: seeds([
                    ("Marine Navy", "#243B45"), ("Espresso", "#34231E"), ("Deep Camel", "#9A6F45"),
                    ("Soft White", "#E8DDC8"), ("Warm Charcoal", "#49413A")
                ]),
                accents: seeds([
                    ("Deep Teal", "#155B5C"), ("Forest Green", "#294D35"), ("Paprika", "#A6482F"),
                    ("Rich Red", "#9D2F2E"), ("Warm Burgundy", "#6F2933"), ("Mustard", "#B58A23")
                ]),
                lights: seeds([
                    ("Oyster", "#D5C6AE"), ("Warm Sage", "#9E9B70"),
                    ("Spiced Apricot", "#D08B62"), ("Muted Gold", "#C29B51")
                ]),
                deeps: seeds([
                    ("Dark Olive", "#39402A"), ("Oxblood", "#54252A"),
                    ("Dark Chocolate", "#2D211C"), ("Petrol Navy", "#183E49")
                ]),
                metals: seeds([
                    ("Deep Gold", "#A87A25"), ("Burnished Copper", "#955638"), ("Antique Bronze", "#735238")
                ]),
                limits: seeds([
                    ("Icy Lavender", "#D8D4EA"), ("Neon Pink", "#FF3EA5"), ("Cool Cobalt", "#2447D8"),
                    ("Optic White", "#FFFFFF"), ("Pale Blue Grey", "#B8C3CE")
                ])
            )

        case .brightWinter:
            Blueprint(
                neutrals: seeds([
                    ("Crisp Black", "#090A0D"), ("Crisp White", "#FFFFFF"), ("Cool Charcoal", "#303641"),
                    ("Ink Navy", "#101E3A"), ("Steel Grey", "#747D8C")
                ]),
                accents: seeds([
                    ("Electric Blue", "#1268E8"), ("Vivid Pink", "#F02A8B"), ("True Red", "#D71934"),
                    ("Emerald", "#008C69"), ("Royal Purple", "#6940B8"), ("Clear Lemon", "#F2E733")
                ]),
                lights: seeds([
                    ("Icy Pink", "#F4DCE9"), ("Icy Blue", "#D9EDFA"),
                    ("Icy Lavender", "#E3DDF4"), ("Icy Mint", "#D6F2EA")
                ]),
                deeps: seeds([
                    ("Cobalt Navy", "#172E68"), ("Deep Magenta", "#8F185D"),
                    ("Pine", "#075948"), ("Black Cherry", "#521834")
                ]),
                metals: seeds([
                    ("Polished Silver", "#C9CDD3"), ("Bright Platinum", "#D9DBDF"), ("Cool White Gold", "#D5D2C8")
                ]),
                limits: seeds([
                    ("Muddy Orange", "#A45C31"), ("Dusty Beige", "#AD9A83"), ("Muted Olive", "#74734D"),
                    ("Warm Camel", "#B7895B"), ("Soft Peach", "#E8B49A")
                ])
            )

        case .trueWinter:
            Blueprint(
                neutrals: seeds([
                    ("True Black", "#0B0B0E"), ("Crisp White", "#FCFCFA"), ("Charcoal", "#343944"),
                    ("Purplish Navy", "#24264C"), ("Cool Grey", "#7B8391")
                ]),
                accents: seeds([
                    ("Cool Purple", "#71469B"), ("Pine Green", "#17604E"), ("Ruby", "#AD1837"),
                    ("Sapphire", "#2454A6"), ("Cool Fuchsia", "#C12675"), ("Jewel Teal", "#007B7C")
                ]),
                lights: seeds([
                    ("Icy Rose", "#EACFDB"), ("Icy Aqua", "#CFEBEB"),
                    ("Icy Violet", "#DDD5EC"), ("Icy Sky", "#D4E6F4")
                ]),
                deeps: seeds([
                    ("Blackberry", "#3E1D3C"), ("Midnight Navy", "#141D36"),
                    ("Deep Pine", "#123C34"), ("Wine Red", "#621B31")
                ]),
                metals: seeds([
                    ("Silver", "#BFC4CB"), ("Platinum", "#D1D2D4"), ("Gunmetal", "#646B73")
                ]),
                limits: seeds([
                    ("Golden Camel", "#B78A58"), ("Rust", "#A95131"), ("Warm Olive", "#73723E"),
                    ("Peach Beige", "#D9AD91"), ("Mustard", "#BE9026")
                ])
            )

        case .lightSummer:
            Blueprint(
                neutrals: seeds([
                    ("Pearl Grey", "#C4C6C9"), ("Soft White", "#F0F0ED"), ("Cool Taupe", "#AAA1A1"),
                    ("Light Navy", "#627084"), ("Rose Beige", "#C2A9AA")
                ]),
                accents: seeds([
                    ("Cool Light Pink", "#E9B8CB"), ("Soft Aqua", "#9FD7D7"), ("Powder Blue", "#AFCDE2"),
                    ("Light Lavender", "#C9BCE0"), ("Cool Pastel Rose", "#D8A6B7"), ("Watermelon", "#D98291")
                ]),
                lights: seeds([
                    ("Ice Blue", "#D9E9F2"), ("Pink Mist", "#EDD6E0"),
                    ("Pale Lilac", "#E1D9EA"), ("Seafoam Tint", "#D3E9E4")
                ]),
                deeps: seeds([
                    ("Soft Blue Navy", "#536278"), ("Muted Raspberry", "#95556F"),
                    ("Soft Teal", "#588B8A"), ("Plum Grey", "#74647B")
                ]),
                metals: seeds([
                    ("Soft Silver", "#C1C3C6"), ("Rose Silver", "#C6B7BA"), ("Brushed Platinum", "#B9BDC3")
                ]),
                limits: seeds([
                    ("True Black", "#0B0B0E"), ("Dark Chocolate", "#38231D"), ("Neon Orange", "#FF5A1F"),
                    ("Mustard", "#C09322"), ("Deep Warm Burgundy", "#5D202B")
                ])
            )

        case .trueSummer:
            Blueprint(
                neutrals: seeds([
                    ("Cool Grey", "#999CA3"), ("Soft Navy", "#45536A"), ("Rose Taupe", "#9A888C"),
                    ("Soft White", "#E8E8E5"), ("Light Sand", "#C9BDB1")
                ]),
                accents: seeds([
                    ("Dusty Rose", "#B47787"), ("Powder Blue", "#94B5CD"), ("Slate Blue", "#657B9A"),
                    ("Lavender", "#9A88B2"), ("Soft Aqua", "#72AAA9"), ("Greyed Blue", "#74899B")
                ]),
                lights: seeds([
                    ("Cloud Blue", "#CADAE4"), ("Cool Blush", "#D9BCC7"),
                    ("Lavender Mist", "#D4CBDF"), ("Sea Glass", "#C2D9D5")
                ]),
                deeps: seeds([
                    ("Deep Slate", "#46586E"), ("Muted Berry", "#78465C"),
                    ("Blue Spruce", "#3F6A69"), ("Soft Plum", "#66516B")
                ]),
                metals: seeds([
                    ("Brushed Silver", "#AEB2B7"), ("Pewter", "#8D9299"), ("Soft White Gold", "#C8C4B8")
                ]),
                limits: seeds([
                    ("Bright Orange", "#EF6B2E"), ("Neon Yellow", "#F3F51D"), ("True Black", "#090A0D"),
                    ("Golden Brown", "#93662E"), ("Electric Fuchsia", "#E30083")
                ])
            )

        case .softSummer:
            Blueprint(
                neutrals: seeds([
                    ("Mushroom", "#958A83"), ("Soft Navy", "#465565"), ("Blue Grey", "#788792"),
                    ("Oyster", "#D3CBC4"), ("Rose Brown", "#896E70")
                ]),
                accents: seeds([
                    ("Brown Tinted Pink", "#A77C82"), ("Muted Berry", "#8F5368"), ("Soft Red", "#A85F63"),
                    ("Smoky Teal", "#527A78"), ("Soft Plum", "#765C73"), ("Dusky Rose", "#A46F7D")
                ]),
                lights: seeds([
                    ("Mauve Mist", "#CBB9C2"), ("Fog Blue", "#BAC8CF"),
                    ("Soft Sage", "#B5B9A5"), ("Blushed Taupe", "#CAB7B3")
                ]),
                deeps: seeds([
                    ("Smoky Navy", "#3E4A59"), ("Deep Rose Brown", "#674C52"),
                    ("Muted Pine", "#405F58"), ("Dusty Aubergine", "#594758")
                ]),
                metals: seeds([
                    ("Antique Silver", "#9FA1A1"), ("Soft Pewter", "#8D9092"), ("Muted Rose Gold", "#B28E84")
                ]),
                limits: seeds([
                    ("Optic White", "#FFFFFF"), ("True Black", "#090A0D"), ("Neon Coral", "#FF5D62"),
                    ("Bright Cobalt", "#2059E8"), ("Golden Mustard", "#C09123")
                ])
            )
        }
    }

    static func seeds(_ values: [(String, String)]) -> [Seed] {
        values.map(Seed.init(name:hex:))
    }

    static func records(_ seeds: [Seed], role: String, season: StyleSeasonID) -> [StyleColorSwatch] {
        seeds.map { seed in
            let family = family(for: seed.name)
            let temperature = temperature(for: seed.name, family: family, season: season)
            let value = value(for: seed.hex)
            let chroma = chroma(for: seed.name, role: role, season: season)
            var roles = [role]
            if role == "neutral", value == "light" || value == "deep" {
                roles.append(value)
            } else if role == "metal" {
                roles.append("accent")
            }

            return StyleColorSwatch(
                id: slug(seed.name),
                name: seed.name,
                hex: seed.hex.uppercased(),
                family: family,
                temperature: temperature,
                value: value,
                chroma: chroma,
                roles: roles,
                reason: reason(
                    name: seed.name,
                    role: role,
                    season: season,
                    temperature: temperature,
                    value: value,
                    chroma: chroma
                )
            )
        }
    }

    static func mergeRoles(_ colors: [StyleColorSwatch]) -> [StyleColorSwatch] {
        var ordered: [StyleColorSwatch] = []
        for color in colors {
            guard let index = ordered.firstIndex(where: { $0.id == color.id }) else {
                ordered.append(color)
                continue
            }
            let existing = ordered[index]
            let roles = existing.roles + color.roles.filter { !existing.roles.contains($0) }
            ordered[index] = StyleColorSwatch(
                id: existing.id,
                name: existing.name,
                hex: existing.hex,
                family: existing.family,
                temperature: existing.temperature,
                value: existing.value,
                chroma: existing.chroma,
                roles: roles,
                reason: existing.reason
            )
        }
        return ordered
    }

    static func family(for name: String) -> String {
        let value = name.styleNormalized ?? ""
        let rules: [(String, [String])] = [
            ("metal", ["gold", "silver", "platinum", "bronze", "copper", "pewter", "gunmetal"]),
            ("blue", ["blue", "navy", "denim", "cobalt", "sapphire", "sky"]),
            ("green", ["green", "olive", "moss", "sage", "pine", "mint", "emerald", "grass", "seafoam"]),
            ("teal", ["teal", "aqua", "petrol", "sea glass"]),
            ("purple", ["purple", "lavender", "violet", "lilac", "plum", "aubergine"]),
            ("pink", ["pink", "rose", "fuchsia", "magenta", "berry", "raspberry", "mauve"]),
            ("red", ["red", "coral", "burgundy", "wine", "ruby", "oxblood", "paprika", "tomato"]),
            ("orange", ["orange", "peach", "apricot", "terracotta", "rust", "copper"]),
            ("yellow", ["yellow", "lemon", "mustard", "butter", "primrose"]),
            ("brown", ["brown", "camel", "tan", "taupe", "chocolate", "espresso", "mushroom", "beige"]),
            ("white", ["white", "oyster", "cream", "ivory"]),
            ("black", ["black"]),
            ("grey", ["grey", "gray", "charcoal", "steel", "stone"])
        ]
        return rules.first(where: { rule in rule.1.contains(where: value.contains) })?.0 ?? "neutral"
    }

    static func temperature(for name: String, family: String, season: StyleSeasonID) -> String {
        let value = name.styleNormalized ?? ""
        if ["black", "white", "grey", "metal", "neutral"].contains(family),
           !value.contains("warm"), !value.contains("cool"), !value.contains("gold") {
            return "neutral"
        }
        if ["warm", "coral", "peach", "apricot", "camel", "tan", "rust", "terracotta", "mustard", "olive", "moss", "gold", "bronze", "copper"].contains(where: value.contains) {
            return "warm"
        }
        if ["cool", "icy", "ice", "blue", "lavender", "violet", "fuchsia", "magenta", "pine", "silver", "platinum"].contains(where: value.contains) {
            return "cool"
        }
        return season.expectedTemperature
    }

    static func value(for hex: String) -> String {
        guard let lightness = StyleColorScience.lightness(ofHex: hex) else { return "medium" }
        if lightness >= 72 { return "light" }
        if lightness < 38 { return "deep" }
        return "medium"
    }

    static func chroma(for name: String, role: String, season: StyleSeasonID) -> String {
        let value = name.styleNormalized ?? ""
        if role == "neutral" || ["dusty", "muted", "soft", "smoky", "greyed", "mist", "fog", "mushroom"].contains(where: value.contains) {
            return "muted"
        }
        if ["bright", "electric", "vivid", "clear", "neon", "sharp", "jewel", "crisp", "true red"].contains(where: value.contains) {
            return "vibrant"
        }
        return season.expectedChroma
    }

    static func reason(
        name: String,
        role: String,
        season: StyleSeasonID,
        temperature: String,
        value: String,
        chroma: String
    ) -> String {
        if role == "limit" {
            return "\(name) sits outside the \(season.rawValue) palette's \(temperature), \(chroma) balance, so keep it away from the face or use it sparingly."
        }
        if role == "metal" {
            return "\(name) supports the \(temperature) direction of \(season.rawValue) in jewellery, frames, and hardware."
        }
        return "\(name) gives \(season.rawValue) a \(value), \(chroma) \(role) that stays aligned with its \(temperature) colour direction."
    }

    static func slug(_ value: String) -> String {
        value.lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .joined(separator: "_")
    }
}

extension String {
    fileprivate var styleNormalized: String? {
        let value = lowercased()
            .replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: "-", with: " ")
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
        return value.isEmpty ? nil : value
    }
}

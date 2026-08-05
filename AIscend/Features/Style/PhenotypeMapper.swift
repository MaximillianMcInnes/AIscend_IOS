//
//  PhenotypeMapper.swift
//  AIscend
//

import Foundation

struct PhenotypeMappingDiagnostics: Equatable, Sendable {
    let sourceScanID: String
    let fieldsUsed: [String]
    let ignoredFields: [String]
    let inferredValues: [String]
}

struct PhenotypeMappingResult: Equatable, Sendable {
    let phenotype: UserPhenotype
    let diagnostics: PhenotypeMappingDiagnostics
}

enum PhenotypeMapper {
    static func derive(from scan: PersistedScanRecord) -> UserPhenotype {
        map(from: scan).phenotype
    }

    static func map(from scan: PersistedScanRecord) -> PhenotypeMappingResult {
        let raw = scan.payload.raw
        let jsonData = value(in: raw, aliases: ["json_data", "jsonData"])?.objectValue
            ?? raw
        let colouring = value(in: jsonData, aliases: ["colouring", "coloring", "colouringAttributes", "coloringAttributes"])?.objectValue
            ?? [:]
        let style = value(in: jsonData, aliases: ["style", "Style", "styleAttributes"])?.objectValue
            ?? [:]
        let faceAttributes = value(in: jsonData, aliases: ["FaceAttributes", "faceAttributes", "face_attributes"])?.objectValue
            ?? [:]
        let face = value(in: scan.payload.frontProfile, aliases: ["face"])?.objectValue ?? [:]
        let eyes = value(in: scan.payload.frontProfile, aliases: ["eyes"])?.objectValue ?? [:]
        let lips = value(in: scan.payload.frontProfile, aliases: ["lips"])?.objectValue ?? [:]
        let jaw = value(in: scan.payload.frontProfile, aliases: ["jaw_area", "jawArea"])?.objectValue ?? [:]
        let phenotype = value(in: scan.payload.frontProfile, aliases: ["Phenotype", "phenotype"])?.objectValue
            ?? [:]
        let sideFace = value(in: scan.payload.sideProfile, aliases: ["face"])?.objectValue ?? [:]
        let scanID = scan.meta.scanId?.trimmedStyleValue ?? stableLocalScanID(for: scan)
        let samples = rgbSamples(in: colouring)

        let result = UserPhenotype(
            id: "phenotype-\(scanID)",
            scanId: scanID,
            createdAt: scan.savedAt ?? .now,
            faceShape: firstString(in: [style, faceAttributes, face], keys: ["face_shape", "faceShape"]),
            skinTone: firstString(in: [style, colouring], keys: ["skin_tone", "skinTone"]),
            undertone: firstString(in: [style, colouring], keys: ["undertone", "skin_undertone", "skinUndertone"]),
            contrastLevel: firstString(in: [style, colouring], keys: ["contrast", "contrast_level", "contrastLevel"]),
            saturationLevel: firstString(
                in: [style, colouring],
                keys: ["skin_saturation", "skinSaturation", "saturation", "chroma"]
            ),
            seasonalPalette: firstString(
                in: [colouring, style],
                keys: [
                    "seasonal_colour",
                    "seasonal_color",
                    "seasonalColour",
                    "season",
                    "seasonal_palette",
                    "seasonalPalette"
                ]
            ),
            eyeColor: firstString(in: [colouring], keys: ["eye_colour", "eye_color", "eyeColor"])
                ?? firstString(in: [eyes], keys: ["color", "colour", "eye_colour", "eye_color"])
                ?? firstString(in: [phenotype], keys: ["eyes"]),
            hairColor: firstString(
                in: [colouring],
                keys: ["hair_colour", "hair_color", "hairColour", "hairColor", "Hair colour"]
            )
                ?? firstString(in: [phenotype], keys: ["hair"]),
            eyebrowColor: firstString(
                in: [eyes],
                keys: ["eyebrows_colour", "eyebrow_colour", "eyebrows_color", "eyebrow_color"]
            ),
            facialHairColor: nil,
            apparentAge: nil,
            jawDefinition: joined([
                firstString(in: [jaw], keys: ["visibility"]),
                firstString(in: [sideFace], keys: ["jaw_visibility"])
            ]),
            cheekboneProminence: firstString(
                in: [faceAttributes, face],
                keys: ["cheekbones", "cheekbone_prominence"]
            ),
            facialProportions: joined([
                firstString(in: [face], keys: ["facial_thirds"]),
                firstString(in: [face], keys: ["width_height"])
            ]),
            lipColor: firstString(in: [lips], keys: ["colour", "color", "lip_colour", "lip_color"]),
            rgbSamples: samples
        )

        let fieldsUsed = canonicalFieldsUsed(by: result)
        let recognizedColouringKeys = Set([
            "skintone", "undertone", "skinundertone", "contrast", "contrastlevel",
            "skinsaturation", "saturation", "chroma", "seasonalcolour", "seasonalcolor",
            "season", "seasonalpalette", "eyecolour", "eyecolor", "haircolour",
            "haircolor", "samples", "skinrgb", "hairrgb", "eyergb", "eyesrgb",
            "browrgb", "eyebrowrgb", "eyebrowsrgb", "liprgb", "lipsrgb"
        ])
        let ignoredFields = colouring.keys
            .filter { !recognizedColouringKeys.contains(normalizedKey($0)) }
            .map { "colouring.\($0)" }
            .sorted()
        var inferredValues: [String] = []
        if scan.meta.scanId?.trimmedStyleValue == nil {
            inferredValues.append("scan_id=\(scanID) (stable local identifier)")
        }
        if scan.savedAt == nil {
            inferredValues.append("scan_date=current device time")
        }

        return PhenotypeMappingResult(
            phenotype: result,
            diagnostics: PhenotypeMappingDiagnostics(
                sourceScanID: scanID,
                fieldsUsed: fieldsUsed,
                ignoredFields: ignoredFields,
                inferredValues: inferredValues
            )
        )
    }

    static func stableLocalScanID(for scan: PersistedScanRecord) -> String {
        var hash: UInt64 = 14_695_981_039_346_656_037
        for byte in scan.archiveFingerprint.utf8 {
            hash ^= UInt64(byte)
            hash &*= 1_099_511_628_211
        }
        return "local-\(String(hash, radix: 16))"
    }

    private static func firstString(
        in objects: [[String: ScanJSONValue]],
        keys: [String]
    ) -> String? {
        for object in objects {
            for key in keys {
                if let value = value(in: object, aliases: [key])?.stringValue?.trimmedStyleValue {
                    return value
                }
            }
        }
        return nil
    }

    private static func joined(_ values: [String?]) -> String? {
        let result = values
            .compactMap { $0?.trimmedStyleValue }
            .reduce(into: [String]()) { output, value in
                if !output.contains(where: { $0.caseInsensitiveCompare(value) == .orderedSame }) {
                    output.append(value)
                }
            }
            .joined(separator: " · ")
        return result.isEmpty ? nil : result
    }

    private static func rgbSamples(in colouring: [String: ScanJSONValue]) -> [String: [Double]]? {
        let nested = colouring["samples"]?.objectValue
            ?? colouring["Samples"]?.objectValue
            ?? [:]
        let sources = [nested, colouring]
        let aliases: [(canonical: String, keys: [String])] = [
            ("skin_rgb", ["skin_rgb", "skinRgb", "skinRGB"]),
            ("hair_rgb", ["hair_rgb", "hairRgb", "hairRGB"]),
            ("eye_rgb", ["eye_rgb", "eyes_rgb", "eyeRgb", "eyeRGB"]),
            ("brow_rgb", ["brow_rgb", "eyebrow_rgb", "eyebrows_rgb", "browRgb", "browRGB"]),
            ("lip_rgb", ["lip_rgb", "lips_rgb", "lipRgb", "lipRGB"])
        ]

        var result: [String: [Double]] = [:]
        for alias in aliases {
            for source in sources {
                guard let rawValue = value(in: source, aliases: alias.keys) else { continue }
                result[alias.canonical] = rawValue.arrayValue?.compactMap(\.numberValue) ?? []
                break
            }
        }
        return result.isEmpty ? nil : result
    }

    private static func value(
        in object: [String: ScanJSONValue],
        aliases: [String]
    ) -> ScanJSONValue? {
        let normalizedAliases = Set(aliases.map(normalizedKey))
        return object.first { normalizedAliases.contains(normalizedKey($0.key)) }?.value
    }

    private static func normalizedKey(_ value: String) -> String {
        value.lowercased().filter(\.isLetter)
    }

    private static func canonicalFieldsUsed(by phenotype: UserPhenotype) -> [String] {
        let fields: [(String, String?)] = [
            ("face_shape", phenotype.faceShape),
            ("skin_tone", phenotype.skinTone),
            ("undertone", phenotype.undertone),
            ("contrast", phenotype.contrastLevel),
            ("saturation", phenotype.saturationLevel),
            ("seasonal_colour", phenotype.seasonalPalette),
            ("eye_colour", phenotype.eyeColor),
            ("hair_colour", phenotype.hairColor),
            ("eyebrow_colour", phenotype.eyebrowColor),
            ("jaw_definition", phenotype.jawDefinition),
            ("cheekbone_prominence", phenotype.cheekboneProminence),
            ("facial_proportions", phenotype.facialProportions),
            ("lip_colour", phenotype.lipColor)
        ]
        var result = fields.compactMap { name, value in
            value?.trimmedStyleValue == nil ? nil : name
        }
        result.append(contentsOf: phenotype.rgbSamples?.keys.sorted() ?? [])
        return result
    }
}

extension String {
    fileprivate var trimmedStyleValue: String? {
        let value = trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }
}

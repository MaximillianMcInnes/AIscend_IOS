//
//  PhenotypeMapper.swift
//  AIscend
//

import Foundation

enum PhenotypeMapper {
    static func derive(from scan: PersistedScanRecord) -> UserPhenotype {
        let raw = scan.payload.raw
        let jsonData = raw["json_data"]?.objectValue ?? raw
        let colouring = jsonData["colouring"]?.objectValue ?? [:]
        let style = jsonData["style"]?.objectValue ?? [:]
        let faceAttributes = jsonData["FaceAttributes"]?.objectValue ?? [:]
        let face = scan.payload.frontProfile["face"]?.objectValue ?? [:]
        let eyes = scan.payload.frontProfile["eyes"]?.objectValue ?? [:]
        let jaw = scan.payload.frontProfile["jaw_area"]?.objectValue ?? [:]
        let phenotype = scan.payload.frontProfile["Phenotype"]?.objectValue ?? [:]
        let sideFace = scan.payload.sideProfile["face"]?.objectValue ?? [:]
        let scanID = scan.meta.scanId?.trimmedStyleValue ?? stableLocalScanID(for: scan)

        return UserPhenotype(
            id: "phenotype-\(scanID)",
            scanId: scanID,
            createdAt: scan.savedAt ?? .now,
            faceShape: firstString(in: [style, faceAttributes, face], keys: ["face_shape", "faceShape"]),
            skinTone: firstString(in: [style, colouring], keys: ["skin_tone"]),
            undertone: firstString(in: [style, colouring], keys: ["undertone"]),
            contrastLevel: firstString(in: [style, colouring], keys: ["contrast"]),
            saturationLevel: firstString(in: [style, colouring], keys: ["saturation"]),
            seasonalPalette: firstString(in: [colouring], keys: ["season", "seasonal_palette"]),
            eyeColor: firstString(in: [colouring], keys: ["eye_colour"])
                ?? firstString(in: [eyes], keys: ["color", "colour"])
                ?? firstString(in: [phenotype], keys: ["eyes"]),
            hairColor: firstString(in: [colouring], keys: ["hair_colour"])
                ?? firstString(in: [phenotype], keys: ["hair"]),
            eyebrowColor: firstString(in: [eyes], keys: ["eyebrows_colour"]),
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
            ])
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
                if let value = object[key]?.stringValue?.trimmedStyleValue {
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
}

extension String {
    fileprivate var trimmedStyleValue: String? {
        let value = trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }
}

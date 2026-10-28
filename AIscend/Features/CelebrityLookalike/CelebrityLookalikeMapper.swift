//
//  CelebrityLookalikeMapper.swift
//  AIscend
//
//  Created by Codex on 7/3/26.
//

import Foundation

struct CelebrityLookalikeSnapshot: Hashable, Sendable {
    var scanTitle: String
    var scanDetail: String
    var sourceLabel: String
    var isPlaceholder: Bool
    var matches: [CelebrityLookalikeMatch]

    var topMatch: CelebrityLookalikeMatch {
        matches.first ?? CelebrityLookalikeMatch.placeholderMatches[0]
    }

    static let placeholder = CelebrityLookalikeSnapshot(
        scanTitle: "Reference scan ready",
        scanDetail: "Upload or select a face scan to replace this style-inspiration preview with your saved analysis.",
        sourceLabel: "Demo reference",
        isPlaceholder: true,
        matches: CelebrityMatch.placeholderMatches
    )
}

enum CelebrityLookalikeMapper {
    static func snapshot(
        from record: PersistedScanRecord?,
        searchProvider: any CelebrityLookalikeSearchProviding = LocalCelebrityLookalikeProvider()
    ) -> CelebrityLookalikeSnapshot {
        guard let record else {
            return .placeholder
        }

        return snapshot(from: record, searchProvider: searchProvider)
    }

    static func snapshot(
        from record: PersistedScanRecord,
        searchProvider: any CelebrityLookalikeSearchProviding = LocalCelebrityLookalikeProvider()
    ) -> CelebrityLookalikeSnapshot {
        let parsedMatches = matchObjects(from: record.payload)
            .enumerated()
            .map { index, object in
                match(from: object, rank: index + 1)
            }
            .filter { $0.celebrityName != "Style reference" }
        let analysis = facialAnalysis(from: record.payload)
        let localMatches = searchProvider.rankedMatches(for: analysis, limit: 5)

        let matches = Array((parsedMatches.isEmpty ? localMatches : parsedMatches).prefix(5))

        return CelebrityLookalikeSnapshot(
            scanTitle: record.savedAt.map { "Saved scan from \(shortDate.string(from: $0))" } ?? "Saved face scan",
            scanDetail: parsedMatches.isEmpty
                ? "No backend lookalike payload was found yet, so AIscend ranked local style-reference mock data from the saved facial analysis."
                : "AIscend mapped saved lookalike JSON into ranked celebrity-reference matches.",
            sourceLabel: parsedMatches.isEmpty ? "Local mock ranking" : "Saved scan matches",
            isPlaceholder: parsedMatches.isEmpty,
            matches: matches
        )
    }

    static func formattedScore(_ score: Double?) -> Int {
        CelebrityLookalikeScoring.formattedScore(score)
    }

    static func similarityLabel(for score: Int) -> String {
        CelebrityLookalikeScoring.similarityLabel(for: score)
    }

    static func styleRecommendation(for match: CelebrityLookalikeMatch) -> String {
        CelebrityLookalikeScoring.styleRecommendation(for: match)
    }

    private static func match(from object: [String: ScanJSONValue], rank: Int) -> CelebrityLookalikeMatch {
        CelebrityLookalikeMatch(
            rank: rank,
            celebrityName: string(
                in: object,
                for: ["celebrityName", "celebrity_name", "name", "celebrity", "displayName", "display_name"]
            ) ?? "Style reference",
            similarity: formattedScore(
                number(
                    in: object,
                    for: ["similarity", "similarityPercentage", "similarity_percentage", "matchScore", "match_score", "score"]
                )
            ),
            sharedTraits: strings(
                in: object,
                for: ["sharedTraits", "shared_traits", "traits", "commonTraits", "common_traits"]
            ),
            faceShapeSimilarity: string(
                in: object,
                for: ["faceShapeSimilarity", "face_shape_similarity", "faceShape", "face_shape"]
            ) ?? "",
            colouringSimilarity: string(
                in: object,
                for: ["colouringSimilarity", "coloringSimilarity", "colouring_similarity", "coloring_similarity", "paletteSimilarity", "palette_similarity"]
            ) ?? "",
            styleNotes: string(
                in: object,
                for: ["styleNotes", "style_notes", "aestheticNotes", "aesthetic_notes", "notes", "recommendation"]
            ) ?? "",
            source: .backend
        )
    }

    private static func facialAnalysis(from payload: ScanPayload) -> CelebrityFacialAnalysis {
        let frontProfile = payload.frontProfile
        let raw = payload.raw
        let jsonData = raw["json_data"]?.objectValue
            ?? raw["jsonData"]?.objectValue
            ?? raw
        let face = frontProfile["face"]?.objectValue ?? [:]
        let jawArea = frontProfile["jaw_area"]?.objectValue
            ?? frontProfile["jawArea"]?.objectValue
            ?? [:]
        let eyes = frontProfile["eyes"]?.objectValue ?? [:]
        let phenotype = frontProfile["Phenotype"]?.objectValue
            ?? frontProfile["phenotype"]?.objectValue
            ?? [:]
        let lookalike = jsonData["lookalike"]?.objectValue
            ?? jsonData["celebrityLookalike"]?.objectValue
            ?? jsonData["celebrity_lookalike"]?.objectValue
            ?? [:]

        return CelebrityFacialAnalysis(
            faceShape: firstString(in: [lookalike, face, raw], for: ["face_shape", "faceShape", "shape"]),
            jaw: joinedSignals([
                firstString(in: [lookalike, jawArea, face, payload.sideProfile["face"]?.objectValue ?? [:]], for: ["jaw", "jawline", "jaw_width", "jawWidth", "visibility", "jaw_visibility"]),
                firstString(in: [jawArea], for: ["chin", "chin_width", "chinWidth"])
            ]),
            cheekbones: firstString(in: [lookalike, face], for: ["cheekbones", "cheekbone_prominence", "cheekboneProminence"]),
            eyeArea: joinedSignals([
                firstString(in: [lookalike, eyes], for: ["eye_area", "eyeArea", "type", "eye_shape", "eyeShape"]),
                firstString(in: [eyes], for: ["eyebrow_type", "eyebrowType", "eyebrow_setness", "eyebrowSetness"])
            ]),
            colouring: joinedSignals([
                firstString(in: [lookalike, phenotype, eyes], for: ["colouring", "coloring", "hair", "hair_colour", "hairColor"]),
                firstString(in: [phenotype, eyes], for: ["eyes", "colour", "color"])
            ]),
            contrast: firstString(in: [lookalike, raw], for: ["contrast", "facial_contrast", "facialContrast", "palette_contrast", "paletteContrast"]),
            aestheticTags: firstStrings(in: [lookalike, raw, face, eyes], for: ["aesthetic_tags", "aestheticTags", "tags", "style_tags", "styleTags", "features", "Skin_features", "skin_features"])
        )
    }

    private static func matchObjects(from payload: ScanPayload) -> [[String: ScanJSONValue]] {
        let raw = payload.raw
        let jsonData = raw["json_data"]?.objectValue
            ?? raw["jsonData"]?.objectValue
            ?? raw

        let containers = [
            jsonData,
            jsonData["lookalike"]?.objectValue,
            jsonData["lookalikes"]?.objectValue,
            jsonData["celebrityLookalike"]?.objectValue,
            jsonData["celebrity_lookalike"]?.objectValue,
            raw["lookalike"]?.objectValue,
            raw["celebrityLookalike"]?.objectValue,
            payload.frontProfile
        ]

        for container in containers {
            guard let container else {
                continue
            }

            for key in matchArrayKeys {
                if let objects = container[key]?.arrayValue?.compactMap(\.objectValue), !objects.isEmpty {
                    return objects
                }
            }
        }

        return []
    }

    private static var matchArrayKeys: [String] {
        [
            "celebrity_matches",
            "celebrityMatches",
            "CelebrityMatches",
            "lookalike_matches",
            "lookalikeMatches",
            "LookalikeMatches",
            "matches",
            "topMatches",
            "top_matches"
        ]
    }

    private static func string(in object: [String: ScanJSONValue], for keys: [String]) -> String? {
        for key in keys {
            if let value = object[key]?.stringValue {
                return value
            }
        }

        return nil
    }

    private static func number(in object: [String: ScanJSONValue], for keys: [String]) -> Double? {
        for key in keys {
            if let value = object[key]?.numberValue {
                return value
            }
        }

        return nil
    }

    private static func strings(in object: [String: ScanJSONValue], for keys: [String]) -> [String] {
        for key in keys {
            guard let value = object[key] else {
                continue
            }

            if let array = value.arrayValue {
                let strings = array.compactMap(\.stringValue)
                if !strings.isEmpty {
                    return strings
                }
            }

            if let string = value.stringValue {
                return string
                    .split(separator: ",")
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
            }
        }

        return []
    }

    private static func firstString(
        in objects: [[String: ScanJSONValue]],
        for keys: [String]
    ) -> String? {
        for object in objects {
            if let value = string(in: object, for: keys) {
                return value
            }
        }

        return nil
    }

    private static func firstStrings(
        in objects: [[String: ScanJSONValue]],
        for keys: [String]
    ) -> [String] {
        for object in objects {
            let values = strings(in: object, for: keys)
            if !values.isEmpty {
                return values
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

    private static let shortDate: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter
    }()
}

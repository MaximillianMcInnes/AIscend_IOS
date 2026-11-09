//
//  ScanResultsModels.swift
//  AIscend
//
//  Created by Codex on 4/8/26.
//

import Foundation

enum ScanJSONValue: Codable, Hashable, Sendable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case object([String: ScanJSONValue])
    case array([ScanJSONValue])
    case null

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()

        if container.decodeNil() {
            self = .null
        } else if let boolValue = try? container.decode(Bool.self) {
            self = .bool(boolValue)
        } else if let numberValue = try? container.decode(Double.self) {
            self = .number(numberValue)
        } else if let stringValue = try? container.decode(String.self) {
            self = .string(stringValue)
        } else if let objectValue = try? container.decode([String: ScanJSONValue].self) {
            self = .object(objectValue)
        } else if let arrayValue = try? container.decode([ScanJSONValue].self) {
            self = .array(arrayValue)
        } else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Unsupported scan JSON value."
            )
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()

        switch self {
        case .string(let value):
            try container.encode(value)
        case .number(let value):
            try container.encode(value)
        case .bool(let value):
            try container.encode(value)
        case .object(let value):
            try container.encode(value)
        case .array(let value):
            try container.encode(value)
        case .null:
            try container.encodeNil()
        }
    }

    var stringValue: String? {
        switch self {
        case .string(let value):
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        case .number(let value):
            return Self.formatted(number: value)
        case .bool(let value):
            return value ? "Yes" : "No"
        default:
            return nil
        }
    }

    var numberValue: Double? {
        switch self {
        case .number(let value):
            value
        case .string(let value):
            Double(value)
        default:
            nil
        }
    }

    var objectValue: [String: ScanJSONValue]? {
        if case .object(let value) = self {
            return value
        }

        return nil
    }

    var arrayValue: [ScanJSONValue]? {
        if case .array(let value) = self {
            return value
        }

        return nil
    }

    var displayString: String? {
        switch self {
        case .string, .number, .bool:
            return stringValue
        case .object(let value):
            return value["value"]?.displayString
            ?? value["label"]?.displayString
            ?? value["rating"]?.displayString
            ?? value["score"]?.displayString
            ?? value["status"]?.displayString
        case .array(let value):
            let labels = value.compactMap(\.displayString)
            guard !labels.isEmpty else {
                return nil
            }

            let previewLabels = Array(labels.prefix(3))
            return previewLabels.joined(separator: " | ")
        case .null:
            return nil
        }
    }

    static func formatted(number: Double) -> String {
        if number.rounded() == number {
            return "\(Int(number))"
        }

        return String(format: "%.1f", number)
    }
}

struct ScanScores: Codable, Hashable, Sendable {
    var overall: Double?
    var potential: Double?
    var eyes: Double?
    var skin: Double?
    var jaw: Double?
    var side: Double?

    init(
        overall: Double? = nil,
        potential: Double? = nil,
        eyes: Double? = nil,
        skin: Double? = nil,
        jaw: Double? = nil,
        side: Double? = nil
    ) {
        self.overall = overall
        self.potential = potential
        self.eyes = eyes
        self.skin = skin
        self.jaw = jaw
        self.side = side
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: DynamicCodingKey.self)
        let values = container.allKeys.reduce(into: [String: ScanJSONValue]()) { partialResult, key in
            partialResult[key.stringValue] = (try? container.decode(ScanJSONValue.self, forKey: key)) ?? .null
        }

        self.init(object: values)
    }

    init(object: [String: ScanJSONValue]) {
        overall = Self.number(for: ["overall", "Overall"], in: object)
        potential = Self.number(for: ["potential", "Potential"], in: object)
        eyes = Self.number(for: ["eyes", "Eyes"], in: object)
        skin = Self.number(for: ["skin", "Skin", "skin_score", "skinScore"], in: object)
        jaw = Self.number(for: ["jaw", "Jaw"], in: object)
        side = Self.number(for: ["side", "Side", "side_profile", "sideProfile", "side_profile_score", "sideProfileScore"], in: object)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(overall, forKey: .overall)
        try container.encodeIfPresent(potential, forKey: .potential)
        try container.encodeIfPresent(eyes, forKey: .eyes)
        try container.encodeIfPresent(skin, forKey: .skin)
        try container.encodeIfPresent(jaw, forKey: .jaw)
        try container.encodeIfPresent(side, forKey: .side)
    }

    private enum CodingKeys: String, CodingKey {
        case overall
        case potential
        case eyes
        case skin = "Skin"
        case jaw
        case side = "Side"
    }

    /// Model scores arrive unclamped from the backend; keep them on the 0–100 scale.
    private static func number(for keys: [String], in object: [String: ScanJSONValue]) -> Double? {
        for key in keys {
            if let value = object[key]?.numberValue, value.isFinite {
                return min(max(value, 0), 100)
            }
        }

        return nil
    }
}

struct ScanResultMeta: Codable, Hashable, Sendable {
    var frontUrl: String?
    var sideUrl: String?
    var email: String?
    var type: String?
    var scanId: String?
    var source: String?

    init(
        frontUrl: String? = nil,
        sideUrl: String? = nil,
        email: String? = nil,
        type: String? = nil,
        scanId: String? = nil,
        source: String? = nil
    ) {
        self.frontUrl = frontUrl
        self.sideUrl = sideUrl
        self.email = email
        self.type = type
        self.scanId = scanId
        self.source = source
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: DynamicCodingKey.self)
        let values = container.allKeys.reduce(into: [String: ScanJSONValue]()) { partialResult, key in
            partialResult[key.stringValue] = (try? container.decode(ScanJSONValue.self, forKey: key)) ?? .null
        }

        frontUrl = Self.string(for: ["frontUrl", "frontURL", "front_url", "frontImageUrl"], in: values)
        sideUrl = Self.string(for: ["sideUrl", "sideURL", "side_url", "sideImageUrl"], in: values)
        email = Self.string(for: ["email", "Email"], in: values)
        type = Self.string(for: ["type", "scanType", "Scantype", "access", "subscription"], in: values)
        scanId = Self.string(for: ["scanId", "scanID", "scan_id", "id"], in: values)
        source = Self.string(for: ["source", "origin"], in: values)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(frontUrl, forKey: .frontUrl)
        try container.encodeIfPresent(sideUrl, forKey: .sideUrl)
        try container.encodeIfPresent(email, forKey: .email)
        try container.encodeIfPresent(type, forKey: .type)
        try container.encodeIfPresent(scanId, forKey: .scanId)
        try container.encodeIfPresent(source, forKey: .source)
    }

    var accessLevel: ScanResultsAccess {
        explicitAccessLevel ?? .free
    }

    var explicitAccessLevel: ScanResultsAccess? {
        let normalized = type?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""

        guard !normalized.isEmpty else {
            return nil
        }

        if normalized.contains("premium") || normalized.contains("paid") || normalized.contains("pro") {
            return .premium
        }

        if normalized.contains("free") || normalized.contains("basic") || normalized.contains("preview") {
            return .free
        }

        return nil
    }

    private enum CodingKeys: String, CodingKey {
        case frontUrl
        case sideUrl
        case email
        case type
        case scanId
        case source
    }

    private static func string(for keys: [String], in object: [String: ScanJSONValue]) -> String? {
        for key in keys {
            if let value = object[key]?.stringValue {
                return value
            }
        }

        return nil
    }
}

struct ScanPayload: Codable, Hashable, Sendable {
    var scores: ScanScores
    var frontProfile: [String: ScanJSONValue]
    var sideProfile: [String: ScanJSONValue]
    var raw: [String: ScanJSONValue]
    var rootRaw: [String: ScanJSONValue]
    var result: ScanResult

    init(
        scores: ScanScores = ScanScores(),
        frontProfile: [String: ScanJSONValue] = [:],
        sideProfile: [String: ScanJSONValue] = [:],
        raw: [String: ScanJSONValue] = [:],
        rootRaw: [String: ScanJSONValue] = [:]
    ) {
        var canonicalData = raw
        if canonicalData["Scores"] == nil && canonicalData["scores"] == nil {
            canonicalData["Scores"] = .object(scores.asObject)
        }
        if canonicalData["front_profile"] == nil && !frontProfile.isEmpty {
            canonicalData["front_profile"] = .object(frontProfile)
        }
        if canonicalData["side_profile"] == nil && !sideProfile.isEmpty {
            canonicalData["side_profile"] = .object(sideProfile)
        }

        let sourceRoot = rootRaw.isEmpty ? canonicalData : rootRaw
        let normalized = ScanResult(rawObject: sourceRoot)
        self.result = normalized
        self.scores = ScanScores(
            overall: normalized.scores.regularOverall ?? scores.overall,
            potential: normalized.scores.potential ?? scores.potential,
            eyes: normalized.scores.eyes ?? scores.eyes,
            skin: normalized.scores.skin ?? scores.skin,
            jaw: normalized.scores.jaw ?? scores.jaw,
            side: normalized.scores.sideProfile ?? scores.side
        )
        self.frontProfile = normalized.rawData["front_profile"]?.objectValue
            ?? normalized.rawData["frontProfile"]?.objectValue
            ?? frontProfile
        self.sideProfile = normalized.rawData["side_profile"]?.objectValue
            ?? normalized.rawData["sideProfile"]?.objectValue
            ?? sideProfile
        self.raw = normalized.rawData
        self.rootRaw = sourceRoot
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: DynamicCodingKey.self)
        let rawValues = container.allKeys.reduce(into: [String: ScanJSONValue]()) { partialResult, key in
            partialResult[key.stringValue] = (try? container.decode(ScanJSONValue.self, forKey: key)) ?? .null
        }

        let normalized = ScanResult(rawObject: rawValues)
        let payloadValues = normalized.rawData
        let scoreObject = payloadValues["Scores"]?.objectValue
            ?? payloadValues["scores"]?.objectValue
            ?? [:]

        var frontProfile = payloadValues["front_profile"]?.objectValue
            ?? payloadValues["frontProfile"]?.objectValue
            ?? [:]
        let sideProfile = Self.bestObject(
            from: [
                payloadValues["side_profile"]?.objectValue,
                payloadValues["sideProfile"]?.objectValue
            ]
        )

        Self.mergeSkinSignals(from: payloadValues, into: &frontProfile)

        scores = ScanScores(object: scoreObject)
        self.frontProfile = frontProfile
        self.sideProfile = sideProfile
        raw = payloadValues
        rootRaw = rawValues
        result = normalized
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: DynamicCodingKey.self)
        var encoded = rootRaw.isEmpty ? raw : rootRaw
        if encoded.isEmpty {
            encoded["Scores"] = .object(scores.asObject)
            encoded["front_profile"] = .object(frontProfile)
            encoded["side_profile"] = .object(sideProfile)
        }

        for (key, value) in encoded {
            try container.encode(value, forKey: .required(key))
        }
    }

    private static func bestObject(from candidates: [[String: ScanJSONValue]?]) -> [String: ScanJSONValue] {
        candidates
            .compactMap { $0 }
            .first(where: { !$0.isEmpty }) ?? [:]
    }

    private static func mergeSkinSignals(
        from rawValues: [String: ScanJSONValue],
        into frontProfile: inout [String: ScanJSONValue]
    ) {
        var skinProfile = frontProfile["skin"]?.objectValue ?? [:]

        for key in ["Acne_level", "acne_level", "acneLevel"] {
            if let value = rawValues[key] {
                skinProfile["acne_level"] = value
                break
            }
        }

        for key in ["Skin_features", "skin_features", "skinFeatures"] {
            if let value = rawValues[key] {
                skinProfile["features"] = value
                break
            }
        }

        guard !skinProfile.isEmpty else {
            return
        }

        frontProfile["skin"] = .object(skinProfile)
    }
}

struct PersistedScanRecord: Codable, Hashable, Sendable {
    var payload: ScanPayload
    var meta: ScanResultMeta
    var savedAt: Date?

    var accessLevel: ScanResultsAccess {
        if let explicitAccessLevel = meta.explicitAccessLevel {
            return explicitAccessLevel
        }

        if payload.result.scores.jaw != nil || payload.result.scores.sideProfile != nil {
            return .premium
        }

        return .free
    }

    var pageSequence: [ScanResultsPageID] {
        switch accessLevel {
        case .free:
            [.overview, .placement, .facialScoring, .harmony, .eyes, .lips, .jaw, .sideProfile, .colourAnalysis, .premiumPush, .done]
        case .premium:
            [.overview, .placement, .facialScoring, .harmony, .eyes, .lips, .jaw, .sideProfile, .colourAnalysis, .done]
        }
    }

    var overallScoreValue: Double? {
        payload.result.scores.overall
        ?? (payload.result.landmarkAnalysis.overall.valid
            ? payload.result.landmarkAnalysis.overall.score
            : nil)
        ?? payload.rawNumberValue(for: ["overallScore", "overall_score", "overall"])
    }

    var overallScore: Double {
        overallScoreValue ?? 0
    }

    var potentialScoreValue: Double? {
        payload.result.scores.potential
        ?? payload.rawNumberValue(for: ["potentialScore", "potential_score", "potential"])
    }

    var potentialScore: Double {
        potentialScoreValue ?? 0
    }

    var tierTitle: String {
        switch overallScore {
        case ..<62:
            "Foundation"
        case ..<70:
            "Ascent"
        case ..<80:
            "Prime"
        default:
            "Sovereign"
        }
    }

    var headline: String {
        switch overallScore {
        case ..<62:
            "The base structure is in place. AIscend sees clear room for visible movement."
        case ..<70:
            "Presentation is already reading stronger. The next gains come from cleaner precision."
        case ..<80:
            "This is a strong read with real upside. Small refinements now compound faster."
        default:
            "Strong baseline. The useful next step is the feature breakdown and the routine it creates."
        }
    }

    var placementNarrative: String {
        // No population data exists, so never word this as a ranking against other people.
        "Your overall read sits in the \(tierTitle) tier. Tiers are bands of your own score, not a ranking against other people."
    }

    var isDisplayable: Bool {
        overallScoreValue != nil
        || potentialScoreValue != nil
        || !payload.result.landmarkAnalysis.categories.isEmpty
        || !payload.result.frontProfile.allMetrics.isEmpty
        || !payload.result.sideProfile.allMetrics.isEmpty
        || !payload.result.ratioRankings.isEmpty
        || containsSkinAnalysis
    }

    var isFreshScanCandidate: Bool {
        meta.source?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "scan-flow"
    }

    var saveFingerprint: String {
        [
            meta.frontUrl ?? "",
            meta.sideUrl ?? "",
            meta.email ?? "",
            meta.type ?? "",
            overallScoreValue.map { String(format: "%.1f", $0) } ?? ""
        ].joined(separator: "|")
    }

    var archiveFingerprint: String {
        [
            meta.frontUrl?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
            meta.sideUrl?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
            meta.email?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? "",
            meta.type?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? "",
            overallScoreValue.map { String(format: "%.1f", $0) } ?? ""
        ].joined(separator: "|")
    }

    static let previewFree = PersistedScanRecord(
        payload: ScanPayload(
            scores: ScanScores(overall: 71, potential: 83, eyes: 74, skin: 68, jaw: 79, side: 76),
            frontProfile: [
                "facial_harmony": .object([
                    "score": .number(72),
                    "description": .string("Overall balance is clean, with the lower third already reading more structured than average.")
                ]),
                "eye_spacing": .object([
                    "value": .string("Balanced"),
                    "description": .string("Spacing reads calm and proportionate, which helps the face feel more composed.")
                ]),
                "brow_frame": .object([
                    "value": .string("Strong"),
                    "description": .string("The brow line frames the eyes well and supports a sharper first read.")
                ]),
                "upper_lip_definition": .object([
                    "value": .string("Developing"),
                    "description": .string("Definition is present but still benefits from hydration and cleaner edge contrast.")
                ]),
                "lip_balance": .object([
                    "value": .string("Balanced"),
                    "description": .string("The mouth area reads proportionate, which keeps the center face calm.")
                ]),
                "canthal_tilt": .object([
                    "value": .string("Locked"),
                    "description": .string("Unlock premium to see the full eye-area read and improvement guidance.")
                ]),
                "orbital_support": .object([
                    "value": .string("Locked"),
                    "description": .string("Premium reveals deeper structure commentary and more detailed coaching.")
                ])
            ],
            sideProfile: [
                "profile_projection": .object([
                    "value": .string("Balanced"),
                    "description": .string("Profile projection is solid, with premium detail available for the full side read.")
                ])
            ]
        ),
        meta: ScanResultMeta(
            frontUrl: "https://images.unsplash.com/photo-1500648767791-00dcc994a43e",
            sideUrl: "https://images.unsplash.com/photo-1506794778202-cad84cf45f1d",
            email: "max@aiscend.app",
            type: "free",
            scanId: nil,
            source: "scan-flow"
        ),
        savedAt: .now
    )

    static let previewPremium = PersistedScanRecord(
        payload: ScanPayload(
            scores: ScanScores(overall: 78, potential: 89, eyes: 80, skin: 74, jaw: 82, side: 81),
            frontProfile: [
                "facial_harmony": .object([
                    "score": .number(79),
                    "description": .string("Feature balance is notably coherent. The scan reads structured and controlled.")
                ]),
                "symmetry_read": .object([
                    "value": .string("Strong"),
                    "description": .string("Symmetry is contributing to a cleaner global read and better first-impression stability.")
                ]),
                "eye_spacing": .object([
                    "value": .string("Strong"),
                    "description": .string("Spacing is working for you and helps the eyes read alert without strain.")
                ]),
                "brow_frame": .object([
                    "value": .string("Strong"),
                    "description": .string("Brows currently amplify eye presence and create stronger upper-face definition.")
                ]),
                "lip_balance": .object([
                    "value": .string("Balanced"),
                    "description": .string("Lip proportion is stable, keeping the center face composed.")
                ]),
                "jaw_definition": .object([
                    "value": .string("Strong"),
                    "description": .string("The lower third reads more deliberate and more masculine than average.")
                ]),
                "chin_support": .object([
                    "value": .string("Balanced"),
                    "description": .string("Chin support is adequate and does not break the profile line.")
                ])
            ],
            sideProfile: [
                "nose_projection": .object([
                    "value": .string("Balanced"),
                    "description": .string("Projection is proportionate and sits cleanly inside the profile line.")
                ]),
                "facial_convexity": .object([
                    "value": .string("Controlled"),
                    "description": .string("Overall convexity is reading composed, which strengthens side presentation.")
                ]),
                "neckline_posture": .object([
                    "value": .string("Strong"),
                    "description": .string("Posture is helping the profile read sharper and more athletic.")
                ])
            ]
        ),
        meta: ScanResultMeta(
            frontUrl: "https://images.unsplash.com/photo-1500648767791-00dcc994a43e",
            sideUrl: "https://images.unsplash.com/photo-1492562080023-ab3db95bfbce",
            email: "premium@aiscend.app",
            type: "premium",
            scanId: "archived-premium-scan",
            source: "history"
        ),
        savedAt: .now
    )
}

enum ScanResultsAccess: String, Codable, Hashable, Sendable {
    case free
    case premium
}

enum ScanResultsPageID: String, CaseIterable, Identifiable, Hashable, Sendable {
    case overview
    case placement
    case facialScoring
    case harmony
    case eyes
    case lips
    case jaw
    case sideProfile
    case colourAnalysis
    case premiumPush
    case done

    var id: String { rawValue }
}

struct ScanTraitRowModel: Identifiable, Hashable, Sendable {
    let id: String
    let label: String
    let value: String
    let explanation: String
    let locked: Bool
}

enum ScanAutoSaveState: Equatable, Sendable {
    case idle
    case skipped
    case syncing
    case saved(String)
    case localOnly
    case failed(String)

    var statusLine: String? {
        switch self {
        case .idle, .skipped:
            nil
        case .syncing:
            "Saving scan to your archive"
        case .saved:
            "Saved to your archive"
        case .localOnly:
            "Stored on this device"
        case .failed(let message):
            message
        }
    }
}

struct ScanAutoSaveResult: Sendable {
    let result: PersistedScanRecord
    let state: ScanAutoSaveState
}

struct DynamicCodingKey: CodingKey {
    let stringValue: String
    let intValue: Int? = nil

    init?(stringValue: String) {
        self.stringValue = stringValue
    }

    init?(intValue: Int) {
        return nil
    }

    static func required(_ value: String) -> DynamicCodingKey {
        guard let key = DynamicCodingKey(stringValue: value) else {
            preconditionFailure("Unable to create coding key for \(value)")
        }

        return key
    }
}

extension ScanScores {
    var asObject: [String: ScanJSONValue] {
        var object: [String: ScanJSONValue] = [:]

        if let overall {
            object["overall"] = .number(overall)
        }

        if let potential {
            object["potential"] = .number(potential)
        }

        if let eyes {
            object["eyes"] = .number(eyes)
        }

        if let skin {
            object["skin"] = .number(skin)
        }

        if let jaw {
            object["jaw"] = .number(jaw)
        }

        if let side {
            object["side_profile"] = .number(side)
        }

        return object
    }
}

extension ScanPayload {
    func rawNumberValue(for keys: [String]) -> Double? {
        for key in keys {
            if let value = raw[key]?.numberValue {
                return value
            }
        }

        return nil
    }
}

extension PersistedScanRecord {
    static func normalizedLabel(for rawKey: String) -> String {
        rawKey
            .replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: ".", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .split(separator: " ")
            .map { chunk in
                let lower = chunk.lowercased()
                switch lower {
                case "jaw":
                    return "Jaw"
                case "lips":
                    return "Lips"
                case "eye", "eyes":
                    return "Eyes"
                case "brow", "brows":
                    return "Brows"
                default:
                    return lower.capitalized
                }
            }
            .joined(separator: " ")
    }
}

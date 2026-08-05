//
//  SkinAnalysisModels.swift
//  AIscend
//

import Foundation

enum SkinScoreDirection: String, Codable, Hashable, Sendable {
    case lowerIsBetter
    case higherIsBetter
}

enum SkinMetricDisplayFormat: String, Codable, Hashable, Sendable {
    case scoreOutOfTen
    case percentage
}

enum SkinMetricType: Hashable, Identifiable, Sendable {
    case acne
    case darkCircles
    case redness
    case texture
    case sunSpots
    case pigmentation
    case wrinkles
    case pores
    case oiliness
    case dryness
    case unknown(String)

    var id: String { backendKey }

    init(backendKey: String) {
        switch backendKey.canonicalSkinKey {
        case "acne", "acnescore", "blemishes", "blemishscore": self = .acne
        case "darkcircles", "darkcirclesscore", "eyearea", "eyeareascore", "eyebags": self = .darkCircles
        case "redness", "rednessscore", "faceredness", "erythema": self = .redness
        case "texture", "texturescore", "skintexture", "smoothness": self = .texture
        case "sunspots", "sunspot", "sunspotsscore": self = .sunSpots
        case "pigmentation", "pigmentationscore", "darkspots", "hyperpigmentation", "tone", "tonescore": self = .pigmentation
        case "wrinkles", "wrinklesscore", "finelines": self = .wrinkles
        case "pores", "pore", "poresscore", "porescore", "largepores": self = .pores
        case "oiliness", "oilinessscore", "oilyskin", "sebum", "shine": self = .oiliness
        case "dryness", "drynessscore", "dryskin", "hydration", "hydrationscore", "moisture": self = .dryness
        default: self = .unknown(backendKey.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }

    var backendKey: String {
        switch self {
        case .acne: "acne"
        case .darkCircles: "dark_circles"
        case .redness: "redness"
        case .texture: "texture"
        case .sunSpots: "sun_spots"
        case .pigmentation: "pigmentation"
        case .wrinkles: "wrinkles"
        case .pores: "pores"
        case .oiliness: "oiliness"
        case .dryness: "dryness"
        case .unknown(let key): key.isEmpty ? "unknown" : key
        }
    }
}

extension SkinMetricType: Codable {
    init(from decoder: Decoder) throws {
        self.init(backendKey: try decoder.singleValueContainer().decode(String.self))
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(backendKey)
    }
}

enum SkinSeverity: Hashable, Sendable {
    case minimal
    case mild
    case moderate
    case severe
    case unknown(String)

    init(rawValue: String?) {
        guard let rawValue = rawValue?.trimmingCharacters(in: .whitespacesAndNewlines), !rawValue.isEmpty else {
            self = .unknown("unknown")
            return
        }

        switch rawValue.canonicalSkinKey {
        case "none", "clear", "minimal", "excellent", "low": self = .minimal
        case "mild", "good": self = .mild
        case "moderate", "medium", "visible": self = .moderate
        case "severe", "high", "poor", "critical": self = .severe
        default: self = .unknown(rawValue)
        }
    }

    var rawValue: String {
        switch self {
        case .minimal: "minimal"
        case .mild: "mild"
        case .moderate: "moderate"
        case .severe: "severe"
        case .unknown(let value): value
        }
    }
}

extension SkinSeverity: Codable {
    init(from decoder: Decoder) throws {
        self.init(rawValue: try? decoder.singleValueContainer().decode(String.self))
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

struct SkinMetricConfiguration: Hashable, Sendable {
    let backendKey: String
    let displayName: String
    let symbol: String
    let explanationFallback: String
    let recommendationFallback: String
    let scoreDirection: SkinScoreDirection
    let displayFormat: SkinMetricDisplayFormat
    let contributesToOverallScore: Bool
    let reliabilityWeight: Double
    let relevantRegions: Set<FaceSkinRegion>
    let ordering: Int
}

enum SkinMetricCatalog {
    static func configuration(for type: SkinMetricType) -> SkinMetricConfiguration {
        switch type {
        case .acne:
            config(type, "Acne", "circle.grid.2x2.fill", "Visible acne activity in the analyzed image.", "Keep the routine gentle and use acne-targeted products consistently.", 0, [.leftCheek, .rightCheek, .chin, .forehead])
        case .darkCircles:
            config(type, "Dark circles", "eye.fill", "Visible darkness in the under-eye area.", "Support sleep consistency and use gentle, hydrating eye-area care.", 1, [.underEyes, .leftUnderEye, .rightUnderEye])
        case .redness:
            config(type, "Redness", "thermometer.medium", "Visible redness across analyzed skin regions.", "Prioritize barrier support and reduce irritating actives when sensitivity appears.", 2, [.leftCheek, .rightCheek, .nose])
        case .texture:
            config(type, "Texture", "waveform.path.ecg", "Visible surface texture in the analyzed image.", "Use conservative exfoliation and protect the skin barrier.", 3, [.forehead, .leftCheek, .rightCheek, .chin])
        case .sunSpots:
            config(type, "Sun spots", "sun.max.fill", "Visible sun-related spots in the analyzed image.", "Use broad-spectrum sunscreen consistently.", 4, [.forehead, .leftCheek, .rightCheek])
        case .pigmentation:
            config(type, "Pigmentation", "circle.lefthalf.filled", "Visible uneven pigmentation in the analyzed image.", "Keep daily sun protection consistent and avoid irritating the area.", 5, [.forehead, .leftCheek, .rightCheek, .chin])
        case .wrinkles:
            config(type, "Wrinkles", "line.diagonal", "Visible lines detected in the analyzed image.", "Support hydration and daily sun protection.", 6, [.forehead, .underEyes])
        case .pores:
            config(type, "Pores", "scope", "Visible pore prominence in the analyzed image.", "Use non-stripping cleansing and introduce pore-targeted actives gradually.", 7, [.nose, .leftCheek, .rightCheek, .forehead])
        case .oiliness:
            config(type, "Oiliness", "drop.fill", "Visible surface oil in the analyzed image.", "Use a light moisturizer and avoid over-cleansing.", 8, [.forehead, .nose, .chin])
        case .dryness:
            config(type, "Dryness", "drop.degreesign.fill", "Visible dryness in the analyzed image.", "Layer a humectant under moisturizer and reduce harsh actives when dry.", 9, [.forehead, .leftCheek, .rightCheek, .chin])
        case .unknown(let key):
            SkinMetricConfiguration(
                backendKey: key,
                displayName: key.skinDisplayName,
                symbol: "waveform.path.ecg",
                explanationFallback: "This signal was returned by the skin analysis service.",
                recommendationFallback: "Track this signal across future scans and follow professional guidance when needed.",
                scoreDirection: .lowerIsBetter,
                displayFormat: .scoreOutOfTen,
                contributesToOverallScore: false,
                reliabilityWeight: 1,
                relevantRegions: [],
                ordering: 1_000
            )
        }
    }

    private static func config(
        _ type: SkinMetricType,
        _ name: String,
        _ symbol: String,
        _ explanation: String,
        _ recommendation: String,
        _ ordering: Int,
        _ regions: Set<FaceSkinRegion>
    ) -> SkinMetricConfiguration {
        SkinMetricConfiguration(
            backendKey: type.backendKey,
            displayName: name,
            symbol: symbol,
            explanationFallback: explanation,
            recommendationFallback: recommendation,
            scoreDirection: .lowerIsBetter,
            displayFormat: .scoreOutOfTen,
            contributesToOverallScore: true,
            reliabilityWeight: 1,
            relevantRegions: regions,
            ordering: ordering
        )
    }
}

struct SkinMetric: Codable, Identifiable, Hashable, Sendable {
    let id: String
    let type: SkinMetricType
    let rawSeverityScore: Double?
    let severity: SkinSeverity
    let coveragePercentage: Double?
    let confidence: Double?
    let explanation: String?
    let recommendation: String?
    let scoreDirection: SkinScoreDirection
    let scorerFailed: Bool

    init(
        id: String? = nil,
        type: SkinMetricType,
        rawSeverityScore: Double?,
        severity: SkinSeverity = .unknown("unknown"),
        coveragePercentage: Double? = nil,
        confidence: Double? = nil,
        explanation: String? = nil,
        recommendation: String? = nil,
        scoreDirection: SkinScoreDirection? = nil,
        scorerFailed: Bool = false
    ) {
        self.id = id ?? type.backendKey
        self.type = type
        self.rawSeverityScore = rawSeverityScore?.isFinite == true ? rawSeverityScore : nil
        self.severity = severity
        self.coveragePercentage = coveragePercentage?.isFinite == true ? coveragePercentage : nil
        self.confidence = confidence?.isFinite == true ? confidence : nil
        self.explanation = explanation?.trimmedSkinValue
        self.recommendation = recommendation?.trimmedSkinValue
        self.scoreDirection = scoreDirection ?? SkinMetricCatalog.configuration(for: type).scoreDirection
        self.scorerFailed = scorerFailed
    }

    var positiveDisplayScore: Double? {
        guard let rawSeverityScore else { return nil }
        switch scoreDirection {
        case .lowerIsBetter: return min(max(10 - rawSeverityScore, 0), 10)
        case .higherIsBetter: return min(max(rawSeverityScore, 0), 10)
        }
    }

    var percentageDisplayScore: Double? {
        positiveDisplayScore.map { $0 * 10 }
    }

    var isReliable: Bool {
        !scorerFailed && rawSeverityScore != nil && (confidence ?? 1) >= 0.35
    }
}

enum FaceSkinRegion: Hashable, Identifiable, Sendable {
    case forehead
    case leftCheek
    case rightCheek
    case nose
    case chin
    case underEyes
    case leftUnderEye
    case rightUnderEye
    case unknown(String)

    var id: String { backendKey }

    init(backendKey: String) {
        switch backendKey.canonicalSkinKey {
        case "forehead": self = .forehead
        case "leftcheek": self = .leftCheek
        case "rightcheek": self = .rightCheek
        case "nose": self = .nose
        case "chin": self = .chin
        case "undereyes", "undereye": self = .underEyes
        case "leftundereye", "leftundereyes": self = .leftUnderEye
        case "rightundereye", "rightundereyes": self = .rightUnderEye
        default: self = .unknown(backendKey)
        }
    }

    var backendKey: String {
        switch self {
        case .forehead: "forehead"
        case .leftCheek: "left_cheek"
        case .rightCheek: "right_cheek"
        case .nose: "nose"
        case .chin: "chin"
        case .underEyes: "under_eyes"
        case .leftUnderEye: "left_under_eye"
        case .rightUnderEye: "right_under_eye"
        case .unknown(let key): key
        }
    }

    var displayName: String {
        switch self {
        case .leftCheek: "Left cheek"
        case .rightCheek: "Right cheek"
        case .underEyes: "Under eyes"
        case .leftUnderEye: "Left under-eye"
        case .rightUnderEye: "Right under-eye"
        default: backendKey.skinDisplayName
        }
    }
}

extension FaceSkinRegion: Codable {
    init(from decoder: Decoder) throws {
        self.init(backendKey: try decoder.singleValueContainer().decode(String.self))
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(backendKey)
    }
}

struct FaceRegionResult: Codable, Identifiable, Hashable, Sendable {
    var id: String { region.backendKey }
    let region: FaceSkinRegion
    let primaryConcern: SkinMetricType?
    let rawSeverityScore: Double?
    let severity: SkinSeverity
    let confidence: Double?
}

struct SkinScanWarning: Codable, Identifiable, Hashable, Sendable {
    let id: String
    let code: String?
    let message: String

    init(id: String? = nil, code: String? = nil, message: String) {
        self.code = code?.trimmedSkinValue
        self.message = message.trimmingCharacters(in: .whitespacesAndNewlines)
        self.id = id ?? [self.code, self.message].compactMap { $0 }.joined(separator: ":")
    }
}

struct SkinAnalysisResponse: Codable, Hashable, Sendable {
    let success: Bool
    let scanID: String?
    let userUUID: String?
    let originalImageURL: URL?
    let improvedImageURL: URL?
    let createdAt: Date?
    let metrics: [SkinMetric]
    let estimatedSkinAge: Double?
    let faceRegionResults: [FaceRegionResult]
    let warnings: [SkinScanWarning]
    let modelVersions: [String: ScanJSONValue]
    let processingTimeMilliseconds: Double?
    let processingVersion: String?

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: DynamicCodingKey.self)
        let root = container.allKeys.reduce(into: [String: ScanJSONValue]()) { values, key in
            values[key.stringValue] = (try? container.decode(ScanJSONValue.self, forKey: key)) ?? .null
        }
        self = SkinAnalysisResponseParser.parse(root)
    }

    init(
        success: Bool,
        scanID: String?,
        userUUID: String?,
        originalImageURL: URL?,
        improvedImageURL: URL?,
        createdAt: Date?,
        metrics: [SkinMetric],
        estimatedSkinAge: Double?,
        faceRegionResults: [FaceRegionResult],
        warnings: [SkinScanWarning],
        modelVersions: [String: ScanJSONValue],
        processingTimeMilliseconds: Double?,
        processingVersion: String?
    ) {
        self.success = success
        self.scanID = scanID
        self.userUUID = userUUID
        self.originalImageURL = originalImageURL
        self.improvedImageURL = improvedImageURL
        self.createdAt = createdAt
        self.metrics = metrics
        self.estimatedSkinAge = estimatedSkinAge
        self.faceRegionResults = faceRegionResults
        self.warnings = warnings
        self.modelVersions = modelVersions
        self.processingTimeMilliseconds = processingTimeMilliseconds
        self.processingVersion = processingVersion
    }

    private enum CodingKeys: String, CodingKey {
        case success, scanID, userUUID, originalImageURL, improvedImageURL, createdAt, metrics
        case estimatedSkinAge, faceRegionResults, warnings, modelVersions
        case processingTimeMilliseconds, processingVersion
    }
}

struct SavedSkinScan: Codable, Identifiable, Hashable, Sendable {
    var id: String { scanID }
    let scanID: String
    let userUID: String
    let createdAt: Date
    let originalImageURL: URL?
    let improvedImageURL: URL?
    let metrics: [SkinMetric]
    let estimatedSkinAge: Double?
    let faceRegionResults: [FaceRegionResult]
    let warnings: [SkinScanWarning]
    let modelVersions: [String: ScanJSONValue]
    let processingVersion: String?
    let processingTimeMilliseconds: Double?
    let appVersion: String?
    let source: String?
    let captureType: String?

    func replacingUserUID(_ userUID: String) -> SavedSkinScan {
        SavedSkinScan(
            scanID: scanID,
            userUID: userUID,
            createdAt: createdAt,
            originalImageURL: originalImageURL,
            improvedImageURL: improvedImageURL,
            metrics: metrics,
            estimatedSkinAge: estimatedSkinAge,
            faceRegionResults: faceRegionResults,
            warnings: warnings,
            modelVersions: modelVersions,
            processingVersion: processingVersion,
            processingTimeMilliseconds: processingTimeMilliseconds,
            appVersion: appVersion,
            source: source,
            captureType: captureType
        )
    }
}

enum SkinMetricComparisonStatus: String, Codable, Hashable, Sendable {
    case improved
    case unchanged
    case worsened
    case notComparable
}

struct SkinMetricComparison: Codable, Identifiable, Hashable, Sendable {
    var id: String { metricType.backendKey }
    let metricType: SkinMetricType
    let previousRawSeverity: Double?
    let currentRawSeverity: Double?
    let rawChange: Double?
    let improvement: Double?
    let improvementPercentage: Double?
    let status: SkinMetricComparisonStatus
}

struct SkinMetricImprovement: Codable, Identifiable, Hashable, Sendable {
    var id: String { metricType.backendKey }
    let metricType: SkinMetricType
    let previousRawSeverity: Double
    let currentRawSeverity: Double
    let absoluteImprovement: Double
    let improvementPercentage: Double
}

struct SkinScanComparison: Codable, Hashable, Sendable {
    let currentScanID: String
    let previousScanID: String
    let currentDate: Date
    let previousDate: Date
    let metricComparisons: [SkinMetricComparison]
    let meaningfulImprovements: [SkinMetricImprovement]
}

enum SkinAnalysisState: Hashable, Sendable {
    case idle
    case loading
    case empty
    case loaded(SavedSkinScan)
    case failed(message: String)
}

enum SkinScanSaveState: Hashable, Sendable {
    case idle
    case saving
    case saved
    case failed(message: String)
}

enum SkinImageLoadingState: Hashable, Sendable {
    case idle
    case loading
    case loaded
    case missing
    case failed(message: String)
}

enum SkinVisionProcessingState: Hashable, Sendable {
    case idle
    case processing
    case ready
    case unavailable
    case failed(message: String)
}

private enum SkinAnalysisResponseParser {
    static func parse(_ root: [String: ScanJSONValue]) -> SkinAnalysisResponse {
        let scope = preferredScope(in: root)
        let scores = scope.skinValue(for: ["scores", "skin_scores", "skinMetrics"])?.objectValue
            ?? legacyScores(in: scope)
        let isModernSeverityScale = scope.skinValue(for: ["scores", "skin_scores"])?.objectValue != nil
        let metrics = (scores ?? [:]).compactMap { key, value in
            metric(key: key, value: value, modernSeverityScale: isModernSeverityScale)
        }
        .sorted {
            SkinMetricCatalog.configuration(for: $0.type).ordering
                < SkinMetricCatalog.configuration(for: $1.type).ordering
        }

        let analysis = scope.skinValue(for: ["analysis", "skin_analysis"])?.objectValue ?? [:]
        let regionsObject = analysis.skinValue(for: ["face_regions", "faceRegions", "regions"])?.objectValue
            ?? scope.skinValue(for: ["face_regions", "faceRegions"])?.objectValue
            ?? [:]
        let regions = regionsObject.compactMap { key, value -> FaceRegionResult? in
            guard let object = value.objectValue else { return nil }
            let score = object.skinNumber(for: ["score", "severity_score", "raw_score"])
            let concern = object.skinString(for: ["primary_concern", "primaryConcern", "metric"]).map(SkinMetricType.init(backendKey:))
            return FaceRegionResult(
                region: FaceSkinRegion(backendKey: key),
                primaryConcern: concern,
                rawSeverityScore: score?.isFinite == true ? score : nil,
                severity: SkinSeverity(rawValue: object.skinString(for: ["severity", "level"])),
                confidence: object.skinNumber(for: ["confidence"])
            )
        }
        .sorted { $0.region.backendKey < $1.region.backendKey }

        return SkinAnalysisResponse(
            success: scope.skinBool(for: ["success"]) ?? !metrics.isEmpty,
            scanID: scope.skinString(for: ["scan_id", "scanId", "scanID", "id"]),
            userUUID: scope.skinString(for: ["user_uuid", "userUuid", "user_id", "uid"]),
            originalImageURL: scope.skinURL(for: ["original_image_url", "originalImageURL", "front_image_url", "frontUrl"]),
            improvedImageURL: scope.skinURL(for: ["improved_image_url", "improvedImageURL", "generated_image_url", "enhanced_image_url"]),
            createdAt: FlexibleSkinDate.date(from: scope.skinValue(for: ["created_at", "createdAt", "saved_at", "savedAt"])),
            metrics: metrics,
            estimatedSkinAge: analysis.skinNumber(for: ["skin_age", "skinAge", "estimated_skin_age"])
                ?? scope.skinNumber(for: ["skin_age", "skinAge", "estimated_skin_age"]),
            faceRegionResults: regions,
            warnings: warnings(from: scope.skinValue(for: ["warnings", "analysis_warnings"])),
            modelVersions: scope.skinValue(for: ["model_versions", "modelVersions"])?.objectValue ?? [:],
            processingTimeMilliseconds: scope.skinNumber(for: ["processing_time_ms", "processingTimeMs", "processing_time_milliseconds"]),
            processingVersion: scope.skinString(for: ["processing_version", "processingVersion", "schema_version"])
        )
    }

    private static func preferredScope(in root: [String: ScanJSONValue]) -> [String: ScanJSONValue] {
        var candidates = [root]
        for key in ["data", "result", "scan", "json_data", "jsonData"] {
            if let nested = root.skinValue(for: [key])?.objectValue {
                candidates.append(nested)
                for child in ["data", "result", "skin", "skin_analysis", "SkinAttributes"] {
                    if let childObject = nested.skinValue(for: [child])?.objectValue {
                        candidates.append(childObject)
                    }
                }
            }
        }

        if let skin = root.skinValue(for: ["skin", "skin_analysis", "SkinAttributes"])?.objectValue {
            candidates.append(skin)
        }

        return candidates.max { skinSignalCount($0) < skinSignalCount($1) } ?? root
    }

    private static func skinSignalCount(_ object: [String: ScanJSONValue]) -> Int {
        var count = 0
        if object.skinValue(for: ["original_image_url", "improved_image_url", "skin_age", "face_regions"]) != nil { count += 3 }
        if let scores = object.skinValue(for: ["scores", "skin_scores"])?.objectValue {
            count += scores.keys.filter { SkinMetricType(backendKey: $0).isRecognized }.count * 2
        }
        count += object.keys.filter { SkinMetricType(backendKey: $0).isRecognized }.count
        return count
    }

    private static func legacyScores(in object: [String: ScanJSONValue]) -> [String: ScanJSONValue]? {
        let values = object.filter { SkinMetricType(backendKey: $0.key).isRecognized }
        return values.isEmpty ? nil : values
    }

    private static func metric(key: String, value: ScanJSONValue, modernSeverityScale: Bool) -> SkinMetric? {
        // Aggregate scan scores are not skin metrics. Keeping them out also prevents a
        // generic face-analysis payload from being mistaken for Skin Labs data.
        guard !["overall", "overallskinscore", "skinscore"].contains(key.canonicalSkinKey) else {
            return nil
        }
        let type = SkinMetricType(backendKey: key)
        let config = SkinMetricCatalog.configuration(for: type)
        let object = value.objectValue
        let directScore = value.numberValue
        let decodedScore = object?.skinNumber(for: ["score", "raw_score", "rawSeverityScore", "severity_score", "value"]) ?? directScore
        let failed = object?.skinBool(for: ["failed", "scorer_failed", "error"]) == true
            || object?.skinString(for: ["status"])?.canonicalSkinKey == "failed"

        let rawScore: Double?
        if let decodedScore, decodedScore.isFinite {
            if modernSeverityScale || decodedScore <= 10 {
                rawScore = min(max(decodedScore, 0), 10)
            } else if decodedScore <= 100 {
                // Older Skin Labs payloads stored a positive score out of 100.
                rawScore = min(max(10 - (decodedScore / 10), 0), 10)
            } else {
                rawScore = nil
            }
        } else {
            rawScore = nil
        }

        return SkinMetric(
            type: type,
            rawSeverityScore: rawScore,
            severity: SkinSeverity(rawValue: object?.skinString(for: ["severity", "level", "status"])),
            coveragePercentage: object?.skinNumber(for: ["coverage_percent", "coveragePercentage", "coverage"]),
            confidence: object?.skinNumber(for: ["confidence", "reliability"]),
            explanation: object?.skinString(for: ["explanation", "description", "detail"]),
            recommendation: object?.skinString(for: ["recommendation", "guidance", "advice"]),
            scoreDirection: config.scoreDirection,
            scorerFailed: failed
        )
    }

    private static func warnings(from value: ScanJSONValue?) -> [SkinScanWarning] {
        guard let value else { return [] }
        let values = value.arrayValue ?? [value]
        return values.enumerated().compactMap { index, item in
            if let message = item.stringValue {
                return SkinScanWarning(id: "warning-\(index)-\(message)", message: message)
            }
            guard let object = item.objectValue,
                  let message = object.skinString(for: ["message", "detail", "warning", "error"])
            else { return nil }
            return SkinScanWarning(
                id: object.skinString(for: ["id"]) ?? "warning-\(index)-\(message)",
                code: object.skinString(for: ["code", "type"]),
                message: message
            )
        }
    }
}

private enum FlexibleSkinDate {
    static func date(from value: ScanJSONValue?) -> Date? {
        if let seconds = value?.numberValue, seconds.isFinite {
            return Date(timeIntervalSince1970: seconds > 10_000_000_000 ? seconds / 1_000 : seconds)
        }
        guard let raw = value?.stringValue else { return nil }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = formatter.date(from: raw) { return date }
        formatter.formatOptions = [.withInternetDateTime]
        if let date = formatter.date(from: raw) { return date }
        for format in ["yyyy-MM-dd'T'HH:mm:ss.SSSSSSXXXXX", "yyyy-MM-dd HH:mm:ssXXXXX", "yyyy-MM-dd"] {
            let dateFormatter = DateFormatter()
            dateFormatter.locale = Locale(identifier: "en_US_POSIX")
            dateFormatter.timeZone = TimeZone(secondsFromGMT: 0)
            dateFormatter.dateFormat = format
            if let date = dateFormatter.date(from: raw) { return date }
        }
        return nil
    }
}

private extension SkinMetricType {
    var isRecognized: Bool {
        if case .unknown = self { return false }
        return true
    }
}

private extension Dictionary where Key == String, Value == ScanJSONValue {
    func skinValue(for keys: [String]) -> ScanJSONValue? {
        for key in keys {
            if let value = self[key] { return value }
            let canonical = key.canonicalSkinKey
            if let match = first(where: { $0.key.canonicalSkinKey == canonical }) {
                return match.value
            }
        }
        return nil
    }

    func skinString(for keys: [String]) -> String? { skinValue(for: keys)?.stringValue }
    func skinNumber(for keys: [String]) -> Double? { skinValue(for: keys)?.numberValue }

    func skinBool(for keys: [String]) -> Bool? {
        guard let value = skinValue(for: keys) else { return nil }
        if case .bool(let bool) = value { return bool }
        if let string = value.stringValue?.lowercased() {
            if ["true", "yes", "1"].contains(string) { return true }
            if ["false", "no", "0"].contains(string) { return false }
        }
        return nil
    }

    func skinURL(for keys: [String]) -> URL? {
        guard let string = skinString(for: keys), let url = URL(string: string) else { return nil }
        guard let scheme = url.scheme?.lowercased(), ["https", "http", "file"].contains(scheme) else { return nil }
        return url
    }
}

private extension String {
    var canonicalSkinKey: String {
        unicodeScalars
            .filter(CharacterSet.alphanumerics.contains)
            .map(String.init)
            .joined()
            .lowercased()
    }

    var skinDisplayName: String {
        replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: "-", with: " ")
            .split(separator: " ")
            .map { $0.lowercased().capitalized }
            .joined(separator: " ")
    }

    var trimmedSkinValue: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

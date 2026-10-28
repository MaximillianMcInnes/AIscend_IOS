//
//  ScanNormalizedResult.swift
//  AIscend
//

import Foundation

enum ScanMetricCategory: String, Codable, Hashable, Sendable {
    case score
    case landmarkScoring
    case harmony
    case eyes
    case lips
    case jaw
    case sideProfile
    case colouring
    case skin
    case metadata
    case other
}

struct ScanScoreSummary: Codable, Hashable, Sendable {
    let combinedOverall: Double?
    let combinedSummary: String?
    let regularOverall: Double?
    let potential: Double?
    let eyes: Double?
    let jaw: Double?
    let sideProfile: Double?
    let skin: Double?

    var overall: Double? { combinedOverall ?? regularOverall }

    var availableScores: [NormalizedScanMetric] {
        [
            Self.metric("overall", value: overall),
            Self.metric("potential", value: potential),
            Self.metric("eyes", value: eyes),
            Self.metric("jaw", value: jaw),
            Self.metric("side_profile", value: sideProfile),
            Self.metric("skin", value: skin)
        ].compactMap { $0 }
    }

    private static func metric(_ id: String, value: Double?) -> NormalizedScanMetric? {
        guard let value else { return nil }
        return NormalizedScanMetric(
            id: id,
            displayName: ScanDisplayNameFormatter.displayName(for: id),
            category: .score,
            value: .number(value),
            formattedValue: ScanResultValueFormatter.score(value),
            unit: "/100",
            points: nil,
            rank: nil,
            supported: true,
            unsupportedReason: nil,
            details: [],
            interpretation: nil
        )
    }
}

enum AnalysisWarningLevel: String, Codable, Hashable, Sendable {
    case info
    case caution
    case error
}

struct OverallScore: Codable, Hashable, Sendable {
    let score: Double?
    let confidence: Double?
    let valid: Bool

    init(score: Double?, confidence: Double? = nil, valid: Bool? = nil) {
        self.score = score
        self.confidence = confidence
        self.valid = valid ?? (score != nil)
    }

    init(object: [String: ScanJSONValue], path: String) {
        let score = ScanNormalization.number(object["score"], path: "\(path).score")
        self.init(
            score: score,
            confidence: ScanNormalization.number(object["confidence"], path: "\(path).confidence"),
            valid: object["valid"]?.boolValue
        )
    }
}

struct MetricResult: Codable, Hashable, Sendable {
    let rawValue: Double?
    let rawUnit: String?
    let score: Double?
    let weight: Double?
    let weightedContribution: Double?
    let valid: Bool
    let confidence: Double?
    let warning: String?

    init(
        rawValue: Double? = nil,
        rawUnit: String? = nil,
        score: Double? = nil,
        weight: Double? = nil,
        weightedContribution: Double? = nil,
        valid: Bool? = nil,
        confidence: Double? = nil,
        warning: String? = nil
    ) {
        self.rawValue = rawValue
        self.rawUnit = rawUnit
        self.score = score
        self.weight = weight
        self.weightedContribution = weightedContribution
        self.valid = valid ?? (score != nil || rawValue != nil)
        self.confidence = confidence
        self.warning = warning
    }

    init(value: ScanJSONValue, path: String) {
        if let object = value.objectValue {
            self.init(
                rawValue: ScanNormalization.number(
                    object["raw_value"] ?? object["rawValue"] ?? object["value"],
                    path: "\(path).raw_value"
                ),
                rawUnit: ScanNormalization.string(in: object, keys: ["raw_unit", "rawUnit", "unit"]),
                score: ScanNormalization.number(object["score"], path: "\(path).score"),
                weight: ScanNormalization.number(object["weight"], path: "\(path).weight"),
                weightedContribution: ScanNormalization.number(
                    object["weighted_contribution"] ?? object["weightedContribution"],
                    path: "\(path).weighted_contribution"
                ),
                valid: object["valid"]?.boolValue ?? object["supported"]?.boolValue,
                confidence: ScanNormalization.number(object["confidence"], path: "\(path).confidence"),
                warning: ScanNormalization.string(in: object, keys: ["warning", "reason", "message"])
            )
        } else {
            let score = ScanNormalization.number(value, path: path)
            self.init(score: score, valid: score != nil)
        }
    }

    /// V2 metric scores are reported on the internal 0–10 scale. Customer-facing
    /// progress is consistently normalized to 0–100.
    var displayScore: Double? {
        guard valid, let score, score.isFinite else { return nil }
        let normalized = score >= 0 && score <= 10 ? score * 10 : score
        return min(max(normalized, 0), 100)
    }
}

struct CategoryResult: Codable, Hashable, Sendable {
    let score: Double?
    let internalScore: Double?
    let confidence: Double?
    let valid: Bool
    let profile: String?
    let metrics: [String: MetricResult]
    let warnings: [String]

    init(
        score: Double?,
        internalScore: Double? = nil,
        confidence: Double? = nil,
        valid: Bool? = nil,
        profile: String? = nil,
        metrics: [String: MetricResult] = [:],
        warnings: [String] = []
    ) {
        self.score = score
        self.internalScore = internalScore
        self.confidence = confidence
        self.valid = valid ?? (score != nil)
        self.profile = profile
        self.metrics = metrics
        self.warnings = Self.uniqueWarnings(warnings)
    }

    init(object: [String: ScanJSONValue], path: String) {
        let score = ScanNormalization.number(object["score"], path: "\(path).score")
        let metricObject = object["metrics"]?.objectValue ?? [:]
        let decodedMetrics = metricObject.reduce(into: [String: MetricResult]()) { result, entry in
            result[entry.key] = MetricResult(value: entry.value, path: "\(path).metrics.\(entry.key)")
        }

        self.init(
            score: score,
            internalScore: ScanNormalization.number(
                object["internal_score"] ?? object["internalScore"],
                path: "\(path).internal_score"
            ),
            confidence: ScanNormalization.number(object["confidence"], path: "\(path).confidence"),
            valid: object["valid"]?.boolValue,
            profile: ScanNormalization.string(in: object, keys: ["profile", "gender_profile", "genderProfile"]),
            metrics: decodedMetrics,
            warnings: Self.warningStrings(from: object["warnings"])
        )
    }

    var displayScore: Double? {
        guard valid, let score, score.isFinite else { return nil }
        return min(max(score, 0), 100)
    }

    static func warningStrings(from value: ScanJSONValue?) -> [String] {
        guard let values = value?.arrayValue else {
            return value?.stringValue.map { [$0] } ?? []
        }
        return values.compactMap { warning in
            warning.stringValue
                ?? warning.objectValue.flatMap {
                    ScanNormalization.string(in: $0, keys: ["message", "warning", "reason", "code"])
                }
        }
    }

    static func uniqueWarnings(_ warnings: [String]) -> [String] {
        var seen = Set<String>()
        return warnings.compactMap { warning in
            let trimmed = warning.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return nil }
            let identity = trimmed.lowercased()
            return seen.insert(identity).inserted ? trimmed : nil
        }
    }
}

struct ImageQualityResult: Codable, Hashable, Sendable {
    let yawDegrees: Double?
    let pitchDegrees: Double?
    let rollDegrees: Double?
    let blurScore: Double?
    let faceVisibility: Double?
    let warnings: [String]

    init(object: [String: ScanJSONValue]) {
        yawDegrees = ScanNormalization.number(object["yaw_degrees"] ?? object["yawDegrees"], path: "quality.yaw_degrees")
        pitchDegrees = ScanNormalization.number(object["pitch_degrees"] ?? object["pitchDegrees"], path: "quality.pitch_degrees")
        rollDegrees = ScanNormalization.number(object["roll_degrees"] ?? object["rollDegrees"], path: "quality.roll_degrees")
        blurScore = ScanNormalization.number(object["blur_score"] ?? object["blurScore"], path: "quality.blur_score")
        faceVisibility = ScanNormalization.number(object["face_visibility"] ?? object["faceVisibility"], path: "quality.face_visibility")
        warnings = CategoryResult.uniqueWarnings(CategoryResult.warningStrings(from: object["warnings"]))
    }
}

struct LandmarkAnalysisResult: Codable, Hashable, Sendable {
    let overall: OverallScore
    let categories: [String: CategoryResult]
    let quality: ImageQualityResult
    let scoringVersion: String?
    let calibrationVersion: String?
    let isLegacy: Bool

    init(
        structuredObject: [String: ScanJSONValue],
        legacyObject: [String: ScanJSONValue],
        qualityFallback: [String: ScanJSONValue] = [:]
    ) {
        let categoryObject = structuredObject["categories"]?.objectValue ?? [:]
        var decodedCategories = categoryObject.reduce(into: [String: CategoryResult]()) { result, entry in
            guard let object = entry.value.objectValue else { return }
            result[entry.key.lowercased()] = CategoryResult(object: object, path: "landmark_analysis.categories.\(entry.key)")
        }

        for key in ["harmony", "symmetry", "angularity", "dimorphism"] where decodedCategories[key] == nil {
            guard let value = legacyObject[key] else { continue }
            if let object = value.objectValue {
                decodedCategories[key] = CategoryResult(object: object, path: "landmark_ratings.\(key)")
            } else if let score = ScanNormalization.number(value, path: "landmark_ratings.\(key)") {
                decodedCategories[key] = CategoryResult(score: score)
            }
        }

        let structuredOverall = structuredObject["overall"]?.objectValue
        let legacyOverallObject = legacyObject["overall"]?.objectValue
        let legacyOverallScore = ScanNormalization.number(legacyObject["overall"], path: "landmark_ratings.overall")
        if let structuredOverall {
            overall = OverallScore(object: structuredOverall, path: "landmark_analysis.overall")
        } else if let legacyOverallObject {
            overall = OverallScore(object: legacyOverallObject, path: "landmark_ratings.overall")
        } else if let legacyOverallScore {
            overall = OverallScore(score: legacyOverallScore)
        } else {
            overall = Self.weightedOverall(from: decodedCategories)
        }
        categories = decodedCategories

        let qualityObject = structuredObject["quality"]?.objectValue ?? qualityFallback
        quality = ImageQualityResult(object: qualityObject)
        scoringVersion = ScanNormalization.string(
            in: structuredObject,
            keys: ["scoring_version", "scoringVersion"]
        )
        calibrationVersion = ScanNormalization.string(
            in: structuredObject,
            keys: ["calibration_version", "calibrationVersion"]
        )
        isLegacy = categoryObject.isEmpty
    }

    func category(_ key: String) -> CategoryResult? {
        categories[key.lowercased()]
    }

    /// When the backend doesn't send a combined landmark score, derive one from the four
    /// pillar categories: harmony weighs heaviest, dimorphism next, symmetry and angularity split the rest.
    private static let landmarkOverallWeights: [String: Double] = [
        "harmony": 0.35,
        "symmetry": 0.20,
        "dimorphism": 0.25,
        "angularity": 0.20
    ]

    private static func weightedOverall(from categories: [String: CategoryResult]) -> OverallScore {
        let contributions = landmarkOverallWeights.compactMap { key, weight -> (score: Double, weight: Double)? in
            categories[key]?.displayScore.map { (score: $0, weight: weight) }
        }
        let totalWeight = contributions.reduce(0) { $0 + $1.weight }
        guard totalWeight > 0 else { return OverallScore(score: nil) }
        let weightedSum = contributions.reduce(0) { $0 + $1.score * $1.weight }
        return OverallScore(score: weightedSum / totalWeight)
    }

    var isProvisional: Bool {
        [scoringVersion, calibrationVersion]
            .compactMap { $0?.lowercased() }
            .contains { $0.contains("provisional") || $0.contains("early") }
    }
}

struct LandmarkCategoryScores: Codable, Hashable, Sendable {
    let overall: Double?
    let angularity: Double?
    let dimorphism: Double?
    let harmony: Double?
    let symmetry: Double?

    init(analysis: LandmarkAnalysisResult) {
        overall = analysis.overall.valid ? analysis.overall.score : nil
        angularity = analysis.category("angularity")?.displayScore
        dimorphism = analysis.category("dimorphism")?.displayScore
        harmony = analysis.category("harmony")?.displayScore
        symmetry = analysis.category("symmetry")?.displayScore
    }

    var metrics: [NormalizedScanMetric] {
        [
            metric("landmark_overall", value: overall),
            metric("angularity", value: angularity),
            metric("dimorphism", value: dimorphism),
            metric("harmony", value: harmony),
            metric("symmetry", value: symmetry)
        ].compactMap { $0 }
    }

    private func metric(_ id: String, value: Double?) -> NormalizedScanMetric? {
        guard let value else { return nil }
        return NormalizedScanMetric(
            id: id,
            displayName: ScanDisplayNameFormatter.displayName(for: id),
            category: .landmarkScoring,
            value: .number(value),
            formattedValue: ScanResultValueFormatter.score(value),
            unit: "/100",
            points: nil,
            rank: nil,
            supported: true,
            unsupportedReason: nil,
            details: [],
            interpretation: nil
        )
    }
}

struct RatioRanking: Codable, Hashable, Identifiable, Sendable {
    let id: String
    let displayName: String
    let category: ScanMetricCategory
    let value: Double?
    let formattedValue: String
    let unit: String?
    let points: Double?
    let rank: Int?
    let supported: Bool
    let unsupportedReason: String?
    let details: [NormalizedScanMetric]
    let interpretation: String?

    init(id: String, object: [String: ScanJSONValue], path: String) {
        self.id = id
        displayName = ScanDisplayNameFormatter.displayName(for: id)
        category = ScanMetricCategory.inferred(for: id)
        let isSupported = object["supported"]?.boolValue ?? (object["value"]?.numberValue != nil)
        supported = isSupported
        // An explicit unsupported state is authoritative. Ignore any stale
        // numeric remnants rather than presenting an unsupported ratio as zero
        // or as a valid measurement.
        value = isSupported ? ScanNormalization.number(object["value"], path: "\(path).value") : nil
        unit = object["unit"]?.stringValue
        points = isSupported ? ScanNormalization.number(object["points"], path: "\(path).points") : nil
        rank = isSupported ? ScanNormalization.integer(object["rank"], path: "\(path).rank") : nil
        unsupportedReason = object["reason"]?.stringValue
            ?? object["unsupported_reason"]?.stringValue
            ?? object["unsupportedReason"]?.stringValue
        interpretation = object["interpretation"]?.stringValue
            ?? object["classification"]?.stringValue
        details = NormalizedScanMetric.metrics(
            from: object["details"]?.objectValue ?? [:],
            category: category,
            path: "\(path).details"
        )
        formattedValue = ScanResultValueFormatter.metric(
            value: value,
            id: id,
            unit: unit,
            supported: supported
        )
    }

    var metric: NormalizedScanMetric {
        NormalizedScanMetric(
            id: id,
            displayName: displayName,
            category: category,
            value: value.map(ScanJSONValue.number),
            formattedValue: formattedValue,
            unit: unit,
            points: points,
            rank: rank,
            supported: supported,
            unsupportedReason: unsupportedReason,
            details: details,
            interpretation: interpretation
        )
    }
}

struct FacialRatio: Codable, Hashable, Identifiable, Sendable {
    let id: String
    let displayName: String
    let category: ScanMetricCategory
    let value: Double?
    let formattedValue: String
    let unit: String?
    let supported: Bool

    init(id: String, value: Double?, unit: String? = nil) {
        self.id = id
        displayName = ScanDisplayNameFormatter.displayName(for: id.components(separatedBy: ".").last ?? id)
        category = ScanMetricCategory.inferred(for: id)
        self.value = value
        self.unit = unit ?? ScanResultValueFormatter.inferredUnit(for: id)
        supported = value != nil
        formattedValue = ScanResultValueFormatter.metric(
            value: value,
            id: id,
            unit: self.unit,
            supported: supported
        )
    }

    var metric: NormalizedScanMetric {
        NormalizedScanMetric(
            id: id,
            displayName: displayName,
            category: category,
            value: value.map(ScanJSONValue.number),
            formattedValue: formattedValue,
            unit: unit,
            points: nil,
            rank: nil,
            supported: supported,
            unsupportedReason: nil,
            details: [],
            interpretation: nil
        )
    }
}

struct NormalizedScanMetric: Codable, Hashable, Identifiable, Sendable {
    let id: String
    let displayName: String
    let category: ScanMetricCategory
    let value: ScanJSONValue?
    let formattedValue: String
    let unit: String?
    let points: Double?
    let rank: Int?
    let supported: Bool
    let unsupportedReason: String?
    let details: [NormalizedScanMetric]
    let interpretation: String?

    static func metrics(
        from object: [String: ScanJSONValue],
        category: ScanMetricCategory,
        path: String
    ) -> [NormalizedScanMetric] {
        object.keys.sorted().compactMap { key in
            guard let rawValue = object[key], !rawValue.isScanPlaceholder else { return nil }
            let metricPath = path.isEmpty ? key : "\(path).\(key)"
            let nested = rawValue.objectValue.map {
                metrics(from: $0, category: category, path: metricPath)
            } ?? []
            let formatted = rawValue.displayString
                ?? (nested.isEmpty ? nil : nested.map { "\($0.displayName): \($0.formattedValue)" }.joined(separator: ", "))

            guard let formatted, !formatted.isEmpty else { return nil }
            return NormalizedScanMetric(
                id: key,
                displayName: ScanDisplayNameFormatter.displayName(for: key),
                category: category,
                value: rawValue.objectValue == nil ? rawValue : nil,
                formattedValue: formatted,
                unit: ScanResultValueFormatter.inferredUnit(for: key),
                points: nil,
                rank: nil,
                supported: true,
                unsupportedReason: nil,
                details: nested,
                interpretation: rawValue.objectValue?["interpretation"]?.stringValue
                    ?? rawValue.objectValue?["description"]?.stringValue
            )
        }
    }
}

struct FrontProfileAnalysis: Codable, Hashable, Sendable {
    let face: [NormalizedScanMetric]
    let eyes: [NormalizedScanMetric]
    let lips: [NormalizedScanMetric]
    let jawArea: [NormalizedScanMetric]
    let additionalSections: [String: [NormalizedScanMetric]]

    init(object: [String: ScanJSONValue]) {
        face = NormalizedScanMetric.metrics(from: object["face"]?.objectValue ?? [:], category: .harmony, path: "front_profile.face")
        eyes = NormalizedScanMetric.metrics(from: object["eyes"]?.objectValue ?? [:], category: .eyes, path: "front_profile.eyes")
        lips = NormalizedScanMetric.metrics(from: object["lips"]?.objectValue ?? [:], category: .lips, path: "front_profile.lips")
        jawArea = NormalizedScanMetric.metrics(
            from: object["jaw_area"]?.objectValue ?? object["jawArea"]?.objectValue ?? [:],
            category: .jaw,
            path: "front_profile.jaw_area"
        )

        let known = Set(["face", "eyes", "lips", "jaw_area", "jawArea"])
        additionalSections = object.reduce(into: [:]) { result, entry in
            guard !known.contains(entry.key), let section = entry.value.objectValue else { return }
            result[entry.key] = NormalizedScanMetric.metrics(
                from: section,
                category: ScanMetricCategory.inferred(for: entry.key),
                path: "front_profile.\(entry.key)"
            )
        }
    }

    var allMetrics: [NormalizedScanMetric] {
        face + eyes + lips + jawArea + additionalSections.keys.sorted().flatMap { additionalSections[$0] ?? [] }
    }
}

struct SideProfileAnalysis: Codable, Hashable, Sendable {
    let face: [NormalizedScanMetric]
    let nose: [NormalizedScanMetric]
    let additionalSections: [String: [NormalizedScanMetric]]

    init(object: [String: ScanJSONValue]) {
        face = NormalizedScanMetric.metrics(from: object["face"]?.objectValue ?? [:], category: .sideProfile, path: "side_profile.face")
        nose = NormalizedScanMetric.metrics(from: object["nose"]?.objectValue ?? [:], category: .sideProfile, path: "side_profile.nose")
        let known = Set(["face", "nose"])
        additionalSections = object.reduce(into: [:]) { result, entry in
            guard !known.contains(entry.key), let section = entry.value.objectValue else { return }
            result[entry.key] = NormalizedScanMetric.metrics(from: section, category: .sideProfile, path: "side_profile.\(entry.key)")
        }
    }

    var allMetrics: [NormalizedScanMetric] {
        face + nose + additionalSections.keys.sorted().flatMap { additionalSections[$0] ?? [] }
    }
}

struct ColourAnalysis: Codable, Hashable, Sendable {
    let contrast: String?
    let skinSaturation: String?
    let seasonalColour: String?
    let hairColour: String?
    let skinTone: String?
    let undertone: String?
    let eyeColour: String?
    let samples: [String: [Double]]

    init(object: [String: ScanJSONValue]) {
        contrast = ScanNormalization.string(in: object, keys: ["contrast"])
        skinSaturation = ScanNormalization.string(in: object, keys: ["skin_saturation", "skinSaturation", "saturation"])
        seasonalColour = ScanNormalization.string(in: object, keys: ["seasonal_colour", "seasonal_color", "season", "seasonalColour"])
        hairColour = ScanNormalization.string(in: object, keys: ["Hair colour", "hair_colour", "hair_color", "hairColour", "hairColor", "hair"])
        skinTone = ScanNormalization.string(in: object, keys: ["skin_tone", "skinTone"])
        undertone = ScanNormalization.string(in: object, keys: ["undertone"])
        eyeColour = ScanNormalization.string(in: object, keys: ["eye_colour", "eye_color", "eyeColour", "eyeColor"])
        samples = (object["samples"]?.objectValue ?? [:]).reduce(into: [:]) { result, entry in
            let values = entry.value.arrayValue?.compactMap(\.numberValue) ?? []
            if !values.isEmpty { result[entry.key] = values }
        }
    }

    var metrics: [NormalizedScanMetric] {
        let values: [(String, String?)] = [
            ("contrast", contrast),
            ("skin_saturation", skinSaturation),
            ("seasonal_colour", seasonalColour),
            ("hair_colour", hairColour),
            ("skin_tone", skinTone),
            ("undertone", undertone),
            ("eye_colour", eyeColour)
        ]
        return values.compactMap { id, value in
            guard let value else { return nil }
            return NormalizedScanMetric(
                id: id,
                displayName: ScanDisplayNameFormatter.displayName(for: id),
                category: .colouring,
                value: .string(value),
                formattedValue: value,
                unit: nil,
                points: nil,
                rank: nil,
                supported: true,
                unsupportedReason: nil,
                details: [],
                interpretation: nil
            )
        }
    }
}

struct DimorphismSubscores: Codable, Hashable, Sendable {
    let eyebrowTilt: Double?
    let lowerThirdDominance: Double?
    let browHeightEyeDistance: Double?
    let eyeHeightWidth: Double?
    let eyebrowThickness: Double?
    let noseWidthRatio: Double?
    let palpebralFissureLength: Double?

    init(object: [String: ScanJSONValue]) {
        eyebrowTilt = ScanNormalization.number(object["eyebrow_tilt"], path: "subscores.dimorphism.eyebrow_tilt")
        lowerThirdDominance = ScanNormalization.number(object["lower_third_dominance"], path: "subscores.dimorphism.lower_third_dominance")
        browHeightEyeDistance = ScanNormalization.number(object["brow_height_eye_distance"], path: "subscores.dimorphism.brow_height_eye_distance")
        eyeHeightWidth = ScanNormalization.number(object["eye_height_width"], path: "subscores.dimorphism.eye_height_width")
        eyebrowThickness = ScanNormalization.number(object["eyebrow_thickness"], path: "subscores.dimorphism.eyebrow_thickness")
        noseWidthRatio = ScanNormalization.number(object["nose_width_ratio"], path: "subscores.dimorphism.nose_width_ratio")
        palpebralFissureLength = ScanNormalization.number(object["palpebral_fissure_length"], path: "subscores.dimorphism.palpebral_fissure_length")
    }

    var metrics: [NormalizedScanMetric] {
        let values: [(String, Double?)] = [
            ("eyebrow_tilt", eyebrowTilt),
            ("lower_third_dominance", lowerThirdDominance),
            ("brow_height_eye_distance", browHeightEyeDistance),
            ("eye_height_width", eyeHeightWidth),
            ("eyebrow_thickness", eyebrowThickness),
            ("nose_width_ratio", noseWidthRatio),
            ("palpebral_fissure_length", palpebralFissureLength)
        ]
        return values.compactMap { id, value in
            guard let value else { return nil }
            return NormalizedScanMetric(
                id: "dimorphism_\(id)",
                displayName: ScanDisplayNameFormatter.displayName(for: id),
                category: .landmarkScoring,
                value: .number(value),
                formattedValue: ScanResultValueFormatter.raw(value),
                unit: nil,
                points: nil,
                rank: nil,
                supported: true,
                unsupportedReason: nil,
                details: [],
                interpretation: nil
            )
        }
    }
}

struct HarmonyMetadata: Codable, Hashable, Sendable {
    let maxPoints: Double?
    let totalPoints: Double?
    let rankedRatioCount: Int?
    let minPoints: Double?
    let geometryVersion: String?
    let genderProfile: String?

    init(object: [String: ScanJSONValue]) {
        maxPoints = ScanNormalization.number(object["max_points"], path: "harmony_details.max_points")
        totalPoints = ScanNormalization.number(object["total_points"], path: "harmony_details.total_points")
        rankedRatioCount = ScanNormalization.integer(object["ranked_ratio_count"], path: "harmony_details.ranked_ratio_count")
        minPoints = ScanNormalization.number(object["min_points"], path: "harmony_details.min_points")
        geometryVersion = object["geometry_version"]?.stringValue
        genderProfile = object["gender_profile"]?.stringValue
    }
}

struct ScanAnalysisMetadata: Codable, Hashable, Sendable {
    let landmarksUsed: Bool?
    let pipelineVersion: String?

    init(object: [String: ScanJSONValue]) {
        landmarksUsed = object["landmarks_used"]?.boolValue
        pipelineVersion = object["pipeline_version"]?.stringValue
    }
}

struct ScanResult: Codable, Hashable, Sendable {
    let scores: ScanScoreSummary
    let landmarkAnalysis: LandmarkAnalysisResult
    let landmarkScores: LandmarkCategoryScores
    let ratioRankings: [RatioRanking]
    let facialRatios: [FacialRatio]
    let frontProfile: FrontProfileAnalysis
    let sideProfile: SideProfileAnalysis
    let colouring: ColourAnalysis
    let dimorphismSubscores: DimorphismSubscores
    let harmonyMetadata: HarmonyMetadata
    let analysisMetadata: ScanAnalysisMetadata
    let classifications: [NormalizedScanMetric]
    let skinDetails: [NormalizedScanMetric]
    let recommendations: [String]
    let rawData: [String: ScanJSONValue]
    let rawRoot: [String: ScanJSONValue]

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: DynamicCodingKey.self)
        let root = container.allKeys.reduce(into: [String: ScanJSONValue]()) { values, key in
            values[key.stringValue] = (try? container.decode(ScanJSONValue.self, forKey: key)) ?? .null
        }
        self.init(rawObject: root)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: DynamicCodingKey.self)
        let values = rawRoot.isEmpty ? rawData : rawRoot
        for (key, value) in values {
            try container.encode(value, forKey: .required(key))
        }
    }

    init(rawObject: [String: ScanJSONValue]) {
        let roots = ScanNormalization.resolveRoots(rawObject)
        let data = roots.data
        let outer = roots.outer
        let regular = ScanNormalization.preferredObject(
            primary: outer,
            keys: ["regular_ratings"],
            fallbackObjects: [outer],
            fallbackKeys: ["model_ratings"],
            path: "regular_ratings"
        )
        let regularFace = regular["face"]?.objectValue ?? [:]

        let scoreObject = ScanNormalization.preferredObject(
            primary: data,
            keys: ["Scores", "scores"],
            fallbackObjects: [regularFace, regular],
            fallbackKeys: ["scores", "Scores"],
            path: "Scores"
        )
        let combined = outer["combined_rating"]?.objectValue ?? [:]
        // The backend serializes the image-model scores without clamping them, so a
        // model answer outside 0–100 is pinned here before any UI or routine uses it.
        let score = ScanNormalization.clampedScore
        scores = ScanScoreSummary(
            combinedOverall: score(ScanNormalization.number(combined["overall"], path: "combined_rating.overall")),
            combinedSummary: combined["summary"]?.stringValue,
            regularOverall: score(ScanNormalization.number(in: scoreObject, keys: ["overall", "Overall"], path: "Scores.overall")
                ?? ScanNormalization.number(regular["overall"], path: "regular_ratings.overall")),
            potential: score(ScanNormalization.number(in: scoreObject, keys: ["potential", "Potential"], path: "Scores.potential")),
            eyes: score(ScanNormalization.number(in: scoreObject, keys: ["eyes", "Eyes"], path: "Scores.eyes")),
            jaw: score(ScanNormalization.number(in: scoreObject, keys: ["jaw", "Jaw"], path: "Scores.jaw")),
            sideProfile: score(ScanNormalization.number(in: scoreObject, keys: ["side_profile", "sideProfile", "side", "Side"], path: "Scores.side_profile")),
            skin: score(ScanNormalization.number(in: scoreObject, keys: ["skin", "Skin", "skin_score", "skinScore"], path: "Scores.skin"))
        )

        let outerLandmarkObject = outer["landmark_ratings"]?.objectValue
            ?? outer["landmarkRatings"]?.objectValue
            ?? outer["landmark_scores"]?.objectValue
            ?? outer["landmarkScores"]?.objectValue
            ?? [:]
        let landmarkObject = ScanNormalization.preferredObject(
            primary: data,
            keys: ["landmark_ratings", "landmarkRatings", "landmark_scores", "landmarkScores"],
            fallbackObjects: [outer],
            fallbackKeys: ["landmark_ratings", "landmarkRatings", "landmark_scores", "landmarkScores"],
            path: "landmark_scores"
        )
        var structuredLandmarkObject = ScanNormalization.preferredObject(
            primary: data,
            keys: ["landmark_analysis", "landmarkAnalysis", "landmark_analysis_result", "landmarkAnalysisResult"],
            fallbackObjects: [outer],
            fallbackKeys: ["landmark_analysis", "landmarkAnalysis", "landmark_analysis_result", "landmarkAnalysisResult"],
            path: "landmark_analysis"
        )
        if structuredLandmarkObject.isEmpty,
           landmarkObject["categories"]?.objectValue != nil {
            structuredLandmarkObject = landmarkObject
        }
        if structuredLandmarkObject.isEmpty,
           data["categories"]?.objectValue != nil {
            structuredLandmarkObject = data
        }
        for key in ["scoring_version", "scoringVersion", "calibration_version", "calibrationVersion"]
        where structuredLandmarkObject[key] == nil {
            structuredLandmarkObject[key] = data[key] ?? outer[key]
        }
        let qualityFallback = ScanNormalization.preferredObject(
            primary: data,
            keys: ["quality", "image_quality", "imageQuality"],
            fallbackObjects: [outer],
            fallbackKeys: ["quality", "image_quality", "imageQuality"],
            path: "quality"
        )
        landmarkAnalysis = LandmarkAnalysisResult(
            structuredObject: structuredLandmarkObject,
            legacyObject: landmarkObject,
            qualityFallback: qualityFallback
        )
        landmarkScores = LandmarkCategoryScores(analysis: landmarkAnalysis)

        let ratioObject = ScanNormalization.preferredObject(
            primary: data,
            keys: ["ratios"],
            fallbackObjects: [outer],
            fallbackKeys: ["ratios"],
            path: "ratios"
        )
        facialRatios = ScanNormalization.flattenRatios(ratioObject)

        let rankingObject = ScanNormalization.preferredObject(
            primary: data,
            keys: ["ratio_rankings", "ratioRankings"],
            fallbackObjects: [outerLandmarkObject, outer],
            fallbackKeys: ["ratio_rankings", "ratioRankings"],
            path: "ratio_rankings"
        )
        ratioRankings = rankingObject.keys.sorted().compactMap { key in
            guard let object = rankingObject[key]?.objectValue else {
                ScanDecodingDiagnostics.typeFailure(path: "ratio_rankings.\(key)", expected: "object", actual: rankingObject[key])
                return nil
            }
            return RatioRanking(id: key, object: object, path: "ratio_rankings.\(key)")
        }

        let frontObject = ScanNormalization.preferredObject(
            primary: data,
            keys: ["front_profile", "frontProfile"],
            fallbackObjects: [regularFace],
            fallbackKeys: ["front_profile", "frontProfile"],
            path: "front_profile"
        )
        frontProfile = FrontProfileAnalysis(object: frontObject)

        let sideObject = ScanNormalization.preferredObject(
            primary: data,
            keys: ["side_profile", "sideProfile"],
            fallbackObjects: [regularFace],
            fallbackKeys: ["side_profile", "sideProfile"],
            path: "side_profile"
        )
        sideProfile = SideProfileAnalysis(object: sideObject)

        var colouringObject = ScanNormalization.preferredObject(
            primary: data,
            keys: ["colouring", "coloring"],
            fallbackObjects: [],
            fallbackKeys: [],
            path: "colouring"
        )
        if colouringObject.isEmpty {
            let jsonData = data["json_data"]?.objectValue ?? [:]
            colouringObject = jsonData["colouring"]?.objectValue ?? jsonData["coloring"]?.objectValue ?? [:]
        }
        colouring = ColourAnalysis(object: colouringObject)

        let harmonyObject = ScanNormalization.preferredObject(
            primary: data,
            keys: ["harmony_details", "harmonyDetails"],
            fallbackObjects: [outerLandmarkObject, outer],
            fallbackKeys: ["harmony_details", "harmonyDetails"],
            path: "harmony_details"
        )
        harmonyMetadata = HarmonyMetadata(object: harmonyObject)

        let subscoresObject = ScanNormalization.preferredObject(
            primary: data,
            keys: ["subscores"],
            fallbackObjects: [outerLandmarkObject, outer],
            fallbackKeys: ["subscores"],
            path: "subscores"
        )
        dimorphismSubscores = DimorphismSubscores(object: subscoresObject["dimorphism"]?.objectValue ?? [:])
        analysisMetadata = ScanAnalysisMetadata(object: outer["metadata"]?.objectValue ?? [:])

        let classificationObject = ScanNormalization.preferredObject(
            primary: data,
            keys: ["classifications"],
            fallbackObjects: [outer],
            fallbackKeys: ["classifications"],
            path: "classifications"
        )
        classifications = NormalizedScanMetric.metrics(from: classificationObject, category: .jaw, path: "classifications")

        let skinObject = ScanNormalization.preferredObject(
            primary: data,
            keys: ["skin", "Skin", "SkinAttributes"],
            fallbackObjects: [regular],
            fallbackKeys: ["skin", "Skin"],
            path: "skin"
        )
        skinDetails = NormalizedScanMetric.metrics(from: skinObject, category: .skin, path: "skin")

        let recommendationValue = ScanNormalization.preferredValue(
            primary: data,
            keys: ["recommendations"],
            fallbackObjects: [regular],
            fallbackKeys: ["recommendations"]
        )
        recommendations = recommendationValue?.arrayValue?.compactMap(\.stringValue) ?? []
        rawData = data
        rawRoot = rawObject

        ScanDecodingDiagnostics.validate(result: self, sourceData: data, rankings: rankingObject)
        ScanDecodingDiagnostics.logUnknownTopLevelKeys(root: outer, data: data)
    }

    var allMetrics: [NormalizedScanMetric] {
        scores.availableScores
            + landmarkScores.metrics
            + ratioRankings.map(\.metric)
            + facialRatios.map(\.metric)
            + frontProfile.allMetrics
            + sideProfile.allMetrics
            + colouring.metrics
            + dimorphismSubscores.metrics
            + classifications
            + skinDetails
    }

    func metrics(for category: ScanMetricCategory) -> [NormalizedScanMetric] {
        var seen = Set<String>()
        return allMetrics.filter { metric in
            guard metric.category == category else { return false }
            let identity = "\(metric.category.rawValue):\(metric.id)"
            return seen.insert(identity).inserted
        }
    }
}

enum ScanDisplayNameFormatter {
    private static let specialNames: [String: String] = [
        "fwhr": "Facial Width-to-Height Ratio",
        "fwh_r": "Facial Width-to-Height Ratio",
        "chin_to_philtrum_ratio": "Chin-to-Philtrum Ratio",
        "philtrum_chin_ratio": "Philtrum-to-Chin Ratio",
        "deviation_iaa_to_jfa": "IAA-to-Jaw Angle Deviation",
        "jaw_frontal_angle": "Jaw Frontal Angle",
        "facial_convexity_angle": "Facial Convexity Angle",
        "facialconvexityangle": "Facial Convexity Angle",
        "landmark_overall": "Landmark Overall",
        "side_profile": "Side Profile",
        "cupids_bow_angle": "Cupid's Bow Angle",
        "cupids_bow_angle_deg": "Cupid's Bow Angle",
        "central_cupids_bow_angle": "Central Cupid's Bow Angle",
        "cupids_bow_depth": "Cupid's Bow Depth",
        "eyebrow_low_setedness": "Eyebrow Low-Setness"
    ]

    static func displayName(for rawKey: String) -> String {
        let normalized = rawKey
            .replacingOccurrences(of: ".", with: "_")
            .replacingOccurrences(of: " / ", with: "_")
            .replacingOccurrences(of: "/", with: "_")
        let lookup = normalized
            .replacingOccurrences(of: "-", with: "_")
            .lowercased()
        if let special = specialNames[lookup] { return special }

        let snake = normalized
            .replacingOccurrences(of: "([a-z0-9])([A-Z])", with: "$1_$2", options: .regularExpression)
            .replacingOccurrences(of: "-", with: "_")
        return snake
            .split(separator: "_")
            .map { token in
                let value = token.lowercased()
                if value == "iaa" || value == "jfa" || value == "rgb" { return value.uppercased() }
                return value.prefix(1).uppercased() + value.dropFirst()
            }
            .joined(separator: " ")
    }
}

enum ScanResultValueFormatter {
    static func percentage(_ value: Double) -> String { "\(raw(value))%" }
    static func degrees(_ value: Double) -> String { "\(raw(value))°" }
    static func ratio(_ value: Double) -> String { raw(value, maximumFractionDigits: 3) }
    static func score(_ value: Double) -> String { "\(raw(value, maximumFractionDigits: 1))/100" }

    static func raw(_ value: Double, maximumFractionDigits: Int = 2) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = maximumFractionDigits
        return formatter.string(from: NSNumber(value: value)) ?? String(value)
    }

    static func metric(value: Double?, id: String, unit: String?, supported: Bool) -> String {
        guard supported else { return "Unavailable" }
        guard let value else { return "Unavailable" }
        let normalizedUnit = unit?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
        if normalizedUnit == "%" || normalizedUnit.contains("percent") { return percentage(value) }
        if normalizedUnit.contains("degree") || normalizedUnit == "°" { return degrees(value) }
        if id.lowercased().contains("ratio") || id.lowercased().contains("fwhr") { return ratio(value) }
        return raw(value)
    }

    static func inferredUnit(for id: String) -> String? {
        let key = id.lowercased()
        if key.contains("percent") || key.contains("proportion") || key.contains("separation") || key == "facial_thirds" || key.contains("bitemporal") {
            return "%"
        }
        if key.contains("angle") || key.contains("tilt") || key.contains("slope") || key.contains("deviation") {
            return "degrees"
        }
        return nil
    }
}

private enum ScanNormalization {
    struct Roots {
        let outer: [String: ScanJSONValue]
        let data: [String: ScanJSONValue]
    }

    static func resolveRoots(_ root: [String: ScanJSONValue]) -> Roots {
        if let firstData = root["data"]?.objectValue {
            if let nestedData = firstData["data"]?.objectValue, looksLikeAnalysisData(nestedData) {
                return Roots(outer: firstData, data: nestedData)
            }
            if looksLikeAnalysisData(firstData) {
                return Roots(outer: root, data: firstData)
            }
        }
        return Roots(outer: root, data: root)
    }

    static func looksLikeAnalysisData(_ object: [String: ScanJSONValue]) -> Bool {
        [
            "Scores", "scores", "front_profile", "frontProfile", "side_profile", "sideProfile",
            "ratio_rankings", "ratios", "landmark_ratings", "landmarkRatings", "landmark_scores", "landmarkScores",
            "landmark_analysis", "landmarkAnalysis", "categories"
        ]
            .contains { object[$0] != nil }
    }

    static func preferredValue(
        primary: [String: ScanJSONValue],
        keys: [String],
        fallbackObjects: [[String: ScanJSONValue]],
        fallbackKeys: [String]
    ) -> ScanJSONValue? {
        for key in keys where primary[key] != nil { return primary[key] }
        for object in fallbackObjects {
            for key in fallbackKeys where object[key] != nil { return object[key] }
        }
        return nil
    }

    static func preferredObject(
        primary: [String: ScanJSONValue],
        keys: [String],
        fallbackObjects: [[String: ScanJSONValue]],
        fallbackKeys: [String],
        path: String
    ) -> [String: ScanJSONValue] {
        if let value = preferredValue(primary: primary, keys: keys, fallbackObjects: [], fallbackKeys: []) {
            guard let object = value.objectValue else {
                ScanDecodingDiagnostics.typeFailure(path: path, expected: "object", actual: value)
                return [:]
            }
            return object
        }
        if let value = preferredValue(primary: [:], keys: [], fallbackObjects: fallbackObjects, fallbackKeys: fallbackKeys) {
            guard let object = value.objectValue else {
                ScanDecodingDiagnostics.typeFailure(path: path, expected: "object", actual: value)
                return [:]
            }
            return object
        }
        return [:]
    }

    static func string(in object: [String: ScanJSONValue], keys: [String]) -> String? {
        keys.lazy.compactMap { object[$0]?.stringValue }.first
    }

    static func number(in object: [String: ScanJSONValue], keys: [String], path: String) -> Double? {
        for key in keys where object[key] != nil {
            return number(object[key], path: path)
        }
        return nil
    }

    static func number(_ value: ScanJSONValue?, path: String) -> Double? {
        guard let value else { return nil }
        if case .null = value { return nil }
        if let number = value.numberValue, number.isFinite { return number }
        let text = value.stringValue?.lowercased()
        if text == "n/a" || text == "na" || text == "null" || text == "unavailable" { return nil }
        ScanDecodingDiagnostics.typeFailure(path: path, expected: "number", actual: value)
        return nil
    }

    static func clampedScore(_ value: Double?) -> Double? {
        value.map { min(max($0, 0), 100) }
    }

    static func integer(_ value: ScanJSONValue?, path: String) -> Int? {
        guard let number = number(value, path: path), number.rounded() == number else { return nil }
        return Int(number)
    }

    static func flattenRatios(_ object: [String: ScanJSONValue], prefix: String = "") -> [FacialRatio] {
        object.keys.sorted().flatMap { key -> [FacialRatio] in
            guard let rawValue = object[key] else { return [] }
            let id = prefix.isEmpty ? key : "\(prefix).\(key)"
            if let nested = rawValue.objectValue { return flattenRatios(nested, prefix: id) }
            let value = number(rawValue, path: "ratios.\(id)")
            return value == nil ? [] : [FacialRatio(id: id, value: value)]
        }
    }
}

private extension ScanMetricCategory {
    static func inferred(for id: String) -> ScanMetricCategory {
        let key = id.lowercased()
        if key.contains("eye") || key.contains("brow") || key.contains("canthal") || key.contains("palpebral") || key.contains("intercanthal") { return .eyes }
        if key.contains("lip") || key.contains("mouth") || key.contains("cupid") || key.contains("philtrum") { return .lips }
        if key.contains("facialconvexity")
            || key.contains("facial_convexity")
            || key.contains("nose_tip")
            || key.contains("ramus")
            || key.contains("chin_projection")
            || key.contains("gonial_angle")
            || key.contains("jaw_slope") {
            return .sideProfile
        }
        if key.contains("jaw") || key.contains("chin") || key.contains("bigonial") || key.contains("gonial") || key.contains("bitemporal") || key.contains("lower_third") { return .jaw }
        if key.contains("colour") || key.contains("color") || key.contains("undertone") || key.contains("skin_tone") { return .colouring }
        return .harmony
    }
}

extension ScanJSONValue {
    /// The backend writes `"N/A"` (or null) when a measurement declined to produce a
    /// value, e.g. `cheekbones` or `facial_symmetry`. Those are absent results, not labels.
    var isScanPlaceholder: Bool {
        switch self {
        case .null:
            return true
        case .string(let value):
            let normalized = value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            return normalized.isEmpty || normalized == "n/a" || normalized == "na" || normalized == "none" || normalized == "null"
        default:
            return false
        }
    }
}

private extension ScanJSONValue {
    var boolValue: Bool? {
        switch self {
        case .bool(let value): value
        case .number(let value): value != 0
        case .string(let value):
            switch value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
            case "true", "yes", "1": true
            case "false", "no", "0": false
            default: nil
            }
        default: nil
        }
    }
}

private enum ScanDecodingDiagnostics {
    static func typeFailure(path: String, expected: String, actual: ScanJSONValue?) {
        #if DEBUG && SCAN_DECODING_VERBOSE
        print("[ScanResult] Type conversion failed at \(path); expected \(expected), received \(String(describing: actual)).")
        #endif
    }

    static func logUnknownTopLevelKeys(root: [String: ScanJSONValue], data: [String: ScanJSONValue]) {
        #if DEBUG && SCAN_DECODING_VERBOSE
        let knownRoot = Set(["status", "success", "scan_id", "scanId", "uid", "email", "subscription", "retry_after_seconds", "error", "meta", "data", "combined_rating", "landmark_ratings", "landmarkRatings", "landmark_scores", "landmarkScores", "landmark_analysis", "landmarkAnalysis", "landmark_analysis_result", "landmarkAnalysisResult", "quality", "image_quality", "imageQuality", "ratios", "classifications", "regular_ratings", "model_ratings", "metadata"])
        let knownData = Set(["Scores", "scores", "front_profile", "frontProfile", "side_profile", "sideProfile", "colouring", "coloring", "landmark_ratings", "landmarkRatings", "landmark_scores", "landmarkScores", "landmark_analysis", "landmarkAnalysis", "landmark_analysis_result", "landmarkAnalysisResult", "categories", "quality", "image_quality", "imageQuality", "scoring_version", "scoringVersion", "calibration_version", "calibrationVersion", "ratio_rankings", "ratioRankings", "ratios", "harmony_details", "harmonyDetails", "subscores", "classifications", "skin", "Skin", "SkinAttributes", "recommendations", "json_data", "Acne_level", "acne_level", "acneLevel", "Skin_features", "skin_features", "skinFeatures", "overallScore", "overall_score", "overall"])
        let unknownRoot = Set(root.keys).subtracting(knownRoot)
        let unknownData = Set(data.keys).subtracting(knownData)
        if !unknownRoot.isEmpty { print("[ScanResult] Unknown response keys: \(unknownRoot.sorted().joined(separator: ", "))") }
        if !unknownData.isEmpty { print("[ScanResult] Unknown analysis data keys: \(unknownData.sorted().joined(separator: ", "))") }
        #endif
    }

    static func validate(
        result: ScanResult,
        sourceData: [String: ScanJSONValue],
        rankings: [String: ScanJSONValue]
    ) {
        #if DEBUG && SCAN_DECODING_VERBOSE
        let sourceScores = sourceData["Scores"]?.objectValue ?? sourceData["scores"]?.objectValue ?? [:]
        if sourceScores.values.contains(where: { $0.numberValue != nil }) {
            assert(result.scores.availableScores.isEmpty == false, "Backend headline scores were silently discarded during normalization.")
        }
        let supportedSourceCount = rankings.values.compactMap(\.objectValue).filter { $0["supported"]?.boolValue == true }.count
        let supportedResultCount = result.ratioRankings.filter(\.supported).count
        assert(supportedSourceCount == supportedResultCount, "Supported ratio rankings were silently discarded during normalization.")

        let normalizedDataBranches = Set(["Scores", "scores", "front_profile", "frontProfile", "side_profile", "sideProfile", "colouring", "coloring", "landmark_ratings", "landmarkRatings", "landmark_analysis", "landmarkAnalysis", "landmark_analysis_result", "landmarkAnalysisResult", "quality", "image_quality", "imageQuality", "ratio_rankings", "ratioRankings", "ratios", "harmony_details", "harmonyDetails", "subscores", "classifications", "skin", "Skin", "SkinAttributes", "recommendations"])
        for key in sourceData.keys where normalizedDataBranches.contains(key) {
            let reached: Bool
            switch key {
            case "Scores", "scores": reached = !result.scores.availableScores.isEmpty
            case "front_profile", "frontProfile": reached = !result.frontProfile.allMetrics.isEmpty
            case "side_profile", "sideProfile": reached = !result.sideProfile.allMetrics.isEmpty
            case "colouring", "coloring": reached = !result.colouring.metrics.isEmpty || !result.colouring.samples.isEmpty
            case "landmark_ratings", "landmarkRatings": reached = !result.landmarkScores.metrics.isEmpty
            case "landmark_analysis", "landmarkAnalysis", "landmark_analysis_result", "landmarkAnalysisResult":
                reached = !result.landmarkAnalysis.categories.isEmpty || result.landmarkAnalysis.overall.score != nil
            case "quality", "image_quality", "imageQuality":
                reached = !result.landmarkAnalysis.quality.warnings.isEmpty
                    || result.landmarkAnalysis.quality.faceVisibility != nil
                    || result.landmarkAnalysis.quality.blurScore != nil
            case "ratio_rankings", "ratioRankings": reached = !result.ratioRankings.isEmpty
            case "ratios": reached = !result.facialRatios.isEmpty
            case "harmony_details", "harmonyDetails": reached = result.harmonyMetadata.totalPoints != nil || result.harmonyMetadata.geometryVersion != nil
            case "subscores": reached = !result.dimorphismSubscores.metrics.isEmpty
            case "classifications": reached = !result.classifications.isEmpty
            case "skin", "Skin", "SkinAttributes": reached = !result.skinDetails.isEmpty || sourceData[key]?.objectValue?.isEmpty == true
            case "recommendations": reached = !result.recommendations.isEmpty || sourceData[key]?.arrayValue?.isEmpty == true
            default: reached = true
            }
            if !reached { print("[ScanResult] Supported backend branch did not reach the normalized model: \(key)") }
        }
        #endif
    }
}

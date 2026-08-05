//
//  FacialScoringPresentation.swift
//  AIscend
//

import Foundation

enum ScoringBand: String, CaseIterable, Hashable, Sendable {
    case exceptional = "Exceptional"
    case high = "High"
    case aboveAverage = "Above average"
    case average = "Average"
    case belowAverage = "Below average"
    case low = "Low"

    static func band(for score: Double) -> ScoringBand {
        switch score {
        case 90...: .exceptional
        case 80...: .high
        case 70...: .aboveAverage
        case 55...: .average
        case 40...: .belowAverage
        default: .low
        }
    }

    var accessibilityDescription: String {
        "Qualitative score band: \(rawValue)"
    }
}

enum ConfidenceBand: String, Hashable, Sendable {
    case high = "High confidence"
    case moderate = "Moderate confidence"
    case low = "Low confidence"

    static func band(for confidence: Double?) -> ConfidenceBand? {
        guard let confidence, confidence.isFinite else { return nil }
        if confidence >= 0.85 { return .high }
        if confidence >= 0.65 { return .moderate }
        return .low
    }
}

enum LandmarkScoreDisplay {
    static func score(_ value: Double?) -> String? {
        guard let value, value.isFinite else { return nil }
        return "\(Int(min(max(value, 0), 100).rounded()))"
    }

    static func confidence(_ value: Double?) -> String? {
        ConfidenceBand.band(for: value)?.rawValue
    }

    static func profile(_ value: String?) -> String? {
        guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else {
            return nil
        }
        return ScanDisplayNameFormatter.displayName(for: value)
    }
}

struct LandmarkMetricDisplay: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let result: MetricResult

    var score: Double? { result.displayScore }
    var formattedScore: String { LandmarkScoreDisplay.score(score) ?? "Not available" }
    var confidenceLabel: String? { LandmarkScoreDisplay.confidence(result.confidence) }

    var rawMeasurement: String? {
        guard result.valid, let value = result.rawValue else { return nil }
        guard let unit = result.rawUnit?.trimmingCharacters(in: .whitespacesAndNewlines), !unit.isEmpty else {
            return nil
        }
        let normalized = unit.lowercased()
        if normalized == "%" || normalized.contains("percent") {
            let percent = abs(value) <= 1 ? value * 100 : value
            return "Measured difference: \(ScanResultValueFormatter.percentage(percent))"
        }
        if normalized == "°" || normalized.contains("degree") {
            return "Angle: \(ScanResultValueFormatter.degrees(value))"
        }
        if normalized.contains("ratio") {
            return "Ratio: \(ScanResultValueFormatter.ratio(value))"
        }
        return nil
    }
}

struct LandmarkScoreMetric: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let score: Double?
    let explanation: String
    let confidence: Double?
    let hasResult: Bool
    let valid: Bool
    let profile: String?
    let metrics: [LandmarkMetricDisplay]
    let warnings: [String]
    let isLegacy: Bool
    let isProvisional: Bool

    var band: ScoringBand? { score.map(ScoringBand.band(for:)) }
    var confidenceLabel: String? { LandmarkScoreDisplay.confidence(confidence) }
    var formattedScore: String? { LandmarkScoreDisplay.score(score) }
    var formattedProfile: String? { LandmarkScoreDisplay.profile(profile) }
    var isAvailable: Bool { valid && score != nil }

    var accessibilitySummary: String {
        var parts = [title]
        if let formattedScore {
            parts.append("score \(formattedScore) out of 100")
        } else {
            parts.append(hasResult && !valid ? "unable to calculate, retake scan" : "score not available")
        }
        if let confidenceLabel { parts.append(confidenceLabel) }
        parts.append(explanation)
        return parts.joined(separator: ". ")
    }
}

struct DimorphismMetric: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let score: Double

    var formattedScore: String { ScanResultValueFormatter.score(score) }
}

enum RatioDisplayCategory: String, CaseIterable, Identifiable, Hashable, Sendable {
    case eyesBrows
    case jawLowerFace
    case facialProportions
    case noseMidface
    case lipsMouth
    case faceWidthStructure
    case other

    var id: String { rawValue }

    var title: String {
        switch self {
        case .eyesBrows: "Eyes & Brows"
        case .jawLowerFace: "Jaw & Lower Face"
        case .facialProportions: "Facial Proportions"
        case .noseMidface: "Nose & Midface"
        case .lipsMouth: "Lips & Mouth"
        case .faceWidthStructure: "Face Width & Structure"
        case .other: "Other"
        }
    }

    static func category(for metricID: String) -> RatioDisplayCategory {
        let key = metricID.lowercased()
        if containsAny(key, ["eye", "brow", "canthal", "intercanthal", "palpebral"]) {
            return .eyesBrows
        }
        if containsAny(key, ["lip", "mouth", "cupid", "philtrum"]) {
            return .lipsMouth
        }
        if containsAny(key, ["nose", "nasal", "midface", "alar", "cheekbone"]) {
            return .noseMidface
        }
        if containsAny(key, ["fwhr", "face_width", "width_height", "bitemporal", "bizygomatic"]) {
            return .faceWidthStructure
        }
        if containsAny(key, ["jaw", "chin", "gonial", "bigonial", "lower_third"]) {
            return .jawLowerFace
        }
        if containsAny(key, ["facial_thirds", "face_length", "proportion", "deviation", "ratio"]) {
            return .facialProportions
        }
        return .other
    }

    private static func containsAny(_ value: String, _ terms: [String]) -> Bool {
        terms.contains(where: value.contains)
    }
}

enum RatioSortOption: String, CaseIterable, Identifiable, Hashable, Sendable {
    case rank
    case points

    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

enum RatioSectionKind: String, CaseIterable, Identifiable, Hashable, Sendable {
    case strongest
    case middle
    case opportunities
    case unsupported

    var id: String { rawValue }

    var title: String {
        switch self {
        case .strongest: "Strongest Ratios"
        case .middle: "Neutral & Middle Ratios"
        case .opportunities: "Improvement Opportunities"
        case .unsupported: "Unsupported Measurements"
        }
    }

    var explanation: String {
        switch self {
        case .strongest:
            "Positive contributors to the computed landmark score."
        case .middle:
            "Supported measurements with a neutral or unweighted contribution."
        case .opportunities:
            "Measurements with a negative points contribution. Negative points describe the scoring calculation, not personal worth."
        case .unsupported:
            "Measurements the available scan geometry could not calculate reliably."
        }
    }
}

struct RatioRankingDisplay: Identifiable, Hashable, Sendable {
    let ranking: RatioRanking
    let category: RatioDisplayCategory

    var id: String { ranking.id }

    var section: RatioSectionKind {
        guard ranking.supported else { return .unsupported }
        guard let points = ranking.points else { return .middle }
        if points > 0 { return .strongest }
        if points < 0 { return .opportunities }
        return .middle
    }

    var explanation: String {
        if let interpretation = ranking.interpretation, !interpretation.isEmpty {
            return interpretation
        }
        guard ranking.supported else {
            return ranking.unsupportedReason ?? "This measurement was not supported by the available landmarks."
        }
        guard let points = ranking.points else {
            return "This supported measurement is available without a points contribution."
        }
        if points < 0 {
            return "This measurement reduced the composite score by \(ScanResultValueFormatter.raw(abs(points))) points. It is a computational contribution, not a personal judgment."
        }
        if points > 0 {
            return "This measurement added \(ScanResultValueFormatter.raw(points)) points to the composite landmark score."
        }
        return "This measurement had a neutral contribution to the composite landmark score."
    }
}

struct RawRatioDisplay: Identifiable, Hashable, Sendable {
    let ratio: FacialRatio
    let category: RatioDisplayCategory

    var id: String { ratio.id }
}

struct FacialScoringPresentation: Hashable, Sendable {
    let overallScore: Double?
    let overallConfidence: Double?
    let overallValid: Bool
    let coreScores: [LandmarkScoreMetric]
    let dimorphismMetrics: [DimorphismMetric]
    let ratioRankings: [RatioRankingDisplay]
    let unrankedRawRatios: [RawRatioDisplay]
    let qualityWarnings: [String]

    init(result: ScanResult?) {
        guard let result else {
            overallScore = nil
            overallConfidence = nil
            overallValid = false
            coreScores = []
            dimorphismMetrics = []
            ratioRankings = []
            unrankedRawRatios = []
            qualityWarnings = []
            return
        }

        let analysis = result.landmarkAnalysis
        let formattedQualityWarnings = analysis.quality.warnings.map(AnalysisWarningFormatter.message)
        overallScore = analysis.overall.valid ? analysis.overall.score.map(Self.clampedScore) : nil
        overallConfidence = analysis.overall.confidence
        overallValid = analysis.overall.valid
        coreScores = Self.scoreDefinitions.map { definition in
            let category = analysis.category(definition.id)
            var detailMetrics = Self.metricDisplays(for: definition.id, category: category)
            if definition.id == "dimorphism", detailMetrics.isEmpty {
                detailMetrics = result.dimorphismSubscores.metrics.compactMap { metric in
                    guard let score = metric.value?.numberValue else { return nil }
                    return LandmarkMetricDisplay(
                        id: metric.id,
                        title: Self.metricTitle(metric.id),
                        result: MetricResult(score: score, valid: true)
                    )
                }
            }
            return LandmarkScoreMetric(
                id: definition.id,
                title: definition.title,
                score: category?.displayScore,
                explanation: definition.explanation,
                confidence: category?.confidence,
                hasResult: category != nil,
                valid: category?.valid ?? false,
                profile: category?.profile ?? (definition.id == "dimorphism" ? result.harmonyMetadata.genderProfile : nil),
                metrics: detailMetrics,
                warnings: (category?.warnings ?? [])
                    .map(AnalysisWarningFormatter.message)
                    .filter { !formattedQualityWarnings.contains($0) },
                isLegacy: analysis.isLegacy,
                isProvisional: definition.id == "angularity" && analysis.isProvisional
            )
        }

        let structuredDimorphism = analysis.category("dimorphism")?.metrics ?? [:]
        if structuredDimorphism.isEmpty {
            dimorphismMetrics = result.dimorphismSubscores.metrics.compactMap { metric in
                guard let score = metric.value?.numberValue else { return nil }
                return DimorphismMetric(id: metric.id, title: Self.metricTitle(metric.id), score: Self.clampedScore(score))
            }
        } else {
            dimorphismMetrics = Self.metricDisplays(for: "dimorphism", category: analysis.category("dimorphism"))
                .compactMap { metric in
                    guard let score = metric.score else { return nil }
                    return DimorphismMetric(id: metric.id, title: metric.title, score: score)
                }
        }

        ratioRankings = result.ratioRankings.map {
            RatioRankingDisplay(ranking: $0, category: .category(for: $0.id))
        }

        let rankedIDs = Set(result.ratioRankings.map { Self.canonicalMetricID($0.id) })
        var seenRawIDs = Set<String>()
        unrankedRawRatios = result.facialRatios.compactMap { ratio in
            let identity = Self.canonicalMetricID(ratio.id)
            guard !rankedIDs.contains(identity), seenRawIDs.insert(identity).inserted else { return nil }
            return RawRatioDisplay(ratio: ratio, category: .category(for: ratio.id))
        }
        qualityWarnings = formattedQualityWarnings
    }

    var topPositiveContributors: [RatioRankingDisplay] {
        Array(
            ratioRankings
                .filter { $0.ranking.supported && ($0.ranking.points ?? 0) > 0 }
                .sorted(by: Self.pointsDescending)
                .prefix(3)
        )
    }

    var weakestContributors: [RatioRankingDisplay] {
        Array(
            ratioRankings
                .filter { $0.ranking.supported && $0.ranking.points != nil }
                .sorted(by: Self.pointsAscending)
                .prefix(3)
        )
    }

    func ratios(
        in section: RatioSectionKind,
        category: RatioDisplayCategory?,
        searchText: String,
        sort: RatioSortOption
    ) -> [RatioRankingDisplay] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let filtered = ratioRankings.filter { item in
            guard item.section == section else { return false }
            guard category == nil || item.category == category else { return false }
            guard !query.isEmpty else { return true }
            return item.ranking.displayName.lowercased().contains(query)
                || item.ranking.id.lowercased().contains(query)
                || item.category.title.lowercased().contains(query)
        }
        return filtered.sorted { lhs, rhs in
            switch sort {
            case .rank:
                let left = lhs.ranking.rank ?? Int.max
                let right = rhs.ranking.rank ?? Int.max
                return left == right ? lhs.ranking.displayName < rhs.ranking.displayName : left < right
            case .points:
                let left = lhs.ranking.points ?? -Double.greatestFiniteMagnitude
                let right = rhs.ranking.points ?? -Double.greatestFiniteMagnitude
                return left == right ? lhs.ranking.displayName < rhs.ranking.displayName : left > right
            }
        }
    }

    private static let scoreDefinitions: [ScoreDefinition] = [
        ScoreDefinition(
            id: "harmony",
            title: "Harmony",
            explanation: "Measures how consistently the calculated proportions work together."
        ),
        ScoreDefinition(
            id: "symmetry",
            title: "Symmetry",
            explanation: "Measures left-to-right balance and facial midline alignment."
        ),
        ScoreDefinition(
            id: "angularity",
            title: "Angularity",
            explanation: "Measures jaw width, lower-face shape, and facial outline definition."
        ),
        ScoreDefinition(
            id: "dimorphism",
            title: "Dimorphism",
            explanation: "Shows how facial proportions align with the selected comparison profile."
        )
    ]

    private static let metricLabels: [String: String] = [
        "global_bilateral": "Overall bilateral balance",
        "midline": "Facial midline",
        "eyes": "Eye symmetry",
        "mouth": "Mouth symmetry",
        "jaw": "Jaw symmetry",
        "nose": "Nose alignment",
        "eyebrows": "Eyebrow symmetry",
        "brow_height_eye_distance": "Brow position",
        "eye_height_width": "Eye proportions",
        "eyebrow_thickness": "Eyebrow thickness",
        "eyebrow_tilt": "Eyebrow tilt",
        "lower_third_dominance": "Lower-third proportion",
        "nose_width_ratio": "Nose width",
        "palpebral_fissure_length": "Eye length",
        "bigonial_width_ratio": "Jaw width",
        "gonial_flare_ratio": "Jaw flare",
        "lower_face_taper": "Lower-face taper",
        "chin_width_ratio": "Chin width",
        "face_outline_sharpness": "Outline sharpness"
    ]

    private static let metricOrder: [String: [String]] = [
        "symmetry": ["global_bilateral", "midline", "eyes", "mouth", "jaw", "nose", "eyebrows"],
        "dimorphism": ["brow_height_eye_distance", "eye_height_width", "eyebrow_thickness", "eyebrow_tilt", "lower_third_dominance", "nose_width_ratio", "palpebral_fissure_length"],
        "angularity": ["bigonial_width_ratio", "gonial_flare_ratio", "lower_face_taper", "chin_width_ratio", "face_outline_sharpness"]
    ]

    private static func metricDisplays(for categoryID: String, category: CategoryResult?) -> [LandmarkMetricDisplay] {
        guard let metrics = category?.metrics else { return [] }
        let order = metricOrder[categoryID] ?? []
        return metrics.map { entry in
            LandmarkMetricDisplay(id: entry.key, title: metricTitle(entry.key), result: entry.value)
        }
        .sorted { lhs, rhs in
            let left = order.firstIndex(of: lhs.id) ?? Int.max
            let right = order.firstIndex(of: rhs.id) ?? Int.max
            return left == right ? lhs.title < rhs.title : left < right
        }
    }

    static func metricTitle(_ id: String) -> String {
        let key = id
            .replacingOccurrences(of: "dimorphism_", with: "")
            .split(separator: ".")
            .last
            .map(String.init) ?? id
        if let known = metricLabels[key] {
            return known
        }
        let readable = ScanDisplayNameFormatter.displayName(for: key)
        return String(readable.prefix(1)) + readable.dropFirst().lowercased()
    }

    private static func clampedScore(_ score: Double) -> Double {
        min(max(score, 0), 100)
    }

    private static func canonicalMetricID(_ id: String) -> String {
        let leaf = id.split(separator: ".").last.map(String.init) ?? id
        return String(leaf.lowercased().filter { $0.isLetter || $0.isNumber })
    }

    private static func pointsDescending(_ lhs: RatioRankingDisplay, _ rhs: RatioRankingDisplay) -> Bool {
        let left = lhs.ranking.points ?? -Double.greatestFiniteMagnitude
        let right = rhs.ranking.points ?? -Double.greatestFiniteMagnitude
        return left == right ? (lhs.ranking.rank ?? Int.max) < (rhs.ranking.rank ?? Int.max) : left > right
    }

    private static func pointsAscending(_ lhs: RatioRankingDisplay, _ rhs: RatioRankingDisplay) -> Bool {
        let left = lhs.ranking.points ?? Double.greatestFiniteMagnitude
        let right = rhs.ranking.points ?? Double.greatestFiniteMagnitude
        return left == right ? (lhs.ranking.rank ?? Int.max) > (rhs.ranking.rank ?? Int.max) : left < right
    }
}

private struct ScoreDefinition: Sendable {
    let id: String
    let title: String
    let explanation: String
}

enum AnalysisWarningFormatter {
    static func message(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let key = trimmed.lowercased().replacingOccurrences(of: " ", with: "_")
        switch key {
        case "head_rotation", "excessive_yaw", "yaw":
            return "Head rotation may reduce symmetry accuracy. Face directly forward for a more reliable scan."
        case "face_not_fully_visible", "partial_face_visibility":
            return "Part of the face was not fully visible. Keep the full jawline and forehead in frame."
        case "blur", "image_blur", "blurry":
            return "Image blur may affect landmark accuracy. Retake the photo in brighter, even lighting."
        case "low_confidence", "low_landmark_confidence":
            return "Some facial landmarks had lower confidence. A clear, front-facing retake may improve reliability."
        case "facial_expression", "expression":
            return "Facial expression may affect mouth symmetry. Keep a relaxed, neutral expression."
        default:
            guard !trimmed.isEmpty else { return "Scan quality may have affected this measurement." }
            if trimmed.contains("_") && !trimmed.contains(" ") {
                return ScanDisplayNameFormatter.displayName(for: trimmed) + "."
            }
            return trimmed
        }
    }
}

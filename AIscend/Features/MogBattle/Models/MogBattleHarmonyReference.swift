//
//  MogBattleHarmonyReference.swift
//  AIscend
//

import Foundation

enum MogBattleMetricScoringMethod: Equatable, Sendable {
    case idealMidpoint
    case componentMidpoints
    case rubricTier

    var label: String {
        switch self {
        case .idealMidpoint: "Distance to reference center"
        case .componentMidpoints: "Component reference centers"
        case .rubricTier: "Rubric tier fallback"
        }
    }
}

struct MogBattleMetricReference: Equatable, Sendable {
    let target: Double
    let lowerBound: Double
    let upperBound: Double
    let unit: String

    var halfWidth: Double {
        max((upperBound - lowerBound) / 2, 0.000_001)
    }
}

struct MogBattleMetricAssessment: Equatable, Sendable {
    let fitScore: Double
    let distanceFromCenter: Double?
    let reference: MogBattleMetricReference?
    let method: MogBattleMetricScoringMethod
    let referenceLabel: String
}

enum MogBattleHarmonyReferenceCatalog {
    private enum Profile: Hashable {
        case all
        case male
        case female
    }

    private struct Band {
        let lower: Double?
        let upper: Double?
        let midpoint: Double?
        let unit: String
    }

    private static let bands: [String: [Profile: Band]] = [
        "eye_separation_ratio": [
            .male: .init(lower: 44.3, upper: 47.7, midpoint: 46, unit: "%"),
            .female: .init(lower: 45, upper: 47.9, midpoint: 46.45, unit: "%")
        ],
        "canthal_tilt": [
            .male: .init(lower: 5, upper: 8.5, midpoint: 6.75, unit: "degrees"),
            .female: .init(lower: 6, upper: 9.5, midpoint: 7.75, unit: "degrees")
        ],
        "fwhr": [
            .all: .init(lower: 1.9, upper: 2.06, midpoint: 1.98, unit: "ratio")
        ],
        "jaw_frontal_angle": [
            .male: .init(lower: 84, upper: 95, midpoint: 89.5, unit: "degrees"),
            .female: .init(lower: 86, upper: 97, midpoint: 91.5, unit: "degrees")
        ],
        "cheekbone_setness": [
            .all: .init(lower: 81, upper: nil, midpoint: nil, unit: "%")
        ],
        "face_length": [
            .male: .init(lower: 1.33, upper: 1.38, midpoint: 1.355, unit: "ratio"),
            .female: .init(lower: 1.29, upper: 1.33, midpoint: 1.31, unit: "ratio")
        ],
        "bigonial_width": [
            .male: .init(lower: 85, upper: 92, midpoint: 88.5, unit: "%"),
            .female: .init(lower: 82, upper: 89, midpoint: 85.5, unit: "%")
        ],
        "chin_to_philtrum_ratio": [
            .male: .init(lower: 2.05, upper: 2.55, midpoint: 2.3, unit: "ratio"),
            .female: .init(lower: 2, upper: 2.5, midpoint: 2.25, unit: "ratio")
        ],
        "mouth_to_nose_width": [
            .male: .init(lower: 1.38, upper: 1.53, midpoint: 1.455, unit: "ratio"),
            .female: .init(lower: 1.45, upper: 1.67, midpoint: 1.56, unit: "ratio")
        ],
        "midface_ratio": [
            .male: .init(lower: 0.93, upper: 1.01, midpoint: 0.97, unit: "ratio"),
            .female: .init(lower: 1, upper: 1.1, midpoint: 1.05, unit: "ratio")
        ],
        "eyebrow_setness": [
            .male: .init(lower: nil, upper: 0.66, midpoint: nil, unit: "ratio"),
            .female: .init(lower: 0.4, upper: 0.85, midpoint: 0.625, unit: "ratio")
        ],
        "eye_aspect_ratio": [
            .male: .init(lower: 2.8, upper: 3.6, midpoint: 3.2, unit: "ratio"),
            .female: .init(lower: 2.5, upper: 3.3, midpoint: 2.9, unit: "ratio")
        ],
        "lower_lip_to_upper_lip_ratio": [
            .all: .init(lower: 1.4, upper: 2, midpoint: 1.7, unit: "ratio")
        ],
        "deviation_iaa_to_jfa": [
            .all: .init(lower: 0, upper: 5, midpoint: 2.5, unit: "degrees")
        ],
        "eyebrow_tilt": [
            .male: .init(lower: 2, upper: 16, midpoint: 9, unit: "degrees"),
            .female: .init(lower: 7, upper: 22, midpoint: 14.5, unit: "degrees")
        ],
        "bitemporal_width": [
            .male: .init(lower: 84, upper: 95, midpoint: 89.5, unit: "%"),
            .female: .init(lower: 79, upper: 92, midpoint: 85.5, unit: "%")
        ],
        "lower_third_proportion": [
            .all: .init(lower: 30, upper: 38.7, midpoint: 34.35, unit: "%")
        ],
        "intercanthal_nasal_width_ratio": [
            .all: .init(lower: 0.95, upper: 1.05, midpoint: 1, unit: "ratio")
        ],
        "jaw_slope": [
            .all: .init(lower: 28, upper: 36, midpoint: 32, unit: "degrees")
        ],
        "eyebrow_low_setedness": [
            .male: .init(lower: 0.04, upper: 0.08, midpoint: 0.06, unit: "ratio"),
            .female: .init(lower: 0.06, upper: 0.12, midpoint: 0.09, unit: "ratio")
        ],
        "nose_tip_position": [
            .all: .init(lower: 0.52, upper: 0.58, midpoint: 0.55, unit: "ratio")
        ],
        "mouth_corner_position": [
            .all: .init(lower: 0.48, upper: 0.58, midpoint: 0.53, unit: "ratio")
        ],
        "cupids_bow_depth": [
            .all: .init(lower: 0.03, upper: 0.06, midpoint: 0.045, unit: "ratio")
        ],
        // Facial-thirds components as fractions of face height, matching the
        // Mog Battle geometry response (same bands as `facialThirdsAssessment`).
        "facial_thirds_upper": [
            .all: .init(lower: 0.29, upper: 0.36, midpoint: 0.325, unit: "ratio")
        ],
        "facial_thirds_middle": [
            .all: .init(lower: 0.31, upper: 0.35, midpoint: 0.33, unit: "ratio")
        ],
        "facial_thirds_lower": [
            .all: .init(lower: 0.30, upper: 0.387, midpoint: 0.3435, unit: "ratio")
        ]
    ]

    static func assessment(
        for metric: BattleMetric?,
        key: String,
        genderProfile: String?
    ) -> MogBattleMetricAssessment? {
        guard let metric, metric.supported else { return nil }
        let normalizedKey = key.mogBattleNormalizedKey

        if normalizedKey == "facial_thirds",
           let componentAssessment = facialThirdsAssessment(metric) {
            return componentAssessment
        }

        if let reference = reference(for: normalizedKey, genderProfile: genderProfile),
           let value = metric.value {
            let distance = abs(value - reference.target)
            return MogBattleMetricAssessment(
                fitScore: proximityScore(distance: distance, halfWidth: reference.halfWidth),
                distanceFromCenter: distance,
                reference: reference,
                method: .idealMidpoint,
                referenceLabel: "Center \(formatted(reference.target, unit: reference.unit)) · ideal \(formatted(reference.lowerBound, unit: reference.unit))–\(formatted(reference.upperBound, unit: reference.unit))"
            )
        }

        guard let tier = metric.tier, let score = tierScores[tier] else { return nil }
        return MogBattleMetricAssessment(
            fitScore: score,
            distanceFromCenter: nil,
            reference: nil,
            method: .rubricTier,
            referenceLabel: "No two-sided midpoint · \(MogBattleTierConfiguration.label(for: tier))"
        )
    }

    /// Reference band for a canonical ratio-battle metric ID, resolved for the
    /// given gender profile (or the averaged band when unknown).
    static func idealReference(
        forMetricID metricID: String,
        genderProfile: String?
    ) -> MogBattleMetricReference? {
        reference(for: metricID, genderProfile: genderProfile)
    }

    private static let tierScores: [Int: Double] = [
        1: 100,
        2: 85,
        3: 70,
        4: 55,
        5: 40,
        6: 25,
        7: 10
    ]

    private static func reference(
        for key: String,
        genderProfile: String?
    ) -> MogBattleMetricReference? {
        guard let definitions = bands[key] else { return nil }
        if let universal = definitions[.all] {
            return reference(from: universal)
        }

        let normalizedProfile = genderProfile?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if normalizedProfile == "male", let male = definitions[.male] {
            return reference(from: male)
        }
        if normalizedProfile == "female", let female = definitions[.female] {
            return reference(from: female)
        }

        guard let male = definitions[.male],
              let female = definitions[.female],
              let maleLower = male.lower,
              let maleUpper = male.upper,
              let maleMidpoint = male.midpoint,
              let femaleLower = female.lower,
              let femaleUpper = female.upper,
              let femaleMidpoint = female.midpoint else {
            return nil
        }

        return MogBattleMetricReference(
            target: mean(maleMidpoint, femaleMidpoint),
            lowerBound: mean(maleLower, femaleLower),
            upperBound: mean(maleUpper, femaleUpper),
            unit: male.unit
        )
    }

    private static func reference(from band: Band) -> MogBattleMetricReference? {
        guard let lower = band.lower,
              let upper = band.upper,
              let midpoint = band.midpoint,
              upper > lower else {
            return nil
        }
        return MogBattleMetricReference(
            target: midpoint,
            lowerBound: lower,
            upperBound: upper,
            unit: band.unit
        )
    }

    private static func facialThirdsAssessment(
        _ metric: BattleMetric
    ) -> MogBattleMetricAssessment? {
        guard case .object(let details) = metric.details else { return nil }
        let components: [(String, Double, Double, Double)] = [
            ("upper", 29, 36, 32.5),
            ("middle", 31, 35, 33),
            ("lower", 30, 38.7, 34.35)
        ]
        let scores = components.compactMap { key, lower, upper, midpoint -> Double? in
            guard let value = details.first(where: { $0.key.mogBattleNormalizedKey == key })?.value.doubleValue else {
                return nil
            }
            return proximityScore(
                distance: abs(value - midpoint),
                halfWidth: (upper - lower) / 2
            )
        }
        guard scores.count == components.count else { return nil }
        return MogBattleMetricAssessment(
            fitScore: scores.reduce(0, +) / Double(scores.count),
            distanceFromCenter: nil,
            reference: nil,
            method: .componentMidpoints,
            referenceLabel: "Centers · upper 32.5% · middle 33% · lower 34.35%"
        )
    }

    /// A monotonic, band-normalized proximity score. The ideal-band half-width
    /// is a scale parameter, not a population standard deviation.
    private static func proximityScore(distance: Double, halfWidth: Double) -> Double {
        let normalizedDistance = distance / max(halfWidth, 0.000_001)
        return 100 / (1 + normalizedDistance)
    }

    private static func mean(_ first: Double, _ second: Double) -> Double {
        (first + second) / 2
    }

    private static func formatted(_ value: Double, unit: String) -> String {
        MogBattleValueFormatter.rawValue(value, unit: unit == "ratio" ? "" : unit)
    }
}

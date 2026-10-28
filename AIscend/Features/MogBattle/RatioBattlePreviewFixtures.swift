//
//  RatioBattlePreviewFixtures.swift
//  AIscend
//

import SwiftUI

enum RatioBattlePreviewFixtures {
    enum Scenario: String, CaseIterable, Identifiable {
        case decisivePersonA
        case decisivePersonB
        case exactTie
        case tieResolvedByPoints
        case insufficientData

        var id: String { rawValue }
    }

    enum RegressionScenario: String, CaseIterable, Identifiable {
        case mixedCategories
        case oneSidedMissing
        case longNames
        case missingPhotos
        case twentyEightRatios
        case unsupportedNeckWidth
        case negativePoints
        case degreeValues
        case percentageValues

        var id: String { rawValue }
    }

    static func result(_ scenario: Scenario) -> RatioBattleResult {
        let specifications: [(String, RatioCategory)] = [
            ("canthal_tilt", .eyesAndBrows),
            ("jaw_frontal_angle", .jawAndLowerFace),
            ("fwhr", .facialStructure),
            ("midface_ratio", .midfaceAndNose),
            ("mouth_to_nose_width", .lipsAndMouth),
            ("facial_thirds", .facialProportions),
            ("nose_tip_position", .sideProfile)
        ]

        let comparisons = specifications.enumerated().map { index, specification in
            let points = points(for: scenario, index: index)
            let supported = scenario != .insufficientData
            return comparison(
                id: specification.0,
                category: specification.1,
                order: index,
                personAPoints: points.a,
                personBPoints: points.b,
                supported: supported
            )
        }

        let landmarkScores: (Double?, Double?) = switch scenario {
        case .decisivePersonA: (82, 71)
        case .decisivePersonB: (68, 84)
        case .exactTie, .tieResolvedByPoints: (76, 76)
        case .insufficientData: (nil, nil)
        }
        let engine = RatioBattleScoringEngine()
        let summary = engine.overallScore(
            comparisons: comparisons,
            personALandmarkOverall: landmarkScores.0,
            personBLandmarkOverall: landmarkScores.1
        )

        return RatioBattleResult(
            personA: competitor(slot: .personA, name: "Person A", comparisons: comparisons, usePersonA: true),
            personB: competitor(slot: .personB, name: "Person B", comparisons: comparisons, usePersonA: false),
            comparisons: comparisons,
            summary: summary,
            confidence: scenario == .insufficientData ? nil : 0.91,
            personAAttributeScores: attributeScores(for: scenario, personA: true),
            personBAttributeScores: attributeScores(for: scenario, personA: false)
        )
    }

    private static func attributeScores(for scenario: Scenario, personA: Bool) -> RatioBattleAttributeScores? {
        let strong = RatioBattleAttributeScores(overall: 78.4, harmony: 81.2, dimorphism: 74.6, symmetry: 69.3, angularity: 77.8)
        let weak = RatioBattleAttributeScores(overall: 68.9, harmony: 70.4, dimorphism: 76.1, symmetry: 64.0, angularity: 62.5)
        switch scenario {
        case .decisivePersonA: return personA ? strong : weak
        case .decisivePersonB, .tieResolvedByPoints: return personA ? weak : strong
        case .exactTie: return strong
        case .insufficientData: return nil
        }
    }

    static func regressionResult(_ scenario: RegressionScenario) -> RatioBattleResult {
        switch scenario {
        case .mixedCategories:
            return result(.tieResolvedByPoints)
        case .longNames, .missingPhotos:
            return result(.decisivePersonA)
        case .twentyEightRatios:
            let categories = RatioCategory.allCases.filter { $0 != .unsupported }
            let comparisons = (0..<28).map { index in
                customComparison(
                    id: "regression_metric_\(index + 1)",
                    category: categories[index % categories.count],
                    order: index,
                    personAValue: 0.8 + Double(index) * 0.03,
                    personBValue: 0.82 + Double(index) * 0.025,
                    unit: "ratio",
                    personAPoints: index.isMultiple(of: 3) ? 7 : 5,
                    personBPoints: index.isMultiple(of: 3) ? 4 : 6
                )
            }
            return makeResult(comparisons: comparisons, landmarkScores: (79, 77))
        case .unsupportedNeckWidth:
            let neck = customComparison(
                id: "neck_width",
                category: .unsupported,
                order: 99,
                personAValue: nil,
                personBValue: 61,
                unit: "%",
                personAPoints: nil,
                personBPoints: nil,
                personASupported: false,
                personBSupported: true,
                personAReason: "Neck landmarks were outside the crop."
            )
            return makeResult(comparisons: result(.decisivePersonA).comparisons + [neck], landmarkScores: (82, 71))
        case .negativePoints:
            let comparison = customComparison(
                id: "fwhr",
                category: .facialStructure,
                order: 0,
                personAValue: 1.82,
                personBValue: 1.76,
                unit: "ratio",
                personAPoints: -2.25,
                personBPoints: -3.4
            )
            return makeResult(comparisons: [comparison], landmarkScores: (nil, nil))
        case .degreeValues:
            let comparison = customComparison(
                id: "canthal_tilt",
                category: .eyesAndBrows,
                order: 0,
                personAValue: 5.4,
                personBValue: 4.8,
                unit: "degrees",
                personAPoints: 8,
                personBPoints: 6
            )
            return makeResult(comparisons: [comparison], landmarkScores: (nil, nil))
        case .percentageValues:
            let comparison = customComparison(
                id: "bigonial_width_percent",
                category: .jawAndLowerFace,
                order: 0,
                personAValue: 48.2,
                personBValue: 51.1,
                unit: "%",
                personAPoints: 7,
                personBPoints: 5
            )
            return makeResult(comparisons: [comparison], landmarkScores: (nil, nil))
        case .oneSidedMissing:
            let comparison = customComparison(
                id: "mouth_to_nose_width",
                category: .lipsAndMouth,
                order: 0,
                personAValue: 1.47,
                personBValue: nil,
                unit: "ratio",
                personAPoints: 6,
                personBPoints: nil,
                personASupported: true,
                personBSupported: false,
                personBReason: "Measurement not returned for this participant.",
                personBWasReturned: false
            )
            return makeResult(comparisons: [comparison], landmarkScores: (nil, nil))
        }
    }

    private static func points(for scenario: Scenario, index: Int) -> (a: Double?, b: Double?) {
        switch scenario {
        case .decisivePersonA:
            (Double(9 - index) + 0.5, Double(5 - min(index, 4)))
        case .decisivePersonB:
            (Double(4 + min(index, 2)), Double(12 - index) + 0.5)
        case .exactTie:
            (5, 5)
        case .tieResolvedByPoints:
            if index == 6 { (5, 5) }
            else { index.isMultiple(of: 2) ? (10, 9) : (1, 3) }
        case .insufficientData:
            (nil, nil)
        }
    }

    private static func comparison(
        id: String,
        category: RatioCategory,
        order: Int,
        personAPoints: Double?,
        personBPoints: Double?,
        supported: Bool
    ) -> RatioComparison {
        let personA = measurement(value: supported ? 1.1 + Double(order) * 0.03 : nil, points: personAPoints, supported: supported)
        let personB = measurement(value: supported ? 1.0 + Double(order) * 0.03 : nil, points: personBPoints, supported: supported)
        let configuration = RatioMetricConfiguration(metricID: id, category: category, strategy: .higherPointsWins)
        let scoring = RatioBattleScoringEngine().score(
            personA: personA,
            personB: personB,
            configuration: configuration,
            comparisonStrategy: .higherPointsWins
        )

        return RatioComparison(
            id: id,
            backendMetricKey: id,
            displayName: RatioMetricRegistry.displayName(for: id),
            shortExplanation: RatioMetricRegistry.explanation(for: id),
            category: category,
            personA: personA,
            personB: personB,
            unit: "ratio",
            scoringDirection: .backendPoints,
            idealReference: nil,
            metricConfiguration: configuration,
            outcome: RatioOutcome(scoringResult: scoring, backendConfidence: 0.91),
            displayOrder: order
        )
    }

    private static func customComparison(
        id: String,
        category: RatioCategory,
        order: Int,
        personAValue: Double?,
        personBValue: Double?,
        unit: String,
        personAPoints: Double?,
        personBPoints: Double?,
        personASupported: Bool = true,
        personBSupported: Bool = true,
        personAReason: String? = nil,
        personBReason: String? = nil,
        personAWasReturned: Bool = true,
        personBWasReturned: Bool = true
    ) -> RatioComparison {
        let personA = RatioMeasurement(
            value: personAValue,
            unit: unit,
            points: personAPoints,
            rank: personASupported ? 1 : nil,
            supported: personASupported,
            unsupportedReason: personAReason,
            details: [:],
            source: personAWasReturned ? .dataRatioRankings : .missing,
            wasReturned: personAWasReturned
        )
        let personB = RatioMeasurement(
            value: personBValue,
            unit: unit,
            points: personBPoints,
            rank: personBSupported ? 1 : nil,
            supported: personBSupported,
            unsupportedReason: personBReason,
            details: [:],
            source: personBWasReturned ? .dataRatioRankings : .missing,
            wasReturned: personBWasReturned
        )
        let configuration = RatioMetricConfiguration(metricID: id, category: category, strategy: .higherPointsWins)
        let scoring = RatioBattleScoringEngine().score(
            personA: personA,
            personB: personB,
            configuration: configuration,
            comparisonStrategy: .higherPointsWins
        )
        return RatioComparison(
            id: id,
            backendMetricKey: id,
            displayName: RatioMetricRegistry.displayName(for: id),
            shortExplanation: RatioMetricRegistry.explanation(for: id),
            category: category,
            personA: personA,
            personB: personB,
            unit: unit,
            scoringDirection: .backendPoints,
            idealReference: nil,
            metricConfiguration: configuration,
            outcome: RatioOutcome(scoringResult: scoring, backendConfidence: 0.91),
            displayOrder: order
        )
    }

    private static func makeResult(
        comparisons: [RatioComparison],
        landmarkScores: (Double?, Double?)
    ) -> RatioBattleResult {
        let engine = RatioBattleScoringEngine()
        return RatioBattleResult(
            personA: competitor(slot: .personA, name: "Person A", comparisons: comparisons, usePersonA: true),
            personB: competitor(slot: .personB, name: "Person B", comparisons: comparisons, usePersonA: false),
            comparisons: comparisons,
            summary: engine.overallScore(
                comparisons: comparisons,
                personALandmarkOverall: landmarkScores.0,
                personBLandmarkOverall: landmarkScores.1
            ),
            confidence: 0.91
        )
    }

    private static func measurement(value: Double?, points: Double?, supported: Bool) -> RatioMeasurement {
        RatioMeasurement(
            value: value,
            unit: "ratio",
            points: points,
            rank: supported ? 1 : nil,
            supported: supported,
            unsupportedReason: supported ? nil : "Required landmarks were unavailable.",
            details: [:],
            source: .dataRatioRankings,
            wasReturned: true
        )
    }

    private static func competitor(
        slot: RatioCompetitor.Slot,
        name: String,
        comparisons: [RatioComparison],
        usePersonA: Bool
    ) -> RatioCompetitor {
        RatioCompetitor(
            id: slot.rawValue,
            slot: slot,
            displayName: name,
            genderProfile: nil,
            measurements: comparisons.map {
                RatioCompetitorMeasurement(
                    id: $0.id,
                    backendMetricKey: $0.backendMetricKey,
                    displayName: $0.displayName,
                    category: $0.category,
                    displayOrder: $0.displayOrder,
                    measurement: usePersonA ? $0.personA : $0.personB
                )
            }
        )
    }
}

#Preview("Decisive Person A") {
    RatioBattleResultsFlowView(
        result: RatioBattlePreviewFixtures.result(.decisivePersonA),
        personAImage: nil,
        personBImage: nil,
        battleID: "preview-person-a",
        onClose: {},
        onComplete: {}
    )
}

#Preview("Decisive Person B") {
    RatioBattleResultsFlowView(
        result: RatioBattlePreviewFixtures.result(.decisivePersonB),
        personAImage: nil,
        personBImage: nil,
        battleID: "preview-person-b",
        onClose: {},
        onComplete: {}
    )
}

#Preview("Exact Tie") {
    RatioBattleResultsFlowView(
        result: RatioBattlePreviewFixtures.result(.exactTie),
        personAImage: nil,
        personBImage: nil,
        battleID: "preview-tie",
        onClose: {},
        onComplete: {}
    )
}

#Preview("Points Tie-break") {
    RatioBattleResultsFlowView(
        result: RatioBattlePreviewFixtures.result(.tieResolvedByPoints),
        personAImage: nil,
        personBImage: nil,
        battleID: "preview-points",
        onClose: {},
        onComplete: {}
    )
}

#Preview("Insufficient Data") {
    RatioBattleResultsFlowView(
        result: RatioBattlePreviewFixtures.result(.insufficientData),
        personAImage: nil,
        personBImage: nil,
        battleID: "preview-insufficient",
        onClose: {},
        onComplete: {}
    )
}

#Preview("Mixed Categories") {
    RatioBattleResultsFlowView(
        result: RatioBattlePreviewFixtures.regressionResult(.mixedCategories),
        personAImage: nil,
        personBImage: nil,
        battleID: "preview-mixed",
        onClose: {},
        onComplete: {}
    )
}

#Preview("Long Names and Missing Photos") {
    RatioBattleResultsFlowView(
        result: RatioBattlePreviewFixtures.regressionResult(.longNames),
        personAImage: nil,
        personBImage: nil,
        personAName: "Alexandria Montgomery-Wellington",
        personBName: "Christopher Jean-Baptiste Rodriguez",
        battleID: "preview-long-names",
        onClose: {},
        onComplete: {}
    )
}

#Preview("Missing Photos") {
    RatioBattleResultsFlowView(
        result: RatioBattlePreviewFixtures.regressionResult(.missingPhotos),
        personAImage: nil,
        personBImage: nil,
        battleID: "preview-missing-photos",
        onClose: {},
        onComplete: {}
    )
}

#Preview("28 Ratio Slides") {
    RatioBattleResultsFlowView(
        result: RatioBattlePreviewFixtures.regressionResult(.twentyEightRatios),
        personAImage: nil,
        personBImage: nil,
        battleID: "preview-many-ratios",
        onClose: {},
        onComplete: {}
    )
}

#Preview("Unsupported Neck Width") {
    RatioBattleResultsFlowView(
        result: RatioBattlePreviewFixtures.regressionResult(.unsupportedNeckWidth),
        personAImage: nil,
        personBImage: nil,
        battleID: "preview-neck-width",
        onClose: {},
        onComplete: {}
    )
}

#Preview("Negative Points") {
    RatioBattleResultsFlowView(
        result: RatioBattlePreviewFixtures.regressionResult(.negativePoints),
        personAImage: nil,
        personBImage: nil,
        battleID: "preview-negative-points",
        onClose: {},
        onComplete: {}
    )
}

#Preview("Degree Values") {
    RatioBattleResultsFlowView(
        result: RatioBattlePreviewFixtures.regressionResult(.degreeValues),
        personAImage: nil,
        personBImage: nil,
        battleID: "preview-degrees",
        onClose: {},
        onComplete: {}
    )
}

#Preview("Percentage Values") {
    RatioBattleResultsFlowView(
        result: RatioBattlePreviewFixtures.regressionResult(.percentageValues),
        personAImage: nil,
        personBImage: nil,
        battleID: "preview-percentages",
        onClose: {},
        onComplete: {}
    )
}

#Preview("One-sided Missing Data") {
    RatioBattleResultsFlowView(
        result: RatioBattlePreviewFixtures.regressionResult(.oneSidedMissing),
        personAImage: nil,
        personBImage: nil,
        battleID: "preview-one-sided-missing",
        onClose: {},
        onComplete: {}
    )
}

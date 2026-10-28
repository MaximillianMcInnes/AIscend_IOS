//
//  RatioBattleScoringEngineTests.swift
//  AIscendTests
//

import Foundation
import Testing
@testable import AIscend

struct RatioBattleScoringEngineTests {
    private let engine = RatioBattleScoringEngine()

    @Test func backendPointsDetermineWinnerTieMarginAndConfidence() {
        let aWin = score(a: measurement(value: 1.2, points: 8), b: measurement(value: 1.8, points: 5))
        let bWin = score(a: measurement(value: 2, points: 1), b: measurement(value: 1, points: 3))
        let tie = score(a: measurement(value: 1, points: 4), b: measurement(value: 2, points: 4.005))

        #expect(aWin.winner == .personA)
        #expect(aWin.methodUsed == .backendPoints)
        #expect(aWin.personAScore == 8)
        #expect(aWin.personBScore == 5)
        #expect(aWin.rawMargin == 3)
        #expect(aWin.confidence == .high)
        #expect(aWin.countsTowardTotal)
        #expect(bWin.winner == .personB)
        #expect(tie.winner == .tie)
    }

    @Test func supportAndRequiredValueValidationExcludeSafely() {
        let oneUnsupported = score(
            a: measurement(value: nil, supported: false, reason: "Landmarks unavailable"),
            b: measurement(value: 1)
        )
        let bothUnsupported = score(
            a: measurement(value: nil, supported: false),
            b: measurement(value: nil, supported: false)
        )
        let notReturned = score(a: .missing(), b: measurement(value: 1))
        let missingRequiredValue = score(
            a: measurement(value: nil),
            b: measurement(value: 1),
            strategy: .higherValueWins
        )

        #expect(oneUnsupported.winner == .unsupported)
        #expect(oneUnsupported.exclusionReason == "Landmarks unavailable")
        #expect(bothUnsupported.winner == .unsupported)
        #expect(notReturned.winner == .unsupported)
        #expect(missingRequiredValue.winner == .unsupported)
        #expect([oneUnsupported, bothUnsupported, notReturned, missingRequiredValue].allSatisfy { !$0.countsTowardTotal })
    }

    @Test func oneSidedPointsWithoutFallbackAreInconclusive() {
        let result = score(
            a: measurement(value: 1, points: 3),
            b: measurement(value: 1.1),
            strategy: .notComparable
        )

        #expect(result.winner == .inconclusive)
        #expect(result.confidence == .none)
        #expect(!result.countsTowardTotal)
    }

    @Test func validatedIdealTargetUsesSmallerDistance() {
        let reference = RatioIdealReference(target: 0.55, sourceDescription: "Validated specification")!
        let config = configuration(strategy: .lowerDistanceFromIdealWins, ideal: reference)
        let result = engine.score(
            personA: measurement(value: 0.56),
            personB: measurement(value: 0.61),
            configuration: config,
            comparisonStrategy: .lowerDistanceFromIdealWins
        )

        #expect(result.winner == .personA)
        #expect(result.methodUsed == .idealTarget)
        #expect(result.personAScore.map { abs($0 - 0.01) < 0.000_001 } == true)
        #expect(result.personBScore.map { abs($0 - 0.06) < 0.000_001 } == true)
        #expect(result.confidence == .medium)
    }

    @Test func explicitValidatedIdealInputCanFallbackFromOneSidedPoints() {
        let config = configuration(strategy: .lowerDistanceFromIdealWins)
        let result = engine.score(
            personA: measurement(value: 0.48, points: 4),
            personB: measurement(value: 0.62),
            configuration: config,
            comparisonStrategy: .lowerDistanceFromIdealWins,
            idealTarget: 0.50
        )

        #expect(result.winner == .personA)
        #expect(result.methodUsed == .idealTarget)
        #expect(result.confidence == .medium)
    }

    @Test func validatedIdealRangeHandlesInsideAndOutsideValues() {
        let reference = RatioIdealReference(lowerBound: 90, upperBound: 100, sourceDescription: "Validated specification")!
        let config = configuration(strategy: .lowerDistanceFromIdealWins, ideal: reference)
        let bothInside = engine.score(
            personA: measurement(value: 93, unit: "%"),
            personB: measurement(value: 98, unit: "percent"),
            configuration: config,
            comparisonStrategy: .lowerDistanceFromIdealWins
        )
        let insideOutside = engine.score(
            personA: measurement(value: 95, unit: "%"),
            personB: measurement(value: 112, unit: "percentage"),
            configuration: config,
            comparisonStrategy: .lowerDistanceFromIdealWins
        )
        let bothOutside = engine.score(
            personA: measurement(value: 87, unit: "%"),
            personB: measurement(value: 108, unit: "%"),
            configuration: config,
            comparisonStrategy: .lowerDistanceFromIdealWins
        )

        #expect(bothInside.winner == .tie)
        #expect(bothInside.methodUsed == .idealRange)
        #expect(insideOutside.winner == .personA)
        #expect(bothOutside.winner == .personA)
    }

    @Test func idealStrategyWithoutValidatedReferenceIsInconclusive() {
        let result = score(
            a: measurement(value: 0.4),
            b: measurement(value: 0.5),
            strategy: .lowerDistanceFromIdealWins
        )

        #expect(result.winner == .inconclusive)
        #expect(result.methodUsed == .excluded)
        #expect(result.exclusionReason?.contains("ideal reference") == true)
    }

    @Test func rawDirectionRequiresExplicitMetricConfiguration() {
        let higher = score(a: measurement(value: 3), b: measurement(value: 2), strategy: .higherValueWins)
        let lower = score(a: measurement(value: 1), b: measurement(value: 2), strategy: .lowerValueWins)
        let unconfigured = engine.score(
            personA: measurement(value: 3),
            personB: measurement(value: 2),
            configuration: configuration(strategy: .notComparable),
            comparisonStrategy: .higherValueWins
        )

        #expect(higher.winner == .personA)
        #expect(higher.methodUsed == .explicitHigherValue)
        #expect(higher.confidence == .low)
        #expect(lower.winner == .personA)
        #expect(lower.methodUsed == .explicitLowerValue)
        #expect(unconfigured.winner == .inconclusive)
    }

    @Test func rawValuesWithoutLegitimateRuleAreInconclusive() {
        let result = score(a: measurement(value: 1.8), b: measurement(value: 1.7))

        #expect(result.winner == .inconclusive)
        #expect(!result.countsTowardTotal)
        #expect(result.userFacingExplanation.contains("no legitimate"))
    }

    @Test func compatibilityValidationPrecedesTheNoRuleOutcome() {
        let unknownUnit = score(
            a: measurement(value: 1.8, unit: "pixels"),
            b: measurement(value: 1.7, unit: "pixels")
        )
        let incompatibleUnits = score(
            a: measurement(value: 1.8, unit: "ratio"),
            b: measurement(value: 1.7, unit: "%")
        )

        #expect(unknownUnit.winner == .unsupported)
        #expect(incompatibleUnits.winner == .inconclusive)
        #expect(incompatibleUnits.userFacingExplanation.contains("incompatible units"))
    }

    @Test func compatibilityValidationAlsoPrecedesBackendPoints() {
        let missingValue = score(
            a: measurement(value: nil, points: 8),
            b: measurement(value: 1.7, points: 5)
        )
        let incompatibleUnits = score(
            a: measurement(value: 1.8, unit: "ratio", points: 8),
            b: measurement(value: 42, unit: "%", points: 5)
        )

        #expect(missingValue.winner == .unsupported)
        #expect(missingValue.methodUsed == .excluded)
        #expect(incompatibleUnits.winner == .inconclusive)
        #expect(incompatibleUnits.methodUsed == .excluded)
        #expect(!missingValue.countsTowardTotal)
        #expect(!incompatibleUnits.countsTowardTotal)
    }

    @Test func unitAliasesNormalizeButUnknownAndIncompatibleUnitsDoNotCompare() {
        let aliases = score(
            a: measurement(value: 5, unit: "degrees"),
            b: measurement(value: 4, unit: "°"),
            strategy: .higherValueWins
        )
        let unknown = score(
            a: measurement(value: 5, unit: "pixels"),
            b: measurement(value: 4, unit: "pixels"),
            strategy: .higherValueWins
        )
        let mismatch = score(
            a: measurement(value: 5, unit: "degrees"),
            b: measurement(value: 4, unit: "%"),
            strategy: .higherValueWins
        )

        #expect(aliases.winner == .personA)
        #expect(unknown.winner == .unsupported)
        #expect(mismatch.winner == .inconclusive)
    }

    @Test func emptyBackendUnitIsADimensionlessRatio() {
        let result = score(
            a: measurement(value: 1.82, unit: "", points: 8),
            b: measurement(value: 1.74, unit: " ", points: 5)
        )

        #expect(RatioScoringUnit.normalize("") == .ratio)
        #expect(RatioScoringUnit.normalize(" ") == .ratio)
        #expect(result.winner == .personA)
        #expect(result.methodUsed == .backendPoints)
        #expect(result.countsTowardTotal)
    }

    @Test func omittedBackendUnitRemainsPresentableButNeedsAScoringRule() {
        let result = score(
            a: measurement(value: 1.82, unit: nil, points: nil),
            b: measurement(value: 1.74, unit: nil, points: nil),
            strategy: .notComparable
        )

        #expect(RatioScoringUnit.normalize(nil) == .unspecified)
        #expect(result.winner == .inconclusive)
        #expect(result.methodUsed == .excluded)
        #expect(!result.countsTowardTotal)
        #expect(!result.userFacingExplanation.contains("unit"))
    }

    @Test func perUnitTieTolerancesAreCentralizedAndApplied() {
        let tolerances = RatioComparisonTolerances(
            points: 0.1,
            ratios: 0.02,
            percentages: 0.5,
            degrees: 0.25,
            normalizedValues: 0.005
        )
        let custom = RatioBattleScoringEngine(tolerances: tolerances)

        #expect(custom.score(personA: measurement(value: 0, unit: "ratio"), personB: measurement(value: 0.015, unit: "ratio"), configuration: configuration(strategy: .higherValueWins), comparisonStrategy: .higherValueWins).winner == .tie)
        #expect(custom.score(personA: measurement(value: 5, unit: "%"), personB: measurement(value: 5.4, unit: "%"), configuration: configuration(strategy: .higherValueWins), comparisonStrategy: .higherValueWins).winner == .tie)
        #expect(custom.score(personA: measurement(value: 5, unit: "degrees"), personB: measurement(value: 5.2, unit: "degrees"), configuration: configuration(strategy: .higherValueWins), comparisonStrategy: .higherValueWins).winner == .tie)
        #expect(custom.score(personA: measurement(value: 0.1, unit: "normalized"), personB: measurement(value: 0.104, unit: "normalized"), configuration: configuration(strategy: .higherValueWins), comparisonStrategy: .higherValueWins).winner == .tie)
        #expect(custom.score(personA: measurement(value: 1, points: 3), personB: measurement(value: 1, points: 3.08), configuration: configuration(), comparisonStrategy: .notComparable).winner == .tie)
    }

    @Test func normalizedMarginsProduceAllStrengthBands() {
        let negligible = score(a: measurement(value: 1, points: 10), b: measurement(value: 1, points: 9.9))
        let narrow = score(a: measurement(value: 1, points: 10), b: measurement(value: 1, points: 9.5))
        let clear = score(a: measurement(value: 1, points: 10), b: measurement(value: 1, points: 8))
        let dominant = score(a: measurement(value: 1, points: 10), b: measurement(value: 1, points: 5))

        #expect(negligible.marginStrength == .negligible)
        #expect(narrow.marginStrength == .narrow)
        #expect(clear.marginStrength == .clear)
        #expect(dominant.marginStrength == .dominant)
    }

    @Test func backendDeclaredWinnerRequiresExplicitConfigurationAndUsableOutcome() {
        let valid = engine.score(
            personA: measurement(value: 1),
            personB: measurement(value: 2),
            configuration: configuration(strategy: .backendDeclaredWinner),
            comparisonStrategy: .backendDeclaredWinner,
            backendDeclaredWinner: .personB
        )
        let missing = engine.score(
            personA: measurement(value: 1),
            personB: measurement(value: 2),
            configuration: configuration(strategy: .backendDeclaredWinner),
            comparisonStrategy: .backendDeclaredWinner
        )

        #expect(valid.winner == .personB)
        #expect(valid.methodUsed == .backendDeclaredWinner)
        #expect(valid.confidence == .low)
        #expect(missing.winner == .inconclusive)
    }

    @Test func backendCanExplicitlyExcludeOtherwiseScoredMetric() {
        let result = engine.score(
            personA: measurement(value: 1, points: 5),
            personB: measurement(value: 1, points: 2),
            configuration: configuration(),
            comparisonStrategy: .notComparable,
            backendCountsTowardTotal: false
        )

        #expect(result.winner == .personA)
        #expect(!result.countsTowardTotal)
    }

    @Test func debugExplanationContainsRequiredDecisionInputs() {
        let result = score(a: measurement(value: 1, points: 4), b: measurement(value: 2, points: 3))

        for field in ["metric=metric", "values A=", "points A=", "strategy=", "tolerance=", "winner=personA"] {
            #expect(result.debugExplanation.contains(field))
        }
    }

    @Test func overallScoreCountsWinsTiesLossesExclusionsAndCategories() {
        let comparisons = [
            comparison(id: "a-win", category: .eyesAndBrows, a: measurement(value: 1, points: 5), b: measurement(value: 1, points: 2)),
            comparison(id: "tie", category: .eyesAndBrows, a: measurement(value: 1, points: 3), b: measurement(value: 1, points: 3)),
            comparison(id: "b-win", category: .jawAndLowerFace, a: measurement(value: 1, points: 1), b: measurement(value: 1, points: 4)),
            comparison(id: "excluded", category: .sideProfile, a: .missing(), b: measurement(value: 1))
        ]
        let summary = engine.overallScore(comparisons: comparisons)

        #expect(summary.personAWins == 1)
        #expect(summary.personBWins == 1)
        #expect(summary.personALosses == 1)
        #expect(summary.personBLosses == 1)
        #expect(summary.totalWins == 2)
        #expect(summary.totalLosses == 2)
        #expect(summary.totalTies == 1)
        #expect(summary.ties == 1)
        #expect(summary.unsupported == 1)
        #expect(summary.totalExcluded == 1)
        #expect(summary.countedComparisons == 3)
        #expect(summary.personAUnweightedWinScore == 1.5)
        #expect(summary.personBUnweightedWinScore == 1.5)
        #expect(summary.categoryScores.count == 3)
        #expect(summary.personACategoryWins == 1)
        #expect(summary.personBCategoryWins == 1)
    }

    @Test func metricWeightsAreOptInAndDefaultToStandard() {
        let standard = configuration()
        #expect(standard.weight == .standard)

        let comparisons = [
            comparison(id: "important-a", category: .eyesAndBrows, weight: .highImportance, a: measurement(value: 1, points: 5), b: measurement(value: 1, points: 2)),
            comparison(id: "standard-b", category: .eyesAndBrows, weight: .standard, a: measurement(value: 1, points: 2), b: measurement(value: 1, points: 5))
        ]
        let summary = engine.overallScore(comparisons: comparisons)

        #expect(summary.personAUnweightedWinScore == 1)
        #expect(summary.personBUnweightedWinScore == 1)
        #expect(summary.personAWeightedWinScore == 1.25)
        #expect(summary.personBWeightedWinScore == 1)
        #expect(summary.overallWinner == .personA)
        #expect(summary.overallMethod == .weightedRatioWins)
    }

    @Test func categoryScoreUsesWeightedWinsThenBackendPointsThenTie() throws {
        let category = RatioCategory.eyesAndBrows
        let pointsTieBreak = engine.overallScore(comparisons: [
            comparison(id: "a", category: category, a: measurement(value: 1, points: 10), b: measurement(value: 1, points: 9)),
            comparison(id: "b", category: category, a: measurement(value: 1, points: 1), b: measurement(value: 1, points: 3))
        ])
        let finalTie = engine.overallScore(comparisons: [
            comparison(id: "a", category: category, a: measurement(value: 1, points: 5), b: measurement(value: 1, points: 4)),
            comparison(id: "b", category: category, a: measurement(value: 1, points: 4), b: measurement(value: 1, points: 5))
        ])
        let noComparable = engine.overallScore(comparisons: [
            comparison(id: "missing", category: category, a: .missing(), b: .missing())
        ])

        let pointsScore = try #require(pointsTieBreak.categoryScores.first)
        let tiedScore = try #require(finalTie.categoryScores.first)
        let excludedScore = try #require(noComparable.categoryScores.first)

        #expect(pointsScore.winner == .personB)
        #expect(pointsScore.method == .totalBackendPoints)
        #expect(pointsScore.personAWeightedScore == pointsScore.personBWeightedScore)
        #expect(tiedScore.winner == .tie)
        #expect(tiedScore.method == .finalTie)
        #expect(excludedScore.winner == .inconclusive)
        #expect(excludedScore.method == .noComparableRatios)
        #expect(excludedScore.excluded == 1)
    }

    @Test func overallTieBreakOrderUsesPointsThenDecisiveWinsThenLandmarksThenTie() {
        let pointsDecision = engine.overallScore(comparisons: [
            comparison(id: "points-a", category: .eyesAndBrows, a: measurement(value: 1, points: 10), b: measurement(value: 1, points: 9)),
            comparison(id: "points-b", category: .jawAndLowerFace, a: measurement(value: 1, points: 0), b: measurement(value: 1, points: 2))
        ])

        let decisiveDecision = engine.overallScore(comparisons: [
            comparison(id: "dominant-a", category: .eyesAndBrows, strategy: .higherValueWins, a: measurement(value: 10), b: measurement(value: 5)),
            comparison(id: "narrow-b", category: .jawAndLowerFace, strategy: .higherValueWins, a: measurement(value: 9.5), b: measurement(value: 10))
        ])

        let landmarkComparisons = [
            comparison(id: "equal-a", category: .eyesAndBrows, strategy: .higherValueWins, a: measurement(value: 10), b: measurement(value: 8)),
            comparison(id: "equal-b", category: .jawAndLowerFace, strategy: .higherValueWins, a: measurement(value: 8), b: measurement(value: 10))
        ]
        let landmarkDecision = engine.overallScore(
            comparisons: landmarkComparisons,
            personALandmarkOverall: 72,
            personBLandmarkOverall: 69
        )
        let finalTie = engine.overallScore(
            comparisons: landmarkComparisons,
            personALandmarkOverall: 70,
            personBLandmarkOverall: 70
        )

        #expect(pointsDecision.overallWinner == .personB)
        #expect(pointsDecision.overallMethod == .totalBackendPoints)
        #expect(decisiveDecision.overallWinner == .personA)
        #expect(decisiveDecision.overallMethod == .clearOrDominantWins)
        #expect(landmarkDecision.overallWinner == .personA)
        #expect(landmarkDecision.overallMethod == .landmarkOverallScore)
        #expect(finalTie.overallWinner == .tie)
        #expect(finalTie.overallMethod == .finalTie)
    }

    @Test func noCountableComparisonsProduceInconclusiveOverallOutcome() {
        let summary = engine.overallScore(comparisons: [
            comparison(id: "missing", category: .unsupported, a: .missing(), b: .missing())
        ])

        #expect(summary.overallWinner == .inconclusive)
        #expect(summary.overallMethod == .noComparableRatios)
        #expect(summary.totalExcluded == 1)
    }

    @Test func backendOverallScoresResolveAValueOnlyGeometryBattle() {
        let summary = engine.overallScore(
            comparisons: [
                comparison(
                    id: "value-only",
                    category: .facialStructure,
                    strategy: .notComparable,
                    a: measurement(value: 1.82, unit: nil, points: nil),
                    b: measurement(value: 1.74, unit: nil, points: nil)
                )
            ],
            personALandmarkOverall: 30.73,
            personBLandmarkOverall: 29.28
        )

        #expect(summary.countedComparisons == 0)
        #expect(summary.inconclusive == 1)
        #expect(summary.unsupported == 0)
        #expect(summary.overallWinner == .personA)
        #expect(summary.overallMethod == .landmarkOverallScore)
    }
}

private extension RatioBattleScoringEngineTests {
    func measurement(
        value: Double?,
        unit: String? = "ratio",
        points: Double? = nil,
        supported: Bool = true,
        reason: String? = nil,
        returned: Bool = true
    ) -> RatioMeasurement {
        RatioMeasurement(
            value: value,
            unit: unit,
            points: points,
            rank: nil,
            supported: supported,
            unsupportedReason: reason,
            details: [:],
            source: returned ? .dataRatioRankings : .missing,
            wasReturned: returned
        )
    }

    func configuration(
        id: String = "metric",
        category: RatioCategory = .facialProportions,
        strategy: RatioComparisonStrategy = .notComparable,
        ideal: RatioIdealReference? = nil,
        weight: RatioMetricWeight = .standard,
        counts: Bool = true
    ) -> RatioMetricConfiguration {
        RatioMetricConfiguration(
            metricID: id,
            category: category,
            strategy: strategy,
            idealReference: ideal,
            weight: weight,
            countsTowardTotal: counts
        )
    }

    func score(
        a: RatioMeasurement,
        b: RatioMeasurement,
        strategy: RatioComparisonStrategy = .notComparable
    ) -> RatioScoringResult {
        engine.score(
            personA: a,
            personB: b,
            configuration: configuration(strategy: strategy),
            comparisonStrategy: strategy
        )
    }

    func comparison(
        id: String,
        category: RatioCategory,
        strategy: RatioComparisonStrategy = .notComparable,
        weight: RatioMetricWeight = .standard,
        a: RatioMeasurement,
        b: RatioMeasurement
    ) -> RatioComparison {
        let config = configuration(id: id, category: category, strategy: strategy, weight: weight)
        let result = engine.score(
            personA: a,
            personB: b,
            configuration: config,
            comparisonStrategy: strategy
        )
        return RatioComparison(
            id: id,
            backendMetricKey: id,
            displayName: id,
            shortExplanation: "Test metric",
            category: category,
            personA: a,
            personB: b,
            unit: a.unit ?? b.unit,
            scoringDirection: .unknown,
            idealReference: nil,
            metricConfiguration: config,
            outcome: RatioOutcome(scoringResult: result, backendConfidence: nil),
            displayOrder: 0
        )
    }
}

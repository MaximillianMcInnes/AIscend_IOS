//
//  RatioBattleScoringEngine.swift
//  AIscend
//

import Foundation

enum RatioScoringUnit: String, Equatable, Sendable {
    case degrees
    case percentagePoints
    case ratio
    case normalizedValue
    case unspecified

    static func normalize(_ rawUnit: String?) -> RatioScoringUnit? {
        // Current geometry-only Mog Battle responses omit units while still
        // returning the same canonical metric for both participants. Preserve
        // that distinction from an unknown, non-empty unit: the values can be
        // displayed together, but they still need points, an ideal, or an
        // explicit direction before they can affect a winner.
        guard let rawUnit else { return .unspecified }
        let value = rawUnit.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch value {
        // The Mog Battle geometry response uses an empty unit for
        // dimensionless facial ratios. Treat it exactly like "ratio".
        case "": return .ratio
        case "degree", "degrees", "deg", "°": return .degrees
        case "%", "percent", "percentage", "percentage_point", "percentage_points": return .percentagePoints
        case "ratio", "unitless", "decimal": return .ratio
        case "normalized", "normalised", "normalized_value", "normalised_value": return .normalizedValue
        default: return nil
        }
    }
}

struct RatioMarginStrengthThresholds: Equatable, Sendable {
    var negligibleUpperBound: Double
    var narrowUpperBound: Double
    var clearUpperBound: Double

    static let `default` = RatioMarginStrengthThresholds(
        negligibleUpperBound: 0.02,
        narrowUpperBound: 0.10,
        clearUpperBound: 0.25
    )

    func strength(for normalizedMargin: Double) -> RatioMarginStrength {
        let value = max(0, normalizedMargin)
        if value <= negligibleUpperBound { return .negligible }
        if value <= narrowUpperBound { return .narrow }
        if value <= clearUpperBound { return .clear }
        return .dominant
    }
}

struct RatioBattleScoringEngine: Sendable {
    let tolerances: RatioComparisonTolerances
    let marginThresholds: RatioMarginStrengthThresholds

    init(
        tolerances: RatioComparisonTolerances = .default,
        marginThresholds: RatioMarginStrengthThresholds = .default
    ) {
        self.tolerances = tolerances
        self.marginThresholds = marginThresholds
    }

    func score(
        personA: RatioMeasurement,
        personB: RatioMeasurement,
        configuration: RatioMetricConfiguration,
        comparisonStrategy: RatioComparisonStrategy,
        idealTarget: Double? = nil,
        idealRange: ClosedRange<Double>? = nil,
        backendDeclaredWinner: RatioWinner? = nil,
        backendCountsTowardTotal: Bool? = nil
    ) -> RatioScoringResult {
        let metric = configuration.metricID

        guard personA.wasReturned, personB.wasReturned else {
            return excluded(
                metric: metric,
                winner: .unsupported,
                strategy: comparisonStrategy,
                personA: personA,
                personB: personB,
                reason: "A required participant measurement was not returned.",
                debugReason: "required measurement missing; wasReturned A=\(personA.wasReturned) B=\(personB.wasReturned)"
            )
        }

        guard personA.supported, personB.supported else {
            let reasons = [personA.unsupportedReason, personB.unsupportedReason]
                .compactMap { $0 }
                .filter { !$0.isEmpty }
            return excluded(
                metric: metric,
                winner: .unsupported,
                strategy: comparisonStrategy,
                personA: personA,
                personB: personB,
                reason: reasons.first ?? "The backend marked this metric unsupported.",
                debugReason: "backend support flags A=\(personA.supported) B=\(personB.supported); reasons=\(reasons.joined(separator: " | "))"
            )
        }

        guard finite(personA.value) != nil, finite(personB.value) != nil else {
            return excluded(
                metric: metric,
                winner: .unsupported,
                strategy: comparisonStrategy,
                personA: personA,
                personB: personB,
                reason: "The values required for a comparison are unavailable.",
                debugReason: "required raw values nil"
            )
        }
        guard compatibleValues(personA: personA, personB: personB) != nil else {
            return compatibilityFailure(
                metric: metric,
                personA: personA,
                personB: personB,
                strategy: comparisonStrategy
            )
        }

        let pointsA = finite(personA.points)
        let pointsB = finite(personB.points)
        if let pointsA, let pointsB {
            return scoredResult(
                metric: metric,
                personA: personA,
                personB: personB,
                scoreA: pointsA,
                scoreB: pointsB,
                tolerance: tolerances.points,
                higherWins: true,
                method: .backendPoints,
                strategy: .higherPointsWins,
                confidence: .high,
                counts: backendCountsTowardTotal ?? configuration.countsTowardTotal,
                explanation: "Backend scoring points are available for both participants, so the higher points contribution wins.",
                detail: "points hierarchy"
            )
        }

        let validatedIdeal = validatedIdealReference(
            configuration: configuration,
            comparisonStrategy: comparisonStrategy,
            idealTarget: idealTarget,
            idealRange: idealRange
        )
        let hasFallbackRule = validatedIdeal != nil
            || isExplicitRawStrategy(comparisonStrategy, configuration: configuration)
            || (comparisonStrategy == .backendDeclaredWinner && configuration.strategy == .backendDeclaredWinner)

        if (pointsA == nil) != (pointsB == nil), !hasFallbackRule {
            return excluded(
                metric: metric,
                winner: .inconclusive,
                strategy: comparisonStrategy,
                personA: personA,
                personB: personB,
                reason: "Only one participant has backend points and no validated fallback rule is available.",
                debugReason: "one-sided points A=\(String(describing: pointsA)) B=\(String(describing: pointsB)); no fallback"
            )
        }

        if comparisonStrategy == .lowerDistanceFromIdealWins {
            guard let validatedIdeal else {
                return excluded(
                    metric: metric,
                    winner: .inconclusive,
                    strategy: comparisonStrategy,
                    personA: personA,
                    personB: personB,
                    reason: "The ideal reference required for this comparison is unavailable or invalid.",
                    debugReason: "ideal strategy configured without a validated target or range"
                )
            }
            return scoreUsingIdeal(
                metric: metric,
                personA: personA,
                personB: personB,
                configuration: configuration,
                reference: validatedIdeal,
                counts: backendCountsTowardTotal ?? configuration.countsTowardTotal
            )
        }

        if comparisonStrategy == .higherValueWins || comparisonStrategy == .lowerValueWins {
            guard isExplicitRawStrategy(comparisonStrategy, configuration: configuration) else {
                return excluded(
                    metric: metric,
                    winner: .inconclusive,
                    strategy: comparisonStrategy,
                    personA: personA,
                    personB: personB,
                    reason: "A raw-value direction was not explicitly configured for this metric.",
                    debugReason: "requested raw strategy \(comparisonStrategy.rawValue) differs from metric configuration \(configuration.strategy.rawValue)"
                )
            }
            return scoreUsingExplicitRawDirection(
                metric: metric,
                personA: personA,
                personB: personB,
                configuration: configuration,
                strategy: comparisonStrategy,
                counts: backendCountsTowardTotal ?? configuration.countsTowardTotal
            )
        }

        if comparisonStrategy == .backendDeclaredWinner {
            guard configuration.strategy == .backendDeclaredWinner,
                  let backendDeclaredWinner,
                  [.personA, .personB, .tie].contains(backendDeclaredWinner) else {
                return excluded(
                    metric: metric,
                    winner: .inconclusive,
                    strategy: comparisonStrategy,
                    personA: personA,
                    personB: personB,
                    reason: "The backend did not provide a usable declared winner.",
                    debugReason: "backend-declared strategy missing configuration or valid winner"
                )
            }

            let result = RatioScoringResult(
                winner: backendDeclaredWinner,
                methodUsed: .backendDeclaredWinner,
                strategy: .backendDeclaredWinner,
                personAScore: nil,
                personBScore: nil,
                rawMargin: nil,
                normalizedMargin: nil,
                marginStrength: nil,
                confidence: .low,
                countsTowardTotal: backendCountsTowardTotal ?? configuration.countsTowardTotal,
                userFacingExplanation: "The backend supplied the comparison outcome for this metric.",
                debugExplanation: debugLine(
                    metric: metric,
                    personA: personA,
                    personB: personB,
                    strategy: comparisonStrategy,
                    distances: nil,
                    tolerance: nil,
                    winner: backendDeclaredWinner,
                    exclusionReason: nil
                ),
                exclusionReason: nil
            )
            log(result, metric: metric)
            return result
        }

        return excluded(
            metric: metric,
            winner: .inconclusive,
            strategy: comparisonStrategy,
            personA: personA,
            personB: personB,
            reason: "Raw measurements exist, but no legitimate better-or-worse rule is configured.",
            debugReason: "compatible raw values present without scoring rule"
        )
    }

    func overallScore(
        comparisons: [RatioComparison],
        personALandmarkOverall: Double? = nil,
        personBLandmarkOverall: Double? = nil
    ) -> RatioComparisonSummary {
        let countable = comparisons.filter(\.countsTowardTotal)
        let personAWins = countable.filter { $0.winner == .personA }.count
        let personBWins = countable.filter { $0.winner == .personB }.count
        let ties = countable.filter { $0.winner == .tie }.count
        let unsupported = comparisons.filter { $0.winner == .unsupported }.count
        let inconclusive = comparisons.filter { $0.winner == .inconclusive }.count
        let excluded = comparisons.count - countable.count

        let personAUnweighted = Double(personAWins) + Double(ties) * 0.5
        let personBUnweighted = Double(personBWins) + Double(ties) * 0.5
        let personAWeighted = countable.reduce(0.0) { total, comparison in
            total + awardedScore(for: .personA, comparison: comparison, weighted: true)
        }
        let personBWeighted = countable.reduce(0.0) { total, comparison in
            total + awardedScore(for: .personB, comparison: comparison, weighted: true)
        }

        let pointComparisons = countable.filter { $0.scoringMethod == .backendPoints }
        let personATotalPoints = pointComparisons.isEmpty ? nil : pointComparisons.compactMap(\.personAPoints).reduce(0, +)
        let personBTotalPoints = pointComparisons.isEmpty ? nil : pointComparisons.compactMap(\.personBPoints).reduce(0, +)
        let personAClear = decisiveWins(for: .personA, comparisons: countable)
        let personBClear = decisiveWins(for: .personB, comparisons: countable)
        let categoryScores = makeCategoryScores(comparisons)

        let overall = overallWinner(
            countedComparisons: countable.count,
            personAWeighted: personAWeighted,
            personBWeighted: personBWeighted,
            personATotalPoints: personATotalPoints,
            personBTotalPoints: personBTotalPoints,
            personAClearWins: personAClear,
            personBClearWins: personBClear,
            personALandmarkOverall: finite(personALandmarkOverall),
            personBLandmarkOverall: finite(personBLandmarkOverall)
        )

        let summary = RatioComparisonSummary(
            personATotalPoints: personATotalPoints,
            personBTotalPoints: personBTotalPoints,
            personAWins: personAWins,
            personBWins: personBWins,
            ties: ties,
            inconclusive: inconclusive,
            unsupported: unsupported,
            countedComparisons: countable.count,
            totalComparisons: comparisons.count,
            personALosses: personBWins,
            personBLosses: personAWins,
            totalExcluded: excluded,
            personAUnweightedWinScore: personAUnweighted,
            personBUnweightedWinScore: personBUnweighted,
            personAWeightedWinScore: personAWeighted,
            personBWeightedWinScore: personBWeighted,
            personAClearOrDominantWins: personAClear,
            personBClearOrDominantWins: personBClear,
            personACategoryWins: categoryScores.filter { $0.winner == .personA }.count,
            personBCategoryWins: categoryScores.filter { $0.winner == .personB }.count,
            tiedCategories: categoryScores.filter { $0.winner == .tie }.count,
            categoryScores: categoryScores,
            personALandmarkOverall: finite(personALandmarkOverall),
            personBLandmarkOverall: finite(personBLandmarkOverall),
            overallWinner: overall.winner,
            overallMethod: overall.method,
            overallExplanation: overall.explanation,
            overallDebugExplanation: overall.debug
        )

        #if DEBUG
        print("[RatioBattleScoring] overall winner=\(summary.overallWinner.rawValue) method=\(summary.overallMethod.rawValue) weightedA=\(personAWeighted) weightedB=\(personBWeighted) pointsA=\(String(describing: personATotalPoints)) pointsB=\(String(describing: personBTotalPoints)) excluded=\(excluded)")
        #endif
        return summary
    }
}

private extension RatioBattleScoringEngine {
    struct OverallDecision {
        let winner: RatioWinner
        let method: RatioOverallScoringMethod
        let explanation: String
        let debug: String
    }

    func scoreUsingIdeal(
        metric: String,
        personA: RatioMeasurement,
        personB: RatioMeasurement,
        configuration: RatioMetricConfiguration,
        reference: RatioIdealReference,
        counts: Bool
    ) -> RatioScoringResult {
        guard let values = compatibleValues(personA: personA, personB: personB) else {
            return compatibilityFailure(metric: metric, personA: personA, personB: personB, strategy: .lowerDistanceFromIdealWins)
        }
        let tolerance = tolerances.valueTolerance(for: personA.unit)

        if let target = reference.target {
            let distanceA = abs(values.a - target)
            let distanceB = abs(values.b - target)
            return scoredResult(
                metric: metric,
                personA: personA,
                personB: personB,
                scoreA: distanceA,
                scoreB: distanceB,
                tolerance: tolerance,
                higherWins: false,
                method: .idealTarget,
                strategy: .lowerDistanceFromIdealWins,
                confidence: .medium,
                counts: counts,
                explanation: "The measurement closer to the validated ideal target wins.",
                detail: "target=\(target); distanceA=\(distanceA); distanceB=\(distanceB)"
            )
        }

        guard let lower = reference.lowerBound, let upper = reference.upperBound else {
            return excluded(
                metric: metric,
                winner: .inconclusive,
                strategy: .lowerDistanceFromIdealWins,
                personA: personA,
                personB: personB,
                reason: "The validated ideal range is incomplete.",
                debugReason: "ideal range missing lower or upper bound"
            )
        }

        let distanceA = distanceFromRange(values.a, lower: lower, upper: upper)
        let distanceB = distanceFromRange(values.b, lower: lower, upper: upper)
        return scoredResult(
            metric: metric,
            personA: personA,
            personB: personB,
            scoreA: distanceA,
            scoreB: distanceB,
            tolerance: tolerance,
            higherWins: false,
            method: .idealRange,
            strategy: .lowerDistanceFromIdealWins,
            confidence: .medium,
            counts: counts,
            explanation: distanceA == 0 && distanceB == 0
                ? "Both measurements are inside the validated ideal range, so this comparison is a tie."
                : "Distance to the nearest boundary of the validated ideal range determines the winner.",
            detail: "range=\(lower)...\(upper); distanceA=\(distanceA); distanceB=\(distanceB)"
        )
    }

    func scoreUsingExplicitRawDirection(
        metric: String,
        personA: RatioMeasurement,
        personB: RatioMeasurement,
        configuration: RatioMetricConfiguration,
        strategy: RatioComparisonStrategy,
        counts: Bool
    ) -> RatioScoringResult {
        guard let values = compatibleValues(personA: personA, personB: personB) else {
            return compatibilityFailure(metric: metric, personA: personA, personB: personB, strategy: strategy)
        }
        let higherWins = strategy == .higherValueWins
        return scoredResult(
            metric: metric,
            personA: personA,
            personB: personB,
            scoreA: values.a,
            scoreB: values.b,
            tolerance: tolerances.valueTolerance(for: personA.unit),
            higherWins: higherWins,
            method: higherWins ? .explicitHigherValue : .explicitLowerValue,
            strategy: strategy,
            confidence: .low,
            counts: counts,
            explanation: higherWins
                ? "This metric explicitly defines a higher raw value as preferable."
                : "This metric explicitly defines a lower raw value as preferable.",
            detail: "explicit raw direction"
        )
    }

    func compatibleValues(
        personA: RatioMeasurement,
        personB: RatioMeasurement
    ) -> (a: Double, b: Double)? {
        guard let valueA = finite(personA.value), let valueB = finite(personB.value) else { return nil }
        guard let unitA = RatioScoringUnit.normalize(personA.unit),
              let unitB = RatioScoringUnit.normalize(personB.unit),
              unitA == unitB else { return nil }
        return (valueA, valueB)
    }

    func compatibilityFailure(
        metric: String,
        personA: RatioMeasurement,
        personB: RatioMeasurement,
        strategy: RatioComparisonStrategy
    ) -> RatioScoringResult {
        let valueA = finite(personA.value)
        let valueB = finite(personB.value)
        guard valueA != nil, valueB != nil else {
            return excluded(
                metric: metric,
                winner: .unsupported,
                strategy: strategy,
                personA: personA,
                personB: personB,
                reason: "A value required by this scoring method is unavailable.",
                debugReason: "required values nil A=\(String(describing: valueA)) B=\(String(describing: valueB))"
            )
        }

        let unitA = RatioScoringUnit.normalize(personA.unit)
        let unitB = RatioScoringUnit.normalize(personB.unit)
        if unitA == nil || unitB == nil {
            return excluded(
                metric: metric,
                winner: .unsupported,
                strategy: strategy,
                personA: personA,
                personB: personB,
                reason: "The measurement unit could not be normalized safely.",
                debugReason: "unrecognized units A=\(personA.unit ?? "nil") B=\(personB.unit ?? "nil")"
            )
        }

        return excluded(
            metric: metric,
            winner: .inconclusive,
            strategy: strategy,
            personA: personA,
            personB: personB,
            reason: "The participant values use incompatible units and are not directly comparable.",
            debugReason: "incompatible normalized units A=\(unitA?.rawValue ?? "nil") B=\(unitB?.rawValue ?? "nil")"
        )
    }

    func scoredResult(
        metric: String,
        personA: RatioMeasurement,
        personB: RatioMeasurement,
        scoreA: Double,
        scoreB: Double,
        tolerance: Double,
        higherWins: Bool,
        method: RatioScoringMethod,
        strategy: RatioComparisonStrategy,
        confidence: RatioScoringConfidence,
        counts: Bool,
        explanation: String,
        detail: String
    ) -> RatioScoringResult {
        let margin = abs(scoreA - scoreB)
        let winner = compare(scoreA, scoreB, tolerance: tolerance, higherWins: higherWins)
        let normalized = normalizedDifference(scoreA, scoreB, tolerance: tolerance)
        let result = RatioScoringResult(
            winner: winner,
            methodUsed: method,
            strategy: strategy,
            personAScore: scoreA,
            personBScore: scoreB,
            rawMargin: margin,
            normalizedMargin: normalized,
            marginStrength: marginThresholds.strength(for: normalized),
            confidence: confidence,
            countsTowardTotal: counts,
            userFacingExplanation: explanation,
            debugExplanation: debugLine(
                metric: metric,
                personA: personA,
                personB: personB,
                strategy: strategy,
                distances: detail,
                tolerance: tolerance,
                winner: winner,
                exclusionReason: nil
            ),
            exclusionReason: nil
        )
        log(result, metric: metric)
        return result
    }

    func excluded(
        metric: String,
        winner: RatioWinner,
        strategy: RatioComparisonStrategy,
        personA: RatioMeasurement,
        personB: RatioMeasurement,
        reason: String,
        debugReason: String
    ) -> RatioScoringResult {
        let result = RatioScoringResult(
            winner: winner,
            methodUsed: .excluded,
            strategy: strategy,
            personAScore: nil,
            personBScore: nil,
            rawMargin: nil,
            normalizedMargin: nil,
            marginStrength: nil,
            confidence: .none,
            countsTowardTotal: false,
            userFacingExplanation: reason,
            debugExplanation: debugLine(
                metric: metric,
                personA: personA,
                personB: personB,
                strategy: strategy,
                distances: nil,
                tolerance: nil,
                winner: winner,
                exclusionReason: debugReason
            ),
            exclusionReason: reason
        )
        log(result, metric: metric)
        return result
    }

    func validatedIdealReference(
        configuration: RatioMetricConfiguration,
        comparisonStrategy: RatioComparisonStrategy,
        idealTarget: Double?,
        idealRange: ClosedRange<Double>?
    ) -> RatioIdealReference? {
        guard comparisonStrategy == .lowerDistanceFromIdealWins,
              configuration.strategy == .lowerDistanceFromIdealWins else { return nil }
        if let configured = configuration.idealReference { return configured }
        if let target = finite(idealTarget) {
            return RatioIdealReference(target: target, sourceDescription: "Validated metric configuration")
        }
        if let idealRange {
            return RatioIdealReference(
                lowerBound: idealRange.lowerBound,
                upperBound: idealRange.upperBound,
                sourceDescription: "Validated metric configuration"
            )
        }
        return nil
    }

    func isExplicitRawStrategy(
        _ strategy: RatioComparisonStrategy,
        configuration: RatioMetricConfiguration
    ) -> Bool {
        (strategy == .higherValueWins || strategy == .lowerValueWins)
            && configuration.strategy == strategy
    }

    func compare(_ first: Double, _ second: Double, tolerance: Double, higherWins: Bool) -> RatioWinner {
        if abs(first - second) <= max(0, tolerance) { return .tie }
        if higherWins { return first > second ? .personA : .personB }
        return first < second ? .personA : .personB
    }

    func normalizedDifference(_ first: Double, _ second: Double, tolerance: Double) -> Double {
        let denominator = max(abs(first), abs(second), max(tolerance, Double.leastNonzeroMagnitude))
        return min(1, abs(first - second) / denominator)
    }

    func distanceFromRange(_ value: Double, lower: Double, upper: Double) -> Double {
        if value < lower { return lower - value }
        if value > upper { return value - upper }
        return 0
    }

    func finite(_ value: Double?) -> Double? {
        value.flatMap { $0.isFinite ? $0 : nil }
    }

    func awardedScore(for participant: RatioWinner, comparison: RatioComparison, weighted: Bool) -> Double {
        let weight = weighted ? comparison.metricWeight.rawValue : 1
        if comparison.winner == participant { return weight }
        if comparison.winner == .tie { return weight * 0.5 }
        return 0
    }

    func decisiveWins(for participant: RatioWinner, comparisons: [RatioComparison]) -> Int {
        comparisons.filter {
            $0.winner == participant && ($0.marginStrength == .clear || $0.marginStrength == .dominant)
        }.count
    }

    func makeCategoryScores(_ comparisons: [RatioComparison]) -> [CategoryBattleScore] {
        RatioCategory.allCases.compactMap { category in
            let all = comparisons.filter { $0.category == category }
            guard !all.isEmpty else { return nil }
            let countable = all.filter(\.countsTowardTotal)
            let aWins = countable.filter { $0.winner == .personA }.count
            let bWins = countable.filter { $0.winner == .personB }.count
            let ties = countable.filter { $0.winner == .tie }.count
            let aScore = countable.reduce(0.0) { $0 + awardedScore(for: .personA, comparison: $1, weighted: true) }
            let bScore = countable.reduce(0.0) { $0 + awardedScore(for: .personB, comparison: $1, weighted: true) }
            let pointComparisons = countable.filter { $0.scoringMethod == .backendPoints }
            let aPoints = pointComparisons.isEmpty ? nil : pointComparisons.compactMap(\.personAPoints).reduce(0, +)
            let bPoints = pointComparisons.isEmpty ? nil : pointComparisons.compactMap(\.personBPoints).reduce(0, +)
            let winner: RatioWinner
            let method: RatioCategoryScoringMethod
            if countable.isEmpty {
                winner = .inconclusive
                method = .noComparableRatios
            } else if abs(aScore - bScore) > tolerances.normalizedValues {
                winner = aScore > bScore ? .personA : .personB
                method = .weightedRatioWins
            } else if let aPoints, let bPoints, abs(aPoints - bPoints) > tolerances.points {
                winner = aPoints > bPoints ? .personA : .personB
                method = .totalBackendPoints
            } else {
                winner = .tie
                method = .finalTie
            }
            let strongestA = countable
                .filter { $0.winner == .personA && $0.normalizedMargin != nil }
                .max { ($0.normalizedMargin ?? 0) < ($1.normalizedMargin ?? 0) }
            let strongestB = countable
                .filter { $0.winner == .personB && $0.normalizedMargin != nil }
                .max { ($0.normalizedMargin ?? 0) < ($1.normalizedMargin ?? 0) }
            let closest = countable
                .filter { $0.normalizedMargin != nil }
                .min { ($0.normalizedMargin ?? .greatestFiniteMagnitude) < ($1.normalizedMargin ?? .greatestFiniteMagnitude) }

            return CategoryBattleScore(
                category: category,
                personAWins: aWins,
                personBWins: bWins,
                ties: ties,
                excluded: all.count - countable.count,
                personAWeightedScore: aScore,
                personBWeightedScore: bScore,
                personATotalBackendPoints: aPoints,
                personBTotalBackendPoints: bPoints,
                winner: winner,
                method: method,
                strongestPersonAMetricID: strongestA?.id,
                strongestPersonBMetricID: strongestB?.id,
                closestMetricID: closest?.id,
                completedMetricIDs: all.map(\.id)
            )
        }
    }

    func overallWinner(
        countedComparisons: Int,
        personAWeighted: Double,
        personBWeighted: Double,
        personATotalPoints: Double?,
        personBTotalPoints: Double?,
        personAClearWins: Int,
        personBClearWins: Int,
        personALandmarkOverall: Double?,
        personBLandmarkOverall: Double?
    ) -> OverallDecision {
        guard countedComparisons > 0 else {
            if let personALandmarkOverall, let personBLandmarkOverall {
                if abs(personALandmarkOverall - personBLandmarkOverall) > tolerances.percentages {
                    let winner: RatioWinner = personALandmarkOverall > personBLandmarkOverall ? .personA : .personB
                    return .init(
                        winner: winner,
                        method: .landmarkOverallScore,
                        explanation: "Individual ratio scoring was unavailable, so the backend overall scores determined the winner.",
                        debug: "countedComparisons=0; landmark overall A=\(personALandmarkOverall) B=\(personBLandmarkOverall)"
                    )
                }

                return .init(
                    winner: .tie,
                    method: .finalTie,
                    explanation: "Individual ratio scoring was unavailable and the backend overall scores were tied.",
                    debug: "countedComparisons=0; tied landmark overall A=\(personALandmarkOverall) B=\(personBLandmarkOverall)"
                )
            }

            return .init(
                winner: .inconclusive,
                method: .noComparableRatios,
                explanation: "No supported, conclusive ratio comparisons counted toward the overall battle.",
                debug: "countedComparisons=0"
            )
        }

        // The backend's overall score is the battle's declared result (it is
        // what the scorecard, history and share card show), so it decides the
        // headline whenever it separates the two faces. Ratio wins explain it.
        if let personALandmarkOverall, let personBLandmarkOverall,
           abs(personALandmarkOverall - personBLandmarkOverall) > tolerances.percentages {
            let winner: RatioWinner = personALandmarkOverall > personBLandmarkOverall ? .personA : .personB
            return .init(
                winner: winner,
                method: .landmarkOverallScore,
                explanation: "The overall facial score decided the winner. The ratio breakdown shows where each face led.",
                debug: "landmark overall A=\(personALandmarkOverall) B=\(personBLandmarkOverall); weighted A=\(personAWeighted) B=\(personBWeighted)"
            )
        }

        if abs(personAWeighted - personBWeighted) > tolerances.normalizedValues {
            let winner: RatioWinner = personAWeighted > personBWeighted ? .personA : .personB
            return .init(
                winner: winner,
                method: .weightedRatioWins,
                explanation: "The overall winner was determined by weighted ratio wins.",
                debug: "weighted scores A=\(personAWeighted) B=\(personBWeighted)"
            )
        }

        if let personATotalPoints, let personBTotalPoints,
           abs(personATotalPoints - personBTotalPoints) > tolerances.points {
            let winner: RatioWinner = personATotalPoints > personBTotalPoints ? .personA : .personB
            return .init(
                winner: winner,
                method: .totalBackendPoints,
                explanation: "Weighted ratio wins were tied, so total backend points determined the winner.",
                debug: "weighted tie; backend points A=\(personATotalPoints) B=\(personBTotalPoints)"
            )
        }

        if personAClearWins != personBClearWins {
            let winner: RatioWinner = personAClearWins > personBClearWins ? .personA : .personB
            return .init(
                winner: winner,
                method: .clearOrDominantWins,
                explanation: "Weighted wins and backend points were tied, so clear or dominant ratio wins determined the winner.",
                debug: "clear/dominant wins A=\(personAClearWins) B=\(personBClearWins)"
            )
        }

        if let personALandmarkOverall, let personBLandmarkOverall,
           abs(personALandmarkOverall - personBLandmarkOverall) > tolerances.percentages {
            let winner: RatioWinner = personALandmarkOverall > personBLandmarkOverall ? .personA : .personB
            return .init(
                winner: winner,
                method: .landmarkOverallScore,
                explanation: "All ratio tie-breakers were level, so the landmark overall score determined the winner.",
                debug: "landmark overall A=\(personALandmarkOverall) B=\(personBLandmarkOverall)"
            )
        }

        return .init(
            winner: .tie,
            method: .finalTie,
            explanation: "The battle remained tied after weighted wins, backend points, decisive wins, and landmark overall scores.",
            debug: "all configured tie-breakers tied or unavailable"
        )
    }

    func debugLine(
        metric: String,
        personA: RatioMeasurement,
        personB: RatioMeasurement,
        strategy: RatioComparisonStrategy,
        distances: String?,
        tolerance: Double?,
        winner: RatioWinner,
        exclusionReason: String?
    ) -> String {
        let fields: [String?] = [
            "metric=\(metric)",
            "values A=\(String(describing: personA.value)) B=\(String(describing: personB.value))",
            "points A=\(String(describing: personA.points)) B=\(String(describing: personB.points))",
            "units A=\(personA.unit ?? "nil") B=\(personB.unit ?? "nil")",
            "strategy=\(strategy.rawValue)",
            distances.map { "distances=\($0)" },
            tolerance.map { "tolerance=\($0)" },
            "winner=\(winner.rawValue)",
            exclusionReason.map { "exclusion=\($0)" }
        ]
        return fields.compactMap { $0 }.joined(separator: "; ")
    }

    func log(_ result: RatioScoringResult, metric: String) {
        #if DEBUG
        print("[RatioBattleScoring] \(result.debugExplanation)")
        #endif
    }
}

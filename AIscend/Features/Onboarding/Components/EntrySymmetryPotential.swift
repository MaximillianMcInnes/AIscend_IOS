//
//  EntrySymmetryPotential.swift
//  AIscend
//

import Foundation

/// Shared "projected with consistent use" math for the onboarding potential/projection pages.
/// The uplift values are illustrative marketing projections, not measured predictions — every
/// surface that shows them must label them as projected/illustrative.
enum EntrySymmetryPotential {
    /// Projected uplift for a casual, unstructured approach (free / not paid).
    static let casualUpliftPoints: Double = 4
    /// Projected uplift when the plan is followed daily (never tied to buying Premium: v28 buyers read that as "paying for a better face").
    static let upliftPoints: Double = 19

    /// Projections never claim a perfect score.
    static let projectionCeiling: Double = 97

    static func casualScore(from score: Double) -> Double {
        max(score, min(projectionCeiling - 6, score + casualUpliftPoints))
    }

    static func projectedScore(from score: Double) -> Double {
        max(score, min(projectionCeiling, score + upliftPoints))
    }
}

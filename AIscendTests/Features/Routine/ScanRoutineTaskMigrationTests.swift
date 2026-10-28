//
//  ScanRoutineTaskMigrationTests.swift
//  AIscendTests
//

import Foundation
import Testing
@testable import AIscend

struct ScanRoutineTaskMigrationTests {
    /// Every step string the skin routine generator can emit.
    private let generatedSteps: [(String, ScanRoutineTaskFrequency)] = [
        ("Gentle cleanser", .am), ("Clean shave prep if shaving day", .am),
        ("Calming lightweight moisturiser", .am), ("Hydrating moisturiser", .am),
        ("Lightweight moisturiser", .am), ("Soothing moisturiser", .am), ("SPF 30+", .am),
        ("Gentle cleanser", .pm), ("Barrier-support moisturiser", .pm), ("Moisturiser", .pm),
        ("Calming moisturiser", .pm),
        ("BHA - 2-3x/week - Salicylic Acid (BHA) - Minor breakout pore support", .weekly),
        ("Retinol - 2-3x/week - Retinol, Retinal - Minor breakout turnover support", .weekly),
        ("Clay Mask - 1x/week - Bentonite, Kaolin - Minor breakout oil control", .weekly),
        ("Retinoid - 3-5x/week - Retinoid, Adapalene - Moderate acne turnover support", .weekly),
        ("Recovery Night - 1-2x/week - Centella, Panthenol, Ceramides - Moderate acne recovery support", .weekly),
        ("Prescription Retinoid - Per dermatologist - Prescription retinoid - Use only as directed", .weekly),
        ("Minimal Exfoliation - Low frequency - PHA - Avoid over-exfoliation", .weekly),
        ("AHA - 1x/week - Glycolic Acid, Lactic Acid - Clear skin smoothing", .weekly),
        ("Hydration Mask - 1-2x/week - Ceramides, Hyaluronic Acid - Hydration support", .weekly),
        ("Retinol Night - 2-5x/week - Retinol, Retinal, Peptides - Anti-ageing / collagen support", .weekly),
        ("Eye Retinol Treatment - 2-3x/week - Retinol eye cream, Peptides - Use lower strength", .weekly),
        ("AHA Exfoliation - 1-2x/week - Glycolic Acid, Lactic Acid - Brightens + smoother skin", .weekly),
        ("BHA + Clay Mask - 1-3x/week - Salicylic Acid, Kaolin Clay - Oil + pore control", .weekly),
        ("Brightening Treatment Night - 2-4x/week - Azelaic Acid, Retinol, Tranexamic Acid - Pigmentation support", .weekly),
        ("Cooling Eye Treatment - 2-4x/week - Caffeine, Cooling masks - Temporary improvement", .weekly),
        ("Barrier Recovery Night - 1-3x/week - Centella, Panthenol, Ceramides - Reduce irritation", .weekly)
    ]

    @Test func everyGeneratedSkinStepBecomesAValidAction() {
        let basis = SkinCareScanStepCatalog.basis(triggerValue: "Clear skin + Face redness")
        for (step, frequency) in generatedSteps {
            let action = SkinCareScanStepCatalog.action(for: step, frequency: frequency)
            #expect(action != nil, "no action for \(step)")
            guard let action else { continue }
            let violations = RoutineActionValidator.violations(
                title: action.title,
                guidance: action.guidance(basis: basis, frequency: frequency)
            )
            #expect(violations.isEmpty, "\(action.title): \(violations)")
        }
    }

    @Test func cautionsAndOptionalExtrasAreNotTasks() {
        for step in ["Avoid harsh scrubs", "Avoid irritation stacking", "Optional hydration support",
                     "Optional hydration serum", "Recovery-focused routine",
                     "Optional peptide/retinol-compatible routine if already tolerated"] {
            #expect(SkinCareScanStepCatalog.action(for: step, frequency: .pm) == nil, "\(step)")
        }
    }

    @Test func titlesReadNaturally() {
        #expect(SkinCareScanStepCatalog.action(for: "Clay Mask - 1x/week - Bentonite - Oil", frequency: .weekly)?.title == "Apply a clay mask")
        #expect(SkinCareScanStepCatalog.action(for: "Retinol Night - 2-5x/week - Retinol - Support", frequency: .weekly)?.title == "Apply retinol at night")
        #expect(SkinCareScanStepCatalog.action(for: "Cooling Eye Treatment - 2-4x/week - Caffeine - Temporary", frequency: .weekly)?.title == "Apply a cooling eye treatment")
        #expect(SkinCareScanStepCatalog.action(for: "Eye Retinol Treatment - 2-3x/week - Retinol - Lower", frequency: .weekly)?.title == "Apply an eye retinol treatment")
    }

    private func task(id: String = "scan1_task", title: String, frequency: ScanRoutineTaskFrequency = .am,
                      guidance: RoutineActionGuidance? = nil, edited: Bool = false) -> ScanGeneratedRoutineTask {
        ScanGeneratedRoutineTask(
            id: id, scanId: "scan1", userId: "u1", title: title, description: "", category: .skincareAM,
            frequency: frequency, priority: .medium, linkedFeature: "skin.skincare_routine", triggerValue: "Clear skin",
            estimatedMinutes: 2, xpReward: 10, isActive: true, isGeneratedFromScan: true,
            completedDates: ["2026-10-01"], currentStreak: 3, longestStreak: 5, lastCompletedDate: "2026-10-01",
            createdAt: nil, updatedAt: nil, guidance: guidance, isUserEdited: edited
        )
    }

    @Test func oldSkinStepIsUpgradedKeepingHistory() {
        let outcome = ScanRoutineTaskMigration.migrate([task(title: "Gentle cleanser")])
        #expect(outcome.upgraded.count == 1 && outcome.retired.isEmpty && outcome.needsWrite)
        let upgraded = outcome.kept.first
        #expect(upgraded?.title == "Wash your face with a gentle cleanser")
        #expect(upgraded?.id == "scan1_task" && upgraded?.currentStreak == 3 && upgraded?.completedDates == ["2026-10-01"])
        #expect(upgraded?.actionViolations.isEmpty == true)
    }

    @Test func vagueTaskWithNoReplacementIsRetired() {
        let outcome = ScanRoutineTaskMigration.migrate([task(title: "Facial Harmony Daily", frequency: .daily)])
        #expect(outcome.kept.isEmpty && outcome.retired.count == 1)
    }

    @Test func validAndUserEditedTasksAreLeftAlone() {
        let action = SkinCareScanStepCatalog.action(for: "SPF 30+", frequency: .am)!
        let valid = task(id: "a", title: action.title, guidance: action.guidance(basis: "Your scan picked up clear skin.", frequency: .am))
        let edited = task(id: "b", title: "Facial Harmony Daily", edited: true)
        let outcome = ScanRoutineTaskMigration.migrate([valid, edited])
        #expect(outcome.kept.map(\.id) == ["a", "b"])
        #expect(!outcome.needsWrite)
    }
}

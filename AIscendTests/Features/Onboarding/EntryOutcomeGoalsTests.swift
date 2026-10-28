//
//  EntryOutcomeGoalsTests.swift
//  AIscendTests
//

import Testing
@testable import AIscend

struct EntryOutcomeGoalsTests {
    @Test func onboardingOffersSixBroadOutcomeDirections() {
        #expect(EntryOutcomeGoal.allCases.count == 6)
        #expect(EntryOutcomeGoal.allCases.map(\.title) == [
            "More confidence",
            "Look better",
            "Better dating results",
            "A stronger social life",
            "Career & money",
            "A better life"
        ])
    }

    @Test func unorderedSelectionsResolveToStablePresentationOrder() {
        let selection: Set<EntryOutcomeGoal> = [.overallLife, .confidence, .dating]

        #expect(selection.ordered == [.confidence, .dating, .overallLife])
        #expect(selection.primary == .confidence)
    }

    @Test func broadOutcomePersonalizesTheStarterAction() throws {
        let confidenceAction = try #require(
            StarterGrowthActionCatalog.actions(for: .confidence, analysisGoal: .skin).first
        )
        let careerAction = try #require(
            StarterGrowthActionCatalog.actions(for: .career, analysisGoal: .skin).first
        )

        #expect(confidenceAction.id == "starter|presence_reset")
        #expect(confidenceAction.title == "Complete a presence reset")
        #expect(careerAction.id == "starter|professional_signal_reset")
        #expect(careerAction.description.contains("controllable detail"))
    }
}

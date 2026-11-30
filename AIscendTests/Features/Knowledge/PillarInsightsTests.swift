import Foundation
import Testing

@testable import AIscend

struct PillarInsightsTests {
    @Test func focusIsLargestImportanceWeightedGap() {
        // Gaps × weight: harmony 28×.35=9.8, symmetry 60×.2=12, dimorphism 36×.25=9, angularity 48×.2=9.6.
        let insights = PillarInsights(scores: [.harmony: 72, .symmetry: 40, .dimorphism: 64, .angularity: 52, .miscellaneous: 30])
        // Miscellaneous 70×.1=7: lowest raw score, but it counts least.
        #expect(insights.focus == .symmetry)
        #expect(insights.pageOrder.last?.pillar == .symmetry)
        #expect(insights.pageOrder.count == 5)
    }

    @Test func heavierPillarWinsAnEqualScore() {
        let insights = PillarInsights(scores: [.harmony: 60, .symmetry: 60, .dimorphism: 60, .angularity: 60, .miscellaneous: 60])
        #expect(insights.focus == .harmony)
    }

    @Test func missingScoresStayNilAndAreNeverPicked() {
        let insights = PillarInsights(scores: [.angularity: 90, .harmony: .nan])
        #expect(insights.entry(.harmony)?.score == nil)
        #expect(insights.entry(.symmetry)?.score == nil)
        #expect(insights.entry(.angularity)?.score == 90)
        #expect(insights.focus == .angularity)
        #expect(insights.entries.count == 5)
    }

    @Test func nothingMeasuredMeansNoFocus() {
        let insights = PillarInsights(scores: [:])
        #expect(insights.focus == nil)
        #expect(insights.focusReason == nil)
        #expect(insights.starterTasks().isEmpty)
        #expect(insights.entries.allSatisfy { $0.score == nil })
    }

    @Test func scoresAreClampedTo0Through100() {
        let insights = PillarInsights(scores: [.harmony: 140, .symmetry: -5])
        #expect(insights.entry(.harmony)?.score == 100)
        #expect(insights.entry(.symmetry)?.score == 0)
    }

    @Test func starterTasksSkipLimitedEvidenceAndHandleAnEmptyCatalogue() {
        let insights = PillarInsights(scores: [.angularity: 40])
        #expect(insights.starterTasks(from: []).isEmpty)

        func task(_ id: String, _ evidence: KnowledgeEvidence, pillar: FacePillar = .angularity) -> KnowledgeTask {
            KnowledgeTask(
                id: id, group: .lowerFace, title: id, cendiLine: "x", steps: ["x"], minutes: 5,
                cadence: .daily, slot: .anytime, pillars: [pillar], metricKeys: [], goals: [],
                changeability: .trainable, evidence: evidence, isSafety: false,
                source: "topics/x.md", reviewIDs: [], caution: evidence == .limited ? "x" : nil
            )
        }
        let catalogue = [task("a", .mixed), task("b", .limited), task("c", .established),
                         task("d", .established, pillar: .harmony), task("e", .mixed), task("f", .mixed)]
        #expect(insights.starterTasks(from: catalogue).map(\.id) == ["c", "a", "e"])
        // Any pillar, not just the focus: each explainer page shows its own "this week" pick.
        #expect(insights.starterTasks(for: .harmony, from: catalogue, limit: 1).map(\.id) == ["d"])
        #expect(PillarInsights(scores: [:]).starterTasks(for: .angularity, from: catalogue, limit: 1).map(\.id) == ["c"])
    }

    @Test func readsPillarsFromAScan() throws {
        let json = #"""
        {"data": {
          "landmark_ratings": {"harmony": 63.3, "angularity": 67, "symmetry": 90, "dimorphism": 46.4},
          "Scores": {"overall": 80, "skin": 78, "eyes": 72}
        }}
        """#
        let scan = try JSONDecoder().decode(ScanResult.self, from: Data(json.utf8))
        let insights = PillarInsights(scan: scan)
        #expect(insights.entry(.harmony)?.score == 63.3)
        #expect(insights.entry(.miscellaneous)?.score == 75)
        #expect(insights.focus == .dimorphism)
    }

    @Test func gateShowsOncePerUser() {
        let defaults = UserDefaults(suiteName: "PillarsExplainerGateTests")!
        defaults.removePersistentDomain(forName: "PillarsExplainerGateTests")
        #expect(!PillarsExplainerGate.isPending(for: "u1", defaults: defaults))
        PillarsExplainerGate.markPending(for: "u1", defaults: defaults)
        #expect(PillarsExplainerGate.isPending(for: "u1", defaults: defaults))
        PillarsExplainerGate.markSeen(for: "u1", defaults: defaults)
        PillarsExplainerGate.markPending(for: "u1", defaults: defaults)
        #expect(!PillarsExplainerGate.isPending(for: "u1", defaults: defaults))
        #expect(!PillarsExplainerGate.isPending(for: nil, defaults: defaults))
    }
}

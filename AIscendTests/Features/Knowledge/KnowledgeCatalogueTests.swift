import Testing

@testable import AIscend

struct KnowledgeCatalogueTests {
    @Test func catalogueIsValid() {
        #expect(KnowledgeCatalogue.validationProblems() == [])
    }

    @Test func validatorCatchesBadTasks() {
        let bad = KnowledgeTask(
            id: "Bad ID", group: .structure, title: "", cendiLine: "Top 1% jaw guaranteed", steps: [],
            minutes: 0, cadence: .daily, slot: .anytime, pillars: [], metricKeys: [], goals: [],
            changeability: .fixed, evidence: .limited, isSafety: false, source: "x", reviewIDs: [], caution: nil
        )
        #expect(KnowledgeCatalogue.validationProblems([bad, bad]).count >= 10)
    }
}

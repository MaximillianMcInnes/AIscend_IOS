import Testing
@testable import AIscend

@Suite("Weakest locked area picker")
struct ResultsWeakestLockedAreaTests {
    @Test func picksTheLowestScoredArea() {
        #expect(ResultsWeakestLockedArea.pick([("jaw", 74), ("side profile", 61)]) == "side profile")
        #expect(ResultsWeakestLockedArea.pick([("jaw", 58), ("side profile", 61)]) == "jaw")
    }

    @Test func tieGoesToTheEarlierArea() {
        #expect(ResultsWeakestLockedArea.pick([("jaw", 70), ("side profile", 70)]) == "jaw")
        #expect(ResultsWeakestLockedArea.pick([("side profile", 70), ("jaw", 70)]) == "side profile")
    }

    @Test func skipsAreasWithoutAScore() {
        #expect(ResultsWeakestLockedArea.pick([("jaw", nil), ("side profile", 80)]) == "side profile")
        #expect(ResultsWeakestLockedArea.pick([("jaw", .nan), ("side profile", 80)]) == "side profile")
    }

    @Test func noScoresMeansNoLine() {
        #expect(ResultsWeakestLockedArea.pick([("jaw", nil), ("side profile", nil)]) == nil)
        #expect(ResultsWeakestLockedArea.pick([]) == nil)
    }
}

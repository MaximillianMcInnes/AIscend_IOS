import CoreGraphics
import Testing

@testable import AIscend

struct CendiJourneyActsTests {
    @Test(arguments: CendiJourneyAct.allCases)
    func actKeysAreOrderedInsideTheActAndSettleOnItsMood(_ act: CendiJourneyAct) {
        let perf = act.performance
        for track in perf.tracks {
            let times = track.keys.map(\.t)
            #expect(times == times.sorted(), "\(perf.name) has keys out of order")
            #expect((times.last ?? 0) <= perf.duration, "\(perf.name) keys run past its duration")
        }
        let start = CendiExpression.attention.pose
        #expect(perf.pose(at: perf.settledAt + 0.01, start: start) == perf.settle.pose)
    }

    @Test(arguments: CendiJourneyAct.allCases)
    func squashStaysInTheRigsSafeRange(_ act: CendiJourneyAct) {
        let perf = act.performance
        let start = CendiExpression.attention.pose
        for step in 0...Int(perf.duration * 30) {
            let squash = perf.pose(at: Double(step) / 30, start: start).squash
            #expect(squash >= 0.84 && squash <= 1.1, "\(perf.name) squash \(squash)")
        }
    }

    @Test func journeyCuePlaysTheJourneyAct() {
        #expect(CendiCue(.journey(.sideTurn)).performance.name == "journey.sideTurn")
    }
}

import Testing

@testable import AIscend

struct CendiExpressionTests {
    private let all: [CendiExpression] = [.attention, .curiosity, .reassurance, .thoughtfulness, .happiness, .listening, .sleepy]

    @Test func everyRestingExpressionIsADistinctPose() {
        for (i, a) in all.enumerated() {
            for b in all[(i + 1)...] {
                #expect(a.pose != b.pose, "\(a) and \(b) share a pose")
            }
        }
    }

    @Test func sleepyReadsAsSleepyAndListeningLeansIn() {
        let sleepy = CendiExpression.sleepy.pose
        #expect(sleepy.lidL > 0.5 && sleepy.lidR > 0.5)
        #expect(sleepy.zzz == 1)
        let listening = CendiExpression.listening.pose
        #expect(listening.lean > 0 && listening.eyeWide > 0)
        #expect(listening.zzz == 0 && listening.lidL == 0)
    }
}

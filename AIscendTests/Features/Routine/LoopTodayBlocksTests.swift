import Testing

@testable import AIscend

/// Routine Today: remaining steps split by part of the day, with the current part always shown.
struct LoopTodayBlocksTests {
    private func step(_ id: String, _ period: TodayPlanPeriod, status: TodayStepStatus = .open) -> TodayStep {
        TodayStep(
            id: id,
            kind: .routine,
            sourceID: id,
            title: id,
            summary: "",
            instructions: [],
            why: TodayPlanWhy(basis: .general, text: "General."),
            period: period,
            order: 0,
            estimatedSeconds: 60,
            timerSeconds: nil,
            status: status,
            analyticsCategory: "test"
        )
    }

    @Test func currentPartAlwaysShowsAndLaterPartsOnlyWithSteps() {
        let blocks = LoopTodayBlocks.blocks([step("cleanse", .evening)], current: .morning)
        #expect(blocks.map(\.period) == [.morning, .evening])
        #expect(blocks[0].items.isEmpty)
        #expect(LoopTodayBlocks.next(in: blocks)?.id == "cleanse")
        #expect(LoopTodayBlocks.emptyLine(for: .morning, next: blocks[1].items.first)
                == "Nothing this morning. Next up this evening: cleanse.")
    }

    @Test func nextSkipsFinishedStepsInTimeOrder() {
        let blocks = LoopTodayBlocks.blocks(
            [step("walk", .daytime, status: .done), step("water", .daytime), step("cleanse", .evening)],
            current: .daytime
        )
        #expect(blocks.map(\.period) == [.daytime, .evening])
        #expect(LoopTodayBlocks.next(in: blocks)?.id == "water")
    }

    @Test func emptyWithNothingAheadSaysSo() {
        #expect(LoopTodayBlocks.emptyLine(for: .evening, next: nil) == "Nothing left this evening.")
        #expect(LoopTodayBlocks.emptyLine(for: .daytime, next: nil) == "Nothing left right now.")
    }
}

//
//  FirstWeekPlanTests.swift
//  AIscendTests
//

import Foundation
import Testing
@testable import AIscend

struct FirstWeekPlanTests {
    @Test func firstWeekIsTheScansTopDistinctImprovements() throws {
        let payload = try JSONDecoder().decode(ScanPayload.self, from: Data(ScanGlowupContractTests.contractResponse.utf8))
        let steps = FirstWeekPlan.steps(in: payload)
        let firstImprovement = ScanGlowupFindings.findings(in: payload)
            .first { $0.kind == .improve && ($0.daily ?? $0.weekly) != nil }

        #expect(!steps.isEmpty && steps.count <= 3)
        #expect(Set(steps.map(\.dedupeKey)).count == steps.count)
        #expect(steps.first == firstImprovement.flatMap { $0.daily ?? $0.weekly })
    }
}

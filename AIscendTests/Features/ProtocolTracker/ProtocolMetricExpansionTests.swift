//
//  ProtocolMetricExpansionTests.swift
//  AIscendTests
//

import Foundation
import Testing
@testable import AIscend

struct ProtocolMetricExpansionTests {
    @Test func newMetricTypesEncodeAndDecode() throws {
        let values: [MetricType] = [.appetite, .nausea, .focus, .soreness]
        let data = try JSONEncoder().encode(values)
        let decoded = try JSONDecoder().decode([MetricType].self, from: data)

        #expect(decoded == values)
    }

    @MainActor
    @Test func wellbeingLogPersistsAppetiteAndNauseaMetrics() async {
        let service = ProtocolTrackerService(userId: "")
        await service.addWellbeingLog(
            WellbeingLog(
                userId: "",
                ratings: [
                    "appetite": 4,
                    "nausea": 2,
                    "mood": 8
                ],
                sideEffects: [],
                notes: "Test wellbeing"
            )
        )

        #expect(service.metrics.contains { $0.type == .appetite && $0.value == 4 })
        #expect(service.metrics.contains { $0.type == .nausea && $0.value == 2 })
    }
}

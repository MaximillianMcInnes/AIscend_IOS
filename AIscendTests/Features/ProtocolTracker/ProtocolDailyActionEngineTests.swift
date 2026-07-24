//
//  ProtocolDailyActionEngineTests.swift
//  AIscendTests
//

import Foundation
import Testing
@testable import AIscend

struct ProtocolDailyActionEngineTests {
    private let baseDate = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func dueProtocolsBecomeChecklistActions() {
        let protocolItem = protocolItem(id: "creatine", name: "Creatine", frequencyType: .daily)

        let actions = ProtocolDailyActionEngine.actions(
            protocols: [protocolItem],
            doseLogs: [],
            metrics: [],
            followedStacks: [],
            userId: "user",
            now: baseDate
        )

        #expect(actions.contains { $0.kind == .dose && $0.protocolId == "creatine" })
    }

    @Test func loggedMetricsAreExcludedForCurrentDay() {
        let weight = Metric(
            id: "weight-today",
            userId: "user",
            type: .weight,
            value: 180,
            unit: "lb",
            loggedAt: baseDate,
            protocolId: nil,
            notes: ""
        )

        let actions = ProtocolDailyActionEngine.actions(
            protocols: [],
            doseLogs: [],
            metrics: [weight],
            followedStacks: [stack(.weightLoss)],
            userId: "user",
            now: baseDate
        )

        #expect(!actions.contains { $0.metricType == .weight })
        #expect(actions.contains { $0.metricType == .waist || $0.metricType == .hunger || $0.metricType == .appetite })
    }

    @Test func followedStacksGenerateMetricPrompts() {
        let actions = ProtocolDailyActionEngine.actions(
            protocols: [],
            doseLogs: [],
            metrics: [],
            followedStacks: [stack(.cognition)],
            userId: "user",
            now: baseDate
        )

        #expect(actions.contains { $0.metricType == .focus })
        #expect(actions.contains { $0.metricType == .sleep })
    }

    @Test func emptyStateFallsBackToGenericPrompts() {
        let actions = ProtocolDailyActionEngine.actions(
            protocols: [],
            doseLogs: [],
            metrics: [],
            followedStacks: [],
            userId: "user",
            now: baseDate
        )

        #expect(actions.contains { $0.kind == .metric })
        #expect(actions.contains { $0.kind == .wellbeing })
    }

    private func stack(_ goal: ProtocolStackGoal) -> ProtocolStackTemplate {
        ProtocolStackTemplate.all.first { $0.goal == goal }!
    }

    private func protocolItem(
        id: String,
        name: String,
        frequencyType: ProtocolFrequencyType
    ) -> AIScendProtocol {
        AIScendProtocol(
            id: id,
            userId: "user",
            name: name,
            category: .supplement,
            doseAmount: 1,
            doseUnit: "serving",
            frequencyType: frequencyType,
            frequencyDays: [2],
            startDate: baseDate.addingTimeInterval(-3600),
            endDate: nil,
            halfLifeHours: nil,
            status: .active,
            notes: "",
            createdAt: baseDate.addingTimeInterval(-3600)
        )
    }
}

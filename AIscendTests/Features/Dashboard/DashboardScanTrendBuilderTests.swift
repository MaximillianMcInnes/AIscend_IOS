//
//  DashboardScanTrendBuilderTests.swift
//  AIscendTests
//

import Foundation
import Testing
@testable import AIscend

struct DashboardScanTrendBuilderTests {

    @Test func producesStablePointIdentitiesAndAContinuousForecast() throws {
        let calendar = Calendar(identifier: .gregorian)
        let year = calendar.component(.year, from: .now)
        let firstDate = try #require(
            calendar.date(from: DateComponents(year: year, month: 1, day: 10))
        )
        let secondDate = try #require(
            calendar.date(from: DateComponents(year: year, month: 2, day: 10))
        )
        let scans = [
            DashboardRawScanPoint(date: firstDate, score: 72),
            DashboardRawScanPoint(date: secondDate, score: 78)
        ]

        let firstModel = try #require(DashboardScanTrendBuilder.model(from: scans))
        let secondModel = try #require(DashboardScanTrendBuilder.model(from: scans))
        let lastActual = try #require(firstModel.points.last(where: { $0.actual != nil }))

        #expect(firstModel.points.map(\.id) == secondModel.points.map(\.id))
        #expect(lastActual.predicted == lastActual.actual)
        #expect(firstModel.points.compactMap(\.predicted).allSatisfy { 0...100 ~= $0 })
    }

    @Test func clampsInvalidScoreRangesBeforePlotting() throws {
        let date = try #require(
            Calendar(identifier: .gregorian).date(
                from: DateComponents(
                    year: Calendar.current.component(.year, from: .now),
                    month: 1,
                    day: 10
                )
            )
        )
        let model = try #require(
            DashboardScanTrendBuilder.model(
                from: [
                    DashboardRawScanPoint(date: date, score: -25),
                    DashboardRawScanPoint(date: date, score: 140)
                ]
            )
        )

        #expect(model.points.compactMap(\.actual).allSatisfy { 0...100 ~= $0 })
        #expect(model.latestScore == 50)
    }
}

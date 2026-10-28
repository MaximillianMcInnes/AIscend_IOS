//
//  DashboardScanTrendBuilderTests.swift
//  AIscendTests
//

import Foundation
import Testing
@testable import AIscend

struct DashboardScanTrendBuilderTests {

    @Test @MainActor
    func initialDashboardHydrationUsesCacheOnly() async {
        let repository = DashboardScanRepositorySpy()
        let store = DashboardScanTrendStore(repository: repository)

        await store.loadCachedScans(for: nil)

        let counts = await repository.loadCounts()
        #expect(counts.cached == 1)
        #expect(counts.remote == 0)
        guard case .empty = store.phase else {
            Issue.record("Expected an empty phase after a cache miss without a signed-in user")
            return
        }
    }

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

private actor DashboardScanRepositorySpy: ScanResultsRepositoryProtocol {
    private var cachedLoadCount = 0
    private var remoteLoadCount = 0

    func loadLatestPersistedResult() async -> PersistedScanRecord? { nil }

    func loadPersistedArchive() async -> [PersistedScanRecord] {
        remoteLoadCount += 1
        return []
    }

    func loadCachedPersistedArchive() async -> [PersistedScanRecord] {
        cachedLoadCount += 1
        return []
    }

    func refreshPersistedArchive() async throws -> [PersistedScanRecord] {
        remoteLoadCount += 1
        return []
    }

    func storeLatestPersistedResult(_ result: PersistedScanRecord?) async {}

    func autoSaveFreshResultIfNeeded(
        _ result: PersistedScanRecord,
        sessionUser: SessionUser?
    ) async -> ScanAutoSaveResult {
        ScanAutoSaveResult(result: result, state: .skipped)
    }

    func loadCounts() -> (cached: Int, remote: Int) {
        (cachedLoadCount, remoteLoadCount)
    }
}

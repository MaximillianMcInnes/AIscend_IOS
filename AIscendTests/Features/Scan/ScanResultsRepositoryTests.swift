//
//  ScanResultsRepositoryTests.swift
//  AIscendTests
//
//  Created by Codex on 5/25/26.
//

import Foundation
import Testing
@testable import AIscend

struct ScanResultsRepositoryTests {

    @Test func storesLatestScanLocallyForOfflineArchiveLoads() async throws {
        let suiteName = "ScanResultsRepositoryTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer {
            defaults.removePersistentDomain(forName: suiteName)
        }

        let repository = ScanResultsRepository(
            defaults: defaults,
            allowsRemoteFetch: { false }
        )
        let scanDate = try #require(Calendar.current.date(from: DateComponents(year: 2026, month: 5, day: 24)))
        let record = PersistedScanRecord(
            payload: ScanPayload(scores: ScanScores(overall: 84, potential: 91)),
            meta: ScanResultMeta(
                frontUrl: "local-front.jpg",
                sideUrl: "local-side.jpg",
                email: "local@aiscend.app",
                type: "premium",
                scanId: nil,
                source: "scan-flow"
            ),
            savedAt: scanDate
        )

        await repository.storeLatestPersistedResult(record)

        let latest = await repository.loadLatestPersistedResult()
        let archive = await repository.loadPersistedArchive()

        #expect(latest?.payload.scores.overall == 84)
        #expect(latest?.savedAt == scanDate)
        #expect(archive.count == 1)
        #expect(archive.first?.payload.scores.potential == 91)
    }
}

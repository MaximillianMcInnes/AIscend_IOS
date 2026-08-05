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

    @Test func canonicalDocumentMatchesLegacyScansShapeAndPreservesFuturePayloadFields() throws {
        let createdAt = Date(timeIntervalSince1970: 1_780_572_082)
        let updatedAt = createdAt.addingTimeInterval(1)
        let payload = ScanPayload(
            scores: ScanScores(
                overall: 85,
                potential: 95,
                eyes: 75,
                skin: 78.5,
                jaw: 88.5,
                side: 85
            ),
            raw: [
                "Scores": .object([
                    "overall": .number(85),
                    "potential": .number(95)
                ]),
                "future_backend_section": .object([
                    "new_metric": .number(42.25),
                    "enabled": .bool(true)
                ])
            ]
        )
        let record = PersistedScanRecord(
            payload: payload,
            meta: ScanResultMeta(
                frontUrl: "https://example.com/front.jpg",
                sideUrl: "https://example.com/side.jpg",
                email: "Max@Example.com",
                type: "paid",
                scanId: "backend-scan-id",
                source: "scan-flow"
            ),
            savedAt: createdAt
        )

        let jsonData: [String: Any] = [
            "Scores": ["overall": 85, "potential": 95],
            "future_backend_section": ["new_metric": 42.25, "enabled": true]
        ]
        let document = ScanPersistenceSchema.documentData(
            result: record,
            ownerUID: "owner-123",
            documentID: "backend-scan-id",
            email: record.meta.email,
            scanType: "paid",
            jsonData: jsonData,
            createdAt: createdAt,
            updatedAt: updatedAt
        )

        #expect(ScanPersistenceSchema.collectionName == "Scans")
        #expect(document["Scantype"] as? String == "paid")
        #expect(document["scanType"] as? String == "paid")
        #expect(document["accessLevel"] as? String == "premium")
        #expect(document["ownerUid"] as? String == "owner-123")
        #expect(document["email"] as? String == "Max@Example.com")
        #expect(document["emailLower"] as? String == "max@example.com")
        #expect(document["email_lower"] as? String == "max@example.com")
        #expect(document["frontImageUrl"] as? String == "https://example.com/front.jpg")
        #expect(document["sideImageUrl"] as? String == "https://example.com/side.jpg")
        #expect(document["overallScore"] as? Double == 85)
        #expect(document["potentialScore"] as? Double == 95)
        #expect(document["eyesScore"] as? Double == 75)
        #expect(document["jawScore"] as? Double == 88.5)
        #expect(document["sideProfileScore"] as? Double == 85)
        #expect(document["skinScore"] as? Double == 78.5)
        let storedJSON = try #require(document["jsonData"] as? [String: Any])
        let futureSection = try #require(storedJSON["future_backend_section"] as? [String: Any])
        #expect(futureSection["new_metric"] as? Double == 42.25)
        #expect(futureSection["enabled"] as? Bool == true)
        #expect(record.isFreshScanCandidate)
    }

    @Test func metadataDecoderAcceptsLegacyAndCanonicalFieldNames() throws {
        let legacyData = try JSONSerialization.data(withJSONObject: [
            "frontImageUrl": "front.jpg",
            "sideImageUrl": "side.jpg",
            "emailLower": "legacy@example.com",
            "Scantype": "paid",
            "id": "legacy-id",
            "origin": "history"
        ])
        let canonicalData = try JSONSerialization.data(withJSONObject: [
            "frontUrl": "front-new.jpg",
            "sideUrl": "side-new.jpg",
            "email": "new@example.com",
            "scanType": "premium",
            "scanId": "new-id",
            "source": "scan-flow",
            "futureField": ["ignoredSafely": true]
        ])

        let legacy = try JSONDecoder().decode(ScanResultMeta.self, from: legacyData)
        let canonical = try JSONDecoder().decode(ScanResultMeta.self, from: canonicalData)

        #expect(legacy.frontUrl == "front.jpg")
        #expect(legacy.sideUrl == "side.jpg")
        #expect(legacy.type == "paid")
        #expect(legacy.scanId == "legacy-id")
        #expect(canonical.frontUrl == "front-new.jpg")
        #expect(canonical.sideUrl == "side-new.jpg")
        #expect(canonical.type == "premium")
        #expect(canonical.scanId == "new-id")
    }
}

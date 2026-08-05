//
//  RatioBattleIntegrationTests.swift
//  AIscendTests
//

import CryptoKit
import Foundation
import Testing
@testable import AIscend

struct RatioBattleIntegrationTests {
    @Test func normalizedBattleRoundTripsWithoutLosingUnsupportedOrNestedData() throws {
        let battle = try fixtureBattle()
        let encoded = try PropertyListEncoder().encode(battle)
        let decoded = try PropertyListDecoder().decode(RatioBattleResult.self, from: encoded)

        #expect(decoded == battle)
        let unsupported = try #require(decoded.comparisons.first { $0.id == "neck_width" })
        #expect(unsupported.personA.value == nil)
        #expect(unsupported.personA.unsupportedReason == "Neck landmarks were outside the crop.")
        let thirds = try #require(decoded.comparisons.first { $0.id == "facial_thirds" })
        #expect(thirds.personADetails["upper"] == .number(0.31))
    }

    @Test func protectedArchivePersistsAndReloadsOneImmutableResult() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("ratio-battle-tests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = RatioBattleArchiveRepository(directory: directory)
        let battle = try fixtureBattle()
        let record = archive(id: "battle-1", result: battle, date: Date(timeIntervalSince1970: 1_000))

        try await repository.save([record], scopeID: "user-a")
        let reloaded = try await repository.load(scopeID: "user-a")
        let otherUser = try await repository.load(scopeID: "user-b")

        #expect(reloaded == [record])
        #expect(otherUser.isEmpty)
    }

    @Test func mogBattlesUseASeparateForwardCompatibleFirestoreShape() throws {
        let battle = try fixtureBattle()
        let createdAt = Date(timeIntervalSince1970: 1_780_572_082)
        let record = archive(
            id: "battle/backend-id",
            result: battle,
            date: createdAt,
            personAName: "Alex",
            personBName: "Blake"
        )

        var document = try MogBattlePersistenceSchema.documentData(
            for: record,
            ownerUID: "owner-123",
            updatedAt: createdAt.addingTimeInterval(1)
        )
        document["futureField"] = ["newValue": 42]
        document["ratio_battle_result"] = document.removeValue(forKey: "result")

        let decoded = try #require(
            MogBattlePersistenceSchema.record(
                from: document,
                documentID: "firestore-document-id"
            )
        )

        #expect(MogBattlePersistenceSchema.collectionName == "MogBattles")
        #expect(MogBattlePersistenceSchema.collectionName != ScanPersistenceSchema.collectionName)
        #expect(document["ownerUid"] as? String == "owner-123")
        #expect(document["recordType"] as? String == "mog-battle")
        #expect(document["personAPhotoData"] == nil)
        #expect(document["personBPhotoData"] == nil)
        #expect(decoded.id == record.id)
        #expect(decoded.createdAt == createdAt)
        #expect(decoded.personAName == "Alex")
        #expect(decoded.personBName == "Blake")
        #expect(decoded.result == battle)
    }

    @Test @MainActor func resultStoreCachesForNavigationAndUpsertsSameBattleID() async throws {
        let repository = InMemoryRatioBattleRepository()
        let store = RatioBattleResultStore(repository: repository)
        let first = RatioBattlePreviewFixtures.result(.decisivePersonA)
        let replacement = RatioBattlePreviewFixtures.result(.decisivePersonB)

        await store.applyAuthenticatedUserID("user-a")
        _ = await store.cacheCompletedBattle(
            id: "battle-1",
            result: first,
            personAPhotoData: Data([1, 2]),
            personBPhotoData: Data([3, 4]),
            createdAt: Date(timeIntervalSince1970: 1)
        )
        _ = await store.cacheCompletedBattle(
            id: "battle-1",
            result: replacement,
            personAPhotoData: nil,
            personBPhotoData: nil,
            createdAt: Date(timeIntervalSince1970: 2)
        )

        #expect(store.records.count == 1)
        #expect(store.record(id: "battle-1")?.result == replacement)
        let saveCount = await repository.saveCount
        #expect(saveCount == 2)
    }

    @Test func deepLinksResolveHistoryAndSpecificSavedResults() throws {
        #expect(RatioBattleDeepLink.parse(try #require(URL(string: "aiscend://battles"))) == .history)
        #expect(RatioBattleDeepLink.parse(try #require(URL(string: "aiscend://battle/request-123"))) == .result(id: "request-123"))
        #expect(RatioBattleDeepLink.parse(try #require(URL(string: "https://aiscend.co/battles/request%2042"))) == .result(id: "request 42"))
        #expect(RatioBattleDeepLink.parse(try #require(URL(string: "https://aiscend.co/scans/123"))) == nil)
    }

    @Test func archiveOrderingFilteringAndSearchAreStable() {
        let a = archive(
            id: "a",
            result: RatioBattlePreviewFixtures.result(.decisivePersonA),
            date: Date(timeIntervalSince1970: 100),
            personAName: "Alex",
            personBName: "Blake"
        )
        let b = archive(
            id: "b",
            result: RatioBattlePreviewFixtures.result(.decisivePersonB),
            date: Date(timeIntervalSince1970: 200),
            personAName: "Casey",
            personBName: "Drew"
        )
        let tie = archive(
            id: "tie",
            result: RatioBattlePreviewFixtures.result(.exactTie),
            date: Date(timeIntervalSince1970: 150),
            personAName: "Emery",
            personBName: "Finley"
        )

        #expect(PreviousBattlesSortMode.newest.sorted([a, b, tie]).map(\.id) == ["b", "tie", "a"])
        #expect(PreviousBattlesSortMode.oldest.sorted([a, b, tie]).map(\.id) == ["a", "tie", "b"])
        #expect(PreviousBattlesPresentation.records(from: [a, b, tie], sort: .newest, filter: .personAWins, query: "").map(\.id) == ["a"])
        #expect(PreviousBattlesPresentation.records(from: [a, b, tie], sort: .newest, filter: .ties, query: "").map(\.id) == ["tie"])
        #expect(PreviousBattlesPresentation.records(from: [a, b, tie], sort: .newest, filter: .all, query: "canthal").count == 3)
        #expect(PreviousBattlesPresentation.records(from: [a, b, tie], sort: .newest, filter: .all, query: "Casey").map(\.id) == ["b"])
    }

    @Test func regressionFixturesCoverLargeOrderingUnitsAndMissingValues() throws {
        let many = RatioBattlePreviewFixtures.regressionResult(.twentyEightRatios)
        let negative = RatioBattlePreviewFixtures.regressionResult(.negativePoints)
        let degrees = RatioBattlePreviewFixtures.regressionResult(.degreeValues)
        let percentage = RatioBattlePreviewFixtures.regressionResult(.percentageValues)
        let oneMissing = RatioBattlePreviewFixtures.regressionResult(.oneSidedMissing)

        #expect(many.comparisons.count == 28)
        #expect(many.comparisons.map(\.displayOrder) == Array(0..<28))
        #expect(negative.comparisons.first?.personAPoints == -2.25)
        #expect(degrees.comparisons.first?.unit == "degrees")
        #expect(percentage.comparisons.first?.unit == "%")
        #expect(oneMissing.comparisons.first?.personB.wasReturned == false)
        #expect(oneMissing.comparisons.first?.personB.value == nil)
        #expect(oneMissing.comparisons.first?.winner == .unsupported)
    }

    @Test func invalidArchiveDataFailsInsteadOfSynthesizingAnEmptyBattle() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("ratio-battle-invalid-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let repository = RatioBattleArchiveRepository(directory: directory)
        let digest = SHA256.hash(data: Data("user".utf8)).map { String(format: "%02x", $0) }.joined()
        let corruptURL = directory.appendingPathComponent("ratio-battles-\(digest).plist")
        try Data("not a property list".utf8).write(
            to: corruptURL,
            options: .atomic
        )

        await #expect(throws: Error.self) {
            try await repository.load(scopeID: "user")
        }
    }

    private func fixtureBattle() throws -> RatioBattleResult {
        let file = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures/ratio_battle_result.json")
        let response = try JSONDecoder().decode(MogBattleAPIResponse.self, from: Data(contentsOf: file))
        return try #require(MogBattleResultNormalizer.normalize(response)?.ratioBattleResult)
    }

    private func archive(
        id: String,
        result: RatioBattleResult,
        date: Date,
        personAName: String = "Person A",
        personBName: String = "Person B"
    ) -> ArchivedRatioBattleRecord {
        ArchivedRatioBattleRecord(
            id: id,
            createdAt: date,
            personAName: personAName,
            personBName: personBName,
            result: result,
            personAPhotoData: nil,
            personBPhotoData: nil
        )
    }
}

private actor InMemoryRatioBattleRepository: RatioBattleArchiveRepositoryProtocol {
    private var values: [String: [ArchivedRatioBattleRecord]] = [:]
    private(set) var saveCount = 0

    func load(scopeID: String) async throws -> [ArchivedRatioBattleRecord] {
        values[scopeID] ?? []
    }

    func save(_ records: [ArchivedRatioBattleRecord], scopeID: String) async throws {
        values[scopeID] = records
        saveCount += 1
    }
}

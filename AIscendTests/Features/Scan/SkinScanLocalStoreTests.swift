//
//  SkinScanLocalStoreTests.swift
//  AIscendTests
//

import Foundation
import Testing
@testable import AIscend

struct SkinScanLocalStoreTests {
    @Test func scanSurvivesStoreRecreation() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let scan = makeScan(id: "persisted", userUID: "user-a", date: Date(timeIntervalSince1970: 2_000))

        let writer = SkinScanLocalStore(directory: directory)
        try await writer.save(scan)
        let reader = SkinScanLocalStore(directory: directory)

        let restored = try await reader.scan(id: scan.scanID, userUID: scan.userUID)
        #expect(restored == scan)
    }

    @Test func historyIsScopedSortedDeduplicatedAndDeletable() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = SkinScanLocalStore(directory: directory)
        let older = makeScan(id: "same", userUID: "user-a", date: Date(timeIntervalSince1970: 1_000))
        let newer = makeScan(id: "same", userUID: "user-a", date: Date(timeIntervalSince1970: 3_000))
        let other = makeScan(id: "other", userUID: "user-b", date: Date(timeIntervalSince1970: 4_000))

        try await store.save(older)
        try await store.save(newer)
        try await store.save(other)

        let userA = try await store.history(userUID: "user-a", limit: 20)
        let userB = try await store.history(userUID: "user-b", limit: 20)
        #expect(userA == [newer])
        #expect(userB == [other])

        try await store.delete(id: newer.scanID, userUID: "user-a")
        let deletedUserA = try await store.history(userUID: "user-a", limit: 20)
        let preservedUserB = try await store.history(userUID: "user-b", limit: 20)
        #expect(deletedUserA.isEmpty)
        #expect(preservedUserB == [other])
    }

    @Test func resavingAScanReplacesAnUnreadableLocalImageWithItsRemoteURL() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = SkinScanLocalStore(directory: directory)
        let date = Date(timeIntervalSince1970: 5_000)
        let missingLocalURL = URL(fileURLWithPath: "/tmp/missing-skin-image-\(UUID().uuidString).jpg")
        let remoteURL = try #require(URL(string: "https://example.com/private/skin.jpg"))

        try await store.save(makeScan(id: "same", userUID: "user-a", date: date, imageURL: missingLocalURL))
        try await store.save(makeScan(id: "same", userUID: "user-a", date: date, imageURL: remoteURL))

        let restored = try await store.scan(id: "same", userUID: "user-a")
        #expect(restored?.originalImageURL == remoteURL)
    }

    private func temporaryDirectory() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("SkinScanLocalStoreTests-\(UUID().uuidString)", isDirectory: true)
    }

    private func makeScan(
        id: String,
        userUID: String,
        date: Date,
        imageURL: URL? = nil
    ) -> SavedSkinScan {
        SavedSkinScan(
            scanID: id,
            userUID: userUID,
            createdAt: date,
            originalImageURL: imageURL ?? URL(fileURLWithPath: "/tmp/\(id).jpg"),
            improvedImageURL: nil,
            metrics: [SkinMetric(type: .texture, rawSeverityScore: 3, severity: .mild, confidence: 0.9)],
            estimatedSkinAge: 25,
            faceRegionResults: [],
            warnings: [],
            modelVersions: [:],
            processingVersion: "test",
            processingTimeMilliseconds: 1_000,
            appVersion: "test",
            source: "test",
            captureType: "front"
        )
    }
}

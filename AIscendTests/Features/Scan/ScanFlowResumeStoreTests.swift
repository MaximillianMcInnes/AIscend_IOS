//
//  ScanFlowResumeStoreTests.swift
//  AIscendTests
//

import Foundation
import Testing
@testable import AIscend

@Suite(.serialized)
struct ScanFlowResumeStoreTests {
    @Test @MainActor
    func faceScanRestoresCaptureAnalysisAndExactResultsPageForOwner() throws {
        let defaults = try makeDefaults()
        let userID = "resume-owner"

        ScanFlowResumeStore.saveFace(.capture, userID: userID, defaults: defaults)
        #expect(ScanFlowResumeStore.faceStage(for: userID, defaults: defaults) == .capture)

        ScanFlowResumeStore.saveFace(.analysing, userID: userID, defaults: defaults)
        #expect(ScanFlowResumeStore.faceStage(for: userID, defaults: defaults) == .analysing)

        ScanFlowResumeStore.saveFace(
            .results(scanID: "scan-123", page: 2),
            userID: userID,
            defaults: defaults
        )
        ScanFlowResumeStore.saveFaceResultsPage(6, userID: userID, defaults: defaults)
        #expect(
            ScanFlowResumeStore.faceStage(for: userID, defaults: defaults)
                == .results(scanID: "scan-123", page: 6)
        )
    }

    @Test @MainActor
    func savedFlowCannotResumeForAnotherAccountAndCanBeCleared() throws {
        let defaults = try makeDefaults()

        ScanFlowResumeStore.saveFace(.analysing, userID: "account-a", defaults: defaults)
        #expect(ScanFlowResumeStore.faceStage(for: "account-b", defaults: defaults) == nil)
        #expect(ScanFlowResumeStore.faceStage(for: "account-a", defaults: defaults) == .analysing)

        ScanFlowResumeStore.clearFace(defaults: defaults)
        #expect(ScanFlowResumeStore.faceStage(for: "account-a", defaults: defaults) == nil)
    }

    @Test @MainActor
    func skinLabsResumeStateKeepsUnseenReportAndOnScreenState() throws {
        let defaults = try makeDefaults()
        let state = SkinLabsResumeState(unseenScanID: "skin-456", isOnScreen: true)

        ScanFlowResumeStore.saveSkinLabs(state, userID: "owner", defaults: defaults)

        #expect(ScanFlowResumeStore.skinLabsState(for: "owner", defaults: defaults) == state)
        #expect(ScanFlowResumeStore.skinLabsState(for: "other", defaults: defaults) == nil)
    }

    @Test @MainActor
    func notificationDeepLinkHandoffIsConsumedOnlyOnce() {
        let url = URL(string: ScanFlowResumeLink.faceScan)!

        PendingNotificationDeepLink.hold(url)

        #expect(PendingNotificationDeepLink.take() == url)
        #expect(PendingNotificationDeepLink.take() == nil)
    }

    private func makeDefaults() throws -> UserDefaults {
        let suiteName = "ScanFlowResumeStoreTests.\(UUID().uuidString)"
        return try #require(UserDefaults(suiteName: suiteName))
    }
}

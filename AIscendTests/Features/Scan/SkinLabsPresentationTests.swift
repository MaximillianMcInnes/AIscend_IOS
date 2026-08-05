//
//  SkinLabsPresentationTests.swift
//  AIscendTests
//

import CoreGraphics
import Foundation
import Testing
@testable import AIscend

struct SkinLabsPresentationTests {
    @Test func scoreStatusUsesConfigurableNeutralBands() {
        let service = SkinScoreStatusService()

        #expect(service.status(for: 90).tone == .excellent)
        #expect(service.status(for: 75).tone == .good)
        #expect(service.status(for: 60).tone == .fair)
        #expect(service.status(for: 59.9).tone == .attention)
        #expect(service.status(for: nil).tone == .unavailable)
    }

    @Test func normalizedPointRemainsAlignedForAspectFit() throws {
        let anchor = SkinFaceRegionAnchor(region: .nose, normalizedX: 0.5, normalizedY: 0.5, confidence: 0.9)
        let point = try #require(SkinNormalizedCoordinateMapper.point(
            for: anchor,
            imageSize: CGSize(width: 100, height: 200),
            containerSize: CGSize(width: 200, height: 200),
            mode: .aspectFit
        ))

        #expect(abs(point.x - 100) < 0.001)
        #expect(abs(point.y - 100) < 0.001)
    }

    @Test func normalizedPointAccountsForAspectFillCropping() throws {
        let visibleAnchor = SkinFaceRegionAnchor(region: .forehead, normalizedX: 0.5, normalizedY: 0.25, confidence: 0.9)
        let visiblePoint = try #require(SkinNormalizedCoordinateMapper.point(
            for: visibleAnchor,
            imageSize: CGSize(width: 100, height: 200),
            containerSize: CGSize(width: 200, height: 200),
            mode: .aspectFill
        ))
        let croppedAnchor = SkinFaceRegionAnchor(region: .chin, normalizedX: 0.5, normalizedY: 0, confidence: 0.9)

        #expect(abs(visiblePoint.x - 100) < 0.001)
        #expect(abs(visiblePoint.y) < 0.001)
        #expect(SkinNormalizedCoordinateMapper.point(
            for: croppedAnchor,
            imageSize: CGSize(width: 100, height: 200),
            containerSize: CGSize(width: 200, height: 200),
            mode: .aspectFill
        ) == nil)
    }

    @Test func unreliableOrOutOfBoundsAnchorsAreRejected() {
        let lowConfidence = SkinFaceRegionAnchor(region: .nose, normalizedX: 0.5, normalizedY: 0.5, confidence: 0.2)
        let outOfBounds = SkinFaceRegionAnchor(region: .nose, normalizedX: 1.2, normalizedY: 0.5, confidence: 0.9)

        #expect(!lowConfidence.isReliable)
        #expect(!outOfBounds.isReliable)
        #expect(SkinNormalizedCoordinateMapper.point(
            for: lowConfidence,
            imageSize: CGSize(width: 100, height: 100),
            containerSize: CGSize(width: 100, height: 100),
            mode: .aspectFit
        ) == nil)
    }

    @Test func historyPresentationDoesNotInventPriorChange() {
        let scan = Self.makeScan(id: "only", date: Date(timeIntervalSince1970: 2_000), rawAcne: 4)
        let presentation = SkinLabsPresentationService.historyRow(scan: scan, previousScan: nil)

        #expect(presentation.comparisonSummary == "No prior comparison")
        #expect(presentation.primaryConcern?.type == .acne)
    }

    private static func makeScan(id: String, date: Date, rawAcne: Double) -> SavedSkinScan {
        SavedSkinScan(
            scanID: id,
            userUID: "test-user",
            createdAt: date,
            originalImageURL: nil,
            improvedImageURL: nil,
            metrics: [SkinMetric(type: .acne, rawSeverityScore: rawAcne, severity: .moderate, confidence: 0.9)],
            estimatedSkinAge: nil,
            faceRegionResults: [],
            warnings: [],
            modelVersions: [:],
            processingVersion: "test",
            processingTimeMilliseconds: nil,
            appVersion: nil,
            source: "test",
            captureType: nil
        )
    }
}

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

    @Test func faceMapKeepsPreciseAnchorsAndFillsMissingScoredRegions() throws {
        let precise = SkinFaceRegionAnchor(region: .nose, normalizedX: 0.48, normalizedY: 0.52, confidence: 0.94)
        let results = [
            FaceRegionResult(region: .nose, primaryConcern: .pores, rawSeverityScore: 3, severity: .mild, confidence: 0.9),
            FaceRegionResult(region: .forehead, primaryConcern: .texture, rawSeverityScore: 4, severity: .moderate, confidence: 0.8)
        ]

        let anchors = SkinFaceMapAnchorService.resolvedAnchors(detected: [precise], results: results)
        let nose = try #require(anchors.first { $0.region == .nose })
        let forehead = try #require(anchors.first { $0.region == .forehead })

        #expect(nose.normalizedX == precise.normalizedX)
        #expect(nose.confidence == precise.confidence)
        #expect(forehead.isReliable)
        #expect(anchors.count == 2)
    }

    @Test func faceMapDoesNotInventAnchorsForUnscoredRegions() {
        let detected = SkinFaceRegionAnchor(region: .chin, normalizedX: 0.5, normalizedY: 0.75, confidence: 0.9)
        #expect(SkinFaceMapAnchorService.resolvedAnchors(detected: [detected], results: []).isEmpty)
    }

    @Test func fallbackLandmarksPreserveAnatomicalLeftAndRight() throws {
        let results = [
            FaceRegionResult(region: .leftCheek, primaryConcern: .redness, rawSeverityScore: 3, severity: .mild, confidence: 0.8),
            FaceRegionResult(region: .rightCheek, primaryConcern: .redness, rawSeverityScore: 3, severity: .mild, confidence: 0.8),
            FaceRegionResult(region: .leftUnderEye, primaryConcern: .underEye, rawSeverityScore: 3, severity: .mild, confidence: 0.8),
            FaceRegionResult(region: .rightUnderEye, primaryConcern: .underEye, rawSeverityScore: 3, severity: .mild, confidence: 0.8)
        ]

        let anchors = SkinFaceMapAnchorService.resolvedAnchors(detected: [], results: results)
        let leftCheek = try #require(anchors.first { $0.region == .leftCheek })
        let rightCheek = try #require(anchors.first { $0.region == .rightCheek })
        let leftUnderEye = try #require(anchors.first { $0.region == .leftUnderEye })
        let rightUnderEye = try #require(anchors.first { $0.region == .rightUnderEye })

        #expect(leftCheek.normalizedX > rightCheek.normalizedX)
        #expect(leftUnderEye.normalizedX > rightUnderEye.normalizedX)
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

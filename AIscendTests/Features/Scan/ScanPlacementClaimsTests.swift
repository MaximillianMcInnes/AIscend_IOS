//
//  ScanPlacementClaimsTests.swift
//  AIscendTests
//

import Foundation
import Testing
@testable import AIscend

/// AIscend has no population data, so share cards and result copy must never claim a
/// "top N%" ranking. The only percentile left is the bell curve labelled "Illustrative".
struct ScanPlacementClaimsTests {
    private func record(overall: Double) -> PersistedScanRecord {
        PersistedScanRecord(
            payload: ScanPayload(scores: ScanScores(overall: overall, potential: overall + 6)),
            meta: ScanResultMeta(
                frontUrl: "front.jpg",
                sideUrl: "side.jpg",
                email: "claims@aiscend.app",
                type: "premium",
                scanId: "claims-scan",
                source: "scan-flow"
            ),
            savedAt: Date(timeIntervalSince1970: 1_800_000_000)
        )
    }

    private func makesRankingClaim(_ text: String) -> Bool {
        text.range(of: #"(?i)\btop\s*\d|\d+\s*%\s*top|above roughly"#, options: .regularExpression) != nil
    }

    @Test(arguments: [45.0, 72.0, 88.0])
    func shareCardsAndCaptionsMakeNoRankingClaim(overall: Double) {
        let scan = record(overall: overall)
        for payload in [AIScendSharePayload.scanResult(from: scan), .placement(from: scan)] {
            let texts = [
                payload.title, payload.subtitle, payload.supportingLine, payload.callout ?? "",
                payload.shareCaption, payload.heroValue + (payload.heroSuffix ?? "")
            ] + payload.metrics.map { "\($0.title) \($0.value) \($0.detail)" }
            for text in texts {
                #expect(!makesRankingClaim(text), "\(payload.contentType.rawValue): \(text)")
            }
        }
        #expect(!makesRankingClaim(scan.placementNarrative))
    }

    @Test func placementCardLeadsWithTheScoreAndKeepsTheLabelledCurve() {
        let payload = AIScendSharePayload.placement(from: record(overall: 72))
        #expect(payload.heroValue == "72")
        #expect(payload.heroSuffix == "/100")
        #expect(payload.distribution != nil)
    }
}

import Foundation
import XCTest
@testable import AIscend

final class RatingsFoundationModelsTests: XCTestCase {
    func testPhotoSourceDecodesLegacyAndCurrentValues() throws {
        let decoder = JSONDecoder()

        XCTAssertEqual(
            try decoder.decode(RatingsPhotoSource.self, from: Data(#""dailyPhoto""#.utf8)),
            .dailyPhoto
        )
        XCTAssertEqual(
            try decoder.decode(RatingsPhotoSource.self, from: Data(#""daily_photo""#.utf8)),
            .dailyPhoto
        )
        XCTAssertEqual(
            try decoder.decode(RatingsPhotoSource.self, from: Data(#""scan_photo""#.utf8)),
            .scanPhoto
        )
    }

    func testPhotoSourceEncodesBackendContractValue() throws {
        let encoded = try JSONEncoder().encode(RatingsPhotoSource.scanPhoto)
        XCTAssertEqual(String(decoding: encoded, as: UTF8.self), #""scan_photo""#)
    }

    func testOverviewToleratesFutureResponseFields() throws {
        let data = Data(
            """
            {
              "schemaVersion": 2,
              "serverTime": "2026-07-27T12:00:00Z",
              "userId": "owner",
              "activeSubmissionId": "submission",
              "activePhoto": {
                "id": "photo",
                "version": 2,
                "status": "active",
                "source": "scan_photo",
                "imageURL": "https://signed.invalid/photo",
                "thumbnailURL": "https://signed.invalid/thumb",
                "activatedAt": "2026-07-20T12:00:00Z"
              },
              "currentRating": 1675,
              "confidenceTier": "established",
              "league": {
                "tier": "platinum",
                "title": "Platinum",
                "rating": 1675,
                "minimumElo": 1600,
                "promotionThreshold": 1750,
                "demotionThreshold": 1600,
                "progressToNextLeague": 0.5,
                "nextTier": "diamond",
                "previousTier": "gold",
                "version": "ratings-leagues-v1"
              },
              "globalRank": 42,
              "leagueRank": 8,
              "weeklyMovement": 3,
              "validComparisons": 57,
              "canReplacePhoto": false,
              "nextPhotoChangeAt": "2026-07-27T12:00:00Z",
              "accountStanding": "good",
              "futureField": {"safeToIgnore": true}
            }
            """.utf8
        )
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let overview = try decoder.decode(RatingsOverview.self, from: data)

        XCTAssertEqual(overview.league.tier, .platinum)
        XCTAssertEqual(overview.league.clampedProgress, 0.5)
        XCTAssertEqual(overview.activePhoto?.source, .scanPhoto)
        XCTAssertFalse(overview.authoritativePhotoChangeAllowed)
    }
}

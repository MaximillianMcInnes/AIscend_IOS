import XCTest
@testable import AIscend

final class RatingsEloServiceTests: XCTestCase {
    func testExpectedScoreForEqualRatingsIsOneHalf() {
        XCTAssertEqual(
            RatingsEloService.expectedScore(playerElo: 1200, opponentElo: 1200),
            0.5,
            accuracy: 0.000_001
        )
    }

    func testExpectedScoreUsesFourHundredPointScale() {
        XCTAssertEqual(
            RatingsEloService.expectedScore(playerElo: 1400, opponentElo: 1000),
            1 / 1.1,
            accuracy: 0.000_001
        )
    }

    func testWinnerAndLoserUpdatesUseIndependentKFactors() {
        let update = RatingsEloService.update(
            winnerElo: 1000,
            loserElo: 1000,
            winnerComparisonsReceived: 0,
            loserComparisonsReceived: 200
        )

        XCTAssertEqual(update.winnerRating, 1020)
        XCTAssertEqual(update.loserRating, 992)
        XCTAssertEqual(update.winnerDelta, 20)
        XCTAssertEqual(update.loserDelta, -8)
    }

    func testRatingIsClampedToMinimum() {
        let update = RatingsEloService.update(
            winnerElo: 2000,
            loserElo: 100,
            winnerComparisonsReceived: 200,
            loserComparisonsReceived: 0
        )

        XCTAssertGreaterThanOrEqual(update.loserRating, 100)
    }

    func testKFactorSelection() {
        XCTAssertEqual(RatingsEloService.kFactor(comparisonsReceived: 0), 40)
        XCTAssertEqual(RatingsEloService.kFactor(comparisonsReceived: 19), 40)
        XCTAssertEqual(RatingsEloService.kFactor(comparisonsReceived: 20), 24)
        XCTAssertEqual(RatingsEloService.kFactor(comparisonsReceived: 199), 24)
        XCTAssertEqual(RatingsEloService.kFactor(comparisonsReceived: 200), 16)
    }

    func testLeagueAssignmentBoundaries() {
        XCTAssertEqual(RatingsEloService.league(for: 899), .bronze)
        XCTAssertEqual(RatingsEloService.league(for: 900), .silver)
        XCTAssertEqual(RatingsEloService.league(for: 1049), .silver)
        XCTAssertEqual(RatingsEloService.league(for: 1050), .gold)
        XCTAssertEqual(RatingsEloService.league(for: 1200), .platinum)
        XCTAssertEqual(RatingsEloService.league(for: 1350), .diamond)
        XCTAssertEqual(RatingsEloService.league(for: 1500), .elite)
    }

    func testPairKeyIsNormalized() {
        XCTAssertEqual(
            RatingsEloService.normalizedPairKey("user-b", "user-a"),
            "user-a_user-b"
        )
        XCTAssertEqual(
            RatingsEloService.normalizedPairKey("user-a", "user-b"),
            "user-a_user-b"
        )
    }
}

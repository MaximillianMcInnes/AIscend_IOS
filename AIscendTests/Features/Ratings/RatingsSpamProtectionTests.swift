import XCTest
@testable import AIscend

final class RatingsSpamProtectionTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testDuplicateComparisonIsRejected() {
        let failure = RatingsVoteGuard.validate(
            vote: vote(),
            comparisonAlreadyExists: true,
            leftStillEligible: true,
            rightStillEligible: true,
            currentLeftPhotoId: "left-photo",
            currentRightPhotoId: "right-photo"
        )

        XCTAssertEqual(failure, .duplicateComparison)
    }

    func testSubSevenHundredMillisecondChoiceGetsRemainderDelay() {
        let decision = RatingsRateLimitService.evaluate(
            state: .empty(at: now),
            side: .left,
            responseDurationMilliseconds: 525,
            now: now
        )

        XCTAssertTrue(decision.shouldAffectElo)
        XCTAssertEqual(decision.nextDelayMilliseconds, 175)
        XCTAssertTrue(decision.signals.contains(.rapidVoting))
    }

    func testSixtyChoicesInTenMinutesStopsEloAndStartsTenMinuteCooldown() {
        var state = RatingsRateLimitState.empty(at: now.addingTimeInterval(-300))
        state.recentActionTimestamps = (0..<60).map {
            now.addingTimeInterval(TimeInterval(-$0))
        }
        state.ratingCount = 60

        let decision = RatingsRateLimitService.evaluate(
            state: state,
            side: .right,
            responseDurationMilliseconds: 900,
            now: now
        )

        XCTAssertFalse(decision.shouldAffectElo)
        XCTAssertTrue(decision.signals.contains(.tenMinuteLimitExceeded))
        XCTAssertEqual(decision.state.recentActionTimestamps.count, 60)
        XCTAssertEqual(
            decision.blockedUntil?.timeIntervalSince(now) ?? -1,
            10 * 60,
            accuracy: 0.001
        )
    }

    func testTwoHundredChoicesInRollingDayStopsElo() {
        var state = RatingsRateLimitState.empty(at: now.addingTimeInterval(-3_600))
        state.dailyRatingCount = 200

        let decision = RatingsRateLimitService.evaluate(
            state: state,
            side: .right,
            responseDurationMilliseconds: 900,
            now: now
        )

        XCTAssertFalse(decision.shouldAffectElo)
        XCTAssertTrue(decision.signals.contains(.twentyFourHourLimitExceeded))
        XCTAssertNotNil(decision.blockedUntil)
    }

    func testHighConfidenceAutomationMarksChoiceButStopsElo() {
        var state = RatingsRateLimitState.empty(at: now)
        state.ratingCount = 25
        state.suspicionScore = 65
        state.averageDecisionTime = 300

        let decision = RatingsRateLimitService.evaluate(
            state: state,
            side: .left,
            responseDurationMilliseconds: 100,
            now: now
        )

        XCTAssertFalse(decision.shouldAffectElo)
        XCTAssertTrue(decision.signals.contains(.highConfidenceAutomation))
        XCTAssertNotNil(decision.blockedUntil)
        XCTAssertEqual(decision.state.ratingCount, 26)
    }

    func testNaturalDeliberateRunRemainsEligibleForElo() {
        var state = RatingsRateLimitState.empty(at: now)
        state.ratingCount = 12
        state.leftSelectionCount = 7
        state.rightSelectionCount = 5
        state.averageDecisionTime = 1_500

        let decision = RatingsRateLimitService.evaluate(
            state: state,
            side: .left,
            responseDurationMilliseconds: 1_100,
            now: now
        )

        XCTAssertTrue(decision.shouldAffectElo)
        XCTAssertNil(decision.blockedUntil)
        XCTAssertEqual(decision.nextDelayMilliseconds, 0)
    }

    func testExpiredTimestampsAreRemoved() {
        var state = RatingsRateLimitState.empty(at: now.addingTimeInterval(-1_000))
        state.recentActionTimestamps = [
            now.addingTimeInterval(-601),
            now.addingTimeInterval(-599)
        ]

        let decision = RatingsRateLimitService.evaluate(
            state: state,
            side: .right,
            responseDurationMilliseconds: 900,
            now: now
        )

        XCTAssertEqual(decision.state.recentActionTimestamps.count, 2)
        XCTAssertFalse(decision.signals.contains(.tenMinuteLimitExceeded))
    }

    private func vote() -> RatingsBattleVote {
        RatingsBattleVote(
            comparisonId: "comparison",
            pairKey: "left_right",
            raterUserId: "rater",
            leftUserId: "left",
            rightUserId: "right",
            leftPhotoId: "left-photo",
            rightPhotoId: "right-photo",
            selectedUserId: "left",
            selectedSide: .left,
            responseDurationMilliseconds: 900
        )
    }
}

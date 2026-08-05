import XCTest
@testable import AIscend

final class RatingsLeagueConfigurationTests: XCTestCase {
    func testLeagueBoundaryDerivation() {
        let configuration = RatingsLeagueConfiguration.standard

        XCTAssertEqual(configuration.league(for: 899), .bronze)
        XCTAssertEqual(configuration.league(for: 900), .silver)
        XCTAssertEqual(configuration.league(for: 1_049), .silver)
        XCTAssertEqual(configuration.league(for: 1_050), .gold)
        XCTAssertEqual(configuration.league(for: 1_200), .platinum)
        XCTAssertEqual(configuration.league(for: 1_350), .diamond)
        XCTAssertEqual(configuration.league(for: 1_500), .elite)
    }

    func testProgressReportsNextPromotionThreshold() {
        let progress = RatingsLeagueConfiguration.standard.progress(for: 1_125)

        XCTAssertEqual(progress.current, .gold)
        XCTAssertEqual(progress.previous, .silver)
        XCTAssertEqual(progress.next, .platinum)
        XCTAssertEqual(progress.nextThreshold, 1_200)
        XCTAssertEqual(progress.eloToNextLeague, 75)
        XCTAssertEqual(progress.fraction, 0.5, accuracy: 0.0001)
    }

    func testISOWeekUsesWeekYearAtBoundary() {
        let date = Date(timeIntervalSince1970: 1_735_689_600) // 2025-01-01 UTC

        XCTAssertEqual(RatingsWeeklyPeriod.id(for: date), "2025-W01")
    }
}

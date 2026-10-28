//
//  RatioBattleResultsFlowUITests.swift
//  AIscendUITests
//

import XCTest

final class RatioBattleResultsFlowUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testRevealLeadsIntoPillarsThenRatiosWithBackPreservingSlides() {
        let app = launchBattle("decisivePersonA", extra: ["--uitest-reduce-motion"])
        XCTAssertTrue(app.staticTexts["MOGS"].waitForExistence(timeout: 8))
        attachScreenshot(app, name: "Mog Battle Reveal")

        app.buttons["ratio-battle-start-button"].tap()
        XCTAssertTrue(app.staticTexts["THE FOUR PILLARS"].waitForExistence(timeout: 4))
        attachScreenshot(app, name: "Mog Battle Pillars")

        app.buttons["ratio-battle-pillars-continue-button"].tap()
        XCTAssertTrue(app.staticTexts["Canthal Tilt"].waitForExistence(timeout: 4))

        app.buttons["ratio-battle-back-button"].tap()
        XCTAssertTrue(app.staticTexts["THE FOUR PILLARS"].waitForExistence(timeout: 4))
    }

    @MainActor
    func testDeepDiveCanSkipStraightToVerdict() {
        let app = launchBattle("decisivePersonA", initial: "firstRatio")
        XCTAssertTrue(app.staticTexts["Canthal Tilt"].firstMatch.waitForExistence(timeout: 8))
        app.buttons["ratio-battle-nav-skip-button"].tap()
        XCTAssertTrue(app.staticTexts["THE VERDICT"].waitForExistence(timeout: 4))
    }

    @MainActor
    func testHorizontalSwipeAdvancesBetweenFullScreenSlides() {
        let app = launchBattle("decisivePersonA", initial: "firstRatio")
        XCTAssertTrue(app.staticTexts["Canthal Tilt"].firstMatch.waitForExistence(timeout: 8))
        let swipeStart = app.coordinate(withNormalizedOffset: CGVector(dx: 0.82, dy: 0.55))
        let swipeEnd = app.coordinate(withNormalizedOffset: CGVector(dx: 0.18, dy: 0.55))
        swipeStart.press(forDuration: 0.05, thenDragTo: swipeEnd)
        XCTAssertTrue(app.staticTexts["CATEGORY COMPLETE"].waitForExistence(timeout: 4))
    }

    @MainActor
    func testCategorySummaryIsInsertedAfterItsFinalRatio() {
        let app = launchBattle("decisivePersonA", initial: "firstCategory")
        XCTAssertTrue(app.staticTexts["CATEGORY COMPLETE"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["Eyes & Brows"].exists)
        XCTAssertTrue(app.buttons["ratio-battle-next-category-button"].exists)
        attachScreenshot(app, name: "Ratio Battle Category Summary")
    }

    @MainActor
    func testReviewIndexJumpsDirectlyBackToSelectedRatio() {
        let app = launchBattle("decisivePersonA", initial: "overall")
        let review = app.buttons["ratio-battle-review-button"]
        reveal(review, in: app)
        XCTAssertTrue(review.isHittable)
        review.tap()

        let ratio = app.buttons["ratio-review-index-canthal_tilt"]
        XCTAssertTrue(ratio.waitForExistence(timeout: 4))
        ratio.tap()
        XCTAssertTrue(app.staticTexts["Canthal Tilt"].waitForExistence(timeout: 4))
    }

    @MainActor
    func testWinnerRevealAndFinalResultUseEngineOutcome() {
        let ratioApp = launchBattle("decisivePersonB", initial: "firstRatio")
        XCTAssertTrue(ratioApp.staticTexts["Person B wins this ratio"].waitForExistence(timeout: 5))
        ratioApp.terminate()

        let overallApp = launchBattle("decisivePersonA", initial: "overall")
        XCTAssertTrue(overallApp.staticTexts["Person A mogs Person B"].waitForExistence(timeout: 8))
        XCTAssertTrue(overallApp.staticTexts["Why Person A won"].exists)
        attachScreenshot(overallApp, name: "Mog Battle Verdict")
    }

    @MainActor
    func testVerdictEndsTheBattleStory() {
        let app = launchBattle("mixedCategoryResults", initial: "verdict")
        XCTAssertTrue(app.staticTexts["THE VERDICT"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["ratio-battle-done-button"].isHittable)
        XCTAssertTrue(app.buttons["ratio-battle-share-button"].isHittable)
    }

    @MainActor
    func testReducedMotionFlowKeepsAllInformationAvailable() {
        let app = launchBattle("decisivePersonA", initial: "firstRatio", extra: ["--uitest-reduce-motion"])
        XCTAssertTrue(app.staticTexts["Canthal Tilt"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["ratio-battle-next-button"].exists)
        XCTAssertTrue(app.staticTexts["Person A wins this ratio"].exists)
    }

    @MainActor
    func testLargeDynamicTypeAndLongNamesRemainNavigable() {
        let app = launchBattle("longNames", initial: "overall", extra: ["--uitest-large-dynamic-type"])
        XCTAssertTrue(app.staticTexts["THE VERDICT"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["ratio-battle-close-button"].isHittable)
    }

    @MainActor
    func testOneSidedMissingDataIsExcludedWithoutZero() {
        let app = launchBattle("oneSidedMissing", initial: "firstRatio")
        XCTAssertTrue(app.staticTexts["Not enough data"].waitForExistence(timeout: 8))
        let missingMeasurement = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS[c] %@", "measurement not returned"))
            .firstMatch
        XCTAssertTrue(missingMeasurement.exists)
    }

    @MainActor
    func testBothSidedMissingDataIsExcludedWithoutCelebration() {
        let app = launchBattle("insufficientData", initial: "firstRatio")
        XCTAssertTrue(app.staticTexts["Not enough data"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.staticTexts["Person A wins this ratio"].exists)
        XCTAssertFalse(app.staticTexts["Person B wins this ratio"].exists)
    }

    private func launchBattle(
        _ scenario: String,
        initial: String? = nil,
        extra: [String] = []
    ) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "--uitest-complete-onboarding",
            "--uitest-force-signed-in",
            "--uitest-start-tab=home",
            "--uitest-disable-daily-photo-prompts",
            "--uitest-disable-daily-streak-prompts",
            "--uitest-disable-app-open-paywall",
            "--uitest-ratio-battle=\(scenario)",
            "--uitest-ratio-battle-token=\(UUID().uuidString)"
        ] + (initial.map { ["--uitest-ratio-battle-initial=\($0)"] } ?? []) + extra
        app.launch()
        return app
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<6 where !element.isHittable {
            app.swipeUp()
        }
    }

    private func attachScreenshot(_ app: XCUIApplication, name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

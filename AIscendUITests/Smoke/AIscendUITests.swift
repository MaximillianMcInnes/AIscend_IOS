//
//  AIscendUITests.swift
//  AIscendUITests
//
//  Created by user294334 on 4/7/26.
//

import XCTest

final class AIscendUITests: XCTestCase {
    /// Steps through the 3-slide teaser every in-app paywall opens with.
    private func walkPremiumTeaser(in app: XCUIApplication) {
        let next = app.buttons["premium-carousel-next"]
        for _ in 0..<3 {
            XCTAssertTrue(next.waitForExistence(timeout: 10))
            let enabled = expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: next)
            wait(for: [enabled], timeout: 5)
            next.tap()
        }
    }

    private func launchApp(
        startTab: String = "scan",
        additionalArguments: [String] = []
    ) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "--uitest-complete-onboarding",
            "--uitest-force-signed-in",
            "--uitest-start-tab=\(startTab)",
            "--uitest-disable-daily-photo-prompts",
            "--uitest-disable-app-open-paywall"
        ] + additionalArguments
        app.launch()
        return app
    }

    override func setUpWithError() throws {
        // Put setup code here. This method is called before the invocation of each test method in the class.

        // In UI tests it is usually best to stop immediately when a failure occurs.
        continueAfterFailure = false

        // In UI tests it’s important to set the initial state - such as interface orientation - required for your tests before they run. The setUp method is a good place to do this.
    }

    override func tearDownWithError() throws {
        // Put teardown code here. This method is called after the invocation of each test method in the class.
    }

    @MainActor
    func testExample() throws {
        let app = launchApp()
        XCTAssertTrue(app.otherElements["scan-studio-new-scan-root"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["premium-close-button"].exists, "A normal app open must not present a paywall.")
    }

    @MainActor
    func testRoutineUsesHabitFirstNavigationAndDefaultsToToday() throws {
        let app = launchApp(startTab: "routine")

        let today = app.buttons["routine-section-today"]
        let plan = app.buttons["routine-section-plan"]
        let progress = app.buttons["routine-section-progress"]
        XCTAssertTrue(today.waitForExistence(timeout: 8))
        XCTAssertEqual(today.value as? String, "Selected")
        XCTAssertTrue(app.descendants(matching: .any)["routine-today-content"].firstMatch.exists)
        XCTAssertTrue(app.descendants(matching: .any)["routine-quick-log"].firstMatch.exists)
        XCTAssertFalse(app.buttons["routine-section-exercises"].exists)
        XCTAssertFalse(app.buttons["routine-section-tracking"].exists)

        plan.tap()
        XCTAssertTrue(app.descendants(matching: .any)["routine-plan-content"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Jaw Training"].exists)
        XCTAssertTrue(app.staticTexts["Facial Training"].exists)

        progress.tap()
        XCTAssertTrue(app.descendants(matching: .any)["routine-progress-content"].firstMatch.waitForExistence(timeout: 5))
    }

    @MainActor
    func testContextualPaywallIsDismissibleAndReturnsToTriggeringSurface() throws {
        let app = launchApp(additionalArguments: ["--uitest-paywall=styleAnalysis"])

        walkPremiumTeaser(in: app)

        let close = app.buttons["premium-close-button"]
        XCTAssertTrue(close.waitForExistence(timeout: 10))
        let hero = app.descendants(matching: .any)["premium-context-hero"]
        XCTAssertTrue(hero.exists)
        XCTAssertTrue(hero.label.localizedCaseInsensitiveContains("dress for your face"))
        XCTAssertTrue(close.isHittable)
        close.tap()

        XCTAssertTrue(app.otherElements["scan-studio-new-scan-root"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testScanStudioLoadsPreviousScansWhenToggleIsTapped() throws {
        let app = launchApp()
        let sortLabel = app.staticTexts["Sort"]
        XCTAssertTrue(app.otherElements["scan-studio-new-scan-root"].waitForExistence(timeout: 5))

        let previousScansButton = app.buttons["scan-studio-tab-previousScans"]

        XCTAssertTrue(previousScansButton.waitForExistence(timeout: 5))
        XCTAssertTrue(previousScansButton.isHittable)
        XCTAssertFalse(sortLabel.exists)

        previousScansButton.tap()

        expectation(for: NSPredicate(format: "value == %@", "Selected"), evaluatedWith: previousScansButton)
        waitForExpectations(timeout: 5)
        XCTAssertTrue(sortLabel.waitForExistence(timeout: 5))
    }

    @MainActor
    func testMoreLookalikeIsDisabled() throws {
        let app = launchApp(startTab: "more")

        let lookalikeButton = app.buttons["more-lookalike"]
        XCTAssertTrue(lookalikeButton.waitForExistence(timeout: 5))
        XCTAssertFalse(lookalikeButton.isEnabled)
        XCTAssertFalse(app.staticTexts["Celebrity Lookalike"].exists)
    }

    @MainActor
    func testMoreUpcomingSectionsAreDisabled() throws {
        let app = launchApp(startTab: "more")

        for identifier in ["more-gymaxxing", "more-hormones"] {
            let button = app.buttons[identifier]
            XCTAssertTrue(button.waitForExistence(timeout: 5), "Missing \(identifier)")
            XCTAssertFalse(button.isEnabled, "\(identifier) should remain unavailable")
        }
    }

    @MainActor
    func testRatingsShowsBrandAndKeepsRankingUnavailable() throws {
        let app = launchApp(startTab: "more")
        let ratings = app.buttons["more-ratings"]
        XCTAssertTrue(ratings.waitForExistence(timeout: 5))
        ratings.tap()

        XCTAssertTrue(app.otherElements["ratings-root-tabs"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts.matching(identifier: "ratings-brand-watermark").count, 1)

        let ranking = app.buttons["ratings-ranking-coming-soon"]
        XCTAssertTrue(ranking.exists)
        XCTAssertFalse(ranking.isEnabled)
        XCTAssertTrue(app.buttons["ratings-tab-rate"].exists)
        XCTAssertTrue(app.buttons["ratings-tab-photo"].exists)
        XCTAssertFalse(app.staticTexts["Leaderboard"].exists)
        XCTAssertFalse(app.staticTexts["Elo"].exists)
        XCTAssertFalse(app.staticTexts["Percentile"].exists)
    }

    @MainActor
    func testMoreHubOmitsLeaderboardAndSkinLab() throws {
        let app = launchApp(startTab: "more")

        XCTAssertTrue(app.buttons["more-peptide-tracking"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["more-leaderboard"].exists)
        XCTAssertFalse(app.buttons["more-skin-lab"].exists)
    }

    @MainActor
    func testMorePeptideTrackingOpens() throws {
        let app = launchApp(startTab: "more")

        let peptideButton = app.buttons["more-peptide-tracking"]
        XCTAssertTrue(peptideButton.waitForExistence(timeout: 5))
        peptideButton.tap()

        XCTAssertTrue(app.descendants(matching: .any)["protocol-tracker-root"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testMoreVoiceMaxxingIsLocked() throws {
        let app = launchApp(startTab: "more")

        // Voice Maxxing is closed for now, so More doesn't offer it.
        XCTAssertTrue(app.buttons["more-peptide-tracking"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["more-voice-maxxing"].exists)
    }

    @MainActor
    func testFreeGrowthHubExposesLifecycleSurfaces() throws {
        let app = launchApp(startTab: "more")
        let growthButton = app.buttons["more-growth"]
        XCTAssertTrue(growthButton.waitForExistence(timeout: 5))
        growthButton.tap()

        XCTAssertTrue(app.descendants(matching: .any)["growth-hub-root"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["growth-build-habit"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["growth-replace-habit"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Weekly Ascend"].exists)
        XCTAssertTrue(app.staticTexts["Growth Timeline"].exists)
    }

    @MainActor
    func testSignedOutOpeningCompletesIntoTheAnimatedIntro() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "--uitest-reset-onboarding",
            "--uitest-force-signed-out"
        ]
        app.launch()

        XCTAssertTrue(app.staticTexts["Welcome to AIScend"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["Next"].isHittable)
    }

    @MainActor
    func testSignedInOpeningNeverShowsTheSpecialWelcome() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "--uitest-reset-onboarding",
            "--uitest-force-signed-in",
            "--uitest-disable-app-open-paywall"
        ]
        app.launch()

        XCTAssertTrue(app.staticTexts["What’s your gender?"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.staticTexts["Welcome to AIScend"].exists)
    }

    @MainActor
    func testOfflineNoticeCanBeDismissedWithoutLosingTheSignedOutWelcome() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "--uitest-reset-onboarding",
            "--uitest-force-signed-out",
            "--uitest-network-offline"
        ]
        app.launch()

        let notice = app.descendants(matching: .any)["connection-unavailable-screen"]
        XCTAssertTrue(notice.waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["No connection right now"].exists)

        let close = app.descendants(matching: .any)["connection-unavailable-close"].firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        close.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()

        XCTAssertTrue(app.staticTexts["Welcome to AIScend"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testFullOnboardingReturnsAfterTheAnimatedIntro() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "--uitest-reset-onboarding",
            "--uitest-complete-entry-intro",
            "--uitest-force-signed-out",
            "--uitest-onboarding-streamlined"
        ]
        app.launch()

        // Cendi says hi before the first question.
        XCTAssertTrue(app.staticTexts["Hey, I’m Cendi!"].waitForExistence(timeout: 8))
        let progress = app.descendants(matching: .any)["entry-onboarding-progress"].firstMatch
        XCTAssertTrue(progress.exists)
        XCTAssertEqual(progress.label, "Onboarding step 1 of 24")
        app.buttons["growth-onboarding-next"].tap()

        // Gender, name and age now share one page.
        XCTAssertTrue(app.staticTexts["A bit about you"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["Male"].isHittable)
        XCTAssertTrue(app.textFields["entry-about-you-name"].exists)
        XCTAssertEqual(progress.label, "Onboarding step 2 of 24")
    }

    @MainActor
    func testOnboardingEndsWithOnePersonalizedValueReveal() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "--uitest-reset-onboarding",
            "--uitest-complete-entry-intro",
            "--uitest-force-signed-out",
            "--uitest-entry-value-reveal",
            "--uitest-onboarding-streamlined"
        ]
        app.launch()

        XCTAssertTrue(app.descendants(matching: .any)["entry-onboarding-value-reveal"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["Alex, your Ascension starts here"].exists)
        XCTAssertEqual(
            app.descendants(matching: .any)["entry-onboarding-progress"].firstMatch.label,
            "Onboarding step 23 of 24"
        )
        XCTAssertTrue(app.buttons["growth-onboarding-next"].isHittable)
    }

    @MainActor
    func testAccountCreationPrecedesThePrivateFacialScan() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "--uitest-reset-onboarding",
            "--uitest-complete-entry-onboarding",
            "--uitest-force-signed-out"
        ]
        app.launch()

        XCTAssertTrue(app.descendants(matching: .any)["account-creation-card"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["Create your account to start your facial scan"].exists)
        XCTAssertFalse(app.staticTexts["Upload your face"].exists)
    }

    @MainActor
    func testPostSignInActivationStaysFullScreenThroughTourPaywallPillarsAndScan() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "--uitest-reset-onboarding",
            "--uitest-complete-entry-onboarding",
            "--uitest-force-signed-in",
            "--uitest-disable-system-review",
            "--uitest-disable-daily-photo-prompts",
            "--uitest-disable-daily-streak-prompts",
            "--uitest-disable-app-open-paywall"
        ]
        app.launch()

        let featureTour = app.descendants(matching: .any)["post-sign-in-feature-tour"]
        XCTAssertTrue(featureTour.waitForExistence(timeout: 10))
        XCTAssertFalse(app.otherElements["scan-studio-new-scan-root"].exists)

        // No skip: Continue through every beat. The launch loader overlays the first screen
        // while it builds, so wait until the button is tappable.
        let next = app.buttons["post-sign-in-feature-next"]
        wait(for: [expectation(for: NSPredicate(format: "isHittable == true"), evaluatedWith: next)], timeout: 10)
        XCTAssertFalse(app.buttons["post-sign-in-feature-skip"].exists)
        let activationPaywall = app.descendants(matching: .any)["post-sign-in-premium-upsell"]
        // Page transitions briefly make Continue unhittable, so wait for it before each tap.
        for _ in 0..<12 where !activationPaywall.exists {
            guard next.waitForExistence(timeout: 3) else { break }
            if next.isHittable { next.tap() }
            _ = activationPaywall.waitForExistence(timeout: 1)
        }

        // The review moment and the separate paywall stage were retired from activation
        // (PostSignInActivationProgressStore.stage); a free user now meets one activation paywall.
        XCTAssertFalse(app.descendants(matching: .any)["post-sign-in-review-moment"].exists)
        XCTAssertTrue(activationPaywall.waitForExistence(timeout: 10))
        XCTAssertFalse(app.otherElements["scan-studio-new-scan-root"].exists)

        // The close button appears after a short delay.
        let continueFree = app.buttons["activation-paywall-close"]
        XCTAssertTrue(continueFree.waitForExistence(timeout: 8))
        let hittable = expectation(for: NSPredicate(format: "isHittable == true"), evaluatedWith: continueFree)
        wait(for: [hittable], timeout: 6)
        continueFree.tap()

        // Closing the upsell leads to the learn loop, the five pillars, then Cendi's one-button scan beat.
        let pillarsIntro = app.descendants(matching: .any)["post-sign-in-pillars-intro"]
        // The close button fades in, so a tap during its fade can be dropped: try once more.
        if !pillarsIntro.waitForExistence(timeout: 4), continueFree.exists { continueFree.tap() }
        XCTAssertTrue(pillarsIntro.waitForExistence(timeout: 8))
        XCTAssertFalse(app.otherElements["scan-studio-new-scan-root"].exists)
        let loopSkip = app.buttons["post-sign-in-learn-loop-skip"]
        XCTAssertTrue(loopSkip.waitForExistence(timeout: 5))
        loopSkip.tap()
        let pillarsSkip = app.buttons["pillars-explainer-skip"]
        XCTAssertTrue(pillarsSkip.waitForExistence(timeout: 5))
        pillarsSkip.tap()
        let startScan = app.buttons["post-sign-in-side-profile-start"]
        XCTAssertTrue(startScan.waitForExistence(timeout: 5))
        startScan.tap()

        XCTAssertTrue(
            app.descendants(matching: .any)["post-sign-in-first-face-scan"]
                .waitForExistence(timeout: 8)
        )
        XCTAssertFalse(app.otherElements["scan-studio-new-scan-root"].exists)
    }

    @MainActor
    func testAccountDeletionFlowCanBeInitiatedAndConfirmed() throws {
        let app = launchApp(startTab: "more")

        let profileButton = app.buttons["Profile"]
        XCTAssertTrue(profileButton.waitForExistence(timeout: 5))
        profileButton.tap()

        let deleteAccountButton = app.buttons["profile-delete-account-button"]
        XCTAssertTrue(deleteAccountButton.waitForExistence(timeout: 5))
        for _ in 0..<4 where !deleteAccountButton.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(deleteAccountButton.isHittable)
        deleteAccountButton.tap()

        let confirmationButton = app.buttons["Delete account"]
        XCTAssertTrue(confirmationButton.waitForExistence(timeout: 5))
        confirmationButton.tap()

        XCTAssertTrue(app.buttons["Continue with Google"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testLaunchPerformance() throws {
        if #available(macOS 10.15, iOS 13.0, tvOS 13.0, watchOS 7.0, *) {
            // This measures how long it takes to launch your application.
            measure(metrics: [XCTApplicationLaunchMetric()]) {
                XCUIApplication().launch()
            }
        }
    }
}

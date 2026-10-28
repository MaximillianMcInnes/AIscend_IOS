import Foundation
import Testing
@testable import AIscend

@MainActor
@Suite("Onboarding analytics clock")
struct OnboardingAnalyticsClockTests {
    private let start = Date(timeIntervalSince1970: 1_000_000)

    private func makeClock() -> OnboardingAnalyticsClock {
        let defaults = UserDefaults(suiteName: "OnboardingAnalyticsClockTests.\(UUID().uuidString)")!
        return OnboardingAnalyticsClock(defaults: defaults, isAppActive: { true })
    }

    @Test func screenDurationIsForegroundTimeOnly() {
        let clock = makeClock()
        clock.screenBegan("gender", now: start)
        clock.pause(now: start.addingTimeInterval(10))
        // Five minutes in the background must not count.
        clock.resume(now: start.addingTimeInterval(310))

        let seconds = clock.screenEnded("gender", now: start.addingTimeInterval(314))

        #expect(seconds == 14)
        #expect(clock.activeSeconds == 14)
    }

    @Test func endingADifferentScreenReportsNothing() {
        let clock = makeClock()
        clock.screenBegan("gender", now: start)

        #expect(clock.screenEnded("name", now: start.addingTimeInterval(5)) == nil)
        #expect(clock.activeSeconds == 0)
    }

    @Test func switchingScreensBanksThePreviousOne() {
        let clock = makeClock()
        clock.screenBegan("welcome_dashboard", now: start)
        clock.screenBegan("welcome_your_path", now: start.addingTimeInterval(3))
        clock.screenEnded("welcome_your_path", now: start.addingTimeInterval(7))

        #expect(clock.activeSeconds == 7)
    }

    @Test func startTimeSurvivesRepeatedStartsAndResets() {
        let clock = makeClock()
        clock.markStarted(now: start)
        clock.markStarted(now: start.addingTimeInterval(60))

        #expect(clock.secondsSinceStart(now: start.addingTimeInterval(90)) == 90)

        clock.reset()
        #expect(clock.secondsSinceStart(now: start.addingTimeInterval(90)) == nil)
        #expect(clock.activeSeconds == 0)
    }
}

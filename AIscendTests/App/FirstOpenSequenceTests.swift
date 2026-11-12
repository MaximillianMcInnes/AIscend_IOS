import Foundation
import Testing

@testable import AIscend

@MainActor
struct FirstOpenSequenceTests {
    private func freshDefaults() -> UserDefaults {
        let name = "FirstOpenSequenceTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test func playsOnFirstLaunchOnlyThenNeverAgain() {
        let defaults = freshDefaults()
        #expect(FirstOpenSequence.shouldPlay(defaults: defaults, hasStartedOnboarding: false, isStreamlined: true, arguments: []))
        FirstOpenSequence.markSeen(defaults: defaults)
        #expect(!FirstOpenSequence.shouldPlay(defaults: defaults, hasStartedOnboarding: false, isStreamlined: true, arguments: []))
    }

    @Test func skipsExistingUsersClassicAndUITests() {
        let defaults = freshDefaults()
        #expect(!FirstOpenSequence.shouldPlay(defaults: defaults, hasStartedOnboarding: true, isStreamlined: true, arguments: []))
        #expect(!FirstOpenSequence.shouldPlay(defaults: defaults, hasStartedOnboarding: false, isStreamlined: false, arguments: []))
        #expect(!FirstOpenSequence.shouldPlay(defaults: defaults, hasStartedOnboarding: false, isStreamlined: true, arguments: ["--uitest-force-signed-out"]))
        #expect(FirstOpenSequence.shouldPlay(defaults: defaults, hasStartedOnboarding: true, isStreamlined: false, arguments: ["--uitest-first-open"]))
    }

    @Test func firstChangeRoundTrips() {
        let defaults = freshDefaults()
        #expect(FirstOpenSequence.firstChange(defaults: defaults) == nil)
        FirstOpenSequence.saveFirstChange(.jawline, defaults: defaults)
        #expect(FirstOpenSequence.firstChange(defaults: defaults) == .jawline)
    }

    @Test func glowUpStartsGlumAndEndsClear() {
        let before = CendiGlowUp.look(at: 0)
        #expect(before == CendiLook(acne: 1, doubleChin: 1, jawline: 0))
        #expect(CendiGlowUp.look(at: CendiGlowUp.duration) == CendiLook(acne: 0, doubleChin: 0, jawline: 1))
    }

    @Test func beamClearsSpotsTopToBottom() {
        // Halfway through the sweep: spots above the middle of the head are gone, ones below remain.
        let mid = CendiGlowUp.look(at: (CendiGlowUp.scanStart + CendiGlowUp.scanEnd) / 2).acne
        for spot in CendiLook.acneSpots {
            let visible = CendiLook.spotVisibility(lat: spot.lat, acne: mid)
            if CendiLook.depth(ofLatitude: spot.lat) < 0.4 { #expect(visible == 0) }
            if CendiLook.depth(ofLatitude: spot.lat) > 0.6 { #expect(visible == 1) }
        }
    }
}

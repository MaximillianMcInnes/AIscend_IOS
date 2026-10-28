import Foundation
import Testing
@testable import AIscend

@MainActor
@Suite("Premium plan upgrade timing")
struct PremiumPlanUpgradeStoreTests {
    private func makeStore() -> PremiumPlanUpgradeStore {
        let suite = "PremiumPlanUpgradeStoreTests.\(UUID().uuidString)"
        return PremiumPlanUpgradeStore(defaults: UserDefaults(suiteName: suite)!)
    }

    @Test func hiddenUntilPremiumForTwoDays() {
        let store = makeStore()
        let start = Date(timeIntervalSince1970: 1_000_000)
        #expect(!store.isEligible(now: start))

        store.notePremiumActive(now: start)
        #expect(!store.isEligible(now: start.addingTimeInterval(PremiumPlanUpgradeStore.minimumPremiumAge - 1)))
        #expect(store.isEligible(now: start.addingTimeInterval(PremiumPlanUpgradeStore.minimumPremiumAge)))
    }

    @Test func firstPremiumDateIsNotOverwritten() {
        let store = makeStore()
        let start = Date(timeIntervalSince1970: 1_000_000)
        store.notePremiumActive(now: start)
        store.notePremiumActive(now: start.addingTimeInterval(PremiumPlanUpgradeStore.minimumPremiumAge))
        #expect(store.isEligible(now: start.addingTimeInterval(PremiumPlanUpgradeStore.minimumPremiumAge)))
    }

    @Test func snoozeHidesThenReturnsAndStopsAfterMaxDismissals() {
        let store = makeStore()
        let start = Date(timeIntervalSince1970: 1_000_000)
        store.notePremiumActive(now: start)
        var now = start.addingTimeInterval(PremiumPlanUpgradeStore.minimumPremiumAge)

        for _ in 0..<(PremiumPlanUpgradeStore.maxDismissals - 1) {
            store.snooze(now: now)
            #expect(!store.isEligible(now: now.addingTimeInterval(60)))
            now = now.addingTimeInterval(PremiumPlanUpgradeStore.snoozeInterval)
            #expect(store.isEligible(now: now))
        }

        store.snooze(now: now)
        #expect(!store.isEligible(now: now.addingTimeInterval(PremiumPlanUpgradeStore.snoozeInterval * 10)))
    }
}

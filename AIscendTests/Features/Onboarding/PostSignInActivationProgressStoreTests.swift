import Foundation
import Testing
@testable import AIscend

struct PostSignInActivationProgressStoreTests {
    @Test func stagesHaveTheRequiredJourneyOrder() {
        #expect(PostSignInActivationStage.allCases == [
            .featureTour,
            .premiumTour,
            .premiumUpsell,
            .pillarsIntro,
            .reviewMoment,
            .paywall,
            .firstFaceScan,
            .finalUpsell,
            .completed
        ])
    }

    @Test func defaultsToFeatureTourAndPersistsActiveStages() throws {
        let suiteName = "PostSignInActivationProgressStoreTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let userID = "activation-user"
        #expect(PostSignInActivationProgressStore.stage(for: userID, defaults: defaults) == .featureTour)

        for stage in [PostSignInActivationStage.featureTour, .premiumTour, .premiumUpsell, .pillarsIntro, .firstFaceScan, .finalUpsell, .completed] {
            PostSignInActivationProgressStore.save(stage, for: userID, defaults: defaults)
            #expect(PostSignInActivationProgressStore.stage(for: userID, defaults: defaults) == stage)
        }
    }

    @Test func retiredReviewAndPaywallStagesMigrateDirectlyToFirstScan() throws {
        let suiteName = "PostSignInActivationProgressStoreTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        for (index, stage) in [PostSignInActivationStage.reviewMoment, .paywall].enumerated() {
            let userID = "legacy-user-\(index)"
            PostSignInActivationProgressStore.save(stage, for: userID, defaults: defaults)

            #expect(PostSignInActivationProgressStore.stage(for: userID, defaults: defaults) == .firstFaceScan)
            #expect(PostSignInActivationProgressStore.load(for: userID, defaults: defaults) == .firstFaceScan)
        }
    }

    @Test func progressIsIsolatedByAuthenticatedUser() throws {
        let suiteName = "PostSignInActivationProgressStoreTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        PostSignInActivationProgressStore.advance(to: .featureTour, for: "user-a", defaults: defaults)
        PostSignInActivationProgressStore.advance(to: .firstFaceScan, for: "user-b", defaults: defaults)

        #expect(PostSignInActivationProgressStore.stage(for: "user-a", defaults: defaults) == .featureTour)
        #expect(PostSignInActivationProgressStore.stage(for: "user-b", defaults: defaults) == .firstFaceScan)
        #expect(PostSignInActivationProgressStore.stage(for: "user-c", defaults: defaults) == .featureTour)
    }

    @Test func resetReturnsOnlyTheSelectedUserToTheBeginning() throws {
        let suiteName = "PostSignInActivationProgressStoreTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        PostSignInActivationProgressStore.save(.firstFaceScan, for: "user-a", defaults: defaults)
        PostSignInActivationProgressStore.complete(for: "user-b", defaults: defaults)
        PostSignInActivationProgressStore.reset(for: "user-a", defaults: defaults)

        #expect(PostSignInActivationProgressStore.stage(for: "user-a", defaults: defaults) == .featureTour)
        #expect(PostSignInActivationProgressStore.requiresActivation(for: "user-a", defaults: defaults))
        #expect(PostSignInActivationProgressStore.stage(for: "user-b", defaults: defaults) == .completed)
    }

    @Test func activationRequirementUsesDedicatedPerAccountProgress() throws {
        let suiteName = "PostSignInActivationProgressStoreTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        // A missing record represents both a newly created account and an established
        // account that predates the post-sign-in activation journey.
        #expect(PostSignInActivationProgressStore.requiresActivation(for: "new-user", defaults: defaults))
        #expect(PostSignInActivationProgressStore.requiresActivation(for: "existing-user", defaults: defaults))

        PostSignInActivationProgressStore.complete(for: "existing-user", defaults: defaults)

        #expect(PostSignInActivationProgressStore.requiresActivation(for: "new-user", defaults: defaults))
        #expect(!PostSignInActivationProgressStore.requiresActivation(for: "existing-user", defaults: defaults))
    }
}

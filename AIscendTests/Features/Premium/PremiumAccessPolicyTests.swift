import Foundation
import Testing
@testable import AIscend

@Suite("Premium access policy")
struct PremiumAccessPolicyTests {
    @Test func premiumUnlocksEveryDeclaredFeature() {
        for feature in AIScendPremiumFeature.allCases {
            #expect(AIScendPremiumAccessPolicy.canAccess(feature, isPremium: true))
        }
    }

    @Test func freeScanKeepsOverviewEyesJawAndLocksAdvancedPages() {
        let access = ScanAccessController(isUserPremium: false)

        #expect(access.canViewSection(.overview))
        #expect(access.canViewSection(.facialScoring))
        #expect(access.canViewSection(.harmony))
        #expect(access.canViewSection(.eyes))
        #expect(access.canViewSection(.jaw))
        #expect(!access.canViewSection(.placement))
        #expect(!access.canViewSection(.lips))
        #expect(!access.canViewSection(.sideProfile))
        #expect(!access.canViewSection(.colourAnalysis))
    }

    @Test func highValueProcessingUsesActionGates() {
        #expect(AIScendPremiumAccessPolicy.gateMode(for: .mogBattleGeneration) == .lockedAction)
        #expect(AIScendPremiumAccessPolicy.gateMode(for: .voiceMaxxing) == .lockedAction)
        #expect(AIScendPremiumAccessPolicy.gateMode(for: .scanTransformation) == .postActionPaywall)
        #expect(AIScendPremiumAccessPolicy.gateMode(for: .advancedRatings) == .partialPreview)
        #expect(AIScendPremiumAccessPolicy.gateMode(for: .personalisedSkinRoutine) == .partialPreview)
    }

    @Test func freeHabitLimitsRemainUseful() {
        #expect(AIScendPremiumAccessPolicy.freePillarCount == 2)
        #expect(AIScendPremiumAccessPolicy.freeRepresentativeRankingCount == 2)
        #expect(AIScendPremiumAccessPolicy.freeRoutineTaskLimit >= 3)
        #expect(ProtocolFeatureGate(isPremium: false, protocolCount: 0).canUse(.unlimitedProtocols))
        #expect(ProtocolFeatureGate(isPremium: false, protocolCount: 0).historyWindowDays == 7)
    }

    @MainActor
    @Test func automaticPaywallAppearsOncePerCompletedContextAndNeverForPremium() throws {
        let suiteName = "PremiumAccessPolicyTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = AIScendAutomaticPaywallSuppressionStore(
            defaults: defaults,
            storageKey: "automatic-paywalls"
        )

        #expect(store.shouldPresent(
            feature: .scanTransformation,
            contextID: "scan-123",
            userID: "user-1",
            isPremium: false
        ))
        #expect(!store.shouldPresent(
            feature: .scanTransformation,
            contextID: "scan-123",
            userID: "user-1",
            isPremium: false
        ))
        #expect(!store.shouldPresent(
            feature: .scanTransformation,
            contextID: "scan-456",
            userID: "user-1",
            isPremium: true
        ))
    }

    @MainActor
    @Test func automaticPaywallSuppressionSurvivesRelaunch() throws {
        let suiteName = "PremiumAccessPolicyTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let first = AIScendAutomaticPaywallSuppressionStore(defaults: defaults, storageKey: "automatic-paywalls")
        #expect(first.shouldPresent(
            feature: .scanTransformation,
            contextID: "scan-persisted",
            userID: nil,
            isPremium: false
        ))

        let relaunched = AIScendAutomaticPaywallSuppressionStore(defaults: defaults, storageKey: "automatic-paywalls")
        #expect(!relaunched.shouldPresent(
            feature: .scanTransformation,
            contextID: "scan-persisted",
            userID: nil,
            isPremium: false
        ))
    }

    @Test func productPresentationUsesSubscriptionsOnlyInConversionOrder() {
        #expect(StoreProductID.premiumSubscriptions == [.weekly, .yearly, .monthly, .yearly1499, .monthly199])
        #expect(StoreProductID.defaultPaywallSelection == .weekly)
        #expect(StoreProductID.weekly.paywallBadge == "Most Popular")
        #expect(StoreProductID.yearly.paywallBadge == "Best Value")
        #expect(StoreProductID.monthly.paywallBadge == nil)
        #expect(!StoreProductID.premiumSubscriptions.contains(.singleReport))
        #expect(PaywallOffering.control.plans == [.weekly, .yearly, .monthly])
        #expect(PaywallOffering.control.defaultSelection == .weekly)
    }

    @Test func paywallOfferingShowsOnlyTheOfferingsPlans() throws {
        let variant = try #require(PaywallOffering(
            identifier: "no_trial_199",
            productIDs: ["AIscend_Pro_Monthly_199", "AIscend_Pro_Yearly_1499"]
        ))
        #expect(variant.plans == [.yearly1499, .monthly199])
        #expect(variant.defaultSelection == .yearly1499)
        #expect(variant.plans.map(\.plan) == [.yearly, .monthly])

        let control = try #require(PaywallOffering(
            identifier: "default",
            productIDs: ["AIscend_Pro_Monthly", "AIscend_Pro_Yearly", "AIscend_Weekly_Yearly"]
        ))
        #expect(control.plans == PaywallOffering.control.plans)

        // Test Store / unknown products fall back to the local control plans.
        #expect(PaywallOffering(identifier: "default", productIDs: ["monthly", "yearly"]) == nil)
        #expect(PaywallOffering(identifier: "default", productIDs: [StoreProductID.singleReport.rawValue]) == nil)
    }

    @Test func storeKitConfigurationContainsOnlyTruthfulRecurringOffers() throws {
        let configurationURL = try #require(
            Bundle.main.url(
                forResource: "AIscend: AI Face & Glow Up",
                withExtension: "storekit"
            )
        )
        let data = try Data(contentsOf: configurationURL)
        let root = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let groups = try #require(root["subscriptionGroups"] as? [[String: Any]])
        let subscriptions = groups.flatMap { $0["subscriptions"] as? [[String: Any]] ?? [] }
        let productIDs = Set(subscriptions.compactMap { $0["productID"] as? String })

        #expect(productIDs == Set(StoreProductID.premiumSubscriptions.map(\.rawValue)))
        #expect((root["products"] as? [[String: Any]])?.isEmpty == true)
        #expect((root["nonRenewingSubscriptions"] as? [[String: Any]])?.isEmpty == true)
        #expect(subscriptions.allSatisfy { ($0["introductoryOffers"] as? [[String: Any]])?.isEmpty == true })

        let weekly = try #require(
            subscriptions.first { $0["productID"] as? String == StoreProductID.weekly.rawValue }
        )
        #expect(weekly["displayPrice"] as? String == "2.49")

        let settings = try #require(root["settings"] as? [String: Any])
        #expect(settings["_storefront"] as? String == "GBR")
        #expect(settings["_locale"] as? String == "en_GB")
    }

    @MainActor
    @Test func paywallOfferIsTruthfulDismissibleAndStable() {
        let first = AIScendPremiumPaywallPresentation(
            feature: .scanTransformation,
            placement: .scanPremiumPush,
            source: "scan/report#123",
            contextKey: "raw-scan-id-should-not-escape"
        )
        let second = AIScendPremiumPaywallPresentation(
            feature: .scanTransformation,
            placement: .scanPremiumPush,
            source: "scan/report#123",
            contextKey: "raw-scan-id-should-not-escape"
        )

        #expect(first.offer == .standard)
        #expect(first.isDismissable)
        #expect(PaywallExperimentManager.trialLengthDays == 0)
        #expect(!PaywallExperimentManager.showsOneTimeReportFallback)
        #expect(first.experimentID == second.experimentID)
        #expect(first.baseplate == second.baseplate)
        #expect(first.source == "scan_report_123")
        #expect(first.contextKeyHash == second.contextKeyHash)
        #expect(first.contextKeyHash != "raw-scan-id-should-not-escape")
        #expect(first.surface == .contextual)
        #expect(first.valueContext?.needsCalibration == true)

        for placement in PaywallPlacement.allCases {
            #expect(PaywallExperimentManager.allowsClose(for: placement))
        }
    }

    @Test func everyPremiumFeatureUsesAPersonalisedValueFirstJourney() throws {
        for feature in AIScendPremiumFeature.allCases {
            #expect(feature.usesValueFirstJourney)

            let context = try #require(PremiumValueContextFactory.contextual(feature: feature))
            #expect(!context.signals.isEmpty)
            #expect(context.needsCalibration)
            #expect(context.calibrationOptions.count == 3)
        }
    }

    @Test func voiceFallbackIsCalibrationNotFabricatedAnalytics() throws {
        let context = try #require(PremiumValueContextFactory.contextual(feature: .voiceMaxxing))

        #expect(context.sourceKind == .quickCalibration)
        #expect(!context.hasRealData)
        #expect(context.needsCalibration)
        #expect(context.signals.contains { $0.value == "Baseline needed" })
        #expect(!context.signals.contains { $0.value.contains("Hz") || $0.value.contains("%") })
    }

    @Test func realSignalsTakePrecedenceWithoutEnteringFactoryAnalytics() throws {
        let signal = PremiumValueSignal(
            id: "saved-visible-score",
            title: "Visible baseline",
            value: "72/100",
            detail: "Saved result",
            symbol: "checkmark.seal.fill"
        )
        let context = try #require(PremiumValueContextFactory.contextual(
            feature: .lockedScanDiagnostics,
            goalTitles: ["Jawline"],
            realSignals: [signal],
            sourceKind: .savedScan
        ))

        #expect(context.hasRealData)
        #expect(context.sourceKind == .savedScan)
        #expect(context.signals == [signal])
    }

    @MainActor
    @Test func onboardingPresentationUsesDedicatedSurfaceAndDisplayOnlyContext() {
        let context = PremiumValueContextFactory.onboarding(
            firstName: "Ari",
            goalTitles: ["Skin", "Jawline"],
            generatedBestVersion: true
        )
        let presentation = PaywallRouter.shared.makePresentation(
            feature: .scanTransformation,
            placement: .postSignInWelcome,
            source: "post_sign_in_value_journey",
            contextKey: "account-id",
            surface: .onboarding,
            valueContext: context
        )

        #expect(presentation.surface == .onboarding)
        #expect(presentation.valueContext?.sourceKind == .completedResult)
        #expect(presentation.contextKeyHash != "account-id")
    }

    @MainActor
    @Test func explicitLockedFeatureTapCanCreateAnotherPresentation() {
        let first = PaywallRouter.shared.makePresentation(
            feature: .lockedScanDiagnostics,
            placement: .lockedScanSection,
            source: "locked_result"
        )
        let second = PaywallRouter.shared.makePresentation(
            feature: .lockedScanDiagnostics,
            placement: .lockedScanSection,
            source: "locked_result"
        )

        #expect(first.id != second.id)
        #expect(first.placement == second.placement)
        #expect(first.experimentID == second.experimentID)
        #expect(first.surface == .contextual)
        #expect(first.valueContext != nil)
    }

    @Test func placementContractHasNoColdOpenTriggerAndMapsEveryFeature() {
        #expect(!PaywallPlacement.allCases.contains { $0.rawValue.lowercased().contains("appopen") })
        #expect(!PaywallPlacement.allCases.contains { $0.trigger.lowercased().contains("cold_start") })

        for feature in AIScendPremiumFeature.allCases {
            #expect(feature.canonicalPaywallPlacement.defaultFeature.requiresPremium)
        }
    }

    @MainActor
    @Test func canonicalPaywallAnalyticsExcludeSensitiveContext() {
        let properties = AnalyticsManager.privacySafePaywallParameters([
            AnalyticsPropertyKey.placement.rawValue: PaywallPlacement.scanPremiumPush.rawValue,
            AnalyticsPropertyKey.feature.rawValue: AIScendPremiumFeature.scanTransformation.rawValue,
            AnalyticsPropertyKey.productID.rawValue: StoreProductID.monthly.rawValue,
            AnalyticsPropertyKey.priceLocal.rawValue: "€5.99",
            AnalyticsPropertyKey.currency.rawValue: "EUR",
            AnalyticsPropertyKey.userID.rawValue: "account-123",
            AnalyticsPropertyKey.anonymousID.rawValue: "anonymous-123",
            "raw_scan_id": "scan-123",
            "face_image_url": "private://image",
            "facial_measurement": 42,
            "overall_score": 88
        ])

        #expect(properties[AnalyticsPropertyKey.placement.rawValue] as? String == PaywallPlacement.scanPremiumPush.rawValue)
        #expect(properties[AnalyticsPropertyKey.productID.rawValue] as? String == StoreProductID.monthly.rawValue)
        #expect(properties[AnalyticsPropertyKey.currency.rawValue] as? String == "EUR")
        #expect(properties[AnalyticsPropertyKey.userID.rawValue] == nil)
        #expect(properties[AnalyticsPropertyKey.anonymousID.rawValue] == nil)
        #expect(properties["raw_scan_id"] == nil)
        #expect(properties["face_image_url"] == nil)
        #expect(properties["facial_measurement"] == nil)
        #expect(properties["overall_score"] == nil)
    }

    @Test func purchaseOutcomeCategoriesCoverPendingCancellationAndFailure() {
        #expect(PremiumPurchaseOutcome.cancelled.failureCategory == "user_cancelled")
        #expect(PremiumPurchaseOutcome.pending.failureCategory == "pending")
        #expect(PremiumPurchaseOutcome.failed("storekit_error").failureCategory == "storekit_error")
    }

    @Test func premiumCompletionGateAllowsExactlyOneDestination() {
        var gate = PremiumPurchaseCompletionGate()
        let firstCompletion = gate.consume()
        let duplicateCompletion = gate.consume()

        #expect(firstCompletion)
        #expect(!duplicateCompletion)
        #expect(gate.hasCompleted)
        #expect(PremiumPurchaseSuccessAction.allCasesForTesting == [.continueToUnlockedFeature, .openToday])
    }

    @Test func verifiedPurchaseShowsSuccessWhileRestoreResumesTheFeature() {
        #expect(
            PremiumVerifiedActivationPolicy.destination(for: .purchase, productID: "premium_monthly")
                == .showPurchaseSuccess(productID: "premium_monthly")
        )
        #expect(
            PremiumVerifiedActivationPolicy.destination(for: .restore, productID: nil)
                == .resumeRequestedFeature
        )
    }
}

private extension PremiumPurchaseSuccessAction {
    static var allCasesForTesting: [PremiumPurchaseSuccessAction] {
        [.continueToUnlockedFeature, .openToday]
    }
}

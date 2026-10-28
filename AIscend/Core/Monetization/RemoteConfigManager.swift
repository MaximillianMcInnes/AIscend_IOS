//
//  RemoteConfigManager.swift
//  AIscend
//

import Foundation

#if canImport(FirebaseRemoteConfig)
import FirebaseRemoteConfig
#endif

@MainActor
final class RemoteConfigManager: ObservableObject {
    static let shared = RemoteConfigManager()

    @Published private(set) var paywallVariant = "contextual_value_v1"
    @Published private(set) var trialLengthDays = 0
    @Published private(set) var showOneTimeReport = false
    @Published private(set) var freeScanPreviewMode = "blurred"
    @Published private(set) var annualPriceCopy = "monthly_equivalent"
    @Published private(set) var allowPaywallCloseOnOnboarding = true
    @Published private(set) var premiumChallengeEnabled = true
    @Published private(set) var progressPaywallEnabled = true
    @Published private(set) var aiCoachFreeLimit = 1
    @Published private(set) var growthEnabledExperimentIDs: Set<GrowthExperimentID> = []
    @Published private(set) var growthNotificationHoldoutPercentage = 0.0
    /// The shorter signed-out onboarding (merged screens, chapters, one tour).
    /// Read once per install by `EntryOnboardingVariant`, so flipping it only
    /// affects people who have not started onboarding yet.
    @Published private(set) var onboardingV2Enabled = true

    private init() {}

    func configureDefaultsAndFetch() async {
        applyDefaults()

        #if canImport(FirebaseRemoteConfig)
        FirebaseBootstrapper.configure()
        guard FirebaseBootstrapper.isReady else {
            return
        }

        let remoteConfig = RemoteConfig.remoteConfig()
        let settings = RemoteConfigSettings()
        #if DEBUG
        settings.minimumFetchInterval = 0
        #else
        settings.minimumFetchInterval = 3600
        #endif
        remoteConfig.configSettings = settings

        remoteConfig.setDefaults([
            "paywall_variant": "contextual_value_v1" as NSObject,
            "trial_length_days": 0 as NSObject,
            "show_one_time_report": false as NSObject,
            "free_scan_preview_mode": "blurred" as NSObject,
            "annual_price_copy": "monthly_equivalent" as NSObject,
            "allow_paywall_close_on_onboarding": true as NSObject,
            "premium_challenge_enabled": true as NSObject,
            "progress_paywall_enabled": true as NSObject,
            "ai_coach_free_limit": 1 as NSObject,
            "growth_enabled_experiment_ids": "" as NSObject,
            "growth_notification_holdout_percentage": 0 as NSObject,
            "onboarding_v2_enabled": true as NSObject
        ])

        do {
            _ = try await remoteConfig.fetchAndActivate()
            apply(remoteConfig: remoteConfig)
        } catch {
            #if DEBUG
            print("AIscend Remote Config fetch failed:", error.localizedDescription)
            #endif
        }
        #endif

        AnalyticsManager.setUserProperty(.paywallVariant, value: paywallVariant)
        AnalyticsManager.setUserProperty(.trialEligible, value: "false")
    }

    func applyDefaults() {
        paywallVariant = "contextual_value_v1"
        trialLengthDays = 0
        showOneTimeReport = false
        freeScanPreviewMode = "blurred"
        annualPriceCopy = "monthly_equivalent"
        allowPaywallCloseOnOnboarding = true
        premiumChallengeEnabled = true
        progressPaywallEnabled = true
        aiCoachFreeLimit = 1
        growthEnabledExperimentIDs = []
        growthNotificationHoldoutPercentage = 0
        onboardingV2Enabled = true
    }

    #if canImport(FirebaseRemoteConfig)
    private func apply(remoteConfig: RemoteConfig) {
        paywallVariant = stringValue("paywall_variant", remoteConfig: remoteConfig, fallback: paywallVariant)
        // Introductory offers and one-time reports are intentionally disabled until
        // StoreKit returns a configured product with a real delivery path.
        trialLengthDays = 0
        showOneTimeReport = false
        freeScanPreviewMode = stringValue("free_scan_preview_mode", remoteConfig: remoteConfig, fallback: freeScanPreviewMode)
        annualPriceCopy = stringValue("annual_price_copy", remoteConfig: remoteConfig, fallback: annualPriceCopy)
        allowPaywallCloseOnOnboarding = true
        premiumChallengeEnabled = boolValue("premium_challenge_enabled", remoteConfig: remoteConfig, fallback: premiumChallengeEnabled)
        progressPaywallEnabled = boolValue("progress_paywall_enabled", remoteConfig: remoteConfig, fallback: progressPaywallEnabled)
        aiCoachFreeLimit = intValue("ai_coach_free_limit", remoteConfig: remoteConfig, fallback: aiCoachFreeLimit)
        growthEnabledExperimentIDs = Set(
            stringValue("growth_enabled_experiment_ids", remoteConfig: remoteConfig, fallback: "")
                .split(separator: ",")
                .compactMap { GrowthExperimentID(rawValue: $0.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()) }
        )
        growthNotificationHoldoutPercentage = min(
            max(doubleValue("growth_notification_holdout_percentage", remoteConfig: remoteConfig, fallback: 0), 0),
            1
        )
        onboardingV2Enabled = boolValue("onboarding_v2_enabled", remoteConfig: remoteConfig, fallback: onboardingV2Enabled)
    }

    private func stringValue(_ key: String, remoteConfig: RemoteConfig, fallback: String) -> String {
        let value = remoteConfig.configValue(forKey: key).stringValue
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? fallback : trimmed
    }

    private func intValue(_ key: String, remoteConfig: RemoteConfig, fallback: Int) -> Int {
        let value = remoteConfig.configValue(forKey: key).numberValue.intValue
        return value == 0 ? fallback : value
    }

    private func boolValue(_ key: String, remoteConfig: RemoteConfig, fallback: Bool) -> Bool {
        let source = remoteConfig.configValue(forKey: key).source
        return source == .static ? fallback : remoteConfig.configValue(forKey: key).boolValue
    }

    private func doubleValue(_ key: String, remoteConfig: RemoteConfig, fallback: Double) -> Double {
        let value = remoteConfig.configValue(forKey: key)
        return value.source == .static ? fallback : value.numberValue.doubleValue
    }
    #endif
}

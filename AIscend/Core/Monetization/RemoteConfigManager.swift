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

    @Published private(set) var paywallVariant = "annual_hero_v1"
    @Published private(set) var trialLengthDays = 7
    @Published private(set) var showOneTimeReport = true
    @Published private(set) var freeScanPreviewMode = "blurred"
    @Published private(set) var annualPriceCopy = "monthly_equivalent"
    @Published private(set) var allowPaywallCloseOnOnboarding = false
    @Published private(set) var premiumChallengeEnabled = true
    @Published private(set) var progressPaywallEnabled = true
    @Published private(set) var aiCoachFreeLimit = 1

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
            "paywall_variant": "annual_hero_v1" as NSObject,
            "trial_length_days": 7 as NSObject,
            "show_one_time_report": true as NSObject,
            "free_scan_preview_mode": "blurred" as NSObject,
            "annual_price_copy": "monthly_equivalent" as NSObject,
            "allow_paywall_close_on_onboarding": false as NSObject,
            "premium_challenge_enabled": true as NSObject,
            "progress_paywall_enabled": true as NSObject,
            "ai_coach_free_limit": 1 as NSObject
        ])

        do {
            _ = try await remoteConfig.fetchAndActivate()
            apply(remoteConfig: remoteConfig)
        } catch {
            #if DEBUG
            print("AIScend Remote Config fetch failed:", error.localizedDescription)
            #endif
        }
        #endif

        AnalyticsManager.setUserProperty(.paywallVariant, value: paywallVariant)
        AnalyticsManager.setUserProperty(.trialEligible, value: trialLengthDays > 0 ? "true" : "false")
    }

    func applyDefaults() {
        paywallVariant = "annual_hero_v1"
        trialLengthDays = 7
        showOneTimeReport = true
        freeScanPreviewMode = "blurred"
        annualPriceCopy = "monthly_equivalent"
        allowPaywallCloseOnOnboarding = false
        premiumChallengeEnabled = true
        progressPaywallEnabled = true
        aiCoachFreeLimit = 1
    }

    #if canImport(FirebaseRemoteConfig)
    private func apply(remoteConfig: RemoteConfig) {
        paywallVariant = stringValue("paywall_variant", remoteConfig: remoteConfig, fallback: paywallVariant)
        trialLengthDays = intValue("trial_length_days", remoteConfig: remoteConfig, fallback: trialLengthDays)
        showOneTimeReport = boolValue("show_one_time_report", remoteConfig: remoteConfig, fallback: showOneTimeReport)
        freeScanPreviewMode = stringValue("free_scan_preview_mode", remoteConfig: remoteConfig, fallback: freeScanPreviewMode)
        annualPriceCopy = stringValue("annual_price_copy", remoteConfig: remoteConfig, fallback: annualPriceCopy)
        allowPaywallCloseOnOnboarding = boolValue("allow_paywall_close_on_onboarding", remoteConfig: remoteConfig, fallback: allowPaywallCloseOnOnboarding)
        premiumChallengeEnabled = boolValue("premium_challenge_enabled", remoteConfig: remoteConfig, fallback: premiumChallengeEnabled)
        progressPaywallEnabled = boolValue("progress_paywall_enabled", remoteConfig: remoteConfig, fallback: progressPaywallEnabled)
        aiCoachFreeLimit = intValue("ai_coach_free_limit", remoteConfig: remoteConfig, fallback: aiCoachFreeLimit)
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
    #endif
}

//
//  PaywallExperimentManager.swift
//  AIscend
//

import Foundation

@MainActor
enum PaywallExperimentManager {
    static var variant: String {
        RemoteConfigManager.shared.paywallVariant
    }

    static var trialLengthDays: Int {
        RemoteConfigManager.shared.trialLengthDays
    }

    static var showsOneTimeReportFallback: Bool {
        RemoteConfigManager.shared.showOneTimeReport
    }

    static func allowsClose(for placement: PaywallPlacement) -> Bool {
        // Remote Config keeps the onboarding hard-paywall close behaviour experimentable without an app release.
        if placement == .onboardingResultReveal {
            return RemoteConfigManager.shared.allowPaywallCloseOnOnboarding
        }
        return true
    }
}

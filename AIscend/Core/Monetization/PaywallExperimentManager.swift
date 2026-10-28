//
//  PaywallExperimentManager.swift
//  AIscend
//

import Foundation

@MainActor
enum PaywallExperimentManager {
    private static let assignmentKey = "aiscend.paywall.experiment.contextual-value-v1"

    static var variant: String {
        let remoteVariant = RemoteConfigManager.shared.paywallVariant
        if let stored = UserDefaults.standard.string(forKey: assignmentKey), !stored.isEmpty {
            return stored
        }

        let seed = AnalyticsManager.anonymousID + "|" + remoteVariant
        let bucket = stableHash(seed) % 10
        let assignment = bucket == 0 ? "holdout" : remoteVariant
        UserDefaults.standard.set(assignment, forKey: assignmentKey)
        return assignment
    }

    static var trialLengthDays: Int {
        0
    }

    static var showsOneTimeReportFallback: Bool {
        false
    }

    static func allowsClose(for placement: PaywallPlacement) -> Bool {
        _ = placement
        return true
    }

    static var baseplate: AIScendPremiumPaywallBaseplate {
        variant == "holdout" ? .signal : .focus
    }

    private static func stableHash(_ value: String) -> UInt64 {
        value.utf8.reduce(14_695_981_039_346_656_037) { hash, byte in
            (hash ^ UInt64(byte)) &* 1_099_511_628_211
        }
    }
}

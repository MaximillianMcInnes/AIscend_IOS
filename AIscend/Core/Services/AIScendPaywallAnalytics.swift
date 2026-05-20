//
//  AIScendPaywallAnalytics.swift
//  AIscend
//

import Foundation

#if canImport(FirebaseAnalytics)
import FirebaseAnalytics
#endif

enum AIScendPaywallAnalytics {
    static func setUserID(_ userID: String?) {
        #if canImport(FirebaseAnalytics)
        guard FirebaseBootstrapper.shouldCollectAnalytics else {
            return
        }

        Analytics.setUserID(userID)
        #else
        _ = userID
        #endif
    }

    static func updateSubscriptionStatus(isPremium: Bool) {
        track("subscription_status_updated", params: ["is_premium": isPremium])
    }

    static func track(_ placement: String, params: [String: Any] = [:]) {
        let eventName = analyticsEventName(from: placement)
        let sanitizedParams = sanitized(params)

        #if DEBUG
        print("AIScend analytics event:", eventName, sanitizedParams)
        #endif

        #if canImport(FirebaseAnalytics)
        guard FirebaseBootstrapper.shouldCollectAnalytics else {
            return
        }

        FirebaseBootstrapper.configure()
        guard FirebaseBootstrapper.isReady else {
            return
        }

        Analytics.logEvent(eventName, parameters: sanitizedParams)
        #endif
    }

    static func trackPaywallRequest(
        feature: AIScendPremiumFeature,
        accessPlan: AIScendUserAccessPlan,
        source: String? = nil
    ) {
        var params = feature.analyticsParams
        params["access_plan"] = accessPlan.rawValue

        if let source, !source.isEmpty {
            params["source"] = source
        }

        track(feature.paywallPlacement, params: params)
    }

    static func trackPlacementIfKnown(
        _ placement: String?,
        feature: AIScendPremiumFeature,
        accessPlan: AIScendUserAccessPlan
    ) {
        guard let placement, Self.hardGatePlacements.contains(placement) else {
            return
        }

        track(
            placement,
            params: [
                "feature": feature.rawValue,
                "access_plan": accessPlan.rawValue
            ]
        )
    }

    private static let hardGatePlacements: Set<String> = [
        "chat_limit_reached",
        "scan_results_premium_gate",
        "previous_scan_locked",
        "scan_limit_reached"
    ]

    private static func analyticsEventName(from placement: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "_"))
        let normalized = placement
            .unicodeScalars
            .map { allowed.contains($0) ? Character($0) : "_" }
            .reduce(into: "") { $0.append($1) }
            .trimmingCharacters(in: CharacterSet(charactersIn: "_"))

        let fallback = normalized.isEmpty ? "paywall_event" : normalized
        return String(fallback.prefix(40))
    }

    private static func sanitized(_ params: [String: Any]) -> [String: Any] {
        params.reduce(into: [String: Any]()) { result, pair in
            guard !pair.key.hasPrefix("$") else {
                return
            }

            switch pair.value {
            case let value as String:
                result[pair.key] = value
            case let value as Bool:
                result[pair.key] = value
            case let value as Int:
                result[pair.key] = value
            case let value as Double:
                result[pair.key] = value
            case let value as Float:
                result[pair.key] = Double(value)
            case let value as Date:
                result[pair.key] = ISO8601DateFormatter().string(from: value)
            case let value as URL:
                result[pair.key] = value.absoluteString
            default:
                result[pair.key] = String(describing: pair.value)
            }
        }
    }
}

//
//  PaywallRouter.swift
//  AIscend
//

import Foundation

@MainActor
final class PaywallRouter: ObservableObject {
    struct ActivePaywall: Identifiable, Equatable {
        let id = UUID()
        let placement: PaywallPlacement
    }

    static let shared = PaywallRouter()

    @Published var activePaywall: ActivePaywall?

    private init() {}

    func requirePremium(
        placement: PaywallPlacement,
        action: @escaping () -> Void
    ) {
        Task {
            if await EntitlementManager.shared.requirePremium(placement: placement) {
                action()
            } else {
                present(placement: placement)
            }
        }
    }

    func present(placement: PaywallPlacement) {
        AnalyticsManager.notePremiumFeatureAttempted()
        AnalyticsManager.logPremiumFeatureAttempted(placement: placement)
        activePaywall = ActivePaywall(placement: placement)
    }

    func dismiss() {
        if let placement = activePaywall?.placement {
            AnalyticsManager.logPaywallEvent(.paywallDismissed, placement: placement)
        }
        activePaywall = nil
    }
}

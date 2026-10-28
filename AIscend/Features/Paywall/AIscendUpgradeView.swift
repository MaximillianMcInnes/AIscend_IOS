//
//  AIscendUpgradeView.swift
//  AIscend
//

import SwiftUI

enum AIscendUpgradePlanID: String, CaseIterable, Identifiable {
    case monthly
    case yearly
    case weekly

    var id: String { rawValue }

    var productID: String {
        switch self {
        case .monthly: StoreProductID.monthly.rawValue
        case .yearly: StoreProductID.yearly.rawValue
        case .weekly: StoreProductID.weekly.rawValue
        }
    }
}

struct AIscendUpgradePlan: Identifiable, Equatable {
    let id: AIscendUpgradePlanID
}

/// The profile/legacy upgrade route is intentionally a thin wrapper so it
/// cannot drift from contextual pricing, terms, restore, or accessibility.
struct AIscendUpgradeView: View {
    let premiumURL: URL?
    let onDismiss: () -> Void
    let trialEligible: Bool
    let onSubscribe: ((AIscendUpgradePlan) -> Void)?
    private let presentation: AIScendPremiumPaywallPresentation

    @StateObject private var premiumAccessManager = PremiumAccessManager.shared
    @State private var completedPlan: AIscendUpgradePlan?

    @MainActor
    init(
        premiumURL: URL?,
        onDismiss: @escaping () -> Void,
        trialEligible: Bool = false,
        onSubscribe: ((AIscendUpgradePlan) -> Void)? = nil
    ) {
        self.premiumURL = premiumURL
        self.onDismiss = onDismiss
        self.trialEligible = trialEligible
        self.onSubscribe = onSubscribe
        self.presentation = PaywallRouter.shared.makePresentation(
            feature: .glowUpProgress,
            placement: .profileUpgrade,
            source: "profile_upgrade"
        )
    }

    var body: some View {
        AIScendPremiumPaywallView(
            presentation: presentation,
            onDismiss: onDismiss,
            onPurchase: { productID in
                let purchased = await premiumAccessManager.purchase(productID: productID)
                if purchased,
                   let planID = AIscendUpgradePlanID.allCases.first(where: { $0.productID == productID }) {
                    completedPlan = AIscendUpgradePlan(id: planID)
                }
                return purchased
            },
            onRestore: {
                await premiumAccessManager.restorePurchases()
            },
            onActivation: { action, source in
                if source == .purchase, let completedPlan {
                    onSubscribe?(completedPlan)
                    self.completedPlan = nil
                }
                onDismiss()
                if action == .openToday {
                    PremiumPurchaseSuccessRouting.openToday()
                }
            }
        )
        .onAppear {
            _ = premiumURL
            _ = trialEligible
        }
    }
}

#Preview {
    AIscendUpgradeView(premiumURL: nil, onDismiss: {})
}

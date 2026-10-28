//
//  PaywallView.swift
//  AIscend
//

import SwiftUI

/// Compatibility route for older feature gates. Every caller now renders the
/// same contextual StoreKit-backed Premium surface.
struct PaywallView: View {
    let presentation: AIScendPremiumPaywallPresentation
    let onDismiss: () -> Void

    @StateObject private var premiumAccessManager = PremiumAccessManager.shared

    @MainActor
    init(
        presentation: AIScendPremiumPaywallPresentation,
        onDismiss: @escaping () -> Void
    ) {
        self.presentation = presentation
        self.onDismiss = onDismiss
    }

    @MainActor
    init(
        placement: PaywallPlacement,
        onDismiss: @escaping () -> Void
    ) {
        self.init(
            presentation: PaywallRouter.shared.makePresentation(
                feature: placement.defaultFeature,
                placement: placement,
                source: placement.trigger
            ),
            onDismiss: onDismiss
        )
    }

    var body: some View {
        AIScendPremiumPaywallView(
            presentation: presentation,
            onDismiss: {
                PaywallRouter.shared.dismiss()
                onDismiss()
            },
            onPurchase: { productID in
                await premiumAccessManager.purchase(productID: productID)
            },
            onRestore: {
                await premiumAccessManager.restorePurchases()
            },
            onActivation: { action, _ in
                switch action {
                case .continueToUnlockedFeature:
                    PaywallRouter.shared.completePendingAction()
                case .openToday:
                    PremiumPurchaseSuccessRouting.openToday()
                }
                PaywallRouter.shared.dismiss()
                onDismiss()
            }
        )
    }
}

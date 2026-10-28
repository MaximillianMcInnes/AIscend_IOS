//
//  PaywallRouter.swift
//  AIscend
//

import Foundation

@MainActor
final class PaywallRouter: ObservableObject {
    struct ActivePaywall: Identifiable, Equatable {
        let presentation: AIScendPremiumPaywallPresentation

        var id: UUID { presentation.id }
        var placement: PaywallPlacement { presentation.placement }
    }

    static let shared = PaywallRouter()

    @Published var activePaywall: ActivePaywall?
    private var pendingAction: (() -> Void)?

    private init() {}

    func requirePremium(
        placement: PaywallPlacement,
        action: @escaping () -> Void
    ) {
        Task { @MainActor in
            if PremiumAccessManager.shared.isPremium {
                AnalyticsManager.log(.premiumFeatureUnlocked, parameters: AnalyticsManager.commonPaywallParameters(placement: placement))
                action()
            } else {
                self.pendingAction = action
                present(feature: placement.defaultFeature, placement: placement, source: placement.trigger)
            }
        }
    }

    func present(placement: PaywallPlacement) {
        present(feature: placement.defaultFeature, placement: placement, source: placement.trigger)
    }

    func present(
        feature: AIScendPremiumFeature,
        placement: PaywallPlacement? = nil,
        source: String,
        contextKey: String? = nil,
        surface: PremiumConversionSurface? = nil,
        valueContext: PremiumValueContext? = nil
    ) {
        guard !PremiumAccessManager.shared.isPremium else {
            return
        }

        activePaywall = ActivePaywall(
            presentation: makePresentation(
                feature: feature,
                placement: placement,
                source: source,
                contextKey: contextKey,
                surface: surface,
                valueContext: valueContext
            )
        )
    }

    func makePresentation(
        feature: AIScendPremiumFeature,
        placement: PaywallPlacement? = nil,
        source: String,
        contextKey: String? = nil,
        surface: PremiumConversionSurface? = nil,
        valueContext: PremiumValueContext? = nil
    ) -> AIScendPremiumPaywallPresentation {
        let resolvedPlacement = placement ?? feature.canonicalPaywallPlacement
        let resolvedValueContext = valueContext ?? PremiumValueContextFactory.contextual(feature: feature)
        let resolvedSurface = surface ?? (resolvedValueContext == nil ? .direct : .contextual)
        let presentation = AIScendPremiumPaywallPresentation(
            feature: feature,
            placement: resolvedPlacement,
            source: source,
            contextKey: contextKey,
            surface: resolvedSurface,
            valueContext: resolvedValueContext
        )
        AnalyticsManager.notePremiumFeatureAttempted()
        AnalyticsManager.logPremiumFeatureAttempted(placement: resolvedPlacement, source: presentation.source)
        AnalyticsManager.logPaywallEvent(
            .paywallEligible,
            placement: resolvedPlacement,
            extra: [
                AnalyticsPropertyKey.feature.rawValue: feature.rawValue,
                AnalyticsPropertyKey.source.rawValue: presentation.source
            ]
        )
        return presentation
    }

    func completePendingAction() {
        let action = pendingAction
        pendingAction = nil
        action?()
    }

    func dismiss() {
        activePaywall = nil
        pendingAction = nil
    }
}

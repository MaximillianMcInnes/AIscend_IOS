//
//  PremiumPlanUpgrade.swift
//  AIscend
//

import StoreKit
import SwiftUI

/// Weekly/monthly → yearly savings pitch, priced from the live StoreKit catalog.
struct PremiumPlanUpgradeOffer: Equatable {
    let currentPlan: StoreProductID
    /// Same price tier as the current plan: the price-test monthly upgrades to the price-test yearly.
    let yearlyProductID: StoreProductID
    let currentPrice: String
    let yearlyPrice: String
    let yearlyPerWeek: String
    let annualSavings: String
    let savingsPercent: Int

    var currentPlanTitle: String {
        currentPlan.plan == .weekly ? "weekly" : "monthly"
    }

    var currentPriceLabel: String {
        currentPlan.plan == .weekly ? "\(currentPrice)/week" : "\(currentPrice)/month"
    }

    /// Nil unless the user is on Apple weekly or monthly and yearly genuinely saves money.
    @MainActor
    static func make(currentProductID: String?, products: [Product]) -> PremiumPlanUpgradeOffer? {
        guard !PremiumAccessManager.shared.isWebSubscriber,
              !PremiumPlanUpgradeStore.shared.hasUpgraded,
              let currentProductID,
              let currentPlan = StoreProductID(rawValue: currentProductID),
              currentPlan.plan == .weekly || currentPlan.plan == .monthly,
              let current = products.first(where: { $0.id == currentProductID })
        else { return nil }
        let yearlyProductID: StoreProductID = currentPlan == .monthly199 ? .yearly1499 : .yearly
        guard let yearly = products.first(where: { $0.id == yearlyProductID.rawValue }) else { return nil }

        let periodsPerYear: Decimal = currentPlan.plan == .weekly ? 52 : 12
        let currentAnnual = current.price * periodsPerYear
        guard currentAnnual > yearly.price, currentAnnual > 0 else { return nil }

        let saved = currentAnnual - yearly.price
        let percent = NSDecimalNumber(decimal: saved / currentAnnual * 100).intValue
        guard percent >= 10 else { return nil }

        let style = yearly.priceFormatStyle
        return PremiumPlanUpgradeOffer(
            currentPlan: currentPlan,
            yearlyProductID: yearlyProductID,
            currentPrice: current.displayPrice,
            yearlyPrice: yearly.displayPrice,
            yearlyPerWeek: (yearly.price / 52).formatted(style),
            annualSavings: saved.formatted(style),
            savingsPercent: percent
        )
    }
}

/// When the Home upgrade card may appear: after a couple of days on Premium, snoozed after each "Not now".
@MainActor
final class PremiumPlanUpgradeStore: ObservableObject {
    static let shared = PremiumPlanUpgradeStore()

    @Published private(set) var snoozedUntil: Date?
    @Published private(set) var dismissCount: Int

    private let defaults: UserDefaults
    private static let firstPremiumKey = "aiscend.planUpgrade.firstPremiumAt.v1"
    private static let snoozedKey = "aiscend.planUpgrade.snoozedUntil.v1"
    private static let dismissCountKey = "aiscend.planUpgrade.dismissCount.v1"
    private static let upgradedKey = "aiscend.planUpgrade.upgraded.v1"

    static let minimumPremiumAge: TimeInterval = 2 * 24 * 60 * 60
    static let snoozeInterval: TimeInterval = 5 * 24 * 60 * 60
    static let maxDismissals = 3

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        snoozedUntil = defaults.object(forKey: Self.snoozedKey) as? Date
        dismissCount = defaults.integer(forKey: Self.dismissCountKey)
    }

    /// Records the first time this device saw an active subscription.
    func notePremiumActive(now: Date = .now) {
        guard defaults.object(forKey: Self.firstPremiumKey) == nil else { return }
        defaults.set(now, forKey: Self.firstPremiumKey)
    }

    var hasUpgraded: Bool { defaults.bool(forKey: Self.upgradedKey) }

    func isEligible(now: Date = .now) -> Bool {
        guard let firstPremiumAt = defaults.object(forKey: Self.firstPremiumKey) as? Date,
              now.timeIntervalSince(firstPremiumAt) >= Self.minimumPremiumAge,
              dismissCount < Self.maxDismissals,
              !defaults.bool(forKey: Self.upgradedKey)
        else { return false }
        if let snoozedUntil, now < snoozedUntil { return false }
        return true
    }

    /// The server's product ID can lag behind an upgrade, so never pitch yearly again once bought.
    func markUpgraded() {
        defaults.set(true, forKey: Self.upgradedKey)
        objectWillChange.send()
    }

    func snooze(now: Date = .now) {
        let until = now.addingTimeInterval(Self.snoozeInterval)
        dismissCount += 1
        snoozedUntil = until
        defaults.set(until, forKey: Self.snoozedKey)
        defaults.set(dismissCount, forKey: Self.dismissCountKey)
    }
}

/// Runs the yearly purchase as an in-group upgrade; Apple prorates the remaining period.
enum PremiumPlanUpgradePurchase {
    @MainActor
    static func upgradeToYearly(placement: String, offer: PremiumPlanUpgradeOffer) async -> Bool {
        let params: [String: Any] = [
            "placement": placement,
            "from_plan": offer.currentPlan.plan.analyticsValue,
            "savings_percent": "\(offer.savingsPercent)"
        ]
        AIScendPaywallAnalytics.track("plan_upgrade_tapped", params: params)
        let success = await PremiumAccessManager.shared.purchase(productID: offer.yearlyProductID.rawValue)
        AIScendPaywallAnalytics.track(success ? "plan_upgrade_completed" : "plan_upgrade_not_completed", params: params)
        if success {
            AIscendHaptics.success()
            PremiumPlanUpgradeStore.shared.markUpgraded()
        } else if PremiumAccessManager.shared.lastPurchaseOutcome != .cancelled {
            AIscendHaptics.error()
        }
        return success
    }
}

/// Home card for weekly/monthly subscribers: switch to yearly and keep the difference.
struct PremiumPlanUpgradeCard: View {
    @ObservedObject private var premium = PremiumAccessManager.shared
    @ObservedObject private var store = PremiumPlanUpgradeStore.shared
    @State private var isPurchasing = false
    @State private var didUpgrade = false
    @State private var trackedOffer = false

    private var offer: PremiumPlanUpgradeOffer? {
        PremiumPlanUpgradeOffer.make(currentProductID: premium.premiumProductID, products: premium.products)
    }

    var body: some View {
        Group {
            if didUpgrade {
                upgradedConfirmation
            } else if premium.isPremium, store.isEligible(), let offer {
                card(offer)
                    .onAppear {
                        guard !trackedOffer else { return }
                        trackedOffer = true
                        AIScendPaywallAnalytics.track(
                            "plan_upgrade_card_viewed",
                            params: ["from_plan": offer.currentPlan.plan.analyticsValue, "savings_percent": "\(offer.savingsPercent)"]
                        )
                    }
            }
        }
        .onAppear {
            if premium.isPremium { store.notePremiumActive() }
        }
        .onChange(of: premium.isPremium) { _, isPremium in
            if isPremium { store.notePremiumActive() }
        }
    }

    private func card(_ offer: PremiumPlanUpgradeOffer) -> some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(alignment: .top) {
                Text("SAVE \(offer.savingsPercent)%")
                    .font(.caption.weight(.black))
                    .tracking(1.2)
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(AIscendTheme.Colors.accentGlow.opacity(0.32), in: Capsule())

                Spacer(minLength: 0)

                Button {
                    AIscendHaptics.lightTap()
                    AIScendPaywallAnalytics.track("plan_upgrade_card_dismissed", params: ["dismiss_count": "\(store.dismissCount + 1)"])
                    withAnimation(.easeOut(duration: 0.25)) { store.snooze() }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .padding(.top, -12)
                .padding(.trailing, -12)
                .accessibilityLabel("Not now")
                .accessibilityIdentifier("plan-upgrade-dismiss")
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Lock in yearly for \(offer.yearlyPerWeek)/week")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Text("You're paying \(offer.currentPriceLabel). Glow-ups take months, so switching to yearly (\(offer.yearlyPrice)) keeps \(offer.annualSavings) a year in your pocket.")
                    .font(.subheadline)
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Button {
                guard !isPurchasing else { return }
                isPurchasing = true
                Task {
                    let success = await PremiumPlanUpgradePurchase.upgradeToYearly(placement: "home_upgrade_card", offer: offer)
                    isPurchasing = false
                    if success {
                        withAnimation(.easeOut(duration: 0.25)) { didUpgrade = true }
                    }
                }
            } label: {
                AIscendButtonLabel(
                    title: isPurchasing ? "Switching…" : "Switch to yearly",
                    leadingSymbol: "crown.fill"
                )
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
            .disabled(isPurchasing)
            .accessibilityIdentifier("plan-upgrade-cta")

            Text("Apple credits the unused part of your \(offer.currentPlanTitle) plan.")
                .font(.caption)
                .foregroundStyle(AIscendTheme.Colors.textSecondary)

            if let message = premium.lastErrorMessage, !isPurchasing,
               premium.lastPurchaseOutcome != .cancelled, premium.lastPurchaseOutcome != .none {
                Text(message)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AIscendTheme.Colors.error)
            }
        }
        .padding(AIscendTheme.Spacing.large)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(
                colors: [AIscendTheme.Colors.accentGlow.opacity(0.18), Color.white.opacity(0.04)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 24, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(AIscendTheme.Colors.accentGlow.opacity(0.36), lineWidth: 1)
        )
        .accessibilityIdentifier("plan-upgrade-card")
    }

    private var upgradedConfirmation: some View {
        HStack(spacing: AIscendTheme.Spacing.medium) {
            CendiView(mood: .celebrating, size: 52, showsHalo: false, wavesOnAppear: true)
            VStack(alignment: .leading, spacing: 2) {
                Text("You're on yearly")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                Text("A full year to ascend. Nice move.")
                    .font(.subheadline)
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
            }
            Spacer(minLength: 0)
        }
        .padding(AIscendTheme.Spacing.large)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// Compact yearly switch used in the cancellation flow for price-sensitive leavers.
struct PremiumPlanSaveOfferCard: View {
    let offer: PremiumPlanUpgradeOffer
    let onUpgraded: () -> Void

    @ObservedObject private var premium = PremiumAccessManager.shared
    @State private var isPurchasing = false

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            Text("Keep Premium for less")
                .font(.headline.weight(.bold))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
            Text("Switch from \(offer.currentPriceLabel) to yearly at \(offer.yearlyPerWeek)/week. That's \(offer.savingsPercent)% less, about \(offer.annualSavings) a year.")
                .font(.subheadline)
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            Button {
                guard !isPurchasing else { return }
                isPurchasing = true
                Task {
                    let success = await PremiumPlanUpgradePurchase.upgradeToYearly(placement: "cancel_save_offer", offer: offer)
                    isPurchasing = false
                    if success { onUpgraded() }
                }
            } label: {
                AIscendButtonLabel(
                    title: isPurchasing ? "Switching…" : "Switch to yearly · save \(offer.savingsPercent)%",
                    leadingSymbol: "crown.fill"
                )
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
            .disabled(isPurchasing)
            .accessibilityIdentifier("cancel-save-offer-upgrade")
        }
        .padding(AIscendTheme.Spacing.large)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AIscendTheme.Colors.accentGlow.opacity(0.14), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(AIscendTheme.Colors.accentGlow.opacity(0.34), lineWidth: 1)
        )
    }
}

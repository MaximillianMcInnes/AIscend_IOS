//
//  PaywallView.swift
//  AIscend
//

import StoreKit
import SwiftUI

struct PaywallView: View {
    private let placement: PaywallPlacement
    private let legacyPresentation: PaywallPresentation?
    private let onPrimary: (() -> Void)?
    private let onSecondary: (() -> Void)?
    private let onDismiss: () -> Void

    @StateObject private var purchaseManager = PurchaseManager.shared
    @StateObject private var remoteConfig = RemoteConfigManager.shared
    @State private var selectedProductID: StoreProductID = .yearly
    @State private var hasTrackedViewed = false

    init(
        presentation: PaywallPresentation,
        onPrimary: @escaping () -> Void,
        onSecondary: @escaping () -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.placement = .lockedScanSection
        self.legacyPresentation = presentation
        self.onPrimary = onPrimary
        self.onSecondary = onSecondary
        self.onDismiss = onDismiss
    }

    init(
        placement: PaywallPlacement,
        onDismiss: @escaping () -> Void
    ) {
        self.placement = placement
        self.legacyPresentation = nil
        self.onPrimary = nil
        self.onSecondary = nil
        self.onDismiss = onDismiss
    }

    private var canClose: Bool {
        (legacyPresentation?.isDismissable ?? true) && PaywallExperimentManager.allowsClose(for: placement)
    }

    private var selectedProduct: Product? {
        purchaseManager.product(for: selectedProductID)
    }

    var body: some View {
        ZStack {
            AIscendBackdrop()
            DashboardAmbientLayer()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    topBar
                    hero
                    plans
                    features
                    restoreAndLegal
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, AIscendTheme.Spacing.large)
                .padding(.bottom, 166)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            bottomCTA
        }
        .interactiveDismissDisabled(!canClose)
        .preferredColorScheme(.dark)
        .task {
            purchaseManager.configure(placement: placement)
            purchaseManager.listenForTransactionUpdates()
            await purchaseManager.loadProducts()
            trackViewedIfNeeded()
        }
    }

    private var topBar: some View {
        HStack {
            AIscendBadge(title: "AIscend Premium", symbol: "crown.fill", style: .accent)

            Spacer()

            if canClose {
                Button(action: handleDismiss) {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .frame(width: 40, height: 40)
                        .background(.ultraThinMaterial, in: Circle())
                        .overlay(Circle().stroke(Color.white.opacity(0.16), lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close paywall")
            }
        }
    }

    private var hero: some View {
        DashboardGlassCard(tone: .premium) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                AIscendIconOrb(symbol: "sparkles.rectangle.stack.fill", accent: .sky, size: 76)

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                    Text(placement.title)
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)

                    Text("See the full scan, custom routine, AI coach, progress loop, XP, streaks, referrals, and Premium challenge eligibility.")
                        .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                HStack(spacing: AIscendTheme.Spacing.small) {
                    PaywallMetricChip(title: "Annual hero", detail: remoteConfig.paywallVariant)
                    PaywallMetricChip(title: "\(remoteConfig.trialLengthDays)d trial", detail: "If eligible")
                    PaywallMetricChip(title: "Apple billing", detail: "Cancel anytime")
                }
            }
        }
    }

    private var plans: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            planButton(
                id: .yearly,
                title: "AIscend Premium Yearly",
                subtitle: annualSubtitle,
                badge: "Best value",
                product: purchaseManager.yearlyProduct,
                emphasized: true
            )

            planButton(
                id: .monthly,
                title: "AIscend Premium Monthly",
                subtitle: "Monthly fallback with all Premium features.",
                badge: nil,
                product: purchaseManager.monthlyProduct,
                emphasized: false
            )

            if remoteConfig.showOneTimeReport, placement.allowsSingleReportFallback {
                planButton(
                    id: .singleReport,
                    title: "One-time AI report",
                    subtitle: "Unlock one deep report without starting Premium.",
                    badge: "Fallback",
                    product: purchaseManager.singleReportProduct,
                    emphasized: false
                )
            }
        }
    }

    private var annualSubtitle: String {
        guard remoteConfig.annualPriceCopy == "monthly_equivalent",
              let product = purchaseManager.yearlyProduct
        else {
            return "Best annual value for the full AIscend loop."
        }

        return "\(monthlyEquivalentPrice(for: product))/mo equivalent, billed yearly."
    }

    private var features: some View {
        DashboardGlassCard {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.mediumLarge) {
                Text("Premium unlocks")
                    .aiscendTextStyle(.sectionTitle)

                let features = [
                    "Full AI facial analysis",
                    "Custom glow-up routine",
                    "Progress comparisons",
                    "AI coach",
                    "Unlimited premium insights",
                    "XP, streaks and challenge eligibility"
                ]

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                    ForEach(features, id: \.self) { item in
                        HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(AIscendTheme.Colors.success)
                                .padding(.top, 2)

                            Text(item)
                                .aiscendTextStyle(.body, color: AIscendTheme.Colors.textPrimary)
                        }
                    }
                }
            }
        }
    }

    private var restoreAndLegal: some View {
        VStack(spacing: AIscendTheme.Spacing.small) {
            Button {
                Task {
                    if await purchaseManager.restorePurchases() {
                        RetentionAnalyticsManager.shared.recordPurchaseCompleted()
                        onDismiss()
                    }
                }
            } label: {
                Text("Restore purchases")
                    .aiscendTextStyle(.buttonLabel, color: AIscendTheme.Colors.textPrimary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
            }
            .buttonStyle(.plain)
            .background(Capsule(style: .continuous).fill(Color.white.opacity(0.07)))
            .overlay(Capsule(style: .continuous).stroke(Color.white.opacity(0.12), lineWidth: 1))

            if case .failed(let message) = purchaseManager.purchaseState {
                Text(message)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.error)
                    .multilineTextAlignment(.center)
            }

            Text("Billed through Apple. No face images or facial measurements are sent to analytics.")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                .multilineTextAlignment(.center)
        }
    }

    private var bottomCTA: some View {
        VStack(spacing: AIscendTheme.Spacing.small) {
            Button {
                Task {
                    await buySelectedPlan()
                }
            } label: {
                AIscendButtonLabel(
                    title: ctaTitle,
                    leadingSymbol: selectedProductID == .singleReport ? "doc.text.magnifyingglass" : "crown.fill"
                )
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
            .disabled(isBusy)

            Text(selectedProduct?.displayPrice ?? "Loading Apple pricing")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
        }
        .padding(.horizontal, AIscendTheme.Spacing.screenInset)
        .padding(.top, AIscendTheme.Spacing.small)
        .padding(.bottom, AIscendTheme.Spacing.small)
        .background(
            LinearGradient(
                colors: [
                    AIscendTheme.Colors.appBackground.opacity(0),
                    AIscendTheme.Colors.appBackground.opacity(0.86),
                    AIscendTheme.Colors.appBackground
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        )
    }

    private var ctaTitle: String {
        switch selectedProductID {
        case .yearly:
            "Start Premium Yearly"
        case .monthly:
            "Continue Monthly"
        case .singleReport:
            "Buy One AI Report"
        }
    }

    private var isBusy: Bool {
        if case .purchasing = purchaseManager.purchaseState {
            return true
        }
        return purchaseManager.isLoadingProducts
    }

    private func planButton(
        id: StoreProductID,
        title: String,
        subtitle: String,
        badge: String?,
        product: Product?,
        emphasized: Bool
    ) -> some View {
        Button {
            selectedProductID = id
            AnalyticsManager.logPaywallEvent(
                .planSelected,
                placement: placement,
                product: id,
                priceLocal: product?.displayPrice,
                currency: product.map(currencyCode)
            )
        } label: {
            HStack(alignment: .center, spacing: AIscendTheme.Spacing.medium) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                    HStack(spacing: AIscendTheme.Spacing.xSmall) {
                        Text(title)
                            .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)
                            .lineLimit(2)

                        if let badge {
                            Text(badge)
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .foregroundStyle(emphasized ? Color.black : AIscendTheme.Colors.textPrimary)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(Capsule(style: .continuous).fill(emphasized ? AIscendTheme.Colors.success : Color.white.opacity(0.10)))
                        }
                    }

                    Text(subtitle)
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)

                VStack(alignment: .trailing, spacing: 4) {
                    Text(product?.displayPrice ?? "--")
                        .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)

                    Image(systemName: selectedProductID == id ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(selectedProductID == id ? AIscendTheme.Colors.success : AIscendTheme.Colors.textMuted)
                }
            }
            .padding(AIscendTheme.Spacing.mediumLarge)
            .background(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                emphasized ? AIscendTheme.Colors.accentDeep.opacity(0.52) : AIscendTheme.Colors.surfaceHighlight.opacity(0.68),
                                AIscendTheme.Colors.surfaceMuted.opacity(0.94)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(selectedProductID == id ? AIscendTheme.Colors.success.opacity(0.46) : AIscendTheme.Colors.borderSubtle, lineWidth: 1)
            )
        }
        .buttonStyle(PressableScaleButtonStyle())
    }

    private func buySelectedPlan() async {
        guard let product = selectedProduct else {
            await purchaseManager.loadProducts()
            return
        }

        let didPurchase = await purchaseManager.purchase(product: product)
        if didPurchase {
            RetentionAnalyticsManager.shared.recordPurchaseCompleted()
            onPrimary?()
            onDismiss()
        }
    }

    private func handleDismiss() {
        AnalyticsManager.logPaywallEvent(.paywallDismissed, placement: placement)
        onSecondary?()
        onDismiss()
    }

    private func trackViewedIfNeeded() {
        guard !hasTrackedViewed else {
            return
        }

        hasTrackedViewed = true
        AnalyticsManager.notePaywallViewed()
        AnalyticsManager.logPaywallEvent(.paywallViewed, placement: placement, product: selectedProductID)
        RetentionAnalyticsManager.shared.recordPaywallViewed()
    }

    private func monthlyEquivalentPrice(for product: Product) -> String {
        let amount = NSDecimalNumber(decimal: product.price)
            .dividing(by: NSDecimalNumber(value: 12))
            .decimalValue
        return amount.formatted(.currency(code: currencyCode(for: product)))
    }

    private func currencyCode(for product: Product) -> String {
        product.priceFormatStyle.currencyCode
    }
}

private struct PaywallMetricChip: View {
    let title: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
            Text(title)
                .aiscendTextStyle(.cardTitle)
                .lineLimit(1)
                .minimumScaleFactor(0.72)

            Text(detail)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.72)
        }
        .padding(.horizontal, AIscendTheme.Spacing.medium)
        .padding(.vertical, AIscendTheme.Spacing.small)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.78))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }
}

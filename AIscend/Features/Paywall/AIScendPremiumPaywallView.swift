//
//  AIScendPremiumPaywallView.swift
//  AIscend
//

import SwiftUI

enum AIScendPremiumPaywallVariant: String, CaseIterable, Identifiable, Sendable {
    case transformation
    case diagnostics
    case progress
    case chat

    var id: String { rawValue }

    var eyebrow: String {
        switch self {
        case .transformation:
            "Scan intelligence ready"
        case .diagnostics:
            "Premium diagnostics"
        case .progress:
            "Strategy layer"
        case .chat:
            "AI coaching"
        }
    }

    var headline: String {
        switch self {
        case .transformation:
            "Your scan detected untapped potential."
        case .diagnostics:
            "Unlock the full facial intelligence layer."
        case .progress:
            "Turn your face scan into a strategy."
        case .chat:
            "Unlock unlimited AI coaching"
        }
    }

    var subheadline: String {
        switch self {
        case .transformation:
            "The preview is only the first signal. Premium opens the deeper breakdown, the highest-leverage changes, and the routine built around your face."
        case .diagnostics:
            "Reveal the structural read behind each locked section: proportions, feature-specific coaching, hidden strengths, and premium-only blind spots."
        case .progress:
            "Move from a one-time scan to a guided improvement loop with routines, progress history, streaks, and sharper next actions."
        case .chat:
            "Free users get one chat. Upgrade to keep building your routine, scans, and progress history."
        }
    }

    var symbol: String {
        switch self {
        case .transformation:
            "sparkles.rectangle.stack.fill"
        case .diagnostics:
            "waveform.path.ecg.rectangle.fill"
        case .progress:
            "chart.line.uptrend.xyaxis"
        case .chat:
            "message.badge.waveform.fill"
        }
    }

    var proofPoints: [String] {
        switch self {
        case .transformation:
            [
                "Full scan breakdown and premium scoring layers",
                "Personal blind spots translated into clear next actions",
                "Routine recommendations matched to your highest upside"
            ]
        case .diagnostics:
            [
                "Jaw, harmony, side-profile, eyes, and feature-level detail",
                "Analytical explanations behind each locked result",
                "Premium interpretation without generic appearance advice"
            ]
        case .progress:
            [
                "Premium routines generated from your scan profile",
                "Progress history, streaks, and consistency feedback",
                "Strategy updates as your daily actions compound"
            ]
        case .chat:
            [
                "Unlimited AI chats",
                "Full scan breakdowns",
                "Premium facial analysis pages",
                "Previous scan insights"
            ]
        }
    }
}

enum AIScendPremiumPaywallOffer: String, CaseIterable, Identifiable, Sendable {
    case threeDayTrial
    case startNow

    var id: String { rawValue }

    var badge: String {
        switch self {
        case .threeDayTrial:
            "Premium access"
        case .startNow:
            "Premium access"
        }
    }

    var primaryCTA: String {
        switch self {
        case .threeDayTrial:
            "Unlock Premium"
        case .startNow:
            "Unlock Premium"
        }
    }

    var billingLine: String {
        switch self {
        case .threeDayTrial:
            "Billed through Apple. Cancel anytime in Settings."
        case .startNow:
            "Premium unlocks immediately with your selected plan."
        }
    }
}

enum AIScendPremiumPaywallBaseplate: String, CaseIterable, Identifiable, Sendable {
    case signal
    case focus

    var id: String { rawValue }

    static func random() -> AIScendPremiumPaywallBaseplate {
        allCases.randomElement() ?? .signal
    }
}

struct AIScendPremiumPaywallPresentation: Identifiable, Hashable, Sendable {
    let id = UUID()
    let variant: AIScendPremiumPaywallVariant
    let offer: AIScendPremiumPaywallOffer
    let baseplate: AIScendPremiumPaywallBaseplate
    let isDismissable: Bool

    init(
        variant: AIScendPremiumPaywallVariant,
        offer: AIScendPremiumPaywallOffer = .startNow,
        baseplate: AIScendPremiumPaywallBaseplate = .random(),
        isDismissable: Bool = true
    ) {
        self.variant = variant
        self.offer = offer
        self.baseplate = baseplate
        self.isDismissable = isDismissable
    }
}

struct AIScendPremiumPaywallView: View {
    let variant: AIScendPremiumPaywallVariant
    let offer: AIScendPremiumPaywallOffer
    let isDismissable: Bool
    let onDismiss: () -> Void
    let onPurchase: (String) async -> Bool
    let onRestore: () async -> Bool

    @State private var baseplate: AIScendPremiumPaywallBaseplate
    @State private var selectedPlan: AIScendPremiumPlan = .yearly
    @State private var hasTrackedShown = false
    @State private var hasTrackedDismissed = false
    @State private var hasStartedPurchase = false
    @State private var isRestoringPurchases = false
    @State private var purchaseErrorMessage: String?

    init(
        variant: AIScendPremiumPaywallVariant,
        offer: AIScendPremiumPaywallOffer,
        baseplate: AIScendPremiumPaywallBaseplate? = nil,
        isDismissable: Bool = true,
        onDismiss: @escaping () -> Void,
        onPurchase: @escaping (String) async -> Bool,
        onRestore: @escaping () async -> Bool
    ) {
        self.variant = variant
        self.offer = offer
        self.isDismissable = isDismissable
        self.onDismiss = onDismiss
        self.onPurchase = onPurchase
        self.onRestore = onRestore
        _baseplate = State(initialValue: baseplate ?? .random())
    }

    var body: some View {
        ZStack {
            AIScendPremiumAmbientBackground()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 22) {
                    topBar
                    baseplateContent
                    if let purchaseErrorMessage {
                        purchaseErrorView(purchaseErrorMessage)
                    }
                    restoreButton
                    legalLinks
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, 18)
                .padding(.bottom, 172)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            bottomCTA
        }
        .interactiveDismissDisabled(!isDismissable)
        .preferredColorScheme(.dark)
        .onAppear {
            guard !hasTrackedShown else { return }
            hasTrackedShown = true
            AIscendHaptics.softImpact()
            track("paywall_shown", [
                "variant": variant.rawValue,
                "baseplate": baseplate.rawValue,
                "offer": offer.rawValue,
                "default_plan": selectedPlan.rawValue,
                "is_hard_paywall": !isDismissable
            ])
        }
    }

    private var topBar: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            AIscendBadge(
                title: offer.badge,
                symbol: "crown.fill",
                style: .accent
            )

            Spacer()

            if isDismissable {
                Button(action: handleCloseTap) {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .frame(width: 40, height: 40)
                        .background(.ultraThinMaterial, in: Circle())
                        .overlay(
                            Circle()
                                .stroke(Color.white.opacity(0.16), lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close paywall")
            }
        }
    }

    @ViewBuilder
    private var baseplateContent: some View {
        switch baseplate {
        case .signal:
            heroSection
            intelligenceStrip
            planSelector
            accountLinkedPremiumCard
            benefitsSection
        case .focus:
            focusHeroSection
            focusLoopSection
            planSelector
            accountLinkedPremiumCard
            focusBenefitsSection
        }
    }

    private var heroSection: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack(alignment: .top, spacing: 16) {
                ZStack {
                    Circle()
                        .fill(AIscendTheme.Colors.accentPrimary.opacity(0.24))
                        .frame(width: 70, height: 70)
                        .blur(radius: 10)

                    Image(systemName: variant.symbol)
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .frame(width: 62, height: 62)
                        .background(.ultraThinMaterial, in: Circle())
                        .overlay(
                            Circle()
                                .stroke(AIscendTheme.Colors.accentGlow.opacity(0.38), lineWidth: 1)
                        )
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text(variant.eyebrow.uppercased())
                        .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.accentGlow)

                    Text(variant.headline)
                        .font(.system(size: 42, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .lineSpacing(-1)
                        .minimumScaleFactor(0.82)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Text(variant.subheadline)
                .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            AIScendScanSignalCard()
        }
        .padding(22)
        .background(heroBackground)
        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .stroke(heroBorder, lineWidth: 1)
        )
        .shadow(color: AIscendTheme.Colors.accentPrimary.opacity(0.22), radius: 34, x: 0, y: 22)
    }

    private var focusHeroSection: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: variant.symbol)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    .frame(width: 50, height: 50)
                    .background(Color.white.opacity(0.08), in: Circle())
                    .overlay(
                        Circle()
                            .stroke(Color.white.opacity(0.14), lineWidth: 1)
                    )

                VStack(alignment: .leading, spacing: 8) {
                    Text(variant.eyebrow.uppercased())
                        .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.accentMint)

                    Text(focusHeadline)
                        .font(.system(size: 38, weight: .black))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .lineSpacing(0)
                        .minimumScaleFactor(0.78)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Text(focusSubheadline)
                .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            AIScendFocusSignalPlate()
        }
        .padding(22)
        .background(focusHeroBackground)
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(focusHeroBorder, lineWidth: 1)
        )
        .shadow(color: AIscendTheme.Colors.accentMint.opacity(0.16), radius: 30, x: 0, y: 18)
    }

    private var focusLoopSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Premium loop")
                    .aiscendTextStyle(.cardTitle)

                Spacer()

                Text("Built to repeat")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentMint)
            }

            VStack(spacing: 10) {
                AIScendFocusStepRow(symbol: "face.smiling.inverse", title: "Read", detail: "Full scan intelligence")
                AIScendFocusStepRow(symbol: "scope", title: "Act", detail: "Highest-leverage routine")
                AIScendFocusStepRow(symbol: "chart.line.uptrend.xyaxis", title: "Compound", detail: "Progress and coaching loop")
            }
        }
        .padding(18)
        .background(Color.white.opacity(0.052), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color.white.opacity(0.10), lineWidth: 1)
        )
    }

    private var intelligenceStrip: some View {
        HStack(spacing: 10) {
            AIScendPaywallMetric(title: "Full", detail: "scan layer")
            AIScendPaywallMetric(title: "Unlimited", detail: "coaching")
            AIScendPaywallMetric(title: "Cancel", detail: "anytime")
        }
    }

    private var planSelector: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Choose your access")
                    .aiscendTextStyle(.cardTitle)

                Spacer()

                Text("FROM £2 / WEEK")
                    .font(.system(size: 10, weight: .black))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(AIscendTheme.Colors.accentPrimary.opacity(0.34), in: Capsule(style: .continuous))
            }

            VStack(spacing: 10) {
                ForEach(AIScendPremiumPlan.allCases) { plan in
                    AIScendPlanRow(
                        plan: plan,
                        isSelected: selectedPlan == plan,
                        onSelect: {
                            withAnimation(.easeInOut(duration: 0.18)) {
                                selectedPlan = plan
                            }
                            AIscendHaptics.selection()
                            track("paywall_plan_selected", [
                                "variant": variant.rawValue,
                                "baseplate": baseplate.rawValue,
                                "offer": offer.rawValue,
                                "plan": plan.rawValue,
                                "product_id": plan.productID
                            ])
                        }
                    )
                }
            }
        }
        .padding(18)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(Color.white.opacity(0.12), lineWidth: 1)
        )
    }

    private var benefitsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Premium opens")
                .aiscendTextStyle(.cardTitle)

            ForEach(variant.proofPoints, id: \.self) { point in
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                        .padding(.top, 2)

                    Text(point)
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(18)
        .background(Color.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(Color.white.opacity(0.10), lineWidth: 1)
        )
    }

    private var focusBenefitsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("What unlocks")
                .aiscendTextStyle(.cardTitle)

            ForEach(Array(variant.proofPoints.prefix(3)), id: \.self) { point in
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "sparkle")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(AIscendTheme.Colors.accentMint)
                        .padding(.top, 3)

                    Text(point)
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(18)
        .background(
            LinearGradient(
                colors: [
                    Color.white.opacity(0.07),
                    AIscendTheme.Colors.accentMint.opacity(0.07),
                    Color.white.opacity(0.04)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 22, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color.white.opacity(0.10), lineWidth: 1)
        )
    }

    private var accountLinkedPremiumCard: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "person.crop.circle.badge.checkmark")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.accentMint)
                .frame(width: 38, height: 38)
                .background(AIscendTheme.Colors.accentMint.opacity(0.12), in: Circle())

            Text("Premium unlocks immediately with your Apple ID. Sign in after purchase to link cloud scan history, progress tracking, routines, and AI features to your AIscend account.")
                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .background(Color.white.opacity(0.052), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color.white.opacity(0.10), lineWidth: 1)
        )
        .accessibilityIdentifier("premium-account-linked-copy")
    }

    private var restoreButton: some View {
        Button {
            guard !isRestoringPurchases, !hasStartedPurchase else { return }
            track("paywall_restore_tapped", [
                "variant": variant.rawValue,
                "baseplate": baseplate.rawValue,
                "offer": offer.rawValue
            ])
            AIscendHaptics.selection()
            purchaseErrorMessage = nil
            isRestoringPurchases = true
            Task { @MainActor in
                let didRestore = await onRestore()
                isRestoringPurchases = false
                if !didRestore {
                    purchaseErrorMessage = "We could not restore a Premium subscription for this Apple ID. Check your connection or try again."
                    AIscendHaptics.error()
                }
            }
        } label: {
            Text(isRestoringPurchases ? "Restoring Purchases..." : "Restore Purchases")
                .aiscendTextStyle(.buttonLabel, color: AIscendTheme.Colors.textSecondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
        }
        .buttonStyle(.plain)
        .disabled(isRestoringPurchases || hasStartedPurchase)
        .opacity(isRestoringPurchases || hasStartedPurchase ? 0.66 : 1)
        .accessibilityIdentifier("premium-restore-purchases-button")
    }

    private var bottomCTA: some View {
        VStack(spacing: 10) {
            Button(action: handlePrimaryCTA) {
                HStack(spacing: 8) {
                    if hasStartedPurchase {
                        SwiftUI.ProgressView()
                            .tint(AIscendTheme.Colors.textPrimary)
                    } else {
                        Image(systemName: "crown.fill")
                    }
                    Text(hasStartedPurchase ? "Opening Apple checkout..." : offer.primaryCTA)
                }
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .frame(maxWidth: .infinity)
                .frame(height: 56)
                .background(
                    LinearGradient(
                        colors: [
                            AIscendTheme.Colors.accentGlow,
                            AIscendTheme.Colors.accentSoft,
                            AIscendTheme.Colors.accentPrimary
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    in: Capsule(style: .continuous)
                )
                .overlay(
                    Capsule(style: .continuous)
                        .stroke(Color.white.opacity(0.22), lineWidth: 1)
                )
                .shadow(color: AIscendTheme.Colors.accentPrimary.opacity(0.34), radius: 22, x: 0, y: 10)
            }
            .buttonStyle(.plain)
            .disabled(hasStartedPurchase)
            .opacity(hasStartedPurchase ? 0.72 : 1)

            Text("\(selectedPlan.price)/\(selectedPlan.period). \(offer.billingLine)")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, AIscendTheme.Spacing.screenInset)
        .padding(.top, 16)
        .padding(.bottom, 12)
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
            .ignoresSafeArea()
        )
    }

    private func purchaseErrorView(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.accentAmber)
                .padding(.top, 2)

            Text(message)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(AIscendTheme.Colors.accentAmber.opacity(0.12), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(AIscendTheme.Colors.accentAmber.opacity(0.24), lineWidth: 1)
        )
        .accessibilityIdentifier("premium-purchase-error")
    }

    private var legalLinks: some View {
        HStack(spacing: 14) {
            Link("Privacy Policy", destination: URL(string: "https://aiscend.co.uk/privacy")!)
            Link("Terms of Use", destination: URL(string: "https://aiscend.co.uk/privacy/terms")!)
        }
        .font(.system(size: 12, weight: .semibold))
        .foregroundStyle(AIscendTheme.Colors.accentGlow)
        .frame(maxWidth: .infinity, alignment: .center)
        .padding(.bottom, 4)
    }

    private var heroBackground: some ShapeStyle {
        LinearGradient(
            colors: [
                Color.white.opacity(0.13),
                AIscendTheme.Colors.accentDeep.opacity(0.32),
                Color.black.opacity(0.42)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private var heroBorder: LinearGradient {
        LinearGradient(
            colors: [
                Color.white.opacity(0.22),
                AIscendTheme.Colors.accentGlow.opacity(0.35),
                Color.white.opacity(0.06)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private var focusHeroBackground: LinearGradient {
        LinearGradient(
            colors: [
                Color.white.opacity(0.11),
                AIscendTheme.Colors.accentMint.opacity(0.10),
                Color(hex: "080F1C").opacity(0.84)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private var focusHeroBorder: LinearGradient {
        LinearGradient(
            colors: [
                Color.white.opacity(0.20),
                AIscendTheme.Colors.accentMint.opacity(0.28),
                Color.white.opacity(0.06)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private var focusHeadline: String {
        switch variant {
        case .transformation:
            "Keep the glow-up loop moving."
        case .diagnostics:
            "See the full read, then act."
        case .progress:
            "Make progress feel automatic."
        case .chat:
            "Keep your coach unlocked."
        }
    }

    private var focusSubheadline: String {
        switch variant {
        case .transformation:
            "Premium turns the scan from a preview into a repeatable loop: full read, focused routine, visible progress."
        case .diagnostics:
            "Open the locked analysis, understand the why behind each score, and leave with a cleaner next move."
        case .progress:
            "Routines, history, streaks, and coaching stay connected so the app keeps pulling you back to useful action."
        case .chat:
            "Go past the free chat and keep building the routine, scan interpretation, and next decisions in one place."
        }
    }

    private func handlePrimaryCTA() {
        guard !hasStartedPurchase else { return }
        hasStartedPurchase = true
        purchaseErrorMessage = nil
        AIscendHaptics.mediumImpact()
        print("Unlock Premium tapped")

        track("paywall_cta_tapped", [
            "variant": variant.rawValue,
            "baseplate": baseplate.rawValue,
            "offer": offer.rawValue,
            "plan": selectedPlan.rawValue,
            "product_id": selectedPlan.productID,
            "source": "main"
        ])
        Task { @MainActor in
            let didPurchase = await onPurchase(selectedPlan.productID)
            hasStartedPurchase = false
            if !didPurchase {
                if let message = premiumFailureMessage(fallback: nil) {
                    purchaseErrorMessage = message
                    AIscendHaptics.error()
                }
            }
        }
    }

    private func premiumFailureMessage(fallback: String?) -> String? {
        if let rawMessage = PremiumAccessManager.shared.lastErrorMessage {
            let message = rawMessage.trimmingCharacters(in: .whitespacesAndNewlines)
            if !message.isEmpty {
                return message
            }
        }

        if let rawMessage = SubscriptionManager.shared.errorMessage {
            let message = rawMessage.trimmingCharacters(in: .whitespacesAndNewlines)
            if !message.isEmpty {
                return message
            }
        }

        return fallback
    }

    private func handleCloseTap() {
        guard isDismissable else {
            return
        }

        track("paywall_close_tapped", [
            "variant": variant.rawValue,
            "baseplate": baseplate.rawValue,
            "offer": offer.rawValue
        ])
        dismissPaywall()
    }

    private func dismissPaywall() {
        if !hasTrackedDismissed {
            hasTrackedDismissed = true
            track("paywall_dismissed", [
                "variant": variant.rawValue,
                "baseplate": baseplate.rawValue,
                "offer": offer.rawValue
            ])
        }

        onDismiss()
    }
}

private enum AIScendPremiumPlan: String, CaseIterable, Identifiable {
    case weekly
    case yearly

    var id: String { rawValue }

    var title: String {
        switch self {
        case .weekly:
            "Weekly"
        case .yearly:
            "Yearly"
        }
    }

    var price: String {
        switch self {
        case .weekly:
            "£2.00"
        case .yearly:
            "£49.99"
        }
    }

    var period: String {
        switch self {
        case .weekly:
            "week"
        case .yearly:
            "year"
        }
    }

    var productID: String {
        switch self {
        case .weekly:
            StoreProductID.weekly.rawValue
        case .yearly:
            StoreProductID.yearly.rawValue
        }
    }

    var detail: String {
        switch self {
        case .weekly:
            "Full Premium with flexible weekly billing"
        case .yearly:
            "Best value for long-term progress"
        }
    }

    var badge: String? {
        switch self {
        case .weekly:
            nil
        case .yearly:
            "Best value"
        }
    }
}

private struct AIScendPlanRow: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let plan: AIScendPremiumPlan
    let isSelected: Bool
    let onSelect: () -> Void

    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: 14) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 21, weight: .semibold))
                    .foregroundStyle(isSelected ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.textMuted)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(plan.title)
                            .aiscendTextStyle(.cardTitle)

                        if let badge = plan.badge {
                            Text(badge.uppercased())
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(AIscendTheme.Colors.accentPrimary.opacity(0.38), in: Capsule())
                        }
                    }

                    Text(plan.detail)
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                }

                Spacer(minLength: 10)

                VStack(alignment: .trailing, spacing: 3) {
                    Text(plan.price)
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)

                    Text("/\(plan.period)")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                }
            }
            .padding(16)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(isSelected ? AIscendTheme.Colors.accentPrimary.opacity(0.22) : Color.white.opacity(0.055))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(isSelected ? AIscendTheme.Colors.accentGlow.opacity(0.52) : Color.white.opacity(0.10), lineWidth: 1)
            )
            .shadow(color: isSelected ? AIscendTheme.Colors.accentGlow.opacity(0.18) : .clear, radius: 18, x: 0, y: 0)
            .scaleEffect(isSelected && !reduceMotion ? 1.02 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: isSelected)
        }
        .buttonStyle(PressableScaleButtonStyle(pressedScale: 0.985, pressedOpacity: 0.98))
    }
}

private struct AIScendPaywallMetric: View {
    let title: String
    let detail: String

    var body: some View {
        VStack(spacing: 5) {
            Text(title)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.72)

            Text(detail)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                .lineLimit(1)
                .minimumScaleFactor(0.72)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.white.opacity(0.10), lineWidth: 1)
        )
    }
}

private struct AIScendScanSignalCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("AI confidence map")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)

                Spacer()

                Text("Prepared")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentGlow)
            }

            HStack(alignment: .bottom, spacing: 5) {
                ForEach(0..<24, id: \.self) { index in
                    RoundedRectangle(cornerRadius: 999, style: .continuous)
                        .fill(signalGradient(index: index))
                        .frame(height: CGFloat([18, 28, 22, 36, 48, 40, 58, 46][index % 8]))
                }
            }
            .frame(height: 64, alignment: .bottom)
        }
        .padding(16)
        .background(Color.black.opacity(0.22), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color.white.opacity(0.10), lineWidth: 1)
        )
    }

    private func signalGradient(index: Int) -> LinearGradient {
        LinearGradient(
            colors: [
                AIscendTheme.Colors.accentGlow.opacity(index.isMultiple(of: 3) ? 0.94 : 0.54),
                AIscendTheme.Colors.accentPrimary.opacity(0.28)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }
}

private struct AIScendFocusSignalPlate: View {
    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.08), lineWidth: 9)

                Circle()
                    .trim(from: 0.0, to: 0.74)
                    .stroke(
                        LinearGradient(
                            colors: [
                                AIscendTheme.Colors.accentMint,
                                AIscendTheme.Colors.accentGlow
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        style: StrokeStyle(lineWidth: 9, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))

                VStack(spacing: 1) {
                    Text("74")
                        .font(.system(size: 22, weight: .black))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .monospacedDigit()

                    Text("ready")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                }
            }
            .frame(width: 86, height: 86)

            VStack(alignment: .leading, spacing: 8) {
                Text("Your deeper read is staged.")
                    .aiscendTextStyle(.cardTitle)
                    .fixedSize(horizontal: false, vertical: true)

                Text("Pick a plan to unlock the full analysis and keep the routine loop active.")
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .background(Color.black.opacity(0.20), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color.white.opacity(0.10), lineWidth: 1)
        )
    }
}

private struct AIScendFocusStepRow: View {
    let symbol: String
    let title: String
    let detail: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.accentMint)
                .frame(width: 34, height: 34)
                .background(AIscendTheme.Colors.accentMint.opacity(0.12), in: Circle())

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)

                Text(detail)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)
            }

            Spacer(minLength: 0)
        }
        .padding(12)
        .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

private struct AIScendPremiumAmbientBackground: View {
    var body: some View {
        TimelineView(.animation) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate

            ZStack {
                LinearGradient(
                    colors: [
                        Color.black,
                        AIscendTheme.Colors.appBackground,
                        Color(hex: "160A2F"),
                        Color.black
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea()

                GeometryReader { geometry in
                    ZStack {
                        ambientRibbon(
                            size: geometry.size,
                            time: time,
                            color: AIscendTheme.Colors.accentPrimary,
                            phase: 0.0
                        )

                        ambientRibbon(
                            size: geometry.size,
                            time: time,
                            color: Color(hex: "E858FF"),
                            phase: 1.7
                        )

                        LinearGradient(
                            colors: [
                                Color.black.opacity(0.12),
                                Color.clear,
                                Color.black.opacity(0.54)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    }
                    .ignoresSafeArea()
                }
            }
        }
    }

    private func ambientRibbon(size: CGSize, time: TimeInterval, color: Color, phase: Double) -> some View {
        let x = size.width * (0.5 + 0.28 * sin(time * 0.18 + phase))
        let y = size.height * (0.26 + 0.18 * cos(time * 0.15 + phase))
        let rotation = Angle.degrees(18 + sin(time * 0.12 + phase) * 16)

        return Capsule(style: .continuous)
            .fill(
                LinearGradient(
                    colors: [
                        color.opacity(0.0),
                        color.opacity(0.28),
                        AIscendTheme.Colors.accentGlow.opacity(0.18),
                        color.opacity(0.0)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
            .frame(width: size.width * 1.45, height: 230)
            .rotationEffect(rotation)
            .position(x: x, y: y)
            .blur(radius: 48)
            .blendMode(.plusLighter)
    }
}

private func track(_ name: String, _ params: [String: Any] = [:]) {
    print("AIScend paywall event:", name, params)
    var analyticsParams = params
    let eventName: String

    switch name {
    case "paywall_cta_tapped":
        eventName = AnalyticsEventName.paywallCtaClicked.rawValue
        analyticsParams[AnalyticsPropertyKey.planID.rawValue] = params["product_id"] ?? ""
        analyticsParams[AnalyticsPropertyKey.billingPeriod.rawValue] = params["plan"] ?? ""
        analyticsParams[AnalyticsPropertyKey.sourceScreen.rawValue] = params["source"] ?? "premium_paywall"
        analyticsParams[AnalyticsPropertyKey.experimentVariant.rawValue] = params["variant"] ?? "unknown"
    case "paywall_plan_selected":
        eventName = AnalyticsEventName.pricingOptionSelected.rawValue
        analyticsParams[AnalyticsPropertyKey.planID.rawValue] = params["product_id"] ?? ""
        analyticsParams[AnalyticsPropertyKey.billingPeriod.rawValue] = params["plan"] ?? ""
        analyticsParams[AnalyticsPropertyKey.sourceScreen.rawValue] = "premium_paywall"
        analyticsParams[AnalyticsPropertyKey.experimentVariant.rawValue] = params["variant"] ?? "unknown"
    case "paywall_shown":
        eventName = AnalyticsEventName.paywallViewed.rawValue
        analyticsParams[AnalyticsPropertyKey.sourceScreen.rawValue] = "premium_paywall"
        analyticsParams[AnalyticsPropertyKey.experimentVariant.rawValue] = params["variant"] ?? "unknown"
    default:
        eventName = name
    }

    Task { @MainActor in
        AnalyticsManager.logEvent(name: eventName, properties: analyticsParams)
    }
}

#Preview("Transformation Premium") {
    AIScendPremiumPaywallView(
        variant: .transformation,
        offer: .startNow,
        onDismiss: {},
        onPurchase: { productId in
            print("Start purchase:", productId)
            return false
        },
        onRestore: {
            print("Restore purchases")
            return false
        }
    )
}

#Preview("Diagnostics") {
    AIScendPremiumPaywallView(
        variant: .diagnostics,
        offer: .startNow,
        onDismiss: {},
        onPurchase: { _ in false },
        onRestore: { false }
    )
}

private struct AIScendPremiumPaywallExampleUsage: View {
    @State private var showPaywall = false

    var body: some View {
        Button("Show AIScend Paywall") {
            showPaywall = true
        }
        .fullScreenCover(isPresented: $showPaywall) {
            AIScendPremiumPaywallView(
                variant: .transformation,
                offer: .startNow,
                onDismiss: {
                    showPaywall = false
                },
                onPurchase: { productId in
                    await SubscriptionManager.shared.purchase(productID: productId)
                    return SubscriptionManager.shared.isPremium
                },
                onRestore: {
                    await SubscriptionManager.shared.restorePurchases()
                    return SubscriptionManager.shared.isPremium
                }
            )
        }
    }
}

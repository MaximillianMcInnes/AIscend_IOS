//
//  AIScendPremiumPaywallView.swift
//  AIscend
//

import StoreKit
import SwiftUI

enum AIScendPremiumPaywallVariant: String, CaseIterable, Identifiable, Sendable {
    case transformation
    case diagnostics
    case progress
    case chat
    case skin
    case mogBattle
    case style
    case voice
    case ratings
    case routine
    case peptides

    var id: String { rawValue }

    var analyticsFeature: AIScendPremiumFeature {
        switch self {
        case .transformation: .scanTransformation
        case .diagnostics: .lockedScanDiagnostics
        case .progress: .glowUpProgress
        case .chat: .chatQuota
        case .skin: .personalisedSkinRoutine
        case .mogBattle: .mogBattleGeneration
        case .style: .styleAnalysis
        case .voice: .voiceMaxxing
        case .ratings: .advancedRatings
        case .routine: .fullRoutine
        case .peptides: .advancedPeptides
        }
    }

    var eyebrow: String {
        switch self {
        case .transformation: "Your scan, continued"
        case .diagnostics: "Full report"
        case .progress: "Progress intelligence"
        case .chat: "AI coaching"
        case .skin: "Skin routine"
        case .mogBattle: "Prepared matchup"
        case .style: "Personal style"
        case .voice: "Voice analysis"
        case .ratings: "Ratings detail"
        case .routine: "Adaptive routine"
        case .peptides: "Tracking intelligence"
        }
    }

    var headline: String {
        switch self {
        case .transformation: "Unlock your full glow-up"
        case .diagnostics: "See everything your scan found"
        case .progress: "Watch your face actually change"
        case .chat: "Unlimited coaching, built on your face"
        case .skin: "Clear skin, with a plan made for you"
        case .mogBattle: "Find out who mogs"
        case .style: "Dress for your face"
        case .voice: "Sound as good as you look"
        case .ratings: "See exactly how you rate"
        case .routine: "Your whole routine, every day"
        case .peptides: "See the trends behind your tracking"
        }
    }

    var subheadline: String {
        switch self {
        case .transformation:
            "Your free results stay yours. Premium opens the full report and turns it into a plan that closes the gap to your potential."
        case .diagnostics:
            "Your preview shows a few scores. Premium shows every feature, every ratio, and what to work on first."
        case .progress:
            "Connect routines, history, and progress comparisons so your next action stays clear."
        case .chat:
            "Continue beyond the free chat allowance with coaching connected to your routines, scans, and progress."
        case .skin:
            "Use your completed skin findings to unlock a more complete personalised routine and progress view."
        case .mogBattle:
            "Your selected photos stay ready while Premium unlocks the comparison and its result breakdown."
        case .style:
            "Reveal the colour, contrast, and outfit guidance derived from your completed scan profile."
        case .voice:
            "Keep your recording in place and unlock personalised, comfort-first analysis and progress context."
        case .ratings:
            "The core rating loop stays free. Premium adds deeper history and comparison context."
        case .routine:
            "Today’s core actions remain free. Premium adds the complete adaptive plan and deeper review."
        case .peptides:
            "Daily logging and safety information stay free. Premium adds trends and forecasting."
        }
    }

    var symbol: String {
        switch self {
        case .transformation: "sparkles.rectangle.stack.fill"
        case .diagnostics: "waveform.path.ecg.rectangle.fill"
        case .progress: "chart.line.uptrend.xyaxis"
        case .chat: "message.badge.waveform.fill"
        case .skin: "drop.fill"
        case .mogBattle: "person.2.fill"
        case .style: "swatchpalette.fill"
        case .voice: "waveform.badge.mic"
        case .ratings: "chart.bar.xaxis"
        case .routine: "checklist"
        case .peptides: "chart.xyaxis.line"
        }
    }

    var successDestinationTitle: String {
        switch self {
        case .transformation: "your scan"
        case .diagnostics: "your full report"
        case .progress: "Progress"
        case .chat: "AI coaching"
        case .skin: "your skin routine"
        case .mogBattle: "Mog Battle"
        case .style: "your style guidance"
        case .voice: "your voice analysis"
        case .ratings: "Ratings"
        case .routine: "your full routine"
        case .peptides: "peptide tracking"
        }
    }

    var proofPoints: [String] {
        switch self {
        case .transformation:
            ["Open the remaining report sections", "Translate locked insights into next actions", "Connect the scan to routines and progress"]
        case .diagnostics:
            ["Read the explanation behind each locked result", "Open the remaining feature and profile sections", "Carry the report into your improvement plan"]
        case .progress:
            ["Compare meaningful changes over time", "Connect daily actions to your progress history", "Keep routines and next actions aligned"]
        case .chat:
            ["Continue beyond the free chat allowance", "Use your scan and routine context in coaching", "Return to previous coaching decisions"]
        case .skin:
            ["Build AM and PM steps from visible findings", "Open the complete findings breakdown", "Review and refine the routine over time"]
        case .mogBattle:
            ["Run the prepared head-to-head comparison", "Open the complete result breakdown", "Keep the matchup available in history"]
        case .style:
            ["Open your scan-derived colour palette", "Use contrast and outfit guidance", "Save the formulas that fit your profile"]
        case .voice:
            ["Analyse the recording you prepared", "Receive comfort-first coaching guidance", "Compare future recordings with earlier sessions"]
        case .ratings:
            ["Open the complete score breakdown", "Review deeper rating history", "Understand your comparison patterns"]
        case .routine:
            ["Open the complete personalised routine", "Add adaptive actions beyond the free core", "Review progress with richer weekly context"]
        case .peptides:
            ["Review long-term adherence trends", "Use inventory forecasting", "Open deeper progress analysis"]
        }
    }
}

enum AIScendPremiumPaywallOffer: String, CaseIterable, Identifiable, Sendable {
    case standard

    var id: String { rawValue }
}

enum AIScendPremiumPaywallBaseplate: String, CaseIterable, Identifiable, Sendable {
    case signal
    case focus

    var id: String { rawValue }

    @MainActor
    static func random() -> AIScendPremiumPaywallBaseplate {
        PaywallExperimentManager.baseplate
    }
}

struct AIScendPremiumPaywallPresentation: Identifiable, Hashable, Sendable {
    let id: UUID
    let feature: AIScendPremiumFeature
    let placement: PaywallPlacement
    let source: String
    let contextKeyHash: String?
    let experimentID: String
    let baseplate: AIScendPremiumPaywallBaseplate
    let surface: PremiumConversionSurface
    let valueContext: PremiumValueContext?

    var variant: AIScendPremiumPaywallVariant { feature.paywallVariant }
    var offer: AIScendPremiumPaywallOffer { .standard }
    var isDismissable: Bool { true }

    @MainActor
    init(
        feature: AIScendPremiumFeature,
        placement: PaywallPlacement? = nil,
        source: String,
        contextKey: String? = nil,
        baseplate: AIScendPremiumPaywallBaseplate? = nil,
        surface: PremiumConversionSurface = .direct,
        valueContext: PremiumValueContext? = nil
    ) {
        let resolvedValueContext = valueContext ?? PremiumValueContextFactory.contextual(feature: feature)
        self.id = UUID()
        self.feature = feature
        self.placement = placement ?? feature.canonicalPaywallPlacement
        self.source = Self.safeSource(source)
        self.contextKeyHash = contextKey.map(Self.stableHash)
        self.experimentID = PaywallExperimentManager.variant
        self.baseplate = baseplate ?? PaywallExperimentManager.baseplate
        self.surface = surface == .direct && resolvedValueContext != nil ? .contextual : surface
        self.valueContext = resolvedValueContext
    }

    @MainActor
    init(
        variant: AIScendPremiumPaywallVariant,
        offer: AIScendPremiumPaywallOffer = .standard,
        baseplate: AIScendPremiumPaywallBaseplate? = nil,
        isDismissable: Bool = true
    ) {
        _ = offer
        _ = isDismissable
        self.init(
            feature: variant.analyticsFeature,
            source: variant.analyticsFeature.paywallPlacement,
            baseplate: baseplate,
            surface: .direct,
            valueContext: nil
        )
    }

    private static func safeSource(_ value: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "_-"))
        let normalized = value.unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" }
        return String(String(normalized).prefix(64))
    }

    private static func stableHash(_ value: String) -> String {
        let hash = value.utf8.reduce(14_695_981_039_346_656_037) { partial, byte in
            (partial ^ UInt64(byte)) &* 1_099_511_628_211
        }
        return String(hash, radix: 16)
    }
}

enum PremiumPurchaseSuccessAction: String, Equatable, Sendable {
    case continueToUnlockedFeature
    case openToday
}

enum PremiumActivationSource: String, Equatable, Sendable {
    case purchase
    case restore
}

enum PremiumVerifiedActivationDestination: Equatable, Sendable {
    case showPurchaseSuccess(productID: String)
    case resumeRequestedFeature
}

enum PremiumVerifiedActivationPolicy {
    static func destination(
        for source: PremiumActivationSource,
        productID: String?
    ) -> PremiumVerifiedActivationDestination {
        switch source {
        case .purchase:
            return .showPurchaseSuccess(productID: productID ?? "verified_product")
        case .restore:
            return .resumeRequestedFeature
        }
    }
}

enum PremiumPurchaseSuccessRouting {
    static func openToday() {
        guard let url = URL(string: "aiscend://routine") else { return }
        NotificationCenter.default.post(name: .aiscendDeepLinkRequested, object: url)
    }
}

struct PremiumPurchaseCompletionGate: Equatable, Sendable {
    private(set) var hasCompleted = false

    mutating func consume() -> Bool {
        guard !hasCompleted else { return false }
        hasCompleted = true
        return true
    }
}

private enum PremiumConversionJourneyStage: Equatable {
    /// Short 3-slide carousel, like the scan flow's but shorter.
    case teaser
    case valueMoment
    case plans
    case purchaseSuccess(productID: String)
    case premiumTour(productID: String)
}

struct AIScendPremiumPaywallView: View {
    let presentation: AIScendPremiumPaywallPresentation
    let onDismiss: () -> Void
    let onPurchase: (String) async -> Bool
    let onRestore: () async -> Bool
    let onActivation: (PremiumPurchaseSuccessAction, PremiumActivationSource) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var purchaseManager = PurchaseManager.shared
    @StateObject private var premiumAccessManager = PremiumAccessManager.shared
    @State private var selectedProductID: StoreProductID = .defaultPaywallSelection
    @State private var userPickedPlan = false
    @State private var hasTrackedImpression = false
    @State private var hasTrackedDismissal = false
    @State private var isPurchasing = false
    @State private var isRestoring = false
    @State private var errorMessage: String?
    @State private var journeyStage: PremiumConversionJourneyStage
    @State private var selectedCalibration: Set<String> = []
    @State private var hasTrackedValueMoment = false
    @State private var showsOnboardingClose = false
    @State private var completionGate = PremiumPurchaseCompletionGate()

    @MainActor
    init(
        presentation: AIScendPremiumPaywallPresentation,
        onDismiss: @escaping () -> Void,
        onPurchase: @escaping (String) async -> Bool,
        onRestore: @escaping () async -> Bool,
        onActivation: ((PremiumPurchaseSuccessAction, PremiumActivationSource) -> Void)? = nil
    ) {
        self.presentation = presentation
        self.onDismiss = onDismiss
        self.onPurchase = onPurchase
        self.onRestore = onRestore
        self.onActivation = onActivation ?? { action, _ in
            onDismiss()
            guard action == .openToday else { return }
            PremiumPurchaseSuccessRouting.openToday()
        }
        // Onboarding has already sold the value (social proof page), so it opens on the plans.
        _journeyStage = State(initialValue: presentation.surface == .onboarding
            ? .plans
            : Self.opensWithTeaser(presentation) ? .teaser : .valueMoment)
    }

    /// Every in-app paywall opens with the teaser, except onboarding (its own flow) and
    /// paywalls that a full scan/routine carousel has just led into.
    @MainActor
    private static func opensWithTeaser(_ presentation: AIScendPremiumPaywallPresentation) -> Bool {
        presentation.surface != .onboarding && !PremiumTeaserGate.carouselJustFinished
    }

    @MainActor
    init(
        variant: AIScendPremiumPaywallVariant,
        offer: AIScendPremiumPaywallOffer = .standard,
        baseplate: AIScendPremiumPaywallBaseplate? = nil,
        isDismissable: Bool = true,
        onDismiss: @escaping () -> Void,
        onPurchase: @escaping (String) async -> Bool,
        onRestore: @escaping () async -> Bool,
        onActivation: ((PremiumPurchaseSuccessAction, PremiumActivationSource) -> Void)? = nil
    ) {
        self.init(
            presentation: AIScendPremiumPaywallPresentation(
                variant: variant,
                offer: offer,
                baseplate: baseplate,
                isDismissable: isDismissable
            ),
            onDismiss: onDismiss,
            onPurchase: onPurchase,
            onRestore: onRestore,
            onActivation: onActivation
        )
    }

    private var variant: AIScendPremiumPaywallVariant { presentation.variant }
    private var selectedProduct: Product? { purchaseManager.product(for: selectedProductID) }
    private var isBusy: Bool { isPurchasing || isRestoring || purchaseManager.isLoadingProducts }
    private var isOnboardingSurface: Bool { presentation.surface == .onboarding }
    private var resolvedValueContext: PremiumValueContext? {
        presentation.valueContext ?? PremiumValueContextFactory.contextual(feature: presentation.feature)
    }
    private var accentColor: Color {
        isOnboardingSurface ? PremiumOnboardingPalette.goldSoft : AIscendTheme.Colors.accentGlow
    }
    private var secondaryAccentColor: Color {
        isOnboardingSurface ? PremiumOnboardingPalette.gold : AIscendTheme.Colors.accentMint
    }
    private var primaryTextColor: Color {
        isOnboardingSurface ? PremiumOnboardingPalette.textPrimary : AIscendTheme.Colors.textPrimary
    }
    private var secondaryTextColor: Color {
        isOnboardingSurface ? PremiumOnboardingPalette.textSecondary : AIscendTheme.Colors.textSecondary
    }

    var body: some View {
        screenBody.aiscendScreen("paywall")
    }

    @ViewBuilder
    private var screenBody: some View {
        Group {
            if case .premiumTour = journeyStage {
                PremiumWelcomeTourView(
                    feature: presentation.feature,
                    destinationTitle: variant.successDestinationTitle,
                    onFinish: { completeActivation(.continueToUnlockedFeature, source: .purchase) },
                    onSkip: { completeActivation(.continueToUnlockedFeature, source: .purchase) }
                )
            } else if case .purchaseSuccess = journeyStage {
                PremiumPurchaseSuccessView(
                    variant: variant,
                    onContinue: { completeActivation(.continueToUnlockedFeature, source: .purchase) },
                    onOpenToday: { completeActivation(.openToday, source: .purchase) }
                )
            } else if journeyStage == .teaser {
                ZStack {
                    AIscendBackdrop()
                    AIscendPremiumCarousel(
                        slides: PremiumCarouselSlide.teaser(for: variant),
                        finalButtonTitle: "See my Premium options",
                        minimumDwell: 1.0,
                        onClose: dismissPaywall,
                        onFinish: finishTeaser
                    )
                }
                .transition(.opacity)
            } else if journeyStage == .valueMoment, let context = resolvedValueContext {
                PremiumValueMomentView(
                    context: context,
                    surface: presentation.surface,
                    selectedCalibration: selectedCalibration,
                    onToggleCalibration: toggleCalibration,
                    onContinue: showPlans,
                    onDismiss: dismissValueMoment
                )
            } else {
                plansContent
            }
        }
        .preferredColorScheme(.dark)
        .accessibilityAction(.escape, dismissPaywall)
        .task(id: journeyStage) {
            await handleJourneyStage()
        }
    }

    private var plansContent: some View {
        ZStack {
            plansBackground
            ambientBackground

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 22) {
                    contextualHero
                    planSelector
                    selectedFocusCard
                    comparisonTable
                    restoreAndLegal
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, 4)
                .padding(.bottom, 24)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            .safeAreaInset(edge: .top, spacing: 0) {
                topBar
                    .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                    .padding(.top, AIscendTheme.Spacing.small)
                    .padding(.bottom, AIscendTheme.Spacing.small)
                    .background(
                        LinearGradient(
                            colors: [AIscendTheme.Colors.canvasTop, AIscendTheme.Colors.canvasTop.opacity(0)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .ignoresSafeArea(edges: .top)
                    )
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { stickyCTA }
        .interactiveDismissDisabled(false)
        .onChange(of: availableProductIDs, initial: true) { _, available in
            // The offering's default (yearly in control) once it loads, unless the user chose.
            let preferred = offering.defaultSelection
            if !userPickedPlan, available.contains(preferred) {
                selectedProductID = preferred
                return
            }
            guard !available.contains(selectedProductID), let firstAvailable = available.first else {
                return
            }
            selectedProductID = firstAvailable
        }
    }

    @ViewBuilder
    private var plansBackground: some View {
        if isOnboardingSurface {
            LinearGradient(
                colors: [PremiumOnboardingPalette.background, PremiumOnboardingPalette.backgroundSecondary, AIscendTheme.Colors.canvasBottom],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()
        } else {
            AIscendBackdrop()
        }
    }

    // Centres are placed with UnitPoints, not offsets: an offset radial gradient
    // shows a hard seam where its frame ends.
    private var ambientBackground: some View {
        ZStack {
            RadialGradient(
                colors: [accentColor.opacity(isOnboardingSurface ? 0.20 : 0.24), .clear],
                center: UnitPoint(x: 0.5, y: 0.12),
                startRadius: 12,
                endRadius: 340
            )

            RadialGradient(
                colors: [secondaryAccentColor.opacity(0.08), .clear],
                center: UnitPoint(x: 0.1, y: 0.75),
                startRadius: 20,
                endRadius: 300
            )
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    private var topBar: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            if isOnboardingSurface {
                Label("AIscend Private", systemImage: "crown.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(accentColor)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(accentColor.opacity(0.10), in: Capsule())
            } else {
                AIscendBadge(title: "AIscend Premium", symbol: "crown.fill", style: .accent)
            }
            Spacer()
            if !isOnboardingSurface || showsOnboardingClose {
                Button(action: dismissPaywall) {
                    Image(systemName: "xmark")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(primaryTextColor)
                        .frame(width: 44, height: 44)
                        .background(.ultraThinMaterial, in: Circle())
                        .overlay(Circle().stroke(Color.white.opacity(0.16), lineWidth: 1))
                }
                .buttonStyle(.plain)
                .disabled(isPurchasing)
                .accessibilityLabel("Close Premium offer")
                .accessibilityIdentifier("premium-close-button")
                .transition(.opacity)
            } else {
                Color.clear.frame(width: 44, height: 44)
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.24), value: showsOnboardingClose)
    }

    private var contextualHero: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [accentColor.opacity(0.42), .clear], center: .center, startRadius: 6, endRadius: 90))
                    .frame(width: 180, height: 180)
                CendiView(mood: .celebrating, size: 84, isInteractive: false)
                Image(systemName: "crown.fill")
                    .font(.system(size: 26, weight: .black))
                    .foregroundStyle(
                        LinearGradient(colors: [Color(hex: "FFE7A3"), Color(hex: "F0B44C")], startPoint: .top, endPoint: .bottom)
                    )
                    .shadow(color: Color(hex: "F0B44C").opacity(0.6), radius: 10)
                    .rotationEffect(.degrees(-12))
                    .offset(x: 26, y: -46)
            }
            .frame(height: 104)
            .accessibilityHidden(true)

            Text(variant.eyebrow.uppercased())
                .font(.system(size: 11, weight: .black, design: .rounded))
                .tracking(1.4)
                .foregroundStyle(secondaryAccentColor)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(secondaryAccentColor.opacity(0.12), in: Capsule())

            Text(variant.headline)
                .font(.system(size: 29, weight: .black, design: .rounded))
                .foregroundStyle(primaryTextColor)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)

            Text(variant.subheadline)
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .foregroundStyle(secondaryTextColor)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("premium-context-hero")
    }

    @ViewBuilder
    private var selectedFocusCard: some View {
        if !selectedCalibration.isEmpty {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                Text("PERSONALISED AROUND")
                    .aiscendTextStyle(.eyebrow, color: secondaryAccentColor)

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                    ForEach(selectedCalibration.sorted(), id: \.self) { focus in
                        Label(focus, systemImage: "scope")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(primaryTextColor)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 8)
                            .background(accentColor.opacity(0.14), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(accentColor.opacity(0.28), lineWidth: 1))
                    }
                }

                Text("Your choices tailor this preview only. They are not a diagnosis, measurement, or guaranteed result.")
                    .font(.caption)
                    .foregroundStyle(secondaryTextColor)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(AIscendTheme.Spacing.mediumLarge)
            .background(AIscendTheme.Colors.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 1))
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("premium-selected-focus")
        }
    }

    private var planSelector: some View {
        VStack(alignment: .leading, spacing: 12) {
            if purchaseManager.isLoadingProducts {
                ForEach(offering.plans, id: \.self) { productID in
                    planRow(productID: productID, product: nil)
                }
            } else {
                ForEach(availableProductIDs, id: \.self) { productID in
                    planRow(productID: productID, product: purchaseManager.product(for: productID))
                }
            }
        }
        .padding(.top, 6)
        .accessibilityIdentifier("premium-plan-selector")
    }

    private var offering: PaywallOffering { premiumAccessManager.paywallOffering }

    private var availableProductIDs: [StoreProductID] {
        offering.plans.filter { purchaseManager.product(for: $0) != nil }
    }

    /// The offering's product for a billing period (e.g. the £14.99 yearly in the price test).
    private func offeredProduct(_ plan: SubscriptionPlan) -> Product? {
        offering.plans.first { $0.plan == plan }.flatMap { purchaseManager.product(for: $0) }
    }

    private func planRow(productID: StoreProductID, product: Product?) -> some View {
        let isSelected = selectedProductID == productID
        let cardShape = RoundedRectangle(cornerRadius: 22, style: .continuous)

        return Button {
            selectedProductID = productID
            userPickedPlan = true
            AIscendHaptics.selection()
            AnalyticsManager.logPaywallEvent(
                .planSelected,
                placement: presentation.placement,
                product: productID,
                priceLocal: product?.displayPrice,
                currency: product.map(currencyCode),
                extra: analyticsProperties
            )
        } label: {
            HStack(alignment: .center, spacing: 14) {
                ZStack {
                    Circle()
                        .stroke(isSelected ? accentColor : Color.white.opacity(0.25), lineWidth: 2)
                        .frame(width: 24, height: 24)
                    if isSelected {
                        Circle()
                            .fill(accentColor)
                            .frame(width: 14, height: 14)
                            .transition(.scale.combined(with: .opacity))
                    }
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(planTitle(productID))
                        .font(.system(size: 18, weight: .heavy, design: .rounded))
                        .foregroundStyle(primaryTextColor)

                    Text(planDetail(productID, product: product))
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(secondaryTextColor)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: AIscendTheme.Spacing.small)

                VStack(alignment: .trailing, spacing: 2) {
                    Text(product?.displayPrice ?? "—")
                        .font(.system(size: 19, weight: .black, design: .rounded))
                        .foregroundStyle(product == nil ? AIscendTheme.Colors.textMuted : primaryTextColor)
                        .monospacedDigit()
                        .redacted(reason: product == nil ? .placeholder : [])
                    Text("per \(periodLabel(productID))")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                }
            }
            .padding(.horizontal, 18)
            .frame(maxWidth: .infinity, minHeight: 78, alignment: .leading)
            .background(
                cardShape
                    .fill(
                        isSelected
                            ? AnyShapeStyle(LinearGradient(colors: [accentColor.opacity(0.22), accentColor.opacity(0.08)], startPoint: .topLeading, endPoint: .bottomTrailing))
                            : AnyShapeStyle(AIscendTheme.Colors.surface)
                    )
            )
            .overlay(
                cardShape.stroke(
                    isSelected
                        ? AnyShapeStyle(LinearGradient(colors: [accentColor, secondaryAccentColor.opacity(0.7)], startPoint: .topLeading, endPoint: .bottomTrailing))
                        : AnyShapeStyle(Color.white.opacity(0.09)),
                    lineWidth: isSelected ? 2 : 1
                )
            )
            .shadow(color: isSelected ? accentColor.opacity(0.32) : .clear, radius: 18, y: 6)
            .overlay(alignment: .topTrailing) {
                if let badge = planBadgeText(productID) {
                    Text(badge.uppercased())
                        .font(.system(size: 10, weight: .black, design: .rounded))
                        .tracking(0.6)
                        .foregroundStyle(isOnboardingSurface ? Color(hex: "211A16") : .white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            Capsule().fill(
                                isOnboardingSurface
                                    ? PremiumOnboardingPalette.ctaGradient
                                    : LinearGradient(colors: [AIscendTheme.Colors.accentSoft, AIscendTheme.Colors.accentPrimary], startPoint: .leading, endPoint: .trailing)
                            )
                        )
                        .offset(x: -16, y: -10)
                }
            }
            .scaleEffect(isSelected ? 1 : 0.985)
        }
        .buttonStyle(.plain)
        .animation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.78), value: isSelected)
        .accessibilityLabel(planAccessibilityLabel(productID, product: product, selected: isSelected))
        .accessibilityIdentifier("premium-plan-\(productID.plan.analyticsValue)")
    }

    /// The plan's badge, with a real saving computed from Apple's prices for yearly.
    private func planBadgeText(_ productID: StoreProductID) -> String? {
        if productID.plan == .yearly, let saving = yearlySavingPercent, saving >= 10 {
            return "Save \(saving)%"
        }
        return productID.paywallBadge
    }

    /// How much cheaper the offering's yearly is than its weekly (or monthly, when there's
    /// no weekly), from the loaded prices.
    private var yearlySavingPercent: Int? {
        guard let yearly = offeredProduct(.yearly) else { return nil }
        let base: (product: Product, periodsPerYear: Double)
        if let weekly = offeredProduct(.weekly) {
            base = (weekly, 52)
        } else if let monthly = offeredProduct(.monthly) {
            base = (monthly, 12)
        } else {
            return nil
        }
        let basePerYear = NSDecimalNumber(decimal: base.product.price).doubleValue * base.periodsPerYear
        guard basePerYear > 0 else { return nil }
        let saving = (1 - NSDecimalNumber(decimal: yearly.price).doubleValue / basePerYear) * 100
        guard saving.isFinite, saving > 0 else { return nil }
        return Int(saving.rounded(.down))
    }

    private func weeklyEquivalentPrice(for product: Product, weeks: Double) -> String {
        (product.price / Decimal(weeks)).formatted(product.priceFormatStyle)
    }

    /// Free vs Premium at a glance — the clearest case for upgrading.
    private var comparisonTable: some View {
        let rows: [(symbol: String, title: String, isFree: Bool)] = AppPath.current() == .skin ? [
            ("mappin.and.ellipse", "One breakout map + one fix to try", true),
            ("plus.viewfinder", "New breakout maps", false),
            ("circle.hexagongrid.fill", "Breakouts sorted into likely types", false),
            ("number", "Spot counts per area, every week", false),
            ("square.split.2x1.fill", "Side-by-side weekly photos", false),
            ("calendar", "Day-by-day plan by product type", false)
        ] : [
            ("faceid", "Face scan + overall score", true),
            ("doc.text.magnifyingglass", "Full report: jaw, profile, lips", false),
            ("chart.bar.fill", "All 4 pillar scores", false),
            ("checklist", "Complete daily routine", false),
            ("bubble.left.and.text.bubble.right.fill", "Unlimited AI coach", false),
            ("sparkles", "Skin Labs, Style, Mog Battle", false),
            ("chart.line.uptrend.xyaxis", "Progress graphs + every widget", false)
        ]
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("What you get")
                    .font(.system(size: 18, weight: .heavy, design: .rounded))
                    .foregroundStyle(primaryTextColor)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Text("FREE")
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                    .frame(width: 50)
                Text("PRO")
                    .foregroundStyle(accentColor)
                    .frame(width: 50)
            }
            .font(.system(size: 11, weight: .black, design: .rounded))
            .padding(.bottom, 10)

            ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                HStack(spacing: 12) {
                    Image(systemName: row.symbol)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(accentColor)
                        .frame(width: 30, height: 30)
                        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(accentColor.opacity(0.12)))
                    Text(row.title)
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(primaryTextColor)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    Image(systemName: row.isFree ? "checkmark" : "minus")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(row.isFree ? secondaryTextColor : AIscendTheme.Colors.textMuted.opacity(0.6))
                        .frame(width: 50)
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(accentColor)
                        .frame(width: 50)
                }
                .padding(.vertical, 8)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(row.title): \(row.isFree ? "included free and in Premium" : "Premium only")")
                if index < rows.count - 1 {
                    Rectangle().fill(Color.white.opacity(0.05)).frame(height: 1).padding(.leading, 42)
                }
            }
        }
        .padding(AIscendTheme.Spacing.mediumLarge)
        .background(alignment: .trailing) {
            // The Premium column glows, so the eye lands on the full set of ticks.
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(accentColor.opacity(0.08))
                .frame(width: 54)
                .padding(.vertical, 10)
                .padding(.trailing, AIscendTheme.Spacing.mediumLarge - 2)
        }
        .background(AIscendTheme.Colors.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 1))
        .accessibilityIdentifier("premium-comparison")
    }

    private var restoreAndLegal: some View {
        VStack(spacing: AIscendTheme.Spacing.small) {
            if let visibleErrorMessage {
                Label(visibleErrorMessage, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(AIscendTheme.Spacing.medium)
                    .background(AIscendTheme.Colors.accentAmber.opacity(0.12), in: RoundedRectangle(cornerRadius: 16))
                    .accessibilityIdentifier("premium-purchase-error")
            }

            Button(action: restorePurchases) {
                Text(isRestoring ? "Restoring Purchases..." : "Restore Purchases")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.plain)
            .disabled(isBusy)
            .accessibilityIdentifier("premium-restore-purchases-button")

            HStack(spacing: AIscendTheme.Spacing.medium) {
                Link("Privacy Policy", destination: URL(string: "https://aiscend.co.uk/privacy")!)
                Link("Terms of Use", destination: URL(string: "https://aiscend.co.uk/privacy/terms")!)
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(AIscendTheme.Colors.accentGlow)

            Text("Payment is charged to your Apple ID. Subscriptions renew automatically unless cancelled in Apple account settings before renewal. Your free data remains available if Premium ends.")
                .font(.caption)
                .foregroundStyle(AIscendTheme.Colors.textMuted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
    }

    private var stickyCTA: some View {
        VStack(spacing: 8) {
            Button(action: purchaseSelectedProduct) {
                PremiumShimmerButtonLabel(
                    title: ctaTitle,
                    symbol: isPurchasing ? nil : "crown.fill",
                    isLoading: isPurchasing,
                    style: isOnboardingSurface ? .gold : .purple
                )
            }
            .buttonStyle(PremiumPressButtonStyle())
            .disabled(selectedProduct == nil || isBusy)
            .opacity(selectedProduct == nil || isBusy ? 0.66 : 1)
            .accessibilityIdentifier("premium-primary-cta")

            HStack(spacing: 14) {
                Label("Cancel anytime", systemImage: "checkmark.shield.fill")
                Label("Secured by Apple", systemImage: "lock.fill")
                Label("Photos never sold", systemImage: "faceid")
            }
            .font(.system(size: 12, weight: .bold, design: .rounded))
            .foregroundStyle(secondaryTextColor)
            .labelStyle(PremiumCompactLabelStyle(tint: secondaryAccentColor))
            .minimumScaleFactor(0.85)
            .lineLimit(1)

            Text(Self.privacyAndKeepLine(for: AppPath.current()))
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(secondaryTextColor)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            Text(selectedBillingDisclosure)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            Button(action: dismissPaywall) {
                Text("Not now")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                    .frame(maxWidth: .infinity, minHeight: 32)
            }
            .buttonStyle(.plain)
            .disabled(isBusy)
            .accessibilityIdentifier("premium-continue-with-preview")
        }
        .padding(.horizontal, AIscendTheme.Spacing.screenInset)
        .padding(.top, 16)
        .padding(.bottom, 4)
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
        .background(
            LinearGradient(
                colors: [AIscendTheme.Colors.canvasBottom.opacity(0), AIscendTheme.Colors.canvasBottom.opacity(0.95), AIscendTheme.Colors.canvasBottom],
                startPoint: .top,
                endPoint: UnitPoint(x: 0.5, y: 0.25)
            )
            .ignoresSafeArea()
        )
    }

    private var ctaTitle: String {
        guard let product = selectedProduct else { return "Loading Apple pricing" }
        return "Unlock Premium · \(product.displayPrice)/\(periodLabel(selectedProductID))"
    }

    /// Privacy per path (matches SkinPathViews and the scan consent) plus the keep-what-you-unlock promise (KeptReports).
    static func privacyAndKeepLine(for path: AppPath) -> String {
        switch path {
        case .skin:
            "Your skin photos are checked on your phone and never uploaded. Reports you unlock stay yours if you cancel."
        case .face:
            "Face ratios are measured on your phone; the AI parts ask before uploading. Reports you unlock stay yours if you cancel."
        }
    }

    private var selectedBillingDisclosure: String {
        guard let product = selectedProduct else { return "Prices are loading securely from Apple." }
        switch selectedProductID.plan {
        case .monthly:
            return "\(product.displayPrice) billed monthly through Apple. Cancel anytime in Apple account settings."
        case .yearly:
            return "\(monthlyEquivalentPrice(for: product))/month equivalent. \(product.displayPrice) billed yearly through Apple."
        case .weekly:
            return "\(product.displayPrice) billed weekly through Apple. Cancel anytime in Apple account settings."
        case .singleReport, .none:
            return ""
        }
    }

    private var visibleErrorMessage: String? {
        if let errorMessage { return errorMessage }
        if case .failed(let message) = purchaseManager.purchaseState { return message }
        return nil
    }

    private var analyticsProperties: [String: Any] {
        [
            AnalyticsPropertyKey.feature.rawValue: presentation.feature.rawValue,
            AnalyticsPropertyKey.source.rawValue: presentation.source,
            AnalyticsPropertyKey.experimentVariant.rawValue: presentation.experimentID,
            "baseplate": presentation.baseplate.rawValue,
            AnalyticsPropertyKey.surface.rawValue: presentation.surface.rawValue
        ]
    }

    private var valueAnalyticsProperties: [String: Any] {
        guard let context = resolvedValueContext else {
            return analyticsProperties
        }

        return analyticsProperties.merging([
            AnalyticsPropertyKey.sourceKind.rawValue: context.sourceKind.rawValue,
            AnalyticsPropertyKey.hasRealData.rawValue: context.hasRealData,
            AnalyticsPropertyKey.calibrationUsed.rawValue: !selectedCalibration.isEmpty
        ]) { _, new in new }
    }

    private func handleJourneyStage() async {
        switch journeyStage {
        case .purchaseSuccess, .premiumTour:
            return
        case .teaser, .valueMoment, .plans:
            break
        }

        if premiumAccessManager.isPremium {
            onDismiss()
            return
        }

        switch journeyStage {
        case .teaser:
            AnalyticsManager.logRaw("premium_teaser_viewed", parameters: [
                "feature": presentation.feature.rawValue,
                "source_screen": presentation.source
            ])
            // Load prices while the slides play so the plans page opens ready.
            purchaseManager.configure(placement: presentation.placement)
            await purchaseManager.loadProducts()
        case .valueMoment:
            guard !hasTrackedValueMoment else { return }
            hasTrackedValueMoment = true
            AnalyticsManager.logPaywallEvent(
                .premiumValueMomentViewed,
                placement: presentation.placement,
                extra: valueAnalyticsProperties
            )
        case .plans:
            // The X shows before products load, so a slow store never leaves the user stuck.
            showsOnboardingClose = true
            purchaseManager.configure(placement: presentation.placement)
            await purchaseManager.loadProducts()
            trackImpressionIfNeeded()
        case .purchaseSuccess, .premiumTour:
            break
        }
    }

    private func toggleCalibration(_ option: String) {
        if selectedCalibration.contains(option) {
            selectedCalibration.remove(option)
        } else {
            selectedCalibration.insert(option)
        }
        AIscendHaptics.selection()
    }

    private func showPlans() {
        AnalyticsManager.logPaywallEvent(
            .premiumValueMomentCtaTapped,
            placement: presentation.placement,
            extra: valueAnalyticsProperties
        )
        AIscendHaptics.mediumImpact()
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.42)) {
            journeyStage = .plans
        }
    }

    private func finishTeaser() {
        AnalyticsManager.logRaw("premium_teaser_completed", parameters: [
            "feature": presentation.feature.rawValue,
            "source_screen": presentation.source
        ])
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.42)) {
            journeyStage = .plans
        }
    }

    private func dismissValueMoment() {
        AnalyticsManager.logPaywallEvent(
            .premiumValueMomentDismissed,
            placement: presentation.placement,
            extra: valueAnalyticsProperties
        )
        onDismiss()
    }

    private func planTitle(_ productID: StoreProductID) -> String {
        switch productID.plan {
        case .monthly: "Monthly"
        case .yearly: "Yearly"
        case .weekly: "Weekly"
        case .singleReport, .none: "One-time report"
        }
    }

    private func planBadge(_ productID: StoreProductID) -> String? {
        productID.paywallBadge
    }

    private func planDetail(_ productID: StoreProductID, product: Product?) -> String {
        switch productID.plan {
        case .monthly:
            product.map { "\(weeklyEquivalentPrice(for: $0, weeks: 52.0 / 12.0))/week · billed monthly" } ?? "Billed monthly"
        case .yearly:
            product.map { "Just \(weeklyEquivalentPrice(for: $0, weeks: 52))/week · billed yearly" } ?? "Lowest price per week"
        case .weekly:
            "Full access · cancel anytime"
        case .singleReport, .none:
            ""
        }
    }

    private func periodLabel(_ productID: StoreProductID) -> String {
        switch productID.plan {
        case .monthly: "month"
        case .yearly: "year"
        case .weekly: "week"
        case .singleReport, .none: "report"
        }
    }

    private func planAccessibilityLabel(_ productID: StoreProductID, product: Product?, selected: Bool) -> String {
        let selection = selected ? "Selected" : "Not selected"
        let price = product?.displayPrice ?? "Apple price loading"
        return "\(planTitle(productID)), \(price) per \(periodLabel(productID)). \(planBadgeText(productID) ?? ""). \(selection)"
    }

    private func purchaseSelectedProduct() {
        guard let product = selectedProduct, !isBusy else { return }
        isPurchasing = true
        errorMessage = nil
        AIscendHaptics.mediumImpact()

        AnalyticsManager.logPaywallCTAClicked(
            placement: presentation.placement,
            product: selectedProductID,
            price: priceValue(for: product),
            currency: currencyCode(for: product)
        )
        AnalyticsManager.logSubscriptionFunnelEvent(
            .checkoutStarted,
            placement: presentation.placement,
            product: selectedProductID,
            price: priceValue(for: product),
            currency: currencyCode(for: product),
            extra: analyticsProperties
        )

        Task { @MainActor in
            let purchased = await onPurchase(product.id)
            isPurchasing = false
            if purchased {
                AnalyticsManager.logSubscriptionFunnelEvent(
                    .checkoutCompleted,
                    placement: presentation.placement,
                    product: selectedProductID,
                    price: priceValue(for: product),
                    currency: currencyCode(for: product),
                    extra: analyticsProperties
                )
                AnalyticsManager.logSubscriptionFunnelEvent(
                    .purchaseCompleted,
                    placement: presentation.placement,
                    product: selectedProductID,
                    price: priceValue(for: product),
                    currency: currencyCode(for: product),
                    extra: analyticsProperties
                )
                AnalyticsManager.logPaywallEvent(
                    .premiumValueActivated,
                    placement: presentation.placement,
                    product: selectedProductID,
                    priceLocal: product.displayPrice,
                    currency: currencyCode(for: product),
                    extra: analyticsProperties
                )
                RetentionAnalyticsManager.shared.recordPurchaseCompleted()
                AIscendHaptics.success()
                handleVerifiedActivation(source: .purchase, productID: product.id)
            } else {
                AnalyticsManager.logSubscriptionFunnelEvent(
                    .purchaseFailed,
                    placement: presentation.placement,
                    product: selectedProductID,
                    price: priceValue(for: product),
                    currency: currencyCode(for: product),
                    extra: analyticsProperties.merging([
                        AnalyticsPropertyKey.failureReason.rawValue: premiumAccessManager.lastPurchaseOutcome.failureCategory
                    ]) { _, new in new }
                )
                if let message = premiumAccessManager.lastErrorMessage, !message.isEmpty {
                    errorMessage = message
                    AIscendHaptics.error()
                }
            }
        }
    }

    private func restorePurchases() {
        guard !isBusy else { return }
        isRestoring = true
        errorMessage = nil
        AnalyticsManager.logPaywallEvent(.restoreTapped, placement: presentation.placement, extra: analyticsProperties)

        Task { @MainActor in
            let restored = await onRestore()
            isRestoring = false
            if restored {
                AnalyticsManager.logPaywallEvent(.restoreSuccess, placement: presentation.placement, extra: analyticsProperties)
                AIscendHaptics.success()
                handleVerifiedActivation(source: .restore, productID: nil)
            } else {
                errorMessage = premiumAccessManager.lastErrorMessage ?? "No active Premium subscription was found for this Apple ID."
                AIscendHaptics.error()
            }
        }
    }

    private func dismissPaywall() {
        // A slow product load or restore (AppStore.sync can hang) must never trap the user; only a purchase blocks closing.
        guard !isPurchasing else { return }
        if !hasTrackedDismissal {
            hasTrackedDismissal = true
            AnalyticsManager.logPaywallEvent(.paywallDismissed, placement: presentation.placement, extra: analyticsProperties)
        }
        onDismiss()
    }

    private func completeActivation(
        _ action: PremiumPurchaseSuccessAction,
        source: PremiumActivationSource
    ) {
        guard completionGate.consume() else { return }
        AnalyticsManager.logRaw(
            "premium_activation_completed",
            parameters: [
                "action": action.rawValue,
                "activation_source": source.rawValue,
                "feature": presentation.feature.rawValue,
                "source_screen": presentation.source
            ]
        )
        onActivation(action, source)
    }

    private func handleVerifiedActivation(
        source: PremiumActivationSource,
        productID: String?
    ) {
        completionGate = PremiumPurchaseCompletionGate()
        switch PremiumVerifiedActivationPolicy.destination(for: source, productID: productID) {
        case .showPurchaseSuccess(let productID):
            let welcomeStore = PremiumWelcomeStore.shared
            welcomeStore.activate()
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.28)) {
                // The tour needs a signed-in user for its Home checklist; otherwise fall back to the simple success screen.
                journeyStage = welcomeStore.isActive
                    ? .premiumTour(productID: productID)
                    : .purchaseSuccess(productID: productID)
            }
        case .resumeRequestedFeature:
            completeActivation(.continueToUnlockedFeature, source: source)
        }
    }

    private func trackImpressionIfNeeded() {
        guard !hasTrackedImpression else { return }
        hasTrackedImpression = true
        let monthlyID = offering.plans.first { $0.plan == .monthly } ?? .monthly
        let product = purchaseManager.product(for: monthlyID)
        AnalyticsManager.logPaywallEvent(
            .paywallViewed,
            placement: presentation.placement,
            product: monthlyID,
            priceLocal: product?.displayPrice,
            currency: product.map(currencyCode),
            extra: analyticsProperties
        )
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

    private func priceValue(for product: Product) -> String {
        NSDecimalNumber(decimal: product.price).stringValue
    }
}

/// The paywall's main button: a gradient capsule with a slow light sweep.
struct PremiumShimmerButtonLabel: View {
    enum Style {
        case purple
        case gold
    }

    let title: String
    var symbol: String? = nil
    var isLoading = false
    var style: Style = .purple

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var sweep = false

    var body: some View {
        HStack(spacing: 10) {
            if isLoading {
                SwiftUI.ProgressView().tint(foreground)
            } else if let symbol {
                Image(systemName: symbol)
            }
            Text(title)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .font(.system(size: 18, weight: .heavy, design: .rounded))
        .foregroundStyle(foreground)
        .frame(maxWidth: .infinity, minHeight: 60)
        .background(Capsule(style: .continuous).fill(fill))
        .overlay {
            GeometryReader { proxy in
                LinearGradient(
                    colors: [.clear, Color.white.opacity(0.38), .clear],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .frame(width: proxy.size.width * 0.4)
                .rotationEffect(.degrees(18))
                .offset(x: sweep ? proxy.size.width * 1.2 : -proxy.size.width * 0.6)
            }
            .clipShape(Capsule(style: .continuous))
            .allowsHitTesting(false)
            .opacity(reduceMotion ? 0 : 1)
        }
        .overlay(Capsule(style: .continuous).stroke(Color.white.opacity(0.28), lineWidth: 1))
        .shadow(color: glow.opacity(0.5), radius: 22, y: 10)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.6).delay(0.6).repeatForever(autoreverses: false)) {
                sweep = true
            }
        }
    }

    private var foreground: Color {
        style == .gold ? Color(hex: "211A16") : .white
    }

    private var glow: Color {
        style == .gold ? PremiumOnboardingPalette.gold : AIscendTheme.Colors.accentPrimary
    }

    private var fill: LinearGradient {
        switch style {
        case .gold:
            PremiumOnboardingPalette.ctaGradient
        case .purple:
            LinearGradient(
                colors: [AIscendTheme.Colors.accentGlow, AIscendTheme.Colors.accentSoft, AIscendTheme.Colors.accentPrimary],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }
}

struct PremiumPressButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .brightness(configuration.isPressed ? -0.04 : 0)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

private struct PremiumCompactLabelStyle: LabelStyle {
    let tint: Color

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 5) {
            configuration.icon.foregroundStyle(tint)
            configuration.title
        }
    }
}

struct PremiumPurchaseSuccessView: View {
    let variant: AIScendPremiumPaywallVariant
    let onContinue: () -> Void
    let onOpenToday: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isRevealed = false

    var body: some View {
        ZStack {
            AIscendBackdrop()

            RadialGradient(
                colors: [AIscendTheme.Colors.accentGlow.opacity(0.26), .clear],
                center: .top,
                startRadius: 12,
                endRadius: 420
            )
            .ignoresSafeArea()
            .accessibilityHidden(true)

            ScrollView(showsIndicators: false) {
                VStack(spacing: AIscendTheme.Spacing.xLarge) {
                    PremiumCrownMark()

                    VStack(spacing: AIscendTheme.Spacing.small) {
                        Text("Thank you for choosing AIscend Premium")
                            .font(.largeTitle.weight(.bold))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)

                        Text("Your progress starts now")
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(AIscendTheme.Colors.accentMint)
                            .multilineTextAlignment(.center)
                    }

                    Label {
                        Text("Premium is active. Continue to \(variant.successDestinationTitle) whenever you’re ready.")
                            .font(.body)
                            .foregroundStyle(AIscendTheme.Colors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    } icon: {
                        Image(systemName: variant.symbol)
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(AIscendTheme.Spacing.large)
                    .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .stroke(Color.white.opacity(0.12), lineWidth: 1)
                    )

                    VStack(spacing: AIscendTheme.Spacing.small) {
                        Button(action: onContinue) {
                            AIscendButtonLabel(
                                title: "Continue to \(variant.successDestinationTitle)",
                                leadingSymbol: "arrow.right"
                            )
                        }
                        .buttonStyle(AIscendButtonStyle(variant: .primary))
                        .accessibilityIdentifier("premium-success-continue")

                        Button(action: onOpenToday) {
                            AIscendButtonLabel(title: "Go to Today", leadingSymbol: "checklist")
                        }
                        .buttonStyle(AIscendButtonStyle(variant: .secondary))
                        .accessibilityIdentifier("premium-success-today")
                    }
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, AIscendTheme.Spacing.xxLarge)
                .padding(.bottom, AIscendTheme.Spacing.xLarge)
                .opacity(isRevealed ? 1 : 0)
                .offset(y: isRevealed ? 0 : 14)
            }
        }
        .accessibilityIdentifier("premium-purchase-success")
        .onAppear {
            if reduceMotion {
                isRevealed = true
            } else {
                withAnimation(.spring(response: 0.52, dampingFraction: 0.82)) {
                    isRevealed = true
                }
            }
        }
    }
}

#Preview("Contextual Premium") {
    AIScendPremiumPaywallView(
        presentation: AIScendPremiumPaywallPresentation(
            feature: .scanTransformation,
            placement: .scanPremiumPush,
            source: "preview"
        ),
        onDismiss: {},
        onPurchase: { _ in false },
        onRestore: { false }
    )
}

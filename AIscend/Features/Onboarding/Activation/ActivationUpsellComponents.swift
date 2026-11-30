//
//  ActivationUpsellComponents.swift
//  AIscend
//
//  Shared building blocks for the first-run premium funnel: the multi-step
//  onboarding paywall, the pre-results report unlock, and the final upsell.
//

import StoreKit
import SwiftUI

// MARK: - Analytics

@MainActor
enum ActivationUpsellAnalytics {
    static func shown(_ placement: String) {
        AnalyticsManager.logRaw("paywall_shown", parameters: ["placement": placement, "offering_id": offeringID])
    }

    static func step(_ placement: String, step: Int) {
        AnalyticsManager.logRaw("paywall_step_viewed", parameters: ["placement": placement, "step": step])
    }

    static func dismissed(_ placement: String) {
        AnalyticsManager.logRaw("paywall_dismissed", parameters: ["placement": placement])
    }

    static func purchase(_ placement: String, productID: String, success: Bool) {
        AnalyticsManager.logRaw(
            "paywall_purchase",
            parameters: ["placement": placement, "product_id": productID, "success": success, "offering_id": offeringID]
        )
    }

    private static var offeringID: String { PremiumAccessManager.shared.paywallOffering.identifier }
}

// MARK: - Purchasing

@MainActor
enum ActivationPurchase {
    static func buy(_ productID: String, placement: String) async -> Bool {
        let success = await PremiumAccessManager.shared.purchase(productID: productID)
        ActivationUpsellAnalytics.purchase(placement, productID: productID, success: success)
        if success {
            AIscendHaptics.success()
            // Onboarding buyers skip the paywall's welcome tour, so start their Home checklist here.
            PremiumWelcomeStore.shared.activate()
        } else if PremiumAccessManager.shared.lastPurchaseOutcome != .cancelled {
            AIscendHaptics.error()
        }
        return success
    }

    static func restore() async -> Bool {
        let success = await PremiumAccessManager.shared.restorePurchases()
        success ? AIscendHaptics.success() : AIscendHaptics.error()
        return success
    }
}

// MARK: - Plans

struct ActivationPlanOption: Identifiable, Equatable {
    let id: String
    let title: String
    let price: String
    let detail: String
    let badge: String?
    let trialText: String?

    static func options(from products: [Product], offering: PaywallOffering) -> [ActivationPlanOption] {
        offering.plans.map { productID in
            let product = products.first { $0.id == productID.rawValue }
            return ActivationPlanOption(productID: productID, product: product)
        }
    }

    init(productID: StoreProductID, product: Product?) {
        id = productID.rawValue
        badge = productID.paywallBadge?.uppercased()

        switch productID.plan {
        case .yearly: title = "Yearly"
        case .monthly: title = "Monthly"
        default: title = "Weekly"
        }

        guard let product else {
            price = "—"
            detail = "Loading price…"
            trialText = nil
            return
        }

        price = product.displayPrice
        detail = Self.perWeekDetail(for: product) ?? product.displayName

        if let offer = product.subscription?.introductoryOffer, offer.paymentMode == .freeTrial {
            trialText = "\(Self.describe(offer.period)) free trial"
        } else {
            trialText = nil
        }
    }

    private static func perWeekDetail(for product: Product) -> String? {
        guard let period = product.subscription?.subscriptionPeriod else { return nil }
        let weeks: Decimal
        switch period.unit {
        case .day: weeks = Decimal(period.value) / 7
        case .week: weeks = Decimal(period.value)
        case .month: weeks = Decimal(period.value) * Decimal(52) / Decimal(12)
        case .year: weeks = Decimal(period.value) * 52
        @unknown default: return nil
        }
        guard weeks > 1 else { return "Billed weekly · cancel anytime" }
        let perWeek = product.price / weeks
        return "\(perWeek.formatted(product.priceFormatStyle)) / week"
    }

    private static func describe(_ period: Product.SubscriptionPeriod) -> String {
        switch period.unit {
        case .day: "\(period.value)-day"
        case .week: period.value == 1 ? "1-week" : "\(period.value * 7)-day"
        case .month: "\(period.value)-month"
        case .year: "\(period.value)-year"
        @unknown default: "Free"
        }
    }
}

struct ActivationPlanPicker: View {
    @ObservedObject private var premium = PremiumAccessManager.shared
    @Binding var selection: String
    var compact = false

    private var options: [ActivationPlanOption] {
        ActivationPlanOption.options(from: premium.products, offering: premium.paywallOffering)
    }

    var body: some View {
        VStack(spacing: compact ? 8 : 10) {
            ForEach(options) { option in
                planRow(option)
            }
        }
        .task { await premium.ensureProductsLoaded() }
        .onChange(of: premium.paywallOffering, initial: true) { _, offering in
            // Screens start on weekly; an offering without it starts on its own default.
            if !offering.plans.contains(where: { $0.rawValue == selection }) {
                selection = offering.defaultSelection.rawValue
            }
        }
    }

    private func planRow(_ option: ActivationPlanOption) -> some View {
        let isSelected = selection == option.id

        return Button {
            AIscendHaptics.selection()
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                selection = option.id
            }
        } label: {
            HStack(spacing: 14) {
                ZStack {
                    Circle()
                        .stroke(isSelected ? PremiumOnboardingPalette.goldSoft : Color.white.opacity(0.25), lineWidth: 2)
                        .frame(width: 24, height: 24)
                    if isSelected {
                        Circle()
                            .fill(PremiumOnboardingPalette.ctaGradient)
                            .frame(width: 14, height: 14)
                            .transition(.scale)
                    }
                }

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text(option.title)
                            .font(.system(size: 17, weight: .heavy, design: .rounded))
                            .foregroundStyle(PremiumOnboardingPalette.textPrimary)
                        if let trial = option.trialText {
                            Text(trial.uppercased())
                                .font(.system(size: 9, weight: .black, design: .rounded))
                                .tracking(0.6)
                                .foregroundStyle(PremiumOnboardingPalette.goldSoft)
                        }
                    }
                    Text(option.detail)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(PremiumOnboardingPalette.textSecondary)
                }

                Spacer()

                Text(option.price)
                    .font(.system(size: 17, weight: .heavy, design: .rounded))
                    .foregroundStyle(PremiumOnboardingPalette.textPrimary)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: compact ? 60 : 68)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(isSelected ? PremiumOnboardingPalette.gold.opacity(0.14) : Color.white.opacity(0.04))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(
                        isSelected ? PremiumOnboardingPalette.goldSoft.opacity(0.8) : PremiumOnboardingPalette.border,
                        lineWidth: isSelected ? 1.5 : 1
                    )
            )
            .overlay(alignment: .topTrailing) {
                if let badge = option.badge {
                    Text(badge)
                        .font(.system(size: 10, weight: .black, design: .rounded))
                        .tracking(0.8)
                        .foregroundStyle(PremiumOnboardingPalette.background)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(PremiumOnboardingPalette.ctaGradient, in: Capsule())
                        .offset(x: -14, y: -9)
                }
            }
            .scaleEffect(isSelected ? 1.0 : 0.985)
        }
        .buttonStyle(EntryOnboardingTactileButtonStyle())
        .accessibilityLabel("\(option.title) plan, \(option.price), \(option.detail)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Buttons

struct ActivationGoldButton: View {
    let title: String
    var symbol: String? = nil
    var isBusy = false
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shimmer = false
    @State private var breathe = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                if isBusy {
                    SwiftUI.ProgressView()
                        .tint(PremiumOnboardingPalette.background)
                } else {
                    Text(title)
                    if let symbol {
                        Image(systemName: symbol)
                    }
                }
            }
            .font(.system(size: 18, weight: .heavy, design: .rounded))
            .foregroundStyle(PremiumOnboardingPalette.background)
            .frame(maxWidth: .infinity, minHeight: 60)
            .background(PremiumOnboardingPalette.ctaGradient, in: Capsule(style: .continuous))
            .overlay {
                GeometryReader { geometry in
                    LinearGradient(colors: [.clear, .white.opacity(0.55), .clear], startPoint: .top, endPoint: .bottom)
                        .frame(width: 70)
                        .rotationEffect(.degrees(18))
                        .offset(x: shimmer ? geometry.size.width + 80 : -110)
                }
                .clipShape(Capsule(style: .continuous))
                .allowsHitTesting(false)
            }
            .shadow(color: PremiumOnboardingPalette.gold.opacity(breathe ? 0.55 : 0.30), radius: breathe ? 28 : 16, y: 10)
            .scaleEffect(breathe ? 1.012 : 1)
        }
        .buttonStyle(EntryOnboardingTactileButtonStyle())
        .disabled(isBusy)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.linear(duration: 1.6).delay(0.4).repeatForever(autoreverses: false)) {
                shimmer = true
            }
            withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) {
                breathe = true
            }
        }
    }
}

/// A close button that fades in after a short delay so the offer gets a moment,
/// while the user can always leave the paywall.
struct DelayedCloseButton: View {
    var delay: Double = 3
    let action: () -> Void

    @State private var visible = false

    var body: some View {
        Button {
            AIscendHaptics.lightTap()
            action()
        } label: {
            Image(systemName: "xmark")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Color.white.opacity(0.7))
                .frame(width: 36, height: 36)
                .background(Color.white.opacity(0.08), in: Circle())
                .frame(width: 44, height: 44)
        }
        .buttonStyle(.plain)
        .opacity(visible ? 1 : 0)
        .allowsHitTesting(visible)
        .accessibilityLabel("Close")
        .accessibilityHidden(!visible)
        .task {
            try? await Task.sleep(for: .seconds(delay))
            withAnimation(.easeIn(duration: 0.4)) {
                visible = true
            }
        }
    }
}

struct ActivationLegalFooter: View {
    let onRestore: () -> Void

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 18) {
                Button("Restore", action: onRestore)
                Link("Terms", destination: URL(string: "https://aiscend.co.uk/privacy/terms")!)
                Link("Privacy", destination: URL(string: "https://aiscend.co.uk/privacy")!)
            }
            .font(.system(size: 12, weight: .bold, design: .rounded))
            .foregroundStyle(PremiumOnboardingPalette.textMuted)
            .buttonStyle(.plain)

            Text("Cancel anytime in Settings. Renews automatically unless cancelled.")
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(PremiumOnboardingPalette.textMuted.opacity(0.8))
                .multilineTextAlignment(.center)
        }
    }
}

// MARK: - Atmosphere & motion

struct ActivationGoldBackdrop: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drift = false

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [PremiumOnboardingPalette.background, PremiumOnboardingPalette.backgroundSecondary, AIscendTheme.Colors.canvasBottom],
                startPoint: .top,
                endPoint: .bottom
            )

            RadialGradient(
                colors: [PremiumOnboardingPalette.amberGlow, .clear],
                center: .top,
                startRadius: 10,
                endRadius: 380
            )
            // Wider than the screen so the sideways drift never shows the layer's edge.
            .padding(.horizontal, -80)
            .offset(x: drift ? 60 : -60, y: -160)

            RadialGradient(
                colors: [PremiumOnboardingPalette.gold.opacity(0.16), .clear],
                center: .bottom,
                startRadius: 10,
                endRadius: 420
            )
            .padding(.horizontal, -80)
            .offset(x: drift ? -50 : 50, y: 260)
            .scaleEffect(drift ? 1.1 : 0.95)

            ActivationSparkleField(tint: PremiumOnboardingPalette.goldSoft)
                .opacity(0.8)
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 6).repeatForever(autoreverses: true)) {
                drift = true
            }
        }
    }
}

/// Slow rising particle field drawn with Canvas so it stays cheap.
struct ActivationSparkleField: View {
    var tint: Color = .white
    var count = 36

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion)) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate
            Canvas { context, size in
                for index in 0..<count {
                    let seed = Double(index) * 12.9898
                    let x = (sin(seed) * 43758.5453).truncatingRemainder(dividingBy: 1)
                    let speed = 0.015 + abs(cos(seed)) * 0.03
                    let progress = (time * speed + abs(x)).truncatingRemainder(dividingBy: 1)
                    let px = abs(x) * size.width + sin(time * 0.6 + seed) * 12
                    let py = size.height * (1 - progress)
                    let radius = 0.8 + abs(sin(seed * 3)) * 1.8
                    let alpha = sin(progress * .pi) * (0.25 + abs(sin(seed * 7)) * 0.5)
                    let rect = CGRect(x: px, y: py, width: radius * 2, height: radius * 2)
                    context.fill(Path(ellipseIn: rect), with: .color(tint.opacity(alpha)))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// One-shot confetti/particle burst from the centre.
struct ActivationBurst: View {
    let trigger: Bool
    var colors: [Color] = [PremiumOnboardingPalette.goldSoft, PremiumOnboardingPalette.gold, .white]

    var body: some View {
        ZStack {
            ForEach(0..<24, id: \.self) { index in
                let angle = Double(index) / 24 * 2 * .pi
                let distance: CGFloat = index.isMultiple(of: 2) ? 150 : 105
                Capsule()
                    .fill(colors[index % colors.count])
                    .frame(width: 4, height: index.isMultiple(of: 3) ? 12 : 7)
                    .rotationEffect(.radians(angle + .pi / 2))
                    .offset(
                        x: trigger ? cos(angle) * distance : 0,
                        y: trigger ? sin(angle) * distance : 0
                    )
                    .opacity(trigger ? 0 : 1)
                    .scaleEffect(trigger ? 1 : 0.2)
                    .animation(.easeOut(duration: 1.1).delay(Double(index % 4) * 0.03), value: trigger)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

extension View {
    /// Staggered spring reveal used across the funnel.
    func activationReveal(_ visible: Bool, index: Int = 0, reduceMotion: Bool = false) -> some View {
        opacity(visible ? 1 : 0)
            .offset(y: visible || reduceMotion ? 0 : 18)
            .scaleEffect(visible || reduceMotion ? 1 : 0.97)
            .animation(
                reduceMotion ? nil : .spring(response: 0.55, dampingFraction: 0.8).delay(Double(index) * 0.08),
                value: visible
            )
    }
}

struct ActivationProBadge: View {
    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "crown.fill")
                .font(.system(size: 10, weight: .black))
            Text("PRO")
                .font(.system(size: 11, weight: .black, design: .rounded))
                .tracking(1.2)
        }
        .foregroundStyle(PremiumOnboardingPalette.background)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(PremiumOnboardingPalette.ctaGradient, in: Capsule())
        .shadow(color: PremiumOnboardingPalette.gold.opacity(0.5), radius: 10)
    }
}

// MARK: - Ascent curve chart

/// Animated "current → potential" growth curve used on the report unlock
/// and in the onboarding paywall.
struct ActivationAscentCurve: View {
    let current: Double
    let potential: Double
    var progress: Double = 1
    var tint: Color = PremiumOnboardingPalette.goldSoft
    var labels = true

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let low = max(0, min(current, potential) - 12)
            let high = min(100, max(current, potential) + 4)
            let span = max(high - low, 1)
            let startY = size.height * (1 - (current - low) / span)
            let endY = size.height * (1 - (potential - low) / span)

            ZStack(alignment: .topLeading) {
                // grid
                Path { path in
                    for row in 1..<4 {
                        let y = size.height * CGFloat(row) / 4
                        path.move(to: CGPoint(x: 0, y: y))
                        path.addLine(to: CGPoint(x: size.width, y: y))
                    }
                }
                .stroke(Color.white.opacity(0.06), style: StrokeStyle(lineWidth: 1, dash: [4, 6]))

                // fill
                curvePath(size: size, startY: startY, endY: endY, closed: true)
                    .fill(LinearGradient(colors: [tint.opacity(0.35), .clear], startPoint: .top, endPoint: .bottom))
                    .mask(
                        Rectangle()
                            .frame(width: size.width * progress)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    )

                // line
                curvePath(size: size, startY: startY, endY: endY, closed: false)
                    .trim(from: 0, to: progress)
                    .stroke(
                        LinearGradient(colors: [Color.white.opacity(0.6), tint], startPoint: .leading, endPoint: .trailing),
                        style: StrokeStyle(lineWidth: 3.5, lineCap: .round)
                    )
                    .shadow(color: tint.opacity(0.6), radius: 8)

                Circle()
                    .fill(Color.white)
                    .frame(width: 10, height: 10)
                    .position(x: 0, y: startY)

                Circle()
                    .fill(tint)
                    .frame(width: 14, height: 14)
                    .overlay(Circle().stroke(Color.white, lineWidth: 2))
                    .shadow(color: tint, radius: 10)
                    .position(x: size.width, y: endY)
                    .opacity(progress >= 0.98 ? 1 : 0)

                if labels {
                    Text("Now \(Int(current.rounded()))")
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .foregroundStyle(Color.white.opacity(0.75))
                        .position(x: 30, y: min(size.height - 8, startY + 18))

                    Text("Potential \(Int(potential.rounded()))")
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .foregroundStyle(tint)
                        .position(x: size.width - 62, y: max(10, endY - 18))
                        .opacity(progress >= 0.98 ? 1 : 0)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Projected growth from \(Int(current.rounded())) to \(Int(potential.rounded()))")
    }

    private func curvePath(size: CGSize, startY: CGFloat, endY: CGFloat, closed: Bool) -> Path {
        Path { path in
            path.move(to: CGPoint(x: 0, y: startY))
            path.addCurve(
                to: CGPoint(x: size.width, y: endY),
                control1: CGPoint(x: size.width * 0.45, y: startY),
                control2: CGPoint(x: size.width * 0.55, y: endY)
            )
            if closed {
                path.addLine(to: CGPoint(x: size.width, y: size.height))
                path.addLine(to: CGPoint(x: 0, y: size.height))
                path.closeSubpath()
            }
        }
    }
}

/// Counts a number up from zero.
struct ActivationCountingText: View, Animatable {
    var value: Double
    var font: Font
    var color: Color

    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View {
        Text("\(Int(value.rounded()))")
            .font(font)
            .monospacedDigit()
            .foregroundStyle(color)
    }
}

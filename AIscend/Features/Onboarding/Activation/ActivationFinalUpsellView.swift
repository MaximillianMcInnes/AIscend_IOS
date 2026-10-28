//
//  ActivationFinalUpsellView.swift
//  AIscend
//
//  Upsell #3: the celebratory "your ascent starts now" screen shown once the
//  first scan + results are done, with one last Pro offer before the app.
//

import SwiftUI

struct ActivationFinalUpsellView: View {
    let firstName: String?
    let onPurchased: () -> Void
    let onContinueFree: () -> Void

    private let placement = "activation_final"

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var premium = PremiumAccessManager.shared
    @State private var record: PersistedScanRecord?
    @State private var visible = false
    @State private var burst = false
    @State private var orbit = false
    @State private var selectedProductID = StoreProductID.defaultPaywallSelection.rawValue
    @State private var isPurchasing = false
    @State private var didFinish = false

    private var overall: Double? { record?.overallScoreValue }
    private var potential: Double? { record?.potentialScoreValue }

    private var gap: Int? {
        guard let overall, let potential, potential > overall else { return nil }
        return Int((potential - overall).rounded())
    }

    private var title: String {
        let name = firstName?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let name, !name.isEmpty { return "\(name), your ascent starts now" }
        return "Your ascent starts now"
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                ActivationGoldBackdrop()

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 22) {
                        HStack {
                            Spacer()
                            DelayedCloseButton(delay: 3) {
                                ActivationUpsellAnalytics.dismissed(placement)
                                onContinueFree()
                            }
                        }

                        hero
                            .frame(height: 210)

                        VStack(spacing: 10) {
                            Text(record.map { "\($0.tierTitle.uppercased()) TIER" } ?? "BASELINE LOCKED IN")
                                .font(.system(size: 12, weight: .black, design: .rounded))
                                .tracking(2)
                                .foregroundStyle(PremiumOnboardingPalette.goldSoft)
                            Text(title)
                                .font(.system(size: 31, weight: .heavy, design: .rounded))
                                .foregroundStyle(PremiumOnboardingPalette.textPrimary)
                                .multilineTextAlignment(.center)
                                .accessibilityAddTraits(.isHeader)
                            Text(gap.map { "You have +\($0) points of potential waiting. Pro gives you the exact plan to close the gap." }
                                 ?? "Pro gives you the exact plan to reach your potential.")
                                .font(.system(size: 16, weight: .semibold, design: .rounded))
                                .foregroundStyle(PremiumOnboardingPalette.textSecondary)
                                .multilineTextAlignment(.center)
                        }
                        .activationReveal(visible, index: 1, reduceMotion: reduceMotion)

                        if let overall, let potential {
                            PremiumGlassCard(emphasis: true) {
                                ActivationAscentCurve(current: overall, potential: max(potential, overall), progress: visible ? 1 : 0)
                                    .frame(height: 120)
                                    .animation(reduceMotion ? nil : .easeInOut(duration: 1.4).delay(0.5), value: visible)
                            }
                            .activationReveal(visible, index: 2, reduceMotion: reduceMotion)
                        }

                        VStack(spacing: 8) {
                            perk("Full facial report unlocked")
                            perk("Glow-up plan built from this scan")
                            perk("Unlimited rescans + AI coach")
                        }
                        .activationReveal(visible, index: 3, reduceMotion: reduceMotion)

                        ActivationPlanPicker(selection: $selectedProductID, compact: true)
                            .activationReveal(visible, index: 4, reduceMotion: reduceMotion)

                        VStack(spacing: 12) {
                            ActivationGoldButton(title: "Unlock Pro & ascend", symbol: "crown.fill", isBusy: isPurchasing, action: purchase)
                                .accessibilityIdentifier("activation-final-purchase")

                            Button {
                                AIscendHaptics.lightTap()
                                ActivationUpsellAnalytics.dismissed(placement)
                                onContinueFree()
                            } label: {
                                Text("Continue with free")
                                    .font(.system(size: 15, weight: .bold, design: .rounded))
                                    .foregroundStyle(PremiumOnboardingPalette.textMuted)
                                    .frame(maxWidth: .infinity, minHeight: 44)
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("activation-final-continue-free")

                            ActivationLegalFooter {
                                Task { if await ActivationPurchase.restore() { finishPurchased() } }
                            }
                        }
                        .activationReveal(visible, index: 5, reduceMotion: reduceMotion)
                    }
                    .padding(.horizontal, 22)
                    .padding(.top, max(geometry.safeAreaInsets.top, 10))
                    .padding(.bottom, max(geometry.safeAreaInsets.bottom, 18))
                }
            }
        }
        .preferredColorScheme(.dark)
        .accessibilityIdentifier("activation-final-upsell")
        .task {
            record = await ScanResultsRepository().loadLatestPersistedResult()
        }
        .onAppear {
            ActivationUpsellAnalytics.shown(placement)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                visible = true
                burst = true
                AIscendHaptics.success()
            }
            guard !reduceMotion else { return }
            withAnimation(.linear(duration: 14).repeatForever(autoreverses: false)) {
                orbit = true
            }
        }
        .onChange(of: premium.isPremium) { _, isPremium in
            if isPremium { finishPurchased() }
        }
    }

    private var hero: some View {
        ZStack {
            Circle()
                .fill(PremiumOnboardingPalette.gold.opacity(0.22))
                .frame(width: 190, height: 190)
                .blur(radius: 34)

            ForEach(0..<3, id: \.self) { ring in
                Circle()
                    .stroke(PremiumOnboardingPalette.goldSoft.opacity(0.25 - Double(ring) * 0.06), style: StrokeStyle(lineWidth: 1, dash: [2, 7]))
                    .frame(width: 140 + CGFloat(ring) * 40, height: 140 + CGFloat(ring) * 40)
                    .rotationEffect(.degrees(orbit ? (ring.isMultiple(of: 2) ? 360 : -360) : 0))
            }

            VStack(spacing: 0) {
                if let overall {
                    ActivationCountingText(
                        value: visible ? overall : 0,
                        font: .system(size: 60, weight: .heavy, design: .rounded),
                        color: PremiumOnboardingPalette.textPrimary
                    )
                    .animation(reduceMotion ? nil : .easeOut(duration: 1.2), value: visible)
                    Text("YOUR SCORE")
                        .font(.system(size: 10, weight: .black, design: .rounded))
                        .tracking(1.4)
                        .foregroundStyle(PremiumOnboardingPalette.goldSoft)
                } else {
                    Image(systemName: "crown.fill")
                        .font(.system(size: 60, weight: .bold))
                        .foregroundStyle(PremiumOnboardingPalette.accentGradient)
                }
            }
            .scaleEffect(visible ? 1 : 0.5)
            .animation(reduceMotion ? nil : .spring(response: 0.6, dampingFraction: 0.6), value: visible)

            ActivationBurst(trigger: burst)
        }
        .accessibilityElement(children: .combine)
    }

    private func perk(_ text: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(PremiumOnboardingPalette.goldSoft)
            Text(text)
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(PremiumOnboardingPalette.textPrimary)
            Spacer()
        }
    }

    private func finishPurchased() {
        guard !didFinish else { return }
        didFinish = true
        onPurchased()
    }

    private func purchase() {
        guard !isPurchasing else { return }
        isPurchasing = true
        Task {
            let success = await ActivationPurchase.buy(selectedProductID, placement: placement)
            isPurchasing = false
            if success { finishPurchased() }
        }
    }
}

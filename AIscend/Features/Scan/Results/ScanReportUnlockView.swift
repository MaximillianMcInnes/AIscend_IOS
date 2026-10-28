//
//  ScanReportUnlockView.swift
//  AIscend
//
//  Upsell #2: shown to free users after a fresh scan, before the results.
//  The real overall score, potential and ascent curve are visible; every
//  breakdown is blurred and locked behind Pro.
//

import SwiftUI

struct ScanReportUnlockView: View {
    let record: PersistedScanRecord
    let onUnlocked: () -> Void
    let onSeeFreeResults: () -> Void

    private let placement = "onboarding_result_reveal"

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var premium = PremiumAccessManager.shared
    @State private var visible = false
    @State private var showsPlans = false
    @State private var selectedProductID = StoreProductID.defaultPaywallSelection.rawValue
    @State private var isPurchasing = false
    @State private var didFinish = false

    private var overall: Double { record.overallScore }
    private var potential: Double { max(record.potentialScoreValue ?? overall, overall) }

    private var lockedInsightCount: Int {
        let result = record.payload.result
        let count = result.frontProfile.allMetrics.count + result.sideProfile.allMetrics.count + result.ratioRankings.count
        return count > 6 ? count : 12
    }

    private let lockedTiles: [(String, String)] = [
        ("Jawline", "square.bottomhalf.filled"),
        ("Eye area", "eye.fill"),
        ("Side profile", "person.crop.circle"),
        ("Skin", "drop.fill"),
        ("Facial ratios", "ruler.fill"),
        ("Colour analysis", "paintpalette.fill")
    ]

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                ActivationGoldBackdrop()

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 20) {
                        HStack {
                            Text("YOUR REPORT IS READY")
                                .font(.system(size: 12, weight: .black, design: .rounded))
                                .tracking(1.8)
                                .foregroundStyle(PremiumOnboardingPalette.goldSoft)
                            Spacer()
                            DelayedCloseButton(delay: 3, action: seeFree)
                        }

                        scoreHero
                            .activationReveal(visible, index: 0, reduceMotion: reduceMotion)

                        curveCard
                            .activationReveal(visible, index: 1, reduceMotion: reduceMotion)

                        lockedGrid
                            .activationReveal(visible, index: 2, reduceMotion: reduceMotion)

                        if showsPlans {
                            ActivationPlanPicker(selection: $selectedProductID)
                                .transition(.move(edge: .bottom).combined(with: .opacity))
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, max(geometry.safeAreaInsets.top, 10))
                    .padding(.bottom, 24)
                }
                .safeAreaInset(edge: .bottom) {
                    footer
                        .padding(.horizontal, 20)
                        .padding(.top, 12)
                        .padding(.bottom, max(geometry.safeAreaInsets.bottom, 14))
                        .background(
                            LinearGradient(colors: [.clear, .black.opacity(0.9)], startPoint: .top, endPoint: .center)
                                .ignoresSafeArea()
                        )
                }
            }
        }
        .preferredColorScheme(.dark)
        .accessibilityIdentifier("scan-report-unlock")
        .onAppear {
            ActivationUpsellAnalytics.shown(placement)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                visible = true
            }
        }
        .onChange(of: premium.isPremium) { _, isPremium in
            if isPremium { finishUnlocked() }
        }
    }

    // MARK: Sections

    private var scoreHero: some View {
        HStack(spacing: 14) {
            scoreColumn(title: "OVERALL", value: overall, tint: PremiumOnboardingPalette.textPrimary, ring: overall / 100)

            Image(systemName: "arrow.right")
                .font(.system(size: 18, weight: .black))
                .foregroundStyle(PremiumOnboardingPalette.goldSoft)
                .opacity(visible ? 1 : 0)
                .offset(x: visible ? 0 : -10)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.5).delay(0.9), value: visible)

            scoreColumn(title: "POTENTIAL", value: potential, tint: PremiumOnboardingPalette.goldSoft, ring: potential / 100)
        }
        .frame(maxWidth: .infinity)
        .overlay(alignment: .bottom) {
            Text("Top \(record.percentile)% · \(record.tierTitle) tier")
                .font(.system(size: 13, weight: .heavy, design: .rounded))
                .foregroundStyle(PremiumOnboardingPalette.textSecondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Color.white.opacity(0.06), in: Capsule())
                .offset(y: 34)
        }
        .padding(.bottom, 34)
    }

    private func scoreColumn(title: String, value: Double, tint: Color, ring: Double) -> some View {
        VStack(spacing: 8) {
            ZStack {
                Circle().stroke(Color.white.opacity(0.08), lineWidth: 9)
                Circle()
                    .trim(from: 0, to: visible ? min(max(ring, 0), 1) : 0)
                    .stroke(
                        title == "POTENTIAL" ? AnyShapeStyle(PremiumOnboardingPalette.accentGradient) : AnyShapeStyle(Color.white.opacity(0.85)),
                        style: StrokeStyle(lineWidth: 9, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .shadow(color: tint.opacity(0.5), radius: 8)
                    .animation(reduceMotion ? nil : .easeOut(duration: 1.3).delay(title == "POTENTIAL" ? 0.8 : 0.2), value: visible)

                ActivationCountingText(
                    value: visible ? value : 0,
                    font: .system(size: 40, weight: .heavy, design: .rounded),
                    color: tint
                )
                .animation(reduceMotion ? nil : .easeOut(duration: 1.3).delay(title == "POTENTIAL" ? 0.8 : 0.2), value: visible)
            }
            .frame(width: 128, height: 128)

            Text(title)
                .font(.system(size: 11, weight: .black, design: .rounded))
                .tracking(1.4)
                .foregroundStyle(PremiumOnboardingPalette.textMuted)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title.capitalized) score \(Int(value.rounded()))")
    }

    private var curveCard: some View {
        PremiumGlassCard(emphasis: true) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Your ascent curve")
                        .font(.system(size: 16, weight: .heavy, design: .rounded))
                        .foregroundStyle(PremiumOnboardingPalette.textPrimary)
                    Spacer()
                    Text("+\(Int((potential - overall).rounded())) pts")
                        .font(.system(size: 14, weight: .heavy, design: .rounded))
                        .foregroundStyle(PremiumOnboardingPalette.goldSoft)
                }
                ActivationAscentCurve(current: overall, potential: potential, progress: visible ? 1 : 0)
                    .frame(height: 140)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 1.6).delay(1.1), value: visible)
                Text("The full report shows exactly which features hold you back and how to close the gap.")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(PremiumOnboardingPalette.textSecondary)
            }
        }
    }

    private var lockedGrid: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "lock.fill")
                Text("\(lockedInsightCount) more insights locked")
            }
            .font(.system(size: 15, weight: .heavy, design: .rounded))
            .foregroundStyle(PremiumOnboardingPalette.textPrimary)

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(Array(lockedTiles.enumerated()), id: \.offset) { index, tile in
                    lockedTile(title: tile.0, symbol: tile.1, seed: index)
                }
            }
        }
    }

    private func lockedTile(title: String, symbol: String, seed: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: symbol)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(PremiumOnboardingPalette.goldSoft)
                Text(title)
                    .font(.system(size: 13, weight: .heavy, design: .rounded))
                    .foregroundStyle(PremiumOnboardingPalette.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }

            ZStack {
                // Placeholder content: never real values, so nothing leaks through the blur.
                HStack(alignment: .bottom, spacing: 6) {
                    Text("\(70 + (seed * 7) % 20)")
                        .font(.system(size: 30, weight: .heavy, design: .rounded))
                        .foregroundStyle(PremiumOnboardingPalette.textPrimary)
                    Capsule()
                        .fill(PremiumOnboardingPalette.accentGradient)
                        .frame(height: 6)
                        .padding(.bottom, 10)
                }
                .blur(radius: 9)
                .accessibilityHidden(true)

                Image(systemName: "lock.fill")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(PremiumOnboardingPalette.goldSoft)
                    .padding(9)
                    .background(PremiumOnboardingPalette.background.opacity(0.7), in: Circle())
            }
            .frame(maxWidth: .infinity, minHeight: 44)
        }
        .padding(14)
        .background(PremiumOnboardingPalette.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(PremiumOnboardingPalette.border))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title), locked. Pro only.")
        .onTapGesture {
            AIscendHaptics.lightTap()
            revealPlans()
        }
    }

    private var footer: some View {
        VStack(spacing: 10) {
            ActivationGoldButton(
                title: showsPlans ? "Unlock full report" : "Unlock full report to ascend",
                symbol: "lock.open.fill",
                isBusy: isPurchasing
            ) {
                showsPlans ? purchase() : revealPlans()
            }
            .accessibilityIdentifier("scan-report-unlock-purchase")

            Button(action: seeFree) {
                Text("See my free results")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(PremiumOnboardingPalette.textMuted)
                    .frame(maxWidth: .infinity, minHeight: 40)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("scan-report-unlock-free")

            if showsPlans {
                ActivationLegalFooter {
                    Task { if await ActivationPurchase.restore() { finishUnlocked() } }
                }
            }
        }
    }

    // MARK: Actions

    private func revealPlans() {
        guard !showsPlans else { return }
        ActivationUpsellAnalytics.step(placement, step: 1)
        withAnimation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.85)) {
            showsPlans = true
        }
    }

    private func seeFree() {
        ActivationUpsellAnalytics.dismissed(placement)
        onSeeFreeResults()
    }

    private func finishUnlocked() {
        guard !didFinish else { return }
        didFinish = true
        onUnlocked()
    }

    private func purchase() {
        guard !isPurchasing else { return }
        isPurchasing = true
        Task {
            let success = await ActivationPurchase.buy(selectedProductID, placement: placement)
            isPurchasing = false
            if success { finishUnlocked() }
        }
    }
}

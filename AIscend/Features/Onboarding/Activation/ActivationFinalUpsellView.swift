//
//  ActivationFinalUpsellView.swift
//  AIscend
//
//  Upsell #3: the celebratory "your ascent starts now" screen shown once the
//  first scan + results are done, with one last Pro offer before the app.
//  Entrance: the score counts up, Cendi celebrates as it lands, then the
//  now → potential curve draws. Reduce Motion shows the finished state.
//

import SwiftUI

struct ActivationFinalUpsellView: View {
    let firstName: String?
    let onPurchased: () -> Void
    let onContinueFree: () -> Void
    /// DEBUG previews pass a record instead of loading the latest scan.
    var previewRecord: PersistedScanRecord?

    private let placement = "activation_final"

    /// Tier names and where each starts. Thresholds mirror `PersistedScanRecord.tierTitle`.
    private static let tiers: [(name: String, start: Int)] = [
        ("Foundation", 0), ("Ascent", 62), ("Prime", 70), ("Sovereign", 80)
    ]

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var premium = PremiumAccessManager.shared
    @State private var record: PersistedScanRecord?
    @State private var visible = false
    @State private var shownScore: Double = 0
    @State private var landed = false
    @State private var curveProgress: Double = 0
    @State private var orbit = false
    @State private var cendiEvent: CendiEvent?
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

    private var tierIndex: Int? {
        guard let record else { return nil }
        return Self.tiers.firstIndex { $0.name == record.tierTitle }
    }

    private var tierLine: String {
        guard let tierIndex else { return "This scan is your baseline. Every rescan is measured against it." }
        let position = "Tier \(tierIndex + 1) of \(Self.tiers.count)."
        guard tierIndex + 1 < Self.tiers.count else { return "\(position) The top tier, so now it’s about holding it." }
        let next = Self.tiers[tierIndex + 1]
        return "\(position) Your base is set, and \(next.name) starts at \(next.start)."
    }

    private var cendiLine: String {
        guard let overall else { return "This scan is your starting line. Pro shows you exactly what to work on first." }
        let score = Int(overall.rounded())
        if let gap {
            return "\(score) is your starting line. I spotted +\(gap) points of potential in this scan, and Pro shows you exactly where."
        }
        return "\(score) is your starting line. Pro shows you exactly what to work on first."
    }

    var body: some View {
        ZStack(alignment: .top) {
            ActivationGoldBackdrop()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    hero
                        .frame(height: 158)
                        .frame(maxWidth: .infinity)
                        .overlay(alignment: .topTrailing) {
                            DelayedCloseButton(delay: 3) {
                                ActivationUpsellAnalytics.dismissed(placement)
                                onContinueFree()
                            }
                        }

                    tierBlock
                        .activationReveal(visible, index: 1, reduceMotion: reduceMotion)

                    Text(title)
                        .font(.system(size: 28, weight: .heavy, design: .rounded))
                        .foregroundStyle(PremiumOnboardingPalette.textPrimary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                        .activationReveal(visible, index: 2, reduceMotion: reduceMotion)

                    HStack(alignment: .center, spacing: 6) {
                        CendiView(mood: landed ? .celebrating : .happy, size: 70, event: cendiEvent)
                        CendiBubble(text: cendiLine, tint: PremiumOnboardingPalette.goldSoft, fontSize: 14)
                    }
                    .activationReveal(visible, index: 3, reduceMotion: reduceMotion)

                    if let overall, let potential {
                        PremiumGlassCard(emphasis: true) {
                            VStack(alignment: .leading, spacing: 8) {
                                ActivationAscentCurve(current: overall, potential: max(potential, overall), progress: curveProgress)
                                    .frame(height: 86)
                                Text("Potential is an estimate from your scan, not a guarantee.")
                                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                                    .foregroundStyle(PremiumOnboardingPalette.textMuted)
                            }
                        }
                        .activationReveal(visible, index: 4, reduceMotion: reduceMotion)
                    }

                    VStack(spacing: 10) {
                        gain("viewfinder", gap.map { "See where your +\($0) points are hiding" } ?? "See every score in your full report")
                        gain("wand.and.stars", "A glow-up plan aimed at your weakest areas")
                        gain("chart.line.uptrend.xyaxis", "Rescan anytime and watch your score move")
                        gain("bubble.left.and.text.bubble.right", "Me as your coach, whenever you need me")
                    }
                    .activationReveal(visible, index: 5, reduceMotion: reduceMotion)

                    ActivationPlanPicker(selection: $selectedProductID, compact: true)
                        .activationReveal(visible, index: 6, reduceMotion: reduceMotion)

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
                    .activationReveal(visible, index: 7, reduceMotion: reduceMotion)
                }
                .padding(.horizontal, 22)
                .padding(.top, 8)
                .padding(.bottom, 18)
            }

            AIscendStatusBarScrim()
                .allowsHitTesting(false)
        }
        .preferredColorScheme(.dark)
        .accessibilityIdentifier("activation-final-upsell")
        .task {
            if let previewRecord {
                record = previewRecord
            } else {
                record = await ScanResultsRepository().loadLatestPersistedResult()
            }
            await playEntrance()
        }
        .onAppear {
            ActivationUpsellAnalytics.shown(placement)
            withAnimation(reduceMotion ? nil : .default) { visible = true }
            guard !reduceMotion else { return }
            withAnimation(.linear(duration: 14).repeatForever(autoreverses: false)) {
                orbit = true
            }
        }
        .onChange(of: premium.isPremium) { _, isPremium in
            if isPremium { finishPurchased() }
        }
    }

    /// Count up → land (burst, haptic, Cendi celebrates) → draw the curve.
    /// Runs in the view's `.task`, so leaving the screen cancels it.
    private func playEntrance() async {
        let target = overall ?? 0
        guard !reduceMotion else {
            shownScore = target
            landed = true
            curveProgress = 1
            return
        }
        withAnimation(.easeOut(duration: 1.3)) { shownScore = target }
        try? await Task.sleep(for: .milliseconds(1300))
        guard !Task.isCancelled else { return }
        withAnimation(.spring(response: 0.45, dampingFraction: 0.6)) { landed = true }
        AIscendHaptics.success()
        cendiEvent = CendiEvent(.routineComplete)
        try? await Task.sleep(for: .milliseconds(250))
        guard !Task.isCancelled else { return }
        withAnimation(.easeInOut(duration: 1.4)) { curveProgress = 1 }
    }

    private var hero: some View {
        ZStack {
            Circle()
                .fill(PremiumOnboardingPalette.gold.opacity(landed ? 0.3 : 0.16))
                .frame(width: 170, height: 170)
                .blur(radius: 34)

            ForEach(0..<3, id: \.self) { ring in
                Circle()
                    .stroke(PremiumOnboardingPalette.goldSoft.opacity(0.25 - Double(ring) * 0.06), style: StrokeStyle(lineWidth: 1, dash: [2, 7]))
                    .frame(width: 118 + CGFloat(ring) * 34, height: 118 + CGFloat(ring) * 34)
                    .rotationEffect(.degrees(orbit ? (ring.isMultiple(of: 2) ? 360 : -360) : 0))
            }

            VStack(spacing: 0) {
                if overall != nil {
                    ActivationCountingText(
                        value: shownScore,
                        font: .system(size: 58, weight: .heavy, design: .rounded),
                        color: PremiumOnboardingPalette.textPrimary
                    )
                    .lineLimit(1)
                    .fixedSize()
                    Text("YOUR SCORE")
                        .font(.system(size: 10, weight: .black, design: .rounded))
                        .tracking(1.4)
                        .foregroundStyle(PremiumOnboardingPalette.goldSoft)
                } else {
                    Image(systemName: "crown.fill")
                        .font(.system(size: 56, weight: .bold))
                        .foregroundStyle(PremiumOnboardingPalette.accentGradient)
                }
            }
            .scaleEffect(landed || reduceMotion ? 1 : 0.9)

            ActivationBurst(trigger: landed && !reduceMotion)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(overall.map { "Your score, \(Int($0.rounded()))" } ?? "Baseline locked in")
    }

    private var tierBlock: some View {
        VStack(spacing: 8) {
            Text(record.map { "\($0.tierTitle.uppercased()) TIER" } ?? "BASELINE LOCKED IN")
                .font(.system(size: 12, weight: .black, design: .rounded))
                .tracking(2)
                .foregroundStyle(PremiumOnboardingPalette.goldSoft)

            if let tierIndex {
                HStack(spacing: 5) {
                    ForEach(Self.tiers.indices, id: \.self) { index in
                        Capsule()
                            .fill(index <= tierIndex ? AnyShapeStyle(PremiumOnboardingPalette.ctaGradient) : AnyShapeStyle(Color.white.opacity(0.12)))
                            .frame(width: index == tierIndex ? 44 : 30, height: 6)
                            .opacity(index == tierIndex && !landed ? 0.4 : 1)
                    }
                }
                .accessibilityHidden(true)
            }

            Text(tierLine)
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(PremiumOnboardingPalette.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private func gain(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(PremiumOnboardingPalette.goldSoft)
                .frame(width: 30, height: 30)
                .background(Circle().fill(PremiumOnboardingPalette.gold.opacity(0.16)))
            Text(text)
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(PremiumOnboardingPalette.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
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

#if DEBUG
/// `--skin-labs-push-preview` / `--final-upsell-preview`: open either post-scan closing screen directly.
struct PostScanClosingScreensPreview: View {
    var body: some View {
        if ProcessInfo.processInfo.arguments.contains("--skin-labs-push-preview") {
            ZStack {
                AIscendBackdrop()
                ScanSkinLabsPushView(onScanSkin: {}, onContinue: {})
            }
        } else {
            ActivationFinalUpsellView(
                firstName: "Max",
                onPurchased: {},
                onContinueFree: {},
                previewRecord: PersistedScanRecord(
                    payload: ScanPayload(scores: ScanScores(overall: 60, potential: 81)),
                    meta: PersistedScanRecord.previewFree.meta,
                    savedAt: nil
                )
            )
        }
    }
}
#endif

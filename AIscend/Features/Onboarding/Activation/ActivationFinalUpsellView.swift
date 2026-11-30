//
//  ActivationFinalUpsellView.swift
//  AIscend
//
//  Upsell #3: the "your ascent starts now" screen shown once the first scan +
//  results are done, with one last Pro offer before the app. Kept deliberately
//  calm: one promise from Cendi, the now → potential chart, the plans, one button.
//  Reduce Motion shows the finished chart.
//

import SwiftUI

struct ActivationFinalUpsellView: View {
    let firstName: String?
    let onPurchased: () -> Void
    let onContinueFree: () -> Void
    /// DEBUG previews pass a record instead of loading the latest scan.
    var previewRecord: PersistedScanRecord?

    private let placement = "activation_final"

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var premium = PremiumAccessManager.shared
    @State private var record: PersistedScanRecord?
    @State private var visible = false
    @State private var curveProgress: Double = 0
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

    /// The one promise on the screen.
    private var cendiLine: String {
        if let gap {
            return "I found +\(gap) points in your scan. Pro shows you exactly where, and builds the plan to get them."
        }
        return "Pro opens your full report and builds a plan from your face. I’ll coach you through it."
    }

    var body: some View {
        ZStack(alignment: .top) {
            ActivationGoldBackdrop()

            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    DelayedCloseButton(delay: 3) {
                        ActivationUpsellAnalytics.dismissed(placement)
                        onContinueFree()
                    }
                }
                .frame(height: 44)
                .padding(.horizontal, 22)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 20) {
                        Text(title)
                            .font(.system(size: 30, weight: .heavy, design: .rounded))
                            .foregroundStyle(PremiumOnboardingPalette.textPrimary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                            .activationReveal(visible, index: 0, reduceMotion: reduceMotion)

                        HStack(alignment: .center, spacing: 6) {
                            CendiView(mood: curveProgress >= 1 ? .celebrating : .happy, size: 72, event: cendiEvent)
                            CendiBubble(text: cendiLine, tint: PremiumOnboardingPalette.goldSoft, fontSize: 15)
                        }
                        .activationReveal(visible, index: 1, reduceMotion: reduceMotion)

                        if let overall, let potential, potential > overall {
                            PremiumGlassCard(emphasis: true) {
                                VStack(alignment: .leading, spacing: 8) {
                                    ActivationAscentCurve(current: overall, potential: potential, progress: curveProgress)
                                        .frame(height: 110)
                                    Text("Potential is an estimate from your scan, not a guarantee.")
                                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                                        .foregroundStyle(PremiumOnboardingPalette.textMuted)
                                }
                            }
                            .activationReveal(visible, index: 2, reduceMotion: reduceMotion)
                        }

                        ActivationPlanPicker(selection: $selectedProductID, compact: true)
                            .activationReveal(visible, index: 3, reduceMotion: reduceMotion)
                    }
                    .padding(.horizontal, 22)
                    .padding(.top, 4)
                    .padding(.bottom, 18)
                }

                VStack(spacing: 10) {
                    ActivationGoldButton(title: "Unlock Pro & ascend", symbol: "crown.fill", isBusy: isPurchasing, action: purchase)
                        .accessibilityIdentifier("activation-final-purchase")
                    ActivationLegalFooter {
                        Task { if await ActivationPurchase.restore() { finishPurchased() } }
                    }
                }
                .padding(.horizontal, 22)
                .padding(.top, 8)
                .padding(.bottom, 10)
                .activationReveal(visible, index: 4, reduceMotion: reduceMotion)
            }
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
        }
        .onChange(of: premium.isPremium) { _, isPremium in
            if isPremium { finishPurchased() }
        }
    }

    /// Draw the curve, then Cendi celebrates as it lands. Runs in `.task`, so leaving cancels it.
    private func playEntrance() async {
        guard !reduceMotion else {
            curveProgress = 1
            return
        }
        try? await Task.sleep(for: .milliseconds(450))
        guard !Task.isCancelled else { return }
        withAnimation(.easeInOut(duration: 1.4)) { curveProgress = 1 }
        try? await Task.sleep(for: .milliseconds(1400))
        guard !Task.isCancelled else { return }
        AIscendHaptics.success()
        cendiEvent = CendiEvent(.smallSuccess)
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

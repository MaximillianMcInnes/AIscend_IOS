//
//  ActivationPaywallFlowView.swift
//  AIscend
//
//  Upsell #1: an animated, multi-step onboarding paywall shown after the
//  free + premium feature tours and before the first scan.
//

import SwiftUI

struct ActivationPaywallFlowView: View {
    let firstName: String?
    let goalTitles: [String]
    let onPurchased: () -> Void
    let onDismiss: () -> Void

    private let placement = "post_sign_in_welcome"
    private let stepCount = 4

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var premium = PremiumAccessManager.shared
    @State private var step = 0
    @State private var visible = false
    @State private var selectedProductID = StoreProductID.defaultPaywallSelection.rawValue
    @State private var isPurchasing = false
    @State private var didFinish = false
    /// Set once the pitch ends (bought or closed): Cendi sets up the side profile before the scan opens.
    @State private var bridgeAfterPurchase: Bool?

    private var name: String? {
        let trimmed = firstName?.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed?.isEmpty == false ? trimmed : nil
    }

    var body: some View {
        if let purchased = bridgeAfterPurchase {
            CendiSideProfileBridgeView(firstName: name) {
                purchased ? onPurchased() : onDismiss()
            }
            .transition(.opacity)
        } else {
            pitch
        }
    }

    private var pitch: some View {
        GeometryReader { geometry in
            let compact = geometry.size.height < 760

            ZStack {
                ActivationGoldBackdrop()

                VStack(spacing: 0) {
                    header
                        .padding(.horizontal, 20)
                        .padding(.top, max(geometry.safeAreaInsets.top, 10))

                    ScrollView(showsIndicators: false) {
                        stepContent(compact: compact)
                            .id(step)
                            .transition(reduceMotion ? .opacity : .asymmetric(
                                insertion: .move(edge: .trailing).combined(with: .opacity),
                                removal: .move(edge: .leading).combined(with: .opacity)
                            ))
                            .padding(.horizontal, 22)
                            .padding(.top, compact ? 10 : 22)
                            .padding(.bottom, 20)
                    }

                    footer
                        .padding(.horizontal, 22)
                        .padding(.bottom, max(geometry.safeAreaInsets.bottom, 14))
                }
            }
        }
        .preferredColorScheme(.dark)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("activation-paywall")
        .onAppear {
            ActivationUpsellAnalytics.shown(placement)
            ActivationUpsellAnalytics.step(placement, step: 0)
            replayReveal()
        }
        .onChange(of: premium.isPremium) { _, isPremium in
            if isPremium { finishPurchased() }
        }
    }

    // MARK: Chrome

    private var header: some View {
        HStack(spacing: 12) {
            HStack(spacing: 6) {
                ForEach(0..<stepCount, id: \.self) { index in
                    Capsule()
                        .fill(index <= step ? AnyShapeStyle(PremiumOnboardingPalette.accentGradient) : AnyShapeStyle(Color.white.opacity(0.12)))
                        .frame(height: 5)
                        .shadow(color: index == step ? PremiumOnboardingPalette.gold.opacity(0.7) : .clear, radius: 6)
                }
            }
            .animation(.spring(response: 0.45, dampingFraction: 0.8), value: step)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Step \(step + 1) of \(stepCount)")

            DelayedCloseButton(delay: 3) {
                ActivationUpsellAnalytics.dismissed(placement)
                showBridge(purchased: false)
            }
            .accessibilityIdentifier("activation-paywall-close")
        }
        .frame(height: 44)
    }

    @ViewBuilder
    private var footer: some View {
        VStack(spacing: 10) {
            if step < stepCount - 1 {
                ActivationGoldButton(title: step == 0 ? "Show me how" : "Continue", symbol: "arrow.right") {
                    EntryOnboardingHaptics.advance()
                    go(to: step + 1)
                }
                .accessibilityIdentifier("activation-paywall-next")
            } else {
                ActivationGoldButton(title: "Start my ascent", symbol: "crown.fill", isBusy: isPurchasing, action: purchase)
                    .accessibilityIdentifier("activation-paywall-purchase")
                ActivationLegalFooter {
                    Task { if await ActivationPurchase.restore() { finishPurchased() } }
                }
            }
        }
    }

    @ViewBuilder
    private func stepContent(compact: Bool) -> some View {
        switch step {
        case 0: PlanReadyStep(name: name, goals: goalTitles, memory: memory, outcomeGoals: outcomeGoals, visible: visible, reduceMotion: reduceMotion)
        case 1:
            VStack(spacing: 18) {
                ActivationCendiSays(
                    line: "Free shows you the score. Pro is where I actually coach you, with your scan in hand.",
                    act: .journey(.takingNotes),
                    id: "comparison"
                )
                ComparisonStep(visible: visible, reduceMotion: reduceMotion)
            }
        case 2:
            VStack(spacing: 18) {
                ActivationCendiSays(
                    line: memory.dailyMinutes.map { "\($0) minutes a day is all I need. I’ll keep the steps small so you keep showing up." }
                        ?? "I’ll keep the steps small so you keep showing up. That’s what compounds.",
                    act: .acknowledge,
                    id: "outcome"
                )
                OutcomeStep(visible: visible, reduceMotion: reduceMotion, compact: compact)
            }
        default: plansStep
        }
    }

    private var plansStep: some View {
        VStack(spacing: 18) {
            ActivationCendiSays(
                line: name.map { "\($0), if you want me in your corner every day, this is how." }
                    ?? "If you want me in your corner every day, this is how.",
                act: .handToChest,
                id: "plans"
            )

            VStack(spacing: 8) {
                Text("Unlock AIscend Pro")
                    .font(.system(size: 32, weight: .heavy, design: .rounded))
                    .foregroundStyle(PremiumOnboardingPalette.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text("Full report, your glow-up plan, unlimited scans and AI coaching.")
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundStyle(PremiumOnboardingPalette.textSecondary)
                    .multilineTextAlignment(.center)
            }
            .activationReveal(visible, index: 1, reduceMotion: reduceMotion)

            ActivationPlanPicker(selection: $selectedProductID)
                .padding(.top, 6)
                .activationReveal(visible, index: 2, reduceMotion: reduceMotion)

            if let message = premium.lastErrorMessage, premium.lastPurchaseOutcome != .cancelled, premium.lastPurchaseOutcome != .none {
                Text(message)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(PremiumOnboardingPalette.red)
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
            }
        }
    }

    // MARK: Actions

    private func go(to index: Int) {
        visible = false
        withAnimation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.86)) {
            step = index
        }
        ActivationUpsellAnalytics.step(placement, step: index)
        replayReveal()
    }

    private func replayReveal() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
            visible = true
        }
    }

    private var memory: CendiJourneyMemory.Snapshot { CendiJourneyMemory.load() }
    private var outcomeGoals: [String] { CendiCompanionStore.onboardingGoals().map(\.shortTitle) }

    private func finishPurchased() {
        guard !didFinish else { return }
        didFinish = true
        showBridge(purchased: true)
    }

    private func showBridge(purchased: Bool) {
        guard bridgeAfterPurchase == nil else { return }
        didFinish = true
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.35)) {
            bridgeAfterPurchase = purchased
        }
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

// MARK: - Cendi says

/// Cendi beside his line, used at the top of each pitch step.
private struct ActivationCendiSays: View {
    let line: String
    let act: CendiAct
    let id: String

    var body: some View {
        HStack(alignment: .center, spacing: 6) {
            CendiCharacter(size: 70, cue: CendiCue(act, id: "activation-\(id)"), expression: .happiness, showsHalo: false)
            CendiBubble(text: line, tint: PremiumOnboardingPalette.goldSoft, fontSize: 15, tailEdge: .leading)
        }
    }
}

// MARK: - Step 1: plan ready

private struct PlanReadyStep: View {
    let name: String?
    let goals: [String]
    let memory: CendiJourneyMemory.Snapshot
    let outcomeGoals: [String]
    let visible: Bool
    let reduceMotion: Bool

    @State private var ring = 0.0
    @State private var cue = CendiCue(.journey(.takingNotes), id: "plan-ready-notes")

    private var areas: [String] {
        goals.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }

    /// Only what the person actually told Cendi or measured in onboarding.
    private var heard: [(symbol: String, label: String, value: String)] {
        var rows: [(symbol: String, label: String, value: String)] = []
        if !outcomeGoals.isEmpty { rows.append(("heart.fill", "You want", outcomeGoals.prefix(2).joined(separator: ", "))) }
        if !areas.isEmpty { rows.append(("scope", "Focus areas", areas.prefix(3).joined(separator: ", "))) }
        if let score = memory.symmetryScore {
            let best = memory.strongest.map { " · best: \($0.lowercased())" } ?? ""
            rows.append(("face.smiling", "Symmetry", "\(score)\(best)"))
        }
        if let minutes = memory.dailyMinutes { rows.append(("clock.fill", "Your time", "\(minutes) min a day")) }
        return rows
    }

    private var unlocks: [String] {
        let plan = areas.isEmpty ? "A daily plan built from your scan" : "A daily plan for your \(areas.prefix(2).joined(separator: " and ").lowercased())"
        return ["Your full report: jaw, eyes, skin, side profile", plan, "Rescans so we can see what changed"]
    }

    var body: some View {
        VStack(spacing: 18) {
            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.08), lineWidth: 9)
                Circle()
                    .trim(from: 0, to: ring)
                    .stroke(PremiumOnboardingPalette.accentGradient, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .shadow(color: PremiumOnboardingPalette.gold.opacity(0.7), radius: 10)
                CendiCharacter(size: 104, cue: cue, expression: .happiness, showsHalo: false)
                    .offset(y: 3)
            }
            .frame(width: 140, height: 140)
            .overlay(ActivationBurst(trigger: ring >= 1))

            VStack(spacing: 10) {
                Text(name.map { "Your plan is ready, \($0)" } ?? "Your plan is ready")
                    .font(.system(size: 30, weight: .heavy, design: .rounded))
                    .foregroundStyle(PremiumOnboardingPalette.textPrimary)
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                CendiBubble(
                    text: heard.isEmpty ? "I built it from your answers. Here’s what Pro adds:" : "I built it from what you told me. Here’s what I’m working with:",
                    tint: PremiumOnboardingPalette.goldSoft,
                    fontSize: 15,
                    tailEdge: .top,
                    alignment: .center
                )
            }
            .activationReveal(visible, index: 1, reduceMotion: reduceMotion)

            if !heard.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(heard.enumerated()), id: \.offset) { index, row in
                        HStack(spacing: 12) {
                            Image(systemName: row.symbol)
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(PremiumOnboardingPalette.goldSoft)
                                .frame(width: 22)
                            Text(row.label)
                                .font(.system(size: 14, weight: .semibold, design: .rounded))
                                .foregroundStyle(PremiumOnboardingPalette.textSecondary)
                            Spacer(minLength: 8)
                            Text(row.value)
                                .font(.system(size: 14, weight: .heavy, design: .rounded))
                                .foregroundStyle(PremiumOnboardingPalette.textPrimary)
                                .multilineTextAlignment(.trailing)
                        }
                        .padding(.horizontal, 16)
                        .frame(minHeight: 46)
                        .background(index.isMultiple(of: 2) ? Color.white.opacity(0.03) : .clear)
                        .accessibilityElement(children: .combine)
                    }
                }
                .background(PremiumOnboardingPalette.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(PremiumOnboardingPalette.border))
                .activationReveal(visible, index: 2, reduceMotion: reduceMotion)
            }

            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    ActivationProBadge()
                    Text("WHAT I CAN DO WITH IT")
                        .font(.system(size: 11, weight: .black, design: .rounded))
                        .tracking(1.2)
                        .foregroundStyle(PremiumOnboardingPalette.goldSoft)
                }
                ForEach(Array(unlocks.enumerated()), id: \.offset) { index, item in
                    HStack(spacing: 12) {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(PremiumOnboardingPalette.goldSoft)
                            .scaleEffect(visible ? 1 : 0.1)
                            .animation(
                                reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.5).delay(0.6 + Double(index) * 0.18),
                                value: visible
                            )
                        Text(item)
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundStyle(PremiumOnboardingPalette.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .activationReveal(visible, index: 3, reduceMotion: reduceMotion)
        }
        .task {
            if reduceMotion {
                ring = 1
                return
            }
            withAnimation(.easeInOut(duration: 1.3).delay(0.2)) { ring = 1 }
            try? await Task.sleep(for: .milliseconds(1_500))
            guard !Task.isCancelled else { return }
            AIscendHaptics.success()
            cue = CendiCue(.journey(.chapterCheer), id: "plan-ready-cheer")
        }
    }
}

// MARK: - Step 2: free vs pro

private struct ComparisonStep: View {
    let visible: Bool
    let reduceMotion: Bool

    private let rows: [(String, Bool)] = [
        ("Overall score + potential", true),
        ("Jaw, eyes & side profile breakdown", false),
        ("Skin & colour analysis", false),
        ("40+ facial ratios ranked", false),
        ("Personal glow-up plan", false),
        ("Unlimited scans + progress tracking", false),
        ("Unlimited AI coach", false)
    ]

    var body: some View {
        VStack(spacing: 18) {
            VStack(spacing: 8) {
                Text("Free shows you where you are.")
                    .font(.system(size: 28, weight: .heavy, design: .rounded))
                    .foregroundStyle(PremiumOnboardingPalette.textPrimary)
                    .multilineTextAlignment(.center)
                Text("Pro shows you how to ascend.")
                    .font(.system(size: 28, weight: .heavy, design: .rounded))
                    .foregroundStyle(PremiumOnboardingPalette.accentGradient)
                    .multilineTextAlignment(.center)
            }
            .activationReveal(visible, index: 0, reduceMotion: reduceMotion)
            .accessibilityAddTraits(.isHeader)

            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    Text("FREE")
                        .frame(width: 54)
                        .foregroundStyle(PremiumOnboardingPalette.textMuted)
                    ActivationProBadge()
                        .scaleEffect(0.85)
                        .frame(width: 64)
                }
                .font(.system(size: 11, weight: .black, design: .rounded))
                .padding(.horizontal, 14)
                .padding(.vertical, 10)

                ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                    HStack {
                        Text(row.0)
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .foregroundStyle(PremiumOnboardingPalette.textPrimary)
                        Spacer()
                        Image(systemName: row.1 ? "checkmark" : "lock.fill")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(row.1 ? PremiumOnboardingPalette.textSecondary : PremiumOnboardingPalette.textMuted.opacity(0.7))
                            .frame(width: 54)
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(PremiumOnboardingPalette.goldSoft)
                            .frame(width: 64)
                            .scaleEffect(visible ? 1 : 0.1)
                            .animation(
                                reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.5).delay(0.3 + Double(index) * 0.1),
                                value: visible
                            )
                    }
                    .padding(.horizontal, 14)
                    .frame(minHeight: 46)
                    .background(index.isMultiple(of: 2) ? Color.white.opacity(0.03) : .clear)
                    .activationReveal(visible, index: 1 + index, reduceMotion: reduceMotion)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(row.0): \(row.1 ? "included free" : "Pro only")")
                }
            }
            .background(PremiumOnboardingPalette.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(PremiumOnboardingPalette.borderStrong))
        }
    }
}

// MARK: - Step 3: outcome graph

private struct OutcomeStep: View {
    let visible: Bool
    let reduceMotion: Bool
    let compact: Bool

    @State private var progress = 0.0

    var body: some View {
        VStack(spacing: 18) {
            VStack(spacing: 8) {
                Text("Structure beats guessing")
                    .font(.system(size: 30, weight: .heavy, design: .rounded))
                    .foregroundStyle(PremiumOnboardingPalette.textPrimary)
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                Text("A plan tuned to your scan compounds week after week.")
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundStyle(PremiumOnboardingPalette.textSecondary)
                    .multilineTextAlignment(.center)
            }
            .activationReveal(visible, index: 0, reduceMotion: reduceMotion)

            PremiumGlassCard(emphasis: true) {
                VStack(alignment: .leading, spacing: 14) {
                    ZStack {
                        // Flat "on your own" line
                        GeometryReader { geometry in
                            Path { path in
                                let y = geometry.size.height * 0.72
                                path.move(to: CGPoint(x: 0, y: geometry.size.height * 0.78))
                                path.addCurve(
                                    to: CGPoint(x: geometry.size.width, y: y),
                                    control1: CGPoint(x: geometry.size.width * 0.4, y: geometry.size.height * 0.76),
                                    control2: CGPoint(x: geometry.size.width * 0.6, y: y)
                                )
                            }
                            .trim(from: 0, to: progress)
                            .stroke(Color.white.opacity(0.3), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: [5, 6]))
                        }

                        ActivationAscentCurve(current: 55, potential: 80, progress: progress, labels: false)
                    }
                    .frame(height: compact ? 150 : 190)

                    HStack {
                        ForEach(["Week 1", "Week 4", "Week 8", "Week 12"], id: \.self) { label in
                            Text(label)
                            if label != "Week 12" { Spacer() }
                        }
                    }
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundStyle(PremiumOnboardingPalette.textMuted)

                    HStack(spacing: 16) {
                        legend(color: PremiumOnboardingPalette.goldSoft, title: "With AIscend Pro")
                        legend(color: Color.white.opacity(0.35), title: "On your own")
                    }

                    Text("Illustrative. Results depend on consistency.")
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundStyle(PremiumOnboardingPalette.textMuted)
                }
            }
            .activationReveal(visible, index: 1, reduceMotion: reduceMotion)

            HStack(spacing: 10) {
                stat("sparkles", "Daily", "guided actions")
                stat("chart.line.uptrend.xyaxis", "Weekly", "progress rescans")
                stat("brain.head.profile", "24/7", "AI coach")
            }
            .activationReveal(visible, index: 2, reduceMotion: reduceMotion)
        }
        .onAppear {
            progress = reduceMotion ? 1 : 0
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.6).delay(0.35)) { progress = 1 }
        }
    }

    private func legend(color: Color, title: String) -> some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(title)
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundStyle(PremiumOnboardingPalette.textSecondary)
        }
    }

    private func stat(_ symbol: String, _ value: String, _ label: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(PremiumOnboardingPalette.goldSoft)
            Text(value)
                .font(.system(size: 16, weight: .heavy, design: .rounded))
                .foregroundStyle(PremiumOnboardingPalette.textPrimary)
            Text(label)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(PremiumOnboardingPalette.textMuted)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, minHeight: 96)
        .background(PremiumOnboardingPalette.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(PremiumOnboardingPalette.border))
    }
}

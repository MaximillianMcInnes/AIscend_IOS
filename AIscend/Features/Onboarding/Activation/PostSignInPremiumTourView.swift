//
//  PostSignInPremiumTourView.swift
//  AIscend
//
//  Gold-themed walkthrough of what AIscend Pro adds on top of the free toolkit.
//

import SwiftUI

struct PostSignInPremiumTourView: View {
    let firstName: String?
    let onSkip: () -> Void
    let onComplete: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pageIndex = 0
    @State private var visible = false

    private let pages = PremiumTourPage.all

    private var isLastPage: Bool { pageIndex == pages.count - 1 }

    var body: some View {
        GeometryReader { geometry in
            let compact = geometry.size.height < 760

            ZStack {
                ActivationGoldBackdrop()

                VStack(spacing: 0) {
                    topBar
                        .padding(.horizontal, 20)
                        .padding(.top, max(geometry.safeAreaInsets.top, 12))

                    Spacer(minLength: compact ? 8 : 18)

                    PremiumTourVisual(kind: pages[pageIndex].kind, visible: visible, reduceMotion: reduceMotion)
                        .frame(height: compact ? 250 : 310)
                        .padding(.horizontal, 22)
                        .id("premium-visual-\(pageIndex)")
                        .transition(reduceMotion ? .opacity : .asymmetric(
                            insertion: .move(edge: .trailing).combined(with: .opacity),
                            removal: .move(edge: .leading).combined(with: .opacity)
                        ))

                    VStack(spacing: 10) {
                        ActivationProBadge()
                            .activationReveal(visible, index: 0, reduceMotion: reduceMotion)

                        Text(pages[pageIndex].title)
                            .font(.system(size: compact ? 29 : 34, weight: .heavy, design: .rounded))
                            .foregroundStyle(PremiumOnboardingPalette.textPrimary)
                            .multilineTextAlignment(.center)
                            .minimumScaleFactor(0.8)
                            .activationReveal(visible, index: 1, reduceMotion: reduceMotion)
                            .accessibilityAddTraits(.isHeader)

                        Text(pages[pageIndex].subtitle)
                            .font(.system(size: compact ? 15 : 17, weight: .semibold, design: .rounded))
                            .foregroundStyle(PremiumOnboardingPalette.textSecondary)
                            .multilineTextAlignment(.center)
                            .lineSpacing(3)
                            .fixedSize(horizontal: false, vertical: true)
                            .activationReveal(visible, index: 2, reduceMotion: reduceMotion)
                    }
                    .padding(.horizontal, 26)
                    .padding(.top, compact ? 12 : 20)

                    progressBar
                        .padding(.horizontal, 60)
                        .padding(.top, compact ? 16 : 24)

                    Spacer(minLength: 12)

                    ActivationGoldButton(
                        title: isLastPage ? "Unlock my full potential" : "Continue",
                        symbol: isLastPage ? "crown.fill" : "arrow.right",
                        action: advance
                    )
                    .padding(.horizontal, 24)
                    .padding(.bottom, max(geometry.safeAreaInsets.bottom, 18))
                    .accessibilityIdentifier("premium-tour-next")
                }
            }
        }
        .preferredColorScheme(.dark)
        .accessibilityIdentifier("post-sign-in-premium-tour")
        .onAppear {
            ActivationUpsellAnalytics.step("premium_tour", step: 0)
            replayReveal()
        }
    }

    private var topBar: some View {
        HStack {
            Button {
                guard pageIndex > 0 else { return }
                AIscendHaptics.lightTap()
                go(to: pageIndex - 1)
            } label: {
                Image(systemName: "arrow.left")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(PremiumOnboardingPalette.textPrimary)
                    .frame(width: 44, height: 44)
                    .background(Color.white.opacity(0.07), in: Circle())
            }
            .buttonStyle(.plain)
            .opacity(pageIndex == 0 ? 0 : 1)
            .disabled(pageIndex == 0)
            .accessibilityLabel("Previous")

            Spacer()

            Button {
                AIscendHaptics.lightTap()
                onSkip()
            } label: {
                Text("Skip")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(PremiumOnboardingPalette.textSecondary)
                    .padding(.horizontal, 14)
                    .frame(height: 44)
                    .background(Color.white.opacity(0.06), in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("premium-tour-skip")
        }
    }

    private var progressBar: some View {
        GeometryReader { geometry in
            let fraction = Double(pageIndex + 1) / Double(pages.count)
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.1))
                Capsule()
                    .fill(PremiumOnboardingPalette.accentGradient)
                    .frame(width: geometry.size.width * fraction)
                    .shadow(color: PremiumOnboardingPalette.gold.opacity(0.3 + 0.5 * fraction), radius: 4 + 8 * fraction)
                    .animation(.spring(response: 0.5, dampingFraction: 0.8), value: pageIndex)
            }
        }
        .frame(height: 6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Step \(pageIndex + 1) of \(pages.count)")
    }

    private func advance() {
        EntryOnboardingHaptics.advance()
        if isLastPage {
            onComplete()
        } else {
            go(to: pageIndex + 1)
        }
    }

    private func go(to index: Int) {
        visible = false
        withAnimation(reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.86)) {
            pageIndex = index
        }
        ActivationUpsellAnalytics.step("premium_tour", step: index)
        replayReveal()
    }

    private func replayReveal() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            visible = true
        }
    }
}

// MARK: - Pages

private enum PremiumTourKind {
    case report, plan, tracking, coach
}

private struct PremiumTourPage {
    let kind: PremiumTourKind
    let title: String
    let subtitle: String

    static let all: [PremiumTourPage] = [
        PremiumTourPage(
            kind: .report,
            title: "Your complete facial report",
            subtitle: "Jaw, eyes, side profile, skin, colour and 40+ ratios, each one scored and explained."
        ),
        PremiumTourPage(
            kind: .plan,
            title: "A glow-up plan built for your face",
            subtitle: "Your weakest signals become daily steps, ordered by the biggest visible gains first."
        ),
        PremiumTourPage(
            kind: .tracking,
            title: "Unlimited scans, real progress",
            subtitle: "Rescan whenever you want and watch every metric move on your progress timeline."
        ),
        PremiumTourPage(
            kind: .coach,
            title: "An AI coach that knows your scan",
            subtitle: "Unlimited coaching grounded in your own results, not generic advice."
        )
    ]
}

// MARK: - Visuals

private struct PremiumTourVisual: View {
    let kind: PremiumTourKind
    let visible: Bool
    let reduceMotion: Bool

    var body: some View {
        switch kind {
        case .report: ReportVisual(visible: visible, reduceMotion: reduceMotion)
        case .plan: PlanVisual(visible: visible, reduceMotion: reduceMotion)
        case .tracking: TrackingVisual(visible: visible, reduceMotion: reduceMotion)
        case .coach: CoachVisual(visible: visible, reduceMotion: reduceMotion)
        }
    }
}

private struct ReportVisual: View {
    let visible: Bool
    let reduceMotion: Bool

    private let metrics: [(String, Double)] = [
        ("Jawline", 0.82), ("Eye area", 0.74), ("Side profile", 0.68), ("Skin", 0.77), ("Harmony", 0.88)
    ]

    @State private var scan = false

    var body: some View {
        PremiumGlassCard(emphasis: true) {
            VStack(spacing: 12) {
                ZStack {
                    Image(systemName: "face.smiling")
                        .font(.system(size: 54, weight: .light))
                        .foregroundStyle(PremiumOnboardingPalette.goldSoft)
                    Capsule()
                        .fill(PremiumOnboardingPalette.accentGradient)
                        .frame(width: 90, height: 3)
                        .shadow(color: PremiumOnboardingPalette.gold, radius: 6)
                        .offset(y: scan ? 32 : -32)
                }
                .frame(height: 76)

                ForEach(Array(metrics.enumerated()), id: \.offset) { index, metric in
                    HStack(spacing: 10) {
                        Text(metric.0)
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundStyle(PremiumOnboardingPalette.textSecondary)
                            .frame(width: 92, alignment: .leading)
                        GeometryReader { geometry in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.white.opacity(0.07))
                                Capsule()
                                    .fill(PremiumOnboardingPalette.accentGradient)
                                    .frame(width: geometry.size.width * (visible ? metric.1 : 0))
                                    .animation(
                                        reduceMotion ? nil : .spring(response: 0.8, dampingFraction: 0.8).delay(0.15 + Double(index) * 0.08),
                                        value: visible
                                    )
                            }
                        }
                        .frame(height: 8)
                    }
                }
            }
        }
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) {
                scan = true
            }
        }
    }
}

private struct PlanVisual: View {
    let visible: Bool
    let reduceMotion: Bool

    private let steps = [
        ("sun.max.fill", "Morning skin protocol", "Week 1"),
        ("figure.mind.and.body", "Posture + jaw training", "Week 2"),
        ("drop.fill", "Hydration + de-bloat", "Week 3"),
        ("sparkles", "Grooming + style upgrade", "Week 4")
    ]

    var body: some View {
        VStack(spacing: 10) {
            ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                HStack(spacing: 12) {
                    PremiumSymbolOrb(symbol: step.0, highlighted: index == 0, size: 40)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(step.1)
                            .font(.system(size: 15, weight: .heavy, design: .rounded))
                            .foregroundStyle(PremiumOnboardingPalette.textPrimary)
                        Text(step.2)
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundStyle(PremiumOnboardingPalette.textMuted)
                    }
                    Spacer()
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(PremiumOnboardingPalette.goldSoft)
                        .scaleEffect(visible ? 1 : 0.1)
                        .animation(
                            reduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.55).delay(0.35 + Double(index) * 0.15),
                            value: visible
                        )
                }
                .padding(.horizontal, 14)
                .frame(minHeight: 58)
                .background(PremiumOnboardingPalette.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(PremiumOnboardingPalette.border))
                .activationReveal(visible, index: index, reduceMotion: reduceMotion)
            }
        }
        .frame(maxHeight: .infinity)
    }
}

private struct TrackingVisual: View {
    let visible: Bool
    let reduceMotion: Bool

    private let points: [Double] = [0.28, 0.34, 0.31, 0.45, 0.52, 0.49, 0.63, 0.71, 0.78, 0.86]

    var body: some View {
        PremiumGlassCard(emphasis: true) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Overall score")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(PremiumOnboardingPalette.textSecondary)
                    Spacer()
                    Text("+9.4")
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                        .foregroundStyle(PremiumOnboardingPalette.goldSoft)
                        .activationReveal(visible, index: 4, reduceMotion: reduceMotion)
                }

                GeometryReader { geometry in
                    let size = geometry.size
                    Path { path in
                        for (index, value) in points.enumerated() {
                            let point = CGPoint(
                                x: size.width * CGFloat(index) / CGFloat(points.count - 1),
                                y: size.height * (1 - value)
                            )
                            index == 0 ? path.move(to: point) : path.addLine(to: point)
                        }
                    }
                    .trim(from: 0, to: visible ? 1 : 0)
                    .stroke(PremiumOnboardingPalette.accentGradient, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                    .shadow(color: PremiumOnboardingPalette.gold.opacity(0.6), radius: 6)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 1.4).delay(0.2), value: visible)
                }
                .frame(height: 140)

                HStack {
                    ForEach(["Scan 1", "Scan 4", "Scan 8", "Today"], id: \.self) { label in
                        Text(label)
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundStyle(PremiumOnboardingPalette.textMuted)
                        if label != "Today" { Spacer() }
                    }
                }
            }
        }
        .frame(maxHeight: .infinity)
    }
}

private struct CoachVisual: View {
    let visible: Bool
    let reduceMotion: Bool

    var body: some View {
        VStack(spacing: 12) {
            bubble("What should I focus on first?", fromUser: true)
                .activationReveal(visible, index: 0, reduceMotion: reduceMotion)
            bubble("Your jaw definition scored lowest. Start with the de-bloat + posture block: it's the fastest visible win for your face shape.", fromUser: false)
                .activationReveal(visible, index: 3, reduceMotion: reduceMotion)
            bubble("Build that into my routine", fromUser: true)
                .activationReveal(visible, index: 6, reduceMotion: reduceMotion)
        }
        .frame(maxHeight: .infinity)
    }

    private func bubble(_ text: String, fromUser: Bool) -> some View {
        HStack {
            if fromUser { Spacer(minLength: 50) }
            Text(text)
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(fromUser ? PremiumOnboardingPalette.background : PremiumOnboardingPalette.textPrimary)
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .background(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(fromUser ? AnyShapeStyle(PremiumOnboardingPalette.ctaGradient) : AnyShapeStyle(PremiumOnboardingPalette.surfaceStrong))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(fromUser ? Color.clear : PremiumOnboardingPalette.borderStrong)
                )
            if !fromUser { Spacer(minLength: 50) }
        }
    }
}

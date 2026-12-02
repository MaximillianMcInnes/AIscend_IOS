//
//  PremiumValueMomentView.swift
//  AIscend
//
//  The page between a guided flow and the plans. With a scan it leads with the
//  user's real gap (score now vs. potential) and what is still locked; without
//  one it leads with their own priorities. One sticky CTA, focus chips optional.
//

import SwiftUI

struct PremiumValueMomentView: View {
    let context: PremiumValueContext
    let surface: PremiumConversionSurface
    let selectedCalibration: Set<String>
    let onToggleCalibration: (String) -> Void
    let onContinue: () -> Void
    let onDismiss: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false
    @State private var climb: CGFloat = 0
    @State private var climbPhase: ClimbPhase = .waiting
    @State private var cendiEvent: CendiEvent?
    @State private var bestVersionURL: URL?

    private var isOnboarding: Bool { surface == .onboarding }
    private var accent: Color {
        isOnboarding ? PremiumOnboardingPalette.goldSoft : AIscendTheme.Colors.accentGlow
    }
    private var secondaryAccent: Color {
        isOnboarding ? PremiumOnboardingPalette.gold : AIscendTheme.Colors.accentMint
    }
    private var textPrimary: Color {
        isOnboarding ? PremiumOnboardingPalette.textPrimary : AIscendTheme.Colors.textPrimary
    }
    private var textSecondary: Color {
        isOnboarding ? PremiumOnboardingPalette.textSecondary : AIscendTheme.Colors.textSecondary
    }

    private enum ClimbPhase { case waiting, climbing, arrived }
    private typealias Gap = (now: Int, potential: Int, points: Int)

    /// Only a real, positive gap from the saved scan is shown as a number.
    private var gap: Gap? {
        guard let projection = context.projection else { return nil }
        let now = Int(projection.baseline.rounded())
        let potential = Int(projection.potential.rounded())
        guard potential > now else { return nil }
        return (now, potential, potential - now)
    }

    var body: some View {
        ZStack {
            background

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 22) {
                    if let gap {
                        gapHero(gap)
                    } else {
                        textHero
                    }

                    if let bestVersionURL {
                        bestVersionPreview(bestVersionURL)
                    }

                    if context.sourceKind == .savedScan || context.sourceKind == .completedResult, gap != nil {
                        lockedGainsCard
                    } else {
                        signalRows
                    }

                    if context.needsCalibration {
                        focusChips
                    }
                }
                .frame(maxWidth: 560, alignment: .leading)
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, 8)
                .padding(.bottom, 24)
                .frame(maxWidth: .infinity)
                .opacity(appeared ? 1 : 0)
                .offset(y: appeared ? 0 : 14)
            }
            .safeAreaInset(edge: .top, spacing: 0) { topBar }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { stickyActions }
        .preferredColorScheme(.dark)
        .accessibilityIdentifier("premium-value-moment")
        .task {
            guard let context = try? await FirebaseImageUploadService().authContext(fallbackEmail: nil),
                  let raw = UserDefaults.standard.string(forKey: "aiscend.bestVersion.previewURL.\(context.userID)"),
                  let url = URL(string: raw), url.scheme == "https" else { return }
            bestVersionURL = url
        }
        .task { await runClimb() }
        .accessibilityAction(.escape, onDismiss)
        .onAppear {
            guard !appeared else { return }
            if reduceMotion {
                appeared = true
            } else {
                withAnimation(.easeOut(duration: 0.45)) { appeared = true }
            }
        }
    }

    // MARK: Chrome

    private var background: some View {
        ZStack {
            if isOnboarding {
                LinearGradient(
                    colors: [PremiumOnboardingPalette.background, PremiumOnboardingPalette.backgroundSecondary, AIscendTheme.Colors.canvasBottom],
                    startPoint: .top,
                    endPoint: .bottom
                )
            } else {
                AIscendBackdrop()
            }

            RadialGradient(
                colors: [accent.opacity(0.26), .clear],
                center: UnitPoint(x: 0.5, y: 0.16),
                startRadius: 10,
                endRadius: 330
            )
            RadialGradient(
                colors: [secondaryAccent.opacity(0.10), .clear],
                center: UnitPoint(x: 0.9, y: 0.4),
                startRadius: 10,
                endRadius: 260
            )
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    private var topBar: some View {
        HStack {
            HStack(spacing: 8) {
                AIscendBrandMark(size: 26, showsWordmark: false)
                Text(isOnboarding ? "AISCEND PRIVATE" : "YOUR FULL REPORT")
                    .font(.system(size: 11, weight: .black, design: .rounded))
                    .tracking(1.3)
                    .foregroundStyle(accent)
            }

            Spacer()

            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(textSecondary)
                    .frame(width: 38, height: 38)
                    .background(Color.white.opacity(0.07), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isOnboarding ? "Continue with free" : "Close")
            .accessibilityIdentifier("premium-value-close")
        }
        .padding(.horizontal, AIscendTheme.Spacing.screenInset)
        .padding(.vertical, 8)
        .background {
            AIscendTheme.Colors.canvasTop
                .ignoresSafeArea(edges: .top)
                .overlay(alignment: .bottom) {
                    // Short fade under the bar so scrolled content slides away instead of being cut.
                    LinearGradient(colors: [AIscendTheme.Colors.canvasTop, AIscendTheme.Colors.canvasTop.opacity(0)], startPoint: .top, endPoint: .bottom)
                        .frame(height: 18)
                        .offset(y: 18)
                }
        }
    }

    // MARK: Hero

    /// Cendi narrates one climb: a beat to look, the score counting up to potential, then a reaction.
    private func gapHero(_ gap: Gap) -> some View {
        VStack(spacing: 16) {
            HStack(alignment: .center, spacing: 6) {
                ZStack {
                    Circle()
                        .fill(RadialGradient(colors: [accent.opacity(0.45), .clear], center: .center, startRadius: 4, endRadius: 70))
                        .frame(width: 140, height: 140)
                    CendiView(
                        mood: .happy,
                        size: 92,
                        state: climbPhase == .climbing ? .curious : .idle,
                        event: cendiEvent,
                        // Watches the track below while the score climbs.
                        lookAt: climbPhase == .climbing ? CGPoint(x: 0.5, y: 0.9) : nil
                    )
                }
                .frame(width: 100, height: 108)

                CendiBubble(text: cendiLine(gap), fontSize: 15)
            }
            .padding(.top, 4)

            Text("Meet the +\(gap.points) you")
                .font(.system(size: 29, weight: .black, design: .rounded))
                .foregroundStyle(textPrimary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)

            climbCard(gap)
        }
        .frame(maxWidth: .infinity)
        .accessibilityIdentifier("premium-value-hero")
    }

    private func cendiLine(_ gap: Gap) -> String {
        switch climbPhase {
        case .waiting: "Hold on. Look what I found in your scan."
        case .climbing: "This is where your scan says you could land…"
        case .arrived: "Roughly +\(gap.points), as an estimate. Pro gives you the plan to work on it."
        }
    }

    /// Today stays put; the potential number counts up while the bar fills the gap.
    private func climbCard(_ gap: Gap) -> some View {
        let lower = Double(max(0, min(60, (gap.now - 20) / 10 * 10)))
        let span = max(100 - lower, 1)
        let nowFraction = CGFloat((Double(gap.now) - lower) / span)
        let potentialFraction = CGFloat((Double(gap.potential) - lower) / span)
        let headFraction = nowFraction + (potentialFraction - nowFraction) * climb

        return VStack(spacing: 14) {
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 2) {
                    trackLabel("Today")
                    Text("\(gap.now)")
                        .font(.system(size: 30, weight: .black, design: .rounded))
                        .foregroundStyle(textSecondary)
                        .monospacedDigit()
                        .lineLimit(1)
                        .fixedSize()
                }
                Spacer(minLength: 8)
                Image(systemName: "arrow.right")
                    .font(.system(size: 16, weight: .heavy))
                    .foregroundStyle(secondaryAccent.opacity(0.7))
                    .padding(.bottom, 12)
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 2) {
                    trackLabel("Your potential")
                    PremiumCountingScore(value: Double(gap.now) + Double(gap.points) * Double(climb))
                        .font(.system(size: 52, weight: .black, design: .rounded))
                        .foregroundStyle(secondaryAccent)
                        .shadow(color: secondaryAccent.opacity(climbPhase == .arrived ? 0.55 : 0), radius: 14)
                        .monospacedDigit()
                        .lineLimit(1)
                        .fixedSize()
                }
            }

            GeometryReader { geo in
                let width = geo.size.width
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.07))

                    Capsule()
                        .fill(LinearGradient(colors: [AIscendTheme.Colors.accentPrimary, secondaryAccent], startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(14, width * headFraction))
                        .shadow(color: secondaryAccent.opacity(0.45), radius: 8)

                    // Where today ends, kept visible once the bar passes it.
                    Capsule()
                        .fill(textPrimary.opacity(0.75))
                        .frame(width: 3, height: 22)
                        .offset(x: width * nowFraction - 1.5)

                    Circle()
                        .fill(textPrimary)
                        .frame(width: 20, height: 20)
                        .overlay(Circle().stroke(secondaryAccent, lineWidth: 4))
                        .shadow(color: secondaryAccent.opacity(0.8), radius: climbPhase == .arrived ? 10 : 4)
                        .offset(x: width * headFraction - 10)
                }
            }
            .frame(height: 22)

            Text("Estimate from your scan, not a guarantee")
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
                .frame(maxWidth: .infinity)
        }
        .padding(18)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(secondaryAccent.opacity(climbPhase == .arrived ? 0.35 : 0.1), lineWidth: 1))
        .animation(reduceMotion ? nil : .easeOut(duration: 0.4), value: climbPhase)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Your score is \(gap.now). Your scan's estimated potential is \(gap.potential), \(gap.points) points higher. Potential is an estimate, not a guarantee.")
    }

    private func trackLabel(_ text: String) -> some View {
        Text(text.uppercased())
            .font(.system(size: 10, weight: .black, design: .rounded))
            .tracking(1.1)
            .foregroundStyle(textSecondary)
            .lineLimit(1)
    }

    private func runClimb() async {
        guard gap != nil, climbPhase != .arrived else { return }
        // Reduce Motion or a cancelled climb lands on the end state, never stuck mid-way.
        defer {
            if climbPhase != .arrived {
                climb = 1
                climbPhase = .arrived
            }
        }
        guard !reduceMotion else { return }
        try? await Task.sleep(for: .milliseconds(900))
        guard !Task.isCancelled else { return }
        climbPhase = .climbing
        withAnimation(.easeInOut(duration: 1.8)) { climb = 1 }
        try? await Task.sleep(for: .milliseconds(1850))
        guard !Task.isCancelled else { return }
        withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) { climbPhase = .arrived }
        cendiEvent = CendiEvent(.smallSuccess)
        AIscendHaptics.softImpact()
    }

    private var textHero: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [accent.opacity(0.4), .clear], center: .center, startRadius: 4, endRadius: 80))
                    .frame(width: 160, height: 160)
                CendiView(mood: .proud, size: 88, isInteractive: false)
            }
            .frame(height: 130)
            .accessibilityHidden(true)

            Text(context.eyebrow)
                .font(.system(size: 11, weight: .black, design: .rounded))
                .tracking(1.6)
                .foregroundStyle(secondaryAccent)

            Text(context.title)
                .font(.system(size: 30, weight: .black, design: isOnboarding ? .serif : .rounded))
                .foregroundStyle(textPrimary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)

            Text(context.summary)
                .font(.system(size: 16, weight: .medium, design: .rounded))
                .foregroundStyle(textSecondary)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("premium-value-hero")
    }

    private func bestVersionPreview(_ url: URL) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            AsyncImage(url: url) { image in
                image.resizable().scaledToFit()
            } placeholder: {
                SwiftUI.ProgressView().frame(maxWidth: .infinity, minHeight: 160)
            }
            .frame(maxHeight: 260)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            Text("Your Best Version preview · AI-generated illustration")
                .font(.caption)
                .foregroundStyle(textSecondary)
        }
    }

    // MARK: What's locked

    /// What the gain could look like, per locked section. Which areas actually hold the points is in the report.
    private let lockedGains: [(symbol: String, title: String, gain: String)] = [
        ("face.smiling", "Jaw & chin", "Definition and lower-face balance"),
        ("person.crop.square", "Side profile", "Chin, nose and neck line"),
        ("checklist", "Your daily plan", "Built around your weakest areas")
    ]

    private var lockedGainsCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Your report shows where it's hiding")
                    .font(.system(size: 13, weight: .heavy, design: .rounded))
                    .foregroundStyle(textSecondary)
                Spacer(minLength: 6)
                // Lips, 4 pillars and colour season are locked too.
                Text("+3 more")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(accent)
                    .accessibilityLabel("Plus lips, 4 pillars and colour season")
            }
            .lineLimit(1)
            .padding(.bottom, 6)

            ForEach(Array(lockedGains.enumerated()), id: \.offset) { index, item in
                HStack(spacing: 12) {
                    Image(systemName: item.symbol)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(accent)
                        .frame(width: 34, height: 34)
                        .background(accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(item.title)
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundStyle(textPrimary)
                        Text(item.gain)
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundStyle(textSecondary)
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    Spacer(minLength: 0)
                    Image(systemName: "lock.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                }
                .padding(.vertical, 6)
                .opacity(climbPhase == .arrived ? 1 : 0)
                .offset(y: climbPhase == .arrived ? 0 : 8)
                .animation(reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.85).delay(0.12 * Double(index)), value: climbPhase)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(item.title), locked. \(item.gain)")
            }

        }
        .padding(16)
        .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 1))
    }

    private var signalRows: some View {
        VStack(spacing: 10) {
            ForEach(context.signals) { signal in
                HStack(spacing: 14) {
                    Image(systemName: signal.symbol)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(accent)
                        .frame(width: 42, height: 42)
                        .background(accent.opacity(0.12), in: Circle())
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(signal.title.uppercased())
                            .font(.system(size: 10, weight: .black, design: .rounded))
                            .tracking(1.0)
                            .foregroundStyle(textSecondary)
                        Text(signal.value)
                            .font(.system(size: 16, weight: .heavy, design: .rounded))
                            .foregroundStyle(textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(signal.detail)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .padding(14)
                .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 1))
                .accessibilityElement(children: .combine)
            }
        }
    }

    // MARK: Focus (optional)

    private var focusChips: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(context.calibrationPrompt ?? "What do you want first?")
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(textPrimary)

            VStack(spacing: 8) {
                ForEach(Array(context.calibrationOptions.enumerated()), id: \.element) { index, option in
                    let isOn = selectedCalibration.contains(option)
                    Button {
                        onToggleCalibration(option)
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(isOn ? accent : textSecondary.opacity(0.6))
                            Text(option)
                                .font(.system(size: 15, weight: .semibold, design: .rounded))
                                .foregroundStyle(textPrimary)
                            Spacer()
                        }
                        .padding(.horizontal, 14)
                        .frame(minHeight: 48)
                        .background(isOn ? accent.opacity(0.14) : Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(isOn ? accent.opacity(0.5) : Color.white.opacity(0.07), lineWidth: 1)
                        )
                    }
                    .buttonStyle(PremiumPressButtonStyle())
                    .animation(.spring(response: 0.25, dampingFraction: 0.8), value: isOn)
                    .accessibilityLabel("\(option), \(isOn ? "selected" : "not selected")")
                    .accessibilityIdentifier("premium-calibration-option-\(index)")
                }
            }

            Text("Optional. Shapes your plan, not your scores.")
                .font(.caption)
                .foregroundStyle(AIscendTheme.Colors.textMuted)
        }
    }

    // MARK: Actions

    private var stickyActions: some View {
        VStack(spacing: 6) {
            Button(action: onContinue) {
                PremiumShimmerButtonLabel(
                    title: isOnboarding ? "Build my Premium plan" : (gap.map { "Show me my +\($0.points)" } ?? "See Premium options"),
                    symbol: "lock.open.fill",
                    style: isOnboarding ? .gold : .purple
                )
            }
            .buttonStyle(PremiumPressButtonStyle())
            .accessibilityIdentifier("premium-value-cta")

            Button(action: onDismiss) {
                Text(isOnboarding ? "Continue with Free" : "Keep my free report")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                    .frame(maxWidth: .infinity, minHeight: 40)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("premium-value-dismiss")
        }
        .padding(.horizontal, AIscendTheme.Spacing.screenInset)
        .padding(.top, 18)
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
        .background(
            LinearGradient(
                colors: [AIscendTheme.Colors.canvasBottom.opacity(0), AIscendTheme.Colors.canvasBottom.opacity(0.96), AIscendTheme.Colors.canvasBottom],
                startPoint: .top,
                endPoint: UnitPoint(x: 0.5, y: 0.3)
            )
            .ignoresSafeArea()
        )
    }
}

/// Counts a score up while its value animates (e.g. 60 → 81 during the climb).
private struct PremiumCountingScore: View, Animatable {
    var value: Double
    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View {
        Text("\(Int(value.rounded()))")
    }
}

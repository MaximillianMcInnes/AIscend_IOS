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
    @State private var ringProgress: CGFloat = 0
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

    /// Only a real, positive gap from the saved scan is shown as a number.
    private var gap: (now: Int, potential: Int, points: Int)? {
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
                        lockedReportGrid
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
        .accessibilityAction(.escape, onDismiss)
        .onAppear {
            guard !appeared else { return }
            if reduceMotion {
                appeared = true
                ringProgress = 1
            } else {
                withAnimation(.easeOut(duration: 0.45)) { appeared = true }
                withAnimation(.spring(response: 1.3, dampingFraction: 0.86).delay(0.25)) { ringProgress = 1 }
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

    private func gapHero(_ gap: (now: Int, potential: Int, points: Int)) -> some View {
        VStack(spacing: 20) {
            HStack(alignment: .center, spacing: 6) {
                ZStack {
                    Circle()
                        .fill(RadialGradient(colors: [accent.opacity(0.45), .clear], center: .center, startRadius: 4, endRadius: 70))
                        .frame(width: 140, height: 140)
                    CendiView(mood: .curious, size: 96)
                }
                .frame(width: 104, height: 112)

                CendiBubble(text: "I found \(gap.points) more points in your scan. Want to see where?", fontSize: 15)
            }
            .padding(.top, 4)

            VStack(spacing: 10) {
                Text("You're \(gap.points) points from your potential")
                    .font(.system(size: 29, weight: .black, design: .rounded))
                    .foregroundStyle(textPrimary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)

                Text("Your free report shows where you are. Premium shows exactly where those points are hiding, and the daily plan to go get them.")
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .foregroundStyle(textSecondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }

            gapTrack(gap)
        }
        .frame(maxWidth: .infinity)
        .accessibilityIdentifier("premium-value-hero")
    }

    /// Today and potential on one zoomed track, with the gap between them glowing as the locked part.
    private func gapTrack(_ gap: (now: Int, potential: Int, points: Int)) -> some View {
        let lower = Double(max(0, min(60, (gap.now - 20) / 10 * 10)))
        let span = max(100 - lower, 1)
        let nowFraction = CGFloat((Double(gap.now) - lower) / span)
        let potentialFraction = CGFloat((Double(gap.potential) - lower) / span)

        return VStack(spacing: 14) {
            HStack(alignment: .bottom) {
                trackValue(label: "You today", value: gap.now, tint: AIscendTheme.Colors.accentGlow, alignment: .leading)
                Spacer()
                Text("+\(gap.points)")
                    .font(.system(size: 15, weight: .black, design: .rounded))
                    .foregroundStyle(secondaryAccent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(secondaryAccent.opacity(0.14), in: Capsule())
                    .overlay(Capsule().stroke(secondaryAccent.opacity(0.35), lineWidth: 1))
                    .padding(.bottom, 4)
                Spacer()
                trackValue(label: "Your potential", value: gap.potential, tint: secondaryAccent, alignment: .trailing)
            }

            GeometryReader { geo in
                let width = geo.size.width
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.07))

                    Capsule()
                        .fill(LinearGradient(colors: [AIscendTheme.Colors.accentPrimary, AIscendTheme.Colors.accentGlow], startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(14, width * nowFraction * ringProgress))
                        .shadow(color: AIscendTheme.Colors.accentGlow.opacity(0.5), radius: 8)

                    // The locked gap: striped, starting where today ends.
                    Capsule()
                        .fill(secondaryAccent.opacity(0.22))
                        .overlay(
                            PremiumGapStripes()
                                .stroke(secondaryAccent.opacity(0.75), lineWidth: 2)
                                .clipShape(Capsule())
                        )
                        .overlay(Capsule().stroke(secondaryAccent.opacity(0.6), lineWidth: 1))
                        .frame(width: max(10, width * (potentialFraction - nowFraction)))
                        .offset(x: width * nowFraction)
                        .opacity(Double(ringProgress))

                    Circle()
                        .fill(textPrimary)
                        .frame(width: 18, height: 18)
                        .overlay(Circle().stroke(AIscendTheme.Colors.accentPrimary, lineWidth: 4))
                        .offset(x: width * nowFraction * ringProgress - 9)
                }
            }
            .frame(height: 16)

            HStack {
                Text("\(Int(lower))")
                Spacer()
                Text("Estimate from your scan, not a guarantee")
                Spacer()
                Text("100")
            }
            .font(.system(size: 11, weight: .semibold, design: .rounded))
            .foregroundStyle(AIscendTheme.Colors.textMuted)
        }
        .padding(18)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 1))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Your score is \(gap.now). Your scan's estimated potential is \(gap.potential), \(gap.points) points higher. Potential is an estimate, not a guarantee.")
    }

    private func trackValue(label: String, value: Int, tint: Color, alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 2) {
            Text(label.uppercased())
                .font(.system(size: 10, weight: .black, design: .rounded))
                .tracking(1.1)
                .foregroundStyle(textSecondary)
            Text("\(value)")
                .font(.system(size: 34, weight: .black, design: .rounded))
                .foregroundStyle(tint)
                .monospacedDigit()
        }
    }

    private var textHero: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [accent.opacity(0.4), .clear], center: .center, startRadius: 4, endRadius: 80))
                    .frame(width: 160, height: 160)
                AIscendMascot(mood: .proud, size: 88, tint: accent)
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

    private var lockedSections: [(symbol: String, title: String)] {
        [
        ("face.smiling", "Jaw & chin"),
        ("person.crop.square", "Side profile"),
        ("mouth", "Lips & mouth"),
        ("chart.bar.fill", "All 4 pillars"),
        ("swatchpalette.fill", "Colour season"),
        ("checklist", "Daily glow-up plan")
        ]
    }

    private var lockedReportGrid: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Still locked in your report")
                    .font(.system(size: 18, weight: .heavy, design: .rounded))
                    .foregroundStyle(textPrimary)
                Spacer()
                Text("\(lockedSections.count) sections")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(accent)
            }

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                ForEach(lockedSections, id: \.title) { section in
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Image(systemName: section.symbol)
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(accent)
                                .frame(width: 34, height: 34)
                                .background(accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                            Spacer(minLength: 0)
                            Image(systemName: "lock.fill")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(AIscendTheme.Colors.textMuted)
                        }
                        Text(section.title)
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundStyle(textPrimary)
                            .lineLimit(2, reservesSpace: true)
                            .multilineTextAlignment(.leading)
                            .minimumScaleFactor(0.85)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 1))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(section.title), locked")
                }
            }
        }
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
                    title: isOnboarding ? "Build my Premium plan" : (gap != nil ? "Unlock my full results" : "See Premium options"),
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

/// Diagonal hatching for the locked part of the gap track.
private struct PremiumGapStripes: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        var x = rect.minX - rect.height
        while x < rect.maxX {
            path.move(to: CGPoint(x: x, y: rect.maxY))
            path.addLine(to: CGPoint(x: x + rect.height, y: rect.minY))
            x += 7
        }
        return path
    }
}

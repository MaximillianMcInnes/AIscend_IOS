//
//  ScanPremiumMomentsViews.swift
//  AIscend
//
//  The guided moments around a scan:
//  - `ScanResultsReadyGateView`: free users see "your results are ready", then a
//    premium carousel they must step through before the paywall opens.
//  - `AIscendPremiumCarousel`: the reusable no-skip carousel (results + routine).
//  - `ScanStepAffirmationView`: after the report, "well done, you've taken another step".
//  - `ScanSkinLabsPushView`: the hand-off towards a Skin Labs scan after the routine.
//

import SwiftUI

// MARK: - Carousel

struct PremiumCarouselSlide: Identifiable {
    enum Visual {
        case mascot(AIscendMascot.Mood)
        case symbol(String)
        case pillars
        case curve
    }

    let id = UUID()
    let eyebrow: String
    let title: String
    let detail: String
    let bullets: [String]
    let visual: Visual
    var tint: Color = AIscendTheme.Colors.accentGlow
}

extension PremiumCarouselSlide {
    static let scanResults: [PremiumCarouselSlide] = [
        PremiumCarouselSlide(
            eyebrow: "AISCEND PREMIUM",
            title: "See every flaw and every strength",
            detail: "Your full report breaks your face down feature by feature, so you know exactly what is holding you back.",
            bullets: ["Jaw, chin and lower third", "Side profile and lips", "Placement against others"],
            visual: .mascot(.scanning)
        ),
        PremiumCarouselSlide(
            eyebrow: "THE 4 PILLARS",
            title: "All four pillar scores, unlocked",
            detail: "Harmony, dimorphism and angularity join symmetry, with every ratio ranked by how much it helps or hurts.",
            bullets: ["Every ratio and percentile", "Ideal ranges for each measurement", "Weakest contributors first"],
            visual: .pillars,
            tint: AIscendTheme.Colors.accentCyan
        ),
        PremiumCarouselSlide(
            eyebrow: "YOUR PLAN",
            title: "A routine built from your face",
            detail: "Premium turns your weakest areas into daily actions — skin, jaw, posture, grooming — sized to the time you have.",
            bullets: ["Unlimited routine tasks", "Mewing and jaw training", "Reminders that keep you consistent"],
            visual: .symbol("wand.and.stars"),
            tint: AIscendTheme.Colors.accentMint
        ),
        PremiumCarouselSlide(
            eyebrow: "THE 60-DAY PLAN",
            title: "Prove it worked, don't just hope it did",
            detail: "Premium keeps you on the plan and rescans you on day 30, so the change shows up as a real score move, not a feeling.",
            bullets: ["Day-30 rescan reminder", "Skin Labs face map", "Before / after comparisons"],
            visual: .curve,
            tint: AIscendTheme.Colors.accentAmber
        )
    ]

    static let routine: [PremiumCarouselSlide] = [
        PremiumCarouselSlide(
            eyebrow: "FULL ROUTINE",
            title: "Your whole plan, not a preview",
            detail: "Free plans stop at a handful of tasks. Premium builds the complete routine from every weak area in your scan.",
            bullets: ["Every priority covered", "Morning and evening blocks", "Adjusts as you rescan"],
            visual: .symbol("list.bullet.clipboard.fill"),
            tint: AIscendTheme.Colors.accentMint
        ),
        PremiumCarouselSlide(
            eyebrow: "TRAINING",
            title: "Guided jaw and mewing sessions",
            detail: "Step-by-step sessions with timers and form cues, so the actions that change your lower third actually get done.",
            bullets: ["Mewing posture coach", "Jaw and face training", "Streak rewards"],
            visual: .mascot(.happy)
        ),
        PremiumCarouselSlide(
            eyebrow: "SKIN LABS",
            title: "A skincare routine matched to your skin",
            detail: "Skin Labs maps your face and builds a product routine around your concerns and budget, with apply-and-wait timers.",
            bullets: ["Skin face map", "Matched products", "Apply, wait and rinse timers"],
            visual: .symbol("drop.fill"),
            tint: AIscendTheme.Colors.accentCyan
        ),
        PremiumCarouselSlide(
            eyebrow: "RESULTS",
            title: "Day 30: see if it actually worked",
            detail: "Premium rescans show which scores moved and why, so the 60-day plan proves itself instead of asking you to trust it.",
            bullets: ["Day-30 rescan reminder", "Feature-level change", "Your projected potential"],
            visual: .curve,
            tint: AIscendTheme.Colors.accentAmber
        )
    ]
}

extension PremiumCarouselSlide {
    /// The short 3-slide lead-in every in-app paywall opens with: the feature the user
    /// tapped, everything else Premium includes, then the results payoff.
    static func teaser(for variant: AIScendPremiumPaywallVariant) -> [PremiumCarouselSlide] {
        AppPath.current() == .skin ? skinPath : [featureSlide(for: variant), everythingSlide, resultsSlide]
    }

    /// The skin path's lead-in: no scores, no battles, no flaws.
    static let skinPath: [PremiumCarouselSlide] = [
        PremiumCarouselSlide(
            eyebrow: "IS IT WORKING?",
            title: "See your breakouts calm down",
            detail: "Map the same area each week. Premium counts the spots per area so you notice changes you would miss.",
            bullets: ["A new map whenever you like", "Spot counts per area, every week", "Side-by-side photos of the same area"],
            visual: .symbol("chart.line.downtrend.xyaxis"),
            tint: AIscendTheme.Colors.accentMint
        ),
        PremiumCarouselSlide(
            eyebrow: "LIKELY TYPES",
            title: "Know what kind of breakouts they are",
            detail: "Hormonal pattern, clogged pores, inflamed spots or possible fungal-type bumps. Likely, not a medical diagnosis, with a note when a GP or pharmacist should take a look.",
            bullets: ["Each spot sorted on your photo", "A kind explanation of each type", "When to see a GP or pharmacist"],
            visual: .symbol("circle.hexagongrid.fill"),
            tint: AIscendTheme.Colors.accentCyan
        ),
        PremiumCarouselSlide(
            eyebrow: "YOUR PLAN",
            title: "A day-by-day plan by product type",
            detail: "Cleanser, treatment, moisturiser, SPF. Any brand you like; there is nothing to buy from us.",
            bullets: ["Morning and evening steps", "Treatment nights that let skin settle", "Built from your likely type"],
            visual: .mascot(.happy)
        )
    ]

    private static func featureSlide(for variant: AIScendPremiumPaywallVariant) -> PremiumCarouselSlide {
        switch variant {
        case .transformation, .diagnostics:
            PremiumCarouselSlide(
                eyebrow: "YOUR FULL REPORT",
                title: "See everything your scan found",
                detail: "Your free preview only shows a few scores. Premium opens every feature, ratio and ranking — strengths and flaws.",
                bullets: ["Jaw, side profile and lips", "All 4 pillar scores", "Your placement vs everyone else"],
                visual: .mascot(.scanning)
            )
        case .progress:
            PremiumCarouselSlide(
                eyebrow: "PROGRESS",
                title: "Watch your face actually change",
                detail: "Rescan and compare. Premium shows which scores moved and what moved them.",
                bullets: ["Score history graphs", "Before / after comparisons", "Projected potential"],
                visual: .curve,
                tint: AIscendTheme.Colors.accentAmber
            )
        case .chat:
            PremiumCarouselSlide(
                eyebrow: "AI COACH",
                title: "Unlimited coaching built on your face",
                detail: "No daily cap. Your coach knows your scan, your routine and your goals, and answers like it.",
                bullets: ["Unlimited messages", "Uses your scan results", "Remembers your plan"],
                visual: .mascot(.thinking)
            )
        case .skin:
            PremiumCarouselSlide(
                eyebrow: "SKIN LABS",
                title: "A skincare routine matched to your skin",
                detail: "Skin Labs maps your face and builds AM and PM steps around your concerns and budget.",
                bullets: ["Skin face map", "Matched products", "Apply-and-wait timers"],
                visual: .symbol("drop.fill"),
                tint: AIscendTheme.Colors.accentCyan
            )
        case .mogBattle:
            PremiumCarouselSlide(
                eyebrow: "MOG BATTLE",
                title: "Find out who mogs",
                detail: "Run the head-to-head you set up and get the full feature-by-feature breakdown.",
                bullets: ["Full matchup breakdown", "Feature-by-feature winner", "Saved battle history"],
                visual: .symbol("person.2.fill"),
                tint: AIscendTheme.Colors.accentAmber
            )
        case .style:
            PremiumCarouselSlide(
                eyebrow: "STYLE",
                title: "Dress for your face",
                detail: "Colours, contrast and outfits picked from your scan, so everything you wear works with your features.",
                bullets: ["Your colour palette", "Contrast guidance", "Outfit formulas"],
                visual: .symbol("swatchpalette.fill"),
                tint: AIscendTheme.Colors.accentMint
            )
        case .voice:
            PremiumCarouselSlide(
                eyebrow: "VOICE",
                title: "Sound as good as you look",
                detail: "Get your recording analysed with coaching for a deeper, steadier, more confident voice.",
                bullets: ["Full voice analysis", "Guided training", "Progress across sessions"],
                visual: .symbol("waveform"),
                tint: AIscendTheme.Colors.accentCyan
            )
        case .ratings:
            PremiumCarouselSlide(
                eyebrow: "RATINGS",
                title: "See exactly how you rate",
                detail: "Open the full breakdown behind every rating and how it compares over time.",
                bullets: ["Complete score breakdown", "Rating history", "Comparison patterns"],
                visual: .pillars,
                tint: AIscendTheme.Colors.accentCyan
            )
        case .routine:
            PremiumCarouselSlide(
                eyebrow: "FULL ROUTINE",
                title: "Your whole plan, not a preview",
                detail: "Free stops at a handful of tasks. Premium builds the complete routine from every weak area in your scan.",
                bullets: ["Every priority covered", "Mewing and jaw training", "Adjusts as you rescan"],
                visual: .mascot(.happy),
                tint: AIscendTheme.Colors.accentMint
            )
        case .peptides:
            PremiumCarouselSlide(
                eyebrow: "TRACKING",
                title: "See the trends, not just the logs",
                detail: "Premium turns your daily logs into adherence trends and inventory forecasts.",
                bullets: ["Long-term trends", "Inventory forecasting", "Deeper analysis"],
                visual: .symbol("chart.xyaxis.line"),
                tint: AIscendTheme.Colors.accentMint
            )
        }
    }

    private static let everythingSlide = PremiumCarouselSlide(
        eyebrow: "ONE UNLOCK",
        title: "Everything in AIscend, opened up",
        detail: "Premium isn’t one feature. It’s the full report, the full routine and every tool in the app.",
        bullets: ["Unlimited AI coach", "Skin Labs, Style and Mog Battle", "Every Home Screen widget"],
        visual: .mascot(.celebrating)
    )

    private static let resultsSlide = PremiumCarouselSlide(
        eyebrow: "THE 60-DAY PLAN",
        title: "Prove it worked, don't just hope it did",
        detail: "Follow the plan and Premium rescans you on day 30, so the change is a real score move you can see, not a guess.",
        bullets: ["Day-30 rescan reminder", "Rescan comparisons", "Reminders that keep you consistent"],
        visual: .curve,
        tint: AIscendTheme.Colors.accentAmber
    )
}

/// Lets the paywall skip its own teaser when a full carousel was just shown.
@MainActor
enum PremiumTeaserGate {
    private static var lastCarouselFinish: Date?

    static func noteCarouselFinished() {
        lastCarouselFinish = .now
    }

    static var carouselJustFinished: Bool {
        guard let lastCarouselFinish else { return false }
        return Date.now.timeIntervalSince(lastCarouselFinish) < 15
    }
}

/// Steps through premium slides. Swipes are off; each slide fills a short timer before
/// Next unlocks, and the last slide hands off to the paywall. The scan flows pass no
/// `onClose`, so they cannot be skipped; the in-app teaser passes one and shows an X.
struct AIscendPremiumCarousel: View {
    let slides: [PremiumCarouselSlide]
    var finalButtonTitle: String = "Unlock AIscend Premium"
    var minimumDwell: Double = 1.4
    var onClose: (() -> Void)? = nil
    let onFinish: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var index = 0
    @State private var dwell: CGFloat = 0
    @State private var canAdvance = false
    @State private var dwellTask: Task<Void, Never>?

    private var isLast: Bool { index == slides.count - 1 }

    private var activeTint: Color {
        slides.indices.contains(index) ? slides[index].tint : AIscendTheme.Colors.accentGlow
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: AIscendTheme.Spacing.small) {
                progressBar
                if let onClose {
                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(AIscendTheme.Colors.textSecondary)
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(Color.white.opacity(0.08)))
                            .overlay(Circle().stroke(Color.white.opacity(0.08), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Close")
                    .accessibilityIdentifier("premium-carousel-close")
                }
            }
            .padding(.horizontal, AIscendTheme.Spacing.screenInset)
            .padding(.top, AIscendTheme.Spacing.small)

            ZStack {
                ForEach(Array(slides.enumerated()), id: \.element.id) { slideIndex, slide in
                    if slideIndex == index {
                        slideView(slide)
                            .transition(
                                reduceMotion
                                    ? .opacity
                                    : .asymmetric(
                                        insertion: .move(edge: .trailing).combined(with: .opacity),
                                        removal: .move(edge: .leading).combined(with: .opacity)
                                    )
                            )
                    }
                }
            }
            .frame(maxHeight: .infinity)

            Button(action: advance) {
                PremiumShimmerButtonLabel(
                    title: isLast ? finalButtonTitle : "Next",
                    symbol: isLast ? "lock.open.fill" : "arrow.right"
                )
            }
            .buttonStyle(PremiumPressButtonStyle())
            .opacity(canAdvance ? 1 : 0.45)
            .disabled(!canAdvance)
            .padding(.horizontal, AIscendTheme.Spacing.screenInset)
            .padding(.bottom, AIscendTheme.Spacing.medium)
            .accessibilityIdentifier("premium-carousel-next")
        }
        // Each slide tints the canvas behind it, cross-fading as the slides change.
        .background {
            RadialGradient(
                colors: [activeTint.opacity(0.30), activeTint.opacity(0.08), .clear],
                center: UnitPoint(x: 0.5, y: 0.26),
                startRadius: 10,
                endRadius: 360
            )
            .ignoresSafeArea()
            .animation(.easeInOut(duration: 0.6), value: index)
            .allowsHitTesting(false)
        }
        .onAppear(perform: startDwell)
        .onDisappear { dwellTask?.cancel() }
        .accessibilityElement(children: .contain)
    }

    private var progressBar: some View {
        HStack(spacing: 6) {
            ForEach(slides.indices, id: \.self) { slideIndex in
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.14))
                        Capsule()
                            .fill(LinearGradient(colors: [AIscendTheme.Colors.accentGlow, activeTint], startPoint: .leading, endPoint: .trailing))
                            .frame(width: proxy.size.width * fill(for: slideIndex))
                    }
                }
                .frame(height: 4)
            }
        }
        .accessibilityLabel("Slide \(index + 1) of \(slides.count)")
    }

    private func fill(for slideIndex: Int) -> CGFloat {
        if slideIndex < index { return 1 }
        if slideIndex == index { return dwell }
        return 0
    }

    private func slideView(_ slide: PremiumCarouselSlide) -> some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 22) {
                visual(slide)
                    .frame(maxWidth: .infinity)
                    .frame(height: 250)

                VStack(alignment: .leading, spacing: 10) {
                    Text(slide.eyebrow)
                        .font(.system(size: 11, weight: .black, design: .rounded))
                        .tracking(1.6)
                        .foregroundStyle(slide.tint)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(slide.tint.opacity(0.12), in: Capsule())
                    Text(slide.title)
                        .font(.system(size: 31, weight: .black, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(slide.detail)
                        .font(.system(size: 16, weight: .medium, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                }

                VStack(spacing: 0) {
                    ForEach(Array(slide.bullets.enumerated()), id: \.offset) { bulletIndex, bullet in
                        HStack(spacing: 12) {
                            Image(systemName: "checkmark")
                                .font(.system(size: 12, weight: .black))
                                .foregroundStyle(AIscendTheme.Colors.appBackground)
                                .frame(width: 24, height: 24)
                                .background(Circle().fill(slide.tint))
                            Text(bullet)
                                .font(.system(size: 15, weight: .bold, design: .rounded))
                                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, 12)
                        if bulletIndex < slide.bullets.count - 1 {
                            Rectangle().fill(Color.white.opacity(0.06)).frame(height: 1).padding(.leading, 36)
                        }
                    }
                }
                .padding(.horizontal, AIscendTheme.Spacing.medium)
                .padding(.vertical, 4)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(AIscendTheme.Colors.surface)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(
                            LinearGradient(colors: [slide.tint.opacity(0.4), Color.white.opacity(0.05)], startPoint: .topLeading, endPoint: .bottomTrailing),
                            lineWidth: 1
                        )
                )
            }
            .padding(.horizontal, AIscendTheme.Spacing.screenInset)
            .padding(.vertical, AIscendTheme.Spacing.medium)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    @ViewBuilder
    private func visual(_ slide: PremiumCarouselSlide) -> some View {
        ZStack {
            // A soft stage: concentric rings and a glow behind each visual.
            ForEach(0..<3, id: \.self) { ring in
                Circle()
                    .stroke(slide.tint.opacity(0.10 - Double(ring) * 0.025), lineWidth: 1)
                    .frame(width: 170 + CGFloat(ring) * 64, height: 170 + CGFloat(ring) * 64)
            }
            Circle()
                .fill(RadialGradient(colors: [slide.tint.opacity(0.38), .clear], center: .center, startRadius: 4, endRadius: 140))
                .frame(width: 280, height: 280)

            switch slide.visual {
            case .mascot(let mood):
                CendiView(mood: mood, size: 170)
            case .symbol(let name):
                ZStack {
                    RoundedRectangle(cornerRadius: 42, style: .continuous)
                        .fill(LinearGradient(colors: [slide.tint.opacity(0.65), AIscendTheme.Colors.accentDeep], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 150, height: 150)
                        .overlay(
                            RoundedRectangle(cornerRadius: 42, style: .continuous)
                                .fill(LinearGradient(colors: [Color.white.opacity(0.22), .clear], startPoint: .top, endPoint: .center))
                        )
                        .overlay(RoundedRectangle(cornerRadius: 42, style: .continuous).stroke(Color.white.opacity(0.28)))
                        .shadow(color: slide.tint.opacity(0.55), radius: 30)
                    Image(systemName: name)
                        .font(.system(size: 62, weight: .bold))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.2), radius: 6, y: 3)
                }
            case .pillars:
                PremiumCarouselPillars(tint: slide.tint)
            case .curve:
                PremiumCarouselCurve(tint: slide.tint)
                    .frame(width: 300, height: 170)
            }
        }
        .accessibilityHidden(true)
    }

    private func startDwell() {
        dwellTask?.cancel()
        canAdvance = false
        dwell = 0
        if reduceMotion {
            dwell = 1
        } else {
            withAnimation(.linear(duration: minimumDwell)) { dwell = 1 }
        }
        dwellTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(minimumDwell))
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { canAdvance = true }
        }
    }

    private func advance() {
        guard canAdvance else { return }
        if isLast {
            AIscendSound.unlock.play()
            PremiumTeaserGate.noteCarouselFinished()
            onFinish()
            return
        }
        AIscendHaptics.mediumImpact()
        withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.5, dampingFraction: 0.86)) {
            index += 1
        }
        startDwell()
    }
}

private struct PremiumCarouselPillars: View {
    let tint: Color
    @State private var grown = false

    private let pillars: [(String, CGFloat)] = [("Harmony", 0.78), ("Dimorphism", 0.64), ("Angularity", 0.7), ("Symmetry", 0.86)]

    var body: some View {
        HStack(alignment: .bottom, spacing: 16) {
            ForEach(Array(pillars.enumerated()), id: \.offset) { index, pillar in
                VStack(spacing: 8) {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(LinearGradient(colors: [tint, AIscendTheme.Colors.accentPrimary], startPoint: .top, endPoint: .bottom))
                        .frame(width: 44, height: grown ? 150 * pillar.1 : 12)
                        .shadow(color: tint.opacity(0.5), radius: 10)
                        .animation(.spring(response: 0.7, dampingFraction: 0.75).delay(Double(index) * 0.1), value: grown)
                    Text(pillar.0)
                        .font(.system(size: 10, weight: .heavy, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .lineLimit(1)
                        .fixedSize()
                }
            }
        }
        .onAppear { grown = true }
    }
}

private struct PremiumCarouselCurve: View {
    let tint: Color
    @State private var progress: CGFloat = 0

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width
            let h = proxy.size.height
            let start = CGPoint(x: 8, y: h * 0.82)
            let end = CGPoint(x: w - 10, y: h * 0.14)

            ZStack(alignment: .topLeading) {
                ForEach(1..<4, id: \.self) { line in
                    Path { path in
                        let y = h * CGFloat(line) / 4
                        path.move(to: CGPoint(x: 0, y: y))
                        path.addLine(to: CGPoint(x: w, y: y))
                    }
                    .stroke(Color.white.opacity(0.06), style: StrokeStyle(lineWidth: 1, dash: [4, 6]))
                }

                curve(start: start, end: end, w: w, h: h)
                    .trim(from: 0, to: progress)
                    .stroke(
                        LinearGradient(colors: [AIscendTheme.Colors.accentPrimary, tint], startPoint: .leading, endPoint: .trailing),
                        style: StrokeStyle(lineWidth: 6, lineCap: .round)
                    )
                    .shadow(color: tint.opacity(0.6), radius: 10)

                Circle().fill(Color.white).frame(width: 14, height: 14)
                    .position(start)
                Text("Today")
                    .font(.system(size: 11, weight: .black, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .position(x: start.x + 22, y: start.y + 20)

                Circle().fill(tint).frame(width: 18, height: 18)
                    .overlay(Circle().stroke(Color.white.opacity(0.8), lineWidth: 2))
                    .shadow(color: tint, radius: 10)
                    .position(end)
                    .scaleEffect(progress > 0.95 ? 1 : 0.2)
                    .opacity(progress > 0.95 ? 1 : 0)
                Text("Your potential")
                    .font(.system(size: 11, weight: .black, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.appBackground)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(tint))
                    .position(x: end.x - 48, y: end.y - 26)
                    .opacity(progress > 0.95 ? 1 : 0)
            }
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 1.4)) { progress = 1 }
        }
    }

    private func curve(start: CGPoint, end: CGPoint, w: CGFloat, h: CGFloat) -> Path {
        Path { path in
            path.move(to: start)
            path.addCurve(
                to: end,
                control1: CGPoint(x: w * 0.45, y: start.y),
                control2: CGPoint(x: w * 0.6, y: end.y)
            )
        }
    }
}

// MARK: - Results ready gate

/// Free users after a fresh scan: a short "results are ready" reveal, then the
/// premium carousel. `onFinish` opens the paywall; dismissing it shows the free report.
struct ScanResultsReadyGateView: View {
    let record: PersistedScanRecord
    let onFinish: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showsCarousel = false
    @State private var revealed = false
    @State private var canContinue = false

    private var measuredCount: Int {
        let result = record.payload.result
        return result.frontProfile.allMetrics.count + result.sideProfile.allMetrics.count + result.ratioRankings.count
    }

    var body: some View {
        ZStack {
            AIscendBackdrop()
            ResultsAmbientLayer()

            if showsCarousel {
                AIscendPremiumCarousel(
                    slides: PremiumCarouselSlide.scanResults,
                    finalButtonTitle: "Unlock my full results",
                    onFinish: onFinish
                )
                .transition(.opacity.combined(with: .move(edge: .trailing)))
            } else {
                readyPage
                    .transition(.opacity)
            }
        }
        .preferredColorScheme(.dark)
        .accessibilityIdentifier("scan-results-ready-gate")
        .onAppear {
            AIScendPaywallAnalytics.track("scan_results_ready_gate_shown", params: [:])
            withAnimation(reduceMotion ? nil : .spring(response: 0.7, dampingFraction: 0.8).delay(0.15)) {
                revealed = true
            }
            AIscendSound.reveal.play()
            DispatchQueue.main.asyncAfter(deadline: .now() + (reduceMotion ? 0.2 : 1.6)) {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { canContinue = true }
            }
        }
    }

    private var readyPage: some View {
        VStack(spacing: AIscendTheme.Spacing.large) {
            Spacer(minLength: 20)

            CendiView(mood: revealed ? .celebrating : .scanning, size: 160)
                .scaleEffect(revealed || reduceMotion ? 1 : 0.8)

            VStack(spacing: AIscendTheme.Spacing.small) {
                Text("YOUR RESULTS ARE READY")
                    .font(.system(size: 12, weight: .black, design: .rounded))
                    .tracking(1.8)
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                Text("We’ve read your face.")
                    .font(.system(size: 34, weight: .black, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .multilineTextAlignment(.center)
                Text("Inside you’ll find your facial features’ strongest areas — and the flaws holding you back.")
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .opacity(revealed ? 1 : 0)
            .offset(y: revealed || reduceMotion ? 0 : 16)

            HStack(spacing: AIscendTheme.Spacing.small) {
                teaserCard(title: "Strong areas", symbol: "star.fill", tint: AIscendTheme.Colors.accentMint)
                teaserCard(title: "Flaws to fix", symbol: "scope", tint: AIscendTheme.Colors.accentAmber)
            }
            .opacity(revealed ? 1 : 0)
            .offset(y: revealed || reduceMotion ? 0 : 24)

            if measuredCount > 0 {
                Text("\(measuredCount) measurements analysed")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
            }

            Spacer(minLength: 10)

            Button {
                AIscendHaptics.mediumImpact()
                withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.55, dampingFraction: 0.86)) {
                    showsCarousel = true
                }
            } label: {
                AIscendButtonLabel(title: "See what’s inside", trailingSymbol: "arrow.right")
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
            .disabled(!canContinue)
            .opacity(canContinue ? 1 : 0.45)
            .accessibilityIdentifier("scan-results-ready-continue")
        }
        .padding(.horizontal, AIscendTheme.Spacing.screenInset)
        .padding(.bottom, AIscendTheme.Spacing.medium)
    }

    private func teaserCard(title: String, symbol: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: symbol)
                .font(.system(size: 14, weight: .heavy, design: .rounded))
                .foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 6) {
                ForEach(0..<3, id: \.self) { row in
                    Capsule()
                        .fill(Color.white.opacity(0.22))
                        .frame(width: CGFloat(110 - row * 22), height: 9)
                }
            }
            .blur(radius: 3)
            .overlay(alignment: .trailing) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
            }
        }
        .padding(AIscendTheme.Spacing.medium)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white.opacity(0.06)))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(tint.opacity(0.3), lineWidth: 1))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title), inside your report")
    }
}

// MARK: - Affirmation

/// Shown after the report, before the routine builder. It sits on the results
/// screen's own backdrop, so the hand-off from the report is one continuous fade.
struct ScanStepAffirmationView: View {
    let name: String
    let onBuildRoutine: () -> Void
    var onViewPreviousScans: (() -> Void)?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 0 → nothing, 1 → mascot, 2 → headline, 3...5 → rows, 6 → button.
    @State private var stage = 0
    @State private var isLeaving = false

    private var headline: String {
        name.isEmpty ? "Well done." : "Well done, \(name)."
    }

    private let rows: [(symbol: String, tint: Color, text: String)] = [
        ("checkmark.seal.fill", AIscendTheme.Colors.accentMint, "You’ve read your results. Most people never look this closely."),
        ("wand.and.stars", AIscendTheme.Colors.accentGlow, "Now let’s build your routine around what you just learned."),
        ("clock.arrow.circlepath", AIscendTheme.Colors.accentCyan, "This scan is saved in Previous Scans — rescan anytime and see your change.")
    ]

    var body: some View {
        VStack(spacing: AIscendTheme.Spacing.large) {
            Spacer(minLength: 20)

            CendiView(mood: stage >= 2 ? .celebrating : .happy, size: 150, wavesOnAppear: true)
                .scaleEffect(stage >= 1 ? 1 : 0.86)
                .opacity(stage >= 1 ? 1 : 0)

            VStack(spacing: AIscendTheme.Spacing.small) {
                Text(headline)
                    .font(.system(size: 36, weight: .black, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .multilineTextAlignment(.center)
                Text("You’ve taken another step.")
                    .font(.system(size: 22, weight: .heavy, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    .multilineTextAlignment(.center)
            }
            .opacity(stage >= 2 ? 1 : 0)
            .offset(y: stage >= 2 ? 0 : 10)

            VStack(spacing: AIscendTheme.Spacing.small) {
                ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                    affirmationRow(symbol: row.symbol, tint: row.tint, text: row.text)
                        .opacity(stage >= 3 + index ? 1 : 0)
                        .offset(y: stage >= 3 + index ? 0 : 12)
                }
            }

            Spacer(minLength: 10)

            VStack(spacing: AIscendTheme.Spacing.xSmall) {
                Button {
                    guard !isLeaving else { return }
                    isLeaving = true
                    AIscendHaptics.selection()
                    onBuildRoutine()
                } label: {
                    AIscendButtonLabel(title: "Build my routine", leadingSymbol: "sparkles", trailingSymbol: "arrow.right")
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
                .accessibilityIdentifier("scan-affirmation-build-routine")

                if let onViewPreviousScans {
                    Button("View my previous scans", action: onViewPreviousScans)
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .frame(minHeight: 40)
                }
            }
            .opacity(stage >= 6 ? 1 : 0)
            .offset(y: stage >= 6 ? 0 : 8)
            .allowsHitTesting(stage >= 6)
        }
        .padding(.horizontal, AIscendTheme.Spacing.screenInset)
        .padding(.bottom, AIscendTheme.Spacing.medium)
        .preferredColorScheme(.dark)
        .accessibilityIdentifier("scan-step-affirmation")
        .task {
            if reduceMotion {
                stage = 6
                return
            }
            // One gentle, evenly paced cascade instead of two bouncy jumps.
            try? await Task.sleep(for: .milliseconds(180))
            for next in 1...6 {
                guard !Task.isCancelled else { return }
                withAnimation(.easeOut(duration: 0.5)) { stage = next }
                if next == 2 { AIscendHaptics.success() }
                try? await Task.sleep(for: .milliseconds(next <= 2 ? 320 : 200))
            }
        }
    }

    private func affirmationRow(symbol: String, tint: Color, text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 36, height: 36)
                .background(Circle().fill(tint.opacity(0.15)))
            Text(text)
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white.opacity(0.06)))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Color.white.opacity(0.08)))
    }
}

// MARK: - Skin Labs push

/// After the routine is built, Cendi introduces Skin Labs over four short beats
/// (why skin, what it reads, what you get, how long) before the scan starts.
/// Cosmetic signals only: nothing here may read as a diagnosis.
struct ScanSkinLabsPushView: View {
    let onScanSkin: (() -> Void)?
    let onContinue: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var beat = 0
    @State private var cendiEvent: CendiEvent?

    private struct Beat {
        let eyebrow: String
        let title: String
        let line: String
        let mood: AIscendMascot.Mood
    }

    private let beats: [Beat] = [
        Beat(
            eyebrow: "WHY SKIN",
            title: "Your fastest visible win",
            line: "Your face scan read your structure, and that barely moves. Skin is different: it answers to what you do every day, so it’s where change shows first.",
            mood: .happy
        ),
        Beat(
            eyebrow: "WHAT I LOOK AT",
            title: "One photo, four skin signals",
            line: "I map your face into zones and read the surface: texture, pores, tone and hydration. It’s about how your skin looks, not a medical check.",
            mood: .scanning
        ),
        Beat(
            eyebrow: "WHAT YOU GET",
            title: "A routine matched to your skin",
            line: "Then I build your skin routine from what I find, with timers that tell you when to apply, wait and rinse. Every rescan shows what changed.",
            mood: .proud
        ),
        Beat(
            eyebrow: "HOW LONG",
            title: "About 4 minutes, hands-free",
            line: "Take one photo, then put your phone down. I keep working in the background, show progress on your Lock Screen and ping you when it’s ready.",
            mood: .happy
        )
    ]

    private var isLastBeat: Bool { beat == beats.count - 1 }

    var body: some View {
        let current = beats[beat]

        VStack(spacing: AIscendTheme.Spacing.medium) {
            Spacer(minLength: 8)

            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [AIscendTheme.Colors.accentCyan.opacity(0.32), .clear], center: .center, startRadius: 4, endRadius: 100))
                    .frame(width: 200, height: 200)
                CendiView(mood: current.mood, size: 112, wavesOnAppear: true, outfit: .skincare, event: cendiEvent)
                Image(systemName: "drop.fill")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(AIscendTheme.Colors.accentCyan))
                    .offset(x: 46, y: 42)
                    .accessibilityHidden(true)
            }
            .frame(height: 170)

            CendiBubble(text: current.line, tint: AIscendTheme.Colors.accentCyan, fontSize: 16, tailEdge: .top, alignment: .center)

            beatCard(beat)
                .id(beat)
                .transition(reduceMotion ? .opacity : .asymmetric(
                    insertion: .opacity.combined(with: .move(edge: .trailing)),
                    removal: .opacity.combined(with: .move(edge: .leading))
                ))

            Spacer(minLength: 8)

            HStack(spacing: 6) {
                ForEach(beats.indices, id: \.self) { index in
                    Capsule()
                        .fill(index == beat ? AIscendTheme.Colors.accentCyan : Color.white.opacity(0.18))
                        .frame(width: index == beat ? 22 : 7, height: 7)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Step \(beat + 1) of \(beats.count)")

            VStack(spacing: AIscendTheme.Spacing.xSmall) {
                if !isLastBeat {
                    Button(action: advance) {
                        AIscendButtonLabel(title: "Next", trailingSymbol: "arrow.right")
                    }
                    .buttonStyle(AIscendButtonStyle(variant: .primary))
                    .accessibilityIdentifier("post-scan-skin-labs-next")
                } else if let onScanSkin {
                    Button(action: onScanSkin) {
                        AIscendButtonLabel(title: "Start my Skin Labs scan", leadingSymbol: "camera.aperture", trailingSymbol: "arrow.right")
                    }
                    .buttonStyle(AIscendButtonStyle(variant: .primary))
                    .accessibilityIdentifier("post-scan-skin-labs-start")
                }

                Button(action: onContinue) {
                    Text(onScanSkin == nil ? "Go to my routine" : "Later — go to my routine")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("post-scan-skin-labs-later")
            }
        }
        .padding(.horizontal, AIscendTheme.Spacing.screenInset)
        .padding(.bottom, AIscendTheme.Spacing.medium)
        .accessibilityIdentifier("post-scan-skin-labs-push")
    }

    private func advance() {
        guard !isLastBeat else { return }
        AIscendHaptics.selection()
        withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.45, dampingFraction: 0.86)) {
            beat += 1
        }
        cendiEvent = CendiEvent(beat == beats.count - 1 ? .smallSuccess : .encourage)
    }

    private func beatCard(_ index: Int) -> some View {
        let beat = beats[index]
        return VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(beat.eyebrow)
                    .font(.system(size: 11, weight: .black, design: .rounded))
                    .tracking(1.6)
                    .foregroundStyle(AIscendTheme.Colors.accentCyan)
                Text(beat.title)
                    .font(.system(size: 22, weight: .black, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
            }
            beatVisual(index)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(AIscendTheme.Colors.surfaceGlass))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(AIscendTheme.Colors.accentCyan.opacity(0.22), lineWidth: 1))
    }

    @ViewBuilder
    private func beatVisual(_ index: Int) -> some View {
        switch index {
        case 0:
            HStack(spacing: 10) {
                compareTile(symbol: "cube", title: "Structure", detail: "Changes slowly", tint: AIscendTheme.Colors.textMuted, highlighted: false)
                compareTile(symbol: "arrow.up.right", title: "Skin", detail: "Responds to daily care", tint: AIscendTheme.Colors.accentCyan, highlighted: true)
            }
        case 1:
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                signalChip("square.grid.3x3", "Texture")
                signalChip("circle.dotted", "Pores & blemishes")
                signalChip("paintpalette", "Tone & redness")
                signalChip("drop", "Hydration & oil")
            }
        case 2:
            VStack(spacing: 10) {
                HStack(spacing: 6) {
                    timerStep("hand.point.up.left", "Apply", "1 min")
                    Image(systemName: "chevron.right").font(.system(size: 10, weight: .black)).foregroundStyle(AIscendTheme.Colors.textMuted)
                    timerStep("hourglass", "Wait", "2 min")
                    Image(systemName: "chevron.right").font(.system(size: 10, weight: .black)).foregroundStyle(AIscendTheme.Colors.textMuted)
                    timerStep("water.waves", "Rinse", "30 s")
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Example routine step: apply, wait, then rinse, each on a timer")
                Label("Progress tracked with every rescan", systemImage: "chart.line.uptrend.xyaxis")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.accentMint)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        default:
            liveActivityPreview
        }
    }

    private func compareTile(symbol: String, title: String, detail: String, tint: Color, highlighted: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 32, height: 32)
                .background(Circle().fill(tint.opacity(0.16)))
            Text(title)
                .font(.system(size: 15, weight: .heavy, design: .rounded))
                .foregroundStyle(highlighted ? AIscendTheme.Colors.textPrimary : AIscendTheme.Colors.textSecondary)
            Text(detail)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: 112, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(highlighted ? 0.08 : 0.04)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(highlighted ? tint.opacity(0.45) : Color.white.opacity(0.06), lineWidth: 1))
        .accessibilityElement(children: .combine)
    }

    private func signalChip(_ symbol: String, _ title: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.accentCyan)
                .frame(width: 18)
            Text(title)
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .frame(minHeight: 40)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.06)))
    }

    private func timerStep(_ symbol: String, _ title: String, _ time: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.accentCyan)
            Text(title)
                .font(.system(size: 13, weight: .heavy, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
            Text(time)
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .fixedSize()
                .foregroundStyle(AIscendTheme.Colors.textMuted)
        }
        .frame(maxWidth: .infinity, minHeight: 72)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.06)))
    }

    /// A stand-in for the real Skin Labs Live Activity, so "Lock Screen" means something.
    private var liveActivityPreview: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "sparkles")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(AIscendTheme.Colors.accentGlow.opacity(0.5)))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Skin Labs")
                        .font(.system(size: 14, weight: .heavy, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    Text("Analysing skin texture")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                Text("~4 min")
                    .font(.system(size: 13, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize()
                    .foregroundStyle(AIscendTheme.Colors.accentCyan)
            }
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.12))
                    Capsule()
                        .fill(LinearGradient(colors: [AIscendTheme.Colors.accentGlow, AIscendTheme.Colors.accentCyan], startPoint: .leading, endPoint: .trailing))
                        .frame(width: proxy.size.width * 0.38)
                }
            }
            .frame(height: 6)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color(hex: "0B0618").opacity(0.85)))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Color.white.opacity(0.1), lineWidth: 1))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Example Lock Screen progress: Skin Labs, analysing skin texture, about 4 minutes")
    }
}

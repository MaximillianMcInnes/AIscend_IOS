//
//  EntrySlideshowOnboardingView.swift
//  AIscend
//

import SwiftUI

private enum EntrySlideshowVisual {
    case screenshot(String)
    case ascentPath
    case toolkit

    var imageName: String {
        switch self {
        case .screenshot(let name):
            name
        case .ascentPath, .toolkit:
            ""
        }
    }

}

private struct EntrySlideshowPage: Identifiable {
    let id: Int
    let visual: EntrySlideshowVisual
    let badge: String
    let title: String
    let subtitle: String

    var imageName: String { visual.imageName }
}

struct EntrySlideshowOnboardingView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Bindable var model: AppModel
    @AppStorage(EntryWelcomeProgressStore.pageKey) private var selection: Int = 0
    @State private var openingContentVisible = false
    @State private var visualIsRevealed = false
    @State private var auroraDrifts = false
    /// The unskippable Cendi intro after "Get started" (streamlined journey only).
    @State private var showsCendiIntro = false

    /// Both journeys show every slide; the streamlined one then plays Cendi's intro.
    private var pages: [EntrySlideshowPage] { Self.classicPages }

    private var showsCendi: Bool {
        EntryOnboardingVariant.current == .streamlined
    }

    private static let classicPages: [EntrySlideshowPage] = [
        EntrySlideshowPage(
            id: 0,
            visual: .screenshot("AISCEND_IMAGE_1"),
            badge: "Dashboard",
            title: "Welcome to AIscend",
            subtitle: "Scan your face, get your plan, and watch yourself level up."
        ),
        EntrySlideshowPage(
            id: 1,
            visual: .ascentPath,
            badge: "Your path",
            title: "You’re not stuck",
            subtitle: "Your clear path from face scan to visible progress."
        ),
        EntrySlideshowPage(
            id: 2,
            visual: .toolkit,
            badge: "Your toolkit",
            title: "More than a face scan",
            subtitle: "Skin Labs, optional ratings, and protocol tracking—with clear limits."
        ),
        EntrySlideshowPage(
            id: 3,
            visual: .screenshot("AISCEND_IMAGE_2"),
            badge: "Face scan",
            title: "Upload your face",
            subtitle: "Take or upload a scan, then see clear results you can act on."
        ),
        EntrySlideshowPage(
            id: 4,
            visual: .screenshot("AISCEND_IMAGE_3"),
            badge: "Routine",
            title: "Get your custom routine",
            subtitle: "Turn your scan into daily steps for skin, habits, and consistency."
        ),
        EntrySlideshowPage(
            id: 5,
            visual: .screenshot("AISCEND_IMAGE_4"),
            badge: "Progress",
            title: "Track visible progress",
            subtitle: "Compare updates over time and see what is actually changing."
        )
    ]

    var body: some View {
        Group {
            if showsCendiIntro {
                CendiWelcomeView(onFinish: finishIntro)
                    .aiscendScreen("welcome_cendi")
                    .transition(.opacity)
            } else {
                slideshow
            }
        }
        .onAppear { AnalyticsManager.trackOnboardingStarted() }
    }

    private var slideshow: some View {
        GeometryReader { geometry in
            let metrics = EntrySlideshowMetrics(size: geometry.size, safeAreaInsets: geometry.safeAreaInsets)

            ZStack(alignment: .top) {
                purpleBackground

                Circle()
                    .fill(Color(red: 0.45, green: 0.87, blue: 1.00).opacity(0.08))
                    .frame(width: 320, height: 320)
                    .blur(radius: 64)
                    .offset(x: auroraDrifts ? 170 : 110, y: auroraDrifts ? -260 : -190)
                    .allowsHitTesting(false)

                VStack(spacing: 0) {
                    TabView(selection: $selection) {
                        ForEach(Array(pages.enumerated()), id: \.element.id) { index, page in
                            phoneStage(page: page, metrics: metrics)
                                .tag(index)
                        }
                    }
                    .tabViewStyle(.page(indexDisplayMode: .never))
                    .frame(height: metrics.stageHeight)
                    .clipped()
                    .opacity(openingContentVisible ? 1 : 0)
                    .offset(y: openingContentVisible || reduceMotion ? 0 : 18)

                    Spacer(minLength: metrics.bottomHeight - metrics.panelOverlap)
                }

                // Slide one is the live hero render, so it carries no badge.
                HStack {
                    if case .screenshot = currentPage.visual, currentPage.id != 0 {
                        slideBadge(page: currentPage, metrics: metrics)
                    }
                    Spacer(minLength: 8)
                }
                    .padding(.horizontal, metrics.sideInset)
                    .padding(.top, 8)
                    .opacity(openingContentVisible ? 1 : 0)

                bottomPanel(metrics: metrics)
                    .zIndex(1)
                    .frame(height: metrics.bottomHeight)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .opacity(openingContentVisible ? 1 : 0)
                    .offset(y: openingContentVisible || reduceMotion ? 0 : 34)
                    .ignoresSafeArea(edges: .bottom)
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            // A saved slide from the longer intro may not exist in this one.
            if selection >= pages.count {
                selection = pages.count - 1
            }
            startOpeningMotion()
            logSlideViewed()
        }
        .aiscendScreen("welcome")
        .onChange(of: selection) { _, _ in
            revealActivePage()
            logSlideViewed()
        }
    }

    private func logSlideViewed() {
        // `finishIntro` rewinds `selection` for next time; that is not a real view.
        guard !model.hasCompletedEntryIntro else { return }
        AnalyticsManager.trackOnboardingStep(
            .onboardingIntroSlideViewed,
            step: "welcome_\(currentPage.badge.lowercased().replacingOccurrences(of: " ", with: "_"))",
            index: min(max(selection, 0), pages.count - 1),
            total: pages.count
        )
    }

    private var currentPage: EntrySlideshowPage {
        pages[min(selection, pages.count - 1)]
    }

    private var isLastPage: Bool {
        selection == pages.count - 1
    }

    /// Same canvas as the onboarding flow, with a purple glow behind the preview,
    /// so "Let’s start" hands off without the old bright-purple-to-black jump.
    private var purpleBackground: some View {
        ZStack {
            EntryOnboardingStyle.canvas

            RadialGradient(
                colors: [
                    AIscendTheme.Colors.accentPrimary.opacity(0.3),
                    AIscendTheme.Colors.accentDeep.opacity(0.15),
                    .clear
                ],
                center: UnitPoint(x: 0.5, y: 0.32),
                startRadius: 10,
                endRadius: 380
            )
            .scaleEffect(auroraDrifts ? 1.06 : 0.96)
        }
        .ignoresSafeArea()
    }

    /// The original slide badge ("Dashboard", "Face scan"…) on each phone render.
    private func slideBadge(page: EntrySlideshowPage, metrics: EntrySlideshowMetrics) -> some View {
        HStack(spacing: 8) {
            Circle()
                .fill(EntryOnboardingStyle.purple)
                .frame(width: metrics.badgeDotSize, height: metrics.badgeDotSize)
            Text(page.badge)
                .font(.system(size: metrics.calloutFontSize, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .padding(.horizontal, metrics.calloutHorizontalPadding)
        .frame(height: metrics.calloutHeight)
        .background(Capsule(style: .continuous).fill(Color.black.opacity(0.58)))
        .accessibilityHidden(true)
    }

    private func phoneStage(page: EntrySlideshowPage, metrics: EntrySlideshowMetrics) -> some View {
        ZStack {
            introVisual(page: page, metrics: metrics)
                .frame(width: metrics.previewWidth, height: metrics.previewHeight)
                .accessibilityLabel("\(page.badge). \(page.title)")
                .offset(y: metrics.phoneYOffset)
                .scaleEffect(selection == page.id && visualIsRevealed ? 1 : 0.965)
                .opacity(selection == page.id && visualIsRevealed ? 1 : 0.52)
                .blur(radius: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private func introVisual(page: EntrySlideshowPage, metrics: EntrySlideshowMetrics) -> some View {
        switch page.visual {
        case .screenshot(let imageName):
            // The phone renders sit on a black square; EntryOpenImage clips them to the
            // phone's own outline so no box or black corners show around the device.
            Group {
                if page.id == 0 {
                    EntryWelcomeLiveRender(imageName: imageName, isActive: selection == page.id)
                } else {
                    EntryOpenImage(name: imageName)
                }
            }
                .shadow(color: Color.black.opacity(0.32), radius: 26, x: 0, y: 18)
                .shadow(color: Color(red: 0.60, green: 0.27, blue: 0.96).opacity(0.30), radius: 34, x: 0, y: 0)

        case .ascentPath:
            EntryAscentPathVisual(
                cornerRadius: metrics.previewCornerRadius,
                isActive: selection == page.id
            )
        case .toolkit:
            EntryToolkitVisual(
                cornerRadius: metrics.previewCornerRadius,
                isActive: selection == page.id
            )
        }
    }

    private func phoneMock(page: EntrySlideshowPage, metrics: EntrySlideshowMetrics) -> some View {
        ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: metrics.phoneCornerRadius, style: .continuous)
                .fill(Color.white.opacity(0.88))
                .overlay(
                    RoundedRectangle(cornerRadius: metrics.phoneCornerRadius, style: .continuous)
                        .stroke(Color.white.opacity(0.55), lineWidth: metrics.phoneBorderWidth)
                )

            RoundedRectangle(cornerRadius: metrics.phoneCornerRadius - 5, style: .continuous)
                .fill(Color.black)
                .padding(metrics.phoneInset)

            VStack(alignment: .leading, spacing: metrics.phoneContentSpacing) {
                phoneTopBar(metrics: metrics)

                HStack(spacing: metrics.phoneContentSpacing) {
                    miniMetric(title: "Current", value: "71", highlighted: false, metrics: metrics)
                    miniMetric(title: "Predicted", value: "83", highlighted: true, metrics: metrics)
                }

                Text("Optimize up to 12 points 📈")
                    .font(.system(size: metrics.phoneBodyFontSize, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .frame(maxWidth: .infinity)
                    .frame(height: metrics.phoneStripHeight)
                    .background(RoundedRectangle(cornerRadius: metrics.phoneCardRadius).fill(Color.white.opacity(0.10)))

                slideImagePlaceholder(page: page, metrics: metrics)

                Text("Stronger than 76.7% of your age 🌎")
                    .font(.system(size: metrics.phoneBodyFontSize, weight: .bold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.82))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity)
                    .frame(height: metrics.phoneStripHeight)
                    .background(RoundedRectangle(cornerRadius: metrics.phoneCardRadius).fill(Color(red: 0.39, green: 0.20, blue: 0.65).opacity(0.42)))

                HStack(spacing: metrics.phoneContentSpacing) {
                    miniStat(title: "Dream score odds", value: "68%", metrics: metrics)
                    miniStat(title: "Growth complete", value: "89.8%", metrics: metrics)
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, metrics.phoneHorizontalPadding)
            .padding(.top, metrics.phoneTopPadding)
            .padding(.bottom, metrics.phoneHorizontalPadding)

            RoundedRectangle(cornerRadius: metrics.notchHeight * 0.5, style: .continuous)
                .fill(Color.black)
                .frame(width: metrics.notchWidth, height: metrics.notchHeight)
                .padding(.top, metrics.phoneInset + 4)
        }
        .aspectRatio(0.53, contentMode: .fit)
        .shadow(color: Color.black.opacity(0.24), radius: 26, x: 0, y: 18)
    }

    private func phoneTopBar(metrics: EntrySlideshowMetrics) -> some View {
        HStack {
            Text("Last report")
                .font(.system(size: metrics.phoneTitleFontSize, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)

            Spacer()

            Image(systemName: "gearshape.fill")
                .font(.system(size: metrics.phoneIconFontSize, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: metrics.phoneIconSize, height: metrics.phoneIconSize)
                .background(Circle().fill(Color.white.opacity(0.12)))
        }
    }

    private func slideImagePlaceholder(page: EntrySlideshowPage, metrics: EntrySlideshowMetrics) -> some View {
        ZStack {
            if UIImage(named: page.imageName) != nil {
                Image(page.imageName)
                    .resizable()
                    .scaledToFill()
            } else {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(Color.white.opacity(0.07))

                Path { path in
                    path.move(to: CGPoint(x: 20, y: 132))
                    path.addCurve(to: CGPoint(x: 145, y: 96), control1: CGPoint(x: 56, y: 124), control2: CGPoint(x: 88, y: 108))
                    path.addCurve(to: CGPoint(x: 270, y: 66), control1: CGPoint(x: 190, y: 82), control2: CGPoint(x: 218, y: 70))
                    path.addLine(to: CGPoint(x: 330, y: 66))
                }
                .stroke(Color(red: 0.58, green: 0.27, blue: 0.96), style: StrokeStyle(lineWidth: 4, lineCap: .round))

                Circle()
                    .stroke(.white, lineWidth: 6)
                    .fill(Color(red: 0.58, green: 0.27, blue: 0.96))
                    .frame(width: 34, height: 34)
                    .offset(x: -8, y: 8)
            }
        }
        .frame(height: metrics.chartHeight)
        .clipShape(RoundedRectangle(cornerRadius: metrics.phoneCardRadius, style: .continuous))
    }

    private func miniMetric(title: String, value: String, highlighted: Bool = false, metrics: EntrySlideshowMetrics) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: metrics.phoneSmallFontSize, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(0.72))
                .lineLimit(1)

            Text(value)
                .font(.system(size: metrics.phoneMetricFontSize, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(metrics.phoneCardPadding)
        .frame(height: metrics.metricCardHeight)
        .background(
            RoundedRectangle(cornerRadius: metrics.phoneCardRadius, style: .continuous)
                .fill(highlighted ? Color(red: 0.56, green: 0.30, blue: 0.91) : Color.white.opacity(0.10))
        )
    }

    private func miniStat(title: String, value: String, metrics: EntrySlideshowMetrics) -> some View {
        VStack(spacing: metrics.miniStatSpacing) {
            Text(title)
                .font(.system(size: metrics.phoneTinyFontSize, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(0.64))
                .lineLimit(1)
                .minimumScaleFactor(0.75)

            Text(value)
                .font(.system(size: metrics.phoneStatFontSize, weight: .bold, design: .rounded))
                .foregroundStyle(.white.opacity(0.86))
                .lineLimit(1)
                .minimumScaleFactor(0.75)

            Capsule(style: .continuous)
                .fill(Color(red: 0.62, green: 0.34, blue: 0.95).opacity(0.86))
                .frame(height: metrics.statBarHeight)
        }
        .frame(maxWidth: .infinity)
        .padding(metrics.phoneCardPadding)
        .frame(height: metrics.statCardHeight)
        .background(
            RoundedRectangle(cornerRadius: metrics.phoneCardRadius, style: .continuous)
                .fill(Color.white.opacity(0.08))
        )
    }

    private func bottomPanel(metrics: EntrySlideshowMetrics) -> some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)

            VStack(spacing: metrics.panelSectionSpacing) {
                VStack(spacing: metrics.textSpacing) {
                    Text(currentPage.title)
                        .font(.system(size: metrics.titleFontSize, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .lineLimit(1)
                        .minimumScaleFactor(0.58)
                        .allowsTightening(true)

                    Text(currentPage.subtitle)
                        .font(.system(size: metrics.subtitleFontSize, weight: .regular, design: .rounded))
                        .foregroundStyle(.white.opacity(0.72))
                        .multilineTextAlignment(.center)
                        .lineSpacing(metrics.subtitleLineSpacing)
                        .lineLimit(3)
                        .minimumScaleFactor(0.8)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, metrics.subtitleHorizontalPadding)
                }

                pageDots(metrics: metrics)

                Button(action: handlePrimaryAction) {
                    Text(isLastPage ? (showsCendi ? "Get started" : "Let’s start") : "Next")
                        .font(.system(size: metrics.buttonFontSize, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: metrics.buttonHeight)
                        .background(
                            Capsule(style: .continuous)
                                .fill(
                                    LinearGradient(
                                        colors: [
                                            Color(red: 0.56, green: 0.29, blue: 0.91),
                                            Color(red: 0.68, green: 0.43, blue: 0.98)
                                        ],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .shadow(color: Color(red: 0.55, green: 0.24, blue: 0.93).opacity(0.36), radius: 28, x: 0, y: 14)
                        )
                }
                .buttonStyle(.plain)
                .padding(.top, metrics.buttonTopPadding)

                Button(action: finishOnboarding) {
                    Text("You already have an account?")
                        .font(.system(size: metrics.accountFontSize, weight: .regular, design: .rounded))
                        .foregroundStyle(.white.opacity(0.84))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, metrics.sideInset)
            .padding(.top, metrics.panelTopPadding)
            .padding(.bottom, metrics.panelBottomPadding)
            .frame(maxWidth: .infinity)
            .frame(height: metrics.bottomHeight)
            .background(
                UnevenRoundedRectangle(
                    topLeadingRadius: metrics.panelCornerRadius,
                    bottomLeadingRadius: 0,
                    bottomTrailingRadius: 0,
                    topTrailingRadius: metrics.panelCornerRadius,
                    style: .continuous
                )
                .fill(EntryOnboardingStyle.canvasBottom)
                .overlay(
                    UnevenRoundedRectangle(
                        topLeadingRadius: metrics.panelCornerRadius,
                        bottomLeadingRadius: 0,
                        bottomTrailingRadius: 0,
                        topTrailingRadius: metrics.panelCornerRadius,
                        style: .continuous
                    )
                    .stroke(
                        LinearGradient(
                            colors: [Color.white.opacity(0.14), .clear],
                            startPoint: .top,
                            endPoint: .center
                        ),
                        lineWidth: 1
                    )
                )
                .shadow(color: Color.black.opacity(0.35), radius: 30, y: -8)
            )
        }
    }

    private func pageDots(metrics: EntrySlideshowMetrics) -> some View {
        HStack(spacing: metrics.dotSpacing) {
            ForEach(pages.indices, id: \.self) { index in
                Capsule(style: .continuous)
                    .fill(index == selection ? Color(red: 0.58, green: 0.27, blue: 0.96) : Color.white.opacity(0.18))
                    .frame(width: index == selection ? metrics.activeDotWidth : metrics.dotSize, height: metrics.dotSize)
                    .animation(.smooth(duration: 0.22), value: selection)
                    .accessibilityLabel("\(pages[index].badge) slide")
                    .accessibilityValue(index == selection ? "Current" : "Not selected")
            }
        }
    }

    private func handlePrimaryAction() {
        guard !isLastPage else {
            if showsCendi {
                withAnimation(.smooth(duration: 0.5)) { showsCendiIntro = true }
            } else {
                finishIntro()
            }
            return
        }

        withAnimation(.smooth(duration: 0.28)) {
            selection += 1
        }
    }

    private func finishOnboarding() {
        selection = 0
        withAnimation(.smooth(duration: 0.35)) {
            model.completeEntryOnboarding()
        }
    }

    private func finishIntro() {
        AnalyticsManager.trackOnboardingIntroCompleted(totalSlides: pages.count)
        selection = 0
        withAnimation(.smooth(duration: 0.35)) {
            model.completeEntryIntro()
        }
    }

    private func startOpeningMotion() {
        selection = min(max(selection, 0), pages.count - 1)

        if reduceMotion {
            openingContentVisible = true
            visualIsRevealed = true
            auroraDrifts = true
            return
        }

        openingContentVisible = false
        visualIsRevealed = false

        withAnimation(.spring(response: 0.62, dampingFraction: 0.88).delay(0.05)) {
            openingContentVisible = true
        }
        withAnimation(.spring(response: 0.58, dampingFraction: 0.84).delay(0.14)) {
            visualIsRevealed = true
        }
        withAnimation(.easeInOut(duration: 4.8).repeatForever(autoreverses: true)) {
            auroraDrifts = true
        }
    }

    private func revealActivePage() {
        guard !reduceMotion else {
            visualIsRevealed = true
            return
        }

        visualIsRevealed = true
    }
}

private struct EntryAscentStage {
    let title: String
    let detail: String
    let symbol: String
    let tint: Color
}

private struct EntryToolkitVisual: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let cornerRadius: CGFloat
    let isActive: Bool

    @State private var reveal = false

    private let features = [
        ("Skin Labs", "Cosmetic skin signals—not a diagnosis", "sparkles", Color(red: 0.38, green: 0.88, blue: 0.78)),
        ("Ratings", "AI-estimated visual scores—not your worth", "star.bubble.fill", Color(red: 1.00, green: 0.72, blue: 0.35)),
        ("Protocols", "Log peptides, supplements, and wellbeing", "waveform.path.ecg.rectangle.fill", Color(red: 0.74, green: 0.52, blue: 1.00))
    ]

    var body: some View {
        GeometryReader { geometry in
            let scale = min(geometry.size.width / 292, geometry.size.height / 455)

            ZStack {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.055, green: 0.035, blue: 0.09),
                                Color(red: 0.13, green: 0.045, blue: 0.25),
                                .black
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )

                Circle()
                    .fill(Color(red: 0.59, green: 0.27, blue: 0.97).opacity(0.24))
                    .frame(width: 230 * scale, height: 230 * scale)
                    .blur(radius: 42 * scale)
                    .offset(x: 110 * scale, y: -180 * scale)

                VStack(alignment: .leading, spacing: 12 * scale) {
                    Text("BUILT-IN LABS")
                        .font(.system(size: 11 * scale, weight: .black, design: .rounded))
                        .tracking(1.4 * scale)
                        .foregroundStyle(Color(red: 0.74, green: 0.52, blue: 1.00))

                    Text("One place to\nlearn and track.")
                        .font(.system(size: 28 * scale, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .lineSpacing(-1 * scale)

                    VStack(spacing: 9 * scale) {
                        ForEach(Array(features.enumerated()), id: \.offset) { index, feature in
                            HStack(spacing: 11 * scale) {
                                Image(systemName: feature.2)
                                    .font(.system(size: 15 * scale, weight: .bold))
                                    .foregroundStyle(feature.3)
                                    .frame(width: 38 * scale, height: 38 * scale)
                                    .background(Circle().fill(feature.3.opacity(0.14)))

                                VStack(alignment: .leading, spacing: 3 * scale) {
                                    Text(feature.0)
                                        .font(.system(size: 14 * scale, weight: .black, design: .rounded))
                                        .foregroundStyle(.white)
                                    Text(feature.1)
                                        .font(.system(size: 10 * scale, weight: .semibold, design: .rounded))
                                        .foregroundStyle(Color.white.opacity(0.60))
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.75)
                                }

                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 12 * scale)
                            .frame(height: 58 * scale)
                            .background(RoundedRectangle(cornerRadius: 17 * scale, style: .continuous).fill(Color.white.opacity(0.065)))
                            .overlay(RoundedRectangle(cornerRadius: 17 * scale, style: .continuous).stroke(feature.3.opacity(0.15), lineWidth: 1))
                            .opacity(reveal ? 1 : 0)
                            .offset(y: reveal ? 0 : 12 * scale)
                            .animation(rowAnimation(index), value: reveal)
                        }
                    }

                    Text("Educational tracking only • no prescribing")
                        .font(.system(size: 10 * scale, weight: .bold, design: .rounded))
                        .foregroundStyle(Color.white.opacity(0.48))
                        .frame(maxWidth: .infinity, alignment: .center)
                }
                .padding(22 * scale)
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).stroke(Color.white.opacity(0.15), lineWidth: 1))
        }
        .shadow(color: Color.black.opacity(0.26), radius: 24, x: 0, y: 16)
        .onAppear(perform: updateReveal)
        .onChange(of: isActive) { _, _ in updateReveal() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("AIscend toolkit: cosmetic Skin Labs, optional subjective Ratings, and educational peptide and supplement protocol tracking.")
    }

    private func updateReveal() {
        guard isActive else {
            reveal = false
            return
        }
        if reduceMotion {
            reveal = true
        } else {
            withAnimation(.easeOut(duration: 0.18)) { reveal = true }
        }
    }

    private func rowAnimation(_ index: Int) -> Animation? {
        reduceMotion ? nil : .spring(response: 0.46, dampingFraction: 0.82).delay(Double(index) * 0.09)
    }
}

private struct EntryAscentPathVisual: View {
    @Environment(\.accessibilityReduceMotion) private var accessibilityReduceMotion

    let cornerRadius: CGFloat
    let isActive: Bool

    @State private var reveal = false

    private let stages = [
        EntryAscentStage(
            title: "Scan",
            detail: "Find the biggest opportunities",
            symbol: "viewfinder",
            tint: Color(red: 0.34, green: 0.84, blue: 1.00)
        ),
        EntryAscentStage(
            title: "Plan",
            detail: "Focus on the next right moves",
            symbol: "list.bullet.clipboard.fill",
            tint: Color(red: 0.70, green: 0.45, blue: 1.00)
        ),
        EntryAscentStage(
            title: "Progress",
            detail: "Keep what visibly works",
            symbol: "chart.line.uptrend.xyaxis",
            tint: Color(red: 0.38, green: 0.94, blue: 0.71)
        )
    ]

    var body: some View {
        GeometryReader { geometry in
            let scale = min(geometry.size.width / 292, geometry.size.height / 455)

            ZStack {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.055, green: 0.035, blue: 0.09),
                                Color(red: 0.12, green: 0.045, blue: 0.24),
                                AIscendTheme.Colors.canvasBottom
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )

                Circle()
                    .fill(Color(red: 0.59, green: 0.27, blue: 0.97).opacity(0.24))
                    .frame(width: 230 * scale, height: 230 * scale)
                    .blur(radius: 42 * scale)
                    .offset(x: 105 * scale, y: -190 * scale)

                Circle()
                    .fill(Color(red: 0.25, green: 0.86, blue: 0.75).opacity(0.12))
                    .frame(width: 180 * scale, height: 180 * scale)
                    .blur(radius: 44 * scale)
                    .offset(x: -115 * scale, y: 205 * scale)

                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 8 * scale) {
                        Circle()
                            .fill(Color(red: 0.58, green: 0.27, blue: 0.96))
                            .frame(width: 9 * scale, height: 9 * scale)

                        Text("Your path")
                            .font(.system(size: 16 * scale, weight: .black, design: .rounded))
                            .foregroundStyle(.white)
                    }
                    .padding(.horizontal, 14 * scale)
                    .frame(height: 48 * scale)
                    .background(Capsule(style: .continuous).fill(Color.black.opacity(0.58)))

                    Text("See it.\nChange it.\nProve it.")
                        .font(.system(size: 30 * scale, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .lineSpacing(-2 * scale)
                        .padding(.top, 10 * scale)

                    VStack(spacing: 9 * scale) {
                        ForEach(stages.indices, id: \.self) { index in
                            stageRow(stages[index], index: index, scale: scale)
                        }
                    }
                    .padding(.top, 12 * scale)

                    Spacer(minLength: 6 * scale)

                    HStack(spacing: 9 * scale) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 13 * scale, weight: .bold))
                            .foregroundStyle(Color(red: 0.74, green: 0.52, blue: 1.00))

                        Text("Built around you—not generic advice")
                            .font(.system(size: 11.5 * scale, weight: .bold, design: .rounded))
                            .foregroundStyle(Color.white.opacity(0.78))
                            .lineLimit(1)
                            .minimumScaleFactor(0.82)
                    }
                    .padding(.horizontal, 13 * scale)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(height: 38 * scale)
                    .background(
                        Capsule(style: .continuous)
                            .fill(Color.white.opacity(0.07))
                    )
                    .overlay(
                        Capsule(style: .continuous)
                            .stroke(Color.white.opacity(0.10), lineWidth: 1)
                    )
                }
                .padding(22 * scale)
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(Color.white.opacity(0.15), lineWidth: 1)
            )
        }
        .shadow(color: Color.black.opacity(0.26), radius: 24, x: 0, y: 16)
        .shadow(color: Color(red: 0.60, green: 0.27, blue: 0.96).opacity(0.24), radius: 28, x: 0, y: 0)
        .onAppear(perform: updateReveal)
        .onChange(of: isActive) { _, _ in
            updateReveal()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Your AIscend path: scan to find the biggest opportunities, follow a personalized plan, and track visible progress.")
    }

    private func stageRow(_ stage: EntryAscentStage, index: Int, scale: CGFloat) -> some View {
        HStack(spacing: 12 * scale) {
            Image(systemName: stage.symbol)
                .font(.system(size: 16 * scale, weight: .bold))
                .foregroundStyle(stage.tint)
                .frame(width: 38 * scale, height: 38 * scale)
                .background(Circle().fill(stage.tint.opacity(0.14)))
                .overlay(Circle().stroke(stage.tint.opacity(0.26), lineWidth: 1))

            VStack(alignment: .leading, spacing: 2 * scale) {
                Text(stage.title)
                    .font(.system(size: 15 * scale, weight: .black, design: .rounded))
                    .foregroundStyle(.white)

                Text(stage.detail)
                    .font(.system(size: 10.5 * scale, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.60))
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)
            }

            Spacer(minLength: 0)

            ZStack {
                Circle()
                    .stroke(stage.tint.opacity(0.34), lineWidth: 1.5 * scale)

                Image(systemName: "checkmark")
                    .font(.system(size: 10 * scale, weight: .black))
                    .foregroundStyle(stage.tint)
            }
            .frame(width: 23 * scale, height: 23 * scale)
        }
        .padding(.horizontal, 13 * scale)
        .frame(height: 58 * scale)
        .background(
            RoundedRectangle(cornerRadius: 17 * scale, style: .continuous)
                .fill(Color.white.opacity(0.065))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 17 * scale, style: .continuous)
                .stroke(stage.tint.opacity(0.16), lineWidth: 1)
        )
        .opacity(reveal ? 1 : 0)
        .offset(y: reveal ? 0 : 12 * scale)
        .animation(stageAnimation(index: index), value: reveal)
    }

    private func updateReveal() {
        guard isActive else {
            reveal = false
            return
        }

        if accessibilityReduceMotion {
            reveal = true
        } else {
            withAnimation(.easeOut(duration: 0.18)) {
                reveal = true
            }
        }
    }

    private func stageAnimation(index: Int) -> Animation? {
        guard !accessibilityReduceMotion else {
            return nil
        }

        return .spring(response: 0.46, dampingFraction: 0.82)
            .delay(Double(index) * 0.09)
    }
}

#Preview {
    EntrySlideshowOnboardingView(model: AppModel())
}

private struct EntryOpenImage: View {
    let name: String

    var body: some View {
        GeometryReader { geometry in
            if let image = sourceImage {
                let fittedSize = aspectFitSize(for: image.size, inside: geometry.size)

                Image(uiImage: image)
                    .resizable()
                    .frame(width: fittedSize.width, height: fittedSize.height)
                    // Phone bezel corners are ~12% of the render's width.
                    .clipShape(RoundedRectangle(cornerRadius: fittedSize.width * 0.125, style: .continuous))
                    .padding(1)
                    .frame(
                        width: geometry.size.width,
                        height: geometry.size.height,
                        alignment: .center
                    )
            } else {
                missingImagePlaceholder
            }
        }
    }

    private var sourceImage: UIImage? {
        if let image = UIImage(named: name) {
            return image
        }

        if let url = Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "OpenImages"),
           let image = UIImage(contentsOfFile: url.path) {
            return image
        }

        if let url = Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "Resources/OpenImages"),
           let image = UIImage(contentsOfFile: url.path) {
            return image
        }

        return nil
    }

    private func aspectFitSize(for imageSize: CGSize, inside bounds: CGSize) -> CGSize {
        guard imageSize.width > 0, imageSize.height > 0 else {
            return bounds
        }

        let scale = min(bounds.width / imageSize.width, bounds.height / imageSize.height)
        return CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
    }

    private var missingImagePlaceholder: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color.white.opacity(0.10),
                    Color(red: 0.42, green: 0.18, blue: 0.76).opacity(0.28)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            Image(systemName: "sparkles")
                .font(.system(size: 34, weight: .bold))
                .foregroundStyle(.white.opacity(0.70))
        }
    }
}

private struct EntrySlideshowMetrics {
    let size: CGSize
    let safeAreaInsets: EdgeInsets

    var isCompactHeight: Bool { size.height < 760 }
    var sideInset: CGFloat { size.width < 390 ? 26 : 36 }
    var panelOverlap: CGFloat { 34 }
    var bottomHeight: CGFloat { min(max(size.height * 0.40, isCompactHeight ? 300 : 326), 370) }
    var stageHeight: CGFloat { max(size.height - bottomHeight + panelOverlap, 410) }

    var phoneAvailableHeight: CGFloat { stageHeight - safeAreaInsets.top - 24 }
    var phoneWidth: CGFloat {
        min(size.width * 0.58, phoneAvailableHeight * 0.53, isCompactHeight ? 218 : 248)
    }
    var previewWidth: CGFloat {
        min(size.width * 0.95, phoneAvailableHeight * 0.82, isCompactHeight ? 336 : 392)
    }
    var previewHeight: CGFloat {
        min(phoneAvailableHeight * 0.94, previewWidth * 2.10)
    }
    var phoneYOffset: CGFloat {
        max(safeAreaInsets.top - (isCompactHeight ? 32 : 52), 0) - (isCompactHeight ? 14 : 18)
    }
    var phoneCornerRadius: CGFloat { phoneWidth * 0.13 }
    var phoneBorderWidth: CGFloat { max(phoneWidth * 0.012, 2.5) }
    var phoneInset: CGFloat { max(phoneWidth * 0.018, 5) }
    var previewCornerRadius: CGFloat { isCompactHeight ? 28 : 34 }
    var notchWidth: CGFloat { phoneWidth * 0.29 }
    var notchHeight: CGFloat { phoneWidth * 0.07 }
    var phoneHorizontalPadding: CGFloat { phoneWidth * 0.068 }
    var phoneTopPadding: CGFloat { phoneWidth * 0.18 }
    var phoneContentSpacing: CGFloat { phoneWidth * 0.028 }
    var phoneCardPadding: CGFloat { phoneWidth * 0.036 }
    var phoneCardRadius: CGFloat { phoneWidth * 0.045 }
    var metricCardHeight: CGFloat { phoneWidth * 0.205 }
    var phoneStripHeight: CGFloat { phoneWidth * 0.125 }
    var chartHeight: CGFloat { phoneWidth * 0.34 }
    var statCardHeight: CGFloat { phoneWidth * 0.20 }
    var miniStatSpacing: CGFloat { phoneWidth * 0.014 }
    var statBarHeight: CGFloat { max(phoneWidth * 0.018, 4) }

    var phoneTitleFontSize: CGFloat { phoneWidth * 0.064 }
    var phoneBodyFontSize: CGFloat { phoneWidth * 0.038 }
    var phoneSmallFontSize: CGFloat { phoneWidth * 0.03 }
    var phoneTinyFontSize: CGFloat { phoneWidth * 0.024 }
    var phoneMetricFontSize: CGFloat { phoneWidth * 0.082 }
    var phoneStatFontSize: CGFloat { phoneWidth * 0.056 }
    var phoneIconFontSize: CGFloat { phoneWidth * 0.04 }
    var phoneIconSize: CGFloat { phoneWidth * 0.09 }

    var panelCornerRadius: CGFloat { size.width < 390 ? 42 : 52 }
    var calloutFontSize: CGFloat { isCompactHeight ? 13 : 14 }
    var calloutHeight: CGFloat { isCompactHeight ? 32 : 36 }
    var calloutHorizontalPadding: CGFloat { isCompactHeight ? 11 : 13 }
    var badgeDotSize: CGFloat { isCompactHeight ? 7 : 8 }
    var panelTopPadding: CGFloat { isCompactHeight ? 54 : 66 }
    var panelBottomPadding: CGFloat { max(safeAreaInsets.bottom + 16, 28) }
    var panelSectionSpacing: CGFloat { isCompactHeight ? 18 : 22 }
    var textSpacing: CGFloat { isCompactHeight ? 10 : 14 }
    var titleFontSize: CGFloat { min(size.width * 0.092, isCompactHeight ? 32 : 37) }
    var subtitleFontSize: CGFloat { min(size.width * 0.046, isCompactHeight ? 16 : 18) }
    var subtitleLineSpacing: CGFloat { 4 }
    var subtitleHorizontalPadding: CGFloat { size.width < 390 ? 8 : 16 }
    var dotSpacing: CGFloat { isCompactHeight ? 12 : 14 }
    var dotSize: CGFloat { isCompactHeight ? 12 : 14 }
    var activeDotWidth: CGFloat { isCompactHeight ? 32 : 38 }
    var buttonTopPadding: CGFloat { isCompactHeight ? 8 : 12 }
    var buttonHeight: CGFloat { isCompactHeight ? 56 : 62 }
    var buttonFontSize: CGFloat { isCompactHeight ? 19 : 21 }
    var accountFontSize: CGFloat { isCompactHeight ? 15 : 17 }
}

/// Slide one's dashboard render, brought to life: it floats with a slight tilt, a
/// light sheen sweeps the screen every few seconds, and example cards pop in around
/// it while Cendi peeks up and waves. Illustrative numbers that match the render,
/// never the user's data.
private struct EntryWelcomeLiveRender: View {
    let imageName: String
    let isActive: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var cardsIn = false

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height

            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion || !isActive)) { timeline in
                let t = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate
                // The sheen crosses in 1.4 s, then rests off-screen until the next 3.8 s cycle.
                let sweep = min(t.truncatingRemainder(dividingBy: 3.8) / 1.4, 1)

                ZStack {
                    EntryOpenImage(name: imageName)
                        .overlay {
                            LinearGradient(colors: [.clear, .white.opacity(0.18), .clear], startPoint: .leading, endPoint: .trailing)
                                .frame(width: w * 0.4, height: h * 1.5)
                                .rotationEffect(.degrees(16))
                                .offset(x: w * (-0.7 + 1.4 * sweep))
                                .frame(width: w, height: h)
                                .mask(EntryOpenImage(name: imageName))
                                .opacity(reduceMotion ? 0 : 1)
                                .allowsHitTesting(false)
                        }
                        .rotation3DEffect(.degrees(3 * sin(t * 0.7)), axis: (x: 0, y: 1, z: 0), perspective: 0.6)
                        .offset(y: 5 * sin(t * 1.1))

                    scoreCard
                        .offset(x: -w * 0.3, y: h * 0.24 + 4 * sin(t * 0.8))
                        .scaleEffect(cardsIn ? 1 : 0.5)
                        .opacity(cardsIn ? 1 : 0)
                        .animation(reduceMotion ? nil : .spring(response: 0.55, dampingFraction: 0.62).delay(0.35), value: cardsIn)

                    planCard
                        .offset(x: w * 0.3, y: -h * 0.3 + 4 * cos(t * 0.9))
                        .scaleEffect(cardsIn ? 1 : 0.5)
                        .opacity(cardsIn ? 1 : 0)
                        .animation(reduceMotion ? nil : .spring(response: 0.55, dampingFraction: 0.62).delay(0.55), value: cardsIn)

                    if isActive {
                        CendiView(mood: .happy, size: w * 0.2, showsHalo: true, wavesOnAppear: !reduceMotion, isInteractive: false)
                            .offset(x: w * 0.34, y: h * 0.36)
                            .scaleEffect(cardsIn ? 1 : 0.4, anchor: .bottom)
                            .opacity(cardsIn ? 1 : 0)
                            .animation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.58).delay(0.75), value: cardsIn)
                    }
                }
                .frame(width: w, height: h)
            }
        }
        .onAppear { cardsIn = isActive }
        .onChange(of: isActive) { _, active in cardsIn = active }
    }

    private var scoreCard: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle().stroke(Color.white.opacity(0.16), lineWidth: 4)
                Circle()
                    .trim(from: 0, to: 0.91)
                    .stroke(
                        AngularGradient(colors: [AIscendTheme.Colors.accentGlow, AIscendTheme.Colors.accentMint], center: .center),
                        style: StrokeStyle(lineWidth: 4, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
            }
            .frame(width: 30, height: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text("91.0")
                    .font(.system(size: 17, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                Text("↗ +4.2 this month")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.success)
            }
        }
        .modifier(EntryFloatingCardStyle())
    }

    private var planCard: some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.accentMint)
            VStack(alignment: .leading, spacing: 1) {
                Text("Plan done")
                    .font(.system(size: 13, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Text("🔥 50-day streak")
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.65))
            }
        }
        .modifier(EntryFloatingCardStyle())
    }
}

private struct EntryFloatingCardStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(AIscendTheme.Colors.tertiaryBackground.opacity(0.94))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(LinearGradient(colors: [Color.white.opacity(0.22), Color.white.opacity(0.04)], startPoint: .top, endPoint: .bottom), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.4), radius: 14, y: 8)
            .shadow(color: AIscendTheme.Colors.accentPrimary.opacity(0.25), radius: 18)
            .accessibilityHidden(true)
    }
}

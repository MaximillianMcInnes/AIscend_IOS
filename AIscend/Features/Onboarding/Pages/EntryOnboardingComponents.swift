//
//  EntryOnboardingComponents.swift
//  AIscend
//

import SwiftUI

#if os(iOS) && !targetEnvironment(simulator)
import UIKit
#endif

enum EntryOnboardingStyle {
    static let purple = Color(hex: "9B4DFF")
    static let purpleSoft = Color(hex: "B273FF")
    static let purpleDeep = Color(hex: "6D2BED")
    static let cyan = Color(hex: "56D7FF")
    static let mint = Color(hex: "61F0B6")
    static let panel = Color.white.opacity(0.075)
    static let panelStrong = Color(hex: "1D1436")
    static let panelStroke = Color.white.opacity(0.06)
    static let mutedText = Color.white.opacity(0.58)
    /// Onboarding canvas: a very dark purple (darkened on request 2026-11-05 and 2026-11-10) so the
    /// cards and Cendi's glow carry the colour. Fades and panels use the bottom stop.
    static let canvasTop = Color(hex: "0F0822")
    static let canvasMid = Color(hex: "090513")
    static let canvasBottom = Color(hex: "05020A")
    static let canvas = LinearGradient(colors: [canvasTop, canvasMid, canvasBottom], startPoint: .top, endPoint: .bottom)
    /// Selected answer fill and outline.
    static let selectedFill = purple.opacity(0.18)
    static let selectedStroke = purple.opacity(0.62)

    static let primaryGradient = LinearGradient(
        colors: [purple, purpleSoft],
        startPoint: .leading,
        endPoint: .trailing
    )

    static let disabledGradient = LinearGradient(
        colors: [Color.white.opacity(0.14), Color.white.opacity(0.10)],
        startPoint: .leading,
        endPoint: .trailing
    )
}

enum EntryNotificationChoice: Codable, Equatable {
    case allowed
    case denied
    case skipped
}

enum EntryCelebrityPreference: String, CaseIterable, Codable, Identifiable, Hashable {
    case chico
    case jordanBarrett
    case zayn
    case henryCavill
    case michaelBJordan
    case davidGandy

    var id: String { rawValue }

    var title: String {
        switch self {
        case .chico:
            "Francisco Lachowski"
        case .jordanBarrett:
            "Jordan Barrett"
        case .zayn:
            "Zayn Malik"
        case .henryCavill:
            "Henry Cavill"
        case .michaelBJordan:
            "Michael B. Jordan"
        case .davidGandy:
            "David Gandy"
        }
    }

    var initials: String {
        switch self {
        case .chico:
            "FL"
        case .jordanBarrett:
            "JB"
        case .zayn:
            "ZM"
        case .henryCavill:
            "HC"
        case .michaelBJordan:
            "MB"
        case .davidGandy:
            "DG"
        }
    }

    var portraitURL: URL? {
        let fileName: String

        switch self {
        case .chico:
            fileName = "Francisco Lachowski 2011.jpg"
        case .jordanBarrett:
            fileName = "Jordan-barrett-mbfw-march-2022-fashion-week-berlin.jpg"
        case .zayn:
            fileName = "Zayn Malik Glasgow 1.jpg"
        case .henryCavill:
            fileName = "Henry Cavill by Gage Skidmore.jpg"
        case .michaelBJordan:
            fileName = "Michael B. Jordan by Gage Skidmore.jpg"
        case .davidGandy:
            fileName = "David Gandy 2017.jpg"
        }

        let encodedFileName = fileName.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? fileName
        return URL(string: "https://commons.wikimedia.org/wiki/Special:FilePath/\(encodedFileName)?width=420")
    }
}

enum EntryOnboardingHaptics {
    static func tap() {
        #if os(iOS) && !targetEnvironment(simulator)
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        #endif
        AIscendSound.tap.play()
    }

    static func advance() {
        #if os(iOS) && !targetEnvironment(simulator)
        UIImpactFeedbackGenerator(style: .medium).impactOccurred(intensity: 0.72)
        #endif
        AIscendSound.advance.play()
    }

    static func stage() {
        #if os(iOS) && !targetEnvironment(simulator)
        UISelectionFeedbackGenerator().selectionChanged()
        #endif
        AIscendSound.select.play()
    }

    static func selection() {
        #if os(iOS) && !targetEnvironment(simulator)
        UISelectionFeedbackGenerator().selectionChanged()
        #endif
        AIscendSound.select.play()
    }

    static func typewriterTick() {
        #if os(iOS) && !targetEnvironment(simulator)
        UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.35)
        #endif
        AIscendSound.type.play()
    }

    static func typewriterStrongTick() {
        #if os(iOS) && !targetEnvironment(simulator)
        UIImpactFeedbackGenerator(style: .rigid).impactOccurred(intensity: 0.55)
        #endif
        AIscendSound.type.play()
    }

    static func success() {
        #if os(iOS) && !targetEnvironment(simulator)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        #endif
        AIscendSound.success.play()
    }

    static func warning() {
        #if os(iOS) && !targetEnvironment(simulator)
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
        #endif
        AIscendSound.blocked.play()
    }
}

struct EntryOnboardingPrimaryButtonLabel: View {
    let title: String
    let isActive: Bool
    let progress: Double
    /// 0→1 while a timed lock runs; the brand fill sweeps in from the left behind the title.
    var lockFill: Double?

    @State private var shimmer = false
    @State private var breathes = false

    var body: some View {
        Text(title)
            .font(.system(size: 21, weight: .bold, design: .rounded))
            .foregroundStyle(isActive ? Color.white : Color.white.opacity(0.5))
            .frame(maxWidth: .infinity)
            .frame(height: 64)
            .background(
                Capsule(style: .continuous)
                    .fill(isActive ? EntryOnboardingStyle.primaryGradient : EntryOnboardingStyle.disabledGradient)
                    .overlay(alignment: .leading) {
                        if let lockFill, !isActive {
                            GeometryReader { geometry in
                                EntryOnboardingStyle.primaryGradient
                                    .opacity(0.7)
                                    .frame(width: geometry.size.width * min(max(lockFill, 0), 1))
                            }
                            .clipShape(Capsule(style: .continuous))
                            .transition(.opacity)
                        }
                    }
                    .shadow(
                        color: EntryOnboardingStyle.purple.opacity(isActive ? 0.30 + 0.32 * progress : 0),
                        radius: isActive ? (breathes ? 34 : 22) : 0,
                        x: 0,
                        y: 12
                    )
            )
            .overlay {
                if isActive {
                    GeometryReader { geometry in
                        Capsule(style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [.clear, Color.white.opacity(0.34), .clear],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .frame(width: 86)
                            .rotationEffect(.degrees(18))
                            .offset(x: shimmer ? geometry.size.width + 90 : -120)
                            .blur(radius: 1)
                    }
                    .clipShape(Capsule(style: .continuous))
                    .allowsHitTesting(false)
                }
            }
            .overlay(
                Capsule(style: .continuous)
                    .stroke(Color.white.opacity(isActive ? 0.18 : 0.04), lineWidth: 1)
            )
            .scaleEffect(isActive && breathes ? 1.012 : 1)
            .animation(.smooth(duration: 0.22), value: isActive)
            .onAppear {
                runMotionIfNeeded()
            }
            .onChange(of: isActive) { _, _ in
                runMotionIfNeeded()
            }
    }

    private func runMotionIfNeeded() {
        shimmer = false
        breathes = false

        guard isActive else {
            return
        }

        DispatchQueue.main.async {
            withAnimation(.linear(duration: 1.35).delay(0.08).repeatForever(autoreverses: false)) {
                shimmer = true
            }

            withAnimation(.easeInOut(duration: 1.45).repeatForever(autoreverses: true)) {
                breathes = true
            }
        }
    }
}

struct EntryOnboardingTactileButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.965 : 1)
            .opacity(configuration.isPressed ? 0.86 : 1)
            .animation(.smooth(duration: 0.16), value: configuration.isPressed)
    }
}

struct EntryOnboardingBackdrop: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isBreathing = false

    var body: some View {
        ZStack {
            EntryOnboardingStyle.canvas

            RadialGradient(
                colors: [
                    EntryOnboardingStyle.purple.opacity(0.08),
                    .clear
                ],
                center: .bottom,
                startRadius: 8,
                endRadius: 460
            )
            .offset(y: 260)
            .scaleEffect(isBreathing ? 1.12 : 0.96)
            .opacity(isBreathing ? 1 : 0.72)

            RadialGradient(
                colors: [
                    EntryOnboardingStyle.cyan.opacity(0.10),
                    .clear
                ],
                center: .topTrailing,
                startRadius: 20,
                endRadius: 360
            )
            .offset(x: 130, y: -150)
            .scaleEffect(isBreathing ? 1.04 : 0.94)

            RadialGradient(
                colors: [
                    EntryOnboardingStyle.mint.opacity(0.07),
                    .clear
                ],
                center: .bottomLeading,
                startRadius: 10,
                endRadius: 320
            )
            .offset(x: -150, y: 220)

            EntryOnboardingLivingField()

            LinearGradient(
                colors: [
                    Color.white.opacity(0.015),
                    .clear,
                    EntryOnboardingStyle.purple.opacity(0.035)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
        .ignoresSafeArea()
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 4.2).repeatForever(autoreverses: true)) {
                isBreathing = true
            }
        }
    }
}

/// Slow drifting aurora glows and a faint twinkling dust field, so the dark canvas
/// feels alive without competing with the content. Static under Reduce Motion.
struct EntryOnboardingLivingField: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if reduceMotion {
                Self.field(t: 0)
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 20)) { timeline in
                    Self.field(t: timeline.date.timeIntervalSinceReferenceDate)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private static let glows: [(color: Color, x: Double, y: Double, radius: Double, alpha: Double, speed: Double)] = [
        (EntryOnboardingStyle.purple, 0.18, 0.22, 0.62, 0.08, 0.07),
        (EntryOnboardingStyle.purpleDeep, 0.86, 0.58, 0.70, 0.10, 0.05),
        (EntryOnboardingStyle.cyan, 0.92, 0.08, 0.42, 0.05, 0.09),
        (EntryOnboardingStyle.mint, 0.08, 0.92, 0.46, 0.03, 0.08)
    ]

    private static func field(t: TimeInterval) -> some View {
        Canvas { context, size in
            let span = max(size.width, size.height)
            for (index, glow) in glows.enumerated() {
                let i = Double(index)
                let center = CGPoint(
                    x: size.width * (glow.x + 0.09 * sin(t * glow.speed + i * 1.7)),
                    y: size.height * (glow.y + 0.06 * cos(t * glow.speed * 0.8 + i * 2.3))
                )
                let radius = span * glow.radius
                context.fill(
                    Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)),
                    with: .radialGradient(
                        Gradient(colors: [glow.color.opacity(glow.alpha), .clear]),
                        center: center,
                        startRadius: 0,
                        endRadius: radius
                    )
                )
            }

            // Deterministic dust: fixed positions, slow upward drift, soft twinkle.
            for index in 0..<42 {
                let seed = Double(index)
                let baseX = (sin(seed * 12.9898) * 43758.5453).truncatingRemainder(dividingBy: 1)
                let baseY = (sin(seed * 78.233) * 12345.6789).truncatingRemainder(dividingBy: 1)
                let x = abs(baseX) * size.width
                let y = (abs(baseY) * size.height - t * (4 + seed.truncatingRemainder(dividingBy: 5)))
                    .truncatingRemainder(dividingBy: size.height + 20)
                let wrappedY = y < -10 ? y + size.height + 20 : y
                let twinkle = 0.12 + 0.30 * (0.5 + 0.5 * sin(t * (0.6 + seed.truncatingRemainder(dividingBy: 3) * 0.3) + seed))
                let dot = index.isMultiple(of: 7) ? 2.2 : 1.3
                context.fill(
                    Path(ellipseIn: CGRect(x: x, y: wrappedY, width: dot, height: dot)),
                    with: .color(.white.opacity(twinkle))
                )
            }
        }
    }
}

struct EntryOnboardingPageContainer<Content: View>: View {
    let title: String
    let subtitle: String?
    let usesTypewriterSubtitle: Bool
    @ViewBuilder let content: Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var reveal = false
    private let bottomFade: CGFloat = 28

    /// Subtitles blur in with the title by default; the typewriter is opt-in.
    init(
        title: String,
        subtitle: String?,
        usesTypewriterSubtitle: Bool = false,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.subtitle = subtitle
        self.usesTypewriterSubtitle = usesTypewriterSubtitle
        self.content = content()
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 12) {
                    Text(title)
                        .font(.system(size: 31, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .minimumScaleFactor(0.76)
                        .modifier(blurReveal(blur: 12, offsetY: 14, delay: 0.04))

                    if let subtitle {
                        subtitleText(subtitle)
                            .modifier(blurReveal(blur: 8, offsetY: 12, delay: 0.14))
                    }
                }
                .padding(.top, 14)

                content
                    .modifier(blurReveal(blur: 6, offsetY: 20, delay: 0.24))
            }
            .frame(maxWidth: 560, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.horizontal, 22)
            // Taller than the fade below, so the last row scrolls fully clear of it.
            .padding(.bottom, bottomFade + 20)
        }
        .scrollBounceBehavior(.basedOnSize)
        // Content fades out above the CTA instead of a hard cut. A fixed height, not a
        // share of the page, so long pages never hide their last row inside it.
        .mask(
            VStack(spacing: 0) {
                Color.black
                LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: bottomFade)
            }
        )
        .onAppear {
            reveal = true
        }
    }

    /// Staggered blur-in: title first, then subtitle, then the page content.
    private func blurReveal(blur: CGFloat, offsetY: CGFloat, delay: Double) -> EntryOnboardingStaggeredReveal {
        EntryOnboardingStaggeredReveal(
            isVisible: reveal,
            blur: reduceMotion ? 0 : blur,
            offsetY: reduceMotion ? 0 : offsetY,
            animation: reduceMotion
                ? .easeOut(duration: 0.2)
                : .spring(response: 0.62, dampingFraction: 0.88).delay(delay)
        )
    }

    @ViewBuilder
    private func subtitleText(_ subtitle: String) -> some View {
        if usesTypewriterSubtitle {
            EntryTypewriterText(
                text: subtitle,
                isActive: reveal,
                font: .system(size: 18, weight: .semibold, design: .rounded),
                color: EntryOnboardingStyle.mutedText
            )
        } else {
            Text(subtitle)
                .font(.system(size: 18, weight: .semibold, design: .rounded))
                .foregroundStyle(EntryOnboardingStyle.mutedText)
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct EntryOnboardingStaggeredReveal: ViewModifier {
    let isVisible: Bool
    let blur: CGFloat
    let offsetY: CGFloat
    let animation: Animation

    func body(content: Content) -> some View {
        content
            .blur(radius: isVisible ? 0 : blur)
            .opacity(isVisible ? 1 : 0)
            .offset(y: isVisible ? 0 : offsetY)
            .animation(animation, value: isVisible)
    }
}

struct EntryTypewriterText: View {
    let text: String
    let isActive: Bool
    let font: Font
    let color: Color

    @State private var visibleCount = 0
    @State private var typingTask: Task<Void, Never>?

    var body: some View {
        Text(String(text.prefix(visibleCount)))
            .font(font)
            .foregroundStyle(color)
            .lineSpacing(4)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityLabel(text)
            .onAppear {
                startTypingIfNeeded()
            }
            .onChange(of: isActive) { _, _ in
                startTypingIfNeeded()
            }
            .onChange(of: text) { _, _ in
                startTypingIfNeeded(force: true)
            }
            .onDisappear {
                typingTask?.cancel()
                typingTask = nil
            }
    }

    private func startTypingIfNeeded(force: Bool = false) {
        guard isActive else {
            visibleCount = 0
            return
        }

        guard force || visibleCount == 0 else {
            return
        }

        typingTask?.cancel()
        visibleCount = 0
        let characters = Array(text)

        typingTask = Task {
            for index in characters.indices {
                guard !Task.isCancelled else {
                    return
                }

                try? await Task.sleep(nanoseconds: 18_000_000)

                await MainActor.run {
                    visibleCount = index + 1
                    if index.isMultiple(of: 4) || characters[index] == "." || characters[index] == "&" {
                        EntryOnboardingHaptics.typewriterTick()
                    }
                }
            }
        }
    }
}

/// Multi-select grid tile in the same language as the answer rows: dark at
/// rest, purple tint with a check once picked.
struct EntryOnboardingChoiceTileLabel: View {
    let symbol: String
    let title: String
    let detail: String
    let isSelected: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: symbol)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(isSelected ? EntryOnboardingStyle.purpleSoft : .white.opacity(0.9))
                    .frame(width: 38, height: 38)
                    .background(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(isSelected ? EntryOnboardingStyle.purple.opacity(0.22) : Color.white.opacity(0.08))
                    )

                Spacer(minLength: 8)

                ZStack {
                    Circle()
                        .stroke(Color.white.opacity(0.34), lineWidth: 1.5)
                        .opacity(isSelected ? 0 : 1)
                    if isSelected {
                        Circle()
                            .fill(EntryOnboardingStyle.purpleSoft)
                            .overlay(
                                Image(systemName: "checkmark")
                                    .font(.system(size: 11, weight: .heavy))
                                    .foregroundStyle(.white)
                            )
                            .transition(.scale(scale: 0.3).combined(with: .opacity))
                    }
                }
                .frame(width: 22, height: 22)
            }

            Text(title)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(2)
                .minimumScaleFactor(0.8)

            Text(detail)
                .font(.system(size: 13, weight: .regular))
                .foregroundStyle(EntryOnboardingStyle.mutedText)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 140, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(isSelected ? EntryOnboardingStyle.selectedFill : EntryOnboardingStyle.panelStrong)
                .shadow(color: EntryOnboardingStyle.purple.opacity(isSelected ? 0.25 : 0), radius: 14)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(isSelected ? EntryOnboardingStyle.selectedStroke : EntryOnboardingStyle.panelStroke, lineWidth: 1)
        )
    }
}

/// Answer row: icon tile, label, radio. Selecting tints it purple; once a
/// choice is committed the other rows blur away.
struct EntryOnboardingOptionRow: View {
    let title: String
    var symbol: String?
    let isSelected: Bool
    /// True once another row has been picked on a single-choice page.
    var isDismissed = false
    /// Receives the row's frame in the flow's coordinate space, so the answer
    /// chip can fly from here into the plan card.
    let action: (CGRect) -> Void

    @State private var frame: CGRect = .zero

    var body: some View {
        Button {
            EntryOnboardingHaptics.selection()
            action(frame)
        } label: {
            HStack(spacing: 14) {
                if let symbol {
                    Image(systemName: symbol)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(isSelected ? EntryOnboardingStyle.purpleSoft : .white.opacity(0.9))
                        .frame(width: 38, height: 38)
                        .background(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .fill(isSelected ? EntryOnboardingStyle.purple.opacity(0.22) : Color.white.opacity(0.08))
                        )
                }

                Text(title)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)

                Spacer()

                ZStack {
                    Circle()
                        .stroke(Color.white.opacity(0.34), lineWidth: 1.5)
                        .frame(width: 24, height: 24)
                        .opacity(isSelected ? 0 : 1)

                    if isSelected {
                        Circle()
                            .fill(EntryOnboardingStyle.purpleSoft)
                            .frame(width: 24, height: 24)
                            .overlay(
                                Image(systemName: "checkmark")
                                    .font(.system(size: 11, weight: .heavy))
                                    .foregroundStyle(.white)
                            )
                            .transition(.scale(scale: 0.3).combined(with: .opacity))
                    }
                }
            }
            .padding(.leading, symbol == nil ? 20 : 12)
            .padding(.trailing, 18)
            .frame(maxWidth: .infinity)
            .frame(height: 64)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(isSelected ? EntryOnboardingStyle.selectedFill : EntryOnboardingStyle.panelStrong)
                    .shadow(color: EntryOnboardingStyle.purple.opacity(isSelected ? 0.25 : 0), radius: 18)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(isSelected ? EntryOnboardingStyle.selectedStroke : EntryOnboardingStyle.panelStroke, lineWidth: 1)
            )
        }
        .buttonStyle(EntryOnboardingTactileButtonStyle())
        .blur(radius: isDismissed ? 8 : 0)
        .opacity(isDismissed ? 0 : 1)
        .offset(y: isDismissed ? 10 : 0)
        .allowsHitTesting(!isDismissed)
        .onGeometryChange(for: CGRect.self) { proxy in
            proxy.frame(in: .named(EntryOnboardingPlanFlight.coordinateSpace))
        } action: { newFrame in
            frame = newFrame
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: isSelected)
        .animation(.smooth(duration: 0.35), value: isDismissed)
    }
}

struct EntryOnboardingPillRow: View {
    let symbol: String
    let text: AttributedString

    var body: some View {
        HStack(spacing: 20) {
            Image(systemName: symbol)
                .font(.system(size: 28, weight: .bold))
                .foregroundStyle(EntryOnboardingStyle.purple)
                .frame(width: 44, height: 44)

            Text(text)
                .font(.system(size: 23, weight: .bold, design: .rounded))
                .foregroundStyle(EntryOnboardingStyle.purple)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 26)
        .frame(minHeight: 76)
        .background(
            Capsule(style: .continuous)
                .fill(EntryOnboardingStyle.purple.opacity(0.12))
        )
    }
}

extension AttributedString {
    static func onboardingText(_ base: String, highlights: [String] = []) -> AttributedString {
        var attributed = AttributedString(base)
        attributed.foregroundColor = .white

        for highlight in highlights {
            if let range = attributed.range(of: highlight) {
                attributed[range].foregroundColor = EntryOnboardingStyle.purple
                attributed[range].font = .system(size: 25, weight: .heavy, design: .rounded)
            }
        }

        return attributed
    }
}

// MARK: - Falling digits

/// A number whose digits drop in from above one after another and land with a small
/// bounce. Shown once when it appears (and again if the text changes).
struct EntryFallingNumber: View {
    let text: String

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var landed = false

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(text.enumerated()), id: \.offset) { index, character in
                Text(String(character))
                    .offset(y: landed || reduceMotion ? 0 : -46)
                    .opacity(landed || reduceMotion ? 1 : 0)
                    .animation(
                        .spring(response: 0.42, dampingFraction: 0.58).delay(Double(index) * 0.08),
                        value: landed
                    )
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
        .onAppear { landed = true }
        .onChange(of: text) { _, _ in
            var reset = Transaction()
            reset.disablesAnimations = true
            withTransaction(reset) { landed = false }
            DispatchQueue.main.async { landed = true }
        }
    }
}

extension View {
    /// Changing numbers roll downward, so each new digit falls in from above.
    func fallingDigits() -> some View {
        contentTransition(.numericText(countsDown: true))
    }
}

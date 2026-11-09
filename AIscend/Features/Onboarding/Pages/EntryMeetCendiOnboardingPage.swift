//
//  EntryMeetCendiOnboardingPage.swift
//  AIscend
//
//  First onboarding screen: Cendi drops in, waves, and "texts" the user a few
//  lines before any questions, so the questions feel like a chat with someone
//  rather than a form. The longer intro (what Cendi does, picking a focus) waits
//  until after sign in.
//

import SwiftUI
import UIKit

struct EntryMeetCendiOnboardingPage: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dropped = false
    @State private var squash: CGFloat = 1
    @State private var sparkleBurst = 0
    @State private var titleShown = false
    @State private var shownMessages = 0
    @State private var isTyping = false
    @State private var tapCount = 0
    @State private var tapLine: String?
    @State private var sequenceTask: Task<Void, Never>?
    @State private var cendiCue: CendiCue?
    @State private var cendiFrame: CGRect = .zero
    @State private var handoffOffset: CGSize = .zero
    @State private var handoffScale: CGFloat = 1

    static let messages = [
        "I’m your glow-up coach. Think of me as the friend who actually remembers your routine.",
        "A few quick questions, then we take your first photo together.",
        "From that I build a plan that fits your real day. No guesswork."
    ]

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 18) {
                cendi
                    .padding(.top, 8)

                VStack(spacing: 6) {
                    Text("Hey, I’m Cendi!")
                        .font(.system(size: 36, weight: .black, design: .rounded))
                        .foregroundStyle(
                            LinearGradient(
                                colors: [.white, EntryOnboardingStyle.purpleSoft],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .accessibilityAddTraits(.isHeader)

                    Group {
                        if let tapLine {
                            Text(tapLine)
                                .id(tapLine)
                                .transition(.opacity.combined(with: .scale(scale: 0.94)))
                        } else {
                            Text("Tap me, I don’t bite.")
                                .opacity(shownMessages == Self.messages.count ? 1 : 0)
                        }
                    }
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(EntryOnboardingStyle.purpleSoft)
                    .frame(height: 20)
                }
                .multilineTextAlignment(.center)
                .opacity(titleShown ? 1 : 0)
                .offset(y: titleShown || reduceMotion ? 0 : 12)

                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(Self.messages.prefix(shownMessages).enumerated()), id: \.offset) { _, message in
                        EntryCendiMessageBubble(text: message)
                            .transition(
                                reduceMotion
                                    ? .opacity
                                    : .asymmetric(
                                        insertion: .scale(scale: 0.6, anchor: .bottomLeading).combined(with: .opacity),
                                        removal: .opacity
                                    )
                            )
                    }

                    if isTyping {
                        EntryCendiTypingBubble()
                            .transition(.scale(scale: 0.6, anchor: .bottomLeading).combined(with: .opacity))
                    }
                }
                .frame(maxWidth: 400, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 12)
        }
        .scrollBounceBehavior(.basedOnSize)
        .onAppear(perform: start)
        .onDisappear {
            sequenceTask?.cancel()
            sequenceTask = nil
        }
    }

    private var cendi: some View {
        ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [EntryOnboardingStyle.purple.opacity(0.45), .clear],
                        center: .center,
                        startRadius: 0,
                        endRadius: 130
                    )
                )
                .frame(width: 260, height: 260)
                .opacity(dropped ? 1 : 0)

            EntryCendiSparkles(trigger: sparkleBurst)

            // He already waved on the welcome screen, so here he introduces himself.
            CendiCharacter(size: 172, cue: cendiCue, onTap: cendiTapped)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { cendiFrame = $0 }
                .scaleEffect(x: 1 / squash, y: squash, anchor: .bottom)
                .scaleEffect(handoffScale)
                .offset(handoffOffset)
                .offset(y: dropped || reduceMotion ? 0 : -260)
                .opacity(dropped ? 1 : 0)
                .accessibilityIdentifier("entry-meet-cendi-mascot")
        }
        .frame(height: 230)
    }

    private func start() {
        CendiCompanionStore.rememberMetDuringOnboarding()
        sequenceTask?.cancel()

        let handoff = CendiHandoff.take()

        guard !reduceMotion else {
            dropped = true
            titleShown = true
            shownMessages = Self.messages.count
            cendiCue = CendiCue(.settle(.happiness))
            return
        }

        sequenceTask = Task { @MainActor in
            if let handoff {
                // Grow out of the spot the welcome screen's Cendi was sitting in.
                try? await Task.sleep(for: .milliseconds(40))
                guard !Task.isCancelled else { return }
                if cendiFrame.width > 0 {
                    var still = Transaction()
                    still.disablesAnimations = true
                    withTransaction(still) {
                        handoffOffset = CGSize(width: handoff.midX - cendiFrame.midX, height: handoff.midY - cendiFrame.midY)
                        handoffScale = handoff.width / cendiFrame.width
                        dropped = true
                    }
                }
                withAnimation(.spring(response: 0.62, dampingFraction: 0.78)) {
                    dropped = true
                    handoffOffset = .zero
                    handoffScale = 1
                }
                cendiCue = CendiCue(.introduce(toward: CGPoint(x: 0.35, y: 0.7)))
                try? await Task.sleep(for: .milliseconds(420))
            } else {
                try? await Task.sleep(for: .milliseconds(150))
                // Drop in, squash on landing, spring back up with a sparkle pop.
                withAnimation(.easeIn(duration: 0.34)) { dropped = true }
                try? await Task.sleep(for: .milliseconds(330))
                guard !Task.isCancelled else { return }
                withAnimation(.spring(response: 0.16, dampingFraction: 0.5)) { squash = 0.82 }
                AIscendHaptics.softImpact()
                try? await Task.sleep(for: .milliseconds(120))
                withAnimation(.spring(response: 0.42, dampingFraction: 0.45)) { squash = 1 }
                cendiCue = CendiCue(.introduce(toward: CGPoint(x: 0.35, y: 0.7)))
            }
            guard !Task.isCancelled else { return }
            sparkleBurst += 1
            withAnimation(.spring(response: 0.5, dampingFraction: 0.8).delay(0.1)) { titleShown = true }

            try? await Task.sleep(for: .milliseconds(700))
            for index in Self.messages.indices {
                guard !Task.isCancelled else { return }
                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { isTyping = true }
                try? await Task.sleep(for: .milliseconds(index == 0 ? 750 : 900))
                guard !Task.isCancelled else { return }
                withAnimation(.spring(response: 0.38, dampingFraction: 0.72)) {
                    isTyping = false
                    shownMessages = index + 1
                }
                EntryOnboardingHaptics.selection()
                if index == Self.messages.count - 1 {
                    cendiCue = CendiCue(.acknowledge, then: .happiness)
                }
                try? await Task.sleep(for: .milliseconds(450))
            }
        }
    }

    private func cendiTapped() {
        let line = CendiDialogue.tapLine(tapCount)
        tapCount += 1
        sparkleBurst += 1
        withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) { tapLine = line }
        UIAccessibility.post(notification: .announcement, argument: line)
    }
}

/// One of Cendi's chat messages: left-aligned, glassy purple, typing itself out.
struct EntryCendiMessageBubble: View {
    let text: String

    private var shape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius: 20,
            bottomLeadingRadius: 6,
            bottomTrailingRadius: 20,
            topTrailingRadius: 20,
            style: .continuous
        )
    }

    var body: some View {
        CendiTypewriterText(
            text: text,
            font: .system(size: 16, weight: .semibold, design: .rounded),
            color: .white
        )
        .lineSpacing(2)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(
            shape
                .fill(
                    LinearGradient(
                        colors: [Color(hex: "2D1F55"), Color(hex: "1E1440")],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    shape.fill(LinearGradient(colors: [Color.white.opacity(0.09), .clear], startPoint: .top, endPoint: .center))
                )
                .shadow(color: EntryOnboardingStyle.purple.opacity(0.22), radius: 14, y: 6)
        )
        .overlay(
            shape.stroke(
                LinearGradient(
                    colors: [EntryOnboardingStyle.purpleSoft.opacity(0.5), EntryOnboardingStyle.purpleSoft.opacity(0.12)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 1
            )
        )
    }
}

/// Three bouncing dots while Cendi "types".
struct EntryCendiTypingBubble: View {
    @State private var bounces = false

    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<3, id: \.self) { index in
                Circle()
                    .fill(Color.white.opacity(0.8))
                    .frame(width: 7, height: 7)
                    .offset(y: bounces ? -3 : 3)
                    .animation(
                        .easeInOut(duration: 0.4).repeatForever(autoreverses: true).delay(Double(index) * 0.13),
                        value: bounces
                    )
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(
            UnevenRoundedRectangle(
                topLeadingRadius: 18,
                bottomLeadingRadius: 5,
                bottomTrailingRadius: 18,
                topTrailingRadius: 18,
                style: .continuous
            )
            .fill(Color(hex: "241848"))
        )
        .overlay(
            UnevenRoundedRectangle(
                topLeadingRadius: 18,
                bottomLeadingRadius: 5,
                bottomTrailingRadius: 18,
                topTrailingRadius: 18,
                style: .continuous
            )
            .stroke(EntryOnboardingStyle.purpleSoft.opacity(0.22), lineWidth: 1)
        )
        .onAppear { bounces = true }
        .accessibilityLabel("Cendi is typing")
    }
}

/// Little four-point stars that pop out around Cendi on landing and on taps.
private struct EntryCendiSparkles: View {
    let trigger: Int

    private static let points: [(angle: Double, reach: CGFloat, size: CGFloat)] = [
        (-80, 118, 16), (-35, 104, 10), (5, 120, 13), (50, 100, 9),
        (140, 108, 11), (185, 118, 15), (225, 98, 9), (260, 112, 12)
    ]

    var body: some View {
        ZStack {
            ForEach(Array(Self.points.enumerated()), id: \.offset) { index, point in
                let radians = point.angle * .pi / 180
                EntryCendiStar()
                    .fill(index.isMultiple(of: 2) ? EntryOnboardingStyle.purpleSoft : EntryOnboardingStyle.mint)
                    .frame(width: point.size, height: point.size)
                    .shadow(color: EntryOnboardingStyle.purpleSoft.opacity(0.8), radius: 5)
                    .keyframeAnimator(initialValue: EntryCendiSparkleFrame(), trigger: trigger) { content, frame in
                        content
                            .scaleEffect(frame.scale)
                            .offset(x: cos(radians) * point.reach * frame.travel, y: sin(radians) * point.reach * frame.travel)
                            .opacity(frame.opacity)
                    } keyframes: { _ in
                        KeyframeTrack(\.travel) {
                            LinearKeyframe(0.5, duration: 0.01)
                            CubicKeyframe(1, duration: 0.5)
                        }
                        KeyframeTrack(\.scale) {
                            LinearKeyframe(0.2, duration: 0.01)
                            SpringKeyframe(1.1, duration: 0.3)
                            CubicKeyframe(0, duration: 0.5)
                        }
                        KeyframeTrack(\.opacity) {
                            LinearKeyframe(1, duration: 0.01)
                            LinearKeyframe(1, duration: 0.5)
                            CubicKeyframe(0, duration: 0.3)
                        }
                    }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct EntryCendiSparkleFrame {
    var travel: CGFloat = 0
    var scale: CGFloat = 0
    var opacity: Double = 0
}

private struct EntryCendiStar: Shape {
    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let outer = min(rect.width, rect.height) / 2
        let inner = outer * 0.3
        var path = Path()
        for point in 0..<8 {
            let angle = Double(point) * .pi / 4 - .pi / 2
            let radius = point.isMultiple(of: 2) ? outer : inner
            let p = CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
            if point == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        path.closeSubpath()
        return path
    }
}

#Preview {
    ZStack {
        EntryOnboardingBackdrop()
        EntryMeetCendiOnboardingPage()
    }
}

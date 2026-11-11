//
//  CendiView.swift
//  AIscend
//
//  Cendi on screen: the AIscend mascot driven by CendiReactions. A persistent
//  state (idle, curious, thinking) comes from the screen; one-shot reactions
//  come from taps or `event`, and always settle back.
//  Only Cendi's own subtree redraws while a reaction plays.
//  Reduce Motion keeps the expressions, swapped with a short fade, and drops the movement.
//

import SwiftUI
import UIKit

struct CendiView: View {
    var mood: AIscendMascot.Mood = .happy
    var size: CGFloat = 120
    var showsHalo = true
    /// Waves once when it first appears (the onboarding hello).
    var wavesOnAppear = false
    /// Keeps waving every few seconds while on screen, for hello screens.
    var keepsWaving = false
    /// Persistent posture from real state. `.thinking` must end when the work does.
    var state: CendiState = .idle
    /// What Cendi wears for this area: night cap for sleep, spa band for skin care, sweatband for training.
    var outfit: AIscendMascot.Outfit = .none
    /// A reaction to a real event. Plays when its id changes, never on first appearance,
    /// so re-renders and reopened screens don't replay it.
    var event: CendiEvent?
    /// Off for decorative uses next to text that already speaks for Cendi.
    var isInteractive = true
    /// Where Cendi looks while idle (-1...1, e.g. at a water bottle beside it).
    /// A playing reaction's own gaze still wins.
    var lookAt: CGPoint?
    /// Runs after the built-in reaction, e.g. to swap Cendi's speech line.
    var onTap: (() -> Void)?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var arbiter = CendiReactionArbiter()
    @State private var timeline: KeyframeTimeline<CendiPose>?
    @State private var finishTask: Task<Void, Never>?
    @State private var isOnScreen = true

    private var restingFace: AIscendMascot.Mood {
        switch state {
        case .idle: mood
        case .curious: .curious
        case .thinking: .thinking
        }
    }

    /// The lean that goes with the persistent state, eased in and out with the state.
    private var statePose: (tilt: Double, shift: CGFloat) {
        switch state {
        case .idle: (0, 0)
        case .curious: (7, 0.02)
        case .thinking: (-3, 0)
        }
    }

    var body: some View {
        Button(action: handleTap) {
            stage
                .rotationEffect(.degrees(statePose.tilt), anchor: .bottom)
                .offset(x: statePose.shift * size)
                .animation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.78), value: state)
        }
        .buttonStyle(CendiPressStyle())
        .disabled(!isInteractive)
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(outfitLabel)
        .accessibilityHint(isInteractive ? "Double tap to say hi" : "")
        .accessibilityAddTraits(isInteractive ? .isButton : [])
        .accessibilityHidden(!isInteractive)
        .onScrollVisibilityChange(threshold: 0.05) { isOnScreen = $0 }
        .onChange(of: event?.id) { _, _ in
            if let event { play(event.reaction) }
        }
        .onChange(of: scenePhase) { _, phase in
            // Coming back to the app should never land mid-celebration.
            if phase != .active { stop() }
        }
        .task(id: wavesOnAppear || keepsWaving) {
            guard wavesOnAppear || keepsWaving else { return }
            try? await Task.sleep(for: .milliseconds(380))
            guard !Task.isCancelled else { return }
            play(.wave)
            while keepsWaving, !Task.isCancelled {
                try? await Task.sleep(for: .seconds(CendiReaction.wave.duration + 3.4))
                guard !Task.isCancelled else { return }
                play(.wave)
            }
        }
        .onDisappear(perform: stop)
    }

    @ViewBuilder
    private var stage: some View {
        if let active = arbiter.active, let timeline, !reduceMotion {
            TimelineView(.animation(paused: !isOnScreen || scenePhase != .active)) { context in
                let elapsed = min(max(context.date.timeIntervalSince(active.startedAt), 0), timeline.duration)
                figure(
                    pose: timeline.value(time: elapsed),
                    face: active.reaction.face(at: elapsed, base: restingFace)
                )
            }
        } else {
            ZStack {
                figure(pose: .rest, face: arbiter.active?.reaction.keyFace ?? restingFace)
                    .id(arbiter.active?.reaction.keyFace ?? restingFace)
                    .transition(.opacity)
            }
            .animation(.easeInOut(duration: 0.2), value: arbiter.active?.reaction.keyFace ?? restingFace)
        }
    }

    /// One frame: the arm behind the face, motion ticks beside the hand, and the
    /// body with its squash, hop, tilt and stumble.
    private func figure(pose: CendiPose, face: AIscendMascot.Mood) -> some View {
        // Cendi waves with the leading arm, so the hand never covers a speech bubble
        // sitting to the trailing side.
        let side: CGFloat = -1
        return ZStack {
            if pose.armOpacity > 0.001 {
                CendiArm(size: size)
                    .scaleEffect(x: side, y: 1)
                    .rotationEffect(.degrees(pose.handFlick * Double(side)), anchor: UnitPoint(x: 0.5, y: 0.62))
                    .scaleEffect(pose.armScale, anchor: .bottom)
                    .rotationEffect(.degrees(pose.armAngle * Double(side)), anchor: .bottom)
                    .opacity(pose.armOpacity)
                    .offset(x: size * 0.38 * side, y: -size * 0.215)
            }

            if pose.ticksOpacity > 0.001 {
                CendiWaveTicks(size: size)
                    .scaleEffect(x: side, y: 1)
                    .opacity(pose.ticksOpacity)
                    .scaleEffect(0.7 + 0.3 * CGFloat(pose.ticksOpacity))
                    .offset(x: size * 0.66 * side, y: -size * 0.5)
            }

            AIscendMascot(
                mood: face,
                size: size,
                showsHalo: showsHalo,
                glowUp: pose.sparkle,
                gaze: pose.gazeWeight < 0.05 ? (lookAt ?? CGPoint(x: pose.gazeX, y: pose.gazeY)) : CGPoint(x: pose.gazeX, y: pose.gazeY),
                gazeWeight: pose.gazeWeight < 0.05 && lookAt != nil ? 0.9 : pose.gazeWeight,
                eyeOpen: pose.eyeOpen,
                isPaused: !isOnScreen,
                outfit: outfit
            )
            .scaleEffect(x: pose.horizontalScale, y: pose.squash, anchor: .bottom)
        }
        .frame(width: size, height: size)
        .rotationEffect(.degrees(pose.tilt * Double(side)), anchor: .bottom)
        .offset(x: pose.shift * size, y: pose.hop * size)
    }

    private var outfitLabel: String {
        switch outfit {
        case .none: "Cendi"
        case .sleep: "Cendi in a night cap"
        case .skincare: "Cendi in a spa headband"
        case .training: "Cendi in a sweatband"
        }
    }

    private func handleTap() {
        guard isInteractive else { return }
        // A tap during a bigger reaction is ignored outright, so the line under Cendi
        // doesn't flicker either.
        // In training gear a tap gets the bouncier hop: same tap, more energy.
        guard play(outfit == .training ? .smallSuccess : .tap) else { return }
        AIscendHaptics.softImpact()
        onTap?()
    }

    @discardableResult
    private func play(_ reaction: CendiReaction) -> Bool {
        let now = Date()
        guard let started = arbiter.request(reaction, at: now, reduceMotion: reduceMotion) else { return false }
        timeline = reaction.timeline(variant: started.variant)
        finishTask?.cancel()
        let hold = started.endsAt(reduceMotion: reduceMotion).timeIntervalSince(now)
        finishTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(hold))
            guard !Task.isCancelled else { return }
            arbiter.finish(token: started.token)
            if arbiter.active == nil { timeline = nil }
        }
        return true
    }

    private func stop() {
        finishTask?.cancel()
        finishTask = nil
        arbiter.cancel()
        timeline = nil
    }
}

/// Lets Cendi be a real Button (VoiceOver, Full Keyboard Access) without the
/// default press dimming; the tap reaction is the feedback.
private struct CendiPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Circle())
    }
}

/// Two little motion arcs beside the waving hand, like a cartoon "hi!".
private struct CendiWaveTicks: View {
    let size: CGFloat

    var body: some View {
        let unit = size * 0.09
        ZStack {
            ForEach(0..<3, id: \.self) { index in
                Capsule(style: .continuous)
                    .fill(AIscendTheme.Colors.accentGlow)
                    .frame(width: max(2, size * 0.022), height: unit * (index == 1 ? 1.15 : 0.85))
                    .offset(y: -unit * 0.9)
                    .rotationEffect(.degrees(Double(index - 1) * 34))
            }
        }
        .frame(width: unit * 2, height: unit * 2)
        .shadow(color: AIscendTheme.Colors.accentGlow.opacity(0.6), radius: size * 0.03)
        .accessibilityHidden(true)
    }
}

/// Cendi's waving arm: a short purple limb with a round mitten hand and thumb,
/// in the same glassy finish as the face. It pivots at its bottom (the shoulder).
struct CendiArm: View {
    let size: CGFloat

    var body: some View {
        let armWidth = size * 0.12
        let hand = size * 0.2
        VStack(spacing: -hand * 0.3) {
            ZStack {
                Capsule(style: .continuous)
                    .fill(fill)
                    .overlay(Capsule(style: .continuous).stroke(Color.white.opacity(0.24), lineWidth: max(1, size * 0.01)))
                    .frame(width: hand * 0.34, height: hand * 0.56)
                    .rotationEffect(.degrees(-40))
                    .offset(x: -hand * 0.44, y: hand * 0.1)

                RoundedRectangle(cornerRadius: hand * 0.46, style: .continuous)
                    .fill(fill)
                    .overlay(
                        RoundedRectangle(cornerRadius: hand * 0.46, style: .continuous)
                            .stroke(Color.white.opacity(0.3), lineWidth: max(1, size * 0.011))
                    )
                    .overlay(alignment: .topLeading) {
                        // Small highlight so the hand reads as round, not flat.
                        Ellipse()
                            .fill(Color.white.opacity(0.34))
                            .frame(width: hand * 0.32, height: hand * 0.22)
                            .offset(x: hand * 0.2, y: hand * 0.14)
                    }
                    .frame(width: hand * 0.92, height: hand * 1.04)
            }
            .frame(width: hand, height: hand)
            .zIndex(1)

            Capsule(style: .continuous)
                .fill(fill)
                .overlay(Capsule(style: .continuous).stroke(Color.white.opacity(0.2), lineWidth: max(1, size * 0.01)))
                .frame(width: armWidth, height: size * 0.33)
        }
        .shadow(color: AIscendTheme.Colors.accentGlow.opacity(0.45), radius: size * 0.05)
    }

    private var fill: LinearGradient {
        LinearGradient(
            colors: [AIscendTheme.Colors.accentSoft, AIscendTheme.Colors.accentPrimary, AIscendTheme.Colors.accentDeep],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    /// The mitten's thumb on its own, laid over a held prop so the hand wraps it.
    static func thumb(size: CGFloat) -> some View {
        let hand: CGFloat = size * 0.2
        let line: CGFloat = max(1, size * 0.01)
        let edge = Capsule(style: .continuous).stroke(Color.white.opacity(0.3), lineWidth: line)
        let shape: some View = Capsule(style: .continuous).fill(CendiArm(size: size).fill).overlay(edge)
        return shape
            .frame(width: hand * 0.62, height: hand * 0.34)
            .shadow(color: Color.black.opacity(0.25), radius: line, y: line / 2)
    }
}

/// Cendi's speech bubble: a glassy purple card with a curved tail toward Cendi.
/// Lines type themselves out, and the bubble pops from the tail when the line changes.
struct CendiBubble: View {
    let text: String
    var tint: Color = AIscendTheme.Colors.accentGlow
    var fontSize: CGFloat = 15
    /// Which side the tail points from: `.leading` for Cendi on the left, `.top` for Cendi above.
    var tailEdge: CendiBubbleShape.TailEdge = .leading
    var alignment: TextAlignment = .leading

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pop = false

    var body: some View {
        CendiTypewriterText(
            text: text,
            font: .system(size: fontSize, weight: .bold, design: .rounded),
            color: AIscendTheme.Colors.textPrimary
        )
        .lineSpacing(1.5)
        .multilineTextAlignment(alignment)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: alignment == .center ? .center : .leading)
        .padding(.leading, 15 + (tailEdge == .leading ? CendiBubbleShape.tailWidth : 0))
        .padding(.trailing, 15)
        .padding(.top, 12 + (tailEdge == .top ? CendiBubbleShape.tailWidth : 0))
        .padding(.bottom, 12)
        .background {
            CendiBubbleShape(tailEdge: tailEdge)
                .fill(
                    LinearGradient(
                        colors: [Color(hex: "2D1F55"), Color(hex: "1E1440")],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    CendiBubbleShape(tailEdge: tailEdge)
                        .fill(
                            LinearGradient(
                                colors: [Color.white.opacity(0.10), .clear],
                                startPoint: .top,
                                endPoint: .center
                            )
                        )
                )
                .overlay(
                    CendiBubbleShape(tailEdge: tailEdge)
                        .stroke(
                            LinearGradient(
                                colors: [tint.opacity(0.55), tint.opacity(0.14)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1
                        )
                )
                .shadow(color: AIscendTheme.Colors.accentPrimary.opacity(0.28), radius: 16, y: 6)
        }
        .scaleEffect(pop || reduceMotion ? 1 : 0.86, anchor: tailEdge == .top ? .top : .leading)
        .opacity(pop || reduceMotion ? 1 : 0)
        .onAppear { popIn() }
        .onChange(of: text) { _, _ in
            guard !reduceMotion else { return }
            pop = false
            popIn()
        }
    }

    private func popIn() {
        withAnimation(.spring(response: 0.38, dampingFraction: 0.68)) { pop = true }
    }
}

/// Reveals its text a few characters at a time. The hidden part is laid out but
/// clear, so the bubble is its final size from the first frame and never reflows.
struct CendiTypewriterText: View {
    let text: String
    var font: Font
    var color: Color
    /// Characters per second.
    var speed: Double = Self.defaultSpeed
    /// Plays Cendi's talk blips as the letters appear.
    var talks = true

    /// Calm reading pace for Cendi's lines; scripted performances time their beats with it.
    static let defaultSpeed = 30.0

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var revealed = 0

    var body: some View {
        Text(attributed)
            .font(font)
            .foregroundStyle(color)
            .accessibilityLabel(text)
            .task(id: text) {
                guard !reduceMotion else {
                    revealed = text.count
                    return
                }
                revealed = 0
                let characters = Array(text)
                let delay = Duration.milliseconds(Int(1000 / speed))
                while revealed < characters.count {
                    try? await Task.sleep(for: delay)
                    guard !Task.isCancelled else { return }
                    revealed += 1
                    // A blip every other letter reads as syllables, not a typewriter.
                    if talks, revealed.isMultiple(of: 2), !characters[revealed - 1].isWhitespace {
                        AIscendSound.cendiTalk.play()
                    }
                }
            }
    }

    private var attributed: AttributedString {
        var string = AttributedString(text)
        let count = min(revealed, text.count)
        guard count < text.count else { return string }
        let cut = string.index(string.startIndex, offsetByCharacters: count)
        string[cut...].foregroundColor = Color.clear
        return string
    }
}

/// One continuous outline (so the stroke has no seam) with a soft, curved tail
/// pointing at Cendi, from the leading edge or the top.
struct CendiBubbleShape: Shape {
    enum TailEdge {
        case leading
        case top
    }

    static let tailWidth: CGFloat = 9
    var tailEdge: TailEdge = .leading

    func path(in rect: CGRect) -> Path {
        let tail = Self.tailWidth
        let body = switch tailEdge {
        case .leading: CGRect(x: rect.minX + tail, y: rect.minY, width: rect.width - tail, height: rect.height)
        case .top: CGRect(x: rect.minX, y: rect.minY + tail, width: rect.width, height: rect.height - tail)
        }
        let radius = max(6, min(18, body.height / 2 - 9))
        var path = Path()
        path.move(to: CGPoint(x: body.minX + radius, y: body.minY))
        if tailEdge == .top {
            let tailX = body.midX
            path.addLine(to: CGPoint(x: tailX - 8, y: body.minY))
            path.addQuadCurve(to: CGPoint(x: tailX - 3, y: rect.minY), control: CGPoint(x: tailX - 6, y: body.minY - 1))
            path.addQuadCurve(to: CGPoint(x: tailX + 8, y: body.minY), control: CGPoint(x: tailX + 1, y: body.minY - 1.5))
        }
        path.addLine(to: CGPoint(x: body.maxX - radius, y: body.minY))
        path.addArc(tangent1End: CGPoint(x: body.maxX, y: body.minY), tangent2End: CGPoint(x: body.maxX, y: body.minY + radius), radius: radius)
        path.addLine(to: CGPoint(x: body.maxX, y: body.maxY - radius))
        path.addArc(tangent1End: CGPoint(x: body.maxX, y: body.maxY), tangent2End: CGPoint(x: body.maxX - radius, y: body.maxY), radius: radius)
        path.addLine(to: CGPoint(x: body.minX + radius, y: body.maxY))
        path.addArc(tangent1End: CGPoint(x: body.minX, y: body.maxY), tangent2End: CGPoint(x: body.minX, y: body.maxY - radius), radius: radius)
        if tailEdge == .leading {
            let tailY = body.midY
            path.addLine(to: CGPoint(x: body.minX, y: tailY + 8))
            path.addQuadCurve(to: CGPoint(x: rect.minX, y: tailY + 5), control: CGPoint(x: body.minX - 1, y: tailY + 7.5))
            path.addQuadCurve(to: CGPoint(x: body.minX, y: tailY - 7), control: CGPoint(x: body.minX - 1.5, y: tailY - 1))
        }
        path.addLine(to: CGPoint(x: body.minX, y: body.minY + radius))
        path.addArc(tangent1End: CGPoint(x: body.minX, y: body.minY), tangent2End: CGPoint(x: body.minX + radius, y: body.minY), radius: radius)
        path.closeSubpath()
        return path
    }
}

/// A small, self-dismissing note from Cendi after a real milestone. Tap to close.
struct CendiToast: View {
    let line: CendiLine
    let onDismiss: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            AIscendMascot(mood: line.mood, size: 46)
                .accessibilityHidden(true)
            Text(line.text)
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.leading, 8)
        .padding(.trailing, 16)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(AIscendTheme.Colors.accentGlow.opacity(0.35), lineWidth: 1)
        )
        .shadow(color: AIscendTheme.Shadow.modal, radius: 18, y: 8)
        .contentShape(Rectangle())
        .onTapGesture(perform: onDismiss)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Cendi: \(line.text)")
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Dismisses")
        .accessibilityIdentifier("cendi-toast")
        .task(id: line.text) {
            UIAccessibility.post(notification: .announcement, argument: "Cendi: \(line.text)")
            AIscendHaptics.lightTap()
            try? await Task.sleep(for: .seconds(UIAccessibility.isVoiceOverRunning ? 7 : 4.5))
            guard !Task.isCancelled else { return }
            onDismiss()
        }
    }
}

#Preview {
    VStack(spacing: 32) {
        CendiView(size: 160, wavesOnAppear: true)
        CendiToast(line: CendiLine(text: "First win, done. That’s how this starts.", mood: .celebrating)) {}
            .padding(.horizontal, 20)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(AIscendBackdrop())
}

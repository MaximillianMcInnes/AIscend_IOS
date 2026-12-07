//
//  CendiView.swift
//  AIscend
//
//  Cendi on screen: the facial rig (CendiCharacter) driven by CendiReactions. A persistent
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
    /// A rig role outfit (e.g. `.chat` = Mentor's mortarboard and bow tie). Wins over `outfit`.
    var role: CendiOutfit?
    /// A reaction to a real event. Plays when its id changes, never on first appearance,
    /// so re-renders and reopened screens don't replay it.
    var event: CendiEvent?
    /// Off for decorative uses next to text that already speaks for Cendi.
    var isInteractive = true
    /// Where Cendi looks while idle (-1...1, e.g. at a water bottle beside it).
    /// A playing reaction's own gaze still wins.
    var lookAt: CGPoint?
    /// Overrides the legacy state for screens that can supply a richer activity.
    var activity: CendiActivity?
    var mouthShape: CendiSpeakingMouthShape?
    /// Runs after the built-in reaction, e.g. to swap Cendi's speech line.
    var onTap: (() -> Void)?

    @State private var cue: CendiCue?

    var body: some View {
        CendiCharacter(
            size: size,
            cue: cue,
            expression: expression,
            showsHalo: showsHalo,
            outfit: rigOutfit,
            gaze: lookAt,
            activity: activity ?? legacyActivity,
            mouthShape: mouthShape,
            reactionEvent: event,
            onTap: isInteractive ? { onTap?() } : nil
        )
        .accessibilityLabel(outfitLabel)
        .accessibilityHint(isInteractive ? "Double tap to say hi" : "")
        .task(id: wavesOnAppear || keepsWaving) {
            guard wavesOnAppear || keepsWaving else { return }
            try? await Task.sleep(for: .milliseconds(380))
            guard !Task.isCancelled else { return }
            cue = CendiCue(reaction: .wave, then: (activity ?? legacyActivity).expression(base: expression))
            while keepsWaving, !Task.isCancelled {
                try? await Task.sleep(for: .seconds(CendiAct.wave.performance.duration + 3.4))
                guard !Task.isCancelled else { return }
                cue = CendiCue(reaction: .wave, then: (activity ?? legacyActivity).expression(base: expression))
            }
        }
    }

    private var expression: CendiExpression {
        mood.rigExpression
    }

    private var legacyActivity: CendiActivity {
        switch state {
        case .idle: .idle
        case .curious: .asking
        case .thinking: .processing
        }
    }

    private var rigOutfit: CendiOutfit {
        if let role { return role }
        return switch outfit {
        case .none: .none
        case .sleep: .sleep
        case .skincare: .skin
        case .training: .fitness
        }
    }

    private var outfitLabel: String {
        if role == .chat { return "Mentor Cendi" }
        return switch outfit {
        case .none: "Cendi"
        case .sleep: "Cendi in a night cap"
        case .skincare: "Cendi in a spa headband"
        case .training: "Cendi in a sweatband"
        }
    }

}

extension AIscendMascot.Mood {
    /// The rig face for each flat-mascot mood, so every screen gets the rigged Cendi.
    var rigExpression: CendiExpression {
        switch self {
        case .happy: .happiness
        case .scanning: .attention
        case .thinking: .thoughtfulness
        case .celebrating, .excited: .excited
        case .waiting: .listening
        case .uneasy: .reassurance
        case .mogging, .proud: .proud
        case .surprised: .surprised
        case .curious: .curiosity
        case .dizzy, .sheepish: .sheepish
        case .sleepy: .sleepy
        case .growing, .determined: .determined
        case .laughing: .laughing
        case .unimpressed: .unimpressed
        }
    }
}

extension CendiReaction {
    /// The rig act that plays each reaction.
    var rigAct: CendiAct {
        switch self {
        case .tap: .acknowledge
        case .smallSuccess, .nod: .nodYes
        case .routineComplete: .jumpCelebrate
        case .greeting, .welcomeBack, .wave: .wave
        case .encourage: .mittenPump
        case .laugh: .laugh
        case .gasp: .gasp
        case .headShake: .shakeNo
        case .flex: .flex
        case .bounceBack: .bounceBack
        case .cheer: .celebrate
        }
    }
}

/// Cendi's face at rest, drawn once with no timeline: chat avatars, toasts and share cards
/// (ImageRenderer can't run an animation), at a moment with no blink, where dozens of live rigs would be wasted work.
struct CendiStill: View {
    var mood: AIscendMascot.Mood = .happy
    var size: CGFloat = 44
    var outfit: CendiOutfit = .none

    var body: some View {
        CendiCharacter(size: size, expression: mood.rigExpression, showsHalo: false, outfit: outfit, frozenAt: 0.5)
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
    /// Characters per second; scripted scenes that want a brisker read pass their own.
    var speed: Double = CendiTypewriterText.defaultSpeed

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pop = false

    var body: some View {
        CendiTypewriterText(
            text: text,
            font: .system(size: fontSize, weight: .bold, design: .rounded),
            color: AIscendTheme.Colors.textPrimary,
            speed: speed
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
        .overlay(alignment: .topTrailing) {
            CendiMuteBadge()
                // Pill rides the top edge, clear of the first line of text (it used to cover the line's end).
                .offset(x: 10, y: (tailEdge == .top ? CendiBubbleShape.tailWidth : 0) - 28)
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
/// A tap shows the whole line at once (and so stops the talk blips).
struct CendiTypewriterText: View {
    let text: String
    var font: Font
    var color: Color
    /// Characters per second.
    var speed: Double = Self.defaultSpeed
    /// Plays Cendi's talk blips as the letters appear (unless his voice is muted).
    var talks = true

    /// Brisk reading pace for Cendi's lines; scripted performances time their beats with it.
    static let defaultSpeed = 55.0
    /// Talk blips land on word starts, no closer than this, so a line hums instead of chattering.
    static let blipSpacing: Duration = .milliseconds(170)

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(CendiVoice.mutedKey) private var voiceMuted = false
    @State private var revealed = 0

    var body: some View {
        Text(attributed)
            .font(font)
            .foregroundStyle(color)
            .accessibilityLabel(text)
            // Simultaneous, so a bubble inside a button or a tappable card still gets its tap.
            .simultaneousGesture(TapGesture().onEnded { revealed = text.count })
            .task(id: text) {
                guard !reduceMotion else {
                    revealed = text.count
                    return
                }
                revealed = 0
                let characters = Array(text)
                let delay = Duration.milliseconds(Int(1000 / speed))
                let clock = ContinuousClock()
                var lastBlip = clock.now - Self.blipSpacing
                // A tap sets `revealed` to the end mid-sleep; indexing from it trapped (build 31 crash).
                for index in characters.indices {
                    try? await Task.sleep(for: delay)
                    guard !Task.isCancelled, revealed < characters.count else { return }
                    revealed = index + 1
                    let wordStart = !characters[index].isWhitespace && (index == 0 || characters[index - 1].isWhitespace)
                    if talks, !voiceMuted, wordStart, clock.now - lastBlip >= Self.blipSpacing {
                        lastBlip = clock.now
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

/// Small speaker badge on Cendi's bubbles: one tap mutes his voice everywhere, at once
/// (persisted; Preferences turns it back on). Gone on every bubble once muted.
extension EnvironmentValues {
    /// Off where the screen already has its own sound switch (onboarding's top bar),
    /// so there is only ever one sound control in view.
    @Entry var showsCendiMuteBadge = true
}

struct CendiMuteBadge: View {
    @AppStorage(CendiVoice.mutedKey) private var voiceMuted = false
    @Environment(\.showsCendiMuteBadge) private var showsBadge

    var body: some View {
        if showsBadge { badge }
    }

    private var badge: some View {
        Button {
            AIscendHaptics.selectionHapticOnly()
            voiceMuted = true
        } label: {
            // A labelled pill, not a bare icon: people missed the old 26pt dot.
            HStack(spacing: 5) {
                Image(systemName: "speaker.slash.fill")
                    .font(.system(size: 13, weight: .bold))
                Text("Mute")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .frame(height: 32)
            .background(Capsule().fill(AIscendTheme.Colors.accentPrimary))
            .overlay(Capsule().stroke(Color.white.opacity(0.4), lineWidth: 1))
            .shadow(color: .black.opacity(0.35), radius: 6, y: 3)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(voiceMuted ? 0 : 1)
        .allowsHitTesting(!voiceMuted)
        .animation(.easeOut(duration: 0.2), value: voiceMuted)
        .accessibilityLabel("Mute Cendi's voice")
        .accessibilityHidden(voiceMuted)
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
            CendiStill(mood: line.mood, size: 46)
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

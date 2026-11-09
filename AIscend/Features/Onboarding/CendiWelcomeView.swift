//
//  CendiWelcomeView.swift
//  AIscend
//
//  The immersive Cendi intro after "Get started" on the welcome slides. It
//  cannot be skipped: Cendi says hello, then spins and morphs through each of
//  his roles (aesthetician, sleep doctor, …) with a flash and a ring burst, and
//  only then offers "Let’s go" into onboarding. Mute stays available.
//
import SwiftUI

/// Older builds let the welcome pick a role and stored its deep link here; the tab
/// shell still opens (and clears) a stored link once after sign-in.
enum CendiWelcomeRole {
    static let pendingRouteKey = "aiscend.welcome.pendingRoute"

    /// The route chosen on the welcome, once. Nil after it has been used.
    static func takePendingRoute(defaults: UserDefaults = .standard) -> URL? {
        defer { defaults.removeObject(forKey: pendingRouteKey) }
        return defaults.string(forKey: pendingRouteKey).flatMap(URL.init(string:))
    }
}

struct CendiWelcomeView: View {
    /// The intro has played to the end and the user tapped "Let’s go".
    let onFinish: () -> Void

    private struct Persona: Equatable {
        let outfit: CendiOutfit
        let title: String
        let line: String
        let symbol: String
        let tint: Color
    }

    /// Only roles backed by a working feature (nutrition and voice are previews).
    private static let personas: [Persona] = [
        Persona(outfit: .skin, title: "AESTHETICIAN", line: "Your personal aesthetician.", symbol: "sparkles", tint: Color(hex: "F59BD0")),
        Persona(outfit: .sleep, title: "SLEEP DOCTOR", line: "Your sleep doctor.", symbol: "moon.zzz.fill", tint: Color(hex: "8F8CFF")),
        Persona(outfit: .water, title: "HYDRATION COACH", line: "Your hydration coach.", symbol: "drop.fill", tint: Color(hex: "56D7FF")),
        Persona(outfit: .style, title: "STYLIST", line: "Your stylist.", symbol: "swatchpalette.fill", tint: Color(hex: "FFB35C")),
        Persona(outfit: .peptide, title: "RESEARCHER", line: "Your research nerd, with sources.", symbol: "book.closed.fill", tint: Color(hex: "61F0B6")),
        Persona(outfit: .chat, title: "COACH", line: "And your coach, on call 24/7.", symbol: "bubble.left.and.text.bubble.right.fill", tint: Color(hex: "B273FF"))
    ]

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var voice = CendiVoice()
    @State private var cue: CendiCue?
    @State private var outfit: CendiOutfit = .none
    @State private var persona: Persona?
    @State private var collected = 0
    @State private var tint = EntryOnboardingStyle.purple
    @State private var spin: Double = 0
    @State private var flash: Double = 0
    @State private var burst = 0
    @State private var canFinish = false
    @State private var hasAppeared = false
    @State private var isLeaving = false
    @State private var actTask: Task<Void, Never>?

    var body: some View {
        GeometryReader { geometry in
            let compact = geometry.size.height < 700
            let cendiSize = min(geometry.size.width * 0.5, compact ? 170 : 220)
            VStack(spacing: compact ? 10 : 16) {
                topBar
                Spacer(minLength: 0)

                // Role title: blurs from one to the next as Cendi morphs.
                Group {
                    if let persona {
                        Label(persona.title, systemImage: persona.symbol)
                            .id(persona.title)
                            .transition(.blurReplace)
                    } else {
                        Text("AISCEND").id("brand").transition(.blurReplace)
                    }
                }
                .font(.system(size: 15, weight: .heavy, design: .rounded))
                .tracking(2)
                .foregroundStyle(tint)
                .frame(height: 22)
                .accessibilityHidden(true)

                ZStack {
                    morphBurst(size: cendiSize)
                    CendiCharacter(size: cendiSize, cue: cue, expression: .happiness, outfit: outfit, voice: voice)
                        .rotation3DEffect(.degrees(spin), axis: (x: 0, y: 1, z: 0), perspective: 0.45)
                        .scaleEffect(1 - 0.14 * flash)
                        .brightness(0.55 * flash)
                        .blur(radius: 3 * flash)
                }
                .frame(width: cendiSize * 1.6, height: cendiSize * 1.5)

                Text(voice.caption.isEmpty ? " " : voice.caption)
                    .font(.system(size: compact ? 21 : 25, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, minHeight: compact ? 64 : 80)
                    .contentTransition(.opacity)
                    .animation(.smooth(duration: 0.25), value: voice.caption)
                    .accessibilityLabel("Cendi says: \(voice.caption)")
                    .accessibilityIdentifier("cendi-welcome-caption")

                personaRow

                Spacer(minLength: 0)

                Button {
                    // Reject repeats: taps during the exit transition must not finish twice.
                    guard !isLeaving else { return }
                    isLeaving = true
                    actTask?.cancel()
                    voice.stop()
                    AIscendHaptics.mediumImpact()
                    onFinish()
                } label: {
                    Text("Let’s go")
                        .font(.system(size: 19, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 58)
                        .background(Capsule(style: .continuous).fill(EntryOnboardingStyle.primaryGradient))
                        .shadow(color: EntryOnboardingStyle.purple.opacity(0.45), radius: 24, y: 10)
                }
                .buttonStyle(.plain)
                // No skip: the button only exists once Cendi has finished.
                .opacity(canFinish ? 1 : 0)
                .scaleEffect(canFinish ? 1 : 0.92)
                .allowsHitTesting(canFinish)
                .accessibilityHidden(!canFinish)
                .accessibilityIdentifier("cendi-welcome-lets-go")
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 12)
        }
        .background(background)
        .preferredColorScheme(.dark)
        .onAppear {
            guard !hasAppeared else { return }
            hasAppeared = true
            actTask = Task { await perform() }
        }
        .onDisappear {
            actTask?.cancel()
            voice.stop()
        }
    }

    // MARK: Layout

    private var background: some View {
        ZStack {
            Color(hex: "040109")
            RadialGradient(
                colors: [tint.opacity(0.32), tint.opacity(0.08), .clear],
                center: UnitPoint(x: 0.5, y: 0.42), startRadius: 8, endRadius: 380
            )
        }
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 0.7), value: tint)
    }

    private var topBar: some View {
        HStack {
            Button {
                voice.isMuted.toggle()
                AIscendHaptics.selectionHapticOnly()
            } label: {
                Image(systemName: voice.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Color.white.opacity(0.08)))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(voice.isMuted ? "Unmute Cendi" : "Mute Cendi")
            .accessibilityIdentifier("cendi-welcome-mute")
            Spacer()
            HStack(spacing: 8) {
                Image(systemName: "sparkles").font(.system(size: 13, weight: .bold))
                Text("AIscend").font(.system(size: 17, weight: .bold, design: .rounded))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .frame(height: 36)
            .background(Capsule(style: .continuous).fill(Color.white.opacity(0.08)))
            .accessibilityElement(children: .combine)
        }
        .padding(.top, 6)
    }

    /// One icon per role, lighting up as Cendi becomes it.
    private var personaRow: some View {
        HStack(spacing: 10) {
            ForEach(Array(Self.personas.enumerated()), id: \.offset) { index, item in
                let lit = index < collected
                Image(systemName: item.symbol)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(lit ? .white : .white.opacity(0.25))
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(lit ? item.tint.opacity(0.45) : Color.white.opacity(0.05)))
                    .overlay(Circle().stroke(lit ? item.tint : .clear, lineWidth: 1))
                    .scaleEffect(persona == item ? 1.15 : 1)
                    .animation(.spring(response: 0.35, dampingFraction: 0.6), value: collected)
                    .animation(.spring(response: 0.35, dampingFraction: 0.6), value: persona?.title)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(collected) of \(Self.personas.count) roles shown")
    }

    /// A ring and sparks that blast off Cendi each time he changes role.
    private func morphBurst(size: CGFloat) -> some View {
        // Copied out of @State: the keyframe closure is Sendable and can't read main-actor state.
        let hasFired = burst != 0
        return ZStack {
            Circle().stroke(tint, lineWidth: 3)
            ForEach(0..<10, id: \.self) { index in
                Circle()
                    .fill(tint)
                    .frame(width: 7, height: 7)
                    .offset(x: size * 0.5)
                    .rotationEffect(.degrees(Double(index) * 36))
            }
        }
        .frame(width: size, height: size)
        .keyframeAnimator(initialValue: 0.0, trigger: burst) { content, p in
            content
                .scaleEffect(0.55 + 1.2 * p)
                .opacity(!hasFired || p >= 1 ? 0 : 1 - p)
        } keyframes: { _ in
            LinearKeyframe(0, duration: 0.01)
            CubicKeyframe(1, duration: 0.75)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // MARK: Performance

    @MainActor
    private func perform() async {
        cue = CendiCue(.entrance)
        // `.entrance` raises the wave at 1.6s; "Hello" lands with it.
        guard await pause(reduceMotion ? 0.3 : 1.5) else { return }
        await say(
            [.init(text: "Hello!", pauseAfter: 0.3), .init(text: "I’m Cendi,", pauseAfter: 0.15), .init(text: "your own personal looks expert.")],
            caption: "Hello! I’m Cendi, your own personal looks expert.",
            onPartStart: { if $0 == 1 { cue = CendiCue(.handToChest) } }
        )
        guard await pause(0.35) else { return }
        cue = CendiCue(.settle(.curiosity))
        await say([.init(text: "But I’m not just one expert. Watch this.")], caption: "But I’m not just one expert. Watch this.")

        for item in Self.personas {
            guard await pause(0.25) else { return }
            await morph(to: item)
            cue = CendiCue(.role(item.outfit))
            guard await pause(reduceMotion ? 0.2 : 0.45) else { return }
            await say([.init(text: item.line)], caption: item.line)
            guard await pause(0.45) else { return }
        }

        await morph(to: nil)
        cue = CendiCue(.celebrate, then: .happiness)
        AIscendSound.unlock.play()
        await say([.init(text: "All of them, in one app. Any time you need me.")], caption: "All of them, in one app. Any time you need me.")
        guard await pause(0.3) else { return }
        cue = CendiCue(.introduce(toward: CGPoint(x: 0, y: 0.9)))
        await say([.init(text: "Let’s find out where you’re starting.")], caption: "Let’s find out where you’re starting.")
        guard !Task.isCancelled else { return }
        withAnimation(.spring(response: 0.45, dampingFraction: 0.75)) { canFinish = true }
    }

    /// Spins Cendi edge-on, swaps the outfit while he is invisible, and springs back
    /// in the new role with a flash and a ring burst. Reduce Motion just crossfades.
    @MainActor
    private func morph(to item: Persona?) async {
        let newTint = item?.tint ?? EntryOnboardingStyle.purple
        guard !reduceMotion else {
            withAnimation(.easeInOut(duration: 0.3)) {
                outfit = item?.outfit ?? .none
                persona = item
                tint = newTint
                if item != nil { collected += 1 }
            }
            return
        }
        AIscendHaptics.softImpact()
        withAnimation(.easeIn(duration: 0.2)) {
            spin = 90
            flash = 1
        }
        guard await pause(0.2) else { return }
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            outfit = item?.outfit ?? .none
            spin = -90
        }
        burst += 1
        AIscendHaptics.mediumImpact()
        withAnimation(.spring(response: 0.5, dampingFraction: 0.6)) {
            spin = 0
            flash = 0
            persona = item
            tint = newTint
            if item != nil { collected += 1 }
        }
        _ = await pause(0.35)
    }

    /// Says a line and waits for it to end. Capped, so a stalled voice can't trap the user.
    @MainActor
    private func say(_ parts: [CendiVoice.Part], caption: String, onPartStart: ((Int) -> Void)? = nil) async {
        guard !Task.isCancelled else { return }
        var finished = false
        voice.say(parts, caption: caption, onPartStart: onPartStart, onFinish: { finished = true })
        let deadline = Date.now.addingTimeInterval(9)
        while !finished, Date.now < deadline, !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(80))
        }
    }

    private func pause(_ seconds: Double) async -> Bool {
        try? await Task.sleep(for: .seconds(seconds))
        return !Task.isCancelled
    }
}

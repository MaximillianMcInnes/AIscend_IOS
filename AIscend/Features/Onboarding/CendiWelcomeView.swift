//
//  CendiWelcomeView.swift
//  AIscend
//
//  The Cendi intro after "Get started" on the welcome slides, about 20 seconds
//  long (a Skip pill is up from the first frame, "Let’s go" at the end). Cendi says hi in a typed speech bubble (no audio; his mouth moves while
//  the text types), then pops through each of his expert roles: he crouches into
//  a bright squash, the outfit swaps at the flash, and he springs up already in the
//  role's signature pose (`CendiAct.strike`) with a colour shockwave. Tapping anywhere
//  hurries the current beat. "Let’s go" appears on the last line.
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
    /// Titles stay honest: Doctor Cendi is a costume and says to see a real doctor.
    private static let personas: [Persona] = [
        Persona(outfit: .skin, title: "AESTHETICIAN", line: "Your aesthetician.", symbol: "sparkles", tint: Color(hex: "F59BD0")),
        Persona(outfit: .sleep, title: "SLEEP COACH", line: "Your sleep coach.", symbol: "moon.zzz.fill", tint: Color(hex: "8F8CFF")),
        Persona(outfit: .fitness, title: "FITNESS COACH", line: "Your fitness coach, synced with Apple Health.", symbol: "figure.run", tint: Color(hex: "FF7A90")),
        Persona(outfit: .water, title: "HYDRATION COACH", line: "Your hydration coach.", symbol: "drop.fill", tint: Color(hex: "56D7FF")),
        Persona(outfit: .style, title: "STYLIST", line: "Your stylist.", symbol: "swatchpalette.fill", tint: Color(hex: "FFB35C")),
        Persona(outfit: .peptide, title: "RESEARCHER", line: "Your researcher, with sources.", symbol: "book.closed.fill", tint: Color(hex: "61F0B6")),
        Persona(outfit: .doctor, title: "DOCTOR CENDI", line: "Your health check-ins. I’ll tell you when to see a real doctor.", symbol: "stethoscope", tint: Color(hex: "2DD4BF")),
        Persona(outfit: .chat, title: "MENTOR", line: "And your mentor. Ask me anything.", symbol: "graduationcap.fill", tint: Color(hex: "E9C46A"))
    ]


    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var cue: CendiCue?
    @State private var outfit: CendiOutfit = .none
    @State private var persona: Persona?
    @State private var line = ""
    @State private var isTalking = false
    @State private var collected = 0
    @State private var tint = EntryOnboardingStyle.purple
    // Role swap
    /// 0 at rest, 1 at the bottom of the swap crouch; the release spring overshoots below 0,
    /// which reads as a stretch on the way up.
    @State private var flash: Double = 0
    /// Spin swap: degrees around the vertical axis; the outfit changes edge-on at 90.
    @State private var spin: Double = 0
    /// Hop swap: 0 at rest, -1 at the top of the hop.
    @State private var lift: Double = 0
    @State private var burst = 0
    // Tap to hurry the current beat.
    @State private var hurry = false
    @State private var canFinish = false
    @State private var hasAppeared = false
    @State private var isLeaving = false
    @State private var actTask: Task<Void, Never>?

    /// Characters per second for the bubble: slow enough to read every role.
    private static let typingSpeed = 42.0

    var body: some View {
        GeometryReader { geometry in
            let compact = geometry.size.height < 700
            let cendiSize = min(geometry.size.width * 0.5, compact ? 170 : 220)
            VStack(spacing: compact ? 10 : 16) {
                Spacer(minLength: 0)

                // Role title: blurs from one to the next as Cendi swaps.
                Group {
                    if let persona {
                        Label(persona.title, systemImage: persona.symbol)
                            .id(persona.title)
                            .transition(.blurReplace)
                    } else {
                        Text("CENDI").id("brand").transition(.blurReplace)
                    }
                }
                .font(.system(size: 15, weight: .heavy, design: .rounded))
                .tracking(2)
                .foregroundStyle(tint)
                .frame(height: 22)
                .accessibilityHidden(true)

                ZStack {
                    morphBurst(size: cendiSize)
                    Circle()
                        .fill(RadialGradient(colors: [.white.opacity(0.9), tint.opacity(0.5), .clear], center: .center, startRadius: 0, endRadius: cendiSize * 0.55))
                        .frame(width: cendiSize * 1.1, height: cendiSize * 1.1)
                        .scaleEffect(0.6 + 0.5 * max(flash, 0))
                        .opacity(max(flash, 0))
                        .allowsHitTesting(false)
                    CendiCharacter(size: cendiSize, cue: cue, expression: .happiness, outfit: outfit, isTalking: isTalking)
                        .scaleEffect(x: 1 + 0.1 * flash, y: 1 - 0.16 * flash, anchor: .bottom)
                        .brightness(0.55 * max(flash, 0))
                        .rotation3DEffect(.degrees(spin), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
                        .offset(y: lift * cendiSize * 0.4)
                }
                .frame(width: cendiSize * 1.6, height: cendiSize * 1.5)

                // Fixed height so the bubble growing or shrinking never moves Cendi.
                ZStack(alignment: .top) {
                    if !line.isEmpty {
                        CendiBubble(text: line, tint: tint, fontSize: compact ? 19 : 21, tailEdge: .top, alignment: .center, speed: Self.typingSpeed)
                            .accessibilityLabel("Cendi says: \(line)")
                            .accessibilityIdentifier("cendi-welcome-caption")
                    }
                }
                .frame(maxWidth: .infinity, minHeight: compact ? 84 : 100, alignment: .top)
                .padding(.horizontal, 8)

                personaRow

                Spacer(minLength: 0)

                Button(action: finish) {
                    Text("Let’s go")
                        .font(.system(size: 19, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 58)
                        .background(Capsule(style: .continuous).fill(EntryOnboardingStyle.primaryGradient))
                        .shadow(color: EntryOnboardingStyle.purple.opacity(0.45), radius: 24, y: 10)
                }
                .buttonStyle(.plain)
                .opacity(canFinish ? 1 : 0)
                .scaleEffect(canFinish ? 1 : 0.92)
                .allowsHitTesting(canFinish)
                .accessibilityHidden(!canFinish)
                .accessibilityIdentifier("cendi-welcome-lets-go")
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 12)
            .overlay(alignment: .topTrailing) {
                // Skippable from the first frame; "Let’s go" waits for the whole intro.
                Button("Skip", action: finish)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.75))
                    .padding(.horizontal, 14)
                    .frame(height: 34)
                    .background(Capsule().fill(Color.white.opacity(0.1)))
                    .padding(.top, 8)
                    .padding(.trailing, 20)
                    .opacity(canFinish ? 0 : 1)
                    .allowsHitTesting(!canFinish)
                    .accessibilityIdentifier("cendi-welcome-skip")
            }
        }
        .background(background)
        .contentShape(Rectangle())
        // Tap or swipe anywhere hurries the current beat, even once "Let’s go" is up.
        .onTapGesture { hurry = true }
        .simultaneousGesture(DragGesture(minimumDistance: 30).onEnded { _ in hurry = true })
        .preferredColorScheme(.dark)
        .onAppear {
            guard !hasAppeared else { return }
            hasAppeared = true
            actTask = Task { await perform() }
        }
        .onDisappear { actTask?.cancel() }
    }

    // MARK: Layout

    private var background: some View {
        ZStack {
            EntryOnboardingBackdrop()
            RadialGradient(
                colors: [tint.opacity(0.34), tint.opacity(0.1), .clear],
                center: UnitPoint(x: 0.5, y: 0.4), startRadius: 8, endRadius: 400
            )
            .ignoresSafeArea()
            .animation(.easeOut(duration: 0.35), value: tint)
        }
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
                    .scaleEffect(persona == item ? 1.2 : 1)
                    .animation(.spring(response: 0.28, dampingFraction: 0.55), value: collected)
                    .animation(.spring(response: 0.28, dampingFraction: 0.55), value: persona?.title)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(collected) of \(Self.personas.count) roles shown")
    }

    /// A colour flash, a ring and sparks that blast off Cendi each time he lands a role.
    private func morphBurst(size: CGFloat) -> some View {
        // Copied out of @State: the keyframe closure is Sendable and can't read main-actor state.
        let hasFired = burst != 0
        return ZStack {
            Circle().fill(RadialGradient(colors: [tint.opacity(0.5), tint.opacity(0)], center: .center, startRadius: 0, endRadius: size * 0.5))
                .scaleEffect(1.4)
            Circle().stroke(tint, lineWidth: 3)
            ForEach(0..<12, id: \.self) { index in
                Circle()
                    .fill(index.isMultiple(of: 3) ? Color.white : tint)
                    .frame(width: index.isMultiple(of: 2) ? 8 : 5, height: index.isMultiple(of: 2) ? 8 : 5)
                    .offset(x: size * (index.isMultiple(of: 2) ? 0.5 : 0.4))
                    .rotationEffect(.degrees(Double(index) * 30))
            }
        }
        .frame(width: size, height: size)
        .keyframeAnimator(initialValue: 0.0, trigger: burst) { content, p in
            content
                .rotationEffect(.degrees(40 * p))
                .scaleEffect(0.5 + 1.3 * p)
                .opacity(!hasFired || p >= 1 ? 0 : 1 - p * p)
        } keyframes: { _ in
            LinearKeyframe(0, duration: 0.01)
            CubicKeyframe(1, duration: 0.5)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // MARK: Performance

    @MainActor
    private func perform() async {
        cue = CendiCue(.wave, then: .happiness)
        guard await hold(0.4) else { return }
        guard await say("Hey! I’m Cendi.", hold: 0.9) else { return }
        cue = CendiCue(.settle(.curiosity))
        guard await say("But I’m not just one expert. Watch.", hold: 0.5) else { return }

        for item in Self.personas {
            await swap(to: item)
            guard await say(item.line, hold: 0.75) else { return }
        }

        await swap(to: nil)
        cue = CendiCue(.celebrate, then: .happiness)
        AIscendSound.unlock.play()
        guard await say("All of them, in one app. I teach you the why, with real sources like Harvard Medical School.", hold: 1.0) else { return }
        withAnimation(.spring(response: 0.4, dampingFraction: 0.75)) { canFinish = true }
        cue = CendiCue(.introduce(toward: CGPoint(x: 0, y: 0.9)))
        _ = await say("Let’s find out where you’re starting.", hold: 0)
    }

    /// Cendi crouches into a bright squash (~0.16s), the outfit swaps under the flash, and he
    /// springs up mid signature pose with a shockwave. Reduce Motion crossfades.
    @MainActor
    private func swap(to item: Persona?) async {
        let newTint = item?.tint ?? EntryOnboardingStyle.purple
        let newOutfit = item?.outfit ?? .none
        guard !reduceMotion else {
            withAnimation(.easeInOut(duration: 0.25)) {
                outfit = newOutfit
                persona = item
                tint = newTint
                if item != nil { collected += 1 }
            }
            cue = CendiCue(item.map { .role($0.outfit) } ?? .settle(.happiness))
            return
        }
        // Three moves in turn so eight swaps don't feel like one repeated: squash pop, spin, hop.
        let style = collected % 3
        AIscendHaptics.softImpact()
        withAnimation(.easeIn(duration: 0.16)) {
            switch style {
            case 1: spin = 90; flash = 0.35
            case 2: lift = -1; flash = 0.5
            default: flash = 1
            }
        }
        guard await hold(0.16, hurriable: false) else { return }
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            outfit = newOutfit
            cue = CendiCue(item.map { .strike($0.outfit) } ?? .settle(.happiness))
            if style == 1 { spin = -90 }
        }
        burst += 1
        AIscendHaptics.mediumImpact()
        withAnimation(style == 2 ? .spring(response: 0.36, dampingFraction: 0.42) : .spring(response: 0.42, dampingFraction: 0.5)) {
            flash = 0
            spin = 0
            lift = 0
            persona = item
            tint = newTint
            if item != nil { collected += 1 }
        }
        _ = await hold(0.2, hurriable: false)
    }

    private func finish() {
        // Reject repeats: taps during the exit transition must not finish twice.
        guard !isLeaving else { return }
        isLeaving = true
        actTask?.cancel()
        AIscendHaptics.mediumImpact()
        onFinish()
    }

    /// Shows a line in the bubble, moves Cendi's mouth while it types, then holds it.
    @MainActor
    private func say(_ text: String, hold seconds: Double) async -> Bool {
        guard !Task.isCancelled else { return false }
        line = text
        isTalking = true
        let typing = Double(text.count) / Self.typingSpeed
        let ok = await hold(typing)
        isTalking = false
        guard ok else { return false }
        return await hold(seconds)
    }

    /// Waits, returning early when the user taps to hurry. False once the intro is cancelled.
    @MainActor
    private func hold(_ seconds: Double, hurriable: Bool = true) async -> Bool {
        let deadline = Date.now.addingTimeInterval(seconds)
        while Date.now < deadline {
            if hurriable, hurry { break }
            try? await Task.sleep(for: .milliseconds(25))
            if Task.isCancelled { return false }
        }
        if hurriable { hurry = false }
        return !Task.isCancelled
    }
}

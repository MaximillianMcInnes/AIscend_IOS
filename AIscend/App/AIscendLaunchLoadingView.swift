//
//  AIscendLaunchLoadingView.swift
//  AIscend
//
//  Created by Codex on 5/8/26.
//

import SwiftUI

struct InitialAppLoader: View {
    /// Polled after the intro plays; the loader holds on its first step until this
    /// returns true (or forever, with a "still connecting" note) so the hand-off never
    /// lands on a half-loaded screen.
    var isReady: () -> Bool = { true }
    /// Runs while the loader is still fully on screen: the host swaps in the next
    /// screen underneath and returns once it has finished building, so the exit
    /// plays over a ready UI instead of freezing mid-burst while the home tab builds.
    var onHandOff: @MainActor () async -> Void = {}
    /// Called once the exit has finished and the loader can be removed.
    var onComplete: () -> Void = {}

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var hasStarted = false
    @State private var convergeDate: Date?
    @State private var burstDate: Date?
    /// The AIscend logo opens the story, implodes into a white-hot core and Cendi bursts
    /// out of it; on exit he implodes back and the logo springs out again.
    @State private var logoPhase: LaunchLogoPhase = .hidden
    /// Bumped at each implosion to fire the flash, shockwave and sparks.
    @State private var morphCount = 0
    @State private var logoRevealed = false
    @State private var mascotMood: AIscendMascot.Mood = .uneasy
    @State private var slumped = false
    @State private var ringRevealed = false
    @State private var isBouncing = false
    @State private var confettiDate: Date?
    @State private var wordmarkRevealed = false
    @State private var taglineRevealed = false
    @State private var stepsRevealed = false
    @State private var currentStepIndex = 0
    @State private var completedStepCount = 0
    @State private var isFinishing = false
    @State private var didCallComplete = false
    // Cendi's story values. All animatable, so the face morphs instead of swapping.
    @State private var confidence: CGFloat = 0
    @State private var acne: CGFloat = 1
    @State private var jawline: CGFloat = 0
    @State private var glowUp: CGFloat = 0
    @State private var scanProgress: CGFloat = 0
    @State private var finaleRevealed = false
    // The old loader's score story, merged in: a weak reading climbs as the acne
    // clears, then locks and Cendi goes from sad to mogging.
    @State private var skinScore: Double = 0
    @State private var metricsProgress: Double = 0
    @State private var metricsRevealed = false
    @State private var scoreLocked = false
    /// Bumped to fire Cendi's sparkle burst and wave.
    @State private var celebrationCount = 0
    @State private var isSlow = false

    private let steps = InitialAppLoaderStep.defaultSteps

    /// One downward pass of the scan beam.
    private static let scanDuration: Double = 1.6
    /// How long the spots take to pop off after the scan. Linear so the pop haptics line up.
    private static let clearDuration: Double = 1.5
    /// Mascot story numbers, not the user's: the "before" reading and the cleared one.
    private static let startScore: Double = 38
    private static let finalScore: Double = 96

    var body: some View {
        ZStack {
            LaunchAuroraBackground(isAwake: hasStarted, isAnimated: !reduceMotion)

            VStack(spacing: 0) {
                Spacer(minLength: 0)

                LaunchScanEmblem(
                    mood: mascotMood,
                    confidence: confidence,
                    acne: acne,
                    jawline: jawline,
                    glowUp: glowUp,
                    scanProgress: scanProgress,
                    skinScore: skinScore,
                    scoreLocked: scoreLocked,
                    finaleRevealed: finaleRevealed,
                    celebrationCount: celebrationCount,
                    isRevealed: logoRevealed,
                    ringRevealed: ringRevealed,
                    slumped: slumped,
                    isBouncing: isBouncing,
                    isFinishing: isFinishing,
                    isAnimated: !reduceMotion
                )
                .overlay {
                    // The logo sits where Cendi will appear; the two turn into each other
                    // through a flash at the centre.
                    ZStack {
                        AIscendBrandMark(size: 112, showsWordmark: false)
                            // Reduce Motion: a plain crossfade, no spin or scale.
                            .rotationEffect(.degrees(reduceMotion ? 0 : logoPhase.rotation))
                            .scaleEffect(reduceMotion ? 1 : (isFinishing ? 1.25 : logoPhase.scale))
                            .brightness(reduceMotion ? 0 : logoPhase.brightness)
                            .blur(radius: logoPhase == .hidden && !reduceMotion ? 10 : (isFinishing ? 12 : 0))
                            .opacity(isFinishing ? 0 : logoPhase.opacity)
                        if !reduceMotion {
                            LaunchMorphFlash(trigger: morphCount)
                            LaunchSparkleBurst(trigger: morphCount, radius: 118)
                        }
                    }
                    .allowsHitTesting(false)
                }
                .background {
                    if !reduceMotion {
                        LaunchParticleField(convergeDate: convergeDate, burstDate: burstDate)
                            .frame(width: 800, height: 800)
                            .allowsHitTesting(false)
                    }
                }
                .overlay {
                    if !reduceMotion {
                        LaunchConfetti(startDate: confettiDate)
                            .frame(width: 900, height: 1_400)
                            .allowsHitTesting(false)
                    }
                }

                VStack(spacing: AIscendTheme.Spacing.xSmall) {
                    LaunchStaggeredWordmark(
                        text: "AIscend",
                        isRevealed: wordmarkRevealed,
                        shines: finaleRevealed,
                        isAnimated: !reduceMotion
                    )

                    Text("Your personal aesthetician")
                        .font(.system(size: 14, weight: .semibold, design: .default))
                        .tracking(0.4)
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                        .lineLimit(1)
                        .minimumScaleFactor(0.82)
                        .opacity(taglineRevealed ? 1 : 0)
                        .offset(y: taglineRevealed || reduceMotion ? 0 : 8)

                    LaunchSkinMetricsCard(progress: metricsProgress, isLocked: scoreLocked)
                        .padding(.top, AIscendTheme.Spacing.medium)
                        .opacity(metricsRevealed ? 1 : 0)
                        .offset(y: metricsRevealed || reduceMotion ? 0 : 10)
                        .blur(radius: metricsRevealed || reduceMotion ? 0 : 4)
                }
                .padding(.top, AIscendTheme.Spacing.large)
                .opacity(isFinishing ? 0 : 1)

                Spacer(minLength: 0)

                LaunchStepIndicator(
                    steps: steps,
                    currentIndex: currentStepIndex,
                    completedCount: completedStepCount,
                    isAnimated: !reduceMotion
                )
                .opacity(stepsRevealed && !isFinishing ? 1 : 0)
                .offset(y: stepsRevealed || reduceMotion ? 0 : 12)
                .overlay(alignment: .bottom) {
                    if isSlow && !isFinishing {
                        Text("Still connecting — hang tight")
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textMuted)
                            .offset(y: 22)
                            .transition(.opacity)
                    }
                }
                .padding(.bottom, AIscendTheme.Spacing.xLarge)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, AIscendTheme.Spacing.screenInset)
            .safeAreaPadding(.vertical, AIscendTheme.Spacing.large)
        }
        .preferredColorScheme(.dark)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("AIscend. \(accessibilityStatus)")
        .task {
            await runSequence()
        }
    }

    private var accessibilityStatus: String {
        completedStepCount >= steps.count ? "Ready" : steps[min(currentStepIndex, steps.count - 1)].message
    }

    /// The labels follow real work only: step 0 completes when `isReady` says the
    /// session (and a signed-in account) is loaded, step 1 when the next screen has
    /// been built by `onHandOff`. Cendi's glow-up runs alongside as a mascot story and
    /// never claims anything about the user.
    @MainActor
    private func runSequence() async {
        guard !didCallComplete else {
            return
        }

        hasStarted = true
        stepsRevealed = true

        if reduceMotion {
            // No beam, particles, hops or confetti: logo, then the face settles from
            // sad to happy with gentle cross-fades, then waits on the real work.
            logoPhase = .shown
            wordmarkRevealed = true
            taglineRevealed = true
            guard await pause(700) else { return }
            withAnimation(.easeInOut(duration: 0.4)) {
                logoPhase = .gone
                logoRevealed = true
            }
            guard await pause(600) else { return }
            withAnimation(.easeInOut(duration: 0.9)) {
                mascotMood = .celebrating
                ringRevealed = true
                confidence = 1
                acne = 0
                jawline = 1
                glowUp = 0.6
                skinScore = Self.finalScore
                metricsProgress = 1
                metricsRevealed = true
                scoreLocked = true
            }
            guard await pause(900) else { return }
            await waitUntilReady()
            guard !Task.isCancelled else { return }
            completeStep(0)
            await onHandOff()
            guard !Task.isCancelled else { return }
            completeStep(1)
            AIscendHaptics.success()
            withAnimation(.easeOut(duration: 0.25)) {
                isFinishing = true
            }
            guard await pause(260) else { return }
            completeOnce()
            return
        }

        // 1. Logo alone: it blooms out of a blur with the wordmark under it.
        withAnimation(.spring(response: 0.7, dampingFraction: 0.8)) {
            logoPhase = .shown
        }
        wordmarkRevealed = true
        AIscendHaptics.softImpact()
        guard await pause(1_000) else { return }

        // 2. The logo winds up, spins and implodes into a white-hot core while the
        //    particles swirl in; at the flash Cendi bursts out of it (broken out and sad).
        convergeDate = .now
        withAnimation(.easeOut(duration: 0.16)) { logoPhase = .windUp }
        guard await pause(160) else { return }
        withAnimation(.easeIn(duration: 0.38)) { logoPhase = .collapsed }
        guard await pause(380) else { return }
        await morph {
            logoPhase = .gone
        } reveal: {
            logoRevealed = true
        }
        withAnimation(.easeOut(duration: 0.5).delay(0.25)) {
            taglineRevealed = true
        }
        guard await pause(900) else { return }

        // 3. A long sad beat: he sinks a little and looks down at himself.
        withAnimation(.easeInOut(duration: 0.9)) {
            slumped = true
        }
        guard await pause(1_500) else { return }

        // 4. Scan: the gauge appears, brackets lock on and the beam sweeps down
        //    while the score settles on a weak "before" reading.
        AIscendSound.reveal.play()
        AIscendHaptics.softImpact()
        withAnimation(.smooth(duration: 0.5)) {
            slumped = false
            ringRevealed = true
            mascotMood = .growing
            metricsRevealed = true
        }
        withAnimation(.linear(duration: Self.scanDuration)) {
            scanProgress = 1
        }
        withAnimation(.timingCurve(0.4, 0, 0.2, 1, duration: 0.9).delay(0.2)) {
            skinScore = Self.startScore
        }
        guard await pause(Int(Self.scanDuration * 1000)) else { return }

        // 5. Improve: spots pop one by one, he gains confidence and the jaw sharpens
        //    as the score and the three bars race up.
        withAnimation(.linear(duration: Self.clearDuration)) {
            acne = 0
        }
        withAnimation(.easeInOut(duration: 1.7)) {
            confidence = 1
        }
        withAnimation(.easeInOut(duration: 1.4).delay(0.3)) {
            jawline = 1
            glowUp = 0.6
        }
        withAnimation(.timingCurve(0.3, 0, 0.15, 1, duration: 1.7)) {
            skinScore = Self.finalScore
            metricsProgress = 1
        }
        let popHaptics = Task { await playPopHaptics() }
        guard await pause(1_900) else {
            popHaptics.cancel()
            return
        }

        // 6. Score locks: shockwave, the happiest face, confetti and a happy bounce
        //    that keeps going while the account and next screen finish loading.
        withAnimation(.spring(response: 0.42, dampingFraction: 0.72)) {
            scoreLocked = true
            glowUp = 1
            mascotMood = .celebrating
            finaleRevealed = true
        }
        confettiDate = .now
        isBouncing = true
        celebrationCount += 1
        AIscendSound.unlock.play()
        AIscendHaptics.success()
        guard await pause(1_400) else { return }

        // 7. Hold here until the account work has really finished.
        await waitUntilReady()
        guard !Task.isCancelled else { return }
        completeStep(0)

        // 8. Build the next screen underneath while the loader still covers it.
        await onHandOff()
        guard !Task.isCancelled else { return }
        completeStep(1)
        guard await pause(250) else { return }

        // 9. Cendi implodes back into the core and the logo springs out of the flash,
        //    then the whole thing bursts away over a screen that is already built.
        isBouncing = false
        withAnimation(.easeIn(duration: 0.26)) {
            logoRevealed = false
            ringRevealed = false
            metricsRevealed = false
        }
        guard await pause(260) else { return }
        await morph {
            logoPhase = .collapsed
        } reveal: {
            logoPhase = .shown
        }
        guard await pause(520) else { return }

        burstDate = .now
        withAnimation(.easeIn(duration: 0.45)) {
            isFinishing = true
        }
        guard await pause(480) else { return }
        completeOnce()
    }

    /// The flash between the logo and Cendi: `hide` lands instantly under the flash,
    /// `reveal` springs out of it with an overshoot.
    @MainActor
    private func morph(hide: () -> Void, reveal: () -> Void) async {
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant, hide)
        morphCount += 1
        AIscendHaptics.mediumImpact()
        withAnimation(.spring(response: 0.5, dampingFraction: 0.52), reveal)
    }

    /// One tick per spot, timed to when each one bursts during the linear acne clear.
    @MainActor
    private func playPopHaptics() async {
        let spotCount = 7
        let window = 0.24
        let spacing = Self.clearDuration * (1 - window) / Double(spotCount - 1)
        let burstOffset = Self.clearDuration * window * 0.35
        guard await pause(Int(burstOffset * 1000)) else { return }
        for index in 0..<spotCount {
            AIscendHaptics.selection()
            if index < spotCount - 1 {
                guard await pause(Int(spacing * 1000)) else { return }
            }
        }
    }

    @MainActor
    private func completeStep(_ index: Int) {
        withAnimation(.smooth(duration: 0.35)) {
            completedStepCount = index + 1
            currentStepIndex = min(index + 1, steps.count - 1)
        }
        AIscendHaptics.selection()
    }

    /// Holds until the app reports ready. It never fades out early: finishing before
    /// sign-in resolved used to leave only the empty purple backdrop.
    @MainActor
    private func waitUntilReady() async {
        let slowAfter = Date.now.addingTimeInterval(5)
        while !isReady(), !Task.isCancelled {
            if !isSlow, Date.now > slowAfter {
                withAnimation(.easeOut(duration: 0.3)) { isSlow = true }
            }
            try? await Task.sleep(for: .milliseconds(100))
        }
        if isSlow {
            withAnimation(.easeOut(duration: 0.3)) { isSlow = false }
        }
    }

    private func pause(_ milliseconds: Int) async -> Bool {
        try? await Task.sleep(for: .milliseconds(milliseconds))
        return !Task.isCancelled
    }

    @MainActor
    private func completeOnce() {
        guard !didCallComplete else {
            return
        }

        didCallComplete = true
        onComplete()
    }
}

struct AIscendLaunchLoadingView: View {
    var onComplete: () -> Void = {}

    var body: some View {
        InitialAppLoader(onComplete: onComplete)
    }
}

/// A real launch state. Labels name work that is actually happening.
private struct InitialAppLoaderStep: Identifiable, Hashable {
    let id: String
    let message: String

    static let defaultSteps: [InitialAppLoaderStep] = [
        InitialAppLoaderStep(id: "account", message: "Loading your account"),
        InitialAppLoaderStep(id: "screen", message: "Opening AIscend")
    ]
}

// MARK: - Background

private struct LaunchAuroraBackground: View {
    let isAwake: Bool
    let isAnimated: Bool

    var body: some View {
        ZStack {
            Self.launchBlack

            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !isAnimated)) { context in
                MeshGradient(
                    width: 3,
                    height: 3,
                    points: meshPoints(at: context.date.timeIntervalSinceReferenceDate),
                    colors: meshColors
                )
            }
            .opacity(isAwake ? 1 : 0)

            LaunchDotGrid()
                .opacity(isAwake ? 1 : 0)

            RadialGradient(
                colors: [
                    .clear,
                    AIscendTheme.Colors.canvasBottom.opacity(0.5),
                    AIscendTheme.Colors.canvasBottom.opacity(0.88)
                ],
                center: .center,
                startRadius: 90,
                endRadius: 440
            )
        }
        .ignoresSafeArea()
    }

    /// Near-black, matching LaunchScreen.storyboard so the system splash hands off seamlessly.
    /// Matches LaunchScreen.storyboard and the app canvas, so launch → loader → app never flashes black.
    static let launchBlack = AIscendTheme.Colors.appBackground

    private var meshColors: [Color] {
        [
            Self.launchBlack,
            AIscendTheme.Colors.accentDeep.opacity(0.38),
            Self.launchBlack,

            AIscendTheme.Colors.accentDeep.opacity(0.28),
            AIscendTheme.Colors.accentPrimary.opacity(0.22),
            AIscendTheme.Colors.accentCyan.opacity(0.08),

            Self.launchBlack,
            Self.launchBlack,
            Self.launchBlack
        ]
    }

    private func meshPoints(at time: TimeInterval) -> [SIMD2<Float>] {
        let s = Float(sin(time * 0.7))
        let c = Float(cos(time * 0.55))

        return [
            [0, 0], [0.5 + 0.12 * s, 0], [1, 0],
            [0, 0.45 + 0.1 * c], [0.5 + 0.1 * c, 0.42 + 0.08 * s], [1, 0.5 - 0.1 * s],
            [0, 1], [0.5 - 0.12 * c, 1], [1, 1]
        ]
    }
}

private struct LaunchDotGrid: View {
    var body: some View {
        Canvas { context, size in
            let spacing: CGFloat = 22
            let dot: CGFloat = 1.5
            var path = Path()
            var y = spacing / 2

            while y < size.height {
                var x = spacing / 2
                while x < size.width {
                    path.addEllipse(in: CGRect(x: x - dot / 2, y: y - dot / 2, width: dot, height: dot))
                    x += spacing
                }
                y += spacing
            }

            context.fill(path, with: .color(Color.white.opacity(0.07)))
        }
        .mask {
            RadialGradient(
                colors: [.white, .clear],
                center: .center,
                startRadius: 40,
                endRadius: 380
            )
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Particles

private struct LaunchParticle {
    let angle: Double
    let startRadius: Double
    let jitter: Double
    let speed: Double
    let size: Double
    let brightness: Double

    init(index: Int) {
        func random(_ seed: Double) -> Double {
            let value = sin(Double(index) * 12.9898 + seed * 78.233) * 43758.5453
            return value - floor(value)
        }

        angle = Double(index) * 2.399963
        startRadius = 190 + random(1) * 150
        jitter = random(2)
        speed = 0.6 + random(3) * 0.8
        size = 0.9 + random(4) * 1.4
        brightness = random(5)
    }
}

private struct LaunchParticleField: View {
    let convergeDate: Date?
    let burstDate: Date?

    private static let particles = (0..<28).map(LaunchParticle.init(index:))

    var body: some View {
        // 30fps is plenty for drifting dots. Uncapped, this 800pt canvas redrew at 120Hz
        // beside the mesh and ring while sign-in work ran, which stuttered the launch
        // (worst with screen recording on, which competes for the same GPU time).
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: convergeDate == nil)) { timeline in
            Canvas { context, size in
                guard let convergeDate else {
                    return
                }

                let now = timeline.date
                let center = CGPoint(x: size.width / 2, y: size.height / 2)
                let elapsed = now.timeIntervalSince(convergeDate)
                let converge = easeOutCubic(elapsed / 0.9)
                let burst = burstDate.map { easeOutCubic(now.timeIntervalSince($0) / 0.55) } ?? 0

                context.blendMode = .plusLighter

                for particle in Self.particles {
                    let orbit = 84 + particle.jitter * 18
                    let radius = particle.startRadius
                        + (orbit - particle.startRadius) * converge
                        + burst * (200 + particle.jitter * 100)
                    let angle = particle.angle + elapsed * 0.35 * particle.speed
                    let point = CGPoint(
                        x: center.x + cos(angle) * radius,
                        y: center.y + sin(angle) * radius
                    )
                    let opacity = min(converge * 1.6, 1) * (0.35 + 0.65 * particle.brightness) * (1 - burst)
                    let r = particle.size
                    let core = CGRect(x: point.x - r, y: point.y - r, width: r * 2, height: r * 2)

                    context.fill(
                        Path(ellipseIn: core.insetBy(dx: -r * 2, dy: -r * 2)),
                        with: .color(AIscendTheme.Colors.accentGlow.opacity(opacity * 0.25))
                    )
                    context.fill(
                        Path(ellipseIn: core),
                        with: .color(Color.white.opacity(opacity))
                    )
                }
            }
        }
    }

    private func easeOutCubic(_ value: Double) -> Double {
        let t = min(max(value, 0), 1)
        return 1 - pow(1 - t, 3)
    }
}

// MARK: - Emblem

private struct LaunchScanEmblem: View {
    let mood: AIscendMascot.Mood
    let confidence: CGFloat
    let acne: CGFloat
    let jawline: CGFloat
    let glowUp: CGFloat
    let scanProgress: CGFloat
    let skinScore: Double
    let scoreLocked: Bool
    let finaleRevealed: Bool
    let celebrationCount: Int
    let isRevealed: Bool
    /// The score gauge only appears once the scan starts.
    let ringRevealed: Bool
    /// The sad beat: Cendi sinks and shrinks a touch.
    let slumped: Bool
    /// Happy hops on a loop for the finale.
    let isBouncing: Bool
    let isFinishing: Bool
    let isAnimated: Bool

    @State private var cometSpinning = false
    @State private var armOut = false
    @State private var waveAngle: Double = 28

    private let emblemSize: CGFloat = 156
    private let ringSize: CGFloat = 204

    var body: some View {
        ZStack {
            Group {
                LaunchScoreTicks(progress: skinScore / 100, diameter: ringSize + 30)
                LaunchScoreRing(progress: skinScore / 100, diameter: ringSize)
                comet
                prismRing
                lockShockwave
            }
            .scaleEffect(isFinishing ? 1.3 : (ringRevealed ? 1 : 0.88))
            .opacity(ringRevealed && !isFinishing ? 1 : 0)

            LaunchSparkleBurst(trigger: celebrationCount, radius: ringSize / 2 + 30)
                .opacity(isAnimated && !isFinishing ? 1 : 0)

            // Arm and face hop together so the wave follows the bounce.
            ZStack {
                // Cendi's arm, behind the face so it pops out from the side.
                CendiArm(size: emblemSize)
                    .rotationEffect(.degrees(waveAngle), anchor: .bottom)
                    .scaleEffect(armOut ? 1 : 0.2, anchor: .bottom)
                    .opacity(armOut && !isFinishing ? 1 : 0)
                    .offset(x: emblemSize * 0.47, y: -emblemSize * 0.12)
                    .accessibilityHidden(true)

                // One face the whole way: sad and broken out, scanned, cleared, then
                // celebrating. A mascot story, not a picture of anyone's results.
                AIscendMascot(
                    mood: mood,
                    size: emblemSize,
                    showsHalo: true,
                    acne: acne,
                    glowUp: glowUp,
                    frameRate: 60,
                    confidence: confidence,
                    jawline: jawline
                )
                .overlay {
                    if isAnimated {
                        LaunchFaceTrackingOverlay(progress: scanProgress, size: emblemSize)
                            .allowsHitTesting(false)
                    }
                }
            }
            .keyframeAnimator(initialValue: LaunchHop(), repeating: isBouncing && isAnimated) { content, hop in
                content
                    .scaleEffect(x: hop.stretchX, y: hop.stretchY, anchor: .bottom)
                    .offset(y: hop.lift)
            } keyframes: { _ in
                KeyframeTrack(\.lift) {
                    LinearKeyframe(0, duration: 0.12)
                    CubicKeyframe(-30, duration: 0.3)
                    CubicKeyframe(0, duration: 0.26)
                    LinearKeyframe(0, duration: 0.3)
                }
                KeyframeTrack(\.stretchY) {
                    CubicKeyframe(0.9, duration: 0.12)
                    CubicKeyframe(1.07, duration: 0.18)
                    CubicKeyframe(1, duration: 0.38)
                    CubicKeyframe(0.88, duration: 0.08)
                    SpringKeyframe(1, duration: 0.22)
                }
                KeyframeTrack(\.stretchX) {
                    CubicKeyframe(1.08, duration: 0.12)
                    CubicKeyframe(0.95, duration: 0.18)
                    CubicKeyframe(1, duration: 0.38)
                    CubicKeyframe(1.1, duration: 0.08)
                    SpringKeyframe(1, duration: 0.22)
                }
            }
            .offset(y: isRevealed && slumped ? 8 : 0)
            .scaleEffect(isFinishing ? 1.18 : (isRevealed ? (slumped ? 0.95 : 1 + 0.04 * glowUp) : (isAnimated ? 0.12 : 0.9)))
            .brightness(isRevealed || !isAnimated ? 0 : 0.8)
            .blur(radius: isRevealed && !isFinishing ? 0 : 6)
            .opacity(isRevealed && !isFinishing ? 1 : 0)

            LaunchScorePill(score: skinScore, isLocked: scoreLocked)
                .offset(y: ringSize / 2 + 4)
                .scaleEffect(ringRevealed ? 1 : 0.7, anchor: .top)
                .opacity(ringRevealed && !isFinishing ? 1 : 0)
        }
        .frame(width: ringSize + 44, height: ringSize + 44)
        .background {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            AIscendTheme.Colors.accentGlow.opacity(0.12 + 0.1 * Double(glowUp)),
                            AIscendTheme.Colors.accentPrimary.opacity(0.1),
                            .clear
                        ],
                        center: .center,
                        startRadius: 6,
                        endRadius: 140
                    )
                )
                .frame(width: 280, height: 280)
                .scaleEffect(isFinishing ? 1.4 : 1)
                .opacity(isRevealed && !isFinishing ? 1 : 0)
        }
        .onAppear {
            guard isAnimated else { return }
            // Render-server driven spin: perfectly smooth and costs nothing per frame.
            withAnimation(.linear(duration: 2.6).repeatForever(autoreverses: false)) {
                cometSpinning = true
            }
        }
        .task(id: celebrationCount) {
            guard celebrationCount > 0, isAnimated else { return }
            await wave()
        }
    }

    /// Cendi's hello: the arm pops out, waves twice and tucks back in.
    @MainActor
    private func wave() async {
        waveAngle = 28
        withAnimation(.spring(response: 0.32, dampingFraction: 0.62)) { armOut = true }
        try? await Task.sleep(for: .milliseconds(220))
        for angle in [6.0, 44, 6, 44, 10, 28] {
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.17)) { waveAngle = angle }
            try? await Task.sleep(for: .milliseconds(170))
        }
        try? await Task.sleep(for: .milliseconds(240))
        guard !Task.isCancelled else { return }
        withAnimation(.easeIn(duration: 0.22)) { armOut = false }
    }

    /// Iridescent ring that lights up for the finale and slowly counter-rotates,
    /// so the screen stays alive while the next screen builds.
    private var prismRing: some View {
        Circle()
            .stroke(
                AngularGradient(
                    colors: [
                        AIscendTheme.Colors.accentMint,
                        AIscendTheme.Colors.accentCyan,
                        AIscendTheme.Colors.accentGlow,
                        AIscendTheme.Colors.accentPrimary.opacity(0.2),
                        AIscendTheme.Colors.accentMint
                    ],
                    center: .center
                ),
                style: StrokeStyle(lineWidth: 2.2, lineCap: .round, dash: [2, 7])
            )
            .frame(width: ringSize + 18, height: ringSize + 18)
            .rotationEffect(.degrees(cometSpinning ? -360 : 0))
            .shadow(color: AIscendTheme.Colors.accentCyan.opacity(0.4), radius: 5)
            .scaleEffect(finaleRevealed ? 1 : 0.9)
            .opacity(finaleRevealed ? 0.8 : 0)
            .allowsHitTesting(false)
    }

    /// A ring of light that blasts outward the moment the score locks in.
    private var lockShockwave: some View {
        Circle()
            .stroke(AIscendTheme.Colors.accentMint, lineWidth: 3)
            .frame(width: ringSize, height: ringSize)
            .keyframeAnimator(initialValue: LaunchShockwave(), trigger: scoreLocked) { content, value in
                content
                    .scaleEffect(value.scale)
                    .opacity(value.opacity)
                    .blur(radius: value.blur)
            } keyframes: { _ in
                KeyframeTrack(\.opacity) {
                    LinearKeyframe(0.95, duration: 0.06)
                    CubicKeyframe(0, duration: 0.7)
                }
                KeyframeTrack(\.scale) {
                    LinearKeyframe(1, duration: 0.06)
                    CubicKeyframe(1.5, duration: 0.7)
                }
                KeyframeTrack(\.blur) {
                    LinearKeyframe(0, duration: 0.06)
                    CubicKeyframe(6, duration: 0.7)
                }
            }
            .allowsHitTesting(false)
    }

    /// Faint orbiting arc just outside the face.
    private var comet: some View {
        Circle()
            .trim(from: 0, to: 0.2)
            .stroke(
                AngularGradient(
                    colors: [.clear, AIscendTheme.Colors.accentGlow.opacity(0.9)],
                    center: .center,
                    startAngle: .degrees(0),
                    endAngle: .degrees(72)
                ),
                style: StrokeStyle(lineWidth: 1.5, lineCap: .round)
            )
            .frame(width: ringSize + 44, height: ringSize + 44)
            .rotationEffect(.degrees(cometSpinning ? 360 : 0))
            .opacity(isAnimated ? 0.6 : 0)
    }
}

/// One happy hop: crouch, jump, land with a squash. Squash stays within 0.88–1.1.
private struct LaunchHop {
    var lift: CGFloat = 0
    var stretchX: CGFloat = 1
    var stretchY: CGFloat = 1
}

/// Where the logo is in its turn into Cendi and back.
private enum LaunchLogoPhase {
    case hidden, shown, windUp, collapsed, gone

    var scale: CGFloat {
        switch self {
        case .hidden: 0.55
        case .shown: 1
        case .windUp: 1.12
        case .collapsed, .gone: 0.06
        }
    }

    var rotation: Double { self == .windUp ? 18 : (self == .collapsed || self == .gone ? -340 : 0) }
    var brightness: Double { self == .collapsed || self == .gone ? 0.9 : 0 }
    var opacity: Double { self == .hidden || self == .gone ? 0 : 1 }
}

/// A white-hot bloom and a shockwave ring from the centre, once per trigger.
private struct LaunchMorphFlash: View {
    let trigger: Int

    var body: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [.white, AIscendTheme.Colors.accentGlow.opacity(0.75), .clear], center: .center, startRadius: 0, endRadius: 80))
                .frame(width: 160, height: 160)
            Circle()
                .stroke(LinearGradient(colors: [.white, AIscendTheme.Colors.accentGlow, AIscendTheme.Colors.accentMint], startPoint: .top, endPoint: .bottom), lineWidth: 3)
                .frame(width: 150, height: 150)
        }
        .blendMode(.plusLighter)
        .keyframeAnimator(initialValue: LaunchShockwave(), trigger: trigger) { content, value in
            content
                .scaleEffect(value.scale)
                .opacity(value.opacity)
                .blur(radius: value.blur)
        } keyframes: { _ in
            KeyframeTrack(\.opacity) {
                LinearKeyframe(1, duration: 0.04)
                CubicKeyframe(0, duration: 0.6)
            }
            KeyframeTrack(\.scale) {
                LinearKeyframe(0.15, duration: 0.04)
                CubicKeyframe(2.1, duration: 0.6)
            }
            KeyframeTrack(\.blur) {
                LinearKeyframe(0, duration: 0.04)
                CubicKeyframe(8, duration: 0.6)
            }
        }
        .accessibilityHidden(true)
    }
}

private struct LaunchShockwave {
    var scale: CGFloat = 1
    var opacity: Double = 0
    var blur: CGFloat = 0
}

/// The skin score gauge: a thick arc that sweeps rose → amber → mint as it fills,
/// with a glowing head riding the leading edge.
private struct LaunchScoreRing: View, Animatable {
    var progress: Double
    let diameter: CGFloat

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    private let lineWidth: CGFloat = 7

    var body: some View {
        let clamped = min(max(progress, 0), 1)
        let head = launchScoreColor(clamped * 100)

        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.07), lineWidth: lineWidth)

            Circle()
                .trim(from: 0, to: clamped)
                .stroke(
                    AngularGradient(
                        stops: [
                            .init(color: Color(red: 0.98, green: 0.36, blue: 0.46), location: 0),
                            .init(color: AIscendTheme.Colors.accentAmber, location: 0.5),
                            .init(color: AIscendTheme.Colors.accentMint, location: 0.85),
                            .init(color: Color.white, location: 1)
                        ],
                        center: .center
                    ),
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .shadow(color: head.opacity(0.65), radius: 10)

            if clamped > 0.005 {
                Circle()
                    .fill(Color.white)
                    .frame(width: lineWidth + 3, height: lineWidth + 3)
                    .shadow(color: head, radius: 8)
                    .shadow(color: head.opacity(0.6), radius: 16)
                    .offset(x: diameter / 2)
                    .rotationEffect(.degrees(360 * clamped))
            }
        }
        .rotationEffect(.degrees(-90))
        .frame(width: diameter, height: diameter)
    }
}

/// Fine tick marks around the gauge that light up as the score passes them.
private struct LaunchScoreTicks: View, Animatable {
    var progress: Double
    let diameter: CGFloat

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    private static let tickCount = 60

    var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let outer = min(size.width, size.height) / 2
            let lit = progress * Double(Self.tickCount)

            for index in 0..<Self.tickCount {
                let angle = Double(index) / Double(Self.tickCount) * 2 * .pi - .pi / 2
                let isMajor = index % 5 == 0
                let length: CGFloat = isMajor ? 6 : 3.5
                let start = CGPoint(x: center.x + cos(angle) * (outer - length), y: center.y + sin(angle) * (outer - length))
                let end = CGPoint(x: center.x + cos(angle) * outer, y: center.y + sin(angle) * outer)
                var tick = Path()
                tick.move(to: start)
                tick.addLine(to: end)

                let on = min(max(lit - Double(index), 0), 1)
                let color = on > 0
                    ? launchScoreColor(Double(index) / Double(Self.tickCount) * 100).opacity(0.35 + 0.6 * on)
                    : Color.white.opacity(isMajor ? 0.14 : 0.07)
                context.stroke(tick, with: .color(color), style: StrokeStyle(lineWidth: isMajor ? 1.6 : 1.1, lineCap: .round))
            }
        }
        .frame(width: diameter, height: diameter)
        .allowsHitTesting(false)
    }
}

/// "SKIN SCORE 96" badge sitting on the bottom of the gauge, counting live.
private struct LaunchScorePill: View, Animatable {
    var score: Double
    let isLocked: Bool

    var animatableData: Double {
        get { score }
        set { score = newValue }
    }

    var body: some View {
        let color = launchScoreColor(score)

        HStack(spacing: 8) {
            Text("SKIN SCORE")
                .font(.system(size: 10, weight: .heavy, design: .rounded))
                .tracking(1.2)
                .foregroundStyle(Color.white.opacity(0.62))

            Text("\(Int(score.rounded()))")
                .font(.system(size: 22, weight: .black, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(
                    LinearGradient(colors: [Color.white, color], startPoint: .top, endPoint: .bottom)
                )
                .frame(minWidth: 30, alignment: .leading)

            if isLocked {
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 11, weight: .black))
                    .foregroundStyle(AIscendTheme.Colors.accentMint)
                    .transition(.scale(scale: 0.2).combined(with: .opacity))
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(
            Capsule(style: .continuous)
                .fill(Color(red: 0.06, green: 0.03, blue: 0.12).opacity(0.92))
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke(color.opacity(0.75), lineWidth: 1.2)
        )
        .shadow(color: color.opacity(isLocked ? 0.75 : 0.4), radius: isLocked ? 16 : 10)
        .scaleEffect(isLocked ? 1.08 : 1)
        .accessibilityHidden(true)
    }
}

// MARK: - Skin metrics

/// Three sub-scores in a glass card. Each bar starts at a weak reading, then fills
/// in a staggered wave with a glowing head while the breakouts clear; once the score
/// locks, each row shows how far it climbed.
private struct LaunchSkinMetricsCard: View, Animatable {
    var progress: Double
    let isLocked: Bool

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    private static let metrics: [(label: String, symbol: String, from: Double, to: Double)] = [
        ("Clarity", "sparkles", 31, 97),
        ("Texture", "circle.grid.3x3.fill", 44, 94),
        ("Glow", "sun.max.fill", 36, 98)
    ]

    var body: some View {
        VStack(spacing: 11) {
            ForEach(Self.metrics.indices, id: \.self) { index in
                row(index)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: 320)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color.white.opacity(0.05))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(
                    LinearGradient(
                        colors: [Color.white.opacity(0.14), AIscendTheme.Colors.accentGlow.opacity(0.06)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1
                )
        )
        .accessibilityHidden(true)
    }

    private func row(_ index: Int) -> some View {
        let metric = Self.metrics[index]
        let local = min(max((progress - Double(index) * 0.12) / 0.76, 0), 1)
        let eased = 1 - pow(1 - local, 3)
        let value = metric.from + (metric.to - metric.from) * eased
        let color = launchScoreColor(value)

        return HStack(spacing: 10) {
            Image(systemName: metric.symbol)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(color)
                .frame(width: 16)

            Text(metric.label)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                .frame(width: 58, alignment: .leading)

            GeometryReader { proxy in
                let width = proxy.size.width * value / 100
                ZStack(alignment: .leading) {
                    Capsule(style: .continuous)
                        .fill(Color.white.opacity(0.08))
                    Capsule(style: .continuous)
                        .fill(LinearGradient(colors: [color.opacity(0.45), color], startPoint: .leading, endPoint: .trailing))
                        .frame(width: width)
                        .shadow(color: color.opacity(0.55), radius: 5)
                    Circle()
                        .fill(Color.white)
                        .frame(width: 9, height: 9)
                        .shadow(color: color, radius: 5)
                        .offset(x: max(width - 6, 0))
                }
            }
            .frame(height: 7)

            Text("\(Int(value.rounded()))")
                .font(.system(size: 15, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(Color.white)
                .frame(width: 26, alignment: .trailing)

            Text("+\(Int(metric.to - metric.from))")
                .font(.system(size: 10, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(AIscendTheme.Colors.accentMint)
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(Capsule().fill(AIscendTheme.Colors.accentMint.opacity(0.14)))
                .opacity(isLocked ? 1 : 0)
                .scaleEffect(isLocked ? 1 : 0.5)
                .animation(.spring(response: 0.38, dampingFraction: 0.6).delay(Double(index) * 0.08), value: isLocked)
        }
    }
}

// MARK: - Confetti

/// One burst of confetti thrown up from Cendi that tumbles down under gravity.
private struct LaunchConfetti: View {
    let startDate: Date?

    private static let lifetime: Double = 2.8
    private static let pieces = (0..<64).map(LaunchConfettiPiece.init(index:))
    private static let colors: [Color] = [
        AIscendTheme.Colors.accentGlow, AIscendTheme.Colors.accentMint, AIscendTheme.Colors.accentAmber,
        AIscendTheme.Colors.accentCyan, Color(red: 1.0, green: 0.5, blue: 0.78), .white
    ]

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: !isRunning)) { timeline in
            Canvas { context, size in
                guard let startDate else { return }
                let t = timeline.date.timeIntervalSince(startDate)
                guard t >= 0, t < Self.lifetime else { return }
                let origin = CGPoint(x: size.width / 2, y: size.height / 2)
                let fade = min(max((Self.lifetime - t) / 0.6, 0), 1)

                for piece in Self.pieces {
                    let local = t - piece.delay
                    guard local > 0 else { continue }
                    // Air drag slows the throw; gravity pulls it back down.
                    let drag = (1 - exp(-1.6 * local)) / 1.6
                    let x = origin.x + piece.velocity.dx * drag + sin(local * piece.wobble) * 10
                    let y = origin.y + piece.velocity.dy * drag + 520 * local * local
                    let spin = local * piece.spin
                    var piece2D = context
                    piece2D.translateBy(x: x, y: y)
                    piece2D.rotate(by: .radians(spin))
                    piece2D.scaleBy(x: cos(spin * 1.7), y: 1)
                    piece2D.opacity = fade
                    let rect = CGRect(x: -piece.width / 2, y: -piece.height / 2, width: piece.width, height: piece.height)
                    piece2D.fill(
                        piece.isRound ? Path(ellipseIn: rect) : Path(roundedRect: rect, cornerRadius: 1.5),
                        with: .color(Self.colors[piece.colorIndex % Self.colors.count])
                    )
                }
            }
        }
        .accessibilityHidden(true)
    }

    private var isRunning: Bool {
        guard let startDate else { return false }
        return Date.now.timeIntervalSince(startDate) < Self.lifetime
    }
}

private struct LaunchConfettiPiece {
    let velocity: CGVector
    let delay: Double
    let spin: Double
    let wobble: Double
    let width: CGFloat
    let height: CGFloat
    let isRound: Bool
    let colorIndex: Int

    init(index: Int) {
        func random(_ seed: Double) -> Double {
            let value = sin(Double(index) * 91.345 + seed * 47.853) * 43758.5453
            return value - floor(value)
        }
        // Mostly upward, fanned about 70° either side.
        let angle = -Double.pi / 2 + (random(1) - 0.5) * 2.4
        let speed = 520 + random(2) * 520
        velocity = CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed)
        delay = random(3) * 0.12
        spin = (random(4) - 0.5) * 14
        wobble = 4 + random(5) * 6
        width = 5 + random(6) * 4
        height = 9 + random(7) * 6
        isRound = index.isMultiple(of: 5)
        colorIndex = index
    }
}


/// Rose for a rough score, amber in the middle, mint once the skin is clear.
private func launchScoreColor(_ score: Double) -> Color {
    let rose = Color(red: 0.98, green: 0.36, blue: 0.46)
    let amber = AIscendTheme.Colors.accentAmber
    let mint = AIscendTheme.Colors.accentMint
    let t = min(max(score / 100, 0), 1)
    if t < 0.55 {
        return rose.mix(with: amber, by: t / 0.55)
    }
    return amber.mix(with: mint, by: min((t - 0.55) / 0.3, 1))
}

/// The scan pass drawn over Cendi: corner brackets lock onto the face, one soft
/// beam sweeps down, and tracking points (with a sparse mesh between them) light up
/// just after the beam crosses them. Everything fades out when the pass ends.
/// Positions are Cendi's own features, in the mascot's layout units.
private struct LaunchFaceTrackingOverlay: View, Animatable {
    var progress: CGFloat
    let size: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    /// (x, y) as fractions of the mascot's side, from its centre.
    private static let points: [CGPoint] = [
        CGPoint(x: -0.16, y: -0.2), CGPoint(x: 0.16, y: -0.2),     // brows
        CGPoint(x: -0.27, y: -0.07), CGPoint(x: 0.27, y: -0.07),   // temples
        CGPoint(x: -0.16, y: 0.05), CGPoint(x: 0.16, y: 0.05),     // under the eyes
        CGPoint(x: 0, y: 0.04),                                    // nose bridge
        CGPoint(x: -0.12, y: 0.14), CGPoint(x: 0.12, y: 0.14),     // mouth corners
        CGPoint(x: -0.3, y: 0.18), CGPoint(x: 0.3, y: 0.18),       // jaw
        CGPoint(x: 0, y: 0.38)                                     // chin
    ]
    private static let edges: [(Int, Int)] = [
        (0, 1), (0, 2), (1, 3), (2, 4), (3, 5), (4, 6), (5, 6),
        (4, 7), (5, 8), (7, 8), (2, 9), (3, 10), (9, 7), (10, 8),
        (9, 11), (10, 11), (7, 11), (8, 11)
    ]

    var body: some View {
        Canvas { context, canvasSize in
            let p = min(max(progress, 0), 1)
            // Fade in over the first 8%, out over the last 12%.
            let presence = Double(min(p / 0.08, 1) * min((1 - p) / 0.12, 1))
            guard presence > 0.001 else { return }
            let center = CGPoint(x: canvasSize.width / 2, y: canvasSize.height / 2)
            let radius = size * 0.44
            let mint = AIscendTheme.Colors.accentMint

            // Corner brackets: the face is "found".
            let box = CGRect(x: center.x - radius * 1.08, y: center.y - radius * 1.08, width: radius * 2.16, height: radius * 2.16)
            let arm = radius * 0.28
            var brackets = Path()
            for (corner, dx, dy) in [(CGPoint(x: box.minX, y: box.minY), 1.0, 1.0), (CGPoint(x: box.maxX, y: box.minY), -1.0, 1.0),
                                     (CGPoint(x: box.minX, y: box.maxY), 1.0, -1.0), (CGPoint(x: box.maxX, y: box.maxY), -1.0, -1.0)] {
                brackets.move(to: CGPoint(x: corner.x + CGFloat(dx) * arm, y: corner.y))
                brackets.addLine(to: corner)
                brackets.addLine(to: CGPoint(x: corner.x, y: corner.y + CGFloat(dy) * arm))
            }
            context.stroke(brackets, with: .color(Color.white.opacity(0.55 * presence)), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))

            // The beam: a thin bright line with a soft trailing wash above it.
            let beamY = center.y - radius + radius * 2 * p
            let half = sqrt(max(radius * radius - (beamY - center.y) * (beamY - center.y), 0))
            let wash = CGRect(x: center.x - half, y: beamY - radius * 0.35, width: half * 2, height: radius * 0.35)
            context.fill(Path(wash), with: .linearGradient(
                Gradient(colors: [.clear, mint.opacity(0.16 * presence)]),
                startPoint: CGPoint(x: wash.midX, y: wash.minY),
                endPoint: CGPoint(x: wash.midX, y: wash.maxY)
            ))
            var line = Path()
            line.move(to: CGPoint(x: center.x - half, y: beamY))
            line.addLine(to: CGPoint(x: center.x + half, y: beamY))
            context.stroke(line, with: .color(mint.opacity(0.85 * presence)), lineWidth: 1.4)

            // Tracking points and mesh, lit once the beam has passed them.
            func lit(_ point: CGPoint) -> Double {
                let y = center.y + point.y * size
                return Double(min(max((beamY - y) / (radius * 0.25), 0), 1))
            }
            func position(_ point: CGPoint) -> CGPoint {
                CGPoint(x: center.x + point.x * size, y: center.y + point.y * size)
            }
            for (a, b) in Self.edges {
                let amount = min(lit(Self.points[a]), lit(Self.points[b]))
                guard amount > 0 else { continue }
                var edge = Path()
                edge.move(to: position(Self.points[a]))
                edge.addLine(to: position(Self.points[b]))
                context.stroke(edge, with: .color(mint.opacity(0.22 * amount * presence)), lineWidth: 0.8)
            }
            for point in Self.points {
                let amount = lit(point)
                guard amount > 0 else { continue }
                let at = position(point)
                let r: CGFloat = 1.8
                context.fill(Path(ellipseIn: CGRect(x: at.x - r, y: at.y - r, width: r * 2, height: r * 2)),
                             with: .color(Color.white.opacity(0.9 * amount * presence)))
            }
        }
        .frame(width: size * 1.3, height: size * 1.3)
        .accessibilityHidden(true)
    }
}

// MARK: - Sparkle burst

/// Four-point stars that shoot out from Cendi and twinkle away, once per trigger.
private struct LaunchSparkleBurst: View {
    let trigger: Int
    let radius: CGFloat

    private static let count = 10

    var body: some View {
        ZStack {
            ForEach(0..<Self.count, id: \.self) { index in
                let angle = Double(index) / Double(Self.count) * 2 * .pi - .pi / 2
                let reach = radius * (index.isMultiple(of: 2) ? 1 : 0.78)
                let size: CGFloat = index.isMultiple(of: 3) ? 16 : 10
                let color = index.isMultiple(of: 2) ? AIscendTheme.Colors.accentMint : AIscendTheme.Colors.accentGlow

                LaunchSparkleShape()
                    .fill(
                        LinearGradient(colors: [Color.white, color], startPoint: .top, endPoint: .bottom)
                    )
                    .frame(width: size, height: size)
                    .shadow(color: color.opacity(0.9), radius: 6)
                    .keyframeAnimator(initialValue: LaunchSparkleFrame(), trigger: trigger) { content, frame in
                        content
                            .scaleEffect(frame.scale)
                            .rotationEffect(.degrees(frame.spin))
                            .offset(x: cos(angle) * reach * frame.travel, y: sin(angle) * reach * frame.travel)
                            .opacity(frame.opacity)
                    } keyframes: { _ in
                        KeyframeTrack(\.travel) {
                            LinearKeyframe(0.35, duration: 0.01)
                            CubicKeyframe(1, duration: 0.55)
                            CubicKeyframe(1.08, duration: 0.6)
                        }
                        KeyframeTrack(\.scale) {
                            LinearKeyframe(0.2, duration: 0.01 + Double(index % 3) * 0.04)
                            SpringKeyframe(1.15, duration: 0.35)
                            CubicKeyframe(0.7, duration: 0.3)
                            CubicKeyframe(1, duration: 0.2)
                            CubicKeyframe(0, duration: 0.35)
                        }
                        KeyframeTrack(\.opacity) {
                            LinearKeyframe(1, duration: 0.05)
                            LinearKeyframe(1, duration: 0.6)
                            CubicKeyframe(0.45, duration: 0.15)
                            CubicKeyframe(1, duration: 0.15)
                            CubicKeyframe(0, duration: 0.3)
                        }
                        KeyframeTrack(\.spin) {
                            LinearKeyframe(0, duration: 0.01)
                            CubicKeyframe(index.isMultiple(of: 2) ? 90 : -90, duration: 1.2)
                        }
                    }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct LaunchSparkleFrame {
    var travel: CGFloat = 0
    var scale: CGFloat = 0
    var opacity: Double = 0
    var spin: Double = 0
}

private struct LaunchSparkleShape: Shape {
    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let outer = min(rect.width, rect.height) / 2
        let inner = outer * 0.28
        var path = Path()
        for point in 0..<8 {
            let angle = Double(point) * .pi / 4 - .pi / 2
            let r = point.isMultiple(of: 2) ? outer : inner
            let p = CGPoint(x: center.x + cos(angle) * r, y: center.y + sin(angle) * r)
            if point == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        path.closeSubpath()
        return path
    }
}

// MARK: - Wordmark

private struct LaunchStaggeredWordmark: View {
    let text: String
    let isRevealed: Bool
    /// Runs a light sweep across the letters on a loop.
    var shines = false
    let isAnimated: Bool

    @State private var sweep = false

    var body: some View {
        letters
            .overlay {
                if shines && isAnimated {
                    GeometryReader { proxy in
                        LinearGradient(
                            colors: [.clear, Color.white.opacity(0.9), .clear],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                        .frame(width: proxy.size.width * 0.32)
                        .rotationEffect(.degrees(14))
                        .offset(x: sweep ? proxy.size.width * 1.1 : -proxy.size.width * 0.45)
                    }
                    .mask(letters)
                    .allowsHitTesting(false)
                    .onAppear {
                        withAnimation(.easeInOut(duration: 1.15).delay(0.15).repeatForever(autoreverses: false)) {
                            sweep = true
                        }
                    }
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(text)
    }

    private var letters: some View {
        HStack(spacing: 0.5) {
            ForEach(Array(text.enumerated()), id: \.offset) { index, character in
                Text(String(character))
                    .font(.system(size: 36, weight: .bold, design: .default))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [AIscendTheme.Colors.textPrimary, AIscendTheme.Colors.accentGlow],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .opacity(isRevealed ? 1 : 0)
                    .offset(y: isRevealed || !isAnimated ? 0 : 14)
                    .blur(radius: isRevealed || !isAnimated ? 0 : 6)
                    .animation(
                        isAnimated
                            ? .spring(response: 0.42, dampingFraction: 0.78).delay(Double(index) * 0.04)
                            : nil,
                        value: isRevealed
                    )
            }
        }
    }
}

// MARK: - Steps

private struct LaunchStepIndicator: View {
    let steps: [InitialAppLoaderStep]
    let currentIndex: Int
    let completedCount: Int
    let isAnimated: Bool

    private var isComplete: Bool {
        completedCount >= steps.count
    }

    var body: some View {
        VStack(spacing: AIscendTheme.Spacing.small) {
            HStack(spacing: AIscendTheme.Spacing.xSmall) {
                statusGlyph
                    .frame(width: 16, height: 16)

                ZStack {
                    Text(steps[min(currentIndex, steps.count - 1)].message)
                        .id(currentIndex)
                        .transition(
                            .asymmetric(
                                insertion: .offset(y: 12).combined(with: .opacity),
                                removal: .offset(y: -12).combined(with: .opacity)
                            )
                        )
                }
                .font(.system(size: 14, weight: .medium, design: .default))
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(height: 20)
                .clipped()
            }

            HStack(spacing: 6) {
                ForEach(steps.indices, id: \.self) { index in
                    Capsule(style: .continuous)
                        .fill(Color.white.opacity(0.10))
                        .overlay {
                            Capsule(style: .continuous)
                                .fill(
                                    LinearGradient(
                                        colors: [
                                            AIscendTheme.Colors.accentCyan,
                                            AIscendTheme.Colors.accentGlow,
                                            Color.white.opacity(0.9)
                                        ],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .scaleEffect(x: index < completedCount ? 1 : 0.001, anchor: .leading)
                        }
                        .frame(width: index == currentIndex ? 34 : 18, height: 4)
                        .clipShape(Capsule(style: .continuous))
                }
            }
        }
    }

    @ViewBuilder
    private var statusGlyph: some View {
        if isComplete {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(AIscendTheme.Colors.success)
                .transition(.scale.combined(with: .opacity))
        } else if isAnimated {
            Circle()
                .fill(AIscendTheme.Colors.accentGlow)
                .frame(width: 6, height: 6)
                .phaseAnimator([false, true]) { dot, pulsing in
                    dot
                        .scaleEffect(pulsing ? 1.5 : 0.8)
                        .opacity(pulsing ? 1 : 0.5)
                } animation: { _ in
                    .easeInOut(duration: 0.45)
                }
        } else {
            Circle()
                .fill(AIscendTheme.Colors.accentGlow)
                .frame(width: 6, height: 6)
        }
    }
}

#Preview("Initial App Loader") {
    InitialAppLoader()
        .preferredColorScheme(.dark)
}

#Preview("Initial App Loader Compact") {
    InitialAppLoader()
        .preferredColorScheme(.dark)
        .frame(width: 375, height: 620)
}

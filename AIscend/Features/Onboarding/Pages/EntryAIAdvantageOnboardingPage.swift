//
//  EntryAIAdvantageOnboardingPage.swift
//  AIscend
//
//  Opens the "Your face" chapter as a short Cendi skit. Cendi tries what generic face
//  apps do (one flat photo guess, scoring a tilted selfie, a number then nothing, a big
//  claim from one pic) and is let down by each. Then he pops into nerd mode (researcher
//  outfit, glasses) and lists what AIscend does instead. Every AIscend line is a feature
//  the app really has (lessons with sources, photo + 3D scan, angle check, the daily
//  plan, caveats on photo scores). Tap anywhere skips (the flow unlocks that after 5 s).
//

import SwiftUI

struct EntryAIAdvantageOnboardingPage: View {
    /// Bumped by the flow to jump to the end of the skit.
    var skipRequest = 0
    let onReady: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct GenericTry {
        let tried: String
        let symbol: String
        let tilt: Double
        let result: String
        let detail: String
        let line: String
    }

    private struct Strength: Identifiable {
        let title: String
        let symbol: String
        let tint: Color
        var id: String { title }
    }

    private static let tries: [GenericTry] = [
        GenericTry(tried: "One flat photo guess", symbol: "person.crop.square", tilt: 0, result: "6.2/10", detail: "from 1 photo", line: "One flat photo, one guess. That’s it?"),
        GenericTry(tried: "Scores tilted selfies", symbol: "person.crop.square", tilt: -16, result: "8.9?!", detail: "tilted selfie", line: "It just scored a tilted selfie. Angles change everything."),
        GenericTry(tried: "A number, then nothing", symbol: "number.square", tilt: 0, result: "7.4", detail: "…and nothing else", line: "A number, then nothing. No plan, no next step."),
        GenericTry(tried: "Overclaims from one pic", symbol: "flame.fill", tilt: 0, result: "Top 1%!!", detail: "from one pic", line: "Huge claims from one pic. Not honest.")
    ]

    private static let strengths: [Strength] = [
        Strength(title: "Built on published research", symbol: "book.closed.fill", tint: EntryOnboardingStyle.mint),
        Strength(title: FaceMeshScan.isSupported ? "Photo + 3D face scan" : "Aligned photo scan", symbol: "cube.transparent", tint: EntryOnboardingStyle.cyan),
        Strength(title: "Checks your angle first", symbol: "viewfinder", tint: EntryOnboardingStyle.purpleSoft),
        Strength(title: "A daily plan built for you", symbol: "calendar.badge.checkmark", tint: Color(hex: "FFD166")),
        Strength(title: "Honest caveats, always", symbol: "checkmark.shield.fill", tint: EntryOnboardingStyle.mint)
    ]

    /// Cendi's nerd-mode lines; each lands with the strengths at the same index range.
    private static let nerdLines: [(line: String, reveals: Int)] = [
        ("I’m built on published research, with real sources.", 1),
        (FaceMeshScan.isSupported ? "I read a photo and a 3D scan, and check your angle first." : "I line up your photo and check your angle first.", 3),
        ("Then a daily plan built for you, not everyone. With honest caveats.", 5)
    ]

    @State private var cue: CendiCue? = CendiCue(.lookToward(CGPoint(x: -0.8, y: 0.2)), id: "advantage-open")
    @State private var line = ""
    @State private var isTalking = false
    /// Which generic try is on the card; nil before the first and after nerd mode.
    @State private var round: Int?
    @State private var rejected = false
    @State private var triedCount = 0
    @State private var isNerd = false
    @State private var shownStrengths = 0
    @State private var flash: Double = 0
    @State private var burst = 0
    @State private var shake = 0
    @State private var story: Task<Void, Never>?
    @State private var isDone = false

    var body: some View {
        GeometryReader { geometry in
            // Header, bubble, the five rows and gaps take ~420 pt; Cendi gets what is left.
            let cendiSize = min(max((geometry.size.height - 420) / 1.35, 100), 170)
            ScrollView(showsIndicators: false) {
                VStack(spacing: 10) {
                    header
                    stage(cendiSize: cendiSize)
                        .frame(height: cendiSize * 1.35)
                    bubble
                    ZStack(alignment: .top) {
                        triedGrid
                            .opacity(isNerd ? 0 : 1)
                        strengthList
                            .opacity(isNerd ? 1 : 0)
                    }
                }
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 22)
                .padding(.bottom, 16)
                .frame(minHeight: geometry.size.height, alignment: .top)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(alignment: .center) {
            RadialGradient(
                colors: [(isNerd ? EntryOnboardingStyle.mint : Color(hex: "FF7A90")).opacity(round == nil && !isNerd ? 0 : 0.16), .clear],
                center: UnitPoint(x: 0.5, y: 0.32), startRadius: 10, endRadius: 360
            )
            .ignoresSafeArea()
            .animation(.easeOut(duration: 0.5), value: isNerd)
            .allowsHitTesting(false)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("entry-onboarding-ai-advantage")
        .onAppear {
            guard story == nil, !isDone else { return }
            story = Task { await perform() }
        }
        .onDisappear {
            story?.cancel()
            story = nil
        }
        .onChange(of: skipRequest) { _, _ in finishNow() }
    }

    // MARK: Layout

    private var header: some View {
        VStack(spacing: 6) {
            Group {
                if isNerd {
                    Label("NERD MODE", systemImage: "graduationcap.fill").id("nerd")
                } else {
                    Label("CENDI TRIED THE OTHERS", systemImage: "magnifyingglass").id("tried")
                }
            }
            .font(.system(size: 12, weight: .heavy, design: .rounded))
            .tracking(1.6)
            .foregroundStyle(isNerd ? EntryOnboardingStyle.mint : EntryOnboardingStyle.purpleSoft)
            .transition(.blurReplace)

            Text("Why I beat generic face apps")
                .font(.system(size: 25, weight: .black, design: .rounded))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .minimumScaleFactor(0.8)
                .accessibilityAddTraits(.isHeader)
        }
        .padding(.top, 6)
    }

    private func stage(cendiSize: CGFloat) -> some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let showsCard = round != nil && !isNerd
            ZStack {
                if let round, !isNerd {
                    genericCard(Self.tries[round])
                        .frame(width: min(w * 0.38, 140))
                        .rotationEffect(.degrees(rejected ? -6 : -3))
                        .modifier(EntryShakeEffect(shakes: CGFloat(shake)))
                        .id(round)
                        .transition(reduceMotion ? .opacity : .move(edge: .leading).combined(with: .opacity))
                        .position(x: w * 0.22, y: h * 0.48)
                }

                ZStack {
                    morphBurst(size: cendiSize)
                    Circle()
                        .fill(RadialGradient(colors: [.white.opacity(0.9), EntryOnboardingStyle.mint.opacity(0.5), .clear], center: .center, startRadius: 0, endRadius: cendiSize * 0.55))
                        .frame(width: cendiSize * 1.1, height: cendiSize * 1.1)
                        .scaleEffect(0.6 + 0.5 * max(flash, 0))
                        .opacity(max(flash, 0))
                    CendiCharacter(
                        size: cendiSize,
                        cue: cue,
                        expression: isNerd ? .happiness : .attention,
                        showsHalo: false,
                        outfit: isNerd ? .peptide : .none,
                        isTalking: isTalking
                    )
                    .scaleEffect(x: 1 + 0.1 * flash, y: 1 - 0.16 * flash, anchor: .bottom)
                    .brightness(0.55 * max(flash, 0))
                }
                .frame(width: cendiSize * 1.4, height: cendiSize * 1.3)
                .position(x: showsCard ? w * 0.66 : w * 0.5, y: h * 0.52)
                .animation(reduceMotion ? nil : .spring(response: 0.55, dampingFraction: 0.82), value: showsCard)
                .accessibilityHidden(true)
            }
        }
    }

    /// A stand-in for "some other face app": deliberately plain, never a real brand.
    private func genericCard(_ item: GenericTry) -> some View {
        VStack(spacing: 8) {
            Text("GENERIC APP")
                .font(.system(size: 9, weight: .black, design: .rounded))
                .tracking(1)
                .foregroundStyle(Color.white.opacity(0.45))
            Image(systemName: item.symbol)
                .font(.system(size: 34, weight: .regular))
                .foregroundStyle(Color.white.opacity(0.55))
                .rotationEffect(.degrees(item.tilt))
                .frame(height: 44)
            Text(item.result)
                .font(.system(size: 24, weight: .black, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(item.detail)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(Color.white.opacity(0.5))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.vertical, 14)
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color(hex: "241B33")))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Color.white.opacity(0.12), lineWidth: 1))
        .overlay {
            // The "nope" stamp.
            Image(systemName: "xmark")
                .font(.system(size: 54, weight: .black))
                .foregroundStyle(Color(hex: "FF7A90"))
                .shadow(color: Color(hex: "FF7A90").opacity(0.6), radius: 10)
                .scaleEffect(rejected ? 1 : 1.8)
                .opacity(rejected ? 0.95 : 0)
                .animation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.55), value: rejected)
        }
        .saturation(rejected ? 0.3 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("A generic app: \(item.result), \(item.detail).")
    }

    private var bubble: some View {
        ZStack(alignment: .top) {
            if !line.isEmpty {
                CendiBubble(text: line, tint: isNerd ? EntryOnboardingStyle.mint : EntryOnboardingStyle.purpleSoft, fontSize: 18, tailEdge: .top, alignment: .center)
                    .accessibilityLabel("Cendi says: \(line)")
            }
        }
        .frame(maxWidth: .infinity, minHeight: 84, alignment: .top)
    }

    private var triedGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
            ForEach(Array(Self.tries.enumerated()), id: \.offset) { index, item in
                let done = index < triedCount
                HStack(spacing: 7) {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .black))
                        .foregroundStyle(Color(hex: "FF7A90"))
                        .frame(width: 18, height: 18)
                        .background(Circle().fill(Color(hex: "FF7A90").opacity(0.14)))
                    Text(item.tried)
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(Color.white.opacity(0.5))
                        .strikethrough(done, color: Color.white.opacity(0.35))
                        .lineLimit(2)
                        .minimumScaleFactor(0.85)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 9)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.05)))
                .opacity(done ? 1 : 0)
                .scaleEffect(done || reduceMotion ? 1 : 0.9)
                .animation(reduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.75), value: done)
                .accessibilityHidden(!done)
            }
        }
    }

    private var strengthList: some View {
        VStack(spacing: 6) {
            ForEach(Array(Self.strengths.enumerated()), id: \.element.id) { index, item in
                let shown = index < shownStrengths
                HStack(spacing: 10) {
                    Image(systemName: item.symbol)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(item.tint)
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(item.tint.opacity(0.16)))
                        .shadow(color: item.tint.opacity(shown ? 0.5 : 0), radius: 8)
                    Text(item.title)
                        .font(.system(size: 14, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Spacer(minLength: 0)
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(EntryOnboardingStyle.mint)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(LinearGradient(colors: [item.tint.opacity(0.12), Color.white.opacity(0.04)], startPoint: .leading, endPoint: .trailing))
                )
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(item.tint.opacity(0.25), lineWidth: 1))
                .opacity(shown ? 1 : 0)
                .offset(x: shown || reduceMotion ? 0 : 24)
                .animation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.78), value: shown)
                .accessibilityHidden(!shown)
            }
        }
    }

    /// The colour ring and sparks that blast off Cendi as he lands in nerd mode.
    private func morphBurst(size: CGFloat) -> some View {
        let hasFired = burst != 0
        let tint = EntryOnboardingStyle.mint
        return ZStack {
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
                .scaleEffect(0.5 + 1.3 * p)
                .opacity(!hasFired || p >= 1 ? 0 : 1 - p * p)
        } keyframes: { _ in
            LinearKeyframe(0, duration: 0.01)
            CubicKeyframe(1, duration: 0.5)
        }
        .allowsHitTesting(false)
    }

    // MARK: Performance

    @MainActor
    private func perform() async {
        guard !reduceMotion else {
            showFinalState()
            guard await hold(1.2) else { return }
            finish()
            return
        }

        guard await hold(0.5) else { return }
        guard await say("I tried the generic face apps, so you don’t have to.", hold: 0.4) else { return }

        for index in Self.tries.indices {
            cue = CendiCue(.lookToward(CGPoint(x: -0.85, y: 0.15)))
            withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) {
                rejected = false
                round = index
            }
            EntryOnboardingHaptics.stage()
            guard await hold(0.7) else { return }

            cue = CendiCue(.disappointed)
            rejected = true
            withAnimation(.linear(duration: 0.35)) { shake += 1 }
            EntryOnboardingHaptics.warning()
            withAnimation(.spring(response: 0.4, dampingFraction: 0.75)) { triedCount = index + 1 }
            guard await say(Self.tries[index].line, hold: 0.5) else { return }
        }

        guard await say("Okay. Time for nerd mode.", hold: 0.2) else { return }
        await becomeNerd()

        for item in Self.nerdLines {
            line = item.line
            isTalking = true
            let typing = Double(item.line.count) / CendiTypewriterText.defaultSpeed
            let newCount = item.reveals - shownStrengths
            // The new rows land while the line types.
            for _ in 0..<max(newCount, 0) {
                guard await hold(typing / Double(max(newCount, 1))) else { return }
                withAnimation { shownStrengths += 1 }
                EntryOnboardingHaptics.selection()
            }
            isTalking = false
            guard await hold(0.6) else { return }
        }

        cue = CendiCue(.celebrate, then: .happiness)
        EntryOnboardingHaptics.success()
        finish()
    }

    /// Same pop as the welcome's role swap: crouch into a bright squash, swap at the flash,
    /// spring up already in the researcher's signature pose.
    @MainActor
    private func becomeNerd() async {
        AIscendHaptics.softImpact()
        withAnimation(.easeIn(duration: 0.16)) { flash = 1 }
        guard await hold(0.16) else { return }
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            round = nil
            cue = CendiCue(.strike(.peptide), then: .happiness)
        }
        burst += 1
        AIscendHaptics.mediumImpact()
        AIscendSound.unlock.play()
        withAnimation(.spring(response: 0.42, dampingFraction: 0.5)) {
            flash = 0
            isNerd = true
        }
        _ = await hold(0.5)
    }

    private func finishNow() {
        guard !isDone else { return }
        story?.cancel()
        story = nil
        withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) { showFinalState() }
        cue = CendiCue(.strike(.peptide), then: .happiness)
        finish()
    }

    private func showFinalState() {
        round = nil
        triedCount = Self.tries.count
        isNerd = true
        flash = 0
        isTalking = false
        shownStrengths = Self.strengths.count
        line = Self.nerdLines.last?.line ?? ""
    }

    private func finish() {
        guard !isDone else { return }
        isDone = true
        isTalking = false
        onReady()
    }

    /// Shows a line in the bubble (it types itself, with Cendi's talk blips) and holds it.
    @MainActor
    private func say(_ text: String, hold seconds: Double) async -> Bool {
        guard !Task.isCancelled else { return false }
        line = text
        isTalking = true
        let ok = await hold(Double(text.count) / CendiTypewriterText.defaultSpeed)
        isTalking = false
        guard ok else { return false }
        return await hold(seconds)
    }

    @MainActor
    private func hold(_ seconds: Double) async -> Bool {
        try? await Task.sleep(for: .seconds(seconds))
        return !Task.isCancelled
    }
}

/// Side-to-side "nope" wobble; each +1 plays one shake.
private struct EntryShakeEffect: GeometryEffect {
    var shakes: CGFloat
    var animatableData: CGFloat {
        get { shakes }
        set { shakes = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 8 * sin(shakes * .pi * 4), y: 0))
    }
}

#Preview {
    EntryAIAdvantageOnboardingPage(onReady: {})
        .background(AIscendTheme.Colors.appBackground)
}

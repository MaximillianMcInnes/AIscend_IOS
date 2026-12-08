//
//  EntryResultsReveal.swift
//  AIscend
//
//  A short "working it out" beat before a results page shows its numbers. Cendi sits
//  inside the progress ring and does the measuring (reads your face, checks each step
//  off the list, nods when it's done), then the result fades in once the loader has gone.
//  Tap to skip; Reduce Motion skips it. Purely presentational.
//
//  Smoothness: the ring and the percentage are driven by one SwiftUI animation, not a
//  per-frame TimelineView that rebuilt the whole loader, and the step spinner's repeating
//  animation is scoped to the spinner so it can't leak into the page layout.
//

import SwiftUI

struct EntryResultsReveal<Content: View>: View {
    let title: String
    let steps: [String]
    var duration: Double = 3.6
    var onRevealed: () -> Void = {}
    @ViewBuilder let content: Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var progress: Double = 0
    @State private var stepIndex = 0
    @State private var isFinished = false
    @State private var isRevealed = false
    @State private var cendiCue = CendiCue(.journey(.studyFace), then: .thoughtfulness, id: "results-start")

    private static var ringSize: CGFloat { 158 }

    var body: some View {
        ZStack(alignment: .top) {
            if isRevealed || reduceMotion {
                content
                    // Waits for the loader to be fully gone, so the two never overlap.
                    .transition(.asymmetric(
                        insertion: .opacity.combined(with: .offset(y: 14))
                            .animation(.spring(response: 0.5, dampingFraction: 0.86).delay(0.24)),
                        removal: .opacity
                    ))
            } else {
                loader
                    .contentShape(Rectangle())
                    .onTapGesture { reveal() }
                    .transition(.opacity.animation(.easeIn(duration: 0.18)))
            }
        }
        .task { await run() }
    }

    private func run() async {
        guard !reduceMotion else {
            onRevealed()
            return
        }
        guard !isRevealed else { return }
        let perStep = duration / Double(max(steps.count, 1))
        // The ring moves one step's share at a time, so each row ticks off as its slice lands
        // (an eased ring ran ahead: 90% with two rows still open). Holds at 99 for "done".
        func advanceRing(to step: Int) {
            let target = min(Double(step) / Double(max(steps.count, 1)), 0.99)
            withAnimation(.easeInOut(duration: perStep)) { progress = target }
        }
        advanceRing(to: 1)

        for index in steps.indices.dropFirst() {
            try? await Task.sleep(for: .seconds(perStep))
            guard !Task.isCancelled, !isRevealed else { return }
            advanceRing(to: index + 1)
            withAnimation(.spring(response: 0.42, dampingFraction: 0.82)) { stepIndex = index }
            EntryOnboardingHaptics.selection()
            // Glances down at the list it just ticked, then back to work.
            cendiCue = CendiCue(.lookToward(CGPoint(x: index.isMultiple(of: 2) ? -0.25 : 0.25, y: 0.85)), then: .thoughtfulness, id: "results-step-\(index)")
        }

        try? await Task.sleep(for: .seconds(perStep))
        guard !Task.isCancelled, !isRevealed else { return }
        // A short "done" beat with every step ticked, then the hand-off. A nod, never a
        // reaction to how good the number is.
        withAnimation(.spring(response: 0.38, dampingFraction: 0.72)) {
            isFinished = true
            progress = 1
            stepIndex = steps.count
        }
        cendiCue = CendiCue(.acknowledge, then: .attention, id: "results-done")
        EntryOnboardingHaptics.success()
        try? await Task.sleep(for: .seconds(0.85))
        guard !Task.isCancelled else { return }
        reveal()
    }

    private func reveal() {
        guard !isRevealed else { return }
        EntryOnboardingHaptics.stage()
        withAnimation(.easeInOut(duration: 0.3)) {
            isRevealed = true
        }
        // After the content's delayed fade-in, so Next never unlocks over the loader.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) { onRevealed() }
    }

    private var loader: some View {
        let accent = isFinished ? EntryOnboardingStyle.mint : EntryOnboardingStyle.purpleSoft

        return VStack(spacing: 18) {
            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [accent.opacity(0.26), .clear], center: .center, startRadius: 10, endRadius: Self.ringSize * 0.7))
                    .frame(width: Self.ringSize * 1.35, height: Self.ringSize * 1.35)

                orbit(accent: accent)

                Circle()
                    .stroke(Color.white.opacity(0.08), lineWidth: 8)
                    .frame(width: Self.ringSize, height: Self.ringSize)
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(
                        isFinished ? AnyShapeStyle(EntryOnboardingStyle.mint) : AnyShapeStyle(EntryOnboardingStyle.primaryGradient),
                        style: StrokeStyle(lineWidth: 8, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .frame(width: Self.ringSize, height: Self.ringSize)

                // A face-mask map sways inside the ring while Cendi, beside it, does the reading.
                FaceMaskHologram(
                    scanned: isFinished ? EntryOnboardingStyle.mint : EntryOnboardingStyle.cyan,
                    idle: EntryOnboardingStyle.purpleSoft
                )
                .frame(width: Self.ringSize * 0.6)

                CendiCharacter(size: Self.ringSize * 0.42, cue: cendiCue, expression: .thoughtfulness, showsHalo: false)
                    .offset(x: -Self.ringSize * 0.58, y: Self.ringSize * 0.26)
                    .accessibilityHidden(true)

                percentPill(accent: accent)
                    .offset(y: Self.ringSize / 2)
            }
            .frame(height: Self.ringSize + 44)
            .padding(.top, 6)

            VStack(alignment: .leading, spacing: 12) {
                Text(isFinished ? "Done" : title)
                    .font(.system(size: 20, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, alignment: .center)
                    // Swap instantly; a cross-fade overlaps two different-width titles.
                    .transaction { $0.animation = nil }

                if !steps.isEmpty {
                    VStack(alignment: .leading, spacing: 11) {
                        ForEach(steps.indices, id: \.self) { index in
                            EntryResultsRevealStepRow(title: steps[index], state: state(of: index))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 16)
                    .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(EntryOnboardingStyle.panel))
                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Color.white.opacity(0.07), lineWidth: 1))
                }
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityHint("Double-tap to show results now")
        .accessibilityAddTraits(.isButton)
    }

    /// Counter-rotating dashed and tick rings with sparks orbiting the progress ring.
    /// One TimelineView for the whole orbit, paused once done or with Reduce Motion.
    private func orbit(accent: Color) -> some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion || isFinished)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            ZStack {
                Circle()
                    .stroke(accent.opacity(0.35), style: StrokeStyle(lineWidth: 1.2, dash: [2, 7]))
                    .frame(width: Self.ringSize + 30, height: Self.ringSize + 30)
                    .rotationEffect(.degrees(t * 22))
                Circle()
                    .trim(from: 0, to: 0.12)
                    .stroke(EntryOnboardingStyle.mint.opacity(0.8), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .frame(width: Self.ringSize + 30, height: Self.ringSize + 30)
                    .rotationEffect(.degrees(-t * 140))
                    .shadow(color: EntryOnboardingStyle.mint.opacity(0.7), radius: 5)
                Circle()
                    .stroke(Color.white.opacity(0.12), style: StrokeStyle(lineWidth: 6, dash: [1, 9]))
                    .frame(width: Self.ringSize - 26, height: Self.ringSize - 26)
                    .rotationEffect(.degrees(-t * 12))
                ForEach(0..<6, id: \.self) { index in
                    let angle = t * (0.9 + Double(index) * 0.17) + Double(index) * .pi / 3
                    let radius = Self.ringSize / 2 + 16 + 10 * sin(t * 1.3 + Double(index))
                    Circle()
                        .fill(index.isMultiple(of: 2) ? EntryOnboardingStyle.mint : accent)
                        .frame(width: 4, height: 4)
                        .shadow(color: accent, radius: 4)
                        .offset(x: cos(angle) * radius, y: sin(angle) * radius)
                        .opacity(0.5 + 0.5 * sin(t * 2 + Double(index)))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func percentPill(accent: Color) -> some View {
        HStack(spacing: 5) {
            if isFinished {
                Image(systemName: "checkmark")
                    .font(.system(size: 12, weight: .black))
                    .transition(.scale(scale: 0.4).combined(with: .opacity))
            }
            Color.clear
                .frame(width: 44, height: 18)
                .modifier(EntryRevealPercentText(value: progress))
        }
        .foregroundStyle(isFinished ? Color(hex: "100822") : .white)
        .padding(.horizontal, 12)
        .frame(height: 30)
        .background(Capsule(style: .continuous).fill(isFinished ? AnyShapeStyle(EntryOnboardingStyle.mint) : AnyShapeStyle(EntryOnboardingStyle.panelStrong)))
        .overlay(Capsule(style: .continuous).stroke(accent.opacity(0.55), lineWidth: 1))
    }

    private func state(of index: Int) -> EntryResultsRevealStepRow.Phase {
        if index < stepIndex { return .done }
        return index == stepIndex ? .active : .waiting
    }
}

/// Counts the percentage with the ring's own animation, so only this label redraws.
private struct EntryRevealPercentText: ViewModifier, Animatable {
    var value: Double

    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    func body(content: Content) -> some View {
        content.overlay {
            Text("\(Int((value * 100).rounded(.down)))%")
                .font(.system(size: 15, weight: .black, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .fixedSize()
        }
    }
}

private struct EntryResultsRevealStepRow: View {
    enum Phase { case waiting, active, done }

    let title: String
    let state: Phase

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var spin = false

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle().stroke(Color.white.opacity(state == .waiting ? 0.16 : 0), lineWidth: 1.5)
                if state == .done {
                    Circle().fill(EntryOnboardingStyle.mint)
                    Image(systemName: "checkmark")
                        .font(.system(size: 10, weight: .black))
                        .foregroundStyle(Color(hex: "100822"))
                        .transition(.scale(scale: 0.3).combined(with: .opacity))
                } else if state == .active {
                    Circle().stroke(EntryOnboardingStyle.purpleSoft.opacity(0.3), lineWidth: 2)
                    Circle()
                        .trim(from: 0, to: 0.3)
                        .stroke(EntryOnboardingStyle.purpleSoft, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                        .rotationEffect(.degrees(spin ? 360 : 0))
                        // Scoped to the arc, so the repeat can't leak into the page's layout.
                        .animation(reduceMotion ? nil : .linear(duration: 0.85).repeatForever(autoreverses: false), value: spin)
                        .onAppear { spin = true }
                        .onDisappear { spin = false }
                }
            }
            .frame(width: 20, height: 20)

            // One weight for every state: changing weight reflows the text mid-animation.
            Text(title)
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(Color.white.opacity(state == .waiting ? 0.4 : 1))
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
    }
}

#Preview {
    EntryResultsReveal(title: "Calculating your casual score", steps: ["Reading your baseline", "Weighting your features", "Placing you on the scale"]) {
        Text("Results").foregroundStyle(.white)
    }
    .background(EntryOnboardingBackdrop())
}

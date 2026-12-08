import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// "Hold to start my plan": a fingerprint pad that fills while held, with haptics that build
/// up under the thumb and Cendi celebrating when it locks in. VoiceOver activates it directly.
struct EntryFingerprintHold: View {
    var duration: Double = 1.6
    let onComplete: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var progress: Double = 0
    @State private var pressing = false
    @State private var done = false
    @State private var idlePulse = false
    @State private var cue: CendiCue?
    @State private var rampTask: Task<Void, Never>?

    private var caption: String {
        if done { return "Plan started" }
        return pressing ? "Keep holding…" : "Hold to start my plan"
    }

    var body: some View {
        VStack(spacing: 6) {
            CendiCharacter(size: 78, cue: cue, expression: done ? .happiness : .attention)
                .frame(width: 78, height: 58)
                .accessibilityHidden(true)

            pad
                .onLongPressGesture(minimumDuration: duration, maximumDistance: 44) {
                    complete()
                } onPressingChanged: { isPressing in
                    isPressing ? beginHold() : endHold()
                }

            Text(caption)
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(done ? EntryOnboardingStyle.mint : Color.white.opacity(0.78))
                .contentTransition(.opacity)
                .animation(.easeOut(duration: 0.2), value: caption)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Start my plan")
        .accessibilityHint("Touch and hold the fingerprint to start your plan")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { complete() }
        .accessibilityIdentifier("growth-onboarding-next")
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeOut(duration: 1.6).repeatForever(autoreverses: false)) { idlePulse = true }
        }
        .onDisappear { rampTask?.cancel() }
    }

    private var pad: some View {
        ZStack {
            // Idle ripple that invites the thumb; it stops once the hold starts.
            Circle()
                .stroke(EntryOnboardingStyle.purpleSoft.opacity(0.5), lineWidth: 2)
                .scaleEffect(idlePulse ? 1.45 : 1)
                .opacity(idlePulse && !pressing && !done ? 0 : (pressing || done ? 0 : 0.7))

            Circle()
                .fill(EntryOnboardingStyle.purple.opacity(pressing ? 0.42 : 0.22))
                .blur(radius: 18)
                .scaleEffect(pressing ? 1.25 : 1)

            Circle()
                .fill(LinearGradient(colors: [EntryOnboardingStyle.panelStrong, Color(hex: "120A26")],
                                     startPoint: .top, endPoint: .bottom))
                .overlay(Circle().stroke(Color.white.opacity(0.10), lineWidth: 1))

            Circle()
                .stroke(Color.white.opacity(0.08), lineWidth: 5)
                .padding(4)

            Circle()
                .trim(from: 0, to: progress)
                .stroke(
                    AngularGradient(colors: [EntryOnboardingStyle.cyan, EntryOnboardingStyle.purpleSoft,
                                             EntryOnboardingStyle.mint, EntryOnboardingStyle.cyan],
                                    center: .center),
                    style: StrokeStyle(lineWidth: 5, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .padding(4)
                .shadow(color: EntryOnboardingStyle.cyan.opacity(0.6), radius: 8)

            // The print fills from the bottom up in mint as the hold runs.
            fingerprint(Color.white.opacity(0.34))
            fingerprint(EntryOnboardingStyle.mint)
                .mask(alignment: .bottom) {
                    Rectangle().frame(height: 60 * progress)
                }
                .shadow(color: EntryOnboardingStyle.mint.opacity(0.7), radius: pressing ? 10 : 0)

            if done {
                Image(systemName: "checkmark")
                    .font(.system(size: 22, weight: .black))
                    .foregroundStyle(.white)
                    .padding(8)
                    .background(Circle().fill(EntryOnboardingStyle.mint.opacity(0.9)))
                    .offset(x: 34, y: 34)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .frame(width: 112, height: 112)
        .scaleEffect(pressing ? 0.93 : (done ? 1.06 : 1))
        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: pressing)
        .animation(.spring(response: 0.35, dampingFraction: 0.5), value: done)
        .contentShape(Circle())
    }

    private func fingerprint(_ color: Color) -> some View {
        Image(systemName: "touchid")
            .font(.system(size: 54, weight: .regular))
            .foregroundStyle(color)
            .frame(width: 60, height: 60)
    }

    private func beginHold() {
        guard !done else { return }
        pressing = true
        cue = CendiCue(.nodYes)
        withAnimation(.linear(duration: duration * (1 - progress))) { progress = 1 }
        rampTask?.cancel()
        rampTask = Task { @MainActor in await hapticRamp() }
    }

    private func endHold() {
        rampTask?.cancel()
        pressing = false
        guard !done else { return }
        withAnimation(.easeOut(duration: 0.35)) { progress = 0 }
        cue = CendiCue(.reassure)
    }

    private func complete() {
        guard !done else { return }
        rampTask?.cancel()
        done = true
        pressing = false
        withAnimation(.easeOut(duration: 0.15)) { progress = 1 }
        cue = CendiCue(.celebrate, then: .happiness)
        Self.success()
        Task { @MainActor in
            // A beat to see Cendi celebrate and the print lock in before the page moves on.
            try? await Task.sleep(for: .milliseconds(850))
            onComplete()
        }
    }

    /// Taps that get closer together and harder as the ring fills, like a scanner warming up.
    private func hapticRamp() async {
        var elapsed = 0.0
        while elapsed < duration, !Task.isCancelled {
            let t = elapsed / duration
            Self.tick(t)
            let gap = 0.16 - 0.10 * t
            try? await Task.sleep(for: .seconds(gap))
            elapsed += gap
        }
    }

    private static func tick(_ t: Double) {
        #if os(iOS) && !targetEnvironment(simulator)
        let style: UIImpactFeedbackGenerator.FeedbackStyle = t < 0.4 ? .light : (t < 0.8 ? .medium : .heavy)
        UIImpactFeedbackGenerator(style: style).impactOccurred(intensity: 0.35 + 0.65 * t)
        #endif
    }

    private static func success() {
        #if os(iOS) && !targetEnvironment(simulator)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        #endif
        AIscendSound.advance.play()
    }
}

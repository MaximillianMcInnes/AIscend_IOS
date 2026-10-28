//
//  EntryTuningResultsOnboardingView.swift
//  AIscend
//
//  Cendi tunes the plan while the scan photo is checked. The ring runs through
//  the steps, holds just short of 100% until the photo is actually accepted, and
//  only then fills, checks off and plays the finish chord, so the sound always
//  lands on the finish instead of before it.
//

import SwiftUI

struct EntryTuningResultsOnboardingView: View {
    /// Set once the scan has been accepted. Until then the run holds before 100%.
    var isFinished = false
    /// Called after the ring hits 100% and the finish cue has played.
    var onFinished: () -> Void = {}

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var progress: Double = 0
    @State private var stepIndex = 0
    @State private var completed = false
    @State private var finishRequested = false
    @State private var spins = false
    @State private var appeared = false

    private static let steps: [(title: String, symbol: String, cendi: String)] = [
        ("Reading your scan", "faceid", "Ooh, good photo. Reading it now…"),
        ("Matching your goals", "scope", "Lining it up with everything you told me…"),
        ("Tuning your plan", "slider.horizontal.3", "Tuning your plan so it fits your day…"),
        ("Locking it in", "checkmark.seal.fill", "Almost there. Locking it in…")
    ]

    private var cendiLine: String {
        completed ? "Done! This plan is built for you." : Self.steps[min(stepIndex, Self.steps.count - 1)].cendi
    }

    var body: some View {
        ZStack {
            EntryOnboardingBackdrop()

            VStack(spacing: 22) {
                tuningRing

                EntryTuningSpeech(text: cendiLine)
                    .animation(.smooth(duration: 0.3), value: cendiLine)

                VStack(spacing: 6) {
                    Text(completed ? "Your plan is tuned" : "Tuning your plan")
                        .font(.system(size: 32, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .contentTransition(.opacity)

                    Text("\(Int((progress * 100).rounded()))%")
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(completed ? EntryOnboardingStyle.mint : EntryOnboardingStyle.purpleSoft)
                        .contentTransition(.numericText(value: progress))
                }
                .multilineTextAlignment(.center)

                stepList
            }
            .padding(.horizontal, 30)
            .frame(maxWidth: 480)
            .opacity(appeared ? 1 : 0)
            .scaleEffect(appeared || reduceMotion ? 1 : 0.97)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        .ignoresSafeArea()
        .onAppear {
            finishRequested = isFinished
            withAnimation(.smooth(duration: 0.35)) { appeared = true }
            guard !reduceMotion else { return }
            withAnimation(.linear(duration: 6).repeatForever(autoreverses: false)) {
                spins = true
            }
        }
        .onChange(of: isFinished) { _, finished in
            if finished { finishRequested = true }
        }
        .task { await run() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(completed ? "Your plan is tuned." : "Tuning your plan. \(Self.steps[min(stepIndex, Self.steps.count - 1)].title).")
        .accessibilityIdentifier("entry-tuning-results")
    }

    @MainActor
    private func run() async {
        let stepPause: Duration = reduceMotion ? .milliseconds(350) : .milliseconds(720)

        // The first three steps run on a clock and stop at 90%.
        for index in 0..<(Self.steps.count - 1) {
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.65)) {
                stepIndex = index
                progress = Double(index + 1) * 0.3
            }
            AIscendHaptics.selectionHapticOnly()
            try? await Task.sleep(for: stepPause)
            guard !Task.isCancelled else { return }
        }

        // Hold here until the photo is accepted; a failure removes this view instead.
        withAnimation(.smooth(duration: 0.3)) { stepIndex = Self.steps.count - 1 }
        while !finishRequested {
            try? await Task.sleep(for: .milliseconds(80))
            guard !Task.isCancelled else { return }
        }

        // Fill the last 10%, and only once the ring has visibly landed play the cue.
        let fill = reduceMotion ? 0.15 : 0.55
        withAnimation(reduceMotion ? nil : .easeOut(duration: fill)) {
            progress = 1
        }
        try? await Task.sleep(for: .seconds(fill))
        guard !Task.isCancelled else { return }

        withAnimation(.spring(response: 0.42, dampingFraction: 0.7)) {
            completed = true
        }
        AIscendSound.planReady.play()
        AIscendHaptics.successHapticOnly()

        // Let the chord ring out before handing off.
        try? await Task.sleep(for: .milliseconds(reduceMotion ? 600 : 1_150))
        guard !Task.isCancelled else { return }
        onFinished()
    }

    private var tuningRing: some View {
        ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [(completed ? EntryOnboardingStyle.mint : EntryOnboardingStyle.purple).opacity(0.32), .clear],
                        center: .center,
                        startRadius: 0,
                        endRadius: 120
                    )
                )
                .frame(width: 240, height: 240)

            Circle()
                .stroke(EntryOnboardingStyle.purpleSoft.opacity(0.35), style: StrokeStyle(lineWidth: 1.5, dash: [2, 8]))
                .frame(width: 196, height: 196)
                .rotationEffect(.degrees(spins ? 360 : 0))

            Circle()
                .stroke(Color.white.opacity(0.08), lineWidth: 8)
                .frame(width: 170, height: 170)

            Circle()
                .trim(from: 0, to: max(progress, 0.02))
                .stroke(
                    AngularGradient(
                        colors: [
                            EntryOnboardingStyle.purple,
                            EntryOnboardingStyle.purpleSoft,
                            completed ? EntryOnboardingStyle.mint : .white,
                            EntryOnboardingStyle.purple
                        ],
                        center: .center
                    ),
                    style: StrokeStyle(lineWidth: 8, lineCap: .round)
                )
                .frame(width: 170, height: 170)
                .rotationEffect(.degrees(-90))
                .shadow(color: (completed ? EntryOnboardingStyle.mint : EntryOnboardingStyle.purpleSoft).opacity(0.55), radius: 14)

            CendiView(
                mood: completed ? .celebrating : (stepIndex == 0 ? .scanning : .thinking),
                size: 112,
                showsHalo: false
            )
            .scaleEffect(completed && !reduceMotion ? 1.08 : 1)
            .animation(.spring(response: 0.4, dampingFraction: 0.55), value: completed)
        }
        .frame(height: 240)
        .accessibilityHidden(true)
    }

    private var stepList: some View {
        VStack(spacing: 8) {
            ForEach(Self.steps.indices, id: \.self) { index in
                stepRow(index)
            }
        }
    }

    private func stepRow(_ index: Int) -> some View {
        let step = Self.steps[index]
        let isDone = completed || index < stepIndex
        let isActive = !completed && index == stepIndex
        let circleFill: Color = isDone ? EntryOnboardingStyle.mint : Color.white.opacity(isActive ? 0.14 : 0.06)
        let iconColor: Color = isDone ? .black : Color.white.opacity(isActive ? 0.9 : 0.4)
        let titleColor = Color.white.opacity(isDone || isActive ? 0.9 : 0.4)
        let rowFill = Color.white.opacity(isActive ? 0.08 : 0.04)
        let rowStroke: Color = isActive ? EntryOnboardingStyle.purpleSoft.opacity(0.45) : Color.white.opacity(0.06)

        return HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(circleFill)
                    .frame(width: 26, height: 26)
                Image(systemName: isDone ? "checkmark" : step.symbol)
                    .font(.system(size: 11, weight: .black))
                    .foregroundStyle(iconColor)
            }

            Text(step.title)
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(titleColor)

            Spacer(minLength: 0)

            if isActive {
                SwiftUI.ProgressView()
                    .controlSize(.small)
                    .tint(EntryOnboardingStyle.purpleSoft)
                    .transition(.opacity)
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 44)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(rowFill))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(rowStroke, lineWidth: 1))
        .animation(.smooth(duration: 0.3), value: isDone)
        .animation(.smooth(duration: 0.3), value: isActive)
    }
}

/// Cendi's line under the ring, with a small tail pointing up at Cendi.
private struct EntryTuningSpeech: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 15, weight: .bold, design: .rounded))
            .foregroundStyle(.white)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color.white.opacity(0.09))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(EntryOnboardingStyle.purpleSoft.opacity(0.35), lineWidth: 1)
            )
            .overlay(alignment: .top) {
                Triangle()
                    .fill(Color.white.opacity(0.09))
                    .frame(width: 14, height: 7)
                    .offset(y: -7)
            }
            .id(text)
            .transition(.opacity.combined(with: .scale(scale: 0.96)))
    }

    private struct Triangle: Shape {
        func path(in rect: CGRect) -> Path {
            var path = Path()
            path.move(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.closeSubpath()
            return path
        }
    }
}

#Preview {
    EntryTuningResultsOnboardingView(isFinished: true)
}

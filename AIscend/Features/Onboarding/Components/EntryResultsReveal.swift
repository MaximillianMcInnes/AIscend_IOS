//
//  EntryResultsReveal.swift
//  AIscend
//
//  A short "working it out" beat before a results page shows its numbers:
//  counter-rotating rings, a filling core and the real steps being run.
//  Tap to skip; Reduce Motion skips it entirely. Purely presentational.
//

import SwiftUI

struct EntryResultsReveal<Content: View>: View {
    let title: String
    let steps: [String]
    var duration: Double = 2.6
    @ViewBuilder let content: Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isRevealed = false
    @State private var start = Date()

    var body: some View {
        ZStack(alignment: .top) {
            if isRevealed || reduceMotion {
                content
                    .transition(.asymmetric(
                        insertion: .opacity.combined(with: .scale(scale: 0.94, anchor: .top)),
                        removal: .opacity
                    ))
            } else {
                loader
                    .contentShape(Rectangle())
                    .onTapGesture { reveal() }
                    .transition(.opacity.combined(with: .scale(scale: 1.06)))
            }
        }
        .task {
            guard !reduceMotion, !isRevealed else { return }
            start = Date()
            try? await Task.sleep(for: .seconds(duration))
            reveal()
        }
    }

    private func reveal() {
        guard !isRevealed else { return }
        EntryOnboardingHaptics.stage()
        withAnimation(.spring(response: 0.55, dampingFraction: 0.82)) {
            isRevealed = true
        }
    }

    private var loader: some View {
        TimelineView(.animation) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            let raw = min(max(timeline.date.timeIntervalSince(start) / duration, 0), 1)
            // Ease out so the last few percent land slowly, like a real finish.
            let progress = 1 - pow(1 - raw, 2.2)
            let stepIndex = min(Int(raw * Double(steps.count)), max(steps.count - 1, 0))

            VStack(spacing: 26) {
                ZStack {
                    Circle()
                        .fill(RadialGradient(
                            colors: [EntryOnboardingStyle.purple.opacity(0.42 + 0.12 * sin(t * 2.4)), .clear],
                            center: .center,
                            startRadius: 6,
                            endRadius: 150
                        ))
                        .frame(width: 300, height: 300)

                    Circle()
                        .stroke(EntryOnboardingStyle.purpleSoft.opacity(0.35), style: StrokeStyle(lineWidth: 1.5, dash: [2, 7]))
                        .frame(width: 236, height: 236)
                        .rotationEffect(.degrees(t * 18))

                    Circle()
                        .trim(from: 0, to: 0.24)
                        .stroke(
                            AngularGradient(colors: [.clear, EntryOnboardingStyle.purpleSoft, .white], center: .center),
                            style: StrokeStyle(lineWidth: 3, lineCap: .round)
                        )
                        .frame(width: 206, height: 206)
                        .rotationEffect(.degrees(-t * 150))

                    Circle()
                        .trim(from: 0, to: 0.14)
                        .stroke(EntryOnboardingStyle.mint, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .shadow(color: EntryOnboardingStyle.mint.opacity(0.8), radius: 6)
                        .frame(width: 180, height: 180)
                        .rotationEffect(.degrees(t * 210))

                    ForEach(0..<3, id: \.self) { index in
                        Circle()
                            .fill(index == 1 ? EntryOnboardingStyle.mint : EntryOnboardingStyle.purpleSoft)
                            .frame(width: 7, height: 7)
                            .shadow(color: EntryOnboardingStyle.purpleSoft, radius: 6)
                            .offset(y: -118)
                            .rotationEffect(.degrees(t * (40 + Double(index) * 22) + Double(index) * 120))
                    }

                    Circle()
                        .stroke(Color.white.opacity(0.08), lineWidth: 10)
                        .frame(width: 140, height: 140)
                    Circle()
                        .trim(from: 0, to: progress)
                        .stroke(EntryOnboardingStyle.primaryGradient, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .shadow(color: EntryOnboardingStyle.purpleSoft.opacity(0.7), radius: 10)
                        .frame(width: 140, height: 140)

                    Text("\(Int(progress * 100))%")
                        .font(.system(size: 34, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .monospacedDigit()
                        .lineLimit(1)
                        .fixedSize()
                }
                .frame(height: 260)

                VStack(spacing: 8) {
                    Text(title)
                        .font(.system(size: 22, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                    if !steps.isEmpty {
                        Text(steps[stepIndex])
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .foregroundStyle(EntryOnboardingStyle.purpleSoft)
                            .id(stepIndex)
                            .transition(.push(from: .bottom).combined(with: .opacity))
                            .animation(.smooth(duration: 0.3), value: stepIndex)
                    }
                    Text("Tap to skip")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(Color.white.opacity(0.32))
                        .padding(.top, 6)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 12)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityHint("Double-tap to show results now")
        .accessibilityAddTraits(.isButton)
    }
}

#Preview {
    EntryResultsReveal(title: "Calculating your casual score", steps: ["Reading your baseline", "Weighting your features", "Placing you on the scale"]) {
        Text("Results").foregroundStyle(.white)
    }
    .background(EntryOnboardingBackdrop())
}

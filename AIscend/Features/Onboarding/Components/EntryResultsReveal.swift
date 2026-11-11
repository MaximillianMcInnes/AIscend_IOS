//
//  EntryResultsReveal.swift
//  AIscend
//
//  A short "working it out" beat before a results page shows its numbers: a progress
//  ring and a checklist of the steps behind the result, a ticked "done" beat, then the
//  result fades in only after the loader has gone. Tap to skip; Reduce Motion skips it.
//  Purely presentational.
//

import SwiftUI

struct EntryResultsReveal<Content: View>: View {
    let title: String
    let steps: [String]
    var duration: Double = 3.6
    @ViewBuilder let content: Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isFinished = false
    @State private var isRevealed = false
    @State private var start = Date()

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
        .task {
            guard !reduceMotion, !isRevealed else { return }
            start = Date()
            try? await Task.sleep(for: .seconds(duration))
            guard !Task.isCancelled, !isRevealed else { return }
            // A short "done" beat with every step ticked, then the hand-off.
            withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { isFinished = true }
            EntryOnboardingHaptics.selection()
            try? await Task.sleep(for: .seconds(0.6))
            guard !Task.isCancelled else { return }
            reveal()
        }
    }

    private func reveal() {
        guard !isRevealed else { return }
        EntryOnboardingHaptics.stage()
        withAnimation(.easeInOut(duration: 0.3)) {
            isRevealed = true
        }
    }

    private var loader: some View {
        TimelineView(.animation(paused: isFinished)) { timeline in
            let raw = isFinished ? 1 : min(max(timeline.date.timeIntervalSince(start) / duration, 0), 1)
            // Eases out and holds at 99 until the "done" beat ticks it over.
            let progress = isFinished ? 1 : min(1 - pow(1 - raw, 1.8), 0.99)
            let stepIndex = isFinished ? steps.count : min(Int(raw * Double(steps.count)), max(steps.count - 1, 0))
            let accent = isFinished ? EntryOnboardingStyle.mint : EntryOnboardingStyle.purpleSoft

            VStack(spacing: 26) {
                ZStack {
                    Circle()
                        .fill(RadialGradient(colors: [accent.opacity(0.32), .clear], center: .center, startRadius: 6, endRadius: 110))
                        .frame(width: 220, height: 220)

                    Circle()
                        .stroke(Color.white.opacity(0.08), lineWidth: 9)
                        .frame(width: 132, height: 132)
                    Circle()
                        .trim(from: 0, to: progress)
                        .stroke(
                            isFinished ? AnyShapeStyle(EntryOnboardingStyle.mint) : AnyShapeStyle(EntryOnboardingStyle.primaryGradient),
                            style: StrokeStyle(lineWidth: 9, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .shadow(color: accent.opacity(0.7), radius: 10)
                        .frame(width: 132, height: 132)

                    if isFinished {
                        Image(systemName: "checkmark")
                            .font(.system(size: 38, weight: .black))
                            .foregroundStyle(EntryOnboardingStyle.mint)
                            .transition(.scale(scale: 0.4).combined(with: .opacity))
                    } else {
                        Text("\(Int(progress * 100))%")
                            .font(.system(size: 30, weight: .black, design: .rounded))
                            .foregroundStyle(.white)
                            .monospacedDigit()
                            .lineLimit(1)
                            .fixedSize()
                    }
                }
                .frame(height: 200)

                VStack(alignment: .leading, spacing: 16) {
                    Text(isFinished ? "Done" : title)
                        .font(.system(size: 21, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, alignment: .center)
                        // Swap instantly; a cross-fade overlaps two different-width titles.
                        .transaction { $0.animation = nil }

                    if !steps.isEmpty {
                        FaceScanStageList(titles: steps, activeIndex: stepIndex)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(18)
                            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(EntryOnboardingStyle.panel))
                            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Color.white.opacity(0.07), lineWidth: 1))
                    }

                    Text("Tap to skip")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(Color.white.opacity(0.32))
                        .frame(maxWidth: .infinity, alignment: .center)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 4)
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

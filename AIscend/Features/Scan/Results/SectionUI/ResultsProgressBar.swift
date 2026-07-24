//
//  ResultsProgressBar.swift
//  AIscend
//

import SwiftUI

struct ResultsProgressBar: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let step: Int
    let total: Int
    var showLabel: Bool = true
    @State private var displayedProgress = 0.0

    private var progress: Double {
        guard total > 0 else {
            return 0
        }

        return min(max(Double(step) / Double(total), 0), 1)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
            if showLabel {
                HStack {
                    Text("Progress")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)

                    Spacer()

                    Text("\(min(max(step, 0), max(total, 1))) / \(max(total, 1))")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                        .monospacedDigit()
                }
            }

            ZStack(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(Color.white.opacity(0.08))

                Capsule(style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                AIscendTheme.Colors.accentGlow,
                                AIscendTheme.Colors.accentPrimary,
                                Color(hex: "E858FF")
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .scaleEffect(x: max(displayedProgress, 0.001), y: 1, anchor: .leading)
                    .shadow(color: AIscendTheme.Colors.accentGlow.opacity(0.35), radius: 12, x: 0, y: 0)
            }
            .frame(height: 8)
        }
        .onAppear(perform: updateProgress)
        .onChange(of: progress) { _, _ in updateProgress() }
    }

    private func updateProgress() {
        withAnimation(ResultsMotion.animation(ResultsMotion.standardSpring, reduceMotion: reduceMotion)) {
            displayedProgress = progress
        }
    }
}

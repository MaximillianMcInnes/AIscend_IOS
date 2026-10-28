//
//  FocusRingView.swift
//  AIscend
//

import SwiftUI

/// Shared circular progress ring used by session timers (Focus Shield, Jaw Training, Facial Training).
struct FocusRingView: View {
    let progress: Double
    let centerLabel: String
    let caption: String
    let accent: RoutineAccent
    var lineWidth: CGFloat = 14
    var diameter: CGFloat = 128
    var tickInterval: Double = 1

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Circle()
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: lineWidth)

            Circle()
                .trim(from: 0, to: max(CGFloat(progress), 0.04))
                .stroke(
                    accent.gradient,
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .shadow(color: accent.glow, radius: 18, x: 0, y: 0)
                .animation(reduceMotion ? nil : .linear(duration: tickInterval), value: progress)

            VStack(spacing: AIscendTheme.Spacing.xxSmall) {
                Text(centerLabel)
                    .aiscendTextStyle(.metricCompact, color: AIscendTheme.Colors.textPrimary)
                    .monospacedDigit()

                Text(caption)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
            }
        }
        .frame(width: diameter, height: diameter)
    }
}

#Preview("Focus Ring") {
    VStack(spacing: 24) {
        FocusRingView(progress: 0.65, centerLabel: "04:51", caption: "left", accent: .sky)
        FocusRingView(progress: 1.0, centerLabel: "00:00", caption: "done", accent: .mint)
    }
    .padding()
    .background(Color.black)
}

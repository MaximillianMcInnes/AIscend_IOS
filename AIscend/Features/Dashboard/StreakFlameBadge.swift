//
//  StreakFlameBadge.swift
//  AIscend
//
//  The streak count in the home header: a layered flame that flickers, sways and
//  throws off embers, with a glow that grows with the streak. It holds still while
//  the home list scrolls and under Reduce Motion.
//

import SwiftUI

struct StreakFlameBadge: View {
    let streakDays: Int
    /// A streak that still needs today's check-in burns dimmer.
    let isLitToday: Bool
    var action: () -> Void = {}

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.aiscendIsScrolling) private var isScrolling

    var body: some View {
        Button {
            AIscendHaptics.selection()
            action()
        } label: {
            HStack(spacing: 4) {
                TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion || isScrolling)) { context in
                    AnimatedStreakFlame(
                        time: reduceMotion ? 0 : context.date.timeIntervalSinceReferenceDate,
                        intensity: intensity
                    )
                }
                .frame(width: 34, height: 40)

                Text("\(streakDays)")
                    .font(.system(size: 20, weight: .black, design: .rounded))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [Color(hex: "FFE08A"), Color(hex: "FF9A3D")],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .shadow(color: Color(hex: "FF7A1A").opacity(0.6 * intensity), radius: 6)
            }
            .padding(.leading, 6)
            .padding(.trailing, 12)
            .frame(height: 46)
            .background(
                Capsule(style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: "3A1A08").opacity(0.9), Color(hex: "1A0C05").opacity(0.9)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
            )
            .overlay(
                Capsule(style: .continuous)
                    .stroke(
                        LinearGradient(
                            colors: [Color(hex: "FFB347").opacity(0.75 * intensity + 0.15), Color(hex: "FF5A1F").opacity(0.25)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 1
                    )
            )
            .shadow(color: Color(hex: "FF6A1A").opacity(0.45 * intensity), radius: 14)
        }
        .buttonStyle(PressableScaleButtonStyle())
        .accessibilityLabel("\(streakDays) day streak")
        .accessibilityHint(isLitToday ? "Opens your streak" : "Check in today to keep your streak")
        .accessibilityIdentifier("home-streak-flame")
    }

    /// 0.35 for a cold streak, up to 1 once today's check-in is done on a long streak.
    private var intensity: Double {
        guard streakDays > 0 else { return 0.35 }
        let base = isLitToday ? 0.75 : 0.5
        return min(1, base + Double(min(streakDays, 30)) / 120)
    }
}

/// Pure function of time so it can be driven by a paused-able TimelineView.
private struct AnimatedStreakFlame: View {
    let time: TimeInterval
    let intensity: Double

    var body: some View {
        let flicker = 0.5 + 0.5 * sin(time * 9.0) * cos(time * 5.3)
        let sway = sin(time * 2.6) * 4 + sin(time * 7.1) * 1.5
        let stretch = 1 + 0.07 * sin(time * 11.0 + 1.2) + 0.04 * sin(time * 17.0)

        ZStack {
            // Halo
            Circle()
                .fill(
                    RadialGradient(
                        colors: [Color(hex: "FF8A1F").opacity(0.55 * intensity), .clear],
                        center: .center,
                        startRadius: 0,
                        endRadius: 22
                    )
                )
                .frame(width: 44, height: 44)
                .scaleEffect(0.9 + 0.12 * flicker)
                .offset(y: 4)

            // Embers
            ForEach(0..<3, id: \.self) { index in
                let phase = (time * 0.9 + Double(index) / 3).truncatingRemainder(dividingBy: 1)
                Circle()
                    .fill(Color(hex: index == 1 ? "FFE08A" : "FFB347"))
                    .frame(width: index == 1 ? 2.5 : 2, height: index == 1 ? 2.5 : 2)
                    .offset(
                        x: sin(time * 3 + Double(index) * 2.1) * 6 + Double(index - 1) * 5,
                        y: 6 - phase * 28
                    )
                    .opacity((1 - phase) * intensity)
                    .blur(radius: 0.3)
            }

            // Outer flame, blurred for the glow
            Image(systemName: "flame.fill")
                .font(.system(size: 30, weight: .bold))
                .foregroundStyle(Color(hex: "FF4D1A"))
                .blur(radius: 5)
                .opacity(0.55 + 0.3 * flicker * intensity)
                .scaleEffect(x: 1.05, y: stretch * 1.08, anchor: .bottom)

            // Body
            Image(systemName: "flame.fill")
                .font(.system(size: 28, weight: .bold))
                .foregroundStyle(
                    LinearGradient(
                        colors: [Color(hex: "FFD25A"), Color(hex: "FF8A1F"), Color(hex: "E8361A")],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .scaleEffect(x: 1, y: stretch, anchor: .bottom)
                .rotationEffect(.degrees(sway * 0.6), anchor: .bottom)

            // Hot core
            Image(systemName: "flame.fill")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(
                    LinearGradient(
                        colors: [Color.white, Color(hex: "FFE9A8")],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .scaleEffect(x: 1, y: 1 + 0.12 * flicker, anchor: .bottom)
                .rotationEffect(.degrees(-sway * 0.8), anchor: .bottom)
                .offset(y: 6)
                .opacity(0.65 + 0.35 * intensity)
        }
        .saturation(0.55 + 0.45 * intensity)
    }
}

#Preview {
    HStack(spacing: 16) {
        StreakFlameBadge(streakDays: 0, isLitToday: false)
        StreakFlameBadge(streakDays: 4, isLitToday: false)
        StreakFlameBadge(streakDays: 27, isLitToday: true)
    }
    .padding()
    .background(Color.black)
}

//
//  RatioBattleMotion.swift
//  AIscend
//

import SwiftUI

private struct RatioBattleReduceMotionOverrideKey: EnvironmentKey {
    static let defaultValue: Bool? = nil
}

extension EnvironmentValues {
    var ratioBattleReduceMotionOverride: Bool? {
        get { self[RatioBattleReduceMotionOverrideKey.self] }
        set { self[RatioBattleReduceMotionOverrideKey.self] = newValue }
    }
}

@propertyWrapper
struct RatioBattleReduceMotionValue: DynamicProperty {
    @Environment(\.accessibilityReduceMotion) private var systemValue
    @Environment(\.ratioBattleReduceMotionOverride) private var overrideValue

    var wrappedValue: Bool { overrideValue ?? systemValue }
}

enum RatioBattleMotion {
    static let standardSpring = Animation.spring(response: 0.46, dampingFraction: 0.86)
    static let gentleSpring = Animation.spring(response: 0.56, dampingFraction: 0.92)
    static let pageTransition = Animation.spring(response: 0.42, dampingFraction: 0.9)
    static let cardEntranceDuration: Double = 0.34
    static let staggerInterval: Double = 0.07
    static let countUpDuration: Double = 0.62
    static let progressDrawDuration: Double = 0.42
    static let comparisonDrawDuration: Double = 0.52
    static let winnerRevealDelay: Double = 0.28
    static let categoryRevealDelay: Double = 0.16
    static let overallRevealDelay: Double = 0.22

    static func entrance(reduceMotion: Bool, delay: Double = 0) -> Animation? {
        guard !reduceMotion else { return .easeOut(duration: 0.18).delay(delay) }
        return .spring(response: 0.46, dampingFraction: 0.88).delay(delay)
    }

    static func staggerDelay(index: Int, cap: Double = 0.42) -> Double {
        min(Double(max(index, 0)) * staggerInterval, cap)
    }
}

struct RatioBattleEntranceModifier: ViewModifier {
    let revealed: Bool
    let reduceMotion: Bool
    var horizontalOffset: CGFloat = 0
    var verticalOffset: CGFloat = 8
    var scale: CGFloat = 1

    func body(content: Content) -> some View {
        content
            .opacity(revealed ? 1 : 0)
            .offset(
                x: reduceMotion || revealed ? 0 : horizontalOffset,
                y: reduceMotion || revealed ? 0 : verticalOffset
            )
            .scaleEffect(reduceMotion || revealed ? 1 : scale)
    }
}

extension View {
    func ratioBattleEntrance(
        revealed: Bool,
        reduceMotion: Bool,
        horizontalOffset: CGFloat = 0,
        verticalOffset: CGFloat = 8,
        scale: CGFloat = 1
    ) -> some View {
        modifier(RatioBattleEntranceModifier(
            revealed: revealed,
            reduceMotion: reduceMotion,
            horizontalOffset: horizontalOffset,
            verticalOffset: verticalOffset,
            scale: scale
        ))
    }
}

struct RatioBattleAnimatedNumber: View, Animatable {
    var value: Double
    let formatter: (Double) -> String
    var font: Font = .title2.monospacedDigit().weight(.black)
    var color: Color = AIscendTheme.Colors.textPrimary

    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View {
        Text(formatter(value))
            .font(font)
            .foregroundStyle(color)
            .monospacedDigit()
            .contentTransition(.numericText(value: value))
    }
}

struct RatioBattleVictoryShimmer: View {
    let tint: Color
    let revealed: Bool
    let reduceMotion: Bool

    var body: some View {
        ZStack {
            Circle()
                .fill(tint.opacity(revealed ? 0.13 : 0))
                .frame(width: 220, height: 220)
                .blur(radius: reduceMotion ? 0 : 34)

            if !reduceMotion, revealed {
                ForEach(0..<6, id: \.self) { index in
                    Circle()
                        .fill(tint.opacity(0.42))
                        .frame(width: index.isMultiple(of: 2) ? 4 : 3)
                        .offset(
                            x: CGFloat(cos(Double(index) * .pi / 3) * 82),
                            y: CGFloat(sin(Double(index) * .pi / 3) * 58)
                        )
                }
                .transition(.opacity)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

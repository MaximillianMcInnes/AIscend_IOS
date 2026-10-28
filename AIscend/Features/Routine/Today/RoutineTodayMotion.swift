//
//  RoutineTodayMotion.swift
//  AIscend
//

import SwiftUI

/// Motion constants for the Today routine checklist, mirroring the pattern in
/// `Features/Scan/Results/Motion/ResultsMotion.swift` so entrance motion reads
/// consistently across the app without a cross-feature import.
enum RoutineTodayMotion {
    static let cardEntranceDuration: Double = 0.32
    static let staggerInterval: Double = 0.045
    static let maximumStaggerDuration: Double = 0.27
    static let reducedMotionDuration: Double = 0.14

    static var cardEntrance: Animation {
        .easeOut(duration: cardEntranceDuration)
    }

    static var reducedMotionFallback: Animation {
        .easeOut(duration: reducedMotionDuration)
    }

    static func animation(reduceMotion: Bool) -> Animation {
        reduceMotion ? reducedMotionFallback : cardEntrance
    }

    static func staggerDelay(for index: Int) -> Double {
        min(Double(max(index, 0)) * staggerInterval, maximumStaggerDuration)
    }
}

private struct RoutineTodayRowEntranceModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled

    let index: Int
    let verticalOffset: CGFloat
    @State private var appeared = false

    func body(content: Content) -> some View {
        content
            .opacity(voiceOverEnabled || appeared ? 1 : 0)
            .offset(y: reduceMotion || voiceOverEnabled || appeared ? 0 : verticalOffset)
            .onAppear {
                guard !appeared else { return }
                guard !voiceOverEnabled else {
                    appeared = true
                    return
                }

                let animation = RoutineTodayMotion.animation(reduceMotion: reduceMotion)
                withAnimation(animation.delay(reduceMotion ? 0 : RoutineTodayMotion.staggerDelay(for: index))) {
                    appeared = true
                }
            }
    }
}

extension View {
    func routineTodayRowEntrance(index: Int, verticalOffset: CGFloat = 10) -> some View {
        modifier(RoutineTodayRowEntranceModifier(index: index, verticalOffset: verticalOffset))
    }
}

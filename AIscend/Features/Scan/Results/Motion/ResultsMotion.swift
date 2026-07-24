//
//  ResultsMotion.swift
//  AIscend
//

import Foundation
import SwiftUI

/// One source of truth for motion used throughout the scan-results experience.
/// Keep these values restrained: results pages are content-heavy and must remain
/// responsive while the user swipes or scrolls.
enum ResultsMotion {
    static let standardSpring: Animation = .spring(response: 0.42, dampingFraction: 0.86)
    static let gentleSpring: Animation = .spring(response: 0.62, dampingFraction: 0.90)
    static let cardEntranceDuration: Double = 0.36
    static let staggerInterval: Double = 0.045
    static let maximumStaggerDuration: Double = 0.27
    static let countUpDuration: Double = 0.88
    static let progressDrawDuration: Double = 0.82
    static let reducedMotionDuration: Double = 0.14
    static let initialRatioEntranceLimit = 8
    static let animatedCollectionLimit = 64

    struct PageTransitionConfiguration {
        let horizontalOffset: CGFloat
        let inactiveOpacity: Double
        let animation: Animation

        static let results = PageTransitionConfiguration(
            horizontalOffset: 12,
            inactiveOpacity: 0.985,
            animation: .spring(response: 0.40, dampingFraction: 0.92)
        )
    }

    static let pageTransition = PageTransitionConfiguration.results

    static var cardEntrance: Animation {
        .easeOut(duration: cardEntranceDuration)
    }

    static var progressDraw: Animation {
        .easeOut(duration: progressDrawDuration)
    }

    static var countUp: Animation {
        .easeOut(duration: countUpDuration)
    }

    static var reducedMotionFallback: Animation {
        .easeOut(duration: reducedMotionDuration)
    }

    static func animation(_ animation: Animation, reduceMotion: Bool) -> Animation {
        reduceMotion ? reducedMotionFallback : animation
    }

    static func staggerDelay(for index: Int) -> Double {
        min(Double(max(index, 0)) * staggerInterval, maximumStaggerDuration)
    }

    static func shouldAnimateCollection(count: Int) -> Bool {
        count <= animatedCollectionLimit
    }
}

private struct ResultsCardEntranceModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled

    let index: Int
    let isEnabled: Bool
    let verticalOffset: CGFloat
    @State private var appeared = false

    func body(content: Content) -> some View {
        content
            .opacity(voiceOverEnabled || appeared || !isEnabled ? 1 : 0)
            .offset(y: reduceMotion || voiceOverEnabled || appeared || !isEnabled ? 0 : verticalOffset)
            .onAppear {
                guard !appeared else { return }
                guard isEnabled, !voiceOverEnabled else {
                    appeared = true
                    return
                }

                let animation = ResultsMotion.animation(ResultsMotion.cardEntrance, reduceMotion: reduceMotion)
                withAnimation(animation.delay(reduceMotion ? 0 : ResultsMotion.staggerDelay(for: index))) {
                    appeared = true
                }
            }
    }
}

private struct ResultsPageMotionModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled

    let pageIndex: Int
    let currentPage: Int

    func body(content: Content) -> some View {
        let configuration = ResultsMotion.pageTransition
        let direction: CGFloat = pageIndex < currentPage ? -1 : 1
        let isCurrent = pageIndex == currentPage
        let movementAllowed = !reduceMotion && !voiceOverEnabled

        content
            .offset(x: movementAllowed && !isCurrent ? direction * configuration.horizontalOffset : 0)
            .opacity(voiceOverEnabled || isCurrent ? 1 : configuration.inactiveOpacity)
            .animation(
                ResultsMotion.animation(configuration.animation, reduceMotion: reduceMotion),
                value: currentPage
            )
    }
}

private struct ResultsHeroPhotoEntranceModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false

    func body(content: Content) -> some View {
        content
            .scaleEffect(reduceMotion || appeared ? 1 : 0.97)
            .opacity(appeared ? 1 : 0)
            .onAppear {
                guard !appeared else { return }
                withAnimation(ResultsMotion.animation(ResultsMotion.gentleSpring, reduceMotion: reduceMotion)) {
                    appeared = true
                }
            }
    }
}

extension View {
    func resultsCardEntrance(
        index: Int,
        isEnabled: Bool = true,
        verticalOffset: CGFloat = 12
    ) -> some View {
        modifier(
            ResultsCardEntranceModifier(
                index: index,
                isEnabled: isEnabled,
                verticalOffset: verticalOffset
            )
        )
    }

    func resultsPageMotion(pageIndex: Int, currentPage: Int) -> some View {
        modifier(ResultsPageMotionModifier(pageIndex: pageIndex, currentPage: currentPage))
    }

    func resultsHeroPhotoEntrance() -> some View {
        modifier(ResultsHeroPhotoEntranceModifier())
    }
}

/// Interpolates a score without a timer, display link, or view-owned task.
struct ResultsAnimatedScoreText: View, Animatable {
    var value: Double
    var fontSize: CGFloat
    var suffix: String = ""
    var fractionDigits: Int = 0

    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View {
        Text(formattedValue)
            .font(.system(size: fontSize, weight: .black, design: .rounded))
            .foregroundStyle(AIscendTheme.Colors.textPrimary)
            .monospacedDigit()
            .contentTransition(.numericText(value: value))
    }

    private var formattedValue: String {
        let safeValue = value.isFinite ? value : 0
        if fractionDigits == 0 {
            return "\(Int(safeValue.rounded()))\(suffix)"
        }
        return "\(String(format: "%.*f", fractionDigits, safeValue))\(suffix)"
    }
}

//
//  AIscendScrollPerformance.swift
//  AIscend
//
//  Frame-by-frame Canvas animations (the mascot, the mewing demo) redraw at
//  30fps with blur filters. Inside a long list that competes with scrolling and
//  makes fast flicks stutter, so lists tell them to hold still mid-scroll.
//

import SwiftUI

private struct AIscendIsScrollingKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// True while the enclosing list is being dragged or decelerating.
    var aiscendIsScrolling: Bool {
        get { self[AIscendIsScrollingKey.self] }
        set { self[AIscendIsScrollingKey.self] = newValue }
    }
}

private struct PausesAnimationsWhileScrolling: ViewModifier {
    @State private var isScrolling = false

    func body(content: Content) -> some View {
        content
            .onScrollPhaseChange { _, phase in
                // Only two updates per gesture (start/stop), never per frame.
                let scrolling = phase.isScrolling
                if scrolling != isScrolling { isScrolling = scrolling }
            }
            .environment(\.aiscendIsScrolling, isScrolling)
    }
}

extension View {
    /// Apply to a ScrollView so animated content inside it pauses while scrolling.
    func aiscendPausesAnimationsWhileScrolling() -> some View {
        modifier(PausesAnimationsWhileScrolling())
    }
}

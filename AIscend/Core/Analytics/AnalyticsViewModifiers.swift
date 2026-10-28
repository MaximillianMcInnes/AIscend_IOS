//
//  AnalyticsViewModifiers.swift
//  AIscend
//

import SwiftUI

#if canImport(PostHog)
import PostHog
#endif

extension View {
    /// Names this view in PostHog screen analytics and session replay (`$screen`).
    @ViewBuilder
    func aiscendScreen(_ name: String) -> some View {
        #if canImport(PostHog)
        postHogScreenView(name)
        #else
        self
        #endif
    }

    /// Masks this view in session replay. Use on camera previews, face photos and free-text
    /// fields.
    @ViewBuilder
    func aiscendReplayMask(_ isEnabled: Bool = true) -> some View {
        #if canImport(PostHog)
        postHogMask(isEnabled)
        #else
        self
        #endif
    }

    /// Pauses session replay while this screen is visible, including the sheets and pushed
    /// screens it presents, and masks it in case a frame is captured before the pause lands.
    /// Use on screens that show chat, health or journal content.
    func aiscendReplayPrivate(_ isEnabled: Bool = true) -> some View {
        modifier(ReplayPrivateModifier(isEnabled: isEnabled))
    }
}

private struct ReplayPrivateModifier: ViewModifier {
    let isEnabled: Bool
    @State private var isVisible = false
    @State private var isPaused = false

    func body(content: Content) -> some View {
        content
            .aiscendReplayMask(isEnabled)
            .onAppear {
                isVisible = true
                update()
            }
            .onDisappear {
                isVisible = false
                update()
            }
            .onChange(of: isEnabled) { _, _ in
                update()
            }
    }

    private func update() {
        let shouldPause = isVisible && isEnabled
        guard shouldPause != isPaused else { return }
        isPaused = shouldPause
        if shouldPause {
            PostHogBootstrapper.enterPrivateArea()
        } else {
            PostHogBootstrapper.leavePrivateArea()
        }
    }
}

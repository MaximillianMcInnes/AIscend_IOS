//
//  AIscendLaunchLoadingView.swift
//  AIscend
//

import SwiftUI

struct InitialAppLoader: View {
    /// True once auth has resolved and, for a signed-in user, account preparation is done.
    var isReady: () -> Bool = { true }
    /// Prepares the next screen underneath this overlay and returns when it is safe to show.
    var onHandOff: @MainActor () async -> Void = {}
    var onComplete: () -> Void = {}

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showsBrand = true
    @State private var showsCendi = false
    @State private var isSlow = false
    @State private var isFinishing = false
    @State private var didCallComplete = false

    private let brandBeat: Duration = .milliseconds(260)

    var body: some View {
        ZStack {
            // Match LaunchScreen.storyboard exactly so the system-to-app transition
            // starts on the same static colour. All motion begins in this app view.
            Color(red: 0.0431372549, green: 0.0235294118, blue: 0.0941176471)

            ZStack {
                AIscendBrandMark(size: 112)
                    .opacity(showsBrand ? 1 : 0)
                    .accessibilityHidden(!showsBrand)

                CendiCharacter(
                    size: 112,
                    cue: showsCendi && !reduceMotion
                        ? CendiCue(.acknowledge, then: .happiness, id: "launch-arrival")
                        : nil,
                    expression: .happiness
                )
                .opacity(showsCendi ? 1 : 0)
                .accessibilityHidden(!showsCendi)
            }
            .animation(.easeInOut(duration: reduceMotion ? 0.18 : 0.32), value: showsBrand)
            .animation(.easeInOut(duration: reduceMotion ? 0.18 : 0.32), value: showsCendi)

            if isSlow && !isFinishing {
                Text("Getting AIscend ready…")
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, 56)
                    .accessibilityLabel("Getting AIscend ready")
            }
        }
        .opacity(isFinishing ? 0 : 1)
        .preferredColorScheme(.dark)
        .accessibilityElement(children: .contain)
        .task { await runSequence() }
    }

    @MainActor
    private func runSequence() async {
        guard !didCallComplete else { return }

        // A single short brand recognition beat; do not delay a ready destination longer.
        if !reduceMotion {
            guard await pause(brandBeat) else { return }
        }
        guard !Task.isCancelled else { return }

        showsBrand = false
        showsCendi = true

        await waitUntilReady()
        guard !Task.isCancelled else { return }
        await onHandOff()
        guard !Task.isCancelled else { return }

        // Let the nod read when setup took time; readiness itself never waits on animation.
        if !reduceMotion, isSlow {
            guard await pause(.milliseconds(180)) else { return }
        }
        withAnimation(.easeInOut(duration: reduceMotion ? 0.12 : 0.22)) {
            isFinishing = true
        }
        guard await pause(reduceMotion ? .milliseconds(130) : .milliseconds(230)) else { return }
        guard !didCallComplete else { return }
        didCallComplete = true
        onComplete()
    }

    @MainActor
    private func waitUntilReady() async {
        let slowAfter = Date.now.addingTimeInterval(5)
        while !isReady(), !Task.isCancelled {
            if !isSlow, Date.now >= slowAfter { isSlow = true }
            try? await Task.sleep(for: .milliseconds(100))
        }
        isSlow = false
    }

    private func pause(_ duration: Duration) async -> Bool {
        try? await Task.sleep(for: duration)
        return !Task.isCancelled
    }
}

struct AIscendLaunchLoadingView: View {
    var onComplete: () -> Void = {}

    var body: some View {
        InitialAppLoader(onComplete: onComplete)
    }
}

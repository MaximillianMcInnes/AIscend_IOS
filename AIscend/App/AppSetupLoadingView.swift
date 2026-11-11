//
//  AppSetupLoadingView.swift
//  AIscend
//
//  Shown over the signed-in shell right after the launch animation. The home tab,
//  stores and widgets all build underneath it, so the first frame the user can
//  touch is a fully rendered home instead of one that is still hitching.
//

import SwiftUI

/// Once per process: later sign-ins and tab rebuilds skip the setup overlay.
@MainActor
enum AppLaunchSetupGate {
    static var hasFinished = false

    static var shouldShowOverlay: Bool {
        !hasFinished && !ProcessInfo.processInfo.arguments.contains(where: { $0.hasPrefix("--uitest") })
    }

    /// Waits until the main thread has stopped hitching (several short sleeps in a row
    /// come back on time), with a floor so the loader never flashes and a ceiling so a
    /// slow device is never stuck behind it.
    static func waitUntilMainThreadSettles(
        minimum: Duration = .milliseconds(700),
        maximum: TimeInterval = 6
    ) async {
        await waitForCalmMainThread(minimum: minimum, maximum: maximum)
        hasFinished = true
    }

    /// The settle check on its own, without marking the launch overlay as done.
    static func waitForCalmMainThread(minimum: Duration, maximum: TimeInterval) async {
        let start = Date.now
        try? await Task.sleep(for: minimum)

        var calmTicks = 0
        while calmTicks < 4, Date.now.timeIntervalSince(start) < maximum {
            let tick = Date.now
            try? await Task.sleep(for: .milliseconds(40))
            calmTicks = Date.now.timeIntervalSince(tick) < 0.075 ? calmTicks + 1 : 0
        }
    }
}

struct AppSetupLoadingView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var messageIndex = 0
    @State private var breathe = false

    private static let messages = [
        "Grabbing your routine",
        "Syncing your progress",
        "Setting things up"
    ]

    var body: some View {
        ZStack {
            AIscendBackdrop()

            VStack(spacing: AIscendTheme.Spacing.large) {
                ZStack {
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [AIscendTheme.Colors.accentGlow.opacity(0.32), .clear],
                                center: .center,
                                startRadius: 0,
                                endRadius: 96
                            )
                        )
                        .frame(width: 192, height: 192)
                        .scaleEffect(breathe ? 1.08 : 0.9)
                        .opacity(breathe ? 1 : 0.55)

                    CendiView(mood: .happy, size: 112, wavesOnAppear: true, isInteractive: false)
                }

                VStack(spacing: 6) {
                    Text("Grabbing & setting things up")
                        .font(.system(size: 22, weight: .heavy, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .multilineTextAlignment(.center)

                    Text(Self.messages[messageIndex] + "…")
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                        .contentTransition(.opacity)
                        .id(messageIndex)
                        .transition(.opacity)
                }

                // UIKit's spinner animates on the render server, so it keeps turning even
                // while the home tab is busy building underneath.
                SwiftUI.ProgressView()
                    .progressViewStyle(.circular)
                    .tint(AIscendTheme.Colors.accentGlow)
                    .controlSize(.regular)
            }
            .padding(.horizontal, AIscendTheme.Spacing.screenInset)
        }
        .preferredColorScheme(.dark)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Setting things up")
        .accessibilityIdentifier("app-setup-loading")
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) {
                breathe = true
            }
        }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(900))
                guard !Task.isCancelled else { return }
                withAnimation(.easeInOut(duration: 0.25)) {
                    messageIndex = (messageIndex + 1) % Self.messages.count
                }
            }
        }
    }
}

#Preview {
    AppSetupLoadingView()
}

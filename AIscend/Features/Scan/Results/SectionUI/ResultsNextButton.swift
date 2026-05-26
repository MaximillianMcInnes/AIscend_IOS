//
//  ResultsNextButton.swift
//  AIscend
//

import SwiftUI

struct ResultsNextButton: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let title: String
    var systemImage: String = "arrow.right"
    var isEnabled: Bool = true
    let action: () -> Void
    @State private var isPressed = false
    @State private var sheenIsActive = false

    var body: some View {
        Button {
            if title.localizedCaseInsensitiveContains("unlock premium") {
                print("Unlock Premium tapped")
                AIscendHaptics.mediumImpact()
            } else {
                AIscendHaptics.lightTap()
            }
            action()
        } label: {
            HStack(spacing: AIscendTheme.Spacing.xSmall) {
                Text(title)
                    .aiscendTextStyle(.buttonLabel, color: AIscendTheme.Colors.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)

                Image(systemName: systemImage)
                    .font(.system(size: 14, weight: .bold))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .padding(.horizontal, AIscendTheme.Spacing.medium)
            .background(buttonBackground)
            .overlay(
                Capsule(style: .continuous)
                    .stroke(Color.white.opacity(isEnabled ? 0.16 : 0.08), lineWidth: 1)
            )
            .overlay(sheenOverlay)
            .shadow(
                color: AIscendTheme.Colors.accentGlow.opacity(isEnabled ? 0.28 : 0),
                radius: 18,
                x: 0,
                y: 8
            )
            .scaleEffect(isPressed && isEnabled ? 0.985 : 1)
            .opacity(isEnabled ? 1 : 0.46)
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .onLongPressGesture(
            minimumDuration: .infinity,
            maximumDistance: .infinity,
            pressing: { pressing in
                withAnimation(.easeOut(duration: pressing ? 0.16 : 0.22)) {
                    isPressed = pressing
                }
            },
            perform: {}
        )
        .onAppear {
            guard !reduceMotion, isEnabled else {
                sheenIsActive = true
                return
            }

            withAnimation(.easeInOut(duration: 3.4).repeatForever(autoreverses: false)) {
                sheenIsActive = true
            }
        }
        .accessibilityIdentifier(title.localizedCaseInsensitiveContains("unlock premium") ? "results-unlock-premium-button" : "results-next-button")
    }

    private var buttonBackground: some View {
        Capsule(style: .continuous)
            .fill(
                LinearGradient(
                    colors: isEnabled
                    ? [
                        AIscendTheme.Colors.accentPrimary,
                        Color(hex: "9C4DFF"),
                        Color(hex: "E858FF").opacity(0.82)
                    ]
                    : [
                        Color.white.opacity(0.08),
                        Color.white.opacity(0.04)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
    }

    private var sheenOverlay: some View {
        Capsule(style: .continuous)
            .fill(
                LinearGradient(
                    colors: [
                        .clear,
                        Color.white.opacity(0.28),
                        .clear
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
            .frame(width: 92)
            .offset(x: sheenIsActive ? 260 : -180)
            .opacity(isEnabled ? 0.65 : 0)
            .blendMode(.screen)
            .clipShape(Capsule(style: .continuous))
    }
}

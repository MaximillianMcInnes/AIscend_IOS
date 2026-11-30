//
//  MotionStepsPrimer.swift
//  AIscend
//
//  Cendi's one-line heads-up before iOS's Motion & Fitness prompt, asked once after
//  onboarding and activation (never during), so steps work without Apple Health.
//

import SwiftUI

enum MotionStepsPrimerStore {
    private static let askedKey = "aiscend.motionSteps.primerAsked.v1"

    static var wasAsked: Bool { UserDefaults.standard.bool(forKey: askedKey) }
    static func markAsked() { UserDefaults.standard.set(true, forKey: askedKey) }
}

struct MotionStepsPrimerView: View {
    let onAllow: () -> Void
    let onNotNow: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.66)
                .ignoresSafeArea()
                .onTapGesture(perform: onNotNow)
                .accessibilityHidden(true)

            VStack(spacing: AIscendTheme.Spacing.medium) {
                CendiView(mood: .happy, size: 88, event: CendiEvent(.greeting))
                    .accessibilityHidden(true)

                VStack(spacing: 6) {
                    Text("Want me to count your steps?")
                        .font(.system(size: 22, weight: .black, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .multilineTextAlignment(.center)
                        .accessibilityAddTraits(.isHeader)
                    Text("I use your iPhone’s motion sensor, no Apple Health needed. Your steps stay on your iPhone.")
                        .font(.system(size: 15, weight: .medium, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Button(action: onAllow) {
                    AIscendButtonLabel(title: "Count my steps", leadingSymbol: "figure.walk")
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
                .accessibilityIdentifier("motion-steps-allow")

                Button("Not now", action: onNotNow)
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("motion-steps-not-now")
            }
            .padding(AIscendTheme.Spacing.large)
            .background(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(AIscendTheme.Colors.deepPurpleBlack)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .stroke(AIscendTheme.Colors.accentGlow.opacity(0.3), lineWidth: 1)
            )
            .padding(.horizontal, AIscendTheme.Spacing.large)
        }
        .preferredColorScheme(.dark)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("motion-steps-primer")
    }
}

//
//  PremiumGateViews.swift
//  AIscend
//

import SwiftUI

struct PremiumGateView: View {
    var headline: String = "Unlock Your Full Facial Analysis"
    var subheadline: String = "Access advanced AI-powered breakdowns, facial presentation metrics, and personalised improvement insights."
    var primaryTitle: String = "Unlock Premium"
    var secondaryTitle: String = "Start Free Trial"
    let onUnlock: () -> Void
    let onStartTrial: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(alignment: .center, spacing: AIscendTheme.Spacing.small) {
                ZStack {
                    Circle()
                        .fill(AIscendTheme.Colors.accentGlow.opacity(0.20))
                        .frame(width: 46, height: 46)
                        .shadow(color: AIscendTheme.Colors.accentGlow.opacity(0.36), radius: 20, x: 0, y: 0)

                    Image(systemName: "lock.fill")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text("AIScend Premium")
                        .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.accentGlow)

                    Text(headline)
                        .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Text(subheadline)
                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            ViewThatFits(in: .horizontal) {
                HStack(spacing: AIscendTheme.Spacing.small) {
                    unlockButton
                    startTrialButton
                }

                VStack(spacing: AIscendTheme.Spacing.small) {
                    unlockButton
                    startTrialButton
                }
            }
        }
        .padding(AIscendTheme.Spacing.mediumLarge)
        .background(PremiumGateBackground(cornerRadius: 30))
        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .stroke(PremiumGateBackground.borderGradient, lineWidth: 1)
        )
        .shadow(color: AIscendTheme.Colors.accentGlow.opacity(0.18), radius: 28, x: 0, y: 14)
    }

    private var unlockButton: some View {
        Button {
            print("Unlock Premium tapped")
            onUnlock()
        } label: {
            AIscendButtonLabel(title: primaryTitle, leadingSymbol: "crown.fill")
        }
        .buttonStyle(AIscendButtonStyle(variant: .primary))
        .contentShape(Rectangle())
        .accessibilityIdentifier("premium-gate-unlock-button")
    }

    private var startTrialButton: some View {
        Button {
            print("Unlock Premium tapped")
            onStartTrial()
        } label: {
            Text(secondaryTitle)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.78)
                .frame(maxWidth: .infinity, minHeight: 48)
        }
        .buttonStyle(.plain)
        .background(
            Capsule(style: .continuous)
                .fill(Color.white.opacity(0.07))
                .background(.ultraThinMaterial, in: Capsule(style: .continuous))
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke(Color.white.opacity(0.14), lineWidth: 1)
        )
        .contentShape(Capsule(style: .continuous))
    }
}

struct LockedSectionOverlay: View {
    let onUnlock: () -> Void
    let onStartTrial: () -> Void

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color.black.opacity(0.12),
                    Color(hex: "12031F").opacity(0.78),
                    Color.black.opacity(0.92)
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            VStack(spacing: AIscendTheme.Spacing.small) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .frame(width: 50, height: 50)
                    .background(
                        Circle()
                            .fill(AIscendTheme.Colors.accentGlow.opacity(0.22))
                            .shadow(color: AIscendTheme.Colors.accentGlow.opacity(0.38), radius: 22, x: 0, y: 0)
                    )

                Text("Upgrade to unlock")
                    .aiscendTextStyle(.sectionTitle, color: AIscendTheme.Colors.textPrimary)
                    .multilineTextAlignment(.center)

                Text("Premium reveals this result.")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                    .multilineTextAlignment(.center)

                Button {
                    print("Unlock Premium tapped")
                    onUnlock()
                } label: {
                    AIscendButtonLabel(title: "Unlock Premium", leadingSymbol: "crown.fill")
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
                .padding(.top, AIscendTheme.Spacing.xSmall)
                .contentShape(Rectangle())
                .accessibilityIdentifier("locked-section-unlock-button")
            }
            .padding(AIscendTheme.Spacing.large)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            print("Unlock Premium tapped")
            onUnlock()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Upgrade to unlock")
        .accessibilityAddTraits(.isButton)
    }
}

struct PremiumBlurContainer<Placeholder: View>: View {
    let onUnlock: () -> Void
    let onStartTrial: () -> Void
    @ViewBuilder let placeholder: () -> Placeholder

    var body: some View {
        ZStack {
            placeholder()
                .blur(radius: 16)
                .saturation(0.46)
                .opacity(0.46)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                .overlay(PremiumBlurShimmer().blendMode(.screen))

            LockedSectionOverlay(
                onUnlock: onUnlock,
                onStartTrial: onStartTrial
            )
        }
        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
        .compositingGroup()
    }
}

private struct PremiumGateBackground: View {
    let cornerRadius: CGFloat

    static var borderGradient: LinearGradient {
        LinearGradient(
            colors: [
                Color.white.opacity(0.22),
                AIscendTheme.Colors.accentGlow.opacity(0.46),
                Color(hex: "7F37FF").opacity(0.28),
                Color.white.opacity(0.08)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(Color.black.opacity(0.38))
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))

            LinearGradient(
                colors: [
                    Color(hex: "3A176F").opacity(0.44),
                    Color(hex: "09030F").opacity(0.92),
                    Color.black.opacity(0.96)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            RadialGradient(
                colors: [
                    AIscendTheme.Colors.accentGlow.opacity(0.34),
                    Color(hex: "7F37FF").opacity(0.16),
                    .clear
                ],
                center: .topTrailing,
                startRadius: 0,
                endRadius: 260
            )
            .offset(x: 70, y: -80)
        }
    }
}

private struct PremiumBlurShimmer: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var phase: CGFloat = -0.8

    var body: some View {
        GeometryReader { geometry in
            LinearGradient(
                colors: [
                    .clear,
                    Color.white.opacity(0.16),
                    AIscendTheme.Colors.accentGlow.opacity(0.14),
                    .clear
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .frame(width: geometry.size.width * 0.58)
            .rotationEffect(.degrees(16))
            .offset(x: geometry.size.width * phase)
            .onAppear {
                guard !reduceMotion else {
                    phase = 0.2
                    return
                }

                withAnimation(.linear(duration: 2.8).repeatForever(autoreverses: false)) {
                    phase = 1.3
                }
            }
        }
        .allowsHitTesting(false)
    }
}

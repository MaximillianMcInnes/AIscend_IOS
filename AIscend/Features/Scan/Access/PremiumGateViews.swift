//
//  PremiumGateViews.swift
//  AIscend
//

import SwiftUI

struct PremiumLockedCard: View {
    let feature: AIScendPremiumFeature
    let title: String
    let detail: String
    var ctaTitle: String = "Unlock Premium"
    var onUnlock: () -> Void = {}

    @StateObject private var premiumAccessManager = PremiumAccessManager.shared
    @State private var presentation: AIScendPremiumPaywallPresentation?

    var body: some View {
        Button(action: requestAccess) {
            DashboardGlassCard(tone: .premium) {
                HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                    AIscendIconOrb(symbol: "lock.fill", accent: .dawn, size: 44)

                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                        HStack {
                            AIscendBadge(title: "Premium", symbol: "crown.fill", style: .accent)
                            Spacer()
                        }
                        Text(title)
                            .aiscendTextStyle(.cardTitle)
                            .multilineTextAlignment(.leading)
                        Text(detail)
                            .aiscendTextStyle(.secondaryBody)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        Label(ctaTitle, systemImage: "arrow.up.right")
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentGlow)
                            .padding(.top, AIscendTheme.Spacing.xxSmall)
                    }
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title). Premium feature. \(ctaTitle)")
        .accessibilityIdentifier("premium-locked-\(feature.rawValue)")
        .fullScreenCover(item: $presentation) { route in
            AIScendPremiumPaywallView(
                presentation: route,
                onDismiss: { presentation = nil },
                onPurchase: { productID in
                    await premiumAccessManager.purchase(productID: productID)
                },
                onRestore: {
                    await premiumAccessManager.restorePurchases()
                },
                onActivation: { action, _ in
                    presentation = nil
                    switch action {
                    case .continueToUnlockedFeature:
                        onUnlock()
                    case .openToday:
                        PremiumPurchaseSuccessRouting.openToday()
                    }
                }
            )
        }
    }

    private func requestAccess() {
        guard !AIScendPremiumAccessPolicy.canAccess(feature, isPremium: premiumAccessManager.isPremium) else {
            onUnlock()
            return
        }
        presentation = PaywallRouter.shared.makePresentation(
            feature: feature,
            placement: feature.canonicalPaywallPlacement,
            source: feature.paywallPlacement
        )
    }
}

struct PremiumGateView: View {
    var headline: String = "Unlock Your Full Facial Analysis"
    var subheadline: String = "Access advanced AI-powered breakdowns, facial presentation metrics, and personalised improvement insights."
    var primaryTitle: String = "Unlock Premium"
    var secondaryTitle: String = "View Premium Plans"
    let onUnlock: () -> Void
    let onStartTrial: () -> Void
    @StateObject private var paywallRouter = PaywallRouter.shared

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
                    Text("AIscend Premium")
                        .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.accentGlow)

                    Text(headline)
                        .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Text(subheadline)
                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: AIscendTheme.Spacing.small),
                    GridItem(.flexible(), spacing: AIscendTheme.Spacing.small)
                ],
                spacing: AIscendTheme.Spacing.small
            ) {
                PremiumGateInfoPill(symbol: "chart.xyaxis.line", text: "Score context")
                PremiumGateInfoPill(symbol: "face.smiling.inverse", text: "Feature geometry")
                PremiumGateInfoPill(symbol: "figure.mind.and.body", text: "Actionable focus")
                PremiumGateInfoPill(symbol: "clock.arrow.circlepath", text: "Progress tracking")
            }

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
        .fullScreenCover(item: $paywallRouter.activePaywall) { route in
            PaywallView(presentation: route.presentation) {
                paywallRouter.activePaywall = nil
            }
        }
    }

    private var unlockButton: some View {
        Button {
            print("Unlock Premium tapped")
            paywallRouter.requirePremium(placement: .lockedScanSection, action: onUnlock)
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
            paywallRouter.requirePremium(placement: .lockedScanSection, action: onStartTrial)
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
    @StateObject private var paywallRouter = PaywallRouter.shared

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color.black.opacity(0.12),
                    Color(hex: "12031F").opacity(0.78),
                    AIscendTheme.Colors.canvasBottom.opacity(0.92)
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

                Text("See the score context, feature geometry, and improvement notes behind this section.")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                Button {
                    print("Unlock Premium tapped")
                    paywallRouter.requirePremium(placement: .lockedScanSection, action: onUnlock)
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
            paywallRouter.requirePremium(placement: .lockedScanSection, action: onUnlock)
        }
        .fullScreenCover(item: $paywallRouter.activePaywall) { route in
            PaywallView(presentation: route.presentation) {
                paywallRouter.activePaywall = nil
            }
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

private struct PremiumGateInfoPill: View {
    let symbol: String
    let text: String

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.xSmall) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(AIscendTheme.Colors.accentGlow)
                .frame(width: 18)

            Text(text)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.78)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, AIscendTheme.Spacing.small)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.white.opacity(0.06))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Color.white.opacity(0.10), lineWidth: 1)
        )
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
                    AIscendTheme.Colors.canvasBottom.opacity(0.96)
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

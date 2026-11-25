//
//  PremiumFeatureLockGate.swift
//  AIscend
//
//  Full-screen lock for whole premium sections (Voice Maxxing, Ratings, Style).
//  Free users get a teaser with what they're missing and a paywall; the real
//  screen is never built for them, so it can't load premium data underneath.
//

import SwiftUI

struct PremiumLockedSectionContent {
    let title: String
    let tagline: String
    let symbol: String
    let tint: Color
    let perks: [(symbol: String, text: String)]

    static let voiceMaxxing = PremiumLockedSectionContent(
        title: "Voice Maxxing",
        tagline: "A deeper, steadier voice is one of the most underrated attraction signals.",
        symbol: "waveform.and.mic",
        tint: Color(hex: "38BDF8"),
        perks: [
            ("waveform.path", "Measure your average pitch in Hz every session"),
            ("chart.line.uptrend.xyaxis", "Track resonance and stability over weeks"),
            ("figure.mind.and.body", "Guided daily voice training with reminders")
        ]
    )

    static let ratings = PremiumLockedSectionContent(
        title: "Ratings",
        tagline: "See how you really come across — private ratings, leagues and leaderboards.",
        symbol: "rectangle.split.2x1.fill",
        tint: Color(hex: "FACC15"),
        perks: [
            ("person.2.fill", "Community head-to-head comparisons"),
            ("trophy.fill", "Leagues and leaderboards"),
            ("lock.shield.fill", "Your rating stays private, with full safety controls")
        ]
    )

    static let style = PremiumLockedSectionContent(
        title: "Style",
        tagline: "Colours, grooming and outfits matched to your face scan.",
        symbol: "tshirt.fill",
        tint: Color(hex: "FB923C"),
        perks: [
            ("paintpalette.fill", "Your personal colour palette from your scan"),
            ("scissors", "Haircut and grooming matched to your face shape"),
            ("hanger", "Outfit guidance you can save and revisit")
        ]
    )
}

struct PremiumFeatureLockGate<Content: View>: View {
    let feature: AIScendPremiumFeature
    let content: PremiumLockedSectionContent
    var onClose: (() -> Void)? = nil
    @ViewBuilder let unlocked: () -> Content

    @StateObject private var premiumAccessManager = PremiumAccessManager.shared

    var body: some View {
        if AIScendPremiumAccessPolicy.canAccess(feature, isPremium: premiumAccessManager.isPremium) {
            unlocked()
        } else {
            PremiumLockedSectionView(feature: feature, content: content, onClose: onClose)
        }
    }
}

struct PremiumLockedSectionView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismiss) private var dismiss

    let feature: AIScendPremiumFeature
    let content: PremiumLockedSectionContent
    var onClose: (() -> Void)?

    @StateObject private var premiumAccessManager = PremiumAccessManager.shared
    @State private var presentation: AIScendPremiumPaywallPresentation?
    @State private var glow = false
    @State private var revealed = false

    var body: some View {
        ZStack {
            AIscendBackdrop()
            RadialGradient(
                colors: [content.tint.opacity(0.28), .clear],
                center: .top,
                startRadius: 10,
                endRadius: 420
            )
            .ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: AIscendTheme.Spacing.large) {
                    ZStack {
                        Circle()
                            .fill(content.tint.opacity(0.18))
                            .frame(width: 150, height: 150)
                            .scaleEffect(glow ? 1.08 : 0.94)
                        Circle()
                            .stroke(content.tint.opacity(0.35), lineWidth: 1.5)
                            .frame(width: 118, height: 118)
                        Image(systemName: content.symbol)
                            .font(.system(size: 48, weight: .bold))
                            .foregroundStyle(content.tint)
                        Image(systemName: "lock.fill")
                            .font(.system(size: 16, weight: .black))
                            .foregroundStyle(.black)
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(AIscendTheme.Colors.accentGlow))
                            .offset(x: 46, y: 46)
                    }
                    .padding(.top, AIscendTheme.Spacing.xLarge)

                    VStack(spacing: AIscendTheme.Spacing.small) {
                        AIscendBadge(title: "AIscend Premium", symbol: "crown.fill", style: .accent)
                        Text(content.title)
                            .font(.system(size: 34, weight: .black, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        Text(content.tagline)
                            .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    VStack(spacing: AIscendTheme.Spacing.small) {
                        ForEach(Array(content.perks.enumerated()), id: \.offset) { index, perk in
                            HStack(spacing: AIscendTheme.Spacing.medium) {
                                Image(systemName: perk.symbol)
                                    .font(.system(size: 16, weight: .bold))
                                    .foregroundStyle(content.tint)
                                    .frame(width: 40, height: 40)
                                    .background(Circle().fill(content.tint.opacity(0.14)))
                                Text(perk.text)
                                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textPrimary)
                                    .fixedSize(horizontal: false, vertical: true)
                                Spacer(minLength: 0)
                            }
                            .padding(AIscendTheme.Spacing.medium)
                            .background(
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .fill(AIscendTheme.Colors.surfaceGlass.opacity(0.8))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
                            )
                            .opacity(revealed ? 1 : 0)
                            .offset(y: revealed || reduceMotion ? 0 : 14)
                            .animation(
                                reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.85).delay(0.1 + Double(index) * 0.08),
                                value: revealed
                            )
                        }
                    }

                    ValueLeftOnTableBanner(compact: true)

                    Button(action: requestUnlock) {
                        AIscendButtonLabel(title: "Unlock \(content.title)", leadingSymbol: "crown.fill")
                    }
                    .buttonStyle(AIscendButtonStyle(variant: .primary))
                    .accessibilityIdentifier("premium-section-unlock-\(feature.rawValue)")
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.bottom, AIscendTheme.Layout.floatingTabBarClearance)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if let onClose {
                HStack {
                    Button(action: onClose) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            .frame(width: 42, height: 42)
                            .background(Circle().fill(AIscendTheme.Colors.surfaceGlass))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Back")
                    Spacer()
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.vertical, AIscendTheme.Spacing.xSmall)
            }
        }
        // With its own back button, hide the pushed nav bar so there aren't two.
        .toolbar(onClose == nil ? .automatic : .hidden, for: .navigationBar)
        .preferredColorScheme(.dark)
        .aiscendScreen("premium_locked_\(feature.rawValue)")
        .onAppear {
            AIScendPaywallAnalytics.track("premium_section_locked_viewed", params: ["feature": feature.rawValue])
            revealed = true
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) {
                glow = true
            }
        }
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
                        break
                    case .openToday:
                        PremiumPurchaseSuccessRouting.openToday()
                    }
                }
            )
        }
    }

    private func requestUnlock() {
        AIscendHaptics.softImpact()
        presentation = PaywallRouter.shared.makePresentation(
            feature: feature,
            placement: feature.canonicalPaywallPlacement,
            source: "locked_section_\(feature.rawValue)"
        )
    }
}

/// Reminds free users what they're leaving on the table. Rotates through
/// concrete, premium-only benefits so it doesn't read as the same nag.
/// Always tappable: without an `onUnlock` it opens the paywall itself.
struct ValueLeftOnTableBanner: View {
    var compact: Bool = false
    var onUnlock: (() -> Void)? = nil

    @StateObject private var premiumAccessManager = PremiumAccessManager.shared
    @State private var presentation: AIScendPremiumPaywallPresentation?

    private static let reminders: [(symbol: String, text: String)] = [
        ("chart.bar.xaxis", "Your full scan breakdown has 8 locked sections"),
        ("sparkles", "Premium members follow a plan built from every scan metric"),
        ("infinity", "Unlimited scans to measure every change"),
        ("drop.fill", "A personalised skincare routine from your Skin Labs results"),
        ("waveform.and.mic", "Voice Maxxing, Ratings and Style are waiting"),
        ("square.grid.2x2.fill", "Premium widgets put your score on your Home Screen")
    ]

    private var reminder: (symbol: String, text: String) {
        let day = Calendar.current.ordinality(of: .day, in: .era, for: .now) ?? 0
        return Self.reminders[day % Self.reminders.count]
    }

    var body: some View {
        if !premiumAccessManager.isPremium {
            let content = HStack(spacing: AIscendTheme.Spacing.small) {
                Image(systemName: reminder.symbol)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(AIscendTheme.Colors.accentPrimary.opacity(0.22)))
                VStack(alignment: .leading, spacing: 2) {
                    Text("You’re leaving value on the table")
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    Text(reminder.text)
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
            }
            .padding(compact ? AIscendTheme.Spacing.small : AIscendTheme.Spacing.medium)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [AIscendTheme.Colors.accentPrimary.opacity(0.22), AIscendTheme.Colors.surfaceGlass.opacity(0.7)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(AIscendTheme.Colors.accentGlow.opacity(0.28), lineWidth: 1)
            )

            Button {
                AIscendHaptics.softImpact()
                if let onUnlock {
                    onUnlock()
                } else {
                    presentation = PaywallRouter.shared.makePresentation(
                        feature: .fullScanReport,
                        placement: AIScendPremiumFeature.fullScanReport.canonicalPaywallPlacement,
                        source: "value_left_on_table"
                    )
                }
            } label: {
                content.contentShape(Rectangle())
            }
            .buttonStyle(PressableScaleButtonStyle(pressedScale: 0.985, pressedOpacity: 0.94))
            .accessibilityHint("Opens AIscend Premium")
            .accessibilityIdentifier("value-left-on-table")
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
                        if action == .openToday {
                            PremiumPurchaseSuccessRouting.openToday()
                        }
                    }
                )
            }
        }
    }
}

/// Placeholder for sections that are built but not launched yet.
struct ComingSoonFeatureView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let title: String
    let detail: String
    let symbol: String
    let highlights: [String]
    /// Optional sneak peek of the feature (e.g. the tongue-posture demo).
    var preview: AnyView? = nil
    let onClose: () -> Void

    @State private var pulse = false

    var body: some View {
        ZStack {
            AIscendBackdrop()
            ScrollView(showsIndicators: false) {
            VStack(spacing: AIscendTheme.Spacing.large) {
                HStack {
                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            .frame(width: 42, height: 42)
                            .background(Circle().fill(AIscendTheme.Colors.surfaceGlass))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Close")
                    Spacer()
                }

                ZStack {
                    Circle()
                        .fill(AIscendTheme.Colors.accentPrimary.opacity(0.18))
                        .frame(width: 140, height: 140)
                        .scaleEffect(pulse ? 1.1 : 0.94)
                    Image(systemName: symbol)
                        .font(.system(size: 50, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                }

                VStack(spacing: AIscendTheme.Spacing.small) {
                    AIscendBadge(title: "Coming soon", symbol: "clock.fill", style: .accent)
                    Text(title)
                        .font(.system(size: 32, weight: .black, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .multilineTextAlignment(.center)
                    Text(detail)
                        .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                    ForEach(highlights, id: \.self) { item in
                        Label(item, systemImage: "sparkle")
                            .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textPrimary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(AIscendTheme.Spacing.medium)
                .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(AIscendTheme.Colors.surfaceGlass.opacity(0.8)))

                if let preview {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                        Label("Sneak peek", systemImage: "eye.fill")
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentGlow)
                        preview
                    }
                    .padding(AIscendTheme.Spacing.medium)
                    .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(AIscendTheme.Colors.surfaceGlass.opacity(0.8)))
                    .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(AIscendTheme.Colors.accentGlow.opacity(0.22)))
                }

                Text("We’ll let you know the moment it’s live.")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
            }
            .padding(AIscendTheme.Spacing.screenInset)
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.5).repeatForever(autoreverses: true)) { pulse = true }
        }
    }
}

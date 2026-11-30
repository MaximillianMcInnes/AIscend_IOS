//
//  AuthView.swift
//  AIscend
//
//  Created by Codex on 4/7/26.
//

import AuthenticationServices
import SwiftUI

struct AuthView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Bindable var model: AppModel
    @Bindable var session: AuthSessionStore
    @State private var hasAppeared = false
    @State private var scanStatus = AuthScanHandoffStatus.current()
    @State private var cendiTapCount = 0
    @State private var cendiNudge: String?

    private var showsSigningInCover: Bool {
        (session.isPerformingAuthAction || session.phase == .signedIn) && session.errorMessage == nil
    }

    var body: some View {
        ZStack {
            AIscendBackdrop()
            authAmbientLayer

            ScrollView(showsIndicators: false) {
                VStack(spacing: 22) {
                    cendiHero
                        .entrance(hasAppeared, index: 0, reduceMotion: reduceMotion)

                    VStack(spacing: 8) {
                        Text(scanStatus.headline)
                            .font(.system(size: 30, weight: .black, design: .rounded))
                            .foregroundStyle(.white)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .minimumScaleFactor(0.8)
                            .accessibilityAddTraits(.isHeader)

                        Text(scanStatus.subtitle)
                            .font(.system(size: 16, weight: .medium, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textSecondary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .entrance(hasAppeared, index: 1, reduceMotion: reduceMotion)

                    scanHandoffStrip
                        .entrance(hasAppeared, index: 2, reduceMotion: reduceMotion)

                    accountReasons
                        .entrance(hasAppeared, index: 3, reduceMotion: reduceMotion)

                    if let configurationMessage = session.configurationMessage {
                        statusPanel(
                            title: "Firebase Setup Needed",
                            message: configurationMessage,
                            style: .locked
                        )
                    }

                    if let googleSDKStatusMessage = session.googleSDKStatusMessage {
                        statusPanel(
                            title: "Google Sign-In Dependency",
                            message: googleSDKStatusMessage,
                            style: .neutral
                        )
                    }

                    if let errorMessage = session.errorMessage {
                        statusPanel(
                            title: "Sign-In Interrupted",
                            message: errorMessage,
                            style: .subtle
                        )
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 4)
                .padding(.bottom, 24)
                .frame(maxWidth: 520)
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier("account-creation-card")
            }
            .scrollBounceBehavior(.basedOnSize)
            // Fixed chrome: scrolled content fades under the header and above the
            // buttons instead of sliding beneath the status bar.
            .safeAreaInset(edge: .top, spacing: 0) { headerBar }
            .safeAreaInset(edge: .bottom, spacing: 0) { signInPanel }

            // Covers the wait between the provider sheet closing and the app loading.
            // It matches the signed-in "preparing" screen exactly, so the root swap
            // that follows is invisible instead of a pause, a blank frame, then a load.
            if showsSigningInCover {
                ZStack {
                    AIscendBackdrop()
                    AIscendBrandLoadingView(
                        title: "Signing you in",
                        subtitle: "Loading your scans and plan"
                    )
                }
                .transition(.opacity)
                .zIndex(50)
                .accessibilityIdentifier("auth-signing-in")
            }
        }
        .animation(.smooth(duration: 0.25), value: showsSigningInCover)
        .onChange(of: session.errorMessage) { _, newValue in
            if newValue?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false {
                AIscendHaptics.error()
            }
        }
        .aiscendScreen("sign_in")
        .onAppear {
            guard !hasAppeared else { return }
            if reduceMotion {
                hasAppeared = true
            } else {
                withAnimation(.spring(response: 0.62, dampingFraction: 0.84)) {
                    hasAppeared = true
                }
            }
        }
    }

    private var authAmbientLayer: some View {
        RadialGradient(
            colors: [AIscendTheme.Colors.accentPrimary.opacity(0.30), .clear],
            center: UnitPoint(x: 0.5, y: 0.12),
            startRadius: 10,
            endRadius: 300
        )
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var headerBar: some View {
        HStack {
            Button {
                withAnimation(.smooth(duration: 0.3)) {
                    model.resetEntryIntro()
                }
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .frame(width: 42, height: 42)
                    .background(Circle().fill(Color.white.opacity(0.08)))
                    .overlay(Circle().stroke(Color.white.opacity(0.10), lineWidth: 1))
            }
            .buttonStyle(AuthProviderButtonStyle())
            .accessibilityLabel("Back to start")

            Spacer()

            AIscendBadge(
                title: scanStatus.badgeTitle,
                symbol: scanStatus.badgeSymbol,
                style: .accent
            )
        }
        .padding(.horizontal, 20)
        .padding(.top, 6)
        .padding(.bottom, 14)
        .background(
            LinearGradient(
                colors: [AIscendTheme.Colors.canvasTop, AIscendTheme.Colors.canvasTop.opacity(0.9), AIscendTheme.Colors.canvasTop.opacity(0)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea(edges: .top)
        )
    }

    /// Cendi above a speech bubble, so the wave and the line never fight for width.
    private var cendiHero: some View {
        VStack(spacing: 6) {
            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [AIscendTheme.Colors.accentPrimary.opacity(0.4), .clear],
                            center: .center,
                            startRadius: 4,
                            endRadius: 80
                        )
                    )
                    .frame(width: 160, height: 160)

                CendiView(mood: .happy, size: 96, wavesOnAppear: true) {
                    let line = CendiDialogue.accountNudge(cendiTapCount)
                    cendiTapCount += 1
                    cendiNudge = line
                }
            }
            .frame(height: 124)

            CendiBubble(
                text: cendiNudge ?? scanStatus.cendiLine,
                fontSize: 16,
                tailEdge: .top,
                alignment: .center
            )
            .frame(maxWidth: 330)
            .accessibilityLabel("Cendi: \(cendiNudge ?? scanStatus.cendiLine)")
        }
        .padding(.top, 4)
    }

    private var signInPanel: some View {
        VStack(spacing: 12) {
            SignInWithAppleButton(.continue) { request in
                AIscendHaptics.softImpact()
                session.prepareAppleSignInRequest(request)
            } onCompletion: { result in
                session.handleAppleSignInCompletion(result)
            }
            .signInWithAppleButtonStyle(.white)
            .frame(height: 56)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .shadow(color: Color.black.opacity(0.28), radius: 16, x: 0, y: 10)
            .disabled(!session.canUseAppleSignIn || session.isPerformingAuthAction)
            .opacity(session.canUseAppleSignIn ? 1 : 0.48)

            Button {
                AIscendHaptics.softImpact()
                Task {
                    await session.signInWithGoogle()
                }
            } label: {
                HStack(spacing: 10) {
                    Text("G")
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                        .foregroundStyle(Color(hex: "4285F4"))
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(Color.white))

                    Text("Continue with Google")
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 56)
                .background(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(Color(hex: "241A42"))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(Color.white.opacity(0.16), lineWidth: 1)
                )
            }
            .buttonStyle(AuthProviderButtonStyle())
            .disabled(!session.canUseGoogleSignIn || session.isPerformingAuthAction)
            .opacity(session.canUseGoogleSignIn ? 1 : 0.48)
            .accessibilityLabel("Continue with Google")

            if session.isPerformingAuthAction {
                HStack(spacing: 8) {
                    AIscendSweepBar(width: 80, height: 3)
                    Text("Securing your session")
                        .aiscendTextStyle(.caption)
                }
                .frame(minHeight: 18)
                .transition(.opacity)
            } else {
                HStack(alignment: .top, spacing: 7) {
                    Image(systemName: "lock.shield.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.accentMint)
                    Text(AppPath.current() == .skin
                         ? "No password, and your skin photos never leave your phone. Already have an account? Same buttons log you in."
                         : "No password, and we never sell your face data. Already have an account? Same buttons log you in.")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 18)
        .padding(.bottom, 8)
        .frame(maxWidth: 520)
        .frame(maxWidth: .infinity)
        .background(
            LinearGradient(
                colors: [AIscendTheme.Colors.canvasBottom.opacity(0), AIscendTheme.Colors.canvasBottom.opacity(0.94), AIscendTheme.Colors.canvasBottom],
                startPoint: .top,
                endPoint: UnitPoint(x: 0.5, y: 0.3)
            )
            .ignoresSafeArea(edges: .bottom)
        )
        .entrance(hasAppeared, index: 4, reduceMotion: reduceMotion)
    }

    private var steps: [(symbol: String, title: String, isDone: Bool)] {
        switch scanStatus {
        case .previewReady, .photoSaved:
            [("checkmark", "Plan", true), ("checkmark", "Scan", true), ("person.fill", "Account", false), ("faceid", "Full scan", false)]
        case .previewAfterSignIn:
            [("checkmark", "Plan", true), ("checkmark", "Photo", true), ("person.fill", "Account", false), ("sparkles", "Preview", false)]
        case .notStarted:
            AppPath.current() == .skin
                ? [("checkmark", "Path", true), ("person.fill", "Account", false), ("drop.fill", "Breakout map", false)]
                : [("checkmark", "Plan", true), ("person.fill", "Account", false), ("faceid", "Face scan", false)]
        }
    }

    /// A progress track: finished steps fill the line, the current one glows.
    private var scanHandoffStrip: some View {
        let stepList = steps
        let currentIndex = stepList.firstIndex { !$0.isDone } ?? stepList.count - 1
        return HStack(alignment: .top, spacing: 0) {
            ForEach(Array(stepList.enumerated()), id: \.offset) { index, step in
                VStack(spacing: 7) {
                    ZStack {
                        if index == currentIndex {
                            Circle()
                                .fill(AIscendTheme.Colors.accentPrimary.opacity(0.35))
                                .frame(width: 42, height: 42)
                                .blur(radius: 6)
                        }
                        Circle()
                            .fill(
                                step.isDone
                                    ? AnyShapeStyle(AIscendTheme.Colors.success)
                                    : index == currentIndex
                                        ? AnyShapeStyle(LinearGradient(colors: [AIscendTheme.Colors.accentSoft, AIscendTheme.Colors.accentPrimary], startPoint: .top, endPoint: .bottom))
                                        : AnyShapeStyle(Color(hex: "241A42"))
                            )
                            .frame(width: 32, height: 32)
                            .overlay(Circle().stroke(Color.white.opacity(index > currentIndex ? 0.12 : 0.22), lineWidth: 1))
                        Image(systemName: step.symbol)
                            .font(.system(size: 13, weight: .heavy))
                            .foregroundStyle(index > currentIndex ? AIscendTheme.Colors.textMuted : .white)
                    }
                    .frame(height: 34)

                    Text(step.title)
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(index > currentIndex ? AIscendTheme.Colors.textMuted : AIscendTheme.Colors.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
                .accessibilityValue(step.isDone ? "Done" : index == currentIndex ? "Current step" : "Next")
            }
        }
        .background(alignment: .top) {
            GeometryReader { proxy in
                let column = proxy.size.width / CGFloat(stepList.count)
                let lineWidth = proxy.size.width - column
                let filled = lineWidth * CGFloat(currentIndex) / CGFloat(max(stepList.count - 1, 1))
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.10))
                        .frame(width: lineWidth, height: 3)
                    Capsule().fill(AIscendTheme.Colors.success.opacity(0.8))
                        .frame(width: filled, height: 3)
                }
                .offset(x: column / 2, y: 15.5)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .padding(.horizontal, 10)
        .padding(.vertical, 14)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.white.opacity(0.05)))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 1))
    }

    private var accountReasons: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(scanStatus.reasons.enumerated()), id: \.element.id) { index, reason in
                HStack(alignment: .top, spacing: 14) {
                    Image(systemName: reason.symbol)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(reason.tint)
                        .frame(width: 38, height: 38)
                        .background(Circle().fill(reason.tint.opacity(0.14)))

                    VStack(alignment: .leading, spacing: 3) {
                        Text(reason.title)
                            .font(.system(size: 16, weight: .heavy, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)

                        Text(reason.detail)
                            .font(.system(size: 14, weight: .medium, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 14)
                .accessibilityElement(children: .combine)

                if index < scanStatus.reasons.count - 1 {
                    Rectangle()
                        .fill(Color.white.opacity(0.07))
                        .frame(height: 1)
                        .padding(.leading, 52)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(AIscendTheme.Colors.surface))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 1))
        .accessibilityIdentifier("account-creation-reasons")
    }

    private func statusPanel(title: String, message: String, style: AIscendBadgeStyle) -> some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            AIscendBadge(title: title, symbol: "info.circle.fill", style: style)

            Text(message)
                .aiscendTextStyle(.body)
        }
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel(.muted)
    }

}

private extension View {
    func entrance(_ appeared: Bool, index: Int, reduceMotion: Bool) -> some View {
        self
            .opacity(appeared ? 1 : 0)
            .offset(y: appeared || reduceMotion ? 0 : 16)
            .animation(
                reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.6, dampingFraction: 0.86).delay(Double(index) * 0.06),
                value: appeared
            )
    }
}

/// Where the user is coming from decides how the account ask is framed. Only
/// promise what exists: results come from the full scan after sign-in, and the
/// Best Version preview is either already shown, still to run, or skipped.
private enum AuthScanHandoffStatus {
    case previewReady
    case previewAfterSignIn
    case photoSaved
    case notStarted

    struct Reason: Identifiable {
        let symbol: String
        let title: String
        let detail: String
        var tint: Color = AIscendTheme.Colors.accentGlow
        var id: String { title }
    }

    @MainActor
    static func current() -> AuthScanHandoffStatus {
        if PendingBestVersionOnboardingStore.wasGeneratedDuringOnboarding() { return .previewReady }
        if PendingBestVersionOnboardingStore.wasDeferredUntilSignIn() { return .previewAfterSignIn }
        return PendingBestVersionOnboardingStore.hasPendingInput() ? .photoSaved : .notStarted
    }

    var badgeTitle: String {
        switch self {
        case .previewReady: "PREVIEW SAVED"
        case .previewAfterSignIn, .photoSaved: "PHOTO SAVED"
        case .notStarted: AppPath.current() == .skin ? "SKIN PATH" : "YOUR PLAN IS READY"
        }
    }

    var badgeSymbol: String {
        switch self {
        case .previewReady, .previewAfterSignIn, .photoSaved: "checkmark.seal.fill"
        case .notStarted: "sparkles"
        }
    }

    /// What Cendi says on arrival.
    var cendiLine: String {
        switch self {
        case .previewReady: "I’ve got your scan and your plan is built. Sign in so none of it gets lost."
        case .previewAfterSignIn: "Your plan is built. Sign in and I’ll finish your Best Version preview first thing."
        case .photoSaved: "Your plan is built and your photo is saved. Sign in and your full face scan is next."
        case .notStarted: AppPath.current() == .skin ? "Make an account and I’ll keep your breakout maps safe." : "Your plan’s ready. Pick Apple or Google and let’s go."
        }
    }

    var headline: String {
        switch self {
        case .previewReady, .photoSaved: "Save your plan"
        case .previewAfterSignIn: "Sign in to finish your preview"
        case .notStarted: AppPath.current() == .skin ? "Let’s start your map" : "Save your plan"
        }
    }

    var subtitle: String {
        switch self {
        case .previewReady:
            "Create your account or log in, and your plan and Best Version preview go with it. One tap, no password."
        case .previewAfterSignIn:
            "Create your account or log in. Your preview starts as soon as you’re in. One tap, no password."
        case .photoSaved, .notStarted:
            "Create your account or log in, so your plan and progress are never lost."
        }
    }

    var reasons: [Reason] {
        let firstReason = switch self {
        case .previewReady, .previewAfterSignIn, .photoSaved:
            Reason(
                symbol: "lock.shield.fill",
                title: "Your photos stay private",
                detail: "Tied to your account, not left open on this phone.",
                tint: AIscendTheme.Colors.accentMint
            )
        case .notStarted:
            Reason(
                symbol: "lock.shield.fill",
                title: AppPath.current() == .skin ? "Your photos stay on your phone" : "Your scan stays private",
                detail: AppPath.current() == .skin
                    ? "Breakouts are mapped on your phone. Nothing is uploaded."
                    : "Photos are processed securely and tied to your account only.",
                tint: AIscendTheme.Colors.accentMint
            )
        }

        return [
            firstReason,
            Reason(
                symbol: "arrow.triangle.2.circlepath",
                title: "Never lose your progress",
                detail: "New phone or a reinstall? Sign in and it’s all there."
            ),
            Reason(
                symbol: "chart.line.uptrend.xyaxis",
                title: "See real change over time",
                detail: "Every rescan is compared to today’s baseline.",
                tint: AIscendTheme.Colors.accentCyan
            )
        ]
    }
}

private struct AuthProviderButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.82 : 1)
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(.easeOut(duration: 0.16), value: configuration.isPressed)
    }
}

#Preview {
    AuthView(model: AppModel(), session: AuthSessionStore())
}

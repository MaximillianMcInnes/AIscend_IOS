//
//  ScanPrelaunchBriefingView.swift
//  AIscend
//
//  Shown right before a face scan starts: how long it takes, that the phone can
//  be locked, and (once) the heads-up for iOS's Live Activity prompt.
//

import SwiftUI
import UIKit

enum ScanPrelaunchBriefingStore {
    private static let optOutKey = "aiscend.scan.briefing.optOut.v1"
    private static let shownCountKey = "aiscend.scan.briefing.shownCount.v1"

    /// Always shown for the first three scans; after that only while Live
    /// Activities or notifications are still off, unless the person opted out.
    @MainActor
    static func shouldShow(
        notificationsEnabled: Bool,
        liveActivitiesEnabled: Bool,
        defaults: UserDefaults = .standard
    ) -> Bool {
        guard !ProcessInfo.processInfo.arguments.contains(where: { $0.hasPrefix("--uitest") }) else { return false }
        // The Lock Screen heads-up must land before iOS shows its one-time prompt,
        // even for people who opted out of the rest of the briefing.
        if liveActivitiesEnabled, !LiveActivityPrimerStore.hasPrimed(defaults: defaults) { return true }
        guard !defaults.bool(forKey: optOutKey) else { return false }
        if defaults.integer(forKey: shownCountKey) < 3 { return true }
        return !notificationsEnabled || !liveActivitiesEnabled
    }

    static func recordShown(optOut: Bool, defaults: UserDefaults = .standard) {
        defaults.set(defaults.integer(forKey: shownCountKey) + 1, forKey: shownCountKey)
        if optOut { defaults.set(true, forKey: optOutKey) }
    }
}

/// Tracks whether people were told about iOS's one-time "Allow Live Activities from
/// AIscend?" prompt, which appears on the Lock Screen with no context otherwise.
enum LiveActivityPrimerStore {
    private static let primedKey = "aiscend.liveActivity.primed.v1"
    private static let loaderHintKey = "aiscend.liveActivity.loaderHintCount.v1"

    static func hasPrimed(defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: primedKey)
    }

    static func markPrimed(defaults: UserDefaults = .standard) {
        defaults.set(true, forKey: primedKey)
    }

    /// The scan loader repeats the hint for the first two scans, when people lock their phone.
    static func takeLoaderHint(defaults: UserDefaults = .standard) -> Bool {
        let count = defaults.integer(forKey: loaderHintKey)
        guard count < 2 else { return false }
        defaults.set(count + 1, forKey: loaderHintKey)
        return true
    }
}

/// A replica of iOS's Live Activity permission prompt with "Allow" pulsing, so the
/// real one is recognised and tapped when it appears on the Lock Screen.
struct LiveActivityAllowPrimer: View {
    var compact = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if !compact {
                HStack(spacing: 10) {
                    Image(systemName: "lock.iphone")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                        .frame(width: 40, height: 40)
                        .background(Circle().fill(AIscendTheme.Colors.accentPrimary.opacity(0.22)))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Heads up: iOS asks once")
                            .font(.system(size: 17, weight: .heavy, design: .rounded))
                        Text("When you lock your phone mid-scan, this pops up on your Lock Screen. Tap Allow to watch every step live.")
                            .font(.system(size: 13, weight: .medium, design: .rounded))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Image(systemName: "faceid")
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    Text("AIscend scan")
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                    Spacer()
                    Text("0:07")
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(AIscendTheme.Colors.accentPrimary))
                }
                .padding(12)
                .background(Color(red: 0.11, green: 0.07, blue: 0.2))

                VStack(spacing: 10) {
                    Text("Allow Live Activities from AIscend?")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color(hex: "B596FF"))
                    HStack(spacing: 8) {
                        Text("Don’t Allow")
                            .font(.system(size: 14, weight: .regular))
                            .foregroundStyle(Color(hex: "B596FF").opacity(0.55))
                            .frame(maxWidth: .infinity, minHeight: 36)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.05)))
                        Text("Allow")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 36)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(AIscendTheme.Colors.accentPrimary))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(AIscendTheme.Colors.accentGlow, lineWidth: 2)
                                    .scaleEffect(pulse ? 1.12 : 1)
                                    .opacity(pulse ? 0 : 0.9)
                            )
                            .overlay(alignment: .bottomTrailing) {
                                Image(systemName: "hand.tap.fill")
                                    .font(.system(size: 20))
                                    .foregroundStyle(.white)
                                    .shadow(color: .black.opacity(0.5), radius: 4)
                                    .offset(x: -8, y: pulse ? 14 : 18)
                            }
                    }
                }
                .padding(12)
                .background(Color.black.opacity(0.55))
            }
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.white.opacity(0.1)))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Example of the iOS prompt. Tap Allow when you see it.")
        }
        .padding(compact ? 0 : 16)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(compact ? Color.clear : AIscendTheme.Colors.accentPrimary.opacity(0.12))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(compact ? Color.clear : AIscendTheme.Colors.accentGlow.opacity(0.4))
        )
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeOut(duration: 1.1).repeatForever(autoreverses: false)) { pulse = true }
        }
    }
}

/// Cendi, one line, the Live Activity heads-up while iOS hasn't asked yet, and Start.
/// Cut down on 30 Nov 2026: the step strip and ping/widget rows overwhelmed people.
struct ScanPrelaunchBriefingView: View {
    let onStart: () -> Void

    /// Read once, so the heads-up doesn't vanish while this sheet is open.
    @State private var showsAllowPrimer = ScanLiveActivityController.shared.areActivitiesEnabled && !LiveActivityPrimerStore.hasPrimed()

    var body: some View {
        VStack(spacing: 18) {
            CendiCharacter(
                size: 96,
                cue: CendiCue(.wave, then: .reassurance, id: "scan-briefing"),
                expression: .reassurance,
                showsHalo: false
            )
            .frame(width: 104, height: 104)
            .accessibilityLabel("Cendi")

            VStack(spacing: 6) {
                Text("I’ll take it from here")
                    .font(.system(size: 26, weight: .black, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                Text("About 1½ minutes, you can lock your phone.")
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if showsAllowPrimer {
                LiveActivityAllowPrimer()
            }

            Spacer(minLength: 0)

            Button {
                AIscendHaptics.softImpact()
                if showsAllowPrimer { LiveActivityPrimerStore.markPrimed() }
                onStart()
            } label: {
                AIscendButtonLabel(title: "Start my scan", leadingSymbol: "faceid")
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
            .accessibilityIdentifier("scan-briefing-start")
        }
        .padding(.horizontal, 22)
        .padding(.top, 28)
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            LinearGradient(
                colors: [AIscendTheme.Colors.accentDeep.opacity(0.32), AIscendTheme.Colors.appBackground],
                startPoint: .top,
                endPoint: .center
            )
            .ignoresSafeArea()
        )
        .background(AIscendTheme.Colors.appBackground.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .presentationDetents([showsAllowPrimer ? .large : .medium])
        .presentationDragIndicator(.visible)
    }
}

#Preview {
    ScanPrelaunchBriefingView(onStart: {})
}

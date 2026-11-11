//
//  ScanPrelaunchBriefingView.swift
//  AIscend
//
//  Shown right before a face scan starts so people know every step, that the
//  scan follows them on the Lock Screen (Live Activity), that they'll be
//  notified when it finishes or fails, and that widgets exist.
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

struct ScanPrelaunchBriefingView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openURL) private var openURL

    let isPremium: Bool
    let notificationState: NotificationManager.AuthorizationState
    let onEnableNotifications: () -> Void
    let onStart: (_ optOut: Bool) -> Void
    let onCancel: () -> Void

    @State private var optOut = false
    @State private var revealed = false
    @State private var showingWidgets = false
    @State private var liveActivitiesEnabled = ScanLiveActivityController.shared.areActivitiesEnabled
    /// Read once, so the heads-up doesn't vanish while this sheet is open.
    @State private var showsAllowPrimer = ScanLiveActivityController.shared.areActivitiesEnabled && !LiveActivityPrimerStore.hasPrimed()

    private let steps: [(title: String, symbol: String)] = [
        ("Photos", "checkmark"),
        ("Upload", "lock.icloud.fill"),
        ("Measure", "ruler.fill"),
        ("Compare", "face.smiling.inverse"),
        ("Insights", "waveform.path.ecg"),
        ("Reveal", "sparkles")
    ]

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                cendiIntro
                timeline

                if showsAllowPrimer {
                    LiveActivityAllowPrimer()
                }

                lockScreenRow

                VStack(spacing: 0) {
                    notificationRow
                    Divider().overlay(Color.white.opacity(0.06)).padding(.leading, 52)
                    widgetsRow
                }
                .padding(.horizontal, 14)
                .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white.opacity(0.05)))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Color.white.opacity(0.08)))

                if !isPremium {
                    freeNote
                }

                VStack(spacing: 10) {
                    Button {
                        AIscendHaptics.softImpact()
                        if showsAllowPrimer { LiveActivityPrimerStore.markPrimed() }
                        onStart(optOut)
                    } label: {
                        AIscendButtonLabel(title: "Start my scan", leadingSymbol: "faceid")
                    }
                    .buttonStyle(AIscendButtonStyle(variant: .primary))
                    .accessibilityIdentifier("scan-briefing-start")

                    HStack {
                        Toggle(isOn: $optOut) {
                            Text("Don’t show this again")
                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                                .foregroundStyle(AIscendTheme.Colors.textMuted)
                        }
                        .toggleStyle(.switch)
                        .tint(AIscendTheme.Colors.accentPrimary)
                    }

                    Button("Not now", action: onCancel)
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(.secondary)
                        .frame(minHeight: 44)
                }
                .padding(.top, 4)
            }
            .padding(.horizontal, 22)
            .padding(.top, 28)
            .padding(.bottom, 20)
        }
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
        .onAppear {
            liveActivitiesEnabled = ScanLiveActivityController.shared.areActivitiesEnabled
            withAnimation(reduceMotion ? nil : .spring(response: 0.6, dampingFraction: 0.85)) {
                revealed = true
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            liveActivitiesEnabled = ScanLiveActivityController.shared.areActivitiesEnabled
        }
        .sheet(isPresented: $showingWidgets) {
            WidgetGalleryView(
                isPremium: isPremium,
                onUnlock: { showingWidgets = false },
                onDismiss: { showingWidgets = false }
            )
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
    }

    /// Cendi says what's about to happen, so the sheet reads as a heads-up, not a manual.
    private var cendiIntro: some View {
        HStack(alignment: .center, spacing: 12) {
            CendiCharacter(
                size: 76,
                cue: CendiCue(.wave, then: .reassurance, id: "scan-briefing"),
                expression: .reassurance,
                showsHalo: false
            )
            .frame(width: 84, height: 84)
            .accessibilityLabel("Cendi")

            VStack(alignment: .leading, spacing: 4) {
                Text("BEFORE YOU START")
                    .font(.system(size: 11, weight: .black, design: .rounded))
                    .tracking(1.4)
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                Text("I’ll take it from here")
                    .font(.system(size: 24, weight: .black, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Text("About 1½ minutes. Lock your phone or switch apps — I’ll keep you posted.")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// One row of six stops: the photos are done, the rest runs on its own.
    private var timeline: some View {
        VStack(spacing: 10) {
            HStack(alignment: .top, spacing: 0) {
                ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                    VStack(spacing: 6) {
                        ZStack {
                            Circle()
                                .fill(index == 0 ? AnyShapeStyle(AIscendTheme.Colors.accentMint) : AnyShapeStyle(Color(hex: "2B1B55")))
                                .frame(width: 32, height: 32)
                            Image(systemName: step.symbol)
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(index == 0 ? Color(hex: "100822") : AIscendTheme.Colors.accentGlow)
                        }
                        .frame(maxWidth: .infinity)
                        .background(alignment: .center) {
                            // Connector to the next stop.
                            if index < steps.count - 1 {
                                Rectangle()
                                    .fill(AIscendTheme.Colors.accentGlow.opacity(index == 0 ? 0.6 : 0.25))
                                    .frame(height: 2)
                                    .offset(x: 28)
                                    .padding(.leading, 16)
                            }
                        }

                        Text(step.title)
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundStyle(index == 0 ? AIscendTheme.Colors.textPrimary : AIscendTheme.Colors.textSecondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .opacity(revealed ? 1 : 0)
                    .scaleEffect(revealed || reduceMotion ? 1 : 0.85)
                    .animation(
                        reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.8).delay(0.06 * Double(index)),
                        value: revealed
                    )
                }
            }

            Text("Your photos are in. The rest runs on its own and your results open automatically.")
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 14)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white.opacity(0.05)))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Color.white.opacity(0.08)))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Six steps: photos, done. Then upload, measure, compare, insights and reveal. Your results open automatically.")
    }

    /// Shows the actual thing people will see on their Lock Screen, not just a description.
    private var lockScreenRow: some View {
        HStack(alignment: .center, spacing: 14) {
            lockScreenMock

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text("Live on your Lock Screen")
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text(liveActivitiesEnabled
                     ? "Lock your phone mid-scan and every step shows up there, plus in the Dynamic Island."
                     : "Live Activities are off for AIscend, so progress won’t show when your phone is locked.")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                if liveActivitiesEnabled {
                    statusChip("On", tint: AIscendTheme.Colors.success)
                } else {
                    rowButton("Turn on in Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(AIscendTheme.Colors.accentPrimary.opacity(0.10)))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(AIscendTheme.Colors.accentGlow.opacity(0.22)))
        .accessibilityElement(children: .combine)
    }

    /// A tiny Lock Screen: clock on top, the scan's Live Activity banner below.
    private var lockScreenMock: some View {
        VStack(spacing: 6) {
            Text("9:41")
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundStyle(.white.opacity(0.92))
                .monospacedDigit()
                .padding(.top, 10)

            Spacer(minLength: 0)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 3) {
                    Image(systemName: "faceid")
                        .font(.system(size: 7, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    Text("AIscend")
                        .font(.system(size: 7, weight: .heavy, design: .rounded))
                    Spacer(minLength: 0)
                    Text("1:12")
                        .font(.system(size: 6, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .padding(.horizontal, 3)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(AIscendTheme.Colors.accentPrimary))
                }
                Text("Measuring")
                    .font(.system(size: 7, weight: .bold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.8))
                HStack(spacing: 2) {
                    ForEach(0..<5, id: \.self) { index in
                        Capsule()
                            .fill(index <= 1 ? AnyShapeStyle(AIscendTheme.Colors.accentGlow) : AnyShapeStyle(Color.white.opacity(0.18)))
                            .frame(height: 2)
                    }
                }
            }
            .foregroundStyle(.white)
            .padding(5)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.black.opacity(0.55)))
            .padding(.horizontal, 5)
            .padding(.bottom, 10)
        }
        .frame(width: 76, height: 124)
        .background(
            LinearGradient(
                colors: [Color(hex: "3A2470"), Color(hex: "150B2C")],
                startPoint: .top,
                endPoint: .bottom
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.white.opacity(0.22), lineWidth: 2))
        .accessibilityHidden(true)
    }

    private var notificationRow: some View {
        let isEnabled = notificationState == .enabled
        return compactRow(
            symbol: "bell.badge.fill",
            title: "A ping when it’s ready",
            detail: isEnabled ? "Or straight away if it needs a retry." : "So you can leave and come back.",
            trailing: {
                if isEnabled {
                    statusChip("On", tint: AIscendTheme.Colors.success)
                } else {
                    rowButton(notificationState == .denied ? "Settings" : "Turn on", action: onEnableNotifications)
                }
            }
        )
    }

    private var widgetsRow: some View {
        compactRow(
            symbol: "square.grid.2x2.fill",
            title: "Score on your Home Screen",
            detail: isPremium ? "Score trend and next rescan widgets." : "Premium widgets track your score.",
            trailing: { rowButton("See") { showingWidgets = true } }
        )
    }

    /// One line, so the free tier is clear without a whole card about it.
    private var freeNote: some View {
        HStack(spacing: 8) {
            Image(systemName: "gift.fill")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.success)
            Text("This scan is free. Premium unlocks the full report after.")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func compactRow<Trailing: View>(
        symbol: String,
        title: String,
        detail: String,
        @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.accentGlow)
                .frame(width: 36, height: 36)
                .background(Circle().fill(AIscendTheme.Colors.accentPrimary.opacity(0.2)))

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 14, weight: .heavy, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                Text(detail)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            trailing()
        }
        .padding(.vertical, 12)
    }

    private func statusChip(_ text: String, tint: Color) -> some View {
        Label(text, systemImage: "checkmark")
            .font(.system(size: 11, weight: .black, design: .rounded))
            .foregroundStyle(Color(hex: "100822"))
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(Capsule().fill(tint))
    }

    private func rowButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .frame(minHeight: 34)
                .background(Capsule().fill(AIscendTheme.Colors.accentPrimary.opacity(0.4)))
                .overlay(Capsule().stroke(AIscendTheme.Colors.accentGlow.opacity(0.4)))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    ScanPrelaunchBriefingView(
        isPremium: false,
        notificationState: .unknown,
        onEnableNotifications: {},
        onStart: { _ in },
        onCancel: {}
    )
}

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

    private let steps: [(title: String, detail: String, symbol: String)] = [
        ("Photos", "Your front and side shots — done.", "photo.on.rectangle"),
        ("Upload", "Sent securely for analysis.", "lock.icloud"),
        ("Measure", "Landmarks, proportions and symmetry.", "ruler"),
        ("Compare", "Balance and harmony across both photos.", "face.smiling.inverse"),
        ("Insights", "Strengths and focus areas organised.", "waveform.path.ecg"),
        ("Reveal", "Your results open automatically.", "sparkles")
    ]

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 8) {
                    Label("Before you start", systemImage: "sparkles")
                        .font(.system(size: 12, weight: .black, design: .rounded))
                        .tracking(1.2)
                        .textCase(.uppercase)
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    Text("Here’s exactly what happens")
                        .font(.system(size: 28, weight: .black, design: .rounded))
                        .fixedSize(horizontal: false, vertical: true)
                    Text("About a minute, six steps. You can lock your phone or switch apps — AIscend keeps you posted.")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if showsAllowPrimer {
                    LiveActivityAllowPrimer()
                }

                timeline

                if !isPremium {
                    accessCard
                }

                liveActivityCard
                notificationCard
                widgetsCard

                VStack(spacing: 12) {
                    Button {
                        AIscendHaptics.softImpact()
                        if showsAllowPrimer { LiveActivityPrimerStore.markPrimed() }
                        onStart(optOut)
                    } label: {
                        AIscendButtonLabel(title: "Start my scan", leadingSymbol: "faceid")
                    }
                    .buttonStyle(AIscendButtonStyle(variant: .primary))
                    .accessibilityIdentifier("scan-briefing-start")

                    Toggle(isOn: $optOut) {
                        Text("Don’t show this again")
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                            .foregroundStyle(.secondary)
                    }
                    .tint(AIscendTheme.Colors.accentPrimary)

                    Button("Not now", action: onCancel)
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(24)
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

    private var timeline: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                HStack(alignment: .top, spacing: 12) {
                    VStack(spacing: 0) {
                        ZStack {
                            Circle()
                                .fill(index == 0 ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.accentPrimary.opacity(0.22))
                                .frame(width: 30, height: 30)
                            Image(systemName: index == 0 ? "checkmark" : step.symbol)
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(index == 0 ? Color.black : AIscendTheme.Colors.accentGlow)
                        }
                        if index < steps.count - 1 {
                            Rectangle()
                                .fill(AIscendTheme.Colors.accentGlow.opacity(0.3))
                                .frame(width: 2, height: 18)
                        }
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(step.title)
                            .font(.system(size: 15, weight: .heavy, design: .rounded))
                        Text(step.detail)
                            .font(.system(size: 13, weight: .medium, design: .rounded))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.top, 5)

                    Spacer(minLength: 0)
                }
                .opacity(revealed ? 1 : 0)
                .offset(x: revealed || reduceMotion ? 0 : -16)
                .animation(
                    reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.85).delay(0.05 * Double(index)),
                    value: revealed
                )
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.white.opacity(0.05)))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color.white.opacity(0.08)))
        .accessibilityElement(children: .combine)
    }

    /// Makes it obvious the scan is free, while selling what Premium adds to it.
    private var accessCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                accessColumn(
                    title: "Free",
                    tint: AIscendTheme.Colors.success,
                    items: ["Overall score", "Potential", "Eyes + symmetry"]
                )
                accessColumn(
                    title: "Premium",
                    tint: AIscendTheme.Colors.accentAmber,
                    items: ["All 11 pages", "Every score", "Full routine"]
                )
            }
            Text("This scan is free — no subscription needed. You can unlock the full report right after it finishes.")
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.white.opacity(0.05)))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(AIscendTheme.Colors.accentAmber.opacity(0.35)))
        .accessibilityElement(children: .combine)
    }

    private func accessColumn(title: String, tint: Color, items: [String]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title.uppercased())
                .font(.system(size: 11, weight: .black, design: .rounded))
                .tracking(1.2)
                .foregroundStyle(tint)
            ForEach(items, id: \.self) { item in
                Label(item, systemImage: "checkmark")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .labelStyle(.titleAndIcon)
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(tint.opacity(0.10)))
    }

    private var liveActivityCard: some View {
        briefingCard(
            symbol: "lock.iphone",
            title: "Pinned to your Lock Screen",
            detail: liveActivitiesEnabled
                ? "Progress stays pinned to your Lock Screen and Dynamic Island until your results are ready. If iOS asks “Allow Live Activities from AIscend?”, tap Allow."
                : "Live Activities are off for AIscend, so you won’t see live progress on your Lock Screen. Turn them on in Settings.",
            status: liveActivitiesEnabled ? "On" : nil,
            actionTitle: liveActivitiesEnabled ? nil : "Settings",
            action: {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
        ) {
            miniLiveActivity
        }
    }

    private var notificationCard: some View {
        let isEnabled = notificationState == .enabled
        return briefingCard(
            symbol: "bell.badge.fill",
            title: "A ping when it’s done",
            detail: isEnabled
                ? "You’ll get a notification the moment your results are ready — or straight away if anything goes wrong."
                : "Turn on notifications so we can tell you when your scan is ready, or if it needs a retry.",
            status: isEnabled ? "On" : nil,
            actionTitle: isEnabled ? nil : (notificationState == .denied ? "Settings" : "Turn on"),
            action: onEnableNotifications
        ) { EmptyView() }
    }

    private var widgetsCard: some View {
        briefingCard(
            symbol: "square.grid.2x2.fill",
            title: "Put your score on your Home Screen",
            detail: isPremium
                ? "Add the Scan Progress and Score Trend widgets: long-press your Home Screen, tap +, search AIscend."
                : "Premium widgets show your score trend, next rescan and streak at a glance. Long-press your Home Screen, tap +, search AIscend.",
            status: isPremium ? nil : "Premium",
            actionTitle: "See widgets",
            action: { showingWidgets = true }
        ) { EmptyView() }
    }

    private func briefingCard<Extra: View>(
        symbol: String,
        title: String,
        detail: String,
        status: String?,
        actionTitle: String?,
        action: @escaping () -> Void,
        @ViewBuilder extra: () -> Extra
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: symbol)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(AIscendTheme.Colors.accentPrimary.opacity(0.2)))

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(title)
                            .font(.system(size: 16, weight: .heavy, design: .rounded))
                            .fixedSize(horizontal: false, vertical: true)
                        if let status {
                            Text(status)
                                .font(.system(size: 11, weight: .black, design: .rounded))
                                .foregroundStyle(.black)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(status == "On" ? AIscendTheme.Colors.success : AIscendTheme.Colors.accentGlow))
                        }
                    }
                    Text(detail)
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }

            extra()

            if let actionTitle {
                Button(action: action) {
                    Text(actionTitle)
                        .font(.system(size: 14, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 40)
                        .background(Capsule().fill(AIscendTheme.Colors.accentPrimary.opacity(0.35)))
                        .overlay(Capsule().stroke(AIscendTheme.Colors.accentGlow.opacity(0.4)))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.white.opacity(0.05)))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color.white.opacity(0.08)))
    }

    /// A static replica of the Lock Screen Live Activity, so people recognise it.
    private var miniLiveActivity: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("AIscend scan", systemImage: "faceid")
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                Spacer()
                Text("0:21")
                    .font(.system(size: 11, weight: .heavy, design: .rounded))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(AIscendTheme.Colors.accentPrimary))
            }
            Text("Reading facial measurements")
                .font(.system(size: 12, weight: .bold, design: .rounded))
            HStack(spacing: 4) {
                ForEach(0..<6, id: \.self) { index in
                    Capsule()
                        .fill(index <= 2 ? AnyShapeStyle(AIscendTheme.Colors.accentGlow) : AnyShapeStyle(Color.white.opacity(0.15)))
                        .frame(height: 4)
                }
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(red: 0.07, green: 0.04, blue: 0.14)))
        .accessibilityHidden(true)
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

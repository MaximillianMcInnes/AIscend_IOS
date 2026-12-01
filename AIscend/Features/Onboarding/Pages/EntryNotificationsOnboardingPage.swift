//
//  EntryNotificationsOnboardingPage.swift
//  AIscend
//

import SwiftUI
import UIKit
import UserNotifications

/// Cendi asks once, showing the two nudges they'd actually get, timed from their own day
/// (wake and bed times, or typical times until Your day has been answered). One clear yes,
/// a quiet "Not now"; iOS's own prompt follows the yes.
struct EntryNotificationsOnboardingPage: View {
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var draft: EntryOnboardingDraft
    /// Called once the user has answered (allowed, denied, or not now).
    var onDecision: () -> Void = {}
    @State private var isRequestingPermission = false
    @State private var shownBanners = 0

    var body: some View {
        EntryOnboardingPageContainer(
            title: "Can I nudge you?",
            subtitle: nil
        ) {
            VStack(spacing: 18) {
                HStack(alignment: .bottom, spacing: 10) {
                    CendiCharacter(size: 72, cue: cendiCue, expression: .attention, showsHalo: false)
                        .frame(width: 72, height: 72)
                        .accessibilityHidden(true)
                    EntryCendiMessageBubble(text: cendiLine)
                        .id(cendiLine)
                }

                lockScreen

                VStack(spacing: 6) {
                    Button(action: requestNotifications) {
                        HStack(spacing: 12) {
                            if isRequestingPermission {
                                SwiftUI.ProgressView().tint(.white)
                            } else {
                                Image(systemName: draft.notificationChoice == .allowed ? "checkmark.circle.fill" : "bell.badge.fill")
                                    .font(.system(size: 20, weight: .bold))
                            }
                            Text(primaryTitle)
                                .font(.system(size: 18, weight: .bold, design: .rounded))
                        }
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 60)
                        .background(
                            Capsule(style: .continuous)
                                .fill(EntryOnboardingStyle.primaryGradient)
                                .shadow(color: EntryOnboardingStyle.purple.opacity(0.4), radius: 24, y: 12)
                        )
                    }
                    .buttonStyle(EntryOnboardingTactileButtonStyle())
                    // Never disabled: the footer is hidden here, so this button is the way on once nudges are already allowed.
                    .disabled(isRequestingPermission)
                    .accessibilityHint(draft.notificationChoice == .denied ? "Opens Settings" : draft.notificationChoice == .allowed ? "Moves to the next step" : "iOS asks for permission next")

                    if draft.notificationChoice != .allowed {
                        Button {
                            EntryOnboardingHaptics.tap()
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                                draft.notificationChoice = .skipped
                            }
                            onDecision()
                        } label: {
                            Text("Not now")
                                .font(.system(size: 15, weight: .semibold, design: .rounded))
                                .foregroundStyle(Color.white.opacity(0.6))
                                .frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(.plain)
                    }

                    Text("Pick which ones in More › Notifications, or switch them off anytime.")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color.white.opacity(0.42))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.top, 4)
            .task {
                await refreshNotificationChoice()
            }
            .task {
                // The two nudges drop onto the lock screen one after the other.
                for count in 1...2 {
                    try? await Task.sleep(for: .seconds(reduceMotion ? 0 : (count == 1 ? 0.45 : 0.55)))
                    guard !Task.isCancelled else { return }
                    withAnimation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.74)) { shownBanners = count }
                    if !reduceMotion { EntryOnboardingHaptics.selection() }
                }
            }
        }
    }

    private var primaryTitle: String {
        switch draft.notificationChoice {
        case .allowed: "Nudges on · Continue"
        case .denied: "Turn on in Settings"
        case .skipped, nil: "Yes, nudge me"
        }
    }

    // MARK: Example from their day

    private var bedMinutes: Int { EntryRoutineTimeQuestion.bedTime.minutes(in: draft.lifestyle) }
    /// Morning nudge a quarter of an hour after waking; evening one an hour before bed.
    private var morningNudge: Int { (EntryRoutineTimeQuestion.wakeUp.minutes(in: draft.lifestyle) + 15) % 1440 }
    private var eveningNudge: Int { (bedMinutes - 60 + 1440) % 1440 }

    private static func clock(_ minutes: Int) -> String {
        let date = Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: .now) ?? .now
        return date.formatted(date: .omitted, time: .shortened)
    }

    private var banners: [(time: String, title: String, body: String)] {
        let name = EntryOnboardingNameValidator.normalized(draft.name)
        let morningTitle = name.isEmpty ? "Morning" : "Morning, \(name)"
        return [
            (Self.clock(morningNudge), morningTitle, "Your first step is ready. A few minutes, then get on with your day."),
            (Self.clock(eveningNudge), "Wind-down in an hour", "Evening steps now, so bedtime stays at \(Self.clock(bedMinutes)).")
        ]
    }

    /// A small lock screen: their morning nudge time as the clock, then the two banners.
    private var lockScreen: some View {
        let shape = RoundedRectangle(cornerRadius: 30, style: .continuous)
        return VStack(spacing: 12) {
            VStack(spacing: 0) {
                Text("EXAMPLE FROM YOUR DAY")
                    .font(.system(size: 10, weight: .black, design: .rounded))
                    .tracking(1.3)
                    .foregroundStyle(EntryOnboardingStyle.purpleSoft)
                    .padding(.bottom, 6)
                Text(Self.clock(morningNudge))
                    .font(.system(size: 54, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.92))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .padding(.top, 14)
            .accessibilityHidden(true)

            VStack(spacing: 8) {
                ForEach(Array(banners.enumerated()), id: \.offset) { index, banner in
                    bannerView(banner)
                        .opacity(index < shownBanners ? 1 : 0)
                        .offset(y: index < shownBanners ? 0 : -24)
                        .scaleEffect(index < shownBanners ? 1 : 0.94)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .background(
            shape.fill(LinearGradient(colors: [Color(hex: "2A1A55"), Color(hex: "150B2E")], startPoint: .top, endPoint: .bottom))
        )
        .overlay(
            RadialGradient(colors: [EntryOnboardingStyle.purple.opacity(0.35), .clear], center: UnitPoint(x: 0.5, y: 0.1), startRadius: 4, endRadius: 220)
                .clipShape(shape)
                .allowsHitTesting(false)
        )
        .overlay(shape.stroke(Color.white.opacity(0.1), lineWidth: 1))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Example nudges from Cendi: " + banners.map { "\($0.time), \($0.title). \($0.body)" }.joined(separator: " "))
    }

    private func bannerView(_ banner: (time: String, title: String, body: String)) -> some View {
        HStack(alignment: .top, spacing: 10) {
            CendiStill(mood: .happy, size: 28)
                .frame(width: 36, height: 36)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(EntryOnboardingStyle.purpleDeep))
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(banner.title)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Spacer(minLength: 6)
                    Text(banner.time)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.5))
                }
                Text(banner.body)
                    .font(.system(size: 13.5))
                    .foregroundStyle(.white.opacity(0.82))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white.opacity(0.1)))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 1))
    }

    private var cendiCue: CendiCue {
        switch draft.notificationChoice {
        case .allowed: CendiCue(.celebrate, then: .happiness, id: "notifications-on")
        case .denied, .skipped: CendiCue(.reassure, then: .reassurance, id: "notifications-off")
        case nil: CendiCue(.introduce(toward: CGPoint(x: 0.2, y: 0.8)), then: .attention, id: "notifications-ask")
        }
    }

    private var cendiLine: String {
        switch draft.notificationChoice {
        case .allowed: "Deal. I’ll only ping you when it actually helps."
        case .denied: "No problem. If you change your mind, it’s one switch in Settings."
        case .skipped: "All good. You can turn me on later in Settings."
        case nil: "Here’s the kind of nudge I’d send, timed to your day. Only when it helps."
        }
    }

    private func requestNotifications() {
        guard !isRequestingPermission else {
            return
        }

        // Already allowed (an earlier install or the refresh found it on): just move on.
        if draft.notificationChoice == .allowed {
            EntryOnboardingHaptics.advance()
            onDecision()
            return
        }

        if draft.notificationChoice == .denied, let settingsURL = URL(string: UIApplication.openSettingsURLString) {
            EntryOnboardingHaptics.tap()
            openURL(settingsURL)
            return
        }

        EntryOnboardingHaptics.advance()

        Task {
            await requestNotificationPermission()
        }
    }

    @MainActor
    private func refreshNotificationChoice() async {
        let settings = await notificationSettings()

        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                draft.notificationChoice = .allowed
            }
        case .denied:
            withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                draft.notificationChoice = .denied
            }
        case .notDetermined:
            break
        @unknown default:
            break
        }
    }

    @MainActor
    private func requestNotificationPermission() async {
        isRequestingPermission = true
        defer { isRequestingPermission = false }

        let settings = await notificationSettings()
        let granted: Bool

        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            granted = true
        case .denied:
            granted = false
        case .notDetermined:
            AnalyticsManager.log(.notificationPermissionPrompted, parameters: ["app_area": "onboarding"])
            granted = await askForNotificationAuthorization()
            if granted {
                AnalyticsManager.log(.notificationPermissionGranted, parameters: ["app_area": "onboarding"])
            }
        @unknown default:
            granted = false
        }

        withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
            draft.notificationChoice = granted ? .allowed : .denied
        }

        AnalyticsManager.logRaw(
            "notification_permission_after_anchor",
            parameters: [
                "has_context_anchor": draft.behavioralContext.isComplete,
                "granted": granted,
                "app_area": "onboarding"
            ]
        )

        granted ? EntryOnboardingHaptics.success() : EntryOnboardingHaptics.warning()
        onDecision()
    }

    private func notificationSettings() async -> UNNotificationSettings {
        await withCheckedContinuation { continuation in
            UNUserNotificationCenter.current().getNotificationSettings { settings in
                continuation.resume(returning: settings)
            }
        }
    }

    private func askForNotificationAuthorization() async -> Bool {
        await withCheckedContinuation { continuation in
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound]) { granted, _ in
                continuation.resume(returning: granted)
            }
        }
    }
}

#Preview {
    EntryNotificationsOnboardingPage(draft: .constant(EntryOnboardingDraft()))
        .background(Color.black)
}

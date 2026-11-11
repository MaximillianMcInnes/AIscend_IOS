//
//  EntryNotificationsOnboardingPage.swift
//  AIscend
//

import SwiftUI
import UIKit
import UserNotifications

struct EntryNotificationsOnboardingPage: View {
    @Environment(\.openURL) private var openURL
    @Binding var draft: EntryOnboardingDraft
    /// Called once the user has answered (allowed, denied, or not now).
    var onDecision: () -> Void = {}
    @State private var isRequestingPermission = false

    var body: some View {
        EntryOnboardingPageContainer(
            title: "Can I nudge you?",
            subtitle: nil
        ) {
            VStack(spacing: 22) {
                notificationVisual

                VStack(spacing: 14) {
                    Button {
                        requestNotifications()
                    } label: {
                        HStack(spacing: 14) {
                            if isRequestingPermission {
                                SwiftUI.ProgressView()
                                    .tint(.white)
                            } else {
                                Image(systemName: "bell.badge.fill")
                                    .font(.system(size: 22, weight: .bold))
                            }

                            Text(notificationButtonTitle)
                                .font(.system(size: 20, weight: .heavy, design: .rounded))

                            Spacer()
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 26)
                        .frame(maxWidth: .infinity)
                        .frame(height: 70)
                        .background(
                            RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .fill(EntryOnboardingStyle.primaryGradient)
                                .shadow(
                                    color: EntryOnboardingStyle.purple.opacity(0.36),
                                    radius: 26,
                                    x: 0,
                                    y: 14
                                )
                        )
                    }
                    .buttonStyle(EntryOnboardingTactileButtonStyle())
                    .disabled(isRequestingPermission)

                    Button {
                        EntryOnboardingHaptics.tap()
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                            draft.notificationChoice = .skipped
                        }
                        onDecision()
                    } label: {
                        Text(draft.notificationChoice == .skipped ? "Skipped for now" : "Not now")
                            .font(.system(size: 19, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 64)
                            .background(
                                RoundedRectangle(cornerRadius: 22, style: .continuous)
                                    .fill(Color.white.opacity(0.08))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 22, style: .continuous)
                                    .stroke(Color.white.opacity(draft.notificationChoice == .skipped ? 0.22 : 0.08), lineWidth: 1)
                            )
                    }
                    .buttonStyle(EntryOnboardingTactileButtonStyle())
                }
            }
            .padding(.top, 6)
            .task {
                await refreshNotificationChoice()
            }
        }
    }

    private var notificationButtonTitle: String {
        switch draft.notificationChoice {
        case .allowed:
            "Notifications on"
        case .denied:
            "Open notifications in Settings"
        case .skipped:
            "Enable instead"
        case nil:
            "Enable notifications"
        }
    }

    /// Cendi asks in their own voice, above a preview of the nudge they'd send.
    private var notificationVisual: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .bottom, spacing: 10) {
                CendiCharacter(size: 84, cue: cendiCue, expression: .attention, showsHalo: false)
                    .frame(width: 84, height: 84)
                    .accessibilityHidden(true)
                EntryCendiMessageBubble(text: cendiLine)
                    .id(cendiLine)
            }

            // What a nudge from Cendi looks like on the lock screen.
            HStack(alignment: .top, spacing: 12) {
                CendiCharacter(size: 30, expression: .happiness, showsHalo: false)
                    .frame(width: 38, height: 38)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(EntryOnboardingStyle.purpleDeep))
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text("AIscend")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(.white)
                        Spacer()
                        Text("now")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white.opacity(0.5))
                    }
                    Text("Cendi")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                    Text(notificationPreview)
                        .font(.system(size: 14))
                        .foregroundStyle(.white.opacity(0.82))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.white.opacity(0.1)))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color.white.opacity(0.12), lineWidth: 1))
            .rotation3DEffect(.degrees(4), axis: (x: 1, y: 0, z: 0))
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Example notification from Cendi: \(notificationPreview)")
        }
    }

    private var cendiCue: CendiCue {
        switch draft.notificationChoice {
        case .allowed: CendiCue(.celebrate, then: .happiness, id: "notifications-on")
        case .denied, .skipped: CendiCue(.reassure, then: .reassurance, id: "notifications-off")
        case nil: CendiCue(.introduce(toward: CGPoint(x: 0.6, y: 0.5)), then: .attention, id: "notifications-ask")
        }
    }

    private var cendiLine: String {
        switch draft.notificationChoice {
        case .allowed: "Deal. I’ll only ping you when it actually helps."
        case .denied: "No problem. If you change your mind, it’s one switch in Settings."
        case .skipped: "All good. You can turn me on later from Settings."
        case nil: draft.behavioralContext.isComplete
            ? draft.behavioralContext.notificationPrompt
            : "Want a nudge when your routine window opens? Only when it helps, and you can change it anytime."
        }
    }

    private var notificationPreview: String {
        guard draft.behavioralContext.isComplete else {
            return "Your evening window just opened. 3 minutes for your routine?"
        }
        return "\(draft.behavioralContext.opportunityTitle) Ascend is ready — 3 min"
    }

    private func requestNotifications() {
        guard !isRequestingPermission else {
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

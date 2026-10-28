//
//  ScanNotificationPrompt.swift
//  AIscend
//
//  Asks for notification permission at the start of every analysis (face
//  scan, Skin Labs, Mog Battle) until it's granted, so the "results ready"
//  alert can reach people who leave the app while it runs.
//

import SwiftUI
import UIKit
import UserNotifications

enum ScanNotificationPromptKind {
    case faceScan
    case skinLabs
    case mogBattle

    var title: String {
        switch self {
        case .faceScan: "Get pinged when your scan is done"
        case .skinLabs: "Get pinged when your skin report lands"
        case .mogBattle: "Get pinged when the verdict drops"
        }
    }

    var message: String {
        switch self {
        case .faceScan:
            "The analysis takes a moment. Turn on notifications and you can leave the app. We'll tell you the second your results are ready."
        case .skinLabs:
            "Skin Labs takes a few minutes. Turn on notifications and close the app. We'll tell you as soon as your report is ready."
        case .mogBattle:
            "Turn on notifications and you can leave the app while AIscend scores the matchup. We'll tell you who won."
        }
    }

    var symbol: String {
        switch self {
        case .faceScan: "faceid"
        case .skinLabs: "drop.fill"
        case .mogBattle: "bolt.fill"
        }
    }

    var analyticsArea: String {
        switch self {
        case .faceScan: "scan"
        case .skinLabs: "skin_labs"
        case .mogBattle: "mog_battle"
        }
    }
}

enum ScanNotificationPromptPolicy {
    /// True whenever alerts can't reach the person yet. Shown on every scan
    /// until they're on; there's no "don't ask again".
    static func shouldPrompt() async -> Bool {
        guard !ProcessInfo.processInfo.arguments.contains(where: { $0.hasPrefix("--uitest") }) else { return false }
        switch await UNUserNotificationCenter.current().notificationSettings().authorizationStatus {
        case .notDetermined, .denied:
            return true
        case .authorized, .provisional, .ephemeral:
            return false
        @unknown default:
            return false
        }
    }
}

private struct ScanNotificationPromptModifier: ViewModifier {
    let kind: ScanNotificationPromptKind
    @Binding var isPresented: Bool
    let notificationManager: NotificationManager?
    let onFinished: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isDenied = false
    @State private var isRequesting = false

    func body(content: Content) -> some View {
        content
            .overlay {
                if isPresented {
                    ScanNotificationPromptCard(
                        kind: kind,
                        isDenied: isDenied,
                        isRequesting: isRequesting,
                        onEnable: enable,
                        onDismiss: { close(event: "scan_notification_prompt_dismissed") }
                    )
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.94)))
                    .task {
                        isDenied = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied
                        AnalyticsManager.logRaw(
                            "scan_notification_prompt_shown",
                            parameters: ["app_area": kind.analyticsArea, "denied": isDenied]
                        )
                    }
                }
            }
            .animation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.86), value: isPresented)
    }

    private func enable() {
        guard !isRequesting else { return }
        if isDenied {
            if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                UIApplication.shared.open(url)
            }
            close(event: "scan_notification_prompt_open_settings")
            return
        }

        isRequesting = true
        Task { @MainActor in
            if let notificationManager {
                _ = await notificationManager.requestPermission()
            } else {
                _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound])
            }
            isRequesting = false
            close(event: "scan_notification_prompt_enable_tapped")
        }
    }

    private func close(event: String) {
        AnalyticsManager.logRaw(event, parameters: ["app_area": kind.analyticsArea])
        isPresented = false
        onFinished()
    }
}

private struct ScanNotificationPromptCard: View {
    let kind: ScanNotificationPromptKind
    let isDenied: Bool
    let isRequesting: Bool
    let onEnable: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.62)
                .ignoresSafeArea()
                .accessibilityHidden(true)

            VStack(spacing: AIscendTheme.Spacing.mediumLarge) {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: kind.symbol)
                        .font(.system(size: 26, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                        .frame(width: 62, height: 62)
                        .background(Circle().fill(AIscendTheme.Colors.accentPrimary.opacity(0.20)))
                        .overlay(Circle().stroke(AIscendTheme.Colors.accentGlow.opacity(0.25), lineWidth: 1))

                    Image(systemName: "bell.badge.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(AIscendTheme.Colors.accentPrimary))
                        .overlay(Circle().stroke(AIscendTheme.Colors.appBackground, lineWidth: 2))
                        .offset(x: 6, y: -4)
                }

                VStack(spacing: AIscendTheme.Spacing.small) {
                    Text("NOTIFICATIONS")
                        .font(.system(size: 11, weight: .black, design: .rounded))
                        .tracking(1.5)
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)

                    Text(kind.title)
                        .font(.system(size: 24, weight: .heavy, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(isDenied
                         ? "Notifications are off for AIscend. Switch them on in Settings so results can reach you when you leave the app."
                         : kind.message)
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }

                VStack(spacing: AIscendTheme.Spacing.small) {
                    Button(action: onEnable) {
                        Label(
                            isDenied ? "Open Settings" : "Turn on notifications",
                            systemImage: isDenied ? "arrow.up.right.square.fill" : "bell.badge.fill"
                        )
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(AIscendButtonStyle(variant: .primary))
                    .disabled(isRequesting)
                    .accessibilityIdentifier("scan-notification-prompt-enable")

                    Button("Not now", action: onDismiss)
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                        .accessibilityIdentifier("scan-notification-prompt-dismiss")
                }
            }
            .padding(.horizontal, AIscendTheme.Spacing.large)
            .padding(.vertical, AIscendTheme.Spacing.xLarge)
            .frame(maxWidth: 410)
            .background(
                RoundedRectangle(cornerRadius: 32, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [AIscendTheme.Colors.elevatedSurface, AIscendTheme.Colors.secondaryBackground],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 32, style: .continuous)
                            .stroke(AIscendTheme.Colors.accentGlow.opacity(0.28), lineWidth: 1)
                    )
            )
            .shadow(color: AIscendTheme.Shadow.modal, radius: 38, x: 0, y: 24)
            .padding(.horizontal, AIscendTheme.Spacing.mediumLarge)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("scan-notification-prompt")
        }
    }
}

extension View {
    /// Overlays the "turn on notifications" card while `isPresented` is true.
    /// Pass the app's `NotificationManager` when there is one so its state
    /// stays in sync; otherwise permission is requested directly.
    func scanNotificationPrompt(
        _ kind: ScanNotificationPromptKind,
        isPresented: Binding<Bool>,
        notificationManager: NotificationManager? = nil,
        onFinished: @escaping () -> Void = {}
    ) -> some View {
        modifier(
            ScanNotificationPromptModifier(
                kind: kind,
                isPresented: isPresented,
                notificationManager: notificationManager,
                onFinished: onFinished
            )
        )
    }
}

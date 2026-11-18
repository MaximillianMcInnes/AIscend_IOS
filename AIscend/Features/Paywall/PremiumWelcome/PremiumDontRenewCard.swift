//
//  PremiumDontRenewCard.swift
//  AIscend
//
//  Right after an Apple purchase: "you're in, want it to stop after this
//  period?" One tap opens Apple's own manage sheet. Never shown to web subscribers.
//

import StoreKit
import SwiftUI

struct PremiumDontRenewCard: View {
    /// Called once the user has answered (kept it, or came back from Apple's sheet).
    var onDone: () -> Void = {}

    @ObservedObject private var premium = PremiumAccessManager.shared
    @State private var snapshot: AppleSubscriptionSnapshot?
    @State private var showingManageSheet = false
    @State private var answer: Answer?

    private enum Answer { case kept, renewalOff, stillRenewing }

    var body: some View {
        if !premium.isWebSubscriber {
            card
                .task {
                    snapshot = await AppleSubscriptionSnapshot.current()
                    DontRenewPrompt.markShown()
                }
                .manageSubscriptionsSheet(isPresented: $showingManageSheet)
                .onChange(of: showingManageSheet) { _, isShowing in
                    guard !isShowing else { return }
                    Task {
                        snapshot = await AppleSubscriptionSnapshot.current()
                        let off = snapshot.map { !$0.willAutoRenew } ?? false
                        AIScendPaywallAnalytics.track("dont_renew_sheet_closed", params: ["renewal_off": off ? "true" : "false"])
                        withAnimation(.easeOut(duration: 0.2)) { answer = off ? .renewalOff : .stillRenewing }
                        onDone()
                    }
                }
        }
    }

    private var untilText: String {
        snapshot?.renewalDate.map { "until \($0.formatted(.dateTime.day().month(.wide)))" } ?? "for this billing period"
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                CendiView(mood: .happy, size: 48, showsHalo: false, isInteractive: false)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.headline.weight(.bold))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    Text(message)
                        .font(.subheadline)
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .combine)

            if answer == nil {
                HStack(spacing: AIscendTheme.Spacing.small) {
                    Button {
                        AIscendHaptics.lightTap()
                        AIScendPaywallAnalytics.track("dont_renew_tapped")
                        showingManageSheet = true
                    } label: {
                        AIscendButtonLabel(title: "Don't renew")
                    }
                    .buttonStyle(AIscendButtonStyle(variant: .secondary))
                    .accessibilityHint("Opens Apple's subscription settings")
                    .accessibilityIdentifier("dont-renew-button")

                    Button {
                        AIscendHaptics.lightTap()
                        AIScendPaywallAnalytics.track("dont_renew_kept")
                        withAnimation(.easeOut(duration: 0.2)) { answer = .kept }
                        onDone()
                    } label: {
                        AIscendButtonLabel(title: "Keep it")
                    }
                    .buttonStyle(AIscendButtonStyle(variant: .ghost))
                    .accessibilityIdentifier("dont-renew-keep")
                }
            }
        }
        .padding(AIscendTheme.Spacing.large)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(Color.white.opacity(0.12), lineWidth: 1)
        )
        .accessibilityIdentifier("dont-renew-card")
    }

    private var title: String {
        switch answer {
        case nil: "You're in \(untilText)"
        case .kept, .stillRenewing: "Premium stays on"
        case .renewalOff: "Renewal is off"
        }
    }

    private var message: String {
        switch answer {
        case nil:
            "Want it to stop after that? Turn off renewal now and you still keep Premium \(untilText)."
        case .kept, .stillRenewing:
            "With notifications on, we'll give you a heads-up 2 days before it renews. Stop it any time in Settings › Premium."
        case .renewalOff:
            "You keep Premium \(untilText). Nothing more will be charged."
        }
    }
}

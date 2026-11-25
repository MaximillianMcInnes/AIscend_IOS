//
//  ShareAIscendCard.swift
//  AIscend
//
//  "Scan with a friend" card: the mascot invites the user to share the app with the
//  download link and (when known) their referral code.
//

import SwiftUI

struct ShareAIscendCard: View {
    var source: String

    var body: some View {
        Button {
            AIscendHaptics.softImpact()
            AnalyticsManager.logRaw("share_app_tapped", parameters: ["source_screen": source])
            AIscendShareLinks.presentShareSheet(items: [AIscendShareLinks.inviteText])
        } label: {
            HStack(spacing: AIscendTheme.Spacing.medium) {
                CendiView(mood: .celebrating, size: 66, isInteractive: false)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Scan with a friend")
                        .font(.system(size: 18, weight: .black, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    Text("Send AIscend and compare your scores.")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)

                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 42, height: 42)
                    .background(
                        Circle().fill(
                            LinearGradient(
                                colors: [AIscendTheme.Colors.accentGlow, AIscendTheme.Colors.accentPrimary],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    )
            }
            .padding(AIscendTheme.Spacing.medium)
            .background(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(Color.white.opacity(0.06))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(AIscendTheme.Colors.accentGlow.opacity(0.3), lineWidth: 1)
            )
        }
        .buttonStyle(PressableScaleButtonStyle())
        .accessibilityLabel("Share AIscend with a friend")
        .accessibilityIdentifier("share-app-card-\(source)")
    }
}

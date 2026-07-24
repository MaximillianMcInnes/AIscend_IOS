//
//  ChallengeRulesView.swift
//  AIscend
//

import SwiftUI

struct ChallengeRulesView: View {
    let challenge: Challenge

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter
    }()

    var body: some View {
        DashboardGlassCard {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                HStack {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                        Text("Summer Challenge Rules")
                            .aiscendTextStyle(.sectionTitle, color: AIscendTheme.Colors.textPrimary)
                        Text("\(Self.dateFormatter.string(from: challenge.startsAt)) - \(Self.dateFormatter.string(from: challenge.endsAt))")
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                    }
                    Spacer()
                    Image(systemName: "doc.text.magnifyingglass")
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                }

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                    ForEach(challenge.rules, id: \.self) { rule in
                        HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
                            Image(systemName: "checkmark.seal.fill")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(AIscendTheme.Colors.accentGlow)
                                .padding(.top, 2)
                            Text(rule)
                                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }

                Text(ChallengeRules.rewardDisclaimer)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, AIscendTheme.Spacing.xSmall)
            }
        }
        .onAppear {
            AIScendPaywallAnalytics.track("challenge_rules_viewed")
        }
    }
}

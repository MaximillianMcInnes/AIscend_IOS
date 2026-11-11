//
//  CendiCoachCard.swift
//  AIscend
//
//  Cendi in one of his expert roles, giving a tip on a feature page: role
//  title, the tip, what it was worked out from, the published sources it
//  leans on (tap to open), and an optional "Ask Cendi why" into the AI coach.
//  Only cite sources the tip actually follows.
//

import SwiftUI

struct CendiCoachCard: View {
    let role: String
    let outfit: CendiOutfit
    let tint: Color
    let message: String
    /// What the tip was worked out from, e.g. "From today’s drink log."
    var basis: String?
    var sources: [GlowPlanSource] = []
    var onAsk: (() -> Void)?

    var body: some View {
        DashboardGlassCard(tone: .subtle) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                    CendiCharacter(size: 54, expression: .happiness, showsHalo: false, outfit: outfit)
                        .frame(width: 64, height: 64)

                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                        Text(role.uppercased())
                            .font(.system(size: 12, weight: .heavy, design: .rounded))
                            .tracking(1.4)
                            .foregroundStyle(tint)
                        Text(message)
                            .font(.system(size: 16, weight: .semibold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                        if let basis {
                            Text(basis)
                                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                        }
                    }
                }
                .accessibilityElement(children: .combine)

                if !sources.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(sources, id: \.id) { source in
                            if let url = URL(string: source.url) {
                                Link(destination: url) {
                                    Label(source.title, systemImage: "checkmark.seal.fill")
                                        .font(.system(size: 12, weight: .bold, design: .rounded))
                                        .foregroundStyle(tint)
                                        .lineLimit(1)
                                        .padding(.horizontal, 10)
                                        .frame(minHeight: 30)
                                        .background(Capsule().fill(tint.opacity(0.12)))
                                }
                                .accessibilityHint("Opens the source in Safari")
                            }
                        }
                    }
                }

                if let onAsk {
                    Button(action: onAsk) {
                        Label("Ask Cendi why", systemImage: "bubble.left.and.text.bubble.right.fill")
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(Capsule(style: .continuous).fill(tint.opacity(0.28)))
                            .overlay(Capsule(style: .continuous).stroke(tint.opacity(0.5), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

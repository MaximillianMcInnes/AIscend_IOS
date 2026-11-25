//
//  RoutineStyle.swift
//  AIscend
//
//  Shared visual rules for the three Routine tabs (Today, Plan, Tracking).
//
//  1. Surface: one card level. `routineHomeCard` (solid #1A1132, 1pt white 7%
//     hairline, radius 20) on the purple canvas. Rows inside a card are split by
//     hairlines, never by another filled tile. No gradients or glows on cards.
//  2. Emphasis: accentGlow / the primary button belong to the screen's main
//     action or a selected state. Everything else uses neutral surfaces;
//     `RoutineCompactActionStyle` is the one in-row action.
//  3. Type (Dynamic Type text styles, so larger text scales):
//     section  title3 bold     textPrimary   one per group, marked as header
//     task     body semibold   textPrimary   what a row or card is
//     value    subheadline     textSecondary its current state (9.8:1 on card)
//     metadata footnote        metadata      explanations, sources (7.5:1 on card)
//     Don't shrink text to fit; let it wrap.
//  4. Spacing: 16 inside cards, 12 between rows' parts, 24 between groups.
//  5. Mascot art lives in detail views and moments (celebrations), not in every
//     overview card.
//

import SwiftUI

enum RoutineTextRole {
    case section, task, value, metadata
}

enum RoutineStyle {
    /// Secondary explanatory text on Routine cards. Lighter than `textMuted`
    /// (5.3:1) so small text stays readable: 7.45:1 on the card, 8.3:1 on canvas.
    static let metadata = Color(hex: "A9A3C4")
    static let cardRadius = AIscendTheme.Radius.medium
}

extension View {
    func routineText(_ role: RoutineTextRole) -> some View {
        modifier(RoutineTextModifier(role: role))
    }
}

private struct RoutineTextModifier: ViewModifier {
    let role: RoutineTextRole

    func body(content: Content) -> some View {
        switch role {
        case .section:
            content
                .font(.system(.title3, design: .rounded, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .accessibilityAddTraits(.isHeader)
        case .task:
            content
                .font(.system(.body, design: .rounded, weight: .semibold))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
        case .value:
            content
                .font(.system(.subheadline, design: .rounded, weight: .medium))
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                .monospacedDigit()
        case .metadata:
            content
                .font(.footnote)
                .foregroundStyle(RoutineStyle.metadata)
        }
    }
}

/// The single in-row action (Log, Add, Connect). Tinted, not glowing; 44pt tall.
struct RoutineCompactActionStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.subheadline, design: .rounded, weight: .bold))
            .foregroundStyle(isEnabled ? AIscendTheme.Colors.textPrimary : AIscendTheme.Colors.textMuted)
            .lineLimit(1)
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background(
                Capsule().fill(AIscendTheme.Colors.accentGlow.opacity(isEnabled ? (configuration.isPressed ? 0.28 : 0.18) : 0.06))
            )
            .fixedSize()
    }
}

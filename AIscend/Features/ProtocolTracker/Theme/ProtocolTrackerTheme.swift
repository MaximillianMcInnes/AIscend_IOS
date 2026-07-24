//
//  ProtocolTrackerTheme.swift
//  AIscend
//

import SwiftUI

enum ProtocolTrackerTheme {
    static let background = AIscendTheme.Colors.appBackground
    static let backgroundSecondary = AIscendTheme.Colors.secondaryBackground
    static let card = AIscendTheme.Colors.cardGradientEnd
    static let cardElevated = AIscendTheme.Colors.cardGradientStart
    static let border = AIscendTheme.Colors.borderSubtle
    static let borderStrong = AIscendTheme.Colors.accentGlow.opacity(0.22)
    static let textPrimary = AIscendTheme.Colors.textPrimary
    static let textSecondary = AIscendTheme.Colors.textSecondary
    static let textMuted = AIscendTheme.Colors.textMuted
    static let accentBlue = AIscendTheme.Colors.accentSoft
    static let accentPurple = AIscendTheme.Colors.accentPrimary
    static let accentGlow = AIscendTheme.Colors.accentGlow
    static let accentDeep = AIscendTheme.Colors.accentDeep
    static let accentGreen = AIscendTheme.Colors.success
    static let accentRed = AIscendTheme.Colors.error
    static let warning = AIscendTheme.Colors.warning

    static let radiusSmall: CGFloat = 20
    static let radiusMedium: CGFloat = 24
    static let radiusLarge: CGFloat = 28
    static let tabBarClearance: CGFloat = 108

    static func statusColor(for status: ProtocolStatus) -> Color {
        switch status {
        case .active:
            accentGreen
        case .paused:
            warning
        case .completed:
            accentBlue
        case .archived:
            textMuted
        }
    }

    static func doseStatusColor(for status: DoseLogStatus) -> Color {
        switch status {
        case .completed:
            accentGreen
        case .missed:
            accentRed
        case .skipped:
            warning
        case .upcoming:
            accentBlue
        }
    }

    static func bloodworkStatusColor(for status: BloodworkStatus) -> Color {
        switch status {
        case .normal:
            accentGreen
        case .low, .high:
            warning
        case .flaggedForReview:
            accentRed
        }
    }
}

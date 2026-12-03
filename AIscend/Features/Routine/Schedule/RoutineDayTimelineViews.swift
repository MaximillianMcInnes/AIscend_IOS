//
//  RoutineDayTimelineViews.swift
//  AIscend
//

import SwiftUI

/// One-time card after the post-scan quiz that hands off to the skincare builder.
struct RoutineScheduleRevealCard: View {
    let lifestyle: RoutineLifestyleProfile
    let onBuildSkinCare: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    Label("Routine built", systemImage: "checkmark.seal.fill")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(RoutineAccent.mint.tint)
                    Text("Your routine now runs on your clock.")
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Morning actions start at \(lifestyle.wakeLabel), nothing lands in your \(lifestyle.workSchoolStartLabel)–\(lifestyle.workSchoolEndLabel) block, and wind-down starts before \(lifestyle.bedLabel).")
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                        .frame(width: 30, height: 30)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Dismiss")
            }

            Button(action: onBuildSkinCare) {
                AIscendButtonLabel(title: "Next: build your skincare routine", trailingSymbol: "drop.fill")
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
            .accessibilityIdentifier("routine-reveal-build-skincare")
        }
        .padding(AIscendTheme.Spacing.large)
        .background(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(RoutineAccent.mint.tint.opacity(0.08))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .stroke(RoutineAccent.mint.tint.opacity(0.35), lineWidth: 1)
        )
    }
}

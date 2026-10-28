//
//  RoutineDayTimelineViews.swift
//  AIscend
//

import SwiftUI

/// "Your day" timeline built from the user's wake, work and bed times.
struct RoutineDayTimelineCard: View {
    let lifestyle: RoutineLifestyleProfile
    let onOpenSettings: () -> Void

    @State private var isExpanded = false

    private var items: [RoutineStarterRecommendation] {
        lifestyle.starterRecommendations
    }

    private var visibleItems: [RoutineStarterRecommendation] {
        isExpanded ? items : Array(items.prefix(4))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Your day")
                        .font(.system(size: 19, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    if lifestyle.wakeMinutes != nil, lifestyle.bedMinutes != nil {
                        Text("Wake \(lifestyle.wakeLabel), bed \(lifestyle.bedLabel)")
                            .font(.system(size: 13, weight: .medium, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textSecondary)
                            .monospacedDigit()
                    }
                }

                Spacer(minLength: 0)

                Button(action: onOpenSettings) {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .frame(width: 38, height: 38)
                        .background(Circle().fill(AIscendTheme.Colors.surfaceGlass))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Schedule and sleep settings")
                .accessibilityIdentifier("routine-schedule-settings")
            }

            if items.isEmpty {
                Button(action: onOpenSettings) {
                    Label("Set your wake, work and bed times", systemImage: "clock.badge.questionmark")
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                }
                .buttonStyle(.plain)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(visibleItems.enumerated()), id: \.element.id) { index, item in
                        RoutineTimelineRow(
                            item: item,
                            isLast: index == visibleItems.count - 1
                        )
                    }
                }

                if items.count > 4 {
                    Button {
                        withAnimation(AIscendTheme.Motion.reveal) { isExpanded.toggle() }
                    } label: {
                        Text(isExpanded ? "Show less" : "Show full day (\(items.count))")
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel()
    }
}

private struct RoutineTimelineRow: View {
    let item: RoutineStarterRecommendation
    let isLast: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(item.timeLabel)
                .font(.system(size: 12, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                .frame(width: 70, alignment: .leading)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .padding(.top, 5)

            VStack(spacing: 0) {
                Image(systemName: item.symbol)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(item.accent.tint)
                    .frame(width: 28, height: 28)
                    .background(Circle().fill(item.accent.tint.opacity(0.16)))

                if !isLast {
                    Rectangle()
                        .fill(AIscendTheme.Colors.borderSubtle)
                        .frame(width: 2)
                        .frame(maxHeight: .infinity)
                }
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(item.title)
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                Text(item.detail)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.bottom, isLast ? 0 : 14)
            .padding(.top, 4)
        }
        .accessibilityElement(children: .combine)
    }
}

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

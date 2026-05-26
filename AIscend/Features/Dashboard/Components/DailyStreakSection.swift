//
//  DailyStreakSection.swift
//  AIscend
//

import SwiftUI

struct DailyStreakSection: View {
    let snapshot: StreakSnapshot
    let onOpenConsistency: () -> Void

    private var weekDays: [StreakDayModel] {
        snapshot.weeklyProgress.days
    }

    private var weeklyStatusTitle: String {
        if let reward = snapshot.weeklyProgress.claimableReward {
            return "\(reward.tier.rawValue)d ready"
        }

        if snapshot.checkedInToday {
            return "Locked"
        }

        return snapshot.freezesRemaining > 0 ? "Freeze ready" : "Open"
    }

    var body: some View {
        Button(action: onOpenConsistency) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.mediumLarge) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Weekly chain")
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .foregroundStyle(Color(hex: "4B3977"))

                    Spacer(minLength: AIscendTheme.Spacing.small)

                    Text(weeklyStatusTitle)
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.accentPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.82)
                }

                HStack(alignment: .bottom, spacing: 0) {
                    ForEach(weekDays) { day in
                        DailyStreakDayMarker(day: day)
                            .frame(maxWidth: .infinity)
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, AIscendTheme.Spacing.large)
            .padding(.top, AIscendTheme.Spacing.xLarge)
            .padding(.bottom, AIscendTheme.Spacing.large)
            .background(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(hex: "F1E8FF").opacity(0.96),
                                Color(hex: "D7C5F4").opacity(0.94),
                                Color(hex: "F6F0FF").opacity(0.92)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 28, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [
                                        Color.white.opacity(0.52),
                                        Color.clear,
                                        AIscendTheme.Colors.accentPrimary.opacity(0.12)
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .stroke(Color.white.opacity(0.42), lineWidth: 1)
            )
            .shadow(color: AIscendTheme.Colors.accentGlow.opacity(0.22), radius: 26, x: 0, y: 14)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            snapshot.checkedInToday
            ? "\(snapshot.currentStreak) day streak protected today"
            : "\(snapshot.currentStreak) day streak open today, \(snapshot.freezesRemaining) freezes remaining"
        )
    }
}

private struct DailyStreakDayMarker: View {
    let day: StreakDayModel

    private var isToday: Bool {
        day.id == DailyCheckInStore.ymd(for: .now)
    }

    var body: some View {
        VStack(spacing: AIscendTheme.Spacing.xSmall) {
            ZStack(alignment: .top) {
                Text(String(day.weekdayLabel.prefix(1)))
                    .font(.system(size: 15, weight: isToday ? .bold : .medium, design: .rounded))
                    .foregroundStyle(isToday ? Color(hex: "3F2A66") : Color(hex: "5B4C76").opacity(0.82))
                    .frame(height: 19)

                if isToday {
                    Circle()
                        .fill(AIscendTheme.Colors.accentPrimary.opacity(0.60))
                        .frame(width: 5, height: 5)
                        .offset(y: -7)
                }
            }

            marker
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private var marker: some View {
        switch day.status {
        case .completed:
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [
                                AIscendTheme.Colors.accentGlow,
                                AIscendTheme.Colors.accentPrimary
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )

                Image(systemName: "checkmark")
                    .font(.system(size: 17, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
            }
            .frame(width: 31, height: 31)
        case .protected:
            ZStack {
                Circle()
                    .fill(AIscendTheme.Colors.accentCyan.opacity(0.18))

                Image(systemName: "shield.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.accentCyan)
            }
            .frame(width: 31, height: 31)
        case .pending:
            Circle()
                .stroke(
                    AIscendTheme.Colors.accentGlow.opacity(0.9),
                    style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [7, 7])
                )
                .frame(width: 31, height: 31)
        case .future:
            Circle()
                .stroke(Color(hex: "7656BD").opacity(0.34), lineWidth: 3)
                .frame(width: 31, height: 31)
        case .missed:
            Circle()
                .stroke(Color(hex: "7656BD").opacity(0.24), lineWidth: 3)
                .overlay(
                    Image(systemName: "minus")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Color(hex: "5B4C76").opacity(0.48))
                )
                .frame(width: 31, height: 31)
        }
    }
}

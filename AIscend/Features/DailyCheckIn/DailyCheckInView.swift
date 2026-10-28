//
//  DailyCheckInView.swift
//  AIscend
//
//  Created by Codex on 4/8/26.
//

import SwiftUI
import UIKit

struct DailyCheckInView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @ObservedObject var dailyCheckInStore: DailyCheckInStore
    @ObservedObject var badgeManager: BadgeManager
    @ObservedObject var notificationManager: NotificationManager

    let isPremium: Bool
    let onComplete: () -> Void
    let onRequestPremiumFeature: (AIScendPremiumFeature, String) -> Void
    let onDismiss: () -> Void

    @State private var selectedMood: DailyCheckInMood = .lockedIn
    @State private var note: String = ""
    @State private var routineCompleted = true
    @State private var selfCareCompleted = true
    @State private var completionMessage: String?
    @State private var lastRenderedStreak = 0
    @State private var streakPulses = false

    private var snapshot: StreakSnapshot {
        dailyCheckInStore.snapshot
    }

    private var nextBadge: AIScendBadge? {
        badgeManager.nextLockedBadges.first
    }

    private var daysToMilestone: Int {
        max(snapshot.nextMilestone - snapshot.currentStreak, 0)
    }

    var body: some View {
        ZStack {
            AIscendBackdrop()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                    topBar
                    compactSummary
                    compactMoodPicker
                    compactCompletionRow
                    compactNoteField
                    submitButton
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, AIscendTheme.Spacing.mediumLarge)
                .padding(.bottom, AIscendTheme.Spacing.large)
            }
        }
        .task {
            hydrateExistingRecordIfNeeded()
            lastRenderedStreak = snapshot.currentStreak
            try? await Task.sleep(nanoseconds: 160_000_000)
            guard !Task.isCancelled else {
                return
            }
            await notificationManager.refreshAuthorizationStatus()
        }
        .onChange(of: snapshot.currentStreak) { oldValue, newValue in
            guard newValue > max(oldValue, lastRenderedStreak), !reduceMotion else {
                lastRenderedStreak = newValue
                return
            }

            lastRenderedStreak = newValue
            withAnimation(.easeOut(duration: 0.14)) {
                streakPulses = true
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
                withAnimation(.easeOut(duration: 0.18)) {
                    streakPulses = false
                }
            }
        }
        .overlay(alignment: .top) {
            if let badge = badgeManager.latestUnlockedBadge {
                DailyCheckInUnlockBanner(badge: badge)
                    .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                    .padding(.top, 92)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .preferredColorScheme(.dark)
    }

    private var topBar: some View {
        HStack {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                Text("Daily Check-In")
                    .aiscendTextStyle(.cardTitle)

                Text(snapshot.checkedInToday ? "Today is protected" : "One quick signal")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
            }

            Spacer()

            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .frame(width: 34, height: 34)
                    .background(
                        Circle()
                            .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.72))
                    )
                    .overlay(
                        Circle()
                            .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)
        }
    }

    private var compactSummary: some View {
        HStack(alignment: .center, spacing: AIscendTheme.Spacing.medium) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                Text(snapshot.checkedInToday ? "Locked for today" : "Close the loop")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)

                Text(completionMessage ?? snapshot.motivationalLine)
                    .aiscendTextStyle(.secondaryBody, color: completionMessage == nil ? AIscendTheme.Colors.textSecondary : AIscendTheme.Colors.accentGlow)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: AIscendTheme.Spacing.small)

            DailyCheckInStreakCounter(
                streakDays: snapshot.currentStreak,
                checkedInToday: snapshot.checkedInToday,
                pulses: streakPulses
            )
        }
        .padding(AIscendTheme.Spacing.mediumLarge)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceMuted.opacity(0.62))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }

    private var compactMoodPicker: some View {
        HStack(spacing: AIscendTheme.Spacing.xSmall) {
            ForEach(DailyCheckInMood.allCases) { mood in
                Button {
                    AIscendHaptics.selection()
                    withAnimation(AIscendTheme.Motion.press) {
                        selectedMood = mood
                    }
                } label: {
                    Text(mood.title)
                        .aiscendTextStyle(.caption, color: mood == selectedMood ? AIscendTheme.Colors.textPrimary : AIscendTheme.Colors.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.76)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(
                            Capsule(style: .continuous)
                                .fill(mood == selectedMood ? AIscendTheme.Colors.surfaceInteractive.opacity(0.92) : AIscendTheme.Colors.surfaceHighlight.opacity(0.44))
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .stroke(mood == selectedMood ? AIscendTheme.Colors.accentGlow.opacity(0.34) : AIscendTheme.Colors.borderSubtle, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var compactCompletionRow: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            DailyCheckInMiniToggle(
                title: "Routine",
                symbol: "checkmark.seal.fill",
                accent: .sky,
                isOn: routineCompleted
            ) {
                withAnimation(AIscendTheme.Motion.press) {
                    routineCompleted.toggle()
                }
            }

            DailyCheckInMiniToggle(
                title: "Self-care",
                symbol: "sparkles",
                accent: .mint,
                isOn: selfCareCompleted
            ) {
                withAnimation(AIscendTheme.Motion.press) {
                    selfCareCompleted.toggle()
                }
            }
        }
    }

    @ViewBuilder
    private var compactNoteField: some View {
        if isPremium {
            TextField("Optional note", text: $note, axis: .vertical)
                .aiscendReplayMask()
                .lineLimit(2...4)
                .font(.system(size: 15, weight: .regular))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .padding(AIscendTheme.Spacing.medium)
                .background(
                    RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                        .fill(AIscendTheme.Colors.fieldFill.opacity(0.86))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                        .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
                )
        } else {
            Button {
                AIscendHaptics.warning()
                onRequestPremiumFeature(.dailyRoutineAdvanced, "daily-check-in-note")
            } label: {
                HStack(spacing: AIscendTheme.Spacing.small) {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)

                    Text("Notes unlock with Premium")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)

                    Spacer(minLength: 0)
                }
                .padding(.horizontal, AIscendTheme.Spacing.medium)
                .padding(.vertical, AIscendTheme.Spacing.small)
                .background(
                    RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                        .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.40))
                )
            }
            .buttonStyle(.plain)
        }
    }

    private var submitButton: some View {
        Button(action: submitCheckIn) {
            AIscendButtonLabel(
                title: snapshot.checkedInToday ? "Update Check-In" : "Complete Check-In",
                leadingSymbol: "checkmark.circle.fill"
            )
        }
        .buttonStyle(AIscendButtonStyle(variant: .primary))
    }

    private var heroCard: some View {
        DashboardGlassCard(tone: .hero) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.mediumLarge) {
                HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                        Text(snapshot.checkedInToday ? "Today is locked" : "Close the loop")
                            .aiscendTextStyle(.sectionTitle)

                        Text(completionMessage ?? snapshot.motivationalLine)
                            .aiscendTextStyle(.secondaryBody, color: completionMessage == nil ? AIscendTheme.Colors.textSecondary : AIscendTheme.Colors.accentGlow)
                            .lineLimit(3)
                    }

                    Spacer(minLength: 0)

                    DailyCheckInStreakCounter(
                        streakDays: snapshot.currentStreak,
                        checkedInToday: snapshot.checkedInToday,
                        pulses: streakPulses
                    )
                }

                HStack(spacing: AIscendTheme.Spacing.small) {
                    CheckInMetricChip(title: "Best", value: "\(snapshot.bestStreak)d")
                    CheckInMetricChip(title: "Badges", value: "\(badgeManager.earnedCount)")
                    CheckInMetricChip(title: isPremium ? "Mode" : "Access", value: isPremium ? "Pro" : "Free")
                }

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                    HStack {
                        Text(snapshot.milestoneLabel)
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)

                        Spacer()

                        Text(daysToMilestone == 0 ? "Ready" : "\(daysToMilestone)d")
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentGlow)
                    }

                    DailyCheckInProgressBar(progress: snapshot.progressToNextMilestone)
                }

                if let nextBadge {
                    HStack(spacing: AIscendTheme.Spacing.small) {
                        Image(systemName: nextBadge.symbol)
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(nextBadge.accent.tint)

                        Text(nextBadge.title)
                            .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textPrimary)
                            .lineLimit(1)

                        Spacer(minLength: 0)

                        Text("next")
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                    }
                    .padding(.horizontal, AIscendTheme.Spacing.medium)
                    .padding(.vertical, AIscendTheme.Spacing.small)
                    .background(
                        Capsule(style: .continuous)
                            .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.70))
                    )
                    .overlay(
                        Capsule(style: .continuous)
                            .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
                    )
                }
            }
        }
    }

    private var commitmentCard: some View {
        DashboardGlassCard {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                AIscendSectionHeader(
                    eyebrow: "Today",
                    title: "Keep the proof simple",
                    subtitle: "Two clean switches are enough."
                )

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: AIscendTheme.Spacing.small) {
                        DailyCheckInToggleTile(
                            title: "Routine",
                            subtitle: "Handled",
                            symbol: "checkmark.seal.fill",
                            accent: .sky,
                            isOn: routineCompleted,
                            action: {
                                withAnimation(AIscendTheme.Motion.press) {
                                    routineCompleted.toggle()
                                }
                            }
                        )

                        DailyCheckInToggleTile(
                            title: "Self-care",
                            subtitle: "Done",
                            symbol: "sparkles",
                            accent: .mint,
                            isOn: selfCareCompleted,
                            action: {
                                withAnimation(AIscendTheme.Motion.press) {
                                    selfCareCompleted.toggle()
                                }
                            }
                        )
                    }

                    VStack(spacing: AIscendTheme.Spacing.small) {
                        DailyCheckInToggleTile(
                            title: "Routine",
                            subtitle: "Handled",
                            symbol: "checkmark.seal.fill",
                            accent: .sky,
                            isOn: routineCompleted,
                            action: {
                                withAnimation(AIscendTheme.Motion.press) {
                                    routineCompleted.toggle()
                                }
                            }
                        )

                        DailyCheckInToggleTile(
                            title: "Self-care",
                            subtitle: "Done",
                            symbol: "sparkles",
                            accent: .mint,
                            isOn: selfCareCompleted,
                            action: {
                                withAnimation(AIscendTheme.Motion.press) {
                                    selfCareCompleted.toggle()
                                }
                            }
                        )
                    }
                }

                if let existing = dailyCheckInStore.record(for: .now) {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                        Text("Today's saved status")
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentGlow)

                        Text(existing.mood.title)
                            .aiscendTextStyle(.cardTitle)

                        if !existing.note.isEmpty {
                            Text(existing.note)
                                .aiscendTextStyle(.secondaryBody)
                        }
                    }
                    .padding(AIscendTheme.Spacing.medium)
                    .background(
                        RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                            .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.68))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                            .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
                    )
                }
            }
        }
    }

    private var reflectionCard: some View {
        DashboardGlassCard {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                AIscendSectionHeader(
                    eyebrow: "Signal",
                    title: "Mood",
                    subtitle: "One tap, optional note."
                )

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: AIscendTheme.Spacing.small) {
                    ForEach(DailyCheckInMood.allCases) { mood in
                        DailyMoodRow(
                            mood: mood,
                            isSelected: mood == selectedMood,
                            action: { selectedMood = mood }
                        )
                    }
                }

                if isPremium {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                        Text("Optional note")
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)

                        TextEditor(text: $note)
                            .aiscendReplayMask()
                            .scrollContentBackground(.hidden)
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            .font(.system(size: 15, weight: .regular, design: .default))
                            .frame(minHeight: 76)
                            .padding(AIscendTheme.Spacing.small)
                            .background(
                                RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                                    .fill(AIscendTheme.Colors.fieldFill)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                                    .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
                            )
                    }
                } else {
                    DailyCheckInPremiumLockCard {
                        AIscendHaptics.warning()
                        onRequestPremiumFeature(.dailyRoutineAdvanced, "daily-check-in-note")
                    }
                }

                Button(action: submitCheckIn) {
                    AIscendButtonLabel(
                        title: snapshot.checkedInToday ? "Refresh Today's Check-In" : "Complete Daily Check-In",
                        leadingSymbol: "checkmark.circle.fill"
                    )
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
            }
        }
    }

    private var reminderCard: some View {
        Button {
            Task {
                if notificationManager.preferences.anyEnabled {
                    await notificationManager.scheduleDefaultAIScendReminders()
                } else {
                    await notificationManager.enableAllReminders()
                }
            }
        } label: {
            HStack(spacing: AIscendTheme.Spacing.medium) {
                AIscendIconOrb(symbol: "bell.badge.fill", accent: .dawn, size: 38)

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                    Text(notificationManager.preferences.anyEnabled ? "Reminders active" : "Enable reminders")
                        .aiscendTextStyle(.cardTitle)

                    Text(notificationManager.authorizationState.detail)
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                        .lineLimit(2)
                }

                Spacer(minLength: 0)

                Text(notificationManager.authorizationState.badgeTitle)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
                    .padding(.horizontal, AIscendTheme.Spacing.small)
                    .padding(.vertical, 7)
                    .background(Capsule(style: .continuous).fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.82)))
            }
            .padding(AIscendTheme.Spacing.medium)
            .aiscendPanel(.muted)
        }
        .buttonStyle(.plain)
    }

    private func hydrateExistingRecordIfNeeded() {
        guard let existing = dailyCheckInStore.record(for: .now) else {
            return
        }

        selectedMood = existing.mood
        note = existing.note
        routineCompleted = existing.routineCompleted
        selfCareCompleted = existing.selfCareCompleted
    }

    private func submitCheckIn() {
        let outcome = dailyCheckInStore.checkInToday(
            mood: selectedMood,
            note: isPremium ? note : "",
            routineCompleted: routineCompleted,
            selfCareCompleted: selfCareCompleted
        )

        badgeManager.recordDailyCheckIn(
            outcome: outcome,
            allRecords: dailyCheckInStore.recordsByDay
        )
        badgeManager.recordRoutineProgress(
            progress: routineCompleted ? 1 : 0,
            streak: outcome.snapshot.currentStreak
        )

        if outcome.wasNewCheckIn {
            AIscendHaptics.success()
            completionMessage = "Check-in complete. Your \(outcome.snapshot.currentStreak)-day streak is protected."
        } else {
            AIscendHaptics.softImpact()
            completionMessage = "Today's check-in was updated. The chain stays intact."
        }

        Task {
            let context = AIScendNotificationContext(
                currentStreak: outcome.snapshot.currentStreak,
                hasCompletedTodayRoutine: routineCompleted,
                hasLoggedWaterToday: false,
                hasTakenDailyPhoto: false,
                daysSinceLastScan: nil,
                bestOverallScore: nil,
                latestOverallScore: nil,
                routineCompletionRate: routineCompleted ? 1 : 0,
                userGoal: nil,
                missedYesterday: false,
                inactiveDayCount: 0,
                oftenCompletesAtNight: true
            )
            await notificationManager.requestPermissionAfterMeaningfulActionIfNeeded(context: context)
            if routineCompleted {
                notificationManager.cancelSameDayRoutineAndStreakNotifications()
            }
            await notificationManager.rescheduleSmartNotifications(context: context)
        }

        onComplete()
    }
}

private struct DailyMoodRow: View {
    let mood: DailyCheckInMood
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button {
            AIscendHaptics.selection()
            action()
        } label: {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                HStack(spacing: AIscendTheme.Spacing.xSmall) {
                    Circle()
                        .fill(isSelected ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.surfaceHighlight)
                        .frame(width: 10, height: 10)

                    Text(mood.title)
                        .aiscendTextStyle(.cardTitle)
                        .lineLimit(1)

                    Spacer(minLength: 0)
                }

                Text(mood.subtitle)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                    .lineLimit(2)
            }
            .padding(AIscendTheme.Spacing.medium)
            .frame(maxWidth: .infinity, minHeight: 92, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                    .fill(isSelected ? AIscendTheme.Colors.accentPrimary.opacity(0.20) : AIscendTheme.Colors.surfaceHighlight.opacity(0.72))
            )
            .overlay(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                    .stroke(isSelected ? AIscendTheme.Colors.accentGlow.opacity(0.42) : AIscendTheme.Colors.borderSubtle, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}

private struct CheckInMetricChip: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
            Text(value)
                .aiscendTextStyle(.cardTitle)

            Text(title)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
        }
        .padding(.horizontal, AIscendTheme.Spacing.medium)
        .padding(.vertical, AIscendTheme.Spacing.small)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.78))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }
}

private struct DailyCheckInStreakCounter: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let streakDays: Int
    let checkedInToday: Bool
    let pulses: Bool

    @State private var breathes = false

    private var isAtRisk: Bool {
        !checkedInToday && streakDays > 0
    }

    private var accent: Color {
        if checkedInToday {
            return AIscendTheme.Colors.success
        }

        return isAtRisk ? AIscendTheme.Colors.accentAmber : AIscendTheme.Colors.accentGlow
    }

    var body: some View {
        VStack(alignment: .trailing, spacing: 2) {
            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                accent.opacity(breathes && !reduceMotion ? 0.34 : 0.20),
                                AIscendTheme.Colors.accentDeep.opacity(0.12),
                                .clear
                            ],
                            center: .center,
                            startRadius: 6,
                            endRadius: 42
                        )
                    )
                    .frame(width: 58, height: 58)

                Image(systemName: checkedInToday ? "flame.fill" : "flame")
                    .font(.system(size: 27, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.accentAmber)
                    .opacity(0.36)

                Text("\(streakDays)")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
            }
            .scaleEffect(pulses && !reduceMotion ? 1.055 : 1)

            Text(checkedInToday ? "protected" : (isAtRisk ? "at risk" : "day streak"))
                .aiscendTextStyle(.caption, color: checkedInToday || isAtRisk ? accent : AIscendTheme.Colors.textMuted)
        }
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.9).repeatForever(autoreverses: true)) {
                breathes = true
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(streakDays) day streak")
    }
}

private struct DailyCheckInToggleTile: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let title: String
    let subtitle: String
    let symbol: String
    let accent: RoutineAccent
    let isOn: Bool
    let action: () -> Void
    @State private var checkmarkPops = false

    var body: some View {
        Button {
            if isOn {
                AIscendHaptics.selection()
            } else {
                AIscendHaptics.lightTap()
            }
            action()
        } label: {
            HStack(spacing: AIscendTheme.Spacing.medium) {
                AIscendIconOrb(symbol: symbol, accent: accent, size: 34)

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                    Text(title)
                        .aiscendTextStyle(.cardTitle)

                    Text(subtitle)
                        .aiscendTextStyle(.secondaryBody)
                }

                Spacer()

                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(isOn ? accent.tint : AIscendTheme.Colors.textMuted)
                    .scaleEffect(checkmarkPops && isOn && !reduceMotion ? 1.16 : 1)
            }
            .padding(AIscendTheme.Spacing.medium)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                    .fill(AIscendTheme.Colors.surfaceHighlight.opacity(isOn ? 0.84 : 0.66))
            )
            .overlay(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                    .stroke(isOn ? accent.tint.opacity(0.34) : AIscendTheme.Colors.borderSubtle, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .onChange(of: isOn) { _, newValue in
            guard newValue, !reduceMotion else { return }
            withAnimation(.easeOut(duration: 0.12)) {
                checkmarkPops = true
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
                withAnimation(.easeOut(duration: 0.16)) {
                    checkmarkPops = false
                }
            }
        }
    }
}

private struct DailyCheckInMiniToggle: View {
    let title: String
    let symbol: String
    let accent: RoutineAccent
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button {
            if isOn {
                AIscendHaptics.selection()
            } else {
                AIscendHaptics.lightTap()
            }
            action()
        } label: {
            HStack(spacing: AIscendTheme.Spacing.small) {
                Image(systemName: isOn ? "checkmark.circle.fill" : symbol)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(isOn ? accent.tint : AIscendTheme.Colors.textMuted)
                    .frame(width: 22)

                Text(title)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)

                Spacer(minLength: 0)
            }
            .padding(.horizontal, AIscendTheme.Spacing.medium)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                    .fill(isOn ? accent.tint.opacity(0.15) : AIscendTheme.Colors.surfaceHighlight.opacity(0.44))
            )
            .overlay(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                    .stroke(isOn ? accent.tint.opacity(0.28) : AIscendTheme.Colors.borderSubtle, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}

private struct DailyCheckInPremiumLockCard: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: AIscendTheme.Spacing.medium) {
                AIscendIconOrb(symbol: "lock.shield.fill", accent: .dawn, size: 38)

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                    Text("Premium reflection")
                        .aiscendTextStyle(.cardTitle)

                    Text("Free users can complete the daily check-in. Premium unlocks saved notes and the deeper daily signal history.")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)

                Image(systemName: "arrow.up.right")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
            }
            .padding(AIscendTheme.Spacing.medium)
            .background(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                    .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.72))
            )
            .overlay(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                    .stroke(AIscendTheme.Colors.accentGlow.opacity(0.24), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Unlock premium daily reflection")
    }
}

private struct DailyCheckInProgressBar: View {
    let progress: Double

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.84))

                Capsule(style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                AIscendTheme.Colors.accentGlow,
                                AIscendTheme.Colors.accentPrimary
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: max(proxy.size.width * progress, 18))
                    .shadow(color: AIscendTheme.Colors.accentPrimary.opacity(0.24), radius: 12, x: 0, y: 0)
            }
        }
        .frame(height: 10)
    }
}

private struct DailyCheckInUnlockBanner: View {
    let badge: AIScendBadge

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.medium) {
            AIscendIconOrb(symbol: badge.symbol, accent: badge.accent, size: 44)

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                Text("Badge unlocked")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentGlow)

                Text(badge.title)
                    .aiscendTextStyle(.cardTitle)

                Text(badge.detail)
                    .aiscendTextStyle(.secondaryBody)
                    .lineLimit(2)
            }

            Spacer(minLength: 0)
        }
        .padding(AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(Color(hex: "11151C").opacity(0.92))
                .overlay(
                    RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                        .fill(.ultraThinMaterial)
                        .opacity(0.30)
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(AIscendTheme.Colors.borderStrong, lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.32), radius: 18, x: 0, y: 10)
    }
}

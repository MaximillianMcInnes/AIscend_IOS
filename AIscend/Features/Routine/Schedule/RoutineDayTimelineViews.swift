//
//  RoutineDayTimelineViews.swift
//  AIscend
//

import SwiftUI

/// "Your day": the day split into morning, work/school and evening blocks, each holding
/// today's real steps for that block (tick or open them here) plus the schedule anchors
/// built from the user's wake, work and bed times. The block you're in is marked Now.
struct RoutineDayTimelineCard: View {
    let lifestyle: RoutineLifestyleProfile
    let summary: TodayPlanSummary
    let actions: TodayPlanActions
    let onOpenSettings: () -> Void

    static let hintSeenKey = "aiscend.routine.dayTimelineHintSeen"
    @AppStorage(Self.hintSeenKey) private var hintSeen = false
    /// Blocks the user opened or closed by hand; past blocks start folded, the rest open.
    @State private var toggled: Set<TodayPlanPeriod> = []

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            header

            if !hintSeen {
                hint
            }

            if !lifestyle.hasRequiredSchedule {
                Button(action: onOpenSettings) {
                    Label("Set your wake, work and bed times", systemImage: "clock.badge.questionmark")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                        .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
            }

            VStack(spacing: AIscendTheme.Spacing.small) {
                ForEach(TodayPlanPeriod.allCases) { period in
                    block(period)
                }
            }
        }
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel()
        .animation(AIscendTheme.Motion.reveal, value: toggled)
        .animation(AIscendTheme.Motion.reveal, value: hintSeen)
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Your day")
                    .font(.system(size: 19, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                Text(nowLine)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .monospacedDigit()
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)

            Button(action: onOpenSettings) {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(AIscendTheme.Colors.surfaceGlass).padding(3))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Schedule and sleep settings")
            .accessibilityIdentifier("routine-schedule-settings")
        }
    }

    private var nowLine: String {
        let now = "Now: \(summary.currentPeriod == .daytime ? daytimeTitle : summary.currentPeriod.title)"
        if let next = summary.nextItem {
            return "\(now) · next up: \(next.title)"
        }
        if summary.isComplete {
            return "\(now) · today's plan is done"
        }
        if lifestyle.wakeMinutes != nil, lifestyle.bedMinutes != nil {
            return "\(now) · wake \(lifestyle.wakeLabel), bed \(lifestyle.bedLabel)"
        }
        return now
    }

    private var hint: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            CendiStill(mood: .happy, size: 34)
            Text("Tap a step to start it, or its circle to tick it off.")
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                hintSeen = true
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss tip")
        }
        .padding(.leading, AIscendTheme.Spacing.small)
        .background(
            AIscendTheme.Colors.accentGlow.opacity(0.10),
            in: RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
        )
        .transition(.opacity)
    }

    // MARK: Blocks

    private var daytimeTitle: String {
        lifestyle.hasRequiredSchedule ? "Work / school" : TodayPlanPeriod.daytime.title
    }

    private func isExpanded(_ period: TodayPlanPeriod) -> Bool {
        let opensByDefault = period.sortRank >= summary.currentPeriod.sortRank
        return opensByDefault != toggled.contains(period)
    }

    private func block(_ period: TodayPlanPeriod) -> some View {
        let steps = summary.items.filter { $0.period == period }
        let stepTitles = Set(steps.map { $0.title.lowercased() })
        // Steps already in today's plan show as tickable rows; the rest stay as timing guides.
        let anchors = anchors(in: period).filter { !stepTitles.contains($0.title.lowercased()) }
        let isNow = period == summary.currentPeriod
        let expanded = isExpanded(period)

        return VStack(alignment: .leading, spacing: 0) {
            blockHeader(period, steps: steps, isNow: isNow, expanded: expanded)

            if expanded {
                VStack(spacing: 0) {
                    ForEach(steps) { item in
                        TodayTaskRow(
                            model: item.rowModel,
                            isNext: item.id == summary.nextItem?.id,
                            onCheck: { check(item) },
                            onOpen: item.isOpen ? { open(item) } : nil
                        )
                    }
                    ForEach(anchors) { anchor in
                        RoutineTimelineAnchorRow(item: anchor)
                    }
                    if steps.isEmpty, anchors.isEmpty {
                        Text(emptyLine(period))
                            .font(.system(size: 13, weight: .medium, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textMuted)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, AIscendTheme.Spacing.medium)
                            .padding(.vertical, 12)
                    }
                }
                .padding(.bottom, 6)
                .transition(.opacity)
            }
        }
        .background(
            (isNow ? AIscendTheme.Colors.accentGlow.opacity(0.07) : Color.white.opacity(0.045)),
            in: RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                .stroke(isNow ? AIscendTheme.Colors.accentGlow.opacity(0.45) : Color.white.opacity(0.055), lineWidth: 1)
        )
        .accessibilityIdentifier("routine-day-block-\(period.rawValue)")
    }

    private func blockHeader(_ period: TodayPlanPeriod, steps: [TodayStep], isNow: Bool, expanded: Bool) -> some View {
        let done = steps.filter { $0.status == .done }.count
        let title = period == .daytime ? daytimeTitle : period.title
        return Button {
            hintSeen = true
            if toggled.contains(period) { toggled.remove(period) } else { toggled.insert(period) }
            AIscendHaptics.selection()
        } label: {
            HStack(spacing: AIscendTheme.Spacing.small) {
                Image(systemName: period.symbol)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(isNow ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.textSecondary)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill((isNow ? AIscendTheme.Colors.accentGlow : Color.white).opacity(0.12)))

                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 6) {
                        Text(title)
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        if isNow {
                            Text("Now")
                                .font(.system(size: 10.5, weight: .heavy, design: .rounded))
                                .foregroundStyle(AIscendTheme.Colors.accentGlow)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(AIscendTheme.Colors.accentGlow.opacity(0.16), in: Capsule())
                        }
                    }
                    if let range = range(period) {
                        Text(range)
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textMuted)
                            .monospacedDigit()
                    }
                }

                Spacer(minLength: 0)

                if !steps.isEmpty {
                    Text(done == steps.count ? "All done" : "\(done) of \(steps.count) done")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(done == steps.count ? AIscendTheme.Colors.success : AIscendTheme.Colors.textMuted)
                        .monospacedDigit()
                        .fixedSize()
                }

                Image(systemName: "chevron.down")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                    .rotationEffect(.degrees(expanded ? 0 : -90))
            }
            .padding(.horizontal, AIscendTheme.Spacing.small)
            .frame(minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel([title, range(period), isNow ? "now" : nil, steps.isEmpty ? nil : "\(done) of \(steps.count) done"]
            .compactMap { $0 }.joined(separator: ", "))
        .accessibilityHint(expanded ? "Hides this part of the day" : "Shows this part of the day")
        .accessibilityAddTraits(.isHeader)
    }

    private func range(_ period: TodayPlanPeriod) -> String? {
        guard lifestyle.hasRequiredSchedule else { return nil }
        switch period {
        case .morning: return "\(lifestyle.wakeLabel) – \(lifestyle.workSchoolStartLabel)"
        case .daytime: return "\(lifestyle.workSchoolStartLabel) – \(lifestyle.workSchoolEndLabel)"
        case .evening: return "\(lifestyle.workSchoolEndLabel) – \(lifestyle.bedLabel)"
        }
    }

    private func emptyLine(_ period: TodayPlanPeriod) -> String {
        switch period {
        case .morning: "Nothing planned before you start. Enjoy the slow morning."
        case .daytime: lifestyle.hasRequiredSchedule
            ? "Nothing lands in your work block. That's on purpose."
            : "Nothing planned for the middle of the day."
        case .evening: lifestyle.bedMinutes != nil
            ? "A free evening. Start winding down before \(lifestyle.bedLabel)."
            : "Nothing planned for the evening."
        }
    }

    /// Which block each schedule anchor belongs to (ids come from `starterRecommendations`).
    private func anchors(in period: TodayPlanPeriod) -> [RoutineStarterRecommendation] {
        lifestyle.starterRecommendations.filter { Self.period(ofAnchor: $0.id, lifestyle: lifestyle) == period }
    }

    static func period(ofAnchor id: String, lifestyle: RoutineLifestyleProfile) -> TodayPlanPeriod {
        switch id {
        case "morning-hydration", "morning-prime": return .morning
        case "active-recovery", "evening-meal", "wind-down": return .evening
        case "workout-window":
            switch lifestyle.workoutPreference {
            case .morning: return .morning
            case .midday: return .daytime
            case .evening: return .evening
            case .flexible:
                // Mirrors suggestedWorkoutMinutes: mornings with 105+ free minutes get the workout.
                let start = (lifestyle.workSchoolStartHour ?? 0) * 60 + (lifestyle.workSchoolStartMinute ?? 0)
                return start - (lifestyle.wakeMinutes ?? start) >= 105 ? .morning : .evening
            }
        default: return .daytime
        }
    }

    // MARK: Actions

    private func check(_ item: TodayStep) {
        hintSeen = true
        if item.isOpen {
            if actions.complete(item, .checklist) {
                AIscendHaptics.success()
            } else {
                AIscendHaptics.error()
            }
        } else {
            actions.reopen(item)
            AIscendHaptics.selection()
        }
    }

    private func open(_ item: TodayStep) {
        hintSeen = true
        actions.startGuided(item)
    }
}

/// A timing guide from the user's schedule (meal, workout window, work block). Not a task.
private struct RoutineTimelineAnchorRow: View {
    let item: RoutineStarterRecommendation

    var body: some View {
        HStack(alignment: .center, spacing: AIscendTheme.Spacing.xSmall) {
            Image(systemName: item.symbol)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(item.accent.tint)
                .frame(width: 44, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                Text(item.timeLabel)
                    .font(.system(size: 11.5, weight: .medium, design: .rounded).monospacedDigit())
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 6)
        .padding(.leading, AIscendTheme.Spacing.xSmall)
        .padding(.trailing, AIscendTheme.Spacing.small)
        .accessibilityElement(children: .combine)
        .accessibilityHint("A timing guide from your schedule")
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

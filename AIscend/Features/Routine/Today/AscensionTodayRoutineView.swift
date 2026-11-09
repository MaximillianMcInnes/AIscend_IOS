//
//  AscensionTodayRoutineView.swift
//  AIscend
//
//  The primary "Routine" execution surface: a daily routine dashboard that
//  answers, at a glance, what to do next, in what order, and how far along
//  the user already is — with everything else progressively disclosed.
//

import SwiftUI

// MARK: - Period

private enum RoutinePeriod: String, CaseIterable, Identifiable {
    case morning
    case evening

    var id: String { rawValue }

    var title: String {
        switch self {
        case .morning: "Morning"
        case .evening: "Evening"
        }
    }

    var symbol: String {
        switch self {
        case .morning: "sun.max.fill"
        case .evening: "moon.stars.fill"
        }
    }

    fileprivate var window: RoutineTaskTimeWindow {
        switch self {
        case .morning: .morning
        case .evening: .evening
        }
    }

    fileprivate var skinCarePeriod: SkinCareSessionPeriod {
        switch self {
        case .morning: .morning
        case .evening: .evening
        }
    }
}

// MARK: - Root view

struct AscensionTodayRoutineView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let routine: Routine
    let nextTask: RoutineTask?
    let ascensionStreak: Int
    let weeklyQualifiedDays: Int
    /// Recorded days this week with every step done, for Cendi's progress line.
    let fullDaysThisWeek: Int
    let minimumRoutineTasks: [RoutineTask]
    let completionOutcome: RoutineCompletionOutcome?
    let maturity: RoutineMaturitySnapshot
    let presentation: RoutineTodayPresentationSnapshot
    let onDoTask: (RoutineTask) -> Void
    let onSkip: (RoutineTask) -> Void
    let onRemindLater: (RoutineTask) -> Void
    let onStartMinimumRoutine: () -> Void
    let onCheckProgress: () -> Void
    let onOpenWeeklyReview: () -> Void
    let onDismissCompletion: () -> Void
    var onOpenConsistency: () -> Void = {}
    var showsHeader = true
    /// The skin care session for the selected period, shown inside the plan.
    var skinCareAccessory: ((SkinCareSessionPeriod) -> AnyView)?

    @State private var selectedPeriod: RoutinePeriod
    @State private var expandedTaskID: String?
    @State private var cendiEvent: CendiEvent?

    init(
        routine: Routine,
        nextTask: RoutineTask?,
        ascensionStreak: Int,
        weeklyQualifiedDays: Int,
        fullDaysThisWeek: Int = 0,
        minimumRoutineTasks: [RoutineTask],
        completionOutcome: RoutineCompletionOutcome?,
        maturity: RoutineMaturitySnapshot,
        presentation: RoutineTodayPresentationSnapshot,
        onDoTask: @escaping (RoutineTask) -> Void,
        onSkip: @escaping (RoutineTask) -> Void,
        onRemindLater: @escaping (RoutineTask) -> Void,
        onStartMinimumRoutine: @escaping () -> Void,
        onCheckProgress: @escaping () -> Void,
        onOpenWeeklyReview: @escaping () -> Void,
        onDismissCompletion: @escaping () -> Void,
        onOpenConsistency: @escaping () -> Void = {},
        showsHeader: Bool = true,
        skinCareAccessory: ((SkinCareSessionPeriod) -> AnyView)? = nil
    ) {
        self.routine = routine
        self.nextTask = nextTask
        self.ascensionStreak = ascensionStreak
        self.weeklyQualifiedDays = weeklyQualifiedDays
        self.fullDaysThisWeek = fullDaysThisWeek
        self.minimumRoutineTasks = minimumRoutineTasks
        self.completionOutcome = completionOutcome
        self.maturity = maturity
        self.presentation = presentation
        self.onDoTask = onDoTask
        self.onSkip = onSkip
        self.onRemindLater = onRemindLater
        self.onStartMinimumRoutine = onStartMinimumRoutine
        self.onCheckProgress = onCheckProgress
        self.onOpenWeeklyReview = onOpenWeeklyReview
        self.onDismissCompletion = onDismissCompletion
        self.onOpenConsistency = onOpenConsistency
        self.showsHeader = showsHeader
        self.skinCareAccessory = skinCareAccessory
        _selectedPeriod = State(initialValue: Self.defaultPeriod(routine: routine))
    }

    // MARK: Derived state

    private static func defaultPeriod(routine: Routine, now: Date = .now) -> RoutinePeriod {
        switch RoutineTaskTimeWindow.current(at: now) {
        case .morning: return .morning
        case .evening: return .evening
        case .today, .flexible:
            let morningOutstanding = routine.activeTasks.contains {
                $0.timeWindow == .morning && !$0.isComplete && $0.status != .skipped
            }
            return morningOutstanding ? .morning : .evening
        }
    }

    /// Tasks for a period, in the routine's natural authored sequence (cleanser → treatment →
    /// moisturiser, etc.), including "anytime" tasks so nothing goes missing from either view.
    private func periodTasks(_ period: RoutinePeriod) -> [RoutineTask] {
        routine.activeTasks.filter {
            $0.status != .skipped && ($0.timeWindow == period.window || $0.timeWindow == .today)
        }
    }

    private func nextIncomplete(in period: RoutinePeriod) -> RoutineTask? {
        periodTasks(period).first { !$0.isComplete }
    }

    private func remainingDurationLabel(_ tasks: [RoutineTask]) -> String {
        let seconds = tasks.filter { !$0.isComplete }.reduce(0) { $0 + $1.estimatedDuration }
        guard seconds > 0 else { return "All done" }
        if seconds < 60 { return "~\(seconds) sec left" }
        return "~\(Int(ceil(Double(seconds) / 60.0))) min left"
    }

    private var minimumDuration: String {
        let seconds = minimumRoutineTasks.reduce(0) { $0 + $1.estimatedDuration }
        if seconds < 60 { return "\(max(seconds, 1)) seconds" }
        return "about \(Int(ceil(Double(seconds) / 60.0))) minutes"
    }

    private var shouldOfferMinimumRoutine: Bool {
        routine.mode == .standard
            && routine.progress < routine.schedule.fullDayCompletionThreshold
            && minimumRoutineTasks.count >= min(routine.schedule.minimumMeaningfulTaskCount, 2)
    }

    private var showsWholeDayCompleteState: Bool {
        maturity.nextBestAction.kind == .rest
            || routine.progress >= 1
            || (completionOutcome?.didCompleteRoutine == true && nextTask == nil)
    }

    private var goalInsightText: String? {
        let titles = Array(routine.goals.map(\.title).prefix(3))
        guard !titles.isEmpty else { return nil }
        if titles.count == 1 { return "Focused on \(titles[0].lowercased())." }
        let lead = titles.dropLast().map { $0.lowercased() }.joined(separator: ", ")
        return "Focused on \(lead) and \(titles.last!.lowercased())."
    }

    /// What Cendi says beside the plan, from the routine as it stands right now.
    private var cendiLine: CendiLine {
        let tasks = periodTasks(selectedPeriod)
        return CendiDialogue.routineLine(.init(
            isRestDay: maturity.nextBestAction.kind == .rest,
            totalSteps: routine.totalTaskCount,
            remainingSteps: routine.totalTaskCount - routine.completedTaskCount,
            isEvening: selectedPeriod == .evening,
            periodTotal: tasks.count,
            periodRemaining: tasks.filter { !$0.isComplete }.count,
            nextStepTitle: nextIncomplete(in: selectedPeriod)?.title,
            isReturning: maturity.recoveryState != .active,
            fullDaysThisWeek: fullDaysThisWeek
        ))
    }

    /// One reaction per confirmed completion. The big celebration only when the last
    /// step lands (and only once a day), so it never competes with a small one.
    private func reactToCompletion() {
        guard let outcome = completionOutcome, outcome.didCreateCompletion else { return }
        let level = CendiReminderSettingsStore.celebration
        guard level != .minimal else { return }
        let finishedRoutine = outcome.previousProgress < 1 && outcome.currentProgress >= 1
        let reaction: CendiReaction = level == .full && finishedRoutine && CendiCompanionStore.shared.claimRoutineCelebration()
            ? .routineComplete
            : .smallSuccess
        cendiEvent = CendiEvent(reaction, id: outcome.id)
    }

    // MARK: Body

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            if showsHeader {
                RoutineTodayHeader(
                    journeyDay: max(routine.journeyDay, 1),
                    streakDays: ascensionStreak,
                    activeDays: maturity.history.activeDays,
                    usesActiveDays: maturity.gamificationIntensity == .minimal,
                    insightText: goalInsightText,
                    onOpenInsight: onOpenWeeklyReview,
                    onOpenStreak: onOpenConsistency
                )
            }

            if maturity.recoveryState != .active {
                RoutineRecoveryBanner(
                    daysAway: maturity.recoveryState.daysAway,
                    onCheckProgress: onCheckProgress
                )
            }

            RoutineCendiRow(line: cendiLine, event: cendiEvent)

            if let completionOutcome, completionOutcome.didCreateCompletion {
                RoutineCompletionToast(
                    outcome: completionOutcome,
                    gamificationIntensity: maturity.gamificationIntensity,
                    onDismiss: onDismissCompletion
                )
                .transition(.opacity.combined(with: .move(edge: .top)))
            }

            if showsWholeDayCompleteState || maturity.nextBestAction.kind != .routineTask,
               let skinCareAccessory {
                skinCareAccessory(selectedPeriod.skinCarePeriod)
            }

            if showsWholeDayCompleteState {
                RoutineCompleteState(
                    completed: routine.completedTaskCount,
                    total: routine.totalTaskCount,
                    isRestDay: maturity.nextBestAction.kind == .rest,
                    streakDays: ascensionStreak,
                    usesMinimalCopy: maturity.gamificationIntensity == .minimal
                )
            } else if maturity.nextBestAction.kind == .routineTask {
                routineSequenceSection
            } else {
                RoutineBroaderActionCard(
                    action: maturity.nextBestAction,
                    onCheckProgress: onCheckProgress,
                    onOpenWeeklyReview: onOpenWeeklyReview
                )
            }

            if shouldOfferMinimumRoutine {
                RoutineMinimumSuggestion(
                    duration: minimumDuration,
                    taskTitles: minimumRoutineTasks.map(\.title),
                    onStart: onStartMinimumRoutine
                )
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.24), value: routine.completedTaskCount)
        .accessibilityIdentifier("routine-today-content")
        .task(id: "\(routine.id)-\(RoutineDateKey.value(for: .now))") {
            RoutineTodayAnalytics.track(.routineViewed, routine: routine)
            RoutineTodayAnalytics.track(
                .nextBestActionViewed,
                task: maturity.nextBestAction.routineTask,
                routine: routine,
                extra: [
                    "next_best_action_type": maturity.nextBestAction.kind.rawValue,
                    "selection_reason": maturity.nextBestAction.reason,
                    "habit_phase": maturity.phase.rawValue
                ]
            )
            if shouldOfferMinimumRoutine {
                RoutineTodayAnalytics.track(.minimumRoutineOffered, routine: routine)
            }
            if maturity.recoveryState != .active {
                RoutineTodayAnalytics.track(
                    .returnAfterInactivity,
                    routine: routine,
                    extra: [
                        "days_away": maturity.recoveryState.daysAway,
                        "recovery_type": maturity.recoveryState.daysAway >= 28
                            ? "baseline_refresh"
                            : "gentle_return"
                    ]
                )
            }
        }
        .onChange(of: nextTask?.id) { _, _ in
            guard let nextTask else { return }
            RoutineTodayAnalytics.track(.nextTaskViewed, task: nextTask, routine: routine)
        }
        .onChange(of: completionOutcome?.id) { _, _ in reactToCompletion() }
        .task(id: completionOutcome?.id) {
            guard completionOutcome != nil else { return }
            try? await Task.sleep(for: .seconds(2.4))
            guard !Task.isCancelled else { return }
            onDismissCompletion()
        }
    }

    // MARK: Routine sequence (period selector + progress + steps)

    private var routineSequenceSection: some View {
        let tasks = periodTasks(selectedPeriod)
        let completed = tasks.filter(\.isComplete).count
        let next = nextIncomplete(in: selectedPeriod)

        return VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            RoutinePeriodSelector(
                selection: $selectedPeriod,
                morningCount: periodTasks(.morning).count,
                morningCompleted: periodTasks(.morning).filter(\.isComplete).count,
                eveningCount: periodTasks(.evening).count,
                eveningCompleted: periodTasks(.evening).filter(\.isComplete).count
            )

            if let skinCareAccessory {
                skinCareAccessory(selectedPeriod.skinCarePeriod)
                    .id(selectedPeriod)
                    .transition(.opacity)
            }

            if tasks.isEmpty {
                RoutineEmptyPeriodRow(period: selectedPeriod)
            } else {
                RoutineProgressSummary(
                    period: selectedPeriod,
                    completed: completed,
                    total: tasks.count,
                    remainingLabel: remainingDurationLabel(tasks),
                    nextTaskTitle: next?.title,
                    onPrimaryAction: { if let next { onDoTask(next) } }
                )

                VStack(spacing: AIscendTheme.Spacing.xSmall) {
                    ForEach(Array(tasks.enumerated()), id: \.element.id) { index, task in
                        RoutineStepRow(
                            index: index + 1,
                            task: task,
                            isNext: task.id == next?.id,
                            isExpanded: expandedTaskID == task.id,
                            onToggleExpand: {
                                withAnimation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.86)) {
                                    expandedTaskID = expandedTaskID == task.id ? nil : task.id
                                }
                            },
                            onComplete: {
                                RoutineTodayAnalytics.track(.taskStarted, task: task, routine: routine)
                                onDoTask(task)
                            },
                            onSkip: { onSkip(task) },
                            onRemindLater: { onRemindLater(task) }
                        )
                        .routineTodayRowEntrance(index: index)
                    }
                }
            }
        }
    }
}

// MARK: - Header

private struct RoutineTodayHeader: View {
    let journeyDay: Int
    let streakDays: Int
    let activeDays: Int
    let usesActiveDays: Bool
    let insightText: String?
    let onOpenInsight: () -> Void
    let onOpenStreak: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("DAY \(journeyDay)")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .tracking(1.3)
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)

                    Text("Your Routine")
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                }

                Spacer(minLength: AIscendTheme.Spacing.small)

                Button(action: onOpenStreak) {
                    HStack(spacing: 5) {
                        Image(systemName: usesActiveDays ? "calendar.badge.checkmark" : "flame.fill")
                            .font(.system(size: 12, weight: .bold))
                        Text(usesActiveDays ? "\(activeDays)d" : "\(streakDays)d")
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .monospacedDigit()
                    }
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Color.white.opacity(0.07), in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Open daily streak")
            }

            if let insightText {
                Button(action: onOpenInsight) {
                    HStack(spacing: AIscendTheme.Spacing.xSmall) {
                        Text("Built for your skin")
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        Text("· \(insightText)")
                            .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(AIscendTheme.Colors.textMuted)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Built for your skin: \(insightText). Open details.")
            }
        }
    }
}

// MARK: - Period selector

private struct RoutinePeriodSelector: View {
    @Binding var selection: RoutinePeriod
    let morningCount: Int
    let morningCompleted: Int
    let eveningCount: Int
    let eveningCompleted: Int

    var body: some View {
        HStack(spacing: 6) {
            segment(.morning, completed: morningCompleted, total: morningCount)
            segment(.evening, completed: eveningCompleted, total: eveningCount)
        }
        .padding(5)
        .background(Capsule(style: .continuous).fill(Color.black.opacity(0.22)))
        .overlay(Capsule(style: .continuous).stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1))
    }

    private func segment(_ period: RoutinePeriod, completed: Int, total: Int) -> some View {
        let isSelected = selection == period
        return Button {
            guard selection != period else { return }
            AIscendHaptics.selection()
            withAnimation(.spring(response: 0.3, dampingFraction: 0.88)) {
                selection = period
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: period.symbol)
                    .font(.system(size: 12, weight: .semibold))
                Text(period.title)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                if total > 0 {
                    Text("\(completed)/\(total)")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .opacity(0.72)
                }
            }
            .foregroundStyle(isSelected ? Color.black : AIscendTheme.Colors.textSecondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 11)
            .background(
                Capsule(style: .continuous)
                    .fill(isSelected ? AnyShapeStyle(AIscendTheme.Colors.accentGlow) : AnyShapeStyle(Color.clear))
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(period.title), \(completed) of \(total) complete")
    }
}

// MARK: - Progress summary + primary CTA

private struct RoutineProgressSummary: View {
    let period: RoutinePeriod
    let completed: Int
    let total: Int
    let remainingLabel: String
    let nextTaskTitle: String?
    let onPrimaryAction: () -> Void

    private var progress: Double {
        guard total > 0 else { return 0 }
        return min(max(Double(completed) / Double(total), 0), 1)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(completed) of \(total) done")
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                Spacer()
                Text(remainingLabel)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
            }

            RoutineLinearProgressBar(progress: progress)

            if let nextTaskTitle {
                Button(action: onPrimaryAction) {
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Do next")
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .tracking(0.6)
                                .foregroundStyle(Color.black.opacity(0.6))
                            Text(nextTaskTitle)
                                .font(.system(size: 15, weight: .bold, design: .rounded))
                                .foregroundStyle(Color.black)
                                .lineLimit(1)
                        }
                        Spacer(minLength: AIscendTheme.Spacing.small)
                        Image(systemName: "arrow.right")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(Color.black)
                    }
                    .padding(.horizontal, AIscendTheme.Spacing.mediumLarge)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(AIscendTheme.Colors.accentGlow, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(PressableScaleButtonStyle(pressedScale: 0.98, pressedOpacity: 0.92))
            }
        }
        .padding(AIscendTheme.Spacing.medium)
        .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }
}

private struct RoutineLinearProgressBar: View {
    let progress: Double

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.08))
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [AIscendTheme.Colors.accentPrimary, AIscendTheme.Colors.accentGlow],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: proxy.size.width * min(max(progress, 0), 1))
            }
        }
        .frame(height: 7)
        .accessibilityHidden(true)
    }
}

private struct RoutineEmptyPeriodRow: View {
    let period: RoutinePeriod

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            Image(systemName: period.symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
            Text("Nothing scheduled for \(period.title.lowercased()) yet.")
                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
            Spacer(minLength: 0)
        }
        .padding(AIscendTheme.Spacing.medium)
        .background(Color.white.opacity(0.03), in: RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous))
    }
}

// MARK: - Step row

private struct RoutineStepRow: View {
    let index: Int
    let task: RoutineTask
    let isNext: Bool
    let isExpanded: Bool
    let onToggleExpand: () -> Void
    let onComplete: () -> Void
    let onSkip: () -> Void
    let onRemindLater: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: AIscendTheme.Spacing.medium) {
                leadingControl

                Button(action: onToggleExpand) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(task.title)
                            .font(.system(size: task.isComplete ? 14 : 15.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(task.isComplete ? AIscendTheme.Colors.textMuted : AIscendTheme.Colors.textPrimary)
                            .strikethrough(task.isComplete, color: AIscendTheme.Colors.textMuted)
                            .lineLimit(task.isComplete ? 1 : 2)

                        if !task.isComplete {
                            HStack(spacing: 6) {
                                if isNext {
                                    Text("NEXT")
                                        .font(.system(size: 10, weight: .bold, design: .rounded))
                                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                                }
                                Text(RoutineStepRow.humanize(task.category))
                                Text("·")
                                Text(task.durationLabel)
                            }
                            .font(.system(size: 11.5, weight: .medium, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textMuted)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if !task.description.isEmpty {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                        .rotationEffect(.degrees(isExpanded ? 180 : 0))
                        .opacity(task.isComplete ? 0.5 : 1)
                }

                if !task.isComplete {
                    Menu {
                        Button("Remind me later", systemImage: "clock", action: onRemindLater)
                        Button("Skip for today", systemImage: "forward", action: onSkip)
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(AIscendTheme.Colors.textMuted)
                            .frame(width: 32, height: 32)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("More options for \(task.title)")
                }
            }
            .padding(.vertical, task.isComplete ? 9 : 12)
            .padding(.horizontal, AIscendTheme.Spacing.medium)

            if isExpanded, !task.description.isEmpty {
                RoutineStepDetail(task: task, onComplete: onComplete, onSkip: onSkip, onRemindLater: onRemindLater)
                    .padding(.horizontal, AIscendTheme.Spacing.medium)
                    .padding(.bottom, AIscendTheme.Spacing.medium)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .background(
            (isNext ? AIscendTheme.Colors.accentGlow.opacity(0.07) : Color.white.opacity(task.isComplete ? 0.02 : 0.045)),
            in: RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                .stroke(isNext ? AIscendTheme.Colors.accentGlow.opacity(0.3) : Color.white.opacity(0.055), lineWidth: 1)
        )
        .accessibilityIdentifier("routine-task-\(task.id)")
    }

    @ViewBuilder
    private var leadingControl: some View {
        if task.isComplete {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(AIscendTheme.Colors.success)
                .frame(width: 30, height: 30)
        } else {
            Button(action: onComplete) {
                ZStack {
                    Circle()
                        .strokeBorder(isNext ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.borderStrong, lineWidth: 1.5)
                        .background(Circle().fill(isNext ? AIscendTheme.Colors.accentGlow.opacity(0.14) : Color.clear))
                    Text("\(index)")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(isNext ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.textMuted)
                }
                .frame(width: 40, height: 40)
            }
            .buttonStyle(.plain)
            .disabled(!task.isActionable)
            .accessibilityLabel("Mark \(task.title) complete")
        }
    }

    fileprivate static func humanize(_ raw: String) -> String {
        let spaced = raw
            .replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: "-", with: " ")
        var result = ""
        for (offset, character) in spaced.enumerated() {
            if character.isUppercase, offset != 0, !spaced[spaced.index(spaced.startIndex, offsetBy: offset - 1)].isWhitespace {
                result.append(" ")
            }
            result.append(character)
        }
        return result.capitalized
    }
}

private struct RoutineStepDetail: View {
    let task: RoutineTask
    let onComplete: () -> Void
    let onSkip: () -> Void
    let onRemindLater: () -> Void

    /// Tongue-posture tasks get the animated demo so the cue is shown, not just described.
    private var isTonguePostureTask: Bool {
        let text = "\(task.title) \(task.description)".lowercased()
        return text.contains("mewing") || text.contains("tongue")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            Text(task.description)
                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            if isTonguePostureTask {
                MewingTongueAnimationView()
                    .frame(maxWidth: 280)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, AIscendTheme.Spacing.small)
            }

            if !task.isComplete {
                HStack(spacing: AIscendTheme.Spacing.small) {
                    Button("Mark complete", action: onComplete)
                        .font(.system(size: 12.5, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)

                    Spacer()

                    Button("Remind me later", action: onRemindLater)
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)

                    Button("Skip", action: onSkip)
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                }
                .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                .buttonStyle(.plain)
            }
        }
        .padding(.top, 2)
    }
}

// MARK: - Complete / rest state

private struct RoutineCompleteState: View {
    let completed: Int
    let total: Int
    let isRestDay: Bool
    let streakDays: Int
    let usesMinimalCopy: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            Label(isRestDay ? "REST DAY" : "YOU'RE DONE FOR TODAY", systemImage: "checkmark.seal.fill")
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .tracking(1.1)
                .foregroundStyle(AIscendTheme.Colors.accentGlow)

            if !isRestDay {
                Text("\(completed) / \(total)")
                    .font(.system(size: 36, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
            }

            Text(bodyCopy)
                .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
        }
        .padding(AIscendTheme.Spacing.large)
        .background(
            LinearGradient(
                colors: [AIscendTheme.Colors.accentPrimary.opacity(0.3), Color.white.opacity(0.05)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(AIscendTheme.Colors.accentGlow.opacity(0.26), lineWidth: 1)
        )
    }

    private var bodyCopy: String {
        if isRestDay {
            return "No routine steps today. Rest is part of the system."
        }
        return usesMinimalCopy
            ? "Everything is on track. Come back tomorrow."
            : "\(streakDays) day streak · tomorrow starts fresh."
    }
}

// MARK: - Cendi

/// Cendi beside today's plan: one short line about what's next or what just got done.
/// Fixed height, so a changing line or a reaction never shifts the list below.
struct RoutineCendiRow: View {
    let line: CendiLine
    let event: CendiEvent?
    var outfit: AIscendMascot.Outfit = .none

    /// Dresses Cendi for what's next: spa band before skin care, sweatband before
    /// movement, night cap late in the evening.
    static func outfit(for next: TodayStep?, now: Date = .now) -> AIscendMascot.Outfit {
        if let next {
            if next.kind == .skinCare { return .skincare }
            if next.section == .movement { return .training }
            let text = "\(next.analyticsCategory) \(next.title)".lowercased()
            if ["workout", "training", "movement", "exercise", "gym", "walk", "run", "stretch"].contains(where: text.contains) {
                return .training
            }
        }
        let hour = Calendar.current.component(.hour, from: now)
        return hour >= 21 || hour < 4 ? .sleep : .none
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            CendiView(mood: line.mood, size: 46, outfit: outfit, event: event)
                .padding(.top, 4)

            Text(line.text)
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .lineLimit(2)
                .minimumScaleFactor(0.9)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentTransition(.opacity)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: line.text)
                .accessibilityLabel("Cendi: \(line.text)")
        }
        .frame(minHeight: 58)
        .accessibilityIdentifier("routine-cendi-row")
    }
}

// MARK: - Completion toast

private struct RoutineCompletionToast: View {
    let outcome: RoutineCompletionOutcome
    let gamificationIntensity: RoutineGamificationIntensity
    let onDismiss: () -> Void

    var body: some View {
        Button(action: onDismiss) {
            HStack(spacing: AIscendTheme.Spacing.medium) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)

                VStack(alignment: .leading, spacing: 2) {
                    Text("\(outcome.taskTitle) complete")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .lineLimit(1)
                    Text(detail)
                        .font(.system(size: 11.5, weight: .medium, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                }

                Spacer(minLength: 0)

                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
            }
            .padding(.horizontal, AIscendTheme.Spacing.medium)
            .padding(.vertical, 12)
            .background(AIscendTheme.Colors.accentPrimary.opacity(0.14), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(outcome.taskTitle) complete, \(outcome.xpAwarded) XP earned")
    }

    private var detail: String {
        let progress = "\(Int((outcome.previousProgress * 100).rounded()))% → \(Int((outcome.currentProgress * 100).rounded()))%"
        switch gamificationIntensity {
        case .high, .supportive: return "+\(outcome.xpAwarded) XP · \(progress)"
        case .restrained, .minimal: return progress
        }
    }
}

// MARK: - Recovery banner

struct RoutineRecoveryBanner: View {
    let daysAway: Int
    let onCheckProgress: () -> Void

    private var isBaselineRefresh: Bool { daysAway >= 28 }

    var body: some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
            Image(systemName: "arrow.counterclockwise.circle.fill")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(AIscendTheme.Colors.accentGlow)

            VStack(alignment: .leading, spacing: 4) {
                Text("Fresh start")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                Text(
                    isBaselineRefresh
                        ? "It's been \(daysAway) days. Let's refresh your baseline with a light routine."
                        : "Missed days stay in the past — restarting with a few useful actions."
                )
                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)

                if isBaselineRefresh {
                    Button("Take quick scan", action: onCheckProgress)
                        .font(.system(size: 12.5, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                        .buttonStyle(.plain)
                        .padding(.top, 2)
                }
            }
        }
        .padding(AIscendTheme.Spacing.medium)
        .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }
}

// MARK: - Broader next-best-action card

private struct RoutineBroaderActionCard: View {
    let action: NextBestAction
    let onCheckProgress: () -> Void
    let onOpenWeeklyReview: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            Label(eyebrow, systemImage: symbol)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .tracking(1.1)
                .foregroundStyle(AIscendTheme.Colors.accentGlow)

            Text(action.title)
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)

            Text(action.detail)
                .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)

            if action.kind == .weeklyReview {
                Button("Open weekly review", action: onOpenWeeklyReview)
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    .buttonStyle(.plain)
            } else if action.kind == .scan || action.kind == .progressReview {
                Button(action.kind == .scan ? "Check progress" : "View progress", action: onCheckProgress)
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    .buttonStyle(.plain)
            }
        }
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel(.elevated)
    }

    private var eyebrow: String {
        switch action.kind {
        case .routineTask: "NEXT UP"
        case .scan: "NEXT CHECK"
        case .weeklyReview: "WEEKLY CHECKPOINT"
        case .updateGoal: "NEXT FOCUS"
        case .progressReview: "YOUR PROGRESS"
        case .rest, .nothingRequired: "ON TRACK"
        }
    }

    private var symbol: String {
        switch action.kind {
        case .routineTask: "arrow.up.right.circle.fill"
        case .scan: "viewfinder.circle.fill"
        case .weeklyReview: "calendar.badge.checkmark"
        case .updateGoal: "scope"
        case .progressReview: "chart.line.uptrend.xyaxis"
        case .rest, .nothingRequired: "checkmark.circle.fill"
        }
    }
}

// MARK: - Minimum routine suggestion

private struct RoutineMinimumSuggestion: View {
    let duration: String
    let taskTitles: [String]
    let onStart: () -> Void

    var body: some View {
        Button(action: onStart) {
            HStack(spacing: AIscendTheme.Spacing.medium) {
                Image(systemName: "bolt.heart.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Short on time? \(duration) version")
                        .font(.system(size: 13.5, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    Text(taskTitles.joined(separator: " · "))
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                        .lineLimit(1)
                }

                Spacer(minLength: 0)

                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
            }
            .padding(AIscendTheme.Spacing.medium)
            .background(Color.white.opacity(0.035), in: RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                    .stroke(AIscendTheme.Colors.accentGlow.opacity(0.14), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}

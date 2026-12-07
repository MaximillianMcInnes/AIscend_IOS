//
//  TrackingDashboardViews.swift
//  AIscend
//
//  The Routine tab's Tracking page: Restart gently, today's actions with the
//  user's goal, the flagship sleep card, the user's chosen trackers, weekly
//  logging explained, and milestones from recorded activity.
//
//  Copy rule: these cards count actions. They never say an action changed how
//  someone looks; outcomes live in photos and scans.
//

import SwiftUI
import UIKit

// MARK: - Cendi's progress line

enum TrackingDialogue {
    /// One short line grounded in today's plan and the last 7 days.
    static func progressLine(done: Int, total: Int, activeDays: Int) -> CendiLine {
        if total == 0 {
            return CendiLine(text: "Nothing planned today. Logging water or sleep still counts.", mood: .happy)
        }
        if done >= total {
            return CendiLine(text: "All \(total) steps done today. That’s the action side covered.", mood: .proud)
        }
        if done == 0 {
            return activeDays > 0
                ? CendiLine(text: "Active on \(activeDays) of the last 7 days. One step gets today going.", mood: .curious)
                : CendiLine(text: "One step gets today going. Pick the easiest.", mood: .happy)
        }
        return CendiLine(text: "\(done) done, \(total - done) to go. Steady.", mood: .happy)
    }
}

// MARK: - Shared rows

/// One compact line on the Tracking overview: what it is, where it stands, one
/// action that's useful now. Tapping the row opens the full view.
struct TrackingSummaryRow: View {
    let symbol: String
    let tint: Color
    let title: String
    let value: String
    var detail: String?
    var actionTitle: String?
    var actionLabel: String?
    var action: (() -> Void)?
    let onOpen: () -> Void
    let identifier: String
    /// Small glanceable graphic drawn before the chevron/action (the sleep sparkline).
    var accessory: AnyView?

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            Button(action: onOpen) {
                HStack(spacing: AIscendTheme.Spacing.small) {
                    Image(systemName: symbol)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(tint)
                        .frame(width: 28)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .routineText(.task)
                        Text(value)
                            .routineText(.value)
                            .fixedSize(horizontal: false, vertical: true)
                        if let detail {
                            Text(detail)
                                .routineText(.metadata)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Spacer(minLength: 0)
                    if let accessory {
                        accessory
                    }
                    if action == nil {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(AIscendTheme.Colors.textMuted)
                            .accessibilityHidden(true)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityHint("Opens \(title)")
            .accessibilityIdentifier(identifier)

            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(RoutineCompactActionStyle())
                    .accessibilityLabel(actionLabel ?? actionTitle)
                    .accessibilityIdentifier("\(identifier)-action")
            }
        }
        .padding(.horizontal, AIscendTheme.Spacing.medium)
        .padding(.vertical, AIscendTheme.Spacing.small)
        .frame(minHeight: 60)
    }
}

/// Hairline between rows inside one grouped surface.
struct TrackingRowDivider: View {
    var body: some View {
        Rectangle()
            .fill(AIscendTheme.Colors.divider)
            .frame(height: 1)
            .padding(.leading, 56)
    }
}

// MARK: - Today

struct TrackingTodayCard: View {
    let summary: TodayPlanSummary
    let goals: [EntryOutcomeGoal]
    let activeDays: Int
    let onOpenToday: () -> Void

    var body: some View {
        let done = summary.doneCount
        let total = summary.totalCount
        let left = summary.items.filter(\.isOpen).count
        let line = TrackingDialogue.progressLine(done: done, total: total, activeDays: activeDays)

        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            HStack(alignment: .firstTextBaseline) {
                Text("Today")
                    .routineText(.task)
                Spacer(minLength: 8)
                Text(total == 0 ? "Nothing planned" : "\(done) of \(total) done")
                    .routineText(.value)
                    .lineLimit(1)
                    .fixedSize()
            }
            if total > 0 {
                SwiftUI.ProgressView(value: Double(done), total: Double(max(total, 1)))
                    .tint(AIscendTheme.Colors.accentGlow)
                    .accessibilityLabel("Today’s plan")
                    .accessibilityValue("\(done) of \(total) steps done")
            }
            Text(goals.isEmpty ? line.text : "\(line.text) Working toward: \(goals.map(\.shortTitle).joined(separator: ", ")).")
                .routineText(.metadata)
                .fixedSize(horizontal: false, vertical: true)
            if left > 0 || total == 0 {
                Button(action: onOpenToday) {
                    AIscendButtonLabel(title: total == 0 ? "See today’s plan" : "Continue today", trailingSymbol: "arrow.right")
                }
                .buttonStyle(AIscendButtonStyle(variant: .secondary))
                .accessibilityIdentifier("tracking-open-today")
            }
        }
        .routineHomeCard(padding: AIscendTheme.Spacing.medium)
        .accessibilityIdentifier("tracking-today")
    }
}

// MARK: - Sleep

/// The flagship sleep area on the Tracking page. Opens the full sleep coach;
/// logging last night happens right here.
struct SleepTrackingCard: View {
    @ObservedObject var store: SleepLogStore
    let profileWakeMinutes: Int?
    let profileBedMinutes: Int?
    let onOpenCoach: () -> Void
    /// Set on the overview: draws one summary row and opens the full card on tap.
    var onOpenDetails: (() -> Void)?

    @ObservedObject private var health = HealthDataManager.shared
    @State private var showingCheckIn = false
    @State private var cendiEvent: CendiEvent?
    @State private var now = Date()

    /// Logged nights plus tracker nights from Apple Health (on this iPhone only).
    private var nights: [SleepLogEntry] { SleepNightMerge.nights(entries: store.entries, health: health.sleepNights, now: now) }
    private var lastNight: SleepLogEntry? { SleepNightMerge.lastNight(in: nights, now: now) }
    private var progress: SleepProgress { SleepCoach.progress(entries: nights, now: now) }

    private var eveningWeekday: Int {
        Calendar.current.component(.weekday, from: now.addingTimeInterval(-4 * 3600))
    }

    var body: some View {
        Group {
            if let onOpenDetails {
                compactRow(onOpenDetails)
            } else {
                fullCard
            }
        }
        .sheet(isPresented: $showingCheckIn) {
            SleepCheckInSheet(
                store: store,
                entry: lastNight,
                suggestedBedMinutes: store.coach?.bedMinutes(eveningOf: eveningWeekday, goalMinutes: store.goalMinutes) ?? profileBedMinutes ?? 23 * 60,
                suggestedWakeMinutes: store.coach?.wakeMinutes(onWeekday: Calendar.current.component(.weekday, from: now)) ?? profileWakeMinutes ?? 7 * 60,
                healthPrefill: SleepCoach.healthPrefill(from: health.sleepNights, now: now),
                healthSourceName: health.sleepNights.first?.sourceName
            ) { saved, isNew in
                showingCheckIn = false
                if saved {
                    cendiEvent = CendiEvent(.smallSuccess)
                    AnalyticsManager.logEvent("sleep_checkin_saved", parameters: ["is_new": isNew, "source": onOpenDetails == nil ? "tracking" : "tracking_row"])
                }
            }
        }
        .task { await health.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in now = .now }
    }

    /// Reported time in bed and measured sleep stay on separate lines, each named.
    private func compactRow(_ onOpen: @escaping () -> Void) -> some View {
        let lastNight = self.lastNight
        let reported = lastNight.map {
            $0.isImported
                ? "In bed: \(SleepCoach.duration($0.timeInBedMinutes)) (\($0.sourceName ?? "Apple Health"))"
                : "Reported in bed: \(SleepCoach.duration($0.timeInBedMinutes))"
        } ?? "Last night not logged"
        let measured: String? = health.sleepLastNight.map { "Measured asleep: \(SleepCoach.duration(Int($0 / 60))) (\(health.sleepNights.first?.sourceName ?? "Apple Health"))" }
            ?? (health.isConnected ? "Measured asleep: no Apple Health data" : nil)
        return TrackingSummaryRow(
            symbol: "moon.fill",
            tint: Color(hex: "8DA2FF"),
            title: "Sleep",
            value: reported,
            detail: measured,
            actionTitle: lastNight == nil ? "Log" : nil,
            actionLabel: "Log last night",
            action: lastNight == nil ? { showingCheckIn = true } : nil,
            onOpen: onOpen,
            identifier: "tracking-sleep-row",
            accessory: AnyView(SleepSparkline(nights: SleepCoach.chartNights(entries: nights, health: health.sleepNights, now: now)))
        )
    }

    private var fullCard: some View {
        let lastNight = self.lastNight
        let progress = progress
        let line = SleepCoachDialogue.line(.init(
            now: now,
            hasSchedule: store.coach != nil,
            loggedLastNight: lastNight,
            loggedCount: progress.loggedCount,
            bedMinutes: store.coach?.bedMinutes(eveningOf: eveningWeekday, goalMinutes: store.goalMinutes),
            windDownMinutes: store.coach?.windDownMinutes(eveningOf: eveningWeekday, goalMinutes: store.goalMinutes),
            windDownDone: 0,
            windDownTotal: 0
        ))
        let next = SleepCoach.nextStep(
            progress: progress,
            goalMinutes: store.goalMinutes,
            preferences: store.coach,
            loggedToday: lastNight != nil,
            now: now
        )

        return VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(alignment: .center, spacing: AIscendTheme.Spacing.small) {
                CendiView(mood: line.mood, size: 78, outfit: .sleep, event: cendiEvent)
                VStack(alignment: .leading, spacing: 4) {
                    Text("SLEEP")
                        .aiscendTextStyle(.eyebrow, color: Color(hex: "8DA2FF"))
                    Text(line.text)
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityLabel("Cendi: \(line.text)")
                }
            }

            HStack(spacing: AIscendTheme.Spacing.small) {
                tile(
                    title: "Reported in bed",
                    value: lastNight.map { SleepCoach.duration($0.timeInBedMinutes) },
                    missing: "Not logged",
                    symbol: "bed.double.fill"
                )
                tile(
                    title: "Measured asleep",
                    value: health.sleepLastNight.map { SleepCoach.duration(Int($0 / 60)) },
                    missing: health.isConnected ? "No Health data" : "Apple Health off",
                    symbol: "applewatch"
                )
                tile(
                    title: "Suggested bed",
                    value: store.coach.map { SleepCoach.clock($0.bedMinutes(eveningOf: eveningWeekday, goalMinutes: store.goalMinutes)) },
                    missing: "No plan yet",
                    symbol: "moon.fill"
                )
            }

            weekStrip

            VStack(alignment: .leading, spacing: 6) {
                Label("One next step", systemImage: "arrow.turn.down.right")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                Text(next.text)
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                SleepSourceLinks(ids: next.sourceIDs)
            }

            HStack(spacing: AIscendTheme.Spacing.small) {
                if next.action == .logNight || lastNight == nil {
                    Button { showingCheckIn = true } label: {
                        AIscendButtonLabel(title: lastNight == nil ? "Log last night" : "Edit last night", leadingSymbol: "sunrise.fill")
                    }
                    .buttonStyle(AIscendButtonStyle(variant: .primary))
                    .accessibilityIdentifier("tracking-sleep-log")
                }
                Button(action: onOpenCoach) {
                    AIscendButtonLabel(title: store.coach == nil ? "Plan my sleep" : "Sleep coach", trailingSymbol: "arrow.right")
                }
                .buttonStyle(AIscendButtonStyle(variant: .secondary))
                .accessibilityIdentifier("tracking-sleep-open")
            }

            Text("Logged times are time in bed you report. Only Apple Health shows measured sleep.")
                .routineText(.metadata)
                .fixedSize(horizontal: false, vertical: true)
        }
        .routineHomeCard(padding: AIscendTheme.Spacing.mediumLarge)
        .accessibilityIdentifier("tracking-sleep")
    }

    /// Last 7 mornings; nights not logged are drawn as empty outlines, never as zero.
    private var weekStrip: some View {
        let days = store.trend(days: 7, now: now)
        let maxMinutes = Double(max(days.compactMap(\.minutes).max() ?? 0, store.goalMinutes, 1))
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .bottom, spacing: 6) {
                ForEach(days, id: \.dayKey) { day in
                    VStack(spacing: 4) {
                        ZStack(alignment: .bottom) {
                            RoundedRectangle(cornerRadius: 5)
                                .stroke(Color.white.opacity(0.15), style: StrokeStyle(lineWidth: 1, dash: day.minutes == nil ? [3, 3] : []))
                            if let minutes = day.minutes {
                                RoundedRectangle(cornerRadius: 5)
                                    .fill(Color(hex: "8DA2FF"))
                                    .frame(height: 54 * CGFloat(Double(minutes) / maxMinutes))
                            }
                        }
                        .frame(height: 54)
                        Text(Self.weekdayLetter(day.dayKey))
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textMuted)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Self.weekdayName(day.dayKey))
                    .accessibilityValue(day.minutes.map { "\(SleepCoach.duration($0)) in bed" } ?? "Not logged")
                }
            }
            Text("\(days.filter { $0.minutes != nil }.count) of 7 mornings logged. Dashed days weren’t logged; they don’t count against you.")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private static func date(_ key: String) -> Date? {
        let formatter = DateFormatter()
        formatter.calendar = Calendar.current
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.date(from: key)
    }

    private static func weekdayLetter(_ key: String) -> String {
        date(key)?.formatted(.dateTime.weekday(.narrow)) ?? ""
    }

    private static func weekdayName(_ key: String) -> String {
        date(key)?.formatted(.dateTime.weekday(.wide)) ?? key
    }

    private func tile(title: String, value: String?, missing: String, symbol: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Color(hex: "8DA2FF"))
            Text(value ?? missing)
                .font(.system(size: value == nil ? 12 : 17, weight: value == nil ? .semibold : .heavy, design: .rounded))
                .foregroundStyle(value == nil ? AIscendTheme.Colors.textMuted : AIscendTheme.Colors.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .monospacedDigit()
            Text(title)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                .lineLimit(2)
                .minimumScaleFactor(0.85)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// 14 mornings of logged time in bed as a tiny line. Unlogged mornings break the
/// line instead of dropping to zero; a lone night is a dot.
struct SleepSparkline: View {
    let nights: [SleepCoach.ChartNight]

    var body: some View {
        let logged = nights.compactMap(\.inBedMinutes)
        if logged.count >= 2 {
            Canvas { context, size in
                let low = Double(logged.min() ?? 0) - 30
                let high = Double(logged.max() ?? 0) + 30
                let step = size.width / CGFloat(max(nights.count - 1, 1))
                func point(_ index: Int, _ minutes: Int) -> CGPoint {
                    CGPoint(x: CGFloat(index) * step, y: size.height * (1 - CGFloat((Double(minutes) - low) / (high - low))))
                }
                var path = Path()
                var previousLogged = false
                for (index, night) in nights.enumerated() {
                    guard let minutes = night.inBedMinutes else { previousLogged = false; continue }
                    let p = point(index, minutes)
                    if previousLogged { path.addLine(to: p) } else { path.move(to: p) }
                    context.fill(Path(ellipseIn: CGRect(x: p.x - 1.5, y: p.y - 1.5, width: 3, height: 3)), with: .color(Color(hex: "8DA2FF")))
                    previousLogged = true
                }
                context.stroke(path, with: .color(Color(hex: "8DA2FF")), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
            }
            .frame(width: 64, height: 26)
            .accessibilityElement()
            .accessibilityLabel("Time in bed, last \(nights.count) mornings")
            .accessibilityValue("\(logged.count) logged, average \(SleepCoach.duration(logged.reduce(0, +) / logged.count))")
        }
    }
}

/// Small source chips placed right beside the advice they support.
struct SleepSourceLinks: View {
    let ids: [String]

    var body: some View {
        let sources = SleepAdviceSource.with(ids: ids)
        if !sources.isEmpty {
            HStack(spacing: 6) {
                ForEach(sources) { source in
                    Link(destination: source.url) {
                        Label(source.publisher, systemImage: "link")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.accentGlow)
                            .padding(.horizontal, 10)
                            .frame(minHeight: 32)
                            .background(Capsule().fill(Color.white.opacity(0.07)))
                    }
                    .accessibilityLabel("Source: \(source.publisher), \(source.title)")
                    .accessibilityHint("Opens in Safari")
                }
            }
        }
    }
}

// MARK: - Trackers

/// Choose which trackers show and drag to reorder. Each row also offers
/// "Move up / Move down" to VoiceOver, so reordering doesn't need a drag.
struct TrackerLayoutSheet: View {
    @Binding var stored: String
    @Environment(\.dismiss) private var dismiss

    private var layout: TrackerLayout { TrackerLayout(stored: stored) }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(layout.visible) { kind in
                        row(kind, isVisible: true)
                            .accessibilityAction(named: "Move up") { move(kind, by: -1) }
                            .accessibilityAction(named: "Move down") { move(kind, by: 1) }
                    }
                    .onMove { source, destination in
                        var updated = layout
                        updated.move(fromOffsets: source, toOffset: destination)
                        stored = updated.stored
                    }
                } header: {
                    Text("Shown, in this order")
                } footer: {
                    Text("Drag the handles to reorder.")
                }

                if !layout.hidden.isEmpty {
                    Section("Hidden") {
                        ForEach(layout.hidden) { kind in
                            row(kind, isVisible: false)
                        }
                    }
                }

                Section {
                    Button("Reset to default") { stored = TrackerLayout.default.stored }
                } footer: {
                    Text("Sleep is always shown. Gym logging isn’t built yet, so it isn’t offered here.")
                }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Add or edit trackers")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func row(_ kind: TrackerKind, isVisible: Bool) -> some View {
        Toggle(isOn: Binding(
            get: { isVisible },
            set: { newValue in
                var updated = layout
                updated.setVisible(kind, newValue)
                stored = updated.stored
            }
        )) {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text(kind.title)
                    Text(kind.detail).font(.caption).foregroundStyle(.secondary)
                }
            } icon: {
                Image(systemName: kind.symbol)
            }
        }
    }

    private func move(_ kind: TrackerKind, by offset: Int) {
        var updated = layout
        guard let index = updated.visible.firstIndex(of: kind) else { return }
        let target = index + offset
        guard updated.visible.indices.contains(target) else { return }
        updated.move(fromOffsets: IndexSet(integer: index), toOffset: offset > 0 ? target + 1 : target)
        stored = updated.stored
    }
}

// MARK: - Weekly consistency

struct TrackingWeekCard: View {
    let days: [RoutineWeekDayProgress]
    let routineActiveDays: Int
    let routineStepsDone: Int
    /// Tracker title and days with at least one record in the last 7.
    let trackerDays: [TrackingConsistency.TrackerDays]

    @State private var showsHow = false

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            RoutineHomeSectionTitle(title: "Weekly consistency", detail: "\(routineActiveDays) of 7 days")
            RoutineWeekProgressStrip(days: days)

            VStack(alignment: .leading, spacing: 6) {
                ForEach(trackerDays) { tracker in
                    HStack {
                        Text(tracker.title)
                            .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                        Spacer()
                        Text("logged \(tracker.days) of 7 days")
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            .monospacedDigit()
                    }
                    .accessibilityElement(children: .combine)
                }
            }

            DisclosureGroup(isExpanded: $showsHow) {
                Text("A day counts toward consistency when at least one step from your plan was done on it, over the last 7 days including today. You did \(routineStepsDone) \(routineStepsDone == 1 ? "step" : "steps") across \(routineActiveDays) \(routineActiveDays == 1 ? "day" : "days"). The rings show the share of each day’s plan you finished; this week’s strip runs Monday to Sunday. Trackers count days with at least one entry. Days with nothing recorded are gaps, not failures, and logging measures what you did, not results.")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 6)
            } label: {
                Text("How this is counted")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
            }
            .tint(AIscendTheme.Colors.accentGlow)
        }
        .routineHomeCard(padding: AIscendTheme.Spacing.mediumLarge)
        .accessibilityIdentifier("tracking-week")
    }
}

// MARK: - Progress overview

/// One card, three separate counts: routine steps, logged activity, rewards.
/// They measure different things, so they're never added into one score.
struct TrackingProgressOverviewCard: View {
    let routineActiveDays: Int
    let routineStepsDone: Int
    let trackerDays: [TrackingConsistency.TrackerDays]
    let level: Int
    let milestonesEarned: Int
    let celebrating: TrackingMilestone?
    let onDismissCelebration: () -> Void
    let onOpenProgress: () -> Void
    let onOpenRewards: () -> Void

    private var isEmpty: Bool {
        routineStepsDone == 0 && trackerDays.allSatisfy { $0.days == 0 } && milestonesEarned == 0
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            HStack {
                Text("Progress").routineText(.section)
                Spacer()
                Button("Details", action: onOpenProgress)
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    .frame(minHeight: 44)
                    .accessibilityLabel("Progress details")
                    .accessibilityIdentifier("tracking-progress-details")
            }

            if isEmpty {
                // The one zero-data message for this whole area.
                Text("Nothing recorded in the last 7 days yet. These fill in from steps you tick and things you log. Nothing here is locked.")
                    .routineText(.metadata)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("tracking-progress-empty")
            }

            if let celebrating {
                HStack(spacing: AIscendTheme.Spacing.small) {
                    Image(systemName: celebrating.symbol)
                        .foregroundStyle(AIscendTheme.Colors.accentAmber)
                        .accessibilityHidden(true)
                    Text("New milestone: \(celebrating.title)")
                        .routineText(.task)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Button("Nice", action: onDismissCelebration)
                        .buttonStyle(RoutineCompactActionStyle())
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("tracking-progress-celebration")
            }

            VStack(spacing: 0) {
                TrackingSummaryRow(
                    symbol: "checklist",
                    tint: AIscendTheme.Colors.accentGlow,
                    title: "Routine",
                    value: routineStepsDone == 0 ? "No steps in the last 7 days" : "Active \(routineActiveDays) of the last 7 days",
                    detail: routineStepsDone == 0 ? nil : "\(routineStepsDone) plan \(routineStepsDone == 1 ? "step" : "steps") done",
                    onOpen: onOpenProgress,
                    identifier: "tracking-progress-routine"
                )
                TrackingRowDivider()
                TrackingSummaryRow(
                    symbol: "square.and.pencil",
                    tint: AIscendTheme.Colors.accentCyan,
                    title: "Logged activity",
                    value: trackerDays.map { "\($0.title) \($0.days)/7" }.joined(separator: " · "),
                    detail: "Days with at least one entry",
                    onOpen: onOpenProgress,
                    identifier: "tracking-progress-logged"
                )
                TrackingRowDivider()
                TrackingSummaryRow(
                    symbol: "rosette",
                    tint: AIscendTheme.Colors.accentAmber,
                    title: "Rewards",
                    value: "Level \(level) · \(milestonesEarned) \(milestonesEarned == 1 ? "milestone" : "milestones")",
                    detail: "XP, badges, streaks and milestones",
                    onOpen: onOpenRewards,
                    identifier: "tracking-progress-rewards"
                )
            }
            .padding(.horizontal, -AIscendTheme.Spacing.medium)
        }
        .routineHomeCard(padding: AIscendTheme.Spacing.medium)
        .accessibilityIdentifier("tracking-progress-overview")
    }
}

// MARK: - Milestones

struct TrackingMilestonesCard: View {
    let reached: [TrackingMilestone]
    let upcoming: [TrackingMilestones.Upcoming]
    let celebrating: TrackingMilestone?
    let onDismissCelebration: () -> Void

    @AppStorage("aiscend.tracking.celebrationAnimations") private var animationsEnabled = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var sparkle = false

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            RoutineHomeSectionTitle(title: "Milestones", detail: reached.isEmpty ? nil : "\(reached.count) earned so far")

            if let celebrating {
                celebration(celebrating)
            }

            if reached.isEmpty && upcoming.isEmpty {
                Text("Milestones come from things you log: steps done, nights logged, water targets reached.")
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !reached.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(reached.reversed()) { milestone in
                            Label(milestone.title, systemImage: milestone.symbol)
                                .font(.system(size: 13, weight: .bold, design: .rounded))
                                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                                .lineLimit(1)
                                .padding(.horizontal, 12)
                                .frame(minHeight: 36)
                                .background(Capsule().fill(AIscendTheme.Colors.accentGlow.opacity(0.16)))
                        }
                    }
                }
            }

            ForEach(upcoming) { item in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Next: \(item.milestone.title)")
                            .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                        Spacer()
                        Text("\(item.current)/\(item.milestone.threshold)")
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            .monospacedDigit()
                    }
                    SwiftUI.ProgressView(value: Double(item.current), total: Double(item.milestone.threshold))
                        .tint(AIscendTheme.Colors.accentGlow)
                }
                .accessibilityElement(children: .combine)
            }

            Toggle("Celebration animations", isOn: $animationsEnabled)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
                .tint(AIscendTheme.Colors.accentGlow)
        }
        .routineHomeCard(padding: AIscendTheme.Spacing.mediumLarge)
        .accessibilityIdentifier("tracking-milestones")
    }

    private var animates: Bool { animationsEnabled && !reduceMotion }

    private func celebration(_ milestone: TrackingMilestone) -> some View {
        HStack(alignment: .center, spacing: AIscendTheme.Spacing.small) {
            ZStack {
                if animates {
                    ForEach(0..<6, id: \.self) { index in
                        Image(systemName: "sparkle")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(AIscendTheme.Colors.accentAmber)
                            .offset(
                                x: cos(Double(index) * .pi / 3) * (sparkle ? 44 : 18),
                                y: sin(Double(index) * .pi / 3) * (sparkle ? 44 : 18)
                            )
                            .opacity(sparkle ? 0 : 1)
                    }
                }
                CendiView(
                    mood: milestone.mood,
                    size: 70,
                    role: milestone.area.cendiRole,
                    event: animates ? CendiEvent(milestone.reaction, id: milestone.id) : nil,
                    isInteractive: false
                )
            }
            .frame(width: 90, height: 90)
            VStack(alignment: .leading, spacing: 4) {
                Text(milestone.title)
                    .font(.system(size: 17, weight: .heavy, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                Text(milestone.detail)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Nice", action: onDismissCelebration)
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    .frame(minHeight: 44)
            }
        }
        .padding(AIscendTheme.Spacing.small)
        .background(AIscendTheme.Colors.accentGlow.opacity(0.1), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Milestone: \(milestone.title). \(milestone.detail)")
        .onAppear {
            guard animates else { return }
            sparkle = false
            withAnimation(.easeOut(duration: 1.1)) { sparkle = true }
        }
    }
}

// MARK: - Restart gently

struct RestartGentlyCard: View {
    let daysAway: Int
    let onStart: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(alignment: .center, spacing: 10) {
                CendiView(mood: .happy, size: 64, event: CendiEvent(.welcomeBack, id: "restart-gently"), isInteractive: false)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Welcome back")
                        .routineText(.section)
                    Text(daysAway > 0
                         ? "Good to see you. Your history is all still here. Two minutes to pick up where it makes sense."
                         : "Good to see you. Your history is all still here. Let’s pick one useful thing.")
                        .routineText(.value)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Button(action: onStart) {
                AIscendButtonLabel(title: "Restart gently", trailingSymbol: "arrow.right")
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
            .accessibilityIdentifier("tracking-restart-gently")
        }
        .routineHomeCard(padding: AIscendTheme.Spacing.mediumLarge)
    }
}

struct RestartGentlyChoice: Identifiable, Equatable {
    let id: String
    let title: String
    let detail: String
    let symbol: String
}

/// Review goals, adjust the plan, choose one useful action. Nothing here deletes
/// history or mentions how many days were missed.
struct RestartGentlySheet: View {
    let historyLine: String
    let initialFocus: EntryOutcomeGoal?
    let initialShortVersion: Bool
    let choices: [RestartGentlyChoice]
    let lifestyle: RoutineLifestyleProfile
    let onSaveSchedule: (RoutineLifestyleProfile) -> Void
    /// focus, short version, chosen action id.
    let onFinish: (EntryOutcomeGoal?, Bool, String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var step = 0
    @State private var focus: EntryOutcomeGoal?
    @State private var shortVersion = false
    @State private var choiceID: String?
    @State private var showingSchedule = false

    var body: some View {
        NavigationStack {
            ZStack {
                AIscendBackdrop().ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                        HStack(alignment: .center, spacing: 10) {
                            CendiView(mood: step == 3 ? .proud : .happy, size: 72, event: CendiEvent(.encourage, id: "restart-\(step)"))
                            CendiBubble(text: bubble)
                        }
                        Text("Step \(step + 1) of 4")
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                        content
                    }
                    .padding(AIscendTheme.Spacing.screenInset)
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button(step == 3 ? "Do this now" : "Next") { advance() }
                    .buttonStyle(AIscendButtonStyle(variant: .primary))
                    .disabled(step == 3 && choiceID == nil)
                    .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                    .padding(.bottom, AIscendTheme.Spacing.small)
                    .accessibilityIdentifier("restart-gently-next")
            }
            .navigationTitle("Restart gently")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Not now") { dismiss() } }
                if step > 0 {
                    ToolbarItem(placement: .topBarTrailing) { Button("Back") { step -= 1 } }
                }
            }
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showingSchedule) {
            RoutineScheduleSettingsSheet(lifestyle: lifestyle, onSave: onSaveSchedule)
        }
        .onAppear {
            focus = initialFocus
            shortVersion = initialShortVersion
        }
    }

    private var bubble: String {
        switch step {
        case 0: "Breaks happen. Nothing was lost, and nothing needs catching up."
        case 1: "Is this still what you want to work toward?"
        case 2: "Want a lighter plan for a while? You can change it any time."
        default: "Pick just one. That’s a real restart."
        }
    }

    @ViewBuilder
    private var content: some View {
        switch step {
        case 0:
            Text(historyLine)
                .aiscendTextStyle(.body, color: AIscendTheme.Colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .routineHomeCard(padding: AIscendTheme.Spacing.mediumLarge)
        case 1:
            VStack(spacing: AIscendTheme.Spacing.small) {
                ForEach(EntryOutcomeGoal.allCases) { goal in
                    selectable(title: goal.title, detail: goal.detail, isSelected: focus == goal) { focus = goal }
                }
            }
        case 2:
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                Toggle(isOn: $shortVersion) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Short version of today’s plan")
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                        Text("Keeps the essentials, sets the rest aside.")
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                    }
                }
                .tint(AIscendTheme.Colors.accentGlow)
                .routineHomeCard()
                Button {
                    showingSchedule = true
                } label: {
                    AIscendButtonLabel(title: "Adjust my schedule", leadingSymbol: "clock")
                }
                .buttonStyle(AIscendButtonStyle(variant: .secondary))
            }
        default:
            VStack(spacing: AIscendTheme.Spacing.small) {
                ForEach(choices) { choice in
                    selectable(title: choice.title, detail: choice.detail, isSelected: choiceID == choice.id, symbol: choice.symbol) { choiceID = choice.id }
                }
            }
        }
    }

    private func selectable(title: String, detail: String, isSelected: Bool, symbol: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: AIscendTheme.Spacing.small) {
                if let symbol {
                    Image(systemName: symbol)
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                        .frame(width: 28)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    Text(detail)
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isSelected ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.textMuted)
            }
            .padding(AIscendTheme.Spacing.medium)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color.white.opacity(isSelected ? 0.1 : 0.05))
            )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    private func advance() {
        if step < 3 {
            withAnimation(.easeInOut(duration: 0.2)) { step += 1 }
            return
        }
        guard let choiceID else { return }
        onFinish(focus, shortVersion, choiceID)
        dismiss()
    }
}

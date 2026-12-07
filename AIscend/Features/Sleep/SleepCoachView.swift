//
//  SleepCoachView.swift
//  AIscend
//
//  Cendi's sleep area: last night (logged or synced from a tracker through Apple
//  Health), tonight's plan and wind-down, two weeks of progress, observations that
//  only appear with enough data, opt-in reminders, and the sources behind the advice.
//  Tracker nights come from SleepNightMerge and stay on this iPhone.
//

import Charts
import SwiftUI
import UIKit
import UserNotifications

struct SleepCoachView: View {
    @ObservedObject var notificationManager: NotificationManager
    /// Wake and bed times from onboarding, used to prefill the schedule.
    let profileWakeMinutes: Int?
    let profileBedMinutes: Int?

    @StateObject private var store: SleepLogStore
    @ObservedObject private var health = HealthDataManager.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(CendiChatter.enabledKey) private var chatterEnabled = true
    /// "yyyy-MM-dd|id,id": tonight's ticked wind-down steps.
    @AppStorage("aiscend.sleepcoach.windDownTicks") private var windDownTicks = ""

    @State private var sheet: SleepCoachSheet?
    @State private var cendiEvent: CendiEvent?
    @State private var bubbleDismissed = CendiChatter.isDismissedToday("sleep")
    @State private var reminderStatus: SleepReminderScheduler.Status?
    @State private var isUpdatingReminders = false
    @State private var confirmingDeleteAll = false
    @State private var now = Date()

    init(notificationManager: NotificationManager, userID: String?, profileWakeMinutes: Int?, profileBedMinutes: Int?) {
        self.notificationManager = notificationManager
        self.profileWakeMinutes = profileWakeMinutes
        self.profileBedMinutes = profileBedMinutes
        _store = StateObject(wrappedValue: SleepLogStore(userID: userID))
    }

    var body: some View {
        ZStack(alignment: .top) {
            AIscendBackdrop()
                .ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    header
                    heroCard
                    if store.coach == nil {
                        scheduleSetupCard
                    }
                    syncCard
                    if store.coach != nil {
                        tonightCard
                    }
                    progressSection
                    timingSection
                    observationsSection
                    historySection
                    remindersSection
                    footer
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, AIscendTheme.Spacing.small)
                .padding(.bottom, AIscendTheme.Layout.floatingTabBarClearance)
            }
            .aiscendPausesAnimationsWhileScrolling()

            AIscendStatusBarScrim()
                .allowsHitTesting(false)
        }
        .toolbar(.hidden, for: .navigationBar)
        .preferredColorScheme(.dark)
        .aiscendReplayPrivate()
        .aiscendScreen("sleep_coach")
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .checkIn(let entry):
                SleepCheckInSheet(
                    store: store,
                    entry: entry,
                    suggestedBedMinutes: suggestedBed(forWakeDay: .now),
                    suggestedWakeMinutes: suggestedWake(on: .now),
                    healthPrefill: SleepCoach.healthPrefill(from: health.sleepNights),
                    healthSourceName: healthNight(for: PlanDay.key(for: .now))?.sourceName
                ) { saved, isNew in
                    self.sheet = nil
                    if saved {
                        cendiEvent = CendiEvent(.smallSuccess)
                        AnalyticsManager.logEvent("sleep_checkin_saved", parameters: ["is_new": isNew])
                    }
                }
            case .schedule:
                SleepScheduleSheet(
                    store: store,
                    initial: store.coach ?? defaultPreferences,
                    initialGoalMinutes: store.goalMinutes
                ) { saved in
                    self.sheet = nil
                    if saved {
                        cendiEvent = CendiEvent(.encourage)
                        Task { await refreshReminders() }
                    }
                }
            case .sources:
                SleepSourcesSheet { self.sheet = nil }
            case .connectedApps:
                ConnectedAppsView()
            }
        }
        .confirmationDialog("Delete all sleep data?", isPresented: $confirmingDeleteAll, titleVisibility: .visible) {
            Button("Delete all sleep data", role: .destructive) {
                store.deleteAll()
                SleepReminderScheduler.cancelAll()
                reminderStatus = .off
                AnalyticsManager.logEvent("sleep_data_deleted")
            }
        } message: {
            Text("Removes every night you logged, your sleep schedule and sleep reminders from this iPhone and from your account backup. This can’t be undone. Nights from Apple Health stay in Health.")
        }
        .task {
            await refreshReminders()
            await health.refresh()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
            now = .now
            Task { await refreshReminders() }
        }
    }

    // MARK: - Header and Cendi

    private var header: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Color.white.opacity(0.08)))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Back")

            Text("Sleep")
                .font(.system(size: 28, weight: .heavy, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .accessibilityAddTraits(.isHeader)

            Spacer(minLength: 0)

            Button {
                sheet = .schedule
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Color.white.opacity(0.08)))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Sleep schedule")
            .accessibilityIdentifier("sleep-open-schedule")
        }
        .padding(.top, AIscendTheme.Spacing.xLarge)
    }

    private var dialogue: CendiLine {
        let weekday = Calendar.current.component(.weekday, from: eveningDate)
        return SleepCoachDialogue.line(.init(
            now: now,
            hasSchedule: store.coach != nil,
            loggedLastNight: lastNight,
            loggedCount: progress.loggedCount,
            bedMinutes: store.coach?.bedMinutes(eveningOf: weekday, goalMinutes: store.goalMinutes),
            windDownMinutes: store.coach?.windDownMinutes(eveningOf: weekday, goalMinutes: store.goalMinutes),
            windDownDone: tickedToday.count,
            windDownTotal: SleepWindDownAction.all.count
        ))
    }

    /// Your logs plus tracker nights from Apple Health, one per morning, newest first.
    private var nights: [SleepLogEntry] {
        SleepNightMerge.nights(entries: store.entries, health: health.sleepNights, now: now)
    }

    private var lastNight: SleepLogEntry? {
        SleepNightMerge.lastNight(in: nights, now: now)
    }

    private func healthNight(for wakeDayKey: String) -> HealthSleepNight? {
        health.sleepNights.first { PlanDay.key(for: $0.wakeDay) == wakeDayKey }
    }

    /// Cendi in the night cap with today's line, then last night and the one thing to do
    /// about it. Without chatter (or once dismissed) Cendi stays, the bubble goes.
    private var heroCard: some View {
        let line = dialogue
        let showsBubble = chatterEnabled && !bubbleDismissed
        let night = lastNight
        return VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(alignment: .center, spacing: 10) {
                CendiView(mood: line.mood, size: showsBubble ? 80 : 64, outfit: .sleep, event: cendiEvent)
                if showsBubble {
                    CendiBubble(text: line.text)
                        .accessibilityLabel("Cendi: \(line.text)")
                    CendiDismissButton {
                        CendiChatter.dismissForToday("sleep")
                        withAnimation(.easeOut(duration: 0.2)) { bubbleDismissed = true }
                    }
                } else {
                    Spacer(minLength: 0)
                }
            }
            .accessibilityIdentifier("sleep-cendi")

            Rectangle().fill(SleepPalette.stroke).frame(height: 1)

            HStack(alignment: .center, spacing: 8) {
                SleepCardEyebrow(title: "Last night", symbol: "moon.stars.fill")
                Spacer(minLength: 8)
                if let night { SleepSourceBadge(entry: night) }
            }

            if let night {
                lastNightSummary(night)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    Text("How did last night go?")
                        .font(.system(size: 24, weight: .heavy, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Bedtime, wake time and how it felt. Ten seconds.")
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                primaryButton("Log last night", symbol: "sunrise.fill") { sheet = .checkIn(nil) }
                    .accessibilityIdentifier("sleep-log-last-night")
            }
        }
        .sleepCard(glow: SleepPalette.moon)
    }

    @ViewBuilder
    private func lastNightSummary(_ night: SleepLogEntry) -> some View {
        let measured = healthNight(for: night.wakeDayKey).flatMap { $0.asleepSeconds >= 60 ? $0 : nil }
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(SleepCoach.duration(night.timeInBedMinutes))
                .font(.system(size: 40, weight: .heavy, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .monospacedDigit()
                .lineLimit(1)
                .fixedSize()
            Text("in bed")
                .font(.system(size: 16, weight: .semibold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
            Spacer(minLength: 0)
            if let label = SleepCoach.qualityLabel(night.quality) {
                Text("Felt \(label.lowercased())")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(barColor(night.quality))
                    .lineLimit(1)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(barColor(night.quality).opacity(0.16)))
            }
        }
        .accessibilityElement(children: .combine)

        Text(nightSummary(night, includeQuality: false))
            .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)

        if let measured {
            Label {
                Text("\(measured.sourceName ?? "Apple Health") measured \(SleepCoach.duration(Int(measured.asleepSeconds / 60))) asleep.")
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "waveform.path.ecg")
            }
            .font(.system(size: 13, weight: .semibold, design: .rounded))
            .foregroundStyle(SleepPalette.measured)
        }

        if night.isImported && night.quality == nil {
            primaryButton("Rate last night", symbol: "sparkles") { sheet = .checkIn(night) }
                .accessibilityIdentifier("sleep-rate-last-night")
        } else {
            Button {
                sheet = .checkIn(night)
            } label: {
                Label(night.isImported ? "Edit times" : "Edit last night", systemImage: "pencil")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    .frame(minHeight: 44)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("sleep-edit-last-night")
        }

        Text("Times are time in bed, not time asleep.")
            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
    }

    // MARK: - Sync

    private var syncCard: some View {
        let recent = progress.nights
        return SleepSyncCard(
            health: health,
            importedSources: SleepNightMerge.importedSources(recent),
            importedCount: recent.filter(\.isImported).count,
            onOpenConnectedApps: { sheet = .connectedApps }
        )
    }

    // MARK: - Schedule

    private var defaultPreferences: SleepCoachPreferences {
        SleepCoachPreferences(wakeMinutes: profileWakeMinutes ?? 7 * 60)
    }

    private var scheduleSetupCard: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            Label("Set your sleep schedule", systemImage: "alarm.fill")
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
            Text(profileWakeMinutes == nil
                 ? "Tell me your usual wake time and how much sleep you’re aiming for. Different on days off? That works too."
                 : "You told me you wake around \(SleepCoach.clock(profileWakeMinutes ?? 420)). Check it, set a goal, and I’ll suggest a bedtime.")
                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            primaryButton("Set schedule", symbol: "arrow.right") { sheet = .schedule }
                .accessibilityIdentifier("sleep-setup-schedule")
        }
        .sleepCard()
    }

    /// The suggested bedtime the night before `wakeDay`.
    private func suggestedBed(forWakeDay wakeDay: Date) -> Int {
        guard let coach = store.coach else { return profileBedMinutes ?? 23 * 60 }
        let calendar = Calendar.current
        let evening = calendar.date(byAdding: .day, value: -1, to: wakeDay) ?? wakeDay
        return coach.bedMinutes(eveningOf: calendar.component(.weekday, from: evening), goalMinutes: store.goalMinutes)
    }

    private func suggestedWake(on day: Date) -> Int {
        guard let coach = store.coach else { return profileWakeMinutes ?? 7 * 60 }
        return coach.wakeMinutes(onWeekday: Calendar.current.component(.weekday, from: day))
    }

    private func nightSummary(_ entry: SleepLogEntry, includeQuality: Bool = true) -> String {
        var time = Date.FormatStyle(date: .omitted, time: .shortened)
        time.timeZone = entry.timeZone
        var parts = ["\(entry.bedtime.formatted(time)) → \(entry.wakeTime.formatted(time))"]
        if includeQuality, let label = SleepCoach.qualityLabel(entry.quality) { parts.append("felt \(label.lowercased())") }
        if entry.timeZone.identifier != TimeZone.current.identifier { parts.append(entry.timeZone.abbreviation(for: entry.wakeTime) ?? entry.timeZone.identifier) }
        return parts.joined(separator: " · ")
    }

    // MARK: - Tonight

    /// Before 4am it's still last evening.
    private var eveningDate: Date { now.addingTimeInterval(-4 * 3600) }
    private var eveningKey: String { PlanDay.key(for: eveningDate) }

    private var tickedToday: Set<String> {
        let parts = windDownTicks.split(separator: "|", maxSplits: 1).map(String.init)
        guard parts.count == 2, parts[0] == eveningKey else { return [] }
        return Set(parts[1].split(separator: ",").map(String.init))
    }

    private func toggle(_ action: SleepWindDownAction) {
        var ticked = tickedToday
        let isTicking = !ticked.contains(action.id)
        if isTicking { ticked.insert(action.id) } else { ticked.remove(action.id) }
        windDownTicks = "\(eveningKey)|\(ticked.sorted().joined(separator: ","))"
        guard isTicking else { return }
        AIscendHaptics.lightTap()
        cendiEvent = CendiEvent(ticked.count == SleepWindDownAction.all.count ? .routineComplete : .smallSuccess)
    }

    @ViewBuilder
    private var tonightCard: some View {
        if let coach = store.coach {
            let weekday = Calendar.current.component(.weekday, from: eveningDate)
            let bed = coach.bedMinutes(eveningOf: weekday, goalMinutes: store.goalMinutes)
            let windDown = coach.windDownMinutes(eveningOf: weekday, goalMinutes: store.goalMinutes)
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                HStack {
                    Text("Tonight")
                        .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.textMuted)
                    Spacer()
                    Button("Why these?") { sheet = .sources }
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                        .frame(minHeight: 44)
                }
                HStack(spacing: AIscendTheme.Spacing.small) {
                    timeTile(title: "Wind down", value: SleepCoach.clock(windDown), symbol: "moon.haze.fill")
                    timeTile(title: "Bed around", value: SleepCoach.clock(bed), symbol: "bed.double.fill")
                }
                Text("Suggested from your \(SleepCoach.clock(coach.wakeMinutes(onWeekday: weekday % 7 + 1))) wake-up and \(SleepCoach.duration(store.goalMinutes)) goal. A guide, not a rule.")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                    .fixedSize(horizontal: false, vertical: true)

                VStack(spacing: AIscendTheme.Spacing.xSmall) {
                    ForEach(SleepWindDownAction.all) { action in
                        windDownRow(action, isDone: tickedToday.contains(action.id))
                    }
                }
            }
            .sleepCard()
            .accessibilityIdentifier("sleep-tonight")
        }
    }

    private func timeTile(title: String, value: String, symbol: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(title, systemImage: symbol)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
            Text(value)
                .font(.system(size: 24, weight: .heavy, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AIscendTheme.Spacing.small)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.06)))
        .accessibilityElement(children: .combine)
    }

    private func windDownRow(_ action: SleepWindDownAction, isDone: Bool) -> some View {
        Button {
            toggle(action)
        } label: {
            HStack(spacing: AIscendTheme.Spacing.small) {
                Image(systemName: isDone ? "checkmark.circle.fill" : action.symbol)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(isDone ? AIscendTheme.Colors.accentMint : AIscendTheme.Colors.accentGlow)
                    .frame(width: 30)
                    .contentTransition(.symbolEffect(.replace))
                VStack(alignment: .leading, spacing: 2) {
                    Text(action.title)
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .strikethrough(isDone, color: AIscendTheme.Colors.textMuted)
                    Text(action.detail)
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isDone ? .isSelected : [])
        .accessibilityHint(isDone ? "Marks as not done" : "Marks as done for tonight")
    }

    // MARK: - Progress

    private var progress: SleepProgress {
        SleepCoach.progress(entries: nights, now: now)
    }

    private var chartDays: [SleepCoach.ChartNight] {
        SleepCoach.chartNights(entries: nights, health: health.sleepNights, now: now)
    }

    private static let measuredColor = SleepPalette.measured

    private var progressSection: some View {
        let progress = progress
        return VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            RoutineHomeSectionTitle(title: "Last two weeks", detail: "\(progress.loggedCount) of \(SleepCoach.windowDays) nights")

            let days = chartDays
            let hasMeasured = days.contains { $0.measuredMinutes != nil }
            if progress.loggedCount == 0 && !hasMeasured {
                Text("Your nights show up here as you log them or your tracker syncs. Days with nothing stay blank, they don’t count against you.")
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Chart {
                    ForEach(days) { day in
                        if let minutes = day.inBedMinutes {
                            BarMark(
                                x: .value("Morning", day.date, unit: .day),
                                y: .value("Hours", Double(minutes) / 60)
                            )
                            .position(by: .value("Kind", "In bed"))
                            .foregroundStyle(barColor(day.quality))
                            .cornerRadius(3)
                            .accessibilityLabel(day.date.formatted(.dateTime.weekday(.wide).day().month()))
                            .accessibilityValue("\(SleepCoach.duration(minutes)) in bed, reported\(SleepCoach.qualityLabel(day.quality).map { ", felt \($0)" } ?? "")")
                        }
                        if let minutes = day.measuredMinutes {
                            BarMark(
                                x: .value("Morning", day.date, unit: .day),
                                y: .value("Hours", Double(minutes) / 60)
                            )
                            .position(by: .value("Kind", "Asleep"))
                            .foregroundStyle(Self.measuredColor.opacity(0.55))
                            .cornerRadius(3)
                            .accessibilityLabel(day.date.formatted(.dateTime.weekday(.wide).day().month()))
                            .accessibilityValue("\(SleepCoach.duration(minutes)) measured asleep")
                        }
                    }
                    RuleMark(y: .value("Goal", Double(store.goalMinutes) / 60))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                        .foregroundStyle(Color.white.opacity(0.45))
                        .accessibilityLabel("Goal \(SleepCoach.duration(store.goalMinutes))")
                }
                .chartXScale(domain: (days.first?.date ?? now)...(Calendar.current.date(byAdding: .day, value: 1, to: days.last?.date ?? now) ?? now))
                .chartXAxis {
                    AxisMarks(values: .stride(by: .day)) { _ in
                        AxisValueLabel(format: .dateTime.weekday(.narrow), centered: true)
                            .foregroundStyle(AIscendTheme.Colors.textMuted)
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading, values: [0, 4, 8, 12]) { value in
                        AxisGridLine().foregroundStyle(Color.white.opacity(0.06))
                        AxisValueLabel { Text("\(Int(value.as(Double.self) ?? 0))h") }
                            .foregroundStyle(AIscendTheme.Colors.textMuted)
                    }
                }
                .chartYScale(domain: 0...12)
                .frame(height: 170)

                HStack(spacing: AIscendTheme.Spacing.small) {
                    statTile(
                        title: "Avg in bed",
                        value: progress.loggedCount >= SleepCoach.minimumForAverages ? progress.averageInBedMinutes.map(SleepCoach.duration) : nil,
                        missing: "After \(SleepCoach.minimumForAverages) nights"
                    )
                    statTile(
                        title: "Wake range",
                        value: progress.loggedCount >= SleepCoach.minimumForPatterns ? progress.wakeRangeMinutes.map(SleepCoach.duration) : nil,
                        missing: "After \(SleepCoach.minimumForPatterns) nights"
                    )
                    statTile(
                        title: "How it felt",
                        value: progress.ratedCount >= SleepCoach.minimumForAverages ? progress.averageQuality.map { String(format: "%.1f / 5", $0) } : nil,
                        missing: "Rate \(SleepCoach.minimumForAverages) nights"
                    )
                }
                Text(hasMeasured
                     ? "Left bar: time in bed, logged by you or from your tracker, coloured by how it felt (grey if not rated). Right blue bar: sleep your tracker measured. Blank days have no data."
                     : "Bars are colour-coded by how the night felt; grey means not rated. Blank days have no night.")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .sleepCard()
    }

    // MARK: - Timing

    /// Bedtime-to-wake bars per logged night, plotted on a clock axis from 6pm to noon,
    /// so a steady rhythm shows as bars that line up.
    private struct TimingNight: Identifiable {
        let id: String
        let date: Date
        let bedHour: Double
        let wakeHour: Double
        let label: String
    }

    private var timingNights: [TimingNight] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        return (0..<SleepCoach.windowDays).reversed().compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: -offset, to: today),
                  let entry = nights.first(where: { $0.wakeDayKey == PlanDay.key(for: day) })
            else { return nil }
            let bed = Double(entry.bedMinutesRelativeToWakeDay) / 60
            let wake = Double(entry.wakeMinutesOfDay) / 60
            // Clamp to the axis; the label still reads the real times.
            return TimingNight(id: entry.id, date: day, bedHour: max(bed, -6), wakeHour: min(max(wake, bed + 0.25), 12), label: nightSummary(entry))
        }
    }

    private static func clockLabel(hour: Double) -> String {
        SleepCoach.clock(SleepCoachPreferences.normalized(Int(hour * 60)))
    }

    @ViewBuilder
    private var timingSection: some View {
        let timing = timingNights
        let progress = progress
        if !timing.isEmpty {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                RoutineHomeSectionTitle(title: "Sleep timing", detail: "When you went to bed and got up")
                Chart(timing) { night in
                    BarMark(
                        x: .value("Morning", night.date, unit: .day),
                        yStart: .value("Bedtime", night.bedHour),
                        yEnd: .value("Wake time", night.wakeHour),
                        width: .ratio(0.55)
                    )
                    .foregroundStyle(AIscendTheme.Colors.accentGlow.opacity(0.85))
                    .cornerRadius(4)
                    .accessibilityLabel(night.date.formatted(.dateTime.weekday(.wide).day().month()))
                    .accessibilityValue(night.label)
                }
                .chartXScale(domain: (Calendar.current.date(byAdding: .day, value: -(SleepCoach.windowDays - 1), to: Calendar.current.startOfDay(for: now)) ?? now)...(Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: now)) ?? now))
                .chartYScale(domain: -6...12)
                .chartYAxis {
                    AxisMarks(position: .leading, values: [-6, -2, 2, 6, 10]) { value in
                        AxisGridLine().foregroundStyle(Color.white.opacity(0.06))
                        AxisValueLabel { Text(Self.clockLabel(hour: value.as(Double.self) ?? 0)) }
                            .foregroundStyle(AIscendTheme.Colors.textMuted)
                    }
                }
                .chartXAxis {
                    AxisMarks(values: .stride(by: .day)) { _ in
                        AxisValueLabel(format: .dateTime.weekday(.narrow), centered: true)
                            .foregroundStyle(AIscendTheme.Colors.textMuted)
                    }
                }
                .frame(height: 190)

                Text(timingExplanation(progress))
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Each bar runs from bedtime (top) to wake time (bottom). Bars that line up mean a steady rhythm. Days with no night are simply blank.")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .sleepCard()
            .accessibilityIdentifier("sleep-timing")
        }
    }

    private func timingExplanation(_ progress: SleepProgress) -> String {
        guard progress.loggedCount >= SleepCoach.minimumForPatterns,
              let wake = progress.wakeRangeMinutes, let bed = progress.bedRangeMinutes
        else {
            let left = SleepCoach.minimumForPatterns - progress.loggedCount
            return "After \(CendiDialogue.count(max(left, 1), "more night").lowercased()) I’ll describe how steady your timing is."
        }
        return "Across \(progress.loggedCount) nights, your bedtime varied by \(SleepCoach.duration(bed)) and your wake time by \(SleepCoach.duration(wake)) (earliest to latest). The smaller these ranges, the steadier your rhythm."
    }

    private func barColor(_ quality: Int?) -> Color {
        switch quality {
        case .some(4...5): AIscendTheme.Colors.accentMint
        case .some(3): AIscendTheme.Colors.accentGlow
        case .some(1...2): Color(hex: "FFB86B")
        default: Color.white.opacity(0.35)
        }
    }

    private func statTile(title: String, value: String?, missing: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(value ?? missing)
                .font(.system(size: value == nil ? 12 : 18, weight: value == nil ? .semibold : .heavy, design: .rounded))
                .foregroundStyle(value == nil ? AIscendTheme.Colors.textMuted : AIscendTheme.Colors.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.06)))
        .accessibilityElement(children: .combine)
    }

    // MARK: - Observations

    private var observationsSection: some View {
        let progress = progress
        let insights = SleepCoach.insights(progress: progress, goalMinutes: store.goalMinutes, preferences: store.coach)
        return VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            RoutineHomeSectionTitle(title: "What Cendi noticed")
            Text("Only from your nights, logged or synced. Each one says what they show, then a possible reason if there is one.")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                .fixedSize(horizontal: false, vertical: true)

            if let need = SleepCoach.dataNeed(for: progress) {
                HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
                    CendiView(mood: .curious, size: 40, outfit: .sleep, isInteractive: false)
                    Text(need)
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .sleepCard(padding: AIscendTheme.Spacing.medium)
            } else {
                ForEach(insights) { insight in
                    insightCard(insight)
                }
                if progress.loggedCount < SleepCoach.minimumForPatterns {
                    Text("\(CendiDialogue.count(SleepCoach.minimumForPatterns - progress.loggedCount, "more night")) and I can look at your wake-up rhythm.")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                }
            }
        }
    }

    private func insightCard(_ insight: SleepCoachInsight) -> some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
            Text(insight.title)
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
            labelled("Your logs", insight.observation, symbol: "chart.bar.fill")
            if let reason = insight.possibleReason {
                labelled("Possible reason", reason, symbol: "questionmark.circle.fill")
            }
            if let suggestion = insight.suggestion {
                labelled("Small step", suggestion, symbol: "arrow.forward.circle.fill")
            }
            if !insight.sourceIDs.isEmpty {
                Button {
                    sheet = .sources
                } label: {
                    Text("Sources: \(SleepAdviceSource.with(ids: insight.sourceIDs).map(\.publisher).joined(separator: ", "))")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                        .underline()
                        .frame(minHeight: 32)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens why this advice")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .sleepCard(padding: AIscendTheme.Spacing.medium)
    }

    private func labelled(_ title: String, _ text: String, symbol: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.accentGlow)
                .frame(width: 18)
                .padding(.top, 2)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(title.uppercased())
                    .font(.system(size: 10, weight: .heavy, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                Text(text)
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - Reminders

    private var remindersSection: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            RoutineHomeSectionTitle(title: "Reminders")
            Text("The plan above is always here in the app. These switches add iPhone notifications, and they’re off until you turn them on.")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                .fixedSize(horizontal: false, vertical: true)

            VStack(spacing: AIscendTheme.Spacing.xSmall) {
                reminderToggle(.windDown)
                reminderToggle(.bedtime)
                reminderToggle(.morningLog)
                reminderToggle(.weeklyRecap)
                reminderStatusLine
            }
            .sleepCard(padding: AIscendTheme.Spacing.medium)
            .disabled(store.coach == nil || isUpdatingReminders)
            .opacity(store.coach == nil ? 0.55 : 1)

            if store.coach == nil {
                Text("Set your schedule first so I know when to remind you.")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
            }
        }
    }

    private func reminderToggle(_ kind: SleepReminderScheduler.Kind) -> some View {
        let coach = store.coach
        let weekday = Calendar.current.component(.weekday, from: eveningDate)
        let varies = coach?.freeDayWakeMinutes != nil
        let title: String
        let isOn: Bool
        let subtitle: String
        switch kind {
        case .windDown, .bedtime:
            let time = coach.map {
                kind == .windDown
                    ? $0.windDownMinutes(eveningOf: weekday, goalMinutes: store.goalMinutes)
                    : $0.bedMinutes(eveningOf: weekday, goalMinutes: store.goalMinutes)
            }
            title = kind == .windDown ? "Wind-down notification" : "Bedtime notification"
            isOn = kind == .windDown ? (coach?.windDownReminderEnabled ?? false) : (coach?.bedtimeReminderEnabled ?? false)
            subtitle = time.map { "Tonight at \(SleepCoach.clock($0))\(varies ? ", later before free days" : "")" } ?? "Set a schedule first"
        case .morningLog:
            title = "Morning check-in"
            isOn = coach?.morningLogReminderEnabled ?? false
            subtitle = coach.map {
                "\(SleepCoach.clock($0.wakeMinutes + SleepReminderScheduler.morningPromptDelay))\(varies ? " on usual days" : ""), only if you haven’t logged yet. Log now or Skip."
            } ?? "Set a schedule first"
        case .weeklyRecap:
            title = "Sunday recap"
            isOn = coach?.weeklyRecapEnabled ?? false
            subtitle = "Sundays at \(SleepCoach.clock(SleepReminderScheduler.weeklyRecapMinutes)): a pointer to your week’s nights"
        }
        return Toggle(isOn: Binding(get: { isOn }, set: { setReminder(kind, enabled: $0) })) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                Text(subtitle)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
            }
        }
        .tint(AIscendTheme.Colors.accentPrimary)
        .padding(.vertical, 4)
        .accessibilityIdentifier("sleep-reminder-\(kind.rawValue)")
    }

    @ViewBuilder
    private var reminderStatusLine: some View {
        switch reminderStatus {
        case nil:
            if store.coach?.anyReminderEnabled == true {
                statusLabel("Checking with iOS…", symbol: "hourglass", tint: AIscendTheme.Colors.textMuted)
            }
        case .off:
            EmptyView()
        case .scheduled(let count, let next):
            statusLabel(
                "Scheduled with iOS: \(count) upcoming\(next.map { ", next \($0.formatted(.dateTime.weekday(.abbreviated).hour().minute()))" } ?? "").",
                symbol: "checkmark.seal.fill",
                tint: AIscendTheme.Colors.accentMint
            )
        case .blockedInSettings:
            VStack(alignment: .leading, spacing: 6) {
                statusLabel("Notifications are off for AIscend in iOS Settings, so these won’t arrive.", symbol: "bell.slash.fill", tint: Color(hex: "FFB86B"))
                Button("Open iOS Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.accentGlow)
                .frame(minHeight: 44)
            }
        case .offInApp:
            statusLabel("All AIscend notifications are switched off in More › Notifications, so these won’t arrive.", symbol: "bell.slash.fill", tint: Color(hex: "FFB86B"))
        case .notConfirmed:
            statusLabel("iOS didn’t confirm the reminder. Try switching it off and on again.", symbol: "exclamationmark.triangle.fill", tint: Color(hex: "FFB86B"))
        }
    }

    private func statusLabel(_ text: String, symbol: String, tint: Color) -> some View {
        Label {
            Text(text).fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: symbol).foregroundStyle(tint)
        }
        .font(.system(size: 13, weight: .semibold, design: .rounded))
        .foregroundStyle(AIscendTheme.Colors.textSecondary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 4)
    }

    private func setReminder(_ kind: SleepReminderScheduler.Kind, enabled: Bool) {
        guard var coach = store.coach else { return }
        switch kind {
        case .windDown: coach.windDownReminderEnabled = enabled
        case .bedtime: coach.bedtimeReminderEnabled = enabled
        case .morningLog: coach.morningLogReminderEnabled = enabled
        case .weeklyRecap: coach.weeklyRecapEnabled = enabled
        }
        store.saveCoach(coach)
        AnalyticsManager.logEvent("sleep_reminder_toggled", parameters: ["kind": kind.rawValue, "enabled": enabled])
        Task {
            isUpdatingReminders = true
            defer { isUpdatingReminders = false }
            if enabled {
                _ = await notificationManager.requestPermission()
                // Cendi's evening reminders replace the older pre-bed sleep nudge, so nobody gets both.
                if kind == .windDown || kind == .bedtime, notificationManager.preferences.sleepAccountabilityRemindersEnabled {
                    await notificationManager.setCategoryEnabled(false, for: .sleepAccountability)
                }
            }
            await refreshReminders()
        }
    }

    private func refreshReminders() async {
        reminderStatus = await SleepReminderScheduler.apply(
            preferences: store.coach,
            goalMinutes: store.goalMinutes,
            appNotificationsEnabled: notificationManager.preferences.notificationsEnabled,
            loggedMornings: Set(store.entries.map(\.wakeDayKey))
        )
    }

    // MARK: - History

    private var historySection: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            HStack {
                RoutineHomeSectionTitle(title: "Your nights")
                Spacer()
                Button {
                    sheet = .checkIn(nil)
                } label: {
                    Label("Add", systemImage: "plus")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                        .frame(minHeight: 44)
                }
                .accessibilityLabel("Add a night")
                .accessibilityIdentifier("sleep-add-night")
            }
            let recent = Array(nights.prefix(21))
            if recent.isEmpty {
                HStack(alignment: .center, spacing: AIscendTheme.Spacing.small) {
                    CendiView(mood: .sleepy, size: 44, outfit: .sleep, isInteractive: false)
                    Text("Nothing here yet. Log a morning or sync your tracker and your nights land here.")
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .sleepCard(padding: AIscendTheme.Spacing.medium)
            } else {
                VStack(spacing: 0) {
                    ForEach(recent) { entry in
                        Button {
                            sheet = .checkIn(entry)
                        } label: {
                            historyRow(entry)
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint(entry.isImported ? "Rate or edit this night" : "Edit this night")
                        if entry.id != recent.last?.id {
                            Divider().overlay(AIscendTheme.Colors.borderSubtle)
                        }
                    }
                }
                .sleepCard(padding: AIscendTheme.Spacing.small)
            }
        }
    }

    private func dayFormat(_ zone: TimeZone) -> Date.FormatStyle {
        var style = Date.FormatStyle().weekday(.abbreviated).day().month(.abbreviated)
        style.timeZone = zone
        return style
    }

    /// Apple Health's measured sleep for the same morning, when it has one.
    private func measuredMinutes(for entry: SleepLogEntry) -> Int? {
        health.sleepNights
            .first { PlanDay.key(for: $0.wakeDay) == entry.wakeDayKey && $0.asleepSeconds >= 60 }
            .map { Int($0.asleepSeconds / 60) }
    }

    private func historyRow(_ entry: SleepLogEntry) -> some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(entry.wakeTime.formatted(dayFormat(entry.timeZone)))
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .lineLimit(1)
                    if entry.isImported { SleepSourceBadge(entry: entry, compact: true) }
                }
                Text(nightSummary(entry))
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                if let note = entry.note {
                    Text(note)
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(SleepCoach.duration(entry.timeInBedMinutes)) in bed")
                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                if let measured = measuredMinutes(for: entry) {
                    Text("\(SleepCoach.duration(measured)) asleep")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(Self.measuredColor)
                        .accessibilityLabel("\(SleepCoach.duration(measured)) measured asleep")
                }
            }
            .monospacedDigit()
            .lineLimit(1)
            .fixedSize()
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    // MARK: - Footer

    private var footer: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            Button {
                sheet = .sources
            } label: {
                Label("Why this advice?", systemImage: "book.pages.fill")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    .frame(minHeight: 44)
            }
            .accessibilityIdentifier("sleep-why-advice")

            Text("General wellness guidance, not medical advice. If sleep problems have gone on for months or make daily life hard, the NHS suggests seeing a GP.")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                .fixedSize(horizontal: false, vertical: true)
            Text("Nights you log, your notes and schedule are saved on this iPhone and backed up to your AIscend account, so a new phone gets them back. Nights from Apple Health (WHOOP, Oura, Garmin, Apple Watch and others) are read on this iPhone and never uploaded or backed up. Rate or edit one and it’s saved as your own log.")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                .fixedSize(horizontal: false, vertical: true)

            if !store.entries.isEmpty || store.coach != nil {
                Button("Delete all sleep data", role: .destructive) { confirmingDeleteAll = true }
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .frame(minHeight: 44)
            }
        }
    }

    private func primaryButton(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            AIscendButtonLabel(title: title, trailingSymbol: symbol)
        }
        .buttonStyle(AIscendButtonStyle(variant: .primary))
    }
}

enum SleepCoachSheet: Identifiable {
    case checkIn(SleepLogEntry?)
    case schedule
    case sources
    case connectedApps

    var id: String {
        switch self {
        case .checkIn(let entry): "check-in-\(entry?.id ?? "new")"
        case .schedule: "schedule"
        case .sources: "sources"
        case .connectedApps: "connected-apps"
        }
    }
}

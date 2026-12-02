//
//  SleepCoachSheets.swift
//  AIscend
//
//  The sleep coach's sheets: the morning check-in (new or editing a past night),
//  the sleep schedule, and "Why this advice?" with every source.
//

import SwiftUI

// MARK: - Check-in

struct SleepCheckInSheet: View {
    @ObservedObject var store: SleepLogStore
    let entry: SleepLogEntry?
    /// `saved` is false on cancel or delete; `isNew` is false when editing.
    let onFinish: (_ saved: Bool, _ isNew: Bool) -> Void

    private let timeZone: TimeZone
    @State private var wakeDay: Date
    @State private var bedTime: Date
    @State private var wakeTime: Date
    @State private var quality: Int?
    @State private var note: String
    @State private var errorMessage: String?
    @State private var confirmingDelete = false
    /// True when a new log opened with Apple Health's times filled in.
    private let prefilledFromHealth: Bool

    init(
        store: SleepLogStore,
        entry: SleepLogEntry?,
        suggestedBedMinutes: Int,
        suggestedWakeMinutes: Int,
        healthPrefill: DateInterval? = nil,
        onFinish: @escaping (_ saved: Bool, _ isNew: Bool) -> Void
    ) {
        self.store = store
        self.entry = entry
        self.onFinish = onFinish
        let zone = entry?.timeZone ?? .current
        timeZone = zone
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let now = Date()
        func today(at minutes: Int) -> Date {
            calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: now) ?? now
        }
        // A new log starts from what Apple Health recorded last night, when it has it.
        let prefill = entry == nil ? healthPrefill : nil
        prefilledFromHealth = prefill != nil
        _wakeDay = State(initialValue: entry?.wakeTime ?? prefill?.end ?? now)
        _bedTime = State(initialValue: entry?.bedtime ?? prefill?.start ?? today(at: suggestedBedMinutes))
        // Logging before the usual wake time (an early start) defaults to now.
        _wakeTime = State(initialValue: entry?.wakeTime ?? prefill?.end ?? min(today(at: suggestedWakeMinutes), now))
        _quality = State(initialValue: entry?.quality)
        _note = State(initialValue: entry?.note ?? "")
    }

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }

    private var resolved: (bedtime: Date, wakeTime: Date)? {
        let bed = calendar.dateComponents([.hour, .minute], from: bedTime)
        let wake = calendar.dateComponents([.hour, .minute], from: wakeTime)
        return SleepLogStore.resolveNight(
            bedHour: bed.hour ?? 23, bedMinute: bed.minute ?? 0,
            wakeHour: wake.hour ?? 7, wakeMinute: wake.minute ?? 0,
            wakeDay: wakeDay,
            timeZone: timeZone
        )
    }

    /// Mornings that already had a log when the sheet opened, so the warning doesn't
    /// flash on for the night just saved while the sheet animates away.
    @State private var loggedMornings: Set<String> = []

    /// A new log for a morning that already has one replaces it; say so before saving.
    private var replacesExisting: Bool {
        entry == nil && loggedMornings.contains(PlanDay.key(for: wakeDay, calendar: calendar))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("Morning you woke up", selection: $wakeDay, in: earliestDay...Date(), displayedComponents: .date)
                    DatePicker("Went to bed", selection: $bedTime, displayedComponents: .hourAndMinute)
                        .accessibilityIdentifier("sleep-checkin-bedtime")
                    DatePicker("Woke up", selection: $wakeTime, displayedComponents: .hourAndMinute)
                        .accessibilityIdentifier("sleep-checkin-waketime")
                } footer: {
                    VStack(alignment: .leading, spacing: 6) {
                        if let resolved {
                            Text("\(SleepCoach.duration(max(Int(resolved.wakeTime.timeIntervalSince(resolved.bedtime) / 60), 0))) in bed, \(resolved.bedtime.formatted(dayTime)) to \(resolved.wakeTime.formatted(dayTime)). Time in bed, not time asleep.")
                        }
                        if prefilledFromHealth {
                            Label("Filled in from last night’s measured sleep. Change them if you got into bed or up at other times.", systemImage: "applewatch")
                                .accessibilityIdentifier("sleep-checkin-health-prefill")
                        }
                    }
                }

                Section {
                    HStack(spacing: 6) {
                        ForEach(1...5, id: \.self) { value in
                            qualityButton(value)
                        }
                    }
                    .padding(.vertical, 4)
                } header: {
                    Text("How did it feel? (optional)")
                } footer: {
                    Text("Skip it and the night just stays unrated. It never counts as a bad night.")
                }

                Section {
                    TextField("Anything worth remembering? Late coffee, noisy street…", text: $note, axis: .vertical)
                        .lineLimit(2...5)
                        .aiscendReplayMask()
                        .onChange(of: note) { _, value in
                            if value.count > SleepLogStore.maxNoteLength { note = String(value.prefix(SleepLogStore.maxNoteLength)) }
                        }
                        .accessibilityIdentifier("sleep-checkin-note")
                } header: {
                    Text("Note (optional)")
                } footer: {
                    Text("\(note.count)/\(SleepLogStore.maxNoteLength). Saved on this iPhone and backed up to your account.")
                }

                if replacesExisting {
                    Section {
                        Label("You already logged that morning. Saving replaces it.", systemImage: "arrow.triangle.2.circlepath")
                            .foregroundStyle(.orange)
                    }
                }

                if let errorMessage {
                    Section {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                            .accessibilityIdentifier("sleep-checkin-error")
                    }
                }

                if entry != nil {
                    Section {
                        Button("Delete this night", role: .destructive) { confirmingDelete = true }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(AIscendBackdrop().ignoresSafeArea())
            .environment(\.timeZone, timeZone)
            .navigationTitle(entry == nil ? "Log a night" : "Edit night")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { onFinish(false, entry == nil) }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .fontWeight(.bold)
                        .accessibilityIdentifier("sleep-checkin-save")
                }
            }
            .confirmationDialog("Delete this night?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    if let entry { store.delete(entry) }
                    onFinish(false, false)
                }
            }
            .onAppear { loggedMornings = Set(store.entries.map(\.wakeDayKey)) }
            .onChange(of: wakeDay) { _, _ in errorMessage = nil }
            .onChange(of: bedTime) { _, _ in errorMessage = nil }
            .onChange(of: wakeTime) { _, _ in errorMessage = nil }
        }
        .preferredColorScheme(.dark)
        .aiscendReplayPrivate()
    }

    private var earliestDay: Date {
        calendar.date(byAdding: .day, value: -60, to: .now) ?? .now
    }

    private var dayTime: Date.FormatStyle {
        var style = Date.FormatStyle().weekday(.abbreviated).hour().minute()
        style.timeZone = timeZone
        return style
    }

    private func qualityButton(_ value: Int) -> some View {
        let isSelected = quality == value
        return Button {
            AIscendHaptics.selection()
            quality = isSelected ? nil : value
        } label: {
            VStack(spacing: 4) {
                Text("\(value)")
                    .font(.system(size: 18, weight: .heavy, design: .rounded))
                Text(SleepCoach.qualityLabels[value - 1])
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(isSelected ? .white : AIscendTheme.Colors.textSecondary)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(isSelected ? AnyShapeStyle(AIscendTheme.Colors.accentPrimary) : AnyShapeStyle(Color.white.opacity(0.06)))
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(SleepCoach.qualityLabels[value - 1]), \(value) of 5")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("sleep-quality-\(value)")
    }

    private func save() {
        guard let resolved else {
            errorMessage = "Those times don’t make a night. Check them and try again."
            return
        }
        do {
            if let entry {
                try store.update(entry, bedtime: resolved.bedtime, wakeTime: resolved.wakeTime, quality: quality, note: note)
            } else {
                try store.logNight(bedtime: resolved.bedtime, wakeTime: resolved.wakeTime, quality: quality, note: note, timeZone: timeZone)
            }
            SleepReminderScheduler.clearMorningPrompt(forWakeDay: resolved.wakeTime)
            AIscendHaptics.success()
            onFinish(true, entry == nil)
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? "That night couldn’t be saved."
        }
    }
}

// MARK: - Schedule

struct SleepScheduleSheet: View {
    @ObservedObject var store: SleepLogStore
    let onFinish: (_ saved: Bool) -> Void

    private let initial: SleepCoachPreferences
    @State private var wake: Date
    @State private var varies: Bool
    @State private var freeWake: Date
    @State private var freeDays: Set<Int>
    @State private var goalMinutes: Int
    @State private var windDown: Int

    init(store: SleepLogStore, initial: SleepCoachPreferences, initialGoalMinutes: Int, onFinish: @escaping (_ saved: Bool) -> Void) {
        self.store = store
        self.initial = initial
        self.onFinish = onFinish
        _wake = State(initialValue: Self.date(initial.wakeMinutes))
        _varies = State(initialValue: initial.freeDayWakeMinutes != nil)
        _freeWake = State(initialValue: Self.date(initial.freeDayWakeMinutes ?? initial.wakeMinutes + 90))
        _freeDays = State(initialValue: initial.freeWeekdays)
        _goalMinutes = State(initialValue: initialGoalMinutes)
        _windDown = State(initialValue: initial.windDownMinutes)
    }

    private static func date(_ minutes: Int) -> Date {
        Calendar.current.date(bySettingHour: (minutes / 60) % 24, minute: minutes % 60, second: 0, of: .now) ?? .now
    }

    private static func minutes(_ date: Date) -> Int {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }

    private var draft: SleepCoachPreferences {
        var preferences = initial
        preferences.wakeMinutes = Self.minutes(wake)
        preferences.freeDayWakeMinutes = varies ? Self.minutes(freeWake) : nil
        preferences.freeWeekdays = freeDays
        preferences.windDownMinutes = windDown
        return preferences
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("Usual wake time", selection: $wake, displayedComponents: .hourAndMinute)
                        .accessibilityIdentifier("sleep-schedule-wake")
                    Toggle("Different on some days", isOn: $varies)
                        .tint(AIscendTheme.Colors.accentPrimary)
                    if varies {
                        DatePicker("Wake time on those days", selection: $freeWake, displayedComponents: .hourAndMinute)
                        weekdayPicker
                    }
                } header: {
                    Text("Wake-up")
                } footer: {
                    Text("I plan bedtimes back from your wake time. Shifts, weekends, school days: set the days that differ.")
                }

                Section {
                    Stepper(value: $goalMinutes, in: SleepLogStore.minimumGoalMinutes...SleepLogStore.maximumGoalMinutes, step: 15) {
                        LabeledContent("Sleep goal", value: SleepCoach.duration(goalMinutes))
                    }
                    .accessibilityValue(SleepCoach.duration(goalMinutes))
                    Picker("Wind-down", selection: $windDown) {
                        ForEach(SleepCoachPreferences.windDownChoices, id: \.self) { Text("\($0) min").tag($0) }
                    }
                    .pickerStyle(.segmented)
                } header: {
                    Text("Goal")
                } footer: {
                    Text("The CDC says adults (18–60) need 7 or more hours and teens (13–17) 8–10. Pick what fits you; there’s no single right bedtime.")
                }

                Section("Suggested bedtimes") {
                    let preview = draft
                    let workBed = preview.bedMinutes(eveningOf: 2, goalMinutes: goalMinutes)
                    LabeledContent("Most nights", value: SleepCoach.clock(workBed))
                    if varies, let freeEvening = freeEveningWeekday(preview) {
                        LabeledContent("Before your other days", value: SleepCoach.clock(preview.bedMinutes(eveningOf: freeEvening, goalMinutes: goalMinutes)))
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(AIscendBackdrop().ignoresSafeArea())
            .navigationTitle("Sleep schedule")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { onFinish(false) }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .fontWeight(.bold)
                        .disabled(varies && freeDays.isEmpty)
                        .accessibilityIdentifier("sleep-schedule-save")
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    /// An evening whose next morning is a free day, for the preview.
    private func freeEveningWeekday(_ preferences: SleepCoachPreferences) -> Int? {
        (1...7).first { preferences.freeWeekdays.contains($0 % 7 + 1) }
    }

    private var weekdayPicker: some View {
        let calendar = Calendar.current
        let symbols = calendar.veryShortWeekdaySymbols
        let names = calendar.weekdaySymbols
        let ordered = (0..<7).map { (calendar.firstWeekday - 1 + $0) % 7 + 1 }
        return VStack(alignment: .leading, spacing: 8) {
            Text("Which days?")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            HStack(spacing: 6) {
                ForEach(ordered, id: \.self) { weekday in
                    let isOn = freeDays.contains(weekday)
                    Button {
                        if isOn { freeDays.remove(weekday) } else { freeDays.insert(weekday) }
                    } label: {
                        Text(symbols[weekday - 1])
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundStyle(isOn ? .white : AIscendTheme.Colors.textSecondary)
                            .frame(maxWidth: .infinity, minHeight: 40)
                            .background(Circle().fill(isOn ? AIscendTheme.Colors.accentPrimary : Color.white.opacity(0.08)))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(names[weekday - 1])
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func save() {
        store.setGoal(minutes: goalMinutes)
        store.saveCoach(draft)
        AnalyticsManager.logEvent("sleep_schedule_saved", parameters: ["varies": varies, "wind_down_minutes": windDown])
        onFinish(true)
    }
}

// MARK: - Why this advice?

struct SleepSourcesSheet: View {
    let onDismiss: () -> Void

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("Cendi only describes what your logs show: averages after \(SleepCoach.minimumForAverages) nights, rhythm after \(SleepCoach.minimumForPatterns), and how nights felt after \(SleepCoach.minimumRatedForQuality) rated ones. Skipped days are left out, not counted as bad nights. Logged times are time in bed; only Apple Health or Fitbit data is measured sleep.")
                        .font(.subheadline)
                } header: {
                    Text("How observations work")
                }

                Section {
                    ForEach(SleepGeneralTip.all) { tip in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(tip.text)
                            Text(SleepAdviceSource.with(ids: tip.sourceIDs).map(\.publisher).joined(separator: " · "))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .accessibilityElement(children: .combine)
                    }
                } header: {
                    Text("General guidance")
                } footer: {
                    Text("General wellness information, not a diagnosis or medical advice.")
                }

                ForEach(SleepAdviceSource.all) { source in
                    Section {
                        ForEach(source.supports, id: \.self) { line in
                            Label(line, systemImage: "checkmark")
                                .font(.subheadline)
                        }
                        Link(destination: source.url) {
                            Label("Open \(source.publisher)", systemImage: "arrow.up.right.square")
                        }
                        .accessibilityHint("Opens \(source.title) in Safari")
                    } header: {
                        Text("\(source.publisher): \(source.title)")
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(AIscendBackdrop().ignoresSafeArea())
            .navigationTitle("Why this advice?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: onDismiss)
                }
            }
        }
        .preferredColorScheme(.dark)
        .aiscendScreen("sleep_sources")
    }
}

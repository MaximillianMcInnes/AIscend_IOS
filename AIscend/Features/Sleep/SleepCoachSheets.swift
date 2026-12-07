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

    private enum Field { case day, bed, wake }

    private let timeZone: TimeZone
    @State private var wakeDay: Date
    @State private var bedTime: Date
    @State private var wakeTime: Date
    @State private var quality: Int?
    @State private var note: String
    @State private var errorMessage: String?
    @State private var confirmingDelete = false
    @State private var editing: Field?
    @FocusState private var noteFocused: Bool
    /// Who filled the times in from Apple Health ("WHOOP"), when a tracker did.
    private let healthSource: String?

    /// The saved log being edited. A night imported from Health isn't saved yet, so
    /// saving it creates a new log.
    private var editingEntry: SleepLogEntry? { entry?.isImported == true ? nil : entry }

    init(
        store: SleepLogStore,
        entry: SleepLogEntry?,
        suggestedBedMinutes: Int,
        suggestedWakeMinutes: Int,
        healthPrefill: DateInterval? = nil,
        healthSourceName: String? = nil,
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
        if entry?.isImported == true {
            healthSource = entry?.sourceName ?? "Apple Health"
        } else {
            healthSource = prefill != nil ? (healthSourceName ?? "Apple Health") : nil
        }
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
        editingEntry == nil && loggedMornings.contains(PlanDay.key(for: wakeDay, calendar: calendar))
    }

    private var title: String {
        if entry?.isImported == true { return "Last night" }
        return editingEntry == nil ? "Log a night" : "Edit night"
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                    cendiHeader
                    nightCard
                    qualityCard
                    noteCard

                    if replacesExisting {
                        notice("You already logged that morning. Saving replaces it.", symbol: "arrow.triangle.2.circlepath")
                    }
                    if let errorMessage {
                        notice(errorMessage, symbol: "exclamationmark.triangle.fill")
                            .accessibilityIdentifier("sleep-checkin-error")
                    }

                    Text(privacyLine)
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                        .fixedSize(horizontal: false, vertical: true)

                    if editingEntry != nil {
                        Button("Delete this night", role: .destructive) { confirmingDelete = true }
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                }
                .padding(.horizontal, AIscendTheme.Spacing.mediumLarge)
                .padding(.top, AIscendTheme.Spacing.small)
                .padding(.bottom, AIscendTheme.Spacing.xxLarge)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(AIscendBackdrop().ignoresSafeArea())
            .environment(\.timeZone, timeZone)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { onFinish(false, editingEntry == nil) }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .fontWeight(.bold)
                        .accessibilityIdentifier("sleep-checkin-save")
                }
            }
            .confirmationDialog("Delete this night?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    if let editingEntry { store.delete(editingEntry) }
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

    // MARK: Cendi

    private var cendiLine: String {
        if let healthSource { return "\(healthSource) filled in your times. Just tell me how it felt." }
        if editingEntry != nil { return "Change anything that’s off. I’ll update your rhythm." }
        return "Morning! When did you get into bed, and when did you get up?"
    }

    private var cendiHeader: some View {
        HStack(alignment: .center, spacing: 10) {
            CendiView(mood: healthSource == nil ? .curious : .happy, size: 64, outfit: .sleep, isInteractive: false)
            CendiBubble(text: cendiLine, fontSize: 15)
                .accessibilityLabel("Cendi: \(cendiLine)")
        }
        .padding(.top, AIscendTheme.Spacing.xSmall)
    }

    // MARK: Night

    private var dayFormat: Date.FormatStyle {
        var style = Date.FormatStyle().weekday(.abbreviated).day().month(.abbreviated)
        style.timeZone = timeZone
        return style
    }

    private var dayTime: Date.FormatStyle {
        var style = Date.FormatStyle().weekday(.abbreviated).hour().minute()
        style.timeZone = timeZone
        return style
    }

    private var clockFormat: Date.FormatStyle {
        var style = Date.FormatStyle(date: .omitted, time: .shortened)
        style.timeZone = timeZone
        return style
    }

    private var dayLabel: String {
        if calendar.isDateInToday(wakeDay) { return "This morning" }
        if calendar.isDateInYesterday(wakeDay) { return "Yesterday morning" }
        return wakeDay.formatted(dayFormat)
    }

    private func toggle(_ field: Field) {
        AIscendHaptics.selection()
        noteFocused = false
        withAnimation(.snappy(duration: 0.25)) { editing = editing == field ? nil : field }
    }

    private var nightCard: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            HStack {
                SleepCardEyebrow(title: "Your night", symbol: "moon.stars.fill")
                Spacer(minLength: 8)
                if let healthSource {
                    Label(healthSource, systemImage: "applewatch")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(SleepPalette.measured)
                        .lineLimit(1)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(SleepPalette.measured.opacity(0.14)))
                        .accessibilityLabel(HealthSleepImport.sourceLine(healthSource))
                        .accessibilityIdentifier("sleep-checkin-health-prefill")
                }
            }

            Button { toggle(.day) } label: {
                HStack(spacing: 10) {
                    Image(systemName: "calendar")
                        .foregroundStyle(SleepPalette.moon)
                    Text("Morning you woke up")
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    Spacer(minLength: 8)
                    Text(dayLabel)
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .lineLimit(1)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                        .rotationEffect(.degrees(editing == .day ? 180 : 0))
                }
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(wakeDay.formatted(dayFormat))

            if editing == .day {
                DatePicker("Morning you woke up", selection: $wakeDay, in: earliestDay...Date(), displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .labelsHidden()
                    .tint(AIscendTheme.Colors.accentGlow)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }

            HStack(spacing: 10) {
                timeTile("Went to bed", symbol: "moon.zzz.fill", tint: SleepPalette.moon, value: bedTime, field: .bed)
                    .accessibilityIdentifier("sleep-checkin-bedtime")
                timeTile("Woke up", symbol: "sunrise.fill", tint: SleepPalette.dawn, value: wakeTime, field: .wake)
                    .accessibilityIdentifier("sleep-checkin-waketime")
            }

            if editing == .bed || editing == .wake {
                DatePicker(
                    editing == .bed ? "Went to bed" : "Woke up",
                    selection: editing == .bed ? $bedTime : $wakeTime,
                    displayedComponents: .hourAndMinute
                )
                .datePickerStyle(.wheel)
                .labelsHidden()
                .frame(maxWidth: .infinity)
                .frame(height: 150)
                .clipped()
                .transition(.opacity.combined(with: .move(edge: .top)))
            }

            if let resolved {
                durationSummary(resolved)
            }
        }
        .sleepCard(glow: SleepPalette.moon)
    }

    private func timeTile(_ label: String, symbol: String, tint: Color, value: Date, field: Field) -> some View {
        let isEditing = editing == field
        return Button { toggle(field) } label: {
            VStack(alignment: .leading, spacing: 6) {
                Label(label, systemImage: symbol)
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(tint)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(value.formatted(clockFormat))
                    .font(.system(size: 30, weight: .heavy, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color.white.opacity(isEditing ? 0.12 : 0.06))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(isEditing ? tint.opacity(0.8) : Color.clear, lineWidth: 1.5)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(value.formatted(clockFormat))
        .accessibilityHint(isEditing ? "Closes the time picker" : "Opens a time picker")
    }

    private func durationSummary(_ night: (bedtime: Date, wakeTime: Date)) -> some View {
        let minutes = max(Int(night.wakeTime.timeIntervalSince(night.bedtime) / 60), 0)
        let goal = max(store.goalMinutes, 1)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(SleepCoach.duration(minutes))
                    .font(.system(size: 22, weight: .heavy, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .monospacedDigit()
                Text("in bed")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                Spacer(minLength: 0)
                Text("Goal \(SleepCoach.duration(store.goalMinutes))")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
            }
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.08))
                    Capsule()
                        .fill(LinearGradient(colors: [SleepPalette.moon, SleepPalette.dawn], startPoint: .leading, endPoint: .trailing))
                        .frame(width: proxy.size.width * min(Double(minutes) / Double(goal), 1))
                }
            }
            .frame(height: 8)
            .accessibilityHidden(true)
            Text("\(night.bedtime.formatted(dayTime)) → \(night.wakeTime.formatted(dayTime)). Time in bed, not time asleep.")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 4)
        .accessibilityElement(children: .combine)
    }

    // MARK: Quality

    private static let qualitySymbols = ["cloud.rain.fill", "cloud.fill", "cloud.sun.fill", "sun.min.fill", "sun.max.fill"]

    private var qualityCard: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            HStack {
                SleepCardEyebrow(title: "How did it feel?", symbol: "sparkles")
                Spacer()
                Text("Optional")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
            }
            HStack(spacing: 6) {
                ForEach(1...5, id: \.self) { value in
                    qualityButton(value)
                }
            }
            Text("Skip it and the night just stays unrated. It never counts as a bad night.")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .sleepCard()
    }

    private func qualityButton(_ value: Int) -> some View {
        let isSelected = quality == value
        return Button {
            AIscendHaptics.selection()
            quality = isSelected ? nil : value
        } label: {
            VStack(spacing: 5) {
                Image(systemName: Self.qualitySymbols[value - 1])
                    .font(.system(size: 18, weight: .bold))
                    .symbolRenderingMode(.hierarchical)
                Text(SleepCoach.qualityLabels[value - 1])
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(isSelected ? .white : AIscendTheme.Colors.textSecondary)
            .frame(maxWidth: .infinity, minHeight: 60)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(isSelected
                          ? AnyShapeStyle(LinearGradient(colors: [AIscendTheme.Colors.accentSoft, AIscendTheme.Colors.accentPrimary], startPoint: .top, endPoint: .bottom))
                          : AnyShapeStyle(Color.white.opacity(0.06)))
            )
            .scaleEffect(isSelected ? 1.04 : 1)
            .animation(.snappy(duration: 0.2), value: isSelected)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(SleepCoach.qualityLabels[value - 1]), \(value) of 5")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("sleep-quality-\(value)")
    }

    // MARK: Note

    private var noteCard: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            HStack {
                SleepCardEyebrow(title: "Note", symbol: "square.and.pencil")
                Spacer()
                Text("\(note.count)/\(SleepLogStore.maxNoteLength)")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                    .monospacedDigit()
            }
            TextField("", text: $note, prompt: Text("Late coffee, noisy street…").foregroundStyle(AIscendTheme.Colors.textMuted), axis: .vertical)
                .lineLimit(2...5)
                .font(.system(size: 16, weight: .medium, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .focused($noteFocused)
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.06)))
                .aiscendReplayMask()
                .onChange(of: note) { _, value in
                    if value.count > SleepLogStore.maxNoteLength { note = String(value.prefix(SleepLogStore.maxNoteLength)) }
                }
                .onChange(of: noteFocused) { _, focused in
                    if focused { withAnimation(.snappy(duration: 0.2)) { editing = nil } }
                }
                .accessibilityLabel("Note, optional")
                .accessibilityIdentifier("sleep-checkin-note")
        }
        .sleepCard()
    }

    private var privacyLine: String {
        if healthSource != nil {
            return "Saving keeps these times, your rating and note as your own log, saved on this iPhone and backed up to your account. If you don’t save, the night stays on this iPhone only."
        }
        return "Saved on this iPhone and backed up to your account."
    }

    private func notice(_ text: String, symbol: String) -> some View {
        Label {
            Text(text).fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: symbol)
        }
        .font(.system(size: 14, weight: .semibold, design: .rounded))
        .foregroundStyle(AIscendTheme.Colors.accentAmber)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(AIscendTheme.Colors.accentAmber.opacity(0.12)))
    }

    private var earliestDay: Date {
        calendar.date(byAdding: .day, value: -60, to: .now) ?? .now
    }

    private func save() {
        guard let resolved else {
            errorMessage = "Those times don’t make a night. Check them and try again."
            return
        }
        do {
            if let editingEntry {
                try store.update(editingEntry, bedtime: resolved.bedtime, wakeTime: resolved.wakeTime, quality: quality, note: note)
            } else {
                try store.logNight(bedtime: resolved.bedtime, wakeTime: resolved.wakeTime, quality: quality, note: note, timeZone: timeZone)
            }
            SleepReminderScheduler.clearMorningPrompt(forWakeDay: resolved.wakeTime)
            AIscendHaptics.success()
            onFinish(true, editingEntry == nil)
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
                    Text("Cendi only describes what your logs show: averages after \(SleepCoach.minimumForAverages) nights, rhythm after \(SleepCoach.minimumForPatterns), and how nights felt after \(SleepCoach.minimumRatedForQuality) rated ones. Skipped days are left out, not counted as bad nights. Logged times are time in bed; only Apple Health data is measured sleep.")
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

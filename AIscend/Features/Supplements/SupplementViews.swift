//
//  SupplementViews.swift
//  AIscend
//
//  Supplements as bottle cards, today's scheduled entries, the editor, log
//  correction and history. Every amount on screen is the user's own entry.
//

import SwiftUI
import UIKit

// MARK: - Bottle card

struct SupplementBottleCard: View {
    let supplement: Supplement
    /// e.g. "1 of 2 logged today"; nil hides the line.
    var status: String?

    var body: some View {
        let tint = Color(hex: SupplementPalette.hex(supplement.colorIndex))
        VStack(spacing: 0) {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(tint.opacity(0.9))
                .frame(width: 58, height: 16)
                .overlay(
                    HStack(spacing: 3) {
                        ForEach(0..<6, id: \.self) { _ in Rectangle().fill(Color.black.opacity(0.18)).frame(width: 2) }
                    }
                )
            RoundedRectangle(cornerRadius: 4)
                .fill(tint.opacity(0.55))
                .frame(width: 64, height: 6)
            VStack(spacing: 6) {
                // The label: dark text on a light panel, so it stays readable on every colour.
                VStack(spacing: 2) {
                    Text(supplement.name)
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                        .foregroundStyle(Color(hex: "1B1235"))
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.75)
                    if let brand = supplement.brand {
                        Text(brand)
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(Color(hex: "1B1235").opacity(0.7))
                            .lineLimit(1)
                    }
                    Text(supplement.servingText)
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(Color(hex: "1B1235").opacity(0.8))
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, minHeight: 64)
                .padding(.horizontal, 8)
                .padding(.vertical, 8)
                .background(Color(hex: "F6F1FF"), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                if let status {
                    Text(status)
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(LinearGradient(colors: [tint.opacity(0.75), tint.opacity(0.4)], startPoint: .top, endPoint: .bottom))
            )
        }
        .opacity(supplement.isArchived ? 0.55 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(supplement.name)\(supplement.brand.map { ", \($0)" } ?? ""), \(supplement.servingText)\(supplement.isArchived ? ", archived" : "")")
        .accessibilityValue(status ?? "")
    }
}

// MARK: - Tracker card (Tracking page)

struct SupplementTrackerCard: View {
    @ObservedObject var store: SupplementStore
    let onOpen: () -> Void

    @State private var undoLog: SupplementLog?

    var body: some View {
        let slots = store.slots()
        let logged = slots.filter { $0.log != nil }.count
        let next = slots.first { $0.log == nil }

        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            HStack {
                Label("Supplements", systemImage: "pills.fill")
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                Spacer()
                if !slots.isEmpty {
                    Text("\(logged) of \(slots.count) logged")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .monospacedDigit()
                }
            }

            if store.active.isEmpty {
                Text("Add the supplements you take to keep your own log. I won’t suggest doses or combinations.")
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else if let next {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(SupplementFormat.clock(next.minutes)) · \(next.supplement.name)")
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            .lineLimit(1)
                        Text(next.supplement.servingText)
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                    }
                    Spacer()
                    Button {
                        undoLog = store.logSlot(next.supplement, minutes: next.minutes)
                        AIscendHaptics.lightTap()
                    } label: {
                        Text("Log")
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .padding(.horizontal, 16)
                            .frame(minHeight: 40)
                            .background(AIscendTheme.Colors.accentGlow.opacity(0.22), in: Capsule())
                    }
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .accessibilityLabel("Log \(next.supplement.name), \(SupplementFormat.clock(next.minutes))")
                    .accessibilityIdentifier("tracker-supplement-log")
                }
            } else if !slots.isEmpty {
                Text("Everything scheduled today is logged.")
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
            } else {
                Text("Nothing scheduled today. As-needed entries are in the tracker.")
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
            }

            HStack {
                if let undoLog, store.logs.contains(where: { $0.id == undoLog.id }) {
                    Button {
                        store.deleteLog(undoLog)
                        self.undoLog = nil
                    } label: {
                        Label("Undo", systemImage: "arrow.uturn.backward")
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .frame(minHeight: 44)
                    }
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                }
                Spacer()
                Button(action: onOpen) {
                    Label(store.active.isEmpty ? "Add a supplement" : "Open tracker", systemImage: "chevron.right")
                        .labelStyle(.titleOnly)
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .frame(minHeight: 44)
                }
                .foregroundStyle(AIscendTheme.Colors.accentGlow)
                .accessibilityIdentifier("tracker-supplements-open")
            }
        }
        .routineHomeCard()
        .accessibilityIdentifier("tracker-supplements")
    }
}

// MARK: - Tracker screen

struct SupplementTrackerView: View {
    @ObservedObject var store: SupplementStore
    @ObservedObject var notificationManager: NotificationManager

    @Environment(\.dismiss) private var dismiss
    @State private var editing: Supplement?
    @State private var editingLog: SupplementLog?
    @State private var detail: Supplement?
    @State private var undoLog: SupplementLog?
    @State private var showsArchived = false
    @State private var reminderStatus: SleepReminderScheduler.Status?
    @State private var cendiEvent: CendiEvent?
    @State private var now = Date()

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                AIscendBackdrop().ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                        HStack(alignment: .center, spacing: 10) {
                            CendiView(mood: .curious, size: 64, role: .peptide, event: cendiEvent)
                            CendiBubble(text: store.active.isEmpty
                                        ? "Save what you take and I’ll keep the record tidy. The amounts are yours; I don’t suggest doses."
                                        : "Here’s your log for today. Missed one? Just leave it. Never double up because of me.")
                        }

                        disclaimer

                        if store.active.isEmpty {
                            emptyState
                        } else {
                            todaySection
                            asNeededSection
                            cabinet
                        }

                        if !store.archived.isEmpty {
                            archivedSection
                        }

                        reminderLine
                    }
                    .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                    .padding(.vertical, AIscendTheme.Spacing.medium)
                    .padding(.bottom, 80)
                }

                if let undoLog, store.logs.contains(where: { $0.id == undoLog.id }) {
                    undoBar(undoLog)
                }
            }
            .navigationTitle("Supplements")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Button { editing = .new(colorIndex: store.nextColorIndex) } label: { Image(systemName: "plus") }
                        .accessibilityLabel("Add a supplement")
                        .accessibilityIdentifier("supplement-add")
                }
            }
            .sheet(item: $editing) { supplement in
                SupplementEditorSheet(store: store, initial: supplement, isNew: store.supplement(id: supplement.id) == nil) {
                    Task { await refreshReminders(requestIfNeeded: true) }
                }
            }
            .sheet(item: $editingLog) { log in
                SupplementLogSheet(store: store, log: log)
            }
            .navigationDestination(item: $detail) { supplement in
                SupplementDetailView(store: store, supplementID: supplement.id) {
                    Task { await refreshReminders(requestIfNeeded: true) }
                }
            }
        }
        .preferredColorScheme(.dark)
        .aiscendScreen("supplement_tracker")
        .task { await refreshReminders(requestIfNeeded: false) }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in now = .now }
    }

    private var disclaimer: some View {
        Label {
            Text("A record of what you entered, not advice. AIscend doesn’t set doses, suggest combinations or tell you to make up a missed entry. Ask a pharmacist or doctor if you’re unsure about a supplement.")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: "info.circle.fill").foregroundStyle(AIscendTheme.Colors.accentGlow)
        }
        .routineHomeCard()
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            Text("No supplements saved yet")
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
            Text("Add the name, the amount you take and when. Reminders are optional.")
                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
            Button { editing = .new(colorIndex: store.nextColorIndex) } label: {
                AIscendButtonLabel(title: "Add a supplement", leadingSymbol: "plus")
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
        }
        .routineHomeCard(padding: AIscendTheme.Spacing.mediumLarge)
    }

    @ViewBuilder
    private var todaySection: some View {
        let slots = store.slots(on: now)
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            RoutineHomeSectionTitle(title: "Today", detail: slots.isEmpty ? nil : "\(slots.filter { $0.log != nil }.count) of \(slots.count) logged")
            if slots.isEmpty {
                Text("Nothing scheduled today.")
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
            }
            ForEach(slots) { slot in
                slotRow(slot)
            }
        }
    }

    private func slotRow(_ slot: SupplementStore.Slot) -> some View {
        let minuteNow = Calendar.current.component(.hour, from: now) * 60 + Calendar.current.component(.minute, from: now)
        let isPast = slot.minutes < minuteNow
        return HStack(spacing: AIscendTheme.Spacing.small) {
            Circle()
                .fill(Color(hex: SupplementPalette.hex(slot.supplement.colorIndex)))
                .frame(width: 10, height: 10)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(SupplementFormat.clock(slot.minutes)) · \(slot.supplement.name)")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                if let log = slot.log {
                    Text("Logged \(log.takenAt.formatted(date: .omitted, time: .shortened)) · \(log.amountText)\(log.note.map { " · \($0)" } ?? "")")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                        .lineLimit(2)
                } else {
                    Text(isPast ? "Not logged" : slot.supplement.servingText)
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                }
            }
            Spacer()
            if let log = slot.log {
                Button { editingLog = log } label: {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 26))
                        .foregroundStyle(AIscendTheme.Colors.accentMint)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Logged. Edit or remove")
            } else {
                Button {
                    undoLog = store.logSlot(slot.supplement, minutes: slot.minutes, on: now)
                    cendiEvent = CendiEvent(.smallSuccess)
                    AIscendHaptics.lightTap()
                } label: {
                    Text(isPast ? "I took it" : "Log")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .padding(.horizontal, 14)
                        .frame(minHeight: 40)
                        .background(AIscendTheme.Colors.accentGlow.opacity(0.22), in: Capsule())
                }
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .accessibilityLabel("Log \(slot.supplement.name) for \(SupplementFormat.clock(slot.minutes))")
            }
        }
        .padding(AIscendTheme.Spacing.small)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var asNeededSection: some View {
        let asNeeded = store.active.filter { $0.schedule.times.isEmpty }
        if !asNeeded.isEmpty {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                RoutineHomeSectionTitle(title: "As needed")
                ForEach(asNeeded) { supplement in
                    let today = store.logs(on: PlanDay.key(for: now), supplementID: supplement.id)
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(supplement.name)
                                .font(.system(size: 15, weight: .semibold, design: .rounded))
                                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            Text(today.isEmpty ? "None logged today" : "Logged \(today.count)× today")
                                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                        }
                        Spacer()
                        Button {
                            undoLog = store.logUnscheduled(supplement)
                            AIscendHaptics.lightTap()
                        } label: {
                            Text("Log")
                                .font(.system(size: 14, weight: .bold, design: .rounded))
                                .padding(.horizontal, 14)
                                .frame(minHeight: 40)
                                .background(AIscendTheme.Colors.accentGlow.opacity(0.22), in: Capsule())
                        }
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .accessibilityLabel("Log \(supplement.name)")
                    }
                    .padding(AIscendTheme.Spacing.small)
                    .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
            }
        }
    }

    private var cabinet: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            RoutineHomeSectionTitle(title: "Your supplements")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 12)], spacing: 12) {
                ForEach(store.active) { supplement in
                    Button { detail = supplement } label: {
                        SupplementBottleCard(supplement: supplement, status: status(for: supplement))
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Opens history and settings")
                }
            }
        }
    }

    private var archivedSection: some View {
        DisclosureGroup(isExpanded: $showsArchived) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 12)], spacing: 12) {
                ForEach(store.archived) { supplement in
                    Button { detail = supplement } label: { SupplementBottleCard(supplement: supplement, status: "Archived") }
                        .buttonStyle(.plain)
                }
            }
            .padding(.top, 8)
        } label: {
            Text("Archived (\(store.archived.count))")
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
        }
        .tint(AIscendTheme.Colors.textSecondary)
    }

    @ViewBuilder
    private var reminderLine: some View {
        switch reminderStatus {
        case .scheduled(let count, _):
            Label("\(count) reminder\(count == 1 ? "" : "s") scheduled", systemImage: "bell.fill")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
        case .blockedInSettings:
            Label("Notifications are off for AIscend in iPhone Settings, so reminders can’t be shown.", systemImage: "bell.slash.fill")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.warning)
        case .offInApp:
            Label("All notifications are off in AIscend’s notification settings.", systemImage: "bell.slash.fill")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.warning)
        case .notConfirmed:
            Label("iOS didn’t confirm the reminders. Try turning them off and on again.", systemImage: "exclamationmark.triangle.fill")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.warning)
        case .off, nil:
            EmptyView()
        }
    }

    private func undoBar(_ log: SupplementLog) -> some View {
        HStack {
            Text("Logged \(store.supplement(id: log.supplementID)?.name ?? "")")
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .lineLimit(1)
            Spacer()
            Button("Undo") {
                store.deleteLog(log)
                undoLog = nil
            }
            .font(.system(size: 14, weight: .bold, design: .rounded))
            .foregroundStyle(AIscendTheme.Colors.accentGlow)
            .frame(minHeight: 44)
        }
        .padding(.horizontal, AIscendTheme.Spacing.medium)
        .background(Color(hex: "2D1F55"), in: Capsule())
        .padding(.horizontal, AIscendTheme.Spacing.screenInset)
        .padding(.bottom, AIscendTheme.Spacing.small)
        .task(id: log.id) {
            try? await Task.sleep(for: .seconds(6))
            if undoLog?.id == log.id { undoLog = nil }
        }
    }

    private func status(for supplement: Supplement) -> String? {
        let slots = store.slots(on: now).filter { $0.supplement.id == supplement.id }
        guard !slots.isEmpty else { return supplement.schedule.times.isEmpty ? "As needed" : "Not scheduled today" }
        return "\(slots.filter { $0.log != nil }.count) of \(slots.count) logged today"
    }

    private func refreshReminders(requestIfNeeded: Bool) async {
        // While "Pause all reminders" is on, nothing is scheduled; resuming re-applies them.
        guard !notificationManager.cendiSettings.isPaused(at: .now) else {
            reminderStatus = nil
            return
        }
        if requestIfNeeded, store.active.contains(where: \.remindersEnabled) {
            _ = await notificationManager.requestPermission()
        }
        reminderStatus = await SupplementReminderScheduler.apply(
            store.supplements,
            appNotificationsEnabled: notificationManager.preferences.notificationsEnabled
        )
    }
}

// MARK: - Editor

struct SupplementEditorSheet: View {
    @ObservedObject var store: SupplementStore
    let initial: Supplement
    let isNew: Bool
    let onSaved: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var draft: Supplement
    @State private var amountText: String
    @State private var errorMessage: String?

    init(store: SupplementStore, initial: Supplement, isNew: Bool, onSaved: @escaping () -> Void) {
        self.store = store
        self.initial = initial
        self.isNew = isNew
        self.onSaved = onSaved
        _draft = State(initialValue: initial)
        _amountText = State(initialValue: SupplementFormat.amount(initial.servingAmount))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Supplement") {
                    TextField("Name, e.g. Vitamin D", text: $draft.name)
                        .textInputAutocapitalization(.words)
                        .accessibilityIdentifier("supplement-name")
                    TextField("Brand (optional)", text: Binding(get: { draft.brand ?? "" }, set: { draft.brand = $0 }))
                    TextField("Label details (optional)", text: Binding(get: { draft.productDetails ?? "" }, set: { draft.productDetails = $0 }), axis: .vertical)
                }

                Section {
                    HStack {
                        TextField("Amount", text: $amountText)
                            .keyboardType(.decimalPad)
                            .accessibilityLabel("Amount you take each time")
                        Picker("Unit", selection: $draft.servingUnit) {
                            ForEach(SupplementUnit.allCases) { Text($0.label(for: 2)).tag($0) }
                        }
                        .labelsHidden()
                    }
                } header: {
                    Text("What you take each time")
                } footer: {
                    Text("Enter what you take, as on your label or as your doctor advised. AIscend doesn’t suggest amounts.")
                }

                Section {
                    ForEach(draft.schedule.times.indices, id: \.self) { index in
                        HStack {
                            DatePicker("Time \(index + 1)", selection: timeBinding(index), displayedComponents: .hourAndMinute)
                            Button(role: .destructive) {
                                draft.schedule.times.remove(at: index)
                            } label: {
                                Image(systemName: "minus.circle.fill")
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Remove time \(index + 1)")
                        }
                    }
                    Button {
                        draft.schedule.times.append(min((draft.schedule.times.last ?? 7 * 60) + 4 * 60, 23 * 60))
                    } label: {
                        Label("Add a time", systemImage: "plus")
                    }
                    if !draft.schedule.times.isEmpty {
                        weekdayPicker
                        Toggle("Reminders", isOn: $draft.remindersEnabled)
                    }
                } header: {
                    Text("Schedule")
                } footer: {
                    Text(draft.schedule.times.isEmpty
                         ? "No times means “as needed”: log it whenever you take it, no reminders."
                         : "Reminders are optional and only ask you to record it if you’ve taken it.")
                }

                if let errorMessage {
                    Section { Text(errorMessage).foregroundStyle(AIscendTheme.Colors.warning) }
                }
            }
            .navigationTitle(isNew ? "Add supplement" : "Edit supplement")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).accessibilityIdentifier("supplement-save")
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private var weekdayPicker: some View {
        let symbols = Calendar.current.veryShortWeekdaySymbols
        return VStack(alignment: .leading, spacing: 6) {
            Text(draft.schedule.weekdays.isEmpty ? "Every day" : "Selected days")
                .font(.footnote)
                .foregroundStyle(.secondary)
            HStack(spacing: 6) {
                ForEach(1...7, id: \.self) { weekday in
                    let isOn = draft.schedule.weekdays.isEmpty || draft.schedule.weekdays.contains(weekday)
                    Button {
                        var days = draft.schedule.weekdays.isEmpty ? Set(1...7) : draft.schedule.weekdays
                        if days.contains(weekday) { days.remove(weekday) } else { days.insert(weekday) }
                        // All seven (or none) both mean every day.
                        draft.schedule.weekdays = days.count == 7 || days.isEmpty ? [] : days
                    } label: {
                        Text(symbols[weekday - 1])
                            .font(.system(size: 14, weight: .bold))
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(isOn ? AIscendTheme.Colors.accentGlow : Color.white.opacity(0.08)))
                            .foregroundStyle(isOn ? Color.white : AIscendTheme.Colors.textSecondary)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel(Calendar.current.weekdaySymbols[weekday - 1])
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
        }
    }

    private func timeBinding(_ index: Int) -> Binding<Date> {
        Binding(
            get: {
                let minutes = draft.schedule.times.indices.contains(index) ? draft.schedule.times[index] : 480
                return Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: .now) ?? .now
            },
            set: { date in
                guard draft.schedule.times.indices.contains(index) else { return }
                let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                draft.schedule.times[index] = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
            }
        )
    }

    private func save() {
        guard let amount = Double(amountText.replacingOccurrences(of: ",", with: ".")) else {
            errorMessage = SupplementError.invalidAmount.errorDescription
            return
        }
        draft.servingAmount = amount
        do {
            try store.save(draft)
            AnalyticsManager.logEvent("supplement_saved", parameters: ["is_new": isNew, "slots": draft.schedule.times.count, "reminders": draft.remindersEnabled])
            onSaved()
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - Log correction

struct SupplementLogSheet: View {
    @ObservedObject var store: SupplementStore
    let log: SupplementLog

    @Environment(\.dismiss) private var dismiss
    @State private var takenAt: Date
    @State private var amountText: String
    @State private var note: String
    @State private var errorMessage: String?
    @State private var confirmingDelete = false

    init(store: SupplementStore, log: SupplementLog) {
        self.store = store
        self.log = log
        _takenAt = State(initialValue: log.takenAt)
        _amountText = State(initialValue: SupplementFormat.amount(log.amount))
        _note = State(initialValue: log.note ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("Taken at", selection: $takenAt, in: ...Date.now.addingTimeInterval(300))
                    HStack {
                        TextField("Amount", text: $amountText).keyboardType(.decimalPad)
                        Text(log.unit.label(for: Double(amountText) ?? 2)).foregroundStyle(.secondary)
                    }
                    TextField("Note (optional)", text: $note, axis: .vertical)
                } footer: {
                    Text(log.slotMinutes.map { "Your \(SupplementFormat.clock($0)) entry." } ?? "An as-needed entry.")
                }
                if let errorMessage {
                    Section { Text(errorMessage).foregroundStyle(AIscendTheme.Colors.warning) }
                }
                Section {
                    Button("Remove this entry", role: .destructive) { confirmingDelete = true }
                }
            }
            .navigationTitle(store.supplement(id: log.supplementID)?.name ?? "Entry")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save) }
            }
            .confirmationDialog("Remove this entry?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button("Remove", role: .destructive) {
                    store.deleteLog(log)
                    dismiss()
                }
            }
        }
        .presentationDetents([.medium, .large])
        .preferredColorScheme(.dark)
    }

    private func save() {
        guard let amount = Double(amountText.replacingOccurrences(of: ",", with: ".")) else {
            errorMessage = SupplementError.invalidAmount.errorDescription
            return
        }
        do {
            try store.updateLog(log, takenAt: takenAt, amount: amount, note: note)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - Detail and history

struct SupplementDetailView: View {
    @ObservedObject var store: SupplementStore
    let supplementID: String
    let onChanged: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var editing: Supplement?
    @State private var editingLog: SupplementLog?
    @State private var confirmingDelete = false

    var body: some View {
        if let supplement = store.supplement(id: supplementID) {
            content(supplement)
        } else {
            Text("This supplement was removed.")
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
        }
    }

    private func content(_ supplement: Supplement) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                SupplementBottleCard(supplement: supplement)
                    .frame(maxWidth: 200)
                    .frame(maxWidth: .infinity)

                VStack(alignment: .leading, spacing: 6) {
                    if let details = supplement.productDetails {
                        Text(details).aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    }
                    Text(scheduleText(supplement))
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    Text("Your entry: \(supplement.servingText) each time.")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                }
                .routineHomeCard()

                history(supplement)

                VStack(spacing: AIscendTheme.Spacing.small) {
                    Button { editing = supplement } label: {
                        AIscendButtonLabel(title: "Edit", leadingSymbol: "pencil")
                    }
                    .buttonStyle(AIscendButtonStyle(variant: .secondary))
                    Button {
                        store.setArchived(supplement.id, !supplement.isArchived)
                        onChanged()
                        if !supplement.isArchived { dismiss() }
                    } label: {
                        AIscendButtonLabel(title: supplement.isArchived ? "Restore" : "Archive", leadingSymbol: supplement.isArchived ? "tray.and.arrow.up" : "archivebox")
                    }
                    .buttonStyle(AIscendButtonStyle(variant: .ghost))
                    Text("Archiving hides it and stops reminders. History is kept.")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                    Button("Delete with all its history", role: .destructive) { confirmingDelete = true }
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .frame(minHeight: 44)
                }
            }
            .padding(AIscendTheme.Spacing.screenInset)
        }
        .background(AIscendBackdrop().ignoresSafeArea())
        .navigationTitle(supplement.name)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editing) { item in
            SupplementEditorSheet(store: store, initial: item, isNew: false, onSaved: onChanged)
        }
        .sheet(item: $editingLog) { log in
            SupplementLogSheet(store: store, log: log)
        }
        .confirmationDialog("Delete \(supplement.name)?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                store.delete(supplement.id)
                onChanged()
                dismiss()
            }
        } message: {
            Text("Removes it and every logged entry from this iPhone. This can’t be undone. Archive instead to keep the history.")
        }
    }

    private func scheduleText(_ supplement: Supplement) -> String {
        let times = supplement.schedule.times
        guard !times.isEmpty else { return "As needed, no schedule." }
        let days = supplement.schedule.weekdays.isEmpty
            ? "every day"
            : supplement.schedule.weekdays.sorted().map { Calendar.current.shortWeekdaySymbols[$0 - 1] }.joined(separator: ", ")
        return "\(times.map(SupplementFormat.clock).joined(separator: ", ")), \(days)\(supplement.remindersEnabled ? " · reminders on" : "")"
    }

    /// Last 14 days, newest first. Days with nothing logged say so plainly.
    private func history(_ supplement: Supplement) -> some View {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let days = (0..<14).compactMap { calendar.date(byAdding: .day, value: -$0, to: today) }
        return VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            RoutineHomeSectionTitle(title: "Last 14 days")
            ForEach(days, id: \.self) { day in
                let key = PlanDay.key(for: day)
                let logs = store.logs(on: key, supplementID: supplement.id)
                let scheduled = supplement.schedule.isScheduled(onWeekday: calendar.component(.weekday, from: day)) && day >= calendar.startOfDay(for: supplement.createdAt)
                    ? supplement.schedule.times.count : 0
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(day.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        Spacer()
                        Text(scheduled > 0 ? "\(min(logs.count, scheduled)) of \(scheduled) logged" : (logs.isEmpty ? "—" : "\(logs.count) logged"))
                            .aiscendTextStyle(.caption, color: logs.isEmpty ? AIscendTheme.Colors.textMuted : AIscendTheme.Colors.textSecondary)
                            .monospacedDigit()
                    }
                    ForEach(logs) { log in
                        Button { editingLog = log } label: {
                            HStack {
                                Text("\(log.takenAt.formatted(date: .omitted, time: .shortened)) · \(log.amountText)\(log.note.map { " · \($0)" } ?? "")")
                                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                                    .lineLimit(1)
                                Spacer()
                                Image(systemName: "pencil").font(.caption).foregroundStyle(AIscendTheme.Colors.textMuted)
                            }
                            .frame(minHeight: 32)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Edit entry at \(log.takenAt.formatted(date: .omitted, time: .shortened))")
                    }
                }
                .padding(.vertical, 4)
                Divider().overlay(Color.white.opacity(0.06))
            }
        }
        .routineHomeCard()
    }
}

//
//  RoutineLearningViews.swift
//  AIscend
//
//  The Today page's two quiet rows and what they open: the Learning area
//  (guides, why each session is in the routine, sources, and what's still under
//  review) and the activity picker that decides what appears in the day.
//

import SwiftUI
import UserNotifications

// MARK: - Rows under the plan

struct RoutineLearnAndActivitiesRows: View {
    let activityCount: Int
    let onOpenLearning: () -> Void
    let onOpenActivities: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            row(
                symbol: "book.pages.fill",
                title: "Guides and sources",
                detail: "Why each step is here, lessons and sources",
                action: onOpenLearning,
                identifier: "routine-learning-open"
            )
            Rectangle().fill(AIscendTheme.Colors.divider).frame(height: 1).padding(.leading, 56)
            row(
                symbol: "slider.horizontal.3",
                title: "Activities",
                detail: activityCount == 0 ? "Add oral care, neck mobility or a morning wake-up" : "\(activityCount) added. Change what's in your day",
                action: onOpenActivities,
                identifier: "routine-activities-open"
            )
        }
        .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous).stroke(Color.white.opacity(0.055), lineWidth: 1))
    }

    private func row(symbol: String, title: String, detail: String, action: @escaping () -> Void, identifier: String) -> some View {
        Button(action: action) {
            HStack(spacing: AIscendTheme.Spacing.small) {
                Image(systemName: symbol)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(AIscendTheme.Colors.accentGlow.opacity(0.12)))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    Text(detail)
                        .font(.system(size: 12))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
            }
            .padding(.horizontal, AIscendTheme.Spacing.small)
            .padding(.vertical, 10)
            .frame(minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }
}

// MARK: - Learning

struct RoutineLearningSheet: View {
    /// Nil when there's no skin care guide to show (Skin Labs product routines).
    let onOpenSkinCareGuide: ((SkinCareSessionPeriod) -> Void)?
    let onOpenActivities: () -> Void
    /// Cendi's lesson library (LearnView), owned by the Learn feature.
    var onOpenLessons: (() -> Void)?
    @Environment(\.dismiss) private var dismiss
    @State private var sourcesFor: CareSession?

    private let sessions: [CareSession] = [
        CareSessionCatalogue.brushing,
        CareSessionCatalogue.flossing,
        CareSessionCatalogue.waterFlossing,
        CareSessionCatalogue.whitening(productMinutes: nil),
        CareSessionCatalogue.neckMobility,
        CareSessionCatalogue.chinTucks
    ]

    var body: some View {
        NavigationStack {
            List {
                if let onOpenLessons {
                    Section {
                        Button(action: onOpenLessons) {
                            Label("Lessons with Cendi", systemImage: "graduationcap")
                        }
                    } footer: {
                        Text("Short lessons on the theory behind your routine.")
                    }
                }
                if let onOpenSkinCareGuide {
                    Section {
                        ForEach(SkinCareSessionPeriod.allCases) { period in
                            Button {
                                onOpenSkinCareGuide(period)
                            } label: {
                                Label("\(period.shortTitle) skin care: why each step", systemImage: period.symbol)
                            }
                        }
                    } header: {
                        Text("Guides")
                    } footer: {
                        Text("The routine guide explains each step's purpose, amount and technique.")
                    }
                }

                Section {
                    ForEach(sessions) { session in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(session.title)
                                    .font(.system(size: 15, weight: .bold, design: .rounded))
                                if session.isOptional {
                                    Text("Optional")
                                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2)
                                        .background(Color.white.opacity(0.08), in: Capsule())
                                }
                            }
                            Text(session.purpose)
                                .font(.system(size: 13))
                                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                            Button("Sources (\(session.sources.count))") { sourcesFor = session }
                                .font(.system(size: 13, weight: .bold, design: .rounded))
                                .foregroundStyle(AIscendTheme.Colors.accentGlow)
                                .buttonStyle(.borderless)
                        }
                        .padding(.vertical, 4)
                    }
                    Button("Add any of these to my day", action: onOpenActivities)
                } header: {
                    Text("Sessions and why they're here")
                } footer: {
                    Text("Each source backs specific instructions. None of them reviews AIscend or your routine as a whole.")
                }

                Section {
                    ForEach(CareSessionCatalogue.awaitingReview) { review in
                        DisclosureGroup {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(review.whyUnavailable)
                                    .font(.system(size: 13))
                                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                                Text("Before it could be offered:")
                                    .font(.system(size: 12, weight: .bold, design: .rounded))
                                    .padding(.top, 2)
                                ForEach(review.reviewNeeded, id: \.self) { line in
                                    Text("• \(line)")
                                        .font(.system(size: 12.5))
                                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                            .padding(.vertical, 4)
                        } label: {
                            Label(review.title, systemImage: "hourglass")
                        }
                    }
                } header: {
                    Text("Not available yet")
                } footer: {
                    Text("These stay off until their technique and claims have been checked against reliable guidance.")
                }
            }
            .scrollContentBackground(.hidden)
            .background(AIscendBackdrop())
            .navigationTitle("Guides and sources")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .sheet(item: $sourcesFor) { session in
                CareSourcesSheet(session: session)
                    .presentationDetents([.medium, .large])
            }
        }
        .preferredColorScheme(.dark)
        .accessibilityIdentifier("routine-learning")
    }
}

// MARK: - Activities

struct CareActivitiesSheet: View {
    let appNotificationsEnabled: Bool

    @ObservedObject private var store = CareRoutineStore.shared
    @ObservedObject private var wakeUp = WakeUpStore.shared
    @Environment(\.dismiss) private var dismiss
    @State private var draft = CareRoutineStore.shared.preferences
    @State private var reminderStatus: CareReminderScheduler.Status?
    @State private var showingWakeUp = false
    @State private var whiteningMinutesText = CareRoutineStore.shared.preferences.whiteningMinutes.map(String.init) ?? ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button { showingWakeUp = true } label: {
                        HStack {
                            Label("Morning wake-up", systemImage: "alarm")
                            Spacer()
                            Text(wakeUp.preferences.enabled ? wakeUp.preferences.timeLabel : "Off")
                                .foregroundStyle(AIscendTheme.Colors.textMuted)
                        }
                    }
                    .accessibilityIdentifier("activities-wake-up")
                    Toggle("Gentle neck mobility", isOn: $draft.neckMobilityEnabled)
                    if draft.neckMobilityEnabled {
                        CareWeekdayPicker(weekdays: $draft.neckMobilityWeekdays)
                    }
                    Toggle("Chin tucks", isOn: $draft.chinTucksEnabled)
                    if draft.chinTucksEnabled {
                        CareWeekdayPicker(weekdays: $draft.chinTucksWeekdays)
                    }
                } header: {
                    Text("Movement")
                } footer: {
                    Text("Neck mobility uses two NHS flexibility exercises. The NHS suggests flexibility work at least twice a week. Chin tucks are an NHS physiotherapy exercise; the sources give no set frequency, so you pick the days.")
                }

                Section {
                    Toggle("Brush morning and night", isOn: $draft.brushingEnabled)
                        .accessibilityIdentifier("activities-brushing")
                    Toggle("Floss or interdental brushes", isOn: $draft.flossEnabled)
                    Toggle("Water flosser", isOn: $draft.waterFlossEnabled)
                } header: {
                    Text("Oral care")
                } footer: {
                    Text("Twice-daily brushing is standard NHS advice. Cleaning between teeth is shown as optional; floss and a water flosser are alternatives, so you don't need both.")
                }

                Section {
                    Toggle("Teeth whitening", isOn: $draft.whiteningEnabled)
                    if draft.whiteningEnabled {
                        Text("Only add the days and wear time your product's instructions or your dentist give. The NHS advises whitening through a dental professional.")
                            .font(.system(size: 12.5))
                            .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        CareWeekdayPicker(weekdays: $draft.whiteningWeekdays)
                        TextField("Wear time in minutes (from the instructions)", text: $whiteningMinutesText)
                            .keyboardType(.numberPad)
                    }
                } footer: {
                    Text("AIscend doesn't suggest a whitening schedule. With no days picked, it won't appear.")
                }

                Section {
                    Toggle("Brushing reminders", isOn: $draft.oralRemindersEnabled)
                        .disabled(!draft.hasOralCare)
                    if draft.oralRemindersEnabled {
                        DatePicker("Morning", selection: minutesBinding(\.oralMorningMinutes), displayedComponents: .hourAndMinute)
                            .disabled(!draft.brushingEnabled)
                        DatePicker("Evening", selection: minutesBinding(\.oralEveningMinutes), displayedComponents: .hourAndMinute)
                    }
                    if let reminderStatus {
                        Text(reminderStatusText(reminderStatus))
                            .font(.system(size: 12.5))
                            .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    }
                } header: {
                    Text("Reminders")
                } footer: {
                    Text("Standard notifications. They follow silent mode and Focus. Turn this off any time.")
                }
            }
            .scrollContentBackground(.hidden)
            .background(AIscendBackdrop())
            .navigationTitle("Activities")
            .sheet(isPresented: $showingWakeUp) {
                WakeUpSettingsView(appNotificationsEnabled: appNotificationsEnabled)
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await save() } }
                        .accessibilityIdentifier("activities-save")
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func minutesBinding(_ keyPath: WritableKeyPath<CareRoutinePreferences, Int>) -> Binding<Date> {
        Binding(
            get: {
                var c = DateComponents()
                c.hour = draft[keyPath: keyPath] / 60
                c.minute = draft[keyPath: keyPath] % 60
                return Calendar.current.date(from: c) ?? .now
            },
            set: { date in
                let c = Calendar.current.dateComponents([.hour, .minute], from: date)
                draft[keyPath: keyPath] = (c.hour ?? 0) * 60 + (c.minute ?? 0)
            }
        )
    }

    private func reminderStatusText(_ status: CareReminderScheduler.Status) -> String {
        switch status {
        case .off: "Reminders are off."
        case .scheduled: "Scheduled. iOS confirmed the reminders."
        case .blockedInSettings: "Notifications are off for AIscend in iPhone Settings."
        case .offInApp: "All notifications are off in AIscend's Notifications settings."
        case .notConfirmed: "iOS didn't confirm the reminders. Try saving again."
        }
    }

    private func save() async {
        var next = draft
        let minutes = Int(whiteningMinutesText.trimmingCharacters(in: .whitespaces))
        next.whiteningMinutes = minutes.flatMap { (1...120).contains($0) ? $0 : nil }
        if !next.hasOralCare { next.oralRemindersEnabled = false }
        store.setPreferences(next)
        draft = next
        if next.oralRemindersEnabled, appNotificationsEnabled {
            _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
        }
        let status = await CareReminderScheduler.apply(next, appNotificationsEnabled: appNotificationsEnabled)
        reminderStatus = status
        AIscendHaptics.selection()
        if status == .off || status == .scheduled { dismiss() }
    }
}

struct CareWeekdayPicker: View {
    @Binding var weekdays: [Int]
    private static let order = [2, 3, 4, 5, 6, 7, 1]

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Self.order, id: \.self) { weekday in
                let on = weekdays.contains(weekday)
                Button {
                    if on { weekdays.removeAll { $0 == weekday } } else { weekdays.append(weekday) }
                } label: {
                    Text(Calendar.current.veryShortWeekdaySymbols[weekday - 1])
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .foregroundStyle(on ? Color.black : AIscendTheme.Colors.textPrimary)
                        .background(Circle().fill(on ? AIscendTheme.Colors.accentGlow : Color.white.opacity(0.08)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Calendar.current.weekdaySymbols[weekday - 1])
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}

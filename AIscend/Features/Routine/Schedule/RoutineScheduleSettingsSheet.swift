//
//  RoutineScheduleSettingsSheet.swift
//  AIscend
//

import SwiftUI

/// Edit wake, bed and work times after the quiz. Routine timing updates on save.
struct RoutineScheduleSettingsSheet: View {
    let onSave: (RoutineLifestyleProfile) -> Void
    let onRetakeQuiz: (() -> Void)?

    @Environment(\.dismiss) private var dismiss
    @State private var draft: RoutineLifestyleProfile

    init(
        lifestyle: RoutineLifestyleProfile,
        onSave: @escaping (RoutineLifestyleProfile) -> Void,
        onRetakeQuiz: (() -> Void)? = nil
    ) {
        var seeded = lifestyle
        seeded.wakeUpHour = seeded.wakeUpHour ?? 7
        seeded.wakeUpMinute = seeded.wakeUpMinute ?? 0
        seeded.bedTimeHour = seeded.bedTimeHour ?? 22
        seeded.bedTimeMinute = seeded.bedTimeMinute ?? 30
        seeded.workSchoolStartHour = seeded.workSchoolStartHour ?? 9
        seeded.workSchoolStartMinute = seeded.workSchoolStartMinute ?? 0
        seeded.workSchoolEndHour = seeded.workSchoolEndHour ?? 17
        seeded.workSchoolEndMinute = seeded.workSchoolEndMinute ?? 0
        _draft = State(initialValue: seeded)
        self.onSave = onSave
        self.onRetakeQuiz = onRetakeQuiz
    }

    var body: some View {
        NavigationStack {
            Form {
                if let accountability = draft.sleepAccountability {
                    Section {
                        SleepNudgeBanner(
                            accountability: accountability,
                            actionTitle: accountability.needsNudge ? "Fix my bedtime" : nil,
                            action: accountability.needsNudge ? {
                                AnalyticsManager.logRaw("sleep_fix_it_tapped", parameters: [
                                    "source_screen": "schedule_settings",
                                    "planned_sleep_minutes": accountability.plannedMinutes
                                ])
                                withAnimation(.smooth) { draft.applySuggestedBedtime() }
                            } : nil
                        )
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                    }
                }

                Section("Sleep") {
                    timePicker("Wake up", hour: \.wakeUpHour, minute: \.wakeUpMinute, symbol: "sunrise.fill")
                    timePicker("Bed time", hour: \.bedTimeHour, minute: \.bedTimeMinute, symbol: "moon.stars.fill")
                }

                Section("Work or school") {
                    timePicker("Starts", hour: \.workSchoolStartHour, minute: \.workSchoolStartMinute, symbol: "briefcase.fill")
                    timePicker("Ends", hour: \.workSchoolEndHour, minute: \.workSchoolEndMinute, symbol: "door.left.hand.open")

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Active days")
                        HStack(spacing: 6) {
                            ForEach(RoutineWeekday.allCases) { day in
                                let isOn = draft.activeDays.contains(day)
                                Button {
                                    if isOn {
                                        draft.activeDays.remove(day)
                                    } else {
                                        draft.activeDays.insert(day)
                                    }
                                } label: {
                                    Text(String(day.shortTitle.prefix(2)))
                                        .font(.system(size: 13, weight: .bold, design: .rounded))
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 34)
                                        .foregroundStyle(isOn ? .black : .white)
                                        .background(
                                            Capsule().fill(isOn ? EntryOnboardingStyle.purpleSoft : Color.white.opacity(0.08))
                                        )
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(day.title)
                                .accessibilityAddTraits(isOn ? .isSelected : [])
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section("Preferences") {
                    Picker("Typical day", selection: $draft.dayActivity) {
                        ForEach(RoutineDayActivity.allCases) { Text($0.title).tag($0) }
                    }
                    Picker("Workouts", selection: $draft.workoutPreference) {
                        ForEach(RoutineWorkoutPreference.allCases) { Text($0.title).tag($0) }
                    }
                    Picker("Meals", selection: $draft.mealTimingPreference) {
                        ForEach(RoutineMealTimingPreference.allCases) { Text($0.title).tag($0) }
                    }
                }

                if let onRetakeQuiz {
                    Section {
                        Button {
                            dismiss()
                            onRetakeQuiz()
                        } label: {
                            Label("Retake schedule quiz", systemImage: "arrow.counterclockwise")
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(AIscendTheme.Colors.appBackground.ignoresSafeArea())
            .navigationTitle("Schedule & sleep")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        onSave(draft)
                        dismiss()
                    }
                    .fontWeight(.bold)
                    .disabled(draft.activeDays.isEmpty)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func timePicker(
        _ title: String,
        hour: WritableKeyPath<RoutineLifestyleProfile, Int?>,
        minute: WritableKeyPath<RoutineLifestyleProfile, Int?>,
        symbol: String
    ) -> some View {
        let binding = Binding<Date> {
            Calendar.current.date(
                from: DateComponents(
                    calendar: .current,
                    hour: draft[keyPath: hour] ?? 0,
                    minute: draft[keyPath: minute] ?? 0
                )
            ) ?? .now
        } set: { newValue in
            let components = Calendar.current.dateComponents([.hour, .minute], from: newValue)
            draft[keyPath: hour] = components.hour
            draft[keyPath: minute] = components.minute
        }

        return DatePicker(selection: binding, displayedComponents: .hourAndMinute) {
            Label(title, systemImage: symbol)
        }
    }
}

#Preview {
    RoutineScheduleSettingsSheet(lifestyle: RoutineLifestyleProfile(), onSave: { _ in })
}

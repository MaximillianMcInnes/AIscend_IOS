//
//  EntryLifestyleOnboardingPage.swift
//  AIscend
//

import SwiftUI

struct EntryLifestyleOnboardingPage: View {
    @Binding var lifestyle: RoutineLifestyleProfile

    var body: some View {
        EntryOnboardingPageContainer(
            title: "Map your actual day",
            subtitle: "Set the routine anchors AIScend should build around: sleep, work or school, movement, meals, and training windows.",
            usesTypewriterSubtitle: false
        ) {
            VStack(spacing: 18) {
                schedulePanel
                activeDaysPanel
                activityPanel
                preferencesPanel
                routinePreviewPanel
            }
        }
    }

    private var schedulePanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeader("Required times", symbol: "clock.fill")

            RoutineTimeField(
                title: "Wake-up",
                valueLabel: lifestyle.wakeUpHour == nil ? "7:00 AM" : lifestyle.wakeLabel,
                isSet: lifestyle.wakeUpHour != nil,
                selection: timeBinding(
                    hour: \.wakeUpHour,
                    minute: \.wakeUpMinute,
                    fallbackHour: 7,
                    fallbackMinute: 0
                ),
                markCurrentValue: {
                    setTime(hour: \.wakeUpHour, minute: \.wakeUpMinute, fallbackHour: 7, fallbackMinute: 0)
                }
            )

            RoutineTimeField(
                title: "Bed time",
                valueLabel: lifestyle.bedTimeHour == nil ? "10:30 PM" : lifestyle.bedLabel,
                isSet: lifestyle.bedTimeHour != nil,
                selection: timeBinding(
                    hour: \.bedTimeHour,
                    minute: \.bedTimeMinute,
                    fallbackHour: 22,
                    fallbackMinute: 30
                ),
                markCurrentValue: {
                    setTime(hour: \.bedTimeHour, minute: \.bedTimeMinute, fallbackHour: 22, fallbackMinute: 30)
                }
            )

            RoutineTimeField(
                title: "Work / school start",
                valueLabel: lifestyle.workSchoolStartHour == nil ? "9:00 AM" : lifestyle.workSchoolStartLabel,
                isSet: lifestyle.workSchoolStartHour != nil,
                selection: timeBinding(
                    hour: \.workSchoolStartHour,
                    minute: \.workSchoolStartMinute,
                    fallbackHour: 9,
                    fallbackMinute: 0
                ),
                markCurrentValue: {
                    setTime(hour: \.workSchoolStartHour, minute: \.workSchoolStartMinute, fallbackHour: 9, fallbackMinute: 0)
                }
            )

            RoutineTimeField(
                title: "Work / school end",
                valueLabel: lifestyle.workSchoolEndHour == nil ? "5:00 PM" : lifestyle.workSchoolEndLabel,
                isSet: lifestyle.workSchoolEndHour != nil,
                selection: timeBinding(
                    hour: \.workSchoolEndHour,
                    minute: \.workSchoolEndMinute,
                    fallbackHour: 17,
                    fallbackMinute: 0
                ),
                markCurrentValue: {
                    setTime(hour: \.workSchoolEndHour, minute: \.workSchoolEndMinute, fallbackHour: 17, fallbackMinute: 0)
                }
            )
        }
        .padding(18)
        .background(panelBackground)
    }

    private var activeDaysPanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionHeader("Active days", symbol: "calendar")

            HStack(spacing: 8) {
                ForEach(RoutineWeekday.allCases) { day in
                    Button {
                        EntryOnboardingHaptics.selection()
                        toggle(day)
                    } label: {
                        Text(day.shortTitle)
                            .font(.system(size: 16, weight: .black, design: .rounded))
                            .foregroundStyle(lifestyle.activeDays.contains(day) ? .white : Color.white.opacity(0.50))
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                            .background(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(lifestyle.activeDays.contains(day) ? EntryOnboardingStyle.purple.opacity(0.28) : Color.white.opacity(0.07))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(lifestyle.activeDays.contains(day) ? EntryOnboardingStyle.purpleSoft.opacity(0.70) : Color.white.opacity(0.06), lineWidth: 1)
                            )
                    }
                    .buttonStyle(EntryOnboardingTactileButtonStyle())
                    .accessibilityLabel(day.title)
                }
            }

            Text(lifestyle.activeDaysLabel)
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(lifestyle.activeDays.isEmpty ? Color.red.opacity(0.82) : EntryOnboardingStyle.mutedText)
        }
        .padding(18)
        .background(panelBackground)
    }

    private var activityPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeader("Day activity", symbol: "figure.walk")

            ForEach(RoutineDayActivity.allCases) { activity in
                Button {
                    EntryOnboardingHaptics.selection()
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                        lifestyle.dayActivity = activity
                    }
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: activity.symbol)
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(activity == lifestyle.dayActivity ? EntryOnboardingStyle.purpleSoft : Color.white.opacity(0.50))
                            .frame(width: 34, height: 34)
                            .background(Circle().fill(Color.white.opacity(0.07)))

                        VStack(alignment: .leading, spacing: 3) {
                            Text(activity.title)
                                .font(.system(size: 16, weight: .heavy, design: .rounded))
                                .foregroundStyle(.white)

                            Text(activity.detail)
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                .foregroundStyle(EntryOnboardingStyle.mutedText)
                        }

                        Spacer(minLength: 0)

                        Image(systemName: activity == lifestyle.dayActivity ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundStyle(activity == lifestyle.dayActivity ? EntryOnboardingStyle.purpleSoft : Color.white.opacity(0.22))
                    }
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(activity == lifestyle.dayActivity ? EntryOnboardingStyle.purple.opacity(0.16) : Color.white.opacity(0.055))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .stroke(activity == lifestyle.dayActivity ? EntryOnboardingStyle.purpleSoft.opacity(0.45) : Color.white.opacity(0.055), lineWidth: 1)
                    )
                }
                .buttonStyle(EntryOnboardingTactileButtonStyle())
            }
        }
        .padding(18)
        .background(panelBackground)
    }

    private var preferencesPanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionHeader("Optional preferences", symbol: "slider.horizontal.3")

            preferenceChips(
                title: "Workout",
                options: RoutineWorkoutPreference.allCases,
                selection: $lifestyle.workoutPreference
            )

            preferenceChips(
                title: "Meals",
                options: RoutineMealTimingPreference.allCases,
                selection: $lifestyle.mealTimingPreference
            )
        }
        .padding(18)
        .background(panelBackground)
    }

    private var routinePreviewPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeader("Starter preview", symbol: "sparkles")

            if lifestyle.starterRecommendations.isEmpty {
                Text("Set the required times to preview the first version of your day.")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(EntryOnboardingStyle.mutedText)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ForEach(lifestyle.starterRecommendations.prefix(4)) { item in
                    HStack(spacing: 11) {
                        Text(item.timeLabel)
                            .font(.system(size: 12, weight: .black, design: .rounded))
                            .foregroundStyle(.white)
                            .monospacedDigit()
                            .frame(width: 76, alignment: .leading)

                        VStack(alignment: .leading, spacing: 3) {
                            Text(item.title)
                                .font(.system(size: 14, weight: .heavy, design: .rounded))
                                .foregroundStyle(.white)

                            Text(item.detail)
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                                .foregroundStyle(EntryOnboardingStyle.mutedText)
                                .lineLimit(2)
                                .minimumScaleFactor(0.86)
                        }
                    }
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Color.white.opacity(0.055))
                    )
                }
            }
        }
        .padding(18)
        .background(panelBackground)
    }

    private var panelBackground: some View {
        RoundedRectangle(cornerRadius: 24, style: .continuous)
            .fill(EntryOnboardingStyle.panelStrong)
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(Color.white.opacity(0.07), lineWidth: 1)
            )
    }

    private func sectionHeader(_ title: String, symbol: String) -> some View {
        HStack(spacing: 9) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(EntryOnboardingStyle.purpleSoft)

            Text(title)
                .font(.system(size: 15, weight: .black, design: .rounded))
                .foregroundStyle(.white)
        }
    }

    private func preferenceChips<Option: Identifiable & Hashable>(
        title: String,
        options: [Option],
        selection: Binding<Option>
    ) -> some View where Option.ID == String, Option: RoutinePreferenceTitleProviding {
        VStack(alignment: .leading, spacing: 9) {
            Text(title)
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(EntryOnboardingStyle.mutedText)

            HStack(spacing: 8) {
                ForEach(options) { option in
                    Button {
                        EntryOnboardingHaptics.selection()
                        selection.wrappedValue = option
                    } label: {
                        Text(option.title)
                            .font(.system(size: 13, weight: .heavy, design: .rounded))
                            .foregroundStyle(selection.wrappedValue == option ? .white : Color.white.opacity(0.58))
                            .lineLimit(1)
                            .minimumScaleFactor(0.82)
                            .frame(maxWidth: .infinity)
                            .frame(height: 40)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(selection.wrappedValue == option ? EntryOnboardingStyle.purple.opacity(0.24) : Color.white.opacity(0.07))
                            )
                            .overlay(
                                Capsule(style: .continuous)
                                    .stroke(selection.wrappedValue == option ? EntryOnboardingStyle.purpleSoft.opacity(0.62) : Color.white.opacity(0.06), lineWidth: 1)
                            )
                    }
                    .buttonStyle(EntryOnboardingTactileButtonStyle())
                }
            }
        }
    }

    private func toggle(_ day: RoutineWeekday) {
        withAnimation(.spring(response: 0.26, dampingFraction: 0.82)) {
            if lifestyle.activeDays.contains(day) {
                lifestyle.activeDays.remove(day)
            } else {
                lifestyle.activeDays.insert(day)
            }
        }
    }

    private func timeBinding(
        hour: WritableKeyPath<RoutineLifestyleProfile, Int?>,
        minute: WritableKeyPath<RoutineLifestyleProfile, Int?>,
        fallbackHour: Int,
        fallbackMinute: Int
    ) -> Binding<Date> {
        Binding {
            date(
                hour: lifestyle[keyPath: hour] ?? fallbackHour,
                minute: lifestyle[keyPath: minute] ?? fallbackMinute
            )
        } set: { newValue in
            let components = Calendar.current.dateComponents([.hour, .minute], from: newValue)
            lifestyle[keyPath: hour] = components.hour ?? fallbackHour
            lifestyle[keyPath: minute] = components.minute ?? fallbackMinute
        }
    }

    private func setTime(
        hour: WritableKeyPath<RoutineLifestyleProfile, Int?>,
        minute: WritableKeyPath<RoutineLifestyleProfile, Int?>,
        fallbackHour: Int,
        fallbackMinute: Int
    ) {
        lifestyle[keyPath: hour] = fallbackHour
        lifestyle[keyPath: minute] = fallbackMinute
    }

    private func date(hour: Int, minute: Int) -> Date {
        Calendar.current.date(
            from: DateComponents(
                calendar: .current,
                hour: hour,
                minute: minute
            )
        ) ?? .now
    }
}

private protocol RoutinePreferenceTitleProviding {
    var title: String { get }
}

extension RoutineWorkoutPreference: RoutinePreferenceTitleProviding {}
extension RoutineMealTimingPreference: RoutinePreferenceTitleProviding {}

private struct RoutineTimeField: View {
    let title: String
    let valueLabel: String
    let isSet: Bool
    @Binding var selection: Date
    let markCurrentValue: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 7) {
                    Text(title)
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)

                    Text(isSet ? "Set" : "Required")
                        .font(.system(size: 10, weight: .black, design: .rounded))
                        .foregroundStyle(isSet ? EntryOnboardingStyle.mint : EntryOnboardingStyle.purpleSoft)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Capsule(style: .continuous).fill(Color.white.opacity(0.07)))
                }

                Text(valueLabel)
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(EntryOnboardingStyle.mutedText)
                    .monospacedDigit()
            }

            Spacer(minLength: 0)

            if !isSet {
                Button {
                    EntryOnboardingHaptics.selection()
                    markCurrentValue()
                } label: {
                    Image(systemName: "checkmark")
                        .font(.system(size: 13, weight: .black))
                        .foregroundStyle(.white)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(EntryOnboardingStyle.purple.opacity(0.34)))
                        .overlay(Circle().stroke(EntryOnboardingStyle.purpleSoft.opacity(0.55), lineWidth: 1))
                }
                .buttonStyle(EntryOnboardingTactileButtonStyle())
                .accessibilityLabel("Use displayed \(title.lowercased()) time")
            }

            DatePicker(title, selection: $selection, displayedComponents: .hourAndMinute)
                .labelsHidden()
                .datePickerStyle(.compact)
                .tint(EntryOnboardingStyle.purpleSoft)
                .colorScheme(.dark)
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 62)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color.white.opacity(0.055))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(isSet ? Color.white.opacity(0.07) : EntryOnboardingStyle.purpleSoft.opacity(0.42), lineWidth: 1)
        )
    }
}

#Preview {
    EntryLifestyleOnboardingPage(lifestyle: .constant(RoutineLifestyleProfile()))
        .background(Color.black)
}

//
//  GlowPlanIntakeView.swift
//  AIscend
//
//  A short, progressive intake: only questions that change the plan, follow-ups
//  only when an earlier answer makes them relevant, and every answer optional.
//  Nothing here is inferred from the user's face.
//

import SwiftUI

struct GlowPlanIntakeView: View {
    let onSave: (GlowPlanPreferences) -> Void
    let onCancel: () -> Void

    @State private var prefs: GlowPlanPreferences

    init(initial: GlowPlanPreferences, onSave: @escaping (GlowPlanPreferences) -> Void, onCancel: @escaping () -> Void) {
        _prefs = State(initialValue: initial)
        self.onSave = onSave
        self.onCancel = onCancel
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    Text("Answer what's useful and skip the rest. Unknown stays unknown — your plan only adds what fits your answers.")
                        .font(.system(size: 14))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)

                    goalsSection
                    if prefs.priorities.contains(.hair) { hairSection }
                    if prefs.priorities.contains(.facialHair) { facialHairSection }
                    if prefs.priorities.contains(.brows) { browSection }
                    if prefs.priorities.contains(.glasses) || prefs.wearsGlasses == true { glassesSection }
                    if prefs.priorities.contains(.fitness) { movementSection }
                    timeSection
                    habitsSection
                }
                .padding(AIscendTheme.Spacing.medium)
            }
            .background(AIscendTheme.Colors.appBackground.ignoresSafeArea())
            .navigationTitle("Your goals")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: onCancel) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { onSave(prefs) }
                        .accessibilityIdentifier("glow-plan-intake-save")
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    // MARK: Sections

    private var goalsSection: some View {
        section("What do you want to work on?") {
            chips(GlowPlanPriority.allCases, selected: { prefs.priorities.contains($0) }, title: \.title) { toggle(&prefs.priorities, $0) }
            subheading("How do you want to come across? Pick any.")
            chips(GlowPlanPresentation.allCases, selected: { prefs.presentation.contains($0) }, title: \.title) { toggle(&prefs.presentation, $0) }
            TextField("Or describe it in your own words", text: $prefs.customPresentation)
                .textFieldStyle(.plain)
                .padding(12)
                .background(AIscendTheme.Colors.fieldFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
        }
    }

    private var hairSection: some View {
        section("Your hair") {
            subheading("Texture")
            single(GlowPlanHairTexture.allCases, value: $prefs.hairTexture, title: \.title)
            subheading("Current length")
            single(GlowPlanHairLength.allCases, value: $prefs.hairLength, title: \.title)
            subheading("Daily styling")
            chips(GlowPlanStylingTolerance.allCases, selected: { prefs.stylingTolerance == $0 }, title: \.title) { prefs.stylingTolerance = $0 }
            Toggle("I wear a protective style", isOn: $prefs.hasProtectiveStyle)
            yesNo("Can you get to a barber or stylist?", value: $prefs.hasBarberAccess)
        }
    }

    private var facialHairSection: some View {
        section("Facial hair") {
            subheading("How much grows?")
            single(GlowPlanFacialHair.allCases, value: $prefs.facialHair, title: \.title)
            if prefs.facialHair == .light || prefs.facialHair == .full {
                yesNo("Do you want to keep facial hair?", value: $prefs.wantsFacialHair)
                if prefs.wantsFacialHair != false {
                    subheading("Style you have or want")
                    single(GlowPlanFacialHairStyle.allCases, value: $prefs.facialHairStyle, title: \.title)
                }
                Toggle("It's fine for work or school", isOn: $prefs.facialHairAllowed)
            }
        }
    }

    private var browSection: some View {
        section("Brows") {
            subheading("What look do you want?")
            single(GlowPlanBrowLook.allCases, value: $prefs.browLook, title: \.title)
            if prefs.browLook == .moreDefined {
                yesNo("Happy to try a removable brow product?", value: $prefs.reversibleCosmeticsOK)
                yesNo("Interested in a professional tint later?", value: $prefs.tintInterest)
                if prefs.tintInterest == true {
                    yesNo("Can you get to a brow professional?", value: $prefs.hasBrowProfessionalAccess)
                    exclusionToggle(.dyeReaction)
                }
                exclusionToggle(.irritatedEyeArea)
                exclusionToggle(.recentProcedure)
            }
        }
    }

    private var glassesSection: some View {
        section("Glasses") {
            yesNo("Do you wear glasses?", value: $prefs.wearsGlasses)
        }
    }

    private var movementSection: some View {
        section("Movement") {
            Toggle("Schedule two activity sessions a week", isOn: $prefs.movementOptIn)
            if prefs.movementOptIn {
                exclusionToggle(.exerciseRestriction)
            }
            Text("Sessions are their own time, separate from grooming. They aren't a treatment for a scan score.")
                .font(.system(size: 12))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
        }
    }

    private var timeSection: some View {
        section("Time, budget and age") {
            subheading("Age")
            single(GlowPlanAgeBand.allCases, value: $prefs.ageBand, title: \.title)
            subheading("Plan size")
            chips(GlowPlanCapacity.allCases, selected: { prefs.capacity == $0 }, title: \.title) { prefs.capacity = $0 }
            subheading("Daily grooming time")
            chips([5, 10, 15], selected: { prefs.dailyMinutes == $0 }, title: { "\($0) min" }) { prefs.dailyMinutes = $0 }
            subheading("Weekly project time")
            chips([20, 40, 60], selected: { prefs.weeklyProjectMinutes == $0 }, title: { "\($0) min" }) { prefs.weeklyProjectMinutes = $0 }
            Text(prefs.usesLowTimeScheduling
                 ? "Keeps your top project and pauses the rest until you have more time."
                 : "About 10–15 minutes of grooming a day, plus at most one project step.")
                .font(.system(size: 12))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
            subheading("Spending")
            single(GlowPlanBudget.allCases, value: $prefs.budget, title: \.title)
            subheading("Weekly review day")
            chips(Array(1...7), selected: { prefs.maintenanceWeekday == $0 }, title: { GlowPlanDates.shortWeekdayName($0) }) { prefs.maintenanceWeekday = $0 }
        }
    }

    private var habitsSection: some View {
        section("Already doing") {
            chips(GlowPlanExistingHabit.allCases, selected: { prefs.existingHabits.contains($0) }, title: \.title) { toggle(&prefs.existingHabits, $0) }
            Text("These stay visible as “already part of your routine” instead of new tasks.")
                .font(.system(size: 12))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
        }
    }

    // MARK: Building blocks

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            Text(title)
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .accessibilityAddTraits(.isHeader)
            content()
        }
        .tint(AIscendTheme.Colors.accentGlow)
        .foregroundStyle(AIscendTheme.Colors.textSecondary)
        .padding(AIscendTheme.Spacing.medium)
        .aiscendPanel(.muted)
    }

    private func subheading(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 13, weight: .semibold, design: .rounded))
            .foregroundStyle(AIscendTheme.Colors.textSecondary)
    }

    private func chips<Item: Hashable>(
        _ items: [Item],
        selected: @escaping (Item) -> Bool,
        title: @escaping (Item) -> String,
        onTap: @escaping (Item) -> Void
    ) -> some View {
        GlowPlanFlowRow(spacing: 8) {
            ForEach(items, id: \.self) { item in
                let isOn = selected(item)
                Button(title(item)) { onTap(item) }
                    .buttonStyle(GlowPlanChipButtonStyle(prominent: isOn))
                    .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
    }

    private func single<Item: Hashable>(_ items: [Item], value: Binding<Item?>, title: @escaping (Item) -> String) -> some View {
        chips(items, selected: { value.wrappedValue == $0 }, title: title) { item in
            value.wrappedValue = value.wrappedValue == item ? nil : item
        }
    }

    private func yesNo(_ question: String, value: Binding<Bool?>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            subheading(question)
            chips([true, false], selected: { value.wrappedValue == $0 }, title: { $0 ? "Yes" : "No" }) { item in
                value.wrappedValue = value.wrappedValue == item ? nil : item
            }
        }
    }

    private func exclusionToggle(_ exclusion: GlowPlanExclusion) -> some View {
        Toggle(exclusion.title, isOn: Binding(
            get: { prefs.exclusions.contains(exclusion) },
            set: { isOn in
                if isOn { prefs.exclusions.insert(exclusion) } else { prefs.exclusions.remove(exclusion) }
            }
        ))
        .font(.system(size: 14))
    }

    private func toggle<Item: Hashable>(_ set: inout Set<Item>, _ item: Item) {
        if set.contains(item) { set.remove(item) } else { set.insert(item) }
    }
}

//
//  BehavioralContextOnboarding.swift
//  AIscend
//

import SwiftUI

enum AscendRoutineOpportunity: String, CaseIterable, Identifiable, Codable, Sendable {
    case morning
    case afterWork = "after_work"
    case afterGym = "after_gym"
    case evening
    case custom

    var id: String { rawValue }
    var title: String {
        switch self {
        case .morning: "Morning"
        case .afterWork: "After school/work"
        case .afterGym: "After gym"
        case .evening: "Evening"
        case .custom: "Custom"
        }
    }
    var symbol: String {
        switch self {
        case .morning: "sunrise.fill"
        case .afterWork: "briefcase.fill"
        case .afterGym: "figure.strengthtraining.traditional"
        case .evening: "moon.stars.fill"
        case .custom: "slider.horizontal.3"
        }
    }
    var defaultTime: GrowthClockTime {
        switch self {
        case .morning: GrowthClockTime(hour: 8, minute: 0)
        case .afterWork: GrowthClockTime(hour: 18, minute: 0)
        case .afterGym: GrowthClockTime(hour: 19, minute: 0)
        case .evening: GrowthClockTime(hour: 21, minute: 0)
        case .custom: GrowthClockTime(hour: 20, minute: 0)
        }
    }
}

enum AscendContextAnchor: String, CaseIterable, Identifiable, Codable, Sendable {
    case wakeUp = "wake_up"
    case shower
    case brushTeeth = "brush_teeth"
    case breakfast
    case finishWork = "finish_work"
    case finishTraining = "finish_training"
    case goToBed = "go_to_bed"
    case custom

    var id: String { rawValue }
    var title: String {
        switch self {
        case .wakeUp: "I wake up"
        case .shower: "I shower"
        case .brushTeeth: "I brush my teeth"
        case .breakfast: "I eat breakfast"
        case .finishWork: "I finish work"
        case .finishTraining: "I finish training"
        case .goToBed: "I go to bed"
        case .custom: "Custom"
        }
    }
    var phrase: String {
        title.replacingOccurrences(of: "I ", with: "I ").lowercased()
    }
}

enum AscendFallbackContext: String, CaseIterable, Identifiable, Codable, Sendable {
    case beforeBed = "before_bed"
    case afterNextMeal = "after_next_meal"
    case nextMorning = "next_morning"
    case custom

    var id: String { rawValue }
    var title: String {
        switch self {
        case .beforeBed: "Keep Momentum before bed"
        case .afterNextMeal: "Keep Momentum after my next meal"
        case .nextMorning: "Restart with Keep Momentum next morning"
        case .custom: "Custom fallback"
        }
    }
}

struct BehavioralContextPlan: Codable, Equatable, Sendable {
    var opportunity: AscendRoutineOpportunity?
    var customOpportunity = ""
    var anchor: AscendContextAnchor?
    var customAnchor = ""
    var approximateTime = GrowthClockTime(hour: 8, minute: 0)
    var activeRoutineWeekdays: [Int] = [1, 2, 3, 4, 5]
    var fallback: AscendFallbackContext?
    var customFallback = ""
    var createdAt: Date?

    var isComplete: Bool {
        opportunity != nil && anchor != nil && fallback != nil
            && (opportunity != .custom || !customOpportunity.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            && (anchor != .custom || !customAnchor.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            && (fallback != .custom || !customFallback.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    var anchorPhrase: String {
        if anchor == .custom { return customAnchor.trimmingCharacters(in: .whitespacesAndNewlines) }
        return anchor?.title.lowercased() ?? "my chosen cue happens"
    }

    var opportunityTitle: String {
        if opportunity == .custom { return customOpportunity.trimmingCharacters(in: .whitespacesAndNewlines) }
        return opportunity?.title ?? "Ascend"
    }

    var implementationIntention: String {
        "After \(anchorPhrase), I'll do my 3-minute \(opportunityTitle) Ascend."
    }

    var notificationPrompt: String {
        "You said you want to do \(opportunityTitle) Ascend after \(anchorPhrase) around \(timeLabel). Want AIscend to remind you if you haven't started?"
    }

    var timeLabel: String {
        let date = Calendar.current.date(from: DateComponents(hour: approximateTime.hour, minute: approximateTime.minute)) ?? .now
        return date.formatted(date: .omitted, time: .shortened)
    }
}

struct EntryAscendOpportunityOnboardingPage: View {
    @Binding var plan: BehavioralContextPlan

    var body: some View {
        EntryOnboardingPageContainer(
            title: "When do you want to Ascend?",
            subtitle: "Choose the opportunity that already exists in your day.",
            usesTypewriterSubtitle: false
        ) {
            choiceList(AscendRoutineOpportunity.allCases, selection: plan.opportunity) { value in
                plan.opportunity = value
                plan.approximateTime = value.defaultTime
            }
            if plan.opportunity == .custom {
                TextField("Name this routine window", text: $plan.customOpportunity)
                    .textFieldStyle(.plain)
                    .padding(18)
                    .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 18))
                    .foregroundStyle(.white)
            }
            DatePicker(
                "Around",
                selection: Binding(
                    get: { Calendar.current.date(from: DateComponents(hour: plan.approximateTime.hour, minute: plan.approximateTime.minute)) ?? .now },
                    set: {
                        let parts = Calendar.current.dateComponents([.hour, .minute], from: $0)
                        plan.approximateTime = GrowthClockTime(hour: parts.hour ?? 8, minute: parts.minute ?? 0)
                    }
                ),
                displayedComponents: .hourAndMinute
            )
            .datePickerStyle(.compact)
            .foregroundStyle(.white)
            .padding(18)
            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 18))
        }
    }

    private func choiceList<T: Identifiable & Equatable>(
        _ values: [T],
        selection: T?,
        onSelect: @escaping (T) -> Void
    ) -> some View where T: AscendChoicePresenting {
        VStack(spacing: 10) {
            ForEach(values) { value in
                Button {
                    EntryOnboardingHaptics.tap()
                    onSelect(value)
                } label: {
                    contextChoice(title: value.choiceTitle, symbol: value.choiceSymbol, selected: selection == value)
                }
                .buttonStyle(EntryOnboardingTactileButtonStyle())
            }
        }
    }
}

struct EntryAscendAnchorOnboardingPage: View {
    @Binding var plan: BehavioralContextPlan

    var body: some View {
        EntryOnboardingPageContainer(
            title: "What usually happens just before?",
            subtitle: "A real cue is easier to repeat than a motivation promise.",
            usesTypewriterSubtitle: false
        ) {
            VStack(spacing: 10) {
                ForEach(AscendContextAnchor.allCases) { value in
                    Button {
                        EntryOnboardingHaptics.tap()
                        plan.anchor = value
                    } label: {
                        contextChoice(title: value.title, symbol: "link", selected: plan.anchor == value)
                    }
                    .buttonStyle(EntryOnboardingTactileButtonStyle())
                }
            }
            if plan.anchor == .custom {
                TextField("Describe what happens first", text: $plan.customAnchor)
                    .textFieldStyle(.plain)
                    .padding(18)
                    .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 18))
                    .foregroundStyle(.white)
            }
            if plan.anchor != nil {
                Text(plan.implementationIntention)
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(EntryOnboardingStyle.purple.opacity(0.18), in: RoundedRectangle(cornerRadius: 20))
            }
        }
    }
}

struct EntryAscendFallbackOnboardingPage: View {
    @Binding var plan: BehavioralContextPlan

    var body: some View {
        EntryOnboardingPageContainer(
            title: "If the normal routine doesn't happen…",
            subtitle: "Choose a fallback that preserves initiation without pretending it was the full routine.",
            usesTypewriterSubtitle: false
        ) {
            VStack(spacing: 10) {
                ForEach(AscendFallbackContext.allCases) { value in
                    Button {
                        EntryOnboardingHaptics.tap()
                        plan.fallback = value
                    } label: {
                        contextChoice(title: value.title, symbol: "arrow.counterclockwise.circle.fill", selected: plan.fallback == value)
                    }
                    .buttonStyle(EntryOnboardingTactileButtonStyle())
                }
            }
            if plan.fallback == .custom {
                TextField("Write your fallback plan", text: $plan.customFallback)
                    .textFieldStyle(.plain)
                    .padding(18)
                    .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 18))
                    .foregroundStyle(.white)
            }
        }
    }
}

private protocol AscendChoicePresenting {
    var choiceTitle: String { get }
    var choiceSymbol: String { get }
}

extension AscendRoutineOpportunity: AscendChoicePresenting {
    fileprivate var choiceTitle: String { title }
    fileprivate var choiceSymbol: String { symbol }
}

@ViewBuilder
private func contextChoice(title: String, symbol: String, selected: Bool) -> some View {
    HStack(spacing: 14) {
        Image(systemName: symbol)
            .font(.system(size: 18, weight: .bold))
            .frame(width: 28)
        Text(title)
            .font(.system(size: 17, weight: .bold, design: .rounded))
        Spacer()
        Image(systemName: selected ? "checkmark.circle.fill" : "circle")
            .foregroundStyle(selected ? EntryOnboardingStyle.purpleSoft : Color.white.opacity(0.35))
    }
    .foregroundStyle(.white)
    .padding(.horizontal, 18)
    .frame(height: 58)
    .background(Color.white.opacity(selected ? 0.12 : 0.06), in: RoundedRectangle(cornerRadius: 18))
    .overlay(RoundedRectangle(cornerRadius: 18).stroke(selected ? EntryOnboardingStyle.purpleSoft.opacity(0.7) : Color.white.opacity(0.07), lineWidth: 1))
}

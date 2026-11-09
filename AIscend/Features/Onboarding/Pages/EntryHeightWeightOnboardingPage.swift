//
//  EntryHeightWeightOnboardingPage.swift
//  AIscend
//

import SwiftUI

struct EntryHeightWeightOnboardingPage: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var draft: EntryOnboardingDraft
    @State private var controlsVisible = false
    @Namespace private var unitNamespace

    private let totalInchesRange = 48...90
    private let poundsRange = 80...330
    private let centimetersRange = 120...230
    private let kilogramsRange = 35...150

    var body: some View {
        EntryOnboardingPageContainer(
            title: "Height & weight",
            subtitle: "Used to predict your height potential and tune your custom plan.",
            usesTypewriterSubtitle: false
        ) {
            VStack(spacing: 16) {
                unitSwitch
                    .modifier(EntryStaggeredReveal(isVisible: controlsVisible, index: 0))

                // The original side-by-side wheel pickers, restored.
                HStack(alignment: .top, spacing: 12) {
                    measurementCard(title: "Height", symbol: "ruler.fill", value: heightSummary, index: 1) {
                        if draft.usesMetricMeasurements {
                            wheel("Height centimeters", selection: $draft.heightCentimeters, range: centimetersRange, unit: "cm")
                        } else {
                            HStack(spacing: 0) {
                                wheel("Feet", selection: $draft.heightFeet, range: totalInchesRange.lowerBound / 12...totalInchesRange.upperBound / 12, unit: "ft")
                                wheel("Inches", selection: $draft.heightInches, range: 0...11, unit: "in")
                            }
                        }
                    }

                    measurementCard(title: "Weight", symbol: "scalemass.fill", value: weightSummary, index: 2) {
                        if draft.usesMetricMeasurements {
                            wheel("Weight kilograms", selection: $draft.weightKilograms, range: kilogramsRange, unit: "kg")
                        } else {
                            wheel("Weight pounds", selection: $draft.weightPounds, range: poundsRange, unit: "lb")
                        }
                    }
                }

                Label("Scroll to set. Stays private to your plan.", systemImage: "hand.draw.fill")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.48))
                    .modifier(EntryStaggeredReveal(isVisible: controlsVisible, index: 3))
            }
            .padding(.top, 18)
            .onChange(of: draft.heightFeet) { _, _ in clampValuesToRanges() }
            .onChange(of: draft.heightInches) { _, _ in clampValuesToRanges() }
            .onAppear {
                clampValuesToRanges()
                controlsVisible = false
                withAnimation(reduceMotion ? nil : .smooth(duration: 0.1)) {
                    controlsVisible = true
                }
            }
        }
    }

    private func wheel(_ title: String, selection: Binding<Int>, range: ClosedRange<Int>, unit: String) -> some View {
        Picker(title, selection: selection) {
            ForEach(Array(range), id: \.self) { value in
                Text("\(value) \(unit)")
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .tag(value)
            }
        }
        .pickerStyle(.wheel)
        .frame(height: 176)
        .clipped()
        .onChange(of: selection.wrappedValue) { _, _ in
            EntryOnboardingHaptics.selection()
        }
    }

    private var heightSummary: String {
        if draft.usesMetricMeasurements {
            "\(draft.heightCentimeters) cm"
        } else {
            "\(draft.heightFeet)′ \(draft.heightInches)″"
        }
    }

    private var weightSummary: String {
        if draft.usesMetricMeasurements {
            "\(draft.weightKilograms) kg"
        } else {
            "\(draft.weightPounds) lb"
        }
    }

    private func measurementCard<Content: View>(
        title: String,
        symbol: String,
        value: String,
        index: Int,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(spacing: 8) {
            VStack(spacing: 4) {
                Label(title, systemImage: symbol)
                    .font(.system(size: 13, weight: .heavy, design: .rounded))
                    .textCase(.uppercase)
                    .tracking(1.2)
                    .foregroundStyle(EntryOnboardingStyle.purpleSoft)

                Text(value)
                    .font(.system(size: 26, weight: .black, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .foregroundStyle(.white)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .animation(.snappy(duration: 0.18), value: value)
                    .accessibilityHidden(true)
            }

            content()
        }
        .padding(.horizontal, 8)
        .padding(.top, 16)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [EntryOnboardingStyle.panelStrong, EntryOnboardingStyle.purple.opacity(0.10)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(Color.white.opacity(0.09), lineWidth: 1)
        )
        .modifier(EntryStaggeredReveal(isVisible: controlsVisible, index: index))
    }

    private var unitSwitch: some View {
        HStack(spacing: 4) {
            unitOption(title: "Imperial", isMetric: false)
            unitOption(title: "Metric", isMetric: true)
        }
        .padding(4)
        .background(Capsule(style: .continuous).fill(Color.white.opacity(0.07)))
        .overlay(Capsule(style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Measurement system")
    }

    private func unitOption(title: String, isMetric: Bool) -> some View {
        let isSelected = draft.usesMetricMeasurements == isMetric

        return Button {
            guard !isSelected else { return }
            EntryOnboardingHaptics.tap()
            withAnimation(.spring(response: 0.34, dampingFraction: 0.82)) {
                draft.usesMetricMeasurements = isMetric
                syncMeasurementValues()
            }
        } label: {
            Text(title)
                .font(.system(size: 16, weight: .heavy, design: .rounded))
                .foregroundStyle(isSelected ? .white : Color.white.opacity(0.5))
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .background {
                    if isSelected {
                        Capsule(style: .continuous)
                            .fill(EntryOnboardingStyle.primaryGradient)
                            .shadow(color: EntryOnboardingStyle.purpleSoft.opacity(0.45), radius: 12)
                            .matchedGeometryEffect(id: "unit", in: unitNamespace)
                    }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(EntryOnboardingTactileButtonStyle())
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func clampValuesToRanges() {
        let total = draft.heightFeet * 12 + draft.heightInches
        let clampedTotal = min(max(total, totalInchesRange.lowerBound), totalInchesRange.upperBound)
        if clampedTotal != total {
            draft.heightFeet = clampedTotal / 12
            draft.heightInches = clampedTotal % 12
        }
        draft.weightPounds = min(max(draft.weightPounds, poundsRange.lowerBound), poundsRange.upperBound)
        draft.heightCentimeters = min(max(draft.heightCentimeters, centimetersRange.lowerBound), centimetersRange.upperBound)
        draft.weightKilograms = min(max(draft.weightKilograms, kilogramsRange.lowerBound), kilogramsRange.upperBound)
    }

    private func syncMeasurementValues() {
        if draft.usesMetricMeasurements {
            let totalInches = draft.heightFeet * 12 + draft.heightInches
            draft.heightCentimeters = Int((Double(totalInches) * 2.54).rounded())
            draft.weightKilograms = Int((Double(draft.weightPounds) * 0.453592).rounded())
        } else {
            let totalInches = Int((Double(draft.heightCentimeters) / 2.54).rounded())
            draft.heightFeet = totalInches / 12
            draft.heightInches = totalInches % 12
            draft.weightPounds = Int((Double(draft.weightKilograms) * 2.20462).rounded())
        }
        clampValuesToRanges()
    }
}

/// Cascading entrance used by onboarding control stacks.
struct EntryStaggeredReveal: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isVisible: Bool
    let index: Int

    func body(content: Content) -> some View {
        content
            .opacity(isVisible ? 1 : 0)
            .offset(y: isVisible || reduceMotion ? 0 : 20)
            .animation(
                reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.82).delay(0.06 + Double(index) * 0.07),
                value: isVisible
            )
    }
}

#Preview {
    EntryHeightWeightOnboardingPage(draft: .constant(EntryOnboardingDraft()))
        .background(Color.black)
}

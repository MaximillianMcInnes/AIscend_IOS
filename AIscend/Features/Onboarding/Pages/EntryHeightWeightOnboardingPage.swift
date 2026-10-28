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

                measurementCard(
                    title: "Height",
                    symbol: "ruler.fill",
                    value: heightSummary,
                    index: 1
                ) {
                    if draft.usesMetricMeasurements {
                        EntryMeasurementRuler(
                            range: centimetersRange,
                            majorEvery: 10,
                            value: $draft.heightCentimeters,
                            accessibilityName: "Height",
                            label: { "\($0)" },
                            accessibilityValue: { "\($0) centimeters" }
                        )
                    } else {
                        EntryMeasurementRuler(
                            range: totalInchesRange,
                            majorEvery: 12,
                            value: totalInchesBinding,
                            accessibilityName: "Height",
                            label: { "\($0 / 12)′" },
                            accessibilityValue: { "\($0 / 12) feet \($0 % 12) inches" }
                        )
                    }
                }

                measurementCard(
                    title: "Weight",
                    symbol: "scalemass.fill",
                    value: weightSummary,
                    index: 2
                ) {
                    if draft.usesMetricMeasurements {
                        EntryMeasurementRuler(
                            range: kilogramsRange,
                            majorEvery: 10,
                            value: $draft.weightKilograms,
                            accessibilityName: "Weight",
                            label: { "\($0)" },
                            accessibilityValue: { "\($0) kilograms" }
                        )
                    } else {
                        EntryMeasurementRuler(
                            range: poundsRange,
                            majorEvery: 10,
                            value: $draft.weightPounds,
                            accessibilityName: "Weight",
                            label: { "\($0)" },
                            accessibilityValue: { "\($0) pounds" }
                        )
                    }
                }

                Label("Drag the rulers. Stays private to your plan.", systemImage: "hand.draw.fill")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.48))
                    .modifier(EntryStaggeredReveal(isVisible: controlsVisible, index: 3))
            }
            .padding(.top, 18)
            .onAppear {
                clampValuesToRanges()
                controlsVisible = false
                withAnimation(reduceMotion ? nil : .smooth(duration: 0.1)) {
                    controlsVisible = true
                }
            }
        }
    }

    private var totalInchesBinding: Binding<Int> {
        Binding(
            get: { draft.heightFeet * 12 + draft.heightInches },
            set: { total in
                draft.heightFeet = total / 12
                draft.heightInches = total % 12
            }
        )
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
        VStack(spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Label(title, systemImage: symbol)
                    .font(.system(size: 13, weight: .heavy, design: .rounded))
                    .textCase(.uppercase)
                    .tracking(1.2)
                    .foregroundStyle(EntryOnboardingStyle.purpleSoft)

                Spacer()

                Text(value)
                    .font(.system(size: 34, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .animation(.snappy(duration: 0.18), value: value)
                    .accessibilityHidden(true)
            }

            content()
        }
        .padding(.horizontal, 18)
        .padding(.top, 16)
        .padding(.bottom, 12)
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

/// A horizontally scrolling tick ruler that snaps to whole values.
struct EntryMeasurementRuler: View {
    let range: ClosedRange<Int>
    let majorEvery: Int
    @Binding var value: Int
    let accessibilityName: String
    let label: (Int) -> String
    let accessibilityValue: (Int) -> String

    @State private var position: Int?
    /// SwiftUI ignores the initial `scrollPosition` on first layout and reports the
    /// leading tick instead, so scroll updates are ignored until we have centred
    /// the preset value ourselves.
    @State private var hasCenteredInitialValue = false
    private let tickSpacing: CGFloat = 11

    init(
        range: ClosedRange<Int>,
        majorEvery: Int,
        value: Binding<Int>,
        accessibilityName: String,
        label: @escaping (Int) -> String,
        accessibilityValue: @escaping (Int) -> String
    ) {
        self.range = range
        self.majorEvery = majorEvery
        self._value = value
        self.accessibilityName = accessibilityName
        self.label = label
        self.accessibilityValue = accessibilityValue
        self._position = State(initialValue: value.wrappedValue)
    }

    var body: some View {
        GeometryReader { geometry in
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 0) {
                        ForEach(Array(range), id: \.self) { tickValue in
                            tick(for: tickValue)
                                .frame(width: tickSpacing, height: 70)
                                .id(tickValue)
                        }
                    }
                    .scrollTargetLayout()
                }
                .contentMargins(.horizontal, max(geometry.size.width / 2 - tickSpacing / 2, 0), for: .scrollContent)
                .scrollTargetBehavior(.viewAligned)
                .scrollPosition(id: $position, anchor: .center)
                .onAppear {
                    centerOnValue(using: proxy)
                }
                .onChange(of: geometry.size.width) { _, _ in
                    if !hasCenteredInitialValue {
                        centerOnValue(using: proxy)
                    }
                }
            }
            .overlay(alignment: .bottom) { centerIndicator }
            .mask(
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0),
                        .init(color: .black, location: 0.18),
                        .init(color: .black, location: 0.82),
                        .init(color: .clear, location: 1)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
        }
        .frame(height: 70)
        .onChange(of: position) { _, newPosition in
            guard hasCenteredInitialValue, let newPosition, newPosition != value else { return }
            value = newPosition
            EntryOnboardingHaptics.selection()
        }
        .onChange(of: value) { _, newValue in
            if position != newValue {
                position = newValue
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityName)
        .accessibilityValue(accessibilityValue(value))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment:
                value = min(value + 1, range.upperBound)
            case .decrement:
                value = max(value - 1, range.lowerBound)
            @unknown default:
                break
            }
        }
    }

    private func centerOnValue(using proxy: ScrollViewProxy) {
        let target = min(max(value, range.lowerBound), range.upperBound)
        proxy.scrollTo(target, anchor: .center)
        // Repeat after the first layout pass settles the content margins.
        DispatchQueue.main.async {
            proxy.scrollTo(target, anchor: .center)
            position = target
            hasCenteredInitialValue = true
        }
    }

    private func tick(for tickValue: Int) -> some View {
        let isMajor = tickValue % majorEvery == 0
        let isMid = !isMajor && majorEvery % 2 == 0 && tickValue % (majorEvery / 2) == 0
        let isSelected = tickValue == value

        return VStack(spacing: 6) {
            Spacer(minLength: 0)
            Capsule(style: .continuous)
                .fill(isSelected ? EntryOnboardingStyle.purpleSoft : Color.white.opacity(isMajor ? 0.62 : 0.26))
                .frame(width: isMajor ? 2.5 : 1.5, height: isMajor ? 30 : (isMid ? 22 : 14))
        }
        .frame(maxWidth: .infinity)
        .overlay(alignment: .top) {
            if tickValue % majorEvery == 0 {
                Text(label(tickValue))
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.56))
                    .fixedSize()
                    .padding(.top, 4)
            }
        }
    }

    private var centerIndicator: some View {
        VStack(spacing: 0) {
            Triangle()
                .fill(EntryOnboardingStyle.purpleSoft)
                .frame(width: 12, height: 8)
                .rotationEffect(.degrees(180))
            Capsule(style: .continuous)
                .fill(EntryOnboardingStyle.primaryGradient)
                .frame(width: 4, height: 40)
                .shadow(color: EntryOnboardingStyle.purpleSoft.opacity(0.8), radius: 8)
        }
        .allowsHitTesting(false)
    }

    private struct Triangle: Shape {
        func path(in rect: CGRect) -> Path {
            var path = Path()
            path.move(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.closeSubpath()
            return path
        }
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

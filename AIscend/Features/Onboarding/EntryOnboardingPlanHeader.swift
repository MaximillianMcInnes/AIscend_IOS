//
//  EntryOnboardingPlanHeader.swift
//  AIscend
//

import SwiftUI

/// One answer the user has given, shown as a chip in the "Your plan" card.
struct EntryOnboardingPlanChip: Identifiable, Equatable {
    let id: String
    let symbol: String
    let text: String
}

/// An answer chip travelling from the tapped row up into its plan slot.
struct EntryOnboardingPlanFlight: Equatable {
    /// Rows, slots and the flying chip all measure in this space.
    static let coordinateSpace = "entry-onboarding-flow"

    let chip: EntryOnboardingPlanChip
    let from: CGRect
    let to: CGRect
    var landed = false
}

/// Thin segmented progress, one segment per stage of the journey.
struct EntryOnboardingSegmentedProgress: View {
    let segments: [Double]
    /// Chapter name shown under the bars, e.g. "YOUR GOALS · 2 OF 4".
    var label: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            bars

            if let label {
                Text(label)
                    .font(.system(size: 10, weight: .black, design: .rounded))
                    .tracking(1.2)
                    .foregroundStyle(EntryOnboardingStyle.purpleSoft)
                    .lineLimit(1)
                    .contentTransition(.opacity)
                    .animation(.smooth(duration: 0.3), value: label)
            }
        }
    }

    private var bars: some View {
        HStack(spacing: 6) {
            ForEach(Array(segments.enumerated()), id: \.offset) { _, fill in
                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        Capsule(style: .continuous)
                            .fill(Color.white.opacity(0.22))
                        Capsule(style: .continuous)
                            .fill(Color.white)
                            .frame(width: geometry.size.width * min(max(fill, 0), 1))
                    }
                }
                .frame(height: 3)
            }
        }
        .animation(.smooth(duration: 0.45), value: segments)
    }
}

/// The "Your plan" card for the current stage. Answers land in it as chips; a
/// dashed slot shows that the stage still has a question to come.
struct EntryOnboardingPlanHeader: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let eyebrow: String
    let chips: [EntryOnboardingPlanChip]
    let placeholderCount: Int
    /// Frame of the next empty slot, in the flow's coordinate space.
    let onNextSlotFrame: (CGRect) -> Void

    @State private var glows = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(eyebrow)
                .font(.system(size: 10.5, weight: .black, design: .rounded))
                .tracking(1.4)
                .foregroundStyle(EntryOnboardingStyle.purpleSoft)

            // Newest answers win: when the row is too wide, the oldest chips drop
            // off whole instead of being cut in half at the edge.
            ViewThatFits(in: .horizontal) {
                ForEach(0..<max(chips.count, 1), id: \.self) { dropped in
                    chipRow(Array(chips.dropFirst(dropped)))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: 30)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(EntryOnboardingStyle.panelStrong.opacity(0.92))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(EntryOnboardingStyle.purple.opacity(glows ? 0.7 : 0.22), lineWidth: 1)
        )
        .shadow(color: EntryOnboardingStyle.purple.opacity(glows ? 0.4 : 0), radius: 18)
        .animation(reduceMotion ? .smooth(duration: 0.2) : .spring(response: 0.5, dampingFraction: 0.78), value: chips)
        .animation(.smooth(duration: 0.3), value: placeholderCount)
        .onChange(of: chips.count) { oldCount, newCount in
            guard newCount > oldCount, !reduceMotion else { return }
            glows = true
            withAnimation(.easeOut(duration: 0.9).delay(0.15)) {
                glows = false
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(eyebrow.capitalized)
        .accessibilityValue(chips.map(\.text).joined(separator: ", "))
        .accessibilityIdentifier("entry-onboarding-plan-card")
    }

    private func chipRow(_ shown: [EntryOnboardingPlanChip]) -> some View {
        HStack(spacing: 8) {
            ForEach(shown) { chip in
                EntryOnboardingPlanChipView(chip: chip)
                    .id(chip.id)
                    .transition(chipTransition)
            }

            ForEach(0..<placeholderCount, id: \.self) { index in
                placeholderSlot(isNext: index == 0)
            }

            // A lone dashed slot reads as broken; say what it is for.
            if shown.isEmpty, placeholderCount > 0 {
                Text("Your answers land here")
                    .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.45))
                    .transition(.opacity)
            }
        }
        .fixedSize()
    }

    private func placeholderSlot(isNext: Bool) -> some View {
        Capsule(style: .continuous)
            .strokeBorder(Color.white.opacity(0.22), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
            .frame(width: 92, height: 28)
            .onGeometryChange(for: CGRect.self) { geometry in
                geometry.frame(in: .named(EntryOnboardingPlanFlight.coordinateSpace))
            } action: { frame in
                if isNext { onNextSlotFrame(frame) }
            }
            .transition(.opacity)
    }

    private var chipTransition: AnyTransition {
        guard !reduceMotion else { return .opacity }
        return .asymmetric(
            insertion: .modifier(
                active: EntryOnboardingBlurRise(blur: 6, offsetY: 24, scale: 0.5, opacity: 0),
                identity: .identity
            ),
            removal: .opacity.combined(with: .scale(scale: 0.8))
        )
    }
}

/// Purple-tinted capsule with a soft purple icon and white text.
struct EntryOnboardingPlanChipView: View {
    let chip: EntryOnboardingPlanChip

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: chip.symbol)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(EntryOnboardingStyle.purpleSoft)
            Text(chip.text)
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
        }
        .padding(.horizontal, 11)
        .frame(height: 28)
        .background(
            Capsule(style: .continuous)
                .fill(EntryOnboardingStyle.purple.opacity(0.22))
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke(EntryOnboardingStyle.purple.opacity(0.55), lineWidth: 1)
        )
        .fixedSize()
    }
}

/// The chip in flight: lifts off the tapped row and lands in the plan slot.
struct EntryOnboardingFlyingChip: View {
    let flight: EntryOnboardingPlanFlight

    @State private var size: CGSize = CGSize(width: 96, height: 28)

    var body: some View {
        EntryOnboardingPlanChipView(chip: flight.chip)
            .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
            .scaleEffect(flight.landed ? 1 : 1.12)
            .shadow(color: .black.opacity(flight.landed ? 0 : 0.25), radius: 14, y: 8)
            .position(
                x: flight.landed ? flight.to.minX + size.width / 2 : flight.from.minX + 64 + size.width / 2,
                y: flight.landed ? flight.to.midY : flight.from.midY
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .allowsHitTesting(false)
    }
}

/// Blur + rise used for page changes and chips, in place of side slides.
struct EntryOnboardingBlurRise: ViewModifier {
    let blur: CGFloat
    let offsetY: CGFloat
    let scale: CGFloat
    let opacity: Double

    static let identity = EntryOnboardingBlurRise(blur: 0, offsetY: 0, scale: 1, opacity: 1)

    func body(content: Content) -> some View {
        content
            .blur(radius: blur)
            .opacity(opacity)
            .scaleEffect(scale, anchor: .bottom)
            .offset(y: offsetY)
    }
}

extension AnyTransition {
    /// Incoming page blurs in from slightly below; outgoing page blurs out upward.
    /// Going back reverses the direction.
    static func entryOnboardingBlurRise(forward: Bool) -> AnyTransition {
        .asymmetric(
            insertion: .modifier(
                active: EntryOnboardingBlurRise(blur: 12, offsetY: forward ? 22 : -22, scale: 1, opacity: 0),
                identity: .identity
            ),
            removal: .modifier(
                active: EntryOnboardingBlurRise(blur: 10, offsetY: forward ? -16 : 16, scale: 1, opacity: 0),
                identity: .identity
            )
        )
    }
}

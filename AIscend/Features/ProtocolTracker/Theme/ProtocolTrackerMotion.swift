//
//  ProtocolTrackerMotion.swift
//  AIscend
//

import SwiftUI

enum ProtocolTrackerMotion {
    static let spring = Animation.spring(response: 0.48, dampingFraction: 0.82)
    static let snappy = Animation.spring(response: 0.32, dampingFraction: 0.72)
    static let staggerStep: Double = 0.06
}

/// Fades and lifts content into place, delayed by its position so sections cascade in.
private struct StaggeredAppearModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let index: Int
    @State private var isVisible = false

    func body(content: Content) -> some View {
        content
            .opacity(isVisible ? 1 : 0)
            .offset(y: isVisible || reduceMotion ? 0 : 14)
            .scaleEffect(isVisible || reduceMotion ? 1 : 0.98, anchor: .top)
            .onAppear {
                guard !isVisible else { return }
                let animation = reduceMotion
                    ? Animation.easeOut(duration: 0.2)
                    : ProtocolTrackerMotion.spring.delay(Double(index) * ProtocolTrackerMotion.staggerStep)
                withAnimation(animation) {
                    isVisible = true
                }
            }
    }
}

extension View {
    func staggeredAppear(index: Int) -> some View {
        modifier(StaggeredAppearModifier(index: index))
    }
}

/// Subtle press-down scale with a light haptic on release.
struct ProtocolTrackerPressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        PressableBody(configuration: configuration)
    }

    private struct PressableBody: View {
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        let configuration: ButtonStyle.Configuration
        @State private var tapCount = 0

        var body: some View {
            configuration.label
                .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
                .opacity(configuration.isPressed ? 0.9 : 1)
                .animation(ProtocolTrackerMotion.snappy, value: configuration.isPressed)
                .sensoryFeedback(.impact(weight: .light), trigger: tapCount)
                .onChange(of: configuration.isPressed) { _, isPressed in
                    if !isPressed { tapCount += 1 }
                }
        }
    }
}

extension ButtonStyle where Self == ProtocolTrackerPressableStyle {
    static var pressable: ProtocolTrackerPressableStyle { ProtocolTrackerPressableStyle() }
}

/// Capsule selector with a sliding highlight, shared by the tracker tab bar and Explore segments.
struct ProtocolTrackerSlidingPill<Item: Hashable & Identifiable>: View {
    let items: [Item]
    @Binding var selection: Item
    let title: (Item) -> String
    var symbol: ((Item) -> String)? = nil
    /// When true only the selected item shows its title next to the icon.
    var collapsesUnselectedTitles = false

    @Namespace private var namespace

    var body: some View {
        HStack(spacing: 4) {
            ForEach(items) { item in
                let isSelected = item == selection
                Button {
                    withAnimation(ProtocolTrackerMotion.snappy) {
                        selection = item
                    }
                } label: {
                    HStack(spacing: 6) {
                        if let symbol {
                            Image(systemName: symbol(item))
                                .font(.system(size: 16, weight: .bold))
                        }
                        if !collapsesUnselectedTitles || isSelected {
                            Text(title(item))
                                .font(.system(size: 13, weight: .black))
                                .lineLimit(1)
                                .fixedSize()
                                .transition(.opacity.combined(with: .scale(scale: 0.8, anchor: .leading)))
                        }
                    }
                    .foregroundStyle(isSelected ? ProtocolTrackerTheme.textPrimary : ProtocolTrackerTheme.textSecondary)
                    .padding(.horizontal, collapsesUnselectedTitles && !isSelected ? 12 : 14)
                    .frame(height: 40)
                    .frame(maxWidth: collapsesUnselectedTitles ? nil : .infinity)
                    .background {
                        if isSelected {
                            Capsule(style: .continuous)
                                .fill(
                                    LinearGradient(
                                        colors: [ProtocolTrackerTheme.accentPurple.opacity(0.55), ProtocolTrackerTheme.accentBlue.opacity(0.32)],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .overlay(Capsule(style: .continuous).stroke(ProtocolTrackerTheme.borderStrong, lineWidth: 1))
                                .matchedGeometryEffect(id: "pill", in: namespace)
                        }
                    }
                    .contentShape(Capsule(style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(title(item))
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .sensoryFeedback(.selection, trigger: selection)
    }
}

/// Circular progress ring drawn with `Circle().trim` (avoids the ProgressView name collision).
struct ProtocolTrackerRing: View {
    let progress: Double
    var lineWidth: CGFloat = 10
    var colors: [Color] = [ProtocolTrackerTheme.accentBlue, ProtocolTrackerTheme.accentPurple, ProtocolTrackerTheme.accentBlue]

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drawnProgress: Double = 0

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.07), lineWidth: lineWidth)

            Circle()
                .trim(from: 0, to: max(drawnProgress, 0.001))
                .stroke(
                    AngularGradient(colors: colors, center: .center),
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .shadow(color: ProtocolTrackerTheme.accentGlow.opacity(0.45), radius: 8)
        }
        .onAppear { animate(to: progress, delay: 0.15) }
        .onChange(of: progress) { _, newValue in animate(to: newValue, delay: 0) }
    }

    private func animate(to value: Double, delay: Double) {
        let clamped = min(max(value, 0), 1)
        if reduceMotion {
            drawnProgress = clamped
        } else {
            withAnimation(.spring(response: 1.0, dampingFraction: 0.85).delay(delay)) {
                drawnProgress = clamped
            }
        }
    }
}

extension ProtocolStackAccent {
    var tint: Color {
        switch self {
        case .blue: ProtocolTrackerTheme.accentBlue
        case .green: ProtocolTrackerTheme.accentGreen
        case .purple: ProtocolTrackerTheme.accentPurple
        case .amber: ProtocolTrackerTheme.warning
        case .red: ProtocolTrackerTheme.accentRed
        }
    }
}

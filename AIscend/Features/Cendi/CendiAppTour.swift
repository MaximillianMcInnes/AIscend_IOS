//
//  CendiAppTour.swift
//  AIscend
//
//  The "ok, now what?" moment: once, after meeting Cendi, he visits each tab in
//  turn (the real page shows under a light dim, its tab spotlit) and says what
//  it's for, then goes back to the tab the tour started on. The tour counts as a
//  blocking modal, so tab-change prompts stay quiet while it switches tabs.
//

import SwiftUI

enum CendiAppTour {
    static let doneKey = "aiscend.cendi.appTourDone"

    struct Step {
        let tab: MainTabDestination
        let line: String
        let act: CendiAct
        let outfit: CendiOutfit
    }

    static let steps: [Step] = [
        Step(tab: .home, line: "This is Home. Your scores, your streak and what to do next all start here.", act: .wave, outfit: .none),
        Step(tab: .routine, line: "Routine is today's plan. Tick off each step as you go. Small wins add up.", act: .mittenPump, outfit: .skin),
        Step(tab: .scan, line: "This is Scan. Tap the big button in the middle whenever you want to see what's changed.", act: .demonstrateScan, outfit: .none),
        Step(tab: .chat, line: "Stuck on something? Ask me in Chat. I'm your mentor on the line.", act: .role(.chat), outfit: .chat),
        Step(tab: .more, line: "Skin Labs, Style, Sleep, Learn and your settings live in More.", act: .nodYes, outfit: .none)
    ]

    /// Where each tab-bar item sits, so the spotlight lands on the real tab.
    struct TabAnchors: PreferenceKey {
        static let defaultValue: [MainTabDestination: Anchor<CGRect>] = [:]
        static func reduce(value: inout [MainTabDestination: Anchor<CGRect>], nextValue: () -> [MainTabDestination: Anchor<CGRect>]) {
            value.merge(nextValue()) { $1 }
        }
    }
}

struct CendiAppTourView: View {
    /// Tab-bar item frames in this view's coordinate space.
    let tabFrames: [MainTabDestination: CGRect]
    /// Shows the step's page behind the tour.
    let onStep: (MainTabDestination) -> Void
    /// `true` when they skip, `false` when they tap through to the end.
    let onFinish: (_ skipped: Bool) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var index = 0

    private var step: CendiAppTour.Step { CendiAppTour.steps[index] }
    private var isLast: Bool { index == CendiAppTour.steps.count - 1 }
    private var spot: CGRect? {
        guard let frame = tabFrames[step.tab] else { return nil }
        guard step.tab == .scan else { return frame.insetBy(dx: -4, dy: -4) }
        // The scan button is a raised circle, so ring the circle, not its tab slot.
        let side = GlassTabBarItem.scanDiameter + 10
        return CGRect(x: frame.midX - side / 2, y: frame.midY - GlassTabBarItem.scanLift - side / 2, width: side, height: side)
    }
    private var spotRadius: CGFloat { step.tab == .scan ? (spot?.width ?? 0) / 2 : 20 }

    var body: some View {
        ZStack(alignment: .bottom) {
            dim
                .contentShape(Rectangle())
                .onTapGesture(perform: advance)
            VStack(spacing: 14) {
                HStack(alignment: .center, spacing: 6) {
                    CendiCharacter(
                        size: 104,
                        cue: CendiCue(step.act, then: .happiness, id: "tour-\(index)"),
                        expression: .happiness,
                        outfit: step.outfit
                    )
                    CendiBubble(text: step.line)
                        .id(index)
                }
                controls
            }
            .padding(.horizontal, AIscendTheme.Spacing.screenInset)
            .padding(.bottom, (spot.map { $0.height } ?? 64) + 36)
        }
        .overlay(alignment: .topTrailing) {
            Button("Skip") { onFinish(true) }
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .padding(.horizontal, 16)
                .frame(minWidth: 44, minHeight: 44)
                // Its own pill, so it reads clearly over whatever page the tour is showing.
                .background(Capsule().fill(Color.black.opacity(0.55)))
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .accessibilityHint("Ends the tour")
        }
        .animation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.84), value: index)
        .onAppear { onStep(step.tab) }
        .onChange(of: index) { _, _ in onStep(step.tab) }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
    }

    /// Light enough to see the page behind; the highlighted tab is cut out and ringed.
    private var dim: some View {
        ZStack {
            Rectangle()
                .fill(Color.black.opacity(0.42))
                .ignoresSafeArea()
                .overlay {
                    if let spot {
                        RoundedRectangle(cornerRadius: spotRadius, style: .continuous)
                            .frame(width: spot.width, height: spot.height)
                            .position(x: spot.midX, y: spot.midY)
                            .blendMode(.destinationOut)
                    }
                }
                .compositingGroup()
            if let spot {
                RoundedRectangle(cornerRadius: spotRadius, style: .continuous)
                    .stroke(AIscendTheme.Colors.accentGlow, lineWidth: 2.5)
                    .shadow(color: AIscendTheme.Colors.accentGlow.opacity(0.8), radius: 10)
                    .frame(width: spot.width, height: spot.height)
                    .position(x: spot.midX, y: spot.midY)
            }
        }
        .accessibilityHidden(true)
    }

    private var controls: some View {
        HStack(spacing: 12) {
            HStack(spacing: 6) {
                ForEach(CendiAppTour.steps.indices, id: \.self) { dot in
                    Capsule()
                        .fill(dot == index ? AIscendTheme.Colors.accentGlow : Color.white.opacity(0.25))
                        .frame(width: dot == index ? 18 : 7, height: 7)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Step \(index + 1) of \(CendiAppTour.steps.count)")

            Spacer(minLength: 0)

            Button(action: advance) {
                Text(isLast ? "Got it" : "Next")
                    .font(.system(size: 16, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .padding(.horizontal, 22)
                    .frame(minHeight: 48)
                    .background(Capsule().fill(AIscendTheme.Colors.accentPrimary))
                    .overlay(Capsule().stroke(Color.white.opacity(0.22), lineWidth: 1))
            }
            .buttonStyle(.plain)
        }
    }

    private func advance() {
        AIscendHaptics.selection()
        if isLast {
            onFinish(false)
        } else {
            index += 1
        }
    }
}

#Preview {
    CendiAppTourView(tabFrames: [.routine: CGRect(x: 90, y: 760, width: 64, height: 56)], onStep: { _ in }, onFinish: { _ in })
        .background(AIscendBackdrop())
}

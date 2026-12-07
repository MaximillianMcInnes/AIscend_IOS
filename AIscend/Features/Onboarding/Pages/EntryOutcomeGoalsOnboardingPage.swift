//
//  EntryOutcomeGoalsOnboardingPage.swift
//  AIscend
//

import SwiftUI

enum EntryOutcomeGoal: String, CaseIterable, Codable, Identifiable, Hashable {
    case confidence
    case appearance
    case dating
    case socialLife
    case career
    case overallLife

    var id: String { rawValue }

    var title: String {
        switch self {
        case .confidence: "More confidence"
        case .appearance: "Look better"
        case .dating: "Better dating results"
        case .socialLife: "A stronger social life"
        case .career: "Career & money"
        case .overallLife: "A better life"
        }
    }

    var shortTitle: String {
        switch self {
        case .confidence: "Confidence"
        case .appearance: "Appearance"
        case .dating: "Dating"
        case .socialLife: "Social life"
        case .career: "Career"
        case .overallLife: "Better life"
        }
    }

    var detail: String {
        switch self {
        case .confidence: "Small wins you can see, stacked daily."
        case .appearance: "Skin, grooming and style, sorted."
        case .dating: "Stand out in photos and in person."
        case .socialLife: "Presence, energy, consistency."
        case .career: "Sharper presentation, daily discipline."
        case .overallLife: "Routines that are easy to repeat."
        }
    }

    var symbol: String {
        switch self {
        case .confidence: "figure.arms.open"
        case .appearance: "sparkles"
        case .dating: "heart.fill"
        case .socialLife: "person.2.fill"
        case .career: "briefcase.fill"
        case .overallLife: "sun.max.fill"
        }
    }

    var tint: Color {
        switch self {
        case .confidence: Color(hex: "B273FF")
        case .appearance: Color(hex: "56D7FF")
        case .dating: Color(hex: "FF6F91")
        case .socialLife: Color(hex: "61F0B6")
        case .career: Color(hex: "FFC857")
        case .overallLife: Color(hex: "8DA2FF")
        }
    }

    var planSignal: String {
        switch self {
        case .confidence: "Turn small wins into evidence"
        case .appearance: "Find your highest-impact presentation areas"
        case .dating: "Improve controllable photo and presence signals"
        case .socialLife: "Practice presence and repeatable routines"
        case .career: "Build sharper professional habits and presentation"
        case .overallLife: "Create a realistic daily growth loop"
        }
    }
}

extension Set where Element == EntryOutcomeGoal {
    var ordered: [EntryOutcomeGoal] {
        EntryOutcomeGoal.allCases.filter(contains)
    }

    var primary: EntryOutcomeGoal? {
        ordered.first
    }
}

struct EntryOutcomeGoalsOnboardingPage: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var selection: Set<EntryOutcomeGoal>

    @State private var revealsChoices = false

    var body: some View {
        EntryOnboardingPageContainer(
            title: "What do you want more of?",
            subtitle: "Pick everything that matters. Your plan gets built around it.",
            usesTypewriterSubtitle: false
        ) {
            // Compact rows, so all six choices and the title fit on one screen.
            VStack(spacing: 10) {
                ForEach(Array(EntryOutcomeGoal.allCases.enumerated()), id: \.element.id) { index, goal in
                    goalRow(goal)
                        .opacity(revealsChoices ? 1 : 0)
                        .offset(x: revealsChoices ? 0 : 24)
                        .animation(
                            reduceMotion ? nil : .spring(response: 0.46, dampingFraction: 0.82).delay(Double(index) * 0.06),
                            value: revealsChoices
                        )
                }
            }
            .padding(.top, 2)
        }
        .onAppear {
            if reduceMotion {
                revealsChoices = true
            } else {
                revealsChoices = false
                withAnimation(.easeOut(duration: 0.16)) {
                    revealsChoices = true
                }
            }
        }
    }

    private func goalRow(_ goal: EntryOutcomeGoal) -> some View {
        let isSelected = selection.contains(goal)
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)

        return Button {
            EntryOnboardingHaptics.selection()
            if reduceMotion {
                toggle(goal)
            } else {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.74)) {
                    toggle(goal)
                }
            }
        } label: {
            HStack(spacing: 14) {
                // Always in colour, so each goal is recognisable before it's picked.
                Image(systemName: goal.symbol)
                    .font(.system(size: 19, weight: .bold))
                    .foregroundStyle(isSelected ? Color.white : goal.tint)
                    .frame(width: 46, height: 46)
                    .background(
                        Circle().fill(
                            isSelected
                                ? AnyShapeStyle(LinearGradient(colors: [goal.tint, goal.tint.opacity(0.62)], startPoint: .topLeading, endPoint: .bottomTrailing))
                                : AnyShapeStyle(goal.tint.opacity(0.16))
                        )
                    )
                    .overlay(Circle().stroke(goal.tint.opacity(isSelected ? 0 : 0.35), lineWidth: 1))
                    .shadow(color: goal.tint.opacity(isSelected ? 0.6 : 0), radius: 12)
                    .scaleEffect(isSelected ? 1.05 : 1)

                VStack(alignment: .leading, spacing: 3) {
                    Text(goal.title)
                        .font(.system(size: 17, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    Text(goal.detail)
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(Color.white.opacity(isSelected ? 0.78 : 0.55))
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                ZStack {
                    Circle()
                        .stroke(Color.white.opacity(isSelected ? 0 : 0.24), lineWidth: 1.5)
                    if isSelected {
                        Circle().fill(goal.tint)
                        Image(systemName: "checkmark")
                            .font(.system(size: 11, weight: .black))
                            .foregroundStyle(Color(hex: "100822"))
                            .transition(.scale.combined(with: .opacity))
                    }
                }
                .frame(width: 24, height: 24)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 74, alignment: .leading)
            .background(
                shape.fill(
                    isSelected
                        ? AnyShapeStyle(LinearGradient(colors: [goal.tint.opacity(0.24), goal.tint.opacity(0.06)], startPoint: .leading, endPoint: .trailing))
                        : AnyShapeStyle(EntryOnboardingStyle.panelStrong.opacity(0.85))
                )
            )
            .overlay(shape.stroke(isSelected ? goal.tint.opacity(0.75) : Color.white.opacity(0.08), lineWidth: isSelected ? 1.5 : 1))
            .shadow(color: goal.tint.opacity(isSelected ? 0.22 : 0), radius: 14, y: 4)
            .contentShape(shape)
        }
        .buttonStyle(EntryOnboardingTactileButtonStyle())
        .accessibilityLabel(goal.title)
        .accessibilityHint(goal.detail)
        .accessibilityValue(isSelected ? "Selected" : "Not selected")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func toggle(_ goal: EntryOutcomeGoal) {
        if selection.contains(goal) {
            selection.remove(goal)
        } else {
            selection.insert(goal)
        }
    }
}

/// "Here's how you do it": a short mascot story, never the user's data. Cendi gets scanned,
/// landmarks light up, three fixable issues get flagged and fixed one by one, and his demo
/// score counts up. The point: fix what's holding you back, don't chase perfect.
struct EntryOutcomePlanOnboardingPage: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let selection: Set<EntryOutcomeGoal>

    private enum Beat: Int, Comparable {
        case intro, scanning, mapped, flagged, fixing, rescanning, done
        static func < (lhs: Beat, rhs: Beat) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    private enum Side { case left, right, below }

    private struct Issue: Identifiable {
        let id: Int
        let title: String
        let fixed: String
        /// Where the pin sits, in points from Cendi's centre, on the rig's face at size 140
        /// (head radius 61.6: eye bags at y +7, cheek spots at x 35…39, chin at y +50).
        let anchor: CGPoint
        let side: Side
    }

    private let issues = [
        Issue(id: 0, title: "Puffy eyes", fixed: "Sleep fixed", anchor: CGPoint(x: -22, y: 6), side: .left),
        Issue(id: 1, title: "Breakouts", fixed: "Skin fixed", anchor: CGPoint(x: 38, y: 6), side: .right),
        Issue(id: 2, title: "Head posture", fixed: "Posture fixed", anchor: CGPoint(x: 0, y: 50), side: .below)
    ]

    // Stage layout in points: a top row (demo tag + score), Cendi, the side labels above his
    // arms and the posture label under his chin. Fixed, so no label lands on him on any phone.
    private static let stageHeight: CGFloat = 256
    private static let cendiY: CGFloat = 142
    private static let sideLabelY: CGFloat = 88
    private static let belowLabelY: CGFloat = 226
    private static let labelInset: CGFloat = 14
    private static let sideLabelWidth: CGFloat = 104

    /// Cendi's illustrative before/after. Deliberately not near 100: the story is fixing issues.
    private let demoStart: Double = 64
    private let demoEnd: Double = 79

    @State private var beat: Beat = .intro
    @State private var fixedCount = 0
    @State private var demoScore: Double = 64
    @State private var beamProgress: CGFloat = 0
    @State private var cue = CendiCue(.wave, then: .attention, id: "plan-intro")
    @State private var story: Task<Void, Never>?
    /// When each issue was fixed, so it visibly clears on Cendi (eyes, skin, posture).
    @State private var fixedAt: [Int: Date] = [:]
    /// A tap cuts the current beat short, so the demo can be tapped through.
    @State private var hurry = false

    private var selectedGoals: [EntryOutcomeGoal] { selection.ordered }

    var body: some View {
        EntryOnboardingPageContainer(
            title: "Here’s how you do it",
            subtitle: "Watch Cendi go first.",
            usesTypewriterSubtitle: false
        ) {
            VStack(spacing: 14) {
                stage
                stepStrip
                narration

                if !selectedGoals.isEmpty {
                    Text("Your plan applies this to \(selectedGoals.prefix(3).map(\.shortTitle).joined(separator: ", ").lowercased()).")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(Color.white.opacity(0.55))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .onAppear(perform: play)
        .onDisappear {
            story?.cancel()
            story = nil
        }
    }

    // MARK: Stage

    private var stage: some View {
        let shape = RoundedRectangle(cornerRadius: 30, style: .continuous)

        return GeometryReader { geo in
            let size = geo.size
            let center = CGPoint(x: size.width / 2, y: Self.cendiY)
            ZStack {
                // Soft grid, like a scanner bed.
                Path { path in
                    let step: CGFloat = 22
                    var x: CGFloat = 0
                    while x < size.width { path.move(to: CGPoint(x: x, y: 0)); path.addLine(to: CGPoint(x: x, y: size.height)); x += step }
                    var y: CGFloat = 0
                    while y < size.height { path.move(to: CGPoint(x: 0, y: y)); path.addLine(to: CGPoint(x: size.width, y: y)); y += step }
                }
                .stroke(Color.white.opacity(0.035), lineWidth: 1)

                Circle()
                    .fill(RadialGradient(colors: [EntryOnboardingStyle.purple.opacity(beat == .done ? 0.5 : 0.3), .clear], center: .center, startRadius: 8, endRadius: 150))
                    .frame(width: 300, height: 300)
                    .position(center)

                // The issues are on Cendi himself (tired eyes, breakouts, a soft jaw from
                // head posture) and clear as each one is fixed.
                TimelineView(.animation(minimumInterval: 1.0 / 30, paused: beat != .fixing && beat != .rescanning)) { timeline in
                    CendiCharacter(
                        size: 140,
                        cue: cue,
                        expression: beat >= .flagged && beat < .rescanning ? .thoughtfulness : .attention,
                        showsHalo: false,
                        look: demoLook(at: timeline.date)
                    )
                }
                .position(center)

                landmarks(around: center)

                if beat == .scanning || beat == .rescanning {
                    scanBeam(in: size, tint: beat == .rescanning ? EntryOnboardingStyle.mint : EntryOnboardingStyle.cyan)
                }

                ForEach(issues) { issue in
                    issuePin(issue, center: center, in: size)
                }
            }
        }
        .frame(height: Self.stageHeight)
        // The tag sits on the badge caption's baseline, both inset the same from the corners.
        .overlay(alignment: .top) {
            HStack(alignment: .firstTextBaseline) {
                Text("DEMO · CENDI, NOT YOU")
                    .font(.system(size: 9.5, weight: .black, design: .rounded))
                    .tracking(1.1)
                    .foregroundStyle(Color.white.opacity(0.4))
                    .padding(.leading, 2)
                Spacer(minLength: 8)
                scoreBadge
            }
            .padding(.horizontal, Self.labelInset)
            .padding(.top, 12)
            .allowsHitTesting(false)
        }
        .background(shape.fill(LinearGradient(colors: [EntryOnboardingStyle.panelStrong, EntryOnboardingStyle.canvasBottom.opacity(0.9)], startPoint: .top, endPoint: .bottom)))
        .overlay(shape.stroke(LinearGradient(colors: [EntryOnboardingStyle.purpleSoft.opacity(0.4), Color.white.opacity(0.06)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1))
        .clipShape(shape)
        .contentShape(shape)
        .onTapGesture { tapStage() }
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(beat == .done ? "Replays the demo" : "Skips to the next step")
        .accessibilityLabel("Demo: Cendi is scanned, three fixable issues are found and fixed, and his demo score rises from \(Int(demoStart)) to \(Int(demoEnd)).")
    }

    /// Face landmarks on Cendi in points from his centre, from the rig's face at size 140:
    /// brows, eye corners, jaw and chin, mirrored about a centre line.
    private func landmarks(around center: CGPoint) -> some View {
        let points: [CGPoint] = [
            CGPoint(x: -19, y: -35), CGPoint(x: 19, y: -35),
            CGPoint(x: -31, y: -10), CGPoint(x: -13, y: -10), CGPoint(x: 13, y: -10), CGPoint(x: 31, y: -10),
            CGPoint(x: -31, y: 31), CGPoint(x: 31, y: 31), CGPoint(x: 0, y: 50)
        ]
        let visible = beat >= .mapped
        return ZStack {
            Path { path in
                path.move(to: CGPoint(x: center.x, y: center.y - 56))
                path.addLine(to: CGPoint(x: center.x, y: center.y + 56))
            }
            .trim(from: 0, to: visible ? 1 : 0)
            .stroke(EntryOnboardingStyle.mint.opacity(beat >= .done ? 0.2 : 0.55), style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
            .animation(reduceMotion ? nil : .easeOut(duration: 0.6), value: visible)

            ForEach(Array(points.enumerated()), id: \.offset) { index, point in
                Circle()
                    .fill(EntryOnboardingStyle.mint)
                    .frame(width: 5, height: 5)
                    .shadow(color: EntryOnboardingStyle.mint, radius: 4)
                    .position(x: center.x + point.x, y: center.y + point.y)
                    .opacity(visible ? (beat >= .done ? 0.35 : 1) : 0)
                    .scaleEffect(visible ? 1 : 0.2)
                    .animation(reduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.7).delay(Double(index) * 0.05), value: visible)
            }
        }
        .allowsHitTesting(false)
    }

    private func scanBeam(in size: CGSize, tint: Color) -> some View {
        LinearGradient(colors: [.clear, tint.opacity(0.35), tint.opacity(0.9)], startPoint: .top, endPoint: .bottom)
            .frame(height: 70)
            .overlay(alignment: .bottom) {
                Rectangle().fill(Color.white).frame(height: 2).shadow(color: tint, radius: 8)
            }
            .position(x: size.width / 2, y: -35 + (size.height + 70) * beamProgress)
            .allowsHitTesting(false)
    }

    private func issuePin(_ issue: Issue, center: CGPoint, in size: CGSize) -> some View {
        let shown = beat >= .flagged
        let isFixed = issue.id < fixedCount
        let tint = isFixed ? EntryOnboardingStyle.mint : Color(hex: "FFB45E")
        let anchor = CGPoint(x: center.x + issue.anchor.x, y: center.y + issue.anchor.y)
        let half = Self.labelInset + Self.sideLabelWidth / 2
        let label: CGPoint = switch issue.side {
        case .left: CGPoint(x: half, y: Self.sideLabelY)
        case .right: CGPoint(x: size.width - half, y: Self.sideLabelY)
        case .below: CGPoint(x: anchor.x, y: Self.belowLabelY)
        }

        return ZStack {
            // Out to the label's column, then straight up (or down) into the middle of the
            // label; it ends under the opaque pill, so it meets the pill's edge at its centre.
            Path { path in
                path.move(to: anchor)
                path.addLine(to: CGPoint(x: label.x, y: anchor.y))
                path.addLine(to: label)
            }
            .trim(from: 0, to: shown ? 1 : 0)
            .stroke(tint.opacity(0.7), style: StrokeStyle(lineWidth: 1, lineCap: .round, lineJoin: .round))

            Circle()
                .fill(tint)
                .frame(width: 9, height: 9)
                .overlay(Circle().stroke(Color.white, lineWidth: 1.5))
                .position(anchor)

            HStack(spacing: 4) {
                Image(systemName: isFixed ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                    .font(.system(size: 11, weight: .bold))
                Text(isFixed ? issue.fixed : issue.title)
                    .font(.system(size: 11, weight: .heavy, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .foregroundStyle(tint)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            // Side pills share one width, so both columns line up and the line lands mid-pill.
            .frame(width: issue.side == .below ? nil : Self.sideLabelWidth)
            .background(Capsule().fill(EntryOnboardingStyle.canvasBottom))
            .background(Capsule().fill(tint.opacity(isFixed ? 0.25 : 0)).blur(radius: 8))
            .overlay(Capsule().stroke(tint.opacity(0.6), lineWidth: 1))
            .scaleEffect(isFixed && fixedCount == issue.id + 1 && beat == .fixing ? 1.08 : 1)
            .contentTransition(.opacity)
            .fixedSize()
            .position(label)
        }
        .opacity(shown ? 1 : 0)
        // Grows out of the pin on Cendi.
        .scaleEffect(shown ? 1 : 0.85, anchor: UnitPoint(x: anchor.x / size.width, y: anchor.y / size.height))
        .animation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.75).delay(Double(issue.id) * 0.18), value: shown)
        .animation(reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.7), value: isFixed)
        .allowsHitTesting(false)
    }

    private var scoreBadge: some View {
        VStack(spacing: 0) {
            Text("CENDI’S SCORE")
                .font(.system(size: 8.5, weight: .black, design: .rounded))
                .tracking(0.8)
                .foregroundStyle(Color.white.opacity(0.5))
            // The total gain sits beside the score, so the badge never grows at the end.
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("\(Int(demoScore.rounded()))")
                    .font(.system(size: 26, weight: .black, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(beat == .done ? EntryOnboardingStyle.mint : .white)
                    .fallingDigits()
                if beat == .done {
                    Text("+\(Int(demoEnd - demoStart))")
                        .font(.system(size: 11, weight: .black, design: .rounded))
                        .foregroundStyle(EntryOnboardingStyle.mint)
                        .transition(.scale.combined(with: .opacity))
                }
            }
        }
        .frame(width: 92)
        .padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(EntryOnboardingStyle.canvasBottom.opacity(0.8)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke((beat == .done ? EntryOnboardingStyle.mint : Color.white).opacity(0.25), lineWidth: 1))
        // Each fix bumps the badge and floats a "+5" off it.
        .keyframeAnimator(initialValue: 0.0, trigger: fixedCount) { content, p in
            content.scaleEffect(1 + 0.12 * sin(.pi * p))
        } keyframes: { _ in
            LinearKeyframe(0, duration: 0.01)
            CubicKeyframe(1, duration: 0.35)
        }
        // Floats left off the badge, into the open space by the tag, never onto a label.
        .overlay(alignment: .leading) {
            let pop = fixedCount > 0 && beat == .fixing
            Text("+\(Int((demoEnd - demoStart) / Double(issues.count)))")
                .font(.system(size: 15, weight: .black, design: .rounded))
                .foregroundStyle(EntryOnboardingStyle.mint)
                .shadow(color: EntryOnboardingStyle.mint.opacity(0.7), radius: 6)
                .fixedSize()
                .keyframeAnimator(initialValue: 0.0, trigger: fixedCount) { content, p in
                    content
                        .offset(x: -32 - 18 * p)
                        .opacity(!pop || p >= 1 ? 0 : 1 - p * p)
                } keyframes: { _ in
                    LinearKeyframe(0, duration: 0.01)
                    CubicKeyframe(1, duration: 0.8)
                }
                .allowsHitTesting(false)
        }
        .opacity(beat >= .mapped ? 1 : 0)
        .animation(.easeOut(duration: 0.3), value: beat)
    }

    // MARK: Steps + principle

    private var stepStrip: some View {
        let steps: [(String, String, Beat)] = [
            ("viewfinder", "Scan", .scanning),
            ("scope", "Find fixable", .flagged),
            ("checkmark.circle.fill", "Fix one by one", .fixing),
            ("arrow.up.right", "Re-scan", .rescanning)
        ]
        // The step being acted out right now; "Find" also covers the landmark beat.
        let current = steps.lastIndex { beat >= $0.2 && beat < .done }
        return HStack(alignment: .top, spacing: 0) {
            ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                let isActive = beat >= step.2
                let isCurrent = index == current
                VStack(spacing: 6) {
                    Image(systemName: step.0)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(isActive ? EntryOnboardingStyle.mint : Color.white.opacity(0.35))
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(isActive ? EntryOnboardingStyle.mint.opacity(isCurrent ? 0.24 : 0.14) : Color.white.opacity(0.05)))
                        .overlay(Circle().stroke(EntryOnboardingStyle.mint.opacity(isCurrent ? 0.8 : 0), lineWidth: 1.5))
                        .shadow(color: EntryOnboardingStyle.mint.opacity(isCurrent ? 0.6 : 0), radius: 10)
                        .scaleEffect(isCurrent && !reduceMotion ? 1.12 : 1)
                        .frame(maxWidth: .infinity)
                        .background {
                            // Connector to the next step, 8 pt clear of both circles; fills once that step starts.
                            if index < steps.count - 1 {
                                GeometryReader { geo in
                                    Capsule()
                                        .fill(Color.white.opacity(0.08))
                                        .overlay(alignment: .leading) {
                                            Capsule().fill(EntryOnboardingStyle.mint.opacity(0.7))
                                                .frame(width: beat >= steps[index + 1].2 ? geo.size.width - 50 : 0)
                                        }
                                        .frame(width: geo.size.width - 50, height: 2)
                                        .position(x: geo.size.width, y: geo.size.height / 2)
                                }
                            }
                        }
                    Text(step.1)
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .foregroundStyle(isActive ? .white : Color.white.opacity(0.4))
                        .multilineTextAlignment(.center)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                .frame(maxWidth: .infinity)
                .animation(.spring(response: 0.4, dampingFraction: 0.7), value: beat)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Step \(index + 1): \(step.1)")
            }
        }
    }

    /// Cendi narrates each beat here, then it lands on the takeaway. Fixed height, so the
    /// page never jumps while the lines change.
    private var narration: some View {
        let isDone = beat == .done
        let line = narrationLine
        return HStack(alignment: .top, spacing: 12) {
            Image(systemName: line.symbol)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(isDone ? EntryOnboardingStyle.mint : EntryOnboardingStyle.purpleSoft)
                .frame(width: 38, height: 38)
                .background(Circle().fill((isDone ? EntryOnboardingStyle.mint : EntryOnboardingStyle.purple).opacity(0.18)))
                .contentTransition(.symbolEffect(.replace))
            VStack(alignment: .leading, spacing: 4) {
                Text(line.title)
                    .font(.system(size: 16, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(line.detail)
                    .font(.system(size: 13.5, weight: .medium, design: .rounded))
                    .foregroundStyle(EntryOnboardingStyle.mutedText)
                    .lineLimit(2, reservesSpace: true)
            }
            // One line at a time: the old one is gone before the new one shows.
            .id(line.title)
            .transition(.opacity.animation(.easeOut(duration: 0.15)))
            Spacer(minLength: 0)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(EntryOnboardingStyle.panel))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke((isDone ? EntryOnboardingStyle.mint : Color.white).opacity(isDone ? 0.3 : 0.08), lineWidth: 1))
        .animation(.easeOut(duration: 0.25), value: isDone)
        .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .onTapGesture { tapStage() }
        .accessibilityElement(children: .combine)
    }

    private var narrationLine: (symbol: String, title: String, detail: String) {
        let step = Int((demoEnd - demoStart) / Double(issues.count))
        switch beat {
        case .intro:
            return ("play.fill", "I’ll go first", "Same four steps you’ll do. Tap to speed it up.")
        case .scanning, .mapped:
            return ("viewfinder", beat == .mapped ? "Landmarks mapped" : "Scanning my face…", "Step 1 · Scan. Measure first, don’t guess.")
        case .flagged:
            return ("scope", "Found 3 fixable things", "Step 2 · Puffy eyes, breakouts, head posture.")
        case .fixing:
            let fixed = ["Better sleep", "A skin routine", "Posture work"]
            guard fixedCount > 0 else {
                return ("checkmark.circle.fill", "Fixing them one at a time", "Step 3 · Small fixes, each one measured.")
            }
            return ("checkmark.circle.fill", "\(fixed[min(fixedCount, fixed.count) - 1]) · +\(step)", "Step 3 · Fix \(fixedCount) of \(issues.count). One at a time.")
        case .rescanning:
            return ("arrow.triangle.2.circlepath", "Re-scanning…", "Step 4 · The scan shows what actually changed.")
        case .done:
            return ("wrench.and.screwdriver.fill", "Fix issues. Don’t chase perfect.", "\(Int(demoStart)) → \(Int(demoEnd)). Nobody scores 100. Fix what’s holding you back.")
        }
    }

    private func tapStage() {
        if beat == .done {
            EntryOnboardingHaptics.tap()
            play()
        } else {
            hurry = true
        }
    }

    /// 0 = the issue is on Cendi, 1 = cleared; each fades over its own beat after the fix.
    private func demoLook(at now: Date) -> CendiLook {
        // Once the story is done every issue reads as fully fixed, whatever the timeline caught.
        if beat >= .rescanning { return CendiLook(acne: 0, doubleChin: 0, jawline: 1, eyeBags: 0) }
        func cleared(_ id: Int, over seconds: Double) -> CGFloat {
            guard let fixed = fixedAt[id] else { return 0 }
            return CGFloat(min(max(now.timeIntervalSince(fixed) / seconds, 0), 1))
        }
        let posture = cleared(2, over: 0.7)
        return CendiLook(acne: 1 - cleared(1, over: 0.9), doubleChin: 1 - posture, jawline: posture, eyeBags: 1 - cleared(0, over: 0.6))
    }

    // MARK: Story

    private func play() {
        story?.cancel()
        if reduceMotion {
            beat = .done
            fixedAt = Dictionary(uniqueKeysWithValues: issues.map { ($0.id, Date.distantPast) })
            fixedCount = issues.count
            demoScore = demoEnd
            cue = CendiCue(.settle(.happiness), id: "plan-still")
            return
        }

        beat = .intro
        fixedCount = 0
        fixedAt = [:]
        demoScore = demoStart
        beamProgress = 0
        hurry = false
        story = Task { @MainActor in
            // ~6.5 s end to end; a tap ends the current beat early.
            func wait(_ seconds: Double) async -> Bool {
                #if DEBUG
                // Screenshot runs on a slow simulator: --uitest-slow-demo holds every beat 15x longer.
                let seconds = ProcessInfo.processInfo.arguments.contains("--uitest-slow-demo") ? seconds * 15 : seconds
                #endif
                let deadline = Date.now.addingTimeInterval(seconds)
                while Date.now < deadline, !hurry {
                    try? await Task.sleep(for: .milliseconds(30))
                    if Task.isCancelled { return false }
                }
                hurry = false
                return !Task.isCancelled
            }

            guard await wait(0.5) else { return }
            cue = CendiCue(.demonstrateScan, then: .attention)
            beat = .scanning
            withAnimation(.easeInOut(duration: 0.9)) { beamProgress = 1 }
            EntryOnboardingHaptics.stage()

            guard await wait(1.0) else { return }
            withAnimation(.easeOut(duration: 0.3)) { beat = .mapped }
            EntryOnboardingHaptics.selection()

            guard await wait(0.6) else { return }
            withAnimation(.easeOut(duration: 0.3)) { beat = .flagged }
            cue = CendiCue(.lookToward(CGPoint(x: -0.6, y: 0.1)), then: .thoughtfulness)
            EntryOnboardingHaptics.warning()

            guard await wait(1.0) else { return }
            beat = .fixing
            let step = (demoEnd - demoStart) / Double(issues.count)
            // A different small win for each fix, so three in a row don't read as one loop.
            let reactions: [CendiAct] = [.nodYes, .mittenPump, .acknowledge]
            for index in issues.indices {
                guard await wait(index == 0 ? 0.3 : 0.8) else { return }
                fixedAt[issues[index].id] = .now
                withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) {
                    fixedCount = index + 1
                    demoScore = (demoStart + step * Double(index + 1)).rounded()
                }
                cue = CendiCue(reactions[index], then: .happiness)
                EntryOnboardingHaptics.success()
            }

            guard await wait(0.9) else { return }
            cue = CendiCue(.demonstrateScan, then: .attention)
            beamProgress = 0
            beat = .rescanning
            withAnimation(.easeInOut(duration: 0.8)) { beamProgress = 1 }
            EntryOnboardingHaptics.stage()

            guard await wait(0.9) else { return }
            withAnimation(.spring(response: 0.45, dampingFraction: 0.75)) { beat = .done }
            cue = CendiCue(.jumpCelebrate, then: .happiness)
            EntryOnboardingHaptics.success()
        }
    }
}

#Preview("Outcome goals") {
    EntryOutcomeGoalsOnboardingPage(selection: .constant([.confidence, .appearance]))
        .background(Color.black)
}

#Preview("Outcome plan") {
    EntryOutcomePlanOnboardingPage(selection: [.confidence, .career, .overallLife])
        .background(Color.black)
}

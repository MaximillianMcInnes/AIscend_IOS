//
//  SkinCareRoutineGuideView.swift
//  AIscend
//
//  The walkthrough shown before a skin care session. Like onboarding it runs
//  problem → solution: what the face scan found, then which steps fix each one,
//  which nights run actives, why the order matters, and every step with its
//  amount, reason and technique. Opens automatically the first time a routine
//  is seen and from the session's guide button after that.
//

import SwiftUI

struct SkinCareRoutineGuideView: View {
    let period: SkinCareSessionPeriod
    let brief: SkinCareRoutineBrief
    let steps: [SkinCareSessionStep]
    let onUnlock: () -> Void
    let onStart: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var expandedStepID: String?
    @State private var appeared = false
    @State private var revealRows = false

    private var totalSeconds: Int {
        steps.reduce(0) { $0 + ($1.guide?.timer.totalSeconds ?? 60) }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            AIscendBackdrop()
            RadialGradient(colors: [period.tint.opacity(0.28), .clear], center: .top, startRadius: 10, endRadius: 480)
                .ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    header
                        .modifier(GuideReveal(index: 0, appeared: appeared, reduceMotion: reduceMotion))
                    statsRow
                        .modifier(GuideReveal(index: 1, appeared: appeared, reduceMotion: reduceMotion))

                    problemSection
                        .modifier(GuideReveal(index: 2, appeared: appeared, reduceMotion: reduceMotion))

                    if brief.isPersonalised {
                        solutionSection
                            .modifier(GuideReveal(index: 3, appeared: appeared, reduceMotion: reduceMotion))
                    } else {
                        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                            sectionTitle("YOUR SOLUTION")
                            unlockCard
                        }
                        .modifier(GuideReveal(index: 3, appeared: appeared, reduceMotion: reduceMotion))
                    }

                    if period == .evening, let nightPlan = brief.nightPlan {
                        nightSchedule(nightPlan)
                            .modifier(GuideReveal(index: 3, appeared: appeared, reduceMotion: reduceMotion))
                    }

                    layeringCard
                        .modifier(GuideReveal(index: 4, appeared: appeared, reduceMotion: reduceMotion))

                    stepSection
                        .modifier(GuideReveal(index: 5, appeared: appeared, reduceMotion: reduceMotion))

                    Text(brief.safetyNote)
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, AIscendTheme.Spacing.small)
                .padding(.bottom, 120)
            }
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)

            startBar
        }
        .overlay(alignment: .top) {
            // Keeps scrolled content from running under the status bar.
            LinearGradient(colors: [.black, .black.opacity(0)], startPoint: .top, endPoint: .bottom)
                .frame(height: 24)
                .ignoresSafeArea(edges: .top)
                .allowsHitTesting(false)
        }
        .preferredColorScheme(.dark)
        .onAppear {
            expandedStepID = steps.first?.id
            withAnimation(reduceMotion ? nil : .spring(response: 0.6, dampingFraction: 0.85)) { appeared = true }
            withAnimation(reduceMotion ? nil : .spring(response: 0.44, dampingFraction: 0.82).delay(0.25)) { revealRows = true }
            AIscendSound.reveal.play()
        }
        .accessibilityIdentifier("skin-routine-guide")
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            HStack {
                Text("ROUTINE GUIDE")
                    .font(.system(size: 12, weight: .black, design: .rounded))
                    .tracking(1.6)
                    .foregroundStyle(period.tint)
                Spacer()
                Button(action: onStart) {
                    Text("Skip")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .frame(minWidth: 44, minHeight: 44)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("skin-routine-guide-skip")
            }

            HStack(alignment: .center, spacing: AIscendTheme.Spacing.medium) {
                AIscendMascot(mood: .happy, size: 64, showsHalo: false, tint: period.tint)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Your \(period.shortTitle.lowercased()) routine")
                        .font(.system(size: 28, weight: .black, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 5) {
                        Image(systemName: brief.isPersonalised ? "faceid" : "square.grid.2x2")
                        Text(brief.headline)
                    }
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(brief.isPersonalised ? AIscendTheme.Colors.success : AIscendTheme.Colors.textSecondary)
                }
            }

            Text(brief.summary)
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var statsRow: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            stat(value: "\(steps.count)", label: "steps", symbol: "list.number")
            stat(value: "~\(max(1, Int((Double(totalSeconds) / 60).rounded(.up))))", label: "minutes", symbol: "timer")
            if period == .evening, let nightPlan = brief.nightPlan {
                stat(
                    value: nightPlan.tonightActive == nil ? "Rest" : "Active",
                    label: "tonight",
                    symbol: nightPlan.tonightActive == nil ? "leaf.fill" : "flask.fill"
                )
            } else if brief.isPersonalised {
                stat(value: "\(brief.focuses.count)", label: "targets", symbol: "scope")
            } else {
                stat(value: "Off", label: "face match", symbol: "faceid")
            }
        }
    }

    private func stat(value: String, label: String, symbol: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(period.tint)
            Text(value)
                .font(.system(size: 20, weight: .black, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
            Text(label.uppercased())
                .font(.system(size: 10, weight: .black, design: .rounded))
                .tracking(1.2)
                .foregroundStyle(AIscendTheme.Colors.textMuted)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.05)))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(period.tint.opacity(0.22), lineWidth: 1))
    }

    // MARK: Problem → solution

    /// Without a scan the problem is the generic routine itself.
    private static let genericProblems: [(symbol: String, title: String, detail: String)] = [
        ("person.fill.questionmark", "One routine for every face", "It can't see your jaw, eyes, lips or skin."),
        ("flask", "Wrong actives, wrong nights", "Stacking or skipping them stalls results."),
        ("hand.raised.slash", "No technique", "Same products, half the effect.")
    ]

    private var problemSection: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            sectionTitle(brief.isPersonalised ? "THE PROBLEM: WHAT YOUR SCAN FOUND" : "THE PROBLEM")
            VStack(spacing: 10) {
                if brief.isPersonalised {
                    ForEach(Array(brief.focuses.enumerated()), id: \.element.id) { index, focus in
                        guideSignalRow(
                            symbol: focus.symbol,
                            title: focus.problem,
                            detail: focus.reading,
                            gradient: EntryOnboardingStyle.primaryGradient,
                            glow: EntryOnboardingStyle.purple,
                            index: index
                        )
                    }
                } else {
                    ForEach(Array(Self.genericProblems.enumerated()), id: \.offset) { index, problem in
                        guideSignalRow(
                            symbol: problem.symbol,
                            title: problem.title,
                            detail: problem.detail,
                            gradient: EntryOnboardingStyle.primaryGradient,
                            glow: EntryOnboardingStyle.purple,
                            index: index
                        )
                    }
                }
            }
        }
    }

    private var solutionSection: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            sectionTitle("YOUR SOLUTION: WHAT TO DO")
            VStack(spacing: 10) {
                ForEach(Array(brief.focuses.enumerated()), id: \.element.id) { index, focus in
                    guideSignalRow(
                        symbol: "checkmark",
                        title: focus.goal,
                        detail: solutionText(for: focus),
                        gradient: LinearGradient(
                            colors: [AIscendTheme.Colors.success, EntryOnboardingStyle.mint],
                            startPoint: .leading,
                            endPoint: .trailing
                        ),
                        glow: AIscendTheme.Colors.success,
                        index: brief.focuses.count + index
                    )
                }
            }
        }
    }

    /// The concrete steps that fix a focus: which step, and the first thing to do in it.
    private func solutionText(for focus: SkinCareFocus) -> String {
        let fixes = steps.filter { $0.guide?.focusID == focus.id }
        guard !fixes.isEmpty else {
            let other = period == .morning ? "evening" : "morning"
            return "Keep up SPF and moisturiser here; your \(other) routine has the steps that target it."
        }
        return fixes.map { step in
            let number = (steps.firstIndex { $0.id == step.id } ?? 0) + 1
            guard let firstMove = step.guide?.howTo.first else { return "Step \(number): \(step.title)" }
            return "Step \(number), \(step.title): \(firstMove)"
        }
        .joined(separator: "\n")
    }

    /// Matches onboarding's problem rows: gradient icon tile, rows revealed one by one.
    private func guideSignalRow(
        symbol: String,
        title: String,
        detail: String,
        gradient: LinearGradient,
        glow: Color,
        index: Int
    ) -> some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 19, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 46, height: 46)
                .background(
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .fill(gradient)
                        .shadow(color: glow.opacity(revealRows ? 0.32 : 0), radius: 16, x: 0, y: 7)
                )
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 17, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
                Text(detail)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(EntryOnboardingStyle.mutedText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 80, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.white.opacity(0.055)))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 1))
        .opacity(revealRows ? 1 : 0)
        .offset(y: revealRows || reduceMotion ? 0 : 16)
        .animation(
            reduceMotion ? nil : .spring(response: 0.44, dampingFraction: 0.82).delay(0.25 + Double(index) * 0.08),
            value: revealRows
        )
        .accessibilityElement(children: .combine)
    }

    private var unlockCard: some View {
        Button(action: onUnlock) {
            HStack(spacing: AIscendTheme.Spacing.medium) {
                Image(systemName: "faceid")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(period.tint)
                    .frame(width: 48, height: 48)
                    .background(Circle().fill(period.tint.opacity(0.15)))
                VStack(alignment: .leading, spacing: 3) {
                    Text("Match this routine to your face")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    Text("Your scan targets jawline puffiness, eye area, lips, clarity and more, with a treatment-night schedule.")
                        .font(.system(size: 12.5, weight: .medium, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
            }
            .padding(AIscendTheme.Spacing.medium)
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(LinearGradient(colors: [period.tint.opacity(0.16), Color.white.opacity(0.04)], startPoint: .topLeading, endPoint: .bottomTrailing))
            )
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(period.tint.opacity(0.35), lineWidth: 1))
        }
        .buttonStyle(PressableScaleButtonStyle(pressedScale: 0.97, pressedOpacity: 0.9))
    }

    // MARK: Night schedule

    private func nightSchedule(_ plan: SkinCareNightPlan) -> some View {
        // Monday-first week; Calendar weekdays are 1 = Sunday.
        let week: [(weekday: Int, letter: String)] = [(2, "M"), (3, "T"), (4, "W"), (5, "T"), (6, "F"), (7, "S"), (1, "S")]
        return VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            sectionTitle("YOUR WEEK OF NIGHTS")
            HStack(spacing: 6) {
                ForEach(week, id: \.weekday) { day in
                    let active = plan.activeByWeekday[day.weekday].flatMap(SkinCareActive.init(rawValue:))
                    let isTonight = day.weekday == plan.tonightWeekday
                    VStack(spacing: 6) {
                        Text(day.letter)
                            .font(.system(size: 12, weight: .black, design: .rounded))
                            .foregroundStyle(isTonight ? Color.black : AIscendTheme.Colors.textSecondary)
                            .frame(width: 26, height: 26)
                            .background(Circle().fill(isTonight ? Color.white : Color.clear))
                        Image(systemName: active == nil ? "leaf.fill" : "flask.fill")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(active == nil ? AIscendTheme.Colors.success : period.tint)
                        Text(active?.shortName.uppercased() ?? "REST")
                            .font(.system(size: 8.5, weight: .black, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textMuted)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(isTonight ? period.tint.opacity(0.18) : Color.white.opacity(0.04))
                    )
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(isTonight ? "Tonight, " : "")\(active.map { "\($0.title) night" } ?? "Recovery night")")
                }
            }
            Text("Actives on treatment nights only, never stacked. Recovery nights let the barrier catch up, which is what keeps you consistent.")
                .font(.system(size: 12.5, weight: .medium, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Layering

    private var layeringCard: some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
            VStack(spacing: 3) {
                ForEach(0..<4, id: \.self) { layer in
                    Capsule()
                        .fill(period.tint.opacity(0.25 + Double(layer) * 0.2))
                        .frame(width: 30, height: 6 + CGFloat(layer) * 2)
                }
            }
            .padding(.top, 4)
            VStack(alignment: .leading, spacing: 4) {
                Text("THE ORDER MATTERS")
                    .font(.system(size: 11, weight: .black, design: .rounded))
                    .tracking(1.3)
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                Text(brief.layeringRule)
                    .font(.system(size: 14.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(AIscendTheme.Spacing.medium)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white.opacity(0.05)))
    }

    // MARK: Steps

    private var stepSection: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            sectionTitle("STEP BY STEP")
            VStack(spacing: 8) {
                ForEach(Array(steps.enumerated()), id: \.element.id) { index, step in
                    guideStepCard(step, number: index + 1, isLast: index == steps.count - 1)
                }
            }
        }
    }

    private func guideStepCard(_ step: SkinCareSessionStep, number: Int, isLast: Bool) -> some View {
        let isExpanded = expandedStepID == step.id
        let focus = step.guide?.focusID.flatMap { id in brief.focuses.first { $0.id == id } }

        return Button {
            AIscendHaptics.selection()
            withAnimation(reduceMotion ? nil : .spring(response: 0.38, dampingFraction: 0.86)) {
                expandedStepID = isExpanded ? nil : step.id
            }
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .center, spacing: AIscendTheme.Spacing.small) {
                    Text("\(number)")
                        .font(.system(size: 15, weight: .black, design: .rounded))
                        .foregroundStyle(isExpanded ? Color.black : period.tint)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(isExpanded ? period.tint : period.tint.opacity(0.14)))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(step.title)
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 6) {
                            if let seconds = step.guide?.timer.totalSeconds {
                                Label(Self.clock(seconds), systemImage: "timer")
                            }
                            if let focus {
                                Label(focus.title, systemImage: focus.symbol)
                                    .lineLimit(1)
                            } else if step.guide?.isOptional == true {
                                Text("Optional")
                            }
                        }
                        .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                        .rotationEffect(.degrees(isExpanded ? 180 : 0))
                }

                if isExpanded, let guide = step.guide {
                    VStack(alignment: .leading, spacing: 10) {
                        if let amount = guide.amount {
                            Label(amount, systemImage: "drop.halffull")
                                .font(.system(size: 12.5, weight: .bold, design: .rounded))
                                .foregroundStyle(period.tint)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Capsule().fill(period.tint.opacity(0.12)))
                        }
                        Text(guide.why)
                            .font(.system(size: 14, weight: .medium, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textSecondary)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        VStack(alignment: .leading, spacing: 7) {
                            ForEach(Array(guide.howTo.enumerated()), id: \.offset) { offset, line in
                                HStack(alignment: .firstTextBaseline, spacing: 8) {
                                    Text("\(offset + 1)")
                                        .font(.system(size: 11, weight: .black, design: .rounded))
                                        .foregroundStyle(period.tint)
                                        .frame(width: 16)
                                    Text(line)
                                        .font(.system(size: 13.5, weight: .regular, design: .rounded))
                                        .foregroundStyle(AIscendTheme.Colors.textPrimary.opacity(0.9))
                                        .multilineTextAlignment(.leading)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.black.opacity(0.3)))
                    }
                    .padding(.leading, 42)
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(isExpanded ? period.tint.opacity(0.08) : Color.white.opacity(0.04))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(isExpanded ? period.tint.opacity(0.3) : Color.clear, lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: Start

    private var startBar: some View {
        Button(action: onStart) {
            HStack(spacing: 8) {
                Image(systemName: "play.fill")
                Text("Start guided routine")
            }
            .font(.system(size: 17, weight: .bold, design: .rounded))
            .foregroundStyle(Color.black)
            .frame(maxWidth: .infinity)
            .frame(height: 56)
            .background(Capsule().fill(Color.white))
            .shadow(color: period.tint.opacity(0.45), radius: 18)
        }
        .buttonStyle(PressableScaleButtonStyle(pressedScale: 0.97, pressedOpacity: 0.9))
        .padding(.horizontal, AIscendTheme.Spacing.screenInset)
        .padding(.top, AIscendTheme.Spacing.large)
        .padding(.bottom, AIscendTheme.Spacing.medium)
        .background(
            LinearGradient(colors: [.clear, AIscendTheme.Colors.canvasBottom.opacity(0.9), AIscendTheme.Colors.canvasBottom], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea(edges: .bottom)
        )
        .accessibilityIdentifier("skin-routine-guide-start")
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12, weight: .black, design: .rounded))
            .tracking(1.4)
            .foregroundStyle(AIscendTheme.Colors.textMuted)
    }

    static func clock(_ seconds: Int) -> String {
        String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}

/// Staggered fade-and-rise for the guide's sections.
private struct GuideReveal: ViewModifier {
    let index: Int
    let appeared: Bool
    let reduceMotion: Bool

    func body(content: Content) -> some View {
        content
            .opacity(appeared ? 1 : 0)
            .offset(y: appeared || reduceMotion ? 0 : 18)
            .animation(
                reduceMotion ? nil : .spring(response: 0.55, dampingFraction: 0.85).delay(Double(index) * 0.06),
                value: appeared
            )
    }
}

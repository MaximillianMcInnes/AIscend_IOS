//
//  EntryRoutineBuildOnboardingPage.swift
//  AIscend
//

import StoreKit
import SwiftUI

struct EntryRoutineBuildOnboardingPage: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.requestReview) private var requestReview

    let name: String
    let outcomes: Set<EntryOutcomeGoal>
    let dedicationMinutes: Double
    let goals: [AnalysisGoal]
    let lifestyle: RoutineLifestyleProfile
    @Binding var isComplete: Bool
    let onPlanReady: () -> Void

    @State private var buildStart = Date()
    @State private var activeStep = 0
    @State private var buildTask: Task<Void, Never>?
    /// What the face scan found, so the plan can quote it back.
    @State private var scan = CendiJourneyMemory.load()

    private var primaryGoals: [AnalysisGoal] {
        Array((goals.isEmpty ? [.overallAttractiveness, .skin, .symmetry] : goals).prefix(3))
    }

    private var planOwner: String {
        let trimmed = EntryOnboardingNameValidator.normalized(name)
        return trimmed.isEmpty ? "your" : "\(trimmed)’s"
    }

    private var readyTitle: String {
        let trimmed = EntryOnboardingNameValidator.normalized(name)
        return trimmed.isEmpty ? "Your plan is ready" : "\(trimmed)’s plan is ready"
    }

    /// The real starter steps, from the same action catalogue as the scan results:
    /// one per goal, then what the scan found. Morning steps go first.
    private var planRows: [PlanRow] {
        let weakest = scan.weakest.map { $0.lowercased() }
        var rows: [PlanRow] = []
        func add(_ action: GlowupAction, symbol: String, basis: String) {
            guard rows.count < 3, !rows.contains(where: { $0.action.title == action.title }) else { return }
            rows.append(PlanRow(action: action, symbol: symbol, basis: basis))
        }
        for goal in primaryGoals {
            // Symmetry and overall goals have no step of their own: the scan picks it.
            let fromScan = (goal == .symmetry || goal == .overallAttractiveness) && weakest != nil
            add(
                SymmetryFreeStep.action(goal: goal, weakestPoint: weakest),
                symbol: goal.symbol,
                basis: fromScan ? "Your scan: most room at \(weakest ?? "")" : "Your \(goal.shortTitle.lowercased()) goal"
            )
        }
        if let weakest {
            add(SymmetryFreeStep.action(goal: nil, weakestPoint: weakest), symbol: "scope", basis: "Your scan: most room at \(weakest)")
        }
        add(GlowupSharedAction.walkSteps, symbol: "figure.walk", basis: "Sharpens your whole face")
        add(GlowupSharedAction.progressPhoto, symbol: "camera.fill", basis: "So you can see it working")
        return rows.filter(\.isMorning) + rows.filter { !$0.isMorning }
    }

    /// Cendi narrates each step from the user's own answers.
    private var cendiLine: String {
        if isComplete { return ReviewMoment.planBuilt.cendiLine.text }
        switch activeStep {
        case 0: return "\(minutesLabel) min a day? I can work with that."
        case 1:
            if let weakest = scan.weakest {
                return "Your scan says your \(weakest.lowercased()) has the most room. That’s in."
            }
            return "\((primaryGoals.first ?? .overallAttractiveness).shortTitle) goes first."
        case 2:
            return lifestyle.wakeUpHour == nil
                ? "Starting your day with something small."
                : "You’re up at \(lifestyle.wakeLabel), so that’s where your day starts."
        case 3:
            return lifestyle.workSchoolStartHour == nil || lifestyle.workSchoolEndHour == nil
                ? "Keeping it light so it fits around your day."
                : "Working around \(lifestyle.workSchoolStartLabel)-\(lifestyle.workSchoolEndLabel) so nothing clashes."
        default: return "Last touches. Making day one actually doable."
        }
    }

    /// Cendi thinks, glances at the plan, nods, then celebrates when it lands.
    private var cendiCue: CendiCue {
        if isComplete { return CendiCue(.celebrate, id: "plan-built") }
        let acts: [CendiAct] = [.settle(.thoughtfulness), .lookToward(CGPoint(x: 0.6, y: 0.6)), .nodYes, .acknowledge, .settle(.thoughtfulness)]
        return CendiCue(acts[min(activeStep, acts.count - 1)], id: "build-\(activeStep)")
    }

    private var minutesLabel: String {
        let minutes = Int(dedicationMinutes.rounded())
        return minutes >= 60 ? "60+" : "\(minutes)"
    }

    var body: some View {
        EntryOnboardingPageContainer(
            title: isComplete ? readyTitle : "Building \(planOwner) plan",
            subtitle: "From your goals, your scan and your day.",
            usesTypewriterSubtitle: false
        ) {
            VStack(spacing: 18) {
                cendiHeader
                planCard
                    .accessibilityIdentifier(isComplete ? "routine-plan-ready" : "routine-plan-building")
            }
            .animation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.84), value: isComplete)
            .onAppear {
                scan = CendiJourneyMemory.load()
                isComplete = false
                activeStep = 0
                buildStart = Date()
                startBuildSequence()
            }
            .onDisappear {
                buildTask?.cancel()
                buildTask = nil
            }
        }
        .overlay { if ProcessInfo.processInfo.arguments.contains("--tmp-tuning-harness") { TmpTuningHarness() } } // TMP-HARNESS
    }

    private var totalBuildSeconds: Double {
        Double(Self.buildSteps) * Self.stepSeconds
    }

    /// Cendi inside one clean progress ring, talking beside it.
    private var cendiHeader: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(RadialGradient(
                        colors: [EntryOnboardingStyle.purple.opacity(0.45), .clear],
                        center: .center,
                        startRadius: 4,
                        endRadius: 56
                    ))
                Circle()
                    .stroke(Color.white.opacity(0.08), lineWidth: 5)
                    .padding(6)
                // Clock-driven so it climbs smoothly instead of jumping per step.
                TimelineView(.animation(minimumInterval: 1.0 / 30, paused: isComplete)) { timeline in
                    let elapsed = timeline.date.timeIntervalSince(buildStart)
                    let progress = isComplete ? 1 : min(max(elapsed / totalBuildSeconds, 0.02), 0.99)
                    Circle()
                        .trim(from: 0, to: progress)
                        .stroke(
                            isComplete ? AnyShapeStyle(EntryOnboardingStyle.mint) : AnyShapeStyle(EntryOnboardingStyle.primaryGradient),
                            style: StrokeStyle(lineWidth: 5, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .padding(6)
                }
                CendiCharacter(size: 64, cue: cendiCue, showsHalo: false)
            }
            .frame(width: 104, height: 104)
            .overlay(alignment: .bottomTrailing) {
                if isComplete {
                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .black))
                        .foregroundStyle(EntryOnboardingStyle.canvasBottom)
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(EntryOnboardingStyle.mint))
                        .offset(x: -6, y: -6)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(isComplete ? "Plan ready" : "Building your plan")
            .accessibilityIdentifier("routine-build-progress")

            CendiBubble(text: cendiLine, fontSize: 14, tailEdge: .leading)
        }
    }

    /// Day one: three real steps that drop into fixed slots as the build runs.
    private var planCard: some View {
        let rows = planRows
        let filled = isComplete ? rows.count : min(activeStep, rows.count)
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("DAY 1")
                    .font(.system(size: 12, weight: .black, design: .rounded))
                    .tracking(1.4)
                    .foregroundStyle(EntryOnboardingStyle.purpleSoft)
                Spacer()
                Text("\(minutesLabel) min a day")
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .foregroundStyle(EntryOnboardingStyle.mutedText)
                    .lineLimit(1)
                    .fixedSize()
            }

            ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                Group {
                    if index < filled {
                        planRow(row)
                            .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .bottom)))
                    } else {
                        placeholderRow
                    }
                }
                if index < rows.count - 1 {
                    Divider().overlay(Color.white.opacity(0.06))
                }
            }

            HStack(spacing: 7) {
                Image(systemName: "clock")
                    .font(.system(size: 11, weight: .bold))
                Text(scheduleLine)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(EntryOnboardingStyle.mutedText)
            .padding(.top, 2)
        }
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(EntryOnboardingStyle.panelStrong.opacity(0.85)))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(EntryOnboardingStyle.purpleSoft.opacity(isComplete ? 0.45 : 0.2), lineWidth: 1)
        )
        .animation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.82), value: filled)
    }

    private var scheduleLine: String {
        if lifestyle.workSchoolStartHour != nil, lifestyle.workSchoolEndHour != nil {
            return "Fits \(lifestyle.wakeLabel) to \(lifestyle.bedLabel), clear of \(lifestyle.workSchoolStartLabel)-\(lifestyle.workSchoolEndLabel)"
        }
        return "Fits between \(lifestyle.wakeLabel) and \(lifestyle.bedLabel)"
    }

    private func planRow(_ row: PlanRow) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: row.symbol)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(EntryOnboardingStyle.purpleSoft)
                .frame(width: 38, height: 38)
                .background(Circle().fill(EntryOnboardingStyle.purple.opacity(0.2)))
            VStack(alignment: .leading, spacing: 3) {
                Text(row.action.title)
                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
                Text("\(row.cadence) · \(row.basis)")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(EntryOnboardingStyle.mutedText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    private var placeholderRow: some View {
        HStack(spacing: 12) {
            Circle()
                .stroke(EntryOnboardingStyle.purpleSoft.opacity(0.4), style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                .frame(width: 38, height: 38)
            VStack(alignment: .leading, spacing: 7) {
                Capsule().fill(Color.white.opacity(0.09)).frame(width: 170, height: 11)
                Capsule().fill(Color.white.opacity(0.05)).frame(width: 120, height: 9)
            }
            Spacer(minLength: 0)
        }
        .frame(minHeight: 40)
        .phaseAnimator([0.5, 1.0]) { content, phase in
            content.opacity(reduceMotion ? 1 : phase)
        } animation: { _ in .easeInOut(duration: 0.7) }
        .accessibilityHidden(true)
    }

    /// Five narrated beats, one second each: the same pace as before.
    private static let buildSteps = 5
    private static let stepSeconds: Double = 1.0

    private func startBuildSequence() {
        buildTask?.cancel()
        let steps = Self.buildSteps

        buildTask = Task {
            for step in 0..<steps {
                guard !Task.isCancelled else {
                    return
                }

                await MainActor.run {
                    activeStep = step
                    AIscendHaptics.selectionHapticOnly()
                }

                try? await Task.sleep(for: .seconds(Self.stepSeconds))
            }

            guard !Task.isCancelled else { return }

            await MainActor.run {
                activeStep = steps
                isComplete = true
                onPlanReady()
            }

            // Play the finish once the ring has landed, not as it starts filling.
            try? await Task.sleep(nanoseconds: reduceMotion ? 0 : 420_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                AIscendSound.planReady.play()
                AIscendHaptics.successHapticOnly()
            }

            // Let Cendi's "done" line land, then the rating ask. Leaving the page cancels it.
            try? await Task.sleep(for: .seconds(1.6))
            guard !Task.isCancelled else { return }
            await MainActor.run { askForRating() }
        }
    }

    /// The native review sheet, under the same caps as every other rating ask.
    private func askForRating() {
        ReviewMoments.shared.askNow(.planBuilt, appArea: "onboarding", using: requestReview)
    }
}

private struct PlanRow: Identifiable {
    let action: GlowupAction
    let symbol: String
    let basis: String

    var id: String { action.title }
    var cadence: String { action.cadence ?? "Daily" }
    var isMorning: Bool { cadence.localizedCaseInsensitiveContains("morning") }
}

#Preview {
    EntryRoutineBuildOnboardingPage(
        name: "Alex",
        outcomes: [.confidence, .appearance],
        dedicationMinutes: 60,
        goals: [.jawline, .skin, .symmetry],
        lifestyle: RoutineLifestyleProfile(
            workSchoolStartHour: 9,
            workSchoolStartMinute: 0,
            workSchoolEndHour: 17,
            workSchoolEndMinute: 0,
            wakeUpHour: 7,
            wakeUpMinute: 0,
            bedTimeHour: 22,
            bedTimeMinute: 30
        ),
        isComplete: .constant(false),
        onPlanReady: {}
    )
    .background(EntryOnboardingStyle.panelStrong)
}

// TMP-HARNESS
private struct TmpTuningHarness: View {
    @State private var finished = false
    @State private var handoff = false
    @State private var shown = false
    var body: some View {
        ZStack {
            if !shown { Color.clear.task { try? await Task.sleep(for: .seconds(10)); shown = true } } else if handoff { Color.clear } else {
                EntryTuningResultsOnboardingView(isFinished: finished) { handoff = true }
                    .task { try? await Task.sleep(for: .seconds(4)); finished = true }
            }
        }
    }
}

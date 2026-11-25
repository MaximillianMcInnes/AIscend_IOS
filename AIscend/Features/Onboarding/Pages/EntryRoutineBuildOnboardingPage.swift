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

    private var outcomeLabel: String {
        let labels = outcomes.ordered.prefix(2).map(\.shortTitle)
        return labels.isEmpty ? "Personal growth" : labels.joined(separator: " + ")
    }

    private var buildSteps: [PlanBuildStep] {
        [
            PlanBuildStep(title: "Reading your answers", detail: "\(outcomeLabel) • \(minutesLabel) min/day", symbol: "slider.horizontal.3"),
            PlanBuildStep(title: "Mapping priorities", detail: primaryGoals.map(\.shortTitle).joined(separator: " + "), symbol: "sparkles"),
            PlanBuildStep(title: "Fitting your schedule", detail: "\(lifestyle.wakeLabel) wake • \(lifestyle.bedLabel) wind-down", symbol: "clock.fill"),
            PlanBuildStep(title: "Protecting your time", detail: "Clear of \(lifestyle.workSchoolStartLabel)-\(lifestyle.workSchoolEndLabel) commitments", symbol: "calendar.badge.clock"),
            PlanBuildStep(title: "Finalising your plan", detail: "A realistic first day built around you", symbol: "checkmark.seal.fill")
        ]
    }

    private var recommendations: [EntryPersonalizedPlanItem] {
        let focus = primaryGoals.first ?? .overallAttractiveness
        return [
            EntryPersonalizedPlanItem(
                id: "morning-focus",
                timeLabel: lifestyle.wakeLabel,
                title: focus.morningPlanTitle,
                detail: "Start with a short \(focus.shortTitle.lowercased()) action that fits inside your \(minutesLabel)-minute daily commitment.",
                symbol: focus.symbol,
                accent: .dawn
            ),
            EntryPersonalizedPlanItem(
                id: "before-commitments",
                timeLabel: "Before \(lifestyle.workSchoolStartLabel)",
                title: "Prime your day",
                detail: "Use a brief grooming, hydration, or posture check before work or school begins.",
                symbol: "sparkles",
                accent: .mint
            ),
            EntryPersonalizedPlanItem(
                id: "during-commitments",
                timeLabel: "During the day",
                title: "One posture reset",
                detail: "Stack your head comfortably over your shoulders and take one short movement break.",
                symbol: "figure.stand",
                accent: .sky
            ),
            EntryPersonalizedPlanItem(
                id: "evening-review",
                timeLabel: "Before \(lifestyle.bedLabel)",
                title: "Close the loop",
                detail: "Check off today’s action and prepare the smallest useful step for tomorrow.",
                symbol: "checkmark.circle.fill",
                accent: .mint
            )
        ]
    }

    /// Cendi narrates each step from the user's own answers.
    private var cendiLine: String {
        if isComplete { return ReviewMoment.planBuilt.cendiLine.text }
        switch activeStep {
        case 0: return "\(minutesLabel) min a day? I can work with that."
        case 1: return "\((primaryGoals.first ?? .overallAttractiveness).shortTitle) goes in your morning block."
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

    /// Cendi reacts to each step: thinking, checking an orbiting goal, nods, then celebrates.
    private var cendiCue: CendiCue {
        if isComplete { return CendiCue(.celebrate, id: "plan-built") }
        let acts: [CendiAct] = [.settle(.thoughtfulness), .lookToward(CGPoint(x: 0.8, y: -0.4)), .nodYes, .acknowledge, .settle(.thoughtfulness)]
        return CendiCue(acts[min(activeStep, acts.count - 1)], id: "build-\(activeStep)")
    }

    private var minutesLabel: String {
        let minutes = Int(dedicationMinutes.rounded())
        return minutes >= 60 ? "60+" : "\(minutes)"
    }

    var body: some View {
        EntryOnboardingPageContainer(
            title: isComplete ? readyTitle : "Building \(planOwner) plan",
            subtitle: "Your goals, \(minutesLabel) minutes a day and your schedule, in one plan.",
            usesTypewriterSubtitle: false
        ) {
            VStack(spacing: 16) {
                routineCore
                    .frame(maxWidth: .infinity)

                CendiBubble(text: cendiLine, fontSize: 14, tailEdge: .top, alignment: .center)

                if !isComplete {
                    stepTicker
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                }

                dayTimeline
                    .accessibilityIdentifier(isComplete ? "routine-plan-ready" : "routine-plan-building")
            }
            .animation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.84), value: isComplete)
            .onAppear {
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
        Double(buildSteps.count) * Self.stepSeconds
    }

    /// Smooth, continuous percentage driven by the clock, so it climbs instead of jumping in 20% steps.
    private var routineCore: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: isComplete)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            let elapsed = timeline.date.timeIntervalSince(buildStart)
            let progress = isComplete ? 1 : min(max(elapsed / totalBuildSeconds, 0), 0.99)
            let spin = reduceMotion ? 0 : t

            ZStack {
                Circle()
                    .fill(RadialGradient(
                        colors: [EntryOnboardingStyle.purple.opacity(isComplete ? 0.5 : 0.34 + 0.1 * sin(spin * 2)), .clear],
                        center: .center,
                        startRadius: 8,
                        endRadius: 140
                    ))
                    .frame(width: 280, height: 280)

                Circle()
                    .stroke(EntryOnboardingStyle.purpleSoft.opacity(0.28), style: StrokeStyle(lineWidth: 1.2, dash: [2, 6]))
                    .frame(width: 214, height: 214)
                    .rotationEffect(.degrees(spin * 14))

                // The user's own focus areas orbit the core while it builds.
                ForEach(Array(primaryGoals.enumerated()), id: \.offset) { index, goal in
                    let angle = Angle.degrees(spin * 26 + Double(index) * 120)
                    Image(systemName: goal.symbol)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 32, height: 32)
                        .background(Circle().fill(EntryOnboardingStyle.panelStrong))
                        .overlay(Circle().stroke(EntryOnboardingStyle.purpleSoft.opacity(0.6), lineWidth: 1))
                        .shadow(color: EntryOnboardingStyle.purpleSoft.opacity(0.6), radius: 8)
                        .offset(x: 107 * cos(angle.radians), y: 107 * sin(angle.radians))
                        .opacity(isComplete ? 0 : 1)
                }

                Circle()
                    .trim(from: 0, to: 0.18)
                    .stroke(EntryOnboardingStyle.mint, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .shadow(color: EntryOnboardingStyle.mint.opacity(0.8), radius: 5)
                    .frame(width: 186, height: 186)
                    .rotationEffect(.degrees(-spin * 120))
                    .opacity(isComplete ? 0 : 1)

                Circle()
                    .stroke(Color.white.opacity(0.08), lineWidth: 11)
                    .frame(width: 156, height: 156)
                Circle()
                    .trim(from: 0, to: max(progress, 0.02))
                    .stroke(
                        AngularGradient(colors: [EntryOnboardingStyle.purpleDeep, EntryOnboardingStyle.purpleSoft, .white, EntryOnboardingStyle.mint], center: .center),
                        style: StrokeStyle(lineWidth: 11, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .shadow(color: EntryOnboardingStyle.purpleSoft.opacity(0.55), radius: 12)
                    .frame(width: 156, height: 156)

                Circle()
                    .fill(RadialGradient(
                        colors: [EntryOnboardingStyle.purple.opacity(0.55), EntryOnboardingStyle.canvasBottom.opacity(0.9)],
                        center: .center,
                        startRadius: 6,
                        endRadius: 70
                    ))
                    .frame(width: 124, height: 124)

                Text(isComplete ? "Ready" : "\(Int(progress * 100))%")
                    .font(.system(size: 22, weight: .black, design: .rounded))
                    .foregroundStyle(isComplete ? EntryOnboardingStyle.mint : .white)
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize()
                    .offset(y: 38)
            }
            .frame(height: 236)
        }
        .overlay {
            // Outside the TimelineView so Cendi isn't rebuilt 30 times a second.
            CendiCharacter(size: 70, cue: cendiCue, showsHalo: false)
                .offset(y: -14)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isComplete ? "Plan ready" : "Building your plan")
        .accessibilityIdentifier("routine-build-progress")
    }

    /// One live step at a time, with a segment bar for all five, so nothing gets cut off.
    private var stepTicker: some View {
        let step = buildSteps[min(activeStep, buildSteps.count - 1)]
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: step.symbol)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(EntryOnboardingStyle.purpleSoft)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(EntryOnboardingStyle.purple.opacity(0.22)))
                    .symbolEffect(.pulse, isActive: !reduceMotion)

                VStack(alignment: .leading, spacing: 3) {
                    Text(step.title)
                        .font(.system(size: 16, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(step.detail)
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(EntryOnboardingStyle.mutedText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                Spacer(minLength: 0)
            }
            .id(activeStep)
            .transition(reduceMotion ? .opacity : .push(from: .bottom))

            HStack(spacing: 5) {
                ForEach(buildSteps.indices, id: \.self) { index in
                    Capsule()
                        .fill(index <= activeStep ? AnyShapeStyle(EntryOnboardingStyle.primaryGradient) : AnyShapeStyle(Color.white.opacity(0.10)))
                        .frame(height: 4)
                        .shadow(color: EntryOnboardingStyle.purpleSoft.opacity(index == activeStep ? 0.8 : 0), radius: 4)
                }
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(EntryOnboardingStyle.purple.opacity(0.12)))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(EntryOnboardingStyle.purpleSoft.opacity(0.4), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .animation(reduceMotion ? nil : .spring(response: 0.38, dampingFraction: 0.85), value: activeStep)
    }

    /// The day assembles block by block as the build runs; when it finishes this is the plan.
    private var dayTimeline: some View {
        let visible = isComplete ? recommendations.count : min(activeStep, recommendations.count)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 9) {
                Image(systemName: "calendar.badge.clock")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(EntryOnboardingStyle.purpleSoft)
                Text(isComplete ? "Your starter plan" : "Your day, taking shape")
                    .font(.system(size: 15, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .contentTransition(.opacity)
                Spacer()
                Text("\(minutesLabel) min/day")
                    .font(.system(size: 11, weight: .black, design: .rounded))
                    .foregroundStyle(EntryOnboardingStyle.mutedText)
                    .lineLimit(1)
                    .fixedSize()
            }
            .padding(.bottom, 12)

            ForEach(Array(recommendations.prefix(visible).enumerated()), id: \.element.id) { index, item in
                timelineRow(item, isLast: index == recommendations.count - 1)
                    .transition(reduceMotion ? .opacity : .asymmetric(
                        insertion: .move(edge: .leading).combined(with: .opacity).combined(with: .scale(scale: 0.9, anchor: .leading)),
                        removal: .opacity
                    ))
            }

            if visible < recommendations.count {
                HStack(spacing: 11) {
                    Circle()
                        .stroke(EntryOnboardingStyle.purpleSoft.opacity(0.5), style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                        .frame(width: 30, height: 30)
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.white.opacity(0.05))
                        .frame(height: 44)
                        .overlay(alignment: .leading) {
                            Text("Placing your next block…")
                                .font(.system(size: 12, weight: .bold, design: .rounded))
                                .foregroundStyle(Color.white.opacity(0.4))
                                .padding(.leading, 12)
                        }
                        .phaseAnimator([0.45, 1.0]) { content, phase in
                            content.opacity(reduceMotion ? 1 : phase)
                        } animation: { _ in .easeInOut(duration: 0.7) }
                }
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.white.opacity(0.05)))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 1))
        .animation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.8), value: visible)
    }

    private func timelineRow(_ item: EntryPersonalizedPlanItem, isLast: Bool) -> some View {
        let tint = color(for: item.accent)
        return HStack(alignment: .top, spacing: 11) {
            VStack(spacing: 0) {
                Image(systemName: item.symbol)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(tint)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(tint.opacity(0.18)))
                    .shadow(color: tint.opacity(0.5), radius: 6)
                if !isLast {
                    Rectangle()
                        .fill(LinearGradient(colors: [tint.opacity(0.5), .clear], startPoint: .top, endPoint: .bottom))
                        .frame(width: 2)
                        .frame(minHeight: 18)
                }
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(item.timeLabel)
                        .font(.system(size: 12, weight: .black, design: .rounded))
                        .foregroundStyle(tint)
                        .monospacedDigit()
                        .lineLimit(1)
                        .fixedSize()
                    Text(item.title)
                        .font(.system(size: 14, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.82)
                }
                Text(item.detail)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(EntryOnboardingStyle.mutedText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.bottom, isLast ? 0 : 12)
            Spacer(minLength: 0)
        }
    }

    private func color(for accent: RoutineAccent) -> Color {
        switch accent {
        case .dawn:
            EntryOnboardingStyle.purpleSoft
        case .sky:
            EntryOnboardingStyle.cyan
        case .mint:
            EntryOnboardingStyle.mint
        }
    }

    private static let stepSeconds: Double = 1.0

    private func startBuildSequence() {
        buildTask?.cancel()
        let steps = buildSteps.count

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

private struct EntryPersonalizedPlanItem: Identifiable {
    let id: String
    let timeLabel: String
    let title: String
    let detail: String
    let symbol: String
    let accent: RoutineAccent
}

private extension AnalysisGoal {
    var morningPlanTitle: String {
        switch self {
        case .jawline: "Jaw and posture reset"
        case .skin: "Skin baseline check"
        case .eyes: "Rested-eye reset"
        case .hair: "Hair and grooming check"
        case .symmetry: "Alignment reset"
        case .overallAttractiveness: "Presentation reset"
        }
    }
}

private struct PlanBuildStep: Identifiable {
    let title: String
    let detail: String
    let symbol: String

    var id: String { title }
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
    .background(Color.black)
}

// TMP-HARNESS
private struct TmpTuningHarness: View {
    @State private var finished = false
    @State private var handoff = false
    @State private var shown = false
    var body: some View {
        ZStack {
            if !shown { Color.clear.task { try? await Task.sleep(for: .seconds(10)); shown = true } } else if handoff { EntryAccountHandoffView(onContinue: {}, onRetakePhoto: {}) } else {
                EntryTuningResultsOnboardingView(isFinished: finished) { handoff = true }
                    .task { try? await Task.sleep(for: .seconds(4)); finished = true }
            }
        }
    }
}

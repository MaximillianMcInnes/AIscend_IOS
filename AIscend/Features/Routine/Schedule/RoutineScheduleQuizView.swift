//
//  RoutineScheduleQuizView.swift
//  AIscend
//

import SwiftUI

/// Post-scan quiz that captures the user's real day so the routine can be timed around it.
struct RoutineScheduleQuizView: View {
    private enum Page: Int, CaseIterable {
        case intro
        case wakeUp
        case bedTime
        case sleepVerdict
        case workStart
        case workEnd
        case activeDays
        case dayActivity
        case workout
        case meals
        case building
    }

    let onComplete: (RoutineLifestyleProfile) -> Void
    let onDismiss: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var draft: RoutineLifestyleProfile
    @State private var page: Page = .intro
    @State private var buildStageIndex = 0
    @State private var buildTask: Task<Void, Never>?

    init(
        initialLifestyle: RoutineLifestyleProfile,
        fallbackWakeHour: Int = 7,
        fallbackWakeMinute: Int = 0,
        onComplete: @escaping (RoutineLifestyleProfile) -> Void,
        onDismiss: @escaping () -> Void
    ) {
        var seeded = initialLifestyle
        if seeded.wakeUpHour == nil || seeded.wakeUpMinute == nil {
            seeded.wakeUpHour = fallbackWakeHour
            seeded.wakeUpMinute = fallbackWakeMinute
        }
        if seeded.bedTimeHour == nil || seeded.bedTimeMinute == nil {
            seeded.bedTimeHour = 22
            seeded.bedTimeMinute = 30
        }
        _draft = State(initialValue: seeded)
        self.onComplete = onComplete
        self.onDismiss = onDismiss
    }

    var body: some View {
        ZStack {
            EntryOnboardingBackdrop()

            VStack(spacing: 0) {
                topBar
                pageContent
                    .id(page)
                    .transition(
                        reduceMotion
                            ? .opacity
                            : .asymmetric(
                                insertion: .move(edge: .trailing).combined(with: .opacity),
                                removal: .move(edge: .leading).combined(with: .opacity)
                            )
                    )
                    .frame(maxHeight: .infinity, alignment: .top)
                footer
            }
        }
        .preferredColorScheme(.dark)
        .animation(reduceMotion ? nil : .smooth(duration: 0.32), value: page)
        .onAppear {
            AnalyticsManager.logRaw("schedule_quiz_started", parameters: ["source_screen": "post_scan"])
        }
        .onDisappear { buildTask?.cancel() }
    }

    // MARK: - Chrome

    private var topBar: some View {
        HStack(spacing: 14) {
            Button(action: goBack) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Color.white.opacity(0.08)))
            }
            .buttonStyle(.plain)
            .opacity(page == .intro || page == .building ? 0 : 1)
            .disabled(page == .intro || page == .building)
            .accessibilityLabel("Back")

            SwiftUI.ProgressView(value: progress)
                .tint(EntryOnboardingStyle.purpleSoft)
                .animation(.smooth, value: progress)

            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Color.white.opacity(0.7))
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Color.white.opacity(0.08)))
            }
            .buttonStyle(.plain)
            .opacity(page == .building ? 0 : 1)
            .disabled(page == .building)
            .accessibilityLabel("Close")
        }
        .padding(.horizontal, 22)
        .padding(.top, 8)
        .padding(.bottom, 4)
    }

    private var progress: Double {
        Double(page.rawValue) / Double(Page.allCases.count - 1)
    }

    @ViewBuilder
    private var footer: some View {
        if page != .building {
            VStack(spacing: 10) {
                if page == .sleepVerdict, let accountability = draft.sleepAccountability, accountability.needsNudge {
                    Button {
                        EntryOnboardingHaptics.success()
                        AnalyticsManager.logRaw("sleep_fix_it_tapped", parameters: [
                            "source_screen": "schedule_quiz",
                            "planned_sleep_minutes": accountability.plannedMinutes
                        ])
                        withAnimation(.smooth) { draft.applySuggestedBedtime() }
                    } label: {
                        EntryOnboardingPrimaryButtonLabel(
                            title: "Fix it for me",
                            isActive: true,
                            progress: progress
                        )
                    }
                    .buttonStyle(EntryOnboardingTactileButtonStyle())

                    Button(action: advance) {
                        Text("Nah, I'll suffer")
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundStyle(Color.white.opacity(0.55))
                            .frame(maxWidth: .infinity)
                            .frame(height: 40)
                    }
                    .buttonStyle(.plain)
                } else {
                    Button(action: advance) {
                        EntryOnboardingPrimaryButtonLabel(
                            title: primaryTitle,
                            isActive: canAdvance,
                            progress: progress
                        )
                    }
                    .buttonStyle(EntryOnboardingTactileButtonStyle())
                    .disabled(!canAdvance)
                }
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 12)
        }
    }

    private var primaryTitle: String {
        switch page {
        case .intro: "Build my routine"
        case .sleepVerdict: "Continue"
        case .meals: "Build my routine"
        default: "Next"
        }
    }

    private var canAdvance: Bool {
        switch page {
        case .activeDays: !draft.activeDays.isEmpty
        default: true
        }
    }

    // MARK: - Pages

    @ViewBuilder
    private var pageContent: some View {
        switch page {
        case .intro:
            introPage
        case .wakeUp:
            EntryRoutineTimeOnboardingPage(lifestyle: $draft, question: .wakeUp)
        case .bedTime:
            VStack(spacing: 0) {
                if let accountability = draft.sleepAccountability {
                    SleepNudgeBanner(accountability: accountability)
                        .padding(.horizontal, 22)
                        .padding(.top, 8)
                }
                EntryRoutineTimeOnboardingPage(lifestyle: $draft, question: .bedTime)
            }
        case .sleepVerdict:
            sleepVerdictPage
        case .workStart:
            EntryRoutineTimeOnboardingPage(lifestyle: $draft, question: .workStart)
        case .workEnd:
            EntryRoutineTimeOnboardingPage(lifestyle: $draft, question: .workEnd)
        case .activeDays:
            EntryRoutineActiveDaysOnboardingPage(lifestyle: $draft)
        case .dayActivity:
            EntryRoutineDayActivityOnboardingPage(lifestyle: $draft)
        case .workout:
            EntryRoutineWorkoutOnboardingPage(lifestyle: $draft)
        case .meals:
            EntryRoutineMealsOnboardingPage(lifestyle: $draft)
        case .building:
            buildingPage
        }
    }

    private var introPage: some View {
        EntryOnboardingPageContainer(
            title: "Scan done. Now let's lock in your day.",
            subtitle: "Answer a few quick questions and your routine will be timed around when you actually wake up, work and sleep.",
            usesTypewriterSubtitle: false
        ) {
            VStack(spacing: 12) {
                introRow(symbol: "sunrise.fill", title: "Wake and bed time", detail: "Morning and night blocks, including skincare")
                introRow(symbol: "briefcase.fill", title: "Work or school hours", detail: "Nothing gets scheduled over your commitments")
                introRow(symbol: "moon.zzz.fill", title: "Sleep check", detail: "Under 8h 30m and you will hear about it")
            }
        }
    }

    private func introRow(symbol: String, title: String, detail: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(EntryOnboardingStyle.purpleSoft)
                .frame(width: 44, height: 44)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(EntryOnboardingStyle.purple.opacity(0.14)))

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Text(detail)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(EntryOnboardingStyle.mutedText)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(EntryOnboardingStyle.panel))
    }

    @ViewBuilder
    private var sleepVerdictPage: some View {
        if let accountability = draft.sleepAccountability {
            EntryOnboardingPageContainer(
                title: accountability.needsNudge ? "Let's talk about your sleep." : "Now that's a sleep schedule.",
                subtitle: "\(draft.bedLabel) to \(draft.wakeLabel)",
                usesTypewriterSubtitle: false
            ) {
                SleepVerdictCard(accountability: accountability)
            }
            .onAppear {
                if accountability.needsNudge { EntryOnboardingHaptics.warning() }
            }
        }
    }

    private var buildingPage: some View {
        let stages = [
            ("Reading your scan", "faceid"),
            ("Fitting your wake and bed times", "clock.fill"),
            ("Protecting your work block", "briefcase.fill"),
            ("Placing AM and PM skincare", "drop.fill")
        ]

        return EntryOnboardingPageContainer(
            title: "Building your routine",
            subtitle: "\(draft.wakeLabel) wake · \(draft.bedLabel) bed",
            usesTypewriterSubtitle: false
        ) {
            VStack(spacing: 12) {
                ForEach(Array(stages.enumerated()), id: \.offset) { index, stage in
                    let isDone = index < buildStageIndex
                    let isActive = index == buildStageIndex

                    HStack(spacing: 14) {
                        Image(systemName: isDone ? "checkmark.circle.fill" : stage.1)
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(isDone ? EntryOnboardingStyle.mint : (isActive ? EntryOnboardingStyle.purpleSoft : Color.white.opacity(0.3)))
                            .frame(width: 30)
                            .symbolEffect(.pulse, isActive: isActive && !reduceMotion)

                        Text(stage.0)
                            .font(.system(size: 17, weight: .bold, design: .rounded))
                            .foregroundStyle(isDone || isActive ? .white : Color.white.opacity(0.4))

                        Spacer(minLength: 0)
                    }
                    .padding(16)
                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(EntryOnboardingStyle.panel))
                    .animation(.smooth, value: buildStageIndex)
                }
            }
        }
        .onAppear(perform: runBuild)
    }

    // MARK: - Navigation

    private func advance() {
        guard canAdvance else {
            EntryOnboardingHaptics.warning()
            return
        }
        EntryOnboardingHaptics.advance()
        guard let next = Page(rawValue: page.rawValue + 1) else { return }
        page = next
    }

    private func goBack() {
        guard let previous = Page(rawValue: page.rawValue - 1) else { return }
        EntryOnboardingHaptics.tap()
        page = previous
    }

    private func runBuild() {
        buildTask?.cancel()
        buildStageIndex = 0
        let finalLifestyle = draft
        buildTask = Task { @MainActor in
            for index in 1...4 {
                try? await Task.sleep(for: .milliseconds(reduceMotion ? 200 : 650))
                guard !Task.isCancelled else { return }
                EntryOnboardingHaptics.stage()
                buildStageIndex = index
            }
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }

            let accountability = finalLifestyle.sleepAccountability
            AnalyticsManager.logRaw("schedule_quiz_completed", parameters: [
                "source_screen": "schedule_quiz",
                "planned_sleep_minutes": accountability?.plannedMinutes ?? -1,
                "sleep_severity": accountability?.severity.rawValue ?? "unknown"
            ])
            EntryOnboardingHaptics.success()
            onComplete(finalLifestyle)
        }
    }
}

#Preview {
    RoutineScheduleQuizView(
        initialLifestyle: RoutineLifestyleProfile(),
        onComplete: { _ in },
        onDismiss: {}
    )
}

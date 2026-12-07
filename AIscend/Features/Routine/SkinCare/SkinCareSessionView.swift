//
//  SkinCareSessionView.swift
//  AIscend
//
//  Guided, full-screen morning / evening skin care session, one step at a time in a
//  focus screen: Cendi big in the timer ring acting out the technique (or, opt-in, the
//  user's own face from the front camera with the zone to rub), a big timer, the
//  user's product for the step, and one line of direction. Reasons, sources, layer
//  order and the step list sit behind "Why · Guide" and the list button. Completion
//  state is owned by the caller so the Routine tab stays the single source of truth.
//

import AVFoundation
import SwiftUI

enum SkinCareSessionPeriod: String, Identifiable, CaseIterable {
    case morning
    case evening

    var id: String { rawValue }

    var title: String {
        switch self {
        case .morning: "Morning skin care"
        case .evening: "Evening skin care"
        }
    }

    var shortTitle: String {
        switch self {
        case .morning: "Morning"
        case .evening: "Evening"
        }
    }

    var symbol: String {
        switch self {
        case .morning: "sun.max.fill"
        case .evening: "moon.stars.fill"
        }
    }

    var tint: Color {
        switch self {
        case .morning: RoutineHomePalette.sunrise
        case .evening: RoutineHomePalette.moon
        }
    }
}

struct SkinCareSessionStep: Identifiable, Equatable {
    let id: String
    let title: String
    let detail: String
    let symbol: String
    let timeLabel: String?
    let isComplete: Bool
    var guide: SkinCareStepGuide? = nil
}

struct SkinCareSessionView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    let period: SkinCareSessionPeriod
    let steps: [SkinCareSessionStep]
    /// Nil when the steps come from a Skin Labs product routine (no planner guide).
    let brief: SkinCareRoutineBrief?
    let isPersonalised: Bool
    let onToggleStep: (SkinCareSessionStep) -> Void
    let onPersonalise: () -> Void
    var isPremium = false
    var onUnlockWidgets: () -> Void = {}
    /// The evening night plan, so reminders can say which nights are retinoid nights.
    var eveningNightPlan: SkinCareNightPlan? = nil
    /// Account for the saved resume point, product names and history.
    var userID: String? = nil
    var notificationManager: NotificationManager? = nil
    let onClose: () -> Void

    @State private var showingWidgetPicker = false
    @AppStorage("aiscend.skincare.autoAdvance") private var autoAdvance = true
    /// Opt-in: the front camera shows the user's face with the zone to rub.
    @AppStorage("aiscend.skincare.cameraCoach") private var cameraCoachOn = false
    @AppStorage("aiscend.skincare.cameraCoachIntroSeen") private var cameraIntroSeen = false
    @State private var startedAt = Date.now
    @State private var finishedAt: Date?
    @State private var showingGuide = false
    @State private var showingStepGuide = false
    @State private var showingSteps = false
    @State private var showingCameraIntro = false
    /// Set when a step finished on the timer, so the next one starts by itself.
    @State private var autoStartNextStep = false
    @StateObject private var timer = SkinCareSessionTimer()
    @StateObject private var coach = SkinCareCameraCoach()
    @State private var saved = SkinCareSessionSaved()
    @State private var hasLoadedSaved = false
    @State private var showingResumedNote = false
    @State private var editingProductStep: SkinCareSessionStep?
    @State private var editingProductFromList: SkinCareSessionStep?
    @State private var productImages: [String: UIImage] = [:]
    @State private var showingReminders = false

    private var namespace: String { HydrationDayKey.namespace(for: userID) }
    private var nightPlanForReminders: SkinCareNightPlan? {
        eveningNightPlan ?? (period == .evening ? brief?.nightPlan : nil)
    }

    private var completedCount: Int { steps.filter(\.isComplete).count }
    private var isAllComplete: Bool { !steps.isEmpty && completedCount == steps.count }
    private var currentStep: SkinCareSessionStep? { steps.first { !$0.isComplete } }
    private var currentIndex: Int { currentStep.flatMap { step in steps.firstIndex { $0.id == step.id } } ?? 0 }
    private var nextStep: SkinCareSessionStep? {
        steps.dropFirst(currentIndex + 1).first { !$0.isComplete }
    }

    /// The phase colour once the timer runs; the period colour before that.
    private var activeTint: Color {
        timer.hasStarted ? (timer.phase?.tint ?? period.tint) : period.tint
    }

    /// The technique on screen: the running phase's, or the first hands-on one before start.
    private var shownTechnique: SkinCareTechnique? {
        guard let plan = timer.plan else { return nil }
        if timer.hasStarted { return timer.phase?.technique }
        return plan.phases.first { !$0.technique.coachZones.isEmpty }?.technique ?? plan.phases.first?.technique
    }

    private var currentZones: [SkinCareFaceZone] { shownTechnique?.coachZones ?? [] }
    /// The step has a part where the camera can help.
    private var stepHasZones: Bool { timer.plan?.phases.contains { !$0.technique.coachZones.isEmpty } == true }
    /// The camera runs only while it's on and the shown part has zones.
    private var cameraWanted: Bool { cameraCoachOn && !currentZones.isEmpty && currentStep != nil && finishedAt == nil && !showingGuide }
    private var showsCamera: Bool { cameraWanted && coach.isActive }
    private var coachKey: String { "\(timer.stepID ?? "")-\(timer.phaseIndex)-\(timer.hasStarted)" }
    /// Camera mode: a timed hands-on phase only counts while fingertips are on a zone.
    private var holdsTimer: Bool {
        showsCamera && coach.hasZones && timer.phase?.isTimed == true && !coach.isCounting
    }

    private var guideSeenKey: String { "aiscend.skincare.guideSeen.\(period.rawValue)" }

    var body: some View {
        ZStack {
            SkinCareSessionBackdrop(tint: timer.isFinishedStep ? AIscendTheme.Colors.success : activeTint, isRunning: timer.isRunning)

            if showingWidgetPicker {
                RoutineWidgetPickerView(
                    isPremium: isPremium,
                    tint: period.tint,
                    onUnlock: onUnlockWidgets,
                    onDone: onClose
                )
                .transition(.move(edge: .trailing).combined(with: .opacity))
            } else if let finishedAt {
                SkinCareSessionCompleteView(
                    period: period,
                    stepCount: steps.count,
                    duration: finishedAt.timeIntervalSince(startedAt),
                    focuses: brief?.focuses ?? [],
                    weekCount: SkinCareSessionStore.countThisWeek(period, in: saved),
                    doneTitle: RoutineWidgetPickerView.hasPicked ? "Back to routine" : "Continue",
                    onDone: {
                        // First finished routine: pick a Home Screen widget before leaving.
                        if RoutineWidgetPickerView.hasPicked {
                            onClose()
                        } else {
                            showingWidgetPicker = true
                        }
                    }
                )
                .transition(.opacity.combined(with: .scale(scale: 0.97)))
            } else if showingGuide, let brief {
                SkinCareRoutineGuideView(
                    period: period,
                    brief: brief,
                    steps: steps,
                    onUnlock: onPersonalise,
                    onStart: closeGuide
                )
                .transition(.move(edge: .bottom).combined(with: .opacity))
            } else {
                sessionContent
                    .transition(.opacity)
            }
        }
        .preferredColorScheme(.dark)
        .animation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.86), value: finishedAt)
        .animation(reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.86), value: completedCount)
        .animation(reduceMotion ? nil : .spring(response: 0.48, dampingFraction: 0.88), value: showingGuide)
        .animation(reduceMotion ? nil : .spring(response: 0.48, dampingFraction: 0.88), value: showingWidgetPicker)
        .animation(reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.86), value: showsCamera)
        .onAppear {
            // The phone usually sits on the counter during a routine; keep it awake.
            UIApplication.shared.isIdleTimerDisabled = true
            timer.load(step: currentStep)
            loadSavedAndResume()
            prepareCoach()
            // First time this routine is seen (or it changed): walk through it before step one.
            if let brief, completedCount == 0,
               UserDefaults.standard.string(forKey: guideSeenKey) != brief.signature {
                showingGuide = true
            }
        }
        .onDisappear {
            saveProgress()
            UIApplication.shared.isIdleTimerDisabled = false
            timer.stop()
            coach.stop()
        }
        .onChange(of: timer.phaseIndex) { _, _ in saveProgress() }
        .onChange(of: timer.isRunning) { _, _ in saveProgress() }
        .onChange(of: timer.hasStarted) { _, _ in saveProgress() }
        .onChange(of: coachKey) { _, _ in prepareCoach() }
        .onChange(of: holdsTimer) { _, hold in timer.setHeld(hold) }
        .task(id: cameraWanted && scenePhase == .active) {
            if cameraWanted, scenePhase == .active {
                await coach.start()
            } else {
                coach.stop()
            }
        }
        .task {
            guard let notificationManager else { return }
            await SkinCareReminderScheduler.refreshIfEnabled(nightPlan: nightPlanForReminders, notificationManager: notificationManager)
        }
        .sheet(isPresented: $showingReminders) {
            if let notificationManager {
                SkinCareRemindersSheet(nightPlan: nightPlanForReminders, notificationManager: notificationManager) {
                    showingReminders = false
                }
            }
        }
        .sheet(item: $editingProductStep) { step in
            productEditor(step) { editingProductStep = nil }
        }
        .sheet(isPresented: $showingSteps) {
            SkinCareStepsSheet(
                period: period,
                steps: steps,
                currentID: currentStep?.id,
                productNames: saved.productNames,
                productImages: productImages,
                onToggle: { toggle($0) },
                onEditProduct: { step in
                    AIscendHaptics.lightTap()
                    editingProductFromList = step
                },
                onClose: { showingSteps = false }
            )
            .sheet(item: $editingProductFromList) { step in
                productEditor(step) { editingProductFromList = nil }
            }
        }
        .sheet(isPresented: $showingStepGuide) {
            SkinCareStepGuideSheet(
                period: period,
                step: currentStep,
                steps: steps,
                technique: shownTechnique,
                focus: currentStep?.guide?.focusID.flatMap { id in brief?.focuses.first { $0.id == id } },
                isPersonalised: isPersonalised,
                hasRoutineGuide: brief != nil,
                onOpenRoutineGuide: {
                    showingStepGuide = false
                    openGuide()
                },
                onPersonalise: {
                    showingStepGuide = false
                    onPersonalise()
                },
                onClose: { showingStepGuide = false }
            )
        }
        .sheet(isPresented: $showingCameraIntro) {
            SkinCareCameraIntroSheet(
                tint: period.tint,
                onTurnOn: {
                    cameraIntroSeen = true
                    cameraCoachOn = true
                    showingCameraIntro = false
                    AIscendHaptics.mediumImpact()
                },
                onNotNow: {
                    cameraIntroSeen = true
                    showingCameraIntro = false
                }
            )
        }
        .onChange(of: currentStep?.id) { _, _ in
            withAnimation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.85)) {
                timer.load(step: currentStep)
            }
            saveProgress()
            guard autoStartNextStep else { return }
            autoStartNextStep = false
            guard autoAdvance, let step = currentStep else { return }
            Task { @MainActor in
                // A beat to read the new step before its timer runs.
                try? await Task.sleep(for: .milliseconds(1_400))
                guard timer.stepID == step.id, !timer.hasStarted, finishedAt == nil, !showingGuide else { return }
                timer.start()
                AIscendHaptics.mediumImpact()
            }
        }
        .onChange(of: timer.isFinishedStep) { _, finished in
            if finished { completeCurrentStepFromTimer() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { timer.syncWithClock() } else { saveProgress() }
        }
    }

    // MARK: Focus screen

    private var sessionContent: some View {
        GeometryReader { proxy in
            // The stage takes what's left after the header, timer and controls, so it fills big phones and still fits an SE.
            let stage = max(min(proxy.size.width - AIscendTheme.Spacing.screenInset * 2, proxy.size.height * 0.44), 200)
            ScrollView(showsIndicators: false) {
                VStack(spacing: AIscendTheme.Spacing.medium) {
                    topBar
                    SkinCareSegmentedProgress(total: steps.count, completed: completedCount, tint: period.tint)

                    if showingResumedNote {
                        Label("Picked up where you left off", systemImage: "arrow.uturn.forward.circle.fill")
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundStyle(period.tint)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(Capsule().fill(period.tint.opacity(0.14)))
                            .transition(.opacity)
                            .accessibilityIdentifier("skin-session-resumed")
                    }

                    if let currentStep {
                        focus(currentStep, stage: stage)
                            .id(currentStep.id)
                            // Rises in place instead of sliding sideways, so the page never shifts horizontally.
                            .transition(
                                reduceMotion
                                    ? .opacity
                                    : .asymmetric(insertion: .offset(y: 24).combined(with: .opacity), removal: .opacity)
                            )
                    } else {
                        allDoneCard
                            .transition(.scale(scale: 0.92).combined(with: .opacity))
                    }
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, AIscendTheme.Spacing.small)
                .padding(.bottom, AIscendTheme.Spacing.medium)
                .frame(minHeight: proxy.size.height, alignment: .top)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            bottomBar
        }
    }

    private var topBar: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            Button(action: onClose) {
                Image(systemName: "chevron.down")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Color.white.opacity(0.08)))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close session")

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Image(systemName: period.symbol)
                        .foregroundStyle(period.tint)
                    Text(period.title)
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .lineLimit(1)
                }
                .font(.system(size: 15, weight: .bold, design: .rounded))

                TimelineView(.periodic(from: startedAt, by: 1)) { context in
                    Text("\(Self.clock(context.date.timeIntervalSince(startedAt))) · \(completedCount) of \(steps.count) done")
                        .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                }
            }
            .accessibilityElement(children: .combine)

            Spacer(minLength: 0)

            Button {
                AIscendHaptics.lightTap()
                showingSteps = true
            } label: {
                Image(systemName: "list.bullet")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Color.white.opacity(0.08)))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("All steps")
            .accessibilityIdentifier("skin-session-steps")

            Menu {
                if brief != nil {
                    Button {
                        openGuide()
                    } label: {
                        Label("Routine guide", systemImage: "book.pages")
                    }
                }
                if stepHasZones || cameraCoachOn {
                    Toggle(isOn: Binding(get: { cameraCoachOn }, set: { setCamera($0) })) {
                        Label("Camera coach", systemImage: "camera.viewfinder")
                    }
                }
                Toggle(isOn: $timer.voiceCoach) {
                    Label("Voice coach", systemImage: "waveform")
                }
                Toggle(isOn: $autoAdvance) {
                    Label("Auto-start next step", systemImage: "forward.end")
                }
                if notificationManager != nil {
                    Button {
                        if timer.isRunning { timer.pause() }
                        showingReminders = true
                    } label: {
                        Label("Reminders", systemImage: "bell")
                    }
                }
            } label: {
                Image(systemName: timer.voiceCoach ? "waveform.circle.fill" : "slider.horizontal.3")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Color.white.opacity(0.08)))
                    .contentTransition(.symbolEffect(.replace))
            }
            .accessibilityLabel("Session settings")
            .accessibilityIdentifier("skin-session-settings")
        }
    }

    private func focus(_ step: SkinCareSessionStep, stage: CGFloat) -> some View {
        let focusItem = step.guide?.focusID.flatMap { id in brief?.focuses.first { $0.id == id } }
        return VStack(spacing: AIscendTheme.Spacing.medium) {
            VStack(spacing: 6) {
                Text("STEP \(currentIndex + 1) OF \(steps.count)")
                    .font(.system(size: 12, weight: .black, design: .rounded))
                    .tracking(1.6)
                    .foregroundStyle(period.tint)
                Text(step.title)
                    .font(.system(size: 28, weight: .black, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                metaRow(step, focus: focusItem)
            }

            stageView(stage: stage)

            timerReadout

            if let plan = timer.plan, plan.phases.count > 1 {
                phaseChips(plan)
            }

            Text(instructionText(step))
                .font(.system(size: 17, weight: .semibold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary.opacity(0.92))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: 44)
                .id(instructionText(step))
                .transition(.opacity)

            if stepHasZones {
                cameraControl
            }

            SkinCareProductChip(
                name: saved.productNames[step.id],
                image: productImages[step.id],
                tint: period.tint,
                action: { editProduct(for: step) }
            )

            HStack(spacing: AIscendTheme.Spacing.small) {
                Button {
                    AIscendHaptics.lightTap()
                    if timer.isRunning { timer.pause() }
                    showingStepGuide = true
                } label: {
                    Label("Why · Guide", systemImage: "book.pages")
                        .font(.system(size: 14.5, weight: .bold, design: .rounded))
                        .foregroundStyle(period.tint)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(Capsule().fill(period.tint.opacity(0.12)))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("skin-session-why-guide")

                if timer.hasStarted, !timer.isFinishedStep, let plan = timer.plan {
                    Button(action: timer.skipPhase) {
                        Text(timer.phaseIndex >= plan.phases.count - 1
                            ? "Finish step"
                            : "Skip to \(plan.phases[timer.phaseIndex + 1].title.lowercased())")
                            .font(.system(size: 14.5, weight: .bold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textSecondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(Capsule().stroke(Color.white.opacity(0.16), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .transition(.opacity)
                }
            }

            if let nextStep {
                upNext(nextStep)
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: timer.phaseIndex)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: timer.hasStarted)
        .animation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.75), value: timer.isFinishedStep)
    }

    @ViewBuilder
    private func metaRow(_ step: SkinCareSessionStep, focus: SkinCareFocus?) -> some View {
        let amount = step.guide?.amount
        if amount != nil || focus != nil || step.guide?.isOptional == true {
            HStack(spacing: 6) {
                if let amount {
                    metaPill(amount, symbol: "drop.halffull", color: period.tint)
                }
                if let focus {
                    metaPill(focus.title, symbol: focus.symbol, color: AIscendTheme.Colors.success)
                } else if step.guide?.isOptional == true {
                    metaPill("Optional", symbol: "circle.dashed", color: AIscendTheme.Colors.textMuted)
                }
            }
        }
    }

    private func metaPill(_ text: String, symbol: String, color: Color) -> some View {
        Label(text, systemImage: symbol)
            .font(.system(size: 13, weight: .bold, design: .rounded))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .foregroundStyle(color)
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(Capsule().fill(color.opacity(0.13)))
    }

    /// Cendi big in the timer ring, or the user's own face with the zones when the camera is on.
    @ViewBuilder
    private func stageView(stage: CGFloat) -> some View {
        let tint = timer.isFinishedStep ? AIscendTheme.Colors.success : activeTint
        if showsCamera {
            SkinCareCameraStage(coach: coach, tint: tint, timerRunning: timer.isRunning, bottomTrailingInset: 56)
                .frame(width: stage * 0.86, height: stage * 1.1)
                .overlay(alignment: .bottomTrailing) {
                    // Cendi keeps showing the movement in the corner.
                    SkinCareCendiDemo(technique: shownTechnique, isActive: timer.isRunning, isFinished: false, size: 76)
                        .padding(.trailing, -10)
                        .padding(.bottom, -14)
                }
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
        } else {
            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [tint.opacity(0.32), .clear], center: .center, startRadius: 10, endRadius: stage * 0.55))
                    .scaleEffect(timer.isRunning && !reduceMotion ? 1.05 : 0.95)
                    .animation(
                        timer.isRunning && !reduceMotion
                            ? .easeInOut(duration: 1.6).repeatForever(autoreverses: true)
                            : .easeOut(duration: 0.3),
                        value: timer.isRunning
                    )
                SkinCarePlanRing(
                    plan: timer.plan,
                    phaseIndex: timer.phaseIndex,
                    phaseProgress: timer.phaseProgress,
                    hasStarted: timer.hasStarted,
                    isFinished: timer.isFinishedStep,
                    isRunning: timer.isRunning && !timer.isHeld,
                    lineWidth: 12
                )
                .frame(width: stage * 0.94, height: stage * 0.94)
                SkinCareCendiDemo(
                    technique: timer.hasStarted ? shownTechnique : nil,
                    isActive: timer.isRunning || (timer.hasStarted && timer.phase?.isTimed == false),
                    isFinished: timer.isFinishedStep,
                    size: stage * 0.62
                )
                .offset(y: stage * 0.02)
            }
            .frame(width: stage, height: stage)
            .overlay(alignment: .bottomTrailing) {
                // Amounts and label steps still need the diagram: mittens can't show a pea or two fingers.
                if timer.hasStarted, !timer.isFinishedStep, let technique = shownTechnique, technique.needsDiagram {
                    SkinCareTechniqueAnimation(technique: technique, tint: tint, size: 64)
                        .padding(6)
                        .background(Circle().fill(Color(hex: "1A0F2E").opacity(0.92)))
                        .overlay(Circle().stroke(tint.opacity(0.5), lineWidth: 1))
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .transition(.opacity)
        }
    }

    private var timerReadout: some View {
        VStack(spacing: 2) {
            if timer.isFinishedStep {
                Text("Step done")
                    .font(.system(size: 34, weight: .black, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.success)
            } else if !timer.hasStarted {
                let total = timer.plan?.totalSeconds ?? 0
                Text(total > 0 ? Self.clockShort(total) : "Your pace")
                    .font(.system(size: total > 0 ? 58 : 38, weight: .black, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                Text(total > 0 ? "TAP PLAY TO START" : "TAP PLAY, THEN ✓ WHEN DONE")
                    .font(.system(size: 12, weight: .black, design: .rounded))
                    .tracking(1.4)
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
            } else if let phase = timer.phase {
                if phase.isTimed {
                    Text(Self.clockShort(timer.remaining))
                        .font(.system(size: 66, weight: .black, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(timer.isHeld ? AIscendTheme.Colors.textMuted : AIscendTheme.Colors.textPrimary)
                        .contentTransition(.numericText(countsDown: true))
                        .animation(reduceMotion ? nil : .snappy, value: timer.remaining)
                } else {
                    Text(phase.title)
                        .font(.system(size: 34, weight: .black, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .multilineTextAlignment(.center)
                }
                Text(phaseStatus(phase))
                    .font(.system(size: 12.5, weight: .black, design: .rounded))
                    .tracking(1.4)
                    .foregroundStyle(timer.isHeld ? AIscendTheme.Colors.accentAmber : phase.tint)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func phaseStatus(_ phase: SkinCareStepTimerPlan.Phase) -> String {
        guard phase.isTimed else { return "YOUR PACE · TAP ✓ WHEN DONE" }
        if timer.isHeld { return "PAUSED · FINGERTIPS ON THE ZONE" }
        if !timer.isRunning { return "\(phase.title.uppercased()) · PAUSED" }
        return phase.title.uppercased()
    }

    private func phaseChips(_ plan: SkinCareStepTimerPlan) -> some View {
        HStack(spacing: 8) {
            ForEach(Array(plan.phases.enumerated()), id: \.element.id) { index, item in
                let isCurrent = timer.hasStarted && index == timer.phaseIndex && !timer.isFinishedStep
                let isDone = index < timer.phaseIndex || timer.isFinishedStep
                HStack(spacing: 6) {
                    Image(systemName: isDone ? "checkmark.circle.fill" : item.symbol)
                        .font(.system(size: 12, weight: .bold))
                    Text(item.title)
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    Text(item.isTimed ? Self.clockShort(item.seconds) : "your pace")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .opacity(0.75)
                }
                .foregroundStyle(isCurrent || isDone ? .white : AIscendTheme.Colors.textMuted)
                .padding(.horizontal, 10)
                .frame(maxWidth: .infinity, minHeight: 36)
                .background(Capsule().fill(isCurrent ? item.tint.opacity(0.35) : Color.white.opacity(isDone ? 0.1 : 0.05)))
                .overlay(Capsule().stroke(isCurrent ? item.tint : Color.clear, lineWidth: 1))
            }
        }
    }

    private var cameraControl: some View {
        VStack(spacing: 6) {
            Button {
                setCamera(!cameraCoachOn)
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: cameraCoachOn ? "camera.fill" : "camera.viewfinder")
                    Text(cameraCoachOn ? "Camera coach on" : "Rub along with your camera")
                    if cameraCoachOn {
                        Text("Turn off")
                            .foregroundStyle(AIscendTheme.Colors.textMuted)
                    }
                }
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .foregroundStyle(cameraCoachOn ? AIscendTheme.Colors.accentMint : AIscendTheme.Colors.textPrimary)
                .padding(.horizontal, 16)
                .frame(minHeight: 40)
                .background(Capsule().fill(Color.white.opacity(0.07)))
                .overlay(Capsule().stroke((cameraCoachOn ? AIscendTheme.Colors.accentMint : Color.white).opacity(0.25), lineWidth: 1))
            }
            .buttonStyle(PressableScaleButtonStyle(pressedScale: 0.97, pressedOpacity: 0.9))
            .accessibilityIdentifier("skin-session-camera")

            if cameraCoachOn {
                switch coach.status {
                case .denied:
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    } label: {
                        Text("Camera access is off for AIscend. Turn it on in Settings, or follow Cendi.")
                            .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.accentAmber)
                            .multilineTextAlignment(.center)
                    }
                    .buttonStyle(.plain)
                case .unavailable:
                    Text("The camera isn't available right now. Follow Cendi instead.")
                        .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.accentAmber)
                        .multilineTextAlignment(.center)
                default:
                    Label("On this iPhone only. Nothing is recorded, saved or uploaded.", systemImage: "lock.fill")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                        .multilineTextAlignment(.center)
                }
            }
        }
    }

    private func upNext(_ next: SkinCareSessionStep) -> some View {
        HStack(spacing: 10) {
            Text("UP NEXT")
                .font(.system(size: 10.5, weight: .black, design: .rounded))
                .tracking(1.2)
                .foregroundStyle(AIscendTheme.Colors.textMuted)
            Text(next.title)
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                .lineLimit(1)
            if let name = saved.productNames[next.id] {
                Text("· \(name)")
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            Text(SkinCareStepDuration.label(for: next))
                .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(AIscendTheme.Colors.textMuted)
                .fixedSize()
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 44)
        .background(Capsule().fill(Color.white.opacity(0.04)))
        .accessibilityElement(children: .combine)
    }

    /// Before start: what the step is. Running: the how-to beat for this moment, or the phase's direction.
    private func instructionText(_ step: SkinCareSessionStep) -> String {
        if timer.isFinishedStep { return nextStep == nil ? "Last step done. Finish your routine." : "Nice. Moving to your next step…" }
        if !timer.hasStarted { return step.detail }
        if timer.isHeld, let zone = coach.tracker.targetZone {
            return "Fingertips on your \(zone.title.lowercased()) to keep the timer going."
        }
        if let beats = step.guide?.howTo, !beats.isEmpty {
            let index = min(Int(timer.stepProgress * Double(beats.count)), beats.count - 1)
            return beats[index]
        }
        return timer.phase?.instruction ?? step.detail
    }

    private func setCamera(_ on: Bool) {
        AIscendHaptics.lightTap()
        if on, !cameraIntroSeen {
            if timer.isRunning { timer.pause() }
            showingCameraIntro = true
            return
        }
        cameraCoachOn = on
    }

    private func prepareCoach() {
        let phase = timer.hasStarted ? timer.phase : timer.plan?.phases.first { !$0.technique.coachZones.isEmpty }
        coach.prepare(key: coachKey, zones: phase?.technique.coachZones ?? [], totalSeconds: phase?.seconds ?? 0)
    }

    private func openGuide() {
        AIscendHaptics.lightTap()
        if timer.isRunning { timer.pause() }
        showingGuide = true
    }

    private func closeGuide() {
        if let brief {
            UserDefaults.standard.set(brief.signature, forKey: guideSeenKey)
        }
        AIscendHaptics.mediumImpact()
        AIscendSound.advance.play()
        showingGuide = false
    }

    private var allDoneCard: some View {
        VStack(spacing: AIscendTheme.Spacing.small) {
            CendiView(mood: .celebrating, size: 160, outfit: .skincare)
            Text("Every step done")
                .font(.system(size: 26, weight: .black, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
            Text("Tap Finish routine to lock it in.")
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, AIscendTheme.Spacing.large)
        .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Color.white.opacity(0.05)))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).stroke(AIscendTheme.Colors.success.opacity(0.35), lineWidth: 1))
    }

    private var bottomBar: some View {
        HStack(spacing: AIscendTheme.Spacing.medium) {
            if let currentStep {
                let atOwnPace = timer.hasStarted && timer.phase?.isTimed == false && !timer.isFinishedStep
                Button(action: toggleTimer) {
                    Image(systemName: atOwnPace ? "checkmark" : (timer.isRunning ? "pause.fill" : "play.fill"))
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(.white)
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 60, height: 60)
                        .background(Circle().fill(activeTint.opacity(0.85)))
                        .overlay(Circle().stroke(Color.white.opacity(0.25), lineWidth: 1))
                        .shadow(color: activeTint.opacity(0.5), radius: timer.isRunning ? 14 : 6)
                }
                .buttonStyle(PressableScaleButtonStyle(pressedScale: 0.92, pressedOpacity: 0.9))
                .accessibilityLabel(atOwnPace ? "Done with this part" : (timer.isRunning ? "Pause timer" : (timer.hasStarted ? "Resume timer" : "Start timer")))
                .accessibilityIdentifier("skin-session-timer-toggle")

                VStack(alignment: .leading, spacing: 2) {
                    Text(bottomStatus(atOwnPace: atOwnPace))
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(timer.isHeld ? AIscendTheme.Colors.accentAmber : AIscendTheme.Colors.textSecondary)
                        .lineLimit(1)
                    Text(currentStep.title)
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }

                Spacer(minLength: 0)

                Button { toggle(currentStep) } label: {
                    Label("Done", systemImage: "checkmark")
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(Color.black)
                        .padding(.horizontal, 22)
                        .frame(height: 52)
                        .background(Capsule().fill(Color.white))
                }
                .buttonStyle(PressableScaleButtonStyle(pressedScale: 0.96, pressedOpacity: 0.9))
                .accessibilityLabel("Mark \(currentStep.title) done")
            } else {
                Button(action: finish) {
                    Text("Finish routine")
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .foregroundStyle(Color.black)
                        .frame(maxWidth: .infinity)
                        .frame(height: 56)
                        .background(Capsule().fill(Color.white))
                }
                .buttonStyle(PressableScaleButtonStyle(pressedScale: 0.97, pressedOpacity: 0.9))
                .accessibilityIdentifier("skin-session-finish")
            }
        }
        .padding(.horizontal, AIscendTheme.Spacing.large)
        .padding(.vertical, AIscendTheme.Spacing.medium)
        .background(
            Rectangle()
                .fill(.ultraThinMaterial)
                .overlay(Rectangle().fill(Color(hex: "0B0618").opacity(0.55)))
                .overlay(alignment: .top) { Rectangle().fill(Color.white.opacity(0.06)).frame(height: 1) }
                .ignoresSafeArea(edges: .bottom)
        )
    }

    private func bottomStatus(atOwnPace: Bool) -> String {
        if atOwnPace { return "Your pace, tap ✓ when done" }
        if timer.isHeld { return "Waiting for your fingertips" }
        if timer.isRunning { return "Timer running" }
        return timer.hasStarted ? "Paused" : "Start the timer"
    }

    private func toggleTimer() {
        if timer.isRunning {
            timer.pause()
            AIscendHaptics.lightTap()
        } else {
            timer.start()
            AIscendHaptics.mediumImpact()
        }
    }

    private func toggle(_ step: SkinCareSessionStep) {
        if step.isComplete {
            AIscendHaptics.selection()
        } else {
            AIscendHaptics.success()
        }
        onToggleStep(step)
    }

    /// The timer ran out on the last phase: tick the step off and move on.
    private func completeCurrentStepFromTimer() {
        guard let step = currentStep, timer.stepID == step.id else { return }
        Task { @MainActor in
            // Let the "step done" state read for a beat before sliding to the next step.
            try? await Task.sleep(for: .milliseconds(900))
            // The user may have tapped Done (or reopened) in the meantime.
            guard timer.isFinishedStep, timer.stepID == step.id else { return }
            autoStartNextStep = nextStep != nil
            onToggleStep(step)
        }
    }

    private func finish() {
        timer.stop()
        coach.stop()
        AIscendSound.unlock.play()
        AIscendHaptics.success()
        let now = Date.now
        SkinCareSessionStore.recordFinish(period, stepsDone: completedCount, stepCount: steps.count, startedAt: startedAt, in: &saved, now: now)
        SkinCareSessionStore.save(saved, namespace: namespace)
        finishedAt = now
    }

    // MARK: Saving

    /// Today's resume point: the session's start time, and the timer if it's still on that step.
    private func loadSavedAndResume() {
        saved = SkinCareSessionStore.load(namespace: namespace)
        productImages = SkinCareProductPhotoStore.loadAll(stepIDs: steps.map(\.id), namespace: namespace)
        hasLoadedSaved = true
        guard let progress = SkinCareSessionStore.resumable(period, in: saved) else { return }
        startedAt = progress.startedAt
        guard progress.stepID == currentStep?.id, progress.hasStarted else { return }
        timer.restore(progress)
        showingResumedNote = true
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(4))
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.3)) { showingResumedNote = false }
        }
    }

    /// Keeps the resume point current. Nothing is saved until the user starts or ticks something.
    private func saveProgress() {
        guard hasLoadedSaved, finishedAt == nil, let step = currentStep,
              timer.hasStarted || completedCount > 0 || saved.progress[period.rawValue] != nil else { return }
        saved.progress[period.rawValue] = timer.progress(stepID: step.id, startedAt: startedAt)
        SkinCareSessionStore.save(saved, namespace: namespace)
    }

    private func editProduct(for step: SkinCareSessionStep) {
        AIscendHaptics.lightTap()
        editingProductStep = step
    }

    private func productEditor(_ step: SkinCareSessionStep, close: @escaping () -> Void) -> some View {
        SkinCareProductEditorSheet(
            stepTitle: step.title,
            initialName: saved.productNames[step.id] ?? "",
            initialImage: productImages[step.id],
            tint: period.tint,
            onSave: { name, image in
                saved.productNames[step.id] = name
                SkinCareSessionStore.save(saved, namespace: namespace)
                if let image {
                    if image !== productImages[step.id] {
                        productImages[step.id] = SkinCareProductPhotoStore.save(image, stepID: step.id, namespace: namespace) ?? image
                    }
                } else {
                    productImages[step.id] = nil
                    SkinCareProductPhotoStore.remove(stepID: step.id, namespace: namespace)
                }
                AIscendHaptics.success()
                close()
            },
            onCancel: close
        )
    }

    static func clock(_ interval: TimeInterval) -> String {
        let seconds = max(Int(interval), 0)
        return String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }

    static func clockShort(_ seconds: Int) -> String {
        String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}

extension SkinCareTechnique {
    /// Amount and label techniques keep the small diagram beside Cendi.
    var needsDiagram: Bool {
        switch self {
        case .sunscreen, .peaSize, .dotSpread, .label: true
        default: false
        }
    }
}

// MARK: - Timer

/// Runs the apply → wait → wash-off countdown for the current step. Uses a wall-clock
/// end date so time keeps counting if the app is backgrounded.
@MainActor
final class SkinCareSessionTimer: ObservableObject {
    @Published private(set) var plan: SkinCareStepTimerPlan?
    @Published private(set) var phaseIndex = 0
    @Published private(set) var remaining = 0
    @Published private(set) var isRunning = false
    @Published private(set) var hasStarted = false
    @Published private(set) var isFinishedStep = false
    /// Camera coach: the countdown holds while fingertips are off the zone. The timer
    /// stays "running" (play/pause unchanged); only the clock stops.
    @Published private(set) var isHeld = false
    /// Reads each phase aloud so the phone can sit on the counter.
    @Published var voiceCoach = UserDefaults.standard.bool(forKey: SkinCareSessionTimer.voiceCoachKey) {
        didSet {
            UserDefaults.standard.set(voiceCoach, forKey: Self.voiceCoachKey)
            if voiceCoach {
                announce("Voice coach on.")
            } else {
                speech.stopSpeaking(at: .immediate)
            }
        }
    }

    private(set) var stepID: String?
    private var phaseEndDate: Date?
    /// The first tap on a leave-on phase starts the step; the next one says it's done.
    private var isFirstUntimedTap = true
    private var tickTask: Task<Void, Never>?
    private let speech: AVSpeechSynthesizer = {
        let synthesizer = AVSpeechSynthesizer()
        // Its own session: the app's ambient session would leave the coach silent on mute.
        synthesizer.usesApplicationAudioSession = false
        return synthesizer
    }()
    private static let voiceCoachKey = "aiscend.skincare.voiceCoach"

    var phase: SkinCareStepTimerPlan.Phase? {
        guard let plan, !plan.phases.isEmpty else { return nil }
        return plan.phases[min(phaseIndex, plan.phases.count - 1)]
    }

    var phaseProgress: Double {
        guard let phase, phase.seconds > 0 else { return isFinishedStep ? 1 : 0 }
        if isFinishedStep { return 1 }
        return 1 - Double(remaining) / Double(phase.seconds)
    }

    /// 0...1 across every phase of the step; drives the technique beats.
    var stepProgress: Double {
        guard let plan, plan.totalSeconds > 0 else { return 0 }
        if isFinishedStep { return 1 }
        let before = plan.phases.prefix(phaseIndex).reduce(0) { $0 + $1.seconds }
        let inPhase = (phase?.seconds ?? 0) - remaining
        return min(max(Double(before + inPhase) / Double(plan.totalSeconds), 0), 1)
    }

    var isLastPhase: Bool {
        guard let plan else { return true }
        return phaseIndex >= plan.phases.count - 1
    }

    func load(step: SkinCareSessionStep?) {
        guard step?.id != stepID else { return }
        stop()
        stepID = step?.id
        // Planner steps carry their own phases. Otherwise classify from the title only:
        // details often mention other products ("after cleansing") and pick the wrong timings.
        plan = step.map { $0.guide?.timer ?? SkinCareStepTimerPlan.plan(for: $0.title) }
        phaseIndex = 0
        remaining = plan?.phases.first?.seconds ?? 0
        hasStarted = false
        isFinishedStep = false
        isHeld = false
        isFirstUntimedTap = true
    }

    func start() {
        guard plan != nil, !isFinishedStep else { return }
        if !hasStarted { announcePhase() }
        hasStarted = true
        // A leave-on phase has no countdown: the play button confirms it instead.
        guard phase?.isTimed == true else {
            if !isFirstUntimedTap { advancePhase() }
            isFirstUntimedTap = false
            return
        }
        run(until: Date.now.addingTimeInterval(TimeInterval(remaining)))
    }

    private func run(until end: Date) {
        isRunning = true
        phaseEndDate = end
        tickTask?.cancel()
        tickTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(250))
                guard !Task.isCancelled else { return }
                self?.syncWithClock()
            }
        }
    }

    /// Where this step's timer is, for the saved resume point.
    func progress(stepID: String, startedAt: Date, now: Date = .now) -> SkinCareSessionProgress {
        SkinCareSessionProgress(
            dayKey: HydrationDayKey.value(for: now),
            startedAt: startedAt,
            stepID: stepID,
            phaseIndex: phaseIndex,
            remaining: remaining,
            phaseEndDate: isRunning ? phaseEndDate : nil,
            hasStarted: hasStarted
        )
    }

    /// Puts the timer back where a saved session left it. A countdown that was running
    /// keeps its wall-clock end, so time spent away counts (and an elapsed phase moves on).
    func restore(_ progress: SkinCareSessionProgress, now: Date = .now) {
        guard progress.stepID == stepID, let plan, plan.phases.indices.contains(progress.phaseIndex) else { return }
        phaseIndex = progress.phaseIndex
        hasStarted = progress.hasStarted
        isFirstUntimedTap = !progress.hasStarted
        let seconds = plan.phases[progress.phaseIndex].seconds
        if let end = progress.phaseEndDate, seconds > 0 {
            remaining = min(max(Int(ceil(end.timeIntervalSince(now))), 0), seconds)
            run(until: end)
        } else {
            remaining = min(max(progress.remaining, 0), seconds)
        }
    }

    /// Holds or releases the countdown without pausing the step.
    func setHeld(_ held: Bool, now: Date = .now) {
        guard held != isHeld else { return }
        isHeld = held
        if !held, isRunning {
            phaseEndDate = now.addingTimeInterval(TimeInterval(remaining))
        }
    }

    func pause() {
        isRunning = false
        tickTask?.cancel()
        phaseEndDate = nil
    }

    func stop() {
        pause()
        speech.stopSpeaking(at: .word)
    }

    func skipPhase() {
        AIscendHaptics.selection()
        advancePhase()
    }

    func syncWithClock() {
        guard isRunning, let phaseEndDate else { return }
        if isHeld {
            // Time off the zone doesn't count: the end date moves with the clock.
            self.phaseEndDate = Date.now.addingTimeInterval(TimeInterval(remaining))
            return
        }
        let left = max(Int(ceil(phaseEndDate.timeIntervalSinceNow)), 0)
        if left != remaining {
            withAnimation(.snappy) { remaining = left }
            if (1...3).contains(left) {
                AIscendSound.timerTick.play()
            }
        }
        if left == 0 {
            advancePhase()
        }
    }

    private func advancePhase() {
        guard let plan else { return }
        if phaseIndex >= plan.phases.count - 1 {
            pause()
            withAnimation(.spring(response: 0.5, dampingFraction: 0.7)) {
                isFinishedStep = true
                remaining = 0
            }
            AIscendSound.timerDone.play()
            AIscendHaptics.success()
            announce("Step done.")
            return
        }

        withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) {
            phaseIndex += 1
            remaining = plan.phases[phaseIndex].seconds
        }
        AIscendSound.timerPhase.play()
        AIscendHaptics.mediumImpact()
        announcePhase()
        if plan.phases[phaseIndex].isTimed == false {
            // Waits for the user instead of counting down from zero.
            isRunning = false
            tickTask?.cancel()
            phaseEndDate = nil
            isFirstUntimedTap = false
        } else if isRunning {
            phaseEndDate = Date.now.addingTimeInterval(TimeInterval(remaining))
        }
    }
}

extension SkinCareSessionTimer {
    private func announcePhase() {
        guard let phase else { return }
        announce("\(phase.title). \(phase.instruction)")
    }

    fileprivate func announce(_ text: String) {
        guard voiceCoach else { return }
        speech.stopSpeaking(at: .word)
        let utterance = AVSpeechUtterance(string: text)
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 0.96
        utterance.pitchMultiplier = 1.04
        // The copy is English, so keep an English voice even on other device languages.
        let language = AVSpeechSynthesisVoice.currentLanguageCode()
        utterance.voice = AVSpeechSynthesisVoice(language: language.hasPrefix("en") ? language : "en-GB")
        speech.speak(utterance)
    }
}

// MARK: - Backdrop

private struct SkinCareSessionBackdrop: View {
    let tint: Color
    let isRunning: Bool

    var body: some View {
        ZStack {
            AIscendBackdrop()
            RadialGradient(
                colors: [tint.opacity(isRunning ? 0.34 : 0.24), .clear],
                center: .top,
                startRadius: 10,
                endRadius: 460
            )
            .ignoresSafeArea()
            .animation(.easeInOut(duration: 0.6), value: tint)
            .animation(.easeInOut(duration: 0.6), value: isRunning)
        }
    }
}

// MARK: - Progress

private struct SkinCareSegmentedProgress: View {
    let total: Int
    let completed: Int
    let tint: Color

    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<max(total, 1), id: \.self) { index in
                Capsule()
                    .fill(Color.white.opacity(0.1))
                    .overlay(alignment: .leading) {
                        Capsule()
                            .fill(tint)
                            .scaleEffect(x: index < completed ? 1 : 0.001, anchor: .leading)
                            .shadow(color: tint.opacity(0.6), radius: index < completed ? 4 : 0)
                    }
                    .frame(height: 5)
                    .animation(.spring(response: 0.5, dampingFraction: 0.8), value: completed)
            }
        }
        .accessibilityLabel("\(completed) of \(total) steps complete")
    }
}

// MARK: - Complete

private struct SkinCareSessionCompleteView: View {
    let period: SkinCareSessionPeriod
    let stepCount: Int
    let duration: TimeInterval
    var focuses: [SkinCareFocus] = []
    /// Finished sessions for this period in the last 7 days, today included.
    var weekCount = 0
    var doneTitle = "Back to routine"
    let onDone: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false
    @State private var ringsOut = false

    var body: some View {
        VStack(spacing: AIscendTheme.Spacing.large) {
            Spacer()

            ZStack {
                ForEach(0..<3, id: \.self) { ring in
                    Circle()
                        .stroke(period.tint.opacity(0.5 - Double(ring) * 0.14), lineWidth: 2)
                        .frame(width: 170, height: 170)
                        .scaleEffect(ringsOut ? 1.5 + CGFloat(ring) * 0.35 : 0.8)
                        .opacity(ringsOut ? 0 : 1)
                        .animation(
                            reduceMotion ? nil : .easeOut(duration: 1.4).delay(Double(ring) * 0.18),
                            value: ringsOut
                        )
                }
                Circle()
                    .fill(period.tint.opacity(0.16))
                    .frame(width: 190, height: 190)
                    .scaleEffect(appeared ? 1 : 0.6)
                CendiView(mood: .celebrating, size: 150, outfit: .skincare)
                    .scaleEffect(appeared || reduceMotion ? 1 : 0.5)
            }

            VStack(spacing: 8) {
                Text("\(period.shortTitle) routine complete")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .multilineTextAlignment(.center)

                HStack(spacing: AIscendTheme.Spacing.small) {
                    statPill(value: "\(stepCount)", label: "steps")
                    statPill(value: SkinCareSessionView.clock(duration), label: "time")
                    if weekCount > 0 {
                        statPill(value: "\(weekCount)", label: "this week")
                    } else if !focuses.isEmpty {
                        statPill(value: "\(focuses.count)", label: "targets hit")
                    }
                }
                .padding(.vertical, 4)

                if !focuses.isEmpty {
                    HStack(spacing: 6) {
                        ForEach(focuses.prefix(3)) { focus in
                            Label(focus.title, systemImage: focus.symbol)
                                .font(.system(size: 11.5, weight: .bold, design: .rounded))
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                                .foregroundStyle(period.tint)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 6)
                                .background(Capsule().fill(period.tint.opacity(0.12)))
                        }
                    }
                    .padding(.horizontal, AIscendTheme.Spacing.medium)
                }

                Text(period == .morning
                    ? "Skin is protected for the day. Consistency is what shows in your next scan."
                    : "Barrier set for overnight recovery. See you in the morning.")
                    .font(.system(size: 15, weight: .regular, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, AIscendTheme.Spacing.large)
            }
            .opacity(appeared ? 1 : 0)
            .offset(y: appeared || reduceMotion ? 0 : 16)

            Spacer()

            Button(action: onDone) {
                Text(doneTitle)
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.black)
                    .frame(maxWidth: .infinity)
                    .frame(height: 56)
                    .background(Capsule().fill(Color.white))
            }
            .buttonStyle(PressableScaleButtonStyle(pressedScale: 0.97, pressedOpacity: 0.9))
            .padding(.horizontal, AIscendTheme.Spacing.screenInset)
            .padding(.bottom, AIscendTheme.Spacing.large)
            .opacity(appeared ? 1 : 0)
        }
        .onAppear {
            withAnimation(reduceMotion ? nil : .spring(response: 0.55, dampingFraction: 0.62)) { appeared = true }
            ringsOut = true
            AIscendSound.reveal.play()
        }
    }

    private func statPill(value: String, label: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.system(size: 20, weight: .black, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
            Text(label.uppercased())
                .font(.system(size: 10, weight: .black, design: .rounded))
                .tracking(1.2)
                .foregroundStyle(AIscendTheme.Colors.textMuted)
        }
        .frame(width: 96, height: 60)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.06)))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(period.tint.opacity(0.3), lineWidth: 1))
    }
}

// MARK: - Plan ring

/// The step's timer ring, split into one arc per phase of its `SkinCareStepTimerPlan`
/// (arc length follows the phase's seconds), so the ring shows the whole step plan.
struct SkinCarePlanRing: View {
    let plan: SkinCareStepTimerPlan?
    let phaseIndex: Int
    let phaseProgress: Double
    var hasStarted = true
    let isFinished: Bool
    let isRunning: Bool
    var lineWidth: CGFloat = 14

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Start and end (0...1 of the circle) of each phase's arc, with small gaps between.
    static func segments(for plan: SkinCareStepTimerPlan) -> [ClosedRange<Double>] {
        guard plan.phases.count > 1 else { return plan.phases.isEmpty ? [] : [0...1] }
        // Untimed phases get a fixed slice so they're visible on the ring.
        let untimed = max(Double(plan.totalSeconds) * 0.15, 10)
        let weights = plan.phases.map { $0.isTimed ? Double($0.seconds) : untimed }
        let total = weights.reduce(0, +)
        let gap = 0.014
        var start = 0.0
        return weights.map { weight in
            let length = weight / total
            defer { start += length }
            return (start + gap / 2)...(start + length - gap / 2)
        }
    }

    var body: some View {
        let phases = plan?.phases ?? []
        let segments = plan.map(Self.segments) ?? []
        ZStack {
            if segments.isEmpty {
                Circle().stroke(Color.white.opacity(0.08), lineWidth: lineWidth)
            }
            ForEach(Array(segments.enumerated()), id: \.offset) { index, range in
                let phase = phases[index]
                let isCurrent = index == phaseIndex && hasStarted && !isFinished
                let fill: Double = isFinished || index < phaseIndex ? 1 : (isCurrent ? (phase.isTimed ? phaseProgress : 1) : 0)
                Circle()
                    .trim(from: range.lowerBound, to: range.upperBound)
                    .stroke(Color.white.opacity(0.08), style: StrokeStyle(lineWidth: lineWidth, lineCap: .butt))
                if fill > 0 {
                    Circle()
                        .trim(from: range.lowerBound, to: range.lowerBound + (range.upperBound - range.lowerBound) * fill)
                        .stroke(
                            (isFinished ? AIscendTheme.Colors.success : phase.tint)
                                // An untimed phase in progress is shown faint: it waits for the user.
                                .opacity(isCurrent && !phase.isTimed ? 0.4 : 1),
                            style: StrokeStyle(lineWidth: lineWidth, lineCap: .butt)
                        )
                        .shadow(color: phase.tint.opacity(isCurrent ? 0.6 : 0.25), radius: isCurrent ? 10 : 4)
                }
            }
        }
        .rotationEffect(.degrees(-90))
        // Only sweep while counting; resets for a new phase or step snap instead of rewinding.
        .animation(reduceMotion || !isRunning ? nil : .linear(duration: 1), value: phaseProgress)
        .accessibilityHidden(true)
    }
}

// MARK: - Layering

/// Leave-on steps stacked the way they go on the skin: thinnest first, thickest last
/// (Cleveland Clinic). Each layer is drawn thicker than the one under it.
struct SkinCareLayeringStrip: View {
    let steps: [SkinCareSessionStep]
    let currentID: String?
    let tint: Color

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false

    /// Steps that leave a product on the face (no rinse, massage or lip-only steps).
    static func layers(_ steps: [SkinCareSessionStep]) -> [SkinCareSessionStep] {
        steps.filter { step in
            let plan = step.guide?.timer ?? SkinCareStepTimerPlan.plan(for: step.title)
            let kinds = plan.phases.map(\.kind)
            return kinds.contains(.apply)
                && !kinds.contains { $0 == .washOff || $0 == .massage || $0 == .cool }
                && !plan.phases.contains { $0.technique == .lips }
        }
    }

    var body: some View {
        let layers = Self.layers(steps)
        if layers.count >= 2 {
            VStack(alignment: .leading, spacing: 8) {
                Text("LAYERS · THIN TO THICK")
                    .font(.system(size: 12, weight: .black, design: .rounded))
                    .tracking(1.4)
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                VStack(spacing: 3) {
                    // Last on sits on top, nearest the skin at the bottom.
                    ForEach(Array(layers.enumerated()).reversed(), id: \.element.id) { index, step in
                        layer(step, thickness: 8 + CGFloat(index) * 4, isLast: index == layers.count - 1, isFirst: index == 0)
                    }
                    Capsule()
                        .fill(Color(hex: "E9B9A0").opacity(0.35))
                        .frame(height: 6)
                        .overlay(Text("SKIN").font(.system(size: 8, weight: .black, design: .rounded)).foregroundStyle(.white.opacity(0.7)))
                }
                SkinCareSourceList(sources: [SkinCareSources.thinToThick])
            }
            .padding(12)
            .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Layer order, thinnest to thickest: \(layers.map(\.title).joined(separator: ", "))")
            .onAppear { if !reduceMotion { pulse = true } }
        }
    }

    private func layer(_ step: SkinCareSessionStep, thickness: CGFloat, isLast: Bool, isFirst: Bool) -> some View {
        let isCurrent = step.id == currentID
        return HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: thickness / 2, style: .continuous)
                .fill(step.isComplete ? tint : (isCurrent ? tint.opacity(0.55) : Color.white.opacity(0.1)))
                .overlay(
                    RoundedRectangle(cornerRadius: thickness / 2, style: .continuous)
                        .stroke(isCurrent ? tint : Color.clear, lineWidth: 1.5)
                        .opacity(isCurrent && pulse ? 0.3 : 1)
                        .animation(isCurrent && pulse ? .easeInOut(duration: 0.9).repeatForever(autoreverses: true) : nil, value: pulse)
                )
                .frame(width: 72, height: thickness)
            Text(step.title)
                .font(.system(size: 13.5, weight: isCurrent ? .bold : .medium, design: .rounded))
                .foregroundStyle(isCurrent ? AIscendTheme.Colors.textPrimary : AIscendTheme.Colors.textSecondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            if isFirst || isLast {
                Text(isFirst ? "thinnest" : "thickest")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                    .fixedSize()
            }
        }
        .animation(reduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.8), value: step.isComplete)
    }
}

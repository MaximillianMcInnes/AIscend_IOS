//
//  SkinCareSessionView.swift
//  AIscend
//
//  Guided, full-screen morning / evening skin care session. A routine guide
//  explains the plan first, then the user works through one step at a time:
//  each step's timer walks its technique beats, can speak them aloud and flows
//  into the next step. Completion state is owned by the caller so the Routine
//  tab stays the single source of truth.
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
    @State private var startedAt = Date.now
    @State private var finishedAt: Date?
    @State private var expandedStepID: String?
    @State private var showingGuide = false
    /// Set when a step finished on the timer, so the next one starts by itself.
    @State private var autoStartNextStep = false
    @StateObject private var timer = SkinCareSessionTimer()
    @State private var saved = SkinCareSessionSaved()
    @State private var hasLoadedSaved = false
    @State private var showingResumedNote = false
    @State private var editingProductStepID: String?
    @State private var productDraft = ""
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
        .onAppear {
            // The phone usually sits on the counter during a routine; keep it awake.
            UIApplication.shared.isIdleTimerDisabled = true
            timer.load(step: currentStep)
            loadSavedAndResume()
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
        }
        .onChange(of: timer.phaseIndex) { _, _ in saveProgress() }
        .onChange(of: timer.isRunning) { _, _ in saveProgress() }
        .onChange(of: timer.hasStarted) { _, _ in saveProgress() }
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
        .alert("Your product", isPresented: Binding(
            get: { editingProductStepID != nil },
            set: { if !$0 { editingProductStepID = nil } }
        )) {
            TextField("e.g. CeraVe Hydrating Cleanser", text: $productDraft)
            Button("Save") { saveProductName() }
            if let id = editingProductStepID, saved.productNames[id] != nil {
                Button("Remove", role: .destructive) {
                    productDraft = ""
                    saveProductName()
                }
            }
            Button("Cancel", role: .cancel) { editingProductStepID = nil }
        } message: {
            Text("Saved for this step, so you know which bottle to reach for.")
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

    private var sessionContent: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                topBar
                SkinCareSegmentedProgress(total: steps.count, completed: completedCount, tint: period.tint)

                if let brief {
                    guideEntry(brief)
                }

                if showingResumedNote {
                    Label("Picked up where you left off", systemImage: "arrow.uturn.forward.circle.fill")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(period.tint)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Capsule().fill(period.tint.opacity(0.14)))
                        .frame(maxWidth: .infinity)
                        .transition(.opacity)
                        .accessibilityIdentifier("skin-session-resumed")
                }

                if let currentStep {
                    SkinCareStepHeroCard(
                        step: currentStep,
                        productName: saved.productNames[currentStep.id],
                        onEditProduct: { editProduct(for: currentStep) },
                        stepNumber: currentIndex + 1,
                        stepCount: steps.count,
                        nextStep: nextStep,
                        focus: currentStep.guide?.focusID.flatMap { id in brief?.focuses.first { $0.id == id } },
                        timer: timer,
                        tint: period.tint
                    )
                    .id(currentStep.id)
                    // Rises in place instead of sliding sideways, so the page never shifts horizontally.
                    .transition(
                        reduceMotion
                            ? .opacity
                            : .asymmetric(
                                insertion: .offset(y: 24).combined(with: .opacity),
                                removal: .opacity
                            )
                    )
                } else {
                    allDoneCard
                        .transition(.scale(scale: 0.92).combined(with: .opacity))
                }

                SkinCareLayeringStrip(steps: steps, currentID: currentStep?.id, tint: period.tint)

                if !isPersonalised {
                    essentialsBanner
                }

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                    Text("YOUR \(period.shortTitle.uppercased()) STEPS")
                        .font(.system(size: 12, weight: .black, design: .rounded))
                        .tracking(1.4)
                        .foregroundStyle(AIscendTheme.Colors.textMuted)

                    VStack(spacing: 2) {
                        ForEach(Array(steps.enumerated()), id: \.element.id) { index, step in
                            SkinCareSessionStepRow(
                                index: index + 1,
                                step: step,
                                isTimerRunning: timer.isRunning && step.id == currentStep?.id,
                                isCurrent: step.id == currentStep?.id,
                                isExpanded: expandedStepID == step.id,
                                tint: period.tint,
                                onToggle: { toggle(step) },
                                onExpand: {
                                    withAnimation(.easeOut(duration: 0.2)) {
                                        expandedStepID = expandedStepID == step.id ? nil : step.id
                                    }
                                }
                            )
                        }
                    }
                }
            }
            .padding(.horizontal, AIscendTheme.Spacing.screenInset)
            .padding(.top, AIscendTheme.Spacing.small)
            .padding(.bottom, AIscendTheme.Spacing.large)
        }
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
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
                        .symbolEffect(.pulse, options: .repeating, isActive: !reduceMotion)
                    Text(period.title)
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                }
                .font(.system(size: 15, weight: .bold, design: .rounded))

                TimelineView(.periodic(from: startedAt, by: 1)) { context in
                    Text("\(Self.clock(context.date.timeIntervalSince(startedAt))) · \(completedCount) of \(steps.count) done")
                        .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .contentTransition(.numericText())
                }
            }
            .accessibilityElement(children: .combine)

            Spacer()

            Menu {
                if brief != nil {
                    Button {
                        openGuide()
                    } label: {
                        Label("Routine guide", systemImage: "book.pages")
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

            Button {
                if isAllComplete { finish() } else { onClose() }
            } label: {
                Text("Finish")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .padding(.horizontal, 18)
                    .frame(height: 44)
                    .overlay(Capsule().stroke(Color.white.opacity(0.28), lineWidth: 1))
            }
            .buttonStyle(.plain)
        }
    }

    private func guideEntry(_ brief: SkinCareRoutineBrief) -> some View {
        Button(action: openGuide) {
            HStack(spacing: AIscendTheme.Spacing.small) {
                Image(systemName: brief.isPersonalised ? "faceid" : "book.pages.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(period.tint)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(period.tint.opacity(0.14)))
                VStack(alignment: .leading, spacing: 1) {
                    Text(brief.isPersonalised ? "Built from your face scan" : "Routine guide")
                        .font(.system(size: 13.5, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    Text(brief.isPersonalised && !brief.focuses.isEmpty
                        ? brief.focuses.prefix(2).map(\.goal).joined(separator: " · ")
                        : "Why each step, how much and how")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                Text("Guide")
                    .font(.system(size: 12.5, weight: .bold, design: .rounded))
                    .foregroundStyle(period.tint)
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(period.tint)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(period.tint.opacity(0.22), lineWidth: 1))
        }
        .buttonStyle(PressableScaleButtonStyle(pressedScale: 0.98, pressedOpacity: 0.9))
        .accessibilityIdentifier("skin-session-guide")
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
            CendiView(mood: .celebrating, size: 120, outfit: .skincare)
            Text("Every step done")
                .font(.system(size: 24, weight: .black, design: .rounded))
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

    private var essentialsBanner: some View {
        Button(action: onPersonalise) {
            HStack(spacing: AIscendTheme.Spacing.small) {
                Image(systemName: "sparkles")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(period.tint)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(period.tint.opacity(0.14)))
                VStack(alignment: .leading, spacing: 2) {
                    Text("General routine")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    Text("A safe baseline for any skin. Match it to your face scan.")
                        .font(.system(size: 12.5, weight: .medium, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
            }
            .padding(AIscendTheme.Spacing.small)
            .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.white.opacity(0.07), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private var bottomBar: some View {
        HStack(spacing: AIscendTheme.Spacing.medium) {
            if let currentStep {
                let atOwnPace = timer.hasStarted && timer.phase?.isTimed == false && !timer.isFinishedStep
                Button(action: toggleTimer) {
                    Image(systemName: atOwnPace ? "checkmark" : (timer.isRunning ? "pause.fill" : "play.fill"))
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(.white)
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 56, height: 56)
                        .background(Circle().fill(activeTint.opacity(0.85)))
                        .overlay(Circle().stroke(Color.white.opacity(0.25), lineWidth: 1))
                        .shadow(color: activeTint.opacity(0.5), radius: timer.isRunning ? 14 : 6)
                }
                .buttonStyle(PressableScaleButtonStyle(pressedScale: 0.92, pressedOpacity: 0.9))
                .accessibilityLabel(atOwnPace ? "Done with this part" : (timer.isRunning ? "Pause timer" : (timer.hasStarted ? "Resume timer" : "Start timer")))
                .accessibilityIdentifier("skin-session-timer-toggle")

                VStack(alignment: .leading, spacing: 2) {
                    Text(atOwnPace ? "Your pace, tap ✓ when done" : (timer.isRunning ? "Timer running" : (timer.hasStarted ? "Paused" : "Start the timer")))
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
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
                .overlay(Rectangle().fill(Color.black.opacity(0.35)))
                .overlay(alignment: .top) { Rectangle().fill(Color.white.opacity(0.06)).frame(height: 1) }
                .ignoresSafeArea(edges: .bottom)
        )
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
        productDraft = saved.productNames[step.id] ?? ""
        editingProductStepID = step.id
    }

    private func saveProductName() {
        guard let id = editingProductStepID else { return }
        saved.productNames[id] = SkinCareSessionStore.cleanProductName(productDraft)
        SkinCareSessionStore.save(saved, namespace: namespace)
        editingProductStepID = nil
    }

    static func clock(_ interval: TimeInterval) -> String {
        let seconds = max(Int(interval), 0)
        return String(format: "%02d:%02d", seconds / 60, seconds % 60)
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

// MARK: - Hero card

private struct SkinCareStepHeroCard: View {
    let step: SkinCareSessionStep
    var productName: String? = nil
    var onEditProduct: () -> Void = {}
    let stepNumber: Int
    let stepCount: Int
    let nextStep: SkinCareSessionStep?
    let focus: SkinCareFocus?
    @ObservedObject var timer: SkinCareSessionTimer
    let tint: Color

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var phaseTint: Color {
        timer.isFinishedStep ? AIscendTheme.Colors.success : (timer.phase?.tint ?? tint)
    }

    var body: some View {
        VStack(spacing: AIscendTheme.Spacing.medium) {
            VStack(spacing: 6) {
                Text("STEP \(stepNumber) OF \(stepCount)")
                    .font(.system(size: 12, weight: .black, design: .rounded))
                    .tracking(1.6)
                    .foregroundStyle(tint)
                Text(step.title)
                    .font(.system(size: 26, weight: .black, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                metaRow
                productRow
            }

            dial

            if timer.hasStarted, !timer.isFinishedStep, let technique = timer.phase?.technique {
                SkinCareTechniqueCaption(technique: technique)
                    .id(technique)
                    .transition(.opacity)
            }

            if let plan = timer.plan, plan.phases.count > 1 {
                phaseChips(plan)
            }

            Text(instructionText)
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: 40)
                .id(instructionText)
                .transition(.opacity)

            if let guide = step.guide {
                if !timer.hasStarted {
                    whyCard(guide)
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
                if !guide.howTo.isEmpty {
                    techniqueBeats(guide.howTo)
                }
            }

            if let nextStep, timer.isRunning, timer.isLastPhase, timer.remaining <= 5 {
                upNext(nextStep)
                    .transition(.scale(scale: 0.9).combined(with: .opacity))
            }

            if timer.hasStarted, !timer.isFinishedStep, let plan = timer.plan {
                Button(action: timer.skipPhase) {
                    Text(timer.phaseIndex >= plan.phases.count - 1
                        ? "Finish this step"
                        : "Skip to \(plan.phases[timer.phaseIndex + 1].title.lowercased())")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .frame(minHeight: 36)
                }
                .buttonStyle(.plain)
                .transition(.opacity)
            }
        }
        .padding(AIscendTheme.Spacing.large)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color.white.opacity(0.08), phaseTint.opacity(0.10), Color.black.opacity(0.3)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .stroke(phaseTint.opacity(0.35), lineWidth: 1)
        )
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: timer.phaseIndex)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: timer.hasStarted)
        .animation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.75), value: timer.isFinishedStep)
        .animation(reduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.8), value: timer.remaining <= 5 && timer.isLastPhase)
    }

    private var instructionText: String {
        if timer.isFinishedStep { return nextStep == nil ? "Last step done. Finish your routine." : "Nice. Moving to your next step…" }
        if !timer.hasStarted { return step.detail }
        return timer.phase?.instruction ?? step.detail
    }

    private var productRow: some View {
        Button(action: onEditProduct) {
            Label(productName ?? "Add your product", systemImage: productName == nil ? "plus.circle" : "pencil")
                .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                .foregroundStyle(productName == nil ? AIscendTheme.Colors.textMuted : AIscendTheme.Colors.textSecondary)
                .lineLimit(1)
                .frame(minHeight: 32)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(productName.map { "Your product: \($0). Edit" } ?? "Add the product you use for this step")
        .accessibilityIdentifier("skin-session-product")
    }

    @ViewBuilder
    private var metaRow: some View {
        let amount = step.guide?.amount
        if amount != nil || focus != nil || step.guide?.isOptional == true {
            HStack(spacing: 6) {
                if let amount {
                    metaPill(amount, symbol: "drop.halffull", color: tint)
                }
                if let focus {
                    metaPill(focus.title, symbol: focus.symbol, color: AIscendTheme.Colors.success)
                } else if step.guide?.isOptional == true {
                    metaPill("Optional", symbol: "circle.dashed", color: AIscendTheme.Colors.textMuted)
                }
            }
            .padding(.top, 2)
        }
    }

    private func metaPill(_ text: String, symbol: String, color: Color) -> some View {
        Label(text, systemImage: symbol)
            .font(.system(size: 11.5, weight: .bold, design: .rounded))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .foregroundStyle(color)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(Capsule().fill(color.opacity(0.13)))
    }

    private func whyCard(_ guide: SkinCareStepGuide) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Label(focus.map { "WHY: \($0.goal.uppercased())" } ?? "WHY THIS STEP", systemImage: "lightbulb.fill")
                .font(.system(size: 10.5, weight: .black, design: .rounded))
                .tracking(1.1)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .foregroundStyle(AIscendTheme.Colors.accentAmber)
            Text(guide.why)
                .font(.system(size: 13.5, weight: .medium, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary.opacity(0.88))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(AIscendTheme.Colors.accentAmber.opacity(0.08)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(AIscendTheme.Colors.accentAmber.opacity(0.2), lineWidth: 1))
    }

    /// The step's technique, one beat at a time as the timer runs.
    private func techniqueBeats(_ beats: [String]) -> some View {
        let active = timer.hasStarted
            ? min(Int(timer.stepProgress * Double(beats.count)), beats.count - 1)
            : -1
        return VStack(alignment: .leading, spacing: 6) {
            Text("HOW TO")
                .font(.system(size: 10.5, weight: .black, design: .rounded))
                .tracking(1.2)
                .foregroundStyle(AIscendTheme.Colors.textMuted)
            ForEach(Array(beats.enumerated()), id: \.offset) { index, beat in
                let isActive = index == active && !timer.isFinishedStep
                let isDone = (timer.hasStarted && index < active) || timer.isFinishedStep
                HStack(alignment: .firstTextBaseline, spacing: 9) {
                    Image(systemName: isDone ? "checkmark.circle.fill" : (isActive ? "circle.inset.filled" : "circle"))
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(isDone ? AIscendTheme.Colors.success : (isActive ? phaseTint : AIscendTheme.Colors.textMuted))
                    Text(beat)
                        .font(.system(size: isActive ? 15 : 13.5, weight: isActive ? .bold : .medium, design: .rounded))
                        .foregroundStyle(isActive ? AIscendTheme.Colors.textPrimary : AIscendTheme.Colors.textSecondary.opacity(isDone ? 0.6 : 0.9))
                        .fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.leading)
                }
                .padding(.vertical, isActive ? 6 : 2)
                .padding(.horizontal, isActive ? 10 : 0)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(isActive ? phaseTint.opacity(0.14) : Color.clear)
                )
            }
        }
        .animation(reduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.85), value: active)
        .accessibilityElement(children: .combine)
    }

    private func upNext(_ next: SkinCareSessionStep) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "arrow.turn.down.right")
                .font(.system(size: 12, weight: .bold))
            Text("Up next: \(next.title)")
                .font(.system(size: 13.5, weight: .bold, design: .rounded))
                .lineLimit(1)
        }
        .foregroundStyle(Color.black)
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(Capsule().fill(Color.white))
        .accessibilityLabel("Up next, \(next.title)")
    }

    private var dial: some View {
        ZStack {
            // Soft breathing glow while the timer runs.
            Circle()
                .fill(RadialGradient(colors: [phaseTint.opacity(0.35), .clear], center: .center, startRadius: 10, endRadius: 130))
                .frame(width: 260, height: 260)
                .scaleEffect(timer.isRunning && !reduceMotion ? 1.06 : 0.94)
                .opacity(timer.isRunning ? 1 : 0.5)
                .animation(
                    timer.isRunning && !reduceMotion
                        ? .easeInOut(duration: 1.6).repeatForever(autoreverses: true)
                        : .easeOut(duration: 0.3),
                    value: timer.isRunning
                )

            // One arc per phase of the step plan, sized by its time.
            SkinCarePlanRing(
                plan: timer.plan,
                phaseIndex: timer.phaseIndex,
                phaseProgress: timer.phaseProgress,
                hasStarted: timer.hasStarted,
                isFinished: timer.isFinishedStep,
                isRunning: timer.isRunning,
                lineWidth: 14
            )
            .frame(width: 210, height: 210)

            VStack(spacing: 4) {
                if timer.isFinishedStep {
                    CendiView(mood: .celebrating, size: 110, showsHalo: false, outfit: .skincare)
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                } else if !timer.hasStarted {
                    CendiView(mood: .happy, size: 84, showsHalo: false, outfit: .skincare)
                    Text(Self.clock(timer.plan?.totalSeconds ?? 0))
                        .font(.system(size: 30, weight: .black, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    Text("TOTAL")
                        .font(.system(size: 11, weight: .black, design: .rounded))
                        .tracking(1.4)
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                } else if let phase = timer.phase {
                    SkinCareTechniqueAnimation(technique: phase.technique, tint: phase.tint, size: phase.isTimed ? 84 : 130)
                        .id(timer.phaseIndex)
                    if phase.isTimed {
                        Text(Self.clock(timer.remaining))
                            .font(.system(size: 44, weight: .black, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            .contentTransition(.numericText(countsDown: true))
                    }
                    Text((phase.isTimed ? phase.title : "\(phase.title) · your pace").uppercased())
                        .font(.system(size: 13, weight: .black, design: .rounded))
                        .tracking(1.4)
                        .foregroundStyle(phase.tint)
                }
            }
        }
        .frame(height: 260)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(dialAccessibilityLabel)
    }

    private var dialAccessibilityLabel: String {
        if timer.isFinishedStep { return "Step done" }
        if !timer.hasStarted { return "\(step.title), \(timer.plan?.totalSeconds ?? 0) seconds total" }
        guard timer.phase?.isTimed == true else { return "\(timer.phase?.title ?? ""), at your own pace. Tap play when done." }
        return "\(timer.phase?.title ?? ""), \(timer.remaining) seconds left"
    }

    private func phaseChips(_ plan: SkinCareStepTimerPlan) -> some View {
        HStack(spacing: 6) {
            ForEach(Array(plan.phases.enumerated()), id: \.element.id) { index, item in
                let isCurrent = timer.hasStarted && index == timer.phaseIndex && !timer.isFinishedStep
                let isDone = index < timer.phaseIndex || timer.isFinishedStep
                VStack(spacing: 2) {
                    HStack(spacing: 4) {
                        Image(systemName: isDone ? "checkmark.circle.fill" : item.symbol)
                            .font(.system(size: 10, weight: .bold))
                        Text(item.title)
                            .font(.system(size: 11.5, weight: .heavy, design: .rounded))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    Text(item.isTimed ? Self.clock(item.seconds) : "Your pace")
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .opacity(0.75)
                }
                .foregroundStyle(isCurrent || isDone ? .white : AIscendTheme.Colors.textMuted)
                .padding(.horizontal, 6)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(isCurrent ? item.tint.opacity(0.35) : Color.white.opacity(isDone ? 0.1 : 0.05)))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(isCurrent ? item.tint : Color.clear, lineWidth: 1))
            }
        }
    }

    static func clock(_ seconds: Int) -> String {
        String(format: "%d:%02d", seconds / 60, seconds % 60)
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

// MARK: - Step row

private struct SkinCareSessionStepRow: View {
    let index: Int
    let step: SkinCareSessionStep
    var isTimerRunning = false
    let isCurrent: Bool
    let isExpanded: Bool
    let tint: Color
    let onToggle: () -> Void
    let onExpand: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: AIscendTheme.Spacing.medium) {
            Button(action: onToggle) {
                indicator
            }
            .buttonStyle(.plain)
            .accessibilityLabel(step.isComplete ? "Mark \(step.title) not done" : "Mark \(step.title) done")

            Button(action: onExpand) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(step.title)
                            .font(.system(size: 16, weight: .semibold, design: .rounded))
                            .foregroundStyle(step.isComplete ? AIscendTheme.Colors.textMuted : AIscendTheme.Colors.textPrimary)
                            .strikethrough(step.isComplete, color: AIscendTheme.Colors.textMuted)
                        Spacer(minLength: 8)
                        if isCurrent {
                            Text(isTimerRunning ? "LIVE" : "NOW")
                                .font(.system(size: 10, weight: .black, design: .rounded))
                                .tracking(1)
                                .foregroundStyle(Color.black)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(tint))
                        } else if let timeLabel = step.timeLabel {
                            Text(timeLabel)
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                .foregroundStyle(AIscendTheme.Colors.textMuted)
                                .monospacedDigit()
                        }
                    }

                    Text(step.isComplete ? "Done" : step.detail)
                        .font(.system(size: 13, weight: .regular, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .lineLimit(isExpanded && !step.isComplete ? nil : 1)
                        .fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.leading)

                    if isExpanded, !step.isComplete, let guide = step.guide {
                        VStack(alignment: .leading, spacing: 4) {
                            if let amount = guide.amount {
                                Label(amount, systemImage: "drop.halffull")
                                    .font(.system(size: 12, weight: .bold, design: .rounded))
                                    .foregroundStyle(tint)
                            }
                            Text(guide.why)
                                .font(.system(size: 12.5, weight: .medium, design: .rounded))
                                .foregroundStyle(AIscendTheme.Colors.textMuted)
                                .fixedSize(horizontal: false, vertical: true)
                                .multilineTextAlignment(.leading)
                        }
                        .padding(.top, 4)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 12)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(isCurrent ? tint.opacity(0.08) : Color.white.opacity(0.03))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(isCurrent ? tint.opacity(0.28) : Color.clear, lineWidth: 1)
        )
    }

    @ViewBuilder
    private var indicator: some View {
        ZStack {
            if step.isComplete {
                Circle().fill(Color.white)
                Image(systemName: "checkmark")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Color.black)
                    .transition(.scale(scale: 0.3).combined(with: .opacity))
            } else {
                Circle().fill(Color.white.opacity(isCurrent ? 0.06 : 0.03))
                Circle().stroke(isCurrent ? tint : Color.white.opacity(0.22), lineWidth: isCurrent ? 2 : 1.5)
                Text("\(index)")
                    .font(.system(size: 15, weight: .black, design: .rounded))
                    .foregroundStyle(isCurrent ? tint : AIscendTheme.Colors.textSecondary)
            }
        }
        .frame(width: 42, height: 42)
        .animation(.spring(response: 0.35, dampingFraction: 0.6), value: step.isComplete)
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
                SkinCareSourceLinks(sources: [SkinCareSources.thinToThick])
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
                .frame(width: 96, height: thickness)
            Text(step.title)
                .font(.system(size: 12.5, weight: isCurrent ? .bold : .medium, design: .rounded))
                .foregroundStyle(isCurrent ? AIscendTheme.Colors.textPrimary : AIscendTheme.Colors.textSecondary)
                .lineLimit(1)
            Spacer(minLength: 4)
            if isFirst || isLast {
                Text(isFirst ? "thinnest" : "thickest")
                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
            }
        }
        .animation(reduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.8), value: step.isComplete)
    }
}

import AVFoundation
import Combine
import SwiftUI
import UIKit

struct FacialTrainingSessionView: View {
    let routine: FacialRoutine
    @ObservedObject var store: FacialTrainingStore
    /// The Today launcher also updates its checklist when it records this routine.
    var onCompleted: ((FacialRoutine) -> UUID?)?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("aiscend.facialTraining.spokenCues") private var spokenCues = false
    @ScaledMetric(relativeTo: .largeTitle) private var countdownSize = 56.0
    @StateObject private var speech = FacialSessionSpeech()

    @State private var phase: FacialSessionPhase = .ready
    @State private var index = 0
    @State private var elapsed = 0
    @State private var clock = FacialSessionClock()
    @State private var repLabel = ""
    @State private var completedMoveIndices: Set<Int> = []
    @State private var startedNamespace: String?
    @State private var restoredSession = false
    @State private var showingTechnique = false
    @State private var lastCountdownPulse: Int?
    @State private var lastSpokenCue: FacialVoiceCueTiming?
    @State private var completionID: UUID?
    @State private var previousIdleTimerDisabled: Bool?
    @State private var feedback = FacialSessionRatings()

    private let timer = Timer.publish(every: 0.1, on: .main, in: .common).autoconnect()
    private let preparationSeconds = 3

    private var current: FacialExercisePrescription? {
        routine.prescriptions.indices.contains(index) ? routine.prescriptions[index] : nil
    }

    private var nextIndex: Int? {
        routine.prescriptions.indices.dropFirst(index + 1).first { !completedMoveIndices.contains($0) }
    }

    private var next: FacialExercisePrescription? {
        nextIndex.map { routine.prescriptions[$0] }
    }

    private var unfinishedMoves: [Int] {
        routine.prescriptions.indices.filter { !completedMoveIndices.contains($0) }
    }

    private var phaseDuration: Int {
        switch phase {
        case .ready: preparationSeconds
        case .exercise: max(current?.durationSeconds ?? 0, 0)
        case .rest: max(current?.restSeconds ?? 0, 0)
        case .review, .feedback, .complete: 0
        }
    }

    private var phaseProgress: Double {
        guard phaseDuration > 0 else { return 0 }
        return min(Double(elapsed) / Double(phaseDuration), 1)
    }

    private var remainingSeconds: Int {
        max(phaseDuration - elapsed, 0)
    }

    private var accent: Color {
        if phase == .rest { return AIscendTheme.Colors.accentMint }
        return current?.exercise.animation.accent.tint ?? AIscendTheme.Colors.accentGlow
    }

    private var rhythm: FacialRepRhythm? {
        current.map {
            .rhythm(for: $0.exercise.animation.pattern, durationSeconds: $0.durationSeconds)
        }
    }

    var body: some View {
        ZStack {
            background.ignoresSafeArea()

            if let current {
                switch phase {
                case .ready, .exercise, .rest:
                    activeSession(current)
                case .review:
                    reviewPage
                case .feedback:
                    feedbackPage
                case .complete:
                    completionPage
                }
            } else {
                emptyPage
            }
        }
        .preferredColorScheme(.dark)
        .onReceive(timer, perform: tick)
        .onAppear(perform: start)
        .onDisappear {
            pause()
            speech.stop()
            keepDisplayAwake(false)
        }
        .onChange(of: clock.isRunning) { _, running in keepDisplayAwake(running) }
        .onChange(of: scenePhase) { _, updated in
            if updated != .active { pause() }
        }
        .onChange(of: store.namespace) { _, updated in
            if let startedNamespace, startedNamespace != updated { dismiss() }
        }
        .sheet(isPresented: $showingTechnique) {
            if let current {
                techniqueSheet(phase == .rest ? next ?? current : current)
            }
        }
    }

    private var background: some View {
        ZStack(alignment: .top) {
            AIscendTheme.Colors.appBackground
            RadialGradient(
                colors: [accent.opacity(0.19), AIscendTheme.Colors.secondaryBackground.opacity(0.52), .clear],
                center: UnitPoint(x: 0.25, y: 0),
                startRadius: 0,
                endRadius: 460
            )
        }
    }

    private func activeSession(_ prescription: FacialExercisePrescription) -> some View {
        VStack(spacing: 0) {
            sessionHeader

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if restoredSession {
                        restoredNotice
                    }
                    if phase == .rest {
                        restPanel
                    } else {
                        movementTitle(prescription)
                        ExerciseAnimationView(
                            animation: prescription.exercise.animation,
                            progress: phase == .exercise ? phaseProgress : 0,
                            rhythm: rhythm,
                            clock: phase == .exercise ? clock : nil
                        )
                        .id(prescription.id)
                    }
                    timingPanel
                    coachingNote(prescription)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
                .frame(maxWidth: 540)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
            .aiscendPausesAnimationsWhileScrolling()
            .id(index)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            playbackBar
        }
    }

    private var sessionHeader: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(routine.title)
                        .font(.headline)
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    Text("Move \(index + 1) of \(routine.prescriptions.count)")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                AIscendTopBarButton(
                    symbol: spokenCues ? "speaker.wave.2.fill" : "speaker.slash.fill",
                    highlighted: spokenCues,
                    action: toggleSpokenCues
                )
                .accessibilityLabel("Spoken cues")
                .accessibilityValue(spokenCues ? "On" : "Off")
                AIscendTopBarButton(symbol: "xmark", action: close)
                    .accessibilityLabel("Close session")
            }

            HStack(spacing: 5) {
                ForEach(routine.prescriptions.indices, id: \.self) { move in
                    let finished = completedMoveIndices.contains(move)
                    Capsule()
                        .fill(AIscendTheme.Colors.surfaceHighlight)
                        .overlay(alignment: .leading) {
                            if finished || move == index {
                                Capsule()
                                    .fill(finished ? AIscendTheme.Colors.accentMint : accent)
                                    .scaleEffect(
                                        x: finished ? 1 : max(phase == .exercise ? phaseProgress : 0, 0.08),
                                        y: 1,
                                        anchor: .leading
                                    )
                            }
                        }
                        .frame(height: 4)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(completedMoveIndices.count) of \(routine.prescriptions.count) moves completed")
        }
        .padding(.horizontal, 20)
        .padding(.top, 6)
        .padding(.bottom, 5)
        .frame(maxWidth: 540)
        .frame(maxWidth: .infinity)
    }

    private var restoredNotice: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                Text("Paused at your saved spot.")
                Spacer()
                restartButton
            }
            VStack(alignment: .leading, spacing: 0) {
                Text("Paused at your saved spot.")
                restartButton
            }
        }
        .font(.subheadline)
        .foregroundStyle(AIscendTheme.Colors.textSecondary)
        .padding(.horizontal, 13)
        .aiscendPanel(.standard)
    }

    private var restartButton: some View {
        Button("Start over", role: .destructive, action: restart)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(AIscendTheme.Colors.accentGlow)
            .frame(minHeight: 44)
    }

    private func movementTitle(_ prescription: FacialExercisePrescription) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(prescription.exercise.category.title)
                    .font(.subheadline)
                    .foregroundStyle(accent)
                Spacer(minLength: 0)
                techniqueButton("Technique")
            }

            Text(prescription.exercise.name)
                .font(.largeTitle.weight(.semibold))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .accessibilityAddTraits(.isHeader)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func techniqueButton(_ title: String) -> some View {
        Button {
            pause()
            showingTechnique = true
        } label: {
            Label(title, systemImage: "info.circle")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .padding(.horizontal, 10)
                .frame(minHeight: 44)
                .background(.white.opacity(0.075), in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private var restPanel: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Rest interval")
                    .font(.subheadline)
                    .foregroundStyle(accent)
                Spacer(minLength: 0)
                if next != nil { techniqueButton("Next technique") }
            }

            VStack(alignment: .leading, spacing: 9) {
                Image(systemName: "wind")
                    .font(.system(size: 32, weight: .light))
                    .foregroundStyle(accent)
                    .accessibilityHidden(true)
                    .padding(.bottom, 8)
                Text("Take a breath")
                    .font(.largeTitle.weight(.semibold))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text("Relax your jaw and shoulders.")
                    .font(.body)
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
            }
            .padding(.vertical, 20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(accent.opacity(0.08), in: RoundedRectangle(cornerRadius: 26))
        .overlay {
            RoundedRectangle(cornerRadius: 26)
                .strokeBorder(accent.opacity(0.23), lineWidth: 1)
        }
    }

    private var timingPanel: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: 16) {
                countdown
                Spacer(minLength: 0)
                timingDetail
            }
            VStack(alignment: .leading, spacing: 8) {
                countdown
                timingDetail
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AIscendTheme.Colors.surfaceHighlight, in: RoundedRectangle(cornerRadius: 22))
        .overlay {
            RoundedRectangle(cornerRadius: 22)
                .strokeBorder(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        }
    }

    private var countdown: some View {
        Text(phase == .ready ? "\(remainingSeconds)" : FacialTrainingFormat.time(remainingSeconds))
            .font(.system(size: countdownSize, weight: .regular, design: .monospaced))
            .foregroundStyle(AIscendTheme.Colors.textPrimary)
            .fixedSize(horizontal: true, vertical: false)
            .accessibilityLabel("\(remainingSeconds) seconds remaining")
    }

    private var timingDetail: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(timingTitle)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(accent)
            if phase == .exercise, let rhythm {
                Text(repLabel.isEmpty ? rhythm.counterLabel(at: 0) : repLabel)
                    .font(.body.monospacedDigit())
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
            } else if phase == .ready, let current {
                Text("Set time · \(FacialTrainingFormat.time(max(current.durationSeconds, 0)))")
                    .font(.subheadline)
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var timingTitle: String {
        guard clock.isRunning else { return "Paused" }
        switch phase {
        case .ready: return "Get ready"
        case .rest: return "Rest remaining"
        case .exercise:
            if rhythm?.isBreath == true { return "Breath" }
            return rhythm?.totalReps == nil ? "Set remaining" : "Rep"
        case .review, .feedback, .complete: return ""
        }
    }

    @ViewBuilder
    private func coachingNote(_ prescription: FacialExercisePrescription) -> some View {
        if phase == .rest, let next {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "arrow.turn.down.right")
                    .foregroundStyle(accent)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 5) {
                    Text("Up next")
                        .font(.subheadline)
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    Text(next.exercise.name)
                        .font(.headline)
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                }
            }
            .accessibilityElement(children: .combine)
        } else {
            Text(prescription.coachingCue)
                .font(.subheadline)
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var playbackBar: some View {
        HStack(spacing: 8) {
            if phase == .ready {
                mainButton("Start now", icon: "play.fill", action: startNow)
                if clock.isRunning {
                    transportButton("Pause countdown", icon: "pause.fill", action: pause)
                } else {
                    transportButton("Resume countdown", icon: "timer", action: resume)
                }
            } else {
                transportButton(previousLabel, icon: "backward.end.fill", action: goBack)
                if clock.isRunning {
                    mainButton("Pause", icon: "pause.fill", action: pause)
                } else {
                    mainButton("Resume", icon: "play.fill", action: resume)
                }
                transportButton(
                    phase == .rest ? "Skip rest" : "Skip move",
                    icon: "forward.end.fill",
                    action: skip
                )
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .frame(maxWidth: 540)
        .frame(maxWidth: .infinity)
        .background {
            AIscendTheme.Colors.appBackground
                .overlay(alignment: .top) {
                    Rectangle().fill(AIscendTheme.Colors.divider).frame(height: 1)
                }
                .ignoresSafeArea(edges: .bottom)
        }
    }

    private var previousLabel: String {
        phase == .rest || index == 0 ? "Restart move" : "Previous move"
    }

    private func transportButton(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 17, weight: .semibold))
                .frame(width: 54, height: 52)
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .background(AIscendTheme.Colors.surfaceHighlight, in: RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(PressableScaleButtonStyle())
        .accessibilityLabel(title)
    }

    private func mainButton(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.headline)
                .padding(.horizontal, 10)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, minHeight: 52)
                .foregroundStyle(AIscendTheme.Colors.deepPurpleBlack)
                .background(AIscendTheme.Colors.accentGlow, in: RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(PressableScaleButtonStyle())
    }

    private func techniqueSheet(_ prescription: FacialExercisePrescription) -> some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text(prescription.exercise.name)
                        .font(.largeTitle.weight(.semibold))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .accessibilityAddTraits(.isHeader)

                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(Array(prescription.exercise.instructions.enumerated()), id: \.offset) { step in
                            LabeledContent {
                                Text(step.element)
                                    .multilineTextAlignment(.leading)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            } label: {
                                Text("\(step.offset + 1).")
                                    .fontWeight(.semibold)
                                    .foregroundStyle(accent)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }

                    techniqueNote("Focus", prescription.exercise.muscleFocus)
                    techniqueNote("Breathing", prescription.exercise.breathingCue)
                    techniqueNote("Progression", prescription.progressionCue)
                    techniqueNote("Safety", prescription.exercise.safetyCue)
                }
                .padding(20)
                .frame(maxWidth: 540, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .background(AIscendTheme.Colors.appBackground)
            .navigationTitle("Technique")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { showingTechnique = false }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func techniqueNote(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(.headline)
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
            Text(text)
                .font(.body)
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
        }
    }

    private var reviewPage: some View {
        summaryPage(
            title: "Moves remaining",
            detail: "You finished \(completedMoveIndices.count) of \(routine.prescriptions.count) moves. Finish the remaining moves to log this session."
        ) {
            ForEach(unfinishedMoves, id: \.self) { move in
                Button {
                    restoredSession = false
                    enter(.ready, at: move, running: !voiceOverEnabled)
                } label: {
                    HStack(spacing: 12) {
                        Text(routine.prescriptions[move].exercise.name)
                            .font(.headline)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Image(systemName: "play.fill")
                            .foregroundStyle(AIscendTheme.Colors.accentGlow)
                            .accessibilityHidden(true)
                    }
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .padding(14)
                    .frame(minHeight: 48)
                    .aiscendPanel(.standard)
                }
                .buttonStyle(.plain)
            }

            Button("Close for now", action: close)
                .buttonStyle(AIscendButtonStyle(variant: .secondary))
        }
    }

    private var feedbackPage: some View {
        summaryPage(
            title: "How did it feel?",
            detail: completionID == nil
                ? "Your movements are complete."
                : "Your session is saved. Feedback helps adjust your next sessions."
        ) {
            if completionID != nil {
                FacialRatingControl(title: "Difficulty", value: $feedback.difficulty, low: "Easy", high: "Hard")
                FacialRatingControl(title: "Soreness", value: $feedback.soreness, low: "None", high: "High")
                FacialRatingControl(title: "Enjoyment", value: $feedback.enjoyment, low: "Low", high: "High")
                FacialRatingControl(title: "Energy", value: $feedback.energy, low: "Low", high: "High")
                FacialRatingControl(title: "Tension", value: $feedback.tension, low: "None", high: "High")
                FacialRatingControl(title: "Fatigue", value: $feedback.fatigue, low: "None", high: "High")
                FacialRatingControl(title: "How closely you followed the routine", value: $feedback.adherence, low: "Some of it", high: "All of it")
                mainButton("Save feedback", icon: "checkmark", action: submitFeedback)
                Button("Skip feedback", action: finish)
                    .buttonStyle(AIscendButtonStyle(variant: .secondary))
            } else {
                mainButton("Done", icon: "checkmark", action: finish)
            }
        }
    }

    private var completionPage: some View {
        summaryPage(
            title: "Session complete",
            detail: "\(routine.prescriptions.count) moves completed."
        ) {
            CendiView(
                mood: .proud,
                size: 130,
                outfit: .training,
                event: CendiEvent(store.currentStreak >= 7 ? .routineComplete : .smallSuccess, id: "facial|\(routine.id)")
            )
            .frame(maxWidth: .infinity)
            .accessibilityHidden(true)

            if store.currentStreak > 1, completionID != nil {
                Label("\(store.currentStreak)-day streak", systemImage: "flame.fill")
                    .foregroundStyle(AIscendTheme.Colors.accentAmber)
                    .font(.headline)
            }

            if let tomorrow = store.tomorrowRoutine, completionID != nil {
                techniqueNote("Tomorrow", "\(tomorrow.title) · \(tomorrow.estimatedMinutes) min")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .aiscendPanel(.standard)
            }

            mainButton("Done", icon: "checkmark", action: close)
        }
    }

    private var emptyPage: some View {
        summaryPage(title: "No moves in this session", detail: "Choose another session to begin.") {
            mainButton("Close", icon: "xmark", action: close)
        }
    }

    private func summaryPage<Content: View>(
        title: String,
        detail: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top) {
                    Text(title)
                        .font(.largeTitle.weight(.semibold))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    AIscendTopBarButton(symbol: "xmark", action: close)
                        .accessibilityLabel("Close session")
                }
                Text(detail)
                    .font(.body)
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                content()
            }
            .padding(20)
            .frame(maxWidth: 540)
            .frame(maxWidth: .infinity)
        }
        .id(phase)
    }

    private func start() {
        guard startedNamespace == nil, current != nil else { return }
        startedNamespace = store.namespace

        if let checkpoint = store.resumePoint(for: routine) {
            index = checkpoint.index
            completedMoveIndices = (checkpoint.completedMoveIndices ?? []).intersection(routine.prescriptions.indices)
            restoredSession = true
            let checkpointPhase: FacialSessionPhase
            if checkpoint.needsReview == true {
                checkpointPhase = .review
            } else if checkpoint.isResting, phaseCanResumeRest {
                checkpointPhase = .rest
            } else {
                checkpointPhase = .exercise
            }
            enter(checkpointPhase, seconds: checkpoint.elapsedSeconds, running: false, persist: false)
        } else {
            enter(.ready, running: scenePhase == .active && !voiceOverEnabled)
        }
    }

    private var phaseCanResumeRest: Bool {
        (current?.restSeconds ?? 0) > 0 && next != nil
    }

    private func restart() {
        guard store.namespace == startedNamespace else { return }
        if store.resumePoint(for: routine) != nil { store.clearResume() }
        restoredSession = false
        completedMoveIndices = []
        enter(.ready, at: 0, running: false, persist: false)
    }

    private func close() {
        pause()
        dismiss()
    }

    private func keepDisplayAwake(_ running: Bool) {
        if running, previousIdleTimerDisabled == nil {
            previousIdleTimerDisabled = UIApplication.shared.isIdleTimerDisabled
            UIApplication.shared.isIdleTimerDisabled = true
        } else if !running, let previousIdleTimerDisabled {
            UIApplication.shared.isIdleTimerDisabled = previousIdleTimerDisabled
            self.previousIdleTimerDisabled = nil
        }
    }

    private func pause() {
        guard phase.isTimed else { return }
        clock.pause()
        updateElapsed(from: clock.seconds(at: .now))
        speech.stop()
        saveCheckpoint()
    }

    private func resume() {
        guard phase.isTimed, !clock.isRunning, scenePhase == .active, store.namespace == startedNamespace else { return }
        restoredSession = false
        clock.run()
        announceCueIfNeeded(force: true)
    }

    private func startNow() {
        guard phase == .ready, scenePhase == .active, store.namespace == startedNamespace else { return }
        restoredSession = false
        enter(.exercise, running: true)
    }

    private func enter(
        _ newPhase: FacialSessionPhase,
        at newIndex: Int? = nil,
        seconds: Int = 0,
        running: Bool,
        persist: Bool = true
    ) {
        withAnimation(reduceMotion ? nil : AIscendTheme.Motion.soft) {
            if let newIndex { index = newIndex }
            phase = newPhase
            elapsed = min(max(seconds, 0), phaseDuration)
        }
        clock.reset(to: Double(elapsed), running: running && newPhase.isTimed)
        lastCountdownPulse = nil
        lastSpokenCue = nil
        repLabel = ""
        updateElapsed(from: Double(elapsed))
        speech.stop()
        if clock.isRunning { announceCueIfNeeded() }
        if persist { saveCheckpoint() }
    }

    private func saveCheckpoint() {
        guard store.namespace == startedNamespace, let current else { return }
        guard phase.isTimed || phase == .review else { return }

        let seconds: Int
        switch phase {
        case .review: seconds = max(current.durationSeconds, 0)
        case .ready: seconds = 0
        default: seconds = elapsed
        }
        guard index > 0 || phase == .rest || phase == .review || seconds > 0 || !completedMoveIndices.isEmpty else { return }

        let prior = store.resumePoint(for: routine)
        guard prior?.index != index
            || prior?.elapsedSeconds != seconds
            || prior?.isResting != (phase == .rest)
            || prior?.completedMoveIndices != completedMoveIndices
            || prior?.needsReview != (phase == .review) else { return }

        store.saveResume(FacialSessionResume(
            routineID: routine.id,
            index: index,
            isResting: phase == .rest,
            elapsedSeconds: seconds,
            savedAt: .now,
            completedMoveIndices: completedMoveIndices,
            needsReview: phase == .review
        ))
    }

    private func tick(_ now: Date) {
        guard scenePhase == .active, store.namespace == startedNamespace, clock.isRunning, phase.isTimed, current != nil else { return }
        let seconds = clock.seconds(at: now)
        if seconds >= Double(phaseDuration) {
            advance(timerFinished: true)
            return
        }

        updateElapsed(from: seconds)
        if (1...3).contains(remainingSeconds), lastCountdownPulse != remainingSeconds {
            lastCountdownPulse = remainingSeconds
            AIscendHaptics.selectionHapticOnly()
        }
        announceCueIfNeeded()
    }

    private func updateElapsed(from seconds: Double) {
        let whole = Int(min(max(seconds, 0), Double(phaseDuration)))
        if elapsed != whole { elapsed = whole }
        if phase == .exercise, let rhythm {
            let label = rhythm.counterLabel(at: seconds)
            if repLabel != label { repLabel = label }
        }
    }

    private func skip() {
        restoredSession = false
        let timerFinished = clock.isRunning && clock.seconds(at: .now) >= Double(phaseDuration)
        advance(timerFinished: timerFinished)
    }

    private func advance(timerFinished: Bool) {
        guard let current, phase.isTimed, store.namespace == startedNamespace else { return }
        let running = clock.isRunning
        if phase == .ready {
            enter(.exercise, running: running)
            return
        }

        if phase == .exercise {
            if timerFinished, current.durationSeconds > 0 {
                completedMoveIndices.insert(index)
            }

            // A move reached through review can be the last unfinished move even
            // when it isn't the last item in the routine.
            if unfinishedMoves.isEmpty {
                recordCompletion()
                return
            }

            if timerFinished, phaseCanResumeRest {
                enter(.rest, running: running)
                return
            }
        }

        if let nextIndex {
            let nextPhase: FacialSessionPhase = phase == .exercise ? .ready : .exercise
            enter(nextPhase, at: nextIndex, running: running && (nextPhase != .ready || !voiceOverEnabled))
        } else {
            enter(.review, running: false)
        }
    }

    private func goBack() {
        guard phase == .exercise || phase == .rest else { return }
        restoredSession = false
        let previous = phase == .rest ? index : max(0, index - 1)
        AIscendHaptics.selectionHapticOnly()
        enter(.exercise, at: previous, running: clock.isRunning)
    }

    private func recordCompletion() {
        guard phase == .exercise, store.namespace == startedNamespace else { return }
        enter(.feedback, running: false, persist: false)

        if let onCompleted {
            completionID = onCompleted(routine)
        } else {
            completionID = store.recordCompletion(routine: routine)
        }
        AIscendHaptics.successHapticOnly()
    }

    private func submitFeedback() {
        guard phase == .feedback, store.namespace == startedNamespace, let completionID else { return }
        store.saveFeedback(feedback.sessionFeedback(routineID: routine.id), completionID: completionID)
        finish()
    }

    private func finish() {
        guard phase == .feedback else { return }
        enter(.complete, running: false, persist: false)
    }

    private func toggleSpokenCues() {
        spokenCues.toggle()
        if spokenCues, clock.isRunning {
            announceCueIfNeeded(force: true)
        } else {
            speech.stop()
        }
    }

    private func announceCueIfNeeded(force: Bool = false) {
        guard spokenCues, clock.isRunning, let current else { return }

        let timing: FacialVoiceCueTiming
        let text: String
        switch phase {
        case .ready:
            timing = .transition
            text = "Get ready for \(current.exercise.name)."
        case .rest:
            timing = .rest
            text = "Rest. \(next.map { "Up next, \($0.exercise.name)." } ?? "")"
        case .exercise:
            if phaseDuration >= 25, remainingSeconds <= 10 {
                timing = .finalTen
                text = "Ten seconds left."
            } else if phaseDuration >= 18, elapsed >= phaseDuration / 2 {
                timing = .midpoint
                text = current.exercise.breathingCue
            } else {
                timing = .intro
                text = "\(current.exercise.name). \(current.coachingCue)"
            }
        case .review, .feedback, .complete:
            return
        }

        guard force || lastSpokenCue != timing else { return }
        lastSpokenCue = timing
        speech.speak(text)
    }
}

private enum FacialSessionPhase: Hashable {
    case ready
    case exercise
    case rest
    case review
    case feedback
    case complete

    var isTimed: Bool {
        self == .ready || self == .exercise || self == .rest
    }
}

private struct FacialSessionRatings {
    var difficulty = 3.0
    var soreness = 2.0
    var enjoyment = 4.0
    var energy = 3.0
    var tension = 2.0
    var fatigue = 2.0
    var adherence = 5.0

    func sessionFeedback(routineID: UUID) -> SessionFeedback {
        SessionFeedback(
            routineID: routineID,
            difficulty: Int(difficulty),
            soreness: Int(soreness),
            enjoyment: Int(enjoyment),
            tensionLevel: Int(tension),
            fatigue: Int(fatigue),
            energy: Int(energy),
            adherence: Int(adherence)
        )
    }
}

private struct FacialRatingControl: View {
    let title: String
    @Binding var value: Double
    let low: String
    let high: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                Spacer(minLength: 8)
                Text("\(Int(value))/5")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    .accessibilityHidden(true)
            }
            .accessibilityHidden(true)

            Slider(value: $value, in: 1...5, step: 1) {
                Text(title)
            }
            .tint(AIscendTheme.Colors.accentGlow)
            .accessibilityValue("\(Int(value)) out of 5")

            HStack {
                Text(low)
                Spacer()
                Text(high)
            }
            .font(.subheadline)
            .foregroundStyle(AIscendTheme.Colors.textSecondary)
            .accessibilityHidden(true)
        }
        .padding(14)
        .aiscendPanel(.standard)
    }
}

private final class FacialSessionSpeech: ObservableObject {
    private var synthesizer: AVSpeechSynthesizer?

    func speak(_ text: String) {
        stop()
        let synthesizer = self.synthesizer ?? AVSpeechSynthesizer()
        synthesizer.usesApplicationAudioSession = false
        self.synthesizer = synthesizer
        let utterance = AVSpeechUtterance(string: text)
        let language = AVSpeechSynthesisVoice.currentLanguageCode()
        utterance.voice = AVSpeechSynthesisVoice(language: language.hasPrefix("en") ? language : "en-GB")
        synthesizer.speak(utterance)
    }

    func stop() {
        if let synthesizer, synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
    }
}

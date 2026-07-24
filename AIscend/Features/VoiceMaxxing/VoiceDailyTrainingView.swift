import SwiftUI

struct VoiceDailyTrainingSessionView: View {
    private enum Phase: Equatable { case checkin, recovery, exercise(Int), practice, reflection, completed }

    let userId: String
    let requestedMinutes: Int
    @ObservedObject var store: VoiceSessionStore
    let onClose: () -> Void

    @State private var phase: Phase = .checkin
    @State private var plan: VoiceDailyTrainingPlan?
    @State private var trainingSessionId = UUID().uuidString
    @State private var startedAt = Date()
    @State private var completedExerciseIds: [String] = []
    @State private var accumulatedDuration: Double = 0
    @State private var practiceRecordingSessionId: String?
    @State private var hasThroatPain = false
    @State private var isUnusuallyHoarse = false
    @State private var speakingFeelsEffortful = false
    @State private var trainedHeavilyYesterday = false
    @State private var remainingSeconds = 0
    @State private var allocatedSeconds = 0
    @State private var timerIsRunning = false
    @State private var repetition = 0
    @State private var effortScore = 1
    @State private var confirmsStop = false
    @State private var showsPracticeRecording = false
    @State private var comfortScore = 3
    @State private var feltThroatTension = false
    @State private var experiencedPain = false
    @State private var becameHoarse = false
    @State private var difficultyScore = 2
    @State private var wouldRepeat = true
    @State private var isSaving = false

    var body: some View {
        VoiceScrollScreen(title: title, subtitle: subtitle, onBack: back) {
            progressHeader
            switch phase {
            case .checkin: safetyCheckin
            case .recovery: recoveryRecommendation
            case .exercise(let index): exerciseStep(index)
            case .practice: practiceStep
            case .reflection: reflectionStep
            case .completed: completionStep
            }
        }
        .confirmationDialog("Stop this training session?", isPresented: $confirmsStop, titleVisibility: .visible) {
            Button("Stop and reflect", role: .destructive) { stopCurrentExercise() }
            Button("Keep session paused", role: .cancel) { timerIsRunning = false }
        } message: { Text("You never need to continue through discomfort. Completed work will be retained.") }
        .sheet(isPresented: $showsPracticeRecording) {
            NavigationStack {
                VoiceRecordingView(
                    userId: userId,
                    recordingType: .standardPhrase,
                    prompt: .standard,
                    store: store,
                    onStartExercise: nil,
                    onSessionSaved: { session in
                        practiceRecordingSessionId = session.id
                        showsPracticeRecording = false
                        phase = .reflection
                    }
                )
            }.preferredColorScheme(.dark)
        }
        .task(id: timerIsRunning) {
            while timerIsRunning && remainingSeconds > 0 {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, timerIsRunning else { return }
                remainingSeconds -= 1
            }
            if remainingSeconds == 0 && timerIsRunning {
                timerIsRunning = false
                if store.settings.hapticsEnabled { AIscendHaptics.success() }
            }
        }
    }

    private var progressHeader: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack { Text(stepLabel).aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.accentMint); Spacer(); Text("Target \(plan?.targetMinutes ?? requestedMinutes) min").aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted) }
            SwiftUI.ProgressView(value: progress).tint(AIscendTheme.Colors.accentMint)
        }.padding(AIscendTheme.Spacing.mediumLarge).aiscendPanel(.muted).accessibilityElement(children: .combine)
    }

    private var safetyCheckin: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            VStack(alignment: .leading, spacing: 8) {
                Label("Safety check-in", systemImage: "shield.checkered").font(AIscendTheme.Typography.sectionTitle).foregroundStyle(AIscendTheme.Colors.accentMint)
                Text("Answer based on how speaking feels right now. A recovery recommendation replaces training when symptoms make practice inappropriate.")
                    .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
            }.padding(AIscendTheme.Spacing.large).aiscendPanel(.hero)
            VStack(spacing: 0) {
                safetyToggle("Do you currently have throat pain?", isOn: $hasThroatPain)
                Divider().overlay(AIscendTheme.Colors.borderSubtle)
                safetyToggle("Are you unusually hoarse?", isOn: $isUnusuallyHoarse)
                Divider().overlay(AIscendTheme.Colors.borderSubtle)
                safetyToggle("Does speaking feel effortful today?", isOn: $speakingFeelsEffortful)
                Divider().overlay(AIscendTheme.Colors.borderSubtle)
                safetyToggle("Did you train your voice heavily yesterday?", isOn: $trainedHeavilyYesterday)
            }.padding(.horizontal, AIscendTheme.Spacing.large).aiscendPanel(.standard).tint(AIscendTheme.Colors.accentMint)
            if currentCheckin.requiresRecovery {
                Label("Your answers indicate that training should stop today. Continue to see a recovery recommendation.", systemImage: "hand.raised.fill")
                    .font(AIscendTheme.Typography.body).foregroundStyle(AIscendTheme.Colors.warning)
                    .padding(AIscendTheme.Spacing.mediumLarge).aiscendPanel(.muted).accessibilityAddTraits(.isStaticText)
            } else if trainedHeavilyYesterday {
                Label("Today’s plan will be shortened and kept gentle.", systemImage: "tortoise.fill")
                    .font(AIscendTheme.Typography.body).foregroundStyle(AIscendTheme.Colors.textSecondary)
            }
            Button { Task { await beginSession() } } label: {
                AIscendButtonLabel(title: currentCheckin.requiresRecovery ? "View Recovery Recommendation" : "Build Today’s Session", leadingSymbol: currentCheckin.requiresRecovery ? "heart.text.clipboard" : "arrow.right")
            }.buttonStyle(AIscendButtonStyle(variant: .primary))
        }
    }

    private func safetyToggle(_ title: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) { Text(title).aiscendTextStyle(.body, color: AIscendTheme.Colors.textPrimary).fixedSize(horizontal: false, vertical: true) }
            .padding(.vertical, 16).accessibilityHint("Turn on if yes")
    }

    private var recoveryRecommendation: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            VStack(spacing: 14) {
                Image(systemName: "heart.text.clipboard.fill").font(.system(size: 42)).foregroundStyle(AIscendTheme.Colors.warning)
                Text("Make today a recovery day").aiscendTextStyle(.screenTitle).multilineTextAlignment(.center)
                Text("Skip voice exercises and use your normal comfortable speaking voice. Rest, hydrate normally, and avoid repeated testing of low or high notes.")
                    .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary).multilineTextAlignment(.center)
            }.frame(maxWidth: .infinity).padding(AIscendTheme.Spacing.large).aiscendPanel(.hero)
            VStack(alignment: .leading, spacing: 12) {
                Label("Do not train through pain or difficulty speaking", systemImage: "hand.raised.fill").font(AIscendTheme.Typography.cardTitle).foregroundStyle(AIscendTheme.Colors.warning)
                Text("If pain, hoarseness, loss of voice, or effortful speaking persists, arrange an assessment with a qualified speech-language pathologist or clinician. This is not a diagnosis.")
                    .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
            }.padding(AIscendTheme.Spacing.large).aiscendPanel(.standard)
            Button(action: onClose) { AIscendButtonLabel(title: "Finish Recovery Check-in", leadingSymbol: "checkmark") }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
        }
    }

    private func exerciseStep(_ index: Int) -> some View {
        guard let plan, plan.exerciseIds.indices.contains(index), let exercise = VoiceExercise.exercise(for: plan.exerciseIds[index]) else {
            return AnyView(Text("This exercise is unavailable.").aiscendTextStyle(.body, color: AIscendTheme.Colors.warning))
        }
        let isWarmup = index == 0
        return AnyView(VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            VStack(spacing: 13) {
                Label(isWarmup ? "Warm-up" : "Exercise \(index) of \(plan.mainExerciseIds.count)", systemImage: exercise.symbol)
                    .font(AIscendTheme.Typography.cardTitle).foregroundStyle(AIscendTheme.Colors.accentMint)
                Text(exercise.title).aiscendTextStyle(.sectionTitle).multilineTextAlignment(.center)
                Text(timerText).font(.system(.largeTitle, design: .rounded, weight: .bold)).monospacedDigit().accessibilityLabel("\(remainingSeconds) seconds remaining")
                SwiftUI.ProgressView(value: Double(allocatedSeconds - remainingSeconds), total: Double(max(allocatedSeconds, 1))).tint(AIscendTheme.Colors.accentMint)
                HStack(spacing: 12) {
                    Button { toggleTimer() } label: { Label(timerIsRunning ? "Pause" : remainingSeconds == 0 ? "Restart" : "Start", systemImage: timerIsRunning ? "pause.fill" : "play.fill").frame(maxWidth: .infinity, minHeight: 48) }
                        .buttonStyle(.borderedProminent).tint(AIscendTheme.Colors.accentMint).foregroundStyle(Color.black)
                    Button { timerIsRunning = false; confirmsStop = true } label: { Label("Stop", systemImage: "stop.fill").frame(maxWidth: .infinity, minHeight: 48) }
                        .buttonStyle(.bordered).tint(AIscendTheme.Colors.warning)
                }
            }.padding(AIscendTheme.Spacing.large).aiscendPanel(.hero)

            VStack(alignment: .leading, spacing: 10) {
                Text("Goal").aiscendTextStyle(.cardTitle)
                Text(exercise.goal).aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                Text("Demonstration text").aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.accentMint).padding(.top, 4)
                Text(exercise.audioPromptText).aiscendTextStyle(.body, color: AIscendTheme.Colors.textPrimary)
            }.padding(AIscendTheme.Spacing.large).aiscendPanel(.standard)

            VStack(alignment: .leading, spacing: 14) {
                Text("Repetitions").aiscendTextStyle(.cardTitle)
                HStack {
                    Button { repetition = max(0, repetition - 1) } label: { Image(systemName: "minus").frame(width: 44, height: 44) }.buttonStyle(.bordered).accessibilityLabel("Decrease repetition count")
                    Spacer()
                    Text("\(repetition) / \(exercise.repetitions)").font(.title3.bold()).monospacedDigit().accessibilityLabel("\(repetition) of \(exercise.repetitions) repetitions")
                    Spacer()
                    Button { repetition = min(exercise.repetitions, repetition + 1) } label: { Image(systemName: "plus").frame(width: 44, height: 44) }.buttonStyle(.bordered).accessibilityLabel("Increase repetition count")
                }.tint(AIscendTheme.Colors.accentMint)
                Text("Effort right now").aiscendTextStyle(.cardTitle)
                effortPicker
                if effortScore >= 4 {
                    Label(effortScore == 5 ? "Stop this exercise. High effort is a reason to rest, not push harder." : "Pause and reduce intensity. Continue only if speaking returns to easy and comfortable.", systemImage: "exclamationmark.triangle.fill")
                        .font(AIscendTheme.Typography.caption).foregroundStyle(AIscendTheme.Colors.warning)
                }
            }.padding(AIscendTheme.Spacing.large).aiscendPanel(.standard)

            VStack(alignment: .leading, spacing: 13) {
                Text("Written instructions").aiscendTextStyle(.sectionTitle)
                ForEach(Array(exercise.instructions.enumerated()), id: \.offset) { number, instruction in
                    HStack(alignment: .top, spacing: 10) {
                        Text("\(number + 1)").font(.caption.bold()).foregroundStyle(Color.black).frame(width: 24, height: 24).background(Circle().fill(AIscendTheme.Colors.accentMint))
                        Text(instruction).aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                    }
                }
            }.padding(AIscendTheme.Spacing.large).aiscendPanel(.standard)

            Label("Stop for pain, increasing hoarseness, loss of voice, dizziness, or throat pressure. Never continue through symptoms.", systemImage: "shield.fill")
                .font(AIscendTheme.Typography.caption).foregroundStyle(AIscendTheme.Colors.warning).padding(AIscendTheme.Spacing.mediumLarge).aiscendPanel(.muted)
            HStack(spacing: 12) {
                Button("I feel pain", role: .destructive) { Task { await endForSymptoms(pain: true) } }.buttonStyle(.bordered).controlSize(.large)
                Button("Voice is hoarse", role: .destructive) { Task { await endForSymptoms(pain: false) } }.buttonStyle(.bordered).controlSize(.large)
            }
            Button { Task { await finishExercise(index, exercise: exercise) } } label: {
                AIscendButtonLabel(title: index == plan.exerciseIds.count - 1 ? "Continue to Practice Recording" : "Complete and Continue", leadingSymbol: "checkmark")
            }.buttonStyle(AIscendButtonStyle(variant: .primary)).disabled(effortScore >= 5)
        })
    }

    private var effortPicker: some View {
        HStack(spacing: 8) {
            ForEach(1...5, id: \.self) { value in
                Button("\(value)") { effortScore = value }
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(Circle().fill(effortScore == value ? AIscendTheme.Colors.accentMint : AIscendTheme.Colors.surfaceHighlight))
                    .foregroundStyle(effortScore == value ? Color.black : AIscendTheme.Colors.textPrimary)
                    .buttonStyle(.plain).accessibilityLabel("Effort \(value) out of 5")
                    .accessibilityAddTraits(effortScore == value ? .isSelected : [])
            }
        }
    }

    private var practiceStep: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            VStack(spacing: 14) {
                Image(systemName: "mic.and.signal.meter.fill").font(.system(size: 42)).foregroundStyle(AIscendTheme.Colors.accentMint)
                Text("Practice recording").aiscendTextStyle(.screenTitle)
                Text("Use the standard phrase in your natural, comfortable voice. The same prompt makes this session easier to compare over time.")
                    .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary).multilineTextAlignment(.center)
            }.frame(maxWidth: .infinity).padding(AIscendTheme.Spacing.large).aiscendPanel(.hero)
            Text(VoicePrompt.standard.text).font(.title3.weight(.semibold)).foregroundStyle(AIscendTheme.Colors.textPrimary).padding(AIscendTheme.Spacing.large).aiscendPanel(.standard)
            Button { showsPracticeRecording = true } label: { AIscendButtonLabel(title: practiceRecordingSessionId == nil ? "Record and Analyse" : "Recording Saved", leadingSymbol: practiceRecordingSessionId == nil ? "mic.fill" : "checkmark") }
                .buttonStyle(AIscendButtonStyle(variant: .primary)).disabled(practiceRecordingSessionId != nil)
            Button("End session without a recording") { phase = .reflection }
                .buttonStyle(AIscendButtonStyle(variant: .ghost))
                .accessibilityHint("Continues to reflection without acoustic analysis")
        }
    }

    private var reflectionStep: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Session reflection").aiscendTextStyle(.sectionTitle)
                Text("Your answers make future sessions gentler when this one felt difficult or uncomfortable.").aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
            }.padding(AIscendTheme.Spacing.large).aiscendPanel(.hero)
            VStack(alignment: .leading, spacing: 18) {
                scorePicker("How comfortable did your voice feel?", selection: $comfortScore, lowLabel: "Uncomfortable", highLabel: "Comfortable")
                Toggle("I felt throat tension", isOn: $feltThroatTension)
                Toggle("I experienced pain", isOn: $experiencedPain)
                Toggle("My voice became hoarse", isOn: $becameHoarse)
                scorePicker("How difficult was the session?", selection: $difficultyScore, lowLabel: "Easy", highLabel: "Difficult")
                Toggle("I would repeat this session", isOn: $wouldRepeat)
            }.tint(AIscendTheme.Colors.accentMint).padding(AIscendTheme.Spacing.large).aiscendPanel(.standard)
            if experiencedPain || becameHoarse {
                Label("Stop training for today. Persistent pain, hoarseness, or loss of voice should be assessed by a qualified clinician.", systemImage: "hand.raised.fill")
                    .font(AIscendTheme.Typography.body).foregroundStyle(AIscendTheme.Colors.warning).padding(AIscendTheme.Spacing.mediumLarge).aiscendPanel(.muted)
            }
            Button { Task { await completeSession() } } label: { AIscendButtonLabel(title: "Complete Session", leadingSymbol: "checkmark.circle.fill") }
                .buttonStyle(AIscendButtonStyle(variant: .primary)).disabled(isSaving)
        }
    }

    private func scorePicker(_ title: String, selection: Binding<Int>, lowLabel: String, highLabel: String) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(title).aiscendTextStyle(.cardTitle)
            HStack(spacing: 8) {
                ForEach(1...5, id: \.self) { value in
                    Button("\(value)") { selection.wrappedValue = value }
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(Circle().fill(selection.wrappedValue == value ? AIscendTheme.Colors.accentMint : AIscendTheme.Colors.surfaceHighlight))
                        .foregroundStyle(selection.wrappedValue == value ? Color.black : AIscendTheme.Colors.textPrimary).buttonStyle(.plain)
                        .accessibilityLabel("\(title), \(value) out of 5").accessibilityAddTraits(selection.wrappedValue == value ? .isSelected : [])
                }
            }
            HStack { Text(lowLabel); Spacer(); Text(highLabel) }.aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
        }
    }

    private var completionStep: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            VStack(spacing: 14) {
                Image(systemName: "checkmark.seal.fill").font(.system(size: 48)).foregroundStyle(AIscendTheme.Colors.accentMint)
                Text("Session complete").aiscendTextStyle(.screenTitle)
                Text("You completed \(completedExerciseIds.count) of \(plan?.exerciseIds.count ?? 0) planned exercises in \(Int(accumulatedDuration / 60)) minutes.")
                    .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary).multilineTextAlignment(.center)
            }.frame(maxWidth: .infinity).padding(AIscendTheme.Spacing.large).aiscendPanel(.hero)
            if latestReflection.requiresGentlerNextSession {
                Label("Your next recommendation will be shorter and gentler based on this reflection.", systemImage: "tortoise.fill")
                    .font(AIscendTheme.Typography.body).foregroundStyle(AIscendTheme.Colors.warning).padding(AIscendTheme.Spacing.mediumLarge).aiscendPanel(.muted)
            }
            Text("Rest is part of training. Do not add extra pitch work today if your voice feels tired or less stable.")
                .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary).padding(AIscendTheme.Spacing.large).aiscendPanel(.standard)
            Button(action: onClose) { AIscendButtonLabel(title: "Return to Training", leadingSymbol: "arrow.left") }.buttonStyle(AIscendButtonStyle(variant: .primary))
        }
    }

    private func beginSession() async {
        startedAt = .now
        if currentCheckin.requiresRecovery {
            let session = VoiceTrainingSession(id: trainingSessionId, startedAt: startedAt, completedAt: .now,
                plannedExerciseIds: [], completedExerciseIds: [], totalDurationSeconds: 0,
                preSessionCheckin: currentCheckin, postSessionCheckin: nil, practiceRecordingSessionId: nil)
            await store.saveTrainingSession(session)
            phase = .recovery
            return
        }
        let nextPlan = VoiceDailyTrainingPlanner.make(requestedMinutes: requestedMinutes, profile: store.goalProfile,
            weeklyPlan: store.weeklyPlan, recentSessions: store.trainingSessions, checkin: currentCheckin)
        plan = nextPlan
        await persistInProgress()
        prepareExercise(index: 0)
    }

    private func prepareExercise(index: Int) {
        guard let plan, plan.exerciseIds.indices.contains(index), let exercise = VoiceExercise.exercise(for: plan.exerciseIds[index]) else { phase = .practice; return }
        allocatedSeconds = VoiceDailyTrainingPlanner.allocationSeconds(for: exercise.id, plan: plan)
        remainingSeconds = allocatedSeconds
        repetition = 0; effortScore = 1; timerIsRunning = false
        phase = .exercise(index)
    }

    private func toggleTimer() {
        if remainingSeconds == 0 { remainingSeconds = allocatedSeconds }
        timerIsRunning.toggle()
    }

    private func finishExercise(_ index: Int, exercise: VoiceExercise) async {
        timerIsRunning = false
        accumulatedDuration += Double(max(0, allocatedSeconds - remainingSeconds))
        if !completedExerciseIds.contains(exercise.id) { completedExerciseIds.append(exercise.id) }
        await persistInProgress()
        if let plan, index + 1 < plan.exerciseIds.count { prepareExercise(index: index + 1) }
        else { phase = .practice }
    }

    private func stopCurrentExercise() {
        timerIsRunning = false
        accumulatedDuration += Double(max(0, allocatedSeconds - remainingSeconds))
        phase = .reflection
    }

    private func endForSymptoms(pain: Bool) async {
        timerIsRunning = false
        accumulatedDuration += Double(max(0, allocatedSeconds - remainingSeconds))
        experiencedPain = pain
        becameHoarse = !pain
        feltThroatTension = pain
        difficultyScore = 5
        wouldRepeat = false
        await completeSession()
        phase = .recovery
    }

    private func persistInProgress() async {
        guard let plan else { return }
        let session = VoiceTrainingSession(id: trainingSessionId, startedAt: startedAt, completedAt: nil,
            plannedExerciseIds: plan.exerciseIds, completedExerciseIds: completedExerciseIds,
            totalDurationSeconds: accumulatedDuration, preSessionCheckin: currentCheckin,
            postSessionCheckin: nil, practiceRecordingSessionId: practiceRecordingSessionId)
        await store.saveTrainingSession(session)
    }

    private func completeSession() async {
        guard let plan else { return }
        isSaving = true
        let session = VoiceTrainingSession(id: trainingSessionId, startedAt: startedAt, completedAt: .now,
            plannedExerciseIds: plan.exerciseIds, completedExerciseIds: completedExerciseIds,
            totalDurationSeconds: accumulatedDuration, preSessionCheckin: currentCheckin,
            postSessionCheckin: latestReflection, practiceRecordingSessionId: practiceRecordingSessionId)
        await store.saveTrainingSession(session)
        isSaving = false
        phase = .completed
        if store.settings.hapticsEnabled { AIscendHaptics.success() }
    }

    private var currentCheckin: VoiceSafetyCheckin {
        VoiceSafetyCheckin(hasThroatPain: hasThroatPain, isUnusuallyHoarse: isUnusuallyHoarse,
            speakingFeelsEffortful: speakingFeelsEffortful, trainedHeavilyYesterday: trainedHeavilyYesterday)
    }
    private var latestReflection: VoiceSessionReflection {
        VoiceSessionReflection(comfortScore: comfortScore, feltThroatTension: feltThroatTension,
            experiencedPain: experiencedPain, becameHoarse: becameHoarse,
            difficultyScore: difficultyScore, wouldRepeat: wouldRepeat)
    }
    private var title: String { phase == .completed ? "Training complete" : phase == .recovery ? "Recovery day" : "Daily voice session" }
    private var subtitle: String? { plan.map { "\($0.targetMinutes)-minute comfort-first plan" } ?? "Safety check, practice, and reflection" }
    private var timerText: String { String(format: "%02d:%02d", remainingSeconds / 60, remainingSeconds % 60) }
    private var stepLabel: String {
        switch phase { case .checkin: "STEP 1 OF 7"; case .recovery: "RECOVERY"; case .exercise(let i): "STEP \(min(i + 2, 4)) OF 7"; case .practice: "STEP 5 OF 7"; case .reflection: "STEP 6 OF 7"; case .completed: "STEP 7 OF 7" }
    }
    private var progress: Double {
        switch phase { case .checkin: 1/7; case .recovery: 1; case .exercise(let i): min(0.25 + Double(i) * 0.12, 0.58); case .practice: 5/7; case .reflection: 6/7; case .completed: 1 }
    }
    private func back() { timerIsRunning = false; if phase == .checkin || phase == .completed || phase == .recovery { onClose() } else { confirmsStop = true } }
}

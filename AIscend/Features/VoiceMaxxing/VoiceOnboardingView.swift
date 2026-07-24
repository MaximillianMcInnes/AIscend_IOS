import SwiftUI

struct VoiceOnboardingView: View {
    private enum Step: Int, CaseIterable { case goals, routine, safety, privacy, baseline, plan }

    @ObservedObject var store: VoiceSessionStore
    @Binding var path: [VoiceMaxxingRoute]
    @ObservedObject var notificationManager: NotificationManager
    let isEditing: Bool
    @Environment(\.dismiss) private var dismiss
    @StateObject private var permissionRecorder = VoiceRecorderService()
    @State private var step: Step
    @State private var goals: Set<VoiceGoal>
    @State private var experience: VoiceTrainingExperience
    @State private var dailyMinutes: Int
    @State private var privacy: VoiceRecordingPrivacyMode
    @State private var remindersEnabled: Bool
    @State private var reminderDate: Date
    @State private var reminderWeekdays: Set<Int>
    @State private var hasPain: Bool
    @State private var hasHoarseness: Bool
    @State private var workedWithCoach: Bool
    @State private var permissionGranted: Bool?
    @State private var isSaving = false

    init(store: VoiceSessionStore, path: Binding<[VoiceMaxxingRoute]>, notificationManager: NotificationManager, isEditing: Bool = false) {
        self.store = store; _path = path; self.notificationManager = notificationManager; self.isEditing = isEditing
        let profile = store.goalProfile
        _step = State(initialValue: isEditing ? .goals : .goals)
        _goals = State(initialValue: Set(profile?.goals ?? []))
        _experience = State(initialValue: profile?.experienceLevel ?? .new)
        _dailyMinutes = State(initialValue: profile?.preferredDailyMinutes ?? 10)
        _privacy = State(initialValue: VoiceRecordingPrivacyMode(rawValue: store.settings.cloudPrivacyMode.rawValue) ?? profile?.saveRecordingPreference ?? .metricsOnly)
        _remindersEnabled = State(initialValue: profile?.remindersEnabled ?? false)
        let schedule = profile?.reminderSchedule
        _reminderWeekdays = State(initialValue: Set(schedule?.weekdays ?? [2, 4, 6]))
        _reminderDate = State(initialValue: Calendar.current.date(from: DateComponents(hour: schedule?.hour ?? 18, minute: schedule?.minute ?? 0)) ?? .now)
        _hasPain = State(initialValue: profile?.hasCurrentThroatPain ?? false)
        _hasHoarseness = State(initialValue: profile?.hasPersistentHoarseness ?? false)
        _workedWithCoach = State(initialValue: profile?.previouslyWorkedWithVoiceCoach ?? false)
    }

    var body: some View {
        ZStack {
            AIscendBackdrop()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    header
                    stepContent
                    footer
                    Text(VoiceSafety.shortDisclaimer).aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                        .multilineTextAlignment(.center).frame(maxWidth: .infinity)
                }
                .frame(maxWidth: 720).padding(AIscendTheme.Spacing.screenInset).padding(.bottom, 50).frame(maxWidth: .infinity)
            }
        }.toolbar(.hidden, for: .navigationBar)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                if step != .goals || isEditing {
                    Button { goBack() } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44).background(Circle().fill(AIscendTheme.Colors.surfaceGlass)) }
                        .buttonStyle(.plain).accessibilityLabel("Back")
                }
                Spacer()
                Text("Step \(step.rawValue + 1) of \(Step.allCases.count)").aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
            }
            SwiftUI.ProgressView(value: Double(step.rawValue + 1), total: Double(Step.allCases.count)).tint(AIscendTheme.Colors.accentMint)
            Text(stepTitle).aiscendTextStyle(.screenTitle)
            Text(stepSubtitle).aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
        }
    }

    @ViewBuilder private var stepContent: some View {
        switch step {
        case .goals: goalsStep
        case .routine: routineStep
        case .safety: safetyStep
        case .privacy: privacyStep
        case .baseline: baselineStep
        case .plan: planStep
        }
    }

    private var goalsStep: some View {
        VStack(spacing: 10) {
            ForEach(VoiceGoal.allCases) { goal in
                selectionButton(title: goal.title, detail: goal == .slightlyDeeper ? "A comfort-first perception goal—not a target frequency." : nil,
                    symbol: goal.symbol, selected: goals.contains(goal)) { toggle(goal) }
            }
        }
    }

    private var routineStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Experience").aiscendTextStyle(.sectionTitle)
            ForEach(VoiceTrainingExperience.allCases) { item in
                selectionButton(title: item.title, detail: nil, symbol: "person.wave.2", selected: experience == item) { experience = item }
            }
            Text("Typical daily training time").aiscendTextStyle(.sectionTitle).padding(.top, 4)
            HStack(spacing: 8) {
                ForEach([5, 10, 15, 20], id: \.self) { minutes in
                    Button("\(minutes) min") { dailyMinutes = minutes }
                        .buttonStyle(.plain).frame(maxWidth: .infinity, minHeight: 44)
                        .background(RoundedRectangle(cornerRadius: 14).fill(dailyMinutes == minutes ? AIscendTheme.Colors.accentMint.opacity(0.2) : AIscendTheme.Colors.surfaceHighlight))
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(dailyMinutes == minutes ? AIscendTheme.Colors.accentMint : AIscendTheme.Colors.borderSubtle))
                }
            }
            Toggle("I have previously worked with a voice coach", isOn: $workedWithCoach)
                .tint(AIscendTheme.Colors.accentMint).padding().aiscendPanel(.standard)
        }
    }

    private var safetyStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            safetyToggle("I currently have throat pain", isOn: $hasPain)
            safetyToggle("I currently have persistent hoarseness", isOn: $hasHoarseness)
            if hasPain || hasHoarseness {
                Label("Voice training will be placed on hold. Rest your voice and do not attempt pitch-lowering exercises. If symptoms persist, seek assessment from a qualified speech-language pathologist or clinician.", systemImage: "exclamationmark.shield.fill")
                    .font(AIscendTheme.Typography.body).foregroundStyle(AIscendTheme.Colors.warning)
                    .padding(AIscendTheme.Spacing.large).aiscendPanel(.muted)
            } else {
                Label("You can update this at any time. Stop training if pain, persistent hoarseness, or loss of voice develops.", systemImage: "shield.checkered")
                    .font(AIscendTheme.Typography.body).foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .padding(AIscendTheme.Spacing.large).aiscendPanel(.muted)
            }
        }
    }

    private var privacyStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Recording privacy").aiscendTextStyle(.sectionTitle)
            ForEach(VoiceRecordingPrivacyMode.allCases) { mode in
                selectionButton(title: mode.title, detail: mode.detail, symbol: "lock.shield", selected: privacy == mode) { privacy = mode }
            }
            Toggle("Training reminders", isOn: $remindersEnabled).tint(AIscendTheme.Colors.accentMint)
                .padding().aiscendPanel(.standard).padding(.top, 4)
            if remindersEnabled {
                Text("Preferred days").aiscendTextStyle(.cardTitle)
                HStack(spacing: 6) {
                    ForEach(1...7, id: \.self) { weekday in
                        Button(shortWeekday(weekday)) { toggleWeekday(weekday) }
                            .buttonStyle(.plain).frame(maxWidth: .infinity, minHeight: 44)
                            .background(Circle().fill(reminderWeekdays.contains(weekday) ? AIscendTheme.Colors.accentMint.opacity(0.22) : AIscendTheme.Colors.surfaceHighlight))
                            .overlay(Circle().stroke(reminderWeekdays.contains(weekday) ? AIscendTheme.Colors.accentMint : AIscendTheme.Colors.borderSubtle))
                            .accessibilityLabel(weekdayName(weekday)).accessibilityAddTraits(reminderWeekdays.contains(weekday) ? .isSelected : [])
                    }
                }
                DatePicker("Reminder time", selection: $reminderDate, displayedComponents: .hourAndMinute)
                    .datePickerStyle(.compact).padding().aiscendPanel(.standard)
            }
        }
    }

    private var baselineStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            if hasPain || hasHoarseness {
                Label("Do not record a baseline while your voice is painful or persistently hoarse. Your plan will begin with rest, and you can return for a baseline when comfortable.", systemImage: "pause.circle.fill")
                    .font(AIscendTheme.Typography.body).foregroundStyle(AIscendTheme.Colors.warning)
                    .padding(AIscendTheme.Spacing.large).aiscendPanel(.hero)
            } else {
            Label("Use your natural, comfortable voice. The baseline is a comparison point—not a target and not a test.", systemImage: "waveform.badge.mic")
                .font(AIscendTheme.Typography.body).foregroundStyle(AIscendTheme.Colors.textSecondary)
                .padding(AIscendTheme.Spacing.large).aiscendPanel(.hero)
            Button { Task { permissionGranted = await permissionRecorder.requestPermission() } } label: {
                AIscendButtonLabel(title: permissionTitle, leadingSymbol: permissionGranted == true ? "checkmark.circle.fill" : "mic.badge.plus")
            }.buttonStyle(AIscendButtonStyle(variant: permissionGranted == true ? .secondary : .primary))
            protocolRow(title: "1. Standard phrase", detail: "A consistent phrase for future comparisons.", session: baselinePhraseSession) {
                path.append(.record(.baseline, VoicePrompt.baseline.id))
            }
            protocolRow(title: "2. Natural free speech", detail: "Speak naturally about your day for 20–30 seconds.", session: freeSpeechSession) {
                path.append(.record(.freeSpeech, VoicePrompt.freeSpeech.id))
            }
            protocolRow(title: "3. Sustained ‘ah’ (optional)", detail: "About five comfortable seconds. Skip if it feels unnecessary.", session: vowelSession) {
                path.append(.record(.sustainedVowel, VoicePrompt.sustainedVowel.id))
            }
            if baselineRequirementsMet {
                Label(checkinComplete ? "Baseline recordings and comfort check-in complete." : "Recordings complete. Add the optional comfort score during a recording when practical.", systemImage: checkinComplete ? "checkmark.seal.fill" : "info.circle")
                    .font(AIscendTheme.Typography.caption).foregroundStyle(checkinComplete ? AIscendTheme.Colors.success : AIscendTheme.Colors.textSecondary)
                    .padding().aiscendPanel(.muted)
            }
            }
        }
    }

    private var planStep: some View {
        let plan = generatedPlan
        return VStack(alignment: .leading, spacing: 14) {
            if plan.safetyHold {
                Label("Training paused for now", systemImage: "pause.circle.fill").font(AIscendTheme.Typography.sectionTitle).foregroundStyle(AIscendTheme.Colors.warning)
                Text("Your week is set to rest days because you reported pain or persistent hoarseness. This is not a diagnosis. Resume only when comfortable, and seek professional assessment if symptoms persist.").aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
            } else {
                Text("Week 1 · \(plan.dailyTargetMinutes) minutes on training days").aiscendTextStyle(.sectionTitle)
                Text("Built from your selected goals and experience. Rest days are deliberate.").aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
            }
            ForEach(plan.sessions) { day in
                HStack(alignment: .top, spacing: 12) {
                    Text("\(day.day)").font(.system(size: 14, weight: .bold)).frame(width: 32, height: 32).background(Circle().fill(AIscendTheme.Colors.accentMint.opacity(0.14)))
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Day \(day.day)").aiscendTextStyle(.cardTitle)
                        if day.isRestDay { Text("Rest day").aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted) }
                        else { ForEach(day.exerciseIds, id: \.self) { Text("• \(VoiceExercise.exercise(for: $0)?.title ?? $0)").aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary) } }
                    }
                }.padding().aiscendPanel(.standard)
            }
        }
    }

    private var footer: some View {
        VStack(spacing: 10) {
            Button { advance() } label: {
                if isSaving { HStack { SwiftUI.ProgressView(); Text("Saving…") }.frame(maxWidth: .infinity, minHeight: 48) }
                else { AIscendButtonLabel(title: step == .plan ? (isEditing ? "Save plan" : "Open VoiceMaxxing") : "Continue", leadingSymbol: step == .plan ? "checkmark" : "arrow.right") }
            }.buttonStyle(AIscendButtonStyle(variant: .primary)).disabled(!canContinue || isSaving)
            if step == .baseline && vowelSession == nil && !hasPain && !hasHoarseness { Button("Skip optional vowel") { if baselineRequirementsMet { step = .plan } }.buttonStyle(.plain).foregroundStyle(AIscendTheme.Colors.textSecondary).disabled(!baselineRequirementsMet) }
        }
    }

    private func selectionButton(title: String, detail: String?, symbol: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: symbol).foregroundStyle(AIscendTheme.Colors.accentMint).frame(width: 28)
                VStack(alignment: .leading, spacing: 3) { Text(title).aiscendTextStyle(.body, color: AIscendTheme.Colors.textPrimary); if let detail { Text(detail).aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted) } }
                Spacer(); Image(systemName: selected ? "checkmark.circle.fill" : "circle").foregroundStyle(selected ? AIscendTheme.Colors.accentMint : AIscendTheme.Colors.textMuted)
            }.padding(AIscendTheme.Spacing.mediumLarge).frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 16).fill(AIscendTheme.Colors.surfaceHighlight))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(selected ? AIscendTheme.Colors.accentMint : AIscendTheme.Colors.borderSubtle))
        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func safetyToggle(_ title: String, isOn: Binding<Bool>) -> some View {
        Toggle(title, isOn: isOn).tint(AIscendTheme.Colors.warning).padding(AIscendTheme.Spacing.large).aiscendPanel(.standard)
    }

    private func protocolRow(title: String, detail: String, session: VoiceSession?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: session == nil ? "mic.circle" : session!.metrics.confidenceScore >= PitchAnalysisResult.authoritativeConfidenceThreshold ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                    .foregroundStyle(session == nil ? AIscendTheme.Colors.accentMint : session!.metrics.confidenceScore >= PitchAnalysisResult.authoritativeConfidenceThreshold ? AIscendTheme.Colors.success : AIscendTheme.Colors.warning)
                VStack(alignment: .leading, spacing: 4) { Text(title).aiscendTextStyle(.cardTitle); Text(session.map { "Confidence \(Int($0.metrics.confidenceScore * 100))% · Tap to retake" } ?? detail).aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary) }
                Spacer(); Image(systemName: "chevron.right").foregroundStyle(AIscendTheme.Colors.textMuted)
            }.padding(AIscendTheme.Spacing.mediumLarge).aiscendPanel(.standard)
        }.buttonStyle(.plain)
    }

    private func advance() {
        if step == .privacy {
            Task { await saveProfile(completed: false, plan: nil); step = .baseline }
        } else if step == .plan {
            Task { await finish() }
        } else if let next = Step(rawValue: step.rawValue + 1) { step = next }
    }

    private func finish() async {
        isSaving = true; defer { isSaving = false }
        let profile = makeProfile(completed: true)
        let plan = VoiceWeeklyPlanGenerator.make(profile: profile)
        await store.saveGoalProfile(profile, plan: plan)
        AIScendPaywallAnalytics.track("voice_onboarding_completed", params: [
            "goal_count": profile.goals.count, "daily_minutes": profile.preferredDailyMinutes,
            "safety_hold": plan.safetyHold, "reminders_enabled": profile.remindersEnabled
        ])
        let schedule = profile.remindersEnabled && !plan.safetyHold ? profile.reminderSchedule : nil
        let remindersConfigured = await notificationManager.configureVoiceTrainingReminders(schedule)
        if profile.remindersEnabled && !remindersConfigured {
            store.errorMessage = "Your plan was saved, but reminders are not enabled. You can allow notifications later in iOS Settings."
        }
        if isEditing { dismiss() }
    }

    private func saveProfile(completed: Bool, plan: VoiceWeeklyPlan?) async {
        await store.saveGoalProfile(makeProfile(completed: completed), plan: plan)
    }

    private func makeProfile(completed: Bool) -> VoiceGoalProfile {
        VoiceGoalProfile(goals: goals.sorted { $0.rawValue < $1.rawValue }, experienceLevel: experience,
            preferredDailyMinutes: dailyMinutes, saveRecordingPreference: privacy,
            remindersEnabled: remindersEnabled, baselineCompleted: completed && baselineRequirementsMet && !hasPain && !hasHoarseness,
            hasCurrentThroatPain: hasPain, hasPersistentHoarseness: hasHoarseness,
            previouslyWorkedWithVoiceCoach: workedWithCoach,
            reminderSchedule: remindersEnabled ? VoiceReminderSchedule(weekdays: reminderWeekdays.sorted(), hour: Calendar.current.component(.hour, from: reminderDate), minute: Calendar.current.component(.minute, from: reminderDate)) : nil,
            completedAt: completed ? .now : nil)
    }

    private func goBack() { if step == .goals { dismiss() } else if let prior = Step(rawValue: step.rawValue - 1) { step = prior } }
    private func toggle(_ goal: VoiceGoal) { if goal == .trackingOnly { goals = [.trackingOnly] } else { goals.remove(.trackingOnly); if goals.contains(goal) { goals.remove(goal) } else { goals.insert(goal) } } }
    private func toggleWeekday(_ weekday: Int) { if reminderWeekdays.contains(weekday) { if reminderWeekdays.count > 1 { reminderWeekdays.remove(weekday) } } else { reminderWeekdays.insert(weekday) } }

    private var baselinePhraseSession: VoiceSession? { store.sessions.first { $0.recordingType == .baseline || $0.promptId == VoicePrompt.baseline.id } }
    private var freeSpeechSession: VoiceSession? { store.sessions.first { $0.recordingType == .freeSpeech } }
    private var vowelSession: VoiceSession? { store.sessions.first { $0.recordingType == .sustainedVowel } }
    private var baselineRequirementsMet: Bool { baselinePhraseSession != nil && freeSpeechSession != nil }
    private var checkinComplete: Bool { [baselinePhraseSession, freeSpeechSession].compactMap { $0?.context?.comfortScore }.count == 2 }
    private var permissionTitle: String { permissionGranted == true ? "Microphone ready" : permissionGranted == false ? "Microphone permission denied" : "Check microphone permission" }
    private var generatedPlan: VoiceWeeklyPlan { VoiceWeeklyPlanGenerator.make(profile: makeProfile(completed: true)) }
    private var canContinue: Bool { step == .goals ? !goals.isEmpty : step == .baseline ? (hasPain || hasHoarseness || baselineRequirementsMet) : true }
    private var stepTitle: String { switch step { case .goals: "What would you like to improve?"; case .routine: "Shape a realistic routine"; case .safety: "Check how your voice feels today"; case .privacy: "Choose privacy and reminders"; case .baseline: "Create your baseline"; case .plan: "Your first week" } }
    private var stepSubtitle: String { switch step { case .goals: "Choose one or more. There is no required pitch and no assumption that deeper is better."; case .routine: "A shorter plan you can sustain is more useful than an aggressive one."; case .safety: "These questions only control training safety. They are not used to diagnose anything."; case .privacy: "Metrics-only is the privacy-preserving default. Reminders are optional."; case .baseline: "Complete two comfortable recordings. The sustained vowel is optional."; case .plan: "Your plan prioritises comfort, consistency, and deliberate rest." } }
    private func shortWeekday(_ value: Int) -> String { String(weekdayName(value).prefix(1)) }
    private func weekdayName(_ value: Int) -> String { Calendar.current.weekdaySymbols[max(0, min(6, value - 1))] }
}

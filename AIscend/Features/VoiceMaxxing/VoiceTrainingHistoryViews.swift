import Charts
import SwiftUI

struct VoiceTrainingView: View {
    let userId: String
    @ObservedObject var store: VoiceSessionStore
    @Binding var path: [VoiceMaxxingRoute]
    @Environment(\.dismiss) private var dismiss
    @State private var selectedLength: VoiceTrainingLength = .ten
    @State private var customMinutes = 20
    @State private var activeMinutes: Int?
    @State private var confirmsLongSession = false

    var body: some View {
        Group {
            if let activeMinutes {
                VoiceDailyTrainingSessionView(userId: userId, requestedMinutes: activeMinutes, store: store, onClose: { self.activeMinutes = nil })
            } else {
                VoiceScrollScreen(title: "Voice training", subtitle: "Comfort-first exercises", onBack: { dismiss() }) {
                    dailySessionCard
                    Text("Choose a short exercise").aiscendTextStyle(.sectionTitle)
                    Text("Stay inside an easy range. Training should feel sustainable, never forced.").aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                        Text("Recording protocols").aiscendTextStyle(.cardTitle)
                        ForEach([VoiceRecordingType.baseline, .freeSpeech, .sustainedVowel, .pitchGlide]) { type in
                            let prompt = VoicePrompt.recordingPrompt(for: type)
                            Button { path.append(.record(type, prompt.id)) } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: protocolSymbol(type)).foregroundStyle(AIscendTheme.Colors.accentMint).frame(width: 32)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(type.title).aiscendTextStyle(.body, color: AIscendTheme.Colors.textPrimary)
                                        Text(prompt.text).aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted).lineLimit(2)
                                    }
                                    Spacer(); Image(systemName: "mic.fill").foregroundStyle(AIscendTheme.Colors.textMuted)
                                }.padding(AIscendTheme.Spacing.medium).background(RoundedRectangle(cornerRadius: 16).fill(AIscendTheme.Colors.surfaceHighlight))
                            }.buttonStyle(.plain).accessibilityHint("Opens the \(type.title) recording protocol")
                        }
                    }.padding(AIscendTheme.Spacing.large).aiscendPanel(.standard)
                    ForEach(VoiceExercise.library) { exercise in
                        Button { path.append(.exercise(exercise.id)) } label: {
                            HStack(spacing: 16) {
                                Image(systemName: exercise.symbol).font(.system(size: 22, weight: .semibold)).foregroundStyle(AIscendTheme.Colors.accentMint).frame(width: 48, height: 48).background(Circle().fill(AIscendTheme.Colors.accentMint.opacity(0.12)))
                                VStack(alignment: .leading, spacing: 4) { Text(exercise.title).aiscendTextStyle(.cardTitle); Text("\(exercise.durationSeconds / 60)–\(max(1, exercise.durationSeconds / 60 + 1)) min · \(exercise.subtitle)").aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary).lineLimit(2) }
                                Spacer(); Image(systemName: "chevron.right").foregroundStyle(AIscendTheme.Colors.textMuted)
                            }
                             .padding(AIscendTheme.Spacing.mediumLarge).aiscendPanel(.standard)
                        }.buttonStyle(.plain).accessibilityHint("Opens exercise instructions")
                    }
                    Label(VoiceSafety.fullDisclaimer, systemImage: "shield.fill").font(AIscendTheme.Typography.caption).foregroundStyle(AIscendTheme.Colors.textSecondary).padding().aiscendPanel(.muted)
                }
            }
        }
        .confirmationDialog("Long voice session", isPresented: $confirmsLongSession, titleVisibility: .visible) {
            Button("Continue with \(selectedMinutes) minutes") { activeMinutes = selectedMinutes }
            Button("Choose a shorter session", role: .cancel) {}
        } message: {
            Text(store.goalProfile?.experienceLevel == .new
                ? "Sessions above 20 minutes are not recommended for beginners. More training is not automatically better; stop at any sign of pain, hoarseness, or increasing effort."
                : "Sessions above 20 minutes can add vocal fatigue. Stop at any sign of pain, hoarseness, or increasing effort.")
        }
    }

    private var dailySessionCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label("Today’s guided session", systemImage: "list.number").font(AIscendTheme.Typography.sectionTitle).foregroundStyle(AIscendTheme.Colors.accentMint)
            Text("Safety check-in, warm-up, personalised exercises, a practice recording with analysis, and reflection.")
                .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
            HStack(spacing: 8) {
                ForEach(VoiceTrainingLength.allCases) { length in
                    Button(length.title) { selectedLength = length }
                        .font(AIscendTheme.Typography.caption)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(RoundedRectangle(cornerRadius: 12).fill(selectedLength == length ? AIscendTheme.Colors.accentMint : AIscendTheme.Colors.surfaceHighlight))
                        .foregroundStyle(selectedLength == length ? Color.black : AIscendTheme.Colors.textPrimary)
                        .buttonStyle(.plain).accessibilityAddTraits(selectedLength == length ? .isSelected : [])
                }
            }
            if selectedLength == .custom {
                VStack(alignment: .leading, spacing: 8) {
                    HStack { Text("Custom length").aiscendTextStyle(.body); Spacer(); Text("\(customMinutes) min").font(.body.bold()).monospacedDigit() }
                    Slider(value: Binding(get: { Double(customMinutes) }, set: { customMinutes = Int($0.rounded()) }), in: 5...30, step: 1).tint(AIscendTheme.Colors.accentMint)
                }
            }
            if let latest = store.trainingSessions.first?.postSessionCheckin, latest.requiresGentlerNextSession {
                Label("Based on your latest reflection, today’s recommendation will be reduced to five gentle minutes.", systemImage: "tortoise.fill")
                    .font(AIscendTheme.Typography.caption).foregroundStyle(AIscendTheme.Colors.warning)
            }
            Button { beginDailySession() } label: { AIscendButtonLabel(title: "Start Daily Session", leadingSymbol: "play.fill") }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
        }.padding(AIscendTheme.Spacing.large).aiscendPanel(.hero)
    }

    private var selectedMinutes: Int { selectedLength.fixedMinutes ?? customMinutes }
    private func beginDailySession() {
        if selectedMinutes > 20 { confirmsLongSession = true }
        else { activeMinutes = selectedMinutes }
    }

    private func protocolSymbol(_ type: VoiceRecordingType) -> String {
        switch type {
        case .baseline, .standardPhrase: "text.quote"
        case .freeSpeech: "bubble.left.and.text.bubble.right"
        case .sustainedVowel: "waveform"
        case .pitchGlide: "chart.line.downtrend.xyaxis"
        case .exercise: "figure.mind.and.body"
        }
    }
}

struct VoiceExerciseDetailView: View {
    private enum SafetyReport: String, Identifiable {
        case pain
        case hoarseness
        var id: String { rawValue }
        var title: String { self == .pain ? "Stop training now" : "Pause voice training" }
        var message: String {
            self == .pain
                ? "Pain is a stop condition. Do not continue this exercise. Seek advice from a qualified clinician if it persists."
                : "Do not train through hoarseness. Persistent hoarseness should be assessed by a qualified speech-language pathologist or clinician."
        }
    }

    let exercise: VoiceExercise
    @Binding var path: [VoiceMaxxingRoute]
    @Environment(\.dismiss) private var dismiss
    @State private var remaining: Int
    @State private var isRunning = false
    @State private var safetyReport: SafetyReport?

    init(exercise: VoiceExercise, path: Binding<[VoiceMaxxingRoute]>) {
        self.exercise = exercise; _path = path; _remaining = State(initialValue: exercise.durationSeconds)
    }

    var body: some View {
        VoiceScrollScreen(title: exercise.title, subtitle: "\(exercise.difficulty.rawValue.capitalized) · \(exercise.metricTrained.title)", onBack: { dismiss() }) {
            VStack(spacing: 14) {
                Image(systemName: exercise.symbol).font(.system(size: 38, weight: .semibold)).foregroundStyle(AIscendTheme.Colors.accentMint)
                Text(time).font(.system(size: 48, weight: .bold, design: .rounded)).monospacedDigit()
                Text("\(exercise.repetitions) \(exercise.repetitions == 1 ? "round" : "repetitions")").aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                SwiftUI.ProgressView(value: Double(exercise.durationSeconds - remaining), total: Double(exercise.durationSeconds)).tint(AIscendTheme.Colors.accentMint)
                Button(isRunning ? "Pause" : remaining == 0 ? "Restart" : "Start timer") { toggleTimer() }.buttonStyle(AIscendButtonStyle(variant: .primary))
            }.padding(AIscendTheme.Spacing.large).aiscendPanel(.hero)
            VStack(alignment: .leading, spacing: 8) {
                Text("Goal").aiscendTextStyle(.sectionTitle)
                Text(exercise.goal).aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                Text("Audio prompt").aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentMint).padding(.top, 4)
                Text(exercise.audioPromptText).aiscendTextStyle(.body, color: AIscendTheme.Colors.textPrimary)
            }.padding(AIscendTheme.Spacing.large).aiscendPanel(.standard)
            VStack(alignment: .leading, spacing: 16) {
                Text("How to practice").aiscendTextStyle(.sectionTitle)
                ForEach(Array(exercise.instructions.enumerated()), id: \.offset) { index, item in
                    HStack(alignment: .top, spacing: 12) { Text("\(index + 1)").font(.system(size: 14, weight: .bold)).foregroundStyle(AIscendTheme.Colors.accentMint).frame(width: 30, height: 30).background(Circle().fill(AIscendTheme.Colors.accentMint.opacity(0.13))); Text(item).aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary) }
                }
            }.padding(AIscendTheme.Spacing.large).aiscendPanel(.standard)
            VStack(alignment: .leading, spacing: 10) {
                Label("Stop conditions", systemImage: "hand.raised.fill").font(AIscendTheme.Typography.cardTitle).foregroundStyle(AIscendTheme.Colors.warning)
                ForEach(exercise.stopConditions, id: \.self) { Text("• \($0)").aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary) }
                if !exercise.contraindications.isEmpty {
                    Text("Do not begin if").aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentMint).padding(.top, 4)
                    ForEach(exercise.contraindications, id: \.self) { Text("• \($0)").aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary) }
                }
                HStack(spacing: 10) {
                    Button("I feel pain", role: .destructive) { report(.pain) }
                    Button("My voice feels hoarse", role: .destructive) { report(.hoarseness) }
                }
                .buttonStyle(.bordered).controlSize(.large).padding(.top, 6)
            }.padding(AIscendTheme.Spacing.large).aiscendPanel(.muted)
            Button { path.append(.record(exercise.recordingType, exercise.id)) } label: { AIscendButtonLabel(title: "Record this exercise", leadingSymbol: "mic.fill") }.buttonStyle(AIscendButtonStyle(variant: .secondary))
            Text("Submit the exercise recording to add its minutes and completion to Voice Progress.").aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted).multilineTextAlignment(.center).frame(maxWidth: .infinity)
        }
        .task(id: isRunning) {
            while isRunning && remaining > 0 { try? await Task.sleep(for: .seconds(1)); guard !Task.isCancelled else { return }; remaining -= 1 }
            if remaining == 0 { isRunning = false; AIscendHaptics.success() }
        }
        .alert(item: $safetyReport) { report in
            Alert(title: Text(report.title), message: Text(report.message), dismissButton: .default(Text("Understood")))
        }
    }
    private var time: String { String(format: "%02d:%02d", remaining / 60, remaining % 60) }
    private func toggleTimer() { if remaining == 0 { remaining = exercise.durationSeconds }; isRunning.toggle() }
    private func report(_ report: SafetyReport) {
        isRunning = false
        safetyReport = report
        AIscendHaptics.warning()
    }
}

struct VoiceHistoryView: View {
    @ObservedObject var store: VoiceSessionStore
    @Environment(\.dismiss) private var dismiss
    @State private var selected: VoiceSession?
    var body: some View {
        VoiceScrollScreen(title: "Recording history", subtitle: "Compare consistent samples", onBack: { dismiss() }) {
            if store.sessions.isEmpty {
                ContentUnavailableView("No recordings yet", systemImage: "waveform", description: Text("Your completed voice analyses will appear here."))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary).frame(minHeight: 320)
            } else {
                if let comparison = standardPhraseComparison {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("Standard phrase comparison", systemImage: "arrow.left.arrow.right")
                            .font(AIscendTheme.Typography.cardTitle).foregroundStyle(AIscendTheme.Colors.accentMint)
                        Text(comparison)
                            .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                        Text("Uses the two latest recordings of “\(VoicePrompt.standard.text)”")
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted).lineLimit(3)
                    }.padding(AIscendTheme.Spacing.large).aiscendPanel(.hero)
                }
                ForEach(store.sessions) { session in
                    Button { selected = session } label: {
                        HStack(spacing: 14) {
                            Image(systemName: session.promptId == VoicePrompt.standard.id ? "text.quote" : "waveform").foregroundStyle(AIscendTheme.Colors.accentMint).frame(width: 42, height: 42).background(Circle().fill(AIscendTheme.Colors.accentMint.opacity(0.12)))
                            VStack(alignment: .leading, spacing: 4) { Text(session.recordingType.title).aiscendTextStyle(.cardTitle); Text(session.createdAt.formatted(date: .abbreviated, time: .shortened)).aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted) }
                            Spacer(); Text(session.metrics.averagePitchHz.map { "\(Int($0)) Hz" } ?? "—").font(.system(size: 17, weight: .bold, design: .rounded)).monospacedDigit().foregroundStyle(AIscendTheme.Colors.textPrimary)
                        }.padding(AIscendTheme.Spacing.mediumLarge).aiscendPanel(.standard)
                    }.buttonStyle(.plain).contextMenu {
                        if session.audioStoragePath != nil {
                            Button("Delete recording, keep metrics", role: .destructive) { Task { await store.deleteRecording(session) } }
                        }
                        Button("Delete entire session", role: .destructive) { Task { await store.delete(session) } }
                    }
                }
            }
        }.sheet(item: $selected) { session in NavigationStack { VoiceAnalysisResultsView(session: session) }.preferredColorScheme(.dark) }
    }

    private var standardPhraseComparison: String? {
        let samples = store.sessions.filter { $0.promptId == VoicePrompt.standard.id }
        guard samples.count >= 2,
              let latest = samples[0].metrics.averagePitchHz,
              let previous = samples[1].metrics.averagePitchHz else { return nil }
        let delta = latest - previous
        let direction = abs(delta) < 1 ? "essentially unchanged" : delta > 0 ? "\(Int(abs(delta).rounded())) Hz higher" : "\(Int(abs(delta).rounded())) Hz lower"
        return "Latest average F0: \(Int(latest.rounded())) Hz — \(direction) than the previous consistent sample."
    }
}

struct VoiceSettingsView: View {
    @ObservedObject var store: VoiceSessionStore
    @Environment(\.dismiss) private var dismiss
    @State private var value: VoiceSettings
    @State private var exportURL: URL?
    @State private var confirmDeleteRecordings = false
    @State private var confirmDeleteAll = false
    init(store: VoiceSessionStore) { self.store = store; _value = State(initialValue: store.settings) }
    var body: some View {
        VoiceScrollScreen(title: "Voice settings", subtitle: "Privacy and recording", onBack: { dismiss() }) {
            VStack(alignment: .leading, spacing: 14) {
                Text("Cloud privacy").aiscendTextStyle(.sectionTitle)
                ForEach(VoiceCloudPrivacyMode.allCases) { mode in
                    Button {
                        value.cloudPrivacyMode = mode
                        value.syncSessionMetrics = mode != .doNotUpload
                    } label: {
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: value.cloudPrivacyMode == mode ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(value.cloudPrivacyMode == mode ? AIscendTheme.Colors.accentMint : AIscendTheme.Colors.textMuted)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(mode.title).aiscendTextStyle(.body, color: AIscendTheme.Colors.textPrimary)
                                Text(mode.detail).aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                            }
                        }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityAddTraits(value.cloudPrivacyMode == mode ? .isSelected : [])
                }
            }.padding(AIscendTheme.Spacing.large).aiscendPanel(.standard)
            VStack(spacing: 0) {
                Toggle("Keep recordings on this device", isOn: $value.retainRecordingsOnDevice).padding(.vertical, 14)
                Divider().overlay(AIscendTheme.Colors.borderSubtle)
                Toggle("Training haptics", isOn: $value.hapticsEnabled).padding(.vertical, 14)
                Divider().overlay(AIscendTheme.Colors.borderSubtle)
                Toggle("Show progress achievements", isOn: $value.showProgressAchievements).padding(.vertical, 14)
            }.tint(AIscendTheme.Colors.accentMint).padding(.horizontal, AIscendTheme.Spacing.large).aiscendPanel(.standard)
            Text("Save metrics only is the default. Audio and metrics are private to your authenticated account. Changing local retention affects future recordings; use the controls below to remove existing files.").aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted).padding().aiscendPanel(.muted)
            VStack(alignment: .leading, spacing: 12) {
                Text("Your data").aiscendTextStyle(.sectionTitle)
                Button("Export session metrics") {
                    do { exportURL = try store.exportSessionMetrics() } catch { store.errorMessage = error.localizedDescription }
                }.buttonStyle(AIscendButtonStyle(variant: .secondary))
                if let exportURL {
                    ShareLink(item: exportURL) { Label("Share metrics export", systemImage: "square.and.arrow.up") }
                        .buttonStyle(AIscendButtonStyle(variant: .secondary))
                }
                Button("Delete all recordings", role: .destructive) { confirmDeleteRecordings = true }
                    .buttonStyle(.bordered).controlSize(.large)
                Text("Removes audio while retaining session measurements.").aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                Button("Delete all VoiceMaxxing data", role: .destructive) { confirmDeleteAll = true }
                    .buttonStyle(.bordered).controlSize(.large)
            }.padding(AIscendTheme.Spacing.large).aiscendPanel(.standard)
            Button { store.updateSettings(value); dismiss() } label: { AIscendButtonLabel(title: "Save settings", leadingSymbol: "checkmark") }.buttonStyle(AIscendButtonStyle(variant: .primary))
        }
        .confirmationDialog("Delete every voice recording?", isPresented: $confirmDeleteRecordings, titleVisibility: .visible) {
            Button("Delete recordings, keep metrics", role: .destructive) { Task { await store.deleteAllRecordings() } }
        } message: { Text("This removes local and cloud audio. Session metrics and progress remain available.") }
        .confirmationDialog("Delete all VoiceMaxxing data?", isPresented: $confirmDeleteAll, titleVisibility: .visible) {
            Button("Delete all voice data", role: .destructive) { Task { await store.deleteAllVoiceData(); dismiss() } }
        } message: { Text("This permanently removes recordings, sessions, goals, check-ins, achievements, and the voice profile.") }
        .onDisappear { store.updateSettings(value) }
    }
}

struct VoiceScrollScreen<Content: View>: View {
    let title: String; let subtitle: String?; let onBack: () -> Void; let content: Content
    init(title: String, subtitle: String? = nil, onBack: @escaping () -> Void, @ViewBuilder content: () -> Content) { self.title = title; self.subtitle = subtitle; self.onBack = onBack; self.content = content() }
    var body: some View { ZStack { AIscendBackdrop(); ScrollView(showsIndicators: false) { VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) { VoiceScreenHeader(title: title, subtitle: subtitle, onBack: onBack); content }.frame(maxWidth: 760).padding(AIscendTheme.Spacing.screenInset).padding(.bottom, 50).frame(maxWidth: .infinity) } }.toolbar(.hidden, for: .navigationBar) }
}

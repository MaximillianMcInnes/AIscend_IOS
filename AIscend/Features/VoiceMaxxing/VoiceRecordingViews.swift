import Charts
import SwiftUI

private enum VoiceAnalysisPreparationStage: Equatable {
    case analysingLocally
    case applyingPrivacy(VoiceCloudPrivacyMode)
    case preparingReveal

    var title: String {
        switch self {
        case .analysingLocally: "Analysing your recording"
        case .applyingPrivacy(.saveRecordings), .applyingPrivacy(.temporaryAnalysis): "Securing your recording"
        case .applyingPrivacy(.metricsOnly), .applyingPrivacy(.doNotUpload): "Applying your privacy choice"
        case .preparingReveal: "Your analysis is ready"
        }
    }

    var detail: String {
        switch self {
        case .analysingLocally:
            "Checking pitch, range, consistency, and signal quality on this device."
        case .applyingPrivacy(.saveRecordings):
            "Uploading the audio privately because you chose to save recordings."
        case .applyingPrivacy(.temporaryAnalysis):
            "Uploading temporarily, then deleting the remote audio as requested."
        case .applyingPrivacy(.metricsOnly):
            "Keeping analysis metrics without uploading the audio recording."
        case .applyingPrivacy(.doNotUpload):
            "Keeping this recording off cloud storage."
        case .preparingReveal:
            "The measured result is complete. Choose what you want to improve before viewing it."
        }
    }

    var progress: Double {
        switch self {
        case .analysingLocally: 0.34
        case .applyingPrivacy: 0.72
        case .preparingReveal: 1
        }
    }
}

struct VoiceRecordingView: View {
    let userId: String
    let recordingType: VoiceRecordingType
    let prompt: VoicePrompt?
    @ObservedObject var store: VoiceSessionStore
    var onStartExercise: ((String) -> Void)?
    var onSessionSaved: ((VoiceSession) -> Void)? = nil
    @StateObject private var recorder = VoiceRecorderService()
    @StateObject private var premiumAccessManager = PremiumAccessManager.shared
    @State private var reviewFile: RecordedVoiceFile?
    @State private var isAnalyzing = false
    @State private var analysisPreparationStage: VoiceAnalysisPreparationStage?
    @State private var result: VoiceSession?
    @State private var resultIsSaved = false
    @State private var premiumPresentation: AIScendPremiumPaywallPresentation?
    @State private var isResultActionRunning = false
    @State private var errorMessage: String?
    @State private var countdown: Int?
    @State private var countdownTask: Task<Void, Never>?
    @State private var showsDiagnostics = false
    @State private var comfortScore: Double?
    @State private var reportedStrain = false
    @State private var reportedHoarseness = false
    @State private var recordingEnvironment: VoiceRecordingEnvironment?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let analyzer = VoiceAudioAnalyzer()

    private var activePrompt: VoicePrompt {
        prompt ?? .recordingPrompt(for: recordingType)
    }

    private var configuration: VoiceRecordingConfiguration {
        .default(for: recordingType)
    }

    var body: some View {
        ZStack {
            Group {
                if let result, premiumAccessManager.isPremium {
                    VoiceAnalysisResultsView(
                        session: result,
                        comparisonHistory: store.sessions,
                        isSaved: resultIsSaved,
                        isActionRunning: isResultActionRunning,
                        onSave: { await saveResult() },
                        onDeleteRecording: { await deleteResultRecording() },
                        onRetake: { await retakeResult() },
                        onStartExercise: { exerciseId in await startExercise(exerciseId) }
                    )
                } else if let result {
                    lockedResultReadyView(result)
                } else {
                    recordingBody
                }
            }

            if let analysisPreparationStage {
                VoiceAnalysisProcessingView(stage: analysisPreparationStage)
                    .transition(.opacity)
                    .zIndex(20)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .alert("Recording unavailable", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK", role: .cancel) { errorMessage = nil }
        } message: { Text(errorMessage ?? "") }
        .onDisappear {
            countdownTask?.cancel()
            if result == nil { recorder.discardRecording() }
            else if !resultIsSaved, let draft = result {
                Task { await store.discardDraftRecording(draft, reportErrors: false) }
            }
        }
        .fullScreenCover(item: $premiumPresentation, onDismiss: handlePremiumPaywallDismissed) { presentation in
            AIScendPremiumPaywallView(
                presentation: presentation,
                onDismiss: { premiumPresentation = nil },
                onPurchase: { productID in
                    await premiumAccessManager.purchase(productID: productID)
                },
                onRestore: {
                    await premiumAccessManager.restorePurchases()
                }
            )
        }
    }

    private func handlePremiumPaywallDismissed() {
        // Keep the analysed draft available on the locked result screen. It is deleted only
        // when the user explicitly retakes/deletes or leaves without saving.
    }

    private var recordingBody: some View {
        ZStack {
            AIscendBackdrop()
            ScrollView(showsIndicators: false) {
                VStack(spacing: AIscendTheme.Spacing.large) {
                    VoiceScreenHeader(title: "Record your voice", subtitle: recordingType.title, onBack: { dismiss() })
                    promptCard
                    if let reviewFile {
                        reviewContent(reviewFile)
                    } else {
                        captureContent
                    }
                    Text(VoiceSafety.shortDisclaimer).aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted).multilineTextAlignment(.center)
                }
                .frame(maxWidth: 720)
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.vertical, AIscendTheme.Spacing.large)
                .frame(maxWidth: .infinity)
            }

            if let countdown {
                countdownOverlay(countdown)
            }
        }
    }

    private var promptCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(activePrompt.title).aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.accentMint)
                Spacer()
                Text("About \(Int(activePrompt.recommendedDuration)) sec")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
            }
            Text(activePrompt.text)
                .font(.system(size: 21, weight: .semibold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Label("Recording starts only after you tap Start and complete the countdown.", systemImage: "hand.tap")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
            Label("Microphone audio is used for this recording and analysed locally before you choose to submit it.", systemImage: "mic.badge.plus")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
        }
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel(.standard)
    }

    @ViewBuilder private var captureContent: some View {
        waveform
        Text(timeString)
            .font(.system(size: 38, weight: .bold, design: .rounded))
            .monospacedDigit().foregroundStyle(AIscendTheme.Colors.textPrimary)
            .accessibilityLabel("Recording duration \(Int(recorder.duration)) seconds")

        if let serviceMessage = recorder.errorMessage {
            Label(serviceMessage, systemImage: "exclamationmark.triangle.fill")
                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.warning)
                .padding(AIscendTheme.Spacing.medium).aiscendPanel(.muted)
        }

        Text(statusGuidance)
            .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
            .multilineTextAlignment(.center)

        if isAnalyzing || recorder.state == .processing {
            HStack(spacing: 12) { AIscendLoadingIndicator(); Text("Checking recording quality…").aiscendTextStyle(.body) }
                .frame(minHeight: 56)
        } else if recorder.state == .recording || recorder.state == .paused {
            recordingControls
        } else {
            Button(action: beginCountdown) {
                AIscendButtonLabel(title: recorder.state == .failed ? "Try Again" : "Start Recording", leadingSymbol: "mic.fill")
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
            .disabled(countdown != nil)
        }
    }

    private var waveform: some View {
        GeometryReader { geometry in
            let count = 42
            let spacing: CGFloat = 3
            let width = max(2, (geometry.size.width - spacing * CGFloat(count - 1)) / CGFloat(count))
            HStack(alignment: .center, spacing: spacing) {
                ForEach(0..<count, id: \.self) { index in
                    let sampleIndex = recorder.waveformSamples.count - count + index
                    let sample = sampleIndex >= 0 ? recorder.waveformSamples[sampleIndex] : 0
                    Capsule()
                        .fill(AIscendTheme.Colors.accentMint.opacity(sample > 0 ? 0.9 : 0.22))
                        .frame(width: width, height: max(6, CGFloat(sample) * 86))
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.08), value: sample)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(height: 112).padding(AIscendTheme.Spacing.medium).aiscendPanel(.muted)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Live microphone level")
        .accessibilityValue("\(Int(recorder.currentLevel * 100)) percent")
    }

    private var timeString: String {
        let seconds = Int(recorder.duration)
        return String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }

    private var statusGuidance: String {
        switch recorder.state {
        case .recording: "Speak naturally. Keep the phone about 20–30 cm away."
        case .paused: "Recording is paused. Resume when you are ready."
        case .requestingPermission: "Waiting for microphone permission…"
        case .failed: "Resolve the message above, then try again."
        default: "Find a quiet room, review the prompt, and use your comfortable speaking voice."
        }
    }

    private var recordingControls: some View {
        VStack(spacing: AIscendTheme.Spacing.small) {
            HStack(spacing: AIscendTheme.Spacing.small) {
                Button {
                    do {
                        if recorder.state == .paused { try recorder.resumeRecording() }
                        else { recorder.pauseRecording() }
                    } catch { errorMessage = error.localizedDescription }
                } label: {
                    Label(recorder.state == .paused ? "Resume" : "Pause", systemImage: recorder.state == .paused ? "play.fill" : "pause.fill")
                        .frame(maxWidth: .infinity, minHeight: 52)
                }
                .buttonStyle(.bordered).tint(AIscendTheme.Colors.accentMint)

                Button { Task { await stopForReview() } } label: {
                    Label("Stop", systemImage: "stop.fill").frame(maxWidth: .infinity, minHeight: 52)
                }
                .buttonStyle(.borderedProminent).tint(AIscendTheme.Colors.error)
                .disabled(recorder.duration < configuration.minimumDuration)
            }
            if recorder.duration < configuration.minimumDuration {
                Text("Keep recording for at least \(Int(ceil(configuration.minimumDuration - recorder.duration))) more seconds.")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
            }
        }
    }

    private func reviewContent(_ file: RecordedVoiceFile) -> some View {
        VStack(spacing: AIscendTheme.Spacing.large) {
            VStack(spacing: 12) {
                Image(systemName: file.qualityIssues.isEmpty ? "checkmark.waveform" : "waveform.badge.exclamationmark")
                    .font(.system(size: 34, weight: .semibold))
                    .foregroundStyle(file.qualityIssues.isEmpty ? AIscendTheme.Colors.success : AIscendTheme.Colors.warning)
                Text(file.qualityIssues.isEmpty ? "Ready to review" : "Review audio quality")
                    .aiscendTextStyle(.sectionTitle)
                Text("Listen back before submitting this sample for local analysis.")
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    .multilineTextAlignment(.center)
                Button {
                    do {
                        if recorder.isPlaying { recorder.stopPlayback() }
                        else { try recorder.playPreview() }
                    } catch { errorMessage = error.localizedDescription }
                } label: {
                    AIscendButtonLabel(title: recorder.isPlaying ? "Stop Playback" : "Play Recording", leadingSymbol: recorder.isPlaying ? "stop.fill" : "play.fill")
                }.buttonStyle(AIscendButtonStyle(variant: .secondary))
            }.padding(AIscendTheme.Spacing.large).aiscendPanel(.hero)

            if !file.qualityIssues.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(file.qualityIssues, id: \.rawValue) { issue in
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(AIscendTheme.Colors.warning)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(issue.title).aiscendTextStyle(.cardTitle)
                                Text(issue.guidance).aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                            }
                        }
                    }
                }.padding(AIscendTheme.Spacing.large).aiscendPanel(.standard)
            }

            diagnosticsCard(file.diagnostics)
            selfReportCard

            if isAnalyzing {
                HStack(spacing: 12) { AIscendLoadingIndicator(); Text("Analysing locally…").aiscendTextStyle(.body) }
                    .frame(minHeight: 56)
            } else {
                Button { Task { await analyze(file) } } label: {
                    AIscendButtonLabel(title: "Submit for Analysis", leadingSymbol: "waveform.path.ecg")
                }.buttonStyle(AIscendButtonStyle(variant: .primary))
                Button { retake() } label: {
                    AIscendButtonLabel(title: "Retake Recording", leadingSymbol: "arrow.counterclockwise")
                }.buttonStyle(AIscendButtonStyle(variant: .ghost))
            }
        }
    }

    private var selfReportCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("How did this feel?").aiscendTextStyle(.cardTitle)
            HStack { Text("Comfort").aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary); Spacer(); Text(comfortScore.map { "\(Int($0))/5" } ?? "Not reported").font(.system(size: 15, weight: .bold, design: .rounded)) }
            HStack(spacing: 8) {
                ForEach(1...5, id: \.self) { value in
                    Button("\(value)") { comfortScore = Double(value) }
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(Circle().fill(comfortScore == Double(value) ? AIscendTheme.Colors.accentMint : AIscendTheme.Colors.surfaceHighlight))
                        .foregroundStyle(comfortScore == Double(value) ? Color.black : AIscendTheme.Colors.textPrimary)
                        .buttonStyle(.plain).accessibilityLabel("Comfort \(value) out of 5")
                        .accessibilityAddTraits(comfortScore == Double(value) ? .isSelected : [])
                }
            }
            Toggle("I noticed vocal strain", isOn: $reportedStrain)
            Toggle("My voice feels hoarse", isOn: $reportedHoarseness)
            Picker("Recording environment", selection: $recordingEnvironment) {
                Text("Not specified").tag(VoiceRecordingEnvironment?.none)
                ForEach(VoiceRecordingEnvironment.allCases) { Text($0.title).tag(VoiceRecordingEnvironment?.some($0)) }
            }.pickerStyle(.menu)
            if reportedStrain || reportedHoarseness {
                Label("Stop training today. Persistent discomfort or hoarseness should be assessed by a qualified speech-language pathologist or clinician.", systemImage: "exclamationmark.shield.fill")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.warning)
            }
        }.tint(AIscendTheme.Colors.accentMint).padding(AIscendTheme.Spacing.large).aiscendPanel(.standard)
    }

    private func diagnosticsCard(_ diagnostics: VoiceRecordingDiagnostics) -> some View {
        DisclosureGroup(isExpanded: $showsDiagnostics) {
            VStack(spacing: 9) {
                diagnosticRow("Sample rate", "\(Int(diagnostics.sampleRate)) Hz")
                diagnosticRow("Channels", "\(diagnostics.channelCount)")
                diagnosticRow("Duration", String(format: "%.2f sec", diagnostics.duration))
                diagnosticRow("Peak amplitude", String(format: "%.4f", diagnostics.peakAmplitude))
                diagnosticRow("RMS amplitude", String(format: "%.4f", diagnostics.rmsAmplitude))
                diagnosticRow("Silence", String(format: "%.1f%%", diagnostics.silencePercentage))
                diagnosticRow("File size", ByteCountFormatter.string(fromByteCount: diagnostics.fileSizeBytes, countStyle: .file))
                VStack(alignment: .leading, spacing: 3) {
                    Text("Local file location").aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                    Text(diagnostics.localFilePath).font(.system(size: 11, design: .monospaced)).foregroundStyle(AIscendTheme.Colors.textSecondary).textSelection(.enabled)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.padding(.top, 12)
        } label: {
            Label("Recording diagnostics", systemImage: "waveform.path.ecg.rectangle")
                .font(AIscendTheme.Typography.cardTitle).foregroundStyle(AIscendTheme.Colors.textPrimary)
        }
        .tint(AIscendTheme.Colors.accentMint)
        .padding(AIscendTheme.Spacing.large).aiscendPanel(.muted)
    }

    private func diagnosticRow(_ title: String, _ value: String) -> some View {
        HStack { Text(title).aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted); Spacer(); Text(value).font(.system(size: 12, weight: .semibold, design: .monospaced)).foregroundStyle(AIscendTheme.Colors.textPrimary) }
    }

    private func countdownOverlay(_ value: Int) -> some View {
        ZStack {
            Color.black.opacity(0.78).ignoresSafeArea()
            VStack(spacing: 12) {
                Text("Get ready").aiscendTextStyle(.cardTitle)
                Text("\(value)").font(.system(size: 88, weight: .bold, design: .rounded)).foregroundStyle(AIscendTheme.Colors.accentMint).contentTransition(.numericText())
                Text("Recording has not started yet").aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
            }.accessibilityElement(children: .combine).accessibilityLabel("Recording starts in \(value)")
        }
    }

    private func beginCountdown() {
        countdownTask?.cancel()
        countdownTask = Task {
            guard await recorder.requestPermission() else {
                errorMessage = recorder.errorMessage
                return
            }
            for value in stride(from: 3, through: 1, by: -1) {
                guard !Task.isCancelled else { return }
                countdown = value
                if store.settings.hapticsEnabled { AIscendHaptics.selection() }
                try? await Task.sleep(for: .seconds(1))
            }
            guard !Task.isCancelled else { return }
            countdown = nil
            do {
                try await recorder.startRecording(type: recordingType, configuration: configuration)
                if store.settings.hapticsEnabled { AIscendHaptics.mediumImpact() }
            } catch { errorMessage = error.localizedDescription }
        }
    }

    private func stopForReview() async {
        do {
            reviewFile = try await recorder.stopRecording()
            if store.settings.hapticsEnabled { AIscendHaptics.selection() }
        } catch {
            errorMessage = error.localizedDescription
            reviewFile = nil
        }
    }

    private func retake() {
        recorder.discardRecording()
        reviewFile = nil
        showsDiagnostics = false
        errorMessage = nil
    }

    private func analyze(_ recorded: RecordedVoiceFile) async {
        isAnalyzing = true
        analysisPreparationStage = .analysingLocally
        defer {
            isAnalyzing = false
            analysisPreparationStage = nil
        }
        do {
            recorder.stopPlayback()
            let analysis = try await analyzer.analyze(fileURL: recorded.url)
            let coaching = VoiceCoachingEngine.makeCoaching(
                for: analysis.metrics,
                pitchAnalysis: analysis.pitchAnalysis,
                history: store.sessions,
                signals: VoiceCoachingSignals(
                    recordingQualityIssues: recorded.qualityIssues,
                    reportedStrain: reportedStrain,
                    reportedHoarseness: reportedHoarseness,
                    trainingDurationMinutes: analysis.duration / 60
                )
            )
            let sessionId = UUID().uuidString
            analysisPreparationStage = .applyingPrivacy(store.settings.cloudPrivacyMode)
            let retainedPath = await persistRecording(recorded.url, sessionId: sessionId)
            let exerciseId = VoiceExercise.exercise(for: activePrompt.id)?.id
            let context = VoiceSessionContext(
                trainingMinutes: exerciseId == nil ? 0 : analysis.duration / 60,
                completedExerciseId: exerciseId, comfortScore: comfortScore,
                reportedStrain: reportedStrain, reportedHoarseness: reportedHoarseness,
                microphoneRoute: recorded.microphoneRoute, recordingEnvironment: recordingEnvironment,
                signalQualityScore: analysis.metrics.confidenceScore
            )
            let session = VoiceSession(id: sessionId, userId: userId, createdAt: .now,
                durationSeconds: analysis.duration, recordingType: recordingType, promptId: activePrompt.id,
                audioStoragePath: retainedPath, metrics: analysis.metrics, coaching: coaching,
                pitchAnalysis: analysis.pitchAnalysis, context: context)
            AIScendPaywallAnalytics.track("voice_analysis_completed", params: ["type": recordingType.rawValue, "confidence": analysis.metrics.confidenceScore])
            if store.settings.hapticsEnabled { AIscendHaptics.success() }
            recorder.releaseSubmittedRecording()
            analysisPreparationStage = .preparingReveal
            result = session
            resultIsSaved = false
            if !premiumAccessManager.isPremium {
                premiumPresentation = PaywallRouter.shared.makePresentation(
                    feature: .voiceMaxxing,
                    placement: .voiceAnalysis,
                    source: "voice_recording_result",
                    valueContext: premiumValueContext(for: session)
                )
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func premiumValueContext(for session: VoiceSession) -> PremiumValueContext? {
        let confidence = session.pitchAnalysis?.confidenceScore ?? session.metrics.confidenceScore
        let qualityValue = confidence >= PitchAnalysisResult.authoritativeConfidenceThreshold
            ? "Reliable sample"
            : "Review recommended"

        return PremiumValueContextFactory.contextual(
            feature: .voiceMaxxing,
            realSignals: [
                PremiumValueSignal(
                    id: "voice-recording-ready",
                    title: "Your recording",
                    value: "\(Int(session.durationSeconds.rounded())) seconds",
                    detail: "Measured from the sample you just submitted.",
                    symbol: "waveform"
                ),
                PremiumValueSignal(
                    id: "voice-analysis-ready",
                    title: "Signal quality",
                    value: qualityValue,
                    detail: "Based on the acoustic confidence measured in this sample.",
                    symbol: confidence >= PitchAnalysisResult.authoritativeConfidenceThreshold
                        ? "checkmark.seal.fill"
                        : "exclamationmark.triangle.fill"
                )
            ],
            sourceKind: .completedResult
        )
    }

    private func lockedResultReadyView(_ session: VoiceSession) -> some View {
        ZStack {
            AIscendBackdrop()

            ScrollView(showsIndicators: false) {
                VStack(spacing: AIscendTheme.Spacing.large) {
                    VoiceScreenHeader(title: "Analysis ready", subtitle: recordingType.title, onBack: { dismiss() })

                    VStack(spacing: AIscendTheme.Spacing.medium) {
                        Image(systemName: "waveform.badge.checkmark")
                            .font(.system(size: 40, weight: .semibold))
                            .foregroundStyle(AIscendTheme.Colors.accentMint)
                            .accessibilityHidden(true)

                        Text("Your voice sample was analysed")
                            .aiscendTextStyle(.sectionTitle)
                            .multilineTextAlignment(.center)

                        Text("\(Int(session.durationSeconds.rounded())) seconds · \(recordingType.title)")
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textSecondary)

                        Text("Premium reveals the measured acoustic breakdown, pitch contour, comfort-first coaching, and progress context.")
                            .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)

                        Button {
                            premiumPresentation = PaywallRouter.shared.makePresentation(
                                feature: .voiceMaxxing,
                                placement: .voiceAnalysis,
                                source: "voice_analysis_ready",
                                valueContext: premiumValueContext(for: session)
                            )
                        } label: {
                            AIscendButtonLabel(title: "Unlock My Voice Analysis", leadingSymbol: "crown.fill")
                        }
                        .buttonStyle(AIscendButtonStyle(variant: .primary))
                        .accessibilityIdentifier("voice-analysis-ready-unlock")

                        Button { Task { await retakeResult() } } label: {
                            AIscendButtonLabel(title: "Retake Recording", leadingSymbol: "arrow.counterclockwise")
                        }
                        .buttonStyle(AIscendButtonStyle(variant: .ghost))
                    }
                    .padding(AIscendTheme.Spacing.large)
                    .aiscendPanel(.hero)

                    Text("Your measured values stay hidden until Premium is active. Your recording privacy and retention settings still apply.")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: 620)
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.vertical, AIscendTheme.Spacing.large)
                .frame(maxWidth: .infinity)
            }
        }
        .accessibilityIdentifier("voice-analysis-ready")
    }

    private func retainRecording(_ source: URL) throws -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("VoiceMaxxing/Recordings", isDirectory: true)
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        let destination = base.appendingPathComponent(source.lastPathComponent)
        if FileManager.default.fileExists(atPath: destination.path) { try FileManager.default.removeItem(at: destination) }
        try FileManager.default.moveItem(at: source, to: destination)
        return destination
    }

    private func persistRecording(_ source: URL, sessionId: String) async -> String? {
        do {
            switch store.settings.cloudPrivacyMode {
            case .saveRecordings:
                let remotePath = try await VoiceAudioStorageService.upload(fileURL: source, userId: userId, sessionId: sessionId)
                try? FileManager.default.removeItem(at: source)
                return remotePath
            case .temporaryAnalysis:
                let remotePath = try await VoiceAudioStorageService.upload(fileURL: source, userId: userId, sessionId: sessionId)
                try await VoiceAudioStorageService.delete(path: remotePath, userId: userId)
                if store.settings.retainRecordingsOnDevice { return try retainRecording(source).path }
                try? FileManager.default.removeItem(at: source)
                return nil
            case .metricsOnly, .doNotUpload:
                if store.settings.retainRecordingsOnDevice { return try retainRecording(source).path }
                try? FileManager.default.removeItem(at: source)
                return nil
            }
        } catch {
            store.errorMessage = "Audio upload was skipped; analysis metrics remain available. \(error.localizedDescription)"
            if store.settings.retainRecordingsOnDevice { return try? retainRecording(source).path }
            try? FileManager.default.removeItem(at: source)
            return nil
        }
    }

    private func saveResult() async {
        guard let result, !resultIsSaved else { return }
        isResultActionRunning = true
        await store.add(result)
        resultIsSaved = true
        onSessionSaved?(result)
        isResultActionRunning = false
        if store.settings.hapticsEnabled { AIscendHaptics.success() }
    }

    private func deleteResultRecording() async {
        guard let current = result else { return }
        isResultActionRunning = true
        let updated: VoiceSession?
        if resultIsSaved {
            updated = await store.deleteRecording(current)
        } else {
            updated = await store.discardDraftRecording(current)
        }
        if let updated { result = updated }
        isResultActionRunning = false
    }

    private func retakeResult() async {
        guard let current = result else { return }
        isResultActionRunning = true
        if !resultIsSaved, await store.discardDraftRecording(current) == nil {
            isResultActionRunning = false
            return
        }

        result = nil
        resultIsSaved = false
        reviewFile = nil
        recorder.discardRecording()
        isResultActionRunning = false
    }

    private func startExercise(_ exerciseId: String) async {
        if !resultIsSaved { await saveResult() }
        guard resultIsSaved else { return }
        onStartExercise?(exerciseId)
    }
}

private struct VoiceAnalysisProcessingView: View {
    let stage: VoiceAnalysisPreparationStage
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var symbol: String {
        switch stage {
        case .analysingLocally: "waveform.path.ecg"
        case .applyingPrivacy: "lock.shield.fill"
        case .preparingReveal: "checkmark.seal.fill"
        }
    }

    var body: some View {
        ZStack {
            AIscendBackdrop()
            Color.black.opacity(0.36).ignoresSafeArea()

            VStack(spacing: AIscendTheme.Spacing.large) {
                ZStack {
                    Circle()
                        .fill(AIscendTheme.Colors.accentMint.opacity(0.12))
                        .frame(width: 108, height: 108)
                    Circle()
                        .stroke(AIscendTheme.Colors.accentMint.opacity(0.28), lineWidth: 1)
                        .frame(width: 86, height: 86)
                    Image(systemName: symbol)
                        .font(.system(size: 36, weight: .semibold))
                        .foregroundStyle(AIscendTheme.Colors.accentMint)
                        .contentTransition(.symbolEffect(.replace))
                        .symbolEffect(.pulse, options: .repeating, value: reduceMotion ? false : stage != .preparingReveal)
                }
                .accessibilityHidden(true)

                VStack(spacing: 10) {
                    Text(stage.title)
                        .aiscendTextStyle(.sectionTitle)
                        .multilineTextAlignment(.center)
                    Text(stage.detail)
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }

                VStack(spacing: 12) {
                    SwiftUI.ProgressView(value: stage.progress)
                        .tint(AIscendTheme.Colors.accentMint)

                    HStack {
                        stepLabel("Analyse", threshold: 0.34)
                        Spacer()
                        stepLabel("Privacy", threshold: 0.72)
                        Spacer()
                        stepLabel("Ready", threshold: 1)
                    }
                }
            }
            .padding(AIscendTheme.Spacing.large)
            .frame(maxWidth: 480)
            .aiscendPanel(.hero)
            .padding(.horizontal, AIscendTheme.Spacing.screenInset)
        }
        .ignoresSafeArea()
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: stage)
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier("voice-analysis-processing")
        .accessibilityLabel(stage.title)
        .accessibilityValue("\(Int(stage.progress * 100)) percent. \(stage.detail)")
    }

    private func stepLabel(_ title: String, threshold: Double) -> some View {
        Text(title)
            .font(.system(size: 12, weight: stage.progress >= threshold ? .bold : .medium, design: .rounded))
            .foregroundStyle(stage.progress >= threshold ? AIscendTheme.Colors.accentMint : AIscendTheme.Colors.textMuted)
    }
}

private struct LegacyVoiceAnalysisResultsView: View {
    let session: VoiceSession
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            AIscendBackdrop()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    VoiceScreenHeader(title: "Voice analysis", subtitle: "Approximate acoustic measurements", onBack: { dismiss() })
                    confidenceCard
                    metricGrid
                    if let pitch = session.pitchAnalysis, pitch.hasAuthoritativeSummary {
                        pitchContourCard(pitch)
                    }
                    coaching
                    Label(VoiceSafety.fullDisclaimer, systemImage: "exclamationmark.shield.fill")
                        .font(AIscendTheme.Typography.caption).foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .padding(AIscendTheme.Spacing.mediumLarge).aiscendPanel(.muted)
                }.frame(maxWidth: 760).padding(AIscendTheme.Spacing.screenInset).frame(maxWidth: .infinity)
            }
        }
    }

    private var confidenceCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack { Text("Analysis confidence").aiscendTextStyle(.cardTitle); Spacer(); Text("\(Int(confidence * 100))%").aiscendTextStyle(.metricCompact) }
            SwiftUI.ProgressView(value: confidence).tint(AIscendTheme.Colors.accentMint)
            Text("Combines voiced coverage, signal-to-noise quality, tracking consistency, duration, clipping, and silence. It does not rate voice quality.").aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
        }.padding(AIscendTheme.Spacing.large).aiscendPanel(.hero)
    }

    @ViewBuilder private var metricGrid: some View {
        if let pitch = session.pitchAnalysis, !pitch.hasAuthoritativeSummary {
            Label(
                "We could not confidently measure this recording. Try again in a quieter room and speak at a comfortable volume.",
                systemImage: "waveform.badge.exclamationmark"
            )
            .font(AIscendTheme.Typography.body)
            .foregroundStyle(AIscendTheme.Colors.warning)
            .padding(AIscendTheme.Spacing.large)
            .aiscendPanel(.standard)
        } else {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 145), spacing: 12)], spacing: 12) {
                resultMetric("Average speaking pitch", hz(session.pitchAnalysis?.averageHz ?? session.metrics.averagePitchHz), "waveform")
                resultMetric("Median speaking pitch", hz(session.pitchAnalysis?.medianHz ?? session.metrics.medianPitchHz), "equal.circle")
                resultMetric("Comfortable range (P10–P90)", comfortableRange, "arrow.left.and.right")
                resultMetric("Comfortable range width", session.pitchAnalysis?.rangeSemitones.map { String(format: "%.1f st", $0) } ?? "—", "ruler")
                resultMetric("Observed low extreme", hz(session.pitchAnalysis?.minimumReliableHz ?? session.metrics.minimumPitchHz), "arrow.down")
                resultMetric("Observed high extreme", hz(session.pitchAnalysis?.maximumReliableHz ?? session.metrics.maximumPitchHz), "arrow.up")
                resultMetric("Total observed vocal range", totalRange, "arrow.up.and.down.and.arrow.left.and.right")
                resultMetric("Pitch variation", session.pitchAnalysis?.standardDeviationSemitones.map { String(format: "%.1f st SD", $0) } ?? "—", "waveform.path")
                resultMetric("Stability", score(session.metrics.vocalStabilityScore), "metronome")
                resultMetric("Resonance estimate", score(session.metrics.estimatedResonanceScore), "speaker.wave.2")
                resultMetric("Pace estimate", session.metrics.speakingRateWordsPerMinute.map { "\(Int($0)) wpm" } ?? "—", "gauge.with.dots.needle.50percent")
                resultMetric("Average pause", session.metrics.averagePauseDuration.map { String(format: "%.1f sec", $0) } ?? "—", "pause.fill")
                resultMetric("Voiced frames", "\(Int(session.pitchAnalysis?.voicedFramePercentage ?? session.metrics.voicedPercentage ?? 0))%", "person.wave.2")
            }
        }
    }

    private func pitchContourCard(_ pitch: PitchAnalysisResult) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Speaking pitch contour").aiscendTextStyle(.cardTitle)
            Text("Reliable voiced frames · Hz over time").aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
            Chart(Array(pitch.contour.enumerated()), id: \.offset) { item in
                if let frequency = item.element.frequencyHz, item.element.isVoiced {
                    LineMark(
                        x: .value("Time", item.element.timestampSeconds),
                        y: .value("Frequency", frequency)
                    )
                    .foregroundStyle(AIscendTheme.Colors.accentMint)
                    .interpolationMethod(.catmullRom)
                }
            }
            .chartYAxis { AxisMarks(position: .leading) }
            .frame(height: 190)
            .accessibilityLabel("Reliable speaking pitch in hertz over time")
            Text("Semitone calculations use A4 = 440 Hz: 12 × log₂(frequency ÷ 440).")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
        }.padding(AIscendTheme.Spacing.large).aiscendPanel(.standard)
    }

    private var coaching: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Coaching").aiscendTextStyle(.sectionTitle)
            Text(session.coaching?.summary ?? "No coaching is available for this sample.").aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
            ForEach(session.coaching?.strengths ?? []) { item in coachingPoint(item, symbol: "checkmark.circle.fill", color: AIscendTheme.Colors.success) }
            ForEach(session.coaching?.priorities ?? []) { item in coachingPoint(item, symbol: "target", color: AIscendTheme.Colors.accentGlow) }
            if let goal = session.coaching?.nextSessionGoal {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Next session goal").aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentMint)
                    Text(goal).aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                }.padding(.top, 4)
            }
            ForEach(session.coaching?.safetyWarnings ?? [], id: \.self) { warning in
                Label(warning, systemImage: "exclamationmark.shield.fill")
                    .font(AIscendTheme.Typography.caption).foregroundStyle(AIscendTheme.Colors.warning)
            }
        }.padding(AIscendTheme.Spacing.large).aiscendPanel(.standard)
    }

    private func coachingPoint(_ item: VoiceCoachingPoint, symbol: String, color: Color) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol).foregroundStyle(color).padding(.top, 2)
            VStack(alignment: .leading, spacing: 4) {
                HStack { Text(item.category.title).aiscendTextStyle(.cardTitle); Spacer(); Text("\(item.score)/100").font(.system(size: 12, weight: .bold, design: .rounded)).monospacedDigit() }
                Text(item.observation).aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                Text(item.recommendation).aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
            }
        }
        .padding(12).background(RoundedRectangle(cornerRadius: 14).fill(AIscendTheme.Colors.surfaceHighlight))
        .accessibilityElement(children: .combine)
    }

    private func resultMetric(_ title: String, _ value: String, _ symbol: String) -> some View {
        VStack(alignment: .leading, spacing: 8) { Image(systemName: symbol).foregroundStyle(AIscendTheme.Colors.accentMint); Text(value).font(.system(size: 21, weight: .bold, design: .rounded)).monospacedDigit(); Text(title).aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary) }
            .frame(maxWidth: .infinity, minHeight: 105, alignment: .topLeading).padding(14).aiscendPanel(.standard)
    }
    private func hz(_ value: Double?) -> String { value.map { "\(Int($0.rounded())) Hz" } ?? "—" }
    private func score(_ value: Double?) -> String { value.map { "\(Int($0.rounded()))/100" } ?? "—" }
    private var confidence: Double { session.pitchAnalysis?.confidenceScore ?? session.metrics.confidenceScore }
    private var comfortableRange: String {
        guard let low = session.pitchAnalysis?.percentile10Hz, let high = session.pitchAnalysis?.percentile90Hz else { return "—" }
        return "\(Int(low.rounded()))–\(Int(high.rounded())) Hz"
    }
    private var totalRange: String {
        guard let low = session.pitchAnalysis?.minimumReliableHz ?? session.metrics.minimumPitchHz,
              let high = session.pitchAnalysis?.maximumReliableHz ?? session.metrics.maximumPitchHz else { return "—" }
        return "\(Int(low.rounded()))–\(Int(high.rounded())) Hz"
    }
}

struct VoiceScreenHeader: View {
    let title: String
    let subtitle: String?
    let onBack: () -> Void
    var body: some View {
        HStack(spacing: 14) {
            Button(action: onBack) { Image(systemName: "chevron.left").font(.system(size: 16, weight: .bold)).frame(width: 44, height: 44).background(Circle().fill(AIscendTheme.Colors.surfaceGlass)) }
                .buttonStyle(.plain).accessibilityLabel("Back")
            VStack(alignment: .leading, spacing: 2) { Text(title).aiscendTextStyle(.sectionTitle); if let subtitle { Text(subtitle).aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted) } }
            Spacer()
        }.foregroundStyle(AIscendTheme.Colors.textPrimary)
    }
}

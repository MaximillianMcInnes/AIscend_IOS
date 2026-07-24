import Charts
import SwiftUI

struct VoiceAnalysisResultsView: View {
    let session: VoiceSession
    let comparisonHistory: [VoiceSession]
    let isSaved: Bool
    let isActionRunning: Bool
    let onSave: (() async -> Void)?
    let onDeleteRecording: (() async -> Void)?
    let onRetake: (() async -> Void)?
    let onStartExercise: ((String) async -> Void)?

    @Environment(\.dismiss) private var dismiss
    @State private var selectedTime: Double?
    @State private var showsMeasurementDetails = false
    @State private var showsDetailedMetrics = false
    @State private var confirmsRecordingDeletion = false
    @State private var confirmsRetake = false

    init(
        session: VoiceSession,
        comparisonHistory: [VoiceSession] = [],
        isSaved: Bool = true,
        isActionRunning: Bool = false,
        onSave: (() async -> Void)? = nil,
        onDeleteRecording: (() async -> Void)? = nil,
        onRetake: (() async -> Void)? = nil,
        onStartExercise: ((String) async -> Void)? = nil
    ) {
        self.session = session
        self.comparisonHistory = comparisonHistory
        self.isSaved = isSaved
        self.isActionRunning = isActionRunning
        self.onSave = onSave
        self.onDeleteRecording = onDeleteRecording
        self.onRetake = onRetake
        self.onStartExercise = onStartExercise
    }

    var body: some View {
        ZStack {
            AIscendBackdrop()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    VoiceScreenHeader(title: "Your voice results", subtitle: "Training feedback · approximate measurements", onBack: { dismiss() })
                    summaryGrid
                    if hasAuthoritativePitch, let pitch = session.pitchAnalysis { contourCard(pitch) }
                    else { lowConfidenceCard }
                    whatWentWellCard
                    priorityCard
                    if let exercise = recommendedExercise { exerciseCard(exercise) }
                    comparisonCard
                    measurementCard
                    detailedMetricsCard
                    safetyWarnings
                    actionSection
                    Label(VoiceSafety.fullDisclaimer, systemImage: "exclamationmark.shield.fill")
                        .font(AIscendTheme.Typography.caption)
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .padding(AIscendTheme.Spacing.mediumLarge)
                        .aiscendPanel(.muted)
                }
                .frame(maxWidth: 780, alignment: .leading)
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.vertical, AIscendTheme.Spacing.large)
                .frame(maxWidth: .infinity)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .confirmationDialog("Delete this recording?", isPresented: $confirmsRecordingDeletion, titleVisibility: .visible) {
            Button("Delete recording", role: .destructive) { Task { await onDeleteRecording?() } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The audio will be deleted. Your acoustic measurements and coaching can still be saved.")
        }
        .confirmationDialog("Retake this recording?", isPresented: $confirmsRetake, titleVisibility: .visible) {
            Button("Retake") { Task { await onRetake?() } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(isSaved ? "This saved result will stay in history while you make another recording." : "This draft and its audio will be discarded.")
        }
    }

    private var summaryGrid: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 12) {
            summaryMetric("Median pitch", hz(session.pitchAnalysis?.medianHz ?? session.metrics.medianPitchHz), "equal.circle", "The middle reliable pitch measurement")
            summaryMetric("Average pitch", hz(session.pitchAnalysis?.averageHz ?? session.metrics.averagePitchHz), "waveform", "A robust average across reliable voiced frames")
            summaryMetric("Comfortable range", comfortableRange, "arrow.left.and.right", "The 10th to 90th percentile range")
            summaryMetric("Analysis confidence", confidenceLabel, confidenceSymbol, "Measurement confidence, not a rating of your voice")
        }
    }

    private func summaryMetric(_ title: String, _ value: String, _ symbol: String, _ explanation: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: symbol).font(.system(size: 17, weight: .semibold)).foregroundStyle(AIscendTheme.Colors.accentMint)
            Text(value).font(.system(.title3, design: .rounded, weight: .bold)).foregroundStyle(AIscendTheme.Colors.textPrimary).monospacedDigit().minimumScaleFactor(0.8)
            Text(title).aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
        }
        .frame(maxWidth: .infinity, minHeight: 108, alignment: .topLeading)
        .padding(14)
        .aiscendPanel(.standard)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue("\(value). \(explanation)")
    }

    private func contourCard(_ pitch: PitchAnalysisResult) -> some View {
        let points = VoiceResultsPresentation.contourPoints(from: pitch.contour)
        let selected = selectedTime.flatMap { VoiceResultsPresentation.nearestPoint(to: $0, in: points) }
        let domain = VoiceResultsPresentation.chartDomain(points: points, comfortableLow: pitch.percentile10Hz, comfortableHigh: pitch.percentile90Hz, median: pitch.medianHz)

        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Speaking pitch over time").aiscendTextStyle(.cardTitle)
                    Text("Drag across the chart to inspect reliable voiced frames.").aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                }
                Spacer()
                if let selected {
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(hz(selected.frequencyHz)).font(.system(size: 17, weight: .bold, design: .rounded)).monospacedDigit()
                        Text(String(format: "%.1f sec", selected.timestampSeconds)).aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                    }.accessibilityElement(children: .combine)
                }
            }

            Chart {
                if let low = pitch.percentile10Hz, let high = pitch.percentile90Hz {
                    RectangleMark(
                        xStart: .value("Start", 0), xEnd: .value("End", max(session.durationSeconds, points.last?.timestampSeconds ?? 0)),
                        yStart: .value("Comfortable low", low), yEnd: .value("Comfortable high", high)
                    ).foregroundStyle(AIscendTheme.Colors.accentMint.opacity(0.10))
                }
                if let median = pitch.medianHz {
                    RuleMark(y: .value("Median", median))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [5, 4]))
                }
                ForEach(points) { point in
                    LineMark(
                        x: .value("Time", point.timestampSeconds),
                        y: .value("Pitch", point.frequencyHz),
                        series: .value("Voiced segment", point.segment)
                    )
                    .foregroundStyle(AIscendTheme.Colors.accentMint)
                    .interpolationMethod(.linear)
                    if point.isLowConfidence {
                        PointMark(x: .value("Time", point.timestampSeconds), y: .value("Pitch", point.frequencyHz))
                            .foregroundStyle(AIscendTheme.Colors.accentGlow)
                            .symbol(.diamond)
                            .symbolSize(24)
                    }
                }
                if let selected {
                    RuleMark(x: .value("Selected time", selected.timestampSeconds))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary.opacity(0.7))
                    PointMark(x: .value("Selected time", selected.timestampSeconds), y: .value("Selected pitch", selected.frequencyHz))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .symbolSize(54)
                }
            }
            .chartYScale(domain: domain)
            .chartXAxisLabel("Recording time (seconds)")
            .chartYAxisLabel("Pitch (Hz)")
            .chartXAxis { AxisMarks(values: .automatic(desiredCount: 5)) { AxisGridLine(); AxisTick(); AxisValueLabel() } }
            .chartYAxis { AxisMarks(position: .leading, values: .automatic(desiredCount: 5)) { AxisGridLine(); AxisTick(); AxisValueLabel() } }
            .chartXSelection(value: $selectedTime)
            .frame(height: 240)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Pitch contour chart")
            .accessibilityValue(chartSummary(pitch, points: points))

            HStack(spacing: 16) {
                chartLegend(symbol: "rectangle.fill", title: "Comfortable range", color: AIscendTheme.Colors.accentMint.opacity(0.45))
                chartLegend(symbol: "diamond.fill", title: "Lower confidence", color: AIscendTheme.Colors.accentGlow)
                chartLegend(symbol: "minus", title: "Median", color: AIscendTheme.Colors.textSecondary)
            }.fixedSize(horizontal: false, vertical: true)
        }
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel(.hero)
    }

    private func chartLegend(symbol: String, title: String, color: Color) -> some View {
        Label { Text(title).font(.caption2).foregroundStyle(AIscendTheme.Colors.textSecondary) } icon: {
            Image(systemName: symbol).font(.caption2).foregroundStyle(color)
        }.accessibilityElement(children: .combine)
    }

    private var lowConfidenceCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Measurement confidence is limited", systemImage: "waveform.badge.exclamationmark")
                .font(AIscendTheme.Typography.cardTitle).foregroundStyle(AIscendTheme.Colors.warning)
            Text("We could not confidently measure this recording. Try again in a quieter room and speak at a comfortable volume.")
                .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
        }.padding(AIscendTheme.Spacing.large).aiscendPanel(.standard)
    }

    private var whatWentWellCard: some View {
        sectionCard(title: "What went well", symbol: "checkmark.circle", color: AIscendTheme.Colors.accentMint) {
            let strengths = Array((session.coaching?.strengths ?? []).prefix(3))
            if strengths.isEmpty {
                Text("This session created a useful baseline. Repeating the same prompt will make future comparisons more meaningful.")
                    .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
            } else {
                ForEach(strengths) { point in bullet(point.observation, symbol: "checkmark") }
            }
        }
    }

    private var priorityCard: some View {
        sectionCard(title: "Main training priority", symbol: "target", color: AIscendTheme.Colors.accentGlow) {
            if let priority = primaryPriority {
                Text(priority.recommendation).aiscendTextStyle(.body, color: AIscendTheme.Colors.textPrimary)
                Text(priority.observation).aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
            } else {
                Text(session.coaching?.nextSessionGoal ?? "Repeat the same prompt while keeping your voice relaxed and comfortable.")
                    .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
            }
        }
    }

    private func exerciseCard(_ exercise: VoiceExercise) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: exercise.symbol).font(.system(size: 22, weight: .semibold)).foregroundStyle(AIscendTheme.Colors.accentMint).frame(width: 32)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Recommended exercise").aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.accentMint)
                    Text(exercise.title).aiscendTextStyle(.sectionTitle)
                    Text("\(duration(exercise.durationSeconds)) · \(exercise.repetitions) \(exercise.repetitions == 1 ? "round" : "repetitions")")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                }
            }
            Text("Why this was selected").aiscendTextStyle(.cardTitle)
            Text(primaryPriority?.recommendation ?? exercise.goal).aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(exercise.instructions.prefix(3).enumerated()), id: \.offset) { index, instruction in
                    HStack(alignment: .top, spacing: 10) {
                        Text("\(index + 1)").font(.caption.bold()).foregroundStyle(Color.black).frame(width: 22, height: 22).background(Circle().fill(AIscendTheme.Colors.accentMint))
                        Text(instruction).aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    }
                }
            }
            if let onStartExercise {
                Button { Task { await onStartExercise(exercise.id) } } label: {
                    AIscendButtonLabel(title: "Start \(exercise.title)", leadingSymbol: "play.fill")
                }.buttonStyle(AIscendButtonStyle(variant: .primary)).disabled(isActionRunning)
            }
        }.padding(AIscendTheme.Spacing.large).aiscendPanel(.hero)
    }

    @ViewBuilder private var comparisonCard: some View {
        if let comparison = VoiceResultsPresentation.thirtyDayComparison(current: session, history: comparisonHistory) {
            VStack(alignment: .leading, spacing: 13) {
                Text("Compared with your 30-day average").aiscendTextStyle(.cardTitle)
                Text("Based on \(comparison.comparableSessionCount) comparable, sufficiently confident \(comparison.comparableSessionCount == 1 ? "session" : "sessions").")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                comparisonRow("Median pitch", comparison.pitch, "waveform")
                comparisonRow("Pitch stability", comparison.stability, "metronome")
                comparisonRow("Speaking pace", comparison.pace, "gauge.with.dots.needle.50percent")
                Text("These are neutral changes, not good-or-bad ratings. Day-to-day pitch varies with condition, setting, and microphone.")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
            }.padding(AIscendTheme.Spacing.large).aiscendPanel(.standard)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Text("Comparison").aiscendTextStyle(.cardTitle)
                Text("Complete more comparable recordings to see a 30-day comparison. Using the same prompt and setup helps.")
                    .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
            }.padding(AIscendTheme.Spacing.large).aiscendPanel(.muted)
        }
    }

    private func comparisonRow(_ title: String, _ value: String, _ symbol: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).foregroundStyle(AIscendTheme.Colors.accentMint).frame(width: 22)
            Text(title).aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
            Spacer()
            Text(value).font(.system(size: 14, weight: .semibold, design: .rounded)).foregroundStyle(AIscendTheme.Colors.textPrimary).multilineTextAlignment(.trailing)
        }.accessibilityElement(children: .combine)
    }

    private var measurementCard: some View {
        DisclosureGroup(isExpanded: $showsMeasurementDetails) {
            VStack(alignment: .leading, spacing: 13) {
                explanation("Fundamental frequency", "The repeating rate detected in a voiced sound, shown here in hertz.")
                explanation("Voiced frames", "Short parts of the recording where pitch could be measured reliably. Gaps represent silence or uncertain audio.")
                explanation("Median pitch", "The middle reliable pitch value, which is less affected by brief extremes.")
                explanation("Comfortable range", "The 10th–90th percentile of reliable frames, not the single lowest and highest readings.")
                explanation("Measurement confidence", "A combined estimate based on voiced coverage, noise, tracking consistency, duration, clipping, and silence. It does not rate your voice.")
                Text("Semitone comparisons use A4 = 440 Hz and 12 × log₂(frequency ÷ 440).")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
            }.padding(.top, 14)
        } label: {
            Label("How this was measured", systemImage: "info.circle")
                .font(AIscendTheme.Typography.cardTitle).foregroundStyle(AIscendTheme.Colors.textPrimary)
        }.tint(AIscendTheme.Colors.accentMint).padding(AIscendTheme.Spacing.large).aiscendPanel(.standard)
    }

    private var detailedMetricsCard: some View {
        DisclosureGroup(isExpanded: $showsDetailedMetrics) {
            VStack(spacing: 10) {
                detailRow("Observed reliable low", hz(session.pitchAnalysis?.minimumReliableHz ?? session.metrics.minimumPitchHz))
                detailRow("Observed reliable high", hz(session.pitchAnalysis?.maximumReliableHz ?? session.metrics.maximumPitchHz))
                detailRow("Pitch range", session.pitchAnalysis?.rangeSemitones.map { String(format: "%.1f semitones", $0) } ?? "—")
                detailRow("Pitch variation", session.pitchAnalysis?.standardDeviationSemitones.map { String(format: "%.1f semitones SD", $0) } ?? "—")
                detailRow("Pitch stability", score(session.metrics.vocalStabilityScore))
                detailRow("Estimated resonance", score(session.metrics.estimatedResonanceScore))
                detailRow("Speaking pace", session.metrics.speakingRateWordsPerMinute.map { "\(Int($0.rounded())) words per minute" } ?? "—")
                detailRow("Average pause", session.metrics.averagePauseDuration.map { String(format: "%.1f seconds", $0) } ?? "—")
                detailRow("Voiced frames", String(format: "%.0f%%", session.pitchAnalysis?.voicedFramePercentage ?? session.metrics.voicedPercentage ?? 0))
            }.padding(.top, 12)
        } label: {
            Label("View detailed metrics", systemImage: "slider.horizontal.3")
                .font(AIscendTheme.Typography.cardTitle).foregroundStyle(AIscendTheme.Colors.textPrimary)
        }.tint(AIscendTheme.Colors.accentMint).padding(AIscendTheme.Spacing.large).aiscendPanel(.muted)
    }

    @ViewBuilder private var safetyWarnings: some View {
        ForEach(session.coaching?.safetyWarnings ?? [], id: \.self) { warning in
            Label(warning, systemImage: "exclamationmark.shield.fill")
                .font(AIscendTheme.Typography.caption).foregroundStyle(AIscendTheme.Colors.warning)
                .padding(AIscendTheme.Spacing.mediumLarge).frame(maxWidth: .infinity, alignment: .leading).aiscendPanel(.muted)
        }
    }

    private var actionSection: some View {
        VStack(spacing: 12) {
            if let onSave, !isSaved {
                Button { Task { await onSave() } } label: { AIscendButtonLabel(title: "Save Session", leadingSymbol: "bookmark.fill") }
                    .buttonStyle(AIscendButtonStyle(variant: .primary)).disabled(isActionRunning)
            } else if isSaved {
                Label("Session saved to your history", systemImage: "checkmark.circle.fill")
                    .font(AIscendTheme.Typography.caption).foregroundStyle(AIscendTheme.Colors.accentMint)
                    .frame(maxWidth: .infinity, alignment: .center)
            }

            ShareLink(item: shareText) {
                AIscendButtonLabel(title: "Share Metrics Only", leadingSymbol: "square.and.arrow.up")
            }
            .buttonStyle(AIscendButtonStyle(variant: .secondary))
            .accessibilityHint("Shares a text summary without audio")

            HStack(spacing: 12) {
                if onRetake != nil {
                    Button { confirmsRetake = true } label: { Label("Retake", systemImage: "arrow.counterclockwise").frame(maxWidth: .infinity, minHeight: 48) }
                        .buttonStyle(.bordered).tint(AIscendTheme.Colors.accentMint).disabled(isActionRunning)
                }
                if onDeleteRecording != nil, session.audioStoragePath != nil {
                    Button { confirmsRecordingDeletion = true } label: { Label("Delete audio", systemImage: "trash").frame(maxWidth: .infinity, minHeight: 48) }
                        .buttonStyle(.bordered).tint(AIscendTheme.Colors.warning).disabled(isActionRunning)
                }
            }
            if isActionRunning { HStack { AIscendLoadingIndicator(); Text("Updating session…").aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted) }.frame(maxWidth: .infinity) }
        }
    }

    private func sectionCard<Content: View>(title: String, symbol: String, color: Color, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(title, systemImage: symbol).font(AIscendTheme.Typography.sectionTitle).foregroundStyle(color)
            content()
        }.padding(AIscendTheme.Spacing.large).frame(maxWidth: .infinity, alignment: .leading).aiscendPanel(.standard)
    }

    private func bullet(_ text: String, symbol: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol).font(.caption.bold()).foregroundStyle(AIscendTheme.Colors.accentMint).frame(width: 18, height: 18)
            Text(text).aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
        }
    }

    private func explanation(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).aiscendTextStyle(.cardTitle)
            Text(text).aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
        }
    }

    private func detailRow(_ title: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
            Spacer(minLength: 12)
            Text(value).font(.system(size: 14, weight: .semibold, design: .rounded)).foregroundStyle(AIscendTheme.Colors.textPrimary).multilineTextAlignment(.trailing)
        }.accessibilityElement(children: .combine)
    }

    private var primaryPriority: VoiceCoachingPoint? { session.coaching?.priorities.first }
    private var recommendedExercise: VoiceExercise? {
        let id = primaryPriority?.exerciseIds.first ?? session.coaching?.recommendedExercises.first
        return id.flatMap { VoiceExercise.exercise(for: $0) }
    }
    private var confidence: Double { session.pitchAnalysis?.confidenceScore ?? session.metrics.confidenceScore }
    private var hasAuthoritativePitch: Bool { session.pitchAnalysis?.hasAuthoritativeSummary ?? (confidence >= PitchAnalysisResult.authoritativeConfidenceThreshold) }
    private var confidenceLabel: String { confidence >= 0.80 ? "High" : confidence >= 0.60 ? "Moderate" : "Limited" }
    private var confidenceSymbol: String { confidence >= 0.80 ? "checkmark.shield.fill" : confidence >= 0.60 ? "shield.lefthalf.filled" : "exclamationmark.shield.fill" }
    private var comfortableRange: String {
        guard let low = session.pitchAnalysis?.percentile10Hz, let high = session.pitchAnalysis?.percentile90Hz else { return "—" }
        return "\(Int(low.rounded()))–\(Int(high.rounded())) Hz"
    }
    private var shareText: String {
        """
        AIscend VoiceMaxxing metrics
        Date: \(session.createdAt.formatted(date: .abbreviated, time: .shortened))
        Median pitch: \(hz(session.pitchAnalysis?.medianHz ?? session.metrics.medianPitchHz))
        Average pitch: \(hz(session.pitchAnalysis?.averageHz ?? session.metrics.averagePitchHz))
        Comfortable range: \(comfortableRange)
        Pitch stability: \(score(session.metrics.vocalStabilityScore))
        Analysis confidence: \(confidenceLabel) (\(Int((confidence * 100).rounded()))%)

        Approximate acoustic measurements. No audio is included.
        """
    }

    private func chartSummary(_ pitch: PitchAnalysisResult, points: [VoiceContourPoint]) -> String {
        let lowerConfidenceCount = points.filter(\.isLowConfidence).count
        return "\(points.count) reliable voiced measurements over \(String(format: "%.1f", session.durationSeconds)) seconds. Median \(hz(pitch.medianHz)). Comfortable range \(comfortableRange). \(lowerConfidenceCount) lower-confidence points are marked with diamonds. Silence appears as gaps."
    }
    private func hz(_ value: Double?) -> String { value.map { hz($0) } ?? "—" }
    private func hz(_ value: Double) -> String { "\(Int(value.rounded())) Hz" }
    private func score(_ value: Double?) -> String { value.map { "\(Int($0.rounded())) / 100" } ?? "—" }
    private func duration(_ seconds: Int) -> String { seconds >= 60 ? "\(seconds / 60) min \(seconds % 60 == 0 ? "" : "\(seconds % 60) sec")" : "\(seconds) sec" }
}

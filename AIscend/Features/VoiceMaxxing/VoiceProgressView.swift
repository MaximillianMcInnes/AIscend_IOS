import Charts
import SwiftUI

struct VoiceProgressView: View {
    @ObservedObject var store: VoiceSessionStore
    @Environment(\.dismiss) private var dismiss
    @State private var filter = VoiceProgressTimeFilter.thirtyDays
    @State private var metric = VoiceProgressMetric.averagePitch
    @State private var rollingWindow = VoiceRollingWindow.sevenSessions
    @State private var selectedSession: VoiceSession?
    @State private var calendarMonth = Date.now

    var body: some View {
        VoiceScrollScreen(title: "Voice progress", subtitle: "Long-term personal trends", onBack: { dismiss() }) {
            timeFilters
            summaryCard
            chartControls
            progressChart
            consistencyCard
            comparisonsCard
            personalBests
            activityCalendar
            if store.settings.showProgressAchievements { achievementCard }
            variationExplanation
        }
        .sheet(item: $selectedSession) { session in
            NavigationStack { VoiceAnalysisResultsView(session: session) }.preferredColorScheme(.dark)
        }
    }

    private var filteredSessions: [VoiceSession] { VoiceProgressAnalytics.filtered(store.sessions, by: filter) }
    private var points: [VoiceProgressPoint] { VoiceProgressAnalytics.points(filteredSessions, metric: metric, rollingWindow: rollingWindow) }
    private var summary: VoiceProgressSummary { VoiceProgressAnalytics.summary(store.sessions) }
    private var latest: VoiceSession? { store.sessions.first }
    private var previous: VoiceSession? { store.sessions.dropFirst().first }

    private var timeFilters: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(VoiceProgressTimeFilter.allCases) { item in
                    Button(item.title) { filter = item }
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(filter == item ? Color.black : AIscendTheme.Colors.textSecondary)
                        .padding(.horizontal, 15).frame(minHeight: 44)
                        .background(Capsule().fill(filter == item ? AIscendTheme.Colors.accentMint : AIscendTheme.Colors.surfaceHighlight))
                        .buttonStyle(.plain).accessibilityAddTraits(filter == item ? .isSelected : [])
                }
            }
        }.accessibilityLabel("Progress time range")
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Progress summary").aiscendTextStyle(.sectionTitle)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                summaryMetric("Sessions", "\(summary.sessionCount)", "waveform")
                summaryMetric("Training", String(format: "%.1f min", summary.totalTrainingMinutes), "timer")
                summaryMetric("Current streak", "\(summary.currentStreakDays) days", "flame")
                summaryMetric("Longest streak", "\(summary.longestStreakDays) days", "flame.fill")
                summaryMetric("Exercises", "\(completedExerciseCount)", "figure.mind.and.body")
                summaryMetric("Avg comfort", summary.averageComfortScore.map { String(format: "%.1f/5", $0) } ?? "—", "face.smiling")
            }
            HStack(spacing: 16) {
                Label("\(strainReportCount) strain reports", systemImage: "exclamationmark.triangle")
                Label("\(hoarsenessReportCount) hoarseness reports", systemImage: "waveform.slash")
            }.font(AIscendTheme.Typography.caption).foregroundStyle(AIscendTheme.Colors.textMuted)
        }.padding(AIscendTheme.Spacing.large).aiscendPanel(.hero)
    }

    private var chartControls: some View {
        VStack(spacing: 10) {
            Picker("Metric", selection: $metric) { ForEach(VoiceProgressMetric.allCases) { Text($0.title).tag($0) } }.pickerStyle(.menu)
            Picker("Rolling average", selection: $rollingWindow) { ForEach(VoiceRollingWindow.allCases) { Text($0.title).tag($0) } }.pickerStyle(.segmented)
        }.tint(AIscendTheme.Colors.accentMint).padding(AIscendTheme.Spacing.mediumLarge).aiscendPanel(.standard)
    }

    private var progressChart: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack { Text(metric.title).aiscendTextStyle(.cardTitle); Spacer(); Text(metric.unit).aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted) }
            if points.isEmpty {
                ContentUnavailableView("No measurements", systemImage: "chart.xyaxis.line", description: Text("No \(metric.title.lowercased()) values are available in this period."))
                    .frame(minHeight: 220)
            } else {
                Chart {
                    ForEach(points) { point in
                        LineMark(x: .value("Date", point.session.createdAt), y: .value(metric.unit, point.value), series: .value("Series", "Sessions"))
                            .foregroundStyle(AIscendTheme.Colors.textMuted.opacity(0.38)).lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 4]))
                        PointMark(x: .value("Date", point.session.createdAt), y: .value(metric.unit, point.value))
                            .foregroundStyle(point.isLowConfidence ? AIscendTheme.Colors.warning : AIscendTheme.Colors.accentMint)
                            .symbol(point.isLowConfidence ? .diamond : .circle).symbolSize(point.isLowConfidence ? 70 : 52)
                        if let rolling = point.rollingAverage {
                            LineMark(x: .value("Date", point.session.createdAt), y: .value(metric.unit, rolling), series: .value("Series", "Rolling average"))
                                .foregroundStyle(AIscendTheme.Colors.accentGlow).lineStyle(StrokeStyle(lineWidth: 3)).interpolationMethod(.catmullRom)
                        }
                    }
                }
                .chartYScale(domain: yDomain)
                .chartXScale(domain: chartDateDomain)
                .chartXAxis {
                    switch filter {
                    case .sevenDays:
                        AxisMarks(values: .stride(by: .day, count: 1)) {
                            AxisGridLine()
                            AxisTick()
                            AxisValueLabel(format: .dateTime.weekday(.narrow))
                        }
                    case .thirtyDays:
                        AxisMarks(values: .stride(by: .day, count: 7)) {
                            AxisGridLine()
                            AxisTick()
                            AxisValueLabel(format: .dateTime.month(.abbreviated).day())
                        }
                    case .threeMonths, .sixMonths:
                        AxisMarks(values: .stride(by: .month, count: 1)) {
                            AxisGridLine()
                            AxisTick()
                            AxisValueLabel(format: .dateTime.month(.abbreviated))
                        }
                    case .oneYear, .allTime:
                        AxisMarks(values: .automatic(desiredCount: 5)) {
                            AxisGridLine()
                            AxisTick()
                            AxisValueLabel(format: .dateTime.month(.abbreviated).year(.twoDigits))
                        }
                    }
                }
                .chartYAxisLabel(metric.unit)
                .chartYAxis { AxisMarks(position: .leading) }
                .chartLegend(position: .bottom, alignment: .leading)
                .chartGesture { proxy in
                    SpatialTapGesture().onEnded { gesture in
                        guard let date: Date = proxy.value(atX: gesture.location.x) else { return }
                        selectedSession = points.min { abs($0.session.createdAt.timeIntervalSince(date)) < abs($1.session.createdAt.timeIntervalSince(date)) }?.session
                    }
                }
                .frame(height: 280)
                .accessibilityLabel("\(metric.title) chart in \(metric.unit), including session points and a \(rollingWindow.title) rolling average")
                HStack(spacing: 14) {
                    Label("Reliable session", systemImage: "circle.fill").foregroundStyle(AIscendTheme.Colors.accentMint)
                    Label("Low confidence", systemImage: "diamond.fill").foregroundStyle(AIscendTheme.Colors.warning)
                }.font(AIscendTheme.Typography.caption)
                Text("Tap a session point to open its recording analysis. The axis is padded around the observed values and includes units; inspect the numeric differences rather than judging the line angle alone.")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
            }
        }.padding(AIscendTheme.Spacing.large).aiscendPanel(.standard)
    }

    private var consistencyCard: some View {
        let consistency = latest.map { VoiceProgressAnalytics.consistency(current: $0, reference: previous) }
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Recording consistency", systemImage: "checkmark.circle.trianglebadge.exclamationmark").font(AIscendTheme.Typography.cardTitle)
                Spacer()
                Text(consistency?.score.map { "\($0)%" } ?? "Limited").font(.system(size: 16, weight: .bold, design: .rounded))
            }
            if let consistency {
                Text(consistency.supportsStrongComparison ? "The latest two recordings are reasonably comparable." : "Treat differences cautiously because recording conditions were not sufficiently comparable.")
                    .aiscendTextStyle(.body, color: consistency.supportsStrongComparison ? AIscendTheme.Colors.success : AIscendTheme.Colors.warning)
                if !consistency.matchingFactors.isEmpty { Text("Matched: \(consistency.matchingFactors.joined(separator: ", ")).").aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary) }
                if !consistency.differingFactors.isEmpty { Text("Check: \(consistency.differingFactors.joined(separator: ", ")).").aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted) }
            }
        }.padding(AIscendTheme.Spacing.large).aiscendPanel(.standard)
    }

    private var comparisonsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Median pitch comparisons").aiscendTextStyle(.sectionTitle)
            comparisonRow("Previous session", baseline: previous?.metrics.medianPitchHz)
            comparisonRow("7-day average", baseline: averageMedian(days: 7))
            comparisonRow("30-day baseline", baseline: averageMedian(days: 30))
            comparisonRow("First baseline", baseline: firstBaselineMedian)
            Text("Higher and lower are descriptive only. A change is not labelled improvement unless recording consistency and supporting metrics agree.")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
        }.padding(AIscendTheme.Spacing.large).aiscendPanel(.standard)
    }

    private var personalBests: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Personal consistency").aiscendTextStyle(.sectionTitle)
            bestRow("Best vocal stability", maximum(\.vocalStabilityScore).map { "\(Int($0.rounded()))/100" } ?? "—", "metronome")
            bestRow("Most consistent comfortable range", VoiceProgressAnalytics.mostConsistentComfortableRange(store.sessions).map { String(format: "±%.2f st", $0) } ?? "Need 3 comparable samples", "arrow.left.and.right")
            bestRow("Longest training streak", "\(summary.longestStreakDays) days", "flame.fill")
        }.padding(AIscendTheme.Spacing.large).aiscendPanel(.hero)
    }

    private var activityCalendar: some View {
        let days = VoiceProgressAnalytics.calendarDays(store.sessions, month: calendarMonth)
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Button { calendarMonth = Calendar.current.date(byAdding: .month, value: -1, to: calendarMonth) ?? calendarMonth } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44) }.accessibilityLabel("Previous month")
                Spacer(); Text(calendarMonth.formatted(.dateTime.month(.wide).year())).aiscendTextStyle(.cardTitle); Spacer()
                Button { calendarMonth = Calendar.current.date(byAdding: .month, value: 1, to: calendarMonth) ?? calendarMonth } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44) }.accessibilityLabel("Next month")
            }.buttonStyle(.plain)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 7), spacing: 8) {
                ForEach(0..<calendarLeadingBlankCount, id: \.self) { _ in Color.clear.frame(height: 38).accessibilityHidden(true) }
                ForEach(days) { day in
                    VStack(spacing: 5) {
                        Text("\(Calendar.current.component(.day, from: day.date))").font(.system(size: 12, weight: Calendar.current.isDateInToday(day.date) ? .bold : .regular))
                        HStack(spacing: 2) { ForEach(Array(day.events).sorted { $0.rawValue < $1.rawValue }, id: \.self) { Circle().fill(calendarColor($0)).frame(width: 5, height: 5) } }
                    }.frame(maxWidth: .infinity, minHeight: 38).accessibilityElement(children: .ignore).accessibilityLabel(calendarLabel(day))
                }
            }
            Text("Mint recording · Blue exercise · Grey rest · Orange discomfort · Yellow low confidence")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
        }.padding(AIscendTheme.Spacing.large).aiscendPanel(.standard)
    }

    private var achievementCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack { Text("Achievements").aiscendTextStyle(.sectionTitle); Spacer(); Text("Optional").aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted) }
            ForEach(VoiceProgressAnalytics.achievements(store.sessions).filter(\.earned)) { item in
                HStack(spacing: 12) { Image(systemName: item.symbol).foregroundStyle(AIscendTheme.Colors.accentMint).frame(width: 30); VStack(alignment: .leading) { Text(item.title).aiscendTextStyle(.body); Text(item.detail).aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted) } }.accessibilityElement(children: .combine)
            }
            if VoiceProgressAnalytics.achievements(store.sessions).allSatisfy({ !$0.earned }) { Text("Achievements appear through consistent, comfortable practice—not by reaching a lower pitch.").aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary) }
        }.padding(AIscendTheme.Spacing.large).aiscendPanel(.standard)
    }

    private var variationExplanation: some View {
        Text("Day-to-day pitch can vary with morning voice, illness, fatigue, dehydration, vocal fry, microphone differences, posture, and background noise. Rolling averages reduce noise but do not remove these influences. Rest when your voice feels strained or hoarse.")
            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary).padding(AIscendTheme.Spacing.large).aiscendPanel(.muted)
    }

    private var completedExerciseCount: Int { store.sessions.filter { $0.context?.completedExerciseId != nil || $0.recordingType == .exercise }.count }
    private var firstBaselineMedian: Double? {
        let chronological = store.sessions.reversed()
        return chronological.first(where: { ($0.recordingType == .baseline || $0.recordingType == .standardPhrase) && $0.metrics.medianPitchHz != nil })?.metrics.medianPitchHz
            ?? chronological.first(where: { $0.metrics.medianPitchHz != nil })?.metrics.medianPitchHz
    }
    private var strainReportCount: Int { store.sessions.filter { $0.context?.reportedStrain == true }.count }
    private var hoarsenessReportCount: Int { store.sessions.filter { $0.context?.reportedHoarseness == true }.count }
    private var yDomain: ClosedRange<Double> {
        let values = points.flatMap { [$0.value, $0.rollingAverage].compactMap { $0 } }
        guard let low = values.min(), let high = values.max() else { return 0...1 }
        let minimumSpan: Double = metric.unit == "Hz" ? 10 : metric.unit == "%" ? 10 : 1
        let span = max(high - low, minimumSpan)
        return (low - span * 0.12)...(high + span * 0.12)
    }
    private var chartDateDomain: ClosedRange<Date> {
        if let range = VoiceProgressAnalytics.dateRange(for: filter) {
            return range
        }

        let dates = points.map(\.session.createdAt)
        guard let earliest = dates.min(), let latest = dates.max() else {
            return Date.now.addingTimeInterval(-86_400)...Date.now
        }

        if earliest == latest {
            return earliest.addingTimeInterval(-43_200)...latest.addingTimeInterval(43_200)
        }

        return earliest...latest
    }
    private func summaryMetric(_ title: String, _ value: String, _ symbol: String) -> some View { VStack(alignment: .leading, spacing: 5) { Image(systemName: symbol).foregroundStyle(AIscendTheme.Colors.accentMint); Text(value).font(.system(size: 19, weight: .bold, design: .rounded)).monospacedDigit(); Text(title).aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted) }.frame(maxWidth: .infinity, minHeight: 88, alignment: .topLeading).padding(12).background(RoundedRectangle(cornerRadius: 14).fill(AIscendTheme.Colors.surfaceHighlight)) }
    private func comparisonRow(_ label: String, baseline: Double?) -> some View { HStack { Text(label).aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary); Spacer(); Text(deltaText(current: latest?.metrics.medianPitchHz, baseline: baseline)).font(.system(size: 14, weight: .bold, design: .rounded)).monospacedDigit() } }
    private func deltaText(current: Double?, baseline: Double?) -> String { guard let current, let baseline else { return "—" }; let delta = current - baseline; return abs(delta) < 0.5 ? "No material change" : String(format: "%+.1f Hz (%+.2f st)", delta, 12 * log2(current / baseline)) }
    private func averageMedian(days: Int) -> Double? { let cutoff = Calendar.current.date(byAdding: .day, value: -days, to: .now) ?? .distantPast; let values = store.sessions.filter { $0.id != latest?.id && $0.createdAt >= cutoff && $0.metrics.confidenceScore >= PitchAnalysisResult.authoritativeConfidenceThreshold }.compactMap(\.metrics.medianPitchHz); return values.isEmpty ? nil : values.reduce(0, +) / Double(values.count) }
    private func maximum(_ keyPath: KeyPath<VoiceMetrics, Double?>) -> Double? { store.sessions.compactMap { $0.metrics[keyPath: keyPath] }.max() }
    private func bestRow(_ title: String, _ value: String, _ symbol: String) -> some View { HStack { Image(systemName: symbol).foregroundStyle(AIscendTheme.Colors.accentMint).frame(width: 30); Text(title).aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary); Spacer(); Text(value).font(.system(size: 14, weight: .bold, design: .rounded)).multilineTextAlignment(.trailing) } }
    private func calendarColor(_ event: VoiceCalendarEventKind) -> Color { switch event { case .recording: AIscendTheme.Colors.accentMint; case .exercise: AIscendTheme.Colors.accentGlow; case .rest: AIscendTheme.Colors.textMuted; case .discomfort: AIscendTheme.Colors.error; case .lowConfidence: AIscendTheme.Colors.warning } }
    private func calendarLabel(_ day: VoiceCalendarDay) -> String { let events = day.events.map(\.rawValue).sorted().joined(separator: ", "); return "\(day.date.formatted(date: .abbreviated, time: .omitted)): \(events.isEmpty ? "no tracked activity" : events)" }
    private var calendarLeadingBlankCount: Int { guard let first = Calendar.current.dateInterval(of: .month, for: calendarMonth)?.start else { return 0 }; return max(0, Calendar.current.component(.weekday, from: first) - Calendar.current.firstWeekday) % 7 }
}

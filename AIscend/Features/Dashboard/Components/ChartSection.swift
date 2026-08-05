//
//  ChartSection.swift
//  AIscend
//

import Charts
import SwiftUI

#if canImport(FirebaseFirestore)
import FirebaseFirestore
#endif

struct DashboardScanTrendPoint: Identifiable {
    let id: String
    let label: String
    let actual: Double?
    let predicted: Double?
}

struct DashboardScanTrendModel {
    let points: [DashboardScanTrendPoint]
    let scanCount: Int
    let latestScore: Double
    let latestScanDate: Date?

    var bestScore: Double {
        points.compactMap(\.actual).max() ?? latestScore
    }

    var highlightedPoint: DashboardScanTrendPoint {
        points.last(where: { $0.actual != nil })
            ?? points.first(where: { $0.predicted != nil })
            ?? DashboardScanTrendPoint(id: "now", label: "Now", actual: latestScore, predicted: nil)
    }

    var highlightedScore: Double {
        highlightedPoint.actual ?? highlightedPoint.predicted ?? latestScore
    }

    var predictedScore: Double {
        points.last(where: { $0.predicted != nil })?.predicted
            ?? highlightedScore
    }

    var hasScanInLastMonth: Bool {
        guard let latestScanDate else {
            return false
        }

        let threshold = Calendar.current.date(byAdding: .month, value: -1, to: .now) ?? .now
        return latestScanDate >= threshold
    }

}

enum DashboardScanTrendPhase {
    case idle
    case loading
    case loaded(DashboardScanTrendModel)
    case empty
    case failed(String)
}

@MainActor
final class DashboardScanTrendStore: ObservableObject {
    @Published private(set) var phase: DashboardScanTrendPhase = .idle
    private let repository: ScanResultsRepositoryProtocol

    #if canImport(FirebaseFirestore)
    private let firestore: Firestore
    #endif

    init(repository: ScanResultsRepositoryProtocol = ScanResultsRepository()) {
        self.repository = repository

        #if canImport(FirebaseFirestore)
        self.firestore = Firestore.firestore()
        #endif
    }

    func loadScans(for user: SessionUser?) async {
        if case .loaded = phase {
            // Keep the current graph in place while fresh records are fetched.
        } else {
            phase = .loading
        }

        let cachedRecords = await repository.loadPersistedArchive()
        if let cachedModel = DashboardScanTrendBuilder.model(from: cachedRecords) {
            phase = .loaded(cachedModel)
        } else if user == nil {
            phase = .empty
            return
        }

        guard let user else {
            return
        }

        guard await AIscendNetworkRefreshPolicy.allowsRemoteFetch() else {
            if case .loading = phase {
                phase = .empty
            }
            return
        }

        do {
            #if canImport(FirebaseFirestore)
            let records = try await fetchScanRecords(for: user)

            for record in records {
                await repository.storeLatestPersistedResult(record)
            }

            let mergedRecords = DashboardScanTrendBuilder.mergedRecords(
                cached: cachedRecords,
                remote: records
            )

            guard let model = DashboardScanTrendBuilder.model(from: mergedRecords) else {
                if case .loading = phase {
                    phase = .empty
                }
                return
            }

            phase = .loaded(model)
            #else
            if case .loading = phase {
                phase = .empty
            }
            #endif
        } catch {
            if case .loaded = phase {
                return
            }

            let message = (error as NSError).localizedDescription.trimmingCharacters(in: .whitespacesAndNewlines)
            phase = .failed(message.isEmpty ? "AIScend could not load your scan trend right now." : message)
        }
    }

    #if canImport(FirebaseFirestore)
    private func fetchScanRecords(for user: SessionUser) async throws -> [PersistedScanRecord] {
        var documentsByID: [String: QueryDocumentSnapshot] = [:]

        let uidSnapshot = try await firestore
            .collection("Scans")
            .whereField("ownerUid", isEqualTo: user.id)
            .getDocuments()

        for document in uidSnapshot.documents {
            documentsByID[document.documentID] = document
        }

        if let email = user.email?.trimmingCharacters(in: .whitespacesAndNewlines),
           !email.isEmpty
        {
            do {
                let legacySnapshot = try await firestore
                    .collection("Scans")
                    .whereField("email", isEqualTo: email)
                    .getDocuments()

                for document in legacySnapshot.documents where document.data()["ownerUid"] == nil {
                    documentsByID[document.documentID] = document
                }
            } catch {
                #if DEBUG
                print("AIScend legacy scan trend lookup skipped:", error.localizedDescription)
                #endif
            }
        }

        return documentsByID.values
            .compactMap(ScanArchiveRecordBuilder.item(from:))
            .map(\.record)
            .filter(\.isDisplayable)
            .sorted {
                ($0.savedAt ?? .distantPast) < ($1.savedAt ?? .distantPast)
            }
    }
    #endif
}

struct DashboardRawScanPoint {
    let date: Date
    let score: Double
}

enum DashboardScanTrendBuilder {
    private static let calendar = Calendar(identifier: .gregorian)

    private static let monthFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM"
        return formatter
    }()

    static func model(from scans: [DashboardRawScanPoint]) -> DashboardScanTrendModel? {
        let sortedScans = scans
            .filter { $0.score.isFinite }
            .map {
                DashboardRawScanPoint(
                    date: $0.date,
                    score: min(100, max(0, $0.score))
                )
            }
            .sorted { $0.date < $1.date }
        guard let firstScan = sortedScans.first, let lastScan = sortedScans.last else {
            return nil
        }

        let now = Date()
        let nowKey = monthKey(for: now)
        let endKey = yearEndKey(for: now)
        let firstKey = monthKey(for: firstScan.date)
        let monthKeys = keysBetween(startKey: firstKey, endKey: endKey)
        let grouped = Dictionary(grouping: sortedScans, by: { monthKey(for: $0.date) })
        let lastActualKey = monthKey(for: lastScan.date)

        let basePoints = monthKeys.map { key in
            let scores = grouped[key]?.map(\.score) ?? []
            let average = scores.isEmpty ? nil : scores.reduce(0, +) / Double(scores.count)
            return DashboardScanTrendPoint(
                id: key,
                label: monthLabel(from: key),
                actual: key <= nowKey ? average : nil,
                predicted: nil
            )
        }

        guard let lastActualIndex = monthKeys.lastIndex(where: { $0 <= min(nowKey, lastActualKey) && grouped[$0]?.isEmpty == false }) else {
            return nil
        }

        let lastActualValue = grouped[monthKeys[lastActualIndex]]?.map(\.score).average ?? lastScan.score
        let target = computeTarget(from: lastActualValue)
        let stepsToYearEnd = max(0, basePoints.count - 1 - lastActualIndex)
        let forecast = planToTargetSharper(
            start: lastActualValue,
            target: target,
            steps: stepsToYearEnd,
            closeFraction: 0.9,
            alpha: 0.6,
            power: 1.6
        )

        let points = basePoints.enumerated().map { index, point in
            if index < lastActualIndex {
                return point
            }

            if index == lastActualIndex {
                return DashboardScanTrendPoint(
                    id: point.id,
                    label: point.label,
                    actual: point.actual,
                    predicted: lastActualValue
                )
            }

            let forecastIndex = index - lastActualIndex - 1
            let rawPrediction = forecast.indices.contains(forecastIndex)
                ? forecast[forecastIndex]
                : lastActualValue

            return DashboardScanTrendPoint(
                id: point.id,
                label: point.label,
                actual: point.actual,
                predicted: min(100, max(lastActualValue, rawPrediction))
            )
        }

        return DashboardScanTrendModel(
            points: points,
            scanCount: sortedScans.count,
            latestScore: lastActualValue,
            latestScanDate: lastScan.date
        )
    }

    static func model(from records: [PersistedScanRecord]) -> DashboardScanTrendModel? {
        let points = records
            .filter(\.isDisplayable)
            .compactMap { record -> DashboardRawScanPoint? in
                let score = record.payload.scores.overall
                    ?? record.payload.scores.potential
                    ?? record.overallScore

                guard score.isFinite else {
                    return nil
                }

                return DashboardRawScanPoint(
                    date: record.savedAt ?? .now,
                    score: score
                )
            }

        return model(from: points)
    }

    static func mergedRecords(
        cached: [PersistedScanRecord],
        remote: [PersistedScanRecord]
    ) -> [PersistedScanRecord] {
        var recordsByIdentity: [String: PersistedScanRecord] = [:]

        for record in cached + remote where record.isDisplayable {
            let scanID = record.meta.scanId?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let identity = scanID.flatMap { $0.isEmpty ? nil : $0 }
                ?? record.archiveFingerprint
            let existingDate = recordsByIdentity[identity]?.savedAt ?? .distantPast
            let incomingDate = record.savedAt ?? .distantPast

            if recordsByIdentity[identity] == nil || incomingDate >= existingDate {
                recordsByIdentity[identity] = record
            }
        }

        return recordsByIdentity.values.sorted {
            ($0.savedAt ?? .distantPast) < ($1.savedAt ?? .distantPast)
        }
    }

    static func score(from object: [String: Any]) -> Double? {
        let candidates: [Any?] = [
            object["overallScore"],
            object["overall"],
            object["score"]
        ]

        for candidate in candidates {
            if let number = candidate as? NSNumber {
                return number.doubleValue
            }

            if let value = candidate as? Double {
                return value
            }

            if let value = candidate as? Int {
                return Double(value)
            }

            if let string = candidate as? String, let value = Double(string) {
                return value
            }
        }

        return nil
    }

    static func date(from object: [String: Any]) -> Date? {
        let candidates: [Any?] = [
            object["createdAt"],
            object["savedAt"],
            object["updatedAt"]
        ]

        for candidate in candidates {
            if let date = candidate as? Date {
                return date
            }

            #if canImport(FirebaseFirestore)
            if let timestamp = candidate as? Timestamp {
                return timestamp.dateValue()
            }
            #endif

            if let seconds = candidate as? TimeInterval {
                return Date(timeIntervalSince1970: seconds)
            }

            if let string = candidate as? String {
                if let date = ISO8601DateFormatter().date(from: string) {
                    return date
                }
            }
        }

        return nil
    }

    private static func monthKey(for date: Date) -> String {
        let components = calendar.dateComponents([.year, .month], from: date)
        let year = components.year ?? 1970
        let month = components.month ?? 1
        return "\(year)-\(String(format: "%02d", month))"
    }

    private static func yearEndKey(for date: Date) -> String {
        let year = calendar.component(.year, from: date)
        return "\(year)-12"
    }

    private static func monthLabel(from key: String) -> String {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 2,
              let date = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: 1))
        else {
            return key
        }

        return monthFormatter.string(from: date)
    }

    private static func keysBetween(startKey: String, endKey: String) -> [String] {
        var keys: [String] = []
        var current = startKey

        while current <= endKey {
            keys.append(current)
            current = addMonths(to: current, count: 1)
        }

        return keys
    }

    private static func addMonths(to key: String, count: Int) -> String {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 2,
              let date = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: 1)),
              let shifted = calendar.date(byAdding: .month, value: count, to: date)
        else {
            return key
        }

        return monthKey(for: shifted)
    }

    private static func planToTargetSharper(
        start: Double,
        target: Double,
        steps: Int,
        closeFraction: Double,
        alpha: Double,
        power: Double
    ) -> [Double] {
        guard steps > 0 else {
            return []
        }

        let target = max(target, start + 0.1)
        let count = max(1, steps)
        let strength = min(1, max(0, closeFraction * alpha))

        return (1...steps).map { step in
            let x = Double(step) / Double(count)
            let easedProgress = 1 - pow(1 - x, power)
            return start + (target - start) * easedProgress * strength
        }
    }

    private static func computeTarget(from lastScore: Double) -> Double {
        let scaled = 90 + (lastScore - 50) * 0.32
        return min(99, max(lastScore + 8, min(98, scaled)))
    }

}

private extension Array where Element == Double {
    var average: Double? {
        isEmpty ? nil : reduce(0, +) / Double(count)
    }
}

struct ChartSection: View {
    let snapshot: DashboardSnapshot
    var trendPhase: DashboardScanTrendPhase = .idle
    var onOpenScan: () -> Void = {}
    var onOpenProgress: () -> Void = {}

    @State private var selectedRange: DashboardTrendRange = .yearly

    private var rangeSelection: Binding<DashboardTrendRange> {
        Binding(
            get: { selectedRange },
            set: { selectedRange = $0 }
        )
    }

    private var liveTrendModel: DashboardScanTrendModel? {
        if case .loaded(let model) = trendPhase {
            return model
        }

        return nil
    }

    private var chartModel: DashboardScanTrendModel? {
        liveTrendModel
    }

    private var isLoading: Bool {
        if case .loading = trendPhase {
            return true
        }

        return false
    }

    private var displayedPoints: [DashboardTrendPlotPoint] {
        let points: [DashboardScanTrendPoint]

        switch selectedRange {
        case .monthly:
            points = chartModel.map { monthlyPoints(from: $0.points) } ?? []
        case .yearly:
            points = chartModel.map { yearlyPoints(from: $0.points) } ?? []
        }

        return points.enumerated().map { index, point in
            DashboardTrendPlotPoint(index: index, point: point)
        }
    }

    private var finiteDisplayedPoints: [DashboardTrendPlotPoint] {
        displayedPoints.filter { plotPoint in
            let values = [plotPoint.point.actual, plotPoint.point.predicted].compactMap { $0 }
            return values.contains { $0.isFinite }
        }
    }

    private var displayedHighlight: DashboardTrendPlotPoint {
        finiteDisplayedPoints.last(where: { $0.point.actual?.isFinite == true })
            ?? finiteDisplayedPoints.first(where: { $0.point.predicted?.isFinite == true })
            ?? DashboardTrendPlotPoint(
                index: 0,
                point: DashboardScanTrendPoint(id: "empty", label: "Scan", actual: nil, predicted: nil)
            )
    }

    private var displayedPredictedScore: Double {
        finiteDisplayedPoints.last(where: { $0.point.predicted?.isFinite == true })?.point.predicted
            ?? displayedHighlight.score
    }

    private var minTrendValue: Double {
        let values = finiteDisplayedPoints.flatMap { [$0.point.actual, $0.point.predicted].compactMap { $0 }.filter { $0.isFinite } }
        return min(96, max((values.min() ?? 0) - 4, 0))
    }

    private var maxTrendValue: Double {
        let values = finiteDisplayedPoints.flatMap { [$0.point.actual, $0.point.predicted].compactMap { $0 }.filter { $0.isFinite } }
        return min(100, max(values.max() ?? 1, minTrendValue + 1))
    }

    private var xAxisIndexes: [Int] {
        let indexes = displayedPoints.map(\.index)
        guard indexes.count > 6 else {
            return indexes
        }

        let step = max(1, Int(ceil(Double(indexes.count - 1) / 4)))
        var reduced = stride(from: 0, to: indexes.count, by: step).map { indexes[$0] }
        if let last = indexes.last, reduced.last != last {
            reduced.append(last)
        }
        return reduced
    }

    var body: some View {
        if isLoading {
            ChartSectionSkeleton()
        } else if liveTrendModel == nil {
            ChartSectionEmptyState(onOpenScan: onOpenScan)
        } else {
            chartCard
        }
    }

    private var chartCard: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.mediumLarge) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                    Text("\(chartModel?.scanCount ?? 0) scans tracked")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)

                    Text("Scan trajectory")
                        .font(.system(size: 19, weight: .semibold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                }

                Spacer(minLength: AIscendTheme.Spacing.small)

                HStack(spacing: AIscendTheme.Spacing.small) {
                    currentScorePill
                    openProgressButton
                }
            }

            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: AIscendTheme.Spacing.small) {
                    trendRangePicker
                    Spacer(minLength: AIscendTheme.Spacing.small)
                    predictedScoreBlock
                }

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                    trendRangePicker
                    predictedScoreBlock
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            if liveTrendModel?.hasScanInLastMonth == false {
                recentScanPrompt
            }

            Chart {
                ForEach(finiteDisplayedPoints) { plotPoint in
                    if let actual = plotPoint.point.actual, actual.isFinite {
                        AreaMark(
                            x: .value("Period", plotPoint.index),
                            yStart: .value("Baseline", minTrendValue),
                            yEnd: .value("Score", actual)
                        )
                        .interpolationMethod(.linear)
                        .foregroundStyle(
                            LinearGradient(
                                colors: [
                                    AIscendTheme.Colors.accentPrimary.opacity(0.22),
                                    AIscendTheme.Colors.accentGlow.opacity(0.02)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                    }
                }

                ForEach(finiteDisplayedPoints) { plotPoint in
                    if let actual = plotPoint.point.actual, actual.isFinite {
                        LineMark(
                            x: .value("Period", plotPoint.index),
                            y: .value("Score", actual),
                            series: .value("Series", "Actual")
                        )
                        .interpolationMethod(.linear)
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                        .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                    }
                }

                ForEach(finiteDisplayedPoints) { plotPoint in
                    if let predicted = plotPoint.point.predicted, predicted.isFinite {
                        LineMark(
                            x: .value("Period", plotPoint.index),
                            y: .value("Forecast", predicted),
                            series: .value("Series", "Forecast")
                        )
                        .interpolationMethod(.linear)
                        .foregroundStyle(AIscendTheme.Colors.accentPrimary.opacity(0.62))
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round, dash: [8, 7]))
                    }
                }

                RuleMark(x: .value("Selected", displayedHighlight.index))
                    .foregroundStyle(AIscendTheme.Colors.textMuted.opacity(0.35))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [5, 5]))

                PointMark(
                    x: .value("Selected", displayedHighlight.index),
                    y: .value("Score", displayedHighlight.score)
                )
                .symbolSize(260)
                .foregroundStyle(AIscendTheme.Colors.accentGlow)

                PointMark(
                    x: .value("Selected", displayedHighlight.index),
                    y: .value("Score", displayedHighlight.score)
                )
                .symbolSize(90)
                .foregroundStyle(Color.white)
            }
            .chartLegend(.hidden)
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 1))
                        .foregroundStyle(AIscendTheme.Colors.divider.opacity(0.72))

                    AxisTick(stroke: StrokeStyle(lineWidth: 0))

                    AxisValueLabel {
                        if let score = value.as(Double.self) {
                            Text(score.formatted(.number.precision(.fractionLength(0))))
                                .font(.system(size: 11, weight: .medium, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(AIscendTheme.Colors.textMuted)
                        }
                    }
                }
            }
            .chartXAxis {
                AxisMarks(values: xAxisIndexes) { value in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0))
                    AxisTick(stroke: StrokeStyle(lineWidth: 0))
                    AxisValueLabel {
                        if let index = value.as(Int.self),
                           let label = displayedPoints.first(where: { $0.index == index })?.point.label
                        {
                            Text(label)
                                .font(.system(size: 11, weight: .medium, design: .rounded))
                                .foregroundStyle(AIscendTheme.Colors.textMuted)
                        }
                    }
                }
            }
            .chartYScale(domain: minTrendValue...min(100, maxTrendValue + 4))
            .transaction { transaction in
                transaction.animation = nil
            }
            .frame(maxWidth: .infinity)
            .frame(height: 220)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AIscendTheme.Spacing.large)
        .background(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(hex: "11131C").opacity(0.98),
                            Color(hex: "171021").opacity(0.98),
                            AIscendTheme.Colors.surfaceMuted.opacity(0.96)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color.white.opacity(0.06),
                                    Color.clear,
                                    AIscendTheme.Colors.accentPrimary.opacity(0.10)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(
                    LinearGradient(
                        colors: [
                            AIscendTheme.Colors.borderStrong,
                            AIscendTheme.Colors.accentGlow.opacity(0.16),
                            AIscendTheme.Colors.borderSubtle
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        )
        .shadow(color: Color.black.opacity(0.34), radius: 24, x: 0, y: 16)
    }

    private var currentScorePill: some View {
        Text(String(format: "%.1f", displayedHighlight.score))
            .font(.system(size: 13, weight: .semibold, design: .rounded))
            .foregroundStyle(AIscendTheme.Colors.textPrimary)
            .padding(.horizontal, AIscendTheme.Spacing.small)
            .padding(.vertical, 6)
            .background(
                Capsule(style: .continuous)
                    .fill(AIscendTheme.Colors.accentPrimary)
            )
    }

    private var openProgressButton: some View {
        Button(action: onOpenProgress) {
            Image(systemName: "arrow.up.right")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.textPrimary.opacity(0.82))
                .frame(width: 36, height: 36)
                .background(
                    Circle()
                        .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.58))
                )
                .overlay(
                    Circle()
                        .stroke(AIscendTheme.Colors.accentGlow.opacity(0.18), lineWidth: 1)
                )
                .shadow(color: AIscendTheme.Colors.accentPrimary.opacity(0.16), radius: 12, x: 0, y: 6)
        }
        .buttonStyle(PressableScaleButtonStyle())
        .accessibilityLabel("Open Progress")
    }

    private var trendRangePicker: some View {
        Picker("Trend range", selection: rangeSelection) {
            ForEach(DashboardTrendRange.allCases) { range in
                Text(range.title).tag(range)
            }
        }
        .pickerStyle(.segmented)
        .frame(maxWidth: 220)
        .tint(Color.white.opacity(0.28))
        .background(
            Capsule(style: .continuous)
                .fill(Color.white.opacity(0.07))
        )
    }

    private var predictedScoreBlock: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                AIscendTheme.Colors.accentPrimary.opacity(0.86),
                                AIscendTheme.Colors.accentDeep.opacity(0.88)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 44, height: 44)

                Image(systemName: "sparkles")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Color.white)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text("Predicted")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)

                Text(String(format: "%.1f", displayedPredictedScore))
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
            }
        }
        .padding(.horizontal, AIscendTheme.Spacing.medium)
        .padding(.vertical, AIscendTheme.Spacing.small)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.09),
                            AIscendTheme.Colors.surfaceHighlight.opacity(0.88)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }

    private var recentScanPrompt: some View {
        Button(action: onOpenScan) {
            HStack(spacing: AIscendTheme.Spacing.medium) {
                AIscendIconOrb(symbol: "camera.aperture", accent: .sky, size: 42)

                VStack(alignment: .leading, spacing: 3) {
                    Text("Run a fresh monthly scan")
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)

                    Text("Your latest saved scan is over a month old, so the forecast is optimistic until you refresh the data.")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)

                Image(systemName: "arrow.up.right")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
            }
            .padding(AIscendTheme.Spacing.medium)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(AIscendTheme.Colors.accentPrimary.opacity(0.16))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(AIscendTheme.Colors.accentGlow.opacity(0.22), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Run a fresh monthly scan")
    }

    private func monthlyPoints(from points: [DashboardScanTrendPoint]) -> [DashboardScanTrendPoint] {
        guard !points.isEmpty else {
            return []
        }

        let highlightIndex = points.lastIndex(where: { $0.actual != nil })
            ?? points.firstIndex(where: { $0.predicted != nil })
            ?? 0
        let lowerBound = max(0, highlightIndex - 1)
        let upperBound = min(points.count - 1, highlightIndex + 1)

        return Array(points[lowerBound...upperBound])
    }

    private func yearlyPoints(from points: [DashboardScanTrendPoint]) -> [DashboardScanTrendPoint] {
        guard points.count > 12 else {
            return points
        }

        return Array(points.suffix(12))
    }
}

private enum DashboardTrendRange: String, CaseIterable, Identifiable {
    case yearly
    case monthly

    var id: String { rawValue }

    var title: String {
        switch self {
        case .yearly:
            "Year"
        case .monthly:
            "Month"
        }
    }
}

private struct DashboardTrendPlotPoint: Identifiable {
    let index: Int
    let point: DashboardScanTrendPoint

    var id: String {
        "\(index)-\(point.id)"
    }

    var score: Double {
        point.actual ?? point.predicted ?? 0
    }
}

private struct ChartSectionSkeleton: View {
    @State private var pulse = false

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.mediumLarge) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                    skeletonBlock(width: 92, height: 12, radius: 6)
                    skeletonBlock(width: 260, height: 22, radius: 8)
                    skeletonBlock(width: 210, height: 18, radius: 8)
                }

                Spacer(minLength: AIscendTheme.Spacing.small)
                skeletonBlock(width: 48, height: 28, radius: 14)
            }

            skeletonBlock(width: nil, height: 220, radius: 22)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AIscendTheme.Spacing.large)
        .background(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(hex: "151515").opacity(0.98),
                            AIscendTheme.Colors.surfaceMuted.opacity(0.96)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
        .opacity(pulse ? 0.64 : 0.38)
        .animation(.easeInOut(duration: 1.05).repeatForever(autoreverses: true), value: pulse)
        .onAppear {
            pulse = true
        }
    }

    private func skeletonBlock(width: CGFloat?, height: CGFloat, radius: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(Color.white.opacity(0.12))
            .frame(maxWidth: width == nil ? .infinity : nil)
            .frame(width: width, height: height)
    }
}

private struct ChartSectionEmptyState: View {
    let onOpenScan: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.mediumLarge) {
            HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                AIscendIconOrb(symbol: "camera.aperture", accent: .sky, size: 50)

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                    Text("No recent scan data")
                        .font(.system(size: 21, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)

                    Text("Run a scan to anchor this graph to your saved scores and unlock a higher projection curve.")
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Button(action: onOpenScan) {
                AIscendButtonLabel(title: "Start Scan", leadingSymbol: "camera.aperture")
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AIscendTheme.Spacing.large)
        .background(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(hex: "151515").opacity(0.98),
                            AIscendTheme.Colors.surfaceMuted.opacity(0.96)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.34), radius: 24, x: 0, y: 16)
    }
}

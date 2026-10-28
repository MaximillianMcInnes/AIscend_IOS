//
//  ScanWidgetViews.swift
//  AIscendShared
//
//  Premium scan widgets: Scan Progress (% of potential, next rescan, deltas)
//  and Scan Trend (history chart with a dashed 30-day projection).
//

import Charts
import SwiftUI
import WidgetKit

private func nextScanLabel(_ scan: WidgetScanSnapshot, short: Bool = false) -> String {
    let days = scan.daysUntilNextScan()
    switch days {
    case ..<1: return short ? "Scan due" : "Scan due now"
    case 1: return short ? "Scan in 1d" : "Next scan tomorrow"
    default: return short ? "Scan in \(days)d" : "Next scan in \(days)d"
    }
}

/// Shown when there is no completed scan yet.
private struct ScanEmptyState: View {
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 6 : 8) {
            Image(systemName: "faceid")
                .font(.system(size: compact ? 22 : 26, weight: .semibold))
                .foregroundStyle(WidgetPalette.glowGradient)
                .widgetAccentable()
            Spacer(minLength: 0)
            Text("No scan yet")
                .font(.system(size: compact ? 15 : 17, weight: .semibold, design: .rounded))
                .foregroundStyle(WidgetPalette.textPrimary)
            Text("Take your first scan to track progress toward your potential.")
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(WidgetPalette.textSecondary)
                .lineLimit(3)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .widgetURL(WidgetDeepLink.scan)
    }
}

// MARK: - Scan Progress

struct ScanProgressWidgetView: View {
    let snapshot: AIscendWidgetSnapshot
    let family: WidgetFamily

    var body: some View {
        content
            .premiumGated(
                snapshot,
                title: "Scan Progress",
                source: "scan_progress",
                compact: family != .systemMedium
            )
    }

    @ViewBuilder
    private var content: some View {
        if let scan = snapshot.scan {
            switch family {
            case .accessoryRectangular:
                accessory(scan)
            case .systemSmall:
                small(scan)
            default:
                medium(scan)
            }
        } else if family == .accessoryRectangular {
            Label("Take your first scan", systemImage: "faceid")
                .font(.system(size: 13, weight: .semibold))
                .widgetURL(WidgetDeepLink.scan)
        } else {
            ScanEmptyState(compact: family == .systemSmall)
        }
    }

    private func percentText(_ scan: WidgetScanSnapshot, size: CGFloat) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text("\(WidgetFormat.percent(scan.percentOfPotential))")
                .font(.system(size: size, weight: .regular, design: .rounded))
                .foregroundStyle(WidgetPalette.textPrimary)
                .contentTransition(.numericText())
            Text("%")
                .font(.system(size: size, weight: .regular, design: .rounded))
                .foregroundStyle(WidgetPalette.textMuted)
        }
        .minimumScaleFactor(0.6)
        .lineLimit(1)
    }

    private func medium(_ scan: WidgetScanSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(WidgetPalette.textPrimary)
                Text("Scan Progress")
                    .font(.system(size: 17, weight: .medium, design: .rounded))
                    .foregroundStyle(WidgetPalette.textPrimary)
                    .lineLimit(1)
                WidgetPill(text: scan.tier)
                Spacer(minLength: 0)
            }

            HStack(alignment: .lastTextBaseline, spacing: 8) {
                percentText(scan, size: 40)
                Text("of potential · \(WidgetFormat.score(scan.overall))/\(WidgetFormat.score(scan.potential))")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(WidgetPalette.textMuted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }

            GlowBar(progress: scan.percentOfPotential, height: 22, trailingLabel: nextScanLabel(scan))

            HStack(spacing: 6) {
                if scan.deltas.isEmpty {
                    Text(scan.history.count > 1 ? "Holding steady vs last scan" : "Rescan to see your deltas")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(WidgetPalette.textMuted)
                } else {
                    ForEach(scan.deltas.prefix(3), id: \.name) { delta in
                        DeltaChip(name: delta.name, delta: delta.delta)
                    }
                }
                Spacer(minLength: 0)
                WidgetPill(text: "View progress", trailingSymbol: "arrow.right")
            }
        }
        .widgetURL(WidgetDeepLink.progress)
    }

    private func small(_ scan: WidgetScanSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: "sparkles")
                    .font(.system(size: 11, weight: .semibold))
                WidgetSectionLabel(text: "Scan")
                Spacer(minLength: 0)
                Text(scan.tier)
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(WidgetPalette.textMuted)
            }
            .foregroundStyle(WidgetPalette.textPrimary)
            Spacer(minLength: 0)
            percentText(scan, size: 40)
            Text("of your potential")
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(WidgetPalette.textMuted)
            GlowBar(progress: scan.percentOfPotential, height: 10)
            HStack(spacing: 4) {
                if let delta = scan.overallDelta {
                    Text(DeltaChip.format(delta))
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(delta >= 0 ? WidgetPalette.glowStart : WidgetPalette.energy)
                }
                Spacer(minLength: 0)
                Text(nextScanLabel(scan, short: true))
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(WidgetPalette.textSecondary)
            }
        }
        .widgetURL(WidgetDeepLink.progress)
    }

    private func accessory(_ scan: WidgetScanSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Scan · \(WidgetFormat.percent(scan.percentOfPotential))% of potential")
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .lineLimit(1)
            Gauge(value: scan.percentOfPotential) { EmptyView() }
                .gaugeStyle(.accessoryLinearCapacity)
            Text(nextScanLabel(scan))
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .widgetURL(WidgetDeepLink.progress)
    }
}

// MARK: - Scan Trend

struct ScanTrendWidgetView: View {
    @Environment(\.widgetRenderingMode) private var renderingMode
    let snapshot: AIscendWidgetSnapshot
    let family: WidgetFamily

    var body: some View {
        content
            .premiumGated(snapshot, title: "Score Trend & Projection", source: "scan_trend")
    }

    @ViewBuilder
    private var content: some View {
        if let scan = snapshot.scan {
            VStack(alignment: .leading, spacing: family == .systemLarge ? 12 : 8) {
                header(scan)
                chart(scan)
                if family == .systemLarge {
                    stats(scan)
                }
            }
            .widgetURL(WidgetDeepLink.progress)
        } else {
            ScanEmptyState(compact: false)
        }
    }

    private func header(_ scan: WidgetScanSnapshot) -> some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                WidgetSectionLabel(text: "Score trend")
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(WidgetFormat.score(scan.overall))
                        .font(.system(size: 28, weight: .semibold, design: .rounded))
                        .foregroundStyle(WidgetPalette.textPrimary)
                    if let delta = scan.overallDelta {
                        Text(DeltaChip.format(delta))
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundStyle(delta >= 0 ? WidgetPalette.glowStart : WidgetPalette.energy)
                    }
                }
            }
            Spacer(minLength: 8)
            if let projected = scan.projectedScore, let date = scan.projectedDate {
                VStack(alignment: .trailing, spacing: 2) {
                    WidgetSectionLabel(text: "Projected")
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 11, weight: .bold))
                        Text(WidgetFormat.score(projected))
                            .font(.system(size: 22, weight: .semibold, design: .rounded))
                    }
                    .foregroundStyle(WidgetPalette.glowStart)
                    .widgetAccentable()
                    Text("by \(date.formatted(.dateTime.month(.abbreviated).day()))")
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundStyle(WidgetPalette.textMuted)
                }
            }
        }
    }

    private func chart(_ scan: WidgetScanSnapshot) -> some View {
        let history = scan.history.isEmpty
            ? [WidgetScorePoint(date: scan.lastScanDate, score: scan.overall)]
            : scan.history
        let last = history.last!
        let projectedPoint = scan.projectedScore.flatMap { score in
            scan.projectedDate.map { WidgetScorePoint(date: $0, score: score) }
        }
        let values = history.map(\.score) + [scan.potential] + (projectedPoint.map { [$0.score] } ?? [])
        let lower = max(0, (values.min() ?? 0) - 4)
        let upper = min(100, (values.max() ?? 100) + 3)
        let isFullColor = renderingMode == .fullColor
        let isLarge = family == .systemLarge

        return Chart {
            ForEach(Array(history.enumerated()), id: \.offset) { _, point in
                AreaMark(
                    x: .value("Date", point.date),
                    yStart: .value("Base", lower),
                    yEnd: .value("Score", point.score),
                    series: .value("Series", "area")
                )
                .interpolationMethod(.monotone)
                .foregroundStyle(
                    LinearGradient(
                        colors: [WidgetPalette.glowEnd.opacity(isFullColor ? 0.28 : 0.15), .clear],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )

                LineMark(
                    x: .value("Date", point.date),
                    y: .value("Score", point.score),
                    series: .value("Series", "history")
                )
                .interpolationMethod(.monotone)
                .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                .foregroundStyle(WidgetPalette.glowGradient)
            }

            if let projectedPoint {
                LineMark(
                    x: .value("Date", last.date),
                    y: .value("Score", last.score),
                    series: .value("Series", "projection")
                )
                .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, dash: [4, 5]))
                .foregroundStyle(WidgetPalette.glowStart.opacity(0.85))

                LineMark(
                    x: .value("Date", projectedPoint.date),
                    y: .value("Score", projectedPoint.score),
                    series: .value("Series", "projection")
                )
                .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, dash: [4, 5]))
                .foregroundStyle(WidgetPalette.glowStart.opacity(0.85))

                PointMark(x: .value("Date", projectedPoint.date), y: .value("Score", projectedPoint.score))
                    .symbol {
                        Circle()
                            .strokeBorder(WidgetPalette.glowStart, lineWidth: 2)
                            .background(Circle().fill(WidgetPalette.cardBottom))
                            .frame(width: 9, height: 9)
                    }
            }

            PointMark(x: .value("Date", last.date), y: .value("Score", last.score))
                .symbol {
                    Circle()
                        .fill(WidgetPalette.glowEnd)
                        .frame(width: 9, height: 9)
                        .widgetGlow(WidgetPalette.glowEnd, radius: 5, enabled: isFullColor)
                }

            RuleMark(y: .value("Potential", scan.potential))
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [2, 4]))
                .foregroundStyle(Color.white.opacity(0.3))
                .annotation(position: .top, alignment: .leading, spacing: 2) {
                    Text("Potential \(WidgetFormat.score(scan.potential))")
                        .font(.system(size: 9, weight: .semibold, design: .rounded))
                        .foregroundStyle(WidgetPalette.textMuted)
                }
        }
        .chartYScale(domain: lower...upper)
        .chartXAxis {
            if isLarge {
                AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                    AxisValueLabel(format: .dateTime.month(.abbreviated).day())
                        .foregroundStyle(WidgetPalette.textMuted)
                }
            }
        }
        .chartYAxis {
            if isLarge {
                AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { _ in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                        .foregroundStyle(WidgetPalette.hairline)
                    AxisValueLabel()
                        .foregroundStyle(WidgetPalette.textMuted)
                }
            }
        }
        .chartLegend(.hidden)
        .frame(maxHeight: .infinity)
    }

    private func stats(_ scan: WidgetScanSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                statTile("Latest", WidgetFormat.score(scan.overall))
                statTile("Potential", WidgetFormat.score(scan.potential))
                statTile("Next scan", nextScanLabel(scan, short: true).replacingOccurrences(of: "Scan ", with: ""))
            }
            Text(projectionFootnote(scan))
                .font(.system(size: 10, weight: .medium, design: .rounded))
                .foregroundStyle(WidgetPalette.textMuted)
                .lineLimit(2)
        }
    }

    private func statTile(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            WidgetSectionLabel(text: title)
            Text(value)
                .font(.system(size: 16, weight: .semibold, design: .rounded))
                .foregroundStyle(WidgetPalette.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.05)))
    }

    private func projectionFootnote(_ scan: WidgetScanSnapshot) -> String {
        let scans = scan.history.count
        let basis = scans >= 2 ? "your last \(scans) scans" : "your first scan"
        return "Projection uses \(basis), routine consistency and Health habits. It's an estimate, not a guarantee."
    }
}

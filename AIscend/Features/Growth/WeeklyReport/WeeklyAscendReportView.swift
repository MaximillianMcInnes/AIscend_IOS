//
//  WeeklyAscendReportView.swift
//  AIscend
//

import SwiftUI

struct WeeklyAscendReportSchedule: Sendable {
    var weekday = 1
    var hour = 18

    func isDue(
        lastGeneratedAt: Date?,
        now: Date,
        timeZoneIdentifier: String
    ) -> Bool {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: timeZoneIdentifier) ?? .current
        let current = calendar.dateComponents([.weekday, .hour], from: now)
        guard current.weekday == min(max(weekday, 1), 7),
              (current.hour ?? 0) >= min(max(hour, 0), 23)
        else { return false }
        guard let lastGeneratedAt else { return true }
        return !calendar.isDate(lastGeneratedAt, equalTo: now, toGranularity: .weekOfYear)
    }
}

struct WeeklyAscendReportView: View {
    let report: WeeklyAscendReport
    let onShare: (() -> Void)?
    let onNextAction: () -> Void

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                header
                reportCard
                nextWeek
                Button {
                    AnalyticsManager.logRaw("weekly_report_next_action_started", parameters: ["report_id": report.id])
                    onNextAction()
                } label: {
                    AIscendButtonLabel(title: "Start Next Action", leadingSymbol: "arrow.up.right.circle.fill", trailingSymbol: "arrow.right")
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
            }
            .padding(AIscendTheme.Spacing.screenInset)
        }
        .background(AIscendBackdrop())
        .preferredColorScheme(.dark)
        .onAppear {
            AnalyticsManager.logRaw(
                "weekly_report_opened",
                parameters: ["report_id": report.id, "light_report": report.isLightReport]
            )
        }
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 5) {
                Text("YOUR WEEK")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .tracking(1.2)
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                Text("Weekly Ascend")
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                Text("\(report.weekStartKey) – \(report.weekEndKey)")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
            }
            Spacer()
            if let onShare {
                Button {
                    AnalyticsManager.logRaw("weekly_report_shared", parameters: ["report_id": report.id])
                    onShare()
                } label: {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 17, weight: .bold))
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.bordered)
                .accessibilityLabel("Share weekly report")
            }
        }
    }

    private var reportCard: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            metric(label: "Consistency", value: "\(report.meaningfulDays) / \(report.eligibleDays) meaningful days")
            metric(label: "Actions completed", value: "\(report.actionsCompleted)")
            metric(label: "Strongest domain", value: report.strongestDomain.map(domainTitle) ?? "Not enough evidence")
            if let behaviour = report.mostImprovedBehaviour {
                metric(
                    label: "Most improved behaviour",
                    value: "\(behaviour.title) +\(behaviour.percentagePointChange.formatted(.number.precision(.fractionLength(0)))) percentage points"
                )
            }
            if !report.measuredProgress.isEmpty {
                Divider().overlay(AIscendTheme.Colors.borderSubtle)
                Text("IMPORTANT MEASURED PROGRESS")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .tracking(0.8)
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                ForEach(report.measuredProgress) { event in
                    Text(event.summary)
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                }
            }
            if let recovery = report.recoverySummary {
                Label(recovery, systemImage: "arrow.counterclockwise.circle.fill")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
            }
            if report.isLightReport {
                Text("A lighter report is shown because this week has limited activity evidence.")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
            }
        }
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel(.hero)
    }

    private var nextWeek: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("FOCUS NEXT WEEK")
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .tracking(1)
                .foregroundStyle(AIscendTheme.Colors.accentGlow)
            Text(report.nextPriority)
                .font(.system(size: 21, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
            if let maintain = report.maintain { guidance("Maintain", maintain) }
            if let simplify = report.simplify { guidance("Simplify", simplify) }
        }
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel(.elevated)
    }

    private func metric(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label.uppercased())
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .tracking(0.7)
                .foregroundStyle(AIscendTheme.Colors.textMuted)
            Text(value)
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
        }
    }

    private func guidance(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
            Text(value).aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
        }
    }

    private func domainTitle(_ domain: GrowthDomain) -> String {
        domain.rawValue.replacingOccurrences(of: "_", with: " ").capitalized
    }
}

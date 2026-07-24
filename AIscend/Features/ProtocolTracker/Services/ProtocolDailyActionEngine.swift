//
//  ProtocolDailyActionEngine.swift
//  AIscend
//

import Foundation

enum ProtocolDailyActionKind: String, Hashable, Sendable {
    case dose
    case metric
    case wellbeing
}

struct ProtocolDailyAction: Identifiable, Hashable, Sendable {
    var id: String
    var kind: ProtocolDailyActionKind
    var title: String
    var detail: String
    var symbol: String
    var isCompleted: Bool
    var protocolId: String?
    var metricType: MetricType?
}

enum ProtocolDailyActionEngine {
    static func actions(
        protocols: [AIScendProtocol],
        doseLogs: [DoseLog],
        metrics: [Metric],
        followedStacks: [ProtocolStackTemplate],
        userId: String,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> [ProtocolDailyAction] {
        let upcomingDoses = ProtocolScheduler.upcomingLogs(protocols: protocols, userId: userId, after: now)
        var actions = upcomingDoses
            .sorted { $0.scheduledFor < $1.scheduledFor }
            .map { log in
                doseAction(for: log, protocols: protocols, doseLogs: doseLogs, calendar: calendar)
            }

        let signalActions = metricActions(
            metrics: metrics,
            followedStacks: followedStacks,
            now: now,
            calendar: calendar
        )
        actions.append(contentsOf: signalActions)

        if !hasWellbeingLoggedToday(metrics: metrics, now: now, calendar: calendar) {
            actions.append(
                ProtocolDailyAction(
                    id: "wellbeing-checkin",
                    kind: .wellbeing,
                    title: "Wellbeing check-in",
                    detail: "Hunger, mood, energy, sleep, appetite, nausea",
                    symbol: "slider.horizontal.3",
                    isCompleted: false,
                    protocolId: nil,
                    metricType: nil
                )
            )
        }

        if actions.isEmpty {
            actions.append(
                ProtocolDailyAction(
                    id: "general-protocol-review",
                    kind: .wellbeing,
                    title: "Review tracker",
                    detail: "Add a stack, protocol, metric, or note to start today.",
                    symbol: "checklist",
                    isCompleted: false,
                    protocolId: nil,
                    metricType: nil
                )
            )
        }

        return Array(actions.prefix(8))
    }

    static func notificationContext(
        actions: [ProtocolDailyAction],
        followedStacks: [ProtocolStackTemplate],
        base: AIScendNotificationContext = .empty
    ) -> AIScendNotificationContext {
        let openActions = actions.filter { !$0.isCompleted }
        var context = base
        context.openProtocolActionCount = openActions.count
        context.primaryProtocolActionTitle = openActions.first?.title
        context.followedStackTitles = followedStacks.map(\.title)
        context.hasCompletedProtocolChecklistToday = !actions.isEmpty && openActions.isEmpty
        return context
    }

    private static func doseAction(
        for upcomingDose: DoseLog,
        protocols: [AIScendProtocol],
        doseLogs: [DoseLog],
        calendar: Calendar
    ) -> ProtocolDailyAction {
        let protocolItem = protocols.first { $0.id == upcomingDose.protocolId }
        let isCompleted = doseLogs.contains { log in
            log.protocolId == upcomingDose.protocolId
                && log.status == .completed
                && calendar.isDate(log.takenAt ?? log.scheduledFor, inSameDayAs: upcomingDose.scheduledFor)
        }

        return ProtocolDailyAction(
            id: "dose-\(upcomingDose.protocolId)",
            kind: .dose,
            title: protocolItem?.name ?? "Protocol dose",
            detail: "Due \(upcomingDose.scheduledFor.formatted(.dateTime.hour().minute()))",
            symbol: "atom",
            isCompleted: isCompleted,
            protocolId: upcomingDose.protocolId,
            metricType: nil
        )
    }

    private static func metricActions(
        metrics: [Metric],
        followedStacks: [ProtocolStackTemplate],
        now: Date,
        calendar: Calendar
    ) -> [ProtocolDailyAction] {
        let templates = followedStacks.isEmpty
            ? [ProtocolStackTemplate.all.first { $0.goal == .weightLoss }].compactMap { $0 }
            : followedStacks
        var seenMetricTypes = Set<MetricType>()

        return templates
            .flatMap(\.trackingSignals)
            .compactMap { signal -> ProtocolDailyAction? in
                guard let metricType = signal.metricType, metricType != .custom else {
                    return nil
                }

                guard seenMetricTypes.insert(metricType).inserted else {
                    return nil
                }

                let isCompleted = metrics.contains { metric in
                    metric.type == metricType && calendar.isDate(metric.loggedAt, inSameDayAs: now)
                }

                guard !isCompleted else {
                    return nil
                }

                return ProtocolDailyAction(
                    id: "metric-\(metricType.rawValue)",
                    kind: .metric,
                    title: signal.prompt,
                    detail: signal.title,
                    symbol: symbol(for: metricType),
                    isCompleted: false,
                    protocolId: nil,
                    metricType: metricType
                )
            }
            .prefix(4)
            .map { $0 }
    }

    private static func hasWellbeingLoggedToday(metrics: [Metric], now: Date, calendar: Calendar) -> Bool {
        let wellbeingTypes: Set<MetricType> = [.hunger, .mood, .energy, .sleep, .appetite, .nausea]
        return metrics.contains { metric in
            wellbeingTypes.contains(metric.type) && calendar.isDate(metric.loggedAt, inSameDayAs: now)
        }
    }

    private static func symbol(for metricType: MetricType) -> String {
        switch metricType {
        case .weight, .waist:
            "scalemass.fill"
        case .hunger, .appetite:
            "fork.knife"
        case .mood:
            "face.smiling.fill"
        case .energy, .focus:
            "bolt.fill"
        case .sleep:
            "moon.zzz.fill"
        case .skinScore:
            "sparkles"
        case .water, .electrolytes:
            "drop.fill"
        case .gymPerformance:
            "figure.strengthtraining.traditional"
        case .nausea:
            "cross.case.fill"
        case .soreness:
            "figure.cooldown"
        case .custom:
            "square.and.pencil"
        }
    }
}

//
//  ActiveLevelCalculator.swift
//  AIscend
//

import Foundation

enum ActiveLevelGraphRange: Int, CaseIterable, Identifiable, Sendable {
    case sevenDays = 7
    case thirtyDays = 30
    case ninetyDays = 90

    var id: Int { rawValue }

    var intervalHours: Int {
        switch self {
        case .sevenDays: 1
        case .thirtyDays: 4
        case .ninetyDays: 12
        }
    }

    var title: String {
        switch self {
        case .sevenDays: "Week"
        case .thirtyDays: "Month"
        case .ninetyDays: "Year"
        }
    }

    var pastDays: Int {
        switch self {
        case .sevenDays: 7
        case .thirtyDays: 30
        case .ninetyDays: 365
        }
    }

    var futureDays: Int {
        switch self {
        case .sevenDays: 3
        case .thirtyDays: 14
        case .ninetyDays: 90
        }
    }
}

enum ActiveLevelStatus: String, Codable, Sendable {
    case rising
    case steady
    case declining
    case peak
    case trough
    case nearSteadyState
    case nearZero

    var title: String {
        switch self {
        case .rising: "rising"
        case .steady: "steady"
        case .declining: "falling"
        case .peak: "peak"
        case .trough: "trough"
        case .nearSteadyState: "near steady state"
        case .nearZero: "near zero"
        }
    }
}

struct ActiveLevelGraphPoint: Identifiable, Equatable, Sendable {
    let id = UUID()
    let date: Date
    let estimatedAmount: Double
    let relativeLevelPercent: Double
    var isBloodTestDay: Bool = false
    var isDoseEvent: Bool = false
    var isFutureDose: Bool = false
    var isMissedDose: Bool = false
    var isPeak: Bool = false
    var isTrough: Bool = false
    var isSteadyState: Bool = false
}

enum ActiveLevelCalculator {
    static func calculateRemainingAmount(doseAmount: Double, elapsedHours: Double, halfLifeHours: Double) -> Double {
        guard doseAmount > 0, halfLifeHours > 0, elapsedHours >= 0 else {
            return 0
        }

        return doseAmount * pow(0.5, elapsedHours / halfLifeHours)
    }

    static func calculateTotalActiveAmount(doses: [ActiveLevelDose], targetTime: Date) -> Double {
        let eligible = doses.filter { $0.takenAt <= targetTime }
        guard let unit = eligible.first?.doseUnit else {
            return 0
        }

        return eligible
            .filter { $0.doseUnit == unit }
            .reduce(0) { partial, dose in
                guard let halfLifeHours = dose.halfLifeHours, halfLifeHours > 0 else {
                    return partial
                }
                let elapsedHours = targetTime.timeIntervalSince(dose.takenAt) / 3600
                return partial + calculateRemainingAmount(
                    doseAmount: dose.doseAmount,
                    elapsedHours: elapsedHours,
                    halfLifeHours: halfLifeHours
                )
            }
    }

    static func generateLevelCurve(
        doses: [ActiveLevelDose],
        startDate: Date,
        endDate: Date,
        intervalHours: Int
    ) -> [LevelModelPoint] {
        guard startDate <= endDate, intervalHours > 0 else {
            return []
        }

        var times: [Date] = []
        var current = startDate

        while current <= endDate {
            times.append(current)
            guard let next = Calendar.current.date(byAdding: .hour, value: intervalHours, to: current), next > current else {
                break
            }
            current = next
        }

        if times.last != endDate {
            times.append(endDate)
        }

        // A coarse grid steps over short half-life peaks entirely, so sample each dose
        // exactly: just before it (the trough) and at it (the peak).
        for dose in doses where dose.takenAt > startDate && dose.takenAt <= endDate {
            times.append(dose.takenAt.addingTimeInterval(-60))
            times.append(dose.takenAt)
        }

        let points = Array(Set(times)).sorted().map { time in
            LevelModelPoint(
                time: time,
                estimatedActiveAmount: calculateTotalActiveAmount(doses: doses, targetTime: time),
                relativeLevelPercent: 0
            )
        }

        let peak = calculatePeakLevel(points: points)
        return points.map { point in
            LevelModelPoint(
                id: point.id,
                time: point.time,
                estimatedActiveAmount: point.estimatedActiveAmount,
                relativeLevelPercent: calculateRelativePercent(value: point.estimatedActiveAmount, peakValue: peak)
            )
        }
    }

    static func calculatePeakLevel(points: [LevelModelPoint]) -> Double {
        points.map(\.estimatedActiveAmount).max() ?? 0
    }

    static func calculateTroughLevel(points: [LevelModelPoint]) -> Double {
        points.map(\.estimatedActiveAmount).min() ?? 0
    }

    static func calculateRelativePercent(value: Double, peakValue: Double) -> Double {
        guard peakValue > 0 else { return 0 }
        return min(max((value / peakValue) * 100, 0), 100)
    }

    static func estimateSteadyState(halfLifeHours: Double) -> Double? {
        guard halfLifeHours > 0 else { return nil }
        return (halfLifeHours * 5) / 24
    }

    static func remaining(dose: Double, hoursElapsed: Double, halfLifeHours: Double) -> Double {
        calculateRemainingAmount(doseAmount: dose, elapsedHours: hoursElapsed, halfLifeHours: halfLifeHours)
    }

    static func estimatedAmount(for protocolItem: AIScendProtocol, logs: [DoseLog], at date: Date = .now) -> Double {
        calculateTotalActiveAmount(doses: activeDoses(for: protocolItem, logs: logs), targetTime: date)
    }

    static func graphPoints(
        for protocolItem: AIScendProtocol,
        logs: [DoseLog],
        range: ActiveLevelGraphRange,
        endingAt endDate: Date = .now
    ) -> [ActiveLevelGraphPoint] {
        let now = endDate
        guard let startDate = Calendar.current.date(byAdding: .day, value: -range.pastDays, to: now),
              let projectionEndDate = Calendar.current.date(byAdding: .day, value: range.futureDays, to: now) else {
            return []
        }
        let completedDoses = activeDoses(for: protocolItem, logs: logs)
        let projectedDoses = scheduledFutureDoses(
            for: protocolItem,
            from: now,
            through: projectionEndDate,
            excludingLogs: logs
        )
        let modellingDoses = completedDoses + projectedDoses

        let curve = generateLevelCurve(
            doses: modellingDoses,
            startDate: startDate,
            endDate: projectionEndDate,
            intervalHours: range.intervalHours
        )
        let peak = calculatePeakLevel(points: curve)
        let trough = calculateTroughLevel(points: curve.filter { $0.estimatedActiveAmount > 0 })
        let steadyStateDate = estimatedSteadyStateDate(for: protocolItem, logs: logs)
        let doseEvents = completedDoses.map(\.takenAt)
        let futureEvents = projectedDoses.map(\.takenAt)
        let missedEvents = missedDoseDates(for: protocolItem, logs: logs, startDate: startDate, endDate: projectionEndDate)

        return curve.map { point in
            ActiveLevelGraphPoint(
                date: point.time,
                estimatedAmount: point.estimatedActiveAmount,
                relativeLevelPercent: point.relativeLevelPercent,
                isDoseEvent: containsEvent(on: point.time, events: doseEvents, intervalHours: range.intervalHours),
                isFutureDose: containsEvent(on: point.time, events: futureEvents, intervalHours: range.intervalHours),
                isMissedDose: containsEvent(on: point.time, events: missedEvents, intervalHours: range.intervalHours),
                isPeak: peak > 0 && abs(point.estimatedActiveAmount - peak) < 0.0001,
                isTrough: trough > 0 && abs(point.estimatedActiveAmount - trough) < 0.0001,
                isSteadyState: steadyStateDate.map { abs(point.time.timeIntervalSince($0)) <= Double(range.intervalHours) * 3600 } ?? false
            )
        }
    }

    static func summary(for protocolItem: AIScendProtocol, logs: [DoseLog], at date: Date = .now) -> ActiveLevelSummary {
        guard let halfLifeHours = protocolItem.halfLifeHours, halfLifeHours > 0 else {
            return ActiveLevelSummary(
                protocolId: protocolItem.id,
                compoundName: protocolItem.name,
                unit: protocolItem.doseUnit,
                currentActiveAmount: nil,
                peakAmount: nil,
                troughAmount: nil,
                averageAmount: nil,
                percentageRemaining: nil,
                estimatedClearanceDate: nil,
                estimatedSteadyStateDate: nil,
                steadyStateAchieved: false,
                accumulationFactor: nil,
                nextDeclineDate: nil,
                activeDays: activeDays(for: protocolItem, logs: logs),
                missedDoses: missedDoseDates(for: protocolItem, logs: logs, startDate: protocolItem.startDate, endDate: date).count,
                adherenceScore: adherenceScore(for: protocolItem, logs: logs, through: date),
                reason: "Half-life data unavailable"
            )
        }

        let current = estimatedAmount(for: protocolItem, logs: logs, at: date)
        let points = graphPoints(for: protocolItem, logs: logs, range: .thirtyDays, endingAt: date)
        let modelPoints = points.map { LevelModelPoint(time: $0.date, estimatedActiveAmount: $0.estimatedAmount, relativeLevelPercent: $0.relativeLevelPercent) }
        let peak = calculatePeakLevel(points: modelPoints)
        let positiveValues = modelPoints.map(\.estimatedActiveAmount).filter { $0 > 0 }
        let trough = positiveValues.min()
        let average = positiveValues.isEmpty ? nil : positiveValues.reduce(0, +) / Double(positiveValues.count)
        let firstDose = activeDoses(for: protocolItem, logs: logs).map(\.takenAt).min()
        let lastDose = activeDoses(for: protocolItem, logs: logs).map(\.takenAt).max()
        let steadyStateDate = firstDose.flatMap {
            Calendar.current.date(byAdding: .hour, value: Int((halfLifeHours * protocolItem.steadyStateMultiplier).rounded()), to: $0)
        }
        let clearanceDate = lastDose.flatMap {
            Calendar.current.date(byAdding: .hour, value: Int((halfLifeHours * 5).rounded()), to: $0)
        }

        return ActiveLevelSummary(
            protocolId: protocolItem.id,
            compoundName: protocolItem.name,
            unit: protocolItem.doseUnit,
            currentActiveAmount: current,
            peakAmount: peak > 0 ? peak : nil,
            troughAmount: trough,
            averageAmount: average,
            percentageRemaining: calculateRelativePercent(value: current, peakValue: peak),
            estimatedClearanceDate: clearanceDate,
            estimatedSteadyStateDate: steadyStateDate,
            steadyStateAchieved: steadyStateDate.map { $0 <= date } ?? false,
            accumulationFactor: protocolItem.doseAmount > 0 && peak > 0 ? peak / protocolItem.doseAmount : nil,
            nextDeclineDate: Calendar.current.date(byAdding: .hour, value: Int(max(halfLifeHours / 4, 1)), to: date),
            activeDays: activeDays(for: protocolItem, logs: logs),
            missedDoses: missedDoseDates(for: protocolItem, logs: logs, startDate: protocolItem.startDate, endDate: date).count,
            adherenceScore: adherenceScore(for: protocolItem, logs: logs, through: date),
            reason: nil
        )
    }

    static func model(
        for protocolItem: AIScendProtocol,
        logs: [DoseLog],
        userId: String,
        range: ActiveLevelGraphRange,
        endingAt endDate: Date = .now
    ) -> LevelModel? {
        guard let halfLifeHours = protocolItem.halfLifeHours, halfLifeHours > 0,
              let startDate = Calendar.current.date(byAdding: .day, value: -range.pastDays, to: endDate) else {
            return nil
        }

        let points = generateLevelCurve(
            doses: activeDoses(for: protocolItem, logs: logs),
            startDate: startDate,
            endDate: endDate,
            intervalHours: range.intervalHours
        )

        return LevelModel(
            id: "\(protocolItem.id)-\(range.title.lowercased())",
            userId: userId,
            compoundName: protocolItem.name,
            protocolId: protocolItem.id,
            generatedAt: .now,
            halfLifeHours: halfLifeHours,
            doseUnit: protocolItem.doseUnit,
            points: points
        )
    }

    static func status(for protocolItem: AIScendProtocol, logs: [DoseLog], at date: Date = .now) -> ActiveLevelStatus {
        let current = estimatedAmount(for: protocolItem, logs: logs, at: date)
        guard current > max(protocolItem.doseAmount * 0.05, 0.001) else {
            return .nearZero
        }

        if let halfLifeHours = protocolItem.halfLifeHours,
           let steadyStateDays = estimateSteadyState(halfLifeHours: halfLifeHours),
           let firstDose = activeDoses(for: protocolItem, logs: logs).map(\.takenAt).min() {
            let daysSinceStart = max(date.timeIntervalSince(firstDose) / 86_400, 0)
            if daysSinceStart >= steadyStateDays {
                return .nearSteadyState
            }
        }

        let previousDate = Calendar.current.date(byAdding: .hour, value: -12, to: date) ?? date
        let previous = estimatedAmount(for: protocolItem, logs: logs, at: previousDate)
        let delta = current - previous

        if delta > max(protocolItem.doseAmount * 0.05, 0.001) {
            return .rising
        }

        if abs(delta) <= max(protocolItem.doseAmount * 0.03, 0.001) {
            return .steady
        }

        return .declining
    }

    static func bloodTestLevelContexts(
        protocols: [AIScendProtocol],
        logs: [DoseLog],
        testDate: Date
    ) -> [BloodTestLevelContext] {
        protocols
            .filter { $0.status == .active }
            .map { protocolItem in
                guard let halfLifeHours = protocolItem.halfLifeHours, halfLifeHours > 0 else {
                    return BloodTestLevelContext(
                        protocolId: protocolItem.id,
                        compoundName: protocolItem.name,
                        estimatedActiveAmount: nil,
                        relativeLevelPercent: nil,
                        doseUnit: protocolItem.doseUnit,
                        lastDoseAt: nil,
                        hoursSinceLastDose: nil,
                        confidence: .low,
                        reason: "Cannot estimate level yet: missing half-life."
                    )
                }

                let protocolLogs = completedDoseLogs(for: protocolItem, logs: logs)
                let priorLogs = protocolLogs.filter { ($0.takenAt ?? $0.scheduledFor) <= testDate }
                let doses = activeDoses(for: protocolItem, logs: priorLogs)
                let estimated = calculateTotalActiveAmount(doses: doses, targetTime: testDate)
                let peak = max(generateLevelCurve(
                    doses: doses,
                    startDate: doses.map(\.takenAt).min() ?? testDate,
                    endDate: testDate,
                    intervalHours: 6
                ).map(\.estimatedActiveAmount).max() ?? estimated, estimated)
                let lastDose = doses.map(\.takenAt).max()
                let hoursSince = lastDose.map { testDate.timeIntervalSince($0) / 3600 }

                return BloodTestLevelContext(
                    protocolId: protocolItem.id,
                    compoundName: protocolItem.name,
                    estimatedActiveAmount: estimated,
                    relativeLevelPercent: calculateRelativePercent(value: estimated, peakValue: peak),
                    doseUnit: protocolItem.doseUnit,
                    lastDoseAt: lastDose,
                    hoursSinceLastDose: hoursSince,
                    confidence: confidence(for: protocolItem, logs: protocolLogs, before: testDate),
                    reason: "Modelled exposure uses logged doses before this blood test only."
                )
            }
    }

    static func activeDoses(for protocolItem: AIScendProtocol, logs: [DoseLog]) -> [ActiveLevelDose] {
        completedDoseLogs(for: protocolItem, logs: logs)
            .compactMap { log in
                let takenAt = log.takenAt ?? log.scheduledFor
                return ActiveLevelDose(
                    id: log.id,
                    protocolId: protocolItem.id,
                    compoundName: protocolItem.name,
                    category: protocolItem.category,
                    doseAmount: log.doseAmount,
                    doseUnit: log.doseUnit.isEmpty ? protocolItem.doseUnit : log.doseUnit,
                    takenAt: takenAt,
                    halfLifeHours: protocolItem.halfLifeHours,
                    route: log.route == "unspecified" ? protocolItem.route : log.route,
                    notes: log.notes
                )
            }
            .sorted { $0.takenAt < $1.takenAt }
    }

    static func estimatedSteadyStateDate(for protocolItem: AIScendProtocol, logs: [DoseLog]) -> Date? {
        guard let halfLifeHours = protocolItem.halfLifeHours, halfLifeHours > 0,
              let firstDose = activeDoses(for: protocolItem, logs: logs).map(\.takenAt).min() else {
            return nil
        }

        return Calendar.current.date(
            byAdding: .hour,
            value: Int((halfLifeHours * protocolItem.steadyStateMultiplier).rounded()),
            to: firstDose
        )
    }

    static func scheduledFutureDoses(
        for protocolItem: AIScendProtocol,
        from startDate: Date,
        through endDate: Date,
        excludingLogs logs: [DoseLog]
    ) -> [ActiveLevelDose] {
        guard let halfLifeHours = protocolItem.halfLifeHours, halfLifeHours > 0 else {
            return []
        }

        let loggedScheduleDays = Set(
            logs
                .filter { $0.protocolId == protocolItem.id }
                .map { Calendar.current.startOfDay(for: $0.scheduledFor) }
        )

        return ProtocolScheduler.scheduledDates(for: protocolItem, from: startDate, through: endDate)
            .filter { !loggedScheduleDays.contains(Calendar.current.startOfDay(for: $0)) }
            .map { date in
                ActiveLevelDose(
                    id: "scheduled-\(protocolItem.id)-\(Int(date.timeIntervalSince1970))",
                    protocolId: protocolItem.id,
                    compoundName: protocolItem.name,
                    category: protocolItem.category,
                    doseAmount: protocolItem.doseAmount,
                    doseUnit: protocolItem.doseUnit,
                    takenAt: date,
                    halfLifeHours: halfLifeHours,
                    route: protocolItem.route,
                    notes: "Scheduled future dose for projection only."
                )
            }
    }

    static func missedDoseDates(
        for protocolItem: AIScendProtocol,
        logs: [DoseLog],
        startDate: Date,
        endDate: Date
    ) -> [Date] {
        logs
            .filter { $0.protocolId == protocolItem.id && $0.status == .missed && $0.scheduledFor >= startDate && $0.scheduledFor <= endDate }
            .map(\.scheduledFor)
            .sorted()
    }

    static func activeDays(for protocolItem: AIScendProtocol, logs: [DoseLog]) -> Int {
        let days = Set(
            completedDoseLogs(for: protocolItem, logs: logs)
                .map { Calendar.current.startOfDay(for: $0.takenAt ?? $0.scheduledFor) }
        )
        return days.count
    }

    static func adherenceScore(for protocolItem: AIScendProtocol, logs: [DoseLog], through date: Date = .now) -> Double? {
        guard protocolItem.frequencyType != .asNeeded else {
            return nil
        }

        let scheduledDates = ProtocolScheduler.scheduledDates(for: protocolItem, from: protocolItem.startDate, through: date)
        guard !scheduledDates.isEmpty else {
            return nil
        }

        let completedDays = Set(
            completedDoseLogs(for: protocolItem, logs: logs)
                .map { Calendar.current.startOfDay(for: $0.takenAt ?? $0.scheduledFor) }
        )
        let completedScheduledCount = scheduledDates.filter { completedDays.contains(Calendar.current.startOfDay(for: $0)) }.count
        return min(max((Double(completedScheduledCount) / Double(scheduledDates.count)) * 100, 0), 100)
    }

    private static func completedDoseLogs(for protocolItem: AIScendProtocol, logs: [DoseLog]) -> [DoseLog] {
        logs
            .filter { $0.protocolId == protocolItem.id && $0.status == .completed && ($0.takenAt ?? $0.scheduledFor) <= .now }
            .sorted { ($0.takenAt ?? $0.scheduledFor) < ($1.takenAt ?? $1.scheduledFor) }
    }

    private static func containsEvent(on pointDate: Date, events: [Date], intervalHours: Int) -> Bool {
        let tolerance = max(Double(intervalHours) * 3600 / 2, 1800)
        return events.contains { abs($0.timeIntervalSince(pointDate)) <= tolerance }
    }

    private static func confidence(for protocolItem: AIScendProtocol, logs: [DoseLog], before date: Date) -> LevelModelConfidence {
        guard let halfLifeHours = protocolItem.halfLifeHours, halfLifeHours > 0 else {
            return .low
        }

        let priorLogs = logs.filter { ($0.takenAt ?? $0.scheduledFor) <= date }
        guard priorLogs.count >= 2 else {
            return .low
        }

        guard protocolItem.frequencyType != .asNeeded else {
            return .medium
        }

        let sortedDates = priorLogs.map { $0.takenAt ?? $0.scheduledFor }.sorted()
        let gaps = zip(sortedDates, sortedDates.dropFirst()).map { $1.timeIntervalSince($0) / 3600 }
        guard let averageGap = gaps.isEmpty ? nil : gaps.reduce(0, +) / Double(gaps.count) else {
            return .medium
        }

        let inconsistentGapCount = gaps.filter { abs($0 - averageGap) > max(averageGap * 0.6, halfLifeHours * 0.5) }.count
        return inconsistentGapCount <= max(1, gaps.count / 3) ? .high : .medium
    }
}

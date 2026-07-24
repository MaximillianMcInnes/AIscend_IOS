//
//  CompoundTrackingModels.swift
//  AIscend
//

import Foundation

// MARK: - Protocols

enum CompoundDoseRoute: String, Codable, CaseIterable, Hashable, Sendable {
    case subcutaneous = "SC"
    case intramuscular = "IM"
    case oral
    case topical
    case other
}

enum CompoundDoseFrequency: String, Codable, CaseIterable, Hashable, Sendable {
    case daily
    case weekly
    case biweekly
    case custom
}

struct CompoundProtocol: Codable, Equatable, Hashable, Identifiable, Sendable {
    let id: UUID
    var name: String
    var doseAmount: Double
    var doseUnit: String
    var frequency: CompoundDoseFrequency
    var route: CompoundDoseRoute
    var cycleWeeks: Int?
    var startDate: Date
    var notes: String?
    var isActive: Bool

    var weekOfCycle: Int? {
        guard let cycleWeeks, cycleWeeks > 0 else { return nil }
        let days = Calendar.current.dateComponents([.day], from: startDate, to: .now).day ?? 0
        let week = (days / 7) + 1
        return min(max(week, 1), cycleWeeks)
    }
}

struct CompoundProtocolCardSnapshot: Equatable, Hashable, Sendable {
    let protocolID: UUID
    let name: String
    let doseLine: String
    let progressLine: String
    let compliancePercent: Int
    let nextDoseAt: Date?
}

// MARK: - Dashboard

struct CompoundReadinessScore: Equatable, Hashable, Sendable {
    let score: Int
    let label: String
}

struct CompoundNextDoseAction: Equatable, Hashable, Sendable {
    let protocolName: String
    let scheduledAt: Date
    let doseLine: String
    let route: CompoundDoseRoute
}

enum CompoundBiometricKind: String, CaseIterable, Codable, Identifiable, Hashable, Sendable {
    case weight
    case bodyFat
    case waist
    case sleep
    case glucose

    var id: String { rawValue }

    var title: String {
        switch self {
        case .weight: "Weight"
        case .bodyFat: "BF%"
        case .waist: "Waist"
        case .sleep: "Sleep"
        case .glucose: "Glucose"
        }
    }
}

struct CompoundBodyMetricSnapshot: Equatable, Hashable, Sendable {
    let kind: CompoundBiometricKind
    let value: String
    let deltaLine: String
}

enum CompoundComplianceDayStatus: String, Codable, Hashable, Sendable {
    case completed
    case partial
    case missed
    case pending
    case future
}

struct CompoundWeeklyComplianceDay: Equatable, Hashable, Identifiable, Sendable {
    let weekdaySymbol: String
    let status: CompoundComplianceDayStatus

    var id: String { weekdaySymbol }
}

struct CompoundAlert: Equatable, Hashable, Identifiable, Sendable {
    let id: UUID
    let message: String
    let severity: CompoundAlertSeverity
}

enum CompoundAlertSeverity: String, Codable, Hashable, Sendable {
    case info
    case warning
    case critical
}

struct CompoundAIInsight: Equatable, Hashable, Sendable {
    let headline: String
    let bullets: [String]
}

struct CompoundProgressSnapshot: Equatable, Hashable, Sendable {
    let windowDays: Int
    let weightDelta: String
    let compliancePercent: Int
    let appetiteDeltaPercent: Int?
    let sleepDeltaPercent: Int?
}

struct CompoundTrackingDashboardSnapshot: Equatable, Sendable {
    let greetingLine: String
    let contextLine: String
    let readiness: CompoundReadinessScore?
    let activeProtocols: [CompoundProtocolCardSnapshot]
    let nextDose: CompoundNextDoseAction?
    let bodyMetric: CompoundBodyMetricSnapshot?
    let weeklyCompliance: [CompoundWeeklyComplianceDay]
    let aiInsight: CompoundAIInsight?
    let alerts: [CompoundAlert]
    let progressSnapshot: CompoundProgressSnapshot?
}

// MARK: - Tracking / logs

struct CompoundDoseLogEntry: Codable, Equatable, Hashable, Identifiable, Sendable {
    let id: UUID
    let protocolID: UUID
    let protocolName: String
    let takenAt: Date
    let wasOnSchedule: Bool
}

struct CompoundBiometricLogEntry: Codable, Equatable, Hashable, Identifiable, Sendable {
    let id: UUID
    let date: Date
    let weightLbs: Double?
    let waistInches: Double?
    let systolicBP: Int?
    let diastolicBP: Int?
    let fastingGlucoseMgDl: Int?
    let sleepHours: Double?
    let restingHR: Int?
    let bodyFatPercent: Double?
}

enum CompoundSymptomKind: String, CaseIterable, Codable, Identifiable, Hashable, Sendable {
    case appetite
    case energy
    case nausea
    case mood
    case libido

    var id: String { rawValue }

    var title: String {
        rawValue.capitalized
    }
}

struct CompoundSymptomReading: Codable, Equatable, Hashable, Sendable {
    let kind: CompoundSymptomKind
    /// 0–10 inclusive.
    let level: Int
}

struct CompoundDailyLog: Codable, Equatable, Hashable, Identifiable, Sendable {
    let id: UUID
    let date: Date
    var doseEntries: [CompoundDoseLogEntry]
    var biometric: CompoundBiometricLogEntry?
    var symptoms: [CompoundSymptomReading]
}

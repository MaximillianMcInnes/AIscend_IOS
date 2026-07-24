import Foundation

struct VoiceAggregate: Codable, Equatable, Sendable {
    let sessionCount: Int
    let averagePitchHz: Double?
    let medianPitchHz: Double?
    let comfortableLowHz: Double?
    let comfortableHighHz: Double?
    let averageStabilityScore: Double?
    let averageComfortScore: Double?
}

struct VoiceProfileSessionSnapshot: Codable, Equatable, Sendable {
    let sessionId: String
    let createdAt: Date
    let recordingType: VoiceRecordingType
    let averagePitchHz: Double?
    let medianPitchHz: Double?
    let comfortableLowHz: Double?
    let comfortableHighHz: Double?
    let stabilityScore: Double?
    let confidenceScore: Double
}

struct VoiceProfileSummary: Codable, Equatable, Sendable {
    let userId: String
    let firstBaselineSessionId: String?
    let latestSessionId: String?
    let firstBaseline: VoiceProfileSessionSnapshot?
    let latestSession: VoiceProfileSessionSnapshot?
    let sevenDay: VoiceAggregate
    let thirtyDay: VoiceAggregate
    let allTime: VoiceAggregate
    let currentStreakDays: Int
    let longestStreakDays: Int
    let preferredGoalIds: [String]
    let stopOnPain: Bool
    let stopOnHoarseness: Bool
    let lastTrainingDate: Date?
}

struct VoiceTrainingSessionRecord: Codable, Identifiable, Sendable {
    let id: String; let userId: String; let exerciseId: String; let startedAt: Date
    let completedAt: Date?; let durationSeconds: Double; let completed: Bool
}

struct VoiceGoalRecord: Codable, Identifiable, Sendable {
    let id: String; let userId: String; let createdAt: Date; let title: String
    let metric: String; let targetDirection: String; let isActive: Bool
}

struct VoiceCheckinRecord: Codable, Identifiable, Sendable {
    let id: String; let userId: String; let createdAt: Date; let sessionId: String?
    let comfortScore: Int?; let strainScore: Int?; let hoarseness: Bool; let pain: Bool
}

struct VoiceAchievementRecord: Codable, Identifiable, Sendable {
    let id: String; let userId: String; let achievementId: String; let earnedAt: Date
}

struct VoiceMetricsExport: Codable, Sendable {
    let id: String
    let createdAt: Date
    let recordingType: VoiceRecordingType
    let promptId: String?
    let durationSeconds: Double
    let metrics: VoiceMetrics
    let context: VoiceSessionContext?

    init(_ session: VoiceSession) {
        id = session.id; createdAt = session.createdAt; recordingType = session.recordingType
        promptId = session.promptId; durationSeconds = session.durationSeconds
        metrics = session.metrics; context = session.context
    }
}

enum VoiceProfileAggregator {
    static func make(userId: String, sessions: [VoiceSession], preferredGoalIds: [String] = []) -> VoiceProfileSummary {
        let ordered = sessions.sorted { $0.createdAt < $1.createdAt }
        let now = Date()
        let baseline = ordered.first { $0.recordingType == .baseline || $0.recordingType == .standardPhrase }
        let latest = ordered.last
        return VoiceProfileSummary(
            userId: userId,
            firstBaselineSessionId: baseline?.id,
            latestSessionId: latest?.id,
            firstBaseline: baseline.map(snapshot), latestSession: latest.map(snapshot),
            sevenDay: aggregate(ordered.filter { $0.createdAt >= Calendar.current.date(byAdding: .day, value: -7, to: now) ?? .distantPast }),
            thirtyDay: aggregate(ordered.filter { $0.createdAt >= Calendar.current.date(byAdding: .day, value: -30, to: now) ?? .distantPast }),
            allTime: aggregate(ordered),
            currentStreakDays: VoiceProgressAnalytics.currentStreak(ordered, now: now),
            longestStreakDays: VoiceProgressAnalytics.longestStreak(ordered),
            preferredGoalIds: Array(preferredGoalIds.prefix(20)),
            stopOnPain: true, stopOnHoarseness: true,
            lastTrainingDate: ordered.last(where: { $0.recordingType == .exercise || $0.context?.completedExerciseId != nil })?.createdAt
        )
    }

    private static func snapshot(_ session: VoiceSession) -> VoiceProfileSessionSnapshot {
        VoiceProfileSessionSnapshot(sessionId: session.id, createdAt: session.createdAt,
            recordingType: session.recordingType, averagePitchHz: session.metrics.averagePitchHz,
            medianPitchHz: session.metrics.medianPitchHz,
            comfortableLowHz: session.pitchAnalysis?.percentile10Hz,
            comfortableHighHz: session.pitchAnalysis?.percentile90Hz,
            stabilityScore: session.metrics.vocalStabilityScore,
            confidenceScore: session.metrics.confidenceScore)
    }

    private static func aggregate(_ sessions: [VoiceSession]) -> VoiceAggregate {
        VoiceAggregate(
            sessionCount: sessions.count,
            averagePitchHz: mean(sessions.compactMap(\.metrics.averagePitchHz)),
            medianPitchHz: mean(sessions.compactMap(\.metrics.medianPitchHz)),
            comfortableLowHz: mean(sessions.compactMap { $0.pitchAnalysis?.percentile10Hz }),
            comfortableHighHz: mean(sessions.compactMap { $0.pitchAnalysis?.percentile90Hz }),
            averageStabilityScore: mean(sessions.compactMap(\.metrics.vocalStabilityScore)),
            averageComfortScore: mean(sessions.compactMap(\.context?.comfortScore))
        )
    }

    private static func mean(_ values: [Double]) -> Double? {
        values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
    }
}

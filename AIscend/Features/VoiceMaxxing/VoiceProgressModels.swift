import Foundation

enum VoiceRecordingEnvironment: String, Codable, CaseIterable, Identifiable, Sendable {
    case quiet
    case someBackgroundNoise = "some_background_noise"
    case noisy
    var id: String { rawValue }
    var title: String {
        switch self { case .quiet: "Quiet"; case .someBackgroundNoise: "Some background noise"; case .noisy: "Noisy" }
    }
}

struct VoiceSessionContext: Codable, Equatable, Sendable {
    let trainingMinutes: Double
    let completedExerciseId: String?
    let comfortScore: Double?
    let reportedStrain: Bool
    let reportedHoarseness: Bool
    let reportedPain: Bool
    let microphoneRoute: String?
    let recordingEnvironment: VoiceRecordingEnvironment?
    let signalQualityScore: Double?

    init(trainingMinutes: Double, completedExerciseId: String?, comfortScore: Double?, reportedStrain: Bool,
         reportedHoarseness: Bool, reportedPain: Bool = false, microphoneRoute: String?,
         recordingEnvironment: VoiceRecordingEnvironment?, signalQualityScore: Double?) {
        self.trainingMinutes = trainingMinutes; self.completedExerciseId = completedExerciseId
        self.comfortScore = comfortScore; self.reportedStrain = reportedStrain
        self.reportedHoarseness = reportedHoarseness; self.reportedPain = reportedPain
        self.microphoneRoute = microphoneRoute; self.recordingEnvironment = recordingEnvironment
        self.signalQualityScore = signalQualityScore
    }

    private enum CodingKeys: String, CodingKey {
        case trainingMinutes, completedExerciseId, comfortScore, reportedStrain, reportedHoarseness,
             reportedPain, microphoneRoute, recordingEnvironment, signalQualityScore
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            trainingMinutes: try values.decodeIfPresent(Double.self, forKey: .trainingMinutes) ?? 0,
            completedExerciseId: try values.decodeIfPresent(String.self, forKey: .completedExerciseId),
            comfortScore: try values.decodeIfPresent(Double.self, forKey: .comfortScore),
            reportedStrain: try values.decodeIfPresent(Bool.self, forKey: .reportedStrain) ?? false,
            reportedHoarseness: try values.decodeIfPresent(Bool.self, forKey: .reportedHoarseness) ?? false,
            reportedPain: try values.decodeIfPresent(Bool.self, forKey: .reportedPain) ?? false,
            microphoneRoute: try values.decodeIfPresent(String.self, forKey: .microphoneRoute),
            recordingEnvironment: try values.decodeIfPresent(VoiceRecordingEnvironment.self, forKey: .recordingEnvironment),
            signalQualityScore: try values.decodeIfPresent(Double.self, forKey: .signalQualityScore)
        )
    }
}

struct VoiceProgressSummary: Codable, Equatable, Sendable {
    let sessionCount: Int
    let totalTrainingMinutes: Double
    let currentStreakDays: Int
    let longestStreakDays: Int
    let firstMedianPitchHz: Double?
    let latestMedianPitchHz: Double?
    let medianPitchChangeHz: Double?
    let medianPitchChangeSemitones: Double?
    let stabilityChangePercent: Double?
    let averageComfortScore: Double?
}

enum VoiceProgressTimeFilter: String, CaseIterable, Identifiable, Sendable {
    case sevenDays, thirtyDays, threeMonths, sixMonths, oneYear, allTime
    var id: String { rawValue }
    var title: String {
        switch self { case .sevenDays: "7D"; case .thirtyDays: "30D"; case .threeMonths: "3M"; case .sixMonths: "6M"; case .oneYear: "1Y"; case .allTime: "All" }
    }
    var days: Int? {
        switch self { case .sevenDays: 7; case .thirtyDays: 30; case .threeMonths: 90; case .sixMonths: 183; case .oneYear: 365; case .allTime: nil }
    }
}

enum VoiceRollingWindow: String, CaseIterable, Identifiable, Sendable {
    case threeSessions, sevenSessions, fourteenSessions, thirtyDays
    var id: String { rawValue }
    var title: String {
        switch self { case .threeSessions: "3 sessions"; case .sevenSessions: "7 sessions"; case .fourteenSessions: "14 sessions"; case .thirtyDays: "30 days" }
    }
}

enum VoiceProgressMetric: String, CaseIterable, Identifiable, Sendable {
    case averagePitch, medianPitch, comfortableLow, comfortableHigh, pitchRange, stability, variation, voiced, pace, pause, resonance, comfort
    var id: String { rawValue }
    var title: String {
        switch self {
        case .averagePitch: "Average voice frequency"; case .medianPitch: "Median pitch"; case .comfortableLow: "Comfortable lower boundary"; case .comfortableHigh: "Comfortable upper boundary"; case .pitchRange: "Pitch range"; case .stability: "Pitch stability"; case .variation: "Pitch variation"; case .voiced: "Voiced percentage"; case .pace: "Speaking pace"; case .pause: "Average pause"; case .resonance: "Resonance estimate"; case .comfort: "Reported comfort"
        }
    }
    var unit: String {
        switch self { case .averagePitch, .medianPitch, .comfortableLow, .comfortableHigh: "Hz"; case .pitchRange, .variation: "semitones"; case .stability, .voiced, .resonance: "%"; case .pace: "wpm"; case .pause: "seconds"; case .comfort: "/5" }
    }
    func value(_ session: VoiceSession) -> Double? {
        switch self {
        case .averagePitch: session.pitchAnalysis?.averageHz ?? session.metrics.averagePitchHz
        case .medianPitch: session.metrics.medianPitchHz
        case .comfortableLow: session.pitchAnalysis?.percentile10Hz ?? session.metrics.minimumPitchHz
        case .comfortableHigh: session.pitchAnalysis?.percentile90Hz ?? session.metrics.maximumPitchHz
        case .pitchRange: session.pitchAnalysis?.rangeSemitones ?? session.metrics.pitchRangeSemitones
        case .stability: session.metrics.vocalStabilityScore
        case .variation: session.metrics.pitchVariation
        case .voiced: session.metrics.voicedPercentage
        case .pace: session.metrics.speakingRateWordsPerMinute
        case .pause: session.metrics.averagePauseDuration
        case .resonance: session.metrics.estimatedResonanceScore
        case .comfort: session.context?.comfortScore
        }
    }
}

struct VoiceProgressPoint: Identifiable, Equatable, Sendable {
    let session: VoiceSession
    let value: Double
    let rollingAverage: Double?
    var id: String { session.id }
    var isLowConfidence: Bool { session.metrics.confidenceScore < PitchAnalysisResult.authoritativeConfidenceThreshold }
}

enum VoiceComparabilityLevel: String, Sendable { case high, moderate, low, unavailable }

struct VoiceRecordingConsistency: Equatable, Sendable {
    let score: Int?
    let level: VoiceComparabilityLevel
    let matchingFactors: [String]
    let differingFactors: [String]
    var supportsStrongComparison: Bool { score.map { $0 >= 65 } ?? false }
}

enum VoiceCalendarEventKind: String, CaseIterable, Hashable, Sendable {
    case recording, exercise, rest, discomfort, lowConfidence
}

struct VoiceCalendarDay: Identifiable, Sendable {
    let date: Date
    let events: Set<VoiceCalendarEventKind>
    var id: Date { date }
}

struct VoiceAchievement: Identifiable, Sendable {
    let id: String
    let title: String
    let detail: String
    let symbol: String
    let earned: Bool
}

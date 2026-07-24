import Foundation

enum VoiceRecordingType: String, Codable, CaseIterable, Identifiable, Sendable {
    case baseline
    case standardPhrase
    case freeSpeech
    case sustainedVowel
    case pitchGlide
    case exercise

    var id: String { rawValue }

    var title: String {
        switch self {
        case .baseline: "Baseline"
        case .standardPhrase: "Standard phrase"
        case .freeSpeech: "Free speech"
        case .sustainedVowel: "Sustained vowel"
        case .pitchGlide: "Pitch glide"
        case .exercise: "Exercise"
        }
    }
}

struct VoiceMetrics: Codable, Equatable, Sendable {
    let averagePitchHz: Double?
    let medianPitchHz: Double?
    let minimumPitchHz: Double?
    let maximumPitchHz: Double?
    let pitchRangeHz: Double?
    let pitchRangeSemitones: Double?
    let pitchVariation: Double?
    let voicedPercentage: Double?
    let speakingRateWordsPerMinute: Double?
    let averagePauseDuration: Double?
    let vocalStabilityScore: Double?
    let estimatedResonanceScore: Double?
    let confidenceScore: Double

    static let unavailable = VoiceMetrics(
        averagePitchHz: nil, medianPitchHz: nil, minimumPitchHz: nil,
        maximumPitchHz: nil, pitchRangeHz: nil, pitchRangeSemitones: nil,
        pitchVariation: nil, voicedPercentage: nil, speakingRateWordsPerMinute: nil,
        averagePauseDuration: nil, vocalStabilityScore: nil,
        estimatedResonanceScore: nil, confidenceScore: 0
    )
}

struct VoiceSession: Codable, Identifiable, Equatable, Sendable {
    let id: String
    let userId: String
    let createdAt: Date
    let durationSeconds: Double
    let recordingType: VoiceRecordingType
    let promptId: String?
    let audioStoragePath: String?
    let metrics: VoiceMetrics
    let coaching: VoiceCoachingResult?
    let pitchAnalysis: PitchAnalysisResult?
    let context: VoiceSessionContext?

    init(
        id: String,
        userId: String,
        createdAt: Date,
        durationSeconds: Double,
        recordingType: VoiceRecordingType,
        promptId: String?,
        audioStoragePath: String?,
        metrics: VoiceMetrics,
        coaching: VoiceCoachingResult?,
        pitchAnalysis: PitchAnalysisResult? = nil,
        context: VoiceSessionContext? = nil
    ) {
        self.id = id
        self.userId = userId
        self.createdAt = createdAt
        self.durationSeconds = durationSeconds
        self.recordingType = recordingType
        self.promptId = promptId
        self.audioStoragePath = audioStoragePath
        self.metrics = metrics
        self.coaching = coaching
        self.pitchAnalysis = pitchAnalysis
        self.context = context
    }
}

struct VoicePrompt: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let text: String
    let recommendedDuration: TimeInterval

    static let standard = VoicePrompt(
        id: "standard-phrase-v1",
        title: "Standard comparison phrase",
        text: "Today I am recording my natural speaking voice. I will speak clearly and comfortably without forcing my pitch.",
        recommendedDuration: 12
    )

    static let baseline = VoicePrompt(
        id: "baseline-v1",
        title: "Baseline phrase",
        text: "Today I am recording my natural speaking voice. I will speak clearly and comfortably without forcing my pitch.",
        recommendedDuration: 12
    )

    static let freeSpeech = VoicePrompt(
        id: "free-speech-v1", title: "Speak naturally",
        text: "Talk for 20–30 seconds about your day, something you noticed, or what you plan to do next.",
        recommendedDuration: 25
    )

    static let sustainedVowel = VoicePrompt(
        id: "sustained-ah-v1", title: "Comfortable ‘ah’",
        text: "Take an easy breath, then sustain ‘ah’ comfortably for about five seconds. Do not chase a lower pitch.",
        recommendedDuration: 5
    )

    static let pitchGlide = VoicePrompt(
        id: "pitch-glide-v1", title: "Gentle downward glide",
        text: "Gently glide from a comfortable higher note to a comfortable lower note. Keep it easy and do not push either end.",
        recommendedDuration: 6
    )

    static func recordingPrompt(for type: VoiceRecordingType) -> VoicePrompt {
        switch type {
        case .baseline: .baseline
        case .standardPhrase: .standard
        case .freeSpeech: .freeSpeech
        case .sustainedVowel: .sustainedVowel
        case .pitchGlide: .pitchGlide
        case .exercise: .standard
        }
    }
}

struct VoiceSettings: Codable, Equatable, Sendable {
    var syncSessionMetrics: Bool = true
    var cloudPrivacyMode: VoiceCloudPrivacyMode = .metricsOnly
    var retainRecordingsOnDevice: Bool = false
    var hapticsEnabled: Bool = true
    var showProgressAchievements: Bool = true

    private enum CodingKeys: String, CodingKey { case syncSessionMetrics, cloudPrivacyMode, retainRecordingsOnDevice, hapticsEnabled, showProgressAchievements }
    init() {}
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        syncSessionMetrics = try container.decodeIfPresent(Bool.self, forKey: .syncSessionMetrics) ?? true
        cloudPrivacyMode = try container.decodeIfPresent(VoiceCloudPrivacyMode.self, forKey: .cloudPrivacyMode) ?? .metricsOnly
        retainRecordingsOnDevice = try container.decodeIfPresent(Bool.self, forKey: .retainRecordingsOnDevice) ?? false
        hapticsEnabled = try container.decodeIfPresent(Bool.self, forKey: .hapticsEnabled) ?? true
        showProgressAchievements = try container.decodeIfPresent(Bool.self, forKey: .showProgressAchievements) ?? true
    }

    var syncsMetrics: Bool { syncSessionMetrics && cloudPrivacyMode != .doNotUpload }
}

enum VoiceCloudPrivacyMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case doNotUpload = "do_not_upload"
    case temporaryAnalysis = "temporary_analysis"
    case saveRecordings = "save_recordings"
    case metricsOnly = "metrics_only"

    var id: String { rawValue }
    var title: String {
        switch self {
        case .doNotUpload: "Do not upload"
        case .temporaryAnalysis: "Upload temporarily"
        case .saveRecordings: "Save recordings to history"
        case .metricsOnly: "Save metrics only"
        }
    }
    var detail: String {
        switch self {
        case .doNotUpload: "Keep audio and measurements on this device only."
        case .temporaryAnalysis: "Upload audio for processing, then automatically delete it while retaining metrics."
        case .saveRecordings: "Keep uploaded audio with your private session history until you delete it."
        case .metricsOnly: "Sync acoustic summaries without uploading raw audio. Recommended default."
        }
    }
}

enum VoiceSafety {
    static let shortDisclaimer = "Acoustic measurements are approximate and can vary with microphone quality, environment, and vocal condition."
    static let fullDisclaimer = "Measurements vary with microphone quality, environment, and vocal condition. Do not force your voice lower. Stop training if you feel pain or experience persistent hoarseness or loss of voice. Persistent vocal problems should be assessed by a qualified speech-language pathologist or clinician."
}

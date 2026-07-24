import Foundation

enum VoiceGoal: String, Codable, CaseIterable, Identifiable, Sendable {
    case slightlyDeeper = "slightly_deeper", stability, fullerResonance = "fuller_resonance"
    case lessVocalFry = "less_vocal_fry", confidentProjection = "confident_projection"
    case slowerSpeech = "slower_speech", clearerArticulation = "clearer_articulation"
    case controlledIntonation = "controlled_intonation", breathSupport = "breath_support"
    case trackingOnly = "tracking_only"
    var id: String { rawValue }
    var title: String {
        switch self {
        case .slightlyDeeper: "Slightly deeper perceived voice"; case .stability: "More stable voice"
        case .fullerResonance: "Fuller resonance"; case .lessVocalFry: "Less vocal fry"
        case .confidentProjection: "More confident projection"; case .slowerSpeech: "Slower speech"
        case .clearerArticulation: "Clearer articulation"; case .controlledIntonation: "More controlled intonation"
        case .breathSupport: "Better breath support"; case .trackingOnly: "Voice tracking only"
        }
    }
    var symbol: String {
        switch self {
        case .slightlyDeeper: "arrow.down.right"; case .stability: "metronome"; case .fullerResonance: "waveform"
        case .lessVocalFry: "waveform.badge.minus"; case .confidentProjection: "speaker.wave.2"
        case .slowerSpeech: "tortoise"; case .clearerArticulation: "text.bubble"
        case .controlledIntonation: "waveform.path"; case .breathSupport: "wind"; case .trackingOnly: "chart.xyaxis.line"
        }
    }
    var firestoreDirection: String { self == .slightlyDeeper ? "decrease" : self == .trackingOnly ? "maintain" : "consistency" }
}

enum VoiceTrainingExperience: String, Codable, CaseIterable, Identifiable, Sendable {
    case new, someExperience = "some_experience", experienced
    var id: String { rawValue }
    var title: String { switch self { case .new: "New to voice training"; case .someExperience: "Some experience"; case .experienced: "Experienced" } }
}

enum VoiceRecordingPrivacyMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case doNotUpload = "do_not_upload", temporaryAnalysis = "temporary_analysis"
    case saveRecordings = "save_recordings", metricsOnly = "metrics_only"
    var id: String { rawValue }
    var cloudMode: VoiceCloudPrivacyMode { VoiceCloudPrivacyMode(rawValue: rawValue) ?? .metricsOnly }
    var title: String { cloudMode.title }
    var detail: String { cloudMode.detail }
}

struct VoiceReminderSchedule: Codable, Equatable, Sendable {
    let weekdays: [Int]
    let hour: Int
    let minute: Int
}

struct VoiceGoalProfile: Codable, Equatable, Sendable {
    let goals: [VoiceGoal]
    let experienceLevel: VoiceTrainingExperience
    let preferredDailyMinutes: Int
    let saveRecordingPreference: VoiceRecordingPrivacyMode
    let remindersEnabled: Bool
    let baselineCompleted: Bool
    let hasCurrentThroatPain: Bool
    let hasPersistentHoarseness: Bool
    let previouslyWorkedWithVoiceCoach: Bool
    let reminderSchedule: VoiceReminderSchedule?
    let completedAt: Date?
}

struct VoiceWeeklyPlanDay: Codable, Identifiable, Equatable, Sendable {
    let day: Int
    let exerciseIds: [String]
    let isRestDay: Bool
    var id: Int { day }
}

struct VoiceWeeklyPlan: Codable, Equatable, Sendable {
    let week: Int
    let dailyTargetMinutes: Int
    let sessions: [VoiceWeeklyPlanDay]
    let safetyHold: Bool
    let generatedAt: Date
}

enum VoiceWeeklyPlanGenerator {
    static func make(profile: VoiceGoalProfile, now: Date = .now) -> VoiceWeeklyPlan {
        if profile.hasCurrentThroatPain || profile.hasPersistentHoarseness {
            return VoiceWeeklyPlan(week: 1, dailyTargetMinutes: 0,
                sessions: (1...7).map { VoiceWeeklyPlanDay(day: $0, exerciseIds: [], isRestDay: true) },
                safetyHold: true, generatedAt: now)
        }
        let target = min(max(profile.preferredDailyMinutes, 5), 20)
        let trainingDays = profile.experienceLevel == .new ? 4 : target <= 5 ? 4 : 5
        var recommendations = profile.goals == [.trackingOnly] ? ["steady_reading_01"] : ["vocal_warm_up_01"]
        for goal in profile.goals where goal != .trackingOnly { recommendations.append(contentsOf: exercises(for: goal)) }
        recommendations = recommendations.reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
        let pattern = trainingDays == 4 ? [true, true, false, true, false, true, false] : [true, true, false, true, true, false, true]
        var exerciseIndex = 1
        let days = pattern.enumerated().map { index, trains -> VoiceWeeklyPlanDay in
            guard trains else { return VoiceWeeklyPlanDay(day: index + 1, exerciseIds: [], isRestDay: true) }
            var ids = [recommendations[0]]
            let count = target <= 5 ? 1 : target <= 10 ? 2 : 3
            for _ in 0..<count where recommendations.count > 1 {
                ids.append(recommendations[exerciseIndex % recommendations.count]); exerciseIndex += 1
            }
            return VoiceWeeklyPlanDay(day: index + 1,
                exerciseIds: ids.reduce(into: []) { if !$0.contains($1) { $0.append($1) } }, isRestDay: false)
        }
        return VoiceWeeklyPlan(week: 1, dailyTargetMinutes: target, sessions: days, safetyHold: false, generatedAt: now)
    }

    static func containsPitchLoweringExercise(_ plan: VoiceWeeklyPlan) -> Bool {
        plan.sessions.flatMap(\.exerciseIds).contains { $0 == "comfortable_downward_glides_01" || $0 == "downward_sentence_endings_01" }
    }

    private static func exercises(for goal: VoiceGoal) -> [String] {
        switch goal {
        case .slightlyDeeper: ["comfortable_downward_glides_01", "resonant_humming_01"]
        case .stability: ["steady_reading_01", "breath_supported_phrases_01"]
        case .fullerResonance: ["resonant_humming_01", "yawn_sigh_01"]
        case .lessVocalFry: ["breath_supported_phrases_01", "resonant_humming_01"]
        case .confidentProjection: ["relaxed_projection_01", "breath_supported_phrases_01"]
        case .slowerSpeech, .clearerArticulation: ["steady_reading_01", "breath_supported_phrases_01"]
        case .controlledIntonation: ["downward_sentence_endings_01", "steady_reading_01"]
        case .breathSupport: ["breath_supported_phrases_01", "yawn_sigh_01"]
        case .trackingOnly: ["steady_reading_01"]
        }
    }
}

import Foundation

enum VoiceTrainingLength: String, Codable, CaseIterable, Identifiable, Sendable {
    case five, ten, fifteen, custom
    var id: String { rawValue }
    var title: String {
        switch self { case .five: "5 minutes"; case .ten: "10 minutes"; case .fifteen: "15 minutes"; case .custom: "Custom" }
    }
    var fixedMinutes: Int? {
        switch self { case .five: 5; case .ten: 10; case .fifteen: 15; case .custom: nil }
    }
}

struct VoiceSafetyCheckin: Codable, Equatable, Sendable {
    let hasThroatPain: Bool
    let isUnusuallyHoarse: Bool
    let speakingFeelsEffortful: Bool
    let trainedHeavilyYesterday: Bool

    var requiresRecovery: Bool { hasThroatPain || isUnusuallyHoarse || speakingFeelsEffortful }
}

struct VoiceSessionReflection: Codable, Equatable, Sendable {
    let comfortScore: Int
    let feltThroatTension: Bool
    let experiencedPain: Bool
    let becameHoarse: Bool
    let difficultyScore: Int
    let wouldRepeat: Bool

    var requiresGentlerNextSession: Bool {
        experiencedPain || becameHoarse || feltThroatTension || difficultyScore >= 4 || !wouldRepeat
    }
}

struct VoiceTrainingSession: Codable, Identifiable, Equatable, Sendable {
    let id: String
    let startedAt: Date
    let completedAt: Date?
    let plannedExerciseIds: [String]
    let completedExerciseIds: [String]
    let totalDurationSeconds: Double
    let preSessionCheckin: VoiceSafetyCheckin
    let postSessionCheckin: VoiceSessionReflection?
    let practiceRecordingSessionId: String?

    var isCompleted: Bool { completedAt != nil }
    var wasRecoveryOnly: Bool { preSessionCheckin.requiresRecovery && plannedExerciseIds.isEmpty }
}

struct VoiceDailyTrainingPlan: Equatable, Sendable {
    let targetMinutes: Int
    let exerciseIds: [String]
    let wasReducedForRecovery: Bool

    var warmupId: String { "vocal_warm_up_01" }
    var mainExerciseIds: [String] { exerciseIds.filter { $0 != warmupId } }
}

enum VoiceDailyTrainingPlanner {
    static func make(
        requestedMinutes: Int,
        profile: VoiceGoalProfile?,
        weeklyPlan: VoiceWeeklyPlan?,
        recentSessions: [VoiceTrainingSession],
        checkin: VoiceSafetyCheckin? = nil,
        now: Date = .now
    ) -> VoiceDailyTrainingPlan {
        let priorNeedsGentlerSession = recentSessions
            .sorted { $0.startedAt > $1.startedAt }
            .compactMap(\.postSessionCheckin)
            .first?.requiresGentlerNextSession == true
        let reduce = priorNeedsGentlerSession || checkin?.trainedHeavilyYesterday == true
        let minutes = reduce ? min(requestedMinutes, 5) : min(max(requestedMinutes, 5), 30)
        let mainCount = minutes <= 10 || reduce ? 2 : 3

        let weekday = Calendar.current.component(.weekday, from: now)
        let mondayBasedDay = ((weekday + 5) % 7) + 1
        var candidates = weeklyPlan?.sessions.first(where: { $0.day == mondayBasedDay && !$0.isRestDay })?.exerciseIds ?? []
        candidates.removeAll { $0 == "vocal_warm_up_01" }
        candidates.append(contentsOf: fallbackExercises(for: profile?.goals ?? [.stability]))
        candidates = candidates.reduce(into: []) { if !$0.contains($1) && $1 != "vocal_warm_up_01" { $0.append($1) } }

        return VoiceDailyTrainingPlan(
            targetMinutes: minutes,
            exerciseIds: ["vocal_warm_up_01"] + Array(candidates.prefix(mainCount)),
            wasReducedForRecovery: reduce
        )
    }

    static func allocationSeconds(for exerciseId: String, plan: VoiceDailyTrainingPlan) -> Int {
        let totalSeconds = plan.targetMinutes * 60
        let warmupSeconds = min(180, max(60, totalSeconds / 4))
        if exerciseId == plan.warmupId { return warmupSeconds }
        let count = max(plan.mainExerciseIds.count, 1)
        return max(45, (totalSeconds - warmupSeconds) / count)
    }

    private static func fallbackExercises(for goals: [VoiceGoal]) -> [String] {
        var ids: [String] = []
        for goal in goals {
            switch goal {
            case .slightlyDeeper: ids += ["resonant_humming_01", "comfortable_downward_glides_01", "steady_reading_01"]
            case .stability: ids += ["steady_reading_01", "breath_supported_phrases_01", "resonant_humming_01"]
            case .fullerResonance: ids += ["resonant_humming_01", "yawn_sigh_01", "steady_reading_01"]
            case .lessVocalFry, .breathSupport: ids += ["breath_supported_phrases_01", "resonant_humming_01", "yawn_sigh_01"]
            case .confidentProjection: ids += ["relaxed_projection_01", "breath_supported_phrases_01", "steady_reading_01"]
            case .slowerSpeech, .clearerArticulation: ids += ["steady_reading_01", "breath_supported_phrases_01", "resonant_humming_01"]
            case .controlledIntonation: ids += ["downward_sentence_endings_01", "steady_reading_01", "breath_supported_phrases_01"]
            case .trackingOnly: ids += ["steady_reading_01", "breath_supported_phrases_01", "resonant_humming_01"]
            }
        }
        return ids.reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
    }
}

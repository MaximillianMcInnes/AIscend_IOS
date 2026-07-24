import Foundation
import Testing
@testable import AIscend

struct VoiceDailyTrainingTests {
    @Test(arguments: [
        VoiceSafetyCheckin(hasThroatPain: true, isUnusuallyHoarse: false, speakingFeelsEffortful: false, trainedHeavilyYesterday: false),
        VoiceSafetyCheckin(hasThroatPain: false, isUnusuallyHoarse: true, speakingFeelsEffortful: false, trainedHeavilyYesterday: false),
        VoiceSafetyCheckin(hasThroatPain: false, isUnusuallyHoarse: false, speakingFeelsEffortful: true, trainedHeavilyYesterday: false)
    ])
    func symptomsRequireRecovery(checkin: VoiceSafetyCheckin) {
        #expect(checkin.requiresRecovery)
    }

    @Test func heavyTrainingYesterdayShortensButDoesNotBlockTraining() {
        let checkin = VoiceSafetyCheckin(
            hasThroatPain: false,
            isUnusuallyHoarse: false,
            speakingFeelsEffortful: false,
            trainedHeavilyYesterday: true
        )
        let plan = VoiceDailyTrainingPlanner.make(
            requestedMinutes: 15,
            profile: profile,
            weeklyPlan: nil,
            recentSessions: [],
            checkin: checkin
        )

        #expect(!checkin.requiresRecovery)
        #expect(plan.targetMinutes == 5)
        #expect(plan.wasReducedForRecovery)
        #expect(plan.exerciseIds.first == "vocal_warm_up_01")
        #expect(plan.mainExerciseIds.count == 2)
    }

    @Test func longerSessionIncludesWarmupAndThreeExercises() {
        let plan = VoiceDailyTrainingPlanner.make(
            requestedMinutes: 15,
            profile: profile,
            weeklyPlan: nil,
            recentSessions: []
        )

        #expect(plan.targetMinutes == 15)
        #expect(plan.exerciseIds.first == "vocal_warm_up_01")
        #expect(plan.mainExerciseIds.count == 3)
        #expect(Set(plan.exerciseIds).count == plan.exerciseIds.count)
    }

    @Test func difficultReflectionMakesTheNextSessionGentler() {
        let reflection = VoiceSessionReflection(
            comfortScore: 2,
            feltThroatTension: true,
            experiencedPain: false,
            becameHoarse: false,
            difficultyScore: 4,
            wouldRepeat: false
        )
        let previous = VoiceTrainingSession(
            id: "previous",
            startedAt: .now.addingTimeInterval(-86_400),
            completedAt: .now.addingTimeInterval(-86_000),
            plannedExerciseIds: ["vocal_warm_up_01", "steady_reading_01"],
            completedExerciseIds: ["vocal_warm_up_01"],
            totalDurationSeconds: 240,
            preSessionCheckin: safeCheckin,
            postSessionCheckin: reflection,
            practiceRecordingSessionId: nil
        )

        let plan = VoiceDailyTrainingPlanner.make(
            requestedMinutes: 15,
            profile: profile,
            weeklyPlan: nil,
            recentSessions: [previous]
        )

        #expect(plan.targetMinutes == 5)
        #expect(plan.wasReducedForRecovery)
        #expect(plan.mainExerciseIds.count == 2)
    }

    @Test func trainingSessionRoundTripsAllSafetyAndReflectionFields() throws {
        let session = VoiceTrainingSession(
            id: "session-1",
            startedAt: Date(timeIntervalSince1970: 1_700_000_000),
            completedAt: Date(timeIntervalSince1970: 1_700_000_600),
            plannedExerciseIds: ["vocal_warm_up_01", "steady_reading_01"],
            completedExerciseIds: ["vocal_warm_up_01", "steady_reading_01"],
            totalDurationSeconds: 600,
            preSessionCheckin: safeCheckin,
            postSessionCheckin: VoiceSessionReflection(
                comfortScore: 4,
                feltThroatTension: false,
                experiencedPain: false,
                becameHoarse: false,
                difficultyScore: 2,
                wouldRepeat: true
            ),
            practiceRecordingSessionId: "recording-1"
        )

        let decoded = try JSONDecoder().decode(
            VoiceTrainingSession.self,
            from: JSONEncoder().encode(session)
        )
        #expect(decoded == session)
    }

    private var safeCheckin: VoiceSafetyCheckin {
        VoiceSafetyCheckin(
            hasThroatPain: false,
            isUnusuallyHoarse: false,
            speakingFeelsEffortful: false,
            trainedHeavilyYesterday: false
        )
    }

    private var profile: VoiceGoalProfile {
        VoiceGoalProfile(
            goals: [.stability, .breathSupport],
            experienceLevel: .new,
            preferredDailyMinutes: 10,
            saveRecordingPreference: .metricsOnly,
            remindersEnabled: false,
            baselineCompleted: true,
            hasCurrentThroatPain: false,
            hasPersistentHoarseness: false,
            previouslyWorkedWithVoiceCoach: false,
            reminderSchedule: nil,
            completedAt: .now
        )
    }
}

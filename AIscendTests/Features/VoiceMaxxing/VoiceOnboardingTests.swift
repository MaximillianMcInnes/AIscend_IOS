import Foundation
import Testing
@testable import AIscend

struct VoiceOnboardingTests {
    @Test func exposesAllRequestedGoalsWithoutDemographicFields() throws {
        #expect(VoiceGoal.allCases.count == 10)
        #expect(VoiceGoal.allCases.contains(.slightlyDeeper))
        #expect(VoiceGoal.allCases.contains(.trackingOnly))
        let json = String(decoding: try JSONEncoder().encode(profile(goals: [.stability])), as: UTF8.self).lowercased()
        #expect(!json.contains("sex"))
        #expect(!json.contains("gender"))
    }

    @Test func safetySymptomsCreateRestOnlyPlan() {
        let value = profile(goals: [.slightlyDeeper, .fullerResonance], pain: true)
        let plan = VoiceWeeklyPlanGenerator.make(profile: value, now: Date(timeIntervalSince1970: 1))
        #expect(plan.safetyHold)
        #expect(plan.dailyTargetMinutes == 0)
        #expect(plan.sessions.count == 7)
        #expect(plan.sessions.allSatisfy { $0.isRestDay && $0.exerciseIds.isEmpty })
        #expect(!VoiceWeeklyPlanGenerator.containsPitchLoweringExercise(plan))
    }

    @Test func beginnerPlanContainsRestDaysAndGoalExercises() {
        let value = profile(goals: [.stability, .breathSupport], minutes: 10)
        let plan = VoiceWeeklyPlanGenerator.make(profile: value, now: Date(timeIntervalSince1970: 1))
        let exercises = plan.sessions.flatMap(\.exerciseIds)
        #expect(!plan.safetyHold)
        #expect(plan.dailyTargetMinutes == 10)
        #expect(plan.sessions.filter(\.isRestDay).count == 3)
        #expect(exercises.contains("steady_reading_01"))
        #expect(exercises.contains("breath_supported_phrases_01"))
    }

    @Test func trackingOnlyDoesNotAddPitchLoweringExercises() {
        let plan = VoiceWeeklyPlanGenerator.make(profile: profile(goals: [.trackingOnly]))
        #expect(Set(plan.sessions.flatMap(\.exerciseIds)) == Set(["steady_reading_01"]))
        #expect(!VoiceWeeklyPlanGenerator.containsPitchLoweringExercise(plan))
    }

    @Test func privacyModeMapsToExistingCloudSettings() {
        #expect(VoiceRecordingPrivacyMode.metricsOnly.cloudMode == .metricsOnly)
        #expect(VoiceRecordingPrivacyMode.saveRecordings.cloudMode == .saveRecordings)
        #expect(VoiceRecordingPrivacyMode.doNotUpload.cloudMode == .doNotUpload)
    }

    private func profile(goals: [VoiceGoal], minutes: Int = 10, pain: Bool = false, hoarseness: Bool = false) -> VoiceGoalProfile {
        VoiceGoalProfile(goals: goals, experienceLevel: .new, preferredDailyMinutes: minutes,
            saveRecordingPreference: .metricsOnly, remindersEnabled: false, baselineCompleted: true,
            hasCurrentThroatPain: pain, hasPersistentHoarseness: hoarseness,
            previouslyWorkedWithVoiceCoach: false, reminderSchedule: nil, completedAt: .now)
    }
}

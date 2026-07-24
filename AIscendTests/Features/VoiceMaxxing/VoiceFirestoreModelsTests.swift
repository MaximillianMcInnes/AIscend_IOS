import Foundation
import Testing
@testable import AIscend

struct VoiceFirestoreModelsTests {
    @Test func privacyDefaultsToMetricsOnlyForNewAndLegacySettings() throws {
        #expect(VoiceSettings().cloudPrivacyMode == .metricsOnly)
        let legacy = try JSONDecoder().decode(VoiceSettings.self, from: Data(#"{"syncSessionMetrics":true}"#.utf8))
        #expect(legacy.cloudPrivacyMode == .metricsOnly)
        #expect(legacy.syncsMetrics)
    }

    @Test func storagePathsAreUserAndSessionScoped() throws {
        #expect(try VoiceAudioStorageService.path(userId: "user-123", sessionId: "session_456", fileExtension: "wav")
            == "voice_recordings/user-123/session_456/analysis.wav")
        #expect(throws: VoiceAudioStorageError.self) {
            try VoiceAudioStorageService.path(userId: "other/user", sessionId: "session", fileExtension: "caf")
        }
    }

    @Test func profileContainsRequestedWindowsBaselinesAndStreaks() {
        let calendar = Calendar(identifier: .gregorian)
        let now = Date()
        let yesterday = calendar.date(byAdding: .day, value: -1, to: now)!
        let sessions = [session("baseline", .baseline, yesterday), session("latest", .exercise, now)]
        let profile = VoiceProfileAggregator.make(userId: "user", sessions: sessions, preferredGoalIds: ["stability"])
        #expect(profile.firstBaselineSessionId == "baseline")
        #expect(profile.latestSessionId == "latest")
        #expect(profile.firstBaseline?.medianPitchHz == 150)
        #expect(profile.latestSession?.recordingType == .exercise)
        #expect(profile.sevenDay.sessionCount == 2)
        #expect(profile.thirtyDay.sessionCount == 2)
        #expect(profile.allTime.sessionCount == 2)
        #expect(profile.currentStreakDays == 2)
        #expect(profile.longestStreakDays == 2)
        #expect(profile.preferredGoalIds == ["stability"])
        #expect(profile.lastTrainingDate != nil)
        #expect(profile.stopOnPain && profile.stopOnHoarseness)
    }

    @Test func metricsExportExcludesAudioAndPitchContour() throws {
        let value = VoiceMetricsExport(session("one", .standardPhrase, .now))
        let json = String(decoding: try JSONEncoder().encode(value), as: UTF8.self)
        #expect(!json.contains("audioStoragePath"))
        #expect(!json.contains("pitchAnalysis"))
        #expect(json.contains("medianPitchHz"))
    }

    private func session(_ id: String, _ type: VoiceRecordingType, _ date: Date) -> VoiceSession {
        let metrics = VoiceMetrics(averagePitchHz: 151, medianPitchHz: 150, minimumPitchHz: 120,
            maximumPitchHz: 180, pitchRangeHz: 60, pitchRangeSemitones: 7,
            pitchVariation: 2, voicedPercentage: 80, speakingRateWordsPerMinute: 130,
            averagePauseDuration: 0.4, vocalStabilityScore: 75, estimatedResonanceScore: 65,
            confidenceScore: 0.9)
        let context = VoiceSessionContext(trainingMinutes: type == .exercise ? 2 : 0,
            completedExerciseId: type == .exercise ? "steady_reading_01" : nil, comfortScore: 4,
            reportedStrain: false, reportedHoarseness: false, microphoneRoute: "Built-in Microphone",
            recordingEnvironment: .quiet, signalQualityScore: 0.9)
        return VoiceSession(id: id, userId: "user", createdAt: date, durationSeconds: 12,
            recordingType: type, promptId: VoicePrompt.standard.id, audioStoragePath: nil,
            metrics: metrics, coaching: nil, context: context)
    }
}

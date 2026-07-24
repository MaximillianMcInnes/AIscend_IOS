import Foundation
import Testing
@testable import AIscend

struct VoiceMaxxingTests {
    @Test func detectsSyntheticFundamentalFrequency() {
        let sampleRate = 8_000.0
        let expected = 160.0
        let samples = (0..<Int(sampleRate * 3)).map { index in
            Float(sin(2 * Double.pi * expected * Double(index) / sampleRate) * 0.25)
        }
        let metrics = VoiceAudioAnalyzer.measure(samples: samples, sampleRate: sampleRate)
        #expect(metrics.averagePitchHz != nil)
        #expect(abs((metrics.averagePitchHz ?? 0) - expected) < 5)
        #expect(metrics.confidenceScore > 0.7)
    }

    @Test func coachingIsConservativeForLowConfidenceAudio() {
        let result = VoiceCoachingEngine.makeCoaching(for: .unavailable)
        #expect(result.summary.contains("not clear enough"))
        #expect(result.safetyNote.contains("approximate"))
    }

    @Test func modelsRoundTripWithDates() throws {
        let session = VoiceSession(id: "sample", userId: "user", createdAt: Date(timeIntervalSince1970: 100),
            durationSeconds: 12, recordingType: .standardPhrase, promptId: VoicePrompt.standard.id,
            audioStoragePath: nil, metrics: .unavailable, coaching: VoiceCoachingEngine.makeCoaching(for: .unavailable))
        let data = try JSONEncoder().encode(session)
        #expect(try JSONDecoder().decode(VoiceSession.self, from: data) == session)
    }

    @Test func coachingReturnsEveryComfortFirstCategory() {
        let metrics = VoiceMetrics(
            averagePitchHz: 150, medianPitchHz: 148, minimumPitchHz: 120, maximumPitchHz: 190,
            pitchRangeHz: 70, pitchRangeSemitones: 8, pitchVariation: 2.4, voicedPercentage: 76,
            speakingRateWordsPerMinute: 132, averagePauseDuration: 0.42, vocalStabilityScore: 78,
            estimatedResonanceScore: 70, confidenceScore: 0.9
        )
        let result = VoiceCoachingEngine.makeCoaching(for: metrics)
        let categories = Set((result.strengths + result.priorities).map(\.category))
        #expect(categories == Set(VoiceCoachingCategory.allCases))
        #expect(!result.summary.lowercased().contains("masculine"))
        #expect(!result.summary.contains("85 Hz"))
    }

    @Test func coachingUsesPersonalHistoryWithoutMakingItATarget() {
        let priorMetrics = VoiceMetrics(
            averagePitchHz: 155, medianPitchHz: 154, minimumPitchHz: 125, maximumPitchHz: 190,
            pitchRangeHz: 65, pitchRangeSemitones: 7, pitchVariation: 2.1, voicedPercentage: 72,
            speakingRateWordsPerMinute: 120, averagePauseDuration: 0.5, vocalStabilityScore: 62,
            estimatedResonanceScore: 65, confidenceScore: 0.9
        )
        let current = VoiceMetrics(
            averagePitchHz: 150, medianPitchHz: 150, minimumPitchHz: 123, maximumPitchHz: 188,
            pitchRangeHz: 65, pitchRangeSemitones: 7, pitchVariation: 2.3, voicedPercentage: 76,
            speakingRateWordsPerMinute: 132, averagePauseDuration: 0.42, vocalStabilityScore: 70,
            estimatedResonanceScore: 68, confidenceScore: 0.9
        )
        let history = [VoiceSession(id: "prior", userId: "user", createdAt: .now.addingTimeInterval(-86_400),
            durationSeconds: 12, recordingType: .standardPhrase, promptId: VoicePrompt.standard.id,
            audioStoragePath: nil, metrics: priorMetrics, coaching: nil)]
        let result = VoiceCoachingEngine.makeCoaching(for: current, history: history)
        let comfort = (result.strengths + result.priorities).first { $0.category == .pitchComfort }
        let stability = (result.strengths + result.priorities).first { $0.category == .pitchStability }
        #expect(comfort?.observation.contains("4 Hz lower") == true)
        #expect(comfort?.observation.contains("not a target") == true)
        #expect(stability?.observation.contains("improved by 8%") == true)
    }

    @Test func coachingEscalatesPainClippingAndExcessiveTraining() {
        let signals = VoiceCoachingSignals(recordingQualityIssues: [.clipped], reportedPain: true,
            reportedHoarseness: true, trainingDurationMinutes: 35, repeatedLowPitchAttempts: true)
        let result = VoiceCoachingEngine.makeCoaching(for: .unavailable, signals: signals)
        #expect(result.safetyWarnings.contains { $0.contains("Stop voice training") })
        #expect(result.safetyWarnings.contains { $0.contains("Clipping") })
        #expect(result.safetyWarnings.contains { $0.contains("30-minute") })
        #expect(result.safetyWarnings.contains { $0.contains("chasing lower") })
    }

    @Test func exerciseLibraryContainsCompleteSafetyMetadata() {
        #expect(VoiceExercise.library.count == 8)
        #expect(Set(VoiceExercise.library.map(\.id)).contains("resonant_humming_01"))
        #expect(Set(VoiceExercise.library.map(\.id)).contains("vocal_warm_up_01"))
        #expect(VoiceExercise.library.allSatisfy { !$0.goal.isEmpty && !$0.audioPromptText.isEmpty && !$0.stopConditions.isEmpty && $0.repetitions > 0 })
        #expect(VoiceExercise.exercise(for: "easy-hum")?.id == "resonant_humming_01")
    }

    @Test func legacyCoachingPayloadStillDecodes() throws {
        let payload = Data(#"{"summary":"Legacy coaching","strengths":["Steady sample"],"focusAreas":["Use easy airflow"],"recommendedExerciseIds":["easy-hum"],"safetyNote":"Approximate only"}"#.utf8)
        let result = try JSONDecoder().decode(VoiceCoachingResult.self, from: payload)
        #expect(result.strengths.first?.observation == "Steady sample")
        #expect(result.priorities.first?.recommendation == "Use easy airflow")
        #expect(result.recommendedExercises == ["easy-hum"])
    }
}

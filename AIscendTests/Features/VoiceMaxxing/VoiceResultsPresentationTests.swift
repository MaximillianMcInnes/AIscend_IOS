import Foundation
import Testing
@testable import AIscend

struct VoiceResultsPresentationTests {
    @Test func contourLeavesGapsForSilenceAndRejectsUnreliableFrames() {
        let frames = [
            PitchFrame(timestampSeconds: 0.0, frequencyHz: 120, confidence: 0.92, isVoiced: true),
            PitchFrame(timestampSeconds: 0.1, frequencyHz: nil, confidence: 0, isVoiced: false),
            PitchFrame(timestampSeconds: 0.2, frequencyHz: 122, confidence: 0.30, isVoiced: true),
            PitchFrame(timestampSeconds: 0.3, frequencyHz: 124, confidence: 0.62, isVoiced: true),
            PitchFrame(timestampSeconds: 0.4, frequencyHz: 125, confidence: 0.88, isVoiced: true)
        ]

        let points = VoiceResultsPresentation.contourPoints(from: frames)
        #expect(points.map(\.frequencyHz) == [120, 124, 125])
        #expect(points.map(\.segment) == [0, 1, 1])
        #expect(points.map(\.isLowConfidence) == [false, true, false])
    }

    @Test func nearestPointSupportsChartScrubbing() {
        let points = VoiceResultsPresentation.contourPoints(from: [
            PitchFrame(timestampSeconds: 0.1, frequencyHz: 100, confidence: 0.9, isVoiced: true),
            PitchFrame(timestampSeconds: 0.3, frequencyHz: 130, confidence: 0.9, isVoiced: true)
        ])
        #expect(VoiceResultsPresentation.nearestPoint(to: 0.26, in: points)?.frequencyHz == 130)
    }

    @Test func comparisonUsesNeutralDirectionLanguage() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let current = session("current", date: now, median: 117, stability: 76, pace: 126)
        let prior = session("prior", date: now.addingTimeInterval(-86_400), median: 120, stability: 70, pace: 130)

        let result = VoiceResultsPresentation.thirtyDayComparison(current: current, history: [current, prior], now: now)
        #expect(result?.pitch == "3.0 Hz lower")
        #expect(result?.stability == "6% more stable")
        #expect(result?.pace == "4 words per minute slower")
        #expect(result?.comparableSessionCount == 1)
    }

    private func session(_ id: String, date: Date, median: Double, stability: Double, pace: Double) -> VoiceSession {
        let metrics = VoiceMetrics(
            averagePitchHz: median, medianPitchHz: median, minimumPitchHz: median - 15,
            maximumPitchHz: median + 15, pitchRangeHz: 30, pitchRangeSemitones: 4,
            pitchVariation: 2, voicedPercentage: 80, speakingRateWordsPerMinute: pace,
            averagePauseDuration: 0.4, vocalStabilityScore: stability,
            estimatedResonanceScore: 70, confidenceScore: 0.9
        )
        return VoiceSession(
            id: id, userId: "user", createdAt: date, durationSeconds: 20,
            recordingType: .standardPhrase, promptId: VoicePrompt.standard.id,
            audioStoragePath: nil, metrics: metrics, coaching: nil
        )
    }
}

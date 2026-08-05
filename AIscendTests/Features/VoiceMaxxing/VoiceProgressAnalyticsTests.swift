import Foundation
import Testing
@testable import AIscend

struct VoiceProgressAnalyticsTests {
    private let calendar = Calendar(identifier: .gregorian)

    @Test func summaryTracksChangesMinutesReportsAndStreaks() {
        let now = date(2026, 7, 16)
        let sessions = [
            session("first", date: date(2026, 7, 14), median: 154, stability: 60, confidence: 0.9, training: 2, comfort: 3),
            session("middle", date: date(2026, 7, 15), median: 152, stability: 64, confidence: 0.9, training: 3, comfort: 4),
            session("latest", date: now, median: 150, stability: 68, confidence: 0.9, training: 4, comfort: 5)
        ]
        let summary = VoiceProgressAnalytics.summary(sessions, now: now)
        #expect(summary.sessionCount == 3)
        #expect(summary.totalTrainingMinutes == 9)
        #expect(summary.currentStreakDays == 3)
        #expect(summary.longestStreakDays == 3)
        #expect(summary.medianPitchChangeHz == -4)
        #expect(abs((summary.medianPitchChangeSemitones ?? 0) - 12 * log2(150.0 / 154.0)) < 0.001)
        #expect(summary.stabilityChangePercent == 8)
        #expect(summary.averageComfortScore == 4)
    }

    @Test func rollingAverageExcludesLowConfidenceSessions() {
        let sessions = [
            session("one", date: date(2026, 7, 13), median: 150, confidence: 0.9),
            session("noise", date: date(2026, 7, 14), median: 90, confidence: 0.2),
            session("three", date: date(2026, 7, 15), median: 156, confidence: 0.9)
        ]
        let points = VoiceProgressAnalytics.points(sessions, metric: .medianPitch, rollingWindow: .threeSessions)
        #expect(points.count == 3)
        #expect(points[1].isLowConfidence)
        #expect(points.last?.rollingAverage == 153)
    }

    @Test func thirtyDayFilterUsesThirtyCalendarDatesAndExcludesFutureSessions() throws {
        let now = date(2026, 7, 26)
        let sessions = [
            session("too-old", date: date(2026, 6, 26), median: 151, confidence: 0.9),
            session("first-day", date: date(2026, 6, 27), median: 152, confidence: 0.9),
            session("today", date: now, median: 153, confidence: 0.9),
            session("future", date: date(2026, 7, 27), median: 154, confidence: 0.9)
        ]

        let filtered = VoiceProgressAnalytics.filtered(sessions, by: .thirtyDays, now: now)
        let range = try #require(
            VoiceProgressAnalytics.dateRange(
                for: .thirtyDays,
                now: now,
                calendar: calendar
            )
        )

        #expect(filtered.map(\.id) == ["first-day", "today"])
        #expect(range.lowerBound == calendar.startOfDay(for: date(2026, 6, 27)))
        #expect(range.upperBound == now)
    }

    @Test func consistencyRequiresComparableRecordingConditions() {
        let context = VoiceSessionContext(trainingMinutes: 0, completedExerciseId: nil, comfortScore: 4,
            reportedStrain: false, reportedHoarseness: false, microphoneRoute: "Built-in Microphone",
            recordingEnvironment: .quiet, signalQualityScore: 0.9)
        let first = session("first", date: date(2026, 7, 14), median: 150, confidence: 0.9, context: context)
        let matching = session("matching", date: date(2026, 7, 15), median: 151, confidence: 0.88, context: context)
        let high = VoiceProgressAnalytics.consistency(current: matching, reference: first)
        #expect(high.level == .high)
        #expect(high.supportsStrongComparison)

        let changed = VoiceSessionContext(trainingMinutes: 0, completedExerciseId: nil, comfortScore: 4,
            reportedStrain: false, reportedHoarseness: false, microphoneRoute: "Bluetooth",
            recordingEnvironment: .noisy, signalQualityScore: 0.4)
        let different = session("different", date: date(2026, 7, 15), median: 151, confidence: 0.4, duration: 30, prompt: "other", context: changed)
        let low = VoiceProgressAnalytics.consistency(current: different, reference: first)
        #expect(low.level == .low)
        #expect(!low.supportsStrongComparison)
    }

    @Test func calendarDistinguishesExerciseDiscomfortConfidenceAndRest() {
        let exerciseContext = VoiceSessionContext(trainingMinutes: 2, completedExerciseId: "steady_reading_01", comfortScore: 2,
            reportedStrain: true, reportedHoarseness: false, microphoneRoute: nil, recordingEnvironment: .quiet, signalQualityScore: 0.3)
        let sessions = [
            session("one", date: date(2026, 7, 10), median: 150, confidence: 0.9),
            session("two", date: date(2026, 7, 12), median: 150, confidence: 0.3, context: exerciseContext)
        ]
        let days = VoiceProgressAnalytics.calendarDays(sessions, month: date(2026, 7, 1))
        let tenth = days.first { calendar.component(.day, from: $0.date) == 10 }
        let eleventh = days.first { calendar.component(.day, from: $0.date) == 11 }
        let twelfth = days.first { calendar.component(.day, from: $0.date) == 12 }
        #expect(tenth?.events.contains(.recording) == true)
        #expect(eleventh?.events == [.rest])
        #expect(twelfth?.events.isSuperset(of: [.recording, .exercise, .discomfort, .lowConfidence]) == true)
    }

    @Test func achievementsRewardConsistencyWithoutPitchLowering() {
        let sessions = (0..<10).map { index in session("\(index)", date: date(2026, 7, 1 + index), median: 150, stability: Double(60 + index), confidence: 0.9) }
        let earned = VoiceProgressAnalytics.achievements(sessions, now: date(2026, 7, 16)).filter(\.earned)
        #expect(earned.contains { $0.id == "seven-day" })
        #expect(earned.contains { $0.id == "ten-recordings" })
        #expect(earned.contains { $0.id == "stability" })
        #expect(earned.allSatisfy { !$0.detail.lowercased().contains("lower pitch") })
    }

    private func session(_ id: String, date: Date, median: Double, stability: Double = 70, confidence: Double, training: Double = 0, comfort: Double? = nil, duration: Double = 12, prompt: String = VoicePrompt.standard.id, context: VoiceSessionContext? = nil) -> VoiceSession {
        let metrics = VoiceMetrics(averagePitchHz: median, medianPitchHz: median, minimumPitchHz: median - 20,
            maximumPitchHz: median + 20, pitchRangeHz: 40, pitchRangeSemitones: 4,
            pitchVariation: 2, voicedPercentage: 75, speakingRateWordsPerMinute: 130,
            averagePauseDuration: 0.4, vocalStabilityScore: stability, estimatedResonanceScore: 70,
            confidenceScore: confidence)
        let storedContext = context ?? VoiceSessionContext(trainingMinutes: training, completedExerciseId: training > 0 ? "steady_reading_01" : nil,
            comfortScore: comfort, reportedStrain: false, reportedHoarseness: false,
            microphoneRoute: "Built-in Microphone", recordingEnvironment: .quiet, signalQualityScore: confidence)
        return VoiceSession(id: id, userId: "user", createdAt: date, durationSeconds: duration,
            recordingType: storedContext.completedExerciseId == nil ? .standardPhrase : .exercise,
            promptId: prompt, audioStoragePath: nil, metrics: metrics, coaching: nil, context: storedContext)
    }

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }
}

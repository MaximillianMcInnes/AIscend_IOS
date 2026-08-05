import Foundation

enum VoiceProgressAnalytics {
    static func filtered(_ sessions: [VoiceSession], by filter: VoiceProgressTimeFilter, now: Date = .now) -> [VoiceSession] {
        let ordered = sessions.sorted { $0.createdAt < $1.createdAt }
        guard let dateRange = dateRange(for: filter, now: now) else {
            return ordered
        }
        return ordered.filter { dateRange.contains($0.createdAt) }
    }

    static func dateRange(
        for filter: VoiceProgressTimeFilter,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> ClosedRange<Date>? {
        guard let days = filter.days,
              days > 0,
              let firstDate = calendar.date(byAdding: .day, value: -(days - 1), to: now)
        else {
            return nil
        }

        return calendar.startOfDay(for: firstDate)...now
    }

    static func points(_ sessions: [VoiceSession], metric: VoiceProgressMetric, rollingWindow: VoiceRollingWindow) -> [VoiceProgressPoint] {
        let valued = sessions.sorted { $0.createdAt < $1.createdAt }.compactMap { session -> (VoiceSession, Double)? in metric.value(session).map { (session, $0) } }
        return valued.enumerated().map { index, item in
            let candidates: [(VoiceSession, Double)]
            switch rollingWindow {
            case .threeSessions: candidates = Array(valued[max(0, index - 2)...index])
            case .sevenSessions: candidates = Array(valued[max(0, index - 6)...index])
            case .fourteenSessions: candidates = Array(valued[max(0, index - 13)...index])
            case .thirtyDays:
                let cutoff = Calendar.current.date(byAdding: .day, value: -30, to: item.0.createdAt) ?? .distantPast
                candidates = valued[...index].filter { $0.0.createdAt >= cutoff }
            }
            let reliable = candidates.filter { $0.0.metrics.confidenceScore >= PitchAnalysisResult.authoritativeConfidenceThreshold }.map(\.1)
            let rolling = reliable.isEmpty ? nil : reliable.reduce(0, +) / Double(reliable.count)
            return VoiceProgressPoint(session: item.0, value: item.1, rollingAverage: rolling)
        }
    }

    static func summary(_ sessions: [VoiceSession], now: Date = .now) -> VoiceProgressSummary {
        let ordered = sessions.sorted { $0.createdAt < $1.createdAt }
        let firstMedian = ordered.compactMap(\.metrics.medianPitchHz).first
        let latestMedian = ordered.compactMap(\.metrics.medianPitchHz).last
        let medianChange = firstMedian.flatMap { first in latestMedian.map { $0 - first } }
        let semitoneChange = firstMedian.flatMap { first in latestMedian.map { 12 * log2($0 / first) } }
        let firstStability = ordered.compactMap(\.metrics.vocalStabilityScore).first
        let latestStability = ordered.compactMap(\.metrics.vocalStabilityScore).last
        return VoiceProgressSummary(
            sessionCount: sessions.count,
            totalTrainingMinutes: sessions.reduce(0) { $0 + ($1.context?.trainingMinutes ?? ($1.recordingType == .exercise ? $1.durationSeconds / 60 : 0)) },
            currentStreakDays: currentStreak(sessions, now: now), longestStreakDays: longestStreak(sessions),
            firstMedianPitchHz: firstMedian, latestMedianPitchHz: latestMedian,
            medianPitchChangeHz: medianChange, medianPitchChangeSemitones: semitoneChange,
            stabilityChangePercent: firstStability.flatMap { first in latestStability.map { $0 - first } },
            averageComfortScore: average(sessions.compactMap(\.context?.comfortScore))
        )
    }

    static func currentStreak(_ sessions: [VoiceSession], now: Date = .now) -> Int {
        let days = activityDays(sessions).sorted(by: >)
        guard let first = days.first else { return 0 }
        let today = Calendar.current.startOfDay(for: now)
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: today)
        guard first == today || first == yesterday else { return 0 }
        var count = 1
        for pair in zip(days, days.dropFirst()) {
            guard Calendar.current.dateComponents([.day], from: pair.1, to: pair.0).day == 1 else { break }
            count += 1
        }
        return count
    }

    static func longestStreak(_ sessions: [VoiceSession]) -> Int {
        let days = activityDays(sessions).sorted()
        guard !days.isEmpty else { return 0 }
        var longest = 1, current = 1
        for pair in zip(days, days.dropFirst()) {
            if Calendar.current.dateComponents([.day], from: pair.0, to: pair.1).day == 1 { current += 1; longest = max(longest, current) }
            else { current = 1 }
        }
        return longest
    }

    static func consistency(current: VoiceSession, reference: VoiceSession?) -> VoiceRecordingConsistency {
        guard let reference else { return VoiceRecordingConsistency(score: nil, level: .unavailable, matchingFactors: [], differingFactors: ["No earlier session is available."]) }
        var earned = 0.0, available = 0.0, matches: [String] = [], differences: [String] = []
        func assess(_ label: String, weight: Double, available condition: Bool, matches match: Bool) {
            guard condition else { return }
            available += weight
            if match { earned += weight; matches.append(label) } else { differences.append(label) }
        }
        assess("Same prompt", weight: 30, available: current.promptId != nil && reference.promptId != nil, matches: current.promptId == reference.promptId)
        let durationRatio = min(current.durationSeconds, reference.durationSeconds) / max(current.durationSeconds, reference.durationSeconds)
        assess("Similar duration", weight: 20, available: true, matches: durationRatio >= 0.8)
        assess("Same microphone route", weight: 15, available: current.context?.microphoneRoute != nil && reference.context?.microphoneRoute != nil, matches: current.context?.microphoneRoute == reference.context?.microphoneRoute)
        assess("Similar signal quality", weight: 20, available: true, matches: abs(current.metrics.confidenceScore - reference.metrics.confidenceScore) <= 0.15)
        assess("Similar environment", weight: 15, available: current.context?.recordingEnvironment != nil && reference.context?.recordingEnvironment != nil, matches: current.context?.recordingEnvironment == reference.context?.recordingEnvironment)
        guard available >= 40 else { return VoiceRecordingConsistency(score: nil, level: .unavailable, matchingFactors: matches, differingFactors: differences + ["Not enough recording metadata."]) }
        let score = Int((earned / available * 100).rounded())
        return VoiceRecordingConsistency(score: score, level: score >= 80 ? .high : score >= 60 ? .moderate : .low, matchingFactors: matches, differingFactors: differences)
    }

    static func calendarDays(_ sessions: [VoiceSession], month: Date) -> [VoiceCalendarDay] {
        let calendar = Calendar.current
        guard let interval = calendar.dateInterval(of: .month, for: month), let range = calendar.range(of: .day, in: .month, for: month) else { return [] }
        let firstActivity = activityDays(sessions).min()
        let lastActivity = activityDays(sessions).max()
        return range.compactMap { day -> VoiceCalendarDay? in
            guard let date = calendar.date(byAdding: .day, value: day - 1, to: interval.start) else { return nil }
            let sameDay = sessions.filter { calendar.isDate($0.createdAt, inSameDayAs: date) }
            var events: Set<VoiceCalendarEventKind> = []
            if !sameDay.isEmpty { events.insert(.recording) }
            if sameDay.contains(where: { $0.context?.completedExerciseId != nil || $0.recordingType == .exercise }) { events.insert(.exercise) }
            if sameDay.contains(where: { $0.context?.reportedStrain == true || $0.context?.reportedHoarseness == true }) { events.insert(.discomfort) }
            if sameDay.contains(where: { $0.metrics.confidenceScore < PitchAnalysisResult.authoritativeConfidenceThreshold }) { events.insert(.lowConfidence) }
            if events.isEmpty, let firstActivity, let lastActivity, date >= firstActivity, date <= lastActivity { events.insert(.rest) }
            return VoiceCalendarDay(date: date, events: events)
        }
    }

    static func achievements(_ sessions: [VoiceSession], now: Date = .now) -> [VoiceAchievement] {
        let highConfidence = sessions.contains { $0.metrics.confidenceScore >= 0.75 }
        let firstStability = sessions.sorted { $0.createdAt < $1.createdAt }.compactMap(\.metrics.vocalStabilityScore).first
        let latestStability = sessions.sorted { $0.createdAt < $1.createdAt }.compactMap(\.metrics.vocalStabilityScore).last
        let monthCutoff = Calendar.current.date(byAdding: .day, value: -30, to: now) ?? .distantPast
        let recentDays = Set(sessions.filter { $0.createdAt >= monthCutoff }.map { Calendar.current.startOfDay(for: $0.createdAt) }).count
        return [
            VoiceAchievement(id: "first-baseline", title: "First baseline", detail: "Completed a personal starting point.", symbol: "flag.checkered", earned: sessions.contains { $0.recordingType == .baseline || $0.recordingType == .standardPhrase }),
            VoiceAchievement(id: "three-day", title: "Three-day streak", detail: "Practised on three consecutive days.", symbol: "flame", earned: longestStreak(sessions) >= 3),
            VoiceAchievement(id: "seven-day", title: "Seven-day streak", detail: "Built a seven-day consistency streak.", symbol: "flame.fill", earned: longestStreak(sessions) >= 7),
            VoiceAchievement(id: "ten-recordings", title: "Ten recordings", detail: "Created ten comparison points.", symbol: "10.circle", earned: sessions.count >= 10),
            VoiceAchievement(id: "thirty-recordings", title: "Thirty recordings", detail: "Created thirty comparison points.", symbol: "30.circle", earned: sessions.count >= 30),
            VoiceAchievement(id: "high-confidence", title: "Clear recording", detail: "Captured a high-confidence sample.", symbol: "waveform.badge.checkmark", earned: highConfidence),
            VoiceAchievement(id: "stability", title: "Improved stability", detail: "Improved stability relative to the first sample.", symbol: "metronome", earned: firstStability.flatMap { first in latestStability.map { $0 >= first + 5 } } ?? false),
            VoiceAchievement(id: "consistent-month", title: "Consistent training month", detail: "Practised on at least twelve days in 30 days.", symbol: "calendar.badge.checkmark", earned: recentDays >= 12)
        ]
    }

    static func mostConsistentComfortableRange(_ sessions: [VoiceSession]) -> Double? {
        let widths = sessions.sorted { $0.createdAt < $1.createdAt }.filter {
            $0.metrics.confidenceScore >= PitchAnalysisResult.authoritativeConfidenceThreshold
                && ($0.promptId == VoicePrompt.standard.id || $0.promptId == VoicePrompt.baseline.id)
        }.compactMap { $0.pitchAnalysis?.rangeSemitones ?? $0.metrics.pitchRangeSemitones }
        guard widths.count >= 3 else { return nil }
        return (3...widths.count).compactMap { end -> Double? in
            let sample = Array(widths[(end - 3)..<end])
            guard let mean = average(sample) else { return nil }
            return sqrt(sample.reduce(0) { $0 + pow($1 - mean, 2) } / Double(sample.count))
        }.min()
    }

    private static func activityDays(_ sessions: [VoiceSession]) -> Set<Date> { Set(sessions.map { Calendar.current.startOfDay(for: $0.createdAt) }) }
    private static func average(_ values: [Double]) -> Double? { values.isEmpty ? nil : values.reduce(0, +) / Double(values.count) }
}

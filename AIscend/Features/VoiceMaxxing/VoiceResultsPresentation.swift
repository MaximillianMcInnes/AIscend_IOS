import Foundation

struct VoiceContourPoint: Identifiable, Equatable, Sendable {
    let index: Int
    let timestampSeconds: Double
    let frequencyHz: Double
    let confidence: Double
    let segment: Int
    let isLowConfidence: Bool

    var id: Int { index }
}

struct VoiceResultsComparison: Equatable, Sendable {
    let pitch: String
    let stability: String
    let pace: String
    let comparableSessionCount: Int
}

enum VoiceResultsPresentation {
    static let minimumPlottedConfidence = 0.45
    static let lowConfidenceThreshold = 0.70

    static func contourPoints(
        from frames: [PitchFrame],
        minimumConfidence: Double = minimumPlottedConfidence,
        lowConfidenceThreshold: Double = lowConfidenceThreshold
    ) -> [VoiceContourPoint] {
        var segment = 0
        var previousWasPlotted = false

        return frames.enumerated().compactMap { index, frame in
            guard frame.isVoiced,
                  let frequency = frame.frequencyHz,
                  frequency.isFinite,
                  frequency > 0,
                  frame.confidence >= minimumConfidence else {
                if previousWasPlotted { segment += 1 }
                previousWasPlotted = false
                return nil
            }

            previousWasPlotted = true
            return VoiceContourPoint(
                index: index,
                timestampSeconds: frame.timestampSeconds,
                frequencyHz: frequency,
                confidence: frame.confidence,
                segment: segment,
                isLowConfidence: frame.confidence < lowConfidenceThreshold
            )
        }
    }

    static func thirtyDayComparison(current: VoiceSession, history: [VoiceSession], now: Date = .now) -> VoiceResultsComparison? {
        let cutoff = Calendar.current.date(byAdding: .day, value: -30, to: now) ?? .distantPast
        let comparable = history.filter {
            $0.id != current.id &&
            $0.createdAt >= cutoff &&
            $0.metrics.confidenceScore >= PitchAnalysisResult.authoritativeConfidenceThreshold
        }
        guard !comparable.isEmpty else { return nil }

        return VoiceResultsComparison(
            pitch: neutralDelta(
                current.metrics.medianPitchHz,
                baseline: mean(comparable.compactMap(\.metrics.medianPitchHz)),
                unit: "Hz",
                lowerWord: "lower",
                higherWord: "higher",
                decimals: 1
            ),
            stability: neutralDelta(
                current.metrics.vocalStabilityScore,
                baseline: mean(comparable.compactMap(\.metrics.vocalStabilityScore)),
                unit: "%",
                lowerWord: "less stable",
                higherWord: "more stable",
                decimals: 0
            ),
            pace: neutralDelta(
                current.metrics.speakingRateWordsPerMinute,
                baseline: mean(comparable.compactMap(\.metrics.speakingRateWordsPerMinute)),
                unit: "words per minute",
                lowerWord: "slower",
                higherWord: "faster",
                decimals: 0
            ),
            comparableSessionCount: comparable.count
        )
    }

    static func nearestPoint(to timestamp: Double, in points: [VoiceContourPoint]) -> VoiceContourPoint? {
        points.min { abs($0.timestampSeconds - timestamp) < abs($1.timestampSeconds - timestamp) }
    }

    static func chartDomain(points: [VoiceContourPoint], comfortableLow: Double?, comfortableHigh: Double?, median: Double?) -> ClosedRange<Double> {
        let values = points.map(\.frequencyHz) + [comfortableLow, comfortableHigh, median].compactMap { $0 }
        guard let low = values.min(), let high = values.max() else { return 60...300 }
        let padding = max(8, (high - low) * 0.12)
        return max(0, low - padding)...(high + padding)
    }

    private static func neutralDelta(
        _ current: Double?, baseline: Double?, unit: String,
        lowerWord: String, higherWord: String, decimals: Int
    ) -> String {
        guard let current, let baseline else { return "Not enough comparable data" }
        let delta = current - baseline
        let threshold = decimals == 0 ? 0.5 : 0.05
        guard abs(delta) >= threshold else { return "About the same" }
        let value = formatted(abs(delta), decimals: decimals) + (unit == "%" ? unit : " \(unit)")
        return "\(value) \(delta < 0 ? lowerWord : higherWord)"
    }

    private static func mean(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        return values.reduce(0, +) / Double(values.count)
    }

    private static func formatted(_ value: Double, decimals: Int) -> String {
        String(format: "%.*f", decimals, value)
    }
}

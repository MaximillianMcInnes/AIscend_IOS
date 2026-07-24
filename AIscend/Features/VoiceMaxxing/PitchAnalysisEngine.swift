import Accelerate
import Foundation

struct PitchFrame: Codable, Equatable, Sendable {
    let timestampSeconds: Double
    let frequencyHz: Double?
    let confidence: Double
    let isVoiced: Bool
}

struct PitchAnalysisResult: Codable, Equatable, Sendable {
    static let semitoneReferenceHz = 440.0
    static let authoritativeConfidenceThreshold = 0.42

    let averageHz: Double?
    let medianHz: Double?
    let minimumReliableHz: Double?
    let maximumReliableHz: Double?
    let percentile10Hz: Double?
    let percentile90Hz: Double?
    let rangeHz: Double?
    let rangeSemitones: Double?
    let standardDeviationHz: Double?
    let coefficientOfVariation: Double?
    let standardDeviationSemitones: Double?
    let voicedFramePercentage: Double
    let confidenceScore: Double
    let signalToNoiseDB: Double
    let silencePercentage: Double
    let contour: [PitchFrame]

    var hasAuthoritativeSummary: Bool {
        confidenceScore >= Self.authoritativeConfidenceThreshold && medianHz != nil
    }

    static func semitones(for frequency: Double, referenceHz: Double = semitoneReferenceHz) -> Double {
        12 * log2(frequency / referenceHz)
    }
}

struct PitchAnalysisConfiguration: Sendable {
    var analysisSampleRate: Double = 8_000
    var frameDurationSeconds: Double = 0.050
    var hopDurationSeconds: Double = 0.010
    var minimumFrequencyHz: Double = 65
    var maximumFrequencyHz: Double = 400
    var yinThreshold: Double = 0.18
    var minimumYINConfidence: Double = 0.72
    var minimumFrameRMS: Double = 0.0035
    var octaveCorrectionThresholdSemitones: Double = 8
    var outlierThresholdSemitones: Double = 7.5
    var smoothingAlpha: Double = 0.45
}

enum PitchAnalysisEngine {
    static func analyze(
        samples sourceSamples: [Float],
        sampleRate: Double,
        configuration: PitchAnalysisConfiguration = PitchAnalysisConfiguration()
    ) -> PitchAnalysisResult {
        guard sampleRate > 0 else { return emptyResult() }
        let prepared = preprocess(sourceSamples)
        let samples = prepared.samples
        let frameSize = max(64, Int(sampleRate * configuration.frameDurationSeconds))
        let hopSize = max(1, Int(sampleRate * configuration.hopDurationSeconds))
        guard samples.count >= frameSize else { return emptyResult() }

        var frameStarts: [Int] = []
        var frameRMS: [Double] = []
        var start = 0
        while start + frameSize <= samples.count {
            frameStarts.append(start)
            frameRMS.append(rms(samples[start..<(start + frameSize)]))
            start += hopSize
        }

        let sortedRMS = frameRMS.sorted()
        let noiseFloor = percentile(sortedRMS, 0.20) ?? 0
        let peakRMS = sortedRMS.last ?? 0
        let energyThreshold = max(
            configuration.minimumFrameRMS,
            min(noiseFloor * 2.4, peakRMS * 0.20)
        )

        var rawFrames: [PitchFrame] = []
        rawFrames.reserveCapacity(frameStarts.count)
        for (index, frameStart) in frameStarts.enumerated() {
            let timestamp = (Double(frameStart) + Double(frameSize) / 2) / sampleRate
            guard frameRMS[index] >= energyThreshold else {
                rawFrames.append(PitchFrame(timestampSeconds: timestamp, frequencyHz: nil, confidence: 0, isVoiced: false))
                continue
            }
            let frame = Array(samples[frameStart..<(frameStart + frameSize)])
            let estimate = yinEstimate(frame: frame, sampleRate: sampleRate, configuration: configuration)
            let voiced = estimate.frequency != nil && estimate.confidence >= configuration.minimumYINConfidence
            rawFrames.append(PitchFrame(
                timestampSeconds: timestamp,
                frequencyHz: voiced ? estimate.frequency : nil,
                confidence: estimate.confidence,
                isVoiced: voiced
            ))
        }

        let contour = cleanAndSmooth(rawFrames, configuration: configuration)
        let reliable = contour.compactMap { $0.isVoiced ? $0.frequencyHz : nil }
        let voicedPercentage = Double(reliable.count) / Double(max(1, contour.count)) * 100
        let silencePercentage = Double(frameRMS.filter { $0 < energyThreshold }.count) / Double(max(1, frameRMS.count)) * 100
        let voicedRMS = zip(frameRMS, contour).compactMap { $1.isVoiced ? $0 : nil }
        let signalRMS = percentile(voicedRMS.sorted(), 0.50) ?? peakRMS
        let effectiveNoise = max(0.000_001, min(noiseFloor, signalRMS * 0.95))
        let snrDB = max(0, 20 * log10(max(0.000_001, signalRMS) / effectiveNoise))
        let trackingConfidence = mean(contour.filter(\.isVoiced).map(\.confidence)) ?? 0
        let consistency = trackingConsistency(reliable)
        let duration = Double(samples.count) / sampleRate
        let confidence = overallConfidence(
            voicedPercentage: voicedPercentage,
            snrDB: snrDB,
            trackingConfidence: trackingConfidence,
            consistency: consistency,
            duration: duration,
            clippingPercentage: prepared.clippingPercentage,
            silencePercentage: silencePercentage,
            reliableFrameCount: reliable.count
        )

        guard reliable.count >= 5 else {
            return PitchAnalysisResult(
                averageHz: nil, medianHz: nil, minimumReliableHz: nil, maximumReliableHz: nil,
                percentile10Hz: nil, percentile90Hz: nil, rangeHz: nil, rangeSemitones: nil,
                standardDeviationHz: nil, coefficientOfVariation: nil, standardDeviationSemitones: nil,
                voicedFramePercentage: voicedPercentage, confidenceScore: min(0.25, confidence),
                signalToNoiseDB: snrDB, silencePercentage: silencePercentage, contour: contour
            )
        }

        let sorted = reliable.sorted()
        let median = percentile(sorted, 0.50)!
        let p10 = percentile(sorted, 0.10)!
        let p90 = percentile(sorted, 0.90)!
        let minimum = sorted.first!
        let maximum = sorted.last!
        let trimmed = trimmedValues(sorted, fractionEachSide: 0.10)
        let average = mean(trimmed)!
        let deviationHz = standardDeviation(reliable)
        let semitones = reliable.map { PitchAnalysisResult.semitones(for: $0) }
        let authoritative = confidence >= PitchAnalysisResult.authoritativeConfidenceThreshold

        return PitchAnalysisResult(
            averageHz: authoritative ? average : nil,
            medianHz: authoritative ? median : nil,
            minimumReliableHz: authoritative ? minimum : nil,
            maximumReliableHz: authoritative ? maximum : nil,
            percentile10Hz: authoritative ? p10 : nil,
            percentile90Hz: authoritative ? p90 : nil,
            rangeHz: authoritative ? p90 - p10 : nil,
            rangeSemitones: authoritative ? 12 * log2(p90 / p10) : nil,
            standardDeviationHz: authoritative ? deviationHz : nil,
            coefficientOfVariation: authoritative ? deviationHz / max(0.000_001, average) : nil,
            standardDeviationSemitones: authoritative ? standardDeviation(semitones) : nil,
            voicedFramePercentage: voicedPercentage,
            confidenceScore: confidence,
            signalToNoiseDB: snrDB,
            silencePercentage: silencePercentage,
            contour: contour
        )
    }

    private static func preprocess(_ samples: [Float]) -> (samples: [Float], clippingPercentage: Double) {
        guard !samples.isEmpty else { return ([], 0) }
        let meanValue = Double(samples.reduce(0, +)) / Double(samples.count)
        var centered = samples.map { Float(Double($0) - meanValue) }
        let originalPeak = centered.map { abs($0) }.max() ?? 0
        let clipping = Double(centered.filter { abs($0) >= 0.985 }.count) / Double(centered.count) * 100
        let sourceRMS = rms(centered[...])
        guard originalPeak > 0, sourceRMS > 0 else { return (centered, clipping) }
        let gain = min(4.0, min(0.95 / Double(originalPeak), 0.12 / sourceRMS))
        if gain.isFinite { centered = centered.map { Float(Double($0) * gain) } }
        return (centered, clipping)
    }

    private static func yinEstimate(
        frame: [Float],
        sampleRate: Double,
        configuration: PitchAnalysisConfiguration
    ) -> (frequency: Double?, confidence: Double) {
        let minimumLag = max(2, Int(sampleRate / configuration.maximumFrequencyHz))
        let maximumLag = min(frame.count / 2, Int(sampleRate / configuration.minimumFrequencyHz))
        guard minimumLag + 2 < maximumLag else { return (nil, 0) }

        let frameMean = frame.reduce(0, +) / Float(frame.count)
        let centered = frame.map { $0 - frameMean }
        var difference = [Double](repeating: 0, count: maximumLag + 1)
        var deltas = [Float](repeating: 0, count: frame.count)
        for lag in 1...maximumLag {
            let count = centered.count - lag
            centered.withUnsafeBufferPointer { source in
                deltas.withUnsafeMutableBufferPointer { output in
                    vDSP_vsub(
                        source.baseAddress!.advanced(by: lag), 1,
                        source.baseAddress!, 1,
                        output.baseAddress!, 1,
                        vDSP_Length(count)
                    )
                }
            }
            var sum: Float = 0
            vDSP_svesq(deltas, 1, &sum, vDSP_Length(count))
            difference[lag] = Double(sum)
        }

        var cumulative = [Double](repeating: 1, count: maximumLag + 1)
        var running = 0.0
        if maximumLag >= 1 {
            for lag in 1...maximumLag {
                running += difference[lag]
                cumulative[lag] = running > 0 ? difference[lag] * Double(lag) / running : 1
            }
        }

        var selectedLag: Int?
        var lag = minimumLag
        while lag <= maximumLag {
            if cumulative[lag] < configuration.yinThreshold {
                while lag + 1 <= maximumLag, cumulative[lag + 1] < cumulative[lag] { lag += 1 }
                selectedLag = lag
                break
            }
            lag += 1
        }
        if selectedLag == nil {
            let best = (minimumLag...maximumLag).min { cumulative[$0] < cumulative[$1] }!
            if cumulative[best] < 0.30 { selectedLag = best }
        }
        guard var candidate = selectedLag else { return (nil, 0) }

        // A dominant second harmonic can create a plausible half-period. Only
        // move to the longer fundamental period when normalized correlation is
        // materially stronger; equal harmonic periods retain the first period.
        if candidate * 2 <= maximumLag {
            let firstCorrelation = normalizedCorrelation(centered, lag: candidate)
            let doubleCorrelation = normalizedCorrelation(centered, lag: candidate * 2)
            if doubleCorrelation > firstCorrelation + 0.07 { candidate *= 2 }
        }

        let refinedLag: Double
        if candidate > 1, candidate < maximumLag {
            let left = cumulative[candidate - 1]
            let center = cumulative[candidate]
            let right = cumulative[candidate + 1]
            let denominator = left - 2 * center + right
            let offset = abs(denominator) > 0.000_001 ? 0.5 * (left - right) / denominator : 0
            refinedLag = Double(candidate) + max(-0.5, min(0.5, offset))
        } else {
            refinedLag = Double(candidate)
        }
        let frequency = sampleRate / refinedLag
        guard frequency >= configuration.minimumFrequencyHz, frequency <= configuration.maximumFrequencyHz else {
            return (nil, 0)
        }
        return (frequency, max(0, min(1, 1 - cumulative[candidate])))
    }

    private static func cleanAndSmooth(
        _ frames: [PitchFrame],
        configuration: PitchAnalysisConfiguration
    ) -> [PitchFrame] {
        var corrected = frames
        var recent: [Double] = []
        for index in corrected.indices {
            guard var frequency = corrected[index].frequencyHz else { continue }
            if let reference = percentile(recent.sorted(), 0.50) {
                let delta = abs(12 * log2(frequency / reference))
                if delta > configuration.octaveCorrectionThresholdSemitones {
                    let candidates = [frequency / 2, frequency * 2].filter {
                        $0 >= configuration.minimumFrequencyHz && $0 <= configuration.maximumFrequencyHz
                    }
                    if let replacement = candidates.min(by: { abs(log2($0 / reference)) < abs(log2($1 / reference)) }),
                       abs(12 * log2(replacement / reference)) < min(6, delta) {
                        frequency = replacement
                    }
                }
            }
            corrected[index] = PitchFrame(
                timestampSeconds: corrected[index].timestampSeconds, frequencyHz: frequency,
                confidence: corrected[index].confidence, isVoiced: true
            )
            recent.append(frequency)
            if recent.count > 5 { recent.removeFirst() }
        }

        var filtered = corrected
        for index in corrected.indices {
            guard let frequency = corrected[index].frequencyHz else { continue }
            let lower = max(0, index - 2)
            let upper = min(corrected.count - 1, index + 2)
            let neighbors = corrected[lower...upper].compactMap(\.frequencyHz).sorted()
            guard neighbors.count >= 3, let localMedian = percentile(neighbors, 0.50) else { continue }
            let distance = abs(12 * log2(frequency / localMedian))
            if distance > configuration.outlierThresholdSemitones {
                filtered[index] = PitchFrame(
                    timestampSeconds: corrected[index].timestampSeconds,
                    frequencyHz: nil, confidence: corrected[index].confidence * 0.4, isVoiced: false
                )
            }
        }

        var smoothed = filtered
        var previous: Double?
        for index in filtered.indices {
            guard let frequency = filtered[index].frequencyHz else { previous = nil; continue }
            let lower = max(0, index - 1)
            let upper = min(filtered.count - 1, index + 1)
            let local = filtered[lower...upper].compactMap(\.frequencyHz).sorted()
            let medianFiltered = percentile(local, 0.50) ?? frequency
            let value = previous.map {
                configuration.smoothingAlpha * medianFiltered + (1 - configuration.smoothingAlpha) * $0
            } ?? medianFiltered
            smoothed[index] = PitchFrame(
                timestampSeconds: filtered[index].timestampSeconds, frequencyHz: value,
                confidence: filtered[index].confidence, isVoiced: true
            )
            previous = value
        }
        return smoothed
    }

    private static func normalizedCorrelation(_ samples: [Float], lag: Int) -> Double {
        guard lag > 0, lag < samples.count else { return 0 }
        var numerator = 0.0
        var firstEnergy = 0.0
        var secondEnergy = 0.0
        for index in 0..<(samples.count - lag) {
            let first = Double(samples[index])
            let second = Double(samples[index + lag])
            numerator += first * second
            firstEnergy += first * first
            secondEnergy += second * second
        }
        return numerator / max(0.000_000_1, sqrt(firstEnergy * secondEnergy))
    }

    private static func overallConfidence(
        voicedPercentage: Double,
        snrDB: Double,
        trackingConfidence: Double,
        consistency: Double,
        duration: Double,
        clippingPercentage: Double,
        silencePercentage: Double,
        reliableFrameCount: Int
    ) -> Double {
        let coverage = clamp(voicedPercentage / 55)
        let snr = clamp((snrDB - 6) / 18)
        let durationScore = clamp(duration / 8)
        let clipping = clamp(1 - clippingPercentage / 1.0)
        let silence = clamp((90 - silencePercentage) / 60)
        let score = coverage * 0.22 + snr * 0.18 + trackingConfidence * 0.20
            + consistency * 0.15 + durationScore * 0.15 + clipping * 0.05 + silence * 0.05
        return reliableFrameCount >= 5 ? clamp(score) : min(0.25, clamp(score))
    }

    private static func trackingConsistency(_ frequencies: [Double]) -> Double {
        guard frequencies.count > 1 else { return 0 }
        let changes = zip(frequencies, frequencies.dropFirst()).map { abs(12 * log2($1 / $0)) }.sorted()
        return clamp(1 - (percentile(changes, 0.50) ?? 6) / 4)
    }

    private static func emptyResult() -> PitchAnalysisResult {
        PitchAnalysisResult(
            averageHz: nil, medianHz: nil, minimumReliableHz: nil, maximumReliableHz: nil,
            percentile10Hz: nil, percentile90Hz: nil, rangeHz: nil, rangeSemitones: nil,
            standardDeviationHz: nil, coefficientOfVariation: nil, standardDeviationSemitones: nil,
            voicedFramePercentage: 0, confidenceScore: 0, signalToNoiseDB: 0,
            silencePercentage: 100, contour: []
        )
    }

    private static func rms(_ samples: ArraySlice<Float>) -> Double {
        guard !samples.isEmpty else { return 0 }
        return sqrt(samples.reduce(0.0) { $0 + Double($1 * $1) } / Double(samples.count))
    }

    private static func percentile(_ sorted: [Double], _ fraction: Double) -> Double? {
        guard !sorted.isEmpty else { return nil }
        let position = clamp(fraction) * Double(sorted.count - 1)
        let lower = Int(floor(position))
        let upper = Int(ceil(position))
        if lower == upper { return sorted[lower] }
        let weight = position - Double(lower)
        return sorted[lower] * (1 - weight) + sorted[upper] * weight
    }

    private static func trimmedValues(_ sorted: [Double], fractionEachSide: Double) -> [Double] {
        let trim = min(sorted.count / 3, Int(Double(sorted.count) * fractionEachSide))
        guard trim > 0, sorted.count > trim * 2 else { return sorted }
        return Array(sorted[trim..<(sorted.count - trim)])
    }

    private static func mean(_ values: [Double]) -> Double? {
        values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
    }

    private static func standardDeviation(_ values: [Double]) -> Double {
        guard values.count > 1, let average = mean(values) else { return 0 }
        return sqrt(values.reduce(0) { $0 + pow($1 - average, 2) } / Double(values.count))
    }

    private static func clamp(_ value: Double) -> Double { max(0, min(1, value)) }
}

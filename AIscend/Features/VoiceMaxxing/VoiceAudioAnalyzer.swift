import AVFoundation
import Foundation

enum VoiceAnalysisError: LocalizedError {
    case unreadableAudio
    case sampleTooShort

    var errorDescription: String? {
        switch self {
        case .unreadableAudio: "AIscend could not read this recording."
        case .sampleTooShort: "Record at least two seconds of comfortable speech for analysis."
        }
    }
}

struct VoiceAudioAnalysis: Sendable {
    let duration: TimeInterval
    let metrics: VoiceMetrics
    let pitchAnalysis: PitchAnalysisResult
}

actor VoiceAudioAnalyzer {
    func analyze(fileURL: URL) throws -> VoiceAudioAnalysis {
        let file = try AVAudioFile(forReading: fileURL)
        let format = file.processingFormat
        let frameCount = AVAudioFrameCount(file.length)
        guard frameCount > 0,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount) else {
            throw VoiceAnalysisError.unreadableAudio
        }
        try file.read(into: buffer)
        let duration = Double(buffer.frameLength) / format.sampleRate
        guard duration >= 2 else { throw VoiceAnalysisError.sampleTooShort }
        guard let channels = buffer.floatChannelData else { throw VoiceAnalysisError.unreadableAudio }

        let channelCount = Int(format.channelCount)
        let sourceCount = Int(buffer.frameLength)
        var mono = [Float](repeating: 0, count: sourceCount)
        for index in 0..<sourceCount {
            var sum: Float = 0
            for channel in 0..<channelCount { sum += channels[channel][index] }
            mono[index] = sum / Float(max(1, channelCount))
        }

        let downsampled = Self.downsampleForPitch(mono, sourceRate: format.sampleRate)
        let pitch = PitchAnalysisEngine.analyze(samples: downsampled.samples, sampleRate: downsampled.sampleRate)
        let metrics = Self.makeMetrics(samples: downsampled.samples, sampleRate: downsampled.sampleRate, pitch: pitch)
        return VoiceAudioAnalysis(duration: duration, metrics: metrics, pitchAnalysis: pitch)
    }

    static func measure(samples: [Float], sampleRate: Double) -> VoiceMetrics {
        let pitch = PitchAnalysisEngine.analyze(samples: samples, sampleRate: sampleRate)
        return makeMetrics(samples: samples, sampleRate: sampleRate, pitch: pitch)
    }

    private static func downsampleForPitch(_ samples: [Float], sourceRate: Double) -> (samples: [Float], sampleRate: Double) {
        let factor = max(1, Int((sourceRate / 8_000).rounded(.down)))
        guard factor > 1 else { return (samples, sourceRate) }
        var output: [Float] = []
        output.reserveCapacity(samples.count / factor)
        var start = 0
        while start + factor <= samples.count {
            let group = samples[start..<(start + factor)]
            output.append(group.reduce(0, +) / Float(group.count))
            start += factor
        }
        return (output, sourceRate / Double(factor))
    }

    private static func makeMetrics(samples: [Float], sampleRate: Double, pitch: PitchAnalysisResult) -> VoiceMetrics {
        let hopSeconds = 0.010
        let flags = pitch.contour.map(\.isVoiced)
        let frameRMS = envelopeRMS(samples: samples, sampleRate: sampleRate, hopSeconds: hopSeconds)
        let threshold = max(0.0035, (frameRMS.max() ?? 0) * 0.08)
        let durationMinutes = Double(samples.count) / sampleRate / 60
        let syllables = envelopePeakCount(values: frameRMS, threshold: threshold)
        let pace = durationMinutes > 0 ? min(260, max(45, (Double(syllables) / 1.45) / durationMinutes)) : nil
        let variation = pitch.standardDeviationSemitones
        let stability = variation.map { max(0, min(100, 100 - $0 * 17)) }

        return VoiceMetrics(
            averagePitchHz: pitch.averageHz,
            medianPitchHz: pitch.medianHz,
            minimumPitchHz: pitch.minimumReliableHz,
            maximumPitchHz: pitch.maximumReliableHz,
            pitchRangeHz: pitch.minimumReliableHz.flatMap { low in pitch.maximumReliableHz.map { $0 - low } },
            pitchRangeSemitones: pitch.minimumReliableHz.flatMap { low in pitch.maximumReliableHz.map { 12 * log2($0 / low) } },
            pitchVariation: variation,
            voicedPercentage: pitch.voicedFramePercentage,
            speakingRateWordsPerMinute: pace,
            averagePauseDuration: pauseAverage(flags: flags, hopSeconds: hopSeconds),
            vocalStabilityScore: stability,
            estimatedResonanceScore: resonanceEstimate(samples: samples),
            confidenceScore: pitch.confidenceScore
        )
    }

    private static func envelopeRMS(samples: [Float], sampleRate: Double, hopSeconds: Double) -> [Double] {
        let size = max(1, Int(sampleRate * hopSeconds))
        var output: [Double] = []
        var start = 0
        while start + size <= samples.count {
            let frame = samples[start..<(start + size)]
            output.append(sqrt(frame.reduce(0.0) { $0 + Double($1 * $1) } / Double(frame.count)))
            start += size
        }
        return output
    }

    private static func pauseAverage(flags: [Bool], hopSeconds: Double) -> Double? {
        var pauses: [Int] = []
        var run = 0
        for voiced in flags {
            if voiced { if Double(run) * hopSeconds >= 0.18 { pauses.append(run) }; run = 0 }
            else { run += 1 }
        }
        if Double(run) * hopSeconds >= 0.18 { pauses.append(run) }
        guard !pauses.isEmpty else { return nil }
        return Double(pauses.reduce(0, +)) / Double(pauses.count) * hopSeconds
    }

    private static func envelopePeakCount(values: [Double], threshold: Double) -> Int {
        guard values.count > 2 else { return 0 }
        var count = 0
        var lastPeak = -10
        for index in 1..<(values.count - 1) where values[index] > threshold * 1.35 {
            if values[index] > values[index - 1], values[index] >= values[index + 1], index - lastPeak >= 5 {
                count += 1; lastPeak = index
            }
        }
        return count
    }

    private static func resonanceEstimate(samples: [Float]) -> Double? {
        guard samples.count > 1 else { return nil }
        let crossings = zip(samples, samples.dropFirst()).filter { ($0.0 >= 0) != ($0.1 >= 0) }.count
        let rate = Double(crossings) / Double(samples.count - 1)
        return max(0, min(100, 100 - abs(rate - 0.09) * 520))
    }
}


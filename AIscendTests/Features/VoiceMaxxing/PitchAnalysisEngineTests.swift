import AVFoundation
import Foundation
import Testing
@testable import AIscend

struct PitchAnalysisEngineTests {
    private let sampleRate = 8_000.0

    @Test(arguments: [80.0, 100.0, 120.0, 150.0, 200.0, 250.0, 300.0])
    func detectsGeneratedFundamentals(_ expectedHz: Double) {
        let result = analyze(sine(frequency: expectedHz, duration: 2.5, amplitude: 0.25))
        #expect(result.hasAuthoritativeSummary)
        #expect(abs((result.medianHz ?? 0) - expectedHz) < max(2.0, expectedHz * 0.025))
        #expect(abs((result.averageHz ?? 0) - expectedHz) < max(2.0, expectedHz * 0.025))
    }

    @Test func identifiesFundamentalWhenSecondHarmonicIsStrongest() {
        let fundamental = 120.0
        let samples = (0..<Int(sampleRate * 3)).map { index -> Float in
            let time = Double(index) / sampleRate
            return Float(
                0.14 * sin(2 * .pi * fundamental * time)
                + 0.55 * sin(2 * .pi * fundamental * 2 * time)
                + 0.12 * sin(2 * .pi * fundamental * 3 * time)
                + 0.03
            )
        }
        let result = analyze(samples)
        #expect(result.hasAuthoritativeSummary)
        #expect(abs((result.medianHz ?? 0) - fundamental) < 3)
        #expect(abs((result.medianHz ?? 0) - fundamental * 2) > 50)
    }

    @Test func ignoresSilenceAroundVoicedSignal() {
        let silence = [Float](repeating: 0, count: Int(sampleRate))
        let samples = silence + sine(frequency: 150, duration: 2, amplitude: 0.22) + silence
        let result = analyze(samples)
        #expect(result.hasAuthoritativeSummary)
        #expect(abs((result.medianHz ?? 0) - 150) < 3)
        #expect(result.voicedFramePercentage > 35)
        #expect(result.voicedFramePercentage < 65)
        #expect(result.silencePercentage > 35)
    }

    @Test func rejectsStandaloneWhiteNoise() {
        let result = analyze(whiteNoise(duration: 3, amplitude: 0.15))
        #expect(!result.hasAuthoritativeSummary)
        #expect(result.medianHz == nil)
        #expect(result.confidenceScore < PitchAnalysisResult.authoritativeConfidenceThreshold)
    }

    @Test func tracksToneThroughModerateWhiteNoise() {
        let tone = sine(frequency: 200, duration: 3, amplitude: 0.22)
        let noise = whiteNoise(duration: 3, amplitude: 0.035)
        let mixed = zip(tone, noise).map { $0.0 + $0.1 }
        let result = analyze(mixed)
        #expect(result.hasAuthoritativeSummary)
        #expect(abs((result.medianHz ?? 0) - 200) < 5)
    }

    @Test func preservesAContinuousPitchGlide() {
        let startHz = 110.0
        let endHz = 220.0
        let duration = 3.0
        var phase = 0.0
        let samples = (0..<Int(sampleRate * duration)).map { index -> Float in
            let progress = Double(index) / Double(Int(sampleRate * duration) - 1)
            let frequency = startHz + (endHz - startHz) * progress
            phase += 2 * .pi * frequency / sampleRate
            return Float(sin(phase) * 0.24)
        }
        let result = analyze(samples)
        let voiced = result.contour.compactMap(\.frequencyHz)
        #expect(result.hasAuthoritativeSummary)
        #expect(voiced.count > 100)
        #expect((voiced.prefix(20).reduce(0, +) / Double(min(20, voiced.count))) < 135)
        #expect((voiced.suffix(20).reduce(0, +) / Double(min(20, voiced.count))) > 190)
        #expect((result.rangeSemitones ?? 0) > 7)
    }

    @Test func usesRobustPercentilesForComfortableRange() {
        let base = sine(frequency: 150, duration: 2.5, amplitude: 0.24)
        let briefHigh = sine(frequency: 300, duration: 0.08, amplitude: 0.24)
        let result = analyze(base + briefHigh)
        #expect(result.hasAuthoritativeSummary)
        #expect((result.percentile90Hz ?? 999) < 170)
        #expect((result.maximumReliableHz ?? 0) >= (result.percentile90Hz ?? 0))
    }

    @Test func semitoneConversionUsesA4Reference() {
        #expect(abs(PitchAnalysisResult.semitones(for: 440)) < 0.000_001)
        #expect(abs(PitchAnalysisResult.semitones(for: 880) - 12) < 0.000_001)
        #expect(abs(PitchAnalysisResult.semitones(for: 220) + 12) < 0.000_001)
    }

    @Test func audioAnalyzerDownmixesStereoPCM() async throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("pitch-stereo-\(UUID().uuidString).caf")
        defer { try? FileManager.default.removeItem(at: url) }
        let format = try #require(AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: sampleRate,
            channels: 2,
            interleaved: false
        ))
        let count = AVAudioFrameCount(sampleRate * 2.5)
        do {
            let file = try AVAudioFile(forWriting: url, settings: format.settings)
            let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: count))
            buffer.frameLength = count
            let channels = try #require(buffer.floatChannelData)
            for index in 0..<Int(count) {
                let sample = Float(sin(2 * .pi * 150 * Double(index) / sampleRate))
                channels[0][index] = sample * 0.24
                channels[1][index] = sample * 0.12
            }
            try file.write(from: buffer)
        }
        let result = try await VoiceAudioAnalyzer().analyze(fileURL: url)
        #expect(result.pitchAnalysis.hasAuthoritativeSummary)
        #expect(abs((result.pitchAnalysis.medianHz ?? 0) - 150) < 3)
    }

    private func analyze(_ samples: [Float]) -> PitchAnalysisResult {
        PitchAnalysisEngine.analyze(samples: samples, sampleRate: sampleRate)
    }

    private func sine(frequency: Double, duration: Double, amplitude: Double) -> [Float] {
        (0..<Int(sampleRate * duration)).map { index in
            Float(sin(2 * .pi * frequency * Double(index) / sampleRate) * amplitude)
        }
    }

    private func whiteNoise(duration: Double, amplitude: Double) -> [Float] {
        var state: UInt64 = 0x1234_5678_9ABC_DEF0
        return (0..<Int(sampleRate * duration)).map { _ in
            state = state &* 6_364_136_223_846_793_005 &+ 1
            let unit = Double(state >> 11) / Double(UInt64.max >> 11)
            return Float((unit * 2 - 1) * amplitude)
        }
    }
}

import Foundation
import Testing
@testable import AIscend

struct VoiceRecordingQualityTests {
    private let sampleRate = 1_000.0

    @Test func rejectsSamplesBelowConfiguredMinimumDuration() {
        var configuration = VoiceRecordingConfiguration()
        configuration.minimumDuration = 5
        let samples = sine(duration: 2, amplitude: 0.2)
        let result = VoiceRecordingQualityEvaluator.evaluate(
            samples: samples, sampleRate: sampleRate, channelCount: 1,
            fileSizeBytes: 4_000, localFilePath: "/tmp/test.wav", configuration: configuration
        )
        #expect(result.1.contains(.tooShort))
        #expect(result.0.duration == 2)
    }

    @Test func detectsQuietMostlySilentInput() {
        var configuration = VoiceRecordingConfiguration()
        configuration.minimumDuration = 1
        let samples = [Float](repeating: 0.001, count: 2_000)
        let result = VoiceRecordingQualityEvaluator.evaluate(
            samples: samples, sampleRate: sampleRate, channelCount: 1,
            fileSizeBytes: 4_000, localFilePath: "/tmp/test.wav", configuration: configuration
        )
        #expect(result.1.contains(.tooQuiet))
        #expect(result.1.contains(.mostlySilence))
        #expect(result.0.silencePercentage == 100)
    }

    @Test func detectsSustainedClipping() {
        var configuration = VoiceRecordingConfiguration()
        configuration.minimumDuration = 1
        let samples = [Float](repeating: 0.995, count: 2_000)
        let result = VoiceRecordingQualityEvaluator.evaluate(
            samples: samples, sampleRate: sampleRate, channelCount: 1,
            fileSizeBytes: 4_000, localFilePath: "/tmp/test.wav", configuration: configuration
        )
        #expect(result.1.contains(.clipped))
        #expect(result.0.peakAmplitude > 0.98)
    }

    @Test func acceptsClearModerateSignal() {
        var configuration = VoiceRecordingConfiguration()
        configuration.minimumDuration = 1
        let result = VoiceRecordingQualityEvaluator.evaluate(
            samples: sine(duration: 2, amplitude: 0.2), sampleRate: sampleRate,
            channelCount: 1, fileSizeBytes: 4_000,
            localFilePath: "/tmp/test.wav", configuration: configuration
        )
        #expect(result.1.isEmpty)
        #expect(result.0.rmsAmplitude > configuration.quietRMSThreshold)
    }

    private func sine(duration: TimeInterval, amplitude: Double) -> [Float] {
        (0..<Int(sampleRate * duration)).map { index in
            Float(sin(2 * .pi * 100 * Double(index) / sampleRate) * amplitude)
        }
    }
}


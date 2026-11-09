import AVFoundation
import Foundation
import Testing

@testable import AIscend

struct CendiVoiceAudioTests {
    /// Reads back (left, right) Int16 pairs from a WAV made by `centredStereoWAV`.
    private func frames(_ wav: Data) -> [(Int16, Int16)] {
        let body = [UInt8](wav.dropFirst(44))
        func sample(_ i: Int) -> Int16 {
            let low = UInt16(body[i])
            let high = UInt16(body[i + 1]) << 8
            return Int16(bitPattern: low | high)
        }
        return Swift.stride(from: 0, to: body.count, by: 4).map { (sample($0), sample($0 + 2)) }
    }

    private func uint(_ wav: Data, at offset: Int, bytes: Int) -> Int {
        var value = 0
        for byte in 0..<bytes {
            value |= Int(wav[offset + byte]) << (8 * byte)
        }
        return value
    }

    @Test func headerDescribesSixteenBitStereo() {
        let wav = CendiVoiceAudio.centredStereoWAV([0, 0.5, -0.5], sampleRate: 22050)
        #expect(String(decoding: wav.prefix(4), as: UTF8.self) == "RIFF")
        #expect(uint(wav, at: 22, bytes: 2) == 2)        // channels
        #expect(uint(wav, at: 24, bytes: 4) == 22050)    // sample rate
        #expect(uint(wav, at: 34, bytes: 2) == 16)       // bits
        #expect(uint(wav, at: 40, bytes: 4) == 3 * 4)    // data bytes
        #expect(wav.count == 44 + 12)
    }

    @Test func monoSourceLandsEquallyOnBothSides() {
        let mono: [Float] = [0, 0.25, -0.25, 0.9, -0.9]
        let out = frames(CendiVoiceAudio.centredStereoWAV(CendiVoiceAudio.downmix([mono]), sampleRate: 22050))
        #expect(out.count == mono.count)
        #expect(out.allSatisfy { $0.0 == $0.1 })
        #expect(out[1].0 == Int16((0.25 * 32767).rounded()))
    }

    @Test func oneSidedStereoIsDownmixedToBothSidesWithoutGain() {
        let left: [Float] = [0.8, -0.6, 0.4]
        let right: [Float] = [0, 0, 0]
        let mono = CendiVoiceAudio.downmix([left, right])
        #expect(mono == [0.4, -0.3, 0.2])
        let out = frames(CendiVoiceAudio.centredStereoWAV(mono, sampleRate: 48000))
        #expect(out.allSatisfy { $0.0 == $0.1 && $0.0 != 0 })
    }

    @Test func overRangeSamplesClampInsteadOfWrapping() {
        let mono = CendiVoiceAudio.downmix([[1.7, -2.4], [1.9, -1.3]])
        let out = frames(CendiVoiceAudio.centredStereoWAV(mono, sampleRate: 22050))
        #expect(out[0] == (32767, 32767))
        #expect(out[1] == (-32767, -32767))
    }

    @Test func readsInterleavedInt16Buffers() throws {
        let format = try #require(AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 22050, channels: 2, interleaved: true))
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 2))
        buffer.frameLength = 2
        let data = try #require(buffer.int16ChannelData)
        data[0][0] = 16384; data[0][1] = 0       // frame 0: left only
        data[0][2] = -16384; data[0][3] = 0      // frame 1: left only
        let channels = CendiVoiceAudio.channels(of: buffer)
        #expect(channels == [[0.5, -0.5], [0, 0]])
        #expect(CendiVoiceAudio.downmix(channels) == [0.25, -0.25])
    }

    /// The real iOS synthesizer: renders, signals the end with an empty buffer, and converts to centred stereo.
    @MainActor
    @Test func systemVoiceRendersToCentredStereo() async throws {
        let synthesizer = AVSpeechSynthesizer()
        let utterance = AVSpeechUtterance(string: "Hello, I'm Cendi.")
        utterance.voice = AVSpeechSynthesisVoice(language: "en-GB")
        var channels: [[Float]] = []
        var rate = 0.0
        var ended = false
        synthesizer.write(utterance) { buffer in
            guard let pcm = buffer as? AVAudioPCMBuffer else { return }
            if pcm.frameLength == 0 { ended = true; return }
            let samples = CendiVoiceAudio.channels(of: pcm)
            if channels.isEmpty { channels = samples; rate = pcm.format.sampleRate } else {
                for i in channels.indices where i < samples.count { channels[i] += samples[i] }
            }
        }
        let deadline = Date().addingTimeInterval(15)
        while !ended, Date() < deadline { try await Task.sleep(for: .milliseconds(50)) }
        #expect(ended)
        let clip = try #require(CendiVoiceAudio.clip(channels: channels, sampleRate: rate))
        let out = frames(clip.wav)
        #expect(out.count > Int(rate * 0.3))
        #expect(out.allSatisfy { $0.0 == $0.1 })
        #expect(out.contains { $0.0 != 0 })
    }

    @Test func envelopePeaksAtOneAndFollowsLoudness() {
        let rate = 600.0 // 10 samples per 1/60 s window
        let quiet = [Float](repeating: 0.1, count: 10)
        let loud = [Float](repeating: 0.8, count: 10)
        let env = CendiVoiceAudio.envelope(quiet + loud + quiet, sampleRate: rate)
        #expect(env.count == 3)
        #expect(env[1] == 1)
        #expect(env[0] < 0.2 && env[2] < 0.2)
    }
}

/// Under tests CendiVoice paces lines at reading speed instead of playing audio,
/// which exercises the same cancel-and-replace line task.
@MainActor
struct CendiVoiceLineTests {
    @Test func spammedLinesFinishOnlyTheLastOne() async throws {
        let voice = CendiVoice()
        var finished: [Int] = []
        for index in 0..<40 {
            voice.say([.init(text: "Hi")], caption: "line \(index)", onFinish: { finished.append(index) })
        }
        try await Task.sleep(for: .seconds(1.3))
        #expect(finished == [39])
        #expect(voice.caption == "line 39")
    }

    @Test func stopDropsTheCallbacksOfTheLineInFlight() async throws {
        let voice = CendiVoice()
        var started = 0
        var finished = false
        voice.say([.init(text: "One"), .init(text: "Two")], caption: "x", onPartStart: { _ in started += 1 }, onFinish: { finished = true })
        try await Task.sleep(for: .milliseconds(100))
        voice.stop()
        try await Task.sleep(for: .seconds(1.8))
        #expect(started == 1)
        #expect(!finished)
        #expect(voice.caption.isEmpty)
        #expect(!voice.isSpeaking)
    }

    @Test func mutingMidLineStillFinishesTheLine() async throws {
        let voice = CendiVoice()
        let wasMuted = voice.isMuted
        defer { voice.isMuted = wasMuted }
        var finished = false
        voice.say([.init(text: "Hello", pauseAfter: 0.1), .init(text: "there")], caption: "Hello there", onFinish: { finished = true })
        try await Task.sleep(for: .milliseconds(200))
        voice.isMuted = true
        voice.isMuted = false
        voice.isMuted = true
        try await Task.sleep(for: .seconds(2))
        #expect(finished)
        #expect(voice.caption == "Hello there")
    }
}

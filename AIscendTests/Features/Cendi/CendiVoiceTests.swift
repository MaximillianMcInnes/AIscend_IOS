import AVFoundation
import Foundation
import Testing

@testable import AIscend

struct CendiVoiceAudioTests {

    @Test func normalizedAmplitudeMapsFromClosedToOpen() {
        let levels: [Float] = [0, 0.08, 0.35, 0.65, 1]
        #expect(levels.map(CendiVoiceAudio.mouthShape(forAmplitude:)) == [.closed, .narrow, .rounded, .open, .open])
    }

    @Test func silentSpeakingCycleRepeatsAndIncludesAClosedMouth() {
        let times: [TimeInterval] = [0.05, 0.15, 0.25, 0.4, 0.5, 0.55, 0.85]
        #expect(times.map(CendiSpeakingMouthShape.speakingCycle(at:)) == [.closed, .narrow, .open, .rounded, .narrow, .closed, .open])
    }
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

    @Test func babbleIsDeterministicAndDiffersPerRole() {
        let line = "Hi, I'm Cendi! Ready?"
        let base = CendiBabble.render(line, tone: CendiOutfit.none.tone)
        #expect(!base.isEmpty)
        #expect(base == CendiBabble.render(line, tone: CendiOutfit.none.tone))
        #expect(base.allSatisfy { abs($0) <= 1 })
        // Every role sounds different: no two tones, and the sleepy one talks slowest.
        let tones = CendiOutfit.allCases.map(\.tone)
        #expect(Set(tones.map(\.pitch)).count == tones.count)
        let sleepy = CendiBabble.render(line, tone: CendiOutfit.sleep.tone)
        #expect(sleepy.count > CendiBabble.render(line, tone: CendiOutfit.peptide.tone).count)
        #expect(CendiBabble.render("... —", tone: .cendi).isEmpty)
    }

    @Test func syllablesCountVowelGroupsWithinOneToFour() {
        #expect(CendiBabble.syllables("hi") == 1)
        #expect(CendiBabble.syllables("cendi") == 2)
        #expect(CendiBabble.syllables("hmm") == 1)
        #expect(CendiBabble.syllables("unbelievability") == 4)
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
    @Test func interruptionDropsLaterPartsAndKeepsCaption() async throws {
        let notifications = NotificationCenter()
        let voice = CendiVoice(notificationCenter: notifications)
        var started: [Int] = []
        var finished = false
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            voice.say([.init(text: "First"), .init(text: "Second")], caption: "Read this", onPartStart: { index in
                started.append(index)
                if index == 0 { continuation.resume() }
            }, onFinish: { finished = true })
        }
        notifications.post(
            name: AVAudioSession.interruptionNotification,
            object: nil,
            userInfo: [AVAudioSessionInterruptionTypeKey: AVAudioSession.InterruptionType.began.rawValue]
        )
        try await Task.sleep(for: .seconds(1.8))
        #expect(started == [0])
        #expect(!finished)
        #expect(!voice.isSpeaking)
        #expect(voice.mouthShape() == nil)
        #expect(voice.caption == "Read this")
    }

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
        // Poll rather than a fixed sleep: the reading-pace timer runs late under parallel test load.
        for _ in 0..<60 where !finished { try await Task.sleep(for: .milliseconds(100)) }
        #expect(finished)
        #expect(voice.caption == "Hello there")
    }
}

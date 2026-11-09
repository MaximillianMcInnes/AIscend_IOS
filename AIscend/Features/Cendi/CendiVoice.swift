//
//  CendiVoice.swift
//  AIscend
//
//  Cendi speaking out loud with the system voice. AVSpeechSynthesizer renders
//  each part to PCM (`write`), which is downmixed to one channel and written to
//  both sides of a 16-bit stereo WAV, then played with AVAudioPlayer. Letting the
//  synthesizer `speak()` itself hands its mono stream to the system speech path,
//  which can land on one side of stereo headphones; owning the samples puts the
//  voice in the centre on every route.
//
//  One line at a time (cancel-and-replace): a new line stops the old one at
//  once and its callbacks never fire. Muted, or muted mid-line, the caption
//  stays and the script advances on a reading-time estimate, so callers never
//  wait on audio that will not come. The jaw follows the clip's loudness
//  (an amplitude envelope, not phoneme visemes).
//

import AVFoundation
import Observation
import SwiftUI
import UIKit

@MainActor
@Observable
final class CendiVoice: NSObject {
    static let mutedKey = "aiscend.cendi.voiceMuted"

    /// One spoken part and the pause after it.
    struct Part {
        let text: String
        var pauseAfter: Double = 0
    }

    var isMuted: Bool = UserDefaults.standard.bool(forKey: CendiVoice.mutedKey) {
        didSet {
            UserDefaults.standard.set(isMuted, forKey: Self.mutedKey)
            // The line keeps going at reading pace, so the script never stalls on a silenced clip.
            if isMuted { endClip() }
        }
    }

    private(set) var caption = ""
    private(set) var isSpeaking = false

    @ObservationIgnored private let renderer = AVSpeechSynthesizer()
    @ObservationIgnored private var player: AVAudioPlayer?
    @ObservationIgnored private var envelope: [Float] = []
    @ObservationIgnored private var lineTask: Task<Void, Never>?
    @ObservationIgnored private var render: CendiSpeechRender?
    @ObservationIgnored private var clipEnded: CheckedContinuation<Void, Never>?
    @ObservationIgnored private static var isSessionReady = false

    override init() {
        super.init()
        let center = NotificationCenter.default
        for name in [AVAudioSession.interruptionNotification, AVAudioSession.mediaServicesWereResetNotification, UIApplication.didEnterBackgroundNotification] {
            center.addObserver(self, selector: #selector(audioWasCut), name: name, object: nil)
        }
    }

    /// Says `parts` in order and shows `caption` for the whole line. Cancels anything
    /// already playing (its callbacks never fire).
    func say(_ parts: [Part], caption: String, onPartStart: ((Int) -> Void)? = nil, onFinish: (() -> Void)? = nil) {
        stop(clearCaption: false)
        self.caption = caption
        lineTask = Task { [weak self] in
            for (index, part) in parts.enumerated() {
                guard let self, !Task.isCancelled else { return }
                onPartStart?(index)
                if !self.isMuted, !Self.isRunningTests,
                   let clip = await self.renderClip(part.text),
                   !Task.isCancelled, !self.isMuted {
                    await self.play(clip)
                } else {
                    let words = Double(part.text.split(separator: " ").count)
                    try? await Task.sleep(for: .seconds(0.45 + words * 0.32))
                }
                guard !Task.isCancelled else { return }
                if part.pauseAfter > 0 { try? await Task.sleep(for: .seconds(part.pauseAfter)) }
            }
            guard !Task.isCancelled else { return }
            onFinish?()
        }
    }

    func stop(clearCaption: Bool = true) {
        lineTask?.cancel()
        lineTask = nil
        if let render {
            render.cancel()
            renderer.stopSpeaking(at: .immediate)
            self.render = nil
        }
        endClip()
        if clearCaption { caption = "" }
    }

    /// Jaw opening right now, from the playing clip's loudness. `time` is the caller's frame clock.
    func mouth(at time: Double) -> CGFloat {
        guard isSpeaking, let player, !envelope.isEmpty else { return 0 }
        let index = min(max(Int(player.currentTime / CendiVoiceClip.envelopeStep), 0), envelope.count - 1)
        let level = CGFloat(envelope[index])
        return level < 0.08 ? 0.03 : 0.06 + 0.2 * level
    }

    // MARK: Rendering and playback

    private func renderClip(_ text: String) async -> CendiVoiceClip? {
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = Self.voice
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 0.94
        utterance.pitchMultiplier = 1.08
        let job = CendiSpeechRender()
        render = job
        let clip = await withCheckedContinuation { continuation in
            job.start(continuation)
            renderer.write(utterance) { job.append($0) }
        }
        if render === job { render = nil }
        return clip
    }

    private func play(_ clip: CendiVoiceClip) async {
        Self.configureSessionOnce()
        guard let player = try? AVAudioPlayer(data: clip.wav) else { return }
        player.delegate = self
        envelope = clip.envelope
        self.player = player
        guard player.play() else {
            self.player = nil
            return
        }
        isSpeaking = true
        await withCheckedContinuation { clipEnded = $0 }
    }

    /// Ends the current clip (finished, stopped, muted or cut off) and releases whoever awaits it.
    private func endClip() {
        player?.stop()
        player = nil
        envelope = []
        isSpeaking = false
        clipEnded?.resume()
        clipEnded = nil
    }

    /// An interruption, a media-services reset or backgrounding stops our player without a
    /// finish callback, so end the clip ourselves and let the line move on.
    @objc private nonisolated func audioWasCut(_ notification: Notification) {
        let reset = notification.name == AVAudioSession.mediaServicesWereResetNotification
        Task { @MainActor in
            if reset { Self.isSessionReady = false }
            self.endClip()
        }
    }

    // Ambient like the app's sound cues (same category and mode, so the two never flip
    // the session back and forth): respects the silent switch and mixes with music.
    // Set once, not per line: `setCategory` is a synchronous call into the media server.
    private static func configureSessionOnce() {
        guard !isSessionReady else { return }
        let session = AVAudioSession.sharedInstance()
        if session.category != .ambient, session.category != .playAndRecord, session.category != .record {
            try? session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
        }
        isSessionReady = true
    }

    /// The warmest installed English voice: premium, then enhanced, preferring British English.
    private static let voice: AVSpeechSynthesisVoice? = {
        let english = AVSpeechSynthesisVoice.speechVoices().filter {
            $0.language.hasPrefix("en") && !$0.voiceTraits.contains(.isNoveltyVoice) && !$0.voiceTraits.contains(.isPersonalVoice)
        }
        let ranked = english.sorted {
            if $0.quality != $1.quality { return $0.quality.rawValue > $1.quality.rawValue }
            return ($0.language == "en-GB" ? 0 : 1) < ($1.language == "en-GB" ? 0 : 1)
        }
        return ranked.first ?? AVSpeechSynthesisVoice(language: "en-GB")
    }()

    private static let isRunningTests = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
}

extension CendiVoice: AVAudioPlayerDelegate {
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        finished(ObjectIdentifier(player))
    }

    nonisolated func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        finished(ObjectIdentifier(player))
    }

    /// Only the clip that is still current may end the line; a stale player's callback is ignored.
    private nonisolated func finished(_ id: ObjectIdentifier) {
        Task { @MainActor in
            guard let player = self.player, ObjectIdentifier(player) == id else { return }
            self.endClip()
        }
    }
}

// MARK: - Channel conversion

/// One rendered part: a centred stereo WAV and its loudness per `envelopeStep`, 0...1.
struct CendiVoiceClip {
    static let envelopeStep = 1.0 / 60
    let wav: Data
    let envelope: [Float]
}

enum CendiVoiceAudio {
    /// Every channel of `buffer` as floats, whatever the sample format or interleaving.
    static func channels(of buffer: AVAudioPCMBuffer) -> [[Float]] {
        let frames = Int(buffer.frameLength)
        let count = Int(buffer.format.channelCount)
        let interleaved = buffer.format.isInterleaved
        let stride = buffer.stride
        func read(_ sample: (Int, Int) -> Float) -> [[Float]] {
            (0..<count).map { channel in (0..<frames).map { sample(channel, $0) } }
        }
        if let data = buffer.floatChannelData {
            return read { channel, frame in
                interleaved ? data[0][frame * stride + channel] : data[channel][frame]
            }
        }
        if let data = buffer.int16ChannelData {
            return read { channel, frame in
                Float(interleaved ? data[0][frame * stride + channel] : data[channel][frame]) / 32768
            }
        }
        if let data = buffer.int32ChannelData {
            return read { channel, frame in
                Float(interleaved ? data[0][frame * stride + channel] : data[channel][frame]) / 2_147_483_648
            }
        }
        return []
    }

    /// Averages the channels into one, so a voice that is only on one side still reaches both
    /// and nothing is louder than its source. Clamped to -1...1.
    static func downmix(_ channels: [[Float]]) -> [Float] {
        guard let first = channels.first else { return [] }
        guard channels.count > 1 else { return first.map { min(max($0, -1), 1) } }
        let frames = channels.map(\.count).min() ?? 0
        let scale = 1 / Float(channels.count)
        return (0..<frames).map { frame in
            min(max(channels.reduce(0) { $0 + $1[frame] } * scale, -1), 1)
        }
    }

    /// 16-bit PCM stereo WAV with the same sample on the left and right channel.
    static func centredStereoWAV(_ mono: [Float], sampleRate: Double) -> Data {
        let rate = UInt32(sampleRate.rounded())
        let dataBytes = UInt32(mono.count * 4)
        var wav = Data()
        wav.reserveCapacity(44 + Int(dataBytes))
        func append<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { wav.append(contentsOf: $0) } }
        wav.append(contentsOf: Array("RIFF".utf8)); append(UInt32(36) + dataBytes)
        wav.append(contentsOf: Array("WAVEfmt ".utf8)); append(UInt32(16))
        append(UInt16(1))            // PCM
        append(UInt16(2))            // channels
        append(rate)
        append(rate * 4)             // byte rate
        append(UInt16(4))            // block align
        append(UInt16(16))           // bits per sample
        wav.append(contentsOf: Array("data".utf8)); append(dataBytes)
        for sample in mono {
            let value = Int16((min(max(sample, -1), 1) * 32767).rounded())
            append(value)
            append(value)
        }
        return wav
    }

    /// RMS per `CendiVoiceClip.envelopeStep`, scaled so the loudest window is 1.
    static func envelope(_ mono: [Float], sampleRate: Double) -> [Float] {
        let window = max(1, Int(sampleRate * CendiVoiceClip.envelopeStep))
        let levels = Swift.stride(from: 0, to: mono.count, by: window).map { start -> Float in
            let slice = mono[start..<min(start + window, mono.count)]
            return (slice.reduce(0) { $0 + $1 * $1 } / Float(slice.count)).squareRoot()
        }
        let peak = levels.max() ?? 0
        return peak > 0 ? levels.map { $0 / peak } : levels
    }

    static func clip(channels: [[Float]], sampleRate: Double) -> CendiVoiceClip? {
        let mono = downmix(channels)
        guard !mono.isEmpty, sampleRate > 0 else { return nil }
        return CendiVoiceClip(wav: centredStereoWAV(mono, sampleRate: sampleRate), envelope: envelope(mono, sampleRate: sampleRate))
    }
}

/// Collects one utterance's PCM from `AVSpeechSynthesizer.write`, which calls back on its own
/// queue. Resumes exactly once: with the finished clip, or nil when cancelled.
/// Safety invariant for @unchecked Sendable: every stored property is read and written under `lock`.
private final class CendiSpeechRender: @unchecked Sendable {
    private let lock = NSLock()
    private var channels: [[Float]] = []
    private var sampleRate: Double = 0
    private var continuation: CheckedContinuation<CendiVoiceClip?, Never>?

    func start(_ continuation: CheckedContinuation<CendiVoiceClip?, Never>) {
        lock.withLock { self.continuation = continuation }
    }

    func append(_ buffer: AVAudioBuffer) {
        guard let pcm = buffer as? AVAudioPCMBuffer else { return }
        guard pcm.frameLength > 0 else { return finish() } // an empty buffer marks the end
        let samples = CendiVoiceAudio.channels(of: pcm)
        lock.withLock {
            if channels.isEmpty {
                channels = samples
                sampleRate = pcm.format.sampleRate
            } else {
                for index in channels.indices where index < samples.count { channels[index] += samples[index] }
            }
        }
    }

    func cancel() {
        lock.withLock { () -> CheckedContinuation<CendiVoiceClip?, Never>? in
            defer { continuation = nil }
            return continuation
        }?.resume(returning: nil)
    }

    private func finish() {
        let (waiting, collected, rate) = lock.withLock {
            defer { continuation = nil }
            return (continuation, channels, sampleRate)
        }
        // The conversion runs here, on the synthesizer's queue, not on the main actor.
        waiting?.resume(returning: CendiVoiceAudio.clip(channels: collected, sampleRate: rate))
    }
}

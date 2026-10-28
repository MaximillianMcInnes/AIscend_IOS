//
//  AIscendSound.swift
//  AIscend
//
//  App-wide audio feedback. Every cue is synthesized once into a PCM buffer
//  (soft sine partials with a quick envelope) so the app ships no sound files
//  and every tone shares one AIscend palette. The session is `.ambient`, so
//  sounds respect the silent switch and mix with whatever the user is playing.
//

import AVFoundation
import Foundation
import UIKit

enum AIscendSound: CaseIterable {
    /// Light UI touch.
    case tap
    /// Picker / page change.
    case select
    /// Moving forward a step.
    case advance
    /// Typewriter tick for typed copy.
    case type
    /// Task done, scan complete, purchase.
    case success
    /// A result or score appearing.
    case reveal
    /// Premium unlocked / big moment.
    case unlock
    /// Something needs attention.
    case warning
    /// Countdown tick for timers.
    case timerTick
    /// Timer moved to its next phase.
    case timerPhase
    /// Timer finished.
    case timerDone
    /// A plan finished tuning: a warm, slow-blooming chord rather than a bright ping.
    case planReady

    static let enabledDefaultsKey = "aiscend.sound.enabled"

    /// Defaults to on; the More tab exposes the switch.
    static var isEnabled: Bool {
        get {
            UserDefaults.standard.object(forKey: enabledDefaultsKey) as? Bool ?? true
        }
        set {
            UserDefaults.standard.set(newValue, forKey: enabledDefaultsKey)
        }
    }

    func play() {
        guard Self.isEnabled, !Self.isRunningTests else { return }
        AIscendSoundEngine.shared.play(self)
    }

    /// Builds the buffers and starts the engine ahead of the first cue.
    static func prepare() {
        guard isEnabled, !isRunningTests else { return }
        AIscendSoundEngine.shared.prepare()
    }

    private static let isRunningTests: Bool = {
        let environment = ProcessInfo.processInfo.environment
        return environment["XCTestConfigurationFilePath"] != nil
            || ProcessInfo.processInfo.arguments.contains("--uitest-disable-sounds")
    }()

    /// Notes are (frequency, start offset, duration) with a shared timbre per cue.
    fileprivate var recipe: SoundRecipe {
        switch self {
        case .tap:
            SoundRecipe(notes: [.init(1_760, 0, 0.045)], volume: 0.10, brightness: 0.25)
        case .select:
            SoundRecipe(notes: [.init(1_318.5, 0, 0.05)], volume: 0.07, brightness: 0.2)
        case .advance:
            SoundRecipe(notes: [.init(659.3, 0, 0.09), .init(987.8, 0.07, 0.14)], volume: 0.12, brightness: 0.35)
        case .type:
            SoundRecipe(notes: [.init(2_093, 0, 0.022)], volume: 0.035, brightness: 0.1)
        case .success:
            SoundRecipe(
                notes: [.init(1_046.5, 0, 0.22), .init(1_318.5, 0.07, 0.24), .init(1_568, 0.14, 0.42)],
                volume: 0.13,
                brightness: 0.45
            )
        case .reveal:
            SoundRecipe(
                notes: [.init(523.3, 0, 0.5), .init(784, 0.08, 0.5), .init(1_046.5, 0.16, 0.6), .init(1_568, 0.26, 0.5)],
                volume: 0.10,
                brightness: 0.55,
                attack: 0.06
            )
        case .unlock:
            SoundRecipe(
                notes: [.init(784, 0, 0.18), .init(1_174.7, 0.06, 0.2), .init(1_568, 0.12, 0.24), .init(2_349.3, 0.2, 0.5)],
                volume: 0.12,
                brightness: 0.6
            )
        case .warning:
            SoundRecipe(notes: [.init(587.3, 0, 0.12), .init(440, 0.1, 0.2)], volume: 0.11, brightness: 0.15)
        case .timerTick:
            SoundRecipe(notes: [.init(1_480, 0, 0.03)], volume: 0.06, brightness: 0.15)
        case .timerPhase:
            SoundRecipe(notes: [.init(880, 0, 0.55), .init(1_318.5, 0.09, 0.6)], volume: 0.14, brightness: 0.5)
        case .timerDone:
            SoundRecipe(
                notes: [.init(1_046.5, 0, 0.35), .init(1_318.5, 0.16, 0.35), .init(1_568, 0.32, 0.35), .init(2_093, 0.48, 0.8)],
                volume: 0.15,
                brightness: 0.55
            )
        case .planReady:
            // Rolled Cmaj7 that blooms in, settles on the octave and ends on a soft sparkle.
            SoundRecipe(
                notes: [
                    .init(261.6, 0, 1.3),
                    .init(523.3, 0, 1.2),
                    .init(659.3, 0.08, 1.1),
                    .init(784, 0.16, 1.05),
                    .init(987.8, 0.24, 0.95),
                    .init(1_046.5, 0.34, 1.25),
                    .init(1_568, 0.5, 0.8)
                ],
                volume: 0.1,
                brightness: 0.22,
                attack: 0.04
            )
        }
    }
}

fileprivate struct SoundRecipe {
    struct Note {
        let frequency: Double
        let start: Double
        let duration: Double

        init(_ frequency: Double, _ start: Double, _ duration: Double) {
            self.frequency = frequency
            self.start = start
            self.duration = duration
        }
    }

    let notes: [Note]
    let volume: Float
    /// 0...1 amount of upper partials; higher reads brighter / more glassy.
    let brightness: Double
    var attack: Double = 0.004
}

private final class AIscendSoundEngine: @unchecked Sendable {
    static let shared = AIscendSoundEngine()

    // Cues play through `AVAudioPlayer`, not `AVAudioEngine`: a player node raises an
    // uncatchable NSException when iOS stops its engine underneath us (camera, voice
    // recording, interruptions, route changes), which crashed 1.2.2 (6). A failed
    // `AVAudioPlayer.play()` just returns false.
    private let queue = DispatchQueue(label: "uk.co.aiscend.sound", qos: .userInitiated)
    /// A few players per cue so quick repeats overlap instead of cutting each other off.
    private var players: [AIscendSound: [AVAudioPlayer]] = [:]
    private var nextPlayer: [AIscendSound: Int] = [:]
    private var lastPlayed: [AIscendSound: CFTimeInterval] = [:]
    private var isSessionConfigured = false
    private var isSuspended = false
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
    private static let voicesPerSound = 3

    private init() {
        let center = NotificationCenter.default
        center.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: nil) { [weak self] _ in
            self?.queue.async {
                // Every player is dead after a media-services reset; rebuild lazily.
                self?.isSessionConfigured = false
                self?.players = [:]
                self?.nextPlayer = [:]
            }
        }
        center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: nil) { [weak self] _ in
            self?.queue.async { self?.isSuspended = true }
        }
        center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: nil) { [weak self] _ in
            self?.queue.async { self?.isSuspended = false }
        }
    }

    func prepare() {
        queue.async {
            guard self.configureSessionIfNeeded() else { return }
            for sound in AIscendSound.allCases {
                _ = self.voices(for: sound)
            }
        }
    }

    func play(_ sound: AIscendSound) {
        queue.async {
            guard !self.isSuspended else { return }

            // A burst of identical cues (fast typing, rapid taps) collapses into one.
            let now = CACurrentMediaTime()
            let minimumGap: CFTimeInterval = sound == .type ? 0.045 : 0.06
            if let last = self.lastPlayed[sound], now - last < minimumGap { return }
            self.lastPlayed[sound] = now

            guard self.configureSessionIfNeeded() else { return }
            let voices = self.voices(for: sound)
            guard !voices.isEmpty else { return }

            let index = (self.nextPlayer[sound] ?? 0) % voices.count
            self.nextPlayer[sound] = index + 1
            let player = voices[index]
            if player.isPlaying { player.stop() }
            player.currentTime = 0
            if !player.play() {
                // The session was interrupted or the route died; rebuild on the next cue.
                self.players[sound] = nil
            }
        }
    }

    private func voices(for sound: AIscendSound) -> [AVAudioPlayer] {
        if let existing = players[sound] { return existing }
        guard let buffer = Self.render(sound.recipe, format: format),
              let data = Self.wavData(from: buffer) else { return [] }
        let created = (0..<Self.voicesPerSound).compactMap { _ -> AVAudioPlayer? in
            guard let player = try? AVAudioPlayer(data: data, fileTypeHint: AVFileType.wav.rawValue) else { return nil }
            player.prepareToPlay()
            return player
        }
        players[sound] = created
        return created
    }

    private func configureSessionIfNeeded() -> Bool {
        guard !isSessionConfigured else { return true }
        do {
            let session = AVAudioSession.sharedInstance()
            // Ambient: muted by the silent switch and mixed with other audio.
            if session.category != .playAndRecord && session.category != .record {
                try session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
            }
            isSessionConfigured = true
            return true
        } catch {
            return false
        }
    }

    /// 16-bit mono PCM WAV, so `AVAudioPlayer` can play the synthesized buffer from memory.
    private static func wavData(from buffer: AVAudioPCMBuffer) -> Data? {
        guard let channel = buffer.floatChannelData?[0] else { return nil }
        let frameCount = Int(buffer.frameLength)
        let sampleRate = UInt32(buffer.format.sampleRate)
        let dataSize = UInt32(frameCount * 2)

        var data = Data(capacity: 44 + Int(dataSize))
        func append<T: FixedWidthInteger>(_ value: T) {
            withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
        }
        data.append(contentsOf: Array("RIFF".utf8))
        append(UInt32(36) + dataSize)
        data.append(contentsOf: Array("WAVE".utf8))
        data.append(contentsOf: Array("fmt ".utf8))
        append(UInt32(16))
        append(UInt16(1))
        append(UInt16(1))
        append(sampleRate)
        append(sampleRate * 2)
        append(UInt16(2))
        append(UInt16(16))
        data.append(contentsOf: Array("data".utf8))
        append(dataSize)
        for frame in 0..<frameCount {
            let clamped = max(-1, min(1, channel[frame]))
            append(Int16(clamped * Float(Int16.max)))
        }
        return data
    }

    private static func render(_ recipe: SoundRecipe, format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let sampleRate = format.sampleRate
        let totalDuration = (recipe.notes.map { $0.start + $0.duration }.max() ?? 0.05) + 0.02
        let frameCount = AVAudioFrameCount(totalDuration * sampleRate)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount),
              let channel = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = frameCount

        for frame in 0..<Int(frameCount) {
            channel[frame] = 0
        }

        let partials: [(ratio: Double, gain: Double)] = [
            (1, 1),
            (2, 0.35 * recipe.brightness),
            (3, 0.18 * recipe.brightness),
            (4.2, 0.08 * recipe.brightness)
        ]

        for note in recipe.notes {
            let startFrame = Int(note.start * sampleRate)
            let noteFrames = Int(note.duration * sampleRate)
            for index in 0..<noteFrames {
                let frame = startFrame + index
                guard frame < Int(frameCount) else { break }
                let t = Double(index) / sampleRate
                let attack = min(t / recipe.attack, 1)
                // Exponential decay keeps every cue soft and bell-like.
                let release = exp(-5.2 * t / note.duration)
                let envelope = attack * release
                var sample = 0.0
                for partial in partials where partial.gain > 0 {
                    // Upper partials die away faster, like a struck glass.
                    let partialDecay = exp(-2.5 * (partial.ratio - 1) * t / note.duration)
                    sample += partial.gain * partialDecay * sin(2 * .pi * note.frequency * partial.ratio * t)
                }
                channel[frame] += Float(sample * envelope) * recipe.volume
            }
        }

        // Guard against clipping when notes overlap.
        var peak: Float = 0
        for frame in 0..<Int(frameCount) {
            peak = max(peak, abs(channel[frame]))
        }
        if peak > 0.9 {
            let scale = 0.9 / peak
            for frame in 0..<Int(frameCount) {
                channel[frame] *= scale
            }
        }

        return buffer
    }
}

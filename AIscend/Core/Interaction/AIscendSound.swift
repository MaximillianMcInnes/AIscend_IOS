//
//  AIscendSound.swift
//  AIscend
//
//  App-wide audio feedback, Ceramic & String palette. Cues are WAVs rendered by
//  scripts/sound/generate-sounds.mjs into Resources/Sounds (aiscend_<cue>_<n>.wav);
//  edit the recipes there, not here. Docs/SoundPlayground auditions every cue with
//  the same session rules this engine applies. The session is `.ambient`, so cues
//  follow the silent switch and system volume and mix with whatever is playing.
//

import AVFoundation
import Foundation
import UIKit

enum AIscendSound: String, CaseIterable {
    /// Light UI touch: spoon on a teacup rim.
    case tap
    /// Picking something: a short muted pluck.
    case select
    /// Putting something back / unticking: a cushioned ceramic knock.
    case undo
    /// Moving forward a step: D to A.
    case advance
    /// Typewriter grain for typed copy.
    case type
    /// Cendi talking: soft voiced blips while a speech bubble types.
    case cendiTalk
    /// Small completion: one A5 string harmonic.
    case success
    /// Played instead of `success` when it follows a `blocked` cue (B resolves to A).
    case resolve
    /// A blocked or failed action: a damped B.
    case blocked
    /// A result or score appearing.
    case reveal
    /// Whole routine done: the A opens into a chord.
    case milestone
    /// Premium unlocked / big moment.
    case unlock
    /// Streak milestone: a bead climbing the string.
    case streak
    /// Water logged; use `pour(fill:)` so the pitch follows the bottle.
    case pour
    /// A face photo captured.
    case capture
    /// Countdown tick for timers; alternates tick and tock.
    case timerTick
    /// Timer moved to its next phase.
    case timerPhase
    /// Timer finished: a ceramic bowl.
    case timerDone
    /// A plan finished tuning: slow chord bloom.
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
        AIscendSoundEngine.shared.request(self, variant: nil)
    }

    /// Water poured: rises D, E, F#, G as the bottle fills (0...1). The target itself is `success`.
    static func pour(fill: Double) {
        guard isEnabled, !isRunningTests else { return }
        AIscendSoundEngine.shared.request(.pour, variant: Int((min(max(fill, 0), 0.999) * 4).rounded(.down)))
    }

    /// Loads the players and starts the session ahead of the first cue.
    static func prepare() {
        guard isEnabled, !isRunningTests else { return }
        AIscendSoundEngine.shared.prepare()
    }

    private static let isRunningTests: Bool = {
        let environment = ProcessInfo.processInfo.environment
        return environment["XCTestConfigurationFilePath"] != nil
            || ProcessInfo.processInfo.arguments.contains("--uitest-disable-sounds")
    }()

    /// When one gesture fires several cues, the highest priority is the one heard.
    /// Keep in sync with CUE_MAP in scripts/sound/generate-sounds.mjs.
    fileprivate var priority: Int {
        switch self {
        case .type, .cendiTalk, .timerTick: 0
        case .tap: 1
        case .select: 2
        case .undo, .advance: 3
        case .capture, .pour: 4
        case .blocked, .timerPhase: 5
        case .success, .resolve, .reveal: 6
        case .streak, .timerDone: 7
        case .milestone, .unlock, .planReady: 8
        }
    }
}

private final class AIscendSoundEngine: @unchecked Sendable {
    static let shared = AIscendSoundEngine()

    // Cues play through `AVAudioPlayer`, not `AVAudioEngine`: a player node raises an
    // uncatchable NSException when iOS stops its engine underneath us (camera, voice
    // recording, interruptions, route changes), which crashed 1.2.2 (6). A failed
    // `AVAudioPlayer.play()` just returns false.
    private let queue = DispatchQueue(label: "uk.co.aiscend.sound", qos: .userInitiated)

    /// Cues requested within this window are one gesture; only the highest priority starts.
    private static let gestureWindow: TimeInterval = 0.012
    /// A higher-priority cue up to this long after another fades the earlier one out.
    private static let interruptWindow: CFTimeInterval = 0.12
    /// Repeats of one cue inside this window get 1 dB softer each, down to -6 dB.
    private static let repeatWindow: CFTimeInterval = 0.35
    /// A success this soon after a blocked cue resolves it.
    private static let resolveWindow: CFTimeInterval = 8

    /// Players per cue, one array per variant file, two players each so repeats overlap.
    private var players: [AIscendSound: [[AVAudioPlayer]]] = [:]
    private var pending: (sound: AIscendSound, variant: Int?)?
    private var recent: (sound: AIscendSound, time: CFTimeInterval, player: AVAudioPlayer)?
    private var lastPlayed: [AIscendSound: CFTimeInterval] = [:]
    private var repeatCount: [AIscendSound: Int] = [:]
    private var lastVariant: [AIscendSound: Int] = [:]
    private var blockedAt: CFTimeInterval = -.infinity
    private var isSessionConfigured = false
    private var isSuspended = false

    private init() {
        let center = NotificationCenter.default
        center.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: nil) { [weak self] _ in
            self?.queue.async {
                // Every player is dead after a media-services reset; rebuild lazily.
                self?.isSessionConfigured = false
                self?.players = [:]
                self?.recent = nil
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

    /// Collects the cues of one gesture (a haptic's own sound plus the screen's) and plays the winner.
    func request(_ sound: AIscendSound, variant: Int?) {
        queue.async {
            if let pending = self.pending {
                if sound.priority > pending.sound.priority { self.pending = (sound, variant) }
                return
            }
            self.pending = (sound, variant)
            self.queue.asyncAfter(deadline: .now() + Self.gestureWindow) {
                guard let winner = self.pending else { return }
                self.pending = nil
                self.start(winner.sound, variant: winner.variant)
            }
        }
    }

    private func start(_ requested: AIscendSound, variant: Int?) {
        guard !isSuspended else { return }
        let now = CACurrentMediaTime()

        var sound = requested
        if sound == .success, now - blockedAt < Self.resolveWindow {
            sound = .resolve
            blockedAt = -.infinity
        }

        // A burst of one cue (fast typing, rapid taps) collapses into one.
        let minimumGap: CFTimeInterval = sound == .type ? 0.045 : sound == .cendiTalk ? 0.07 : 0.06
        if let last = lastPlayed[sound], now - last < minimumGap { return }

        if let recent, recent.sound != sound, now - recent.time < Self.interruptWindow {
            guard sound.priority > recent.sound.priority else { return }
            recent.player.setVolume(0, fadeDuration: 0.04)
        }
        if sound == .blocked { blockedAt = now }

        var gainDB = 0.0
        if let last = lastPlayed[sound], now - last < Self.repeatWindow {
            let count = (repeatCount[sound] ?? 0) + 1
            repeatCount[sound] = count
            gainDB = -min(Double(count), 6)
        } else {
            repeatCount[sound] = 0
        }
        lastPlayed[sound] = now

        guard configureSessionIfNeeded() else { return }
        let variants = voices(for: sound)
        guard !variants.isEmpty else { return }
        let index = variantIndex(for: sound, count: variants.count, requested: variant)
        lastVariant[sound] = index
        let pool = variants[index]
        let player = pool.first { !$0.isPlaying } ?? pool[0]
        player.stop()
        player.currentTime = 0
        player.volume = Float(pow(10, gainDB / 20))
        if player.play() {
            recent = (sound, now, player)
        } else {
            // The session was interrupted or the route died; rebuild on the next cue.
            players[sound] = nil
        }
    }

    private func variantIndex(for sound: AIscendSound, count: Int, requested: Int?) -> Int {
        if let requested { return min(max(requested, 0), count - 1) }
        guard count > 1 else { return 0 }
        let last = lastVariant[sound]
        if sound == .timerTick { return ((last ?? -1) + 1) % count } // tick, tock, tick…
        var next = Int.random(in: 0..<count)
        if next == last { next = (next + 1) % count } // never the same take twice in a row
        return next
    }

    private func voices(for sound: AIscendSound) -> [[AVAudioPlayer]] {
        if let existing = players[sound] { return existing }
        var created: [[AVAudioPlayer]] = []
        var number = 1
        while let url = Bundle.main.url(forResource: "aiscend_\(sound.rawValue)_\(number)", withExtension: "wav") {
            let pool = (0..<2).compactMap { _ -> AVAudioPlayer? in
                guard let player = try? AVAudioPlayer(contentsOf: url) else { return nil }
                player.prepareToPlay()
                return player
            }
            if !pool.isEmpty { created.append(pool) }
            number += 1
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
}

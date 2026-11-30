//
//  CendiPersonality.swift
//  AIscend
//
//  What makes each of Cendi's roles feel like its own character:
//  - a voice: babble blips (no words, no text-to-speech) with its own pitch,
//    pace, timbre and glide, rendered by `CendiBabble`;
//  - an idle: a small looping motion layered on the rig once an act settles
//    (the hydration coach bobs, the stylist sways, the sleep coach dozes…);
//  - a talk motion: how the head moves on each syllable.
//

import Foundation
import SwiftUI

/// One role's babble voice.
struct CendiTone: Equatable {
    /// Centre pitch in Hz.
    var pitch: Double
    /// Random pitch range per syllable, in semitones.
    var spread: Double
    /// Syllables per second.
    var rate: Double
    /// 0 = pure whistle, 1 = buzzy.
    var brightness: Double
    /// Pitch slide across each syllable, as a fraction (+ rises, − falls).
    var glide: Double = 0
    /// Wobble depth, 0...1.
    var vibrato: Double = 0

    static let cendi = CendiTone(pitch: 330, spread: 5, rate: 11, brightness: 0.35, glide: 0.06)
    static let hydration = CendiTone(pitch: 440, spread: 6, rate: 13, brightness: 0.12, glide: 0.22)
    static let nutrition = CendiTone(pitch: 262, spread: 4, rate: 9.5, brightness: 0.45)
    static let skin = CendiTone(pitch: 370, spread: 3.5, rate: 9, brightness: 0.08, glide: -0.05)
    static let sleep = CendiTone(pitch: 196, spread: 3, rate: 6.5, brightness: 0.2, glide: -0.14, vibrato: 0.2)
    static let coach = CendiTone(pitch: 349, spread: 7, rate: 12, brightness: 0.4, glide: 0.08)
    static let researcher = CendiTone(pitch: 294, spread: 2.5, rate: 14, brightness: 0.8)
    static let stylist = CendiTone(pitch: 392, spread: 9, rate: 11, brightness: 0.55, glide: 0.16)
    static let singer = CendiTone(pitch: 247, spread: 6, rate: 10, brightness: 0.5, vibrato: 0.45)
    static let trainer = CendiTone(pitch: 311, spread: 4, rate: 14, brightness: 0.6, glide: 0.1)
    /// Reviewer Cendi: slow and even, nothing bright or rushed. Taking it seriously.
    static let listener = CendiTone(pitch: 280, spread: 3, rate: 8, brightness: 0.25, glide: -0.08)
    /// Doctor Cendi: calm, clear and unhurried, like a good bedside manner.
    static let doctor = CendiTone(pitch: 300, spread: 3, rate: 10, brightness: 0.3, glide: -0.04)
}

extension CendiOutfit {
    var tone: CendiTone {
        switch self {
        case .none: .cendi
        case .water: .hydration
        case .nutrition: .nutrition
        case .skin: .skin
        case .sleep: .sleep
        case .chat: .coach
        case .peptide: .researcher
        case .style: .stylist
        case .voice: .singer
        case .fitness: .trainer
        case .feedback: .listener
        case .doctor: .doctor
        }
    }

    /// Layers this role's idle loop (`idle` 0...1, from the playback) and talk motion
    /// (`talk`, the voice's jaw level) onto a resolved rig pose. Small, additive, no timers.
    func animate(_ p: inout CendiRigPose, time t: Double, idle w: CGFloat, talk: CGFloat) {
        func wave(_ period: Double, _ offset: Double = 0) -> CGFloat { CGFloat(sin((t + offset) * 2 * .pi / period)) }
        // Every role nods a little on its syllables; the coach and singer more.
        let talkNod: CGFloat = switch self {
        case .chat, .voice: 0.55
        case .fitness: 0.45
        case .sleep: 0.2
        default: 0.35
        }
        p.headPitch += talk * talkNod
        guard w > 0 else { return }
        switch self {
        case .none:
            break
        case .water:
            // Bubbly bob, like floating.
            p.hop += w * -0.012 * max(0, wave(1.4))
            p.headRoll += w * 2 * wave(2.8)
        case .nutrition:
            // Slow, content sway.
            p.headRoll += w * 3 * wave(5)
            p.smile += w * 0.06
        case .skin:
            // Calm and gentle: a soft tilt, eyes a touch softer.
            p.headRoll += w * -3 + w * 1.2 * wave(6)
            p.squintL += w * 0.12
            p.squintR += w * 0.12
        case .sleep:
            // Heavy lids and a slow drowsy nod.
            p.lidL += w * 0.38
            p.lidR += w * 0.42
            p.headPitch += w * 0.07 * max(0, wave(4.5))
            p.headRoll += w * -5
        case .chat:
            // Leaning in, little listening nods.
            p.lean += w * 2
            p.headPitch += w * 0.06 * pow(max(0, wave(2.4)), 3)
            p.browR += w * 0.12
        case .peptide:
            // Thinking: one brow up, a half smile, glances down at the notes.
            p.browL += w * 0.18
            p.mouthSkew += w * 0.12
            p.gazeY += w * 0.25 * max(0, wave(5.5))
        case .style:
            // Confident sway and a smirk.
            p.lean += w * 2.5 * wave(2.2)
            p.mouthSkew += w * -0.18
            p.browR += w * 0.1
        case .voice:
            // Head bop on the beat.
            p.headRoll += w * 3.5 * wave(1.2)
            p.hop += w * -0.008 * max(0, wave(0.6))
        case .fitness:
            // Bouncing on his toes, ready to go, with the odd bead of effort.
            p.hop += w * -0.01 * max(0, wave(0.75))
            p.squash += w * 0.012 * max(0, wave(0.75, 0.375))
            p.browWorry += w * -0.12
            p.sweat = max(p.sweat, w * CGFloat(max(0, sin(t * 2 * .pi / 7.2))))
        case .feedback:
            // Still and attentive: a slow head tilt, taking it in.
            p.headRoll += w * 4 * wave(6)
            p.browL += w * 0.1
        case .doctor:
            // Reassuring: soft brows, a slow nod, the odd glance down at the clipboard.
            p.browWorry += w * 0.08
            p.headPitch += w * 0.05 * max(0, wave(4))
            p.gazeY += w * 0.2 * max(0, wave(6.5))
            p.smile += w * 0.05
        }
    }
}

extension AIscendMascot.Outfit {
    var tone: CendiTone {
        switch self {
        case .none: .cendi
        case .sleep: .sleep
        case .skincare: .skin
        case .training: .trainer
        }
    }
}

extension CendiSpeakingMouthShape {
    /// Repeating shapes for a silent caption reveal. The clock drives rhythm, not phonemes.
    static func speakingCycle(at time: TimeInterval) -> Self {
        let phase = max(0, time).truncatingRemainder(dividingBy: 0.6)
        return switch phase {
        case ..<0.10: .closed
        case ..<0.20, 0.46..<0.54: .narrow
        case ..<0.33: .open
        case ..<0.46: .rounded
        default: .closed
        }
    }
}

/// Turns text into Cendi babble: one pitched blip per syllable, pauses at
/// spaces and punctuation, questions rise, exclamations jump. Deterministic:
/// the same line always sounds the same.
enum CendiBabble {
    static let sampleRate = 22_050.0

    static func render(_ text: String, tone: CendiTone) -> [Float] {
        var out: [Float] = []
        var phase = 0.0
        let words = text.split(whereSeparator: \.isWhitespace)
        for word in words {
            let letters = word.lowercased().filter(\.isLetter)
            guard !letters.isEmpty else { continue }
            let count = syllables(letters)
            let question = word.hasSuffix("?")
            let exclaim = word.hasSuffix("!")
            for index in 0..<count {
                let seed = hash(letters, index)
                var semis = (Double(seed % 1000) / 1000 - 0.5) * tone.spread
                if question, index == count - 1 { semis += 4 }
                if exclaim { semis += 2 }
                let duration = (0.85 + 0.3 * Double(seed % 7) / 6) / tone.rate
                blip(into: &out, phase: &phase, frequency: tone.pitch * pow(2, semis / 12), duration: duration, tone: tone, loudness: exclaim ? 0.62 : 0.5)
            }
            let gap = switch word.last {
            case let c? where ",;:".contains(c): 0.16
            case let c? where ".!?".contains(c): 0.26
            default: 0.045
            }
            out.append(contentsOf: repeatElement(0, count: Int(gap * sampleRate)))
        }
        return out
    }

    /// Vowel groups, 1...4: long words still babble quickly.
    static func syllables(_ letters: String) -> Int {
        var count = 0
        var inVowel = false
        for c in letters {
            let vowel = "aeiouy".contains(c)
            if vowel, !inVowel { count += 1 }
            inVowel = vowel
        }
        return min(max(count, 1), 4)
    }

    /// FNV-1a, stable across launches (unlike `hashValue`).
    private static func hash(_ text: String, _ salt: Int) -> UInt64 {
        var h: UInt64 = 0xcbf29ce484222325 &+ UInt64(salt)
        for byte in text.utf8 { h = (h ^ UInt64(byte)) &* 0x100000001b3 }
        return h
    }

    private static func blip(into out: inout [Float], phase: inout Double, frequency: Double, duration: Double, tone: CendiTone, loudness: Double) {
        let frames = Int(duration * sampleRate)
        let attack = 0.012 * sampleRate
        let norm = 1 + 0.75 * tone.brightness
        out.reserveCapacity(out.count + frames)
        for i in 0..<frames {
            let progress = Double(i) / Double(frames)
            let t = Double(i) / sampleRate
            let f = frequency * (1 + tone.glide * (progress - 0.5)) * (1 + 0.03 * tone.vibrato * sin(2 * .pi * 6 * t))
            phase += 2 * .pi * f / sampleRate
            let wave = sin(phase) + tone.brightness * (0.5 * sin(2 * phase) + 0.25 * sin(3 * phase))
            let envelope = min(1, Double(i) / attack) * pow(1 - progress, 0.8)
            out.append(Float(wave / norm * envelope * loudness))
        }
    }
}

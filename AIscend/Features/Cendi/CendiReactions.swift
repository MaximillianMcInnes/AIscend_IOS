//
//  CendiReactions.swift
//  AIscend
//
//  Cendi's behaviour model. Persistent states (idle, curious, thinking) come
//  from real screen state; one-shot reactions (tap, small success, routine
//  complete, greeting, welcome back, wave) play once and settle back.
//
//  Only one reaction plays at a time. A stronger reaction replaces a weaker one
//  mid-flight, anything else is dropped. Nothing queues, so rapid taps or a
//  burst of completions can never pile up into a backlog of hops.
//
//  Every reaction is a KeyframeTimeline of poses, sampled by CendiView while it
//  plays, plus a face schedule (which expression shows when). Larger reactions
//  follow anticipation → action → settle, and the eyes move before the body.
//

import SwiftUI

/// What Cendi is doing between reactions. Driven by real state, never a timer.
enum CendiState: Equatable {
    /// Breathing, blinking, the odd weight shift.
    case idle
    /// Head tilted, leaning in, eyes up and to the side: listening or explaining.
    case curious
    /// Glancing up while a real operation is pending. Stop it when the work ends.
    case thinking
}

enum CendiReaction: String, CaseIterable, Equatable {
    case tap
    case smallSuccess
    case routineComplete
    case greeting
    case welcomeBack
    case wave
    /// Two slow nods with a warm smile: "you've got this", for a next step or a fresh start.
    case encourage
    /// A few bouncy chuckles with squeezed eyes: something genuinely funny or delightful.
    case laugh
    /// Eyes pop, a startled stretch up and settle: a surprising (good) result.
    case gasp
    /// Two quick nods: "got it", "yes".
    case nod
    /// A playful side-to-side "nope" with deadpan eyes. Never at the user's own result.
    case headShake
    /// Puff up and flex the arm, tremble, then proud: a workout or Health milestone.
    case flex
    /// Sag for a beat, then spring back up determined: a missed day or a restart.
    case bounceBack
    /// Crouch, a big jump with the arm pumping, sparkles: a streak or record moment.
    case cheer

    /// Higher wins. Equal or lower reactions are dropped while one is playing.
    var priority: Int {
        switch self {
        case .tap: 1
        case .greeting, .welcomeBack, .wave, .encourage, .laugh, .gasp, .nod, .headShake, .bounceBack: 2
        case .smallSuccess, .flex, .cheer: 3
        case .routineComplete: 4
        }
    }

    /// How many subtly different takes exist; they rotate so repeats don't feel canned.
    var variantCount: Int {
        switch self {
        case .tap, .smallSuccess: 3
        default: 1
        }
    }

    func timeline(variant: Int) -> KeyframeTimeline<CendiPose> {
        switch self {
        case .tap: CendiPose.tap(variant: variant)
        case .smallSuccess: CendiPose.smallSuccess(variant: variant)
        case .routineComplete: CendiPose.routineComplete
        case .greeting: CendiPose.greeting
        case .welcomeBack: CendiPose.welcomeBack
        case .wave: CendiPose.wave
        case .encourage: CendiPose.encourage
        case .laugh: CendiPose.laugh
        case .gasp: CendiPose.gasp
        case .nod: CendiPose.nod
        case .headShake: CendiPose.headShake
        case .flex: CendiPose.flex
        case .bounceBack: CendiPose.bounceBack
        case .cheer: CendiPose.cheer
        }
    }

    var duration: TimeInterval {
        timeline(variant: 0).duration
    }

    /// The expression at `time` seconds in. `base` is the resting face it returns to.
    func face(at time: TimeInterval, base: AIscendMascot.Mood) -> AIscendMascot.Mood {
        switch self {
        case .tap:
            if time < 0.14 { return .surprised }
            if time < 0.34 { return .celebrating }
            return base
        case .smallSuccess:
            if time < 0.06 { return base }
            if time < 0.38 { return .celebrating }
            return .proud
        case .routineComplete:
            if time < 0.2 { return .proud }
            if time < 0.6 { return .celebrating }
            if time < 0.96 { return .dizzy }
            return .proud
        case .greeting:
            if time < 0.16 { return base == .celebrating ? .happy : base }
            if time < 0.82 { return .proud }
            return base
        case .welcomeBack:
            if time < 0.3 { return .happy }
            if time < 1.05 { return .proud }
            return base
        case .wave:
            return .celebrating
        case .encourage:
            if time < 0.12 { return base }
            if time < 0.95 { return .proud }
            return base
        case .laugh:
            if time < 0.06 { return .happy }
            if time < 1.05 { return .laughing }
            return base
        case .gasp:
            if time < 0.75 { return .surprised }
            return base
        case .nod:
            if time < 0.08 { return base }
            if time < 0.7 { return .proud }
            return base
        case .headShake:
            if time < 0.06 { return base }
            if time < 0.8 { return .unimpressed }
            return base
        case .flex:
            if time < 0.75 { return .determined }
            if time < 1.25 { return .proud }
            return base
        case .bounceBack:
            if time < 0.6 { return .sheepish }
            if time < 1.15 { return .determined }
            return .proud
        case .cheer:
            if time < 0.25 { return .excited }
            if time < 0.95 { return .celebrating }
            return base
        }
    }

    /// The one face that sums the reaction up. Reduce Motion shows this instead of movement.
    var keyFace: AIscendMascot.Mood {
        switch self {
        case .tap, .routineComplete, .wave: .celebrating
        case .smallSuccess, .greeting, .welcomeBack, .encourage, .nod: .proud
        case .laugh: .laughing
        case .gasp: .surprised
        case .headShake: .unimpressed
        case .flex, .bounceBack: .determined
        case .cheer: .excited
        }
    }

    /// Reduce Motion holds the key face this long, then fades back.
    var reducedMotionHold: TimeInterval {
        switch self {
        case .tap: 0.5
        case .smallSuccess: 0.8
        case .nod: 0.6
        case .gasp, .headShake: 0.8
        case .greeting, .welcomeBack, .encourage, .laugh: 1.0
        case .flex, .bounceBack, .cheer: 1.2
        case .routineComplete, .wave: 1.4
        }
    }
}

/// A request from a screen for Cendi to react. The id makes each real event
/// distinct, so a re-render or reopened screen never replays an old one.
struct CendiEvent: Equatable {
    let id: String
    let reaction: CendiReaction

    init(_ reaction: CendiReaction, id: String = UUID().uuidString) {
        self.reaction = reaction
        self.id = id
    }
}

/// Decides which reaction is playing. Pure value logic so it can be unit tested.
struct CendiReactionArbiter: Equatable {
    struct Active: Equatable {
        let reaction: CendiReaction
        let variant: Int
        let startedAt: Date
        let token: Int

        func endsAt(reduceMotion: Bool) -> Date {
            startedAt.addingTimeInterval(reduceMotion ? reaction.reducedMotionHold : reaction.duration)
        }
    }

    private(set) var active: Active?
    private var variantCursor: [CendiReaction: Int] = [:]
    private var nextToken = 0

    /// Starts `reaction` if nothing is playing or it outranks what is. Returns the
    /// new active reaction, or nil if it was dropped.
    @discardableResult
    mutating func request(_ reaction: CendiReaction, at now: Date, reduceMotion: Bool = false) -> Active? {
        if let active, now < active.endsAt(reduceMotion: reduceMotion), reaction.priority <= active.reaction.priority {
            return nil
        }
        let cursor = variantCursor[reaction, default: 0]
        variantCursor[reaction] = cursor + 1
        nextToken += 1
        let started = Active(
            reaction: reaction,
            variant: cursor % reaction.variantCount,
            startedAt: now,
            token: nextToken
        )
        active = started
        return started
    }

    /// Clears the reaction, but only if it is still the one that asked (a newer one may have replaced it).
    mutating func finish(token: Int) {
        guard active?.token == token else { return }
        active = nil
    }

    mutating func cancel() {
        active = nil
    }
}

/// Body transform plus eye direction for one frame. Rest is the identity.
struct CendiPose: Equatable {
    /// Vertical scale, anchored at the bottom. Horizontal scale compensates to keep volume.
    var squash: CGFloat = 1
    /// Vertical offset as a fraction of Cendi's size. Negative is up.
    var hop: CGFloat = 0
    /// Degrees, pivoting at the bottom.
    var tilt: Double = 0
    /// Horizontal offset as a fraction of size, for stumbles and weight shifts.
    var shift: CGFloat = 0
    /// Where the eyes look (-1...1) and how strongly that overrides the idle glance.
    var gazeX: CGFloat = 0
    var gazeY: CGFloat = 0
    var gazeWeight: CGFloat = 0
    /// 1 is normal; above 1 the eyes widen, as when Cendi notices you.
    var eyeOpen: CGFloat = 1
    /// 0...1 twinkling sparkles around the halo.
    var sparkle: CGFloat = 0
    // The greeting arm. Tucked behind the face at rest.
    var armAngle: Double = 150
    var handFlick: Double = 0
    var armScale: CGFloat = 0.5
    var armOpacity: Double = 0
    var ticksOpacity: Double = 0

    static let rest = CendiPose()

    var horizontalScale: CGFloat { 1 + (1 - squash) * 0.8 }
}

// MARK: - Timelines

extension CendiPose {
    /// Tap, ~0.38s: a startled widening of the eyes, a soft squish, an amused grin.
    static func tap(variant: Int) -> KeyframeTimeline<CendiPose> {
        let lean: Double = variant == 1 ? 7 : -7
        let isBoing = variant == 2
        return KeyframeTimeline(initialValue: CendiPose()) {
            KeyframeTrack(\.squash) {
                CubicKeyframe(0.84, duration: 0.07)
                SpringKeyframe(isBoing ? 1.1 : 1.05, duration: 0.11)
                CubicKeyframe(1, duration: 0.2)
            }
            KeyframeTrack(\.hop) {
                LinearKeyframe(0, duration: 0.07)
                CubicKeyframe(isBoing ? -0.05 : -0.03, duration: 0.1)
                CubicKeyframe(0, duration: 0.21)
            }
            KeyframeTrack(\.tilt) {
                CubicKeyframe(isBoing ? 0 : lean, duration: 0.12)
                CubicKeyframe(isBoing ? 0 : -lean * 0.4, duration: 0.12)
                CubicKeyframe(0, duration: 0.14)
            }
            KeyframeTrack(\.eyeOpen) {
                CubicKeyframe(1.2, duration: 0.05)
                LinearKeyframe(1.2, duration: 0.07)
                CubicKeyframe(1, duration: 0.12)
                LinearKeyframe(1, duration: 0.14)
            }
            KeyframeTrack(\.gazeWeight) {
                CubicKeyframe(1, duration: 0.04)
                LinearKeyframe(1, duration: 0.2)
                CubicKeyframe(0, duration: 0.14)
            }
        }
    }

    /// Small success, ~0.6s: crouch, a quick hop, a satisfied smile.
    static func smallSuccess(variant: Int) -> KeyframeTimeline<CendiPose> {
        KeyframeTimeline(initialValue: CendiPose()) {
            KeyframeTrack(\.squash) {
                CubicKeyframe(0.88, duration: 0.08)
                SpringKeyframe(1.07, duration: 0.14)
                CubicKeyframe(0.94, duration: 0.12)
                CubicKeyframe(1, duration: 0.28)
            }
            KeyframeTrack(\.hop) {
                LinearKeyframe(0, duration: 0.08)
                if variant == 2 {
                    // Two little nods instead of one hop.
                    CubicKeyframe(-0.05, duration: 0.1)
                    CubicKeyframe(0, duration: 0.1)
                    CubicKeyframe(-0.03, duration: 0.1)
                    CubicKeyframe(0, duration: 0.24)
                } else {
                    CubicKeyframe(-0.075, duration: 0.14)
                    CubicKeyframe(0, duration: 0.4)
                }
            }
            KeyframeTrack(\.tilt) {
                if variant == 1 {
                    LinearKeyframe(0, duration: 0.1)
                    CubicKeyframe(-5, duration: 0.12)
                    CubicKeyframe(4, duration: 0.14)
                    CubicKeyframe(0, duration: 0.26)
                } else {
                    LinearKeyframe(0, duration: 0.62)
                }
            }
            KeyframeTrack(\.gazeY) {
                // Eyes go up first, the body follows.
                CubicKeyframe(-0.5, duration: 0.06)
                LinearKeyframe(-0.5, duration: 0.3)
                CubicKeyframe(-0.2, duration: 0.26)
            }
            KeyframeTrack(\.gazeWeight) {
                CubicKeyframe(1, duration: 0.06)
                LinearKeyframe(1, duration: 0.4)
                CubicKeyframe(0, duration: 0.16)
            }
            KeyframeTrack(\.sparkle) {
                LinearKeyframe(0, duration: 0.12)
                CubicKeyframe(0.45, duration: 0.14)
                CubicKeyframe(0, duration: 0.36)
            }
        }
    }

    /// Routine complete, ~1.35s: wind up, an overexcited leap and spin, a clumsy
    /// landing with a wobble, then chin up, proudly composed.
    static let routineComplete = KeyframeTimeline(initialValue: CendiPose()) {
        KeyframeTrack(\.squash) {
            CubicKeyframe(0.8, duration: 0.2)
            SpringKeyframe(1.14, duration: 0.12)
            CubicKeyframe(1.04, duration: 0.22)
            CubicKeyframe(0.78, duration: 0.08)
            SpringKeyframe(1.05, duration: 0.14)
            CubicKeyframe(0.98, duration: 0.16)
            CubicKeyframe(1, duration: 0.43)
        }
        KeyframeTrack(\.hop) {
            LinearKeyframe(0, duration: 0.2)
            CubicKeyframe(-0.24, duration: 0.2)
            CubicKeyframe(-0.2, duration: 0.08)
            CubicKeyframe(0, duration: 0.12)
            LinearKeyframe(0, duration: 0.75)
        }
        KeyframeTrack(\.tilt) {
            CubicKeyframe(-3, duration: 0.2)
            CubicKeyframe(-12, duration: 0.14)
            CubicKeyframe(10, duration: 0.18)
            CubicKeyframe(7, duration: 0.08)
            CubicKeyframe(-5, duration: 0.12)
            CubicKeyframe(3.5, duration: 0.12)
            CubicKeyframe(-1.5, duration: 0.12)
            CubicKeyframe(0, duration: 0.39)
        }
        KeyframeTrack(\.shift) {
            LinearKeyframe(0, duration: 0.5)
            CubicKeyframe(0.045, duration: 0.1)
            CubicKeyframe(0.02, duration: 0.2)
            CubicKeyframe(0, duration: 0.55)
        }
        KeyframeTrack(\.gazeY) {
            CubicKeyframe(0.6, duration: 0.12)
            LinearKeyframe(0.6, duration: 0.08)
            CubicKeyframe(-0.6, duration: 0.12)
            LinearKeyframe(-0.6, duration: 0.6)
            CubicKeyframe(-0.4, duration: 0.2)
            LinearKeyframe(-0.4, duration: 0.23)
        }
        KeyframeTrack(\.gazeWeight) {
            CubicKeyframe(1, duration: 0.1)
            LinearKeyframe(1, duration: 1.05)
            CubicKeyframe(0, duration: 0.2)
        }
        KeyframeTrack(\.sparkle) {
            LinearKeyframe(0, duration: 0.24)
            CubicKeyframe(1, duration: 0.2)
            LinearKeyframe(1, duration: 0.5)
            CubicKeyframe(0, duration: 0.41)
        }
    }

    /// Greeting, ~0.9s: the eyes find you first, then the body perks up.
    static let greeting = KeyframeTimeline(initialValue: CendiPose()) {
        KeyframeTrack(\.gazeWeight) {
            CubicKeyframe(1, duration: 0.1)
            LinearKeyframe(1, duration: 0.6)
            CubicKeyframe(0, duration: 0.2)
        }
        KeyframeTrack(\.eyeOpen) {
            CubicKeyframe(1.16, duration: 0.12)
            CubicKeyframe(1, duration: 0.28)
            LinearKeyframe(1, duration: 0.5)
        }
        KeyframeTrack(\.squash) {
            LinearKeyframe(1, duration: 0.12)
            CubicKeyframe(1.06, duration: 0.14)
            CubicKeyframe(1, duration: 0.64)
        }
        KeyframeTrack(\.hop) {
            LinearKeyframe(0, duration: 0.12)
            CubicKeyframe(-0.035, duration: 0.14)
            CubicKeyframe(0, duration: 0.64)
        }
    }

    /// Welcome back, ~1.2s: looks up at you, a warm head tilt, no fuss.
    static let welcomeBack = KeyframeTimeline(initialValue: CendiPose()) {
        KeyframeTrack(\.gazeWeight) {
            CubicKeyframe(1, duration: 0.15)
            LinearKeyframe(1, duration: 0.8)
            CubicKeyframe(0, duration: 0.25)
        }
        KeyframeTrack(\.eyeOpen) {
            CubicKeyframe(1.1, duration: 0.18)
            CubicKeyframe(1, duration: 0.4)
            LinearKeyframe(1, duration: 0.62)
        }
        KeyframeTrack(\.tilt) {
            LinearKeyframe(0, duration: 0.2)
            CubicKeyframe(5, duration: 0.3)
            LinearKeyframe(5, duration: 0.3)
            CubicKeyframe(0, duration: 0.4)
        }
        KeyframeTrack(\.hop) {
            LinearKeyframe(0, duration: 0.2)
            CubicKeyframe(-0.015, duration: 0.2)
            CubicKeyframe(0, duration: 0.8)
        }
    }

    /// Encourage, ~1.1s: eyes find you, then two slow nods.
    static let encourage = KeyframeTimeline(initialValue: CendiPose()) {
        KeyframeTrack(\.gazeWeight) {
            CubicKeyframe(1, duration: 0.12)
            LinearKeyframe(1, duration: 0.78)
            CubicKeyframe(0, duration: 0.2)
        }
        KeyframeTrack(\.hop) {
            LinearKeyframe(0, duration: 0.12)
            CubicKeyframe(0.02, duration: 0.16)
            CubicKeyframe(-0.015, duration: 0.16)
            CubicKeyframe(0.02, duration: 0.16)
            CubicKeyframe(0, duration: 0.5)
        }
        KeyframeTrack(\.squash) {
            LinearKeyframe(1, duration: 0.12)
            CubicKeyframe(0.95, duration: 0.16)
            CubicKeyframe(1.02, duration: 0.16)
            CubicKeyframe(0.96, duration: 0.16)
            CubicKeyframe(1, duration: 0.5)
        }
        KeyframeTrack(\.tilt) {
            LinearKeyframe(0, duration: 0.12)
            CubicKeyframe(3, duration: 0.32)
            LinearKeyframe(3, duration: 0.3)
            CubicKeyframe(0, duration: 0.36)
        }
    }

    /// The hello wave: the arm rises from behind the face with a bouncy overshoot,
    /// waves while the hand lags behind, then tucks away. The body leans into it.
    static let wave = KeyframeTimeline(initialValue: CendiPose()) {
        KeyframeTrack(\.armAngle) {
            LinearKeyframe(150, duration: 0.08)
            SpringKeyframe(16, duration: 0.34, spring: .bouncy(duration: 0.34, extraBounce: 0.15))
            CubicKeyframe(46, duration: 0.19)
            CubicKeyframe(4, duration: 0.21)
            CubicKeyframe(42, duration: 0.19)
            CubicKeyframe(10, duration: 0.21)
            CubicKeyframe(30, duration: 0.18)
            CubicKeyframe(20, duration: 0.16)
            LinearKeyframe(20, duration: 0.18)
            CubicKeyframe(150, duration: 0.46)
        }
        KeyframeTrack(\.handFlick) {
            LinearKeyframe(0, duration: 0.42)
            CubicKeyframe(-16, duration: 0.19)
            CubicKeyframe(16, duration: 0.21)
            CubicKeyframe(-14, duration: 0.19)
            CubicKeyframe(12, duration: 0.21)
            CubicKeyframe(-6, duration: 0.18)
            CubicKeyframe(0, duration: 0.2)
        }
        KeyframeTrack(\.armScale) {
            LinearKeyframe(0.5, duration: 0.08)
            SpringKeyframe(1, duration: 0.3, spring: .bouncy)
            LinearKeyframe(1, duration: 1.4)
            CubicKeyframe(0.6, duration: 0.42)
        }
        KeyframeTrack(\.armOpacity) {
            LinearKeyframe(0, duration: 0.08)
            CubicKeyframe(1, duration: 0.12)
            LinearKeyframe(1, duration: 1.66)
            CubicKeyframe(0, duration: 0.3)
        }
        KeyframeTrack(\.squash) {
            CubicKeyframe(0.9, duration: 0.1)
            SpringKeyframe(1.07, duration: 0.16)
            CubicKeyframe(1, duration: 0.5)
        }
        KeyframeTrack(\.hop) {
            LinearKeyframe(0, duration: 0.1)
            CubicKeyframe(-0.08, duration: 0.17)
            CubicKeyframe(0, duration: 0.5)
        }
        KeyframeTrack(\.tilt) {
            // Leans into the wave. CendiView mirrors tilt for the leading arm, so negative here.
            LinearKeyframe(0, duration: 0.12)
            SpringKeyframe(-6, duration: 0.3)
            CubicKeyframe(-3, duration: 0.4)
            CubicKeyframe(-6, duration: 0.4)
            CubicKeyframe(-3, duration: 0.36)
            CubicKeyframe(0, duration: 0.62)
        }
        KeyframeTrack(\.ticksOpacity) {
            LinearKeyframe(0, duration: 0.4)
            CubicKeyframe(1, duration: 0.18)
            LinearKeyframe(1, duration: 1.0)
            CubicKeyframe(0, duration: 0.3)
        }
    }

    /// Laugh, ~1.2s: eyes up, a few chuckle bounces that shrink, a little sway.
    static let laugh = KeyframeTimeline(initialValue: CendiPose()) {
        KeyframeTrack(\.gazeY) {
            CubicKeyframe(-0.35, duration: 0.08)
            LinearKeyframe(-0.35, duration: 0.9)
            CubicKeyframe(0, duration: 0.22)
        }
        KeyframeTrack(\.gazeWeight) {
            CubicKeyframe(1, duration: 0.08)
            LinearKeyframe(1, duration: 0.9)
            CubicKeyframe(0, duration: 0.22)
        }
        KeyframeTrack(\.squash) {
            CubicKeyframe(0.94, duration: 0.1)
            CubicKeyframe(1.04, duration: 0.12)
            CubicKeyframe(0.95, duration: 0.12)
            CubicKeyframe(1.03, duration: 0.12)
            CubicKeyframe(0.96, duration: 0.12)
            CubicKeyframe(1.02, duration: 0.12)
            CubicKeyframe(1, duration: 0.5)
        }
        KeyframeTrack(\.hop) {
            LinearKeyframe(0, duration: 0.1)
            CubicKeyframe(-0.03, duration: 0.12)
            CubicKeyframe(0, duration: 0.12)
            CubicKeyframe(-0.022, duration: 0.12)
            CubicKeyframe(0, duration: 0.12)
            CubicKeyframe(-0.012, duration: 0.12)
            CubicKeyframe(0, duration: 0.5)
        }
        KeyframeTrack(\.tilt) {
            CubicKeyframe(-4, duration: 0.3)
            CubicKeyframe(4, duration: 0.35)
            CubicKeyframe(-2, duration: 0.3)
            CubicKeyframe(0, duration: 0.25)
        }
    }

    /// Gasp, ~0.9s: the eyes pop first, then a quick stretch up and a lean back.
    static let gasp = KeyframeTimeline(initialValue: CendiPose()) {
        KeyframeTrack(\.eyeOpen) {
            CubicKeyframe(1.3, duration: 0.06)
            LinearKeyframe(1.3, duration: 0.5)
            CubicKeyframe(1, duration: 0.3)
        }
        KeyframeTrack(\.gazeWeight) {
            CubicKeyframe(1, duration: 0.05)
            LinearKeyframe(1, duration: 0.55)
            CubicKeyframe(0, duration: 0.26)
        }
        KeyframeTrack(\.squash) {
            LinearKeyframe(1, duration: 0.05)
            CubicKeyframe(0.93, duration: 0.06)
            SpringKeyframe(1.09, duration: 0.14)
            CubicKeyframe(1, duration: 0.61)
        }
        KeyframeTrack(\.hop) {
            LinearKeyframe(0, duration: 0.11)
            CubicKeyframe(-0.05, duration: 0.14)
            CubicKeyframe(0, duration: 0.61)
        }
        KeyframeTrack(\.tilt) {
            LinearKeyframe(0, duration: 0.1)
            CubicKeyframe(-4, duration: 0.18)
            LinearKeyframe(-4, duration: 0.3)
            CubicKeyframe(0, duration: 0.28)
        }
    }

    /// Nod, ~0.75s: eyes on you, two quick dips.
    static let nod = KeyframeTimeline(initialValue: CendiPose()) {
        KeyframeTrack(\.gazeWeight) {
            CubicKeyframe(1, duration: 0.08)
            LinearKeyframe(1, duration: 0.5)
            CubicKeyframe(0, duration: 0.18)
        }
        KeyframeTrack(\.hop) {
            LinearKeyframe(0, duration: 0.08)
            CubicKeyframe(0.025, duration: 0.12)
            CubicKeyframe(-0.01, duration: 0.12)
            CubicKeyframe(0.022, duration: 0.12)
            CubicKeyframe(0, duration: 0.32)
        }
        KeyframeTrack(\.squash) {
            LinearKeyframe(1, duration: 0.08)
            CubicKeyframe(0.95, duration: 0.12)
            CubicKeyframe(1.02, duration: 0.12)
            CubicKeyframe(0.96, duration: 0.12)
            CubicKeyframe(1, duration: 0.32)
        }
    }

    /// Head shake, ~0.85s: the eyes go first each way, the body follows and the swings shrink.
    static let headShake = KeyframeTimeline(initialValue: CendiPose()) {
        KeyframeTrack(\.gazeX) {
            CubicKeyframe(-0.6, duration: 0.06)
            CubicKeyframe(0.6, duration: 0.14)
            CubicKeyframe(-0.45, duration: 0.14)
            CubicKeyframe(0.3, duration: 0.14)
            CubicKeyframe(0, duration: 0.37)
        }
        KeyframeTrack(\.gazeWeight) {
            CubicKeyframe(1, duration: 0.05)
            LinearKeyframe(1, duration: 0.6)
            CubicKeyframe(0, duration: 0.2)
        }
        KeyframeTrack(\.shift) {
            LinearKeyframe(0, duration: 0.06)
            CubicKeyframe(-0.028, duration: 0.12)
            CubicKeyframe(0.026, duration: 0.14)
            CubicKeyframe(-0.016, duration: 0.14)
            CubicKeyframe(0.008, duration: 0.14)
            CubicKeyframe(0, duration: 0.25)
        }
        KeyframeTrack(\.tilt) {
            LinearKeyframe(0, duration: 0.06)
            CubicKeyframe(-3, duration: 0.12)
            CubicKeyframe(3, duration: 0.14)
            CubicKeyframe(-2, duration: 0.14)
            CubicKeyframe(1, duration: 0.14)
            CubicKeyframe(0, duration: 0.25)
        }
    }

    /// Flex, ~1.35s: a crouch, the arm pops up and holds while Cendi puffs up and
    /// trembles with effort, sparkles, then relaxes proudly.
    static let flex = KeyframeTimeline(initialValue: CendiPose()) {
        KeyframeTrack(\.squash) {
            CubicKeyframe(0.9, duration: 0.14)
            SpringKeyframe(1.08, duration: 0.18)
            LinearKeyframe(1.07, duration: 0.5)
            CubicKeyframe(1, duration: 0.53)
        }
        KeyframeTrack(\.armAngle) {
            LinearKeyframe(150, duration: 0.1)
            SpringKeyframe(62, duration: 0.24, spring: .bouncy(duration: 0.24, extraBounce: 0.1))
            LinearKeyframe(62, duration: 0.6)
            CubicKeyframe(150, duration: 0.41)
        }
        KeyframeTrack(\.handFlick) {
            LinearKeyframe(0, duration: 0.2)
            CubicKeyframe(-30, duration: 0.14)
            LinearKeyframe(-30, duration: 0.6)
            CubicKeyframe(0, duration: 0.41)
        }
        KeyframeTrack(\.armScale) {
            LinearKeyframe(0.5, duration: 0.1)
            SpringKeyframe(0.9, duration: 0.24, spring: .bouncy)
            LinearKeyframe(0.9, duration: 0.6)
            CubicKeyframe(0.6, duration: 0.41)
        }
        KeyframeTrack(\.armOpacity) {
            LinearKeyframe(0, duration: 0.1)
            CubicKeyframe(1, duration: 0.1)
            LinearKeyframe(1, duration: 0.84)
            CubicKeyframe(0, duration: 0.31)
        }
        KeyframeTrack(\.shift) {
            LinearKeyframe(0, duration: 0.36)
            CubicKeyframe(0.006, duration: 0.06)
            CubicKeyframe(-0.006, duration: 0.06)
            CubicKeyframe(0.006, duration: 0.06)
            CubicKeyframe(-0.005, duration: 0.06)
            CubicKeyframe(0.004, duration: 0.06)
            CubicKeyframe(-0.003, duration: 0.06)
            CubicKeyframe(0, duration: 0.63)
        }
        KeyframeTrack(\.sparkle) {
            LinearKeyframe(0, duration: 0.3)
            CubicKeyframe(0.6, duration: 0.2)
            LinearKeyframe(0.6, duration: 0.3)
            CubicKeyframe(0, duration: 0.55)
        }
    }

    /// Bounce back, ~1.6s: eyes drop and the body sags, a beat, then the eyes come up
    /// first and Cendi springs up. Never ends low.
    static let bounceBack = KeyframeTimeline(initialValue: CendiPose()) {
        KeyframeTrack(\.gazeY) {
            CubicKeyframe(0.6, duration: 0.15)
            LinearKeyframe(0.6, duration: 0.4)
            CubicKeyframe(-0.45, duration: 0.12)
            LinearKeyframe(-0.45, duration: 0.6)
            CubicKeyframe(0, duration: 0.33)
        }
        KeyframeTrack(\.gazeWeight) {
            CubicKeyframe(1, duration: 0.1)
            LinearKeyframe(1, duration: 1.2)
            CubicKeyframe(0, duration: 0.3)
        }
        KeyframeTrack(\.squash) {
            CubicKeyframe(0.9, duration: 0.3)
            LinearKeyframe(0.9, duration: 0.32)
            SpringKeyframe(1.08, duration: 0.18)
            CubicKeyframe(0.96, duration: 0.16)
            CubicKeyframe(1, duration: 0.64)
        }
        KeyframeTrack(\.hop) {
            CubicKeyframe(0.02, duration: 0.3)
            LinearKeyframe(0.02, duration: 0.32)
            CubicKeyframe(-0.08, duration: 0.2)
            CubicKeyframe(0, duration: 0.2)
            LinearKeyframe(0, duration: 0.58)
        }
        KeyframeTrack(\.tilt) {
            CubicKeyframe(-5, duration: 0.3)
            LinearKeyframe(-5, duration: 0.32)
            CubicKeyframe(3, duration: 0.2)
            CubicKeyframe(0, duration: 0.78)
        }
        KeyframeTrack(\.sparkle) {
            LinearKeyframe(0, duration: 0.7)
            CubicKeyframe(0.45, duration: 0.2)
            CubicKeyframe(0, duration: 0.7)
        }
    }

    /// Cheer, ~1.25s: crouch, a big jump with the arm pumping, a squashy landing, sparkles.
    static let cheer = KeyframeTimeline(initialValue: CendiPose()) {
        KeyframeTrack(\.squash) {
            CubicKeyframe(0.84, duration: 0.18)
            SpringKeyframe(1.1, duration: 0.12)
            CubicKeyframe(1.02, duration: 0.24)
            CubicKeyframe(0.86, duration: 0.08)
            SpringKeyframe(1.04, duration: 0.14)
            CubicKeyframe(1, duration: 0.49)
        }
        KeyframeTrack(\.hop) {
            LinearKeyframe(0, duration: 0.18)
            CubicKeyframe(-0.2, duration: 0.2)
            CubicKeyframe(-0.17, duration: 0.08)
            CubicKeyframe(0, duration: 0.16)
            LinearKeyframe(0, duration: 0.63)
        }
        KeyframeTrack(\.gazeY) {
            CubicKeyframe(-0.5, duration: 0.1)
            LinearKeyframe(-0.5, duration: 0.7)
            CubicKeyframe(0, duration: 0.45)
        }
        KeyframeTrack(\.gazeWeight) {
            CubicKeyframe(1, duration: 0.1)
            LinearKeyframe(1, duration: 0.85)
            CubicKeyframe(0, duration: 0.3)
        }
        KeyframeTrack(\.armAngle) {
            LinearKeyframe(150, duration: 0.12)
            SpringKeyframe(24, duration: 0.24, spring: .bouncy(duration: 0.24, extraBounce: 0.15))
            CubicKeyframe(44, duration: 0.14)
            CubicKeyframe(20, duration: 0.14)
            CubicKeyframe(40, duration: 0.14)
            CubicKeyframe(150, duration: 0.47)
        }
        KeyframeTrack(\.armScale) {
            LinearKeyframe(0.5, duration: 0.12)
            SpringKeyframe(1, duration: 0.24, spring: .bouncy)
            LinearKeyframe(1, duration: 0.42)
            CubicKeyframe(0.6, duration: 0.47)
        }
        KeyframeTrack(\.armOpacity) {
            LinearKeyframe(0, duration: 0.12)
            CubicKeyframe(1, duration: 0.1)
            LinearKeyframe(1, duration: 0.7)
            CubicKeyframe(0, duration: 0.33)
        }
        KeyframeTrack(\.sparkle) {
            LinearKeyframe(0, duration: 0.2)
            CubicKeyframe(1, duration: 0.2)
            LinearKeyframe(1, duration: 0.4)
            CubicKeyframe(0, duration: 0.45)
        }
    }
}

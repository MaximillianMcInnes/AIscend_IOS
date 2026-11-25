import SwiftUI

/// A screen owns its activity. Gestures are transient and never queue.
enum CendiActivity: Equatable {
    case idle, attentive, waiting, listening, processing, speaking, asking, celebrating
    case sleepy, asleep, waking, interrupted, paused, completion, failure, confused

    func expression(base: CendiExpression) -> CendiExpression {
        switch self {
        case .idle, .speaking, .paused, .interrupted: base
        case .attentive, .waking: .attention
        case .waiting, .listening: .listening
        case .processing: .thoughtfulness
        case .asking: .curiosity
        case .celebrating: .excited
        case .completion: .proud
        case .failure: .reassurance
        case .sleepy: .sleepy
        case .asleep: .asleep
        case .confused: .confused
        }
    }
}

/// One value per displayed character. All deadlines use monotonic seconds.
struct CendiBehavior {
    struct Gesture {
        let token: UUID
        let priority: Int
        let keyFace: CendiExpression
        let deadline: Double
    }

    private(set) var activity: CendiActivity = .idle
    private(set) var activityToken = UUID()
    private(set) var gesture: Gesture?
    private(set) var playback: CendiRigPlayback?

    /// A new request, even for the same activity, invalidates earlier callbacks.
    @discardableResult
    mutating func begin(_ next: CendiActivity, base: CendiExpression, at now: Double, reduced: Bool = false) -> UUID {
        activityToken = UUID()
        activity = next
        gesture = nil
        switch next {
        case .celebrating:
            request(CendiCue(reaction: .routineComplete, then: .proud), base: base, at: now, reduced: reduced)
        case .waking:
            request(CendiCue(.wake), base: base, at: now, reduced: reduced)
        default:
            transition(to: CendiAct.settle(next.expression(base: base)).performance, base: base, at: now)
        }
        return activityToken
    }

    @discardableResult
    mutating func finishActivity(_ token: UUID, into next: CendiActivity, base: CendiExpression, at now: Double) -> Bool {
        guard token == activityToken else { return false }
        begin(next, base: base, at: now)
        return true
    }

    /// A script can direct the next beat explicitly. An incoming reaction must outrank
    /// the current beat until its deadline. No deferred side effects on rejection.
    @discardableResult
    mutating func request(_ cue: CendiCue, base: CendiExpression, at now: Double, reduced: Bool) -> Bool {
        guard activity != .paused, activity != .interrupted else { return false }
        if let reaction = cue.reaction, let gesture, now < gesture.deadline,
           reaction.priority <= gesture.priority { return false }
        let perf = cue.performance
        let priority: Int
        switch cue.act {
        case .celebrate, .jumpCelebrate: priority = cue.reaction?.priority ?? CendiReaction.routineComplete.priority
        case .settle: priority = 0
        default: priority = cue.reaction?.priority ?? 2
        }
        gesture = Gesture(token: UUID(), priority: priority,
                          keyFace: cue.reaction?.keyFace.rigExpression ?? perf.settle,
                          deadline: now + (reduced ? cue.reaction?.reducedMotionHold ?? perf.duration : perf.duration))
        transition(to: perf, base: base, at: now)
        return true
    }

    mutating func finishGesture(_ token: UUID) {
        guard gesture?.token == token else { return }
        gesture = nil
        // The existing performance continues its settle tail. No new clip or second timer.
        switch activity {
        case .waking:
            activity = .attentive
            activityToken = UUID()
        case .celebrating:
            activity = .completion
            activityToken = UUID()
        default:
            break
        }
    }

    /// Screen mood may change on the same update as a milestone. Let the gesture land.
    mutating func updateBase(_ expression: CendiExpression, at now: Double) {
        if gesture != nil {
            playback?.performance.settle = expression
        } else {
            transition(to: CendiAct.settle(expression).performance, base: expression, at: now)
        }
    }

    func still(base: CendiExpression) -> CendiExpression {
        gesture?.keyFace ?? playback?.performance.settle ?? activity.expression(base: base)
    }

    private mutating func transition(to perf: CendiPerformance, base: CendiExpression, at now: Double) {
        let start = perf.from ?? playback?.basePose(at: now) ?? base.pose
        playback = CendiRigPlayback(performance: perf, startTime: now, start: start)
    }
}

/// A dated cue lets historical head-follow samples see the previous target.
struct CendiGazeTarget {
    var previous: CGPoint?
    var point: CGPoint?
    var changedAt: Double

    func apply(to pose: inout CendiRigPose, at time: Double, weight: CGFloat) {
        let u = CGFloat(CendiEase.out.apply((time - changedAt) / 0.14))
        let natural = CGPoint(x: pose.gazeX, y: pose.gazeY)
        let from = previous ?? natural
        let to = point ?? natural
        let x = from.x + (to.x - from.x) * u
        let y = from.y + (to.y - from.y) * u
        pose.gazeX += (min(max(x, -1), 1) - pose.gazeX) * weight * 0.9
        pose.gazeY += (min(max(y, -1), 1) - pose.gazeY) * weight * 0.9
    }
}

/// Stylized caption/babble articulation. Nil input leaves the authored mouth alone.
enum CendiSpeakingMouthShape {
    case closed, narrow, open, rounded

    func apply(to pose: inout CendiRigPose) {
        switch self {
        case .closed: (pose.mouthOpen, pose.mouthWidth) = (0, 1)
        case .narrow: (pose.mouthOpen, pose.mouthWidth) = (0.10, 0.9)
        case .open: (pose.mouthOpen, pose.mouthWidth) = (0.34, 1)
        case .rounded: (pose.mouthOpen, pose.mouthWidth) = (0.27, 0.68)
        }
    }
}

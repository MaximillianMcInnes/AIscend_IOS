//
//  CendiCharacter.swift
//  AIscend
//
//  Cendi on the facial rig (CendiRig): plays `CendiAct`s, then idles with
//  breathing, uneven blinks and glances that hold for a while. Starting a new
//  act blends from the current pose, so moods flow into each other.
//  Reduce Motion shows each act's resting face with a short fade, no movement.
//  Layout never changes: the drawing overflows a fixed size × size frame.
//

import SwiftUI

struct CendiCharacter: View {
    var size: CGFloat = 120
    /// An act to play. Plays on appear and whenever its id changes.
    var cue: CendiCue?
    /// Resting mood when nothing is playing; changing it blends to the new mood.
    var expression: CendiExpression = .attention
    var showsHalo = true
    var outfit: CendiOutfit = .none
    /// Skin and jaw (first-open glow-up). Drawn as given; acts never change it.
    var look = CendiLook()
    /// While a line types out, the jaw flaps on a syllable rhythm and the head nods with it.
    /// Typed text has no audio, so this is rhythm, not lip-sync.
    var isTalking = false
    /// Where the eyes rest while idle (-1...1, e.g. at a water bottle beside him). Acts still own the gaze.
    var gaze: CGPoint?
    /// DEBUG contact sheets: draws the cue's act frozen at this many seconds in.
    var frozenAt: Double?
    /// DEBUG review sliders: draws exactly this pose, no acting, idle or blinks.
    var manualPose: CendiRigPose?
    var activity: CendiActivity = .idle
    var mouthShape: CendiSpeakingMouthShape?
    var reactionEvent: CendiEvent?
    var onTap: (() -> Void)?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.aiscendIsScrolling) private var isScrolling
    @Environment(\.scenePhase) private var scenePhase
    @State private var behavior = CendiBehavior()
    @State private var gazeTarget: CendiGazeTarget?
    @State private var isOnScreen = true

    var body: some View {
        content
            .frame(width: size, height: size)
            .contentShape(Circle())
            .onTapGesture {
                guard let onTap else { return }
                let tap = CendiCue(reaction: .tap, then: behavior.playback?.performance.settle ?? expression)
                guard request(tap) else { return }
                AIscendHaptics.softImpact()
                onTap()
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Cendi")
            .accessibilityAddTraits(onTap == nil ? [] : .isButton)
            .accessibilityHidden(onTap == nil)
            .onScrollVisibilityChange(threshold: 0.05) { isOnScreen = $0 }
            .onAppear {
                guard frozenAt == nil, manualPose == nil else { return }
                if activity != .idle { beginActivity() }
                if let cue { request(cue) }
            }
            .onChange(of: activity) { _, _ in beginActivity() }
            .onChange(of: expression) { _, value in
                behavior.updateBase(behavior.activity.expression(base: value), at: Self.now)
            }
            .onChange(of: cue?.id) { _, _ in
                if let cue { request(cue) }
            }
            .onChange(of: reactionEvent?.id) { _, _ in
                if let event = reactionEvent {
                    request(CendiCue(reaction: event.reaction, then: behavior.activity.expression(base: expression), id: event.id))
                }
            }
            .onChange(of: gaze) { old, new in
                gazeTarget = CendiGazeTarget(previous: old, point: new, changedAt: Self.now)
            }
            .task(id: behavior.gesture?.token) {
                guard let gesture = behavior.gesture else { return }
                do { try await Task.sleep(for: .seconds(max(0, gesture.deadline - Self.now))) }
                catch { return }
                behavior.finishGesture(gesture.token)
            }
    }

    @ViewBuilder
    private var content: some View {
        if let manualPose {
            figure(CendiRigPlayback(performance: CendiPerformance(name: "manual", duration: 0), startTime: 0, start: manualPose).frame(at: 0, animated: false), time: 0)
        } else if let frozenAt {
            let perf = cue?.performance ?? CendiAct.settle(expression).performance
            let frozen = CendiRigPlayback(performance: perf, startTime: 0, start: perf.from ?? expression.pose)
            figure(frozen.frame(at: frozenAt, animated: true), time: frozenAt)
        } else if reduceMotion || activity == .paused || activity == .interrupted {
            let mood = behavior.still(base: expression)
            ZStack {
                figure(CendiRigPlayback.resting(mood, at: 0).frame(at: 0, animated: false), time: 0.4)
                    .id(mood)
                    .transition(.opacity)
            }
            .animation(.easeInOut(duration: 0.25), value: mood)
        } else {
            TimelineView(.animation(minimumInterval: 1 / (size >= 90 ? 60 : 30), paused: isScrolling || !isOnScreen || scenePhase != .active)) { _ in
                let time = Self.now
                var frame = currentPlayback.frame(at: time, animated: true, gaze: gazeTarget ?? gaze.map {
                    CendiGazeTarget(previous: $0, point: $0, changedAt: 0)
                })
                var talk: CGFloat = 0
                let asleep = currentPlayback.performance.settle == .asleep
                if !asleep, let mouthShape {
                    mouthShape.apply(to: &frame.pose)
                    talk = frame.pose.mouthOpen
                } else if !asleep, isTalking {
                    talk = Self.talkMouth(at: time)
                    frame.pose.mouthOpen = max(frame.pose.mouthOpen, talk)
                }
                outfit.animate(&frame.pose, time: time, idle: asleep ? 0 : currentPlayback.idleWeight(at: time), talk: talk)
                return figure(frame, time: time)
            }
        }
    }

    /// Jaw opening while talking: ~5 flaps a second, swelling and fading across a phrase.
    static func talkMouth(at time: Double) -> CGFloat {
        let syllable = abs(sin(time * 2 * .pi * 2.6))
        let phrase = 0.6 + 0.4 * sin(time * 2 * .pi * 0.85)
        return 0.05 + 0.22 * CGFloat(syllable * phrase)
    }

    private var currentPlayback: CendiRigPlayback {
        behavior.playback ?? .resting(activity.expression(base: expression), at: 0)
    }

    private func figure(_ frame: CendiRigFrame, time: Double) -> some View {
        var looked = frame
        looked.look = look
        let frame = looked
        let p = frame.pose
        return ZStack {
            if showsHalo, size >= 90 {
                // Soft contact shadow: shrinks and fades as Cendi lifts.
                Ellipse()
                    .fill(Color.black.opacity(0.32))
                    .frame(width: size * 0.6, height: size * 0.09)
                    .blur(radius: size * 0.035)
                    .scaleEffect(1 + p.hop * 3)
                    .offset(y: size * 0.53)
            }

            ZStack {
                // The left arm hands over to the front mitten as it heads for the chin.
                arm(side: -1, angle: p.armLAngle, reach: p.armLReach, wrist: p.handL, prop: outfit.leftProp, turn: p.propTurn)
                    .opacity(1 - Double(min(p.chinHand * 4, 1)))
                arm(side: 1, angle: p.armRAngle, reach: p.armRReach, wrist: p.handR, prop: outfit.rightProp, turn: p.propTurn)
                    .opacity(1 - Double(min(p.faceHandR * 4, 1)))
                Canvas { context, canvas in
                    CendiRigRenderer.draw(frame, in: &context, canvas: canvas, size: size, showsHalo: showsHalo, time: time, outfit: outfit)
                }
                .frame(width: size * 1.7, height: size * 1.7)
                if p.chinHand > 0.01 {
                    chinMitten(p.chinHand)
                }
                if p.faceHandR > 0.01 {
                    faceMitten(p)
                }
            }
            .frame(width: size, height: size)
            .rotationEffect(.degrees(Double(p.lean)), anchor: .bottom)
            .offset(x: p.bodyX * size, y: p.hop * size)
        }
        .allowsHitTesting(false)
    }

    /// Cendi's existing hand, mirrored for the left side. Pivots at the shoulder.
    private func arm(side: CGFloat, angle: CGFloat, reach: CGFloat, wrist: CGFloat, prop: CendiProp? = nil, turn: CGFloat = 0) -> some View {
        // A held prop sits in front of the mitten with the thumb wrapped over it, so the hand
        // reads as gripping it (a pillow is hugged, no thumb). Upright props undo the arm's
        // turn and reach so they stay level and full size in the hand.
        let upright = prop?.turnsWithArm == true ? 0 : -Double((angle + wrist) * side)
        return CendiArm(size: size)
            .scaleEffect(x: side, y: 1)
            .overlay(alignment: .top) {
                if let prop {
                    ZStack {
                        CendiPropView(prop: prop, size: size, turn: turn)
                            .rotationEffect(.degrees(upright))
                            .scaleEffect(1 / max(reach, 0.4))
                        if !prop.turnsWithArm {
                            CendiArm.thumb(size: size)
                                .rotationEffect(.degrees(-28 * Double(side)))
                                .offset(x: -size * 0.035 * side, y: size * 0.03)
                        }
                    }
                    .frame(width: size * 0.2, height: size * 0.2)
                }
            }
            .rotationEffect(.degrees(Double(wrist * side)), anchor: UnitPoint(x: 0.5, y: 0.62))
            .scaleEffect(reach, anchor: .bottom)
            .rotationEffect(.degrees(Double(angle * side)), anchor: .bottom)
            .offset(x: size * 0.36 * side, y: -size * 0.2)
    }

    /// Just the left mitten, in front of the face, travelling on a small downward arc
    /// from the side (rest) to under the chin, curling inward as it arrives.
    private func chinMitten(_ c: CGFloat) -> some View {
        // CendiArm is 0.47·size tall with the 0.2·size mitten on top; its centre sits 0.135·size above the frame's.
        let anchor = UnitPoint(x: 0.5, y: 0.1 / 0.47)
        let x = -0.5 + 0.38 * c
        let y = 0.33 - 0.08 * c + 0.07 * sin(.pi * c)
        return CendiArm(size: size)
            // Mitten only; the fade (not a hard cut) hides the forearm and its glow.
            .mask(alignment: .top) {
                LinearGradient(stops: [.init(color: .black, location: 0.7), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom)
                    .frame(width: size * 0.6, height: size * 0.32)
                    .offset(y: -size * 0.06)
            }
            .scaleEffect(x: -1, y: 1)
            .rotationEffect(.degrees(Double(-10 + 34 * c)), anchor: anchor)
            .scaleEffect(0.66 + 0.3 * c, anchor: anchor)
            .offset(x: size * x, y: size * (y + 0.135))
    }

    /// The right mitten in front of the body, travelling from the side to the chest
    /// (`faceHandLift` 0) or to the right temple (1), where it can set glasses on.
    private func faceMitten(_ p: CendiRigPose) -> some View {
        let anchor = UnitPoint(x: 0.5, y: 0.1 / 0.47)
        let c = p.faceHandR
        let side = CGPoint(x: 0.14 + 0.16 * p.faceHandLift, y: 0.34 - 0.4 * p.faceHandLift)
        // `faceHandCover` swings the target to the middle of the face: over the eyes, or the bridge of the nose.
        let cover = min(max(p.faceHandCover, 0), 1)
        let target = CGPoint(x: side.x + (0.05 - side.x) * cover, y: side.y + (-0.05 - side.y) * cover)
        let x = 0.5 + (target.x - 0.5) * c
        let y = 0.33 + (target.y - 0.33) * c + 0.06 * sin(.pi * c)
        return ZStack {
            if let glasses = outfit.glasses, p.glassesOff >= 0.5 {
                // Held by the right arm of the frame; lands exactly where the face glasses draw.
                CendiHeldGlasses(style: glasses, size: size)
                    .offset(x: -size * (0.12 + 0.18 * c), y: -size * 0.01)
            }
            CendiArm(size: size)
                .mask(alignment: .top) { Rectangle().frame(height: size * 0.205) }
                .rotationEffect(.degrees(Double(10 - 34 * c)), anchor: anchor)
                .scaleEffect(0.66 + (0.2 + 0.36 * cover) * c, anchor: anchor)
                .offset(y: size * 0.135)
        }
        .offset(x: size * x, y: size * y)
    }

    private static var now: Double { ProcessInfo.processInfo.systemUptime }

    private func beginActivity() {
        behavior.begin(activity, base: expression, at: Self.now, reduced: reduceMotion)
    }

    @discardableResult
    private func request(_ cue: CendiCue) -> Bool {
        behavior.request(cue, base: expression, at: Self.now, reduced: reduceMotion)
    }
}

/// Where the last screen's Cendi stood, so the next screen's Cendi can grow out of
/// that spot instead of popping in (welcome companion → Meet Cendi).
@MainActor
enum CendiHandoff {
    static var lastFrame: CGRect?
    private static var stampedAt: Date?

    static func stamp() { stampedAt = Date() }

    /// The frame to grow from if a hand-off was stamped in the last few seconds. Used once.
    static func take() -> CGRect? {
        defer { stampedAt = nil }
        guard let stampedAt, Date().timeIntervalSince(stampedAt) < 3 else { return nil }
        return lastFrame
    }
}

#if DEBUG
/// `--cendi-rig-prototype`: the five-beat rig check, live at hero and companion
/// size on the onboarding canvas, plus frozen frames of each beat.
struct CendiRigPrototypeView: View {
    @State private var cue = CendiCue(.rigDemo)
    @State private var startedAt = Date()
    @State private var act: CendiAct = .rigDemo
    /// Non-nil while the manual sliders drive the hero Cendi.
    @State private var manual: CendiRigPose?
    @State private var outfit: CendiOutfit = .none

    private let sliders: [(String, WritableKeyPath<CendiRigPose, CGFloat>, ClosedRange<CGFloat>)] = [
        ("gaze x", \.gazeX, -1...1), ("gaze y", \.gazeY, -1...1), ("head follow", \.headFollow, 0...1),
        ("head tilt", \.headRoll, -12...12), ("nod", \.headPitch, -0.4...0.4),
        ("lid L", \.lidL, 0...1), ("lid R", \.lidR, 0...1), ("squint L", \.squintL, 0...1), ("squint R", \.squintR, 0...1),
        ("brow L", \.browL, -0.3...0.6), ("brow R", \.browR, -0.3...0.6), ("brow worry", \.browWorry, -0.5...0.6),
        ("smile", \.smile, -0.3...1), ("smile skew", \.mouthSkew, -0.5...0.5), ("mouth open", \.mouthOpen, 0...0.6),
        ("cheek", \.cheek, 0...1), ("arm R", \.armRAngle, 20...170), ("wrist R", \.handR, -20...20), ("chin hand", \.chinHand, 0...1),
        ("hand R front", \.faceHandR, 0...1), ("hand cover", \.faceHandCover, 0...1), ("specs", \.specs, 0...1),
        ("glasses slip", \.glassesSlip, 0...1), ("sweat", \.sweat, 0...1)
    ]

    /// Key poses of the other acts, frozen, then every beat of the rig demo.
    private var poseFrames: [(CendiAct, Double, String)] {
        [(CendiAct.thinkThenHappy, 1.2, "think 1.2s chin"), (.reassure, 1.1, "reassure 1.1s palm"),
         (.celebrate, 0.6, "celebrate 0.6s"), (.demonstrateScan, 1.6, "scan demo 1.6s left"),
         (.introduce(toward: CGPoint(x: 0.5, y: -0.8)), 0.8, "introduce 0.8s"), (.entrance, 0.3, "entrance 0.3s away"),
         (.facepalm, 1.0, "facepalm 1.0s"), (.shrug, 0.8, "shrug 0.8s"), (.mittenPump, 0.7, "mitten pump 0.7s"),
         (.nodYes, 0.3, "nod yes 0.3s"), (.shakeNo, 0.3, "shake no 0.3s"), (.gasp, 0.4, "gasp 0.4s"),
         (.laugh, 0.58, "laugh 0.58s"), (.flex, 1.0, "flex 1.0s"), (.pushGlasses, 0.9, "glasses slipped 0.9s"),
         (.pushGlasses, 1.12, "glasses push 1.1s"), (.yawn, 1.0, "yawn 1.0s"), (.peekIn, 1.2, "peek in 1.2s"),
         (.jumpCelebrate, 0.62, "jump 0.62s"), (.bounceBack, 1.0, "slump 1.0s"), (.bounceBack, 2.0, "bounce back 2.0s"),
         (.role(.fitness), 1.1, "fitness curl 1.1s"), (.role(.fitness), 2.6, "fitness flex 2.6s")]
            + frames.map { (CendiAct.rigDemo, $0.0, $0.1) }
    }

    private let frames: [(Double, String)] = [
        (0.2, "0.2s rest"), (1.0, "1.0s eyes+head left"), (0.62, "0.62s eyes lead"), (2.12, "2.1s eyes lead right"),
        (3.2, "3.2s head right"), (3.9, "3.9s back to you"), (4.64, "4.6s blink"), (5.6, "5.6s tilt"),
        (6.3, "6.3s smile starts"), (7.3, "7.3s full smile"), (8.2, "8.2s wave"), (8.6, "8.6s wave flick")
    ]

    private let acts: [(String, CendiAct)] = [
        ("demo", .rigDemo), ("entrance", .entrance), ("wave", .wave), ("introduce", .introduce(toward: CGPoint(x: 0.5, y: -0.8))),
        ("look", .lookToward(CGPoint(x: 0.5, y: -0.8))), ("nod", .acknowledge), ("think", .thinkThenHappy), ("reassure", .reassure), ("scan", .demonstrateScan), ("celebrate", .celebrate),
        ("chest", .handToChest), ("facepalm", .facepalm), ("shrug", .shrug), ("pump", .mittenPump), ("yes", .nodYes),
        ("no", .shakeNo), ("gasp", .gasp), ("laugh", .laugh), ("flex", .flex), ("glasses", .pushGlasses), ("yawn", .yawn),
        ("peek", .peekIn), ("jump", .jumpCelebrate), ("bounce back", .bounceBack)
    ] + CendiOutfit.allCases.filter { $0 != .none }.map { ($0.rawValue, CendiAct.role($0)) }
      + [("strike fitness", .strike(.fitness))]

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                CendiCharacter(size: 190, cue: cue, outfit: outfit, manualPose: manual)
                    .frame(height: 260)
                    .padding(.top, 24)

                Button(manual == nil ? "Manual controls: off" : "Manual controls: on") {
                    manual = manual == nil ? CendiExpression.attention.pose : nil
                }
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .frame(minHeight: 44)
                .accessibilityIdentifier("cendi-manual-toggle")

                if manual != nil {
                    VStack(spacing: 2) {
                        ForEach(sliders, id: \.0) { label, path, range in
                            HStack {
                                Text(label)
                                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(Color.white.opacity(0.75))
                                    .frame(width: 90, alignment: .leading)
                                Slider(value: Binding(
                                    get: { manual?[keyPath: path] ?? 0 },
                                    set: { manual?[keyPath: path] = $0 }
                                ), in: range)
                                .tint(EntryOnboardingStyle.purpleSoft)
                            }
                        }
                        Button("Reset pose") { manual = CendiExpression.attention.pose }
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .frame(minHeight: 36)
                    }
                    .padding(.horizontal, 24)
                }

                TimelineView(.periodic(from: .now, by: 0.1)) { context in
                    Text(beatLabel(at: context.date.timeIntervalSince(startedAt)))
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                }

                FlowChips(acts: acts) { name, act in
                    self.act = act
                    switch act {
                    case .role(let next), .strike(let next): outfit = next
                    default: outfit = .none
                    }
                    manual = nil
                    cue = CendiCue(act)
                    startedAt = Date()
                }

                // Companion size, as it sits beside the footer hint.
                HStack(spacing: 8) {
                    CendiCharacter(size: 46, cue: cue)
                    Text("Pick one so I can build around it.")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.66))
                    Spacer()
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 18)

                // Every resting expression, live, so the idle loops (chuckle, bounce, sway) show too.
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 4) {
                    ForEach(CendiExpression.allCases, id: \.self) { mood in
                        VStack(spacing: 0) {
                            CendiCharacter(size: 84, expression: mood, showsHalo: false)
                                .frame(height: 124)
                            Text("\(mood)")
                                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                .foregroundStyle(Color.white.opacity(0.7))
                        }
                        .accessibilityIdentifier("cendi-expression-\(mood)")
                    }
                }
                .padding(.horizontal, 12)

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    ForEach(poseFrames, id: \.2) { act, time, label in
                        VStack(spacing: 2) {
                            CendiCharacter(size: 120, cue: CendiCue(act, id: "frozen"), outfit: Self.outfit(of: act), frozenAt: time)
                                .frame(height: 170)
                            Text(label)
                                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                .foregroundStyle(Color.white.opacity(0.7))
                        }
                    }
                }
                .padding(.horizontal, 12)

                // Every outfit from the front and both three-quarter views.
                ForEach(CendiOutfit.allCases.filter { $0 != .none }) { outfit in
                    HStack(spacing: 0) {
                        ForEach([-0.8, 0, 0.8] as [CGFloat], id: \.self) { turn in
                            CendiCharacter(size: 84, outfit: outfit, manualPose: {
                                var pose = CendiExpression.attention.pose
                                pose.gazeX = turn
                                pose.headFollow = 1
                                return pose
                            }())
                            .frame(maxWidth: .infinity)
                            .frame(height: 150)
                        }
                    }
                    .overlay(alignment: .topLeading) {
                        Text(outfit.rawValue).font(.system(size: 11, weight: .semibold, design: .monospaced)).foregroundStyle(Color.white.opacity(0.7))
                    }
                    .padding(.horizontal, 12)
                }
            }
            .padding(.bottom, 40)
        }
        .background(EntryOnboardingStyle.canvas.ignoresSafeArea())
    }

    private static func outfit(of act: CendiAct) -> CendiOutfit {
        switch act {
        case .role(let outfit), .strike(let outfit): outfit
        default: .none
        }
    }

    private func beatLabel(at elapsed: Double) -> String {
        let beats = act.performance.beats
        guard !beats.isEmpty else { return act.performance.name }
        return beats.last(where: { $0.0 <= elapsed })?.1 ?? beats[0].1
    }

    private struct FlowChips: View {
        let acts: [(String, CendiAct)]
        let onPick: (String, CendiAct) -> Void

        var body: some View {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                ForEach(acts, id: \.0) { name, act in
                    Button(name) { onPick(name, act) }
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 34)
                        .background(Capsule().fill(Color.white.opacity(0.12)))
                        .accessibilityIdentifier("cendi-act-\(name)")
                }
            }
            .padding(.horizontal, 20)
        }
    }
}

#Preview {
    CendiRigPrototypeView()
}
#endif

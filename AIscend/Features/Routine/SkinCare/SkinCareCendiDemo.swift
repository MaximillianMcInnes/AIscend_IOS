//
//  SkinCareCendiDemo.swift
//  AIscend
//
//  Cendi, big, doing the step with the user: mittens circling the cheeks to cleanse,
//  pressing serum in, smoothing cream down, patting under the eyes, splashing to rinse.
//  Drives the existing rig through `manualPose` (no new renderer, no new act), so
//  breathing and blinks are added here. Mittens have no fingers, so this shows the
//  movement and rhythm; the small technique diagram still shows amounts.
//  Pauses with the timer, offscreen and in the background; Reduce Motion holds one pose.
//

import SwiftUI

struct SkinCareCendiDemo: View {
    /// The phase's technique once the step has started; nil shows Cendi waiting to begin.
    let technique: SkinCareTechnique?
    /// True while the timer runs (or an at-your-pace phase is open): Cendi moves.
    let isActive: Bool
    let isFinished: Bool
    var size: CGFloat = 220

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.aiscendIsScrolling) private var isScrolling

    var body: some View {
        Group {
            if isFinished {
                CendiView(mood: .celebrating, size: size, outfit: .skincare, isInteractive: false)
                    .transition(.scale(scale: 0.85).combined(with: .opacity))
            } else if let technique, technique.cendiMoves {
                TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !moving)) { context in
                    let time = moving ? context.date.timeIntervalSinceReferenceDate : technique.cendiPeriod * 0.3
                    CendiCharacter(
                        size: size,
                        outfit: .skin,
                        manualPose: Self.pose(for: technique, at: time, moving: moving)
                    )
                }
                .transition(.opacity)
            } else {
                CendiView(mood: technique?.cendiMood ?? .happy, size: size, wavesOnAppear: technique == nil, outfit: .skincare, isInteractive: false)
                    .transition(.opacity)
            }
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var moving: Bool {
        isActive && !reduceMotion && scenePhase == .active && !isScrolling
    }

    private var accessibilityText: String {
        guard !isFinished else { return "Cendi celebrating, step done" }
        guard let technique else { return "Cendi, ready when you are" }
        return "Cendi showing how: \(technique.cendiDescription)"
    }

    /// One frame of the demo. `time` is any running clock in seconds.
    static func pose(for technique: SkinCareTechnique, at time: Double, moving: Bool) -> CendiRigPose {
        var p = CendiExpression.happiness.pose
        p.mouthOpen = 0
        p.smile = 0.6
        p.gazeY = 0.08

        // Breathing and an uneven blink; the manual pose skips the rig's own idle.
        if moving {
            p.squash = 1 + 0.012 * CGFloat(sin(time * 2 * .pi / 3.9))
            let beat = time.truncatingRemainder(dividingBy: 4.3)
            let blink = beat < 0.15 ? CGFloat(sin(beat / 0.15 * .pi)) : 0
            p.lidL = max(p.lidL, blink)
            p.lidR = max(p.lidR, blink)
        }

        let period = technique.cendiPeriod
        let angle = time * 2 * .pi / period
        let u = (time / period).truncatingRemainder(dividingBy: 1)
        func eased(_ x: Double) -> CGFloat { CGFloat(x * x * (3 - 2 * x)) }

        switch technique {
        case .cleanse:
            // Both mittens in small circles: right one on the cheek, left one along the jaw.
            p.faceHandR = 1
            p.faceHandLift = 0.6 + 0.12 * CGFloat(sin(angle))
            p.faceHandCover = 0.12 + 0.12 * CGFloat(cos(angle))
            p.chinHand = 0.86 + 0.1 * CGFloat(sin(angle + .pi))
            p.headRoll = 3 * CGFloat(sin(angle))
            p.lidL = max(p.lidL, 0.3)
            p.lidR = max(p.lidR, 0.3)
        case .pressIn:
            // Still presses: the mittens land, hold, lift. No dragging.
            let press = CGFloat(max(0, sin(angle)))
            p.faceHandR = 0.8 + 0.2 * press
            p.faceHandLift = 0.58
            p.chinHand = 0.78 + 0.22 * press
            p.squash -= 0.012 * press
            p.lidL = max(p.lidL, 0.25 * press)
            p.lidR = max(p.lidR, 0.25 * press)
        case .dotSpread, .spread, .peaSize, .sunscreen:
            // A smooth stroke down and outward, then the mitten lifts back to start.
            let stroke = u < 0.7 ? eased(u / 0.7) : 1 - eased((u - 0.7) / 0.3)
            p.faceHandR = 1
            p.faceHandLift = 0.78 - 0.4 * stroke
            p.faceHandCover = 0.3 * (1 - stroke)
            p.chinHand = 0.74 + 0.24 * stroke
            p.headRoll = -2 + 4 * stroke
        case .eyes:
            // Light ring-finger pats under the right eye; that eye eases shut.
            let tap = CGFloat(abs(sin(angle * 2)))
            p.faceHandR = 1
            p.faceHandLift = 0.86
            p.faceHandCover = 0.42 + 0.06 * tap
            p.lidR = max(p.lidR, 0.55)
            p.headRoll = 4
        case .lips:
            p.faceHandR = 1
            p.faceHandLift = 0.22 + 0.05 * CGFloat(sin(angle))
            p.faceHandCover = 0.55 + 0.1 * CGFloat(cos(angle))
            p.smile = 0.3
        case .sweep:
            // Chin out along the jaw toward the ear.
            p.faceHandR = 1
            p.faceHandLift = 0.08 + 0.5 * eased(u)
            p.faceHandCover = 0
            p.headRoll = -5
        case .rinse:
            // Splashes: both mittens rise to the face together, eyes shut tight.
            let splash = CGFloat(max(0, sin(angle)))
            p.faceHandR = 0.35 + 0.65 * splash
            p.faceHandLift = 0.5
            p.chinHand = 0.35 + 0.65 * splash
            p.lidL = 0.95
            p.lidR = 0.95
            p.smile = 0.4
            p.sparkle = 0.25 * splash
            p.headPitch = 0.05 * splash
        case .wait, .label:
            break
        }
        return p
    }
}

extension SkinCareTechnique {
    /// Techniques Cendi acts out with the mittens; the rest use a resting mood.
    var cendiMoves: Bool {
        switch self {
        case .wait, .label: false
        default: true
        }
    }

    /// Seconds per loop of Cendi's movement (slower than the diagram: it's a whole body).
    var cendiPeriod: Double {
        switch self {
        case .cleanse: 1.8
        case .pressIn: 1.6
        case .eyes: 2.4
        case .rinse: 1.3
        case .sweep: 2.6
        case .lips: 2.2
        default: 2.4
        }
    }

    var cendiMood: AIscendMascot.Mood {
        switch self {
        case .wait: .waiting
        case .label: .curious
        default: .happy
        }
    }

    var cendiDescription: String {
        switch self {
        case .cleanse: "small circles over the cheeks and jaw"
        case .pressIn: "gentle presses, no rubbing"
        case .dotSpread, .spread, .peaSize, .sunscreen: "smoothing down and outward"
        case .eyes: "light pats under the eye"
        case .lips: "around the lips"
        case .sweep: "gliding from chin along the jaw"
        case .rinse: "splashing to rinse"
        case .wait: "waiting while it sits"
        case .label: "reading the label"
        }
    }
}

#if DEBUG
#Preview("Cendi demos") {
    ScrollView {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 170))]) {
            ForEach(SkinCareTechnique.allCases, id: \.self) { technique in
                VStack {
                    SkinCareCendiDemo(technique: technique, isActive: true, isFinished: false, size: 150)
                    Text(technique.rawValue).foregroundStyle(.white)
                }
            }
        }
        .padding()
    }
    .background(Color(hex: "0B0618"))
}
#endif

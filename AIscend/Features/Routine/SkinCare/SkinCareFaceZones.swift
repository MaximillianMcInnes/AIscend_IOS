//
//  SkinCareFaceZones.swift
//  AIscend
//
//  The camera coach's maths, kept free of AVFoundation and Vision so it can be tested:
//  where each rubbing zone sits on a detected face, which zones the fingertips touch,
//  and how long each zone has been worked. The step timer only counts while fingertips
//  are on a zone (`SkinCareRubTracker.update`).
//
//  Coordinates are the upright, mirrored selfie image the user sees, 0...1 with the
//  origin top-left. Left and right are screen sides, which in a mirrored selfie are also
//  the user's own left and right.
//

import CoreGraphics
import Foundation

enum SkinCareFaceZone: String, CaseIterable, Identifiable {
    case forehead, nose, leftCheek, rightCheek, chin
    case underEyeLeft, underEyeRight, lips, jawLeft, jawRight

    var id: String { rawValue }

    var title: String {
        switch self {
        case .forehead: "Forehead"
        case .nose: "Nose"
        case .leftCheek: "Left cheek"
        case .rightCheek: "Right cheek"
        case .chin: "Chin"
        case .underEyeLeft: "Under left eye"
        case .underEyeRight: "Under right eye"
        case .lips: "Lips"
        case .jawLeft: "Left jaw"
        case .jawRight: "Right jaw"
        }
    }
}

extension SkinCareTechnique {
    /// The zones the camera coach walks for this technique, in order. Empty when the
    /// technique has no hands-on-face part (rinse, wait, read the label).
    var coachZones: [SkinCareFaceZone] {
        switch self {
        case .cleanse, .pressIn, .dotSpread, .spread, .peaSize:
            [.forehead, .leftCheek, .rightCheek, .nose, .chin]
        case .sunscreen:
            [.forehead, .leftCheek, .rightCheek, .nose, .chin, .jawLeft, .jawRight]
        case .eyes:
            [.underEyeLeft, .underEyeRight]
        case .lips:
            [.lips]
        case .sweep:
            [.jawLeft, .jawRight]
        case .rinse, .wait, .label:
            []
        }
    }
}

struct SkinCareZoneEllipse: Equatable {
    var center: CGPoint
    var radii: CGSize

    var rect: CGRect {
        CGRect(x: center.x - radii.width, y: center.y - radii.height, width: radii.width * 2, height: radii.height * 2)
    }

    /// `slack` grows the ellipse: fingertip points land a little off the skin they touch.
    func contains(_ point: CGPoint, slack: CGFloat = 1) -> Bool {
        guard radii.width > 0, radii.height > 0 else { return false }
        let dx = (point.x - center.x) / (radii.width * slack)
        let dy = (point.y - center.y) / (radii.height * slack)
        return dx * dx + dy * dy <= 1
    }
}

/// One detected face: its box plus landmark centres when Vision found them.
struct SkinCareFaceFrame: Equatable {
    var box: CGRect
    var leftEye: CGPoint? = nil
    var rightEye: CGPoint? = nil
    var nose: CGPoint? = nil
    var mouth: CGPoint? = nil

    static let hitSlack: CGFloat = 1.2

    /// A point in the box's own 0...1 space.
    private func boxUnit(_ point: CGPoint) -> CGPoint {
        CGPoint(x: (point.x - box.minX) / max(box.width, 0.0001), y: (point.y - box.minY) / max(box.height, 0.0001))
    }

    private func image(_ u: CGFloat, _ v: CGFloat) -> CGPoint {
        CGPoint(x: box.minX + u * box.width, y: box.minY + v * box.height)
    }

    func ellipse(for zone: SkinCareFaceZone) -> SkinCareZoneEllipse {
        // Anchors in box units, from landmarks when present.
        let eyes = [leftEye, rightEye].compactMap { $0.map(boxUnit) }.sorted { $0.x < $1.x }
        let eyeL = eyes.count == 2 ? eyes[0] : CGPoint(x: 0.31, y: 0.38)
        let eyeR = eyes.count == 2 ? eyes[1] : CGPoint(x: 0.69, y: 0.38)
        let eyeY = (eyeL.y + eyeR.y) / 2
        let midX = (eyeL.x + eyeR.x) / 2
        let noseU = nose.map(boxUnit) ?? CGPoint(x: midX, y: eyeY + 0.2)
        let mouthU = mouth.map(boxUnit) ?? CGPoint(x: midX, y: eyeY + 0.4)

        let (center, radii): (CGPoint, CGSize) = switch zone {
        case .forehead: (CGPoint(x: midX, y: eyeY - 0.3), CGSize(width: 0.3, height: 0.13))
        case .nose: (CGPoint(x: noseU.x, y: (eyeY + noseU.y) / 2 + 0.03), CGSize(width: 0.09, height: 0.14))
        case .leftCheek: (CGPoint(x: eyeL.x - 0.03, y: eyeY + 0.24), CGSize(width: 0.15, height: 0.14))
        case .rightCheek: (CGPoint(x: eyeR.x + 0.03, y: eyeY + 0.24), CGSize(width: 0.15, height: 0.14))
        case .chin: (CGPoint(x: mouthU.x, y: mouthU.y + 0.17), CGSize(width: 0.15, height: 0.09))
        case .underEyeLeft: (CGPoint(x: eyeL.x, y: eyeY + 0.08), CGSize(width: 0.11, height: 0.05))
        case .underEyeRight: (CGPoint(x: eyeR.x, y: eyeY + 0.08), CGSize(width: 0.11, height: 0.05))
        case .lips: (mouthU, CGSize(width: 0.15, height: 0.08))
        case .jawLeft: (CGPoint(x: eyeL.x - 0.13, y: mouthU.y + 0.05), CGSize(width: 0.1, height: 0.13))
        case .jawRight: (CGPoint(x: eyeR.x + 0.13, y: mouthU.y + 0.05), CGSize(width: 0.1, height: 0.13))
        }
        return SkinCareZoneEllipse(
            center: image(center.x, center.y),
            radii: CGSize(width: radii.width * box.width, height: radii.height * box.height)
        )
    }

    /// Which of `zones` any of the fingertip points is on.
    func zones(touchedBy points: [CGPoint], among zones: [SkinCareFaceZone]) -> Set<SkinCareFaceZone> {
        var touched = Set<SkinCareFaceZone>()
        for zone in zones {
            let shape = ellipse(for: zone)
            if points.contains(where: { shape.contains($0, slack: Self.hitSlack) }) {
                touched.insert(zone)
            }
        }
        return touched
    }
}

/// How long each target zone has been rubbed, and whether the step timer may count now.
struct SkinCareRubTracker: Equatable {
    struct Update: Equatable {
        /// True when this sample's time counts toward the step timer.
        var counts = false
        /// The zone the fingertips just moved onto (for a haptic tick).
        var entered: SkinCareFaceZone?
        /// The zone that just reached its time (for a success haptic).
        var finished: SkinCareFaceZone?
        var finishedAll = false
    }

    let zones: [SkinCareFaceZone]
    let secondsPerZone: Double
    private(set) var worked: [SkinCareFaceZone: Double] = [:]
    /// The zone being counted right now, nil while the fingertips are off every zone.
    private(set) var activeZone: SkinCareFaceZone?
    private(set) var countedSeconds: Double = 0
    /// Seconds since the fingertips were last on a zone.
    private var offZoneFor: Double = .infinity

    /// A missed frame or two (hand blur, a finger hiding another) shouldn't stop the timer.
    static let graceSeconds = 0.4
    /// A stalled camera can't hand the timer a big lump of time in one sample.
    static let maxSampleSeconds = 0.5

    /// `totalSeconds` is split evenly across the zones, so covering every zone takes
    /// about as long as the step's timer.
    init(zones: [SkinCareFaceZone], totalSeconds: Double) {
        self.zones = zones
        self.secondsPerZone = zones.isEmpty ? 0 : max(totalSeconds / Double(zones.count), 2)
    }

    func coverage(of zone: SkinCareFaceZone) -> Double {
        guard secondsPerZone > 0 else { return 0 }
        return min((worked[zone] ?? 0) / secondsPerZone, 1)
    }

    var coveredZones: [SkinCareFaceZone] { zones.filter { coverage(of: $0) >= 1 } }
    var isComplete: Bool { !zones.isEmpty && coveredZones.count == zones.count }

    /// The next zone to work: the first in order that isn't covered yet.
    var targetZone: SkinCareFaceZone? { zones.first { coverage(of: $0) < 1 } }

    var progress: Double {
        guard !zones.isEmpty else { return 0 }
        return zones.reduce(0) { $0 + coverage(of: $1) } / Double(zones.count)
    }

    /// Feed one camera sample: the zones the fingertips touch and seconds since the last sample.
    mutating func update(touching: Set<SkinCareFaceZone>, dt rawDT: Double) -> Update {
        var result = Update()
        let dt = min(max(rawDT, 0), Self.maxSampleSeconds)
        let onTargets = zones.filter { touching.contains($0) }

        let zone: SkinCareFaceZone?
        if onTargets.isEmpty {
            offZoneFor += dt
            // Keep counting the last zone through a short dropout.
            zone = offZoneFor <= Self.graceSeconds ? activeZone : nil
        } else {
            offZoneFor = 0
            // Prefer the zone being worked, then the target, then any unfinished one, then any.
            if let activeZone, onTargets.contains(activeZone), coverage(of: activeZone) < 1 || isComplete {
                zone = activeZone
            } else if let targetZone, onTargets.contains(targetZone) {
                zone = targetZone
            } else {
                zone = onTargets.first { coverage(of: $0) < 1 } ?? onTargets.first
            }
        }

        if zone != activeZone, let zone { result.entered = zone }
        activeZone = zone
        guard let zone else { return result }

        let wasCovered = coverage(of: zone) >= 1
        let wasComplete = isComplete
        worked[zone, default: 0] += dt
        countedSeconds += dt
        result.counts = dt > 0
        if !wasCovered, coverage(of: zone) >= 1 { result.finished = zone }
        if !wasComplete, isComplete { result.finishedAll = true }
        return result
    }
}

/// Maps the upright camera image onto an aspect-filled preview.
enum SkinCareCameraGeometry {
    /// Vision's normalised points start bottom-left; the overlay's start top-left.
    static func topLeft(_ visionPoint: CGPoint) -> CGPoint {
        CGPoint(x: visionPoint.x, y: 1 - visionPoint.y)
    }

    static func topLeft(_ visionRect: CGRect) -> CGRect {
        CGRect(x: visionRect.minX, y: 1 - visionRect.maxY, width: visionRect.width, height: visionRect.height)
    }

    /// A 0...1 image point to the view showing that image with `.resizeAspectFill`.
    static func viewPoint(_ point: CGPoint, imageSize: CGSize, viewSize: CGSize) -> CGPoint {
        let (scale, origin) = fill(imageSize: imageSize, viewSize: viewSize)
        return CGPoint(x: origin.x + point.x * imageSize.width * scale, y: origin.y + point.y * imageSize.height * scale)
    }

    static func viewRect(_ rect: CGRect, imageSize: CGSize, viewSize: CGSize) -> CGRect {
        let a = viewPoint(CGPoint(x: rect.minX, y: rect.minY), imageSize: imageSize, viewSize: viewSize)
        let b = viewPoint(CGPoint(x: rect.maxX, y: rect.maxY), imageSize: imageSize, viewSize: viewSize)
        return CGRect(x: a.x, y: a.y, width: b.x - a.x, height: b.y - a.y)
    }

    private static func fill(imageSize: CGSize, viewSize: CGSize) -> (CGFloat, CGPoint) {
        guard imageSize.width > 0, imageSize.height > 0 else { return (1, .zero) }
        let scale = max(viewSize.width / imageSize.width, viewSize.height / imageSize.height)
        let shown = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        return (scale, CGPoint(x: (viewSize.width - shown.width) / 2, y: (viewSize.height - shown.height) / 2))
    }
}

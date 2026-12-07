import CoreGraphics
import Foundation
import Testing

@testable import AIscend

/// The camera coach's zone maths: hit-testing fingertips against zones on a face,
/// per-zone coverage, the timer only counting while fingertips are on a zone, and the
/// session timer holding its countdown while they're off.
@MainActor
struct SkinCareZoneCoverageTests {
    private let face = SkinCareFaceFrame(box: CGRect(x: 0.25, y: 0.3, width: 0.5, height: 0.4))
    private let fiveZones: [SkinCareFaceZone] = [.forehead, .leftCheek, .rightCheek, .nose, .chin]

    // MARK: Zones on a face

    @Test func fingertipOnACheekCentreTouchesThatCheekOnly() {
        let cheek = face.ellipse(for: .leftCheek).center
        let touched = face.zones(touchedBy: [cheek], among: fiveZones)
        #expect(touched == [.leftCheek])
    }

    @Test func fingertipOffTheFaceTouchesNothing() {
        #expect(face.zones(touchedBy: [CGPoint(x: 0.05, y: 0.95)], among: fiveZones).isEmpty)
        #expect(face.zones(touchedBy: [], among: fiveZones).isEmpty)
    }

    @Test func zonesFollowTheEyeLandmarks() {
        // Eyes found low and to the right: the cheeks move with them.
        var shifted = face
        shifted.leftEye = CGPoint(x: 0.42, y: 0.5)
        shifted.rightEye = CGPoint(x: 0.62, y: 0.5)
        #expect(shifted.ellipse(for: .leftCheek).center.y > face.ellipse(for: .leftCheek).center.y)
        // Eye order doesn't matter: left is whichever is further left on screen.
        var swapped = shifted
        swapped.leftEye = shifted.rightEye
        swapped.rightEye = shifted.leftEye
        #expect(swapped.ellipse(for: .leftCheek) == shifted.ellipse(for: .leftCheek))
    }

    @Test func cheeksSitEitherSideOfTheNose() {
        let left = face.ellipse(for: .leftCheek).center.x
        let nose = face.ellipse(for: .nose).center.x
        let right = face.ellipse(for: .rightCheek).center.x
        #expect(left < nose && nose < right)
        #expect(face.ellipse(for: .forehead).center.y < face.ellipse(for: .chin).center.y)
    }

    @Test func handsOffTechniquesHaveNoZones() {
        #expect(SkinCareTechnique.rinse.coachZones.isEmpty)
        #expect(SkinCareTechnique.wait.coachZones.isEmpty)
        #expect(SkinCareTechnique.label.coachZones.isEmpty)
        #expect(SkinCareTechnique.cleanse.coachZones == fiveZones)
    }

    // MARK: Coverage and counting

    @Test func timeOnlyCountsWhileFingertipsAreOnAZone() {
        var tracker = SkinCareRubTracker(zones: fiveZones, totalSeconds: 50)
        #expect(tracker.secondsPerZone == 10)

        #expect(tracker.update(touching: [], dt: 0.1).counts == false)
        let first = tracker.update(touching: [.forehead], dt: 0.1)
        #expect(first.counts)
        #expect(first.entered == .forehead)
        #expect(tracker.activeZone == .forehead)

        // Off the face for longer than the grace: nothing counts.
        for _ in 0..<10 { _ = tracker.update(touching: [], dt: 0.15) }
        #expect(tracker.activeZone == nil)
        // 0.1 s on the zone, then two 0.15 s samples inside the 0.4 s grace.
        #expect(abs(tracker.countedSeconds - 0.4) < 0.0001)
    }

    @Test func aShortDropoutKeepsCounting() {
        var tracker = SkinCareRubTracker(zones: fiveZones, totalSeconds: 50)
        _ = tracker.update(touching: [.leftCheek], dt: 0.1)
        // One missed frame (hand blur) still counts toward the cheek.
        let missed = tracker.update(touching: [], dt: 0.1)
        #expect(missed.counts)
        #expect(tracker.activeZone == .leftCheek)
        #expect(abs((tracker.coverage(of: .leftCheek) * tracker.secondsPerZone) - 0.2) < 0.0001)
    }

    @Test func aStalledCameraCantHandOverABigLumpOfTime() {
        var tracker = SkinCareRubTracker(zones: fiveZones, totalSeconds: 50)
        _ = tracker.update(touching: [.nose], dt: 5)
        #expect(tracker.countedSeconds == SkinCareRubTracker.maxSampleSeconds)
    }

    @Test func coveringEveryZoneFinishesInOrderAndReportsEachZone() {
        var tracker = SkinCareRubTracker(zones: [.leftCheek, .rightCheek], totalSeconds: 4)
        #expect(tracker.targetZone == .leftCheek)

        var finished: [SkinCareFaceZone] = []
        var finishedAll = false
        for _ in 0..<5 {
            let update = tracker.update(touching: [.leftCheek], dt: 0.5)
            if let zone = update.finished { finished.append(zone) }
        }
        #expect(tracker.coverage(of: .leftCheek) == 1)
        #expect(tracker.targetZone == .rightCheek)
        #expect(tracker.progress == 0.5)

        for _ in 0..<5 {
            let update = tracker.update(touching: [.rightCheek], dt: 0.5)
            if let zone = update.finished { finished.append(zone) }
            finishedAll = finishedAll || update.finishedAll
        }
        #expect(finished == [.leftCheek, .rightCheek])
        #expect(finishedAll)
        #expect(tracker.isComplete)
        #expect(tracker.targetZone == nil)
        // Once every zone is done, rubbing any zone still counts so the timer can finish.
        #expect(tracker.update(touching: [.leftCheek], dt: 0.2).counts)
    }

    @Test func overlappingZonesCountTowardTheUnfinishedTarget() {
        var tracker = SkinCareRubTracker(zones: [.nose, .leftCheek], totalSeconds: 4)
        // Nose covered first.
        for _ in 0..<4 { _ = tracker.update(touching: [.nose], dt: 0.5) }
        #expect(tracker.coverage(of: .nose) == 1)
        // A fingertip on the nose/cheek border counts for the cheek that still needs time.
        _ = tracker.update(touching: [.nose, .leftCheek], dt: 0.5)
        #expect(tracker.activeZone == .leftCheek)
        #expect(tracker.coverage(of: .leftCheek) == 0.25)
    }

    // MARK: Camera image → preview

    @Test func aspectFillMapsTheImageCentreToTheViewCentre() {
        let image = CGSize(width: 720, height: 1280)
        let view = CGSize(width: 300, height: 400)
        let centre = SkinCareCameraGeometry.viewPoint(CGPoint(x: 0.5, y: 0.5), imageSize: image, viewSize: view)
        #expect(abs(centre.x - 150) < 0.001 && abs(centre.y - 200) < 0.001)
        // Fill: the 9:16 image is scaled to the view's width and cropped top and bottom.
        let top = SkinCareCameraGeometry.viewPoint(CGPoint(x: 0, y: 0), imageSize: image, viewSize: view)
        #expect(abs(top.x) < 0.001)
        #expect(top.y < 0)
        let flipped = SkinCareCameraGeometry.topLeft(CGPoint(x: 0.2, y: 0.9))
        #expect(abs(flipped.x - 0.2) < 0.0001 && abs(flipped.y - 0.1) < 0.0001)
    }

    // MARK: Session timer hold

    @Test func heldTimerDoesNotCountDown() async throws {
        let timer = SkinCareSessionTimer()
        timer.load(step: SkinCareSessionStep(
            id: "zone-test", title: "Gentle cleanse", detail: "", symbol: "drop.fill", timeLabel: nil, isComplete: false,
            guide: SkinCareStepGuide(
                amount: nil, why: "", focusID: nil, howTo: [],
                timer: SkinCareStepTimerPlan(productName: "Gentle cleanse", phases: [.init(kind: .massage, seconds: 30, instruction: "Circles")]),
                isOptional: false
            )
        ))
        timer.start()
        timer.setHeld(true)
        try await Task.sleep(for: .milliseconds(1_300))
        timer.syncWithClock()
        #expect(timer.remaining == 30)
        #expect(timer.isRunning)

        timer.setHeld(false)
        try await Task.sleep(for: .milliseconds(1_200))
        timer.syncWithClock()
        #expect(timer.remaining < 30)
        timer.stop()
    }
}

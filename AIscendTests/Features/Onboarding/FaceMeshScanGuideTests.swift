import Foundation
import Testing

@testable import AIscend

struct FaceMeshScanGuideTests {
    private func pose(a: Float = 0, b: Float = 0, distance: Float = 0.35, offset: CGFloat = 0.05, eyesOpen: Bool = true) -> FaceMeshPose {
        FaceMeshPose(distance: distance, centerOffset: offset, rotationA: a, rotationB: b, eyesOpen: eyesOpen, isDim: false)
    }

    private let turn: Float = 25 * .pi / 180

    @Test func fullPassTurnsBothWaysThenCaptures() {
        var guide = FaceMeshScanGuide()
        guide.update(pose(), now: 0)
        guide.update(pose(), now: 0.7)
        #expect(guide.step == .turnFirst)

        guide.update(pose(b: -turn), now: 1)
        #expect(guide.step == .turnBack)
        // Turning further the same way does not count as the other side.
        guide.update(pose(b: -turn * 1.2), now: 1.2)
        #expect(guide.step == .turnBack)
        guide.update(pose(b: turn), now: 1.5)
        #expect(guide.step == .center)

        guide.update(pose(), now: 2)
        guide.update(pose(), now: 2.8)
        #expect(guide.step == .capture)
    }

    @Test func badPositionBlocksAndResetsTheHold() {
        var guide = FaceMeshScanGuide()
        guide.update(pose(), now: 0)
        guide.update(pose(distance: 0.8), now: 0.4)
        #expect(guide.hint == "Move a little closer")
        guide.update(pose(), now: 0.7)
        #expect(guide.step == .findFace)
        guide.update(pose(offset: 0.4), now: 0.8)
        #expect(guide.hint == "Center your face in the circle")
    }

    @Test func closedEyesBlockTheFinalCapture() {
        var guide = FaceMeshScanGuide()
        guide.update(pose(), now: 0)
        guide.update(pose(), now: 0.7)
        guide.update(pose(a: turn), now: 1)
        guide.update(pose(a: -turn), now: 1.3)
        guide.update(pose(eyesOpen: false), now: 2)
        guide.update(pose(eyesOpen: false), now: 3)
        #expect(guide.step == .center)
        #expect(guide.hint == "Keep your eyes open")
    }

    @Test func ringFollowsHoldAndHeadTurnLive() {
        var guide = FaceMeshScanGuide()
        guide.update(pose(), now: 0)
        guide.update(pose(), now: 0.3)
        #expect(abs(guide.progress - 0.075) < 0.001)
        guide.update(pose(), now: 0.7)
        #expect(guide.step == .turnFirst)
        #expect(guide.progress == 0.15)

        // Half way to the turn threshold fills half of the turn segment.
        guide.update(pose(b: FaceMeshScanGuide.turnThreshold / 2), now: 1)
        #expect(abs(guide.progress - 0.30) < 0.001)
        guide.update(pose(b: turn), now: 1.2)
        #expect(guide.step == .turnBack)
        #expect(guide.firstTurnSign == 1)

        // Back through the middle is half of the turn-back segment.
        guide.update(pose(), now: 1.5)
        #expect(abs(guide.progress - 0.625) < 0.001)
        // Still on the first side counts as nothing yet.
        guide.update(pose(b: FaceMeshScanGuide.turnThreshold), now: 1.6)
        #expect(abs(guide.progress - 0.45) < 0.001)
    }

    @Test func timesOutWithoutAFace() {
        var guide = FaceMeshScanGuide()
        guide.update(nil, now: 0)
        #expect(!guide.hasTimedOut(now: 10))
        #expect(guide.hasTimedOut(now: 21))
    }
}

struct FaceMeshLandmarksTests {
    /// A curved 14 × 19 cm grid with a nose bump, roughly face-shaped in ARKit space.
    private func syntheticCapture() -> FaceMeshCapture {
        var vertices: [SIMD3<Float>] = []
        for xi in -35...35 {
            for yi in -55...40 {
                let x = Float(xi) * 0.002, y = Float(yi) * 0.002
                vertices.append(SIMD3(x, y, 0.05 - 10 * x * x))
            }
        }
        vertices.append(SIMD3(0, 0, 0.1))
        return FaceMeshCapture(vertices: vertices, triangleIndices: [], leftEye: SIMD3(-0.031, 0.03, 0.02), rightEye: SIMD3(0.031, 0.03, 0.02))
    }

    @Test func findsLandmarksAndMeasuresTheMesh() throws {
        let landmarks = try #require(FaceMeshLandmarks(syntheticCapture()))
        #expect(landmarks.noseTip == SIMD3(0, 0, 0.1))
        #expect(abs(landmarks.chin.y - -0.11) < 0.001)
        #expect(abs(landmarks.foreheadTop.y - 0.08) < 0.001)
        #expect(abs(landmarks.eyeSpacing - 0.062) < 0.001)
        #expect(abs(landmarks.cheekWidth - 0.14) < 0.002)
        #expect(abs(landmarks.jawWidth - 0.14) < 0.002)
        #expect(landmarks.jawLeft.y < landmarks.cheekLeft.y)
    }

    @Test func ratiosDescribeTheShapeWithoutRanking() throws {
        let landmarks = try #require(FaceMeshLandmarks(syntheticCapture()))
        let ratios = landmarks.ratios
        #expect(ratios.map(\.id) == ["jaw-cheek", "length-width", "eyes-width"])
        // The flat synthetic grid is as wide at the jaw as at the cheeks.
        #expect(ratios[0].value == "100%")
        #expect(ratios[0].summary == "Nearly as wide as your cheekbones")
        #expect(ratios.allSatisfy { !$0.meaning.contains("Top") && !$0.meaning.contains("percentile") })
    }

    @Test func emptyMeshHasNoLandmarks() {
        let capture = FaceMeshCapture(vertices: [], triangleIndices: [], leftEye: .zero, rightEye: .zero)
        #expect(FaceMeshLandmarks(capture) == nil)
    }

    /// A slightly tilted mesh used to put the left and right band extremes at different heights,
    /// which drew the width lines crooked.
    @Test func measurementLinesSitLevel() throws {
        let demo = FaceMeshCapture.demo
        let tilted = FaceMeshCapture(
            vertices: demo.vertices.map { SIMD3($0.x, $0.y + 0.04 * $0.x, $0.z) },
            triangleIndices: demo.triangleIndices,
            leftEye: demo.leftEye,
            rightEye: demo.rightEye + SIMD3(0, 0.002, 0)
        )
        let landmarks = try #require(FaceMeshLandmarks(tilted))
        #expect(landmarks.cheekLeft.y == landmarks.cheekRight.y)
        #expect(landmarks.jawLeft.y == landmarks.jawRight.y)
        #expect(landmarks.leftEye.y == landmarks.rightEye.y)
        #expect(landmarks.foreheadTop.x == landmarks.chin.x)
        #expect(landmarks.ratios.allSatisfy { !$0.dimorphism.isEmpty && !$0.ideal.isEmpty })
    }
}

struct EntryDayWindowsTests {
    @Test func windowsAroundAnOfficeDay() {
        let day = EntryDayWindows(wake: 7 * 60, bed: 23 * 60, workStart: 9 * 60, workEnd: 17 * 60)
        #expect(day.sleepMinutes == 8 * 60)
        #expect(day.morningWindow == 120)
        #expect(day.eveningWindow == 6 * 60)
    }

    @Test func lateBedtimeWrapsPastMidnight() {
        let day = EntryDayWindows(wake: 8 * 60, bed: 60, workStart: 10 * 60, workEnd: 18 * 60)
        #expect(day.sleepMinutes == 7 * 60)
        #expect(day.eveningWindow == 7 * 60)
    }

    @Test func workStartingBeforeWakeHasNoMorningWindow() {
        let day = EntryDayWindows(wake: 9 * 60, bed: 23 * 60, workStart: 8 * 60, workEnd: 16 * 60)
        #expect(day.morningWindow == 0)
    }
}

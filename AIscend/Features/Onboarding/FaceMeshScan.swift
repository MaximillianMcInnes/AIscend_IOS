//
//  FaceMeshScan.swift
//  AIscend
//
//  Guided 3D face scan: onboarding's one combined "Your face" scan (its front frame is
//  also the symmetry photo), on devices ARKit face tracking supports (TrueDepth iPhones, and since iOS 14 A12+ devices from the front camera
//  alone, where the mesh is estimated and less precise).
//
//  What ARKit actually gives us, and so all this screen promises:
//  - one fitted face surface with a fixed topology (~1,220 points, ~2,304 triangles)
//    covering the front of the face only: no ears, hair, back or sides of the head;
//  - eye centres (left/rightEyeTransform) and 52 expression coefficients.
//  It does NOT label anatomy, so the landmark map estimates points from the mesh's
//  shape (FaceMeshLandmarks) and calls them approximate. Because it is a template
//  fitted to the face, its left/right differences mostly reflect expression, so it
//  never drives the symmetry score (that stays the photo analysis). The mesh stays
//  in memory on the device and is dropped when the page goes away.
//

import ARKit
import AVFoundation
import CoreImage
import SceneKit
import SwiftUI

enum FaceMeshScan {
    static var isSupported: Bool { ARFaceTrackingConfiguration.isSupported || isDemo }

    /// The scan the symmetry step just ran, so the 3D page shows its map without a second
    /// scan. Set only when the mesh mapped; the 3D page is in the journey only while it's set.
    /// In memory only, gone when the app quits. Written only on the main actor (the symmetry
    /// page); unsafe so the flow's nonisolated page-list helpers can read it.
    nonisolated(unsafe) static var lastCapture: FaceMeshCapture? = {
        #if DEBUG
        // Simulator previews of the 3D map page: --uitest-face-mesh-demo plus one of these.
        let arguments = ProcessInfo.processInfo.arguments
        if isDemo, arguments.contains("--uitest-face-mesh-result") || arguments.contains("--uitest-face-mesh-explain") {
            return .demo
        }
        #endif
        return nil
    }()

    /// DEBUG only: `--uitest-face-mesh-demo` runs the page in the simulator with a
    /// scripted head turn and a synthetic mesh, so the UI can be checked without TrueDepth.
    static var isDemo: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("--uitest-face-mesh-demo")
        #else
        false
        #endif
    }
}

/// The captured face. In memory only: never saved or uploaded.
struct FaceMeshCapture {
    let vertices: [SIMD3<Float>]
    let triangleIndices: [Int16]
    let leftEye: SIMD3<Float>
    let rightEye: SIMD3<Float>
    /// The camera frame at the capture moment (facing forward), upright and mirrored like
    /// a selfie. The symmetry step uploads it like any photo, with consent; the mesh never leaves.
    var frontPhoto: UIImage? = nil
}

#if DEBUG
extension FaceMeshCapture {
    /// A face-shaped synthetic mesh (rounded front, tapering jaw, nose bump) for `--uitest-face-mesh-demo`.
    static let demo: FaceMeshCapture = {
        let columns = 41, rows = 56
        var vertices: [SIMD3<Float>] = []
        for row in 0..<rows {
            let y = -0.11 + Float(row) / Float(rows - 1) * 0.20
            // Full width from the cheeks up, narrowing toward the chin.
            let lower = max(0, min(1, (-0.02 - y) / 0.09))
            let halfWidth = 0.071 - 0.034 * lower * lower
            for column in 0..<columns {
                let u = Float(column) / Float(columns - 1) * 2 - 1
                let x = u * halfWidth
                let nose = 0.024 * exp(-((x / 0.011) * (x / 0.011) + ((y + 0.005) / 0.022) * ((y + 0.005) / 0.022)))
                let z = 0.055 * (1 - u * u).squareRoot() + nose
                vertices.append(SIMD3(x, y, z))
            }
        }
        var indices: [Int16] = []
        for row in 0..<(rows - 1) {
            for column in 0..<(columns - 1) {
                let a = Int16(row * columns + column), b = a + 1, c = a + Int16(columns), d = c + 1
                indices += [a, c, b, b, c, d]
            }
        }
        return FaceMeshCapture(vertices: vertices, triangleIndices: indices, leftEye: SIMD3(-0.031, 0.026, 0.03), rightEye: SIMD3(0.031, 0.026, 0.03))
    }()
}
#endif

/// One live reading of where the face is, from the AR frame.
struct FaceMeshPose: Equatable {
    /// Metres from the camera.
    var distance: Float
    /// 0 = face centred on screen, 1 = at the screen edge (fraction of screen width).
    var centerOffset: CGFloat
    /// Head rotation (radians) about the two screen axes. Which one is "turn" vs
    /// "nod" depends on the camera's native orientation, so the guide only cares
    /// about magnitude and opposite signs on whichever axis the user turns on.
    var rotationA: Float
    var rotationB: Float
    var eyesOpen: Bool
    var isDim: Bool
}

/// Capture steps and live hints, kept free of ARKit so they can be unit tested.
struct FaceMeshScanGuide {
    enum Step: Equatable {
        case findFace, turnFirst, turnBack, center, capture
    }

    static let turnThreshold: Float = 16 * .pi / 180
    static let frontalLimit: Float = 10 * .pi / 180
    static let noFaceTimeout: TimeInterval = 20

    private(set) var step: Step = .findFace
    private(set) var hint = "Fit your face inside the circle"
    /// 0...1 within the current step: hold time while holding still, head yaw
    /// toward the threshold while turning. Drives the ring live.
    private(set) var stepFraction: Double = 0
    /// Which side the first turn went (+1/-1), once it is done.
    private(set) var firstTurnSign: Float?
    private var holdStart: TimeInterval?
    private var turn: (axis: Int, sign: Float)?
    private var lastFaceAt: TimeInterval?
    private var startedAt: TimeInterval?

    /// Where each step starts on the ring and how much of it the step fills.
    private static let segments: [Step: (start: Double, span: Double)] = [
        .findFace: (0, 0.15), .turnFirst: (0.15, 0.3), .turnBack: (0.45, 0.35), .center: (0.8, 0.2), .capture: (1, 0)
    ]

    /// Ring fill: the finished steps plus live progress inside the current one.
    var progress: Double {
        guard let segment = Self.segments[step] else { return 0 }
        return segment.start + segment.span * min(max(stepFraction, 0), 1)
    }

    /// True once no face has been seen for `noFaceTimeout` seconds.
    func hasTimedOut(now: TimeInterval) -> Bool {
        guard step != .capture, let reference = lastFaceAt ?? startedAt else { return false }
        return now - reference > Self.noFaceTimeout
    }

    mutating func update(_ pose: FaceMeshPose?, now: TimeInterval) {
        if startedAt == nil { startedAt = now }
        guard step != .capture else { return }
        guard let pose else {
            holdStart = nil
            if step == .findFace || step == .center { stepFraction = 0 }
            hint = "Fit your face inside the circle"
            return
        }
        lastFaceAt = now

        // Turning moves the projected face a little, so centring is looser then.
        let centerLimit: CGFloat = (step == .turnFirst || step == .turnBack) ? 0.3 : 0.2
        if pose.distance > 0.6 {
            return block("Move a little closer")
        }
        if pose.distance < 0.18 {
            return block("Move back a little")
        }
        if pose.centerOffset > centerLimit {
            return block("Center your face in the circle")
        }

        let frontal = abs(pose.rotationA) < Self.frontalLimit && abs(pose.rotationB) < Self.frontalLimit
        switch step {
        case .findFace:
            guard frontal else { return block("Look straight at the screen") }
            hint = pose.isDim ? "Good. A bit more light will help" : "Hold still"
            if hold(0.6, now: now) { advance(to: .turnFirst, hint: "Slowly turn your head to one side") }
        case .turnFirst:
            hint = "Slowly turn your head to one side"
            let axis = abs(pose.rotationA) >= abs(pose.rotationB) ? 0 : 1
            let value = axis == 0 ? pose.rotationA : pose.rotationB
            stepFraction = Double(abs(value) / Self.turnThreshold)
            if abs(value) > Self.turnThreshold {
                turn = (axis, value > 0 ? 1 : -1)
                firstTurnSign = value > 0 ? 1 : -1
                advance(to: .turnBack, hint: "Now slowly turn to the other side")
            }
        case .turnBack:
            hint = "Now slowly turn to the other side"
            guard let turn else { return advance(to: .turnFirst, hint: "Slowly turn your head to one side") }
            let value = turn.axis == 0 ? pose.rotationA : pose.rotationB
            // Coming back through the middle counts as half way; the far side fills the rest.
            stepFraction = Double((value * -turn.sign + Self.turnThreshold) / (2 * Self.turnThreshold))
            if value * -turn.sign > Self.turnThreshold {
                advance(to: .center, hint: "Look straight at the screen")
            }
        case .center:
            guard frontal else { return block("Look straight at the screen") }
            guard pose.eyesOpen else { return block("Keep your eyes open") }
            hint = "Hold still"
            if hold(0.7, now: now) { advance(to: .capture, hint: "Got it") }
        case .capture:
            break
        }
    }

    private mutating func block(_ message: String) {
        holdStart = nil
        if step == .findFace || step == .center { stepFraction = 0 }
        hint = message
    }

    private mutating func hold(_ seconds: TimeInterval, now: TimeInterval) -> Bool {
        guard let holdStart else {
            self.holdStart = now
            stepFraction = 0
            return false
        }
        stepFraction = (now - holdStart) / seconds
        return now - holdStart >= seconds
    }

    private mutating func advance(to next: Step, hint: String) {
        step = next
        self.hint = hint
        holdStart = nil
        stepFraction = 0
    }
}

// MARK: - Live capture

@MainActor
final class FaceMeshScanController: NSObject, ObservableObject, ARSCNViewDelegate, ARSessionDelegate {
    enum Phase: Equatable {
        case scanning
        case captured
        case failed(String)
    }

    @Published private(set) var phase: Phase = .scanning
    @Published private(set) var guide = FaceMeshScanGuide()
    /// The hint Cendi shows: a new hint must last `hintSettle` before it replaces the
    /// current one (step changes swap at once), so borderline poses don't flicker it.
    @Published private(set) var hint = FaceMeshScanGuide().hint
    private var pendingHint: (text: String, since: TimeInterval)?
    private static let hintSettle: TimeInterval = 0.4
    private(set) var capture: FaceMeshCapture?

    private weak var view: ARSCNView?
    private var faceNode: SCNNode?
    private var lastEvaluation: TimeInterval = 0
    private var demoTask: Task<Void, Never>?

    func attach(_ view: ARSCNView) {
        self.view = view
        view.delegate = self
        view.session.delegate = self
        view.automaticallyUpdatesLighting = false
    }

    func start() {
        #if DEBUG
        if FaceMeshScan.isDemo { return runDemo() }
        #endif
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            run()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                Task { @MainActor in
                    granted ? self.run() : self.fail("Camera access is off. Turn it on in Settings to scan, or go back and add a photo instead.")
                }
            }
        default:
            fail("Camera access is off. Turn it on in Settings to scan, or go back and add a photo instead.")
        }
    }

    func stop() {
        demoTask?.cancel()
        view?.session.pause()
    }

    func retry() {
        capture = nil
        guide = FaceMeshScanGuide()
        hint = guide.hint
        pendingHint = nil
        phase = .scanning
        faceNode?.isHidden = false
        start()
    }

    private func run() {
        guard FaceMeshScan.isSupported, let view else {
            return fail("3D scanning isn’t available on this device. Go back and add a photo instead.")
        }
        let configuration = ARFaceTrackingConfiguration()
        configuration.isLightEstimationEnabled = true
        // Sharpest available feed gives the steadiest fitted mesh.
        if let best = ARFaceTrackingConfiguration.supportedVideoFormats.max(by: {
            $0.imageResolution.width * $0.imageResolution.height < $1.imageResolution.width * $1.imageResolution.height
        }) {
            configuration.videoFormat = best
        }
        view.session.run(configuration, options: [.resetTracking, .removeExistingAnchors])
    }

    private func fail(_ message: String) {
        stop()
        phase = .failed(message)
        AIscendHaptics.warning()
    }

    // MARK: ARSCNViewDelegate (render thread)

    nonisolated func renderer(_ renderer: SCNSceneRenderer, nodeFor anchor: ARAnchor) -> SCNNode? {
        guard anchor is ARFaceAnchor, let device = renderer.device,
              let geometry = ARSCNFaceGeometry(device: device) else { return nil }
        let material = geometry.firstMaterial
        material?.fillMode = .lines
        material?.lightingModel = .constant
        material?.diffuse.contents = UIColor(red: 0.45, green: 0.88, blue: 0.82, alpha: 0.55)
        let node = SCNNode(geometry: geometry)
        Task { @MainActor in self.faceNode = node }
        return node
    }

    nonisolated func renderer(_ renderer: SCNSceneRenderer, didUpdate node: SCNNode, for anchor: ARAnchor) {
        guard let faceAnchor = anchor as? ARFaceAnchor,
              let geometry = node.geometry as? ARSCNFaceGeometry else { return }
        geometry.update(from: faceAnchor.geometry)
    }

    // MARK: ARSessionDelegate

    /// Every frame, face or not, so the "no face" hint and timeout work too.
    /// The frame itself is not captured: holding ARFrames starves the camera.
    nonisolated func session(_ session: ARSession, didUpdate frame: ARFrame) {
        Task { @MainActor in self.evaluate() }
    }

    nonisolated func session(_ session: ARSession, didFailWithError error: Error) {
        Task { @MainActor in
            self.fail("The scan stopped (\(error.localizedDescription)). Try again.")
        }
    }

    nonisolated func sessionWasInterrupted(_ session: ARSession) {
        Task { @MainActor in
            guard self.phase == .scanning else { return }
            self.guide = FaceMeshScanGuide()
        }
    }

    nonisolated func sessionInterruptionEnded(_ session: ARSession) {
        Task { @MainActor in
            guard self.phase == .scanning else { return }
            self.run()
        }
    }

    #if DEBUG
    /// Scripted pass for the simulator: look, turn one way, the other way, hold.
    private func runDemo() {
        demoTask?.cancel()
        demoTask = Task { @MainActor in
            let turn: Float = 26 * .pi / 180
            // (seconds, yaw) keyframes; yaw is eased linearly between them.
            let keys: [(Double, Float)] = [(0, 0), (1.2, 0), (2.6, turn), (3.0, turn), (5.2, -turn), (5.6, -turn), (6.6, 0), (8, 0)]
            let start = Date.now.timeIntervalSinceReferenceDate
            while !Task.isCancelled, phase == .scanning {
                let t = Date.now.timeIntervalSinceReferenceDate - start
                let next = keys.firstIndex { $0.0 > t } ?? keys.count - 1
                let (t0, y0) = keys[max(next - 1, 0)], (t1, y1) = keys[next]
                let yaw = t1 > t0 ? y0 + (y1 - y0) * Float(min(max((t - t0) / (t1 - t0), 0), 1)) : y1
                var updated = guide
                updated.update(FaceMeshPose(distance: 0.35, centerOffset: 0.05, rotationA: 0, rotationB: yaw, eyesOpen: true, isDim: false), now: t)
                if updated.step != guide.step { AIscendHaptics.selection() }
                publish(updated, now: t)
                if updated.step == .capture {
                    capture = .demo
                    phase = .captured
                    return
                }
                try? await Task.sleep(for: .milliseconds(66))
            }
        }
    }
    #endif

    // MARK: Pose → guide

    private func evaluate() {
        guard phase == .scanning, let view, let frame = view.session.currentFrame else { return }
        let now = frame.timestamp
        // ~15 updates a second is plenty for hints and keeps main-thread work small.
        guard now - lastEvaluation > 1.0 / 15 else { return }
        lastEvaluation = now

        let face = frame.anchors.compactMap { $0 as? ARFaceAnchor }.first(where: \.isTracked)
        var updated = guide
        updated.update(face.map { pose(for: $0, frame: frame, viewSize: view.bounds.size) }, now: now)
        if updated.step != guide.step {
            AIscendHaptics.selection()
            AccessibilityNotification.Announcement(updated.hint).post()
        }
        publish(updated, now: now)

        if updated.hasTimedOut(now: now) {
            fail("We couldn’t find your face. Try brighter, even light, then scan again.")
        } else if updated.step == .capture, let face {
            finishCapture(face: face, view: view, frame: frame)
        }
    }

    private func publish(_ updated: FaceMeshScanGuide, now: TimeInterval) {
        defer { guide = updated }
        if updated.step != guide.step || updated.hint == hint {
            pendingHint = nil
            hint = updated.hint
        } else if let pendingHint, pendingHint.text == updated.hint {
            if now - pendingHint.since >= Self.hintSettle {
                self.pendingHint = nil
                hint = updated.hint
            }
        } else {
            pendingHint = (updated.hint, now)
        }
    }

    private func pose(for face: ARFaceAnchor, frame: ARFrame, viewSize: CGSize) -> FaceMeshPose {
        let faceInCamera = simd_mul(simd_inverse(frame.camera.transform), face.transform)
        let position = SIMD3(faceInCamera.columns.3.x, faceInCamera.columns.3.y, faceInCamera.columns.3.z)
        let forward = simd_normalize(SIMD3(faceInCamera.columns.2.x, faceInCamera.columns.2.y, faceInCamera.columns.2.z))
        let worldPosition = SIMD3(face.transform.columns.3.x, face.transform.columns.3.y, face.transform.columns.3.z)
        let screen = frame.camera.projectPoint(worldPosition, orientation: .portrait, viewportSize: viewSize)
        // The AR view is the oval itself, so "centred" is the middle of the view.
        let offset = hypot(screen.x - viewSize.width / 2, screen.y - viewSize.height / 2) / max(viewSize.width, 1)
        let blinkLeft = face.blendShapes[.eyeBlinkLeft]?.floatValue ?? 0
        let blinkRight = face.blendShapes[.eyeBlinkRight]?.floatValue ?? 0
        return FaceMeshPose(
            distance: simd_length(position),
            centerOffset: offset,
            rotationA: atan2(forward.x, forward.z),
            rotationB: atan2(forward.y, forward.z),
            eyesOpen: blinkLeft < 0.45 && blinkRight < 0.45,
            isDim: (frame.lightEstimate?.ambientIntensity ?? 1000) < 250
        )
    }

    private func finishCapture(face: ARFaceAnchor, view: ARSCNView, frame: ARFrame) {
        let geometry = face.geometry
        capture = FaceMeshCapture(
            vertices: Array(geometry.vertices),
            triangleIndices: Array(geometry.triangleIndices),
            leftEye: SIMD3(face.leftEyeTransform.columns.3.x, face.leftEyeTransform.columns.3.y, face.leftEyeTransform.columns.3.z),
            rightEye: SIMD3(face.rightEyeTransform.columns.3.x, face.rightEyeTransform.columns.3.y, face.rightEyeTransform.columns.3.z),
            frontPhoto: Self.uprightPhoto(from: frame.capturedImage)
        )
        stop()
        AIscendHaptics.success()
        phase = .captured
    }
}

extension FaceMeshScanController {
    /// The front camera's landscape buffer, turned upright for portrait (Apple's front-camera
    /// orientation). shortcut: unverified on a device; the symmetry step runs the usual face
    /// check on it and falls back to a photo if no face reads.
    static func uprightPhoto(from buffer: CVPixelBuffer) -> UIImage? {
        let image = CIImage(cvPixelBuffer: buffer).oriented(.leftMirrored)
        guard let cgImage = CIContext().createCGImage(image, from: image.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }
}

private struct FaceMeshARView: UIViewRepresentable {
    let controller: FaceMeshScanController

    func makeUIView(context: Context) -> ARSCNView {
        let view = ARSCNView(frame: .zero)
        view.rendersContinuously = true
        controller.attach(view)
        return view
    }

    func updateUIView(_ uiView: ARSCNView, context: Context) {}

    static func dismantleUIView(_ uiView: ARSCNView, coordinator: ()) {
        uiView.session.pause()
    }
}

// MARK: - Flow

/// Full-screen guided scan, Cendi-led on the deep purple canvas. The camera only
/// shows inside the oval; the ring fills live with hold time and head turn.
struct FaceMeshScanFlowView: View {
    let onCaptured: (FaceMeshCapture) -> Void
    let onCancel: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openURL) private var openURL
    @StateObject private var controller = FaceMeshScanController()
    @State private var cendiCue: CendiCue?
    @State private var handOffTask: Task<Void, Never>?

    private typealias Step = FaceMeshScanGuide.Step
    private static let chips: [(step: Step, title: String)] = [
        (.findFace, "Look"), (.turnFirst, "Turn"), (.turnBack, "Other way"), (.center, "Hold")
    ]

    var body: some View {
        ZStack {
            EntryOnboardingStyle.canvas.ignoresSafeArea()

            switch controller.phase {
            case .scanning, .captured:
                scanningView
            case .failed(let message):
                failureView(message)
            }
        }
        .overlay(alignment: .topLeading) {
            Button {
                handOffTask?.cancel()
                controller.stop()
                onCancel()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white.opacity(0.85))
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(EntryOnboardingStyle.panelStrong))
                    .overlay(Circle().stroke(EntryOnboardingStyle.panelStroke, lineWidth: 1))
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Cancel 3D scan")
            .padding(.leading, 14)
            .padding(.top, 6)
        }
        .preferredColorScheme(.dark)
        .onChange(of: controller.guide.step) { _, step in
            // A nod per finished step; the capture itself gets the celebration below.
            guard step != .capture, step != .findFace else { return }
            cendiCue = CendiCue(.acknowledge, then: .listening)
        }
        .onChange(of: controller.phase) { _, phase in
            guard phase == .captured, let capture = controller.capture else { return }
            cendiCue = CendiCue(.celebrate, then: .happiness)
            // A short "got it" beat so the finish reads before the map takes over.
            handOffTask?.cancel()
            handOffTask = Task { @MainActor in
                try? await Task.sleep(for: .seconds(reduceMotion ? 0.5 : 0.8))
                guard !Task.isCancelled else { return }
                onCaptured(capture)
            }
        }
        .onAppear {
            cendiCue = CendiCue(.demonstrateScan, then: .listening)
            controller.start()
        }
        .onDisappear {
            handOffTask?.cancel()
            controller.stop()
        }
        .aiscendScreen("onboarding_face_mesh_scan")
    }

    private var isDone: Bool { controller.phase == .captured }

    private var scanningView: some View {
        VStack(spacing: 0) {
            stepHeader
                .padding(.top, 6)
            GeometryReader { geometry in
                // 3:4, the front camera's own portrait shape, so the whole frame fits the oval
                // instead of a full-screen aspect-fill that zoomed in on the nose.
                // The 30 pt margin leaves room for the ring and its glow.
                let ovalWidth = min(geometry.size.width - 60, 340, (geometry.size.height - 30) * 3 / 4)
                let ovalRect = CGRect(
                    x: (geometry.size.width - ovalWidth) / 2,
                    y: (geometry.size.height - ovalWidth * 4 / 3) / 2,
                    width: ovalWidth,
                    height: ovalWidth * 4 / 3
                )
                ZStack {
                    FaceMeshARView(controller: controller)
                        .frame(width: ovalRect.width, height: ovalRect.height)
                        .clipShape(Ellipse())
                        .position(x: ovalRect.midX, y: ovalRect.midY)
                        .accessibilityHidden(true)
                    ring(in: ovalRect)
                }
            }
            coach
                .padding(.horizontal, 20)
                .padding(.bottom, 12)
        }
    }

    private func ring(in rect: CGRect) -> some View {
        let progress = isDone ? 1 : controller.guide.progress
        return ZStack {
            Ellipse()
                .fill(RadialGradient(colors: [.clear, EntryOnboardingStyle.purple.opacity(0.18)], center: .center, startRadius: rect.width * 0.35, endRadius: rect.width * 0.75))
                .frame(width: rect.width + 70, height: rect.height + 70)
                .blur(radius: 12)
            Ellipse()
                .stroke(Color.white.opacity(0.10), lineWidth: 6)
                .frame(width: rect.width + 18, height: rect.height + 18)
            TopStartEllipse()
                .trim(from: 0, to: progress)
                .stroke(
                    AngularGradient(colors: [EntryOnboardingStyle.purpleSoft, EntryOnboardingStyle.mint, EntryOnboardingStyle.purpleSoft], center: .center),
                    style: StrokeStyle(lineWidth: 6, lineCap: .round)
                )
                .shadow(color: EntryOnboardingStyle.mint.opacity(0.55), radius: 8)
                .frame(width: rect.width + 18, height: rect.height + 18)
                .animation(reduceMotion ? nil : .linear(duration: 0.12), value: progress)
            if isDone {
                ZStack {
                    Ellipse().fill(EntryOnboardingStyle.canvasMid.opacity(0.72))
                    VStack(spacing: 10) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 54, weight: .bold))
                            .foregroundStyle(.white, EntryOnboardingStyle.mint)
                        Text("Face mapped")
                            .font(.system(size: 20, weight: .black, design: .rounded))
                            .foregroundStyle(.white)
                    }
                }
                .frame(width: rect.width, height: rect.height)
                .transition(.opacity.combined(with: .scale(scale: 0.9)))
            }
        }
        .position(x: rect.midX, y: rect.midY)
        .animation(reduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.8), value: isDone)
        .allowsHitTesting(false)
        .accessibilityElement()
        .accessibilityLabel(isDone ? "Scan complete" : "Scan progress")
        .accessibilityValue("\(Int(progress * 100)) percent")
    }

    /// Same language as the onboarding header: segment bars over a tracked caption.
    /// Room is left on the leading edge for the close button.
    private var stepHeader: some View {
        let current = isDone ? Step.capture : controller.guide.step
        let order: [Step] = [.findFace, .turnFirst, .turnBack, .center, .capture]
        let currentIndex = order.firstIndex(of: current) ?? 0
        let stepNumber = min(currentIndex + 1, Self.chips.count)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                ForEach(Self.chips.indices, id: \.self) { index in
                    let fill: Double = index < currentIndex ? 1 : (index == currentIndex ? max(controller.guide.stepFraction, 0.08) : 0)
                    Capsule()
                        .fill(Color.white.opacity(0.14))
                        .overlay(alignment: .leading) {
                            GeometryReader { bar in
                                Capsule()
                                    .fill(index < currentIndex ? EntryOnboardingStyle.mint : .white)
                                    .frame(width: bar.size.width * min(fill, 1))
                            }
                        }
                        .frame(height: 4)
                }
            }
            .animation(reduceMotion ? nil : .linear(duration: 0.12), value: controller.guide.progress)

            Text(isDone ? "3D SCAN · DONE" : "3D SCAN · \(stepNumber) OF \(Self.chips.count) · \(Self.chips[stepNumber - 1].title.uppercased())")
                .font(.system(size: 12, weight: .heavy, design: .rounded))
                .tracking(1.6)
                .foregroundStyle(isDone ? EntryOnboardingStyle.mint : EntryOnboardingStyle.purpleSoft)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.leading, 70)
        .padding(.trailing, 22)
        .frame(minHeight: 44)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isDone ? "Scan done" : "Step \(stepNumber) of \(Self.chips.count), \(Self.chips[stepNumber - 1].title)")
    }

    /// Cendi coaching from the bottom, the live hint in its speech bubble.
    private var coach: some View {
        VStack(spacing: 10) {
            HStack(alignment: .bottom, spacing: 10) {
                CendiCharacter(size: 72, cue: cendiCue, expression: .listening, showsHalo: false)
                    .frame(width: 72, height: 72)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 4) {
                    Text(isDone ? "Got it! Mapping you now…" : controller.hint)
                        .font(.system(size: 19, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        // Two lines always reserved, so the bubble never jumps as hints change length.
                        .lineLimit(2, reservesSpace: true)
                        // Swapped, not cross-faded: a fade drew the old and new hint on top of each other.
                        .transaction { $0.animation = nil }
                        .accessibilityAddTraits(.updatesFrequently)
                    Text(subHint)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(EntryOnboardingStyle.mutedText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    UnevenRoundedRectangle(topLeadingRadius: 20, bottomLeadingRadius: 6, bottomTrailingRadius: 20, topTrailingRadius: 20, style: .continuous)
                        .fill(LinearGradient(colors: [Color(hex: "2D1F55"), Color(hex: "1E1440")], startPoint: .topLeading, endPoint: .bottomTrailing))
                )
                .overlay(
                    UnevenRoundedRectangle(topLeadingRadius: 20, bottomLeadingRadius: 6, bottomTrailingRadius: 20, topTrailingRadius: 20, style: .continuous)
                        .stroke(EntryOnboardingStyle.purpleSoft.opacity(0.35), lineWidth: 1)
                )
            }

            Label("The 3D mesh stays on this phone", systemImage: "lock.fill")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(Color.white.opacity(0.5))
        }
    }

    private var subHint: String {
        if isDone { return "That’s every angle I need." }
        switch controller.guide.step {
        case .findFace: return "Phone at eye level, face in the oval."
        case .turnFirst, .turnBack: return "Keep going until the ring moves on."
        case .center, .capture: return "Eyes open, look right at me."
        }
    }

    private func failureView(_ message: String) -> some View {
        VStack(spacing: 16) {
            CendiCharacter(size: 110, cue: CendiCue(.reassure, then: .reassurance, id: "mesh-failed"))
                .frame(height: 120)
                .accessibilityHidden(true)
            Text("3D scan didn’t finish")
                .font(.system(size: 24, weight: .black, design: .rounded))
                .foregroundStyle(.white)
            Text(message)
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundStyle(EntryOnboardingStyle.mutedText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            if AVCaptureDevice.authorizationStatus(for: .video) == .denied {
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(EntryOnboardingStyle.purpleSoft)
                .frame(minHeight: 44)
            } else {
                Button {
                    EntryOnboardingHaptics.tap()
                    controller.retry()
                } label: {
                    EntryOnboardingPrimaryButtonLabel(title: "Try again", isActive: true, progress: 1)
                }
                .buttonStyle(EntryOnboardingTactileButtonStyle())
            }

            Button("Back") { onCancel() }
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundStyle(.white.opacity(0.7))
                .frame(maxWidth: .infinity, minHeight: 48)
        }
        .padding(28)
        .frame(maxWidth: 520)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// An ellipse whose path starts at 12 o'clock and runs clockwise, so a trimmed ring fills
/// from the top. (Rotating an `Ellipse` -90° instead turns a tall oval sideways.)
private struct TopStartEllipse: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.addRelativeArc(center: .zero, radius: 1, startAngle: .degrees(-90), delta: .degrees(360))
        }
        .applying(CGAffineTransform(translationX: rect.midX, y: rect.midY).scaledBy(x: rect.width / 2, y: rect.height / 2))
    }
}

// MARK: - Landmark map

/// Points estimated from the shape of the fitted mesh (ARKit names none of them),
/// in face-anchor space: metres, +y up, +z out of the face. Approximate by design.
struct FaceMeshLandmarks {
    let noseTip: SIMD3<Float>
    let chin: SIMD3<Float>
    /// Highest midline point of the mesh, around the mid forehead (not the hairline).
    let foreheadTop: SIMD3<Float>
    let leftEye: SIMD3<Float>
    let rightEye: SIMD3<Float>
    let cheekLeft: SIMD3<Float>
    let cheekRight: SIMD3<Float>
    let jawLeft: SIMD3<Float>
    let jawRight: SIMD3<Float>

    init?(_ capture: FaceMeshCapture) {
        let vertices = capture.vertices
        let midline = vertices.filter { abs($0.x) < 0.006 }
        guard let nose = vertices.max(by: { $0.z < $1.z }),
              var chin = midline.min(by: { $0.y < $1.y }),
              var top = midline.max(by: { $0.y < $1.y }) else { return nil }
        let eyeY = (capture.leftEye.y + capture.rightEye.y) / 2

        // Widest points in a thin horizontal band at a given height. The two extremes can sit
        // up to the band's height apart, which tilted the width lines, so both snap to the band's level.
        func extremes(atY y: Float) -> (SIMD3<Float>, SIMD3<Float>)? {
            let band = vertices.filter { abs($0.y - y) < 0.006 }
            guard var left = band.min(by: { $0.x < $1.x }), var right = band.max(by: { $0.x < $1.x }),
                  right.x - left.x > 0.02 else { return nil }
            left.y = y
            right.y = y
            return (left, right)
        }
        // Cheek level sits just below the eyes; the jaw a third of the way from chin to eyes.
        guard let cheeks = extremes(atY: eyeY - 0.025),
              let jaw = extremes(atY: chin.y + (eyeY - chin.y) * 0.33) else { return nil }

        // Same for the length line: top and chin come from a 12 mm wide midline strip,
        // so they share one x and the line runs straight down the middle.
        let midX = (top.x + chin.x) / 2
        top.x = midX
        chin.x = midX
        noseTip = nose
        self.chin = chin
        foreheadTop = top
        leftEye = SIMD3(capture.leftEye.x, eyeY, capture.leftEye.z)
        rightEye = SIMD3(capture.rightEye.x, eyeY, capture.rightEye.z)
        cheekLeft = cheeks.0
        cheekRight = cheeks.1
        jawLeft = jaw.0
        jawRight = jaw.1
    }

    var eyeSpacing: Float { simd_distance(leftEye, rightEye) }
    var cheekWidth: Float { simd_distance(cheekLeft, cheekRight) }
    var jawWidth: Float { simd_distance(jawLeft, jawRight) }
    var faceLength: Float { simd_distance(foreheadTop, chin) }
}

/// A proportion from the landmark map, described by its geometry only. There is
/// no population data for these 3D measurements, so no percentiles or rankings.
struct FaceMeshRatio: Identifiable, Equatable {
    let id: String
    let title: String
    /// Shown big, e.g. "84%" or "1.31×".
    let value: String
    /// One line, free on the map page.
    let summary: String
    /// Cendi's longer read on the explainer page: what the ratio is and where yours sits.
    let meaning: String
    /// The two measurements the ratio compares, in metres, drawn as bars on the map page.
    var bars: [(label: String, metres: Float)] = []
    /// How the ratio tends to read in more masculine vs more feminine faces.
    var dimorphism = ""
    /// The ideal or typical range, honestly hedged when no study sets one.
    var ideal = ""
    /// Short citation for the claims above, when one exists.
    var source: String? = nil

    static func == (lhs: FaceMeshRatio, rhs: FaceMeshRatio) -> Bool {
        lhs.id == rhs.id && lhs.value == rhs.value
    }
}

extension FaceMeshLandmarks {
    var ratios: [FaceMeshRatio] {
        guard cheekWidth > 0 else { return [] }
        let jaw = jawWidth / cheekWidth
        let length = faceLength / cheekWidth
        let eyes = eyeSpacing / cheekWidth
        let jawPercent = Int((jaw * 100).rounded())

        let jawSummary: String
        let jawShape: String
        switch jaw {
        case ..<0.8:
            jawSummary = "Clearly narrower than your cheekbones"
            jawShape = "your lower face tapers toward the chin, a V-shape"
        case ..<0.92:
            jawSummary = "A little narrower than your cheekbones"
            jawShape = "there’s a gentle taper from cheeks to chin"
        default:
            jawSummary = "Nearly as wide as your cheekbones"
            jawShape = "your lower face reads square and solid"
        }

        let eyesPercent = Int((eyes * 100).rounded())
        let lengthText = String(format: "%.2f", length)
        return [
            FaceMeshRatio(
                id: "jaw-cheek",
                title: "Jaw to cheek width",
                value: "\(jawPercent)%",
                summary: jawSummary,
                meaning: "How wide your jaw is at its corners compared with your cheekbones. Yours is \(jawPercent)%, so \(jawShape). Bone width barely moves, but leaner cheeks and a sharper jaw edge can change how it reads.",
                bars: [("Cheeks", cheekWidth), ("Jaw", jawWidth)],
                dimorphism: "Jaws tend to grow broader and more angular in men after puberty, so a higher number (a squarer lower face) usually reads more masculine. A lower number, with the cheekbones standing out over a tapering jaw, usually reads more feminine. In one study, how prominent the jaw looked was one of the bigger cues people used to judge masculinity.",
                ideal: "No study sets one ideal number. On this scan, under 80% reads tapered, 80 to 92% gently tapered and above 92% square. Which end suits you depends on the look you want, not a rule.",
                source: "Mogilski & Welling (2018), Frontiers in Psychology"
            ),
            FaceMeshRatio(
                id: "length-width",
                title: "Length to width",
                value: String(format: "%.2f×", length),
                summary: length >= 1 ? "Longer than it is wide" : "Wider than it is long",
                meaning: "Face length from mid-forehead to chin, divided by width at the cheekbones. Yours is \(lengthText)×. The 3D mesh stops below the hairline, so this isn’t your full face length. It helps when we pick hair and beard styles later.",
                bars: [("Width", cheekWidth), ("Length", faceLength)],
                dimorphism: "On average men’s faces are both longer and wider, with more growth in the chin and jaw, so male faces lean more rectangular. A longer, more angular face tends to read more masculine; a shorter, rounder one more feminine or youthful. The popular width-to-height “masculinity ratio” is disputed: reviews disagree on whether it differs by sex at all.",
                ideal: "No proven ideal. The “golden ratio” (1.62) gets quoted a lot, but studies haven’t backed it as a beauty rule; faces rated attractive tend to sit close to the average shape. Because this scan measures from mid-forehead, its number runs lower than a full-face measure.",
                source: "Ferrario et al. (1993), Journal of Anatomy · Kramer (2017), Evolution and Human Behavior · Pallett, Link & Lee (2010), Vision Research"
            ),
            FaceMeshRatio(
                id: "eyes-width",
                title: "Eye spacing to width",
                value: "\(eyesPercent)%",
                summary: "Pupil to pupil, as a share of face width",
                meaning: "The distance between your pupils as a share of your face width at the cheekbones. Yours is \(eyesPercent)%. That’s bone structure, so it shouldn’t change. I use it as an anchor: if it jumps between scans, the scan was off, not your face.",
                bars: [("Face", cheekWidth), ("Pupils", eyeSpacing)],
                dimorphism: "Small. Adult pupils sit about 63 mm apart on average, a little wider in men, but men’s faces are wider too, so the share barely differs by sex. Wider-set eyes can read softer and more youthful, closer-set eyes more intense. That’s how people tend to see it, not a rule.",
                ideal: "About 46% of face width was rated most attractive in a study that moved the eyes on real faces. It used women’s faces only and measured width differently from this scan, so compare loosely.",
                source: "Pallett, Link & Lee (2010), Vision Research · Dodgson (2004), SPIE"
            )
        ]
    }
}

/// Slowly turning holographic mesh with the estimated landmarks and measurement lines.
struct FaceMeshLandmarkMapView: View {
    let capture: FaceMeshCapture
    let landmarks: FaceMeshLandmarks
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var scene: SCNScene?

    static let eyeColor = UIColor.white
    static let noseColor = UIColor(red: 0.38, green: 0.94, blue: 0.71, alpha: 1)
    static let chinColor = UIColor(red: 0.96, green: 0.72, blue: 0.29, alpha: 1)
    static let cheekColor = UIColor(red: 0.70, green: 0.45, blue: 1, alpha: 1)
    static let jawColor = UIColor(red: 0.34, green: 0.84, blue: 1, alpha: 1)

    var body: some View {
        ZStack {
            if let scene {
                // SwiftUI's SceneView paints an opaque white backing; an SCNView can be clear.
                ClearSceneView(scene: scene)
                    .accessibilityElement()
                    .accessibilityLabel("3D landmark map of your face. Drag to rotate.")
            }
        }
        .onAppear { if scene == nil { scene = Self.makeScene(capture, landmarks: landmarks, animated: !reduceMotion) } }
    }

    private struct ClearSceneView: UIViewRepresentable {
        let scene: SCNScene

        func makeUIView(context: Context) -> SCNView {
            let view = SCNView(frame: .zero)
            view.backgroundColor = .clear
            view.isOpaque = false
            view.antialiasingMode = .multisampling4X
            view.allowsCameraControl = true
            view.scene = scene
            view.pointOfView = scene.rootNode.childNode(withName: "camera", recursively: false)
            return view
        }

        func updateUIView(_ uiView: SCNView, context: Context) {}
    }

    static func makeScene(_ capture: FaceMeshCapture, landmarks: FaceMeshLandmarks, animated: Bool) -> SCNScene {
        let scene = SCNScene()
        scene.background.contents = UIColor.clear
        let face = SCNNode()
        face.name = "face"
        scene.rootNode.addChildNode(face)

        let positions = capture.vertices.map { SCNVector3($0.x, $0.y, $0.z) }
        let normals = vertexNormals(capture.vertices, indices: capture.triangleIndices).map { SCNVector3($0.x, $0.y, $0.z) }
        let sources = [SCNGeometrySource(vertices: positions), SCNGeometrySource(normals: normals)]
        let element = SCNGeometryElement(indices: capture.triangleIndices, primitiveType: .triangles)

        let surface = SCNGeometry(sources: sources, elements: [element])
        let solid = SCNMaterial()
        solid.lightingModel = .physicallyBased
        solid.diffuse.contents = UIColor(red: 0.30, green: 0.18, blue: 0.58, alpha: 1)
        solid.roughness.contents = 0.45
        solid.emission.contents = UIColor(red: 0.12, green: 0.05, blue: 0.28, alpha: 1)
        solid.isDoubleSided = true
        surface.materials = [solid]
        let surfaceNode = SCNNode(geometry: surface)
        face.addChildNode(surfaceNode)

        // Hologram point cloud: every mesh vertex as a glowing dot.
        let pointElement = SCNGeometryElement(indices: Array(0..<Int32(positions.count)), primitiveType: .point)
        pointElement.pointSize = 3
        pointElement.minimumPointScreenSpaceRadius = 1
        pointElement.maximumPointScreenSpaceRadius = 2.2
        let cloud = SCNGeometry(sources: [SCNGeometrySource(vertices: positions)], elements: [pointElement])
        let cloudMaterial = SCNMaterial()
        cloudMaterial.lightingModel = .constant
        cloudMaterial.diffuse.contents = noseColor
        cloudMaterial.blendMode = .add
        cloud.materials = [cloudMaterial]
        let cloudNode = SCNNode(geometry: cloud)
        cloudNode.scale = SCNVector3(1.004, 1.004, 1.004)
        face.addChildNode(cloudNode)

        let wire = SCNGeometry(sources: sources, elements: [element])
        let wireMaterial = SCNMaterial()
        wireMaterial.lightingModel = .constant
        wireMaterial.fillMode = .lines
        wireMaterial.diffuse.contents = UIColor(red: 0.75, green: 0.55, blue: 1, alpha: 0.45)
        wire.materials = [wireMaterial]
        let wireNode = SCNNode(geometry: wire)
        wireNode.scale = SCNVector3(1.002, 1.002, 1.002)
        face.addChildNode(wireNode)

        // Builds up like a scan: dots first, then the wireframe, then the solid surface.
        if animated {
            cloudNode.opacity = 0
            wireNode.opacity = 0
            surfaceNode.opacity = 0
            cloudNode.runAction(.sequence([.fadeIn(duration: 0.6), .wait(duration: 1.6), .fadeOpacity(to: 0.35, duration: 0.8)]))
            wireNode.runAction(.sequence([.wait(duration: 0.6), .fadeIn(duration: 0.8)]))
            surfaceNode.runAction(.sequence([.wait(duration: 1.4), .fadeIn(duration: 1.0)]))
        }

        // A glowing scan band sweeping up and down the face.
        if animated, let minY = capture.vertices.map(\.y).min(), let maxY = capture.vertices.map(\.y).max(),
           let minX = capture.vertices.map(\.x).min(), let maxX = capture.vertices.map(\.x).max(),
           let minZ = capture.vertices.map(\.z).min(), let maxZ = capture.vertices.map(\.z).max() {
            // Sized to the face: a wider, deeper slab stuck out past the cheeks and read as a tilted line as the head swayed.
            let band = SCNBox(width: CGFloat(maxX - minX) + 0.004, height: 0.0008, length: CGFloat(maxZ - minZ) + 0.004, chamferRadius: 0)
            let bandMaterial = SCNMaterial()
            bandMaterial.lightingModel = .constant
            bandMaterial.diffuse.contents = noseColor.withAlphaComponent(0.55)
            bandMaterial.blendMode = .add
            band.materials = [bandMaterial]
            let bandNode = SCNNode(geometry: band)
            bandNode.position = SCNVector3((minX + maxX) / 2, minY, (minZ + maxZ) / 2)
            let up = SCNAction.moveBy(x: 0, y: CGFloat(maxY - minY), z: 0, duration: 1.8)
            up.timingMode = .easeInEaseOut
            bandNode.runAction(.repeatForever(.sequence([up, up.reversed()])))
            face.addChildNode(bandNode)
        }

        // Lines and markers always draw on top, so they read through the surface.
        let overlays = SCNNode()
        face.addChildNode(overlays)
        let lines: [(SIMD3<Float>, SIMD3<Float>, UIColor)] = [
            (landmarks.leftEye, landmarks.rightEye, eyeColor),
            (landmarks.cheekLeft, landmarks.cheekRight, cheekColor),
            (landmarks.jawLeft, landmarks.jawRight, jawColor),
            (landmarks.foreheadTop, landmarks.chin, noseColor)
        ]
        for (a, b, color) in lines {
            overlays.addChildNode(line(from: a, to: b, color: color.withAlphaComponent(0.85)))
        }
        let markers: [(SIMD3<Float>, UIColor)] = [
            (landmarks.leftEye, eyeColor), (landmarks.rightEye, eyeColor),
            (landmarks.noseTip, noseColor), (landmarks.foreheadTop, noseColor), (landmarks.chin, chinColor),
            (landmarks.cheekLeft, cheekColor), (landmarks.cheekRight, cheekColor),
            (landmarks.jawLeft, jawColor), (landmarks.jawRight, jawColor)
        ]
        for (index, (point, color)) in markers.enumerated() {
            let marker = SCNNode(geometry: SCNSphere(radius: 0.0034))
            marker.geometry?.firstMaterial = overlayMaterial(color)
            marker.renderingOrder = 10
            // Eye centres sit inside the eyeball; nudge those markers to the surface.
            marker.position = SCNVector3(point.x, point.y, point.z + (index < 2 ? 0.012 : 0.002))
            if animated {
                marker.scale = SCNVector3(0, 0, 0)
                marker.runAction(.sequence([
                    .wait(duration: 0.3 + Double(index) * 0.12),
                    .scale(to: 1.6, duration: 0.18),
                    .scale(to: 1, duration: 0.14)
                ]))
            }
            overlays.addChildNode(marker)
        }

        if animated {
            let sway = SCNAction.sequence([
                .rotateTo(x: 0, y: 0.6, z: 0, duration: 3.2, usesShortestUnitArc: true),
                .rotateTo(x: 0, y: -0.6, z: 0, duration: 3.2, usesShortestUnitArc: true)
            ])
            sway.timingMode = .easeInEaseOut
            face.runAction(.repeatForever(sway))
        }

        let key = SCNNode()
        key.light = SCNLight()
        key.light?.type = .directional
        key.light?.intensity = 900
        key.light?.color = UIColor(red: 0.85, green: 0.78, blue: 1, alpha: 1)
        key.eulerAngles = SCNVector3(-0.5, -0.6, 0)
        scene.rootNode.addChildNode(key)
        let rim = SCNNode()
        rim.light = SCNLight()
        rim.light?.type = .directional
        rim.light?.intensity = 700
        rim.light?.color = UIColor(red: 0.34, green: 0.84, blue: 1, alpha: 1)
        rim.eulerAngles = SCNVector3(0.2, 2.6, 0)
        scene.rootNode.addChildNode(rim)
        let fill = SCNNode()
        fill.light = SCNLight()
        fill.light?.type = .ambient
        fill.light?.intensity = 300
        scene.rootNode.addChildNode(fill)

        let camera = SCNNode()
        camera.name = "camera"
        camera.camera = SCNCamera()
        camera.camera?.zNear = 0.01
        camera.camera?.fieldOfView = 34
        camera.position = SCNVector3(0, 0, 0.44)
        scene.rootNode.addChildNode(camera)
        return scene
    }

    private static func overlayMaterial(_ color: UIColor) -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .constant
        material.diffuse.contents = color
        material.readsFromDepthBuffer = false
        material.writesToDepthBuffer = false
        return material
    }

    /// A thin cylinder between two points (SceneKit line primitives are 1 px).
    private static func line(from a: SIMD3<Float>, to b: SIMD3<Float>, color: UIColor) -> SCNNode {
        let lift = SIMD3<Float>(0, 0, 0.004)
        let start = a + lift, end = b + lift
        let cylinder = SCNCylinder(radius: 0.0007, height: CGFloat(simd_distance(start, end)))
        cylinder.firstMaterial = overlayMaterial(color)
        let node = SCNNode(geometry: cylinder)
        let mid = (start + end) / 2
        node.position = SCNVector3(mid.x, mid.y, mid.z)
        node.look(at: SCNVector3(end.x, end.y, end.z), up: SCNVector3(0, 0, 1), localFront: SCNVector3(0, 1, 0))
        node.renderingOrder = 9
        return node
    }

    /// Area-weighted vertex normals (ARKit gives none), so the surface shades as a solid.
    static func vertexNormals(_ vertices: [SIMD3<Float>], indices: [Int16]) -> [SIMD3<Float>] {
        var normals = [SIMD3<Float>](repeating: .zero, count: vertices.count)
        var index = 0
        while index + 2 < indices.count {
            let a = Int(indices[index]), b = Int(indices[index + 1]), c = Int(indices[index + 2])
            index += 3
            guard a < vertices.count, b < vertices.count, c < vertices.count else { continue }
            let normal = simd_cross(vertices[b] - vertices[a], vertices[c] - vertices[a])
            normals[a] += normal
            normals[b] += normal
            normals[c] += normal
        }
        return normals.map { simd_length($0) > 0 ? simd_normalize($0) : SIMD3(0, 0, 1) }
    }
}

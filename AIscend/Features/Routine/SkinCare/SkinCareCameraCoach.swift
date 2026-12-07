//
//  SkinCareCameraCoach.swift
//  AIscend
//
//  Optional front-camera coach for hands-on steps. Vision finds the face (landmarks)
//  and the fingertips (hand pose) on-device; the zone to rub is drawn over the user's
//  own face and the step timer only counts while fingertips are on a zone.
//  Frames are analysed in memory and dropped: nothing is recorded, saved or uploaded.
//  Opt-in per user; off, denied or unavailable falls back to Cendi's animated guide.
//
//  The simulator has no camera, so there it plays a synthetic face and fingertip
//  through the same zone and timer logic (clearly labelled), to exercise the UI.
//

import AVFoundation
import SwiftUI
import Vision

@MainActor
final class SkinCareCameraCoach: ObservableObject {
    enum Status: Equatable {
        case off, starting, running, denied, unavailable
    }

    @Published private(set) var status: Status = .off
    @Published private(set) var face: SkinCareFaceFrame?
    @Published private(set) var fingertips: [CGPoint] = []
    @Published private(set) var tracker = SkinCareRubTracker(zones: [], totalSeconds: 0)
    /// True while fingertips are on a zone (or within the short grace after one).
    @Published private(set) var isCounting = false
    /// Upright image size in pixels, for mapping points onto the preview.
    @Published private(set) var imageSize = CGSize(width: 720, height: 1280)

    #if targetEnvironment(simulator)
    let isSimulated = true
    #else
    let isSimulated = false
    #endif

    let capture = SkinCareCameraCapture()
    private var lastSampleAt: Double?
    private var lastFaceAt: Double = -.infinity
    private var simulationTask: Task<Void, Never>?
    private var trackerKey: String?

    /// How long the last face is kept while hands cover it.
    static let faceHoldSeconds = 1.5

    init() {
        capture.onSample = { [weak self] face, tips, size, time in
            Task { @MainActor in self?.ingest(face: face, tips: tips, imageSize: size, at: time) }
        }
    }

    var isActive: Bool { status == .running }
    var hasZones: Bool { !tracker.zones.isEmpty }

    /// Resets the zones for a new phase. `key` keeps the same phase from resetting on re-render.
    func prepare(key: String, zones: [SkinCareFaceZone], totalSeconds: Int) {
        guard key != trackerKey else { return }
        trackerKey = key
        tracker = SkinCareRubTracker(zones: zones, totalSeconds: Double(totalSeconds > 0 ? totalSeconds : 30))
        isCounting = false
    }

    func start() async {
        guard status == .off || status == .denied || status == .unavailable else { return }
        status = .starting
        if isSimulated {
            status = .running
            runSimulation()
            return
        }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: break
        case .notDetermined:
            guard await AVCaptureDevice.requestAccess(for: .video) else { status = .denied; return }
        default:
            status = .denied
            return
        }
        let started = await capture.start()
        status = started ? .running : .unavailable
    }

    func stop() {
        simulationTask?.cancel()
        simulationTask = nil
        capture.stop()
        status = .off
        face = nil
        fingertips = []
        isCounting = false
        lastSampleAt = nil
    }

    private func ingest(face newFace: SkinCareFaceFrame?, tips: [CGPoint], imageSize size: CGSize, at time: Double) {
        guard status == .running else { return }
        if size != imageSize { imageSize = size }
        if let newFace {
            face = newFace
            lastFaceAt = time
        } else if time - lastFaceAt > Self.faceHoldSeconds {
            face = nil
        }
        fingertips = tips
        let dt = lastSampleAt.map { time - $0 } ?? 0
        lastSampleAt = time
        guard hasZones else { isCounting = false; return }
        let touching = face?.zones(touchedBy: tips, among: tracker.zones) ?? []
        let update = tracker.update(touching: touching, dt: dt)
        isCounting = tracker.activeZone != nil
        if update.finishedAll {
            AIscendHaptics.success()
        } else if update.finished != nil {
            AIscendHaptics.mediumImpact()
        } else if update.entered != nil {
            AIscendHaptics.selection()
        }
    }

    /// Simulator only: a face in the middle of the frame and a fingertip that works each
    /// target zone in turn, wandering off between zones so the paused state shows too.
    private func runSimulation() {
        simulationTask?.cancel()
        simulationTask = Task { @MainActor [weak self] in
            let start = ProcessInfo.processInfo.systemUptime
            let face = SkinCareFaceFrame(box: CGRect(x: 0.24, y: 0.3, width: 0.52, height: 0.4))
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(80))
                guard !Task.isCancelled, let self else { return }
                let now = ProcessInfo.processInfo.systemUptime
                let t = now - start
                var tips: [CGPoint] = []
                // 1.2 s off the face every 6 s.
                if t.truncatingRemainder(dividingBy: 6) > 1.2, let zone = self.tracker.targetZone ?? self.tracker.zones.first {
                    let shape = face.ellipse(for: zone)
                    let a = t * 2 * .pi / 1.6
                    tips = [CGPoint(x: shape.center.x + shape.radii.width * 0.5 * cos(a),
                                    y: shape.center.y + shape.radii.height * 0.5 * sin(a))]
                } else {
                    tips = [CGPoint(x: 0.85, y: 0.85)]
                }
                self.ingest(face: face, tips: tips, imageSize: CGSize(width: 720, height: 1280), at: now)
            }
        }
    }
}

/// Owns the capture session and runs Vision off the main thread.
final class SkinCareCameraCapture: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    let session = AVCaptureSession()
    /// Face (nil if none), fingertip points, upright image size, monotonic time. Called on the vision queue.
    var onSample: ((SkinCareFaceFrame?, [CGPoint], CGSize, Double) -> Void)?

    private let sessionQueue = DispatchQueue(label: "uk.co.aiscend.skincare.coach.session")
    private let visionQueue = DispatchQueue(label: "uk.co.aiscend.skincare.coach.vision")
    private let output = AVCaptureVideoDataOutput()
    private var configured = false
    private var orientation: CGImagePropertyOrientation = .up
    private var lastVisionAt: Double = 0
    private let faceRequest = VNDetectFaceLandmarksRequest()
    private let handRequest: VNDetectHumanHandPoseRequest = {
        let request = VNDetectHumanHandPoseRequest()
        request.maximumHandCount = 2
        return request
    }()

    /// About 12 analyses a second: smooth enough for the timer, light on the battery.
    static let visionInterval = 0.08
    static let fingertipConfidence: Float = 0.3

    func start() async -> Bool {
        await withCheckedContinuation { continuation in
            sessionQueue.async { [self] in
                guard configure() else { continuation.resume(returning: false); return }
                if !session.isRunning { session.startRunning() }
                continuation.resume(returning: session.isRunning)
            }
        }
    }

    func stop() {
        sessionQueue.async { [self] in
            if session.isRunning { session.stopRunning() }
        }
    }

    private func configure() -> Bool {
        if configured { return true }
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        if session.canSetSessionPreset(.hd1280x720) { session.sessionPreset = .hd1280x720 }
        guard let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front),
              let input = try? AVCaptureDeviceInput(device: camera),
              session.canAddInput(input) else { return false }
        session.addInput(input)
        output.alwaysDiscardsLateVideoFrames = true
        output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange]
        output.setSampleBufferDelegate(self, queue: visionQueue)
        guard session.canAddOutput(output) else { return false }
        session.addOutput(output)
        // Upright and mirrored, like the preview, so Vision's points line up with what's shown.
        if let connection = output.connection(with: .video) {
            if connection.isVideoMirroringSupported {
                connection.automaticallyAdjustsVideoMirroring = false
                connection.isVideoMirrored = true
            }
            if connection.isVideoRotationAngleSupported(90) {
                connection.videoRotationAngle = 90
                orientation = .up
            } else {
                // Raw landscape buffer: let Vision rotate it instead.
                connection.isVideoMirrored = false
                orientation = .leftMirrored
            }
        }
        configured = true
        return true
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        let now = ProcessInfo.processInfo.systemUptime
        guard now - lastVisionAt >= Self.visionInterval,
              let pixels = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        lastVisionAt = now

        var size = CGSize(width: CVPixelBufferGetWidth(pixels), height: CVPixelBufferGetHeight(pixels))
        if orientation != .up { size = CGSize(width: size.height, height: size.width) }

        let handler = VNImageRequestHandler(cvPixelBuffer: pixels, orientation: orientation, options: [:])
        try? handler.perform([faceRequest, handRequest])

        let face = (faceRequest.results ?? []).max { $0.boundingBox.width < $1.boundingBox.width }.map(Self.frame)
        let tips = (handRequest.results ?? []).flatMap(Self.fingertips)
        onSample?(face, tips, size, now)
    }

    private static func frame(_ observation: VNFaceObservation) -> SkinCareFaceFrame {
        let box = observation.boundingBox
        func centre(_ region: VNFaceLandmarkRegion2D?) -> CGPoint? {
            guard let points = region?.normalizedPoints, !points.isEmpty else { return nil }
            let sum = points.reduce(CGPoint.zero) { CGPoint(x: $0.x + $1.x, y: $0.y + $1.y) }
            let inBox = CGPoint(x: sum.x / CGFloat(points.count), y: sum.y / CGFloat(points.count))
            return SkinCareCameraGeometry.topLeft(CGPoint(x: box.minX + inBox.x * box.width, y: box.minY + inBox.y * box.height))
        }
        let landmarks = observation.landmarks
        return SkinCareFaceFrame(
            box: SkinCareCameraGeometry.topLeft(box),
            leftEye: centre(landmarks?.leftEye),
            rightEye: centre(landmarks?.rightEye),
            nose: centre(landmarks?.nose),
            mouth: centre(landmarks?.outerLips)
        )
    }

    private static func fingertips(_ hand: VNHumanHandPoseObservation) -> [CGPoint] {
        let joints: [VNHumanHandPoseObservation.JointName] = [.indexTip, .middleTip, .ringTip]
        return joints.compactMap { joint in
            guard let point = try? hand.recognizedPoint(joint), point.confidence >= fingertipConfidence else { return nil }
            return SkinCareCameraGeometry.topLeft(point.location)
        }
    }
}

// MARK: - Camera stage

/// The user's own face with the zones drawn on it, or the simulator's stand-in.
struct SkinCareCameraStage: View {
    @ObservedObject var coach: SkinCareCameraCoach
    let tint: Color
    /// The step timer is running, so "paused" is worth saying when fingers are off the zone.
    let timerRunning: Bool
    /// Room kept clear at the bottom-right for the mini Cendi drawn over the corner.
    var bottomTrailingInset: CGFloat = 0

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                if coach.isSimulated {
                    simulatorFace
                } else {
                    ScanFaceGuidedCameraPreview(session: coach.capture.session, isMirrored: true)
                }
                TimelineView(.animation(minimumInterval: 1.0 / 20, paused: reduceMotion)) { context in
                    Canvas { canvas, size in
                        drawOverlay(in: &canvas, size: size, time: context.date.timeIntervalSinceReferenceDate)
                    }
                }
                .allowsHitTesting(false)
                hud
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 32, style: .continuous).stroke(tint.opacity(0.45), lineWidth: 1.5))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText)
    }

    private var simulatorFace: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: "1C1033"), Color(hex: "0B0618")], startPoint: .top, endPoint: .bottom)
            GeometryReader { proxy in
                if let face = coach.face {
                    let rect = SkinCareCameraGeometry.viewRect(face.box, imageSize: coach.imageSize, viewSize: proxy.size)
                    Ellipse()
                        .fill(Color(hex: "E9B9A0").opacity(0.22))
                        .overlay(Ellipse().stroke(Color.white.opacity(0.25), lineWidth: 1))
                        .frame(width: rect.width * 1.05, height: rect.height * 1.3)
                        .position(x: rect.midX, y: rect.midY)
                }
            }
            VStack {
                Spacer()
                Text("Simulator preview: no camera here")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.7))
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(Capsule().fill(.black.opacity(0.4)))
                    .padding(.bottom, 54)
            }
        }
    }

    private var hud: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: headline.symbol)
                Text(headline.text)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
            }
            .font(.system(size: 15, weight: .heavy, design: .rounded))
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(Capsule().fill(Color.black.opacity(0.5)))
            .overlay(Capsule().stroke(headline.color.opacity(0.7), lineWidth: 1))
            .padding(.top, 14)
            .animation(.easeOut(duration: 0.2), value: headline.text)

            Spacer()

            if coach.hasZones {
                HStack(spacing: 10) {
                    HStack(spacing: 4) {
                        ForEach(coach.tracker.zones) { zone in
                            Capsule()
                                .fill(Color.white.opacity(0.18))
                                .overlay(alignment: .leading) {
                                    GeometryReader { bar in
                                        Capsule().fill(AIscendTheme.Colors.accentMint)
                                            .frame(width: bar.size.width * coach.tracker.coverage(of: zone))
                                    }
                                }
                                .frame(height: 6)
                        }
                    }
                    Text("\(coach.tracker.coveredZones.count) of \(coach.tracker.zones.count) zones")
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .fixedSize()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Capsule().fill(Color.black.opacity(0.5)))
                .padding(.leading, 14)
                .padding(.trailing, 14 + bottomTrailingInset)
                .padding(.bottom, 14)
            }
        }
    }

    private var headline: (text: String, symbol: String, color: Color) {
        switch coach.status {
        case .starting: return ("Starting camera…", "camera", tint)
        case .denied, .unavailable, .off: return ("Camera off", "camera", tint)
        case .running: break
        }
        guard coach.face != nil else { return ("Bring your face into the frame", "face.dashed", AIscendTheme.Colors.accentAmber) }
        guard coach.hasZones else { return ("Follow Cendi for this part", "sparkles", tint) }
        if coach.tracker.isComplete { return ("Every zone covered. Nice.", "checkmark.circle.fill", AIscendTheme.Colors.accentMint) }
        if let active = coach.tracker.activeZone, coach.isCounting { return (active.title, "hand.point.up.left.fill", AIscendTheme.Colors.accentMint) }
        let target = coach.tracker.targetZone?.title ?? "the glowing zone"
        return (timerRunning ? "Paused. Fingertips on: \(target)" : "Rub here: \(target)", "hand.point.up.left", tint)
    }

    private var accessibilityText: String {
        guard coach.isActive else { return "Camera coach off" }
        return "Camera coach. \(headline.text). \(coach.tracker.coveredZones.count) of \(coach.tracker.zones.count) zones covered."
    }

    private func drawOverlay(in context: inout GraphicsContext, size: CGSize, time: Double) {
        guard let face = coach.face else { return }
        let target = coach.tracker.targetZone
        let pulse = reduceMotion ? 0.5 : 0.5 + 0.5 * sin(time * 2 * .pi / 1.4)
        for zone in coach.tracker.zones {
            let rect = SkinCareCameraGeometry.viewRect(face.ellipse(for: zone).rect, imageSize: coach.imageSize, viewSize: size)
            let shape = Path(ellipseIn: rect)
            let covered = coach.tracker.coverage(of: zone)
            let isActive = zone == coach.tracker.activeZone && coach.isCounting
            if covered >= 1 {
                context.fill(shape, with: .color(AIscendTheme.Colors.accentMint.opacity(0.28)))
                context.stroke(shape, with: .color(AIscendTheme.Colors.accentMint.opacity(0.8)), lineWidth: 2)
            } else if zone == target || isActive {
                var glow = context
                glow.addFilter(.blur(radius: 8))
                glow.stroke(shape, with: .color(tint.opacity(0.4 + 0.4 * pulse)), lineWidth: 6)
                context.fill(shape, with: .color((isActive ? AIscendTheme.Colors.accentMint : tint).opacity(0.12 + 0.3 * covered)))
                context.stroke(shape, with: .color(.white.opacity(0.9)), style: StrokeStyle(lineWidth: 2.5, dash: isActive ? [] : [8, 6]))
            } else {
                context.fill(shape, with: .color(AIscendTheme.Colors.accentMint.opacity(0.25 * covered)))
                context.stroke(shape, with: .color(.white.opacity(0.3)), style: StrokeStyle(lineWidth: 1.5, dash: [5, 5]))
            }
        }
        for tip in coach.fingertips {
            let point = SkinCareCameraGeometry.viewPoint(tip, imageSize: coach.imageSize, viewSize: size)
            let dot = Path(ellipseIn: CGRect(x: point.x - 7, y: point.y - 7, width: 14, height: 14))
            var glow = context
            glow.addFilter(.blur(radius: 6))
            glow.fill(dot, with: .color(AIscendTheme.Colors.accentMint))
            context.fill(dot, with: .color(.white))
        }
    }
}

/// Shown once before the camera turns on: what it does and that nothing leaves the phone.
struct SkinCareCameraIntroSheet: View {
    let tint: Color
    let onTurnOn: () -> Void
    let onNotNow: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(spacing: 12) {
                Image(systemName: "camera.viewfinder")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(tint)
                    .frame(width: 48, height: 48)
                    .background(Circle().fill(tint.opacity(0.16)))
                Text("Rub along with your camera")
                    .font(.system(size: 22, weight: .black, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: 10) {
                bullet("face.smiling", "See your own face with the zone to rub glowing on it.")
                bullet("hand.point.up.left", "The timer only counts while your fingertips are on a zone.")
                bullet("checkmark.circle", "Each zone fills as you go, with a tap when it's done.")
                bullet("lock.fill", "Everything runs on this iPhone. Nothing is recorded, saved or uploaded.")
            }
            Text("Prop your phone up at face height. You can turn the camera off any time.")
                .font(.system(size: 13.5, weight: .medium, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button(action: onTurnOn) {
                Text("Turn on camera")
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.black)
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .background(Capsule().fill(Color.white))
            }
            .buttonStyle(PressableScaleButtonStyle(pressedScale: 0.97, pressedOpacity: 0.9))
            .accessibilityIdentifier("skin-session-camera-on")
            Button(action: onNotNow) {
                Text("Not now, follow Cendi")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
            }
            .buttonStyle(.plain)
        }
        .padding(AIscendTheme.Spacing.large)
        .padding(.top, 12)
        .background(AIscendBackdrop().ignoresSafeArea())
        // .medium was too short: the title slid under the drag indicator.
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .preferredColorScheme(.dark)
    }

    private func bullet(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 22)
            Text(text)
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary.opacity(0.9))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

import AVFoundation
import SwiftUI

struct EntrySymmetryOnboardingPage: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Binding var result: SymmetryAnalysisResult?
    /// The goal picked on the goals page; it chooses the free step.
    var goal: AnalysisGoal? = nil
    let onContinue: () -> Void
    /// Continues onboarding without a baseline when analysis can't run.
    var onSkip: (() -> Void)? = nil

    @StateObject private var network = NetworkStatusMonitor()
    @State private var failure: SymmetryFailure?

    @State private var image: UIImage?
    @State private var imageData: Data?
    @State private var errorMessage: String?
    @State private var isWorking = false
    @State private var showingConsent = false
    @State private var isRecordingConsent = false
    @State private var revealedScore: Double = 0
    @State private var scanProgress: CGFloat = 0
    @State private var analysisStage = 0
    @State private var stageTask: Task<Void, Never>?
    @State private var displayedScore: Double = 0
    @State private var featureBarsVisible = false
    /// After the scan returns: Cendi "does the maths" for a beat before results.
    @State private var isCrunching = false
    @State private var scanStart = Date()
    /// A short beat so the score lands before Continue unlocks (matches the flow's moment lock).
    @State private var canContinue = false
    /// Face-tracking phones run one 3D scan that also gives the symmetry photo.
    @State private var showingMeshScan = false
    @State private var prefersPhoto = false
    /// Scans that ended without a readable face (cancelled, failed, or no face in the frame).
    /// The photo picker is offered only after a retry, never as a first-choice escape.
    @State private var failedScans = 0
    /// Intro rows shown so far; Start appears once they've all landed.
    @State private var introRevealed = 0

    /// Long enough to watch the face fold along its midline and get measured.
    private static let scanSeconds: Double = 8
    private let analysisStages = [
        "Finding your face",
        "Mapping your landmarks",
        "Folding along your midline",
        "Measuring left vs right",
        "Scoring your balance"
    ]

    private struct Draft: Codable {
        let image: Data?
    }

    /// The photo the user picked for their symmetry baseline, reused later as the
    /// Best Self upload so they are not asked for the same face photo twice.
    static func savedBaselineCapture() -> EntryFaceScanCapture? {
        guard let directory = try? ScanCaptureDraftStore.directory(userID: nil),
              let data = try? Data(contentsOf: directory.appendingPathComponent("symmetry-draft.json")),
              let draft = try? JSONDecoder().decode(Draft.self, from: data),
              let imageData = draft.image,
              let image = UIImage(data: imageData) else { return nil }
        return EntryFaceScanCapture(image: image, imageData: imageData)
    }

    private func persistDraft() throws {
        let directory = try ScanCaptureDraftStore.directory(userID: nil)
        let draft = Draft(image: imageData)
        try JSONEncoder().encode(draft).write(
            to: directory.appendingPathComponent("symmetry-draft.json"),
            options: [.atomic, .completeFileProtection]
        )
    }

    var body: some View {
        Group {
            if let result {
                resultView(result)
            // A photo left over from an earlier run (symmetry-draft.json) must not skip the scan.
            } else if FaceMeshScan.isSupported, !prefersPhoto {
                combinedScanIntro
            } else {
                ScanCapturePageView(
                    title: "Add a clear face photo",
                    subtitle: "We’ll map your landmarks next. No account is required.",
                    image: image,
                    symbol: "face.smiling",
                    guide: .front,
                    buttonTitle: "Choose photo",
                    stepTitle: "Your first baseline",
                    flowTitle: "Symmetry",
                    showsSideProfileStep: false,
                    showsTopBar: false,
                    onBack: nil,
                    onClose: clearPhoto,
                    onPickImage: { picked, data in
                        usePicked(picked, data)
                    },
                    onContinue: requestConsentOrAnalyze,
                    continueTitle: isWorking ? "Analyzing…" : "See my symmetry",
                    isContinueEnabled: !isWorking,
                    footnote: failure == nil ? errorMessage : nil,
                    showsBackdrop: false,
                    showsProgressStrip: false
                )
            }
        }
        .overlay(alignment: .bottom) {
            if let failure, !isWorking {
                failurePanel(failure)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 12)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.86), value: failure)
        .onChange(of: network.isOnline) { wasOnline, isOnline in
            // Came back online after an offline failure: retry automatically.
            guard isOnline, !wasOnline, failure == .offline, imageData != nil, Self.hasConsent else { return }
            Task { await analyze() }
        }
        .task {
            // Also loads with a saved result, so the results hero can show the photo.
            guard imageData == nil,
                  let directory = try? ScanCaptureDraftStore.directory(userID: nil),
                  let data = try? Data(contentsOf: directory.appendingPathComponent("symmetry-draft.json")),
                  let draft = try? JSONDecoder().decode(Draft.self, from: data) else { return }
            imageData = draft.image
            image = draft.image.flatMap(UIImage.init(data:))
        }
        .overlay {
            if isWorking {
                if isCrunching {
                    EntrySymmetryCrunchOverlay()
                        .transition(.opacity)
                } else {
                    analyzingOverlay
                }
            }
        }
        .onDisappear {
            stageTask?.cancel()
            stageTask = nil
        }
        #if DEBUG
        // Screenshots of the scan loader / Cendi crunch without a live analysis.
        .onAppear {
            guard let arg = ProcessInfo.processInfo.arguments.first(where: { $0.hasPrefix("--uitest-symmetry-overlay=") }) else { return }
            isWorking = true
            isCrunching = arg.hasSuffix("crunch")
            if !isCrunching { startAnalysisAnimation() }
        }
        #endif
        .fullScreenCover(isPresented: $showingMeshScan) {
            FaceMeshScanFlowView(
                onCaptured: useMeshScan,
                onCancel: {
                    showingMeshScan = false
                    failedScans += 1
                }
            )
        }
        // Permission is asked once, on tap, with the full disclosure, instead of a
        // wall of text and a toggle sitting on the photo page.
        .sheet(isPresented: $showingConsent) {
            ScanFaceDataConsentView(
                isWorking: isRecordingConsent,
                onAgree: {
                    Task { await acceptConsentAndAnalyze() }
                },
                onCancel: { showingConsent = false }
            )
            .presentationDetents([.height(340), .large])
            .presentationDragIndicator(.visible)
        }
    }

    // MARK: One scan, both results

    private typealias IntroRow = (symbol: String, title: String, detail: String)
    private static let introResults: [IntroRow] = [
        ("square.split.2x1", "Symmetry score", "Left vs right, along your real midline."),
        ("cube.transparent", "3D face map", "Your proportions in millimetres, plus 3 free ratios.")
    ]
    private static let introSteps: [IntroRow] = [
        ("face.smiling", "Look", "Phone at eye level, arm’s length away."),
        ("arrow.left.and.right", "Turn", "Slowly left, then slowly right."),
        ("scope", "Hold", "Back to centre and hold still.")
    ]

    private var combinedScanIntro: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        Image(systemName: "timer")
                        Text("FACE SCAN · ABOUT 10 SECONDS")
                            .tracking(1.4)
                    }
                    .font(.system(size: 12, weight: .black, design: .rounded))
                    .foregroundStyle(EntryOnboardingStyle.mint)
                    Text("One scan, both results")
                        .font(.system(size: 30, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    Text("Turn your head once and I get your symmetry and a 3D map of your face from the same scan.")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(EntryOnboardingStyle.mutedText)
                        .fixedSize(horizontal: false, vertical: true)
                }

                scanHero
                    .frame(maxWidth: .infinity)

                introSection("WHAT YOU GET") {
                    HStack(alignment: .top, spacing: 10) {
                        ForEach(Array(Self.introResults.enumerated()), id: \.offset) { index, row in
                            resultPreviewCard(row)
                                .introReveal(introRevealed > index)
                        }
                    }
                }

                introSection("HOW IT WORKS") {
                    introStepper
                }

                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(EntryOnboardingStyle.mint)
                        .frame(width: 18)
                    Text("The 3D mesh stays on this phone. Only the front photo is analysed, and only with your OK.")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(EntryOnboardingStyle.mutedText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
                .opacity(introRevealed >= introRowCount ? 1 : 0)

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) { introTips }
                    VStack(alignment: .leading, spacing: 8) { introTips }
                }
                .opacity(introRevealed >= introRowCount ? 1 : 0)

                Button {
                    EntryOnboardingHaptics.tap()
                    errorMessage = nil
                    showingMeshScan = true
                } label: {
                    EntryOnboardingPrimaryButtonLabel(title: failedScans == 0 ? "Start my face scan" : "Scan again", isActive: true, progress: 1)
                }
                .buttonStyle(EntryOnboardingTactileButtonStyle())
                .opacity(introRevealed >= introRowCount ? 1 : 0.35)
                .disabled(introRevealed < introRowCount)
                .accessibilityIdentifier("symmetry-start-combined-scan")

                // The scan is the step. A photo is only the way through when it can't run.
                if showsPhotoFallback {
                    Button {
                        EntryOnboardingHaptics.tap()
                        AnalyticsManager.logRaw("onboarding_face_mesh_scan", parameters: ["result": "photo_fallback", "failed_scans": "\(failedScans)"])
                        prefersPhoto = true
                    } label: {
                        Text("Use a photo instead")
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.7))
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("symmetry-photo-fallback")
                }

                if let errorMessage {
                    Text(errorMessage)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(EntryOnboardingStyle.mutedText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: 560, alignment: .leading)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 22)
            .padding(.vertical, 16)
        }
        .task {
            // Rows land one by one; a retry after a failed scan shows everything at once.
            guard introRevealed < introRowCount else { return }
            guard !reduceMotion, failedScans == 0 else { introRevealed = introRowCount; return }
            try? await Task.sleep(for: .seconds(1.2))
            for count in 1...introRowCount {
                guard !Task.isCancelled else { return }
                withAnimation(.spring(response: 0.45, dampingFraction: 0.82)) { introRevealed = count }
                EntryOnboardingHaptics.selection()
                try? await Task.sleep(for: .seconds(0.7))
            }
        }
        // Tap anywhere to show the rest now.
        .simultaneousGesture(TapGesture().onEnded {
            guard introRevealed < introRowCount else { return }
            withAnimation(.spring(response: 0.45, dampingFraction: 0.82)) { introRevealed = introRowCount }
        })
    }

    private var introRowCount: Int { Self.introResults.count + Self.introSteps.count }

    private func introSection<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.system(size: 12, weight: .black, design: .rounded))
                .tracking(1.4)
                .foregroundStyle(EntryOnboardingStyle.mutedText)
                .accessibilityAddTraits(.isHeader)
            content()
        }
    }

    /// One of the two things the scan gives back.
    private func resultPreviewCard(_ row: IntroRow) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: row.symbol)
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(Circle().fill(EntryOnboardingStyle.primaryGradient))
                .shadow(color: EntryOnboardingStyle.purple.opacity(0.5), radius: 8)
            Text(row.title)
                .font(.system(size: 16, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
            Text(row.detail)
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(EntryOnboardingStyle.mutedText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(LinearGradient(colors: [EntryOnboardingStyle.purple.opacity(0.2), EntryOnboardingStyle.panelStrong], startPoint: .topLeading, endPoint: .bottomTrailing))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(LinearGradient(colors: [EntryOnboardingStyle.purpleSoft.opacity(0.5), EntryOnboardingStyle.mint.opacity(0.15)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
    }

    /// Look → Turn → Hold, three numbered stops on one track.
    private var introStepper: some View {
        let steps = Self.introSteps
        let offset = Self.introResults.count
        return VStack(spacing: 10) {
            HStack(spacing: 0) {
                ForEach(Array(steps.enumerated()), id: \.offset) { index, row in
                    let lit = introRevealed > offset + index
                    ZStack {
                        Circle().fill(lit ? AnyShapeStyle(EntryOnboardingStyle.primaryGradient) : AnyShapeStyle(EntryOnboardingStyle.panelStrong))
                        Circle().stroke(EntryOnboardingStyle.purpleSoft.opacity(lit ? 0.7 : 0.25), lineWidth: 1)
                        Image(systemName: row.symbol)
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(lit ? Color.white : EntryOnboardingStyle.mutedText)
                    }
                    .frame(width: 40, height: 40)
                    .frame(maxWidth: .infinity)
                }
            }
            // The track runs between the first and last stop, behind the circles.
            .background {
                GeometryReader { geo in
                    let lit = CGFloat(min(max(introRevealed - offset - 1, 0), steps.count - 1)) / CGFloat(steps.count - 1)
                    let start = geo.size.width / CGFloat(steps.count * 2)
                    let span = geo.size.width - start * 2
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.1)).frame(width: span, height: 3)
                        Capsule().fill(EntryOnboardingStyle.mint).frame(width: span * lit, height: 3)
                    }
                    .offset(x: start, y: geo.size.height / 2 - 1.5)
                }
            }
            HStack(alignment: .top, spacing: 8) {
                ForEach(Array(steps.enumerated()), id: \.offset) { index, row in
                    VStack(spacing: 3) {
                        Text("\(index + 1). \(row.title)")
                            .font(.system(size: 15, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                        Text(row.detail)
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundStyle(EntryOnboardingStyle.mutedText)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .top)
                    .introReveal(introRevealed > offset + index)
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .padding(.vertical, 16)
        .padding(.horizontal, 10)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(EntryOnboardingStyle.panelStrong))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(EntryOnboardingStyle.panelStroke, lineWidth: 1))
    }

    @ViewBuilder private var introTips: some View {
        let tips = [("sun.max.fill", "Good light"), ("eyeglasses", "Glasses off"), ("scissors", "Hair off forehead")]
        ForEach(Array(tips.enumerated()), id: \.offset) { _, tip in
            Label(tip.1, systemImage: tip.0)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(.white.opacity(0.8))
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(Capsule().fill(Color.white.opacity(0.07)))
                .overlay(Capsule().stroke(EntryOnboardingStyle.mint.opacity(0.25), lineWidth: 1))
        }
    }

    /// Cendi demonstrating the scan inside counter-rotating rings.
    private var scanHero: some View {
        ZStack {
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { timeline in
                let t = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate
                ZStack {
                    Circle()
                        .fill(RadialGradient(colors: [EntryOnboardingStyle.purple.opacity(0.4), .clear], center: .center, startRadius: 6, endRadius: 110))
                        .frame(width: 220, height: 220)
                    Circle()
                        .stroke(EntryOnboardingStyle.purpleSoft.opacity(0.35), style: StrokeStyle(lineWidth: 1.4, dash: [2, 6]))
                        .frame(width: 184, height: 184)
                        .rotationEffect(.degrees(t * 16))
                    Circle()
                        .trim(from: 0, to: 0.2)
                        .stroke(EntryOnboardingStyle.mint, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .shadow(color: EntryOnboardingStyle.mint.opacity(0.8), radius: 6)
                        .frame(width: 160, height: 160)
                        .rotationEffect(.degrees(-t * 120))
                }
            }
            CendiCharacter(size: 118, cue: CendiCue(.demonstrateScan, then: .listening, id: "combined-scan"), showsHalo: false)
        }
        .frame(height: 180)
        .accessibilityHidden(true)
    }

    private var showsPhotoFallback: Bool {
        failedScans >= 2 || [.denied, .restricted].contains(AVCaptureDevice.authorizationStatus(for: .video))
    }

    /// Keeps the mesh for the 3D map page, and sends the scan's front frame through the same
    /// prep and face check as a picked photo before the symmetry analysis.
    private func useMeshScan(_ capture: FaceMeshCapture) {
        showingMeshScan = false
        let mapped = FaceMeshLandmarks(capture) != nil
        // Only a mapped scan earns the 3D map page; otherwise the flow leaves it out.
        if mapped { FaceMeshScan.lastCapture = capture }
        AnalyticsManager.logRaw("onboarding_face_mesh_scan", parameters: ["result": mapped ? "mapped" : "unmapped", "source": "combined"])
        guard let photo = capture.frontPhoto else {
            frontPhotoUnreadable()
            return
        }
        Task { @MainActor in
            let prepared = await Task.detached(priority: .userInitiated) {
                photo.aiscendPreparedScanImage(cropToPortrait: true, encoding: .jpeg)
            }.value
            guard let prepared, await ScanPhotoLocalCheck.issue(in: prepared.image, slot: .front) == nil else {
                frontPhotoUnreadable()
                return
            }
            usePicked(prepared.image, prepared.data)
            requestConsentOrAnalyze()
        }
    }

    /// First miss: scan again. Only after a retry does the photo picker take over.
    private func frontPhotoUnreadable() {
        failedScans += 1
        guard showsPhotoFallback else {
            errorMessage = "I couldn’t get a clear look at your face. Try once more in brighter, even light, looking straight at me at the end."
            return
        }
        prefersPhoto = true
        // Any photo here is a leftover from an earlier run; ask for a fresh one.
        clearPhoto()
        errorMessage = FaceMeshScan.lastCapture == nil
            ? "Add a clear front photo for your symmetry score."
            : "Your 3D map is saved. Add a clear front photo for your symmetry score."
    }

    private func usePicked(_ picked: UIImage, _ data: Data) {
        image = picked
        imageData = data
        errorMessage = nil
        do {
            try persistDraft()
        } catch {
            errorMessage = "Could not save this photo. Support code: LOCAL_PHOTO_SAVE"
        }
    }

    private static var hasConsent: Bool {
        ScanFaceDataConsentStore.hasValidConsent(for: nil)
    }

    private func requestConsentOrAnalyze() {
        guard imageData != nil, !isWorking else { return }
        if Self.hasConsent {
            Task { await analyze() }
        } else {
            EntryOnboardingHaptics.tap()
            showingConsent = true
        }
    }

    @MainActor private func acceptConsentAndAnalyze() async {
        isRecordingConsent = true
        await ScanFaceDataConsentStore.recordConsent(for: nil)
        isRecordingConsent = false
        showingConsent = false
        // Let the sheet finish closing before the analysis overlay covers the page.
        try? await Task.sleep(for: .milliseconds(350))
        await analyze()
    }

    private func failurePanel(_ failure: SymmetryFailure) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: failure.symbol)
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(EntryOnboardingStyle.purpleSoft)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(EntryOnboardingStyle.purple.opacity(0.18)))
                VStack(alignment: .leading, spacing: 4) {
                    Text(failure.title)
                        .font(.system(size: 18, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                    Text(failure.message)
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(EntryOnboardingStyle.mutedText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if failure == .offline {
                HStack(spacing: 8) {
                    SwiftUI.ProgressView().tint(EntryOnboardingStyle.purpleSoft)
                    Text("Waiting for connection — we’ll retry automatically")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(Color.white.opacity(0.55))
                }
            }

            HStack(spacing: 10) {
                if let onSkip {
                    Button {
                        EntryOnboardingHaptics.tap()
                        AnalyticsManager.logRaw("symmetry_baseline_skipped", parameters: ["reason": failure.analyticsReason])
                        onSkip()
                    } label: {
                        Text("Skip for now")
                            .font(.system(size: 15, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                            .background(Capsule().fill(Color.white.opacity(0.09)))
                    }
                    .buttonStyle(EntryOnboardingTactileButtonStyle())
                }

                Button {
                    EntryOnboardingHaptics.advance()
                    Task { await analyze() }
                } label: {
                    Text("Try again")
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .background(Capsule().fill(EntryOnboardingStyle.primaryGradient))
                }
                .buttonStyle(EntryOnboardingTactileButtonStyle())
                .disabled(failure == .offline && !network.isOnline)
                .opacity(failure == .offline && !network.isOnline ? 0.5 : 1)
            }
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(Color(red: 0.06, green: 0.04, blue: 0.11).opacity(0.98))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .stroke(EntryOnboardingStyle.purpleSoft.opacity(0.28), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.5), radius: 24, y: 10)
    }

    private var analyzingOverlay: some View {
        ZStack {
            // Fully opaque, so the photo page underneath never ghosts through.
            EntryOnboardingStyle.canvas.ignoresSafeArea()
            RadialGradient(
                colors: [AIscendTheme.Colors.accentPrimary.opacity(0.4), .clear],
                center: UnitPoint(x: 0.5, y: 0.32),
                startRadius: 10,
                endRadius: 380
            )
            .ignoresSafeArea()

            VStack(spacing: 22) {
                HStack(spacing: 8) {
                    Circle()
                        .fill(EntryOnboardingStyle.mint)
                        .frame(width: 7, height: 7)
                        .shadow(color: EntryOnboardingStyle.mint, radius: 4)
                    Text("SYMMETRY SCAN")
                        .tracking(1.6)
                    Spacer(minLength: 0)
                    // Tracks the presentation; holds just short of 100 if the server is slower.
                    TimelineView(.animation(minimumInterval: 0.05, paused: reduceMotion)) { context in
                        let fraction = reduceMotion ? 1 : min(context.date.timeIntervalSince(scanStart) / Self.scanSeconds, 0.97)
                        Text("\(Int((fraction * 100).rounded()))%")
                            .monospacedDigit()
                            .foregroundStyle(.white)
                    }
                }
                .font(.system(size: 12, weight: .black, design: .rounded))
                .foregroundStyle(EntryOnboardingStyle.purpleSoft)
                .frame(maxWidth: 320)

                FaceScanPhotoScanner(image: image, progress: scanProgress, cornerRadius: 32, showsSymmetryMirror: true)
                    .frame(maxWidth: 320, maxHeight: 430)

                VStack(alignment: .leading, spacing: 16) {
                    GeometryReader { geometry in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.10))
                            Capsule()
                                .fill(EntryOnboardingStyle.primaryGradient)
                                .frame(width: geometry.size.width * scanProgress)
                                .shadow(color: EntryOnboardingStyle.purpleSoft.opacity(0.6), radius: 6)
                        }
                    }
                    .frame(height: 6)

                    FaceScanStageList(titles: analysisStages, activeIndex: analysisStage)
                }
                .frame(maxWidth: 320, alignment: .leading)
            }
            .padding(.horizontal, 28)
        }
        .transition(.opacity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(analysisStages[min(analysisStage, analysisStages.count - 1)])
    }

    private func resultView(_ result: SymmetryAnalysisResult) -> some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 30) {
                VStack(spacing: 6) {
                    Text("YOUR SYMMETRY BASELINE")
                        .font(.system(size: 12, weight: .black, design: .rounded))
                        .tracking(1.6)
                        .foregroundStyle(EntryOnboardingStyle.purpleSoft)
                    Text("Here’s where you start")
                        .font(.system(size: 28, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                }
                .padding(.top, 8)

                resultHero(score: result.score)

                if let bestPoint = result.best_point, let weakestPoint = result.weakest_point {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 8) {
                            Image(systemName: "arrow.left.and.right")
                            Text("LEFT VS RIGHT")
                                .tracking(1.4)
                        }
                        .font(.system(size: 11, weight: .black, design: .rounded))
                        .foregroundStyle(EntryOnboardingStyle.mutedText)

                        HStack(spacing: 12) {
                            symmetryPointTile(title: "Strongest", point: bestPoint, symbol: "sparkles", tint: EntryOnboardingStyle.mint, delay: 0.25)
                            symmetryPointTile(title: "Most room", point: weakestPoint, symbol: "scope", tint: AIscendTheme.Colors.accentAmber, delay: 0.45)
                        }

                        Text("Each area is scored out of 100 for how closely your left and right sides match. Small differences are normal: no face is perfectly symmetric.")
                            .font(.system(size: 13, weight: .medium, design: .rounded))
                            .foregroundStyle(EntryOnboardingStyle.mutedText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } else {
                    Text("Retake this baseline to add strongest and weakest feature detail.")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(EntryOnboardingStyle.mutedText)
                        .multilineTextAlignment(.center)
                }

                HStack(alignment: .top, spacing: 14) {
                    Image(systemName: "figure.stand")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(EntryOnboardingStyle.purpleSoft)
                        .frame(width: 40, height: 40)
                        .background(Circle().fill(EntryOnboardingStyle.purple.opacity(0.18)))

                    let step = SymmetryFreeStep.action(goal: goal, weakestPoint: result.weakest_point?.name)
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 6) {
                            Text("YOUR FIRST STEP")
                                .font(.system(size: 10.5, weight: .black, design: .rounded))
                                .tracking(0.8)
                                .foregroundStyle(EntryOnboardingStyle.mint)
                            Text("FREE")
                                .font(.system(size: 9.5, weight: .black, design: .rounded))
                                .tracking(0.8)
                                .foregroundStyle(.black)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(EntryOnboardingStyle.mint))
                        }
                        Text(step.title)
                            .font(.system(size: 16, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(step.howTo)
                            .font(.system(size: 14, weight: .medium, design: .rounded))
                            .foregroundStyle(EntryOnboardingStyle.mutedText)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(step.benefit)
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundStyle(Color.white.opacity(0.5))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .padding(16)
                .background(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(LinearGradient(colors: [EntryOnboardingStyle.purple.opacity(0.16), EntryOnboardingStyle.panelStrong], startPoint: .topLeading, endPoint: .bottomTrailing))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(LinearGradient(colors: [EntryOnboardingStyle.mint.opacity(0.4), EntryOnboardingStyle.purpleSoft.opacity(0.2)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
                )

                Text("Lighting, angle and expression can shift a photo-based baseline.")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.42))
                    .multilineTextAlignment(.center)

                Button {
                    guard canContinue else { return }
                    EntryOnboardingHaptics.advance()
                    onContinue()
                } label: {
                    EntryOnboardingPrimaryButtonLabel(title: canContinue ? "Continue" : "Keep reading…", isActive: canContinue, progress: 1)
                }
                .buttonStyle(EntryOnboardingTactileButtonStyle())
                .accessibilityIdentifier("symmetry-onboarding-continue")
            }
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 24)
            .padding(.vertical, 20)
        }
        .task(id: result.score) {
            revealedScore = 0
            displayedScore = 0
            featureBarsVisible = false
            canContinue = false
            withAnimation(reduceMotion ? nil : .spring(response: 1.2, dampingFraction: 0.9).delay(0.15)) {
                revealedScore = result.score
                featureBarsVisible = true
            }
            guard !reduceMotion else {
                displayedScore = result.score
                try? await Task.sleep(for: .seconds(1.2))
                guard !Task.isCancelled else { return }
                canContinue = true
                return
            }
            // The digits fall into place alongside the ring instead of ticking up.
            try? await Task.sleep(for: .milliseconds(200))
            guard !Task.isCancelled else { return }
            displayedScore = result.score
            try? await Task.sleep(for: .seconds(1.8))
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { canContinue = true }
        }
    }

    /// A plain-language band for the score. Descriptive only, not a percentile.
    private func balanceLabel(_ score: Double) -> String {
        switch score {
        case 85...: "Highly balanced"
        case 70..<85: "Well balanced"
        case 55..<70: "Moderately balanced"
        default: "Room to balance"
        }
    }

    /// The four bands behind `balanceLabel`, with a marker where this score sits.
    private func balanceScale(_ score: Double) -> some View {
        let bands: [(title: String, lower: Double, upper: Double)] = [
            ("Room", 0, 55), ("Moderate", 55, 70), ("Well", 70, 85), ("Highly", 85, 100)
        ]
        let shown = min(max(revealedScore, 0), 100)
        let index = bands.lastIndex { shown >= $0.lower } ?? 0
        let band = bands[index]
        let position = (Double(index) + (shown - band.lower) / max(band.upper - band.lower, 1)) / Double(bands.count)
        let current = bands.lastIndex { score >= $0.lower } ?? 0
        return VStack(spacing: 6) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    HStack(spacing: 3) {
                        ForEach(bands.indices, id: \.self) { i in
                            Capsule().fill(i == current ? AnyShapeStyle(EntryOnboardingStyle.primaryGradient) : AnyShapeStyle(Color.white.opacity(0.12)))
                        }
                    }
                    .frame(height: 5)
                    Circle()
                        .fill(.white)
                        .frame(width: 11, height: 11)
                        .shadow(color: EntryOnboardingStyle.purpleSoft, radius: 4)
                        .offset(x: min(max(geo.size.width * position - 5.5, 0), geo.size.width - 11))
                }
                .frame(maxHeight: .infinity)
            }
            .frame(height: 11)
            HStack(spacing: 3) {
                ForEach(bands.indices, id: \.self) { i in
                    Text(bands[i].title)
                        .font(.system(size: 10, weight: .heavy, design: .rounded))
                        .foregroundStyle(i == current ? Color.white : EntryOnboardingStyle.mutedText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .accessibilityHidden(true)
    }

    /// The user's own photo with their mapped landmarks, and the score plate over it.
    /// Falls back to the plain ring when the photo isn't available.
    @ViewBuilder
    private func resultHero(score: Double) -> some View {
        // The saved baseline photo, else the front frame the combined 3D scan captured.
        if let image = image ?? FaceMeshScan.lastCapture?.frontPhoto {
            ZStack(alignment: .bottom) {
                FaceScanPhotoScanner(image: image, progress: 1, cornerRadius: 28)
                    .frame(maxWidth: 272)
                    // Glow drawn as a background so it never widens the layout.
                    .background {
                        Circle()
                            .fill(RadialGradient(colors: [EntryOnboardingStyle.purple.opacity(0.45), .clear], center: .center, startRadius: 10, endRadius: 190))
                            .frame(width: 380, height: 380)
                            .allowsHitTesting(false)
                    }
                    .padding(.bottom, 72)

                VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 14) {
                    ZStack {
                        Circle()
                            .stroke(Color.white.opacity(0.10), lineWidth: 7)
                        Circle()
                            .trim(from: 0, to: revealedScore / 100)
                            .stroke(
                                AngularGradient(colors: [EntryOnboardingStyle.purpleDeep, EntryOnboardingStyle.purpleSoft, EntryOnboardingStyle.mint], center: .center),
                                style: StrokeStyle(lineWidth: 7, lineCap: .round)
                            )
                            .rotationEffect(.degrees(-90))
                            .shadow(color: EntryOnboardingStyle.purpleSoft.opacity(0.7), radius: 6)
                        Image(systemName: "face.smiling")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(EntryOnboardingStyle.mint)
                    }
                    .frame(width: 58, height: 58)

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            EntryFallingNumber(text: displayedScore.formatted(.number.precision(.fractionLength(1))))
                                .font(.system(size: 40, weight: .black, design: .rounded))
                                .foregroundStyle(.white)
                                .monospacedDigit()
                                .lineLimit(1)
                                .fixedSize()
                            Text("/ 100")
                                .font(.system(size: 14, weight: .bold, design: .rounded))
                                .foregroundStyle(EntryOnboardingStyle.mutedText)
                                .lineLimit(1)
                                .fixedSize()
                        }
                        Text(balanceLabel(score))
                            .font(.system(size: 14, weight: .heavy, design: .rounded))
                            .foregroundStyle(EntryOnboardingStyle.mint)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                balanceScale(score)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 14)
                .frame(maxWidth: 320)
                .background(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .fill(.ultraThinMaterial)
                        .environment(\.colorScheme, .dark)
                )
                .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(EntryOnboardingStyle.canvasBottom.opacity(0.55)))
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .stroke(LinearGradient(colors: [EntryOnboardingStyle.purpleSoft.opacity(0.6), EntryOnboardingStyle.mint.opacity(0.25)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.45), radius: 20, y: 10)
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Symmetry baseline \(score.formatted(.number.precision(.fractionLength(1)))) out of 100, \(balanceLabel(score))")
        } else {
            scoreRing(score: score)
        }
    }

    private func scoreRing(score: Double) -> some View {
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [EntryOnboardingStyle.purple.opacity(0.32), .clear], center: .center, startRadius: 4, endRadius: 124))
                .frame(width: 250, height: 250)

            Circle()
                .stroke(Color.white.opacity(0.08), lineWidth: 14)
                .frame(width: 180, height: 180)

            Circle()
                .trim(from: 0, to: revealedScore / 100)
                .stroke(
                    AngularGradient(
                        colors: [EntryOnboardingStyle.purpleDeep, EntryOnboardingStyle.purpleSoft, EntryOnboardingStyle.mint],
                        center: .center,
                        startAngle: .degrees(0),
                        endAngle: .degrees(360 * max(revealedScore, 1) / 100)
                    ),
                    style: StrokeStyle(lineWidth: 14, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .frame(width: 180, height: 180)
                .shadow(color: EntryOnboardingStyle.purple.opacity(0.55), radius: 12)

            VStack(spacing: 0) {
                EntryFallingNumber(text: displayedScore.formatted(.number.precision(.fractionLength(1))))
                    .font(.system(size: 50, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize()
                Text(balanceLabel(score))
                    .font(.system(size: 13, weight: .heavy, design: .rounded))
                    .foregroundStyle(EntryOnboardingStyle.mint)
            }
        }
        .frame(height: 220)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Symmetry baseline \(score.formatted(.number.precision(.fractionLength(1)))) out of 100")
    }

    private func symmetryPointTile(title: String, point: SymmetryAnalysisPoint, symbol: String, tint: Color, delay: Double) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .black))
                Text(title.uppercased())
                    .font(.system(size: 10.5, weight: .black, design: .rounded))
                    .tracking(0.8)
                    .lineLimit(1)
            }
            .foregroundStyle(tint)

            Text(point.name.capitalized)
                .font(.system(size: 17, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.75)

            Text(point.score.formatted(.number.precision(.fractionLength(1))))
                .font(.system(size: 30, weight: .black, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(tint)
                .lineLimit(1)
                .fixedSize()

            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.08))
                    Capsule()
                        .fill(LinearGradient(colors: [tint.opacity(0.55), tint], startPoint: .leading, endPoint: .trailing))
                        .frame(width: geometry.size.width * (featureBarsVisible ? min(max(point.score / 100, 0.04), 1) : 0.04))
                        .shadow(color: tint.opacity(0.6), radius: 5)
                        .animation(reduceMotion ? nil : .spring(response: 0.9, dampingFraction: 0.85).delay(delay), value: featureBarsVisible)
                }
            }
            .frame(height: 6)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(LinearGradient(colors: [tint.opacity(0.12), EntryOnboardingStyle.panelStrong.opacity(0.9)], startPoint: .topLeading, endPoint: .bottomTrailing))
        )
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(tint.opacity(0.28), lineWidth: 1))
        .accessibilityElement(children: .combine)
    }

    private func clearPhoto() {
        image = nil
        imageData = nil
        do {
            try persistDraft()
        } catch {
            errorMessage = "Could not update the saved photo. Support code: LOCAL_PHOTO_SAVE"
        }
    }

    @MainActor private func analyze() async {
        guard let imageData, Self.hasConsent, !isWorking else { return }
        guard network.isOnline else {
            failure = .offline
            AIscendHaptics.warning()
            return
        }
        isWorking = true
        errorMessage = nil
        failure = nil
        scanProgress = 0
        analysisStage = 0
        startAnalysisAnimation()
        defer {
            stageTask?.cancel()
            stageTask = nil
            isWorking = false
        }

        do {
            async let analysis = Self.analyzeWithRetry(imageData)
            async let minimumPresentation: Void = Task.sleep(for: .seconds(Self.scanSeconds))
            let analyzedResult = try await analysis
            try await minimumPresentation
            withAnimation(.easeInOut(duration: 0.35)) { isCrunching = true }
            try? await Task.sleep(for: .seconds(EntrySymmetryCrunchOverlay.duration))
            result = analyzedResult.onboardingBaseline()
            isCrunching = false
            AIscendHaptics.success()
            AIscendSound.reveal.play()
        } catch {
            failure = SymmetryFailure(error: error, isOnline: network.isOnline)
            AIscendHaptics.error()
        }
    }

    /// One quiet retry for transient failures (dropped connection, 5xx) so a
    /// blip doesn't surface as an error.
    private static func analyzeWithRetry(_ data: Data) async throws -> SymmetryAnalysisResult {
        do {
            return try await SymmetryAnalysisClient().analyze(frontalImageData: data)
        } catch {
            guard SymmetryFailure.isTransient(error) else { throw error }
            try await Task.sleep(for: .seconds(2))
            return try await SymmetryAnalysisClient().analyze(frontalImageData: data)
        }
    }

    private func startAnalysisAnimation() {
        scanStart = Date()
        if reduceMotion {
            scanProgress = 1
        } else {
            withAnimation(.linear(duration: Self.scanSeconds)) {
                scanProgress = 1
            }
        }

        stageTask?.cancel()
        stageTask = Task { @MainActor in
            for stage in 1..<analysisStages.count {
                try? await Task.sleep(for: .seconds(Self.scanSeconds / Double(analysisStages.count)))
                guard !Task.isCancelled else { return }
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.22)) { analysisStage = stage }
                EntryOnboardingHaptics.selection()
            }
        }
    }
}

private enum SymmetryFailure: Equatable {
    case offline
    case busy
    case unavailable
    case unreadable

    init(error: Error, isOnline: Bool) {
        if !isOnline || (error as? URLError).map(Self.isConnectivity) == true {
            self = .offline
        } else if case SymmetryAnalysisError.notConfigured = error {
            self = .unavailable
        } else if case SymmetryAnalysisError.invalidResult = error {
            self = .unreadable
        } else {
            self = .busy
        }
    }

    static func isConnectivity(_ error: URLError) -> Bool {
        [.notConnectedToInternet, .networkConnectionLost, .timedOut, .cannotConnectToHost,
         .cannotFindHost, .dnsLookupFailed, .dataNotAllowed, .internationalRoamingOff]
            .contains(error.code)
    }

    static func isTransient(_ error: Error) -> Bool {
        if let urlError = error as? URLError { return isConnectivity(urlError) }
        if case let SymmetryAnalysisError.server(status, _) = error { return status >= 500 }
        return false
    }

    var symbol: String {
        switch self {
        case .offline: "wifi.slash"
        case .busy: "hourglass"
        case .unavailable: "clock.badge.exclamationmark"
        case .unreadable: "face.dashed"
        }
    }

    var title: String {
        switch self {
        case .offline: "You’re offline"
        case .busy: "Our analysis is busy"
        case .unavailable: "Baseline scan isn’t available"
        case .unreadable: "We couldn’t read that photo"
        }
    }

    var message: String {
        switch self {
        case .offline: "Your photo is saved. Reconnect to Wi-Fi or data and we’ll pick up where you left off."
        case .busy: "Your photo is saved. Give it another go in a moment — or skip and add your baseline later."
        case .unavailable: "You can skip this step and take your full face scan after creating your account."
        case .unreadable: "Try a clearer, front-facing photo in even light, or skip for now."
        }
    }

    var analyticsReason: String {
        switch self {
        case .offline: "offline"
        case .busy: "busy"
        case .unavailable: "unavailable"
        case .unreadable: "unreadable"
        }
    }
}

/// Full-screen beat between the scan and the results: Cendi in his researcher glasses
/// "doing the maths". Purely presentational and fixed-length; the score is already computed.
struct EntrySymmetryCrunchOverlay: View {
    static let duration: Double = 5.5

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lineIndex = 0
    @State private var cue: CendiCue? = CendiCue(.journey(.studyFace), then: .thoughtfulness, id: "crunch-study")

    private let lines = [
        "Normalising for angle",
        "Correcting lens distortion",
        "Finding your midline",
        "Measuring left vs right",
        "Double-checking the maths"
    ]
    private let formulas = [
        "yaw → 0°  ·  roll → 0°",
        "k₁r² + k₂r⁴ → undistort",
        "x̄(brow, nose, chin)",
        "Δ = |L − R| ÷ face width",
        "Σ Δ ÷ n  ✓"
    ]
    private let glyphs = ["Δ", "√", "Σ", "±", "θ", "x̄", "π", "L|R", "÷", "σ"]

    var body: some View {
        ZStack {
            EntryOnboardingStyle.canvas.ignoresSafeArea()
            RadialGradient(colors: [EntryOnboardingStyle.purple.opacity(0.42), .clear], center: UnitPoint(x: 0.5, y: 0.36), startRadius: 10, endRadius: 360)
                .ignoresSafeArea()

            floatingMaths
                .ignoresSafeArea()

            VStack(spacing: 26) {
                Text("CENDI IS CHECKING THE MATHS")
                    .font(.system(size: 12, weight: .black, design: .rounded))
                    .tracking(1.6)
                    .foregroundStyle(EntryOnboardingStyle.purpleSoft)

                CendiCharacter(size: 200, cue: cue, expression: .thoughtfulness, outfit: .peptide)
                    .frame(width: 220, height: 220)

                Text(formulas[lineIndex])
                    .font(.system(size: 15, weight: .semibold, design: .monospaced))
                    .foregroundStyle(EntryOnboardingStyle.mint)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(EntryOnboardingStyle.mint.opacity(0.08)))
                    .overlay(Capsule().stroke(EntryOnboardingStyle.mint.opacity(0.25), lineWidth: 1))
                    .id(lineIndex)
                    .transition(.push(from: .bottom).combined(with: .opacity))

                FaceScanStageList(titles: lines, activeIndex: lineIndex)
                    .frame(maxWidth: 280, alignment: .leading)
            }
            .padding(.horizontal, 28)
        }
        .task {
            let step = Self.duration / Double(lines.count)
            for index in lines.indices.dropFirst() {
                try? await Task.sleep(for: .seconds(step))
                guard !Task.isCancelled else { return }
                withAnimation(reduceMotion ? nil : .smooth(duration: 0.3)) { lineIndex = index }
                EntryOnboardingHaptics.selection()
                // Lands the "aha" smile on the last check.
                if index == lines.count - 2 {
                    cue = CendiCue(.thinkThenHappy, id: "crunch-done")
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Cendi is checking your symmetry maths: \(lines[lineIndex])")
    }

    /// Faint maths symbols drifting up behind Cendi.
    private var floatingMaths: some View {
        TimelineView(.animation(paused: reduceMotion)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            GeometryReader { geo in
                ForEach(glyphs.indices, id: \.self) { index in
                    let speed = 26 + Double(index % 4) * 9
                    let span = geo.size.height + 80
                    let y = span - (t * speed + Double(index) * 97).truncatingRemainder(dividingBy: span) - 40
                    let x = geo.size.width * (0.08 + 0.84 * Double((index * 37) % 10) / 9)
                    Text(glyphs[index])
                        .font(.system(size: 18 + CGFloat(index % 3) * 6, weight: .bold, design: .serif))
                        .foregroundStyle(EntryOnboardingStyle.purpleSoft.opacity(0.18 + 0.08 * Double(index % 3)))
                        .position(x: x + 10 * sin(t * 0.8 + Double(index)), y: y)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The one free step on the symmetry baseline: the user's goal first, then their weakest symmetry point.
enum SymmetryFreeStep {
    static let skinBasics = GlowupAction(
        "Cleanse, moisturise, SPF every morning",
        how: "Rinse or use a gentle cleanser, apply a plain moisturiser, then SPF 30+ as the last step, even when it's cloudy. Keep the products you already use if they don't sting.",
        cadence: "Each morning",
        done: "All three steps done this morning.",
        benefit: "Daily SPF and moisture are the best-evidenced ways to keep skin even and calm. Results build over weeks, not days.",
        category: .skincareAM
    )

    static func action(goal: AnalysisGoal?, weakestPoint: String?) -> GlowupAction {
        switch goal {
        case .skin: return skinBasics
        case .hair: return GlowupSharedAction.levelGroomingLines
        case .eyes: return GlowupSharedAction.matchBrows
        case .jawline: return GlowupSharedAction.chinTucks
        case .symmetry, .overallAttractiveness, nil: break
        }
        let point = weakestPoint?.lowercased() ?? ""
        if point.contains("eye") || point.contains("brow") { return GlowupSharedAction.matchBrows }
        if point.contains("jaw") || point.contains("chin") { return GlowupSharedAction.chinTucks }
        return GlowupSharedAction.levelGroomingLines
    }
}

private extension View {
    /// Intro rows fade and rise in as the staged reveal reaches them.
    func introReveal(_ shown: Bool) -> some View {
        opacity(shown ? 1 : 0).offset(y: shown ? 0 : 10)
    }
}

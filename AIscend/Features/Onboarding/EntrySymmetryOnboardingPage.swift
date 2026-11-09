import SwiftUI

struct EntrySymmetryOnboardingPage: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Binding var result: SymmetryAnalysisResult?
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

    private let analysisStages = [
        "Mapping your landmarks",
        "Measuring left vs right",
        "Finalising your symmetry score"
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
                analyzingOverlay
            }
        }
        .onDisappear {
            stageTask?.cancel()
            stageTask = nil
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
                colors: [AIscendTheme.Colors.accentPrimary.opacity(0.35), .clear],
                center: UnitPoint(x: 0.5, y: 0.3),
                startRadius: 10,
                endRadius: 360
            )
            .ignoresSafeArea()

            VStack(spacing: 26) {
                FaceScanPhotoScanner(image: image, progress: scanProgress)
                    .frame(maxWidth: 270)

                VStack(spacing: 14) {
                    HStack(spacing: 6) {
                        Image(systemName: "sparkles")
                        Text("SYMMETRY SCAN")
                            .tracking(1.6)
                    }
                    .font(.system(size: 11, weight: .black, design: .rounded))
                    .foregroundStyle(EntryOnboardingStyle.purpleSoft)

                    FaceScanStageList(titles: analysisStages, activeIndex: analysisStage)
                        .frame(maxWidth: 280, alignment: .leading)

                    GeometryReader { geometry in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.10))
                            Capsule()
                                .fill(EntryOnboardingStyle.primaryGradient)
                                .frame(width: geometry.size.width * scanProgress)
                                .shadow(color: EntryOnboardingStyle.purpleSoft.opacity(0.6), radius: 6)
                        }
                    }
                    .frame(width: 280, height: 6)
                }
            }
            .padding(.horizontal, 24)
        }
        .transition(.opacity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(analysisStages[min(analysisStage, analysisStages.count - 1)])
    }

    private func resultView(_ result: SymmetryAnalysisResult) -> some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 22) {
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
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(spacing: 8) {
                            Image(systemName: "arrow.left.and.right")
                            Text("LEFT VS RIGHT")
                                .tracking(1.4)
                        }
                        .font(.system(size: 11, weight: .black, design: .rounded))
                        .foregroundStyle(EntryOnboardingStyle.mutedText)

                        symmetryPointRow(
                            title: "Strongest",
                            point: bestPoint,
                            symbol: "sparkles",
                            tint: EntryOnboardingStyle.mint,
                            delay: 0.25
                        )
                        symmetryPointRow(
                            title: "Most room to improve",
                            point: weakestPoint,
                            symbol: "scope",
                            tint: AIscendTheme.Colors.accentAmber,
                            delay: 0.45
                        )
                    }
                    .padding(18)
                    .background(
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .fill(LinearGradient(
                                colors: [EntryOnboardingStyle.panelStrong, EntryOnboardingStyle.purpleDeep.opacity(0.18)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ))
                    )
                    .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(EntryOnboardingStyle.purpleSoft.opacity(0.18), lineWidth: 1))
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

                    VStack(alignment: .leading, spacing: 5) {
                        Text("One small action")
                            .font(.system(size: 16, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                        Text("Keep your head stacked over your shoulders, and try alternating sleep sides. It may ease morning puffiness, though it won’t change bone structure.")
                            .font(.system(size: 14, weight: .medium, design: .rounded))
                            .foregroundStyle(EntryOnboardingStyle.mutedText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .padding(16)
                .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(EntryOnboardingStyle.panel))
                .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 1))

                Text("Lighting, angle and expression can shift a photo-based baseline.")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.42))
                    .multilineTextAlignment(.center)

                Button {
                    EntryOnboardingHaptics.advance()
                    onContinue()
                } label: {
                    EntryOnboardingPrimaryButtonLabel(title: "Continue", isActive: true, progress: 1)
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
            withAnimation(reduceMotion ? nil : .spring(response: 1.2, dampingFraction: 0.9).delay(0.15)) {
                revealedScore = result.score
                featureBarsVisible = true
            }
            guard !reduceMotion else {
                displayedScore = result.score
                return
            }
            // Count the number up alongside the ring instead of popping it in.
            let frames = 36
            for frame in 1...frames {
                try? await Task.sleep(for: .milliseconds(30))
                guard !Task.isCancelled else { return }
                let eased = 1 - pow(1 - Double(frame) / Double(frames), 3)
                displayedScore = result.score * eased
            }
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

    /// The user's own photo with their mapped landmarks, and the score plate over it.
    /// Falls back to the plain ring when the photo isn't available.
    @ViewBuilder
    private func resultHero(score: Double) -> some View {
        if let image {
            ZStack(alignment: .bottom) {
                FaceScanPhotoScanner(image: image, progress: 1, cornerRadius: 28)
                    .frame(maxWidth: 236)
                    // Glow drawn as a background so it never widens the layout.
                    .background {
                        Circle()
                            .fill(RadialGradient(colors: [EntryOnboardingStyle.purple.opacity(0.45), .clear], center: .center, startRadius: 10, endRadius: 190))
                            .frame(width: 380, height: 380)
                            .allowsHitTesting(false)
                    }
                    .padding(.bottom, 54)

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
                            Text(displayedScore.formatted(.number.precision(.fractionLength(1))))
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
                    }
                    Spacer(minLength: 0)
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
                Text(displayedScore.formatted(.number.precision(.fractionLength(1))))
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

    private func symmetryPointRow(title: String, point: SymmetryAnalysisPoint, symbol: String, tint: Color, delay: Double) -> some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 40, height: 40)
                .background(Circle().fill(tint.opacity(0.14)))
                .shadow(color: tint.opacity(0.35), radius: 8)

            VStack(alignment: .leading, spacing: 7) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title.uppercased())
                            .font(.system(size: 10, weight: .black, design: .rounded))
                            .tracking(0.8)
                            .foregroundStyle(tint.opacity(0.9))
                        Text(point.name.capitalized)
                            .font(.system(size: 16, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 8)
                    Text(point.score.formatted(.number.precision(.fractionLength(1))))
                        .font(.system(size: 22, weight: .black, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(tint)
                        .lineLimit(1)
                        .fixedSize()
                }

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
                .frame(height: 7)
            }
        }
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
            async let minimumPresentation: Void = Task.sleep(for: .seconds(5))
            let analyzedResult = try await analysis
            try await minimumPresentation
            result = analyzedResult.onboardingBaseline()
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
        if reduceMotion {
            scanProgress = 1
        } else {
            withAnimation(.linear(duration: 5)) {
                scanProgress = 1
            }
        }

        stageTask?.cancel()
        stageTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.65))
            guard !Task.isCancelled else { return }
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.22)) { analysisStage = 1 }
            EntryOnboardingHaptics.selection()

            try? await Task.sleep(for: .seconds(1.65))
            guard !Task.isCancelled else { return }
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.22)) { analysisStage = 2 }
            EntryOnboardingHaptics.selection()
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

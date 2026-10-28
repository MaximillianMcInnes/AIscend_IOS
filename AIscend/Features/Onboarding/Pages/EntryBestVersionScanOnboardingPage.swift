//
//  EntryBestVersionScanOnboardingPage.swift
//  AIscend
//

import Foundation
import SwiftUI
import UIKit

struct PendingBestVersionOnboardingInput {
    let capture: EntryFaceScanCapture
    let userImprovements: [String]
    let userGoals: [String]
    let userLookmodels: [String]
}

@MainActor
enum PendingBestVersionOnboardingStore {
    private struct Metadata: Codable {
        let userImprovements: [String]
        let userGoals: [String]
        let userLookmodels: [String]
    }

    private static let directoryName = "PendingBestVersionOnboarding"
    private static let imageFilename = "face.jpg"
    private static let metadataFilename = "metadata.json"

    static func save(
        capture: EntryFaceScanCapture,
        userImprovements: [String],
        userGoals: [String],
        userLookmodels: [String]
    ) {
        guard let directoryURL else { return }

        do {
            try FileManager.default.createDirectory(
                at: directoryURL,
                withIntermediateDirectories: true
            )
            try capture.imageData.write(
                to: directoryURL.appendingPathComponent(imageFilename),
                options: .atomic
            )

            let metadata = Metadata(
                userImprovements: userImprovements,
                userGoals: userGoals,
                userLookmodels: userLookmodels
            )
            let metadataData = try JSONEncoder().encode(metadata)
            try metadataData.write(
                to: directoryURL.appendingPathComponent(metadataFilename),
                options: .atomic
            )
        } catch {
            #if DEBUG
            print("AIscend could not save the pending Best Version input:", error.localizedDescription)
            #endif
        }
    }

    static func load() -> PendingBestVersionOnboardingInput? {
        guard let directoryURL else { return nil }

        do {
            let imageData = try Data(contentsOf: directoryURL.appendingPathComponent(imageFilename))
            let metadataData = try Data(contentsOf: directoryURL.appendingPathComponent(metadataFilename))
            let metadata = try JSONDecoder().decode(Metadata.self, from: metadataData)
            guard let image = UIImage(data: imageData) else { return nil }

            return PendingBestVersionOnboardingInput(
                capture: EntryFaceScanCapture(image: image, imageData: imageData),
                userImprovements: metadata.userImprovements,
                userGoals: metadata.userGoals,
                userLookmodels: metadata.userLookmodels
            )
        } catch {
            return nil
        }
    }

    /// Cheap existence check for screens that only need to know a photo is waiting.
    static func hasPendingInput() -> Bool {
        guard let directoryURL else { return false }
        return FileManager.default.fileExists(
            atPath: directoryURL.appendingPathComponent(imageFilename).path
        )
    }

    static func clear() {
        guard let directoryURL else { return }
        try? FileManager.default.removeItem(at: directoryURL)
    }

    private static let skippedKey = "aiscend.bestVersion.skippedDuringOnboarding.v1"

    /// Records an explicit "Will do later" on the final onboarding step, so the
    /// post-sign-in flow does not immediately re-ask for the same photo.
    static func markSkippedDuringOnboarding(_ skipped: Bool, defaults: UserDefaults = .standard) {
        defaults.set(skipped, forKey: skippedKey)
    }

    static func wasSkippedDuringOnboarding(defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: skippedKey)
    }

    private static var directoryURL: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("AIscend", isDirectory: true)
            .appendingPathComponent(directoryName, isDirectory: true)
    }
}

enum PostSignInBestVersionGateStore {
    private static let completedKeyPrefix = "aiscend.bestVersion.postSignIn.completed.v1."
    private static let generatedKeyPrefix = "aiscend.bestVersion.postSignIn.generated.v1."

    static func isCompleted(for userID: String, defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: completedKeyPrefix + userID)
    }

    static func markCompleted(
        for userID: String,
        generatedPreview: Bool = false,
        defaults: UserDefaults = .standard
    ) {
        defaults.set(true, forKey: completedKeyPrefix + userID)
        defaults.set(generatedPreview, forKey: generatedKeyPrefix + userID)
    }

    static func didGeneratePreview(for userID: String, defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: generatedKeyPrefix + userID)
    }
}

struct PostSignInBestVersionFlowView: View {
    @Bindable var model: AppModel
    let session: AuthSessionStore
    let onFinished: (Bool) -> Void

    @State private var stage: Stage
    @State private var capture: EntryFaceScanCapture?
    @State private var userImprovements: [String]
    @State private var userGoals: [String]
    @State private var userLookmodels: [String]
    @State private var faceScanBackRequest = 0
    @State private var faceScanCanNavigateBackInternally = false
    @State private var showsTuningResults = false
    @State private var tuningFinished = false
    @State private var transitionTask: Task<Void, Never>?

    init(model: AppModel, session: AuthSessionStore, onFinished: @escaping (Bool) -> Void) {
        self.model = model
        self.session = session
        self.onFinished = onFinished

        let pending = PendingBestVersionOnboardingStore.load()
        let initialCapture = pending?.capture ?? EntrySymmetryOnboardingPage.savedBaselineCapture()
        _stage = State(initialValue: initialCapture == nil ? .capture : .bestVersion)
        _capture = State(initialValue: initialCapture)
        _userImprovements = State(initialValue: pending?.userImprovements ?? [])
        _userGoals = State(initialValue: pending?.userGoals ?? [])
        _userLookmodels = State(initialValue: pending?.userLookmodels ?? [])
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            EntryOnboardingBackdrop()

            switch stage {
            case .capture:
                EntryFaceScanOnboardingPage(
                    initialCapture: capture,
                    backRequest: faceScanBackRequest,
                    onInternalBackAvailabilityChanged: { isAvailable in
                        faceScanCanNavigateBackInternally = isAvailable
                    },
                    onSubmissionStarted: {
                        tuningFinished = false
                        withAnimation(.smooth(duration: 0.22)) {
                            showsTuningResults = true
                        }
                    },
                    onSubmissionFailed: {
                        tuningFinished = false
                        withAnimation(.smooth(duration: 0.22)) {
                            showsTuningResults = false
                        }
                    },
                    onComplete: handleCapturedPhoto
                )
                .padding(.top, 52)
                .transition(.move(edge: .leading).combined(with: .opacity))

                captureHeader
            case .bestVersion:
                EntryBestVersionScanOnboardingPage(
                    capture: capture,
                    userImprovements: resolvedImprovements,
                    userGoals: resolvedGoals,
                    userLookmodels: userLookmodels,
                    session: session,
                    onComplete: { _ in finish(generatedPreview: true) },
                    onSkip: { finish(generatedPreview: false) },
                    onRetakePhoto: startNewCapture,
                    onUploadDifferentImage: startNewCapture
                )
                .transition(.move(edge: .trailing).combined(with: .opacity))
            }

            if showsTuningResults {
                EntryTuningResultsOnboardingView(isFinished: tuningFinished) {
                    showBestVersionStage()
                }
                    .transition(.opacity)
                    .zIndex(10)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea(edges: .bottom)
        .preferredColorScheme(.dark)
        .animation(.smooth(duration: 0.3), value: stage)
        .aiscendScreen("best_version")
        .onDisappear {
            transitionTask?.cancel()
            transitionTask = nil
        }
    }

    private var captureHeader: some View {
        HStack(spacing: 12) {
            if faceScanCanNavigateBackInternally {
                Button {
                    EntryOnboardingHaptics.tap()
                    faceScanBackRequest += 1
                } label: {
                    Image(systemName: "arrow.left")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 42, height: 42)
                        .background(Circle().fill(Color.white.opacity(0.09)))
                }
                .buttonStyle(EntryOnboardingTactileButtonStyle())
                .accessibilityLabel("Back to face upload options")
            }

            Spacer()

            Button(action: { finish(generatedPreview: false) }) {
                Text("Will do later")
                    .font(.system(size: 14, weight: .black, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.78))
                    .padding(.horizontal, 14)
                    .frame(height: 42)
                    .background(Capsule(style: .continuous).fill(Color.white.opacity(0.09)))
                    .overlay(Capsule(style: .continuous).stroke(Color.white.opacity(0.11), lineWidth: 1))
            }
            .buttonStyle(EntryOnboardingTactileButtonStyle())
            .accessibilityHint("Skips the optional Best Self preview")
        }
        .padding(.horizontal, 20)
        .padding(.top, 6)
        .zIndex(4)
    }

    private var resolvedImprovements: [String] {
        userImprovements.isEmpty
            ? model.analysisGoals.map(\.postSignInBestVersionImprovement)
            : userImprovements
    }

    private var resolvedGoals: [String] {
        userGoals.isEmpty
            ? model.analysisGoals.map(\.postSignInBestVersionGoal)
            : userGoals
    }

    private func handleCapturedPhoto(_ newCapture: EntryFaceScanCapture) {
        capture = newCapture
        if userImprovements.isEmpty {
            userImprovements = model.analysisGoals.map(\.postSignInBestVersionImprovement)
        }
        if userGoals.isEmpty {
            userGoals = model.analysisGoals.map(\.postSignInBestVersionGoal)
        }

        PendingBestVersionOnboardingStore.save(
            capture: newCapture,
            userImprovements: userImprovements,
            userGoals: userGoals,
            userLookmodels: userLookmodels
        )

        transitionTask?.cancel()
        transitionTask = nil
        // The tuning screen fills its ring, plays the finish, then moves on.
        if showsTuningResults {
            tuningFinished = true
        } else {
            showBestVersionStage()
        }
    }

    private func showBestVersionStage() {
        guard stage == .capture, capture != nil else { return }
        withAnimation(.smooth(duration: 0.3)) {
            showsTuningResults = false
            stage = .bestVersion
        }
    }

    private func startNewCapture() {
        transitionTask?.cancel()
        transitionTask = nil
        showsTuningResults = false
        tuningFinished = false
        capture = nil
        PendingBestVersionOnboardingStore.clear()
        withAnimation(.smooth(duration: 0.3)) {
            stage = .capture
        }
    }

    private func finish(generatedPreview: Bool) {
        transitionTask?.cancel()
        transitionTask = nil
        PendingBestVersionOnboardingStore.clear()
        EntryOnboardingHaptics.success()
        onFinished(generatedPreview)
    }

    private enum Stage: Equatable {
        case capture
        case bestVersion
    }
}

private extension AnalysisGoal {
    var postSignInBestVersionImprovement: String {
        switch self {
        case .jawline: "jawline"
        case .skin: "skin clarity"
        case .eyes: "eye area"
        case .hair: "hair texture"
        case .symmetry, .overallAttractiveness: "facial harmony"
        }
    }

    var postSignInBestVersionGoal: String {
        switch self {
        case .jawline: "define lower-face structure while preserving my identity"
        case .skin: "look healthier with clearer skin"
        case .eyes: "look more rested and photogenic"
        case .hair: "improve grooming, hair shape, and facial framing"
        case .symmetry: "improve facial harmony"
        case .overallAttractiveness: "look like a high-fashion editorial version of myself"
        }
    }
}

struct EntryBestVersionScanOnboardingPage: View {
    let capture: EntryFaceScanCapture?
    let userImprovements: [String]
    let userGoals: [String]
    let userLookmodels: [String]
    let session: AuthSessionStore
    let onComplete: (BestVersionScanResponse) -> Void
    let onSkip: () -> Void
    let onRetakePhoto: () -> Void
    let onUploadDifferentImage: () -> Void

    private let service: BestVersionScanServiceProtocol

    @StateObject private var networkMonitor = NetworkStatusMonitor()
    @StateObject private var premiumAccessManager = PremiumAccessManager.shared
    @State private var phase: EntryBestVersionScanPhase = .idle
    @State private var startedAt = Date()
    @State private var shimmerOffset: CGFloat = -220
    @State private var requestTask: Task<Void, Never>?
    @State private var isShowingAIConsent = false
    @State private var isRecordingAIConsent = false

    init(
        capture: EntryFaceScanCapture?,
        userImprovements: [String],
        userGoals: [String],
        userLookmodels: [String],
        session: AuthSessionStore,
        service: BestVersionScanServiceProtocol = BestVersionScanService(),
        onComplete: @escaping (BestVersionScanResponse) -> Void,
        onSkip: @escaping () -> Void,
        onRetakePhoto: @escaping () -> Void,
        onUploadDifferentImage: @escaping () -> Void
    ) {
        self.capture = capture
        self.userImprovements = userImprovements
        self.userGoals = userGoals
        self.userLookmodels = userLookmodels
        self.session = session
        self.service = service
        self.onComplete = onComplete
        self.onSkip = onSkip
        self.onRetakePhoto = onRetakePhoto
        self.onUploadDifferentImage = onUploadDifferentImage
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                EntryOnboardingBackdrop()

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 18) {
                        header

                        switch phase {
                        case .idle:
                            optionalChoiceState
                        case .preparing, .uploading, .creating, .finalising:
                            loadingState
                        case .success(let response):
                            successState(response)
                        case .error(let state):
                            failureState(state)
                        case .faceDetectionFailed(let message):
                            faceDetectionRecoveryState(message: message)
                        case .missingImage:
                            missingImageState
                        }
                    }
                    .padding(.horizontal, 22)
                    .padding(.top, 14)
                    .padding(.bottom, max(geometry.safeAreaInsets.bottom, 16) + 16)
                    .frame(maxWidth: 560)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .frame(minHeight: geometry.size.height - geometry.safeAreaInsets.top - geometry.safeAreaInsets.bottom, alignment: .center)
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .preferredColorScheme(.dark)
        .onAppear {
            prepareChoice()
            startShimmer()
        }
        .onChange(of: networkMonitor.isOnline) { _, isOnline in
            guard !isOnline, phase.isProcessing else {
                return
            }

            requestTask?.cancel()
            requestTask = nil
            phase = .error(.network)
        }
        .onDisappear {
            requestTask?.cancel()
            requestTask = nil
        }
        // The photo goes to AIscend's backend, so ask before uploading.
        .fullScreenCover(isPresented: $isShowingAIConsent) {
            ScanFaceDataConsentView(
                isWorking: isRecordingAIConsent,
                onAgree: {
                    isRecordingAIConsent = true
                    Task {
                        await ScanFaceDataConsentStore.recordConsent(for: session.user)
                        isRecordingAIConsent = false
                        isShowingAIConsent = false
                        startGeneration()
                    }
                },
                onCancel: {
                    isShowingAIConsent = false
                    skipPreview()
                }
            )
        }
        .animation(.spring(response: 0.42, dampingFraction: 0.86), value: phase.id)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                HStack(spacing: 8) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 13, weight: .bold))
                    Text("Best Version")
                        .font(.system(size: 13, weight: .black, design: .rounded))
                }
                .foregroundStyle(EntryOnboardingStyle.purpleSoft)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Capsule(style: .continuous).fill(EntryOnboardingStyle.purple.opacity(0.15)))

                Spacer()

                if !showsInitialChoice {
                    Button(action: skipPreview) {
                        Text("Will do later")
                            .font(.system(size: 14, weight: .black, design: .rounded))
                            .foregroundStyle(Color.white.opacity(0.76))
                            .padding(.horizontal, 14)
                            .frame(height: 38)
                            .background(Capsule(style: .continuous).fill(Color.white.opacity(0.08)))
                            .overlay(
                                Capsule(style: .continuous)
                                    .stroke(Color.white.opacity(0.10), lineWidth: 1)
                            )
                    }
                    .buttonStyle(EntryOnboardingTactileButtonStyle())
                    .accessibilityLabel("Will do later")
                    .accessibilityHint("Continues onboarding without purchasing Premium")
                }
            }

            Text(title)
                .font(.system(size: 32, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
                .minimumScaleFactor(0.82)

            Text(subtitle)
                .font(.system(size: 17, weight: .semibold, design: .rounded))
                .foregroundStyle(EntryOnboardingStyle.mutedText)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var title: String {
        switch phase {
        case .idle:
            "See yourself as a 10?"
        case .success:
            successIsLocked ? "Your best-version preview is ready." : "This could be you with AIscend Premium."
        case .error, .faceDetectionFailed, .missingImage:
            "Preview needs another try"
        case .preparing:
            "Preparing your scan..."
        case .uploading:
            "Uploading your scan photo..."
        case .creating:
            "Creating your best-version preview..."
        case .finalising:
            "Finalising your result..."
        }
    }

    private var subtitle: String {
        switch phase {
        case .idle:
            "Your account is ready. Generate your optional Best Version preview now, or continue with AIscend Free—no purchase required."
        case .success:
            successIsLocked
                ? "Unlock AIscend Premium to reveal it, or continue with AIscend Free below."
                : "Keep exploring Premium, or continue with AIscend Free—no purchase required."
        case .error, .faceDetectionFailed:
            "Your photo is still saved locally for this step, so retrying will not make you choose it again."
        case .missingImage:
            "Return to the previous step and capture or upload a clear front-facing photo."
        case .preparing:
            "AIscend is preparing a temporary secure scan session before the preview runs."
        case .uploading:
            "AIscend is securely uploading your photo to prepare the preview model."
        case .creating:
            "The preview model is running now. This can take up to a couple of minutes when demand is high."
        case .finalising:
            "Your generated image is ready. AIscend is loading the before-and-after preview."
        }
    }

    private var showsInitialChoice: Bool {
        if case .idle = phase {
            return true
        }

        return false
    }

    private var optionalChoiceState: some View {
        VStack(spacing: 16) {
            previewFrame
                .frame(maxWidth: 280)
                .frame(maxWidth: .infinity)

            EntryScanCueRow(
                symbol: "checkmark.shield.fill",
                title: "Your free plan continues whether you generate this preview or skip it."
            )

            VStack(spacing: 10) {
                Button(action: beginBestSelfPreview) {
                    EntryOnboardingPrimaryButtonLabel(
                        title: "See myself as a 10",
                        isActive: true,
                        progress: 0.88
                    )
                }
                .buttonStyle(EntryOnboardingTactileButtonStyle())
                .accessibilityHint("Starts generating your optional Best Self preview")

                Button(action: skipPreview) {
                    recoveryButtonLabel(title: "Will do later", symbol: "arrow.right.circle.fill")
                }
                .buttonStyle(EntryOnboardingTactileButtonStyle())
                .accessibilityHint("Skips the optional preview and continues with the free plan")
            }
        }
        .transition(.opacity.combined(with: .scale(scale: 0.98)))
    }

    private var loadingState: some View {
        VStack(spacing: 16) {
            previewFrame
                .frame(maxWidth: 300)
                .frame(maxWidth: .infinity)
                .overlay(loadingOverlay)

            BestVersionProgressPanel(startedAt: startedAt, phase: phase)

            EntryScanCueRow(
                symbol: networkMonitor.isOnline ? "clock.fill" : "wifi.slash",
                title: networkMonitor.isOnline
                    ? "Best Version generation can take up to a couple of minutes. Keep AIscend open."
                    : Self.offlineMessage
            )
        }
        .transition(.opacity.combined(with: .scale(scale: 0.98)))
    }

    private func successState(_ result: BestVersionScanSuccessResult) -> some View {
        let locked = result.decision.isLocked(currentPremiumStatus: premiumAccessManager.isPremium)
        let teaserVisible = result.decision.teaserVisible

        return VStack(spacing: 16) {
            BestVersionComparison(
                originalImage: capture.map { Self.bestVersionPreviewImage(from: $0) },
                originalImageURL: result.response.originalImageURL,
                generatedImageURL: result.response.generatedImageURL,
                locked: locked,
                teaserVisible: teaserVisible,
                onUpgradeClick: handleUpgradeClick,
                onContinue: {
                    handleContinue(result.response, locked: locked)
                }
            )

            EntryScanCueRow(
                symbol: "checkmark.seal.fill",
                title: "You can continue with AIscend Free after this preview. Premium remains optional."
            )
        }
        .transition(.move(edge: .trailing).combined(with: .opacity))
    }

    private func failureState(_ state: BestVersionFailureState) -> some View {
        VStack(spacing: 16) {
            previewFrame

            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(EntryOnboardingStyle.purpleSoft)

                    Text(state.title)
                        .font(.system(size: 18, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                }

                Text(state.message)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(EntryOnboardingStyle.mutedText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(EntryOnboardingStyle.panelStrong)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Color.white.opacity(0.08), lineWidth: 1)
            )

            Button {
                EntryOnboardingHaptics.advance()
                retry()
            } label: {
                EntryOnboardingPrimaryButtonLabel(
                    title: "Retry preview",
                    isActive: true,
                    progress: 0.92
                )
            }
            .buttonStyle(EntryOnboardingTactileButtonStyle())

            if state == .network {
                Button(action: skipPreview) {
                    recoveryButtonLabel(title: "Will do later", symbol: "arrow.right.circle.fill")
                }
                .buttonStyle(EntryOnboardingTactileButtonStyle())
            }
        }
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    private func faceDetectionRecoveryState(message: String) -> some View {
        VStack(spacing: 16) {
            previewFrame

            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    Image(systemName: "face.dashed")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(EntryOnboardingStyle.purpleSoft)

                    Text("Choose another photo")
                        .font(.system(size: 20, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                }

                Text(message)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(EntryOnboardingStyle.mutedText)
                    .fixedSize(horizontal: false, vertical: true)

                VStack(alignment: .leading, spacing: 10) {
                    recoveryGuidanceRow("Make sure no other people appear in the image.")
                    recoveryGuidanceRow("Move into better lighting and ensure your face is clearly visible.")
                }
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(EntryOnboardingStyle.panelStrong)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(EntryOnboardingStyle.purpleSoft.opacity(0.18), lineWidth: 1)
            )

            VStack(spacing: 10) {
                Button {
                    EntryOnboardingHaptics.advance()
                    AnalyticsManager.logRaw("image_recaptured", parameters: ["source": "entry_onboarding_best_version_recovery"])
                    onRetakePhoto()
                } label: {
                    EntryOnboardingPrimaryButtonLabel(title: "Retake photo", isActive: true, progress: 0.92)
                }
                .buttonStyle(EntryOnboardingTactileButtonStyle())

                Button {
                    EntryOnboardingHaptics.advance()
                    AnalyticsManager.logRaw("image_reuploaded", parameters: ["source": "entry_onboarding_best_version_recovery"])
                    onUploadDifferentImage()
                } label: {
                    recoveryButtonLabel(title: "Upload different image", symbol: "photo.on.rectangle.angled")
                }
                .buttonStyle(EntryOnboardingTactileButtonStyle())

                Button {
                    retry()
                } label: {
                    recoveryButtonLabel(title: "Retry generation", symbol: "arrow.clockwise")
                }
                .buttonStyle(EntryOnboardingTactileButtonStyle())
            }
        }
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    private func recoveryGuidanceRow(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(EntryOnboardingStyle.purpleSoft)

            Text(text)
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .foregroundStyle(Color.white.opacity(0.74))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func recoveryButtonLabel(title: String, symbol: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .bold))
            Text(title)
                .font(.system(size: 16, weight: .black, design: .rounded))
            Spacer()
            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .black))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 18)
        .frame(maxWidth: .infinity)
        .frame(height: 52)
        .background(Capsule(style: .continuous).fill(Color.white.opacity(0.08)))
        .overlay(Capsule(style: .continuous).stroke(Color.white.opacity(0.10), lineWidth: 1))
    }

    private var missingImageState: some View {
        VStack(spacing: 16) {
            ZStack {
                RoundedRectangle(cornerRadius: 30, style: .continuous)
                    .fill(EntryOnboardingStyle.panelStrong)

                VStack(spacing: 14) {
                    Image(systemName: "photo.badge.exclamationmark")
                        .font(.system(size: 46, weight: .bold))
                        .foregroundStyle(EntryOnboardingStyle.purpleSoft)

                    Text("No face photo found")
                        .font(.system(size: 22, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                }
            }
            .aspectRatio(3.0 / 4.0, contentMode: .fit)
            .frame(maxWidth: 300)
            .frame(maxWidth: .infinity)

            Button(action: skipPreview) {
                EntryOnboardingPrimaryButtonLabel(
                    title: "Will do later",
                    isActive: true,
                    progress: 0.82
                )
            }
            .buttonStyle(EntryOnboardingTactileButtonStyle())
        }
    }

    private var previewFrame: some View {
        ZStack {
            if let image = capture?.image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
            } else {
                RoundedRectangle(cornerRadius: 30, style: .continuous)
                    .fill(EntryOnboardingStyle.panelStrong)
            }

            LinearGradient(
                colors: [
                    .clear,
                    Color.black.opacity(0.10),
                    Color.black.opacity(0.62)
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            VStack {
                HStack {
                    Image(systemName: "wand.and.stars")
                        .font(.system(size: 20, weight: .bold))
                    Text("AIscend preview")
                        .font(.system(size: 16, weight: .black, design: .rounded))
                    Spacer()
                }
                .foregroundStyle(.white)
                .padding(14)
                .background(
                    Capsule(style: .continuous)
                        .fill(Color.black.opacity(0.34))
                        .overlay(Capsule(style: .continuous).stroke(Color.white.opacity(0.10), lineWidth: 1))
                )
                .padding(16)

                Spacer()
            }
        }
            .aspectRatio(3.0 / 4.0, contentMode: .fit)
            .frame(maxWidth: 320)
            .frame(maxWidth: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 30, style: .continuous)
                .stroke(Color.white.opacity(0.12), lineWidth: 1)
        )
    }

    private var loadingOverlay: some View {
        ZStack {
            Color.black.opacity(0.26)

            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            .clear,
                            EntryOnboardingStyle.purpleSoft.opacity(0.92),
                            .clear
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .frame(width: 280, height: 5)
                .offset(y: shimmerOffset)

            VStack {
                Spacer()
                HStack(spacing: 10) {
                    SwiftUI.ProgressView()
                        .tint(.white)

                    Text(phase.loadingLabel)
                        .font(.system(size: 15, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                }
                .padding(.horizontal, 16)
                .frame(height: 44)
                .background(
                    Capsule(style: .continuous)
                        .fill(Color.black.opacity(0.42))
                        .overlay(Capsule(style: .continuous).stroke(Color.white.opacity(0.12), lineWidth: 1))
                )
                .padding(.bottom, 18)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
        .allowsHitTesting(false)
    }

    private func prepareChoice() {
        guard case .idle = phase, capture == nil else { return }
        phase = .missingImage
    }

    private func beginBestSelfPreview() {
        AnalyticsManager.logRaw(
            "best_version_opted_in",
            parameters: ["source": "entry_onboarding_best_version"]
        )
        EntryOnboardingHaptics.advance()
        startIfNeeded()
    }

    private func startIfNeeded() {
        guard case .idle = phase else { return }
        guard capture != nil else {
            phase = .missingImage
            return
        }

        startGeneration()
    }

    private func retry() {
        AnalyticsManager.logRaw("generation_retry", parameters: ["source": "entry_onboarding_best_version"])
        requestTask?.cancel()
        requestTask = nil
        startGeneration()
    }

    private func skipPreview() {
        AnalyticsManager.logRaw(
            "best_version_skipped",
            parameters: [
                "source": "entry_onboarding_best_version",
                "was_processing": phase.isProcessing
            ]
        )
        requestTask?.cancel()
        requestTask = nil
        EntryOnboardingHaptics.tap()
        onSkip()
    }

    private func startGeneration() {
        guard requestTask == nil else { return }

        guard let capture else {
            phase = .missingImage
            return
        }

        guard ScanFaceDataConsentStore.hasValidConsent(for: session.user) else {
            isShowingAIConsent = true
            return
        }

        guard networkMonitor.isOnline else {
            phase = .error(.network)
            return
        }

        let deviceID = Self.bestVersionDeviceID()

        startedAt = Date()
        phase = .preparing
        requestTask = Task {
            do {
                try await Task.sleep(nanoseconds: 220_000_000)

                let previewImage = Self.bestVersionPreviewImage(from: capture)
                let validation = try await FaceVerificationService.validateExactlyOneFace(in: previewImage)
                guard validation.isValid else {
                    throw BestVersionScanError.localFaceValidation(
                        validation.errorMessage ?? FaceVerificationUserMessage.unreadableImage
                    )
                }

                await MainActor.run {
                    guard !Task.isCancelled else { return }
                    phase = .uploading
                }

                let previewImageData = Self.bestVersionPreviewImageData(from: capture, preparedImage: previewImage)
                let imageURL = try await service.uploadBestVersionImage(
                    previewImageData,
                    deviceID: deviceID
                )

                await MainActor.run {
                    guard !Task.isCancelled else { return }
                    phase = .creating
                }

                let isOnline = await MainActor.run { networkMonitor.isOnline }
                guard isOnline else {
                    throw BestVersionScanError.network(Self.offlineMessage)
                }

                let response = try await service.generateBestVersionScan(
                    imageURL: imageURL,
                    userImprovements: userImprovements,
                    userGoals: userGoals,
                    userLookmodels: userLookmodels,
                    deviceID: deviceID
                )

                await MainActor.run {
                    guard !Task.isCancelled else { return }
                    phase = .finalising
                }

                try await Task.sleep(nanoseconds: 280_000_000)

                await MainActor.run {
                    guard !Task.isCancelled else { return }
                    EntryOnboardingHaptics.success()
                    let decision = teaserDecisionForGeneratedScan()
                    trackBestVersionEvent("best_version_generated", decision: decision)
                    if let analyticsEventName = decision.analyticsEventName {
                        trackBestVersionEvent(analyticsEventName, decision: decision)
                    }
                    phase = .success(BestVersionScanSuccessResult(response: response, decision: decision))
                    requestTask = nil
                }
            } catch {
                await MainActor.run {
                    guard !Task.isCancelled else { return }
                    EntryOnboardingHaptics.warning()
                    if let scanError = error as? BestVersionScanError, scanError.isFaceDetectionFailure {
                        AnalyticsManager.logRaw(
                            "face_detection_failed",
                            parameters: ["source": "entry_onboarding_best_version"]
                        )
                    }
                    phase = Self.phase(for: error)
                    requestTask = nil
                }
            }
        }
    }

    private func startShimmer() {
        shimmerOffset = -220
        withAnimation(.linear(duration: 1.7).repeatForever(autoreverses: false)) {
            shimmerOffset = 220
        }
    }

    private static func userFacingMessage(for error: Error) -> String {
        if let error = error as? BestVersionScanError {
            return error.recoveryMessage
        }

        if let error = error as? FirebaseImageUploadError {
            switch error {
            case .notAuthenticated:
                return "Couldn't start your scan. Please check your connection and try again."
            case .offline:
                return "No internet connection. Reconnect, then try again."
            case .upload(let message):
                return message
            }
        }

        return "AIscend could not generate your Best Version preview. Try again in a moment."
    }

    private static func phase(for error: Error) -> EntryBestVersionScanPhase {
        if let error = error as? BestVersionScanError, error.isFaceDetectionFailure {
            return .faceDetectionFailed(userFacingMessage(for: error))
        }

        if let error = error as? BestVersionScanError {
            switch error {
            case .network, .timeout:
                return .error(.network)
            default:
                return .error(.generic(userFacingMessage(for: error)))
            }
        }

        return .error(.generic(userFacingMessage(for: error)))
    }

    private static let offlineMessage = "You're offline. Reconnect to generate your preview."

    private static func bestVersionDeviceID() -> String {
        PreauthImageUploadStore.activeUploadAttemptID()
    }

    private static func bestVersionPreviewImage(from capture: EntryFaceScanCapture) -> UIImage {
        capture.image.aiscendCroppedToScanPortrait()
    }

    private static func bestVersionPreviewImageData(from capture: EntryFaceScanCapture, preparedImage: UIImage? = nil) -> Data {
        let portraitImage = preparedImage ?? bestVersionPreviewImage(from: capture)
        return portraitImage.jpegData(compressionQuality: 0.86) ?? capture.imageData
    }

    private var successIsLocked: Bool {
        guard case .success(let result) = phase else {
            return false
        }

        return result.decision.isLocked(currentPremiumStatus: premiumAccessManager.isPremium)
    }

    private func teaserDecisionForGeneratedScan() -> BestVersionTeaserDecision {
        if premiumAccessManager.isPremium {
            return .premium
        }

        return .freeTeaser
    }

    private func handleUpgradeClick() {
        EntryOnboardingHaptics.advance()
        AnalyticsManager.logRaw(
            "best_version_upgrade_clicked",
            parameters: safeAnalyticsParameters(for: currentTeaserDecision)
        )
        guard case .success(let result) = phase else { return }
        onComplete(result.response)
    }

    private func handleContinue(_ response: BestVersionScanResponse, locked: Bool) {
        EntryOnboardingHaptics.success()
        AnalyticsManager.logRaw(
            "best_version_continue_free_clicked",
            parameters: safeAnalyticsParameters(for: currentTeaserDecision)
        )
        onComplete(response)
    }

    private var currentTeaserDecision: BestVersionTeaserDecision? {
        guard case .success(let result) = phase else {
            return nil
        }

        return result.decision
    }

    private func trackBestVersionEvent(_ eventName: String, decision: BestVersionTeaserDecision) {
        AnalyticsManager.logRaw(eventName, parameters: safeAnalyticsParameters(for: decision))
    }

    private func safeAnalyticsParameters(for decision: BestVersionTeaserDecision?) -> [String: Any] {
        [
            "source": "entry_onboarding_best_version",
            "is_premium": premiumAccessManager.isPremium,
            "access_state": decision?.rawValue ?? "unknown"
        ]
    }
}

private struct BestVersionScanSuccessResult {
    let response: BestVersionScanResponse
    let decision: BestVersionTeaserDecision
}

private enum BestVersionTeaserDecision: String {
    case premium
    case freeTeaser = "free_teaser"
    case paywalled

    var teaserVisible: Bool {
        switch self {
        case .premium, .freeTeaser:
            true
        case .paywalled:
            false
        }
    }

    var analyticsEventName: String? {
        switch self {
        case .premium:
            nil
        case .freeTeaser:
            "best_version_teaser_shown"
        case .paywalled:
            "best_version_paywall_shown"
        }
    }

    func isLocked(currentPremiumStatus: Bool) -> Bool {
        if currentPremiumStatus {
            return false
        }

        switch self {
        case .premium, .freeTeaser:
            return false
        case .paywalled:
            return true
        }
    }
}

private enum EntryBestVersionScanPhase {
    case idle
    case preparing
    case uploading
    case creating
    case finalising
    case success(BestVersionScanSuccessResult)
    case faceDetectionFailed(String)
    case error(BestVersionFailureState)
    case missingImage

    var id: String {
        switch self {
        case .idle:
            "idle"
        case .preparing:
            "preparing"
        case .uploading:
            "uploading"
        case .creating:
            "creating"
        case .finalising:
            "finalising"
        case .success(let result):
            "success-\(result.response.scanID)-\(result.decision.rawValue)"
        case .faceDetectionFailed(let message):
            "face_detection_failed-\(message)"
        case .error(let state):
            "error-\(state.id)"
        case .missingImage:
            "missingImage"
        }
    }

    var isProcessing: Bool {
        switch self {
        case .preparing, .uploading, .creating, .finalising:
            true
        default:
            false
        }
    }

    var loadingLabel: String {
        switch self {
        case .preparing:
            "Preparing scan"
        case .uploading:
            "Uploading image"
        case .creating:
            "Creating best version"
        case .finalising:
            "Finalising result"
        default:
            "Preparing scan"
        }
    }

    var progressTitle: String {
        switch self {
        case .preparing:
            "Preparing scan"
        case .uploading:
            "Uploading image"
        case .creating:
            "Creating best version"
        case .finalising:
            "Finalising result"
        default:
            "Preparing scan"
        }
    }

    func displayProgress(elapsed: TimeInterval) -> Double {
        switch self {
        case .preparing:
            return min(0.18, 0.05 + (elapsed / 18.0))
        case .uploading:
            return min(0.42, 0.20 + (elapsed / 55.0))
        case .creating:
            return min(0.90, 0.48 + (elapsed / 180.0))
        case .finalising:
            return min(0.98, 0.92 + (elapsed / 18.0))
        default:
            return min(0.24, 0.08 + (elapsed / 80.0))
        }
    }
}

private enum BestVersionFailureState: Equatable {
    case network
    case generic(String)

    var id: String {
        switch self {
        case .network:
            "network"
        case .generic(let message):
            "generic-\(message)"
        }
    }

    var title: String {
        switch self {
        case .network:
            "Connection issue"
        case .generic:
            "Preview failed"
        }
    }

    var message: String {
        switch self {
        case .network:
            "Connection issue while generating your preview."
        case .generic(let message):
            message
        }
    }
}

private struct BestVersionComparison: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let originalImage: UIImage?
    let originalImageURL: String?
    let generatedImageURL: String
    let locked: Bool
    let teaserVisible: Bool
    let onUpgradeClick: () -> Void
    let onContinue: () -> Void

    @State private var revealFraction = 0.5
    @State private var isDraggingComparison = false
    @State private var comparisonAnimationRevision = 0

    var body: some View {
        VStack(spacing: 14) {
            interactiveComparison
            .aspectRatio(3.0 / 4.0, contentMode: .fit)
            .frame(maxWidth: 320)
            .frame(maxWidth: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 30, style: .continuous)
                    .stroke(Color.white.opacity(0.12), lineWidth: 1)
            )

            VStack(spacing: 8) {
                Text(primaryCopy)
                    .font(.system(size: 22, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                Text(secondaryCopy)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(EntryOnboardingStyle.mutedText)
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(18)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(EntryOnboardingStyle.panelStrong)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(EntryOnboardingStyle.purpleSoft.opacity(0.20), lineWidth: 1)
            )

            VStack(spacing: 10) {
                Button(action: onUpgradeClick) {
                    EntryOnboardingPrimaryButtonLabel(
                        title: "Continue",
                        isActive: true,
                        progress: 0.98
                    )
                }
                .buttonStyle(EntryOnboardingTactileButtonStyle())

                Button(action: onContinue) {
                    Text("Will do later")
                        .font(.system(size: 16, weight: .black, design: .rounded))
                        .foregroundStyle(Color.white.opacity(0.74))
                        .frame(maxWidth: .infinity)
                        .frame(height: 52)
                        .background(
                            Capsule(style: .continuous)
                                .fill(Color.white.opacity(0.08))
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .stroke(Color.white.opacity(0.10), lineWidth: 1)
                        )
                }
                .buttonStyle(EntryOnboardingTactileButtonStyle())
                .accessibilityHint("Continues onboarding without purchasing Premium")
            }
        }
        .task(id: comparisonAnimationRevision) {
            await runAutomaticComparison()
        }
        .onChange(of: generatedImageURL) { _, _ in
            comparisonAnimationRevision += 1
        }
    }

    @MainActor
    private func runAutomaticComparison() async {
        guard !reduceMotion else {
            revealFraction = 0.5
            return
        }
        guard !isDraggingComparison else { return }

        var movesRight = revealFraction <= 0.5

        while !Task.isCancelled {
            let target: CGFloat = movesRight ? 0.86 : 0.14
            let duration = max(1.2, Double(abs(target - revealFraction)) * 4.4)

            withAnimation(.easeInOut(duration: duration)) {
                revealFraction = target
            }
            try? await Task.sleep(nanoseconds: UInt64(duration * 1_000_000_000))
            guard !Task.isCancelled else { return }
            movesRight.toggle()
        }
    }

    private var interactiveComparison: some View {
        GeometryReader { geometry in
            let width = max(geometry.size.width, 1)
            let handleX = min(max(width * revealFraction, 18), width - 18)

            ZStack(alignment: .leading) {
                generatedImageView
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .opacity(locked && !teaserVisible ? 0.62 : 1)

                originalImageView
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .mask(alignment: .leading) {
                        Rectangle()
                            .frame(width: width * revealFraction)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                LinearGradient(
                    colors: [
                        Color.black.opacity(0.02),
                        .clear,
                        Color.black.opacity(0.60)
                    ],
                    startPoint: .center,
                    endPoint: .bottom
                )

                VStack {
                    HStack {
                        comparisonPill(title: "Before", symbol: "person.crop.square")
                        Spacer()
                        comparisonPill(title: "After", symbol: "sparkles")
                    }

                    Spacer()

                    HStack(spacing: 8) {
                        Image(systemName: "arrow.left.and.right")
                            .font(.system(size: 13, weight: .bold))
                        Text("Drag to compare")
                            .font(.system(size: 13, weight: .black, design: .rounded))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 13)
                    .frame(height: 36)
                    .background(
                        Capsule(style: .continuous)
                            .fill(Color.black.opacity(0.48))
                            .overlay(Capsule(style: .continuous).stroke(Color.white.opacity(0.14), lineWidth: 1))
                    )
                }
                .padding(16)

                Rectangle()
                    .fill(Color.white.opacity(0.92))
                    .frame(width: 3, height: geometry.size.height)
                    .shadow(color: Color.black.opacity(0.36), radius: 4)
                    .position(x: handleX, y: geometry.size.height / 2)

                Circle()
                    .fill(EntryOnboardingStyle.primaryGradient)
                    .frame(width: 46, height: 46)
                    .overlay(
                        Image(systemName: "arrow.left.and.right")
                            .font(.system(size: 16, weight: .black))
                            .foregroundStyle(.white)
                    )
                    .overlay(Circle().stroke(Color.white.opacity(0.76), lineWidth: 2))
                    .shadow(color: Color.black.opacity(0.38), radius: 10, x: 0, y: 5)
                    .position(x: handleX, y: geometry.size.height / 2)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        if !isDraggingComparison {
                            isDraggingComparison = true
                            comparisonAnimationRevision += 1
                        }
                        revealFraction = min(max(value.location.x / width, 0.04), 0.96)
                    }
                    .onEnded { value in
                        revealFraction = min(max(value.location.x / width, 0.04), 0.96)
                        isDraggingComparison = false
                        comparisonAnimationRevision += 1
                    }
            )
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Before and after Best Version comparison")
            .accessibilityValue(
                "Before (Int(revealFraction * 100)) percent, after (Int((1 - revealFraction) * 100)) percent"
            )
            .accessibilityHint("Swipe up or down to move the comparison bar")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment:
                    revealFraction = min(revealFraction + 0.1, 0.96)
                case .decrement:
                    revealFraction = max(revealFraction - 0.1, 0.04)
                @unknown default:
                    break
                }
            }
        }
    }

    private func comparisonPill(title: String, symbol: String) -> some View {
        HStack(spacing: 7) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .bold))
            Text(title)
                .font(.system(size: 12, weight: .black, design: .rounded))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 10)
        .frame(height: 30)
        .background(
            Capsule(style: .continuous)
                .fill(Color.black.opacity(0.42))
                .overlay(Capsule(style: .continuous).stroke(Color.white.opacity(0.12), lineWidth: 1))
        )
    }

    private var originalImageView: some View {
        ZStack {
            if let originalImage {
                Image(uiImage: originalImage)
                    .resizable()
                    .scaledToFill()
            } else if let originalImageURL,
                      let url = Self.previewURL(from: originalImageURL) {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .scaledToFill()
                    case .failure:
                        placeholderImage
                    default:
                        loadingImage
                    }
                }
            } else {
                placeholderImage
            }
        }
        .aspectRatio(3.0 / 4.0, contentMode: .fill)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
    }

    private var generatedImageView: some View {
        ZStack {
            if let url = Self.previewURL(from: generatedImageURL) {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .scaledToFill()
                    case .failure:
                        placeholderImage
                    default:
                        loadingImage
                    }
                }
            } else {
                placeholderImage
            }
        }
        .aspectRatio(3.0 / 4.0, contentMode: .fill)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
    }

    private static func previewURL(from rawValue: String) -> URL? {
        let trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return nil
        }

        return URL(string: trimmed)
    }

    private var placeholderImage: some View {
        ZStack {
            EntryOnboardingStyle.panelStrong
            Image(systemName: "photo")
                .font(.system(size: 34, weight: .bold))
                .foregroundStyle(EntryOnboardingStyle.mutedText)
        }
    }

    private var loadingImage: some View {
        ZStack {
            EntryOnboardingStyle.panelStrong
            SwiftUI.ProgressView()
                .tint(.white)
        }
    }

    private var primaryCopy: String {
        "Ready to reach your potential?"
    }

    private var secondaryCopy: String {
        "Premium adds the full glow-up plan, progress scans, and personalised upgrades. You can continue with AIscend Free below."
    }
}

private struct BestVersionProgressPanel: View {
    let startedAt: Date
    let phase: EntryBestVersionScanPhase

    var body: some View {
        TimelineView(.periodic(from: startedAt, by: 0.8)) { context in
            let elapsed = context.date.timeIntervalSince(startedAt)
            let progress = phase.displayProgress(elapsed: elapsed)

            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(phase.progressTitle)
                        .font(.system(size: 15, weight: .black, design: .rounded))
                        .foregroundStyle(.white)

                    Spacer()

                    Text("\(Int(progress * 100))%")
                        .font(.system(size: 14, weight: .black, design: .rounded))
                        .foregroundStyle(EntryOnboardingStyle.purpleSoft)
                        .monospacedDigit()
                }

                GeometryReader { proxy in
                    Capsule(style: .continuous)
                        .fill(Color.white.opacity(0.12))
                        .overlay(alignment: .leading) {
                            Capsule(style: .continuous)
                                .fill(EntryOnboardingStyle.primaryGradient)
                                .frame(width: proxy.size.width * progress)
                        }
                }
                .frame(height: 8)
            }
            .padding(18)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(EntryOnboardingStyle.panelStrong)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Color.white.opacity(0.08), lineWidth: 1)
            )
        }
    }
}

#Preview {
    EntryBestVersionScanOnboardingPage(
        capture: nil,
        userImprovements: ["jawline", "skin clarity"],
        userGoals: ["look more photogenic"],
        userLookmodels: ["David Gandy"],
        session: AuthSessionStore(),
        onComplete: { _ in },
        onSkip: {},
        onRetakePhoto: {},
        onUploadDifferentImage: {}
    )
}

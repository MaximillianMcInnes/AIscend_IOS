//
//  EntryBestVersionScanOnboardingPage.swift
//  AIscend
//

import SwiftUI
import UIKit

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
    @State private var activePaywall: AIScendPremiumPaywallPresentation?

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
                        case .idle, .preparing, .uploading, .creating, .finalising:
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
            startIfNeeded()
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
        .fullScreenCover(item: $activePaywall) { presentation in
            AIScendPremiumPaywallView(
                variant: presentation.variant,
                offer: presentation.offer,
                baseplate: presentation.baseplate,
                isDismissable: presentation.isDismissable,
                onDismiss: {
                    activePaywall = nil
                },
                onPurchase: { productID in
                    if await premiumAccessManager.purchase(productID: productID) {
                        AIscendHaptics.success()
                        activePaywall = nil
                        return true
                    }

                    AIscendHaptics.error()
                    return false
                },
                onRestore: {
                    if await premiumAccessManager.restorePurchases() {
                        AIscendHaptics.success()
                        activePaywall = nil
                        return true
                    }

                    AIscendHaptics.error()
                    return false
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

                Button(action: skipPreview) {
                    Text("Skip for now")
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
                .accessibilityLabel("Skip Best Version preview for now")
                .accessibilityHint("Continues onboarding without waiting for a preview")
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
        default:
            "Generating your best-version preview..."
        }
    }

    private var subtitle: String {
        switch phase {
        case .success:
            successIsLocked
                ? "Unlock AIscend Premium to reveal what your glow-up could look like."
                : "Unlock your full glow-up plan, progress scans, and personalised upgrades."
        case .error, .faceDetectionFailed:
            "Your photo is still saved locally for this step, so retrying will not make you choose it again."
        case .missingImage:
            "Return to the previous step and capture or upload a clear front-facing photo."
        case .preparing:
            "AIScend is preparing a temporary secure scan session before the preview runs."
        case .uploading:
            "AIScend is securely uploading your photo to prepare the preview model."
        case .creating:
            "The preview model is running now. This can take up to a couple of minutes when demand is high."
        case .finalising:
            "Your generated image is ready. AIScend is loading the before-and-after preview."
        default:
            "AIScend will keep this screen updated while your photo uploads and the preview model runs."
        }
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
                    ? "Best Version generation can take up to a couple of minutes. Keep AIScend open."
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
                symbol: locked ? "lock.fill" : "checkmark.seal.fill",
                title: locked
                    ? "Premium keeps your reveal, full glow-up plan, progress scans, and personalised upgrades connected."
                    : "Unlock your full glow-up plan, progress scans, and personalised upgrades."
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
                    recoveryButtonLabel(title: "Continue later", symbol: "clock.arrow.circlepath")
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
                    title: "Skip for now",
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

        return "AIScend could not generate your Best Version preview. Try again in a moment."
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
        PreauthImageUploadStore.currentDeviceID()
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

        return Int.random(in: 0..<3) == 0 ? .freeTeaser : .paywalled
    }

    private func handleUpgradeClick() {
        EntryOnboardingHaptics.advance()
        AnalyticsManager.logRaw(
            "best_version_upgrade_clicked",
            parameters: safeAnalyticsParameters(for: currentTeaserDecision)
        )
        activePaywall = AIScendPremiumPaywallPresentation(
            variant: .transformation,
            offer: .threeDayTrial
        )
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
    let originalImage: UIImage?
    let originalImageURL: String?
    let generatedImageURL: String
    let locked: Bool
    let teaserVisible: Bool
    let onUpgradeClick: () -> Void
    let onContinue: () -> Void

    @State private var revealIsSettled = false

    private var shouldReveal: Bool {
        !locked || teaserVisible
    }

    private var potentialOpacity: Double {
        shouldReveal
            ? (revealIsSettled ? 1.0 : 0.18)
            : (revealIsSettled ? 0.58 : 0.20)
    }

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                if shouldReveal {
                    revealedComparison
                } else {
                    lockedComparison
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
                        title: "Start now",
                        isActive: true,
                        progress: 0.98
                    )
                }
                .buttonStyle(EntryOnboardingTactileButtonStyle())

                Button(action: onContinue) {
                    Text(locked ? "Maybe later" : "Continue with free plan")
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
            }
        }
        .onAppear {
            settleReveal()
        }
        .onChange(of: generatedImageURL) { _, _ in
            settleReveal()
        }
    }

    private func settleReveal() {
        revealIsSettled = false
        withAnimation(.easeInOut(duration: 1.15)) {
            revealIsSettled = true
        }
    }

    private var revealedComparison: some View {
        GeometryReader { geometry in
            ZStack {
                originalImageView
                    .frame(width: geometry.size.width, height: geometry.size.height)

                generatedImageView
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .opacity(potentialOpacity)

                LinearGradient(
                    colors: [
                        Color.black.opacity(0.02),
                        EntryOnboardingStyle.purple.opacity(0.14),
                        Color.black.opacity(0.64)
                    ],
                    startPoint: .center,
                    endPoint: .bottom
                )

                comparisonLabels
            }
        }
    }

    private var lockedComparison: some View {
        GeometryReader { geometry in
            ZStack {
                originalImageView
                    .frame(width: geometry.size.width, height: geometry.size.height)

                generatedImageView
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .opacity(potentialOpacity)

                LinearGradient(
                    colors: [
                        Color.black.opacity(0.04),
                        EntryOnboardingStyle.purple.opacity(0.18),
                        Color.black.opacity(0.66)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )

                VStack {
                    HStack {
                        comparisonPill(title: "Current", symbol: "person.crop.square")
                        Spacer()
                        comparisonPill(title: "Potential", symbol: "sparkles")
                    }

                    Spacer()
                }
                .padding(16)
            }
        }
    }

    private var comparisonLabels: some View {
        VStack {
            HStack {
                comparisonPill(title: "Current", symbol: "person.crop.square")
                Spacer()
                comparisonPill(title: "Potential", symbol: "sparkles")
            }
            Spacer()

            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                    .font(.system(size: 15, weight: .bold))
                Text("Current / Potential")
                    .font(.system(size: 14, weight: .black, design: .rounded))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .frame(height: 40)
            .background(
                Capsule(style: .continuous)
                    .fill(Color.black.opacity(0.42))
                    .overlay(Capsule(style: .continuous).stroke(Color.white.opacity(0.12), lineWidth: 1))
            )
        }
        .padding(16)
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
        "Start your personalised glow-up plan with progress scans and upgrades built around this preview."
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

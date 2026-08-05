//
//  ScanCaptureFlowView.swift
//  AIscend
//

import SwiftUI
import UIKit

struct ScanCaptureFlowView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let session: AuthSessionStore
    let isPremium: Bool
    let onOpenRoutine: () -> Void
    let onOpenGlowUpPlan: (PersistedScanRecord) -> Void
    let onOpenChat: () -> Void
    let onReturnHome: () -> Void
    let onDismiss: () -> Void

    @ObservedObject private var badgeManager: BadgeManager
    @ObservedObject private var dailyCheckInStore: DailyCheckInStore
    @ObservedObject private var notificationManager: NotificationManager

    @State private var frontPreview: UIImage?
    @State private var frontImageData: Data?
    @State private var sidePreview: UIImage?
    @State private var sideImageData: Data?
    @State private var showingResults = false
    @State private var scanResult: PersistedScanRecord?
    @State private var scanPhase: ScanAnalysisRequestPhase = .idle
    @State private var scanErrorMessage: String?
    @State private var scanErrorAlert: ScanFlowErrorAlert?
    @State private var activePostScanPaywall: AIScendPremiumPaywallPresentation?
    @State private var activeStep: ScanCaptureStep = .front
    @State private var captureStepDirection: ScanCaptureStepDirection = .forward
    @State private var scanTask: Task<Void, Never>?
    @State private var autoAdvanceTask: Task<Void, Never>?
    @State private var showingFaceDataConsent = false
    @State private var isRecordingFaceDataConsent = false
    @StateObject private var premiumAccessManager = PremiumAccessManager.shared

    private let scanAnalysisService: ScanAnalysisServiceProtocol
    private let scanResultsRepository: ScanResultsRepositoryProtocol
    private let skinScanRepository: SkinScanRepositoryProtocol
    private let styleProfileUpdater: StyleProfileUpdating

    init(
        session: AuthSessionStore,
        badgeManager: BadgeManager,
        dailyCheckInStore: DailyCheckInStore,
        notificationManager: NotificationManager,
        isPremium: Bool = false,
        scanAnalysisService: ScanAnalysisServiceProtocol = ScanAnalysisService(),
        scanResultsRepository: ScanResultsRepositoryProtocol = ScanResultsRepository(),
        skinScanRepository: SkinScanRepositoryProtocol = FirestoreSkinScanRepository(),
        styleProfileUpdater: StyleProfileUpdating = StyleProfileUpdateService(),
        onOpenRoutine: @escaping () -> Void = {},
        onOpenGlowUpPlan: @escaping (PersistedScanRecord) -> Void = { _ in },
        onOpenChat: @escaping () -> Void = {},
        onReturnHome: @escaping () -> Void = {},
        onDismiss: @escaping () -> Void = {}
    ) {
        self.session = session
        self.isPremium = isPremium
        self.onOpenRoutine = onOpenRoutine
        self.onOpenGlowUpPlan = onOpenGlowUpPlan
        self.onOpenChat = onOpenChat
        self.onReturnHome = onReturnHome
        self.onDismiss = onDismiss
        self.scanAnalysisService = scanAnalysisService
        self.scanResultsRepository = scanResultsRepository
        self.skinScanRepository = skinScanRepository
        self.styleProfileUpdater = styleProfileUpdater
        self._badgeManager = ObservedObject(wrappedValue: badgeManager)
        self._dailyCheckInStore = ObservedObject(wrappedValue: dailyCheckInStore)
        self._notificationManager = ObservedObject(wrappedValue: notificationManager)
    }

    var body: some View {
        ZStack {
            if scanPhase.isLoading {
                ScanAnalysisLoadingView(phase: scanPhase, onCancel: cancelScan)
                    .transition(.opacity.combined(with: .scale(scale: 0.98)))
            } else {
                activeCaptureStepPage
                    .transition(captureStepTransition)
            }
        }
        .animation(captureStepAnimation, value: activeStep)
        .animation(reduceMotion ? .easeInOut(duration: 0.12) : .easeInOut(duration: 0.24), value: scanPhase.isLoading)
        .preferredColorScheme(ColorScheme.dark)
        .alert(item: $scanErrorAlert) { alert in
            if alert.canRetry {
                Alert(
                    title: Text(alert.title),
                    message: Text(alert.message),
                    primaryButton: .default(Text("Try Again")) {
                        requestConsentOrAnalyze()
                    },
                    secondaryButton: .cancel(Text("Review Photos"))
                )
            } else {
                Alert(
                    title: Text(alert.title),
                    message: Text(alert.message),
                    dismissButton: .default(Text("Got it"))
                )
            }
        }
        .sheet(isPresented: $showingFaceDataConsent) {
            ScanFaceDataConsentView(
                isWorking: isRecordingFaceDataConsent,
                onAgree: {
                    Task {
                        await acceptFaceDataConsentAndAnalyze()
                    }
                },
                onCancel: {
                    showingFaceDataConsent = false
                }
            )
            .presentationDetents([.height(340), .large])
            .presentationDragIndicator(.visible)
        }
        .fullScreenCover(isPresented: $showingResults) {
            ScanResultsFlowView(
                session: session,
                initialResult: scanResult,
                badgeManager: badgeManager,
                dailyCheckInStore: dailyCheckInStore,
                notificationManager: notificationManager,
                isUserPremium: effectivePremiumAccess,
                onOpenScan: {
                    showingResults = false
                },
                onOpenRoutine: onOpenRoutine,
                onOpenGlowUpPlan: onOpenGlowUpPlan,
                onOpenChat: onOpenChat,
                onReturnHome: onReturnHome,
                onDismiss: {
                    showingResults = false
                    onDismiss()
                }
            )
        }
        .fullScreenCover(item: $activePostScanPaywall) { presentation in
            AIScendPremiumPaywallView(
                variant: presentation.variant,
                offer: presentation.offer,
                baseplate: presentation.baseplate,
                isDismissable: presentation.isDismissable,
                onDismiss: {
                    activePostScanPaywall = nil
                    showResultsAfterPostScanGate()
                },
                onPurchase: { productId in
                    if await premiumAccessManager.purchase(productID: productId) {
                        AIscendHaptics.success()
                        activePostScanPaywall = nil
                        showResultsAfterPostScanGate()
                        return true
                    } else {
                        AIscendHaptics.error()
                        return false
                    }
                },
                onRestore: {
                    if await premiumAccessManager.restorePurchases() {
                        AIscendHaptics.success()
                        activePostScanPaywall = nil
                        showResultsAfterPostScanGate()
                        return true
                    } else {
                        AIscendHaptics.error()
                        return false
                    }
                }
            )
        }
    }

    @ViewBuilder
    private var activeCaptureStepPage: some View {
        switch activeStep {
        case .front:
            ScanCapturePageView(
                title: "Upload front selfie",
                subtitle: "Take the photo in AIScend or upload a clear front-facing image. Keep your face centered, relaxed, and evenly lit.",
                image: frontPreview,
                symbol: "face.smiling",
                guide: .front,
                buttonTitle: frontPreview == nil ? "Upload Photo" : "Replace Upload",
                stepTitle: "Step 1 of 2",
                onBack: nil,
                onClose: onDismiss,
                onPickImage: { image, data in
                    updateImage(image, data: data, slot: .front)
                },
                onContinue: frontImageData == nil ? nil : {
                    advanceToSide()
                },
                continueTitle: "Continue",
                footnote: nil
            )

        case .side:
            ScanCapturePageView(
                title: "Upload side profile",
                subtitle: "Turn sideways for a clean profile. Keep your jaw, chin, neck, and forehead visible inside the guide.",
                image: sidePreview,
                symbol: "person.crop.square",
                guide: .side,
                buttonTitle: sidePreview == nil ? "Upload Photo" : "Replace Upload",
                stepTitle: "Step 2 of 2",
                onBack: {
                    returnToFront()
                },
                onClose: onDismiss,
                onPickImage: { image, data in
                    updateImage(image, data: data, slot: .side)
                },
                onContinue: sideImageData == nil ? nil : {
                    requestConsentOrAnalyze()
                },
                continueTitle: "Analyze Scan",
                footnote: scanErrorMessage
            )
        }
    }

    private var captureStepAnimation: Animation {
        reduceMotion ? .easeInOut(duration: 0.12) : .smooth(duration: 0.26)
    }

    private var captureStepTransition: AnyTransition {
        switch captureStepDirection {
        case .forward:
            return .asymmetric(
                insertion: .move(edge: .trailing).combined(with: .opacity),
                removal: .move(edge: .leading).combined(with: .opacity)
            )
        case .backward:
            return .asymmetric(
                insertion: .move(edge: .leading).combined(with: .opacity),
                removal: .move(edge: .trailing).combined(with: .opacity)
            )
        }
    }

    @MainActor
    private func updateImage(_ image: UIImage?, data: Data?, slot: ScanCaptureImageSlot) {
        scanResult = nil
        scanErrorMessage = nil

        switch slot {
        case .front:
            frontPreview = image
            frontImageData = data
            if data != nil {
                scheduleAutoAdvanceFromFront()
            }
        case .side:
            sidePreview = image
            sideImageData = data
        }

        if frontImageData != nil, sideImageData != nil {
            AIscendHaptics.success()
        }
    }

    @MainActor
    private func scheduleAutoAdvanceFromFront() {
        autoAdvanceTask?.cancel()
        autoAdvanceTask = Task { @MainActor in
            if !reduceMotion {
                try? await Task.sleep(nanoseconds: 220_000_000)
            }

            guard !Task.isCancelled, activeStep == .front, frontImageData != nil else {
                return
            }

            advanceToSide()
        }
    }

    @MainActor
    private func advanceToSide() {
        autoAdvanceTask?.cancel()
        captureStepDirection = .forward
        withAnimation(captureStepAnimation) {
            activeStep = .side
        }
    }

    @MainActor
    private func returnToFront() {
        autoAdvanceTask?.cancel()
        captureStepDirection = .backward
        withAnimation(captureStepAnimation) {
            activeStep = .front
        }
    }

    @MainActor
    private func requestConsentOrAnalyze() {
        guard frontImageData != nil, sideImageData != nil else {
            presentScanError(
                title: "Photos needed",
                message: "Select both a front selfie and a side-profile photo before running the scan."
            )
            return
        }

        guard frontPreview != nil, sidePreview != nil else {
            presentScanError(
                title: "Photos needed",
                message: "Select both a front selfie and a side-profile photo before running the scan."
            )
            return
        }

        if ScanFaceDataConsentStore.hasValidConsent(for: session.user) {
            startAnalyzeScan()
        } else {
            showingFaceDataConsent = true
        }
    }

    @MainActor
    private func acceptFaceDataConsentAndAnalyze() async {
        guard !isRecordingFaceDataConsent else {
            return
        }

        isRecordingFaceDataConsent = true
        await ScanFaceDataConsentStore.recordConsent(for: session.user)
        isRecordingFaceDataConsent = false
        showingFaceDataConsent = false
        startAnalyzeScan()
    }

    @MainActor
    private func startAnalyzeScan() {
        guard scanTask == nil else { return }

        scanTask = Task {
            await analyzeScan()
        }
    }

    @MainActor
    private func cancelScan() {
        scanTask?.cancel()
        scanTask = nil
        scanPhase = .idle
        captureStepDirection = .backward
        activeStep = .side
        scanErrorMessage = "Scan cancelled."
    }

    @MainActor
    private func analyzeScan() async {
        defer {
            if scanPhase.isLoading {
                scanPhase = .idle
            }
            scanTask = nil
        }

        guard let frontImageData, let sideImageData else {
            presentScanError(
                title: "Photos needed",
                message: "Select both a front selfie and a side-profile photo before running the scan."
            )
            return
        }

        guard ScanFaceDataConsentStore.hasValidConsent(for: session.user) else {
            showingFaceDataConsent = true
            return
        }

        scanErrorMessage = nil

        do {
            scanPhase = .preparing
            let result = try await scanAnalysisService.analyze(
                frontImageData: frontImageData,
                sideImageData: sideImageData,
                email: session.user?.email,
                userID: session.user?.id,
                isPremium: effectivePremiumAccess,
                hasFaceDataConsent: true,
                onPhaseChange: { phase in
                    await MainActor.run {
                        guard scanPhase.isLoading else { return }
                        scanPhase = phase
                    }
                }
            )
            scanPhase = .complete
            let archivedResult = await ScanCaptureLocalImageStore.resultBySavingImages(
                for: result,
                frontImageData: frontImageData,
                sideImageData: sideImageData
            )

            guard !Task.isCancelled else { return }

            // Persist the scan before any derived profile work so Style can always
            // resolve its source record after interruption or app restart.
            await scanResultsRepository.storeLatestPersistedResult(archivedResult)
            scanResult = archivedResult

            if let userID = session.user?.id,
               let skinScan = SkinAnalysisResponseMapper.savedScan(
                   from: archivedResult,
                   authenticatedUserUID: userID
               ) {
                // Skin Labs persistence is idempotent and deliberately does not
                // delay presentation of the completed result.
                Task {
                    try? await skinScanRepository.saveScan(skinScan)
                }
            }

            AIscendHaptics.success()
            await PremiumAccessManager.shared.recordFreeScanUsedIfNeeded()
            do {
                try await styleProfileUpdater.handle(archivedResult, completion: .succeeded)
            } catch {
                StyleProfileLogger.event(
                    "post_scan_style_update_deferred",
                    scanID: archivedResult.meta.scanId,
                    error: error
                )
            }
            guard !Task.isCancelled else { return }
            NotificationCenter.default.post(name: .aiscendScanCompleted, object: archivedResult)
            await presentResultsAfterAnalysis()
        } catch is CancellationError {
            scanPhase = .idle
            scanErrorMessage = "Scan cancelled."
        } catch {
            guard !Task.isCancelled else {
                scanPhase = .idle
                scanErrorMessage = "Scan cancelled."
                return
            }
            scanPhase = .error
            presentScanError(error)
        }
    }

    @MainActor
    private func validateSelectedScanImage(_ image: UIImage, slot: ScanCaptureImageSlot) async throws {
        let result = try await FaceVerificationService.validateExactlyOneFace(in: image)
        guard result.isValid else {
            switch slot {
            case .front:
                captureStepDirection = .backward
                activeStep = .front
            case .side:
                captureStepDirection = .forward
                activeStep = .side
            }

            throw ScanAnalysisError.localFaceValidation(result.errorMessage ?? FaceVerificationUserMessage.unreadableImage)
        }
    }

    @MainActor
    private func presentResultsAfterAnalysis() async {
        if !reduceMotion {
            try? await Task.sleep(nanoseconds: 160_000_000)
        }

        guard !Task.isCancelled else {
            return
        }

        if !effectivePremiumAccess {
            AIScendPaywallAnalytics.trackPaywallRequest(
                feature: .scanTransformation,
                accessPlan: .free,
                source: "post-scan-before-results"
            )
            activePostScanPaywall = AIScendPremiumPaywallPresentation(
                variant: .transformation,
                offer: .threeDayTrial
            )
            return
        }

        showingResults = true
    }

    @MainActor
    private func showResultsAfterPostScanGate() {
        guard scanResult != nil else {
            return
        }

        showingResults = true
    }

    private func presentScanError(_ error: Error) {
        let title: String
        let message: String

        if let scanError = error as? ScanAnalysisError {
            title = "Analysis could not be completed"
            message = [scanError.alertTitle, scanError.errorDescription, scanError.recoverySuggestion]
                .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty }
                .joined(separator: "\n\n")
        } else {
            title = "Analysis could not be completed"
            message = "AIScend could not finish the analysis. Check your connection and try again."
        }

        presentScanError(title: title, message: message, canRetry: true)
    }

    private func presentScanError(title: String, message: String, canRetry: Bool = false) {
        if canRetry || title.localizedCaseInsensitiveContains("failed") {
            AIscendHaptics.error()
        } else {
            AIscendHaptics.warning()
        }
        scanErrorMessage = message
        scanErrorAlert = ScanFlowErrorAlert(title: title, message: message, canRetry: canRetry)
    }
}

private extension ScanCaptureFlowView {
    var effectivePremiumAccess: Bool {
        isPremium || premiumAccessManager.isPremium
    }
}

extension ScanAnalysisRequestPhase {
    var isLoading: Bool {
        switch self {
        case .preparing, .uploading, .analysing, .complete:
            return true
        case .idle, .error:
            return false
        }
    }

    var loadingTitle: String {
        switch self {
        case .preparing:
            return "Preparing photos"
        case .uploading:
            return "Uploading your scan"
        case .analysing:
            return "Building your scan"
        case .complete:
            return "Opening your reveal"
        case .idle, .error:
            return "Building your scan"
        }
    }

    var loadingDetail: String {
        switch self {
        case .preparing:
            return "AIScend is preparing your front and side photos for a secure analysis."
        case .uploading:
            return "Your prepared images are being sent securely while the interface stays responsive."
        case .analysing:
            return "AIScend is measuring facial balance, symmetry, and lower-face structure."
        case .complete:
            return "The analysis is ready. AIScend is preparing your result pages now."
        case .idle, .error:
            return "AIScend is measuring facial balance, symmetry, and lower-face structure."
        }
    }
}

private enum ScanCaptureStep {
    case front
    case side
}

private enum ScanCaptureStepDirection {
    case forward
    case backward
}

private enum ScanCaptureImageSlot {
    case front
    case side
}

private enum ScanCaptureLocalImageStore {
    static func resultBySavingImages(
        for result: PersistedScanRecord,
        frontImageData: Data,
        sideImageData: Data
    ) async -> PersistedScanRecord {
        await Task.detached(priority: .utility) {
            let scanID = result.meta.scanId?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
                ?? "scan-\(UUID().uuidString)"

            var copy = result
            if shouldReplaceImageURL(copy.meta.frontUrl),
               let frontPath = save(frontImageData, scanID: scanID, kind: "front") {
                copy.meta.frontUrl = frontPath
            }

            if shouldReplaceImageURL(copy.meta.sideUrl),
               let sidePath = save(sideImageData, scanID: scanID, kind: "side") {
                copy.meta.sideUrl = sidePath
            }

            copy.savedAt = copy.savedAt ?? .now
            return copy
        }.value
    }

    private static func shouldReplaceImageURL(_ rawValue: String?) -> Bool {
        guard let rawValue = rawValue?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty else {
            return true
        }

        guard let url = URL(string: rawValue),
              let scheme = url.scheme?.lowercased()
        else {
            return true
        }

        return !["http", "https"].contains(scheme)
    }

    private static func save(_ data: Data, scanID: String, kind: String) -> String? {
        guard !data.isEmpty else {
            return nil
        }

        do {
            let directory = try scanCaptureDirectory()
            let safeScanID = scanID
                .components(separatedBy: CharacterSet.alphanumerics.inverted)
                .filter { !$0.isEmpty }
                .joined(separator: "-")
                .nilIfEmpty ?? UUID().uuidString
            let url = directory.appendingPathComponent("\(safeScanID)-\(kind).jpg")
            try data.write(to: url, options: [.atomic])
            return url.path
        } catch {
            return nil
        }
    }

    private static func scanCaptureDirectory() throws -> URL {
        let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let directory = root.appendingPathComponent("ScanCaptures", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }
}

private struct ScanFlowErrorAlert: Identifiable {
    let id = UUID()
    let title: String
    let message: String
    let canRetry: Bool
}

private struct ScanAnalysisLoadingView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let phase: ScanAnalysisRequestPhase
    let onCancel: () -> Void

    private let steps = ScanAnalysisStep.defaultSteps

    @State private var scanPosition = 0.12
    @State private var pulse = false
    @State private var orbit = false

    var body: some View {
        ZStack {
            ScanAnalysisLoadingBackdrop()
                .equatable()

            GeometryReader { geometry in
                let horizontalPadding = geometry.size.width < 390
                    ? AIscendTheme.Spacing.medium
                    : AIscendTheme.Spacing.large
                let contentWidth = min(560, max(0, geometry.size.width - (horizontalPadding * 2)))
                let graphicWidth = min(360, contentWidth)
                let minContentHeight = max(0, geometry.size.height - geometry.safeAreaInsets.top - geometry.safeAreaInsets.bottom)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: AIscendTheme.Spacing.large) {
                        ScanAnalysisCoreGraphic(progress: scanPosition, pulse: pulse, orbit: orbit)
                            .equatable()
                            .frame(width: graphicWidth)

                        VStack(spacing: AIscendTheme.Spacing.small) {
                            HStack(spacing: AIscendTheme.Spacing.xSmall) {
                                Image(systemName: "sparkles")
                                    .font(.system(size: 14, weight: .bold))
                                Text("AIscend analysis")
                                    .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.accentGlow)
                            }

                            Text(phase.loadingTitle)
                                .font(.system(size: 31, weight: .bold, design: .rounded))
                                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                                .multilineTextAlignment(.center)

                            Text(phase.loadingDetail)
                                .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        ScanAnalysisProgressPanel(
                            steps: steps
                        )
                        .equatable()

                        Button(action: onCancel) {
                            Label("Cancel scan", systemImage: "xmark.circle.fill")
                                .font(.system(size: 15, weight: .semibold, design: .rounded))
                                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, AIscendTheme.Spacing.medium)
                                .background(
                                    Capsule()
                                        .fill(AIscendTheme.Colors.surfaceGlass.opacity(0.72))
                                )
                                .overlay(
                                    Capsule()
                                        .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Cancel scan")
                    }
                    .frame(width: contentWidth)
                    .frame(minHeight: minContentHeight, alignment: .center)
                    .padding(.horizontal, horizontalPadding)
                    .padding(.vertical, AIscendTheme.Spacing.xLarge)
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .onAppear {
            guard !reduceMotion else {
                scanPosition = 0.55
                pulse = false
                orbit = false
                return
            }

            withAnimation(.easeInOut(duration: 1.8).repeatForever(autoreverses: true)) {
                pulse = true
            }

            withAnimation(.linear(duration: 3.2).repeatForever(autoreverses: false)) {
                orbit = true
            }

            withAnimation(.easeInOut(duration: 2.4).repeatForever(autoreverses: true)) {
                scanPosition = 0.88
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(phase.loadingTitle)
    }
}

private struct ScanAnalysisLoadingBackdrop: View, Equatable {
    var body: some View {
        ZStack {
            AIscendBackdrop()
            DashboardAmbientLayer()
        }
    }
}

private struct ScanAnalysisCoreGraphic: View, Equatable {
    let progress: Double
    let pulse: Bool
    let orbit: Bool

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            AIscendTheme.Colors.surfaceHighlight.opacity(0.92),
                            AIscendTheme.Colors.surfaceGlass.opacity(0.72),
                            AIscendTheme.Colors.accentDeep.opacity(0.24)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 30, style: .continuous)
                        .stroke(
                            LinearGradient(
                                colors: [
                                    AIscendTheme.Colors.borderStrong,
                                    AIscendTheme.Colors.accentGlow.opacity(0.42),
                                    AIscendTheme.Colors.borderSubtle
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1
                        )
                )

            VStack(spacing: AIscendTheme.Spacing.medium) {
                ZStack {
                    Circle()
                        .fill(AIscendTheme.Colors.accentPrimary.opacity(0.12))
                        .frame(width: 168, height: 168)
                        .scaleEffect(pulse ? 1.05 : 0.94)

                    Circle()
                        .stroke(AIscendTheme.Colors.accentGlow.opacity(0.20), lineWidth: 16)
                        .frame(width: 162, height: 162)
                        .scaleEffect(pulse ? 1.14 : 0.90)
                        .opacity(pulse ? 0.20 : 0.72)

                    Circle()
                        .trim(from: 0.06, to: 0.78)
                        .stroke(
                            LinearGradient(
                                colors: [
                                    AIscendTheme.Colors.accentGlow,
                                    AIscendTheme.Colors.accentCyan,
                                    AIscendTheme.Colors.accentMint
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            style: StrokeStyle(lineWidth: 10, lineCap: .round)
                        )
                        .frame(width: 138, height: 138)
                        .rotationEffect(.degrees(orbit ? 360 : 0))
                        .shadow(color: AIscendTheme.Colors.accentGlow.opacity(0.22), radius: 10, x: 0, y: 6)

                    ScanFaceMap(progress: progress)
                        .frame(width: 124, height: 124)
                }

                HStack(spacing: AIscendTheme.Spacing.small) {
                    ScanSignalPill(title: "Front", value: "locked", symbol: "checkmark.seal.fill", accent: .mint)
                    ScanSignalPill(title: "Side", value: "aligned", symbol: "viewfinder", accent: .sky)
                    ScanSignalPill(title: "Analysis", value: "active", symbol: "waveform.path.ecg", accent: .dawn)
                }
            }
            .padding(AIscendTheme.Spacing.large)
        }
        .frame(maxWidth: 360)
        .fixedSize(horizontal: false, vertical: true)
        .shadow(color: AIscendTheme.Colors.accentPrimary.opacity(0.16), radius: 18, x: 0, y: 12)
    }
}

private struct ScanFaceMap: View, Equatable {
    let progress: Double

    var body: some View {
        GeometryReader { proxy in
            let size = min(proxy.size.width, proxy.size.height)
            let scanY = size * (0.16 + (0.68 * progress))

            ZStack {
                Image(systemName: "face.smiling.inverse")
                    .font(.system(size: size * 0.55, weight: .semibold))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .symbolRenderingMode(.hierarchical)

                ForEach(ScanLandmarkPoint.points, id: \.id) { point in
                    Circle()
                        .fill(point.isPrimary ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.accentCyan)
                        .frame(width: point.isPrimary ? 6 : 4, height: point.isPrimary ? 6 : 4)
                        .shadow(color: AIscendTheme.Colors.accentGlow.opacity(0.32), radius: 3, x: 0, y: 0)
                        .position(x: size * point.x, y: size * point.y)
                        .opacity(progress > point.revealThreshold ? 1 : 0.18)
                }

                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                .clear,
                                AIscendTheme.Colors.accentGlow.opacity(0.86),
                                .clear
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: size * 0.82, height: 3)
                    .position(x: size * 0.5, y: min(size * 0.86, scanY))
            }
            .frame(width: size, height: size)
        }
    }
}

private struct ScanAnalysisProgressPanel: View, Equatable {
    let steps: [ScanAnalysisStep]

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                Text("Analysis in progress")
                    .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)
                Text("Each measurement completes at its own pace.")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
            }

            VStack(spacing: AIscendTheme.Spacing.xSmall) {
                ForEach(steps) { step in
                    HStack(spacing: AIscendTheme.Spacing.small) {
                        Image(systemName: "waveform.path.ecg")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(AIscendTheme.Colors.accentGlow)
                            .frame(width: 28, height: 28)
                            .background(AIscendTheme.Colors.accentGlow.opacity(0.14), in: Circle())

                        Text(step.title)
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)

                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, AIscendTheme.Spacing.small)
                    .padding(.vertical, AIscendTheme.Spacing.xSmall)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.32))
                    )
                }
            }
        }
        .padding(AIscendTheme.Spacing.large)
        .background(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceGlass.opacity(0.86))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }

}

private struct ScanSignalPill: View {
    let title: String
    let value: String
    let symbol: String
    let accent: RoutineAccent

    var body: some View {
        VStack(spacing: AIscendTheme.Spacing.xxSmall) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(accent.tint)
            Text(title)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
            Text(value)
                .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.82)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, AIscendTheme.Spacing.small)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceGlass.opacity(0.64))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(accent.tint.opacity(0.24), lineWidth: 1)
        )
    }
}

struct ScanAnalysisStep: Identifiable, Equatable {
    let id: String
    let title: String

    static let defaultSteps: [ScanAnalysisStep] = [
        ScanAnalysisStep(id: "balance", title: "Analyzing facial balance"),
        ScanAnalysisStep(id: "symmetry", title: "Measuring symmetry"),
        ScanAnalysisStep(id: "lower-face", title: "Evaluating lower-face structure"),
        ScanAnalysisStep(id: "dimorphism", title: "Calculating dimorphism")
    ]
}

private struct ScanLandmarkPoint: Identifiable {
    let id: Int
    let x: CGFloat
    let y: CGFloat
    let isPrimary: Bool
    let revealThreshold: Double

    static let points: [ScanLandmarkPoint] = [
        ScanLandmarkPoint(id: 0, x: 0.35, y: 0.35, isPrimary: true, revealThreshold: 0.05),
        ScanLandmarkPoint(id: 1, x: 0.65, y: 0.35, isPrimary: true, revealThreshold: 0.08),
        ScanLandmarkPoint(id: 2, x: 0.50, y: 0.48, isPrimary: false, revealThreshold: 0.18),
        ScanLandmarkPoint(id: 3, x: 0.38, y: 0.58, isPrimary: false, revealThreshold: 0.28),
        ScanLandmarkPoint(id: 4, x: 0.62, y: 0.58, isPrimary: false, revealThreshold: 0.34),
        ScanLandmarkPoint(id: 5, x: 0.50, y: 0.68, isPrimary: true, revealThreshold: 0.42),
        ScanLandmarkPoint(id: 6, x: 0.28, y: 0.50, isPrimary: false, revealThreshold: 0.52),
        ScanLandmarkPoint(id: 7, x: 0.72, y: 0.50, isPrimary: false, revealThreshold: 0.58),
        ScanLandmarkPoint(id: 8, x: 0.42, y: 0.76, isPrimary: false, revealThreshold: 0.68),
        ScanLandmarkPoint(id: 9, x: 0.58, y: 0.76, isPrimary: false, revealThreshold: 0.74)
    ]
}

private extension String {
    var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}

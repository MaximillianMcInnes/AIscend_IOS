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
    private let styleProfileUpdater: StyleProfileUpdating

    init(
        session: AuthSessionStore,
        badgeManager: BadgeManager,
        dailyCheckInStore: DailyCheckInStore,
        notificationManager: NotificationManager,
        isPremium: Bool = false,
        scanAnalysisService: ScanAnalysisServiceProtocol = ScanAnalysisService(),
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
            Alert(
                title: Text(alert.title),
                message: Text(alert.message),
                dismissButton: .default(Text("Got it"))
            )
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

            scanResult = archivedResult
            AIscendHaptics.success()
            await PremiumAccessManager.shared.recordFreeScanUsedIfNeeded()
            try? await styleProfileUpdater.handle(archivedResult, completion: .succeeded)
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
            title = scanError.alertTitle
            message = [scanError.errorDescription, scanError.recoverySuggestion]
                .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty }
                .joined(separator: "\n\n")
        } else {
            title = "Scan failed"
            message = error.localizedDescription.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
                ?? "AIScend could not finish the scan. Please try again."
        }

        presentScanError(title: title, message: message)
    }

    private func presentScanError(title: String, message: String) {
        if title.localizedCaseInsensitiveContains("failed") {
            AIscendHaptics.error()
        } else {
            AIscendHaptics.warning()
        }
        scanErrorMessage = message
        scanErrorAlert = ScanFlowErrorAlert(title: title, message: message)
    }
}

private extension ScanCaptureFlowView {
    var effectivePremiumAccess: Bool {
        isPremium || premiumAccessManager.isPremium
    }
}

private extension ScanAnalysisRequestPhase {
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
            return "AIScend is getting your front and side uploads ready before the model starts."
        case .uploading:
            return "Your prepared images are being sent securely while the interface stays responsive."
        case .analysing:
            return "We are aligning your uploads, mapping facial landmarks, and running the structure model before the reveal opens."
        case .complete:
            return "The analysis is ready. AIScend is preparing your result pages now."
        case .idle, .error:
            return "We are aligning your uploads, mapping facial landmarks, and running the structure model before the reveal opens."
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
}

private struct ScanAnalysisLoadingView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let phase: ScanAnalysisRequestPhase
    let onCancel: () -> Void

    private let estimatedDuration: TimeInterval = 180
    private let steps = ScanAnalysisStep.defaultSteps

    @State private var progressSnapshot = ScanAnalysisProgressSnapshot(progress: 0, remainingSeconds: 180)
    @State private var progressUpdateTask: Task<Void, Never>?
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
                        ScanAnalysisCoreGraphic(progress: progressSnapshot.progress, pulse: pulse, orbit: orbit)
                            .equatable()
                            .frame(width: graphicWidth)

                        VStack(spacing: AIscendTheme.Spacing.small) {
                            HStack(spacing: AIscendTheme.Spacing.xSmall) {
                                Image(systemName: "cpu.fill")
                                    .font(.system(size: 14, weight: .bold))
                                Text("Scan engine")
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
                            progress: progressSnapshot.progress,
                            remainingSeconds: progressSnapshot.remainingSeconds,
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
            startProgressUpdates()
            guard !reduceMotion else {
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
        }
        .onDisappear {
            progressUpdateTask?.cancel()
            progressUpdateTask = nil
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(phase.loadingTitle)
    }

    private func startProgressUpdates() {
        progressUpdateTask?.cancel()
        let startedAt = Date()
        progressSnapshot = Self.snapshot(startedAt: startedAt, estimatedDuration: estimatedDuration)

        progressUpdateTask = Task { @MainActor in
            let interval: UInt64 = reduceMotion ? 3_000_000_000 : 2_000_000_000

            while !Task.isCancelled {
                do {
                    try await Task.sleep(nanoseconds: interval)
                } catch {
                    return
                }

                guard !Task.isCancelled else { return }
                progressSnapshot = Self.snapshot(startedAt: startedAt, estimatedDuration: estimatedDuration)
            }
        }
    }

    private static func snapshot(startedAt: Date, estimatedDuration: TimeInterval) -> ScanAnalysisProgressSnapshot {
        let elapsed = max(0, Date().timeIntervalSince(startedAt))
        let progress = min(elapsed / estimatedDuration, 0.98)
        let remaining = max(0, Int(ceil(estimatedDuration - elapsed)))
        return ScanAnalysisProgressSnapshot(progress: progress, remainingSeconds: remaining)
    }
}

private struct ScanAnalysisProgressSnapshot: Equatable {
    let progress: Double
    let remainingSeconds: Int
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
                    ScanSignalPill(title: "Model", value: "active", symbol: "waveform.path.ecg", accent: .dawn)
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
    let progress: Double
    let remainingSeconds: Int
    let steps: [ScanAnalysisStep]

    private var activeIndex: Int {
        min(steps.count - 1, max(0, Int(floor(progress * Double(steps.count)))))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                    Text("Analysis queue")
                        .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)
                    Text("ETA \(formattedETA)")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                }

                Spacer(minLength: AIscendTheme.Spacing.small)

                Text("\(Int((progress * 100).rounded()))%")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .monospacedDigit()
            }

            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(AIscendTheme.Colors.surfaceMuted.opacity(0.82))

                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [
                                    AIscendTheme.Colors.accentGlow,
                                    AIscendTheme.Colors.accentCyan,
                                    AIscendTheme.Colors.accentMint
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(16, proxy.size.width * progress))
                        .shadow(color: AIscendTheme.Colors.accentGlow.opacity(0.22), radius: 6, x: 0, y: 0)
                }
            }
            .frame(height: 10)

            VStack(spacing: AIscendTheme.Spacing.xSmall) {
                ForEach(Array(steps.enumerated()), id: \.element.id) { index, step in
                    ScanLoadingStep(
                        step: step,
                        state: state(for: index),
                        progress: rowProgress(for: index)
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

    private var formattedETA: String {
        let minutes = remainingSeconds / 60
        let seconds = remainingSeconds % 60
        return "\(minutes):\(String(format: "%02d", seconds))"
    }

    private func state(for index: Int) -> ScanLoadingStepState {
        if index < activeIndex {
            return .complete
        }

        if index == activeIndex {
            return .active
        }

        return .pending
    }

    private func rowProgress(for index: Int) -> Double {
        let scaled = progress * Double(steps.count)
        return min(1, max(0, scaled - Double(index)))
    }
}

private struct ScanLoadingStep: View, Equatable {
    let step: ScanAnalysisStep
    let state: ScanLoadingStepState
    let progress: Double

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            ZStack {
                Circle()
                    .fill(state.background)
                Image(systemName: state.symbol)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(state.tint)
            }
            .frame(width: 28, height: 28)

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                HStack(spacing: AIscendTheme.Spacing.xSmall) {
                    Text(step.title)
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.84)

                    Spacer(minLength: 0)

                    Text(state.label)
                        .aiscendTextStyle(.eyebrow, color: state.tint)
                        .monospacedDigit()
                }

                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(AIscendTheme.Colors.surfaceMuted.opacity(0.62))
                        Capsule()
                            .fill(state.tint.opacity(state == .pending ? 0.20 : 0.92))
                            .frame(width: max(state == .pending ? 0 : 6, proxy.size.width * progress))
                    }
                }
                .frame(height: 4)
            }
        }
        .padding(.horizontal, AIscendTheme.Spacing.small)
        .padding(.vertical, AIscendTheme.Spacing.xSmall)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(state == .active ? AIscendTheme.Colors.surfaceHighlight.opacity(0.46) : .clear)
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

private struct ScanAnalysisStep: Identifiable, Equatable {
    let id: String
    let title: String

    static let defaultSteps: [ScanAnalysisStep] = [
        ScanAnalysisStep(id: "load-model", title: "Loading facial model"),
        ScanAnalysisStep(id: "capture-geometry", title: "Validating capture geometry"),
        ScanAnalysisStep(id: "landmarks", title: "Landmarking your face"),
        ScanAnalysisStep(id: "normalization", title: "Normalizing front and side profiles"),
        ScanAnalysisStep(id: "calculations", title: "Running proportion calculations"),
        ScanAnalysisStep(id: "taylor-pass", title: "Running Taylor-based model pass"),
        ScanAnalysisStep(id: "signal-check", title: "Checking symmetry and structure signals"),
        ScanAnalysisStep(id: "report", title: "Preparing your result")
    ]
}

private enum ScanLoadingStepState {
    case complete
    case active
    case pending

    var symbol: String {
        switch self {
        case .complete:
            return "checkmark"
        case .active:
            return "waveform.path.ecg"
        case .pending:
            return "circle"
        }
    }

    var label: String {
        switch self {
        case .complete:
            return "done"
        case .active:
            return "running"
        case .pending:
            return "queued"
        }
    }

    var tint: Color {
        switch self {
        case .complete:
            return AIscendTheme.Colors.success
        case .active:
            return AIscendTheme.Colors.accentGlow
        case .pending:
            return AIscendTheme.Colors.textMuted
        }
    }

    var background: Color {
        switch self {
        case .complete:
            return AIscendTheme.Colors.success.opacity(0.16)
        case .active:
            return AIscendTheme.Colors.accentGlow.opacity(0.18)
        case .pending:
            return AIscendTheme.Colors.surfaceMuted.opacity(0.76)
        }
    }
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

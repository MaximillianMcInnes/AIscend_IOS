//
//  ScanCaptureFlowView.swift
//  AIscend
//

import SwiftUI
import UIKit

struct ScanCaptureFlowView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    let session: AuthSessionStore
    let isPremium: Bool
    let onOpenRoutine: () -> Void
    let onOpenGlowUpPlan: (PersistedScanRecord) -> Void
    let onOpenChat: () -> Void
    let onReturnHome: () -> Void
    let onDismiss: () -> Void
    let onOpenSkinLabs: (() -> Void)?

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
    @State private var photoIssues: [ScanPhotoSlot: String] = [:]
    @State private var scanErrorAlert: ScanFlowErrorAlert?
    @State private var activeStep: ScanCaptureStep = .front
    @State private var captureStepDirection: ScanCaptureStepDirection = .forward
    @State private var scanTask: Task<Void, Never>?
    @State private var autoAdvanceTask: Task<Void, Never>?
    @State private var showingFaceDataConsent = false
    @State private var isRecordingFaceDataConsent = false
    @State private var backgroundTaskID: UIBackgroundTaskIdentifier = .invalid
    @State private var automaticRetryCount = 0
    @State private var showingPrelaunchBriefing = false
    @State private var hasBriefedThisSession = false
    @State private var showingNotificationPrompt = false
    /// Results page to reopen on when the flow was restored after the app closed.
    @State private var resumedResultsPage: Int?
    @StateObject private var premiumAccessManager = PremiumAccessManager.shared
    @StateObject private var presence = ScanFlowPresence(.faceScan)

    private let scanAnalysisService: ScanAnalysisServiceProtocol
    private let scanResultsRepository: ScanResultsRepositoryProtocol
    private let styleProfileUpdater: StyleProfileUpdating

    init(
        session: AuthSessionStore,
        badgeManager: BadgeManager,
        dailyCheckInStore: DailyCheckInStore,
        notificationManager: NotificationManager,
        isPremium: Bool = false,
        scanAnalysisService: ScanAnalysisServiceProtocol = ScanAnalysisService(),
        scanResultsRepository: ScanResultsRepositoryProtocol = ScanResultsRepository(),
        styleProfileUpdater: StyleProfileUpdating = StyleProfileUpdateService(),
        onOpenRoutine: @escaping () -> Void = {},
        onOpenGlowUpPlan: @escaping (PersistedScanRecord) -> Void = { _ in },
        onOpenChat: @escaping () -> Void = {},
        onReturnHome: @escaping () -> Void = {},
        onDismiss: @escaping () -> Void = {},
        onOpenSkinLabs: (() -> Void)? = nil
    ) {
        self.session = session
        self.onOpenSkinLabs = onOpenSkinLabs
        self.isPremium = isPremium
        self.onOpenRoutine = onOpenRoutine
        self.onOpenGlowUpPlan = onOpenGlowUpPlan
        self.onOpenChat = onOpenChat
        self.onReturnHome = onReturnHome
        self.onDismiss = onDismiss
        self.scanAnalysisService = scanAnalysisService
        self.scanResultsRepository = scanResultsRepository
        self.styleProfileUpdater = styleProfileUpdater
        self._badgeManager = ObservedObject(wrappedValue: badgeManager)
        self._dailyCheckInStore = ObservedObject(wrappedValue: dailyCheckInStore)
        self._notificationManager = ObservedObject(wrappedValue: notificationManager)
    }

    var body: some View {
        screenBody.aiscendScreen("scan_capture")
    }

    @ViewBuilder
    private var screenBody: some View {
        ZStack {
            if scanPhase.isLoading {
                ScanAnalysisLoadingView(
                    frontImage: frontPreview,
                    sideImage: sidePreview,
                    phase: scanPhase,
                    notificationState: notificationManager.authorizationState,
                    onEnableNotifications: enableScanNotifications,
                    onCancel: cancelScan
                )
                    .transition(.opacity.combined(with: .scale(scale: 0.98)))
            } else {
                activeCaptureStepPage
                    .transition(captureStepTransition)
            }
        }
        .scanNotificationPrompt(
            .faceScan,
            isPresented: $showingNotificationPrompt,
            notificationManager: notificationManager
        )
        .onChange(of: scanPhase.isLoading) { _, isLoading in
            if !isLoading { showingNotificationPrompt = false }
        }
        .animation(captureStepAnimation, value: activeStep)
        .animation(reduceMotion ? .easeInOut(duration: 0.12) : .easeInOut(duration: 0.24), value: scanPhase.isLoading)
        .preferredColorScheme(ColorScheme.dark)
        .task {
            // Taking two photos gives a cold scan server time to boot before submit.
            await scanAnalysisService.warmUp()
        }
        .task {
            await restoreDraftAndResume()
        }
        .onChange(of: scenePhase) { _, newPhase in
            switch newPhase {
            case .background where scanPhase.isLoading:
                beginBackgroundExecutionIfNeeded()
            case .active:
                endBackgroundExecution()
                ScanLiveActivityController.shared.clearFinishedActivities()
                if scanPhase.isLoading {
                    Task { await notificationManager.refreshAuthorizationStatus() }
                }
            case .inactive, .background:
                break
            @unknown default:
                break
            }
        }
        .sheet(item: $scanErrorAlert) { alert in
            ScanRecoverySheet(
                alert: alert,
                frontImage: frontPreview,
                sideImage: sidePreview,
                allowsAutoRetry: automaticRetryCount < 2,
                onRetry: { isAutomatic in
                    if isAutomatic { automaticRetryCount += 1 }
                    scanErrorAlert = nil
                    requestConsentOrAnalyze()
                },
                onReviewPhotos: {
                    scanErrorAlert = nil
                    moveToRecoveryPhoto(alert.photoToReview)
                }
            )
            // Session/connection errors have no photo examples, so the tall detent was mostly empty.
            .presentationDetents([alert.kind.showsPhotoExamples ? .fraction(0.68) : .fraction(0.45), .large])
            .presentationDragIndicator(.visible)
            .preferredColorScheme(.dark)
        }
        .sheet(isPresented: $showingPrelaunchBriefing) {
            ScanPrelaunchBriefingView(
                onStart: {
                    ScanPrelaunchBriefingStore.recordShown(optOut: false)
                    hasBriefedThisSession = true
                    showingPrelaunchBriefing = false
                    Task { @MainActor in
                        // Let the sheet finish dismissing before the next sheet/loader.
                        try? await Task.sleep(for: .milliseconds(350))
                        requestConsentOrAnalyze()
                    }
                }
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
                initialPageIndex: resumedResultsPage,
                onPageChange: { page in
                    ScanFlowResumeStore.saveFaceResultsPage(page, userID: session.user?.id)
                },
                onOpenScan: {
                    ScanFlowResumeStore.saveFace(.capture, userID: session.user?.id)
                    showingResults = false
                },
                onOpenRoutine: leavingFlow(onOpenRoutine),
                onOpenGlowUpPlan: { result in leavingFlow { onOpenGlowUpPlan(result) }() },
                onOpenChat: leavingFlow(onOpenChat),
                onReturnHome: leavingFlow(onReturnHome),
                onDismiss: leavingFlow {
                    showingResults = false
                    onDismiss()
                },
                onOpenSkinLabs: onOpenSkinLabs.map { open -> () -> Void in
                    leavingFlow {
                        showingResults = false
                        open()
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
                title: "Front selfie",
                subtitle: "Look straight at me, face relaxed, in soft even light. Snap it here or upload one.",
                image: frontPreview,
                symbol: "face.smiling",
                guide: .front,
                buttonTitle: frontPreview == nil ? "Upload Photo" : "Replace Upload",
                stepTitle: "Step 1 of 2",
                uploadEncoding: .png,
                onBack: nil,
                onClose: leavingFlow(onDismiss),
                onPickImage: { image, data in
                    updateImage(image, data: data, slot: .front)
                },
                onContinue: frontImageData == nil ? nil : {
                    advanceToSide()
                },
                continueTitle: "Continue",
                footnote: photoIssues[.front],
                onGuidedSideImage: { image, data in updateImage(image, data: data, slot: .side) }
            )

        case .side:
            ScanCapturePageView(
                title: "Side profile",
                subtitle: "Now turn 90° so I can see your forehead, nose, lips, jaw and chin.",
                image: sidePreview,
                symbol: "person.crop.square",
                guide: .side,
                buttonTitle: sidePreview == nil ? "Upload Photo" : "Replace Upload",
                stepTitle: "Step 2 of 2",
                // Every scan photo is locked to 3:4, side profile included.
                cropsPhotoToPortrait: true,
                fitsPhotoInFrame: false,
                uploadEncoding: .png,
                onBack: {
                    returnToFront()
                },
                onClose: leavingFlow(onDismiss),
                onPickImage: { image, data in
                    updateImage(image, data: data, slot: .side)
                },
                onContinue: sideImageData == nil ? nil : {
                    requestConsentOrAnalyze()
                },
                continueTitle: "Analyze Scan",
                footnote: photoIssues[.side] ?? photoIssues[.front].map { _ in
                    "Your front photo needs replacing before the scan can run. Go back to step 1."
                } ?? scanErrorMessage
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

    /// Brings back the photos of an unfinished scan and, if iOS closed the app
    /// while this flow was open, carries on from the stage it reached: the
    /// side-profile step, the running analysis, or the results page.
    @MainActor
    private func restoreDraftAndResume() async {
        let userID = session.user?.id
        let resumeStage = ScanFlowResumeStore.faceStage(for: userID)

        if case .results(let scanID, let page) = resumeStage, scanResult == nil {
            if let record = await scanResultsRepository.loadLatestPersistedResult(),
               scanID == nil || record.meta.scanId == scanID {
                resumedResultsPage = page
                scanResult = record
                showingResults = true
                return
            }
            ScanFlowResumeStore.clearFace()
        }

        guard frontImageData == nil else { return }
        // Reading and decoding two full-size draft photos on the main thread
        // stalls the first frame of the capture page.
        let restored = await Task.detached(priority: .userInitiated) { () -> (Data?, UIImage?, Data?, UIImage?) in
            let draft = ScanCaptureDraftStore.loadAvailable(userID: userID)
            return (
                draft.front, await draft.front.flatMap { UIImage(data: $0) }?.byPreparingForDisplay(),
                draft.side, await draft.side.flatMap { UIImage(data: $0) }?.byPreparingForDisplay()
            )
        }.value
        guard frontImageData == nil else { return }
        guard let front = restored.0 else {
            // Even before the first photo exists, remember that the flow itself
            // was open so a relaunch returns here instead of dropping to Home.
            if resumeStage == nil {
                ScanFlowResumeStore.saveFace(.capture, userID: userID)
            }
            return
        }
        frontImageData = front; frontPreview = restored.1
        sideImageData = restored.2; sidePreview = restored.3

        if resumeStage == nil {
            // Drafts from versions before flow-stage persistence still resume
            // at the side-profile step instead of making the person start over.
            ScanFlowResumeStore.saveFace(.capture, userID: userID)
        }
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            captureStepDirection = .forward
            activeStep = .side
        }
        // The server keeps working while the app is closed; re-running with the
        // same photos collects that job instead of starting a new scan.
        if resumeStage == .analysing, sideImageData != nil,
           ScanFaceDataConsentStore.hasValidConsent(for: session.user) {
            startAnalyzeScan()
        }
    }

    /// Wraps an exit from the flow so the next launch doesn't reopen it.
    private func leavingFlow(_ action: @escaping () -> Void) -> () -> Void {
        {
            ScanFlowResumeStore.clearFace()
            action()
        }
    }

    @MainActor
    private func updateImage(_ image: UIImage?, data: Data?, slot: ScanCaptureImageSlot) {
        scanResult = nil
        scanErrorMessage = nil
        photoIssues[slot] = nil
        if let data {
            ScanFlowResumeStore.saveFace(.capture, userID: session.user?.id)
            // Persist the draft off the main thread so the page stays responsive;
            // the in-memory photo is already usable for this session.
            let userID = session.user?.id
            let isSide = slot == .side
            Task {
                let saved = await Task.detached(priority: .utility) { () -> Bool in
                    do {
                        try ScanCaptureDraftStore.savePhoto(data, side: isSide, userID: userID)
                        return true
                    } catch {
                        return false
                    }
                }.value
                if !saved {
                    presentScanError(title: "Photo could not be saved", message: "Free some device storage and try again. Support code: LOCAL_PHOTO_SAVE")
                }
            }
        }

        if data != nil {
            AIscendSound.capture.play()
        }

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

        if !hasBriefedThisSession,
           ScanPrelaunchBriefingStore.shouldShow(
               notificationsEnabled: notificationManager.authorizationState == .enabled,
               liveActivitiesEnabled: ScanLiveActivityController.shared.areActivitiesEnabled
           ) {
            Task { await notificationManager.refreshAuthorizationStatus() }
            showingPrelaunchBriefing = true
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
        endBackgroundExecution()
        ScanLiveActivityController.shared.cancel()
        ScanFlowResumeStore.saveFace(.capture, userID: session.user?.id)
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
            endBackgroundExecution()
            // No-op once the scan has already finished or failed.
            ScanLiveActivityController.shared.cancel()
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
        let scanStartedAt = Date()
        let isFirstScan = RetentionAnalyticsManager.shared.scanCompletions == 0
        logScanEvent(.scanStarted, isFirstScan: isFirstScan)
        if isFirstScan {
            logScanEvent(.firstScanStarted, isFirstScan: true)
        }

        do {
            scanPhase = .preparing
            ScanFlowResumeStore.saveFace(.analysing, userID: session.user?.id)
            ScanLiveActivityController.shared.start()
            Task { await notificationManager.refreshAuthorizationStatus() }
            promptForNotificationsIfNeeded()
            try await preflightScanPhotos()
            let draftUserID = session.user?.id
            try await Task.detached(priority: .userInitiated) {
                try ScanCaptureDraftStore.save(front: frontImageData, side: sideImageData, userID: draftUserID)
            }.value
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
                        ScanLiveActivityController.shared.update(for: phase)
                    }
                }
            )
            scanPhase = .complete
            let completedAt = Date()
            ScanLiveActivityController.shared.update(for: .complete)
            // The loader's done beat: every stage ticks, Cendi cheers, then results open.
            AIscendHaptics.success()
            if UIApplication.shared.applicationState == .active {
                AIscendSound.success.play()
            }
            if isFirstScan {
                logScanEvent(.firstScanCompleted, isFirstScan: true, startedAt: scanStartedAt)
            }
            let archivedResult = await ScanCaptureLocalImageStore.resultBySavingImages(
                for: result,
                frontImageData: frontImageData,
                sideImageData: sideImageData
            )

            guard !Task.isCancelled else { return }

            // Persist the scan before any derived profile work so Style can always
            // resolve its source record after interruption or app restart.
            await scanResultsRepository.storeLatestPersistedResult(archivedResult)
            SkinLabsFaceScanHandoff.saveFrontPhoto(frontImageData)
            ScanCaptureDraftStore.markCompleted(userID: session.user?.id)
            ScanFlowResumeStore.saveFace(.results(scanID: archivedResult.meta.scanId, page: 0), userID: session.user?.id)
            resumedResultsPage = nil
            scanResult = archivedResult
            automaticRetryCount = 0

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
            reportScanFinished(succeeded: true)
            await presentResultsAfterAnalysis(holdingFrom: completedAt)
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
            ScanFlowResumeStore.saveFace(.capture, userID: session.user?.id)
            reportScanFinished(succeeded: false)
            let nsError = error as NSError
            logScanEvent(
                .scanFailed,
                isFirstScan: isFirstScan,
                startedAt: scanStartedAt,
                errorCode: "\(nsError.domain)_\(nsError.code)"
            )
            presentScanError(error)
        }
    }

    /// Scan funnel events. `scan_completed` itself fires from the results screen via
    /// `RetentionAnalyticsManager.recordScanCompleted()`.
    @MainActor
    private func logScanEvent(
        _ event: AnalyticsEventName,
        isFirstScan: Bool,
        startedAt: Date? = nil,
        errorCode: String? = nil
    ) {
        var parameters: [String: Any] = [
            AnalyticsPropertyKey.scanType.rawValue: "face_scan",
            AnalyticsPropertyKey.isFirstScan.rawValue: isFirstScan,
            AnalyticsPropertyKey.entitlement.rawValue: effectivePremiumAccess ? "premium" : "free",
            AnalyticsPropertyKey.appArea.rawValue: "scan"
        ]
        if let startedAt {
            parameters[AnalyticsPropertyKey.latencyMS.rawValue] = Int(Date().timeIntervalSince(startedAt) * 1000)
        }
        if let errorCode {
            parameters[AnalyticsPropertyKey.errorCode.rawValue] = errorCode
        }
        AnalyticsManager.log(event, parameters: parameters)
    }

    /// Every scan asks until notifications are on, so the "scan ready" alert can reach them.
    @MainActor
    private func promptForNotificationsIfNeeded() {
        Task { @MainActor in
            guard await ScanNotificationPromptPolicy.shouldPrompt(), scanPhase.isLoading else { return }
            showingNotificationPrompt = true
        }
    }

    /// Updates the Live Activity and, if the person has left the app, alerts
    /// them that the scan finished.
    @MainActor
    private func reportScanFinished(succeeded: Bool) {
        let notificationsEnabled = notificationManager.authorizationState == .enabled
        ScanLiveActivityController.shared.finish(succeeded: succeeded, alertUser: !notificationsEnabled)
        if UIApplication.shared.applicationState != .active {
            notificationManager.postScanFinishedNotification(succeeded: succeeded)
        }
    }

    @MainActor
    private func enableScanNotifications() {
        if notificationManager.authorizationState == .denied {
            guard let url = URL(string: UIApplication.openNotificationSettingsURLString) else { return }
            UIApplication.shared.open(url)
            return
        }
        Task { _ = await notificationManager.requestPermission() }
    }

    @MainActor
    private func beginBackgroundExecutionIfNeeded() {
        guard backgroundTaskID == .invalid else { return }
        backgroundTaskID = UIApplication.shared.beginBackgroundTask(withName: "AIscendFaceScan") {
            Task { @MainActor in
                // Ending the lease does not cancel the URLSession request. If iOS
                // suspends the app, its completion is delivered when the app resumes.
                endBackgroundExecution()
            }
        }
    }

    @MainActor
    private func endBackgroundExecution() {
        guard backgroundTaskID != .invalid else { return }
        let taskID = backgroundTaskID
        backgroundTaskID = .invalid
        UIApplication.shared.endBackgroundTask(taskID)
    }

    /// Re-checks both photos on device before uploading (restored drafts and
    /// guided captures skip the import check), naming every photo that fails.
    @MainActor
    private func preflightScanPhotos() async throws {
        var issues: [ScanPhotoIssue] = []
        for (slot, image) in [(ScanPhotoSlot.front, frontPreview), (.side, sidePreview)] {
            guard let image else { continue }
            if let message = await ScanPhotoLocalCheck.issue(in: image, slot: slot) {
                issues.append(ScanPhotoIssue(slot: slot, message: message))
            }
        }
        try Task.checkCancellation()

        if !issues.isEmpty {
            throw ScanAnalysisError.photoRejected(issues)
        }
    }

    @MainActor
    private func presentResultsAfterAnalysis(holdingFrom completedAt: Date) async {
        // Hold the "Done" state long enough to read, even if saving was quick.
        let hold = 1.4 - Date().timeIntervalSince(completedAt)
        if hold > 0 {
            try? await Task.sleep(for: .seconds(hold))
        }

        guard !Task.isCancelled else {
            return
        }

        showingResults = scanResult != nil
    }

    private func presentScanError(_ error: Error) {
        let nsError = error as NSError
        let code: String
        if let scanError = error as? ScanAnalysisError {
            switch scanError {
            case .backend(let status, _): code = "SCAN_HTTP_\(status)"
            case .server(let backendCode, let status): code = "SCAN_\(backendCode.rawValue)_\(status)"
            case .photoUploadFailed(_, _, let supportCode): code = supportCode
            case .photoRejected(let issues):
                let slots = Set(issues.map(\.slot))
                if slots.count == 1, let slot = slots.first {
                    code = "SCAN_PHOTO_\(slot.rawValue.uppercased())_REJECTED"
                } else {
                    code = "SCAN_PHOTOS_REJECTED"
                }
            default: code = "SCAN_\(nsError.code)"
            }
        } else {
            code = "SCAN_\(nsError.code)"
        }
        let recovery = ScanRecoveryPresentation(error: error, activeStep: activeStep, supportCode: code)
        presentScanError(recovery.alert)
    }

    private func presentScanError(title: String, message: String, canRetry: Bool = false) {
        presentScanError(
            ScanFlowErrorAlert(
                title: title,
                message: message,
                supportCode: nil,
                kind: .general,
                issues: [],
                canRetry: canRetry
            )
        )
    }

    private func presentScanError(_ alert: ScanFlowErrorAlert) {
        photoIssues = Dictionary(alert.issues.map { ($0.slot, $0.message) }, uniquingKeysWith: { first, _ in first })
        if alert.canRetry || alert.title.localizedCaseInsensitiveContains("failed") {
            AIscendHaptics.error()
        } else {
            AIscendHaptics.warning()
        }
        scanErrorMessage = alert.message
        scanErrorAlert = alert
    }

    private func moveToRecoveryPhoto(_ slot: ScanCaptureImageSlot?) {
        guard let slot else { return }
        switch slot {
        case .front:
            captureStepDirection = .backward
            activeStep = .front
        case .side:
            captureStepDirection = .forward
            activeStep = .side
        }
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
            return "AIscend is preparing your front and side photos for a secure analysis."
        case .uploading:
            return "Your prepared images are being sent securely while the interface stays responsive."
        case .analysing:
            return "AIscend is measuring facial balance, symmetry, and lower-face structure."
        case .complete:
            return "The analysis is ready. AIscend is preparing your result pages now."
        case .idle, .error:
            return "AIscend is measuring facial balance, symmetry, and lower-face structure."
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

private typealias ScanCaptureImageSlot = ScanPhotoSlot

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
            if let frontPath = save(frontImageData, scanID: scanID, kind: "front") {
                if shouldReplaceImageURL(copy.meta.frontUrl) { copy.meta.frontUrl = frontPath }
            }

            if let sidePath = save(sideImageData, scanID: scanID, kind: "side") {
                if shouldReplaceImageURL(copy.meta.sideUrl) { copy.meta.sideUrl = sidePath }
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
            let fileExtension = ScanPhotoUploadEncoding.png.matches(data) ? "png" : "jpg"
            let url = directory.appendingPathComponent("\(safeScanID)-\(kind).\(fileExtension)")
            try data.write(to: url, options: [.atomic, .completeFileProtection])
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

private enum ScanRecoveryKind {
    case frontPhoto
    case sidePhoto
    case bothPhotos
    case frontUpload
    case sideUpload
    case connection
    case session
    case service
    case general

    var photoToReview: ScanCaptureImageSlot? {
        switch self {
        case .frontPhoto, .frontUpload: .front
        case .sidePhoto, .sideUpload: .side
        case .bothPhotos: .front
        case .connection, .session, .service, .general: nil
        }
    }

    var showsPhotoExamples: Bool {
        switch self {
        case .frontPhoto, .sidePhoto, .bothPhotos, .frontUpload, .sideUpload: true
        case .connection, .session, .service, .general: false
        }
    }
}

private struct ScanFlowErrorAlert: Identifiable {
    let id = UUID()
    let title: String
    let message: String
    let supportCode: String?
    let kind: ScanRecoveryKind
    /// Exactly which photos failed and why. Empty when the server did not say.
    let issues: [ScanPhotoIssue]
    let canRetry: Bool

    var photoToReview: ScanCaptureImageSlot? { issues.first?.slot ?? kind.photoToReview }

    func issue(for slot: ScanPhotoSlot) -> ScanPhotoIssue? {
        issues.first { $0.slot == slot }
    }

    var reviewButtonTitle: String {
        switch kind {
        case .frontPhoto: "Retake front photo"
        case .sidePhoto: "Retake side photo"
        case .bothPhotos: issues.isEmpty ? "Review both photos" : "Retake front photo first"
        case .frontUpload: "Review front photo"
        case .sideUpload: "Review side photo"
        case .connection, .session, .service, .general: "Review photos"
        }
    }
}

private struct ScanRecoveryPresentation {
    let alert: ScanFlowErrorAlert

    init(error: Error, activeStep: ScanCaptureStep, supportCode: String) {
        guard let scanError = error as? ScanAnalysisError else {
            alert = ScanFlowErrorAlert(
                title: "The scan did not finish",
                message: "Your photos are still here. Check your connection, then try again.",
                supportCode: supportCode,
                kind: .service,
                issues: [],
                canRetry: true
            )
            return
        }

        let rawMessage = scanError.errorDescription ?? ""
        let combinedMessage: String
        if case let .backend(_, backendMessage) = scanError {
            combinedMessage = rawMessage + " " + backendMessage
        } else {
            combinedMessage = rawMessage
        }
        let normalized = combinedMessage.lowercased()

        var issues: [ScanPhotoIssue] = []
        let kind: ScanRecoveryKind
        switch scanError {
        case .photoRejected(let rejected):
            issues = rejected
            let slots = Set(rejected.map(\.slot))
            kind = slots.count > 1 ? .bothPhotos : (slots.first == .side ? .sidePhoto : .frontPhoto)
        case .photoUploadFailed(let slot, let message, _):
            issues = [ScanPhotoIssue(slot: slot, message: message)]
            kind = slot == .front ? .frontUpload : .sideUpload
        case .localFaceValidation(let message):
            kind = activeStep == .front ? .frontPhoto : .sidePhoto
            issues = [ScanPhotoIssue(slot: activeStep == .front ? .front : .side, message: message)]
        case .missingImageURL(let label), .uploadURLNotResolved(let label):
            kind = label.lowercased().contains("side") ? .sidePhoto : .frontPhoto
        case .backend(let status, _):
            if status == 400 || Self.looksLikePhotoQualityError(normalized) {
                if normalized.contains("side") || normalized.contains("profile") {
                    kind = .sidePhoto
                } else if normalized.contains("front") || normalized.contains("frontal") {
                    kind = .frontPhoto
                } else {
                    kind = .bothPhotos
                }
            } else if status == 409 {
                kind = .bothPhotos
            } else if status == 401 || status == 403 {
                kind = .session
            } else {
                kind = .service
            }
        case .server(let code, _):
            switch code.group {
            case .photo: kind = .bothPhotos
            case .session: kind = .session
            case .request: kind = .general
            case .storage: kind = .connection
            case .server: kind = .service
            }
        case .upload, .transport:
            kind = .connection
        case .notAuthenticated, .missingEmail, .faceDataConsentRequired:
            kind = .session
        case .missingBaseURL, .invalidEndpointURL, .emptyResponse, .decodingFailed, .invalidResponse:
            kind = .service
        }

        let title: String
        let message: String
        let canRetry: Bool
        switch kind {
        case .frontPhoto:
            title = "Your front photo needs a retake"
            message = issues.first?.message
                ?? "Look straight at the camera. Keep your whole face visible, in focus, and evenly lit."
            canRetry = false
        case .sidePhoto:
            title = "Your side photo needs a retake"
            message = issues.first?.message
                ?? "Turn fully sideways. Keep your forehead, nose, lips, chin, and jaw edge visible without blur."
            canRetry = false
        case .bothPhotos:
            if !issues.isEmpty {
                title = "Both photos need a retake"
                message = "Neither photo could be used. Fix the problems marked below, starting with your front photo."
            } else if case .backend(409, _) = scanError {
                title = "These photos were already scanned"
                message = "At least one of these photos was used in a recent scan. Take fresh front and side photos."
            } else {
                title = "Please check both photos"
                message = "Use one straight-on photo and one full side profile. Keep one face in frame with even light and no blur."
            }
            canRetry = false
        case .frontUpload:
            title = "Your front photo did not upload"
            message = issues.first?.message ?? "Try the same front photo again."
            canRetry = true
        case .sideUpload:
            title = "Your side photo did not upload"
            message = issues.first?.message ?? "Try the same side photo again."
            canRetry = true
        case .connection:
            title = "Your photos could not upload"
            message = "Your photos are still saved. Check Wi-Fi or cellular, then try the same photos again."
            canRetry = true
        case .session:
            title = scanError.alertTitle
            message = scanError.recoverySuggestion ?? "Return to the scan and try again."
            canRetry = false
        case .service:
            if case .backend(429, _) = scanError {
                title = "Too many scan attempts"
                message = "Your photos are still saved. Wait a minute, then try the same photos again."
            } else {
                title = "The scan service needs another try"
                message = "Your photos are still saved. Wait a moment, then try again—there is no need to retake them."
            }
            canRetry = true
        case .general:
            title = "The scan did not finish"
            message = "Review your photos, then try again."
            canRetry = true
        }

        // A coded backend failure says exactly what went wrong, so use its wording
        // over the generic copy for its recovery kind.
        if case .server(let code, _) = scanError {
            alert = ScanFlowErrorAlert(
                title: code.title,
                message: code.message,
                supportCode: supportCode,
                kind: kind,
                issues: issues,
                canRetry: code.isRetryable
            )
            return
        }

        alert = ScanFlowErrorAlert(
            title: title,
            message: message,
            supportCode: supportCode,
            kind: kind,
            issues: issues,
            canRetry: canRetry
        )
    }

    private static func looksLikePhotoQualityError(_ message: String) -> Bool {
        ["blur", "blurry", "too dark", "poor light", "no face", "face not", "multiple face", "profile", "frontal", "out of frame", "too small", "occluded", "quality"]
            .contains { message.contains($0) }
    }
}

private struct ScanRecoverySheet: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var network = NetworkStatusMonitor()

    let alert: ScanFlowErrorAlert
    let frontImage: UIImage?
    let sideImage: UIImage?
    /// Whether this sheet may retry on its own (connection/service failures only,
    /// capped by the caller so a persistent outage cannot loop forever).
    let allowsAutoRetry: Bool
    let onRetry: (_ isAutomatic: Bool) -> Void
    let onReviewPhotos: () -> Void

    @State private var showsDetails = false
    @State private var countdown: Int?
    @State private var countdownTask: Task<Void, Never>?
    @State private var iconPulse = false

    private var isNetworkKind: Bool {
        alert.kind == .connection || alert.kind == .service
    }

    private var isOffline: Bool {
        isNetworkKind && !network.isOnline
    }

    private var title: String {
        isOffline ? "You’re offline" : alert.title
    }

    private var message: String {
        if isOffline {
            return "Your photos are saved on this phone. AIscend will pick up automatically the moment you’re back online."
        }
        return alert.message
    }

    private var symbol: String {
        if isOffline { return "wifi.slash" }
        switch alert.kind {
        case .connection: return "antenna.radiowaves.left.and.right"
        case .service, .general: return "arrow.triangle.2.circlepath"
        case .session: return "person.crop.circle.badge.exclamationmark"
        default: return "camera.fill"
        }
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .top, spacing: 14) {
                    ZStack {
                        Circle()
                            .fill(AIscendTheme.Colors.accentPrimary.opacity(0.22))
                            .frame(width: 56, height: 56)
                            .scaleEffect(iconPulse ? 1.08 : 0.96)
                        Image(systemName: symbol)
                            .font(.system(size: 22, weight: .bold))
                            .foregroundStyle(AIscendTheme.Colors.accentGlow)
                            .contentTransition(.symbolEffect(.replace))
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text(title)
                            .font(.system(size: 22, weight: .bold, design: .rounded))
                            .fixedSize(horizontal: false, vertical: true)
                            .contentTransition(.opacity)
                        Text(message)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .contentTransition(.opacity)
                    }
                }

                if isNetworkKind {
                    savedPhotosStrip
                    statusRow
                } else if alert.kind.showsPhotoExamples {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(alert.issues.isEmpty ? "Use these as your guide" : "Your photos")
                            .font(.headline)
                        HStack(alignment: .top, spacing: 10) {
                            ScanRecoveryPhotoCard(
                                slot: .front,
                                image: frontImage,
                                issue: alert.issue(for: .front),
                                isFlagged: alert.issues.isEmpty
                                    ? alert.kind == .frontPhoto || alert.kind == .bothPhotos
                                    : alert.issue(for: .front) != nil,
                                hasSpecificResult: !alert.issues.isEmpty
                            )
                            ScanRecoveryPhotoCard(
                                slot: .side,
                                image: sideImage,
                                issue: alert.issue(for: .side),
                                isFlagged: alert.issues.isEmpty
                                    ? alert.kind == .sidePhoto || alert.kind == .bothPhotos
                                    : alert.issue(for: .side) != nil,
                                hasSpecificResult: !alert.issues.isEmpty
                            )
                        }
                    }
                    .accessibilityElement(children: .contain)
                }

                VStack(spacing: 10) {
                    if alert.kind.showsPhotoExamples {
                        Button(alert.reviewButtonTitle, action: onReviewPhotos)
                            .buttonStyle(AIscendButtonStyle(variant: .primary))
                            .accessibilityIdentifier("scan-recovery-review-photo")
                    }
                    if alert.canRetry {
                        Button {
                            cancelCountdown()
                            onRetry(false)
                        } label: {
                            Text(isOffline ? "Waiting for connection…" : "Try again now")
                        }
                        .buttonStyle(AIscendButtonStyle(variant: alert.kind.showsPhotoExamples ? .secondary : .primary))
                        .disabled(isOffline)
                        .accessibilityIdentifier("scan-recovery-retry")
                    }
                    if !alert.kind.showsPhotoExamples {
                        Button(alert.reviewButtonTitle) {
                            cancelCountdown()
                            onReviewPhotos()
                        }
                        .buttonStyle(AIscendButtonStyle(variant: .secondary))
                    }
                }

                if let supportCode = alert.supportCode {
                    VStack(spacing: 6) {
                        Button {
                            withAnimation(.smooth(duration: 0.2)) { showsDetails.toggle() }
                        } label: {
                            Label(showsDetails ? "Hide details" : "Details", systemImage: "info.circle")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                        .buttonStyle(.plain)

                        if showsDetails {
                            Text("Support code: \(supportCode)")
                                .font(.caption2.monospaced())
                                .foregroundStyle(.tertiary)
                                .textSelection(.enabled)
                                .transition(.opacity)
                                .accessibilityLabel("Support code \(supportCode)")
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .center)
                }
            }
            .padding(24)
            .animation(.smooth(duration: 0.25), value: isOffline)
            .animation(.smooth(duration: 0.25), value: countdown)
        }
        .background(
            LinearGradient(
                colors: [AIscendTheme.Colors.accentDeep.opacity(0.28), AIscendTheme.Colors.appBackground],
                startPoint: .top,
                endPoint: .center
            )
            .ignoresSafeArea()
        )
        .background(AIscendTheme.Colors.appBackground.ignoresSafeArea())
        .onAppear {
            network.refreshNow()
            if !reduceMotion {
                withAnimation(.easeInOut(duration: 1.3).repeatForever(autoreverses: true)) {
                    iconPulse = true
                }
            }
            scheduleAutoRetryIfAllowed(delay: alert.supportCode == "SCAN_HTTP_429" ? 20 : 6)
        }
        .onChange(of: network.isOnline) { wasOnline, isOnline in
            if isOnline, !wasOnline {
                scheduleAutoRetryIfAllowed(delay: 3)
            } else if !isOnline {
                cancelCountdown()
            }
        }
        .onDisappear(perform: cancelCountdown)
    }

    private var savedPhotosStrip: some View {
        HStack(spacing: 12) {
            savedThumb(frontImage, label: "Front")
            savedThumb(sideImage, label: "Side")
            VStack(alignment: .leading, spacing: 3) {
                Label("Photos saved", systemImage: "checkmark.seal.fill")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(AIscendTheme.Colors.success)
                Text("No need to retake anything.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.06)))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.white.opacity(0.08)))
        .accessibilityElement(children: .combine)
    }

    private func savedThumb(_ image: UIImage?, label: String) -> some View {
        Group {
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Image(systemName: "photo").foregroundStyle(.secondary)
            }
        }
        .frame(width: 48, height: 60)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(alignment: .bottomTrailing) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(.white, AIscendTheme.Colors.success)
                .offset(x: 4, y: 4)
        }
        .accessibilityLabel("\(label) photo saved")
    }

    @ViewBuilder
    private var statusRow: some View {
        if isOffline {
            HStack(spacing: 10) {
                SwiftUI.ProgressView().tint(AIscendTheme.Colors.accentGlow)
                Text("Waiting for Wi-Fi or cellular…")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .transition(.opacity)
        } else if let countdown {
            HStack(spacing: 10) {
                SwiftUI.ProgressView().tint(AIscendTheme.Colors.accentGlow)
                Text("Retrying automatically in \(countdown)s")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .contentTransition(.numericText(countsDown: true))
                Spacer(minLength: 0)
                Button("Stop", action: cancelCountdown)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
            }
            .transition(.opacity)
        }
    }

    private func scheduleAutoRetryIfAllowed(delay: Int) {
        guard allowsAutoRetry, alert.canRetry, isNetworkKind, network.isOnline else { return }
        cancelCountdown()
        countdown = delay
        countdownTask = Task { @MainActor in
            for remaining in stride(from: delay, to: 0, by: -1) {
                countdown = remaining
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
            }
            countdown = nil
            guard network.isOnline else { return }
            onRetry(true)
        }
    }

    private func cancelCountdown() {
        countdownTask?.cancel()
        countdownTask = nil
        countdown = nil
    }
}

/// One of the user's own scan photos, marked as usable or as the one to retake.
private struct ScanRecoveryPhotoCard: View {
    let slot: ScanPhotoSlot
    let image: UIImage?
    let issue: ScanPhotoIssue?
    let isFlagged: Bool
    /// True when the server said exactly which photo failed, so an unflagged
    /// photo can be shown as confirmed fine rather than just "not flagged".
    let hasSpecificResult: Bool

    private var tint: Color {
        isFlagged ? AIscendTheme.Colors.error : AIscendTheme.Colors.success
    }

    private var statusTitle: String {
        if isFlagged { return "Retake" }
        return hasSpecificResult ? "Looks good" : slot.title
    }

    private var guidance: String {
        switch slot {
        case .front: "Straight · centered · even light"
        case .side: "Full profile · jaw visible · sharp"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .topTrailing) {
                Group {
                    if let image {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                    } else {
                        Image(systemName: slot == .front ? "face.smiling" : "person.crop.square")
                            .font(.system(size: 34, weight: .light))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .frame(height: 132)
                .frame(maxWidth: .infinity)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(isFlagged || hasSpecificResult ? tint : Color.white.opacity(0.18), lineWidth: isFlagged ? 2.5 : 1)
                )

                if isFlagged || hasSpecificResult {
                    Image(systemName: isFlagged ? "xmark.circle.fill" : "checkmark.circle.fill")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(.white, tint)
                        .padding(6)
                }
            }

            Text(slot.title)
                .font(.subheadline.bold())
            Label(statusTitle, systemImage: isFlagged ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .font(.caption.bold())
                .foregroundStyle(isFlagged || hasSpecificResult ? tint : .secondary)
            Text(issue?.message ?? guidance)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 18).fill(isFlagged ? tint.opacity(0.10) : Color.white.opacity(0.06)))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color.white.opacity(0.08)))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(slot.title). \(statusTitle). \(issue?.message ?? guidance)")
    }
}

private struct ScanAnalysisLoadingView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let frontImage: UIImage?
    let sideImage: UIImage?
    let phase: ScanAnalysisRequestPhase
    let notificationState: NotificationManager.AuthorizationState
    let onEnableNotifications: () -> Void
    let onCancel: () -> Void

    private let steps = ScanAnalysisStep.journeySteps

    private var showsNotificationPrompt: Bool {
        phase != .complete && (notificationState == .unknown || notificationState == .denied)
    }

    @State private var analysisStageIndex = 0
    @State private var stageProgressTask: Task<Void, Never>?
    @State private var analysisStartedAt = Date()
    @State private var mappingProgress: CGFloat = 0.04
    @State private var showsLockScreenHint = false

    private var activeStepIndex: Int {
        switch phase {
        case .preparing, .uploading:
            return 0
        case .analysing:
            return min(max(analysisStageIndex, 1), steps.count - 2)
        case .complete:
            // One past the last stage, so the list shows every stage ticked.
            return steps.count
        case .idle, .error:
            return 0
        }
    }

    private var isDone: Bool { phase == .complete }

    private var activeStep: ScanAnalysisStep {
        steps[min(activeStepIndex, steps.count - 1)]
    }

    private var headline: String { isDone ? "Your results are ready" : activeStep.title }

    var body: some View {
        ZStack {
            ScanAnalysisLoadingBackdrop()
                .equatable()

            GeometryReader { geometry in
                let compact = geometry.size.height < 760
                let scannerWidth = min(compact ? 220 : 262, geometry.size.width - 96)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: compact ? 18 : 24) {
                        ZStack(alignment: .bottomTrailing) {
                            FaceScanPhotoScanner(image: frontImage, progress: mappingProgress, cornerRadius: 32)
                                .frame(width: scannerWidth)

                            if let sideImage {
                                sideThumbnail(sideImage)
                                    .offset(x: 26, y: 18)
                            }
                        }
                        .padding(.top, 8)

                        VStack(spacing: 8) {
                            HStack(spacing: 6) {
                                Image(systemName: "sparkles")
                                Text("AISCEND ANALYSIS")
                                    .tracking(1.6)
                            }
                            .font(.system(size: 11, weight: .black, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.accentGlow)

                            Text(headline)
                                .font(.system(size: compact ? 26 : 30, weight: .black, design: .rounded))
                                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                                .multilineTextAlignment(.center)
                                .id(headline)
                                .transition(
                                    reduceMotion
                                        ? .opacity
                                        : .asymmetric(
                                            insertion: .opacity.combined(with: .offset(y: 10)),
                                            removal: .opacity.combined(with: .offset(y: -10))
                                        )
                                )

                        }
                        .animation(.easeInOut(duration: 0.3), value: activeStepIndex)

                        TimelineView(.periodic(from: analysisStartedAt, by: 1)) { context in
                            cendiRow(progress: ScanAnalysisTiming.progress(phase: phase, elapsed: context.date.timeIntervalSince(analysisStartedAt)))
                        }

                        VStack(alignment: .leading, spacing: 14) {
                            TimelineView(.periodic(from: analysisStartedAt, by: 1)) { context in
                                let elapsed = context.date.timeIntervalSince(analysisStartedAt)
                                let eta = ScanAnalysisTiming.etaLabel(phase: phase, elapsed: elapsed)
                                let tint = isDone ? AIscendTheme.Colors.accentMint : AIscendTheme.Colors.accentGlow

                                VStack(alignment: .leading, spacing: 12) {
                                    HStack {
                                        Text(isDone ? "All \(steps.count) stages done" : "Stage \(activeStepIndex + 1) of \(steps.count)")
                                            .font(.system(size: 12, weight: .bold, design: .rounded))
                                            .foregroundStyle(AIscendTheme.Colors.textMuted)
                                        Spacer()
                                        Label(eta, systemImage: isDone ? "checkmark" : "clock")
                                            .font(.system(size: 12, weight: .heavy, design: .rounded))
                                            .foregroundStyle(tint)
                                            .monospacedDigit()
                                            .lineLimit(1)
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 5)
                                            .background(tint.opacity(0.14), in: Capsule())
                                            .accessibilityLabel(isDone ? "Done" : "Estimated time remaining, \(eta)")
                                    }

                                    Capsule()
                                        .fill(Color.white.opacity(0.08))
                                        .frame(height: 6)
                                        .overlay(alignment: .leading) {
                                            Capsule()
                                                .fill(
                                                    LinearGradient(
                                                        colors: isDone
                                                            ? [AIscendTheme.Colors.accentMint, AIscendTheme.Colors.success]
                                                            : [AIscendTheme.Colors.accentPrimary, AIscendTheme.Colors.accentGlow],
                                                        startPoint: .leading,
                                                        endPoint: .trailing
                                                    )
                                                )
                                                .scaleEffect(x: ScanAnalysisTiming.progress(phase: phase, elapsed: elapsed), anchor: .leading)
                                        }
                                        .animation(reduceMotion ? nil : .linear(duration: isDone ? 0.4 : 1), value: elapsed)
                                        .accessibilityHidden(true)
                                }
                            }

                            TimelineView(.periodic(from: analysisStartedAt, by: 1)) { context in
                                let progress = ScanAnalysisTiming.progress(phase: phase, elapsed: context.date.timeIntervalSince(analysisStartedAt))
                                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                                    ForEach(ScanMeasurementReadout.all.indices, id: \.self) { index in
                                        ScanMeasurementTile(
                                            readout: ScanMeasurementReadout.all[index],
                                            fill: ScanMeasurementReadout.fill(index: index, progress: progress),
                                            reduceMotion: reduceMotion
                                        )
                                    }
                                }
                            }
                        }
                        .padding(18)
                        .background(
                            RoundedRectangle(cornerRadius: 24, style: .continuous)
                                .fill(AIscendTheme.Colors.surfaceGlass.opacity(0.7))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 24, style: .continuous)
                                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
                        )

                        if showsLockScreenHint {
                            VStack(alignment: .leading, spacing: 10) {
                                Label("Locking your phone? Tap Allow when iOS asks.", systemImage: "lock.iphone")
                                    .font(.system(size: 14, weight: .heavy, design: .rounded))
                                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                                LiveActivityAllowPrimer(compact: true)
                            }
                            .padding(14)
                            .background(
                                RoundedRectangle(cornerRadius: 22, style: .continuous)
                                    .fill(AIscendTheme.Colors.surfaceGlass.opacity(0.86))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 22, style: .continuous)
                                    .stroke(AIscendTheme.Colors.accentGlow.opacity(0.28), lineWidth: 1)
                            )
                        }

                        if showsNotificationPrompt {
                            ScanNotifyWhenReadyCard(
                                isDenied: notificationState == .denied,
                                onEnable: onEnableNotifications
                            )
                            .transition(.opacity.combined(with: .move(edge: .bottom)))
                        }

                        Button(action: onCancel) {
                            Text("Cancel scan")
                                .font(.system(size: 14, weight: .semibold, design: .rounded))
                                .foregroundStyle(AIscendTheme.Colors.textMuted)
                                .frame(maxWidth: .infinity, minHeight: 40)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Cancel scan")
                    }
                    .animation(.easeInOut(duration: 0.24), value: showsNotificationPrompt)
                    .frame(maxWidth: 460)
                    .padding(.horizontal, 24)
                    .padding(.vertical, compact ? 12 : 24)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: geometry.size.height, alignment: .center)
                }
            }
        }
        .onAppear {
            analysisStartedAt = Date()
            updateAnalysisStage(for: phase)
            if ScanLiveActivityController.shared.areActivitiesEnabled {
                showsLockScreenHint = LiveActivityPrimerStore.takeLoaderHint()
            }
        }
        .onChange(of: phase) { _, newPhase in
            // The ETA counts down the whole scan, so the clock keeps running across phases.
            updateAnalysisStage(for: newPhase)
        }
        .task(id: phase) {
            // The mesh draws in with the scan clock (one cheap update a second), not in stage jumps.
            while !Task.isCancelled {
                let target = CGFloat(ScanAnalysisTiming.progress(phase: phase, elapsed: Date().timeIntervalSince(analysisStartedAt)))
                withAnimation(reduceMotion ? nil : .linear(duration: phase == .complete ? 0.6 : 1)) {
                    mappingProgress = max(mappingProgress, target)
                }
                if phase == .complete { return }
                try? await Task.sleep(for: .seconds(1))
            }
        }
        .onDisappear {
            stageProgressTask?.cancel()
            stageProgressTask = nil
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(headline)
    }

    /// Cendi narrates what the scanner is on, following the same clock as the readouts.
    private func cendiRow(progress: Double) -> some View {
        let line: String
        if isDone {
            line = "Done! Let's see what we found."
        } else if phase == .preparing || phase == .uploading {
            line = "Locking your photos down first."
        } else if let index = ScanMeasurementReadout.all.indices.first(where: { ScanMeasurementReadout.fill(index: $0, progress: progress) < 1 }) {
            line = ScanMeasurementReadout.all[index].cendiLine
        } else {
            line = "Nearly there. Putting it all together."
        }
        return HStack(alignment: .center, spacing: 10) {
            CendiCharacter(
                size: 54,
                cue: isDone ? CendiCue(.celebrate, then: .happiness, id: "scan-analysis-done") : nil,
                expression: isDone ? .happiness : .thoughtfulness,
                showsHalo: false
            )
            .accessibilityHidden(true)

            Text(line)
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .id(line)
                .transition(.opacity)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    UnevenRoundedRectangle(topLeadingRadius: 6, bottomLeadingRadius: 18, bottomTrailingRadius: 18, topTrailingRadius: 18, style: .continuous)
                        .fill(AIscendTheme.Colors.surfaceGlass.opacity(0.85))
                )
                .overlay(
                    UnevenRoundedRectangle(topLeadingRadius: 6, bottomLeadingRadius: 18, bottomTrailingRadius: 18, topTrailingRadius: 18, style: .continuous)
                        .stroke(AIscendTheme.Colors.accentGlow.opacity(0.3), lineWidth: 1)
                )
                .accessibilityLabel("Cendi: \(line)")
        }
        .animation(.easeInOut(duration: 0.35), value: line)
    }

    private func sideThumbnail(_ image: UIImage) -> some View {
        Image(uiImage: image)
            .resizable()
            .scaledToFill()
            .frame(width: 62, height: 82)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(Color.white.opacity(0.7), lineWidth: 2)
            )
            .overlay(alignment: .topTrailing) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.accentMint, Color(hex: "100822"))
                    .offset(x: 7, y: -7)
            }
            .shadow(color: .black.opacity(0.45), radius: 12, y: 6)
            .rotationEffect(.degrees(6))
            .accessibilityHidden(true)
    }

    private func updateAnalysisStage(for phase: ScanAnalysisRequestPhase) {
        stageProgressTask?.cancel()
        stageProgressTask = nil

        switch phase {
        case .preparing, .uploading:
            analysisStageIndex = 0
        case .analysing:
            analysisStageIndex = 1
            // The server reports one "analysing" phase for ~80 s, so pace the middle
            // stages across it instead of rushing to the last one and stalling there.
            stageProgressTask = Task { @MainActor in
                for (delay, stage) in [(26.0, 2), (28.0, 3)] {
                    try? await Task.sleep(for: .seconds(delay))
                    guard !Task.isCancelled else { return }
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.45)) {
                        analysisStageIndex = stage
                    }
                }
            }
        case .complete:
            analysisStageIndex = steps.count - 1
        case .idle, .error:
            analysisStageIndex = 0
        }
    }
}

#if DEBUG
/// DEBUG screenshots: `--scan-briefing-preview` shows the pre-scan sheet alone;
/// `--scan-loader-preview` runs the loader (add `--scan-loader-done` to finish after a few seconds);
/// `--review-ask-preview` shows the full-page review ask.
struct ScanFlowDebugPreview: View {
    static var isRequested: Bool {
        let args = ProcessInfo.processInfo.arguments
        return args.contains("--scan-briefing-preview") || args.contains("--scan-loader-preview") || args.contains("--review-ask-preview")
    }

    @State private var phase: ScanAnalysisRequestPhase = .uploading

    var body: some View {
        let args = ProcessInfo.processInfo.arguments
        if args.contains("--scan-briefing-preview") {
            ScanPrelaunchBriefingView(onStart: {})
        } else if args.contains("--review-ask-preview") {
            ZStack {
                AIscendBackdrop()
                ScanReviewAskPage(moment: .scanResultsRead, onFinish: {})
            }
        } else {
            ScanAnalysisLoadingView(
                frontImage: UIImage(named: "AppIcon"),
                sideImage: nil,
                phase: phase,
                notificationState: .enabled,
                onEnableNotifications: {},
                onCancel: {}
            )
            .task {
                try? await Task.sleep(for: .seconds(2))
                phase = .analysing
                guard args.contains("--scan-loader-done") else { return }
                try? await Task.sleep(for: .seconds(4))
                phase = .complete
            }
        }
    }
}
#endif

/// Asks people who haven't enabled notifications to turn them on, so they
/// can leave the app mid-scan and still hear when results are ready.
private struct ScanNotifyWhenReadyCard: View {
    let isDenied: Bool
    let onEnable: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: AIscendTheme.Spacing.small) {
            Image(systemName: "bell.badge.fill")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.accentGlow)
                .frame(width: 36, height: 36)
                .background(AIscendTheme.Colors.accentGlow.opacity(0.14), in: Circle())

            VStack(alignment: .leading, spacing: 2) {
                Text("Leave anytime")
                    .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)
                Text(isDenied
                     ? "Notifications are off. Turn them on in Settings and we'll tell you when your scan is ready."
                     : "Turn on notifications and we'll tell you the moment your scan is ready.")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)

            Button(action: onEnable) {
                Text(isDenied ? "Settings" : "Turn on")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(.black)
                    .padding(.horizontal, AIscendTheme.Spacing.medium)
                    .padding(.vertical, AIscendTheme.Spacing.xSmall)
                    .background(Capsule().fill(AIscendTheme.Colors.accentGlow))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isDenied ? "Open notification settings" : "Turn on notifications")
        }
        .padding(AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceGlass.opacity(0.86))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(AIscendTheme.Colors.accentGlow.opacity(0.28), lineWidth: 1)
        )
    }
}

/// What the loader shows being measured. Paced on the scan clock (the API reports one
/// "analysing" phase), so these are progress readouts, never scores.
struct ScanMeasurementReadout {
    let title: String
    let symbol: String
    let cendiLine: String

    static let all: [ScanMeasurementReadout] = [
        ScanMeasurementReadout(title: "Jawline", symbol: "chevron.down", cendiLine: "Tracing your jawline and chin."),
        ScanMeasurementReadout(title: "Eyes", symbol: "eye", cendiLine: "Lining up your eyes and brows."),
        ScanMeasurementReadout(title: "Symmetry", symbol: "square.split.2x1", cendiLine: "Checking left against right."),
        ScanMeasurementReadout(title: "Proportions", symbol: "ruler", cendiLine: "Measuring your thirds and ratios.")
    ]

    /// 0...1 for readout `index` at overall loader `progress` (`ScanAnalysisTiming.progress`):
    /// they run one after another after the upload and all finish around the ~90 s estimate.
    static func fill(index: Int, progress: Double) -> Double {
        let start = 0.12, span = 0.19
        return min(1, max(0, (progress - start - Double(index) * span) / span))
    }
}

private struct ScanMeasurementTile: View {
    let readout: ScanMeasurementReadout
    let fill: Double
    let reduceMotion: Bool

    private var status: String { fill >= 1 ? "Mapped" : fill > 0 ? "Measuring" : "Queued" }
    private var tint: Color { fill >= 1 ? AIscendTheme.Colors.accentMint : AIscendTheme.Colors.accentGlow }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: fill >= 1 ? "checkmark" : readout.symbol)
                    .font(.system(size: 11, weight: .black))
                    .foregroundStyle(fill > 0 ? tint : AIscendTheme.Colors.textMuted)
                    .frame(width: 22, height: 22)
                    .background(Circle().fill((fill > 0 ? tint : Color.white).opacity(0.12)))
                    .contentTransition(.symbolEffect(.replace))
                Text(readout.title)
                    .font(.system(size: 14, weight: .heavy, design: .rounded))
                    .foregroundStyle(fill > 0 ? AIscendTheme.Colors.textPrimary : AIscendTheme.Colors.textMuted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 0)
            }
            Capsule()
                .fill(Color.white.opacity(0.08))
                .frame(height: 4)
                .overlay(alignment: .leading) {
                    Capsule()
                        .fill(tint)
                        .scaleEffect(x: fill, anchor: .leading)
                }
                .animation(reduceMotion ? nil : .linear(duration: 1), value: fill)
            Text(status)
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundStyle(fill > 0 ? tint : AIscendTheme.Colors.textMuted)
                .contentTransition(.opacity)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(fill > 0 && fill < 1 ? 0.07 : 0.04)))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(fill > 0 && fill < 1 ? tint.opacity(0.4) : Color.white.opacity(0.06), lineWidth: 1)
        )
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: status)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(readout.title), \(status)")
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

enum ScanAnalysisTiming {
    /// Upload plus analysis takes about 90 s end to end on a warm server.
    static let expectedDuration: TimeInterval = 90

    /// Counts the whole scan down from ~1:30. The API only reports coarse phases,
    /// so it never reaches zero while still working: the last stretch (and any
    /// cold-start overrun) reads "Almost done".
    static func etaLabel(phase: ScanAnalysisRequestPhase, elapsed: TimeInterval) -> String {
        guard phase != .complete else { return "Done" }
        let remaining = Int((expectedDuration - elapsed).rounded(.up))
        guard remaining > 10 else { return "Almost done" }
        return "~\(remaining / 60):\(String(format: "%02d", remaining % 60)) left"
    }

    /// Bar fill: linear to 90% at the estimate, then creeps toward 97% so a slow
    /// scan still moves but never looks finished before it is.
    static func progress(phase: ScanAnalysisRequestPhase, elapsed: TimeInterval) -> Double {
        guard phase != .complete else { return 1 }
        let elapsed = max(0, elapsed)
        if elapsed <= expectedDuration { return 0.02 + 0.88 * elapsed / expectedDuration }
        return 0.9 + 0.07 * (1 - exp(-(elapsed - expectedDuration) / 60))
    }
}

struct ScanAnalysisStep: Identifiable, Equatable {
    let id: String
    let title: String
    let detail: String
    let shortDetail: String
    let symbol: String

    static let journeySteps: [ScanAnalysisStep] = [
        ScanAnalysisStep(
            id: "secure-upload",
            title: "Securing your photos",
            detail: "Your front and side photos are being prepared and uploaded securely for analysis.",
            shortDetail: "Preparing a private analysis",
            symbol: "lock.fill"
        ),
        ScanAnalysisStep(
            id: "measurements",
            title: "Reading facial measurements",
            detail: "AIscend is mapping facial landmarks, balance, symmetry, proportions, and lower-face structure.",
            shortDetail: "Mapping landmarks and proportions",
            symbol: "ruler.fill"
        ),
        ScanAnalysisStep(
            id: "signals",
            title: "Comparing facial harmony",
            detail: "We’re comparing symmetry, feature spacing, profile balance, and facial harmony across your photos.",
            shortDetail: "Comparing balance and symmetry",
            symbol: "face.smiling.inverse"
        ),
        ScanAnalysisStep(
            id: "insights",
            title: "Building facial insights",
            detail: "Your measurements are being organized into clear strengths and focused areas for improvement.",
            shortDetail: "Organizing your facial insights",
            symbol: "waveform.path.ecg"
        ),
        ScanAnalysisStep(
            id: "reveal",
            title: "Preparing your reveal",
            detail: "Your analysis is ready. AIscend is assembling the final result pages now.",
            shortDetail: "Opening your results",
            symbol: "checkmark.seal.fill"
        )
    ]

    static let defaultSteps = journeySteps
}

private extension String {
    var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}

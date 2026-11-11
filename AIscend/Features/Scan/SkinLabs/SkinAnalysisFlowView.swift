//
//  SkinAnalysisFlowView.swift
//  AIscend
//

import FirebaseAuth
import SwiftUI
import UIKit
import UserNotifications

extension Notification.Name {
    static let aiscendSkinAnalysisCompleted = Notification.Name("aiscendSkinAnalysisCompleted")
}

/// Local notifications for a Skin Labs analysis that finishes (or is expected
/// to finish) while the person is away from the flow. The server job keeps
/// running after iOS suspends the app, so a fallback is scheduled for the
/// estimated completion time as soon as the job is accepted; opening it
/// resumes polling and shows the result.
enum SkinLabsCompletionNotifier {
    /// The Live Activity schedule plus a short margin, so the fallback lands
    /// after the result rather than just before it.
    static let expectedDuration: TimeInterval = SkinLabsLiveActivityAttributes.expectedDuration + 15
    static let readyID = "aiscend.notifications.skinLabs.ready"
    static let estimatedID = "aiscend.notifications.skinLabs.estimated"
    private static let deepLink = ScanFlowResumeLink.skinLabs

    /// Last known permission, so callers on the main actor can decide whether
    /// the Live Activity should alert instead.
    @MainActor private(set) static var isAuthorized = false

    /// Asks once (the system ignores repeat requests) so the "report ready"
    /// alert can actually be delivered.
    @MainActor
    static func requestAuthorizationIfNeeded() async {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        if settings.authorizationStatus == .notDetermined {
            isAuthorized = (try? await center.requestAuthorization(options: [.alert, .badge, .sound])) ?? false
        } else {
            isAuthorized = Self.allowsAlerts(settings.authorizationStatus)
        }
    }

    @MainActor
    static func refreshAuthorization() async {
        isAuthorized = allowsAlerts(await UNUserNotificationCenter.current().notificationSettings().authorizationStatus)
    }

    static func scheduleEstimatedReady(acceptedAt: Date?) {
        let elapsed = acceptedAt.map { Date().timeIntervalSince($0) } ?? 0
        let delay = max(expectedDuration - elapsed, 20)
        post(
            id: estimatedID,
            title: "Your Skin Labs report should be ready",
            body: "Tap to open your skin analysis and see your results.",
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: delay, repeats: false)
        )
    }

    static func postReady() {
        cancelEstimated()
        post(id: readyID, title: "Your Skin Labs report is ready", body: "Tap to see your skin scores and next steps.", trigger: nil)
    }

    static func postFailed() {
        cancelEstimated()
        post(id: readyID, title: "Your skin analysis needs attention", body: "Tap to retry. Your photo is saved.", trigger: nil)
    }

    static func cancelEstimated() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [estimatedID])
    }

    private static func allowsAlerts(_ status: UNAuthorizationStatus) -> Bool {
        status == .authorized || status == .provisional || status == .ephemeral
    }

    private static func post(id: String, title: String, body: String, trigger: UNNotificationTrigger?) {
        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { settings in
            guard allowsAlerts(settings.authorizationStatus) else {
                SkinAnalysisDiagnostics.warning("notification_skipped", "id=\(id) reason=not_authorized")
                return
            }
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            content.sound = .default
            content.categoryIdentifier = AIScendNotificationCategory.scanProgress.rawValue
            content.userInfo = ["deep_link": deepLink]
            center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger)) { error in
                if let error {
                    SkinAnalysisDiagnostics.error("notification_failed", error: error, details: "id=\(id)")
                }
            }
        }
    }
}

/// The seven in-app steps. They mirror `SkinLabsLiveActivityAttributes.steps`
/// one-to-one and follow the same timed schedule from acceptance, so the app
/// and the Lock Screen always agree.
enum SkinAnalysisPresentationStage: Int, CaseIterable, Hashable, Sendable {
    case uploaded
    case facialRegions
    case texture
    case pores
    case tone
    case hydration
    case finalising

    var title: String {
        SkinLabsLiveActivityAttributes.steps[rawValue].title
    }

    var detail: String {
        switch self {
        case .uploaded: "Your photo is securely stored and queued for the skin model."
        case .facialRegions: "Locating the forehead, cheeks, nose and chin zones."
        case .texture: "Reading surface smoothness while allowing for lighting."
        case .pores: "Looking for visible pores, spots and uneven patches."
        case .tone: "Checking evenness, redness and dark-spot signals."
        case .hydration: "Estimating dryness and shine across each zone."
        case .finalising: "Packaging your scores, preview and next steps."
        }
    }

    var symbol: String {
        switch self {
        case .uploaded: "checkmark.icloud.fill"
        case .facialRegions: "face.dashed"
        case .texture: "square.grid.3x3.topleft.filled"
        case .pores: "circle.dotted"
        case .tone: "paintpalette.fill"
        case .hydration: "drop.fill"
        case .finalising: "sparkles"
        }
    }

    var progressEstimate: Double {
        // Leaves headroom at the end: the last step holds until the server answers.
        0.08 + 0.84 * Double(rawValue) / Double(Self.allCases.count - 1)
    }

    static func scheduled(at date: Date, acceptedAt: Date) -> SkinAnalysisPresentationStage {
        let index = SkinLabsLiveActivityAttributes.stepIndex(at: date, startedAt: acceptedAt)
        return SkinAnalysisPresentationStage(rawValue: index) ?? .finalising
    }
}

enum SkinAnalysisFlowPhase {
    case capture
    case preparing
    case uploading
    case processing(SkinAnalysisPresentationStage)
    case paused
    case completed(SavedSkinScan)
    case failed(message: String)

    var isWorking: Bool {
        switch self {
        case .preparing, .uploading, .processing:
            true
        case .capture, .paused, .completed, .failed:
            false
        }
    }
}

/// Owns a Skin Labs analysis for its whole life. The app uses one shared
/// instance so the job keeps polling when the flow is closed or the app is
/// backgrounded, and reports back through the dashboard, a notification and
/// the Live Activity.
@MainActor
final class SkinAnalysisFlowViewModel: ObservableObject {
    static let shared = SkinAnalysisFlowViewModel()

    @Published private(set) var phase: SkinAnalysisFlowPhase = .capture
    @Published private(set) var selectedImage: UIImage?
    @Published private(set) var selectedImageData: Data?
    @Published private(set) var isTakingLongerThanExpected = false
    /// The selected photo came over from the face scan rather than the picker.
    @Published private(set) var isUsingFaceScanPhoto = false
    /// The last failure looked like the skin model couldn't read the photo, so
    /// the retake-in-better-light popup is shown instead of the plain error.
    @Published private(set) var failureSuggestsRetake = false
    @Published private(set) var localFacePresentation: ProcessedFacePresentation?
    @Published private(set) var localRegionAnchors: [SkinFaceRegionAnchor] = []
    /// When the server accepted the job; the step schedule and ETA run from here.
    @Published private(set) var acceptedAt: Date?

    var expectedCompletion: Date? {
        acceptedAt?.addingTimeInterval(SkinLabsLiveActivityAttributes.expectedDuration)
    }

    private let service: SkinAnalysisFlowServicing
    private let longWaitWarningDelay: TimeInterval
    /// Nil for detached instances (tests), which never touch the system.
    private let liveActivity: SkinLabsLiveActivityController?
    private let notifier: SkinLabsCompletionNotifier.Type?
    private var analysisTask: Task<Void, Never>?
    private var stageTask: Task<Void, Never>?
    private var longWaitTask: Task<Void, Never>?
    private var faceMappingTask: Task<Void, Never>?
    private var activeTaskID: UUID?
    private var hasAcceptedAnalysis = false
    private var didAttemptInitialResume = false
    private var isInBackground = false
    private var isPresented = false
    private var backgroundTaskID: UIBackgroundTaskIdentifier = .invalid

    /// `attachesToSystem` wires the instance to notifications, the Live
    /// Activity and app lifecycle events; only the shared app instance does.
    init(
        service: SkinAnalysisFlowServicing = SkinAnalysisFlowService(),
        longWaitWarningDelay: TimeInterval = SkinLabsLiveActivityAttributes.expectedDuration + 60,
        attachesToSystem: Bool = false
    ) {
        self.service = service
        self.longWaitWarningDelay = max(longWaitWarningDelay, 0)
        self.liveActivity = attachesToSystem ? SkinLabsLiveActivityController.shared : nil
        self.notifier = attachesToSystem ? SkinLabsCompletionNotifier.self : nil
        if attachesToSystem { observeAppLifecycle() }
    }

    private convenience init() {
        self.init(attachesToSystem: true)
    }

    deinit {
        analysisTask?.cancel()
        stageTask?.cancel()
        longWaitTask?.cancel()
        faceMappingTask?.cancel()
    }

    func select(image: UIImage, data: Data) {
        guard !phase.isWorking else { return }
        selectedImage = image
        selectedImageData = data
        isUsingFaceScanPhoto = false
        prepareLocalFaceMapping(from: data)
        phase = .capture
    }

    /// Fills the capture step with the face scan's front photo. Leaves an
    /// analysis in progress, a finished report or a photo already picked alone.
    func selectFaceScanPhoto(image: UIImage, data: Data) {
        guard case .capture = phase, selectedImageData == nil else { return }
        select(image: image, data: data)
        isUsingFaceScanPhoto = true
    }

    func beginAnalysis() {
        guard analysisTask == nil, let selectedImageData else { return }
        resetLongWaitWarning()
        hasAcceptedAnalysis = false
        acceptedAt = nil
        phase = .preparing
        let service = service
        let taskID = UUID()
        activeTaskID = taskID
        analysisTask = Task { [weak self] in
            do {
                let scan = try await service.start(
                    imageData: selectedImageData,
                    onProgress: { progress in
                        await MainActor.run {
                            guard self?.activeTaskID == taskID else { return }
                            self?.apply(progress)
                        }
                    },
                    onAccepted: { _ in
                        await MainActor.run {
                            self?.acceptAnalysis(for: taskID)
                        }
                    }
                )
                guard !Task.isCancelled, self?.activeTaskID == taskID else { return }
                self?.finish(with: scan)
            } catch is CancellationError {
                guard let self, self.activeTaskID == taskID else { return }
                self.phase = self.hasAcceptedAnalysis ? .paused : .capture
            } catch {
                guard self?.activeTaskID == taskID else { return }
                self?.fail(with: error)
            }
            self?.clearTask(ifCurrent: taskID)
        }
    }

    func resumeIfNeeded() {
        guard analysisTask == nil else { return }
        if case .completed = phase { return }
        if didAttemptInitialResume, !hasAcceptedAnalysis { return }
        didAttemptInitialResume = true
        runResume()
    }

    func resumeAfterPause() {
        guard analysisTask == nil else { return }
        runResume()
    }

    /// The flow screen is on display; results land on it instead of in a notification.
    func viewDidAppear() {
        isPresented = true
        switch phase {
        case .processing, .paused, .completed:
            rememberForResume()
        case .capture, .preparing, .uploading, .failed:
            break
        }
    }

    /// The flow screen closed. Running work carries on; a finished or failed
    /// analysis is cleared so the next visit starts from a fresh capture.
    func viewDidDisappear() {
        isPresented = false
        switch phase {
        case .completed, .failed:
            resetToCapture()
        case .processing, .paused:
            rememberForResume()
        case .capture, .preparing, .uploading:
            break
        }
    }

    func enterBackground() {
        isInBackground = true
        guard phase.isWorking else { return }
        if notifier != nil {
            Task { await SkinLabsCompletionNotifier.refreshAuthorization() }
        }

        if hasAcceptedAnalysis {
            // Re-arm the fallback in case it was cleared while in the app.
            notifier?.scheduleEstimatedReady(acceptedAt: acceptedAt)
        }
        // Keep uploading/polling for as long as iOS allows. If it doesn't
        // finish in that window, the notification and Live Activity bring the
        // person back and polling resumes on return.
        beginBackgroundTaskIfNeeded()
    }

    func enterForeground() {
        isInBackground = false
        endBackgroundTask()
        if case .paused = phase {
            resumeAfterPause()
        }
    }

    /// iOS is about to suspend the app: stop polling cleanly so it can be
    /// resumed from the pending record when the person returns.
    func handleBackgroundTimeExpired() {
        if hasAcceptedAnalysis {
            notifier?.scheduleEstimatedReady(acceptedAt: acceptedAt)
        }
        pauseActiveWork()
    }

    func pauseForDismissal() {
        if hasAcceptedAnalysis, phase.isWorking {
            notifier?.scheduleEstimatedReady(acceptedAt: acceptedAt)
        }
        pauseActiveWork()
    }

    func retry() {
        if hasAcceptedAnalysis {
            resumeAfterPause()
        } else if selectedImageData == nil {
            chooseAnotherPhoto()
        } else {
            beginAnalysis()
        }
    }

    func chooseAnotherPhoto() {
        cancelActiveTask()
        if hasAcceptedAnalysis {
            notifier?.cancelEstimated()
            liveActivity?.cancel()
        }
        resetToCapture()
    }

    private func resetToCapture() {
        stageTask?.cancel()
        stageTask = nil
        resetLongWaitWarning()
        endBackgroundTask()
        selectedImage = nil
        selectedImageData = nil
        isUsingFaceScanPhoto = false
        failureSuggestsRetake = false
        faceMappingTask?.cancel()
        faceMappingTask = nil
        localFacePresentation = nil
        localRegionAnchors = []
        hasAcceptedAnalysis = false
        acceptedAt = nil
        phase = .capture
        forgetResume()
    }

    private func runResume() {
        hasAcceptedAnalysis = true
        if case .paused = phase, let acceptedAt {
            phase = .processing(.scheduled(at: .now, acceptedAt: acceptedAt))
            beginStageSequence()
        }
        let service = service
        let taskID = UUID()
        activeTaskID = taskID
        analysisTask = Task { [weak self] in
            do {
                if let scan = try await service.resume(onProgress: { progress in
                    await MainActor.run {
                        guard self?.activeTaskID == taskID else { return }
                        self?.apply(progress)
                    }
                }) {
                    guard !Task.isCancelled, self?.activeTaskID == taskID else { return }
                    self?.hasAcceptedAnalysis = true
                    self?.finish(with: scan)
                } else {
                    // Nothing pending on this device (or it was already collected).
                    guard let self, self.activeTaskID == taskID else { return }
                    if let scan = await self.unseenFinishedScan() {
                        guard self.activeTaskID == taskID else { return }
                        self.showUnseen(scan)
                        self.clearTask(ifCurrent: taskID)
                        return
                    }
                    self.stageTask?.cancel()
                    self.stageTask = nil
                    self.resetLongWaitWarning()
                    if self.acceptedAt != nil {
                        self.notifier?.cancelEstimated()
                        self.liveActivity?.cancel()
                    }
                    self.hasAcceptedAnalysis = false
                    self.acceptedAt = nil
                    self.phase = .capture
                    self.forgetResume()
                }
            } catch is CancellationError {
                guard self?.activeTaskID == taskID else { return }
                self?.phase = .paused
            } catch {
                guard self?.activeTaskID == taskID else { return }
                self?.fail(with: error)
            }
            self?.clearTask(ifCurrent: taskID)
        }
    }

    private func acceptAnalysis(for taskID: UUID) {
        guard activeTaskID == taskID else { return }
        hasAcceptedAnalysis = true
        acceptedAt = Date()
        rememberForResume()
        beginLongWaitCountdownIfNeeded()
        // Armed now, while the app is certainly running; it is suppressed in
        // the foreground and cancelled as soon as the real result arrives.
        notifier?.scheduleEstimatedReady(acceptedAt: acceptedAt)
        liveActivity?.start(startedAt: acceptedAt ?? Date())
        if !isInBackground {
            endBackgroundTask()
        }
        beginStageSequence()
    }

    private func apply(_ progress: SkinAnalysisServiceProgress) {
        switch progress {
        case .preparing:
            phase = .preparing
        case .uploading:
            phase = .uploading
        case .processing:
            // A resumed job: pick the schedule back up where it should be.
            hasAcceptedAnalysis = true
            let acceptedAt = self.acceptedAt ?? liveActivity?.runningStartDate ?? Date()
            self.acceptedAt = acceptedAt
            phase = .processing(.scheduled(at: .now, acceptedAt: acceptedAt))
            liveActivity?.start(startedAt: acceptedAt)
            beginLongWaitCountdownIfNeeded()
            beginStageSequence()
        }
    }

    private func beginLongWaitCountdownIfNeeded() {
        guard longWaitTask == nil, !isTakingLongerThanExpected else { return }
        let elapsed = acceptedAt.map { Date().timeIntervalSince($0) } ?? 0
        let delay = max(longWaitWarningDelay - elapsed, 0)
        longWaitTask = Task { @MainActor [weak self] in
            do {
                try await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            } catch {
                return
            }
            guard let self, self.hasAcceptedAnalysis else { return }
            self.isTakingLongerThanExpected = true
            self.longWaitTask = nil
        }
    }

    private func resetLongWaitWarning() {
        longWaitTask?.cancel()
        longWaitTask = nil
        isTakingLongerThanExpected = false
    }

    /// Vision mapping is local and independent of the remote skin model. Preparing it
    /// immediately means a slow backend job cannot also delay the face map.
    private func prepareLocalFaceMapping(from data: Data) {
        faceMappingTask?.cancel()
        localFacePresentation = nil
        localRegionAnchors = []
        faceMappingTask = Task { @MainActor [weak self] in
            do {
                let source = try await Task.detached(priority: .userInitiated) {
                    try FacePresentationSourceLoader.decode(
                        data: data,
                        identifier: "skin-analysis-selection",
                        maximumPixelDimension: FacePresentationOptions.skinLabs.maximumPixelDimension
                    )
                }.value
                var options = FacePresentationOptions.skinLabs
                // The crop and landmarks are ready first; segmentation remains optional
                // and must never block the interactive face map.
                options.enablesSegmentation = false
                let presentation = try await VisionFacePresentationProcessor.shared.process(
                    image: source.image,
                    orientation: source.orientation,
                    options: options
                )
                try Task.checkCancellation()
                guard let self else { return }
                self.localFacePresentation = presentation
                self.localRegionAnchors = SkinLabsViewModel.anchors(from: presentation)
                SkinAnalysisDiagnostics.landmark(
                    "local_mapping_ready",
                    "anchors=\(self.localRegionAnchors.count) confidence=\(String(format: "%.3f", presentation.faceConfidence))"
                )
            } catch is CancellationError {
                return
            } catch {
                SkinAnalysisDiagnostics.landmark(
                    "local_mapping_failed",
                    "error=\(error.localizedDescription.replacingOccurrences(of: "\n", with: " "))"
                )
            }
        }
    }

    /// Walks the seven steps on the shared schedule from `acceptedAt`. Being
    /// clock-based, it lands on the right step after a pause or relaunch.
    private func beginStageSequence() {
        stageTask?.cancel()
        let acceptedAt = self.acceptedAt ?? Date()
        stageTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                let now = Date()
                let stage = SkinAnalysisPresentationStage.scheduled(at: now, acceptedAt: acceptedAt)
                guard let self else { return }
                switch self.phase {
                case .preparing, .uploading, .processing:
                    self.phase = .processing(stage)
                case .capture, .paused, .completed, .failed:
                    break
                }
                self.liveActivity?.setStep(stage.rawValue)
                guard stage != .finalising else { return }

                let stepEnd = SkinLabsLiveActivityAttributes(startedAt: acceptedAt)
                    .interval(forStep: stage.rawValue).upperBound
                let wait = max(stepEnd.timeIntervalSince(now), 0.25)
                do {
                    try await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
                } catch {
                    return
                }
            }
        }
    }

    private func finish(with scan: SavedSkinScan) {
        stageTask?.cancel()
        stageTask = nil
        resetLongWaitWarning()
        let isWatching = isPresented && !isInBackground
        if isWatching {
            notifier?.cancelEstimated()
        } else {
            notifier?.postReady()
        }
        liveActivity?.finish(
            succeeded: true,
            alertUser: isInBackground && !SkinLabsCompletionNotifier.isAuthorized
        )
        endBackgroundTask()
        NotificationCenter.default.post(name: .aiscendSkinAnalysisCompleted, object: scan)
        acceptedAt = nil
        phase = .completed(scan)
        ReviewMoments.shared.celebrate(.skinLabsScan)
        // If the flow is closed the dashboard also picks the scan up from the
        // completion post; the report waits here, unseen, so the "ready"
        // notification (or the next visit) opens straight onto it.
        rememberForResume(unseenScanID: scan.scanID)
        if isPresented {
            AIscendHaptics.success()
        }
    }

    private func fail(with error: Error) {
        stageTask?.cancel()
        stageTask = nil
        endBackgroundTask()
        if hasAcceptedAnalysis, Self.canResumePendingAnalysis(after: error) {
            // The server job is still running; the scheduled "should be ready"
            // notification and the Live Activity remain the way back in.
            SkinAnalysisDiagnostics.warning(
                "ui_polling_paused",
                "reason=\(String(describing: error)) pending_analysis_preserved=true"
            )
            phase = .paused
            return
        }
        if hasAcceptedAnalysis {
            liveActivity?.finish(
                succeeded: false,
                alertUser: isInBackground && !SkinLabsCompletionNotifier.isAuthorized
            )
        }
        if Self.requiresNewSubmission(after: error) {
            hasAcceptedAnalysis = false
        }
        resetLongWaitWarning()
        if isInBackground || !isPresented {
            notifier?.postFailed()
        } else {
            notifier?.cancelEstimated()
        }
        let message = (error as? LocalizedError)?.errorDescription
            ?? "Skin analysis could not be completed. Check your connection and try again."
        SkinAnalysisDiagnostics.error("ui_failure_presented", error: error, details: "message=\(message)")
        // No server job left to collect, so there is nothing to reopen.
        forgetResume()
        failureSuggestsRetake = Self.suggestsRetake(after: error)
        phase = .failed(message: message)
        AIscendHaptics.error()
    }

    /// Records this analysis so a relaunch, or the "report ready" notification,
    /// reopens the flow where it is. Only the shared app instance touches disk.
    private func rememberForResume(unseenScanID: String? = nil) {
        guard notifier != nil else { return }
        let userID = Self.currentUserID
        var state = ScanFlowResumeStore.skinLabsState(for: userID) ?? SkinLabsResumeState(isOnScreen: false)
        state.isOnScreen = isPresented
        if let unseenScanID {
            state.unseenScanID = unseenScanID
        } else if phase.isWorking {
            state.unseenScanID = nil
        }
        ScanFlowResumeStore.saveSkinLabs(state, userID: userID)
    }

    private func forgetResume() {
        guard notifier != nil else { return }
        ScanFlowResumeStore.clearSkinLabs()
    }

    /// A report that finished after iOS closed the app (or while the flow was
    /// closed) and hasn't been opened yet.
    private func unseenFinishedScan() async -> SavedSkinScan? {
        guard notifier != nil,
              let scanID = ScanFlowResumeStore.skinLabsState(for: Self.currentUserID)?.unseenScanID
        else { return nil }
        return try? await FirestoreSkinScanRepository().fetchScan(id: scanID)
    }

    private func showUnseen(_ scan: SavedSkinScan) {
        stageTask?.cancel()
        stageTask = nil
        resetLongWaitWarning()
        hasAcceptedAnalysis = false
        acceptedAt = nil
        phase = .completed(scan)
    }

    private static var currentUserID: String? {
        Auth.auth().currentUser?.uid
    }

    private func pauseActiveWork() {
        guard phase.isWorking else {
            endBackgroundTask()
            return
        }
        cancelActiveTask()
        stageTask?.cancel()
        stageTask = nil
        endBackgroundTask()
        phase = hasAcceptedAnalysis ? .paused : .capture
    }

    private func cancelActiveTask() {
        activeTaskID = nil
        analysisTask?.cancel()
        analysisTask = nil
    }

    private func clearTask(ifCurrent taskID: UUID) {
        guard activeTaskID == taskID else { return }
        activeTaskID = nil
        analysisTask = nil
    }

    private func observeAppLifecycle() {
        let center = NotificationCenter.default
        // Observed here rather than in the view so a closed flow still reacts.
        // The shared instance lives for the whole process, so these are never removed.
        center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.enterBackground() }
        }
        center.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.enterForeground() }
        }
    }

    private func beginBackgroundTaskIfNeeded() {
        guard backgroundTaskID == .invalid else { return }
        backgroundTaskID = UIApplication.shared.beginBackgroundTask(
            withName: "Finish Skin Labs analysis"
        ) { [weak self] in
            // Runs on the main thread and must end the task before returning,
            // or iOS terminates the app.
            MainActor.assumeIsolated {
                guard let self else { return }
                self.handleBackgroundTimeExpired()
                self.endBackgroundTask()
            }
        }
    }

    private func endBackgroundTask() {
        guard backgroundTaskID != .invalid else { return }
        let taskID = backgroundTaskID
        backgroundTaskID = .invalid
        UIApplication.shared.endBackgroundTask(taskID)
    }

    private static func requiresNewSubmission(after error: Error) -> Bool {
        (error as? SkinAnalysisAPIError)?.requiresNewSubmission == true
    }

    /// Failures where the model couldn't read the face. Connection, quota and
    /// sign-in problems keep their own message, since a new photo won't fix them.
    private static func suggestsRetake(after error: Error) -> Bool {
        guard let error = error as? SkinAnalysisAPIError else { return true }
        return switch error {
        case .faceValidation, .unsupportedImage, .invalidImageDimensions, .imageTooLarge,
             .sourceImageChanged, .invalidResponse:
            true
        case .analysisFailed(let code, _):
            code != "PREMIUM_REQUIRED"
        case .invalidEndpoint, .invalidImagePath, .invalidIdempotencyKey, .notAuthenticated,
             .imageNotFound, .imageOwnershipMismatch, .weeklyLimitReached, .rateLimited,
             .serviceUnavailable, .timedOut, .transport:
            false
        }
    }

    private static func canResumePendingAnalysis(after error: Error) -> Bool {
        guard let error = error as? SkinAnalysisAPIError else { return false }
        return switch error {
        case .timedOut, .transport, .serviceUnavailable, .rateLimited:
            true
        default:
            false
        }
    }
}

struct SkinAnalysisFlowView: View {
    @ObservedObject private var viewModel: SkinAnalysisFlowViewModel
    @State private var isShowingAIConsent = false
    @State private var isRecordingAIConsent = false
    @State private var showingNotificationPrompt = false

    let onOpenRoutine: () -> Void
    let onDismiss: () -> Void

    /// Uses the app-wide analysis by default so closing this screen never
    /// stops a running job.
    init(
        viewModel: SkinAnalysisFlowViewModel? = nil,
        onOpenRoutine: @escaping () -> Void = {},
        onDismiss: @escaping () -> Void
    ) {
        // Resolved here, not as a default argument: defaults run off the main actor in Swift 5 mode.
        self._viewModel = ObservedObject(wrappedValue: viewModel ?? .shared)
        self.onOpenRoutine = onOpenRoutine
        self.onDismiss = onDismiss
    }

    var body: some View {
        phaseContent
            .scanNotificationPrompt(
                .skinLabs,
                isPresented: $showingNotificationPrompt,
                onFinished: { Task { await SkinLabsCompletionNotifier.refreshAuthorization() } }
            )
            .preferredColorScheme(.dark)
            .task {
                viewModel.resumeIfNeeded()
                // Opened from face scan results: start with that scan's front photo.
                if let photo = await SkinLabsFaceScanHandoff.takeRequestedPhoto() {
                    viewModel.selectFaceScanPhoto(image: photo.image, data: photo.data)
                }
            }
            .onAppear { viewModel.viewDidAppear() }
            .onDisappear { viewModel.viewDidDisappear() }
            // Skin photos go to AIscend's backend; ask before the first upload.
            .fullScreenCover(isPresented: $isShowingAIConsent) {
                ScanFaceDataConsentView(
                    isWorking: isRecordingAIConsent,
                    onAgree: {
                        isRecordingAIConsent = true
                        Task {
                            await ScanFaceDataConsentStore.recordConsent(for: nil)
                            isRecordingAIConsent = false
                            isShowingAIConsent = false
                            startAnalysis()
                        }
                    },
                    onCancel: { isShowingAIConsent = false }
                )
            }
    }

    @ViewBuilder
    private var phaseContent: some View {
        switch viewModel.phase {
        case .capture:
            captureScreen

        case .preparing:
            SkinAnalysisProcessingScreen(
                headline: "Preparing your photo",
                detail: "Checking your image before the secure upload begins.",
                selectedImage: viewModel.selectedImage,
                facePresentation: viewModel.localFacePresentation,
                regionAnchors: viewModel.localRegionAnchors,
                currentStage: nil,
                canLeaveApp: false,
                isPaused: false,
                showsLongWaitWarning: false,
                expectedCompletion: nil,
                onResume: viewModel.resumeAfterPause,
                onClose: closeProcessing
            )

        case .uploading:
            SkinAnalysisProcessingScreen(
                headline: "Uploading securely",
                detail: "Your image is being sent to your private storage path. Keep AIscend open for this short step.",
                selectedImage: viewModel.selectedImage,
                facePresentation: viewModel.localFacePresentation,
                regionAnchors: viewModel.localRegionAnchors,
                currentStage: .uploaded,
                canLeaveApp: false,
                isPaused: false,
                showsLongWaitWarning: false,
                expectedCompletion: nil,
                onResume: viewModel.resumeAfterPause,
                onClose: closeProcessing
            )

        case .processing(let stage):
            SkinAnalysisProcessingScreen(
                headline: "Your Skin Labs report is cooking",
                detail: stage.detail,
                selectedImage: viewModel.selectedImage,
                facePresentation: viewModel.localFacePresentation,
                regionAnchors: viewModel.localRegionAnchors,
                currentStage: stage,
                canLeaveApp: true,
                isPaused: false,
                showsLongWaitWarning: viewModel.isTakingLongerThanExpected,
                expectedCompletion: viewModel.expectedCompletion,
                onResume: viewModel.resumeAfterPause,
                onClose: closeProcessing
            )

        case .paused:
            SkinAnalysisProcessingScreen(
                headline: "Your analysis is still working",
                detail: "The secure server job continued while you were away. Reconnect to collect its latest status.",
                selectedImage: viewModel.selectedImage,
                facePresentation: viewModel.localFacePresentation,
                regionAnchors: viewModel.localRegionAnchors,
                currentStage: nil,
                canLeaveApp: true,
                isPaused: true,
                showsLongWaitWarning: viewModel.isTakingLongerThanExpected,
                expectedCompletion: nil,
                onResume: viewModel.resumeAfterPause,
                onClose: onDismiss
            )

        case .failed(let message):
            if viewModel.failureSuggestsRetake {
                SkinAnalysisRetakePhotoPopup(
                    selectedImage: viewModel.selectedImage,
                    onRetake: viewModel.chooseAnotherPhoto,
                    onTryAgain: viewModel.retry,
                    onClose: onDismiss
                )
            } else {
                SkinAnalysisFailureScreen(
                    message: message,
                    selectedImage: viewModel.selectedImage,
                    onRetry: viewModel.retry,
                    onChooseAnother: viewModel.chooseAnotherPhoto,
                    onClose: onDismiss
                )
            }

        case .completed(let scan):
            SkinAnalysisCompletedScreen(
                scan: scan,
                initialFacePresentation: viewModel.localFacePresentation,
                onRunAgain: viewModel.chooseAnotherPhoto,
                onOpenRoutine: onOpenRoutine,
                onDismiss: onDismiss
            )
        }
    }

    private var captureScreen: some View {
        ScanCapturePageView(
            title: "Choose a clear skin photo",
            subtitle: "Face the camera directly in natural, even light. Keep your full face visible and avoid sunglasses, heavy obstructions, beauty filters, and edited photos.",
            image: viewModel.selectedImage,
            symbol: "face.smiling",
            guide: .front,
            buttonTitle: viewModel.selectedImage == nil ? "Choose Photo" : "Choose Another",
            stepTitle: viewModel.selectedImage == nil
                ? "Photo needed"
                : (viewModel.isUsingFaceScanPhoto ? "Using your face scan photo" : "Ready to analyse"),
            flowTitle: "Skin Analysis",
            showsSideProfileStep: false,
            cropsPhotoToPortrait: true,
            validatesFaceOnImport: true,
            fitsPhotoInFrame: false,
            onBack: nil,
            onClose: onDismiss,
            onPickImage: { image, data in viewModel.select(image: image, data: data) },
            onContinue: captureContinueAction,
            continueTitle: "Use This Photo",
            footnote: "Skin Labs takes about 4 minutes. Keep AIscend open for the secure upload; once analysis begins you can leave, and we'll notify you when your report is ready."
        )
    }

    private var captureContinueAction: (() -> Void)? {
        guard viewModel.selectedImageData != nil else { return nil }
        return {
            if ScanFaceDataConsentStore.hasValidConsent(for: nil) {
                startAnalysis()
            } else {
                isShowingAIConsent = true
            }
        }
    }

    private func startAnalysis() {
        viewModel.beginAnalysis()
        // Ask on every analysis until notifications are on, so the "report
        // ready" alert can reach them after they leave. The analysis doesn't
        // wait on the answer.
        Task { @MainActor in
            await SkinLabsCompletionNotifier.refreshAuthorization()
            if await ScanNotificationPromptPolicy.shouldPrompt() {
                showingNotificationPrompt = true
            }
        }
    }

    /// The analysis keeps running after the screen closes; its result arrives
    /// on the Skin Labs dashboard and as a notification.
    private func closeProcessing() {
        onDismiss()
    }
}

private struct SkinAnalysisProcessingScreen: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let headline: String
    let detail: String
    let selectedImage: UIImage?
    let facePresentation: ProcessedFacePresentation?
    let regionAnchors: [SkinFaceRegionAnchor]
    let currentStage: SkinAnalysisPresentationStage?
    let canLeaveApp: Bool
    let isPaused: Bool
    let showsLongWaitWarning: Bool
    let expectedCompletion: Date?
    let onResume: () -> Void
    let onClose: () -> Void

    var body: some View {
        ZStack {
            AIscendBackdrop()
            DashboardAmbientLayer()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    HStack {
                        AIscendBadge(title: "Skin intelligence", symbol: "scope", style: .accent)
                        Spacer()
                        Button(action: onClose) {
                            Image(systemName: "xmark")
                                .font(.system(size: 15, weight: .bold))
                                .frame(width: 44, height: 44)
                                .background(Circle().fill(AIscendTheme.Colors.surfaceGlass))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Close skin analysis")
                    }

                    SkinAnalysisScannerVisual(
                        selectedImage: selectedImage,
                        facePresentation: facePresentation,
                        regionAnchors: regionAnchors,
                        currentStage: currentStage,
                        isPaused: isPaused
                    )

                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                        HStack(spacing: AIscendTheme.Spacing.small) {
                            Label(
                                showsLongWaitWarning ? "TAKING LONGER" : "SECURE ANALYSIS",
                                systemImage: showsLongWaitWarning ? "clock.badge.exclamationmark" : "lock.shield.fill"
                            )
                                .font(.system(size: 11, weight: .black, design: .rounded))
                                .tracking(1.1)
                                .foregroundStyle(showsLongWaitWarning ? AIscendTheme.Colors.warning : AIscendTheme.Colors.accentGlow)

                            Spacer()

                            Text(isPaused ? "Ready to reconnect" : "Working securely")
                                .aiscendTextStyle(.caption, color: isPaused ? AIscendTheme.Colors.warning : AIscendTheme.Colors.success)
                        }

                        Text(headline).aiscendTextStyle(.screenTitle)
                        Text(detail)
                            .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)

                        SwiftUI.ProgressView(value: progressEstimate)
                            .tint(AIscendTheme.Colors.accentGlow)
                            .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: progressEstimate)
                            .accessibilityLabel("Estimated analysis progress")
                            .accessibilityValue("Stage \(stageNumber) of \(SkinAnalysisPresentationStage.allCases.count)")

                        HStack {
                            Text("Step \(stageNumber) of \(SkinAnalysisPresentationStage.allCases.count)")
                            Spacer()
                            etaLabel
                        }
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                    }

                    SkinAnalysisBackgroundStatusCard(canLeave: canLeaveApp, isPaused: isPaused)

                    if showsLongWaitWarning {
                        DashboardGlassCard(tone: .standard) {
                            Label(
                                "This is taking longer than usual, but your analysis is still running securely. You can leave AIscend and return later.",
                                systemImage: "clock.badge.exclamationmark"
                            )
                            .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.warning)
                            .fixedSize(horizontal: false, vertical: true)
                        }
                        .accessibilityElement(children: .combine)
                    }

                    DashboardGlassCard(tone: .standard) {
                        VStack(spacing: 0) {
                            ForEach(SkinAnalysisPresentationStage.allCases, id: \.rawValue) { stage in
                                SkinAnalysisStageRow(stage: stage, currentStage: currentStage)
                                if stage != .finalising { Divider().overlay(AIscendTheme.Colors.borderSubtle) }
                            }
                        }
                    }

                    Label("The stages shown are estimates because timing varies with the image and current service load.", systemImage: "info.circle.fill")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                        .fixedSize(horizontal: false, vertical: true)

                    if isPaused {
                        Button(action: onResume) {
                            AIscendButtonLabel(title: "Resume Analysis", leadingSymbol: "play.fill", trailingSymbol: "arrow.right")
                        }
                        .buttonStyle(AIscendButtonStyle(variant: .primary))
                    }
                }
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, AIscendTheme.Spacing.large)
                .padding(.bottom, AIscendTheme.Spacing.xxLarge)
            }
        }
    }

    private var progressEstimate: Double {
        if isPaused { return currentStage?.progressEstimate ?? 0.08 }
        return currentStage?.progressEstimate ?? 0.04
    }

    @ViewBuilder
    private var etaLabel: some View {
        if let expectedCompletion, expectedCompletion > .now, !showsLongWaitWarning {
            HStack(spacing: 4) {
                Text("ETA")
                Text(timerInterval: Date.now...expectedCompletion, countsDown: true)
                    .monospacedDigit()
            }
            .accessibilityElement(children: .combine)
        } else if expectedCompletion != nil {
            Text("Almost done")
        } else {
            Text("About 4 min total")
        }
    }

    private var stageNumber: Int {
        (currentStage?.rawValue ?? 0) + 1
    }
}

private struct SkinAnalysisBackgroundStatusCard: View {
    let canLeave: Bool
    let isPaused: Bool

    var body: some View {
        DashboardGlassCard(tone: canLeave ? .hero : .standard) {
            HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                Image(systemName: canLeave ? "rectangle.portrait.and.arrow.right" : "lock.shield.fill")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(canLeave ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.textSecondary)
                    .frame(width: 34, height: 34)
                    .background(
                        Circle().fill(
                            (canLeave ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.textSecondary)
                                .opacity(0.12)
                        )
                    )

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                    Text(canLeave ? (isPaused ? "Safe while you were away" : "You can leave AIscend") : "Keep AIscend open for upload")
                        .aiscendTextStyle(.cardTitle)
                    Text(canLeave
                         ? "The analysis keeps running securely. Close this screen or switch apps — we'll notify you and show your progress on the Lock Screen when it's ready."
                         : "Once the secure submission finishes, you can switch apps without losing the analysis.")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct SkinAnalysisScannerVisual: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let selectedImage: UIImage?
    let facePresentation: ProcessedFacePresentation?
    let regionAnchors: [SkinFaceRegionAnchor]
    let currentStage: SkinAnalysisPresentationStage?
    let isPaused: Bool

    private var presentedImage: UIImage? {
        facePresentation.map { UIImage(cgImage: $0.displayImage) } ?? selectedImage
    }

    var body: some View {
        Group {
            if reduceMotion {
                scanner(at: 0)
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                    scanner(at: timeline.date.timeIntervalSinceReferenceDate)
                }
            }
        }
        .aspectRatio(3.0 / 4.0, contentMode: .fit)
        .frame(maxWidth: 360)
        .frame(maxWidth: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(AIscendTheme.Colors.accentGlow.opacity(0.34), lineWidth: 1)
        }
        .shadow(color: AIscendTheme.Colors.accentPrimary.opacity(0.20), radius: 24, y: 12)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isPaused ? "Skin analysis ready to reconnect" : "Skin analysis in progress")
    }

    private func scanner(at time: TimeInterval) -> some View {
        GeometryReader { geometry in
            let animationTime = time.truncatingRemainder(dividingBy: 60)
            let pulse = reduceMotion || isPaused ? 0.5 : (sin(animationTime * 1.7) + 1) / 2
            let scanPosition = reduceMotion || isPaused ? 0.5 : (sin(animationTime * 0.9) + 1) / 2

            ZStack {
                if let presentedImage {
                    Image(uiImage: presentedImage)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geometry.size.width, height: geometry.size.height)
                        .clipped()
                } else {
                    AIscendTheme.Colors.surfaceMuted
                }

                LinearGradient(
                    colors: [Color.black.opacity(0.22), AIscendTheme.Colors.appBackground.opacity(0.76)],
                    startPoint: .top,
                    endPoint: .bottom
                )

                Circle()
                    .stroke(AIscendTheme.Colors.accentGlow.opacity(0.18), lineWidth: 22)
                    .frame(width: 176, height: 176)
                    .scaleEffect(0.96 + pulse * 0.05)

                Circle()
                    .trim(from: 0.06, to: 0.72)
                    .stroke(
                        AngularGradient(
                            colors: [.clear, AIscendTheme.Colors.accentGlow, .clear],
                            center: .center
                        ),
                        style: StrokeStyle(lineWidth: 3, lineCap: .round)
                    )
                    .frame(width: 190, height: 190)
                    .rotationEffect(.degrees(reduceMotion || isPaused ? -35 : animationTime * 24))

                Image(systemName: isPaused ? "arrow.clockwise.circle.fill" : (currentStage?.symbol ?? "face.dashed"))
                    .font(.system(size: 48, weight: .medium))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    .contentTransition(.symbolEffect(.replace))

                if let presentedImage {
                    ForEach(regionAnchors.filter(\.isReliable)) { anchor in
                        if let point = SkinNormalizedCoordinateMapper.point(
                            for: anchor,
                            imageSize: presentedImage.size,
                            containerSize: geometry.size,
                            mode: .aspectFill
                        ) {
                            Circle()
                                .fill(AIscendTheme.Colors.accentGlow)
                                .frame(width: 9, height: 9)
                                .overlay(Circle().stroke(Color.white.opacity(0.9), lineWidth: 1.5))
                                .shadow(color: AIscendTheme.Colors.accentGlow, radius: 5)
                                .position(point)
                        }
                    }
                }

                if !isPaused {
                    Rectangle()
                        .fill(
                            LinearGradient(
                                colors: [.clear, AIscendTheme.Colors.accentGlow.opacity(0.85), .clear],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(height: 2)
                        .shadow(color: AIscendTheme.Colors.accentGlow, radius: 8)
                        .position(
                            x: geometry.size.width / 2,
                            y: 26 + ((geometry.size.height - 52) * scanPosition)
                        )
                }

                VStack {
                    Spacer()
                    HStack {
                        Label(currentStage?.title ?? "Securing image", systemImage: "waveform.path.ecg")
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundStyle(Color.white.opacity(0.88))
                        Spacer()
                        Text(isPaused ? "RECONNECT" : (regionAnchors.isEmpty ? "LIVE" : "MAPPED"))
                            .font(.system(size: 10, weight: .black, design: .rounded))
                            .tracking(1.1)
                            .foregroundStyle(isPaused ? AIscendTheme.Colors.warning : AIscendTheme.Colors.success)
                    }
                    .padding(AIscendTheme.Spacing.medium)
                    .background(.ultraThinMaterial)
                }
            }
        }
    }
}

private struct SkinAnalysisStageRow: View {
    let stage: SkinAnalysisPresentationStage
    let currentStage: SkinAnalysisPresentationStage?

    private var isComplete: Bool { (currentStage?.rawValue ?? -1) > stage.rawValue }
    private var isCurrent: Bool { currentStage == stage }

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            Image(systemName: isComplete ? "checkmark.circle.fill" : stage.symbol)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(isComplete ? AIscendTheme.Colors.success : (isCurrent ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.textMuted))
                .frame(width: 28)
            Text(stage.title)
                .aiscendTextStyle(.secondaryBody, color: isCurrent ? AIscendTheme.Colors.textPrimary : AIscendTheme.Colors.textSecondary)
            Spacer()
            if isCurrent {
                Text("Current").aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentGlow)
            }
        }
        .frame(minHeight: 52)
        .accessibilityElement(children: .combine)
    }
}

/// Shown when the skin model couldn't read the photo: asks for a retake in
/// clearer light instead of surfacing the raw error.
private struct SkinAnalysisRetakePhotoPopup: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let selectedImage: UIImage?
    let onRetake: () -> Void
    let onTryAgain: () -> Void
    let onClose: () -> Void

    @State private var isVisible = false
    @State private var glowPhase = false

    private let tips: [(symbol: String, title: String)] = [
        ("arrow.up.and.down.and.arrow.left.and.right", "Step back"),
        ("sun.max.fill", "Clear light"),
        ("face.smiling", "Face forward")
    ]

    var body: some View {
        ZStack {
            AIscendBackdrop()
            DashboardAmbientLayer()

            if let selectedImage {
                Image(uiImage: selectedImage)
                    .resizable()
                    .scaledToFill()
                    .blur(radius: 40)
                    .opacity(0.35)
                    .ignoresSafeArea()
            }

            Color.black.opacity(0.45).ignoresSafeArea()

            card
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .scaleEffect(isVisible ? 1 : 0.92)
                .opacity(isVisible ? 1 : 0)
        }
        .onAppear {
            withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.5, dampingFraction: 0.8)) {
                isVisible = true
            }
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.8).repeatForever(autoreverses: true)) {
                glowPhase = true
            }
        }
        .accessibilityIdentifier("skin-labs-retake-popup")
    }

    private var card: some View {
        VStack(spacing: AIscendTheme.Spacing.large) {
            HStack {
                Spacer()
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Color.white.opacity(0.08)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close Skin Labs")
            }
            .padding(.bottom, -AIscendTheme.Spacing.medium)

            photo

            VStack(spacing: AIscendTheme.Spacing.small) {
                Text("Let's get a clearer look")
                    .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)
                    .multilineTextAlignment(.center)

                Text("Our skin models are trained on a different facial model. Try stepping back a little and finding clearer, more even lighting.")
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: AIscendTheme.Spacing.small) {
                ForEach(tips, id: \.title) { tip in
                    VStack(spacing: 6) {
                        Image(systemName: tip.symbol)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(AIscendTheme.Colors.accentGlow)
                        Text(tip.title)
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, AIscendTheme.Spacing.small)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(AIscendTheme.Colors.accentGlow.opacity(0.08))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(AIscendTheme.Colors.accentGlow.opacity(0.18), lineWidth: 1)
                    )
                }
            }
            .accessibilityElement(children: .combine)

            VStack(spacing: AIscendTheme.Spacing.small) {
                Button(action: onRetake) {
                    AIscendButtonLabel(title: "Retake Photo", leadingSymbol: "camera.fill", trailingSymbol: "arrow.right")
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
                .accessibilityIdentifier("skin-labs-retake-photo")

                Button(action: onTryAgain) {
                    Text("Try this photo again")
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textMuted)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(AIscendTheme.Spacing.large)
        .frame(maxWidth: 440)
        .background {
            ZStack {
                RoundedRectangle(cornerRadius: 32, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .opacity(0.5)
                RoundedRectangle(cornerRadius: 32, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.07),
                                AIscendTheme.Colors.accentPrimary.opacity(0.10),
                                Color(hex: "080B12").opacity(0.92)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: 32, style: .continuous)
                .stroke(
                    LinearGradient(
                        colors: [Color.white.opacity(0.18), AIscendTheme.Colors.accentGlow.opacity(0.30), Color.white.opacity(0.06)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        )
        .shadow(color: AIscendTheme.Colors.accentPrimary.opacity(0.25), radius: 40, y: 18)
    }

    private var photo: some View {
        ZStack {
            Circle()
                .fill(AIscendTheme.Colors.accentGlow.opacity(glowPhase ? 0.30 : 0.14))
                .frame(width: 150, height: 150)
                .blur(radius: 26)

            Group {
                if let selectedImage {
                    Image(uiImage: selectedImage)
                        .resizable()
                        .scaledToFill()
                } else {
                    Image(systemName: "face.dashed")
                        .font(.system(size: 44, weight: .light))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color.white.opacity(0.05))
                }
            }
            .frame(width: 112, height: 112)
            .clipShape(Circle())
            .overlay(
                Circle()
                    .stroke(
                        AngularGradient(
                            colors: [AIscendTheme.Colors.accentGlow, Color(hex: "E858FF"), AIscendTheme.Colors.accentGlow.opacity(0.2), AIscendTheme.Colors.accentGlow],
                            center: .center
                        ),
                        lineWidth: 3
                    )
            )

            Image(systemName: "sun.max.fill")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(Color(hex: "FFD66B"))
                .frame(width: 34, height: 34)
                .background(Circle().fill(Color(hex: "10141D")))
                .overlay(Circle().stroke(Color.white.opacity(0.14), lineWidth: 1))
                .offset(x: 42, y: 42)
        }
        .frame(height: 140)
        .accessibilityHidden(true)
    }
}

private struct SkinAnalysisFailureScreen: View {
    let message: String
    let selectedImage: UIImage?
    let onRetry: () -> Void
    let onChooseAnother: () -> Void
    let onClose: () -> Void

    var body: some View {
        ZStack {
            AIscendBackdrop()
            DashboardAmbientLayer()
            VStack(spacing: AIscendTheme.Spacing.large) {
                HStack {
                    Spacer()
                    Button("Close", action: onClose).buttonStyle(.plain)
                }
                if let selectedImage {
                    Image(uiImage: selectedImage)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 132, height: 176)
                        .clipped()
                        .clipShape(RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous))
                        .accessibilityLabel("Selected skin analysis photo")
                }
                AIscendLabStatusCard(
                    title: "Analysis could not finish",
                    detail: message,
                    symbol: "exclamationmark.triangle.fill",
                    accent: .dawn,
                    actionTitle: "Try Again",
                    action: onRetry
                )
                Button(action: onChooseAnother) {
                    AIscendButtonLabel(title: "Choose Another Photo", leadingSymbol: "photo.on.rectangle", trailingSymbol: "arrow.right")
                }
                .buttonStyle(AIscendButtonStyle(variant: .secondary))
                Spacer()
            }
            .frame(maxWidth: 560)
            .padding(AIscendTheme.Spacing.screenInset)
        }
    }
}

private struct SkinAnalysisCompletedScreen: View {
    @StateObject private var resultViewModel: SkinScanResultViewModel
    @State private var selectedRegion: FaceSkinRegion?

    let onRunAgain: () -> Void
    let onOpenRoutine: () -> Void
    let onDismiss: () -> Void

    init(
        scan: SavedSkinScan,
        initialFacePresentation: ProcessedFacePresentation? = nil,
        onRunAgain: @escaping () -> Void,
        onOpenRoutine: @escaping () -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self._resultViewModel = StateObject(
            wrappedValue: SkinScanResultViewModel(
                scan: scan,
                initialFacePresentation: initialFacePresentation
            )
        )
        self.onRunAgain = onRunAgain
        self.onOpenRoutine = onOpenRoutine
        self.onDismiss = onDismiss
    }

    var body: some View {
        NavigationStack {
            SkinLabsResultContent(
                scan: resultViewModel.scan,
                previousScan: resultViewModel.previousScan,
                comparison: resultViewModel.comparison,
                comparisonState: resultViewModel.comparisonState,
                saveState: resultViewModel.saveState,
                actualAge: nil,
                facePresentation: resultViewModel.facePresentation,
                regionAnchors: resultViewModel.regionAnchors,
                visionState: resultViewModel.visionProcessingState,
                selectedRegion: $selectedRegion,
                userID: nil,
                isPastScan: false,
                onRetrySave: { Task { await resultViewModel.retrySave() } },
                onStartScan: onRunAgain,
                onOpenHistory: onDismiss,
                onOpenComparison: {},
                onOpenRoutine: onOpenRoutine,
                onImageState: { resultViewModel.setImageState($0, improved: false) },
                onPreviewState: { resultViewModel.setImageState($0, improved: true) }
            )
            .navigationTitle("Skin Analysis")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Close", action: onDismiss)
                }
            }
        }
        .task { await resultViewModel.prepareAndSave() }
    }
}

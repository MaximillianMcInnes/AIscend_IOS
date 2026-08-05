import Foundation
import Observation
import UIKit

#if canImport(FirebaseAuth)
import FirebaseAuth
#endif

@MainActor
@Observable
final class RatingsPhotoManagerViewModel {
    var profile: RatingsPhotoProfile?
    var preparedImage: RatingsPreparedImage?
    var validationResult: RatingsPhotoValidationResult?
    var selectedSource: RatingsPhotoSource?
    var dailyPhotoChoices: [RatingsExistingPhotoChoice] = []
    var scanPhotoChoices: [RatingsExistingPhotoChoice] = []
    var isLoadingProfile = false
    var isLoadingSources = false
    var isValidating = false
    var isActivating = false
    var activationProgress = 0.0
    var errorMessage: String?
    var canRetryLastAction = false
    var activationCompleted = false

    private let service: any RatingsPhotoServiceProtocol
    private let scanRepository: any ScanResultsRepositoryProtocol
    private let dailyPhotoStore: DailyPhotoStore
    private var validationTask: Task<Void, Never>?

    init(
        service: any RatingsPhotoServiceProtocol = RatingsPhotoFirebaseService(),
        scanRepository: any ScanResultsRepositoryProtocol = ScanResultsRepository()
    ) {
        self.service = service
        self.scanRepository = scanRepository
        self.dailyPhotoStore = DailyPhotoStore()
        #if canImport(FirebaseAuth)
        self.dailyPhotoStore.applyAuthenticatedUserID(Auth.auth().currentUser?.uid)
        #endif
    }

    var currentValidationStatus: RatingsPhotoValidationStatus {
        profile?.validationStatus ?? .notChecked
    }

    var pendingValidationStatus: RatingsPhotoValidationStatus {
        if isValidating { return .checking }
        guard let validationResult else { return .notChecked }
        return validationResult.isValid ? .valid : .rejected
    }

    var canChoosePhoto: Bool {
        guard !isLoadingProfile, !isActivating else { return false }
        return profile?.canChangePhoto() ?? false
    }

    var canActivate: Bool {
        validationResult?.isValid == true
            && profile?.canChangePhoto() == true
            && !isActivating
            && !isValidating
    }

    func load() async {
        guard !isLoadingProfile else { return }
        isLoadingProfile = true
        errorMessage = nil
        canRetryLastAction = false
        defer { isLoadingProfile = false }
        do {
            profile = try await service.loadProfile()
            await loadExistingSources()
        } catch is CancellationError {
            return
        } catch {
            setError(error, retryable: true)
        }
    }

    func refreshAuthoritativeCooldown() async {
        do {
            profile = try await service.loadProfile()
        } catch {
            setError(error, retryable: true)
        }
    }

    func loadExistingSources() async {
        guard !isLoadingSources else { return }
        isLoadingSources = true
        defer { isLoadingSources = false }

        dailyPhotoChoices = dailyPhotoStore.sortedEntries().map { entry in
            RatingsExistingPhotoChoice(
                id: "daily-\(entry.id)",
                title: entry.date?.formatted(date: .abbreviated, time: .omitted) ?? entry.ymd,
                subtitle: entry.notes.isEmpty ? "Daily photo" : entry.notes,
                localURL: dailyPhotoStore.imageURL(for: entry),
                remoteURL: entry.photoUrl.flatMap(URL.init(string:)),
                storagePath: entry.storagePath
            )
        }

        let records = await scanRepository.loadPersistedArchive()
        scanPhotoChoices = records.compactMap { record in
            guard let rawValue = record.meta.frontUrl?
                .trimmingCharacters(in: .whitespacesAndNewlines),
                  !rawValue.isEmpty else { return nil }
            let source = ScanPhotoSource(rawValue: rawValue)
            let storagePath: String? = if source.localURL == nil,
                                         source.remoteURL == nil,
                                         !rawValue.hasPrefix("/") {
                rawValue
            } else {
                nil
            }
            let date = record.savedAt ?? .distantPast
            let identifier = record.meta.scanId ?? "\(date.timeIntervalSince1970)-\(rawValue.hashValue)"
            return RatingsExistingPhotoChoice(
                id: "scan-\(identifier)",
                title: date == .distantPast
                    ? "Saved face scan"
                    : date.formatted(date: .abbreviated, time: .shortened),
                subtitle: "Front scan photo",
                localURL: source.localURL,
                remoteURL: source.remoteURL,
                storagePath: storagePath
            )
        }
    }

    func select(image: UIImage, source: RatingsPhotoSource) {
        do {
            let prepared = try RatingsImagePipeline.prepare(image: image)
            beginValidation(prepared, source: source)
        } catch {
            setError(error, retryable: false)
        }
    }

    func select(data: Data?, source: RatingsPhotoSource) {
        guard let data else {
            setError(
                RatingsPhotoManagerError.sourceUnavailable("The selected photo could not be loaded."),
                retryable: false
            )
            return
        }
        do {
            let prepared = try RatingsImagePipeline.prepare(data: data)
            beginValidation(prepared, source: source)
        } catch {
            setError(error, retryable: false)
        }
    }

    func select(
        choice: RatingsExistingPhotoChoice,
        source: RatingsPhotoSource
    ) async -> Bool {
        errorMessage = nil
        do {
            let data = try await service.loadData(for: choice)
            select(data: data, source: source)
            return preparedImage != nil
        } catch {
            setError(error, retryable: true)
            return false
        }
    }

    func activate() async {
        guard let preparedImage,
              let validationResult,
              let selectedSource,
              validationResult.isValid else {
            setError(RatingsPhotoManagerError.invalidPhoto, retryable: false)
            return
        }
        guard !isActivating else { return }

        // Always refresh before activation so a stale screen cannot bypass the Firestore cooldown.
        do {
            profile = try await service.loadProfile()
            guard profile?.canChangePhoto() == true else {
                if let profile, let next = profile.nextPhotoChangeAt {
                    throw RatingsPhotoManagerError.cooldownActive(
                        nextChangeAt: next,
                        remaining: profile.remainingCooldown()
                    )
                }
                throw RatingsPhotoManagerError.activationFailed
            }
        } catch {
            setError(error, retryable: true)
            return
        }

        isActivating = true
        activationProgress = 0
        activationCompleted = false
        errorMessage = nil
        canRetryLastAction = false
        defer { isActivating = false }

        do {
            let activation = try await service.activatePhoto(
                preparedImage,
                validation: validationResult,
                source: selectedSource
            ) { [weak self] progress in
                Task { @MainActor in
                    self?.activationProgress = progress
                }
            }
            profile = activation.profile
            activationCompleted = true
            AnalyticsManager.logRaw(
                "ratings_photo_activated",
                parameters: [
                    "source": selectedSource.rawValue,
                    "quality_score": validationResult.qualityScore
                ]
            )
        } catch is CancellationError {
            return
        } catch {
            setError(error, retryable: true)
        }
    }

    func clearPendingPhoto() {
        validationTask?.cancel()
        isValidating = false
        preparedImage = nil
        validationResult = nil
        selectedSource = nil
        activationProgress = 0
        activationCompleted = false
        errorMessage = nil
        canRetryLastAction = false
    }

    func retryLastAction() {
        if preparedImage != nil, validationResult?.isValid == true {
            Task { await activate() }
        } else {
            Task { await load() }
        }
    }

    func improvementItems(
        for result: RatingsPhotoValidationResult?
    ) -> [RatingsPhotoImprovementItem] {
        guard let result else {
            return [
                item("lighting", "Lighting", "Use soft, even light from in front of you.", "sun.max.fill"),
                item("blur", "Blur", "Keep the lens clean and hold the camera steady.", "camera.metering.center.weighted"),
                item("height", "Camera height", "Place the camera close to eye level.", "arrow.up.and.down"),
                item("angle", "Face angle", "Look toward the camera without a heavy turn.", "viewfinder"),
                item("framing", "Framing", "Leave space around your full face.", "crop"),
                item("background", "Background", "Use a simple, uncluttered background.", "rectangle.dashed"),
                item("distance", "Distance", "Frame a head-and-shoulders portrait.", "arrow.left.and.right"),
                item("expression", "Expression consistency", "Use the same relaxed expression for future photos.", "face.smiling"),
                item("obstruction", "Obstruction", "Keep both eyes, nose, and mouth unobstructed.", "eye.fill")
            ]
        }

        let m = result.measurements
        let reasons = Set(result.rejectionReasons)
        return [
            RatingsPhotoImprovementItem(
                id: "lighting",
                title: "Lighting",
                detail: m.brightnessScore < 0.16
                    ? "The face is too dark. Add soft light in front of you."
                    : m.brightnessScore > 0.88
                        ? "Highlights are blown out. Step away from harsh light."
                        : "Lighting is within a usable range.",
                symbol: "sun.max.fill",
                tone: reasons.contains(.imageTooDark) || reasons.contains(.imageOverexposed) ? .improve : .good
            ),
            RatingsPhotoImprovementItem(
                id: "blur",
                title: "Blur",
                detail: reasons.contains(.imageBlurry)
                    ? "Detail is soft. Stabilise the camera and retake."
                    : "Facial detail appears sharp enough.",
                symbol: "camera.metering.center.weighted",
                tone: reasons.contains(.imageBlurry) ? .improve : .good
            ),
            RatingsPhotoImprovementItem(
                id: "height",
                title: "Camera height",
                detail: abs(m.pitch ?? 0) > 0.25
                    ? "Move the camera closer to eye height to reduce vertical tilt."
                    : "Camera height appears close to eye level.",
                symbol: "arrow.up.and.down",
                tone: abs(m.pitch ?? 0) > 0.25 ? .improve : .good
            ),
            RatingsPhotoImprovementItem(
                id: "angle",
                title: "Face angle",
                detail: reasons.contains(.faceTurnedTooFar)
                    ? "Turn toward the camera and keep your head level."
                    : "Face angle is suitable for consistent comparisons.",
                symbol: "viewfinder",
                tone: reasons.contains(.faceTurnedTooFar) ? .improve : .good
            ),
            RatingsPhotoImprovementItem(
                id: "framing",
                title: "Framing",
                detail: reasons.contains(.facePartiallyOutsideFrame)
                    ? "Reframe so forehead, chin, and both cheeks are inside the image."
                    : "The detected face is inside the frame.",
                symbol: "crop",
                tone: reasons.contains(.facePartiallyOutsideFrame) ? .improve : .good
            ),
            RatingsPhotoImprovementItem(
                id: "background",
                title: "Background",
                detail: "Local checks cannot fully grade a background. Prefer a plain, evenly lit surface without other people.",
                symbol: "rectangle.dashed",
                tone: .guidance
            ),
            RatingsPhotoImprovementItem(
                id: "distance",
                title: "Distance from camera",
                detail: reasons.contains(.faceTooSmall)
                    ? "Move closer."
                    : reasons.contains(.faceTooClose)
                        ? "Move farther away."
                        : "Distance is suitable for a portrait.",
                symbol: "arrow.left.and.right",
                tone: reasons.contains(.faceTooSmall) || reasons.contains(.faceTooClose) ? .improve : .good
            ),
            RatingsPhotoImprovementItem(
                id: "expression",
                title: "Expression consistency",
                detail: "Use a relaxed, natural expression and repeat it in future weekly photos.",
                symbol: "face.smiling",
                tone: .guidance
            ),
            RatingsPhotoImprovementItem(
                id: "obstruction",
                title: "Obstruction",
                detail: reasons.contains(.eyesNotVisible)
                    ? "Both eyes were not clearly detected. Remove hair, glasses glare, or other obstructions."
                    : "Both eyes and central facial features were detected.",
                symbol: "eye.fill",
                tone: reasons.contains(.eyesNotVisible) ? .improve : .good
            )
        ]
    }

    private func beginValidation(
        _ prepared: RatingsPreparedImage,
        source: RatingsPhotoSource
    ) {
        validationTask?.cancel()
        preparedImage = prepared
        selectedSource = source
        validationResult = nil
        isValidating = true
        activationCompleted = false
        errorMessage = nil
        canRetryLastAction = false
        let activeHash = profile?.activePhotoContentHash

        validationTask = Task {
            do {
                let result = try await Task.detached(priority: .userInitiated) {
                    try RatingsPhotoValidator.validate(
                        prepared,
                        activeContentHash: activeHash
                    )
                }.value
                guard !Task.isCancelled else { return }
                validationResult = result
                AnalyticsManager.logRaw(
                    "ratings_photo_validated",
                    parameters: [
                        "source": source.rawValue,
                        "valid": result.isValid,
                        "face_count": result.faceCount,
                        "quality_score": result.qualityScore
                    ]
                )
            } catch is CancellationError {
                isValidating = false
                return
            } catch {
                setError(error, retryable: false)
            }
            isValidating = false
        }
    }

    private func setError(_ error: Error, retryable: Bool) {
        errorMessage = error.localizedDescription
        canRetryLastAction = retryable
    }

    private func item(
        _ id: String,
        _ title: String,
        _ detail: String,
        _ symbol: String
    ) -> RatingsPhotoImprovementItem {
        RatingsPhotoImprovementItem(
            id: id,
            title: title,
            detail: detail,
            symbol: symbol,
            tone: .guidance
        )
    }
}

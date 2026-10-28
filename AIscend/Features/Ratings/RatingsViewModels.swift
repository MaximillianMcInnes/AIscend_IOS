import Foundation
import Observation
import UIKit

@MainActor
@Observable
final class RatingsHomeViewModel {
    var profile: UserRatingsProfile?
    var submission: RatingSubmission?
    var isLoading = false
    var errorMessage: String?
    private let service: any RatingsServiceProtocol

    init(service: any RatingsServiceProtocol) { self.service = service }

    func load() async {
        isLoading = true
        errorMessage = nil
        RatingsDiagnostics.info("stage=ratings_home_load_started")
        defer {
            isLoading = false
            RatingsDiagnostics.info(
                "stage=ratings_home_load_finished has_profile=\(profile != nil) has_submission=\(submission != nil) has_error=\(errorMessage != nil)"
            )
        }
        do {
            let profile = try await service.loadMyRatingsProfile()
            self.profile = profile
            RatingsDiagnostics.info(
                "stage=ratings_home_profile_loaded has_active_submission=\(profile.activeSubmissionId != nil)"
            )
            if let id = profile.activeSubmissionId {
                submission = try await service.loadSubmission(id: id)
                RatingsDiagnostics.info("stage=ratings_home_submission_loaded")
            } else {
                submission = nil
            }
        } catch is CancellationError {
            RatingsDiagnostics.info("stage=ratings_home_load_cancelled")
        } catch {
            RatingsDiagnostics.error("ratings_home_load_failed", error: error)
            errorMessage = (error as? LocalizedError)?.errorDescription
                ?? "Ratings is unavailable right now."
        }
    }
}

@MainActor
@Observable
final class RatingsUploadViewModel {
    var stage: RatingsUploadStage = .introduction
    var preparedImage: RatingsPreparedImage?
    var acknowledgements = RatingsAcknowledgements()
    var visibility: RatingsVisibilityMode = .public
    var cropZoom: CGFloat = 1
    var cropOffset: CGSize = .zero
    var submission: RatingSubmission?
    private(set) var uploadIdempotencyKey: String?
    private let service: any RatingsServiceProtocol
    private var task: Task<Void, Never>?

    init(service: any RatingsServiceProtocol) { self.service = service }

    func selectImage(data: Data?) {
        guard let data else { imagePickerCancelled(); return }
        do { preparedImage = try RatingsImagePipeline.prepare(data: data); stage = .preview }
        catch { stage = .failed(error.localizedDescription) }
    }

    func imagePickerCancelled() {
        if preparedImage == nil { stage = .introduction }
    }

    func applyCrop() {
        guard let image = preparedImage?.image else { stage = .failed("Choose a photo first."); return }
        do { preparedImage = try RatingsImagePipeline.portraitCrop(image: image, zoom: cropZoom, offset: cropOffset); stage = .consent }
        catch { stage = .failed(error.localizedDescription) }
    }

    func upload() {
        guard acknowledgements.isComplete else { stage = .failed("Complete all four acknowledgements before uploading."); return }
        guard let imageData = preparedImage?.jpegData else { stage = .failed("Choose and crop a photo first."); return }
        task?.cancel()
        task = Task {
            stage = .preparing
            AnalyticsManager.logRaw("ratings_upload_started", parameters: ["visibility": visibility.rawValue])
            do {
                let session = try await service.initiateSubmission(visibility: visibility, consentVersion: RatingsAPIService.consentVersion)
                stage = .uploading(0)
                try await service.uploadImage(imageData, session: session) { [weak self] progress in
                    Task { @MainActor in self?.stage = .uploading(progress) }
                }
                let key = UUID().uuidString
                uploadIdempotencyKey = key
                stage = .processing
                let result = try await service.completeSubmissionUpload(submissionId: session.submissionId, idempotencyKey: key)
                submission = result
                switch result.status {
                case .active:
                    stage = .approved
                    AnalyticsManager.logRaw("ratings_upload_completed", parameters: ["status": "approved"])
                case .pendingModeration:
                    stage = .pendingModeration
                    AnalyticsManager.logRaw("ratings_upload_completed", parameters: ["status": "pending_moderation"])
                case .rejected:
                    let code = result.imageValidation?.rejectionReason ?? result.moderation?.reasonCodes?.first ?? "rejected"
                    stage = .rejected(RatingsRejectionReason.message(for: code))
                    AnalyticsManager.logRaw("ratings_upload_rejected", parameters: ["reason_category": code])
                default: stage = .processing
                }
            } catch is CancellationError { return }
            catch { stage = .failed(error.localizedDescription) }
        }
    }

    func retry() { upload() }
    func cancel() { task?.cancel(); task = nil }
}

enum VotingState: Equatable {
    case idle
    case loading
    case ready(RatingComparison)
    case submitting
    case empty
    case failed(String)
}

enum RatingCandidateSide: Equatable { case left, right }

@MainActor
@Observable
final class RatingsVotingViewModel {
    struct PendingVote: Equatable {
        let comparison: RatingComparison
        let selectedSubmissionId: String
        let idempotencyKey: String
        let responseTimeMilliseconds: Int
    }

    var state: VotingState = .idle
    var sessionVoteCount = 0
    var shouldOfferPause = false
    var lastConfirmation: String?
    var pendingVote: PendingVote?
    let pauseInterval: Int
    private let service: any RatingsServiceProtocol
    private var task: Task<Void, Never>?
    private var shownAt = Date()

    init(service: any RatingsServiceProtocol, pauseInterval: Int = 20) {
        self.service = service; self.pauseInterval = pauseInterval
    }

    func start() {
        AnalyticsManager.logRaw("ratings_voting_started")
        loadNext()
    }

    func loadNext() {
        task?.cancel()
        task = Task {
            state = .loading; lastConfirmation = nil
            do {
                guard let comparison = try await service.loadNextComparison() else { state = .empty; return }
                guard comparison.expiresAt > Date() else { loadNext(); return }
                shownAt = Date(); pendingVote = nil
                state = .ready(comparison)
                await RatingsEphemeralImageLoader.shared.prefetch([comparison.submissionA.imageURL, comparison.submissionB.imageURL])
            } catch is CancellationError { return }
            catch { state = .failed(error.localizedDescription) }
        }
    }

    func candidate(for side: RatingCandidateSide, in comparison: RatingComparison) -> RatingCandidate {
        side == .left ? comparison.submissionA : comparison.submissionB
    }

    func vote(side: RatingCandidateSide) {
        guard case .ready(let comparison) = state, comparison.expiresAt > Date() else {
            if case .ready = state { state = .failed(RatingsError.expiredComparison.localizedDescription) }
            return
        }
        let candidate = candidate(for: side, in: comparison)
        let pending = PendingVote(
            comparison: comparison,
            selectedSubmissionId: candidate.id,
            idempotencyKey: UUID().uuidString,
            responseTimeMilliseconds: Int(Date().timeIntervalSince(shownAt) * 1000)
        )
        pendingVote = pending
        submit(pending)
    }

    func retryPendingVote() {
        guard let pendingVote else { loadNext(); return }
        guard pendingVote.comparison.expiresAt > Date() else { self.pendingVote = nil; state = .failed(RatingsError.expiredComparison.localizedDescription); return }
        submit(pendingVote)
    }

    private func submit(_ pending: PendingVote) {
        guard state != .submitting else { return }
        task?.cancel()
        task = Task {
            state = .submitting
            do {
                let result = try await service.submitVote(
                    comparisonId: pending.comparison.id,
                    selectedSubmissionId: pending.selectedSubmissionId,
                    nonce: pending.comparison.nonce,
                    idempotencyKey: pending.idempotencyKey,
                    responseTimeMilliseconds: pending.responseTimeMilliseconds
                )
                guard result.accepted else { state = .failed("This vote could not be accepted. Load a new comparison."); return }
                sessionVoteCount += 1
                shouldOfferPause = sessionVoteCount > 0 && sessionVoteCount.isMultiple(of: pauseInterval)
                self.pendingVote = nil
                AnalyticsManager.logRaw("ratings_vote_cast", parameters: ["integrity_status": result.integrityStatus.rawValue])
                if !shouldOfferPause { loadNext() }
            } catch is CancellationError { return }
            catch { state = .failed(error.localizedDescription) }
        }
    }

    func skip(reason: VoteSkipReason = .cannotDecide) {
        guard case .ready(let comparison) = state else { return }
        task?.cancel()
        task = Task {
            state = .submitting
            do {
                try await service.skipComparison(comparisonId: comparison.id, reason: reason, nonce: comparison.nonce, idempotencyKey: UUID().uuidString)
                AnalyticsManager.logRaw("ratings_vote_skipped", parameters: ["reason": reason.rawValue])
                loadNext()
            } catch is CancellationError { return }
            catch { state = .failed(error.localizedDescription) }
        }
    }

    func report(candidate: RatingCandidate, category: RatingReportCategory, details: String?) async -> Bool {
        do {
            try await service.reportSubmission(id: candidate.id, category: category, details: details)
            AnalyticsManager.logRaw("ratings_report_submitted", parameters: ["category": category.rawValue])
            lastConfirmation = "Report received. Thank you for helping keep Ratings safe."
            loadNext(); return true
        } catch { state = .failed(error.localizedDescription); return false }
    }

    func block(candidate: RatingCandidate) async -> Bool {
        do {
            try await service.blockUser(id: candidate.id)
            AnalyticsManager.logRaw("ratings_user_blocked")
            lastConfirmation = "Blocked. You will no longer see each other in Ratings."
            loadNext(); return true
        } catch { state = .failed(error.localizedDescription); return false }
    }

    func continueAfterPause() { shouldOfferPause = false; loadNext() }
    func stop() { AnalyticsManager.logRaw("ratings_session_paused", parameters: ["votes": sessionVoteCount]); cancel() }
    func cancel() { task?.cancel(); task = nil }
}

@MainActor
@Observable
final class RatingsLeaderboardViewModel {
    var selectedType: RatingsLeaderboardType = .global
    var entries: [RatingsLeaderboardEntry] = []
    var nextCursor: String?
    var isLoading = false
    var errorMessage: String?
    private let service: any RatingsServiceProtocol

    init(service: any RatingsServiceProtocol) { self.service = service }

    func select(_ type: RatingsLeaderboardType) {
        guard type != selectedType else { return }
        selectedType = type; entries = []; nextCursor = nil
        Task { await load(reset: true) }
    }

    func load(reset: Bool = false) async {
        guard RatingsFeatureAvailability.rankingsEnabled else { return }
        guard !isLoading else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let page = try await service.loadLeaderboard(type: selectedType, cursor: reset ? nil : nextCursor)
            entries = reset ? page.entries : entries + page.entries
            nextCursor = page.nextCursor
            AnalyticsManager.logRaw("ratings_leaderboard_opened", parameters: ["type": selectedType.rawValue])
        } catch is CancellationError { return }
        catch { errorMessage = error.localizedDescription }
    }
}

@MainActor
@Observable
final class MyRatingViewModel {
    var profile: UserRatingsProfile?
    var submission: RatingSubmission?
    var history: [RatingHistoryPoint] = []
    var range: RatingsHistoryRange = .thirtyDays
    var isLoading = false
    var errorMessage: String?
    private let service: any RatingsServiceProtocol

    init(service: any RatingsServiceProtocol) { self.service = service }
    var filteredHistory: [RatingHistoryPoint] { history.filter { range.contains($0.timestamp) }.sorted { $0.timestamp < $1.timestamp } }

    func load() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let profile = try await service.loadMyRatingsProfile(); self.profile = profile
            async let history = service.loadRatingHistory()
            if let id = profile.activeSubmissionId { submission = try await service.loadSubmission(id: id) }
            self.history = try await history
        } catch is CancellationError { return }
        catch { errorMessage = error.localizedDescription }
    }
}

@MainActor
@Observable
final class RatingsSubmissionSettingsViewModel {
    var profile: UserRatingsProfile
    var submission: RatingSubmission
    var isWorking = false
    var errorMessage: String?
    private let service: any RatingsServiceProtocol

    init(profile: UserRatingsProfile, submission: RatingSubmission, service: any RatingsServiceProtocol) {
        self.profile = profile; self.submission = submission; self.service = service
    }

    func setPaused(_ paused: Bool) async {
        guard !isWorking else { return }; isWorking = true; defer { isWorking = false }
        do {
            if paused { try await service.pauseSubmission(id: submission.id); AnalyticsManager.logRaw("ratings_submission_paused") }
            else { try await service.resumeSubmission(id: submission.id); AnalyticsManager.logRaw("ratings_submission_resumed") }
            submission = try await service.loadSubmission(id: submission.id)
        } catch { errorMessage = error.localizedDescription }
    }

    func setVisibility(_ visibility: RatingsVisibilityMode) async {
        guard visibility != submission.visibility else { return }
        do { try await service.updateVisibility(id: submission.id, visibility: visibility); submission = try await service.loadSubmission(id: submission.id) }
        catch { errorMessage = error.localizedDescription }
    }

    func savePrivacy(_ settings: RatingsPrivacySettings) async {
        do { profile.privacySettings = try await service.updatePrivacy(settings) }
        catch { errorMessage = error.localizedDescription }
    }

    func delete() async -> Bool {
        guard !isWorking else { return false }; isWorking = true; defer { isWorking = false }
        do {
            try await service.deleteSubmission(id: submission.id)
            await RatingsEphemeralImageLoader.shared.removeAll()
            AnalyticsManager.logRaw("ratings_submission_deleted")
            return true
        } catch { errorMessage = error.localizedDescription; return false }
    }
}

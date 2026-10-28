import Foundation
import Observation

enum RatingsBattleViewState: Equatable {
    case idle
    case loading
    case ready(RatingsBattlePair)
    case submitting(RatingsBattlePair, RatingsBattleSide)
    case empty
    case offline
    case rateLimited(until: Date, signals: [RatingsAbuseSignal])
    case failed(String)
}

@MainActor
@Observable
final class RatingsBattleViewModel {
    var state: RatingsBattleViewState = .idle
    var sessionVoteCount = 0
    var isNetworkAvailable = true
    var pendingVote: RatingsBattleVote?
    var lastAcceptedMessage: String?

    private let service: any RatingsBattleServiceProtocol
    private var task: Task<Void, Never>?
    private var raterUserId: String?
    private var pendingPair: RatingsBattlePair?
    private var pairShownAtUptime: TimeInterval = ProcessInfo.processInfo.systemUptime
    private var recentUserIds: [String] = []
    private var recentPairKeys: [String] = []

    init(service: any RatingsBattleServiceProtocol = RatingsBattleFirestoreService()) {
        self.service = service
    }

    func start() {
        guard state == .idle else { return }
        RatingsDiagnostics.info("stage=battle_started")
        loadNext()
    }

    func setNetworkAvailable(_ isAvailable: Bool) {
        isNetworkAvailable = isAvailable
        if !isAvailable {
            if case .submitting = state {
                return
            }
            state = .offline
        } else if state == .offline {
            loadNext()
        }
    }

    func loadNext() {
        guard isNetworkAvailable else {
            RatingsDiagnostics.warning("stage=pair_load_skipped reason=network_monitor_offline")
            state = .offline
            return
        }
        task?.cancel()
        task = Task {
            state = .loading
            RatingsDiagnostics.info(
                "stage=pair_loading recent_users=\(recentUserIds.count) recent_pairs=\(recentPairKeys.count)"
            )
            lastAcceptedMessage = nil
            do {
                if raterUserId == nil {
                    raterUserId = try await service.authenticatedUserId()
                }
                let pair = try await service.loadNextPair(
                    excludingRecentUserIds: Set(recentUserIds),
                    excludingRecentPairKeys: Set(recentPairKeys)
                )
                guard !Task.isCancelled else { return }
                guard let pair else {
                    RatingsDiagnostics.warning("stage=pair_loading_finished result=empty")
                    state = .empty
                    return
                }
                show(pair)
                await RatingsEphemeralImageLoader.shared.prefetch([
                    pair.left.imageURL,
                    pair.right.imageURL
                ])
            } catch is CancellationError {
                RatingsDiagnostics.info("stage=pair_loading_cancelled")
                return
            } catch let error as RatingsBattleError {
                RatingsDiagnostics.error("pair_loading_failed", error: error)
                handle(error)
            } catch {
                RatingsDiagnostics.error("pair_loading_failed_unexpected", error: error)
                state = .failed(RatingsBattleError.serverUnavailable.localizedDescription)
            }
        }
    }

    func vote(on side: RatingsBattleSide) {
        guard isNetworkAvailable else {
            state = .offline
            return
        }
        guard case .ready(let pair) = state,
              let raterUserId,
              pair.left.id != raterUserId,
              pair.right.id != raterUserId,
              pair.left.id != pair.right.id else {
            return
        }

        let selected = pair.candidate(on: side)
        let vote = RatingsBattleVote(
            comparisonId: pair.id,
            pairKey: pair.pairKey,
            raterUserId: raterUserId,
            leftUserId: pair.left.id,
            rightUserId: pair.right.id,
            leftPhotoId: pair.left.activePhotoId,
            rightPhotoId: pair.right.activePhotoId,
            selectedUserId: selected.id,
            selectedSide: side,
            responseDurationMilliseconds: max(
                0,
                Int((ProcessInfo.processInfo.systemUptime - pairShownAtUptime) * 1000)
            )
        )
        pendingVote = vote
        pendingPair = pair
        submit(vote, pair: pair)
    }

    func retryPendingVote() {
        guard isNetworkAvailable else {
            state = .offline
            return
        }
        guard let pendingVote else {
            loadNext()
            return
        }
        guard let pair = pendingPair else { loadNext(); return }
        submit(pendingVote, pair: pair)
    }

    func cancel() {
        task?.cancel()
        task = nil
    }

    private func submit(_ vote: RatingsBattleVote, pair: RatingsBattlePair) {
        guard task == nil || state != .submitting(pair, vote.selectedSide) else { return }
        task?.cancel()
        state = .submitting(pair, vote.selectedSide)
        let recentUsers = Set(recentUserIds)
        let recentPairs = Set(recentPairKeys)
        task = Task {
            async let preparedPair = service.loadNextPair(
                excludingRecentUserIds: recentUsers,
                excludingRecentPairKeys: recentPairs
            )
            do {
                let receipt = try await service.submitVote(vote)
                guard receipt.accepted else {
                    throw RatingsBattleError.invalidSelection
                }
                let next = try? await preparedPair
                guard !Task.isCancelled else { return }
                sessionVoteCount += 1
                pendingVote = nil
                pendingPair = nil
                lastAcceptedMessage = "Vote confirmed by Firestore"
                AnalyticsManager.logRaw(
                    "ratings_battle_vote_cast",
                    parameters: [
                        "selected_side": vote.selectedSide.rawValue,
                        "response_time_ms": vote.responseDurationMilliseconds
                    ]
                )
                guard isNetworkAvailable else {
                    state = .offline
                    return
                }
                if let until = receipt.rateLimitedUntil, until > .now {
                    state = .rateLimited(until: until, signals: receipt.abuseSignals)
                    return
                }
                if receipt.nextDelayMilliseconds > 0 {
                    try await Task.sleep(
                        for: .milliseconds(receipt.nextDelayMilliseconds)
                    )
                    guard !Task.isCancelled else { return }
                }
                if let next {
                    show(next)
                    await RatingsEphemeralImageLoader.shared.prefetch([
                        next.left.imageURL,
                        next.right.imageURL
                    ])
                } else {
                    loadNext()
                }
            } catch is CancellationError {
                return
            } catch let error as RatingsBattleError {
                _ = try? await preparedPair
                switch error {
                case .duplicateComparison, .stalePair, .invalidSelection:
                    pendingVote = nil
                    pendingPair = nil
                    loadNext()
                default:
                    handle(error)
                }
            } catch {
                _ = try? await preparedPair
                state = isNetworkAvailable
                    ? .failed(RatingsBattleError.serverUnavailable.localizedDescription)
                    : .offline
            }
        }
    }

    private func show(_ pair: RatingsBattlePair) {
        remember(pair)
        pairShownAtUptime = ProcessInfo.processInfo.systemUptime
        state = .ready(pair)
        RatingsDiagnostics.info(
            "stage=pair_visible left=\(pair.left.id) right=\(pair.right.id)"
        )
    }

    private func remember(_ pair: RatingsBattlePair) {
        recentUserIds.append(contentsOf: [pair.left.id, pair.right.id])
        recentPairKeys.append(pair.pairKey)
        if recentUserIds.count > 24 {
            recentUserIds.removeFirst(recentUserIds.count - 24)
        }
        if recentPairKeys.count > 60 {
            recentPairKeys.removeFirst(recentPairKeys.count - 60)
        }
    }

    private func handle(_ error: RatingsBattleError) {
        switch error {
        case .offline:
            state = .offline
        case .noCandidates:
            state = .empty
        case .rateLimited(let until, let signals):
            pendingVote = nil
            state = .rateLimited(until: until, signals: signals)
        default:
            state = .failed(error.localizedDescription)
        }
        RatingsDiagnostics.info("stage=battle_state_changed state=\(diagnosticStateName)")
    }

    private var diagnosticStateName: String {
        switch state {
        case .idle: "idle"
        case .loading: "loading"
        case .ready: "ready"
        case .submitting: "submitting"
        case .empty: "empty"
        case .offline: "offline"
        case .rateLimited: "rate_limited"
        case .failed: "failed"
        }
    }
}

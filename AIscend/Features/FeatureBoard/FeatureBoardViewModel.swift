import Foundation
import Observation

@MainActor
@Observable
final class FeatureBoardViewModel {
    var requests: [FeatureRequest] = []
    var moderationQueue: [FeatureRequest] = []
    var sort: FeatureBoardSort = .top
    var statusFilter: FeatureRequestStatus?
    var isAdmin = false
    var isLoading = false
    var isSubmitting = false
    var errorMessage: String?
    var showingModerationView = false

    private let service: any FeatureBoardServiceProtocol
    private var loadTask: Task<Void, Never>?

    init(service: any FeatureBoardServiceProtocol = FeatureBoardAPIService()) {
        self.service = service
    }

    func start() {
        guard requests.isEmpty, !isLoading else { return }
        reload()
    }

    func reload() {
        loadTask?.cancel()
        loadTask = Task { await load() }
    }

    func select(sort: FeatureBoardSort) {
        guard self.sort != sort else { return }
        self.sort = sort
        reload()
    }

    func select(statusFilter: FeatureRequestStatus?) {
        guard self.statusFilter != statusFilter else { return }
        self.statusFilter = statusFilter
        reload()
    }

    private func load() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            async let viewerState = service.fetchViewerState()
            async let page = service.listRequests(status: statusFilter, sort: sort)
            let (viewer, items) = try await (viewerState, page)
            guard !Task.isCancelled else { return }
            isAdmin = viewer.isAdmin
            requests = items
        } catch is CancellationError {
            // Superseded by a newer load.
        } catch {
            errorMessage = (error as? FeatureBoardError)?.errorDescription ?? "Something went wrong loading the feature board."
        }
    }

    func submit(title: String, description: String, category: FeatureRequestCategory) async -> Bool {
        isSubmitting = true
        errorMessage = nil
        defer { isSubmitting = false }
        do {
            let created = try await service.createRequest(title: title, description: description, category: category)
            requests.insert(created, at: 0)
            return true
        } catch {
            errorMessage = (error as? FeatureBoardError)?.errorDescription ?? "Couldn't submit your idea. Please try again."
            return false
        }
    }

    func toggleVote(on request: FeatureRequest) {
        guard let index = requests.firstIndex(where: { $0.id == request.id }) else { return }
        let previous = requests[index]
        requests[index].viewerHasVoted.toggle()
        requests[index].voteCount += requests[index].viewerHasVoted ? 1 : -1

        Task {
            do {
                let updated = try await service.toggleVote(id: request.id)
                if let refreshedIndex = requests.firstIndex(where: { $0.id == request.id }) {
                    requests[refreshedIndex] = updated
                }
            } catch {
                if let rollbackIndex = requests.firstIndex(where: { $0.id == request.id }) {
                    requests[rollbackIndex] = previous
                }
                errorMessage = (error as? FeatureBoardError)?.errorDescription ?? "Couldn't record your vote. Please try again."
            }
        }
    }

    func report(_ request: FeatureRequest, reason: FeatureReportReason, details: String?) async -> Bool {
        do {
            try await service.report(id: request.id, reason: reason, details: details)
            return true
        } catch {
            errorMessage = (error as? FeatureBoardError)?.errorDescription ?? "Couldn't send that report. Please try again."
            return false
        }
    }

    func deleteOwnRequest(_ request: FeatureRequest) async {
        do {
            try await service.delete(id: request.id)
            requests.removeAll { $0.id == request.id }
        } catch {
            errorMessage = (error as? FeatureBoardError)?.errorDescription ?? "Couldn't remove that request. Please try again."
        }
    }

    func loadModerationQueue() {
        Task {
            do {
                moderationQueue = try await service.moderationQueue()
            } catch {
                errorMessage = (error as? FeatureBoardError)?.errorDescription ?? "Couldn't load the moderation queue."
            }
        }
    }

    func moderate(_ request: FeatureRequest, status: FeatureRequestStatus, note: String?) async {
        do {
            let updated = try await service.moderate(id: request.id, status: status, note: note)
            moderationQueue.removeAll { $0.id == request.id }
            if let index = requests.firstIndex(where: { $0.id == request.id }) {
                if FeatureRequestStatus.visibleCases.contains(updated.status) {
                    requests[index] = updated
                } else {
                    requests.remove(at: index)
                }
            }
        } catch {
            errorMessage = (error as? FeatureBoardError)?.errorDescription ?? "Couldn't update that request."
        }
    }
}

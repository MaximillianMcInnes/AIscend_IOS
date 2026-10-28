import Foundation
import Observation

@MainActor
@Observable
final class RatingsFirestoreLeaderboardViewModel {
    var selectedTab: RatingsLeaderboardTab = .global
    var profiles: [RatingsLeaderboardProfile] = []
    var currentUser: RatingsCurrentUserRanking?
    var isLoading = false
    var isLoadingMore = false
    var hasMore = false
    var errorMessage: String?

    private let service: any RatingsLeaderboardFirestoreServiceProtocol
    private var task: Task<Void, Never>?

    init(
        service: any RatingsLeaderboardFirestoreServiceProtocol =
            RatingsLeaderboardFirestoreService()
    ) {
        self.service = service
    }

    func start() {
        guard RatingsFeatureAvailability.rankingsEnabled else { return }
        guard profiles.isEmpty, !isLoading else { return }
        reload()
    }

    func select(_ tab: RatingsLeaderboardTab) {
        guard selectedTab != tab else { return }
        selectedTab = tab
        reload()
    }

    func reload() {
        guard RatingsFeatureAvailability.rankingsEnabled else { return }
        task?.cancel()
        task = Task { await load(reset: true) }
    }

    func loadMore() {
        guard RatingsFeatureAvailability.rankingsEnabled else { return }
        guard hasMore, !isLoading, !isLoadingMore else { return }
        task?.cancel()
        task = Task { await load(reset: false) }
    }

    func cancel() {
        task?.cancel()
        task = nil
    }

    private func load(reset: Bool) async {
        if reset {
            isLoading = true
            errorMessage = nil
        } else {
            isLoadingMore = true
        }
        defer {
            isLoading = false
            isLoadingMore = false
        }

        do {
            if reset {
                async let ranking = service.loadCurrentUserRanking()
                async let page = service.loadPage(tab: selectedTab, reset: true)
                let (loadedRanking, loadedPage) = try await (ranking, page)
                guard !Task.isCancelled else { return }
                currentUser = loadedRanking
                profiles = loadedPage.profiles
                hasMore = loadedPage.hasMore
            } else {
                let page = try await service.loadPage(tab: selectedTab, reset: false)
                guard !Task.isCancelled else { return }
                profiles.append(contentsOf: page.profiles)
                hasMore = page.hasMore
            }
        } catch is CancellationError {
            return
        } catch {
            errorMessage = "The leaderboard could not be refreshed. Check your connection and try again."
        }
    }
}

@MainActor
@Observable
final class RatingsLeaguesViewModel {
    var ranking: RatingsCurrentUserRanking?
    var isLoading = false
    var errorMessage: String?

    private let service: any RatingsLeaderboardFirestoreServiceProtocol
    private var task: Task<Void, Never>?

    init(
        service: any RatingsLeaderboardFirestoreServiceProtocol =
            RatingsLeaderboardFirestoreService()
    ) {
        self.service = service
    }

    func load() {
        guard RatingsFeatureAvailability.rankingsEnabled else { return }
        guard !isLoading else { return }
        task?.cancel()
        task = Task {
            isLoading = true
            errorMessage = nil
            defer { isLoading = false }
            do {
                ranking = try await service.loadCurrentUserRanking()
            } catch is CancellationError {
                return
            } catch {
                errorMessage = "Your league could not be refreshed. Check your connection and try again."
            }
        }
    }

    func cancel() {
        task?.cancel()
        task = nil
    }
}

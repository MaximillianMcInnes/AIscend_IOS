import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

private enum RatingsMainTab: String, CaseIterable, Identifiable {
    case rate
    case leaderboard
    case leagues
    case photo

    var id: String { rawValue }

    var title: String {
        switch self {
        case .rate: "Rate"
        case .leaderboard: "Leaderboard"
        case .leagues: "Leagues"
        case .photo: "My Photo"
        }
    }

    var symbol: String {
        switch self {
        case .rate: "rectangle.split.2x1"
        case .leaderboard: "trophy.fill"
        case .leagues: "shield.fill"
        case .photo: "person.crop.rectangle"
        }
    }
}

struct RatingsView: View {
    @State private var selectedTab: RatingsMainTab = .rate
    @State private var battleModel = RatingsBattleViewModel()
    @State private var leaderboardModel = RatingsFirestoreLeaderboardViewModel()
    @State private var leaguesModel = RatingsLeaguesViewModel()
    @State private var photoModel = RatingsPhotoManagerViewModel()

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Ratings section", selection: $selectedTab) {
                    ForEach(RatingsMainTab.allCases) { tab in
                        Label(tab.title, systemImage: tab.symbol).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.vertical, 8)
                .background(AIscendTheme.Colors.appBackground)
                .onChange(of: selectedTab) {
                    #if canImport(UIKit)
                    UISelectionFeedbackGenerator().selectionChanged()
                    #endif
                }

                selectedContent
                    .id(selectedTab)
            }
            .background(AIscendBackdrop())
        }
        .accessibilityIdentifier("ratings-root-tabs")
    }

    @ViewBuilder
    private var selectedContent: some View {
        switch selectedTab {
        case .rate:
            RatingsBattleView(model: battleModel)
        case .leaderboard:
            RatingsLeaderboardView(model: leaderboardModel)
        case .leagues:
            RatingsLeaguesView(model: leaguesModel)
        case .photo:
            RatingsPhotoManagerView(model: photoModel)
        }
    }
}

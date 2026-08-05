import SwiftUI

struct RatingsLeaderboardView: View {
    @Bindable var model: RatingsFirestoreLeaderboardViewModel
    @StateObject private var networkMonitor = NetworkStatusMonitor()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            AIscendBackdrop()
            VStack(spacing: 12) {
                Picker(
                    "Leaderboard category",
                    selection: Binding(
                        get: { model.selectedTab },
                        set: { model.select($0) }
                    )
                ) {
                    ForEach(RatingsLeaderboardTab.allCases) { tab in
                        Text(tab.title).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)

                if !networkMonitor.isOnline {
                    Label("Offline — showing the last loaded standings", systemImage: "wifi.slash")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AIscendTheme.Colors.error)
                        .accessibilityLabel("Offline. Showing previously loaded standings.")
                }

                content
            }
            .padding(.top, 8)
        }
        .navigationTitle("Leaderboard")
        .navigationBarTitleDisplayMode(.inline)
        .task { model.start() }
        .onDisappear { model.cancel() }
        .accessibilityIdentifier("ratings-firestore-leaderboard")
    }

    @ViewBuilder
    private var content: some View {
        if model.isLoading && model.profiles.isEmpty {
            loadingContent
        } else if model.profiles.isEmpty {
            emptyContent
        } else {
            leaderboardContent
        }
    }

    private var loadingContent: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                pinnedPlaceholder
                ForEach(0..<7, id: \.self) { _ in rowPlaceholder }
            }
            .padding(.horizontal, AIscendTheme.Spacing.screenInset)
            .padding(.bottom, 28)
        }
        .accessibilityLabel("Loading leaderboard")
    }

    private var emptyContent: some View {
        VStack {
            Spacer()
            RatingsEmptyState(
                title: model.errorMessage == nil ? "No standings yet" : "Leaderboard unavailable",
                detail: model.errorMessage
                    ?? "Eligible members will appear after their Ratings photos receive comparisons.",
                symbol: model.errorMessage == nil ? "trophy" : "arrow.clockwise.icloud",
                retry: networkMonitor.isOnline ? { model.reload() } : nil
            )
            .padding(.horizontal, AIscendTheme.Spacing.screenInset)
            Spacer()
        }
    }

    private var leaderboardContent: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                if let currentUser = model.currentUser {
                    RatingsPinnedRankingCard(ranking: currentUser)
                }
                if let error = model.errorMessage {
                    RatingsInlineRetry(message: error, retry: model.reload)
                }
                ForEach(model.profiles) { profile in
                    RatingsLeaderboardProfileRow(profile: profile)
                        .onAppear {
                            if profile.id == model.profiles.last?.id {
                                model.loadMore()
                            }
                        }
                }
                if model.isLoadingMore {
                    SwiftUI.ProgressView()
                        .tint(AIscendTheme.Colors.accentGlow)
                        .padding(20)
                        .accessibilityLabel("Loading more standings")
                }
            }
            .padding(.horizontal, AIscendTheme.Spacing.screenInset)
            .padding(.bottom, 32)
        }
        .refreshable { model.reload() }
    }

    private var pinnedPlaceholder: some View {
        RoundedRectangle(cornerRadius: 24)
            .fill(AIscendTheme.Colors.surfaceMuted)
            .frame(height: 188)
            .redacted(reason: .placeholder)
            .opacity(0.72)
            .pulseIfAllowed(reduceMotion: reduceMotion)
    }

    private var rowPlaceholder: some View {
        RoundedRectangle(cornerRadius: 20)
            .fill(AIscendTheme.Colors.surfaceMuted)
            .frame(height: 94)
            .redacted(reason: .placeholder)
            .opacity(0.65)
            .pulseIfAllowed(reduceMotion: reduceMotion)
    }
}

private struct RatingsPinnedRankingCard: View {
    let ranking: RatingsCurrentUserRanking

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                photo
                VStack(alignment: .leading, spacing: 4) {
                    Text("YOUR STANDING")
                        .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.accentGlow)
                    Text(ranking.displayName).aiscendTextStyle(.cardTitle)
                    Label(ranking.league.title, systemImage: ranking.league.symbol)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                }
                Spacer()
                Text("\(ranking.elo)")
                    .aiscendTextStyle(.metric)
                    .monospacedDigit()
                    .accessibilityLabel("Elo \(ranking.elo)")
            }

            HStack(spacing: 8) {
                ranking.globalRank.map {
                    AIscendStatChip(title: "Global", value: "#\($0)", symbol: "globe", accent: .sky)
                }
                ranking.leagueRank.map {
                    AIscendStatChip(title: "League", value: "#\($0)", symbol: "shield.fill", accent: .mint)
                }
            }

            SwiftUI.ProgressView(value: ranking.progress.fraction)
                .tint(AIscendTheme.Colors.accentGlow)
                .accessibilityLabel(progressAccessibility)
            HStack {
                Text("\(ranking.ratingsReceived) received").aiscendTextStyle(.caption)
                Spacer()
                Text(movementText).aiscendTextStyle(
                    .caption,
                    color: ranking.weeklyEloChange >= 0
                        ? AIscendTheme.Colors.success
                        : AIscendTheme.Colors.textMuted
                )
                Spacer()
                Text(nextLeagueText).aiscendTextStyle(.caption)
            }
        }
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel(.hero)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var photo: some View {
        if let url = ranking.photoURL {
            RatingsRemoteImage(url: url, accessibilityLabel: "Your Ratings photo")
                .frame(width: 56, height: 68)
                .clipShape(RoundedRectangle(cornerRadius: 14))
        } else {
            RoundedRectangle(cornerRadius: 14)
                .fill(AIscendTheme.Colors.surfaceMuted)
                .frame(width: 56, height: 68)
                .overlay(Image(systemName: "person.crop.rectangle"))
                .accessibilityHidden(true)
        }
    }

    private var movementText: String {
        ranking.weeklyEloChange >= 0
            ? "+\(ranking.weeklyEloChange) this week"
            : "\(ranking.weeklyEloChange) this week"
    }

    private var nextLeagueText: String {
        if let next = ranking.progress.next,
           let remaining = ranking.progress.eloToNextLeague {
            return "\(remaining) to \(next.title)"
        }
        return "Top league"
    }

    private var progressAccessibility: String {
        if let next = ranking.progress.next,
           let remaining = ranking.progress.eloToNextLeague {
            return "\(remaining) Elo points to \(next.title)"
        }
        return "Elite league"
    }
}

private struct RatingsLeaderboardProfileRow: View {
    let profile: RatingsLeaderboardProfile

    var body: some View {
        HStack(spacing: 12) {
            Text("#\(profile.rank)")
                .font(.headline.monospacedDigit())
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .frame(width: 46, alignment: .leading)
            RatingsRemoteImage(
                url: profile.photoURL,
                accessibilityLabel: "\(profile.displayName)'s Ratings photo"
            )
            .frame(width: 54, height: 68)
            .clipShape(RoundedRectangle(cornerRadius: 14))
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(profile.displayName).aiscendTextStyle(.cardTitle).lineLimit(1)
                    if profile.isProvisional {
                        Text("PROVISIONAL")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    }
                }
                Label(profile.league.title, systemImage: profile.league.symbol)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                HStack(spacing: 10) {
                    Text("\(profile.ratingsReceived) received").aiscendTextStyle(.caption)
                    Text(weeklyMovement)
                        .aiscendTextStyle(
                            .caption,
                            color: profile.weeklyEloChange >= 0
                                ? AIscendTheme.Colors.success
                                : AIscendTheme.Colors.textMuted
                        )
                }
            }
            Spacer(minLength: 4)
            Text("\(profile.elo)")
                .font(.headline.monospacedDigit())
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
        }
        .padding(13)
        .aiscendPanel(.muted)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            "Rank \(profile.rank), \(profile.displayName), Elo \(profile.elo), "
                + "\(profile.league.title) league, \(profile.ratingsReceived) ratings received, "
                + "\(weeklyMovement)"
        )
    }

    private var weeklyMovement: String {
        profile.weeklyEloChange >= 0
            ? "+\(profile.weeklyEloChange) week"
            : "\(profile.weeklyEloChange) week"
    }
}

private struct RatingsInlineRetry: View {
    let message: String
    let retry: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.icloud")
                .foregroundStyle(AIscendTheme.Colors.error)
            Text(message).aiscendTextStyle(.caption)
            Spacer()
            Button("Retry", action: retry)
                .font(.caption.weight(.semibold))
        }
        .padding(12)
        .aiscendPanel(.muted)
    }
}

private extension View {
    @ViewBuilder
    func pulseIfAllowed(reduceMotion: Bool) -> some View {
        if reduceMotion {
            self
        } else {
            self.opacity(0.76)
        }
    }
}

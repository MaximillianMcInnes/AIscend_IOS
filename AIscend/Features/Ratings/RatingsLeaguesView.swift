import SwiftUI

struct RatingsLeaguesView: View {
    @Bindable var model: RatingsLeaguesViewModel
    @StateObject private var networkMonitor = NetworkStatusMonitor()

    var body: some View {
        ZStack {
            AIscendBackdrop()
            ScrollView {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    AIscendSectionHeader(
                        eyebrow: "Elo progression",
                        title: "Ratings Leagues",
                        subtitle: "Your league is always calculated from your current Elo.",
                        prominence: .hero
                    )
                    content
                    thresholds
                }
                .padding(AIscendTheme.Spacing.screenInset)
                .padding(.bottom, 28)
            }
            .refreshable { model.load() }
        }
        .navigationTitle("Leagues")
        .navigationBarTitleDisplayMode(.inline)
        .task { if model.ranking == nil { model.load() } }
        .onDisappear { model.cancel() }
        .accessibilityIdentifier("ratings-leagues")
    }

    @ViewBuilder
    private var content: some View {
        if model.isLoading && model.ranking == nil {
            loadingContent
        } else if let ranking = model.ranking {
            currentLeague(ranking)
            if ranking.isProvisional {
                Label(
                    "Provisional standing — receive at least 20 ratings to establish your placement.",
                    systemImage: "hourglass"
                )
                .font(.subheadline)
                .foregroundStyle(AIscendTheme.Colors.accentGlow)
                .padding(AIscendTheme.Spacing.large)
                .frame(maxWidth: .infinity, alignment: .leading)
                .aiscendPanel(.muted)
                .accessibilityElement(children: .combine)
            }
        } else {
            emptyContent
        }
    }

    private var loadingContent: some View {
        VStack(spacing: 14) {
            SwiftUI.ProgressView().tint(AIscendTheme.Colors.accentGlow)
            Text("Calculating your current league…").aiscendTextStyle(.body)
        }
        .frame(maxWidth: .infinity, minHeight: 180)
        .aiscendPanel(.hero)
        .accessibilityLabel("Loading your Ratings league")
    }

    private var emptyContent: some View {
        RatingsEmptyState(
            title: "League unavailable",
            detail: model.errorMessage
                ?? "Activate a Ratings photo to receive an Elo and enter a league.",
            symbol: networkMonitor.isOnline ? "shield.slash" : "wifi.slash",
            retry: networkMonitor.isOnline ? { model.load() } : nil
        )
    }

    private func currentLeague(_ ranking: RatingsCurrentUserRanking) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top) {
                AIscendIconOrb(symbol: ranking.league.symbol, accent: .sky, size: 56)
                VStack(alignment: .leading, spacing: 4) {
                    Text("CURRENT LEAGUE")
                        .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.accentGlow)
                    Text(ranking.league.title).aiscendTextStyle(.sectionTitle)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(ranking.elo)").aiscendTextStyle(.metric).monospacedDigit()
                    Text("Elo").aiscendTextStyle(.caption)
                }
            }

            SwiftUI.ProgressView(value: ranking.progress.fraction)
                .tint(AIscendTheme.Colors.accentGlow)

            HStack(alignment: .top) {
                if let previous = ranking.progress.previous {
                    leagueDirection(
                        title: "Previous",
                        league: previous,
                        detail: "Below \(ranking.progress.currentFloor)"
                    )
                } else {
                    leagueDirection(
                        title: "Previous",
                        league: nil,
                        detail: "Starting league"
                    )
                }
                Spacer()
                if let next = ranking.progress.next,
                   let threshold = ranking.progress.nextThreshold,
                   let remaining = ranking.progress.eloToNextLeague {
                    leagueDirection(
                        title: "Next",
                        league: next,
                        detail: "\(remaining) Elo · \(threshold)+"
                    )
                } else {
                    leagueDirection(
                        title: "Next",
                        league: nil,
                        detail: "Highest league"
                    )
                }
            }
        }
        .padding(AIscendTheme.Spacing.xLarge)
        .aiscendPanel(.hero)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            "\(ranking.league.title) league, \(ranking.elo) Elo. "
                + progressDescription(ranking.progress)
        )
    }

    private func leagueDirection(
        title: String,
        league: RatingsLeague?,
        detail: String
    ) -> some View {
        VStack(alignment: title == "Next" ? .trailing : .leading, spacing: 3) {
            Text(title).aiscendTextStyle(.caption)
            if let league {
                Label(league.title, systemImage: league.symbol)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
            }
            Text(detail).aiscendTextStyle(.caption)
        }
    }

    private var thresholds: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("League thresholds").aiscendTextStyle(.sectionTitle)
            ForEach(RatingsLeagueConfiguration.standard.tiers, id: \.league) { tier in
                HStack(spacing: 14) {
                    AIscendIconOrb(symbol: tier.league.symbol, accent: .mint, size: 42)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(tier.league.title).aiscendTextStyle(.cardTitle)
                        Text(thresholdText(tier)).aiscendTextStyle(.caption)
                    }
                    Spacer()
                    if model.ranking?.league == tier.league {
                        AIscendBadge(title: "Current", symbol: "checkmark", style: .accent)
                    }
                }
                .padding(14)
                .aiscendPanel(model.ranking?.league == tier.league ? .elevated : .muted)
                .accessibilityElement(children: .combine)
            }
            Text("Promotion and relegation happen automatically whenever a confirmed comparison changes Elo. The stored league field is updated from the same configuration and is never treated as an independent score.")
                .aiscendTextStyle(.caption)
        }
    }

    private func thresholdText(_ tier: RatingsEloLeagueTier) -> String {
        if tier.league == .bronze { return "Below 900 Elo" }
        if let upper = tier.upperBound {
            return "\(tier.lowerBound)–\(upper) Elo"
        }
        return "\(tier.lowerBound)+ Elo"
    }

    private func progressDescription(_ progress: RatingsEloLeagueProgress) -> String {
        if let next = progress.next, let remaining = progress.eloToNextLeague {
            return "\(remaining) Elo to \(next.title)."
        }
        return "Highest league reached."
    }
}

import Charts
import SwiftUI

struct LegacyRatingsLeaderboardView: View {
    @Bindable var model: RatingsLeaderboardViewModel

    var body: some View {
        ZStack {
            AIscendBackdrop()
            VStack(spacing: 14) {
                Picker("Leaderboard", selection: Binding(get: { model.selectedType }, set: { model.select($0) })) {
                    ForEach(RatingsLeaderboardType.allCases) { Text($0.title).tag($0) }
                }.pickerStyle(.segmented).padding(.horizontal, AIscendTheme.Spacing.screenInset)
                if model.entries.isEmpty && model.isLoading { Spacer(); SwiftUI.ProgressView().tint(AIscendTheme.Colors.accentGlow); Spacer() }
                else if model.entries.isEmpty {
                    Spacer(); RatingsEmptyState(title: "Leaderboard unavailable", detail: model.errorMessage ?? "No eligible entries were returned for this leaderboard.", symbol: "trophy") { Task { await model.load(reset: true) } }.padding(.horizontal, 24); Spacer()
                } else {
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            ForEach(model.entries) { entry in RatingsLeaderboardRow(entry: entry) }
                            if model.nextCursor != nil {
                                Button { Task { await model.load() } } label: { if model.isLoading { SwiftUI.ProgressView() } else { Text("Load more") } }.buttonStyle(AIscendButtonStyle(variant: .secondary))
                            }
                        }.padding(.horizontal, AIscendTheme.Spacing.screenInset).padding(.bottom, 32)
                    }
                }
            }.padding(.top, 12)
        }
        .navigationTitle("Leaderboard")
        .navigationBarTitleDisplayMode(.inline)
        .task { if model.entries.isEmpty { await model.load(reset: true) } }
        .accessibilityIdentifier("ratings-leaderboard-root")
    }
}

private struct RatingsLeaderboardRow: View {
    let entry: RatingsLeaderboardEntry
    var body: some View {
        HStack(spacing: 14) {
            Text("#\(entry.position)").aiscendTextStyle(.cardTitle).frame(width: 48, alignment: .leading).monospacedDigit()
            if let url = entry.thumbnailURL ?? entry.displayImageURL {
                RatingsRemoteImage(url: url, accessibilityLabel: "Leaderboard entry image").frame(width: 58, height: 70).clipShape(RoundedRectangle(cornerRadius: 14))
            } else { RoundedRectangle(cornerRadius: 14).fill(AIscendTheme.Colors.surfaceMuted).frame(width: 58, height: 70).overlay(Image(systemName: "person.crop.rectangle")) }
            VStack(alignment: .leading, spacing: 3) {
                if let name = entry.ownerPublicProfile?.displayName { Text(name).aiscendTextStyle(.cardTitle) }
                if let rating = entry.currentRating { Text("Community rating \(rating.formatted(.number.precision(.fractionLength(0))))").aiscendTextStyle(.body) }
                else if let percentile = entry.percentile { Text("Top \(max(1, Int(100 - percentile)))%").aiscendTextStyle(.body) }
                else { Text("Exact rating private").aiscendTextStyle(.body) }
                HStack(spacing: 8) {
                    Text(entry.confidenceTier.title).aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentGlow)
                    if let comparisons = entry.completedComparisons { Text("\(comparisons) comparisons").aiscendTextStyle(.caption) }
                    if let movement = entry.movement, movement != 0 { Text(movement > 0 ? "▲ \(movement)" : "▼ \(-movement)").aiscendTextStyle(.caption, color: movement > 0 ? AIscendTheme.Colors.success : AIscendTheme.Colors.textMuted) }
                }
            }
            Spacer()
        }.padding(14).aiscendPanel(.muted).accessibilityElement(children: .combine)
    }
}

struct MyRatingView: View {
    @Bindable var model: MyRatingViewModel
    let onManage: () -> Void
    @State private var showConfidence = false
    @StateObject private var premiumAccessManager = PremiumAccessManager.shared

    var body: some View {
        ZStack {
            AIscendBackdrop()
            ScrollView {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    if model.isLoading && model.submission == nil { RatingsDashboardSkeleton() }
                    else if let submission = model.submission {
                        ratingHero(submission)
                        if premiumAccessManager.isPremium {
                            metrics(submission)
                            historyCard
                        } else {
                            RatingsMetricTile(label: "Comparisons", value: "\(submission.completedComparisons)")
                            PremiumLockedCard(
                                feature: .advancedRatings,
                                title: "Advanced rating analytics",
                                detail: "Unlock win/loss context and your real rating history. Your primary rating and the voting loop remain free."
                            )
                        }
                        AIscendPreferenceCard(title: "How ratings move", subtitle: "Your rating can move as you receive more comparisons and as the system becomes more confident.", symbol: "waveform.path.ecg", accent: .sky) { Button("About confidence") { showConfidence = true }.foregroundStyle(AIscendTheme.Colors.accentGlow) }
                        Button(action: onManage) { AIscendButtonLabel(title: "Submission settings", leadingSymbol: "slider.horizontal.3", trailingSymbol: "arrow.right") }.buttonStyle(AIscendButtonStyle(variant: .secondary))
                    } else { RatingsEmptyState(title: "No active submission", detail: model.errorMessage ?? "Upload a photo from Ratings Home to see your private rating dashboard.", symbol: "chart.xyaxis.line") }
                }.padding(AIscendTheme.Spacing.screenInset)
            }.refreshable { await model.load() }
        }
        .navigationTitle("My Rating").navigationBarTitleDisplayMode(.inline)
        .task { await model.load() }
        .sheet(isPresented: $showConfidence) { RatingsConfidenceSheet() }
        .accessibilityIdentifier("my-rating-root")
    }

    private func ratingHero(_ submission: RatingSubmission) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(submission.confidenceTier == .provisional ? "PROVISIONAL RATING" : "COMMUNITY RATING").aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.accentGlow)
            Text(submission.currentRating.formatted(.number.precision(.fractionLength(0)))).aiscendTextStyle(.metric).monospacedDigit()
            HStack { AIscendBadge(title: submission.confidenceTier.title, symbol: "chart.line.uptrend.xyaxis", style: .accent); Spacer(); Text(submission.status.title).aiscendTextStyle(.caption) }
        }.padding(AIscendTheme.Spacing.xLarge).frame(maxWidth: .infinity, alignment: .leading).aiscendPanel(.hero)
    }

    private func metrics(_ submission: RatingSubmission) -> some View {
        LazyVGrid(columns: [.init(.flexible()), .init(.flexible())], spacing: 12) {
            RatingsMetricTile(label: "Comparisons", value: "\(submission.completedComparisons)")
            RatingsMetricTile(label: "Wins / losses", value: "\(submission.wins) / \(submission.losses)")
        }
    }

    private var historyCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack { Text("Rating history").aiscendTextStyle(.cardTitle); Spacer(); Picker("Range", selection: $model.range) { ForEach(RatingsHistoryRange.allCases) { Text($0.rawValue).tag($0) } }.labelsHidden().tint(AIscendTheme.Colors.accentGlow) }
            if model.filteredHistory.count >= 2 {
                Chart(model.filteredHistory) { point in
                    LineMark(x: .value("Date", point.timestamp), y: .value("Rating", point.rating)).foregroundStyle(AIscendTheme.Colors.accentGlow).interpolationMethod(.catmullRom)
                    PointMark(x: .value("Date", point.timestamp), y: .value("Rating", point.rating)).foregroundStyle(AIscendTheme.Colors.accentMint)
                }.chartYAxis { AxisMarks(position: .leading) }.frame(height: 210).accessibilityLabel("Rating history chart with \(model.filteredHistory.count) points")
                VStack(spacing: 8) {
                    ForEach(model.filteredHistory.suffix(4).reversed()) { point in HStack { Text(point.timestamp, style: .date); Spacer(); Text(point.rating.formatted(.number.precision(.fractionLength(0)))); if let delta = point.delta { Text(delta >= 0 ? "+\(delta.formatted(.number.precision(.fractionLength(1))))" : delta.formatted(.number.precision(.fractionLength(1)))).foregroundStyle(delta >= 0 ? AIscendTheme.Colors.success : AIscendTheme.Colors.textMuted) } }.font(.caption).monospacedDigit() }
                }
            } else { RatingsEmptyState(title: "Insufficient comparisons", detail: "A rating trend appears after at least two history points. One result is not interpreted as a trend.", symbol: "chart.xyaxis.line") }
        }.padding(AIscendTheme.Spacing.large).aiscendPanel(.standard)
    }
}

private struct RatingsMetricTile: View {
    let label: String; let value: String
    var body: some View { VStack(alignment: .leading, spacing: 6) { Text(label).aiscendTextStyle(.caption); Text(value).aiscendTextStyle(.cardTitle).minimumScaleFactor(0.75) }.padding(16).frame(maxWidth: .infinity, minHeight: 82, alignment: .leading).aiscendPanel(.muted).accessibilityElement(children: .combine) }
}

struct RatingsConfidenceSheet: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    ForEach([RatingConfidenceTier.provisional, .developing, .established]) { tier in AIscendPreferenceCard(title: tier.title, subtitle: tier.explanation, symbol: tier == .established ? "checkmark.seal.fill" : "waveform.path.ecg", accent: tier == .established ? .mint : .sky) { EmptyView() } }
                    Text("Thresholds are applied by the server and may change as the Ratings system is calibrated.").aiscendTextStyle(.caption)
                }.padding(24)
            }.background(AIscendBackdrop()).navigationTitle("Confidence tiers").toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }.presentationDetents([.medium, .large])
    }
}

struct RatingsSubmissionSettingsView: View {
    @Bindable var model: RatingsSubmissionSettingsViewModel
    let onDeleted: () -> Void
    let onReplace: () -> Void
    @State private var showDelete = false
    @State private var showReplace = false

    var body: some View {
        ZStack {
            AIscendBackdrop()
            ScrollView {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    preview
                    AIscendPreferenceCard(title: "Participation", subtitle: model.submission.status.title, symbol: "pause.circle.fill", accent: .sky) {
                        Button { Task { await model.setPaused(model.submission.status == .active) } } label: { AIscendButtonLabel(title: model.submission.status == .paused ? "Resume participation" : "Pause participation", leadingSymbol: model.submission.status == .paused ? "play.fill" : "pause.fill") }.buttonStyle(AIscendButtonStyle(variant: .secondary)).disabled(model.isWorking)
                    }
                    visibility
                    privacy
                    Button { showReplace = true } label: { AIscendButtonLabel(title: "Manage Ratings photo", leadingSymbol: "arrow.triangle.2.circlepath.camera", trailingSymbol: "arrow.right") }.buttonStyle(AIscendButtonStyle(variant: .secondary))
                    Button { showDelete = true } label: { AIscendButtonLabel(title: "Delete Ratings submission", leadingSymbol: "trash.fill") }.buttonStyle(AIscendButtonStyle(variant: .destructive)).accessibilityIdentifier("ratings-delete-submission")
                    if let error = model.errorMessage { Text(error).aiscendTextStyle(.caption, color: AIscendTheme.Colors.error) }
                }.padding(AIscendTheme.Spacing.screenInset)
            }
        }
        .navigationTitle("Submission Settings").navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showDelete) { RatingsDeleteConfirmation(isWorking: model.isWorking) { if await model.delete() { showDelete = false; onDeleted() } } }
        .confirmationDialog("Open photo manager?", isPresented: $showReplace, titleVisibility: .visible) {
            Button("Manage Ratings photo") { onReplace() }
            Button("Cancel", role: .cancel) {}
        } message: { Text("The photo manager checks the authoritative seven-day cooldown before allowing a replacement.") }
    }

    @ViewBuilder private var preview: some View {
        if let url = model.submission.displayImageURL ?? model.submission.thumbnailURL {
            RatingsRemoteImage(url: url, accessibilityLabel: "Your active Ratings image").frame(maxWidth: .infinity).aspectRatio(3/4, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 24))
        } else { RatingsEmptyState(title: "Image preview unavailable", detail: "The private signed preview could not be loaded. This does not change your submission status.", symbol: "photo") }
    }

    private var visibility: some View {
        AIscendPreferenceCard(title: "Visibility", subtitle: model.submission.visibility.detail, symbol: "eye.fill", accent: .sky) {
            Picker("Visibility", selection: Binding(get: { model.submission.visibility }, set: { value in Task { await model.setVisibility(value) } })) { ForEach(RatingsVisibilityMode.allCases) { Text($0.title).tag($0) } }.pickerStyle(.menu).tint(AIscendTheme.Colors.accentGlow)
        }
    }

    private var privacy: some View {
        AIscendPreferenceCard(title: "Public projection", subtitle: "Hidden values are never filled in by the app.", symbol: "lock.shield.fill", accent: .mint) {
            RatingsPrivacyToggle(title: "Show exact rating", value: privacyBinding(\.showExactRating))
            RatingsPrivacyToggle(title: "Show comparison count", value: privacyBinding(\.showVoteCount))
            RatingsPrivacyToggle(title: "Allow profile discovery", value: privacyBinding(\.allowProfileDiscovery))
        }
    }

    private func privacyBinding(_ keyPath: WritableKeyPath<RatingsPrivacySettings, Bool>) -> Binding<Bool> {
        Binding(get: { model.profile.privacySettings[keyPath: keyPath] }, set: { newValue in
            var settings = model.profile.privacySettings; settings[keyPath: keyPath] = newValue
            Task { await model.savePrivacy(settings) }
        })
    }
}

private struct RatingsPrivacyToggle: View {
    let title: String; @Binding var value: Bool
    var body: some View { Toggle(title, isOn: $value).tint(AIscendTheme.Colors.accentPrimary).font(.body).foregroundStyle(AIscendTheme.Colors.textPrimary) }
}

private struct RatingsDeleteConfirmation: View {
    let isWorking: Bool
    let delete: () async -> Void
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        ZStack {
            AIscendBackdrop()
            VStack(spacing: 20) {
                Image(systemName: "trash.slash.fill").font(.system(size: 46)).foregroundStyle(AIscendTheme.Colors.error)
                Text("Delete Ratings submission?").aiscendTextStyle(.sectionTitle).multilineTextAlignment(.center)
                Text("Your image will be removed from future comparisons. This action cannot be undone.").aiscendTextStyle(.body).multilineTextAlignment(.center)
                Button { Task { await delete() } } label: { if isWorking { SwiftUI.ProgressView() } else { Text("Permanently delete") } }.buttonStyle(AIscendButtonStyle(variant: .destructive)).disabled(isWorking).accessibilityIdentifier("ratings-confirm-delete")
                Button("Cancel") { dismiss() }.buttonStyle(AIscendButtonStyle(variant: .secondary))
            }.padding(28)
        }.presentationDetents([.medium])
    }
}

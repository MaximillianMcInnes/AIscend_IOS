import SwiftUI

enum RatingsRoute: Hashable {
    case vote, leaderboard, myRating, submissionSettings, upload, safety
}

struct RatingsRootView: View {
    private let service: any RatingsServiceProtocol
    @State private var homeModel: RatingsHomeViewModel
    @State private var showOnboarding: Bool
    @State private var pendingRoute: RatingsRoute?
    @State private var path: [RatingsRoute] = []
    @AppStorage("aiscend.ratings.onboarding.v1") private var localOnboardingCompleted = false

    init(service: any RatingsServiceProtocol = RatingsAPIService()) {
        self.service = service
        _homeModel = State(initialValue: RatingsHomeViewModel(service: service))
        _showOnboarding = State(initialValue: false)
    }

    var body: some View {
        screenBody.aiscendScreen("ratings")
    }

    @ViewBuilder
    private var screenBody: some View {
        NavigationStack(path: $path) {
            RatingsHomeView(model: homeModel, navigate: navigate)
                .navigationDestination(for: RatingsRoute.self) { route in
                    destination(route)
                }
        }
        .task {
            await homeModel.load()
            if !localOnboardingCompleted && homeModel.profile?.onboardingCompleted != true { showOnboarding = true }
        }
        .fullScreenCover(isPresented: $showOnboarding) {
            RatingsOnboardingView {
                localOnboardingCompleted = true
                showOnboarding = false
                if let pendingRoute { path.append(pendingRoute); self.pendingRoute = nil }
            }
        }
    }

    private func navigate(_ route: RatingsRoute) {
        if (route == .vote || route == .upload), !localOnboardingCompleted, homeModel.profile?.onboardingCompleted != true {
            pendingRoute = route; showOnboarding = true
        } else { path.append(route) }
    }

    @ViewBuilder
    private func destination(_ route: RatingsRoute) -> some View {
        switch route {
        case .vote: RatingsBattleView(model: RatingsBattleViewModel())
        case .leaderboard:
            RatingsEmptyState(
                title: "Ranking coming soon",
                detail: "Community ratings and voting remain available while standings are being prepared.",
                symbol: "trophy"
            )
        case .myRating: MyRatingView(model: MyRatingViewModel(service: service)) { path.append(.submissionSettings) }
        case .upload: RatingsPhotoManagerView(model: RatingsPhotoManagerViewModel())
        case .safety: RatingsSafetyView()
        case .submissionSettings:
            if let profile = homeModel.profile, let submission = homeModel.submission {
                RatingsSubmissionSettingsView(model: RatingsSubmissionSettingsViewModel(profile: profile, submission: submission, service: service)) {
                    path.removeAll(); Task { await homeModel.load() }
                } onReplace: { path.append(.upload) }
            } else { RatingsEmptyState(title: "No active submission", detail: "Upload a photo before opening submission settings.", symbol: "photo.badge.plus") }
        }
    }
}

struct RatingsHomeView: View {
    @Bindable var model: RatingsHomeViewModel
    let navigate: (RatingsRoute) -> Void

    var body: some View {
        ZStack {
            AIscendBackdrop()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    AIscendSectionHeader(
                        eyebrow: "Community",
                        title: "Ratings",
                        subtitle: "Preference-based comparisons with privacy and safety controls built in.",
                        prominence: .hero
                    )
                    RatingsBrandPill()
                        .frame(maxWidth: .infinity)
                    summary
                    actions
                    if let submission = model.submission { statusCard(submission) }
                    safetyCard
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.vertical, AIscendTheme.Spacing.xLarge)
            }
            .refreshable { await model.load() }
        }
        .navigationTitle("Ratings Home")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("ratings-home-root")
    }

    @ViewBuilder private var summary: some View {
        if model.isLoading && model.profile == nil {
            RatingsSummarySkeleton()
        } else if let submission = model.submission {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(submission.confidenceTier == .provisional ? "PROVISIONAL RATING" : "COMMUNITY RATING")
                            .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.accentGlow)
                        Text(submission.currentRating.formatted(.number.precision(.fractionLength(0))))
                            .aiscendTextStyle(.metric)
                    }
                    Spacer()
                    AIscendBadge(title: submission.confidenceTier.title, symbol: "waveform.path.ecg", style: .accent)
                }
                AIscendStatChip(title: "Comparisons", value: "\(submission.completedComparisons)", symbol: "arrow.left.arrow.right", accent: .sky)
                RatingsTrendPreview(points: [])
            }
            .padding(AIscendTheme.Spacing.large)
            .aiscendPanel(.hero)
            .contentShape(Rectangle())
            .onTapGesture { navigate(.myRating) }
            .accessibilityHint("Opens your detailed rating")
        } else if let error = model.errorMessage {
            RatingsEmptyState(title: "Network unavailable", detail: error, symbol: "wifi.exclamationmark", retry: { Task { await model.load() } })
        } else {
            RatingsEmptyState(title: "No active submission", detail: "Upload a photo to enter the ratings pool.", symbol: "person.crop.rectangle.badge.plus") {
                navigate(.upload)
            }
        }
    }

    private var actions: some View {
        VStack(spacing: AIscendTheme.Spacing.small) {
            Button { navigate(.vote) } label: { AIscendButtonLabel(title: "Start voting", leadingSymbol: "rectangle.split.2x1", trailingSymbol: "arrow.right") }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
                .accessibilityIdentifier("ratings-start-voting")
            HStack(spacing: AIscendTheme.Spacing.small) {
                RatingsComingSoonAction()
                RatingsCompactAction(title: model.submission == nil ? "Upload" : "My rating", symbol: model.submission == nil ? "photo.badge.plus" : "chart.xyaxis.line") { navigate(model.submission == nil ? .upload : .myRating) }
            }
        }
    }

    private func statusCard(_ submission: RatingSubmission) -> some View {
        AIscendPreferenceCard(title: "Submission", subtitle: submission.status.title, symbol: "person.crop.rectangle", accent: submission.status == .active ? .mint : .dawn) {
            Text(submission.status == .active ? "Your approved photo can appear in eligible comparisons." : statusDetail(submission.status))
                .aiscendTextStyle(.secondaryBody)
            Button("Manage submission") { navigate(.submissionSettings) }
                .foregroundStyle(AIscendTheme.Colors.accentGlow)
                .accessibilityIdentifier("ratings-manage-submission")
        }
    }

    private var safetyCard: some View {
        Button { navigate(.safety) } label: {
            HStack(spacing: 14) {
                AIscendIconOrb(symbol: "shield.lefthalf.filled", accent: .sky, size: 44)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Safety & privacy").aiscendTextStyle(.cardTitle)
                    Text("Subjectivity, reporting, blocking and control over your photo.").aiscendTextStyle(.secondaryBody)
                }
                Spacer(); Image(systemName: "chevron.right").foregroundStyle(AIscendTheme.Colors.textMuted)
            }.padding(AIscendTheme.Spacing.large).aiscendPanel(.muted)
        }.buttonStyle(.plain)
    }

    private func statusDetail(_ status: RatingSubmissionStatus) -> String {
        switch status {
        case .processing, .pendingUpload: "Checking that the photo meets the Ratings guidelines."
        case .pendingModeration: "The photo is waiting for a safety review."
        case .paused: "Your photo is not being shown in new comparisons."
        case .rejected: "This photo did not meet the Ratings submission guidelines."
        default: "This submission is not currently in the Ratings pool."
        }
    }
}

private struct RatingsComingSoonAction: View {
    var body: some View {
        VStack(spacing: 3) {
            Label("Ranking", systemImage: "trophy.fill")
                .font(.subheadline.weight(.semibold))
            Text("Coming Soon")
                .font(.caption2.weight(.bold))
        }
        .foregroundStyle(AIscendTheme.Colors.textMuted)
        .frame(maxWidth: .infinity, minHeight: 64)
        .background(AIscendTheme.Colors.surfaceMuted.opacity(0.72), in: RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 1))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Ranking, coming soon")
        .accessibilityIdentifier("ratings-home-ranking-coming-soon")
    }
}

struct RatingsOnboardingView: View {
    @State private var acknowledgements = RatingsAcknowledgements()
    let completion: () -> Void

    var body: some View {
        ZStack {
            AIscendBackdrop()
            ScrollView {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    AIscendSectionHeader(eyebrow: "Before you begin", title: "Community preferences, not personal worth", subtitle: "Approved photos are compared by eligible AIscend users. Results are subjective and can fluctuate.", prominence: .hero)
                    VStack(alignment: .leading, spacing: 12) {
                        RatingsInfoRow(symbol: "person.crop.rectangle", text: "Upload only yourself. Ratings is for adults aged 18 and over.")
                        RatingsInfoRow(symbol: "hand.raised.fill", text: "Abusive voting and manipulation are prohibited.")
                        RatingsInfoRow(symbol: "pause.circle.fill", text: "Pause or delete your submission whenever you choose.")
                        RatingsInfoRow(symbol: "exclamationmark.bubble.fill", text: "Report inappropriate content and block users from any comparison.")
                    }.padding(AIscendTheme.Spacing.large).aiscendPanel(.muted)
                    VStack(spacing: 0) {
                        RatingsAcknowledgementToggle(text: "I am at least 18 years old.", isOn: $acknowledgements.isAdult)
                        RatingsAcknowledgementToggle(text: "I will upload only a photo of myself.", isOn: $acknowledgements.ownsPhoto)
                        RatingsAcknowledgementToggle(text: "I understand that community ratings are subjective and may fluctuate.", isOn: $acknowledgements.understandsSubjectivity)
                        RatingsAcknowledgementToggle(text: "I consent to my approved image being shown to eligible AIscend users for comparisons.", isOn: $acknowledgements.consentsToDisplay)
                    }.padding(.horizontal, 18).aiscendPanel(.standard)
                    Button {
                        AnalyticsManager.logRaw("ratings_onboarding_completed", parameters: ["consent_version": RatingsAPIService.consentVersion])
                        completion()
                    } label: { AIscendButtonLabel(title: "Continue to Ratings", trailingSymbol: "arrow.right") }
                    .buttonStyle(AIscendButtonStyle(variant: .primary))
                    .disabled(!acknowledgements.isComplete)
                    .opacity(acknowledgements.isComplete ? 1 : 0.45)
                    .accessibilityIdentifier("ratings-onboarding-continue")
                }.padding(AIscendTheme.Spacing.screenInset)
            }
        }
        .onAppear { AnalyticsManager.logRaw("ratings_onboarding_started") }
    }
}

struct RatingsSafetyView: View {
    private let items = [
        ("heart.text.square.fill", "Ratings are subjective", "Community preferences fluctuate and are not a measure of your value, health or future."),
        ("person.crop.rectangle", "Self-submissions only", "Upload only yourself. Minors are not permitted in Ratings."),
        ("pause.circle.fill", "You stay in control", "Pause participation or permanently delete your photo from future comparisons."),
        ("exclamationmark.bubble.fill", "Report and block", "Report inappropriate images or block an uploader. We do not disclose private enforcement outcomes."),
        ("shield.checkered", "Fair participation", "Coordinated voting, automation and manipulation are prohibited.")
    ]
    var body: some View {
        ZStack {
            AIscendBackdrop()
            ScrollView {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    AIscendSectionHeader(eyebrow: "Ratings Safety", title: "Your worth is not a ranking", subtitle: "Use Ratings only when it feels constructive for you.", prominence: .hero)
                    ForEach(items, id: \.1) { item in AIscendPreferenceCard(title: item.1, subtitle: item.2, symbol: item.0, accent: .sky) { EmptyView() } }
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Need a break?").aiscendTextStyle(.cardTitle)
                        Text("Pause your submission or step away from voting. If ratings are affecting your self-esteem or wellbeing, talk with someone you trust or a qualified support service in your area.").aiscendTextStyle(.body)
                    }.padding(AIscendTheme.Spacing.large).aiscendPanel(.muted)
                }.padding(AIscendTheme.Spacing.screenInset)
            }
        }.navigationTitle("Ratings Safety").navigationBarTitleDisplayMode(.inline)
    }
}

struct RatingsEmptyState: View {
    let title: String
    let detail: String
    let symbol: String
    var retry: (() -> Void)? = nil
    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: symbol).font(.system(size: 32)).foregroundStyle(AIscendTheme.Colors.accentGlow)
            Text(title).aiscendTextStyle(.cardTitle).multilineTextAlignment(.center)
            Text(detail).aiscendTextStyle(.body).multilineTextAlignment(.center)
            if let retry { Button("Try again", action: retry).buttonStyle(AIscendButtonStyle(variant: .secondary)) }
        }.padding(AIscendTheme.Spacing.large).frame(maxWidth: .infinity).aiscendPanel(.standard)
    }
}

private struct RatingsCompactAction: View {
    let title: String; let symbol: String; let action: () -> Void
    var body: some View { Button(action: action) { Label(title, systemImage: symbol).frame(maxWidth: .infinity) }.buttonStyle(AIscendButtonStyle(variant: .secondary)) }
}

private struct RatingsInfoRow: View {
    let symbol: String; let text: String
    var body: some View { HStack(alignment: .top, spacing: 12) { Image(systemName: symbol).foregroundStyle(AIscendTheme.Colors.accentGlow).frame(width: 24); Text(text).aiscendTextStyle(.body) }.accessibilityElement(children: .combine) }
}

private struct RatingsAcknowledgementToggle: View {
    let text: String; @Binding var isOn: Bool
    var body: some View { Toggle(isOn: $isOn) { Text(text).aiscendTextStyle(.body).fixedSize(horizontal: false, vertical: true) }.tint(AIscendTheme.Colors.accentPrimary).padding(.vertical, 14) }
}

struct RatingsTrendPreview: View {
    let points: [RatingHistoryPoint]
    var body: some View {
        HStack { Image(systemName: "chart.xyaxis.line").foregroundStyle(AIscendTheme.Colors.accentMint); Text(points.count < 2 ? "Trend appears after more rating activity" : "Recent rating trend").aiscendTextStyle(.caption); Spacer() }
            .padding(12).background(RoundedRectangle(cornerRadius: 14).fill(AIscendTheme.Colors.surfaceMuted.opacity(0.7)))
    }
}

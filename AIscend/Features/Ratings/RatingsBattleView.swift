import SwiftUI

struct RatingsBattleView: View {
    @Bindable var model: RatingsBattleViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var networkMonitor = NetworkStatusMonitor()
    @State private var dragOffset: CGFloat = 0

    var body: some View {
        ZStack {
            AIscendBackdrop()
            VStack(spacing: AIscendTheme.Spacing.medium) {
                header
                content
            }
            .padding(.horizontal, AIscendTheme.Spacing.screenInset)
            .padding(.bottom, 18)
        }
        .navigationTitle("Ratings Battle")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            model.setNetworkAvailable(networkMonitor.isOnline)
            model.start()
        }
        .onChange(of: networkMonitor.isOnline) { _, isOnline in
            model.setNetworkAvailable(isOnline)
        }
        .onDisappear { model.cancel() }
        .accessibilityIdentifier("ratings-battle-root")
    }

    private var header: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("FACE COMPARISON")
                    .aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.accentGlow)
                Text("\(model.sessionVoteCount) server-confirmed votes")
                    .aiscendTextStyle(.caption)
            }
            Spacer()
            Label(
                model.isNetworkAvailable ? "Online" : "Offline",
                systemImage: model.isNetworkAvailable ? "wifi" : "wifi.slash"
            )
            .font(.caption.weight(.semibold))
            .foregroundStyle(
                model.isNetworkAvailable
                    ? AIscendTheme.Colors.success
                    : AIscendTheme.Colors.error
            )
            .accessibilityLabel(
                model.isNetworkAvailable
                    ? "Voting server available"
                    : "Voting server unavailable"
            )
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.state {
        case .idle, .loading:
            Spacer()
            VStack(spacing: 14) {
                SwiftUI.ProgressView().tint(AIscendTheme.Colors.accentGlow)
                Text("Finding a balanced comparison…").aiscendTextStyle(.body)
                Text("Loading a small eligible candidate pool")
                    .aiscendTextStyle(.caption)
            }
            Spacer()
        case .ready(let pair):
            battle(pair, selectedSide: nil, inputLocked: false)
        case .submitting(let pair, let selectedSide):
            battle(pair, selectedSide: selectedSide, inputLocked: true)
        case .empty:
            Spacer()
            RatingsEmptyState(
                title: "Not enough eligible people",
                detail: "There are not enough active Ratings photos for a fresh pair. Try again later.",
                symbol: "person.2.slash",
                retry: model.loadNext
            )
            Spacer()
        case .offline:
            Spacer()
            RatingsEmptyState(
                title: "Voting is offline",
                detail: "An active Firestore connection is required. Elo votes are never calculated or queued offline.",
                symbol: "wifi.slash",
                retry: model.loadNext
            )
            Spacer()
        case .rateLimited(let until, let signals):
            Spacer()
            rateLimitState(until: until, signals: signals)
            Spacer()
        case .failed(let message):
            Spacer()
            RatingsEmptyState(
                title: "Vote not confirmed",
                detail: message,
                symbol: "exclamationmark.arrow.triangle.2.circlepath",
                retry: model.retryPendingVote
            )
            Spacer()
        }
    }

    private func battle(
        _ pair: RatingsBattlePair,
        selectedSide: RatingsBattleSide?,
        inputLocked: Bool
    ) -> some View {
        VStack(spacing: 16) {
            Spacer(minLength: 0)
            VStack(spacing: 5) {
                Text("Who wins this comparison?")
                    .aiscendTextStyle(.sectionTitle)
                    .multilineTextAlignment(.center)
                Text("Tap a portrait, or swipe toward your choice")
                    .aiscendTextStyle(.caption)
                    .multilineTextAlignment(.center)
            }

            GeometryReader { proxy in
                let cardWidth = max(130, (proxy.size.width - 12) / 2)
                HStack(spacing: 12) {
                    candidateCard(
                        pair.left,
                        side: .left,
                        width: cardWidth,
                        selectedSide: selectedSide,
                        inputLocked: inputLocked
                    )
                    candidateCard(
                        pair.right,
                        side: .right,
                        width: cardWidth,
                        selectedSide: selectedSide,
                        inputLocked: inputLocked
                    )
                }
                .offset(x: dragOffset)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 24)
                        .onChanged { value in
                            guard !inputLocked else { return }
                            dragOffset = min(max(value.translation.width, -100), 100)
                        }
                        .onEnded { value in
                            guard !inputLocked else { return }
                            if value.translation.width <= -70 {
                                castVote(.left)
                            } else if value.translation.width >= 70 {
                                castVote(.right)
                            }
                            withAnimation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.84)) {
                                dragOffset = 0
                            }
                        }
                )
            }
            .frame(maxHeight: 470)
            .aspectRatio(0.78, contentMode: .fit)

            if inputLocked {
                HStack(spacing: 9) {
                    SwiftUI.ProgressView().tint(AIscendTheme.Colors.accentGlow)
                    Text("Confirming Elo transaction and preparing the next pair…")
                        .aiscendTextStyle(.caption)
                }
                .accessibilityLabel("Confirming vote with Firestore")
            } else {
                HStack(spacing: 12) {
                    sideButton("Choose left", symbol: "arrow.left", side: .left)
                    sideButton("Choose right", symbol: "arrow.right", side: .right)
                }
            }

            Text("Placement is randomized. Your own Elo helps choose candidates but is never changed by votes you cast.")
                .aiscendTextStyle(.caption)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 8)
            Spacer(minLength: 0)
        }
    }

    private func candidateCard(
        _ candidate: RatingsBattleCandidate,
        side: RatingsBattleSide,
        width: CGFloat,
        selectedSide: RatingsBattleSide?,
        inputLocked: Bool
    ) -> some View {
        let isWinner = selectedSide == side
        let isUnselected = selectedSide != nil && !isWinner
        return Button {
            castVote(side)
        } label: {
            ZStack(alignment: .topTrailing) {
                RatingsRemoteImage(
                    url: candidate.imageURL,
                    accessibilityLabel: side == .left
                        ? "Left Ratings candidate"
                        : "Right Ratings candidate"
                )
                .frame(width: width)
                .aspectRatio(3 / 4, contentMode: .fill)
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .stroke(
                            isWinner
                                ? AIscendTheme.Colors.success
                                : AIscendTheme.Colors.borderStrong,
                            lineWidth: isWinner ? 3 : 1
                        )
                )
                .shadow(
                    color: isWinner ? AIscendTheme.Colors.success.opacity(0.28) : .clear,
                    radius: 18,
                    y: 8
                )

                if isWinner {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 34, weight: .bold))
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, AIscendTheme.Colors.success)
                        .padding(12)
                        .transition(.scale.combined(with: .opacity))
                        .accessibilityHidden(true)
                }
            }
            .scaleEffect(isWinner ? 1.035 : 1)
            .opacity(isUnselected ? 0.48 : 1)
            .animation(
                reduceMotion ? nil : .spring(response: 0.26, dampingFraction: 0.76),
                value: selectedSide
            )
        }
        .buttonStyle(.plain)
        .disabled(inputLocked || !model.isNetworkAvailable)
        .accessibilityLabel(side == .left ? "Choose left portrait" : "Choose right portrait")
        .accessibilityHint("Submits a server-confirmed Ratings vote")
    }

    private func sideButton(
        _ title: String,
        symbol: String,
        side: RatingsBattleSide
    ) -> some View {
        Button {
            castVote(side)
        } label: {
            Label(title, systemImage: symbol)
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 50)
        }
        .buttonStyle(AIscendButtonStyle(variant: .primary))
        .disabled(!model.isNetworkAvailable)
        .accessibilityIdentifier(side == .left ? "ratings-battle-left" : "ratings-battle-right")
    }

    private func rateLimitState(
        until: Date,
        signals: [RatingsAbuseSignal]
    ) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let remaining = max(0, until.timeIntervalSince(context.date))
            VStack(spacing: 16) {
                Image(systemName: "clock.badge.exclamationmark")
                    .font(.system(size: 42, weight: .semibold))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                Text("Voting temporarily paused").aiscendTextStyle(.sectionTitle)
                Text("Available again \(until.formatted(date: .abbreviated, time: .standard))")
                    .aiscendTextStyle(.body)
                    .multilineTextAlignment(.center)
                Text(Self.durationText(remaining))
                    .font(.title3.monospacedDigit().weight(.bold))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                Text(rateLimitExplanation(signals))
                    .aiscendTextStyle(.caption)
                    .multilineTextAlignment(.center)
                Button("Check availability") { model.loadNext() }
                    .buttonStyle(AIscendButtonStyle(variant: .secondary))
                    .disabled(remaining > 0)
            }
            .padding(24)
            .aiscendPanel(.hero)
        }
    }

    private func castVote(_ side: RatingsBattleSide) {
        #if canImport(UIKit)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        #endif
        withAnimation(reduceMotion ? nil : .spring(response: 0.25, dampingFraction: 0.78)) {
            model.vote(on: side)
        }
    }

    private func rateLimitExplanation(_ signals: [RatingsAbuseSignal]) -> String {
        "A temporary cooldown protects Ratings when activity looks unusually fast or repetitive. Your choice was still recorded, but suspicious activity does not influence Elo."
    }

    private static func durationText(_ interval: TimeInterval) -> String {
        let seconds = max(0, Int(interval.rounded(.up)))
        let hours = seconds / 3600
        let minutes = (seconds % 3600) / 60
        let remainingSeconds = seconds % 60
        if hours > 0 {
            return String(format: "%02dh %02dm %02ds", hours, minutes, remainingSeconds)
        }
        return String(format: "%02dm %02ds", minutes, remainingSeconds)
    }
}

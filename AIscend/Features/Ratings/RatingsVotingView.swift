import SwiftUI
import UIKit

struct RatingsVotingView: View {
    @Bindable var model: RatingsVotingViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dragOffset: CGFloat = 0
    @State private var reportCandidate: RatingCandidate?
    @State private var blockCandidate: RatingCandidate?
    @State private var showSafety = false

    var body: some View {
        ZStack {
            AIscendBackdrop()
            VStack(spacing: AIscendTheme.Spacing.medium) {
                sessionHeader
                content
            }.padding(.horizontal, AIscendTheme.Spacing.screenInset).padding(.bottom, 18)
            if model.shouldOfferPause { pauseOverlay }
        }
        .navigationTitle("Vote")
        .navigationBarTitleDisplayMode(.inline)
        .task { if model.state == .idle { model.start() } }
        .onDisappear { model.cancel() }
        .sheet(item: $reportCandidate) { candidate in RatingsReportSheet(candidate: candidate) { category, details in await model.report(candidate: candidate, category: category, details: details) } }
        .sheet(isPresented: $showSafety) { NavigationStack { RatingsSafetyView() } }
        .confirmationDialog("Block this uploader?", isPresented: Binding(get: { blockCandidate != nil }, set: { if !$0 { blockCandidate = nil } }), titleVisibility: .visible) {
            Button("Block user", role: .destructive) { if let candidate = blockCandidate { Task { _ = await model.block(candidate: candidate) }; blockCandidate = nil } }
            Button("Cancel", role: .cancel) { blockCandidate = nil }
        } message: { Text("You will no longer see each other in Ratings.") }
        .accessibilityIdentifier("ratings-voting-root")
    }

    private var sessionHeader: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("VOTING SESSION").aiscendTextStyle(.eyebrow, color: AIscendTheme.Colors.accentGlow)
                Text("\(model.sessionVoteCount) comparisons completed").aiscendTextStyle(.caption)
            }
            Spacer()
            Button { showSafety = true } label: { Image(systemName: "shield.fill").frame(width: 44, height: 44) }.accessibilityLabel("Ratings safety")
            Button { model.stop(); dismiss() } label: { Text("Stop").fontWeight(.semibold).frame(minWidth: 44, minHeight: 44) }.accessibilityLabel("Stop voting session")
        }.foregroundStyle(AIscendTheme.Colors.textPrimary)
    }

    @ViewBuilder private var content: some View {
        switch model.state {
        case .idle, .loading:
            Spacer(); SwiftUI.ProgressView().tint(AIscendTheme.Colors.accentGlow); Text("Finding an eligible comparison…").aiscendTextStyle(.body); Spacer()
        case .ready(let comparison): comparisonView(comparison, inputLocked: false)
        case .submitting:
            if let comparison = model.pendingVote?.comparison { comparisonView(comparison, inputLocked: true) }
            else { Spacer(); SwiftUI.ProgressView().tint(AIscendTheme.Colors.accentGlow); Spacer() }
        case .empty:
            Spacer(); RatingsEmptyState(title: "No comparisons available", detail: "There isn’t an eligible pair for you right now. Take a break and check again later.", symbol: "rectangle.split.2x1") { model.loadNext() }; Spacer()
        case .failed(let message):
            Spacer(); RatingsEmptyState(title: "Vote not sent", detail: message, symbol: "wifi.exclamationmark") { model.retryPendingVote() }; Spacer()
        }
    }

    private func comparisonView(_ comparison: RatingComparison, inputLocked: Bool) -> some View {
        VStack(spacing: 16) {
            Text("Which photo do you prefer?").aiscendTextStyle(.sectionTitle).multilineTextAlignment(.center)
            Text("Choose the photo you prefer in this pairing. Exact ratings are hidden to reduce bias.").aiscendTextStyle(.caption).multilineTextAlignment(.center)
            HStack(alignment: .top, spacing: 12) {
                candidateCard(comparison.submissionA, side: .left, inputLocked: inputLocked)
                candidateCard(comparison.submissionB, side: .right, inputLocked: inputLocked)
            }
            .offset(x: dragOffset)
            .animation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.82), value: dragOffset)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 25).onChanged { value in guard !inputLocked else { return }; dragOffset = min(max(value.translation.width, -90), 90) }.onEnded { value in
                guard !inputLocked else { return }
                let threshold: CGFloat = 70
                if value.translation.width <= -threshold { model.vote(side: .left) }
                else if value.translation.width >= threshold { model.vote(side: .right) }
                dragOffset = 0
            })
            HStack(spacing: 10) {
                voteButton(title: "Prefer left", symbol: "arrow.left", side: .left, locked: inputLocked)
                Button { model.skip() } label: { VStack(spacing: 4) { Image(systemName: "minus.circle.fill"); Text("Cannot decide").font(.caption).fontWeight(.semibold) }.frame(maxWidth: .infinity, minHeight: 58) }.buttonStyle(.bordered).tint(AIscendTheme.Colors.textSecondary).disabled(inputLocked).accessibilityIdentifier("ratings-skip")
                voteButton(title: "Prefer right", symbol: "arrow.right", side: .right, locked: inputLocked)
            }
            if inputLocked { HStack { SwiftUI.ProgressView(); Text("Waiting for server acceptance…") }.aiscendTextStyle(.caption).accessibilityLabel("Submitting vote") }
            if let confirmation = model.lastConfirmation { Text(confirmation).aiscendTextStyle(.caption, color: AIscendTheme.Colors.success).multilineTextAlignment(.center) }
        }
    }

    private func candidateCard(_ candidate: RatingCandidate, side: RatingCandidateSide, inputLocked: Bool) -> some View {
        VStack(spacing: 9) {
            Button { model.vote(side: side) } label: {
                RatingsRemoteImage(url: candidate.imageURL, accessibilityLabel: side == .left ? "Left rating candidate" : "Right rating candidate")
                    .frame(maxWidth: .infinity).aspectRatio(3/4, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 22))
                    .overlay(RoundedRectangle(cornerRadius: 22).stroke(AIscendTheme.Colors.borderStrong))
            }
            .buttonStyle(.plain).disabled(inputLocked)
            .accessibilityLabel(side == .left ? "Prefer left candidate" : "Prefer right candidate")
            .accessibilityHint("Casts a preference vote after server confirmation")
            Menu {
                Button("I know this person") { model.skip(reason: .knownPerson) }
                Button("Image problem") { model.skip(reason: .imageProblem) }
                Button("Report image", role: .destructive) { reportCandidate = candidate }
                Button("Block user", role: .destructive) { blockCandidate = candidate }
            } label: { Label(side == .left ? "Left options" : "Right options", systemImage: "ellipsis.circle").font(.caption).frame(minHeight: 44) }
            .disabled(inputLocked)
        }.frame(maxWidth: .infinity)
    }

    private func voteButton(title: String, symbol: String, side: RatingCandidateSide, locked: Bool) -> some View {
        Button { model.vote(side: side) } label: { VStack(spacing: 4) { Image(systemName: symbol + ".circle.fill"); Text(title).font(.caption).fontWeight(.semibold) }.frame(maxWidth: .infinity, minHeight: 58) }
            .buttonStyle(.borderedProminent).tint(AIscendTheme.Colors.accentPrimary).disabled(locked).accessibilityIdentifier(side == .left ? "ratings-vote-left" : "ratings-vote-right")
    }

    private var pauseOverlay: some View {
        Color.black.opacity(0.6).ignoresSafeArea().overlay {
            VStack(spacing: 16) {
                Image(systemName: "checkmark.circle.fill").font(.system(size: 42)).foregroundStyle(AIscendTheme.Colors.success)
                Text("You have completed \(model.sessionVoteCount) comparisons.").aiscendTextStyle(.sectionTitle).multilineTextAlignment(.center)
                Text("Continue or take a break.").aiscendTextStyle(.body)
                Button("Continue") { model.continueAfterPause() }.buttonStyle(AIscendButtonStyle(variant: .primary))
                Button("Take a break") { model.stop(); dismiss() }.buttonStyle(AIscendButtonStyle(variant: .secondary))
            }.padding(28).aiscendPanel(.hero).padding(24)
        }.accessibilityAddTraits(.isModal)
    }
}

struct RatingsRemoteImage: View {
    let url: URL
    let accessibilityLabel: String
    @State private var image: UIImage?
    @State private var failed = false

    var body: some View {
        ZStack {
            AIscendTheme.Colors.surfaceMuted
            if let image { Image(uiImage: image).resizable().scaledToFill() }
            else if failed { Image(systemName: "photo").font(.largeTitle).foregroundStyle(AIscendTheme.Colors.textMuted) }
            else { SwiftUI.ProgressView().tint(AIscendTheme.Colors.accentGlow) }
        }
        .clipped()
        .task(id: url) {
            do { let data = try await RatingsEphemeralImageLoader.shared.data(for: url); guard !Task.isCancelled else { return }; image = UIImage(data: data) }
            catch is CancellationError { return }
            catch { failed = true }
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(accessibilityLabel)
    }
}

private struct RatingsReportSheet: View {
    let candidate: RatingCandidate
    let submit: (RatingReportCategory, String?) async -> Bool
    @Environment(\.dismiss) private var dismiss
    @State private var category: RatingReportCategory = .notUploader
    @State private var details = ""
    @State private var isSubmitting = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Reason") { Picker("Category", selection: $category) { ForEach(RatingReportCategory.allCases) { Text($0.title).tag($0) } }.pickerStyle(.inline) }
                Section("Optional details") {
                    TextEditor(text: $details).aiscendReplayMask().frame(minHeight: 100).onChange(of: details) { _, value in if value.count > 1000 { details = String(value.prefix(1000)) } }
                    Text("\(details.count)/1000").font(.caption).foregroundStyle(.secondary)
                }
                Section { Button { isSubmitting = true; Task { if await submit(category, details.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : details) { dismiss() }; isSubmitting = false } } label: { if isSubmitting { SwiftUI.ProgressView() } else { Text("Submit report") } }.disabled(isSubmitting) }
            }.navigationTitle("Report image").toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }.presentationDetents([.large])
    }
}

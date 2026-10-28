import SwiftUI

struct FeatureBoardView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var viewModel = FeatureBoardViewModel()
    @State private var showingAddRequest = false
    @State private var selectedRequest: FeatureRequest?

    var body: some View {
        NavigationStack {
            ZStack {
                AIscendBackdrop()

                VStack(spacing: AIscendTheme.Spacing.small) {
                    controls

                    if viewModel.isLoading && viewModel.requests.isEmpty {
                        Spacer()
                        SwiftUI.ProgressView().tint(AIscendTheme.Colors.accentGlow)
                        Spacer()
                    } else if viewModel.requests.isEmpty {
                        emptyState
                    } else {
                        list
                    }
                }
                .padding(.top, AIscendTheme.Spacing.small)
            }
            .navigationTitle("Feature board")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Close") { dismiss() }
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if viewModel.isAdmin {
                        Button {
                            viewModel.loadModerationQueue()
                            viewModel.showingModerationView = true
                        } label: {
                            Image(systemName: "shield.checkerboard")
                        }
                    }
                    Button {
                        showingAddRequest = true
                    } label: {
                        Image(systemName: "plus.circle.fill")
                    }
                }
            }
            .alert(
                "Something went wrong",
                isPresented: Binding(
                    get: { viewModel.errorMessage != nil },
                    set: { isPresented in if !isPresented { viewModel.errorMessage = nil } }
                ),
                presenting: viewModel.errorMessage
            ) { _ in
                Button("OK") { viewModel.errorMessage = nil }
            } message: { message in
                Text(message)
            }
        }
        .preferredColorScheme(.dark)
        .task { viewModel.start() }
        .sheet(isPresented: $showingAddRequest) {
            AddFeatureRequestView(viewModel: viewModel)
        }
        .sheet(item: $selectedRequest) { request in
            FeatureRequestDetailView(request: request, viewModel: viewModel)
        }
        .fullScreenCover(isPresented: $viewModel.showingModerationView) {
            FeatureModerationView(viewModel: viewModel)
        }
    }

    private var controls: some View {
        VStack(spacing: AIscendTheme.Spacing.xSmall) {
            Picker("Sort", selection: Binding(get: { viewModel.sort }, set: { viewModel.select(sort: $0) })) {
                ForEach(FeatureBoardSort.allCases) { sort in
                    Text(sort.title).tag(sort)
                }
            }
            .pickerStyle(.segmented)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: AIscendTheme.Spacing.xSmall) {
                    FeatureBoardStatusChip(title: "All", isSelected: viewModel.statusFilter == nil) {
                        viewModel.select(statusFilter: nil)
                    }
                    ForEach(FeatureRequestStatus.visibleCases) { status in
                        FeatureBoardStatusChip(title: status.title, isSelected: viewModel.statusFilter == status) {
                            viewModel.select(statusFilter: status)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, AIscendTheme.Spacing.screenInset)
    }

    private var list: some View {
        ScrollView(showsIndicators: false) {
            LazyVStack(spacing: AIscendTheme.Spacing.small) {
                ForEach(viewModel.requests) { request in
                    FeatureRequestCard(request: request) {
                        viewModel.toggleVote(on: request)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { selectedRequest = request }
                }
            }
            .padding(.horizontal, AIscendTheme.Spacing.screenInset)
            .padding(.bottom, AIscendTheme.Spacing.xLarge)
        }
        .refreshable { viewModel.reload() }
    }

    private var emptyState: some View {
        VStack(spacing: AIscendTheme.Spacing.small) {
            Spacer()
            Image(systemName: "lightbulb.fill")
                .font(.system(size: 40))
                .foregroundStyle(AIscendTheme.Colors.accentGlow)
            Text("Nothing here yet")
                .font(AIscendTheme.Typography.cardTitle)
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
            Text("Be the first to suggest what we should build next.")
                .font(AIscendTheme.Typography.secondaryBody)
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                .multilineTextAlignment(.center)
            Button("Suggest an idea") { showingAddRequest = true }
                .buttonStyle(.borderedProminent)
                .tint(AIscendTheme.Colors.accentPrimary)
                .padding(.top, AIscendTheme.Spacing.small)
            Spacer()
        }
        .padding(.horizontal, AIscendTheme.Spacing.xLarge)
    }
}

private struct FeatureBoardStatusChip: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(AIscendTheme.Typography.smallLabel)
                .padding(.horizontal, AIscendTheme.Spacing.small)
                .padding(.vertical, AIscendTheme.Spacing.xxSmall)
                .background(
                    Capsule().fill(isSelected ? AIscendTheme.Colors.accentPrimary : AIscendTheme.Colors.surfaceInteractive)
                )
                .foregroundStyle(isSelected ? .white : AIscendTheme.Colors.textSecondary)
        }
        .buttonStyle(.plain)
    }
}

struct FeatureRequestCard: View {
    let request: FeatureRequest
    let onVote: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
            VoteButton(count: request.voteCount, isVoted: request.viewerHasVoted, action: onVote)

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                HStack(spacing: AIscendTheme.Spacing.xSmall) {
                    Label(request.category.title, systemImage: request.category.symbol)
                        .font(AIscendTheme.Typography.caption)
                        .foregroundStyle(AIscendTheme.Colors.accentCyan)
                    Spacer()
                    FeatureStatusBadge(status: request.status)
                }
                Text(request.title)
                    .font(AIscendTheme.Typography.cardTitle)
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .lineLimit(2)
                Text(request.description)
                    .font(AIscendTheme.Typography.secondaryBody)
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                    .lineLimit(2)
            }
        }
        .padding(AIscendTheme.Spacing.small)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium)
                .fill(AIscendTheme.Colors.surface)
        )
    }
}

struct VoteButton: View {
    let count: Int
    let isVoted: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Image(systemName: isVoted ? "arrowtriangle.up.fill" : "arrowtriangle.up")
                Text("\(count)")
                    .font(AIscendTheme.Typography.smallLabel)
            }
            .frame(width: 44, height: 44)
            .background(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.small)
                    .fill(isVoted ? AIscendTheme.Colors.accentPrimary : AIscendTheme.Colors.surfaceInteractive)
            )
            .foregroundStyle(isVoted ? .white : AIscendTheme.Colors.textSecondary)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isVoted ? "Remove upvote, \(count) votes" : "Upvote, \(count) votes")
    }
}

struct FeatureStatusBadge: View {
    let status: FeatureRequestStatus

    var color: Color {
        switch status {
        case .underReview: AIscendTheme.Colors.textMuted
        case .planned: AIscendTheme.Colors.accentCyan
        case .inProgress: AIscendTheme.Colors.accentAmber
        case .shipped: AIscendTheme.Colors.success
        case .declined, .removed: AIscendTheme.Colors.error
        }
    }

    var body: some View {
        Text(status.title)
            .font(AIscendTheme.Typography.caption)
            .padding(.horizontal, AIscendTheme.Spacing.xSmall)
            .padding(.vertical, 2)
            .background(Capsule().fill(color.opacity(0.18)))
            .foregroundStyle(color)
    }
}

import SwiftUI

struct FeatureModerationView: View {
    @Environment(\.dismiss) private var dismiss
    var viewModel: FeatureBoardViewModel

    var body: some View {
        NavigationStack {
            ZStack {
                AIscendBackdrop()

                if viewModel.moderationQueue.isEmpty {
                    VStack(spacing: AIscendTheme.Spacing.small) {
                        Image(systemName: "checkmark.shield.fill")
                            .font(.system(size: 36))
                            .foregroundStyle(AIscendTheme.Colors.success)
                        Text("Nothing needs review")
                            .font(AIscendTheme.Typography.cardTitle)
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    }
                } else {
                    ScrollView {
                        LazyVStack(spacing: AIscendTheme.Spacing.small) {
                            ForEach(viewModel.moderationQueue) { request in
                                ModerationRow(request: request) { status, note in
                                    Task { await viewModel.moderate(request, status: status, note: note) }
                                }
                            }
                        }
                        .padding(AIscendTheme.Spacing.screenInset)
                    }
                    .refreshable { viewModel.loadModerationQueue() }
                }
            }
            .navigationTitle("Moderation")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Close") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
        .task { viewModel.loadModerationQueue() }
    }
}

private struct ModerationRow: View {
    let request: FeatureRequest
    let onDecision: (FeatureRequestStatus, String?) -> Void

    @State private var note = ""

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
            HStack {
                FeatureStatusBadge(status: request.status)
                Spacer()
                if request.reportCount > 0 {
                    Label("\(request.reportCount)", systemImage: "flag.fill")
                        .font(AIscendTheme.Typography.caption)
                        .foregroundStyle(AIscendTheme.Colors.error)
                }
            }
            Text(request.title)
                .font(AIscendTheme.Typography.cardTitle)
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
            Text(request.description)
                .font(AIscendTheme.Typography.secondaryBody)
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                .lineLimit(4)
            Text("\(request.voteCount) votes · by \(request.authorDisplayName)")
                .font(AIscendTheme.Typography.caption)
                .foregroundStyle(AIscendTheme.Colors.textMuted)

            TextField("Optional note to include", text: $note)
                .textFieldStyle(.roundedBorder)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: AIscendTheme.Spacing.xSmall) {
                    decisionButton("Plan it", status: .planned, tint: AIscendTheme.Colors.accentCyan)
                    decisionButton("In progress", status: .inProgress, tint: AIscendTheme.Colors.accentAmber)
                    decisionButton("Shipped", status: .shipped, tint: AIscendTheme.Colors.success)
                    decisionButton("Decline", status: .declined, tint: AIscendTheme.Colors.error)
                    decisionButton("Remove", status: .removed, tint: AIscendTheme.Colors.error)
                }
            }
        }
        .padding(AIscendTheme.Spacing.small)
        .background(RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium).fill(AIscendTheme.Colors.surface))
    }

    private func decisionButton(_ title: String, status: FeatureRequestStatus, tint: Color) -> some View {
        Button(title) {
            let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
            onDecision(status, trimmed.isEmpty ? nil : trimmed)
        }
        .font(AIscendTheme.Typography.smallLabel)
        .padding(.horizontal, AIscendTheme.Spacing.small)
        .padding(.vertical, AIscendTheme.Spacing.xxSmall)
        .background(Capsule().fill(tint.opacity(0.18)))
        .foregroundStyle(tint)
        .buttonStyle(.plain)
    }
}

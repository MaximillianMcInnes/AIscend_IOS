import SwiftUI

struct FeatureRequestDetailView: View {
    @Environment(\.dismiss) private var dismiss
    let request: FeatureRequest
    var viewModel: FeatureBoardViewModel

    @State private var showingReportSheet = false
    @State private var showingDeleteConfirmation = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                    HStack {
                        Label(request.category.title, systemImage: request.category.symbol)
                            .font(AIscendTheme.Typography.caption)
                            .foregroundStyle(AIscendTheme.Colors.accentCyan)
                        Spacer()
                        FeatureStatusBadge(status: request.status)
                    }

                    Text(request.title)
                        .font(AIscendTheme.Typography.sectionTitle)
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)

                    Text("Suggested by \(request.authorDisplayName)")
                        .font(AIscendTheme.Typography.caption)
                        .foregroundStyle(AIscendTheme.Colors.textMuted)

                    Text(request.description)
                        .font(AIscendTheme.Typography.body)
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)

                    if let note = request.moderationNote, !note.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Team note")
                                .font(AIscendTheme.Typography.smallLabel)
                                .foregroundStyle(AIscendTheme.Colors.accentGlow)
                            Text(note)
                                .font(AIscendTheme.Typography.secondaryBody)
                                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        }
                        .padding(AIscendTheme.Spacing.small)
                        .background(RoundedRectangle(cornerRadius: AIscendTheme.Radius.small).fill(AIscendTheme.Colors.surfaceHighlight))
                    }

                    VoteButton(count: request.voteCount, isVoted: request.viewerHasVoted) {
                        viewModel.toggleVote(on: request)
                        dismiss()
                    }

                    Spacer(minLength: AIscendTheme.Spacing.large)

                    if request.isOwnRequest {
                        Button("Remove my request", role: .destructive) {
                            showingDeleteConfirmation = true
                        }
                    } else {
                        Button("Report this request", role: .destructive) {
                            showingReportSheet = true
                        }
                    }
                }
                .padding(AIscendTheme.Spacing.screenInset)
            }
            .navigationTitle("Request")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showingReportSheet) {
            ReportFeatureRequestView(request: request, viewModel: viewModel) {
                showingReportSheet = false
                dismiss()
            }
        }
        .confirmationDialog("Remove this request?", isPresented: $showingDeleteConfirmation, titleVisibility: .visible) {
            Button("Remove", role: .destructive) {
                Task {
                    await viewModel.deleteOwnRequest(request)
                    dismiss()
                }
            }
            Button("Cancel", role: .cancel) {}
        }
    }
}

private struct ReportFeatureRequestView: View {
    @Environment(\.dismiss) private var dismiss
    let request: FeatureRequest
    var viewModel: FeatureBoardViewModel
    var onSubmitted: () -> Void

    @State private var reason: FeatureReportReason = .spam
    @State private var details = ""
    @State private var isSubmitting = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Why are you reporting this?") {
                    Picker("Reason", selection: $reason) {
                        ForEach(FeatureReportReason.allCases) { reason in
                            Text(reason.title).tag(reason)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }

                Section("Additional details (optional)") {
                    TextEditor(text: $details).frame(minHeight: 80)
                }
            }
            .navigationTitle("Report request")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Submit") {
                        Task {
                            isSubmitting = true
                            let trimmed = details.trimmingCharacters(in: .whitespacesAndNewlines)
                            let success = await viewModel.report(request, reason: reason, details: trimmed.isEmpty ? nil : trimmed)
                            isSubmitting = false
                            if success { onSubmitted() }
                        }
                    }
                    .disabled(isSubmitting)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

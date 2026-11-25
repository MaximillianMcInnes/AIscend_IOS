import SwiftUI

struct AddFeatureRequestView: View {
    @Environment(\.dismiss) private var dismiss
    var viewModel: FeatureBoardViewModel

    @State private var title = ""
    @State private var description = ""
    @State private var category: FeatureRequestCategory = .feature

    private var isValid: Bool {
        (4...80).contains(title.trimmingCharacters(in: .whitespacesAndNewlines).count)
            && (10...1000).contains(description.trimmingCharacters(in: .whitespacesAndNewlines).count)
    }

    /// Reviewer Cendi: a calmer, slower persona for feedback and complaints, distinct
    /// from the rest of the app's upbeat Cendi (and from the App Store review ask).
    private var reviewerLine: String {
        switch category {
        case .bug: "Sorry about that. Tell me exactly what went wrong."
        case .improvement: "Tell me what's clunky. I'll pass it to the team."
        case .feature: "I like big ideas. What would make this better?"
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(alignment: .center, spacing: AIscendTheme.Spacing.small) {
                        CendiView(mood: .waiting, size: 56, role: .feedback, isInteractive: false)
                        CendiBubble(text: reviewerLine)
                    }
                    .listRowInsets(EdgeInsets())
                    .padding(.vertical, AIscendTheme.Spacing.small)
                    .listRowBackground(Color.clear)
                }

                Section("What would you like to see?") {
                    TextField("Short, descriptive title", text: $title)
                        .textInputAutocapitalization(.sentences)
                    Text("\(title.count)/80")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("Tell us more") {
                    TextEditor(text: $description)
                        .frame(minHeight: 120)
                    Text("\(description.count)/1000")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("Category") {
                    Picker("Category", selection: $category) {
                        ForEach(FeatureRequestCategory.allCases) { category in
                            Label(category.title, systemImage: category.symbol).tag(category)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }

                Section {
                    Text("Submissions are posted publicly and reviewed against our community guidelines. Spam or abusive content may be removed.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Feedback")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Submit") {
                        Task {
                            let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
                            let trimmedDescription = description.trimmingCharacters(in: .whitespacesAndNewlines)
                            if await viewModel.submit(title: trimmedTitle, description: trimmedDescription, category: category) {
                                dismiss()
                            }
                        }
                    }
                    .disabled(!isValid || viewModel.isSubmitting)
                }
            }
            .overlay {
                if viewModel.isSubmitting {
                    SwiftUI.ProgressView().tint(AIscendTheme.Colors.accentGlow)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

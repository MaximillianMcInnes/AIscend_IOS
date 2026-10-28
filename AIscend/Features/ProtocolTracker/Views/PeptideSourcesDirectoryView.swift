//
//  PeptideSourcesDirectoryView.swift
//  AIscend
//
//  Every citation behind the peptide / compound information in one place, reachable
//  from the Sources button on every Peptide Tracking screen (App Store guideline 1.4.1).
//

import SwiftUI

struct PeptideSourcesDirectoryView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var compounds: [PeptideCatalogueItem] = []
    @State private var searchText = ""

    private var filteredCompounds: [PeptideCatalogueItem] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return compounds }
        return compounds.filter { item in
            ([item.name] + item.alternateNames).contains { $0.localizedCaseInsensitiveContains(query) }
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Every peptide and compound profile in AIscend links to the studies, official FDA labels and trial registries it summarises. Tap any source to open it.")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(ProtocolTrackerTheme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)

                    PeptideSourcesCard(sources: PeptideSourceLibrary.general, title: "Peptide therapy reviews")
                    PeptideSourcesCard(sources: PeptideSourceLibrary.pharmacokinetics, title: "Half-life & active levels")

                    ForEach(filteredCompounds) { item in
                        PeptideSourcesCard(
                            sources: PeptideSourceLibrary.sources(forCatalogueID: item.id, name: item.name),
                            title: item.name,
                            initialCount: 3
                        )
                    }
                }
                .padding(.horizontal, 22)
                .padding(.vertical, 18)
                .frame(maxWidth: 860)
                .frame(maxWidth: .infinity)
            }
            .background(ProtocolTrackerTheme.background.ignoresSafeArea())
            .navigationTitle("Sources & citations")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $searchText, prompt: "Search compounds")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .task {
                compounds = (try? await BundledPeptideCatalogueRepository().loadCatalogue()) ?? []
            }
        }
        .preferredColorScheme(.dark)
        .accessibilityIdentifier("peptide-sources-directory")
    }
}

/// "Sources" pill shown in the Peptide Tracking top bar so citations are one tap away on every tab.
struct PeptideSourcesButton: View {
    @State private var isShowingSources = false

    var body: some View {
        Button {
            isShowingSources = true
        } label: {
            Label("Sources", systemImage: "text.book.closed.fill")
                .font(.system(size: 13, weight: .black))
                .foregroundStyle(ProtocolTrackerTheme.accentBlue)
                .padding(.horizontal, 13)
                .frame(height: 38)
                .background(Capsule(style: .continuous).fill(ProtocolTrackerTheme.card.opacity(0.96)))
                .overlay(Capsule(style: .continuous).stroke(ProtocolTrackerTheme.borderStrong, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Sources and citations")
        .accessibilityIdentifier("peptide-sources-button")
        .sheet(isPresented: $isShowingSources) {
            PeptideSourcesDirectoryView()
        }
    }
}

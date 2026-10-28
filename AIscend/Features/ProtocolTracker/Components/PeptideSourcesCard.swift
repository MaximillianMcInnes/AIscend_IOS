//
//  PeptideSourcesCard.swift
//  AIscend
//

import SwiftUI

/// Tappable citations shown alongside peptide / compound information.
struct PeptideSourcesCard: View {
    let sources: [PeptideSource]
    var title = "Sources & citations"
    /// Number of sources shown before "Show all".
    var initialCount = 4

    @State private var showsAll = false

    private var visibleSources: [PeptideSource] {
        showsAll ? sources : Array(sources.prefix(initialCount))
    }

    var body: some View {
        if !sources.isEmpty {
            ProtocolTrackerGlassCard {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 6) {
                        Image(systemName: "text.book.closed.fill")
                        Text(title.uppercased())
                    }
                    .font(.system(size: 11, weight: .black))
                    .foregroundStyle(ProtocolTrackerTheme.accentBlue)

                    ForEach(visibleSources) { source in
                        Link(destination: source.url) {
                            HStack(alignment: .top, spacing: 10) {
                                Image(systemName: symbol(for: source.kind))
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(ProtocolTrackerTheme.accentBlue)
                                    .frame(width: 18)
                                    .padding(.top, 2)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(source.title)
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundStyle(ProtocolTrackerTheme.textPrimary)
                                        .multilineTextAlignment(.leading)
                                        .fixedSize(horizontal: false, vertical: true)
                                    if !source.publisher.isEmpty {
                                        Text(source.publisher)
                                            .font(.system(size: 11, weight: .semibold))
                                            .foregroundStyle(ProtocolTrackerTheme.textMuted)
                                            .multilineTextAlignment(.leading)
                                    }
                                }
                                Spacer(minLength: 0)
                                Image(systemName: "arrow.up.right.square")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(ProtocolTrackerTheme.textMuted)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Opens the source in Safari")
                    }

                    if sources.count > initialCount {
                        Button(showsAll ? "Show fewer" : "Show all \(sources.count) sources") {
                            withAnimation(ProtocolTrackerMotion.spring) { showsAll.toggle() }
                        }
                        .font(.system(size: 12, weight: .black))
                        .foregroundStyle(ProtocolTrackerTheme.accentBlue)
                        .buttonStyle(.plain)
                    }

                    Text("Information summarises the cited research and official labels. It is not medical advice.")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(ProtocolTrackerTheme.textMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityIdentifier("peptide-sources-card")
        }
    }

    private func symbol(for kind: PeptideSource.Kind) -> String {
        switch kind {
        case .study: "doc.text.magnifyingglass"
        case .label: "cross.case.fill"
        case .trials: "list.clipboard.fill"
        case .search: "magnifyingglass"
        case .guideline: "checkmark.seal.fill"
        }
    }
}

/// Small "Sources" chip for list rows so citations are visible before opening a profile.
struct PeptideSourcesBadge: View {
    let count: Int

    var body: some View {
        if count > 0 {
            Label("\(count) sources", systemImage: "text.book.closed.fill")
                .font(.system(size: 10, weight: .black))
                .foregroundStyle(ProtocolTrackerTheme.accentBlue)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Capsule(style: .continuous).fill(ProtocolTrackerTheme.accentBlue.opacity(0.12)))
                .accessibilityLabel("\(count) cited sources")
        }
    }
}

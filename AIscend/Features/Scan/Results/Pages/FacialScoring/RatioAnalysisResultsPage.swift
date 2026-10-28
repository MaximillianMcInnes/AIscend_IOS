//
//  RatioAnalysisResultsPage.swift
//  AIscend
//

import SwiftUI

struct RatioAnalysisResultsPage: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let presentation: FacialScoringPresentation
    let isPaid: Bool
    let onDismiss: () -> Void

    @State private var sortOption: RatioSortOption = .rank
    @State private var selectedCategory: RatioDisplayCategory?
    @State private var searchText = ""

    var body: some View {
        NavigationStack {
            ResultsFullscreenShell(
                title: "Ratio Analysis",
                subtitle: "Every supported and unsupported ratio returned by this scan, organized dynamically from backend rankings.",
                step: 1,
                total: 1,
                maxContentWidth: 620,
                showsBottomCTA: false,
                showsStepPill: false,
                topRight: { closeButton },
                bottomCTA: { EmptyView() },
                content: {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xLarge) {
                        if isPaid {
                            analysisControls
                        }

                        let visibleSections = isPaid ? sectionResults : freePreviewSections
                        if visibleSections.allSatisfy({ $0.items.isEmpty }) && filteredRawRatios.isEmpty {
                            noResultsState
                        } else {
                            ForEach(visibleSections) { section in
                                if !section.items.isEmpty {
                                    ratioSection(section)
                                }
                            }

                            if isPaid, !filteredRawRatios.isEmpty {
                                RawRatiosDisclosure(
                                    ratios: filteredRawRatios,
                                    label: isPaid ? "Premium advanced data" : "Advanced data"
                                )
                            }

                            if !isPaid {
                                PremiumLockedCard(
                                    feature: .advancedHarmony,
                                    title: "Unlock all rankings and measurements",
                                    detail: "Two representative ranking insights stay visible. Premium reveals every percentile, contribution, filter, and raw supported measurement."
                                )
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            )
            .searchable(text: $searchText, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search ratios")
            .toolbarBackground(AIscendTheme.Colors.appBackground.opacity(0.96), for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
        }
    }

    private var closeButton: some View {
        Button(action: onDismiss) {
            Image(systemName: "xmark")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .frame(width: 38, height: 38)
                .background(Color.white.opacity(0.10), in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Close ratio analysis")
    }

    private var analysisControls: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(spacing: AIscendTheme.Spacing.small) {
                Text("Filter ratios")
                    .aiscendTextStyle(.sectionTitle, color: AIscendTheme.Colors.textPrimary)

                Spacer()

                Menu {
                    Picker("Sort ratios", selection: animatedSortSelection) {
                        ForEach(RatioSortOption.allCases) { option in
                            Text(option.title).tag(option)
                        }
                    }
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "arrow.up.arrow.down")
                            .font(.system(size: 11, weight: .bold))
                        Text("Sort: \(sortOption.title)")
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(Color.white.opacity(0.08), in: Capsule(style: .continuous))
                    .overlay(Capsule(style: .continuous).stroke(Color.white.opacity(0.14), lineWidth: 1))
                }
                .accessibilityLabel("Sort ratios by \(sortOption.title)")
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    categoryButton(title: "All", category: nil)
                    ForEach(RatioDisplayCategory.allCases) { category in
                        categoryButton(title: category.title, category: category)
                    }
                }
                .padding(.vertical, 2)
            }
            .accessibilityLabel("Ratio category filters")
        }
    }

    private func categoryButton(title: String, category: RatioDisplayCategory?) -> some View {
        let isSelected = selectedCategory == category
        return Button {
            AIscendHaptics.selection()
            applyCollectionChange {
                selectedCategory = category
            }
        } label: {
            HStack(spacing: 6) {
                if let category {
                    Image(systemName: category.symbol)
                        .font(.system(size: 10, weight: .bold))
                }
                Text(title)
                    .aiscendTextStyle(.caption, color: isSelected ? AIscendTheme.Colors.textPrimary : AIscendTheme.Colors.textSecondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(
                isSelected ? AIscendTheme.Colors.accentPrimary.opacity(0.24) : Color.white.opacity(0.055),
                in: Capsule(style: .continuous)
            )
            .overlay(
                Capsule(style: .continuous)
                    .stroke(isSelected ? AIscendTheme.Colors.accentGlow.opacity(0.44) : Color.white.opacity(0.10), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title) ratios")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var sectionResults: [RatioSectionResult] {
        RatioSectionKind.allCases.map { section in
            RatioSectionResult(
                section: section,
                items: presentation.ratios(
                    in: section,
                    category: selectedCategory,
                    searchText: searchText,
                    sort: sortOption
                )
            )
        }
    }

    private var freePreviewSections: [RatioSectionResult] {
        var remaining = AIScendPremiumAccessPolicy.freeRepresentativeRankingCount
        return RatioSectionKind.allCases.map { section in
            let source = presentation.ratios(
                in: section,
                category: nil,
                searchText: "",
                sort: .rank
            )
            let items = Array(source.prefix(remaining))
            remaining -= items.count
            return RatioSectionResult(section: section, items: items)
        }
    }

    private var filteredRawRatios: [RawRatioDisplay] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return presentation.unrankedRawRatios.filter { item in
            guard selectedCategory == nil || selectedCategory == item.category else { return false }
            guard !query.isEmpty else { return true }
            return item.ratio.displayName.lowercased().contains(query)
                || item.ratio.id.lowercased().contains(query)
                || item.category.title.lowercased().contains(query)
        }
    }

    private func ratioSection(_ result: RatioSectionResult) -> some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Text(result.section.title)
                        .aiscendTextStyle(.sectionTitle, color: AIscendTheme.Colors.textPrimary)
                    Spacer()
                    Text("\(result.items.count)")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                        .monospacedDigit()
                        .accessibilityLabel("\(result.items.count) measurements")
                }

                Text(result.section.explanation)
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            LazyVStack(spacing: AIscendTheme.Spacing.small) {
                ForEach(result.items) { item in
                    if item.ranking.supported {
                        RatioRankingCard(item: item)
                            .resultsCardEntrance(
                                index: initialEntranceIndex(for: item),
                                isEnabled: initialAnimatedIDs.contains(item.id)
                            )
                    } else {
                        UnsupportedMetricCard(item: item)
                            .resultsCardEntrance(
                                index: initialEntranceIndex(for: item),
                                isEnabled: initialAnimatedIDs.contains(item.id)
                            )
                    }
                }
            }
        }
    }

    private var animatedSortSelection: Binding<RatioSortOption> {
        Binding(
            get: { sortOption },
            set: { newValue in
                applyCollectionChange {
                    sortOption = newValue
                }
            }
        )
    }

    private var totalMetricCount: Int {
        presentation.ratioRankings.count + presentation.unrankedRawRatios.count
    }

    private var initialAnimatedItems: [RatioRankingDisplay] {
        Array(
            RatioSectionKind.allCases
                .flatMap {
                    presentation.ratios(
                        in: $0,
                        category: nil,
                        searchText: "",
                        sort: .rank
                    )
                }
                .prefix(ResultsMotion.initialRatioEntranceLimit)
        )
    }

    private var initialAnimatedIDs: Set<String> {
        Set(initialAnimatedItems.map(\.id))
    }

    private func initialEntranceIndex(for item: RatioRankingDisplay) -> Int {
        initialAnimatedItems.firstIndex(where: { $0.id == item.id }) ?? 0
    }

    private func applyCollectionChange(_ change: () -> Void) {
        guard !reduceMotion, ResultsMotion.shouldAnimateCollection(count: totalMetricCount) else {
            var transaction = Transaction(animation: nil)
            transaction.disablesAnimations = true
            withTransaction(transaction, change)
            return
        }

        withAnimation(ResultsMotion.standardSpring, change)
    }

    private var noResultsState: some View {
        ResultsAuroraPanel(intensity: .quiet, cornerRadius: 26) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textSecondary)
                Text("No matching ratios")
                    .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)
                Text("Try another search term or select a different category.")
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
            }
        }
    }
}

struct RawRatiosDisclosure: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let ratios: [RawRatioDisplay]
    let label: String
    @State private var isExpanded = false

    var body: some View {
        ResultsAuroraPanel(intensity: .quiet, cornerRadius: 26) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                Button {
                    AIscendHaptics.selection()
                    withAnimation(ResultsMotion.animation(ResultsMotion.standardSpring, reduceMotion: reduceMotion)) {
                        isExpanded.toggle()
                    }
                } label: {
                    HStack(alignment: .center, spacing: AIscendTheme.Spacing.medium) {
                        Image(systemName: "waveform.path.ecg.rectangle")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(AIscendTheme.Colors.accentCyan)

                        VStack(alignment: .leading, spacing: 4) {
                            Text("Raw ratio values")
                                .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)
                            Text("\(label) • \(ratios.count) unranked measurements")
                                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                        }

                        Spacer()

                        Image(systemName: "chevron.down")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(AIscendTheme.Colors.textMuted)
                            .rotationEffect(.degrees(isExpanded ? 180 : 0))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Raw ratio values, \(ratios.count) unranked measurements")
                .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")

                if isExpanded {
                    VStack(spacing: AIscendTheme.Spacing.small) {
                        ForEach(ratios) { item in
                            HStack(alignment: .firstTextBaseline, spacing: AIscendTheme.Spacing.small) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(item.ratio.displayName)
                                        .aiscendTextStyle(.body, color: AIscendTheme.Colors.textPrimary)
                                        .fixedSize(horizontal: false, vertical: true)
                                    Text(item.category.title)
                                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                                }
                                Spacer(minLength: 8)
                                Text(item.ratio.formattedValue)
                                    .aiscendTextStyle(.metricCompact, color: AIscendTheme.Colors.textPrimary)
                                    .monospacedDigit()
                                    .multilineTextAlignment(.trailing)
                            }
                            .padding(AIscendTheme.Spacing.small)
                            .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("\(item.ratio.displayName), raw value \(item.ratio.formattedValue), \(item.category.title)")
                        }
                    }
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .top)))
                }
            }
        }
    }
}

private struct RatioSectionResult: Identifiable {
    let section: RatioSectionKind
    let items: [RatioRankingDisplay]

    var id: RatioSectionKind { section }
}

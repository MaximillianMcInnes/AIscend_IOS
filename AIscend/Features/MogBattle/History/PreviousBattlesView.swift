//
//  PreviousBattlesView.swift
//  AIscend
//

import SwiftUI
import UIKit

struct PreviousBattlesView: View {
    let records: [ArchivedRatioBattleRecord]
    let isLoading: Bool
    let errorMessage: String?
    var embedded = false
    let onOpenBattle: (ArchivedRatioBattleRecord) -> Void

    @State private var sortMode: PreviousBattlesSortMode = .newest
    @State private var filter: PreviousBattlesFilter = .all
    @State private var query = ""

    private var visibleRecords: [ArchivedRatioBattleRecord] {
        PreviousBattlesPresentation.records(from: records, sort: sortMode, filter: filter, query: query)
    }

    var body: some View {
        Group {
            if embedded {
                content
            } else {
                ScrollView(showsIndicators: false) {
                    content
                        .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                        .padding(.vertical, AIscendTheme.Spacing.large)
                }
                .background {
                    ZStack {
                        AIscendBackdrop()
                        DashboardAmbientLayer()
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
        .accessibilityIdentifier("previous-battles-root")
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.mediumLarge) {
            PreviousBattlesHeader(savedCount: records.count)
            BattleStats(records: records)

            if let errorMessage {
                Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(AIscendTheme.Colors.warning)
                    .padding(AIscendTheme.Spacing.small)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: AIscendTheme.Radius.small).fill(AIscendTheme.Colors.surfaceGlass))
            }

            SortAndFilterBar(sortMode: $sortMode, filter: $filter, query: $query)

            if isLoading && records.isEmpty {
                SwiftUI.ProgressView("Loading saved battles")
                    .tint(AIscendTheme.Colors.accentGlow)
                    .frame(maxWidth: .infinity, minHeight: 180)
            } else if visibleRecords.isEmpty {
                ContentUnavailableView(
                    records.isEmpty ? "No saved battles" : "No matching battles",
                    systemImage: records.isEmpty ? "person.2.slash" : "line.3.horizontal.decrease.circle",
                    description: Text(records.isEmpty ? "Completed ratio battles will appear here automatically." : "Try another filter or search term.")
                )
                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                .frame(maxWidth: .infinity, minHeight: 220)
            } else {
                BattleCardList(records: visibleRecords, onOpenBattle: onOpenBattle)
            }
        }
        .frame(maxWidth: 620)
        .frame(maxWidth: .infinity, alignment: .center)
    }
}

struct PreviousBattlesHeader: View {
    let savedCount: Int

    var body: some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                Text("Battle Archive")
                    .aiscendTextStyle(.screenTitle)
                Text("Revisit completed head-to-head results without rerunning the analysis.")
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            AIscendBadge(title: "\(savedCount) saved", symbol: "tray.full.fill", style: .accent)
        }
        .accessibilityElement(children: .combine)
    }
}

struct BattleStats: View {
    let records: [ArchivedRatioBattleRecord]

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.xSmall) {
            stat("A wins", value: records.filter { $0.winner == .personA }.count, tint: MogBattleParticipantSlot.person1.accent)
            stat("B wins", value: records.filter { $0.winner == .personB }.count, tint: MogBattleParticipantSlot.person2.accent)
            stat("Ties", value: records.filter { $0.winner == .tie }.count, tint: AIscendTheme.Colors.success)
            stat("Incomplete", value: records.filter { $0.winner == .inconclusive || $0.winner == .unsupported }.count, tint: AIscendTheme.Colors.textMuted)
        }
        .accessibilityElement(children: .contain)
    }

    private func stat(_ title: String, value: Int, tint: Color) -> some View {
        VStack(spacing: 3) {
            Text("\(value)")
                .font(.headline.monospacedDigit().weight(.black))
                .foregroundStyle(tint)
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: AIscendTheme.Radius.small).fill(AIscendTheme.Colors.surfaceGlass))
    }
}

struct SortAndFilterBar: View {
    @Binding var sortMode: PreviousBattlesSortMode
    @Binding var filter: PreviousBattlesFilter
    @Binding var query: String

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
            HStack(spacing: AIscendTheme.Spacing.xSmall) {
                Menu {
                    Picker("Sort battles", selection: $sortMode) {
                        ForEach(PreviousBattlesSortMode.allCases) { Text($0.title).tag($0) }
                    }
                } label: {
                    Label(sortMode.title, systemImage: "arrow.up.arrow.down")
                        .font(.caption.weight(.bold))
                        .frame(minHeight: 44)
                        .padding(.horizontal, AIscendTheme.Spacing.small)
                        .background(Capsule().fill(AIscendTheme.Colors.surfaceInteractive))
                }
                .accessibilityIdentifier("previous-battles-sort")

                TextField("Search names or ratios", text: $query)
                    .textFieldStyle(.plain)
                    .font(.subheadline)
                    .padding(.horizontal, AIscendTheme.Spacing.small)
                    .frame(minHeight: 44)
                    .background(Capsule().fill(AIscendTheme.Colors.surfaceInteractive))
                    .accessibilityIdentifier("previous-battles-search")
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(PreviousBattlesFilter.allCases) { option in
                        Button {
                            filter = option
                        } label: {
                            Text(option.title)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(filter == option ? AIscendTheme.Colors.appBackground : AIscendTheme.Colors.textSecondary)
                                .padding(.horizontal, 11)
                                .frame(minHeight: 36)
                                .background(Capsule().fill(filter == option ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.surfaceMuted))
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(filter == option ? .isSelected : [])
                        .accessibilityIdentifier("previous-battles-filter-\(option.rawValue)")
                    }
                }
            }
        }
    }
}

struct BattleCardList: View {
    let records: [ArchivedRatioBattleRecord]
    let onOpenBattle: (ArchivedRatioBattleRecord) -> Void

    var body: some View {
        LazyVStack(spacing: AIscendTheme.Spacing.medium) {
            ForEach(records) { record in
                PreviousBattleCard(record: record) { onOpenBattle(record) }
            }
        }
    }
}

struct PreviousBattleCard: View {
    let record: ArchivedRatioBattleRecord
    let onOpen: () -> Void

    private var winnerTitle: String {
        RatioBattlePresentation.overallWinnerTitle(
            record.winner,
            personAName: record.personAName,
            personBName: record.personBName
        )
    }

    var body: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                HStack(alignment: .center, spacing: AIscendTheme.Spacing.small) {
                    CompetitorPhotos(
                        personAData: record.personAPhotoData,
                        personBData: record.personBPhotoData,
                        winner: record.winner
                    )

                    VStack(alignment: .leading, spacing: 4) {
                        Text(winnerTitle)
                            .font(.headline.weight(.bold))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            .lineLimit(2)
                        Text("\(record.personAName) vs \(record.personBName)")
                            .font(.caption)
                            .foregroundStyle(AIscendTheme.Colors.textSecondary)
                            .lineLimit(1)
                        Text(record.createdAt.formatted(date: .abbreviated, time: .shortened))
                            .font(.caption2)
                            .foregroundStyle(AIscendTheme.Colors.textMuted)
                    }

                    Spacer(minLength: 4)
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                }

                HStack(spacing: AIscendTheme.Spacing.xSmall) {
                    cardStat("Ratio score", value: record.ratioScore)
                    cardStat("Category score", value: record.categoryScore)
                    cardStat("Counted", value: "\(record.result.summary.countedComparisons)")
                }
            }
            .padding(AIscendTheme.Spacing.medium)
            .background(RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium).fill(AIscendTheme.Colors.surfaceGlass))
            .overlay(RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium).stroke(AIscendTheme.Colors.borderSubtle))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(winnerTitle). Ratio score \(record.ratioScore). Category score \(record.categoryScore). \(record.createdAt.formatted(date: .abbreviated, time: .omitted)).")
        .accessibilityIdentifier("previous-battle-card-\(record.id)")
    }

    private func cardStat(_ title: String, value: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.subheadline.monospacedDigit().weight(.bold)).foregroundStyle(AIscendTheme.Colors.textPrimary)
            Text(title).font(.caption2).foregroundStyle(AIscendTheme.Colors.textMuted).lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: AIscendTheme.Radius.small).fill(AIscendTheme.Colors.surfaceMuted))
    }
}

struct CompetitorPhotos: View {
    let personAData: Data?
    let personBData: Data?
    let winner: RatioWinner

    var body: some View {
        HStack(spacing: -7) {
            photo(personAData, tint: MogBattleParticipantSlot.person1.accent, highlighted: winner == .personA)
            photo(personBData, tint: MogBattleParticipantSlot.person2.accent, highlighted: winner == .personB)
        }
        .accessibilityHidden(true)
    }

    private func photo(_ data: Data?, tint: Color, highlighted: Bool) -> some View {
        Group {
            if let data, let image = UIImage(data: data) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Image(systemName: "person.crop.circle.fill")
                    .resizable().scaledToFit().padding(7)
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
            }
        }
        .frame(width: 43, height: 43)
        .background(AIscendTheme.Colors.surfaceMuted)
        .clipShape(Circle())
        .overlay(Circle().stroke(tint, lineWidth: highlighted ? 2.5 : 1))
    }
}

struct ArchivedRatioBattleFlowView: View {
    let record: ArchivedRatioBattleRecord
    let onClose: () -> Void
    let onRunAnotherBattle: () -> Void
    var initialSlideID: String? = nil

    private let personAImage: UIImage?
    private let personBImage: UIImage?

    init(
        record: ArchivedRatioBattleRecord,
        onClose: @escaping () -> Void,
        onRunAnotherBattle: @escaping () -> Void,
        initialSlideID: String? = nil
    ) {
        self.record = record
        self.onClose = onClose
        self.onRunAnotherBattle = onRunAnotherBattle
        self.initialSlideID = initialSlideID
        personAImage = record.personAPhotoData.flatMap(UIImage.init(data:))
        personBImage = record.personBPhotoData.flatMap(UIImage.init(data:))
    }

    var body: some View {
        RatioBattleResultsFlowView(
            result: record.result,
            personAImage: personAImage,
            personBImage: personBImage,
            personAName: record.personAName,
            personBName: record.personBName,
            battleID: record.id,
            initialSlideID: initialSlideID,
            onClose: onClose,
            onComplete: onClose,
            onRunAnotherBattle: onRunAnotherBattle
        )
    }
}

struct PreviousBattlesRouteView: View {
    let session: AuthSessionStore
    let initialBattleID: String?
    let onRunAnotherBattle: () -> Void

    @ObservedObject private var store = RatioBattleResultStore.shared
    @State private var selectedBattle: ArchivedRatioBattleRecord?

    var body: some View {
        PreviousBattlesView(
            records: store.records,
            isLoading: store.isLoading,
            errorMessage: store.errorMessage,
            onOpenBattle: { selectedBattle = $0 }
        )
        .navigationTitle("Previous Battles")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: session.user?.id) {
            await store.applyAuthenticatedUserID(session.user?.id)
            if let initialBattleID { selectedBattle = store.record(id: initialBattleID) }
        }
        .fullScreenCover(item: $selectedBattle) { record in
            ArchivedRatioBattleFlowView(
                record: record,
                onClose: { selectedBattle = nil },
                onRunAnotherBattle: {
                    selectedBattle = nil
                    onRunAnotherBattle()
                }
            )
        }
    }
}

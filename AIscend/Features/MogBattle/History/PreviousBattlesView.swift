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
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            PreviousBattlesHeader(savedCount: records.count)

            if let errorMessage {
                Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(AIscendTheme.Colors.warning)
                    .padding(AIscendTheme.Spacing.small)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: AIscendTheme.Radius.small).fill(AIscendTheme.Colors.surfaceGlass))
            }

            // Search and sort only earn their space once there is something to search.
            if records.count >= 5 {
                SortAndSearchBar(sortMode: $sortMode, query: $query)
            }
            if records.count >= 2 {
                BattleFilterChips(records: records, filter: $filter)
            }

            if isLoading && records.isEmpty {
                AIscendSkeletonRows(count: 3, rowHeight: 76)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Loading saved battles")
            } else if records.isEmpty {
                PreviousBattlesEmptyState()
            } else if visibleRecords.isEmpty {
                Text("No battles match this filter.")
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textMuted)
                    .frame(maxWidth: .infinity, minHeight: 88)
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
        HStack(alignment: .firstTextBaseline, spacing: AIscendTheme.Spacing.small) {
            Text("Past battles")
                .aiscendTextStyle(.sectionTitle)
            Spacer(minLength: 0)
            if savedCount > 0 {
                Text("\(savedCount) saved")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
            }
        }
        .padding(.top, AIscendTheme.Spacing.small)
        .accessibilityElement(children: .combine)
    }
}

private struct PreviousBattlesEmptyState: View {
    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.medium) {
            Image(systemName: "person.2")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
                .frame(width: 44, height: 44)
                .background(Circle().fill(AIscendTheme.Colors.surfaceMuted))
            Text("Finished battles show up here so you can replay the breakdown any time.")
                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(AIscendTheme.Spacing.medium)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                .strokeBorder(AIscendTheme.Colors.borderSubtle, style: StrokeStyle(lineWidth: 1, dash: [5, 5]))
        )
    }
}

struct SortAndSearchBar: View {
    @Binding var sortMode: PreviousBattlesSortMode
    @Binding var query: String

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.xSmall) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
                TextField("Search names or ratios", text: $query)
                    .textFieldStyle(.plain)
                    .font(.subheadline)
                    .accessibilityIdentifier("previous-battles-search")
            }
            .padding(.horizontal, AIscendTheme.Spacing.small)
            .frame(minHeight: 44)
            .background(Capsule().fill(AIscendTheme.Colors.surfaceInteractive))

            Menu {
                Picker("Sort battles", selection: $sortMode) {
                    ForEach(PreviousBattlesSortMode.allCases) { Text($0.title).tag($0) }
                }
            } label: {
                Image(systemName: "arrow.up.arrow.down")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(AIscendTheme.Colors.surfaceInteractive))
            }
            .accessibilityLabel("Sort: \(sortMode.title)")
            .accessibilityIdentifier("previous-battles-sort")
        }
    }
}

struct BattleFilterChips: View {
    let records: [ArchivedRatioBattleRecord]
    @Binding var filter: PreviousBattlesFilter

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(PreviousBattlesFilter.allCases) { option in
                    let count = records.filter(option.includes).count
                    // Empty buckets are noise; keep "All" and whatever is selected.
                    if option == .all || option == filter || count > 0 {
                        chip(option, count: count)
                    }
                }
            }
        }
    }

    private func chip(_ option: PreviousBattlesFilter, count: Int) -> some View {
        let isSelected = filter == option
        return Button {
            filter = option
        } label: {
            HStack(spacing: 5) {
                Text(option.title)
                Text("\(count)")
                    .monospacedDigit()
                    .opacity(0.6)
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(isSelected ? AIscendTheme.Colors.appBackground : AIscendTheme.Colors.textSecondary)
            .padding(.horizontal, 12)
            .frame(minHeight: 34)
            .background(Capsule().fill(isSelected ? AIscendTheme.Colors.textPrimary : AIscendTheme.Colors.surfaceMuted))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("previous-battles-filter-\(option.rawValue)")
    }
}

struct BattleCardList: View {
    let records: [ArchivedRatioBattleRecord]
    let onOpenBattle: (ArchivedRatioBattleRecord) -> Void

    var body: some View {
        LazyVStack(spacing: AIscendTheme.Spacing.small) {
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

    private var winnerTint: Color {
        switch record.winner {
        case .personA: MogBattleParticipantSlot.person1.accent
        case .personB: MogBattleParticipantSlot.person2.accent
        case .tie: AIscendTheme.Colors.success
        default: AIscendTheme.Colors.textMuted
        }
    }

    private var hasScores: Bool {
        record.result.summary.countedComparisons > 0
    }

    var body: some View {
        Button(action: onOpen) {
            HStack(alignment: .center, spacing: AIscendTheme.Spacing.medium) {
                CompetitorPhotos(record: record)

                VStack(alignment: .leading, spacing: 4) {
                    Text(winnerTitle)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: 6) {
                        if hasScores {
                            Text(record.ratioScore)
                                .font(.caption.monospacedDigit().weight(.bold))
                                .foregroundStyle(winnerTint)
                            Text("·")
                                .foregroundStyle(AIscendTheme.Colors.textMuted)
                        }
                        Text(record.createdAt.formatted(.relative(presentation: .named)))
                            .foregroundStyle(AIscendTheme.Colors.textMuted)
                    }
                    .font(.caption)
                    .lineLimit(1)
                }

                Spacer(minLength: 4)

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
            }
            .padding(AIscendTheme.Spacing.medium)
            .background(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                    .fill(AIscendTheme.Colors.surfaceGlass)
            )
            .overlay(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                    .stroke(AIscendTheme.Colors.borderSubtle)
            )
            .contentShape(RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            "\(winnerTitle). \(record.personAName) versus \(record.personBName)."
                + (hasScores ? " Ratios won \(record.ratioScore)." : "")
                + " \(record.createdAt.formatted(date: .abbreviated, time: .omitted))."
        )
        .accessibilityIdentifier("previous-battle-card-\(record.id)")
    }
}

struct CompetitorPhotos: View {
    let record: ArchivedRatioBattleRecord

    var body: some View {
        HStack(spacing: -10) {
            BattleThumbnail(
                cacheKey: "\(record.id)-a",
                data: record.personAPhotoData,
                tint: MogBattleParticipantSlot.person1.accent,
                highlighted: record.winner == .personA
            )
            BattleThumbnail(
                cacheKey: "\(record.id)-b",
                data: record.personBPhotoData,
                tint: MogBattleParticipantSlot.person2.accent,
                highlighted: record.winner == .personB
            )
        }
        .accessibilityHidden(true)
    }
}

/// Battle photos are stored at full resolution. Decoding them in `body` ran on the main thread
/// on every redraw; decode once, off-main, at thumbnail size, and keep the result.
private struct BattleThumbnail: View {
    let cacheKey: String
    let data: Data?
    let tint: Color
    let highlighted: Bool

    private static let cache = NSCache<NSString, UIImage>()
    private static let side: CGFloat = 46

    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Circle().fill(AIscendTheme.Colors.surfaceMuted)
            if let image = image ?? Self.cache.object(forKey: cacheKey as NSString) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Image(systemName: "person.fill")
                    .font(.system(size: 18))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
            }
        }
        .frame(width: Self.side, height: Self.side)
        .clipShape(Circle())
        .overlay(Circle().stroke(highlighted ? tint : AIscendTheme.Colors.appBackground, lineWidth: highlighted ? 2.5 : 2))
        .task(id: cacheKey) {
            let key = cacheKey as NSString
            guard image == nil, Self.cache.object(forKey: key) == nil, let data else { return }
            let pixelSide = Self.side * 3
            let thumbnail = await Task.detached(priority: .userInitiated) { () -> UIImage? in
                guard let full = UIImage(data: data), full.size.width > 0, full.size.height > 0 else { return nil }
                // Fill the circle: scale so the shorter side matches, keeping the aspect ratio.
                let scale = pixelSide / min(full.size.width, full.size.height)
                return full.preparingThumbnail(
                    of: CGSize(width: full.size.width * scale, height: full.size.height * scale)
                )
            }.value
            if let thumbnail {
                Self.cache.setObject(thumbnail, forKey: key)
                image = thumbnail
            }
        }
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

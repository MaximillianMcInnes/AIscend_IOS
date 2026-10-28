//
//  ProgressView.swift
//  AIscend
//
//  Created by Codex on 5/24/26.
//

import SwiftUI

struct ProgressView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @ObservedObject var dailyPhotoStore: DailyPhotoStore
    @StateObject private var paywallRouter = PaywallRouter.shared

    let isPremium: Bool
    var onRequestPremiumFeature: (AIScendPremiumFeature, String) -> Void
    var onDismiss: (() -> Void)?

    @State private var scanEntries: [ProgressScanEntry] = []
    @State private var isLoadingScans = true
    @State private var scanErrorMessage: String?
    @State private var selectedScans: [ProgressScanEntry] = []
    @State private var selectedDailyPhotos: [ProgressDailyPhotoEntry] = []
    @State private var comparisonItem: ProgressComparisonItem?
    @State private var appeared = false
    @State private var didFireOpenHaptic = false
    @State private var lastComparisonKind: ProgressComparisonKind?
    @State private var calendarMode: ProgressCalendarMode = .dailyPhotos
    @State private var visibleCalendarMonth = Calendar.current.progressStartOfMonth(for: .now)

    private let scanRepository: any ScanResultsRepositoryProtocol

    init(
        dailyPhotoStore: DailyPhotoStore,
        isPremium: Bool = false,
        scanRepository: any ScanResultsRepositoryProtocol = ScanResultsRepository(),
        onRequestPremiumFeature: @escaping (AIScendPremiumFeature, String) -> Void = { _, _ in },
        onDismiss: (() -> Void)? = nil
    ) {
        self.dailyPhotoStore = dailyPhotoStore
        self.isPremium = isPremium
        self.scanRepository = scanRepository
        self.onRequestPremiumFeature = onRequestPremiumFeature
        self.onDismiss = onDismiss
    }

    private var dailyPhotoEntries: [ProgressDailyPhotoEntry] {
        dailyPhotoStore
            .sortedEntries(order: .oldestFirst)
            .map { entry in
                ProgressDailyPhotoEntry(
                    entry: entry,
                    localURL: dailyPhotoStore.imageURL(for: entry)
                )
            }
            .sorted { $0.date < $1.date }
    }

    private var stats: ProgressStats {
        ProgressStats(scans: scanEntries, dailyPhotos: dailyPhotoEntries)
    }

    private var timeComparisonSlots: [ProgressTimeComparisonSlot] {
        ProgressTimeComparisonSlot.make(scanEntries: scanEntries, dailyPhotoEntries: dailyPhotoEntries)
    }

    var body: some View {
        screenBody.aiscendScreen("progress")
    }

    @ViewBuilder
    private var screenBody: some View {
        ZStack {
            AIscendBackdrop()
            DashboardAmbientLayer()

            GeometryReader { geometry in
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                        ProgressHeader(onDismiss: close)
                            .progressEntrance(appeared, index: 0)

                        ProgressStatsChips(stats: stats)
                            .progressEntrance(appeared, index: 1)

                        ProgressCalendarSection(
                            mode: $calendarMode,
                            visibleMonth: $visibleCalendarMonth,
                            dailyPhotoEntries: dailyPhotoEntries,
                            scanEntries: scanEntries,
                            selectedDailyPhotoIDs: Set(selectedDailyPhotos.map(\.id)),
                            selectedScanIDs: Set(selectedScans.map(\.id)),
                            onSelectDailyPhoto: { entry in
                                guard isPremium else {
                                    onRequestPremiumFeature(.dailyPhotoProgress, "progress-calendar-daily-photo")
                                    return
                                }

                                handleDailyPhotoSelection(entry)
                            },
                            onSelectScan: handleScanSelection
                        )
                        .progressEntrance(appeared, index: 2)

                        if isPremium {
                            ProgressTimeComparisonSection(
                                slots: timeComparisonSlots,
                                onSelect: presentComparison
                            )
                            .progressEntrance(appeared, index: 3)
                        } else {
                            ProgressPremiumLockedSection(
                                title: "Unlock time comparisons",
                                message: "Premium opens 30-day, 3-month, 6-month, and 1-year comparison jumps so progress is easier to read.",
                                symbol: "calendar.badge.clock",
                                actionTitle: "Unlock Progress",
                                action: {
                                    onRequestPremiumFeature(.dailyPhotoProgress, "progress-time-comparisons")
                                }
                            )
                            .progressEntrance(appeared, index: 3)
                        }

                        ScanProgressCarousel(
                            entries: scanEntries,
                            isLoading: isLoadingScans,
                            errorMessage: scanErrorMessage,
                            selectedIDs: Set(selectedScans.map(\.id)),
                            onSelect: handleScanSelection,
                            onRetry: {
                                Task {
                                    await loadScans()
                                }
                            }
                        )
                        .progressEntrance(appeared, index: 4)

                        if isPremium {
                            DailyPhotoProgressGrid(
                                entries: dailyPhotoEntries,
                                selectedIDs: Set(selectedDailyPhotos.map(\.id)),
                                onSelect: handleDailyPhotoSelection,
                                onCompareLatest: compareLatestDailyPhotos
                            )
                            .progressEntrance(appeared, index: 5)
                        } else {
                            ProgressPremiumLockedSection(
                                title: "Unlock daily photo progress",
                                message: "Premium keeps the full visual timeline, daily photo comparisons, and longer-term routine evidence in one place.",
                                symbol: "photo.stack.fill",
                                actionTitle: "Unlock Timeline",
                                action: {
                                    onRequestPremiumFeature(.dailyPhotoProgress, "progress-daily-photo-grid")
                                }
                            )
                            .progressEntrance(appeared, index: 5)
                        }
                    }
                    .frame(maxWidth: min(760, geometry.size.width - 40), alignment: .leading)
                    .padding(.horizontal, max(20, (geometry.size.width - 760) / 2))
                    .padding(.top, AIscendTheme.Spacing.large)
                    .padding(.bottom, AIscendTheme.Layout.floatingTabBarClearance + AIscendTheme.Spacing.xLarge)
                }
            }
        }
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .preferredColorScheme(.dark)
        .task {
            await loadScans()
        }
        .onAppear {
            if !didFireOpenHaptic {
                AIscendHaptics.lightTap()
                didFireOpenHaptic = true
            }

            withAnimation(reduceMotion ? nil : .spring(response: 0.64, dampingFraction: 0.86).delay(0.04)) {
                appeared = true
            }
        }
        .sheet(item: $comparisonItem) { item in
            ProgressComparisonView(item: item)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .fullScreenCover(item: $paywallRouter.activePaywall) { route in
            PaywallView(presentation: route.presentation) {
                paywallRouter.activePaywall = nil
            }
        }
    }

    @MainActor
    private func loadScans() async {
        isLoadingScans = true
        scanErrorMessage = nil

        let records = await scanRepository.loadPersistedArchive()
        let entries = ProgressScanEntry.makeEntries(from: records)
        scanEntries = entries
        isLoadingScans = false

        if entries.contains(where: { ($0.delta ?? 0) > 0.05 }) {
            AIscendHaptics.success()
        }
    }

    private func handleScanSelection(_ entry: ProgressScanEntry) {
        AIscendHaptics.lightTap()

        if selectedScans.contains(where: { $0.id == entry.id }) {
            selectedScans.removeAll { $0.id == entry.id }
            return
        }

        selectedScans.append(entry)

        if selectedScans.count == 2 {
            let sorted = selectedScans.sorted { $0.date < $1.date }
            presentComparison(.scan(old: sorted[0], new: sorted[1]))
            selectedScans.removeAll()
        } else if selectedScans.count > 2 {
            selectedScans = [entry]
        }
    }

    private func handleDailyPhotoSelection(_ entry: ProgressDailyPhotoEntry) {
        AIscendHaptics.lightTap()

        if selectedDailyPhotos.contains(where: { $0.id == entry.id }) {
            selectedDailyPhotos.removeAll { $0.id == entry.id }
            return
        }

        selectedDailyPhotos.append(entry)

        if selectedDailyPhotos.count == 2 {
            let sorted = selectedDailyPhotos.sorted { $0.date < $1.date }
            presentComparison(.dailyPhoto(old: sorted[0], new: sorted[1]))
            selectedDailyPhotos.removeAll()
        } else if selectedDailyPhotos.count > 2 {
            selectedDailyPhotos = [entry]
        }
    }

    private func compareLatestDailyPhotos() {
        let entries = dailyPhotoEntries
        guard entries.count >= 2,
              let oldest = entries.first,
              let latest = entries.last
        else {
            return
        }

        presentComparison(.dailyPhoto(old: oldest, new: latest))
    }

    private func presentComparison(_ item: ProgressComparisonItem) {
        guard isPremium || PremiumAccessManager.shared.isPremium else {
            RetentionAnalyticsManager.shared.recordPremiumActionAttempted()
            paywallRouter.requirePremium(placement: .progressComparison) {}
            return
        }

        AIscendHaptics.lightTap()
        AIscendHaptics.mediumImpact()
        AnalyticsManager.log(.progressComparisonViewed, parameters: [
            "comparison_kind": item.kind.analyticsValue
        ])

        if let lastComparisonKind, lastComparisonKind != item.kind {
            AIscendHaptics.mediumImpact()
        }

        lastComparisonKind = item.kind
        comparisonItem = item
    }

    private func close() {
        if let onDismiss {
            onDismiss()
        } else {
            dismiss()
        }
    }
}

struct ProgressHeader: View {
    let onDismiss: () -> Void

    @State private var shimmerOffset: CGFloat = -120

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                    AIscendBadge(title: "Progress lab", symbol: "chart.xyaxis.line", style: .accent)

                    Text("Your Progress")
                        .font(.system(size: 38, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .overlay(alignment: .leading) {
                            LinearGradient(
                                colors: [
                                    .clear,
                                    Color.white.opacity(0.38),
                                    .clear
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                            .frame(width: 84)
                            .offset(x: shimmerOffset)
                            .blendMode(.screen)
                            .allowsHitTesting(false)
                        }
                        .clipped()

                    Text("Track how your face, scores, and routine evolve over time.")
                        .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)

                AIscendTopBarButton(symbol: "chevron.left", action: onDismiss)
                    .accessibilityLabel("Back to dashboard")
            }
        }
        .padding(AIscendTheme.Spacing.xLarge)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.extraLarge, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            AIscendTheme.Colors.cardGradientStart.opacity(0.98),
                            AIscendTheme.Colors.accentDeep.opacity(0.34),
                            AIscendTheme.Colors.cardGradientEnd.opacity(1)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: AIscendTheme.Radius.extraLarge, style: .continuous)
                        .fill(
                            RadialGradient(
                                colors: [
                                    AIscendTheme.Colors.accentGlow.opacity(0.16),
                                    .clear
                                ],
                                center: .topTrailing,
                                startRadius: 20,
                                endRadius: 320
                            )
                        )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.extraLarge, style: .continuous)
                .stroke(
                    LinearGradient(
                        colors: [
                            AIscendTheme.Colors.borderStrong,
                            AIscendTheme.Colors.accentGlow.opacity(0.22),
                            AIscendTheme.Colors.borderSubtle
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        )
        .shadow(color: AIscendTheme.Colors.accentPrimary.opacity(0.18), radius: 28, x: 0, y: 16)
        .onAppear {
            withAnimation(.easeInOut(duration: 1.8).delay(0.18)) {
                shimmerOffset = 320
            }
        }
    }
}

struct ProgressStatsChips: View {
    let stats: ProgressStats

    @State private var reveal = false

    var body: some View {
        LazyVGrid(
            columns: [
                GridItem(.flexible(), spacing: AIscendTheme.Spacing.small),
                GridItem(.flexible(), spacing: AIscendTheme.Spacing.small)
            ],
            spacing: AIscendTheme.Spacing.small
        ) {
            ProgressStatChip(title: "Best score", value: stats.bestScoreLabel, symbol: "crown.fill", accent: .dawn)
                .progressEntrance(reveal, index: 0, distance: 10)
            ProgressStatChip(title: "Biggest improvement", value: stats.biggestImprovementLabel, symbol: "arrow.up.right", accent: .mint)
                .progressEntrance(reveal, index: 1, distance: 10)
            ProgressStatChip(title: "Total scans", value: "\(stats.totalScans)", symbol: "face.smiling", accent: .sky)
                .progressEntrance(reveal, index: 2, distance: 10)
            ProgressStatChip(title: "Daily photos logged", value: "\(stats.dailyPhotosLogged)", symbol: "photo.stack.fill", accent: .mint)
                .progressEntrance(reveal, index: 3, distance: 10)
        }
        .onAppear {
            withAnimation(.spring(response: 0.52, dampingFraction: 0.88).delay(0.14)) {
                reveal = true
            }
        }
    }
}

enum ProgressCalendarMode: String, CaseIterable, Identifiable {
    case dailyPhotos
    case scans

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dailyPhotos:
            "Photos"
        case .scans:
            "Scans"
        }
    }

    var toggleTitle: String {
        switch self {
        case .dailyPhotos:
            "All scans"
        case .scans:
            "Daily photos"
        }
    }
}

struct ProgressCalendarSection: View {
    @Binding var mode: ProgressCalendarMode
    @Binding var visibleMonth: Date
    let dailyPhotoEntries: [ProgressDailyPhotoEntry]
    let scanEntries: [ProgressScanEntry]
    let selectedDailyPhotoIDs: Set<String>
    let selectedScanIDs: Set<String>
    let onSelectDailyPhoto: (ProgressDailyPhotoEntry) -> Void
    let onSelectScan: (ProgressScanEntry) -> Void

    private let columns = Array(
        repeating: GridItem(.flexible(), spacing: 8),
        count: 7
    )

    private var calendar: Calendar {
        Calendar.current
    }

    private var monthTitle: String {
        ProgressDateFormatter.monthTitle.string(from: visibleMonth)
    }

    private var weekdaySymbols: [String] {
        ["M", "T", "W", "T", "F", "S", "S"]
    }

    private var daySlots: [ProgressCalendarDaySlot] {
        let monthStart = calendar.progressStartOfMonth(for: visibleMonth)
        guard
            let dayRange = calendar.range(of: .day, in: .month, for: monthStart),
            let dayCount = dayRange.last
        else {
            return []
        }

        let leadingBlanks = calendar.progressLeadingBlankCount(for: monthStart)
        var slots = Array(repeating: ProgressCalendarDaySlot.empty, count: leadingBlanks)

        for day in 1...dayCount {
            guard let date = calendar.date(byAdding: .day, value: day - 1, to: monthStart) else {
                continue
            }

            slots.append(.day(date))
        }

        let remainder = slots.count % 7
        if remainder != 0 {
            slots.append(contentsOf: Array(repeating: .empty, count: 7 - remainder))
        }

        return slots
    }

    private var dailyPhotoEntriesByDay: [String: ProgressDailyPhotoEntry] {
        Dictionary(uniqueKeysWithValues: dailyPhotoEntries.map { (calendar.progressDayKey(for: $0.date), $0) })
    }

    private var scanEntriesByDay: [String: ProgressScanEntry] {
        Dictionary(
            grouping: scanEntries,
            by: { calendar.progressDayKey(for: $0.date) }
        )
        .compactMapValues { entries in
            entries.max { lhs, rhs in
                lhs.date < rhs.date
            }
        }
    }

    private var activeCount: Int {
        switch mode {
        case .dailyPhotos:
            dailyPhotoEntries.filter { calendar.isDate($0.date, equalTo: visibleMonth, toGranularity: .month) }.count
        case .scans:
            scanEntries.filter { calendar.isDate($0.date, equalTo: visibleMonth, toGranularity: .month) }.count
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            header

            modeSwitch

            VStack(spacing: 12) {
                monthControls

                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(weekdaySymbols.indices, id: \.self) { index in
                        Text(weekdaySymbols[index])
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textMuted)
                            .frame(maxWidth: .infinity)
                    }

                    ForEach(Array(daySlots.enumerated()), id: \.offset) { _, slot in
                        switch slot {
                        case .empty:
                            Color.clear
                                .aspectRatio(1, contentMode: .fit)
                        case .day(let date):
                            calendarCell(for: date)
                        }
                    }
                }
            }
            .padding(AIscendTheme.Spacing.medium)
            .background(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(Color.white.opacity(0.96))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .stroke(Color.black.opacity(0.05), lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.18), radius: 24, x: 0, y: 14)
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: AIscendTheme.Spacing.medium) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Progress Calendar")
                    .aiscendTextStyle(.sectionTitle)

                Text(activeCount == 1 ? "1 entry this month" : "\(activeCount) entries this month")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
            }

            Spacer(minLength: 0)

            Button {
                withAnimation(AIscendTheme.Motion.reveal) {
                    mode = mode == .dailyPhotos ? .scans : .dailyPhotos
                }
            } label: {
                HStack(spacing: 5) {
                    Text(mode.toggleTitle)
                    Image(systemName: "arrow.right")
                }
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
            }
            .buttonStyle(.plain)
        }
    }

    private var modeSwitch: some View {
        HStack(spacing: 6) {
            ForEach(ProgressCalendarMode.allCases) { option in
                Button {
                    withAnimation(AIscendTheme.Motion.reveal) {
                        mode = option
                    }
                } label: {
                    Text(option.title)
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(mode == option ? AIscendTheme.Colors.textPrimary : AIscendTheme.Colors.textMuted)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(
                            Capsule(style: .continuous)
                                .fill(mode == option ? AIscendTheme.Colors.surfaceInteractive : AIscendTheme.Colors.surfaceHighlight.opacity(0.54))
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(5)
        .background(
            Capsule(style: .continuous)
                .fill(Color.black.opacity(0.20))
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }

    private var monthControls: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            Button {
                changeMonth(by: -1)
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(Color.black.opacity(0.86))
                    .frame(width: 34, height: 34)
            }
            .buttonStyle(PressableScaleButtonStyle())
            .accessibilityLabel("Previous month")

            Spacer(minLength: 0)

            Text(monthTitle)
                .font(.system(size: 18, weight: .black, design: .rounded))
                .foregroundStyle(Color.black.opacity(0.90))
                .monospacedDigit()

            Spacer(minLength: 0)

            Button {
                changeMonth(by: 1)
            } label: {
                Image(systemName: "chevron.right")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(Color.black.opacity(0.16))
                    .frame(width: 34, height: 34)
            }
            .buttonStyle(PressableScaleButtonStyle())
            .accessibilityLabel("Next month")
        }
    }

    @ViewBuilder
    private func calendarCell(for date: Date) -> some View {
        let dayKey = calendar.progressDayKey(for: date)
        let dayNumber = calendar.component(.day, from: date)

        switch mode {
        case .dailyPhotos:
            if let entry = dailyPhotoEntriesByDay[dayKey] {
                Button {
                    onSelectDailyPhoto(entry)
                } label: {
                    ProgressCalendarPhotoDay(
                        dayNumber: dayNumber,
                        asset: entry.imageAsset,
                        isSelected: selectedDailyPhotoIDs.contains(entry.id),
                        isToday: calendar.isDateInToday(date)
                    )
                }
                .buttonStyle(PressableScaleButtonStyle())
                .accessibilityLabel("Daily photo for \(entry.dateLabel)")
            } else {
                ProgressCalendarPlainDay(
                    dayNumber: dayNumber,
                    isToday: calendar.isDateInToday(date)
                )
            }
        case .scans:
            if let entry = scanEntriesByDay[dayKey] {
                Button {
                    onSelectScan(entry)
                } label: {
                    ProgressCalendarScanDay(
                        dayNumber: dayNumber,
                        scoreLabel: entry.score.map { String(Int($0.rounded())) },
                        isSelected: selectedScanIDs.contains(entry.id),
                        isToday: calendar.isDateInToday(date)
                    )
                }
                .buttonStyle(PressableScaleButtonStyle())
                .accessibilityLabel("Scan from \(entry.dateLabel), score \(entry.scoreLabel)")
            } else {
                ProgressCalendarPlainDay(
                    dayNumber: dayNumber,
                    isToday: calendar.isDateInToday(date)
                )
            }
        }
    }

    private func changeMonth(by value: Int) {
        withAnimation(AIscendTheme.Motion.reveal) {
            visibleMonth = calendar.date(byAdding: .month, value: value, to: visibleMonth) ?? visibleMonth
        }
    }
}

private enum ProgressCalendarDaySlot: Hashable {
    case empty
    case day(Date)
}

private struct ProgressCalendarPlainDay: View {
    let dayNumber: Int
    let isToday: Bool

    var body: some View {
        Text("\(dayNumber)")
            .font(.system(size: 15, weight: isToday ? .black : .bold, design: .rounded))
            .foregroundStyle(isToday ? Color.black : Color.black.opacity(0.68))
            .frame(maxWidth: .infinity)
            .aspectRatio(1, contentMode: .fit)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(isToday ? Color.black.opacity(0.06) : Color.clear)
            )
    }
}

private struct ProgressCalendarPhotoDay: View {
    let dayNumber: Int
    let asset: ProgressImageAsset
    let isSelected: Bool
    let isToday: Bool

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.black.opacity(0.88))

            if asset.hasImage {
                AIscendCachedImage(localURL: asset.localURL, remoteURL: asset.remoteURL, maxPixelDimension: 240) {
                    Color.black.opacity(0.88)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
            }

            LinearGradient(
                colors: [
                    Color.clear,
                    Color.black.opacity(0.58)
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            Text("\(dayNumber)")
                .font(.system(size: 10, weight: .black, design: .rounded))
                .foregroundStyle(.white)
                .padding(.horizontal, 5)
                .padding(.vertical, 3)
                .background(Capsule(style: .continuous).fill(Color.black.opacity(0.54)))
                .padding(4)
        }
        .frame(maxWidth: .infinity)
        .aspectRatio(1, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .stroke(
                    isSelected ? AIscendTheme.Colors.accentMint : isToday ? Color.black.opacity(0.36) : Color.clear,
                    lineWidth: isSelected ? 2 : 1
                )
        )
        .shadow(color: Color.black.opacity(isSelected ? 0.26 : 0.10), radius: isSelected ? 12 : 6, x: 0, y: 5)
    }
}

private struct ProgressCalendarScanDay: View {
    let dayNumber: Int
    let scoreLabel: String?
    let isSelected: Bool
    let isToday: Bool

    var body: some View {
        VStack(spacing: 1) {
            Text("\(dayNumber)")
                .font(.system(size: 15, weight: .black, design: .rounded))
                .foregroundStyle(.white)
                .monospacedDigit()

            if let scoreLabel {
                Text(scoreLabel)
                    .font(.system(size: 9, weight: .black, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
                    .monospacedDigit()
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity)
        .aspectRatio(1, contentMode: .fit)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.black.opacity(0.92))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .stroke(
                    isSelected ? AIscendTheme.Colors.accentMint : isToday ? Color.black.opacity(0.32) : Color.black.opacity(0.08),
                    lineWidth: isSelected ? 2 : 1
                )
        )
        .shadow(color: Color.black.opacity(isSelected ? 0.30 : 0.14), radius: isSelected ? 12 : 7, x: 0, y: 5)
    }
}

struct ProgressTimeComparisonSection: View {
    let slots: [ProgressTimeComparisonSlot]
    let onSelect: (ProgressComparisonItem) -> Void

    @State private var revealCards = false

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(alignment: .bottom, spacing: AIscendTheme.Spacing.medium) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                    Text("Time Comparisons")
                        .aiscendTextStyle(.sectionTitle)

                    Text("Jump from latest to 30 days, 3 months, 6 months, or 1 year back.")
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
                    ForEach(Array(slots.enumerated()), id: \.element.id) { index, slot in
                        if let item = slot.item {
                            Button {
                                onSelect(item)
                            } label: {
                                ProgressTimeComparisonCard(slot: slot)
                            }
                            .buttonStyle(PressableScaleButtonStyle())
                            .accessibilityLabel("Compare \(slot.window.title)")
                            .progressEntrance(revealCards, index: index, distance: 14)
                        } else {
                            ProgressTimeComparisonCard(slot: slot)
                                .progressEntrance(revealCards, index: index, distance: 14)
                        }
                    }
                }
                .padding(.horizontal, AIscendTheme.Spacing.xSmall)
                .padding(.vertical, AIscendTheme.Spacing.xSmall)
            }
        }
        .onAppear {
            revealCards = false
            withAnimation(.spring(response: 0.54, dampingFraction: 0.88).delay(0.16)) {
                revealCards = true
            }
        }
        .onChange(of: slots.map(\.id)) { _, _ in
            revealCards = false
            withAnimation(.spring(response: 0.54, dampingFraction: 0.88).delay(0.08)) {
                revealCards = true
            }
        }
    }
}

struct ProgressTimeComparisonCard: View {
    let slot: ProgressTimeComparisonSlot

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            HStack(spacing: AIscendTheme.Spacing.small) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(slot.window.title)
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)

                    Text(slot.caption)
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                }

                Spacer(minLength: 0)

                ProgressTimeKindBadge(slot: slot)
            }

            if let item = slot.item {
                ZStack {
                    HStack(spacing: AIscendTheme.Spacing.small) {
                        ProgressImageCard(
                            asset: item.oldImage,
                            label: item.oldLabel,
                            subtitle: item.oldDetail,
                            isHighlighted: false,
                            isSelected: false,
                            cornerRadius: 18
                        )
                        .frame(width: 96)

                        ProgressImageCard(
                            asset: item.newImage,
                            label: item.newLabel,
                            subtitle: item.newDetail,
                            isHighlighted: true,
                            isSelected: false,
                            cornerRadius: 18
                        )
                        .frame(width: 96)
                    }

                    Image(systemName: "arrow.right")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .frame(width: 32, height: 32)
                        .background(
                            Circle()
                                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.96))
                        )
                        .overlay(
                            Circle()
                                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
                        )
                        .shadow(color: Color.black.opacity(0.24), radius: 12, x: 0, y: 8)
                }
                .frame(maxWidth: .infinity)

                HStack(spacing: AIscendTheme.Spacing.small) {
                    Text("\(item.oldDateLabel) to \(item.newDateLabel)")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)

                    Spacer(minLength: 0)

                    if let scanDelta = item.scanDelta {
                        ProgressAnimatedDeltaBadge(delta: scanDelta)
                    }
                }
            } else {
                ProgressTimeEmptyComparison(window: slot.window)
            }
        }
        .frame(width: 260, alignment: .leading)
        .padding(AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            AIscendTheme.Colors.surfaceHighlight.opacity(slot.item == nil ? 0.52 : 0.86),
                            AIscendTheme.Colors.surfaceMuted.opacity(slot.item == nil ? 0.58 : 0.94)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(slot.item == nil ? AIscendTheme.Colors.borderSubtle : AIscendTheme.Colors.accentGlow.opacity(0.28), lineWidth: 1)
        )
        .shadow(color: slot.item == nil ? Color.black.opacity(0.16) : AIscendTheme.Colors.accentPrimary.opacity(0.16), radius: 18, x: 0, y: 12)
    }
}

private struct ProgressTimeKindBadge: View {
    let slot: ProgressTimeComparisonSlot

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: slot.kindSymbol)
                .font(.system(size: 10, weight: .bold))

            Text(slot.kindTitle)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.72)
        }
        .foregroundStyle(slot.item == nil ? AIscendTheme.Colors.textMuted : AIscendTheme.Colors.accentGlow)
        .padding(.horizontal, AIscendTheme.Spacing.small)
        .padding(.vertical, 7)
        .background(
            Capsule(style: .continuous)
                .fill((slot.item == nil ? AIscendTheme.Colors.surfaceHighlight : AIscendTheme.Colors.accentPrimary).opacity(0.16))
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke((slot.item == nil ? AIscendTheme.Colors.borderSubtle : AIscendTheme.Colors.accentGlow).opacity(0.26), lineWidth: 1)
        )
    }
}

private struct ProgressTimeEmptyComparison: View {
    let window: ProgressTimeComparisonWindow

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            HStack(spacing: AIscendTheme.Spacing.small) {
                ProgressTimePlaceholderImage(symbol: "calendar")
                    .frame(width: 82)

                ProgressTimePlaceholderImage(symbol: "plus")
                    .frame(width: 82)
            }
            .frame(maxWidth: .infinity)

            Text("Add a photo or scan near \(window.lowercaseTitle) to unlock this comparison.")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                .fixedSize(horizontal: false, vertical: true)
                .lineLimit(2)
        }
    }
}

private struct ProgressTimePlaceholderImage: View {
    let symbol: String

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(hex: "171B26").opacity(0.78),
                            Color(hex: "0A0D14").opacity(0.9)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            Image(systemName: symbol)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
        }
        .aspectRatio(ScanPhotoLayout.portraitAspectRatio, contentMode: .fit)
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }
}

struct ScanProgressCarousel: View {
    let entries: [ProgressScanEntry]
    let isLoading: Bool
    let errorMessage: String?
    let selectedIDs: Set<String>
    let onSelect: (ProgressScanEntry) -> Void
    let onRetry: () -> Void
    @State private var revealCards = false

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            sectionHeader

            if isLoading {
                ProgressLoadingCard(title: "Loading scan comparisons")
            } else if let errorMessage {
                ProgressEmptyState(
                    title: "Scan archive paused",
                    message: errorMessage,
                    symbol: "icloud.slash",
                    actionTitle: "Try Again",
                    action: onRetry
                )
            } else if entries.count < 2 {
                ProgressEmptyState(
                    title: "One more scan unlocks progress",
                    message: "Complete another facial scan to compare front-face images, score movement, and visible changes over time.",
                    symbol: "camera.aperture"
                )
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                        ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                            ScanComparisonCard(
                                entry: entry,
                                appearanceIndex: index,
                                isVisible: revealCards,
                                isSelected: selectedIDs.contains(entry.id),
                                onTap: {
                                    onSelect(entry)
                                }
                            )
                            .frame(width: entry.isLatest ? 292 : 246)
                        }
                    }
                    .padding(.horizontal, AIscendTheme.Spacing.xSmall)
                    .padding(.vertical, AIscendTheme.Spacing.xSmall)
                }
            }
        }
        .onAppear {
            revealCards = false
            withAnimation(.spring(response: 0.54, dampingFraction: 0.88).delay(0.12)) {
                revealCards = true
            }
        }
        .onChange(of: entries.map(\.id)) { _, _ in
            revealCards = false
            withAnimation(.spring(response: 0.54, dampingFraction: 0.88).delay(0.08)) {
                revealCards = true
            }
        }
    }

    private var sectionHeader: some View {
        HStack(alignment: .bottom, spacing: AIscendTheme.Spacing.medium) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                Text("Scan Comparisons")
                    .aiscendTextStyle(.sectionTitle)

                Text(entries.count >= 2 ? "Tap any two scans to compare their front photos. The latest scan gets the largest preview." : "Front-face scans only.")
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
            }

            Spacer(minLength: 0)

            if entries.count >= 2 {
                AIscendBadge(title: "Front only", symbol: "person.crop.square", style: .neutral)
            }
        }
    }
}

struct ScanComparisonCard: View {
    let entry: ProgressScanEntry
    let appearanceIndex: Int
    let isVisible: Bool
    let isSelected: Bool
    let onTap: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var glowPulse = false

    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                ProgressImageCard(
                    asset: entry.imageAsset,
                    label: entry.relativeLabel,
                    isHighlighted: entry.isLatest,
                    isSelected: isSelected
                )

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                    HStack(alignment: .firstTextBaseline) {
                        if let score = entry.score {
                            ProgressAnimatedNumber(
                                value: score,
                                format: "%.1f",
                                fontSize: entry.isLatest ? 34 : 28
                            )
                        } else {
                            Text("-")
                                .font(.system(size: entry.isLatest ? 34 : 28, weight: .bold, design: .rounded))
                                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        }

                        Text("overall")
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)

                        Spacer(minLength: 0)
                    }

                    HStack {
                        Text(entry.dateLabel)
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                            .lineLimit(1)

                        Spacer(minLength: 0)

                        ProgressAnimatedDeltaBadge(delta: entry.delta)
                    }
                }
            }
            .padding(AIscendTheme.Spacing.medium)
            .background(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(hex: "151827").opacity(0.98),
                                entry.isLatest ? AIscendTheme.Colors.accentDeep.opacity(0.34) : AIscendTheme.Colors.surfaceMuted.opacity(0.94)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .stroke(
                        isSelected
                        ? AIscendTheme.Colors.accentMint.opacity(0.72)
                        : entry.isLatest
                        ? AIscendTheme.Colors.accentGlow.opacity(0.34)
                        : AIscendTheme.Colors.borderSubtle,
                        lineWidth: isSelected ? 1.5 : 1
                    )
            )
            .shadow(
                color: entry.isLatest ? AIscendTheme.Colors.accentPrimary.opacity(glowPulse ? 0.34 : 0.16) : Color.black.opacity(0.28),
                radius: entry.isLatest ? (glowPulse ? 32 : 20) : 16,
                x: 0,
                y: 12
            )
        }
        .buttonStyle(PressableScaleButtonStyle())
        .progressEntrance(isVisible, index: appearanceIndex, distance: 16)
        .onAppear {
            guard entry.isLatest, !reduceMotion else {
                return
            }

            withAnimation(.easeInOut(duration: 1.9).repeatForever(autoreverses: true)) {
                glowPulse = true
            }
        }
        .accessibilityLabel("Select \(entry.relativeLabel), score \(entry.scoreLabel)")
    }
}

struct DailyPhotoProgressGrid: View {
    let entries: [ProgressDailyPhotoEntry]
    let selectedIDs: Set<String>
    let onSelect: (ProgressDailyPhotoEntry) -> Void
    let onCompareLatest: () -> Void
    @State private var revealCards = false

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(alignment: .bottom, spacing: AIscendTheme.Spacing.medium) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                    Text("Daily Photo Progress")
                        .aiscendTextStyle(.sectionTitle)

                    Text(entries.count >= 2 ? "Select any two days for a before and after view." : "A clean visual timeline of your routine.")
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                }

                Spacer(minLength: 0)

                if entries.count >= 2 {
                    Button(action: onCompareLatest) {
                        Image(systemName: "rectangle.split.2x1.fill")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            .frame(width: 38, height: 38)
                            .background(
                                Circle()
                                    .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.92))
                            )
                            .overlay(
                                Circle()
                                    .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
                            )
                    }
                    .buttonStyle(PressableScaleButtonStyle())
                    .accessibilityLabel("Compare first and latest daily photos")
                }
            }

            if entries.isEmpty {
                ProgressEmptyState(
                    title: "No daily photos yet",
                    message: "Save a front-facing daily photo to start a calm, visual record of your routine.",
                    symbol: "photo.badge.plus"
                )
            } else {
                LazyVGrid(
                    columns: [
                        GridItem(.adaptive(minimum: 112), spacing: AIscendTheme.Spacing.small)
                    ],
                    spacing: AIscendTheme.Spacing.small
                ) {
                    ForEach(Array(entries.reversed().enumerated()), id: \.element.id) { index, entry in
                        Button {
                            onSelect(entry)
                        } label: {
                            ProgressImageCard(
                                asset: entry.imageAsset,
                                label: entry.relativeLabel,
                                subtitle: entry.dateLabel,
                                isHighlighted: entry.isToday,
                                isSelected: selectedIDs.contains(entry.id)
                            )
                        }
                        .buttonStyle(PressableScaleButtonStyle())
                        .progressEntrance(revealCards, index: index, distance: 14)
                        .accessibilityLabel("Select daily photo from \(entry.dateLabel)")
                    }
                }
            }
        }
        .onAppear {
            revealCards = false
            withAnimation(.spring(response: 0.54, dampingFraction: 0.88).delay(0.18)) {
                revealCards = true
            }
        }
        .onChange(of: entries.map(\.id)) { _, _ in
            revealCards = false
            withAnimation(.spring(response: 0.54, dampingFraction: 0.88).delay(0.08)) {
                revealCards = true
            }
        }
    }
}

struct ProgressComparisonView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let item: ProgressComparisonItem
    @State private var appeared = false

    var body: some View {
        ZStack {
            AIscendBackdrop()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                            AIscendBadge(title: item.badgeTitle, symbol: item.badgeSymbol, style: .accent)

                            Text(item.title)
                                .aiscendTextStyle(.sectionTitle)

                            Text(item.subtitle)
                                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                        }

                        Spacer(minLength: 0)

                        AIscendTopBarButton(symbol: "xmark") {
                            dismiss()
                        }
                    }

                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                            comparisonColumn(image: item.oldImage, label: item.oldLabel, detail: item.oldDetail, highlighted: false)
                            comparisonColumn(image: item.newImage, label: item.newLabel, detail: item.newDetail, highlighted: true)
                        }

                        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                            comparisonColumn(image: item.oldImage, label: item.oldLabel, detail: item.oldDetail, highlighted: false)
                            comparisonColumn(image: item.newImage, label: item.newLabel, detail: item.newDetail, highlighted: true)
                        }
                    }
                    .progressEntrance(appeared, index: 1, distance: 12)

                    if let scanDelta = item.scanDelta {
                        HStack(spacing: AIscendTheme.Spacing.small) {
                            ProgressAnimatedDeltaBadge(delta: scanDelta)

                            Text(scanDelta >= 0 ? "Overall score movement" : "A steadier read. Use the next scan to confirm the trend.")
                                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                        }
                        .padding(AIscendTheme.Spacing.medium)
                        .background(
                            RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.76))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
                        )
                    }

                    if let notes = item.notes, !notes.isEmpty {
                        DashboardGlassCard(tone: .subtle) {
                            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                                Text("Notes")
                                    .aiscendTextStyle(.cardTitle)

                                Text(notes)
                                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
                .padding(AIscendTheme.Spacing.large)
                .padding(.bottom, AIscendTheme.Spacing.xLarge)
            }
        }
        .opacity(appeared ? 1 : 0)
        .scaleEffect(appeared || reduceMotion ? 1 : 0.965)
        .onAppear {
            withAnimation(reduceMotion ? nil : .spring(response: 0.48, dampingFraction: 0.9)) {
                appeared = true
            }
        }
        .preferredColorScheme(.dark)
    }

    private func comparisonColumn(
        image: ProgressImageAsset,
        label: String,
        detail: String,
        highlighted: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            VStack(alignment: .leading, spacing: 3) {
                Text(label)
                    .aiscendTextStyle(.caption, color: highlighted ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.textMuted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)

                Text(detail)
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
            }

            ProgressImageCard(
                asset: image,
                label: nil,
                isHighlighted: highlighted,
                isSelected: false,
                cornerRadius: 24
            )
        }
        .frame(minWidth: 220)
        .padding(AIscendTheme.Spacing.small)
        .background(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceMuted.opacity(0.92))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(highlighted ? AIscendTheme.Colors.accentGlow.opacity(0.32) : AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
        .shadow(color: highlighted ? AIscendTheme.Colors.accentPrimary.opacity(0.26) : Color.black.opacity(0.24), radius: highlighted ? 24 : 14, x: 0, y: 12)
    }
}

struct ProgressPremiumLockedSection: View {
    let title: String
    let message: String
    let symbol: String
    let actionTitle: String
    let action: () -> Void

    var body: some View {
        DashboardGlassCard(tone: .premium) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                    AIscendIconOrb(symbol: symbol, accent: .dawn, size: 54)

                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                        HStack(spacing: AIscendTheme.Spacing.xSmall) {
                            AIscendBadge(title: "Premium", symbol: "lock.fill", style: .locked)

                            Spacer(minLength: 0)
                        }

                        Text(title)
                            .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)

                        Text(message)
                            .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                            .lineSpacing(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                VStack(spacing: AIscendTheme.Spacing.small) {
                    ProgressLockedPreviewRow(title: "Time-window comparisons", detail: "Jump from latest to historical checkpoints.")
                    ProgressLockedPreviewRow(title: "Visual timeline", detail: "Keep daily photo evidence organized.")
                    ProgressLockedPreviewRow(title: "Before/after sheets", detail: "Open larger side-by-side comparison views.")
                }

                Button(action: action) {
                    AIscendButtonLabel(title: actionTitle, leadingSymbol: "lock.open.fill", trailingSymbol: "arrow.right")
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
            }
        }
    }
}

private struct ProgressLockedPreviewRow: View {
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
            Image(systemName: "sparkles")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.accentGlow)
                .frame(width: 24, height: 24)
                .background(Circle().fill(AIscendTheme.Colors.accentGlow.opacity(0.12)))

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)

                Text(detail)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .padding(AIscendTheme.Spacing.small)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color.white.opacity(0.055))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.white.opacity(0.10), lineWidth: 1)
        )
    }
}

struct ProgressEmptyState: View {
    let title: String
    let message: String
    let symbol: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        DashboardGlassCard(tone: .subtle) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                    AIscendIconOrb(symbol: symbol, accent: .sky, size: 50)

                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                        Text(title)
                            .aiscendTextStyle(.cardTitle)

                        Text(message)
                            .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                if let actionTitle, let action {
                    Button(action: action) {
                        AIscendButtonLabel(title: actionTitle, leadingSymbol: "arrow.clockwise")
                    }
                    .buttonStyle(AIscendButtonStyle(variant: .secondary))
                }
            }
        }
    }
}

struct ProgressImageCard: View {
    let asset: ProgressImageAsset
    var label: String?
    var subtitle: String?
    var isHighlighted = false
    var isSelected = false
    var cornerRadius: CGFloat = 24

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            imagePlaceholder

            if asset.hasImage {
                GeometryReader { proxy in
                    AIscendCachedImage(
                        localURL: asset.localURL,
                        remoteURL: asset.remoteURL,
                        maxPixelDimension: 1_400,
                        contentMode: .fill
                    ) {
                        imagePlaceholder
                    }
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .clipped()
                }
            }

            LinearGradient(
                colors: [
                    .clear,
                    Color.black.opacity(0.72)
                ],
                startPoint: .center,
                endPoint: .bottom
            )

            if label != nil || subtitle != nil {
                VStack(alignment: .leading, spacing: 2) {
                    if let label {
                        Text(label)
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.72)
                    }

                    if let subtitle {
                        Text(subtitle)
                            .font(.system(size: 10, weight: .medium, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textMuted)
                            .lineLimit(1)
                            .minimumScaleFactor(0.72)
                    }
                }
                .padding(AIscendTheme.Spacing.small)
            }

            if isSelected {
                VStack {
                    HStack {
                        Spacer()
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundStyle(AIscendTheme.Colors.accentMint)
                            .padding(AIscendTheme.Spacing.small)
                    }
                    Spacer()
                }
            }
        }
        .aspectRatio(ScanPhotoLayout.portraitAspectRatio, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay {
            if isSelected || isHighlighted {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(
                        isSelected ? AIscendTheme.Colors.accentMint.opacity(0.82) : AIscendTheme.Colors.accentGlow.opacity(0.42),
                        lineWidth: isSelected ? 1.5 : 1
                    )
            }
        }
        .background(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(Color.clear)
                .shadow(color: isHighlighted ? AIscendTheme.Colors.accentPrimary.opacity(0.32) : .clear, radius: 24, x: 0, y: 0)
        )
    }

    private var imagePlaceholder: some View {
        ProgressImagePlaceholder(isLoading: asset.hasImage)
    }
}

private struct ProgressImagePlaceholder: View {
    let isLoading: Bool

    @State private var shimmerOffset: CGFloat = -140

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(hex: "171B26"),
                    Color(hex: "0A0D14")
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            VStack(spacing: AIscendTheme.Spacing.small) {
                Image(systemName: isLoading ? "photo" : "person.crop.rectangle")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow.opacity(0.72))

                Text(isLoading ? "Loading image" : "Image unavailable")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                    .multilineTextAlignment(.center)
            }
            .padding(AIscendTheme.Spacing.small)

            if isLoading {
                LinearGradient(
                    colors: [
                        .clear,
                        Color.white.opacity(0.13),
                        .clear
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .frame(width: 82)
                .offset(x: shimmerOffset)
                .blendMode(.screen)
            }
        }
        .onAppear {
            guard isLoading else { return }
            withAnimation(.linear(duration: 1.25).repeatForever(autoreverses: false)) {
                shimmerOffset = 240
            }
        }
    }
}

struct ProgressStats {
    let bestScoreLabel: String
    let biggestImprovementLabel: String
    let totalScans: Int
    let dailyPhotosLogged: Int

    init(scans: [ProgressScanEntry], dailyPhotos: [ProgressDailyPhotoEntry]) {
        totalScans = scans.count
        dailyPhotosLogged = dailyPhotos.count

        if let bestScore = scans.compactMap(\.score).max() {
            bestScoreLabel = String(format: "%.1f", bestScore)
        } else {
            bestScoreLabel = "-"
        }

        let bestDelta = scans.compactMap(\.delta).max() ?? 0
        biggestImprovementLabel = bestDelta > 0 ? String(format: "+%.1f", bestDelta) : "0.0"
    }
}

struct ProgressScanEntry: Identifiable, Hashable {
    let id: String
    let date: Date
    let score: Double?
    let delta: Double?
    let imageAsset: ProgressImageAsset
    let isLatest: Bool

    var scoreLabel: String {
        guard let score else {
            return "-"
        }

        return String(format: "%.1f", score)
    }

    var relativeLabel: String {
        if isLatest {
            return "Latest scan"
        }

        return ProgressDateFormatter.relativeLabel(for: date)
    }

    var dateLabel: String {
        ProgressDateFormatter.shortDate.string(from: date)
    }

    static func makeEntries(from records: [PersistedScanRecord]) -> [ProgressScanEntry] {
        let sortedRecords = records
            .filter(\.isDisplayable)
            .sorted { ($0.savedAt ?? .distantPast) < ($1.savedAt ?? .distantPast) }

        return sortedRecords.enumerated().map { index, record in
            let date = record.savedAt ?? .now
            let previousScore = index > 0 ? sortedRecords[index - 1].payload.scores.overall ?? sortedRecords[index - 1].overallScore : nil
            let score = record.payload.scores.overall ?? record.overallScore
            let rawImageValue = record.preferredFrontImageValue
            let source = ScanPhotoSource(rawValue: rawImageValue)

            return ProgressScanEntry(
                id: record.meta.scanId?.trimmedProgressValue ?? record.archiveFingerprint,
                date: date,
                score: score,
                delta: previousScore.map { score - $0 },
                imageAsset: ProgressImageAsset(localURL: source.localURL, remoteURL: source.remoteURL),
                isLatest: index == sortedRecords.indices.last
            )
        }
    }
}

struct ProgressDailyPhotoEntry: Identifiable, Hashable {
    let id: String
    let date: Date
    let dateLabel: String
    let relativeLabel: String
    let notes: String
    let imageAsset: ProgressImageAsset

    var isToday: Bool {
        Calendar.current.isDateInToday(date)
    }

    init(entry: DailyPhotoEntry, localURL: URL?) {
        date = entry.date ?? entry.createdAt
        id = entry.id
        dateLabel = ProgressDateFormatter.shortDate.string(from: date)
        relativeLabel = ProgressDateFormatter.relativeLabel(for: date)
        notes = entry.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        imageAsset = ProgressImageAsset(
            localURL: localURL,
            remoteURL: entry.photoUrl?.trimmedProgressValue.flatMap(URL.init(string:))
        )
    }
}

struct ProgressImageAsset: Hashable {
    let localURL: URL?
    let remoteURL: URL?

    var hasImage: Bool {
        localURL != nil || remoteURL != nil
    }
}

enum ProgressComparisonItem: Identifiable {
    case scan(old: ProgressScanEntry, new: ProgressScanEntry)
    case dailyPhoto(old: ProgressDailyPhotoEntry, new: ProgressDailyPhotoEntry)

    var id: String {
        switch self {
        case .scan(let old, let new):
            "scan-\(old.id)-\(new.id)"
        case .dailyPhoto(let old, let new):
            "daily-\(old.id)-\(new.id)"
        }
    }

    var oldDate: Date {
        switch self {
        case .scan(let old, _):
            old.date
        case .dailyPhoto(let old, _):
            old.date
        }
    }

    var newDate: Date {
        switch self {
        case .scan(_, let new):
            new.date
        case .dailyPhoto(_, let new):
            new.date
        }
    }

    var oldDateLabel: String {
        switch self {
        case .scan(let old, _):
            old.dateLabel
        case .dailyPhoto(let old, _):
            old.dateLabel
        }
    }

    var newDateLabel: String {
        switch self {
        case .scan(_, let new):
            new.dateLabel
        case .dailyPhoto(_, let new):
            new.dateLabel
        }
    }

    var kind: ProgressComparisonKind {
        switch self {
        case .scan:
            .scan
        case .dailyPhoto:
            .dailyPhoto
        }
    }

    var badgeTitle: String {
        switch self {
        case .scan:
            "Scan comparison"
        case .dailyPhoto:
            "Daily photo comparison"
        }
    }

    var badgeSymbol: String {
        switch self {
        case .scan:
            "chart.xyaxis.line"
        case .dailyPhoto:
            "rectangle.split.2x1.fill"
        }
    }

    var title: String {
        switch self {
        case .scan:
            "Score progress"
        case .dailyPhoto:
            "Before and after"
        }
    }

    var subtitle: String {
        switch self {
        case .scan:
            "Front scan images and overall score movement."
        case .dailyPhoto:
            "A side-by-side look at your daily photo archive."
        }
    }

    var oldImage: ProgressImageAsset {
        switch self {
        case .scan(let old, _):
            old.imageAsset
        case .dailyPhoto(let old, _):
            old.imageAsset
        }
    }

    var newImage: ProgressImageAsset {
        switch self {
        case .scan(_, let new):
            new.imageAsset
        case .dailyPhoto(_, let new):
            new.imageAsset
        }
    }

    var oldLabel: String {
        switch self {
        case .scan(let old, _):
            old.relativeLabel
        case .dailyPhoto(let old, _):
            old.relativeLabel
        }
    }

    var newLabel: String {
        switch self {
        case .scan(_, let new):
            new.relativeLabel
        case .dailyPhoto(_, let new):
            new.relativeLabel
        }
    }

    var oldDetail: String {
        switch self {
        case .scan(let old, _):
            "\(old.scoreLabel) overall"
        case .dailyPhoto(let old, _):
            old.dateLabel
        }
    }

    var newDetail: String {
        switch self {
        case .scan(_, let new):
            "\(new.scoreLabel) overall"
        case .dailyPhoto(_, let new):
            new.dateLabel
        }
    }

    var scanDelta: Double? {
        switch self {
        case .scan(let old, let new):
            guard let oldScore = old.score, let newScore = new.score else {
                return nil
            }

            return newScore - oldScore
        case .dailyPhoto:
            return nil
        }
    }

    var notes: String? {
        switch self {
        case .scan:
            return nil
        case .dailyPhoto(let old, let new):
            let oldNote = old.notes.isEmpty ? nil : "\(old.dateLabel): \(old.notes)"
            let newNote = new.notes.isEmpty ? nil : "\(new.dateLabel): \(new.notes)"
            return [oldNote, newNote].compactMap { $0 }.joined(separator: "\n")
        }
    }
}

enum ProgressComparisonKind: Equatable {
    case scan
    case dailyPhoto

    var analyticsValue: String {
        switch self {
        case .scan:
            "scan"
        case .dailyPhoto:
            "daily_photo"
        }
    }
}

enum ProgressTimeComparisonWindow: String, CaseIterable, Identifiable {
    case thirtyDays
    case threeMonths
    case sixMonths
    case oneYear

    var id: String {
        rawValue
    }

    var title: String {
        switch self {
        case .thirtyDays:
            return "30 days ago"
        case .threeMonths:
            return "3 months ago"
        case .sixMonths:
            return "6 months ago"
        case .oneYear:
            return "1 year ago"
        }
    }

    var lowercaseTitle: String {
        title.lowercased()
    }

    var targetLabel: String {
        switch self {
        case .thirtyDays:
            return "30D"
        case .threeMonths:
            return "3M"
        case .sixMonths:
            return "6M"
        case .oneYear:
            return "1Y"
        }
    }

    var tolerance: TimeInterval {
        Double(toleranceDays) * 24 * 60 * 60
    }

    private var toleranceDays: Int {
        switch self {
        case .thirtyDays:
            return 21
        case .threeMonths:
            return 45
        case .sixMonths:
            return 75
        case .oneYear:
            return 120
        }
    }

    func targetDate(from date: Date, calendar: Calendar = .current) -> Date {
        switch self {
        case .thirtyDays:
            return calendar.date(byAdding: .day, value: -30, to: date) ?? date
        case .threeMonths:
            return calendar.date(byAdding: .month, value: -3, to: date) ?? date
        case .sixMonths:
            return calendar.date(byAdding: .month, value: -6, to: date) ?? date
        case .oneYear:
            return calendar.date(byAdding: .year, value: -1, to: date) ?? date
        }
    }
}

struct ProgressTimeComparisonSlot: Identifiable {
    let window: ProgressTimeComparisonWindow
    let item: ProgressComparisonItem?

    var id: String {
        "\(window.id)-\(item?.id ?? "empty")"
    }

    var caption: String {
        guard let item else {
            return "Waiting for match"
        }

        let dayCount = max(1, Calendar.current.dateComponents([.day], from: item.oldDate, to: item.newDate).day ?? 1)
        return "\(dayCount)d apart"
    }

    var kindTitle: String {
        guard let item else {
            return window.targetLabel
        }

        switch item.kind {
        case .scan:
            return "Scan"
        case .dailyPhoto:
            return "Photo"
        }
    }

    var kindSymbol: String {
        guard let item else {
            return "clock"
        }

        switch item.kind {
        case .scan:
            return "face.smiling"
        case .dailyPhoto:
            return "photo.fill"
        }
    }

    static func make(
        scanEntries: [ProgressScanEntry],
        dailyPhotoEntries: [ProgressDailyPhotoEntry],
        calendar: Calendar = .current
    ) -> [ProgressTimeComparisonSlot] {
        ProgressTimeComparisonWindow.allCases.map { window in
            ProgressTimeComparisonSlot(
                window: window,
                item: bestComparison(
                    for: window,
                    scans: scanEntries,
                    dailyPhotos: dailyPhotoEntries,
                    calendar: calendar
                )
            )
        }
    }

    private static func bestComparison(
        for window: ProgressTimeComparisonWindow,
        scans: [ProgressScanEntry],
        dailyPhotos: [ProgressDailyPhotoEntry],
        calendar: Calendar
    ) -> ProgressComparisonItem? {
        let candidates = [
            scanCandidate(for: window, entries: scans, calendar: calendar),
            dailyPhotoCandidate(for: window, entries: dailyPhotos, calendar: calendar)
        ].compactMap { $0 }

        return candidates.min { lhs, rhs in
            if lhs.distance == rhs.distance {
                return lhs.priority < rhs.priority
            }

            return lhs.distance < rhs.distance
        }?.item
    }

    private static func scanCandidate(
        for window: ProgressTimeComparisonWindow,
        entries: [ProgressScanEntry],
        calendar: Calendar
    ) -> ProgressTimeComparisonCandidate? {
        let sorted = entries.sorted { $0.date < $1.date }
        guard sorted.count >= 2, let latest = sorted.last else {
            return nil
        }

        let targetDate = window.targetDate(from: latest.date, calendar: calendar)
        guard let older = sorted.dropLast().min(by: {
            abs($0.date.timeIntervalSince(targetDate)) < abs($1.date.timeIntervalSince(targetDate))
        }) else {
            return nil
        }

        let distance = abs(older.date.timeIntervalSince(targetDate))
        guard distance <= window.tolerance else {
            return nil
        }

        return ProgressTimeComparisonCandidate(item: .scan(old: older, new: latest), distance: distance, priority: 0)
    }

    private static func dailyPhotoCandidate(
        for window: ProgressTimeComparisonWindow,
        entries: [ProgressDailyPhotoEntry],
        calendar: Calendar
    ) -> ProgressTimeComparisonCandidate? {
        let sorted = entries.sorted { $0.date < $1.date }
        guard sorted.count >= 2, let latest = sorted.last else {
            return nil
        }

        let targetDate = window.targetDate(from: latest.date, calendar: calendar)
        guard let older = sorted.dropLast().min(by: {
            abs($0.date.timeIntervalSince(targetDate)) < abs($1.date.timeIntervalSince(targetDate))
        }) else {
            return nil
        }

        let distance = abs(older.date.timeIntervalSince(targetDate))
        guard distance <= window.tolerance else {
            return nil
        }

        return ProgressTimeComparisonCandidate(item: .dailyPhoto(old: older, new: latest), distance: distance, priority: 1)
    }
}

private struct ProgressTimeComparisonCandidate {
    let item: ProgressComparisonItem
    let distance: TimeInterval
    let priority: Int
}

private struct ProgressStatChip: View {
    let title: String
    let value: String
    let symbol: String
    let accent: RoutineAccent

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            AIscendIconOrb(symbol: symbol, accent: accent, size: 38)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)

                Text(value)
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.78))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }
}

private struct ProgressDeltaBadge: View {
    let delta: Double?

    private var isImproved: Bool {
        (delta ?? 0) > 0.05
    }

    private var title: String {
        guard let delta else {
            return "Baseline"
        }

        if isImproved {
            return String(format: "+%.1f overall", delta)
        }

        return "Steady read"
    }

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: isImproved ? "arrow.up.right" : "sparkles")
                .font(.system(size: 10, weight: .bold))

            Text(title)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.72)
        }
        .foregroundStyle(isImproved ? AIscendTheme.Colors.success : AIscendTheme.Colors.accentGlow)
        .padding(.horizontal, AIscendTheme.Spacing.small)
        .padding(.vertical, 7)
        .background(
            Capsule(style: .continuous)
                .fill((isImproved ? AIscendTheme.Colors.success : AIscendTheme.Colors.accentPrimary).opacity(0.16))
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke((isImproved ? AIscendTheme.Colors.success : AIscendTheme.Colors.accentGlow).opacity(0.26), lineWidth: 1)
        )
    }
}

private struct ProgressAnimatedDeltaBadge: View {
    let delta: Double?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var displayedDelta = 0.0

    private var isImproved: Bool {
        (delta ?? 0) > 0.05
    }

    private var targetDelta: Double {
        max(0, delta ?? 0)
    }

    private var title: String {
        guard delta != nil else {
            return "Baseline"
        }

        if isImproved {
            return String(format: "+%.1f overall", displayedDelta)
        }

        return "Steady read"
    }

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: isImproved ? "arrow.up.right" : "sparkles")
                .font(.system(size: 10, weight: .bold))

            Text(title)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.72)
        }
        .foregroundStyle(isImproved ? AIscendTheme.Colors.success : AIscendTheme.Colors.accentGlow)
        .padding(.horizontal, AIscendTheme.Spacing.small)
        .padding(.vertical, 7)
        .background(
            Capsule(style: .continuous)
                .fill((isImproved ? AIscendTheme.Colors.success : AIscendTheme.Colors.accentPrimary).opacity(0.16))
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke((isImproved ? AIscendTheme.Colors.success : AIscendTheme.Colors.accentGlow).opacity(0.26), lineWidth: 1)
        )
        .onAppear {
            displayedDelta = reduceMotion ? targetDelta : 0
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.72).delay(0.14)) {
                displayedDelta = targetDelta
            }
        }
        .onChange(of: delta) { _, _ in
            displayedDelta = reduceMotion ? targetDelta : 0
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.62)) {
                displayedDelta = targetDelta
            }
        }
    }
}

private struct ProgressAnimatedNumber: View {
    let value: Double
    let format: String
    let fontSize: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var displayedValue = 0.0

    var body: some View {
        Text(String(format: format, displayedValue))
            .font(.system(size: fontSize, weight: .bold, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(AIscendTheme.Colors.textPrimary)
            .onAppear {
                displayedValue = reduceMotion ? value : 0
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.78).delay(0.08)) {
                    displayedValue = value
                }
            }
            .onChange(of: value) { _, newValue in
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.56)) {
                    displayedValue = newValue
                }
            }
    }
}

private struct ProgressLoadingCard: View {
    let title: String

    @State private var shimmerOffset: CGFloat = -180

    var body: some View {
        DashboardGlassCard(tone: .subtle) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                HStack(spacing: AIscendTheme.Spacing.medium) {
                    SwiftUI.ProgressView()
                        .tint(AIscendTheme.Colors.accentGlow)

                    Text(title)
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)

                    Spacer(minLength: 0)
                }

                HStack(spacing: AIscendTheme.Spacing.small) {
                    ForEach(0..<3, id: \.self) { index in
                        ProgressSkeletonTile()
                            .frame(maxWidth: .infinity)
                            .overlay(shimmerOverlay.offset(x: shimmerOffset + CGFloat(index * 44)))
                            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    }
                }
            }
            .onAppear {
                withAnimation(.linear(duration: 1.35).repeatForever(autoreverses: false)) {
                    shimmerOffset = 360
                }
            }
        }
    }

    private var shimmerOverlay: some View {
        LinearGradient(
            colors: [
                .clear,
                Color.white.opacity(0.18),
                .clear
            ],
            startPoint: .leading,
            endPoint: .trailing
        )
        .frame(width: 86)
        .blendMode(.screen)
    }
}

private struct ProgressSkeletonTile: View {
    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color.white.opacity(0.08))
                .aspectRatio(ScanPhotoLayout.portraitAspectRatio, contentMode: .fit)

            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(Color.white.opacity(0.10))
                .frame(width: 54, height: 10)

            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(Color.white.opacity(0.07))
                .frame(width: 82, height: 10)
        }
        .padding(AIscendTheme.Spacing.small)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.46))
        )
    }
}

private enum ProgressDateFormatter {
    static let monthTitle: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMMM yyyy"
        return formatter
    }()

    static let shortDate: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d, yyyy"
        return formatter
    }()

    static func relativeLabel(for date: Date, now: Date = .now) -> String {
        let calendar = Calendar.current

        if calendar.isDateInToday(date) {
            return "Today"
        }

        let start = calendar.startOfDay(for: date)
        let end = calendar.startOfDay(for: now)
        let dayCount = max(0, calendar.dateComponents([.day], from: start, to: end).day ?? 0)

        if dayCount == 1 {
            return "Yesterday"
        }

        if dayCount < 31 {
            return "\(dayCount) days ago"
        }

        let monthCount = max(1, calendar.dateComponents([.month], from: start, to: end).month ?? 1)
        if monthCount < 12 {
            return monthCount == 1 ? "1 month ago" : "\(monthCount) months ago"
        }

        let yearCount = max(1, calendar.dateComponents([.year], from: start, to: end).year ?? 1)
        return yearCount == 1 ? "1 year ago" : "\(yearCount) years ago"
    }
}

private extension Calendar {
    func progressStartOfMonth(for date: Date) -> Date {
        let components = dateComponents([.year, .month], from: date)
        return self.date(from: components) ?? startOfDay(for: date)
    }

    func progressLeadingBlankCount(for monthStart: Date) -> Int {
        let weekday = component(.weekday, from: monthStart)
        return (weekday + 5) % 7
    }

    func progressDayKey(for date: Date) -> String {
        let components = dateComponents([.year, .month, .day], from: date)
        let year = components.year ?? 0
        let month = components.month ?? 0
        let day = components.day ?? 0
        return String(format: "%04d-%02d-%02d", year, month, day)
    }
}

private extension PersistedScanRecord {
    var preferredFrontImageValue: String? {
        meta.frontUrl?.trimmedProgressValue
        ?? payload.raw.firstProgressString(for: [
            "frontUrl",
            "frontURL",
            "front_url",
            "frontImageUrl",
            "frontImageURL",
            "frontImage",
            "front"
        ])
    }
}

private extension Dictionary where Key == String, Value == ScanJSONValue {
    func firstProgressString(for keys: [String]) -> String? {
        for key in keys {
            if let value = self[key]?.stringValue?.trimmedProgressValue {
                return value
            }
        }

        for containerKey in ["meta", "metadata", "payload", "data", "images", "photos"] {
            if let nested = self[containerKey]?.objectValue,
               let value = nested.firstProgressString(for: keys)
            {
                return value
            }
        }

        return nil
    }
}

private extension String {
    var trimmedProgressValue: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

private struct ProgressEntranceModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let isVisible: Bool
    let index: Int
    let distance: CGFloat

    func body(content: Content) -> some View {
        content
            .opacity(isVisible ? 1 : 0)
            .offset(y: isVisible || reduceMotion ? 0 : distance)
            .animation(
                reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.88)
                    .delay(Double(index) * 0.055),
                value: isVisible
            )
    }
}

private extension View {
    func progressEntrance(
        _ isVisible: Bool,
        index: Int,
        distance: CGFloat = 18
    ) -> some View {
        modifier(
            ProgressEntranceModifier(
                isVisible: isVisible,
                index: index,
                distance: distance
            )
        )
    }
}

#Preview {
    ProgressView(dailyPhotoStore: DailyPhotoStore())
}

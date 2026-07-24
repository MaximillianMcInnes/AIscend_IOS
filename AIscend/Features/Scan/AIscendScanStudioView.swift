//
//  AIscendScanStudioView.swift
//  AIscend
//

import SwiftUI
import UIKit

private enum ScanStudioTab: String, CaseIterable, Hashable, Identifiable {
    case newScan
    case skinLabs
    case mogBattle
    case previousScans

    var id: String { rawValue }

    var title: String {
        switch self {
        case .newScan:
            "New Scan"
        case .skinLabs:
            "Skin Labs"
        case .mogBattle:
            "Mog Battle"
        case .previousScans:
            "Previous Scans"
        }
    }

    var symbol: String {
        switch self {
        case .newScan:
            "camera.aperture"
        case .skinLabs:
            "face.smiling.inverse"
        case .mogBattle:
            "person.2.fill"
        case .previousScans:
            "clock.arrow.trianglehead.counterclockwise.rotate.90"
        }
    }
}

private struct ArchivedScanPresentation: Identifiable {
    let id: String
    let record: PersistedScanRecord
}

private struct ScanStudioStats {
    let savedScansCount: Int
    let latestScoreLabel: String
    let isLoadedFromSavedScans: Bool
}

struct AIscendScanStudioView: View {
    let model: AppModel
    let session: AuthSessionStore
    let badgeManager: BadgeManager
    let dailyCheckInStore: DailyCheckInStore
    let notificationManager: NotificationManager
    var isPremium: Bool = false
    var onOpenChat: () -> Void = {}
    var onOpenRoutine: () -> Void = {}
    var onOpenGlowUpPlan: (PersistedScanRecord) -> Void = { _ in }
    var onOpenGlowUpTracker: () -> Void = {}
    var onRequestPremiumFeature: (AIScendPremiumFeature, String) -> Void = { _, _ in }

    @State private var selectedTab: ScanStudioTab = .newScan
    @State private var showScanFlow = false
    @State private var selectedArchivedScan: ArchivedScanPresentation?
    @State private var skinLabsSnapshot: SkinLabsSnapshot = .placeholder
    @StateObject private var premiumAccessManager = PremiumAccessManager.shared
    @StateObject private var scanTrendStore = DashboardScanTrendStore()
    private let skinLabsRepository: ScanResultsRepositoryProtocol = ScanResultsRepository()

    private var snapshot: DashboardSnapshot {
        .live(from: model)
    }

    private var scanStudioStats: ScanStudioStats {
        switch scanTrendStore.phase {
        case .loaded(let liveTrendModel):
            return ScanStudioStats(
                savedScansCount: liveTrendModel.scanCount,
                latestScoreLabel: String(format: "%.1f", liveTrendModel.highlightedScore),
                isLoadedFromSavedScans: true
            )
        case .empty:
            return ScanStudioStats(
                savedScansCount: 0,
                latestScoreLabel: "Scan needed",
                isLoadedFromSavedScans: true
            )
        case .idle, .loading, .failed:
            return ScanStudioStats(
                savedScansCount: 0,
                latestScoreLabel: "Scan needed",
                isLoadedFromSavedScans: false
            )
        }
    }

    var body: some View {
        ZStack {
            AIscendBackdrop()
            DashboardAmbientLayer()
            selectedPage
        }
        .preferredColorScheme(.dark)
        .fullScreenCover(isPresented: $showScanFlow) {
            ScanFlowCoordinatorView(
                session: session,
                badgeManager: badgeManager,
                dailyCheckInStore: dailyCheckInStore,
                notificationManager: notificationManager,
                isPremium: isPremium,
                onOpenRoutine: onOpenRoutine,
                onOpenGlowUpPlan: onOpenGlowUpPlan,
                onOpenChat: onOpenChat,
                onReturnHome: {
                    showScanFlow = false
                },
                onDismiss: {
                    showScanFlow = false
                }
            )
        }
        .fullScreenCover(item: $selectedArchivedScan) { selectedScan in
            ScanResultsFlowView(
                session: session,
                initialResult: selectedScan.record,
                badgeManager: badgeManager,
                dailyCheckInStore: dailyCheckInStore,
                notificationManager: notificationManager,
                isUserPremium: isPremium,
                allowsPostResultActions: false,
                showsArchiveChrome: true,
                onOpenScan: {
                    selectedArchivedScan = nil
                },
                onReturnHome: {
                    selectedArchivedScan = nil
                },
                onDismiss: {
                    selectedArchivedScan = nil
                }
            )
        }
        .task(id: session.user?.id) {
            await scanTrendStore.loadScans(for: session.user)
            await loadSkinLabsSnapshot()
        }
        .onReceive(NotificationCenter.default.publisher(for: .aiscendScanCompleted)) { notification in
            if let record = notification.object as? PersistedScanRecord {
                skinLabsSnapshot = SkinLabsScanMapper.snapshot(from: record)
                return
            }

            Task {
                await loadSkinLabsSnapshot()
            }
        }
    }

    @ViewBuilder
    private var selectedPage: some View {
        switch selectedTab {
        case .newScan:
            AIscendNewScanStudioPage(
                selection: $selectedTab,
                stats: scanStudioStats,
                isUserPremium: isPremium,
                onPremiumUpsell: {
                    AIscendHaptics.warning()
                    onRequestPremiumFeature(.scanTransformation, "scan_preflight_premium_push")
                },
                onStartNewScan: {
                    guard premiumAccessManager.canStartScan() else {
                        AIscendHaptics.warning()
                        AIScendPaywallAnalytics.track(
                            "scan_limit_reached",
                            params: ["access_plan": "free"]
                        )
                        onRequestPremiumFeature(.scanTransformation, "scan_limit_reached")
                        return
                    }

                    AIscendHaptics.softImpact()
                    showScanFlow = true
                }
            )
        case .skinLabs:
            AIscendSkinLabsStudioPage(
                selection: $selectedTab,
                stats: scanStudioStats,
                snapshot: skinLabsSnapshot,
                onStartSkinScan: {
                    guard premiumAccessManager.canStartScan() else {
                        AIscendHaptics.warning()
                        AIScendPaywallAnalytics.track(
                            "skin_labs_scan_limit_reached",
                            params: ["access_plan": "free"]
                        )
                        onRequestPremiumFeature(.scanTransformation, "skin_labs_scan_limit_reached")
                        return
                    }

                    AIscendHaptics.softImpact()
                    showScanFlow = true
                }
            )
        case .mogBattle:
            MogBattleView(session: session, showsBackdrop: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    ScanStudioHeader(stats: scanStudioStats)
                    ScanStudioModeToggle(selection: $selectedTab)
                }
            }
        case .previousScans:
            AIscendPreviousScansStudioPage(
                selection: $selectedTab,
                stats: scanStudioStats,
                session: session,
                isUserPremium: isPremium,
                onOpenGlowUpTracker: onOpenGlowUpTracker,
                onOpenScanRecord: { record in
                    guard isPremium else {
                        AIscendHaptics.warning()
                        AIScendPaywallAnalytics.track(
                            "previous_scan_locked",
                            params: ["access_plan": "free"]
                        )
                        onRequestPremiumFeature(.previousScanHistory, "previous_scan_locked")
                        return
                    }

                    let resolvedID = record.meta.scanId?.trimmingCharacters(in: .whitespacesAndNewlines)
                    selectedArchivedScan = ArchivedScanPresentation(
                        id: resolvedID?.isEmpty == false ? resolvedID! : UUID().uuidString,
                        record: record
                    )
                }
            )
        }
    }

    private func loadSkinLabsSnapshot() async {
        let latestRecord = await skinLabsRepository.loadLatestPersistedResult()
        skinLabsSnapshot = SkinLabsScanMapper.snapshot(from: latestRecord)
    }
}

private struct ScanStudioHeader: View {
    let stats: ScanStudioStats

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(spacing: AIscendTheme.Spacing.small) {
                ScanStudioBadge(title: "Scan Studio", symbol: "viewfinder.circle.fill")
                ScanStudioBadge(title: "\(stats.savedScansCount) saved", symbol: "clock.fill")
                if stats.isLoadedFromSavedScans {
                    ScanStudioBadge(title: "Synced", symbol: "chart.line.uptrend.xyaxis")
                }
            }

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                Text("Scan")
                    .aiscendTextStyle(.heroTitle, color: AIscendTheme.Colors.textPrimary)

                Text("Capture a new scan or revisit your archive with a cleaner, more focused workspace.")
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
            }

            HStack(spacing: AIscendTheme.Spacing.small) {
                studioMetric(title: "Latest", value: stats.latestScoreLabel)
                studioMetric(title: "Scans", value: "\(stats.savedScansCount)")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func studioMetric(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)

            Text(value)
                .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, AIscendTheme.Spacing.medium)
        .padding(.vertical, AIscendTheme.Spacing.small)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.10),
                            AIscendTheme.Colors.surfaceHighlight.opacity(0.76)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }
}

private struct ScanStudioBadge: View {
    let title: String
    let symbol: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))

            Text(title)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
        }
        .padding(.horizontal, AIscendTheme.Spacing.small)
        .padding(.vertical, 8)
        .background(
            Capsule(style: .continuous)
                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.72))
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }
}

private struct ScanStudioModeToggle: View {
    @Binding var selection: ScanStudioTab

    private let columns = [
        GridItem(.flexible(), spacing: 6),
        GridItem(.flexible(), spacing: 6)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            Text("Scan mode")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)

            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(ScanStudioTab.allCases) { tab in
                    Button {
                        guard selection != tab else {
                            return
                        }

                        withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                            selection = tab
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: tab.symbol)
                                .font(.system(size: 11, weight: .semibold))

                            Text(tab.title)
                                .aiscendTextStyle(
                                    .caption,
                                    color: selection == tab ? Color.black : AIscendTheme.Colors.textSecondary
                                )
                        }
                        .foregroundStyle(selection == tab ? Color.black : AIscendTheme.Colors.textSecondary)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 46)
                        .padding(.vertical, 12)
                        .padding(.horizontal, AIscendTheme.Spacing.small)
                        .background(
                            RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                                .fill(
                                    selection == tab
                                    ? AnyShapeStyle(
                                        LinearGradient(
                                            colors: [
                                                Color.white,
                                                Color.white.opacity(0.92)
                                            ],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        )
                                    )
                                    : AnyShapeStyle(Color.clear)
                                )
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                                .stroke(
                                    selection == tab ? AIscendTheme.Colors.accentGlow.opacity(0.24) : Color.clear,
                                    lineWidth: 1
                                )
                        )
                        .shadow(
                            color: selection == tab ? Color.black.opacity(0.16) : .clear,
                            radius: 10,
                            x: 0,
                            y: 6
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("scan-studio-tab-\(tab.id)")
                    .accessibilityLabel(tab.title)
                    .accessibilityValue(selection == tab ? "Selected" : "Not selected")
                }
            }
            .padding(6)
            .background(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.08),
                                AIscendTheme.Colors.surfaceHighlight.opacity(0.78)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                    .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
            )
        }
        .zIndex(1)
    }
}

private struct AIscendNewScanStudioPage: View {
    @Binding var selection: ScanStudioTab
    let stats: ScanStudioStats
    let isUserPremium: Bool
    let onPremiumUpsell: () -> Void
    let onStartNewScan: () -> Void

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                ScanStudioHeader(stats: stats)
                ScanStudioModeToggle(selection: $selection)
                AIscendNewScanTabView(
                    stats: stats,
                    isUserPremium: isUserPremium,
                    onPremiumUpsell: onPremiumUpsell,
                    onStartNewScan: onStartNewScan
                )
            }
            .padding(.horizontal, AIscendTheme.Spacing.screenInset)
            .padding(.top, AIscendTheme.Spacing.large)
            .padding(.bottom, AIscendTheme.Layout.floatingTabBarClearance)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("scan-studio-new-scan-page")
    }
}

private struct AIscendSkinLabsStudioPage: View {
    @Binding var selection: ScanStudioTab
    let stats: ScanStudioStats
    let snapshot: SkinLabsSnapshot
    let onStartSkinScan: () -> Void

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                ScanStudioHeader(stats: stats)
                ScanStudioModeToggle(selection: $selection)
                AIscendSkinLabsDashboardPage(
                    snapshot: snapshot,
                    onStartSkinScan: onStartSkinScan
                )
            }
            .padding(.horizontal, AIscendTheme.Spacing.screenInset)
            .padding(.top, AIscendTheme.Spacing.large)
            .padding(.bottom, AIscendTheme.Layout.floatingTabBarClearance)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("skin-labs-page")
    }
}

private struct AIscendPreviousScansStudioPage: View {
    @Binding var selection: ScanStudioTab
    let stats: ScanStudioStats
    let session: AuthSessionStore
    let isUserPremium: Bool
    let onOpenGlowUpTracker: () -> Void
    let onOpenScanRecord: (PersistedScanRecord) -> Void

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                ScanStudioHeader(stats: stats)
                ScanStudioModeToggle(selection: $selection)
                GlowUpTrackerArchiveEntryCard(onOpenGlowUpTracker: onOpenGlowUpTracker)
                AIscendPreviousScansTabView(
                    session: session,
                    embedded: true,
                    isUserPremium: isUserPremium,
                    onOpenScanRecord: onOpenScanRecord
                )
            }
            .padding(.horizontal, AIscendTheme.Spacing.screenInset)
            .padding(.top, AIscendTheme.Spacing.large)
            .padding(.bottom, AIscendTheme.Layout.floatingTabBarClearance)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("scan-studio-previous-scans-page")
    }
}

private struct GlowUpTrackerArchiveEntryCard: View {
    let onOpenGlowUpTracker: () -> Void

    var body: some View {
        Button(action: onOpenGlowUpTracker) {
            HStack(alignment: .center, spacing: AIscendTheme.Spacing.medium) {
                AIscendIconOrb(symbol: "chart.xyaxis.line", accent: .sky, size: 52)

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                    AIscendBadge(
                        title: "Progress engine",
                        symbol: "sparkles",
                        style: .accent
                    )

                    Text("Open Glow-Up Tracker")
                        .aiscendTextStyle(.cardTitle)

                    Text("Compare latest scans, metric deltas, and private timeline movement.")
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: AIscendTheme.Spacing.small)

                Image(systemName: "arrow.up.right")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
            }
            .padding(AIscendTheme.Spacing.mediumLarge)
            .background(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.extraLarge, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                AIscendTheme.Colors.surfaceGlass.opacity(0.92),
                                AIscendTheme.Colors.accentDeep.opacity(0.28),
                                AIscendTheme.Colors.cardGradientEnd.opacity(0.98)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.extraLarge, style: .continuous)
                    .stroke(AIscendTheme.Colors.accentGlow.opacity(0.24), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}

private struct AIscendNewScanTabView: View {
    let stats: ScanStudioStats
    let isUserPremium: Bool
    let onPremiumUpsell: () -> Void
    let onStartNewScan: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            if !isUserPremium {
                preScanPremiumPush
            }

            DashboardGlassCard(tone: .hero) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                        ScanStudioBadge(title: "Capture Flow", symbol: "camera.metering.center.weighted")

                        Text("New Scan")
                            .aiscendTextStyle(.sectionTitle)

                        Text("Take or choose a front photo, then a side photo, then send both to the scan engine.")
                            .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                    }

                    HStack(spacing: AIscendTheme.Spacing.small) {
                        scanInfoPill(
                            title: "Scans",
                            value: "\(stats.savedScansCount)"
                        )

                        scanInfoPill(
                            title: "Latest",
                            value: stats.latestScoreLabel
                        )
                    }

                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                        scanChecklistRow(title: "Front photo", detail: "Neutral expression, camera straight on.")
                        scanChecklistRow(title: "Side photo", detail: "Clear profile with clean jaw and neck line.")
                        scanChecklistRow(title: "Send to engine", detail: "AIScend packages both shots into a fresh result.")
                    }

                    Button(action: onStartNewScan) {
                        AIscendButtonLabel(
                            title: "Start New Scan",
                            leadingSymbol: "camera.aperture"
                        )
                    }
                    .buttonStyle(AIscendButtonStyle(variant: .primary))
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("scan-studio-new-scan-root")
    }

    private var preScanPremiumPush: some View {
        Button(action: onPremiumUpsell) {
            HStack(alignment: .center, spacing: AIscendTheme.Spacing.medium) {
                AIscendIconOrb(symbol: "crown.fill", accent: .dawn, size: 52)

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                    AIscendBadge(
                        title: "AIScend Premium",
                        symbol: "sparkles",
                        style: .accent
                    )

                    Text("Unlock a better scan with AIScend Premium")
                        .aiscendTextStyle(.cardTitle)
                        .fixedSize(horizontal: false, vertical: true)

                    Text("Premium opens the deeper scan breakdown, stronger result pages, and smarter progress tools after capture.")
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: AIscendTheme.Spacing.small)

                Image(systemName: "arrow.up.right")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
            }
            .padding(AIscendTheme.Spacing.mediumLarge)
            .background(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.extraLarge, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                AIscendTheme.Colors.surfaceGlass.opacity(0.94),
                                AIscendTheme.Colors.accentDeep.opacity(0.34),
                                AIscendTheme.Colors.cardGradientEnd.opacity(0.98)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.extraLarge, style: .continuous)
                    .stroke(AIscendTheme.Colors.accentGlow.opacity(0.28), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Unlock a better scan with AIScend Premium")
    }

    private func scanInfoPill(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
            Text(title)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)

            Text(value)
                .aiscendTextStyle(.cardTitle)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.62))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }

    private func scanChecklistRow(title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(AIscendTheme.Colors.accentGlow)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)

                Text(detail)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
            }
        }
    }
}

private struct AIscendPreviousScansTabView: View {
    let session: AuthSessionStore
    var embedded: Bool = false
    var isUserPremium: Bool = false
    let onOpenScanRecord: (PersistedScanRecord) -> Void

    var body: some View {
        AIscendPreviousScansView(
            session: session,
            embedded: embedded,
            isUserPremium: isUserPremium,
            onOpenScanRecord: onOpenScanRecord
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("scan-studio-previous-scans-root")
    }
}

#Preview {
    NavigationStack {
        AIscendScanStudioView(
            model: AppModel(),
            session: AuthSessionStore(),
            badgeManager: BadgeManager(),
            dailyCheckInStore: DailyCheckInStore(),
            notificationManager: NotificationManager()
        )
            .toolbar(.hidden, for: .navigationBar)
    }
}

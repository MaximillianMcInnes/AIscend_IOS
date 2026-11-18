//
//  AIscendScanStudioView.swift
//  AIscend
//

import SwiftUI
import UIKit

private enum ScanStudioTab: String, CaseIterable, Hashable, Identifiable {
    case newScan
    case mogBattle
    case skinLabs
    case previousScans

    var id: String { rawValue }

    var title: String {
        switch self {
        case .newScan:
            "New Scan"
        case .mogBattle:
            "Mog Battle"
        case .skinLabs:
            "Skin Labs"
        case .previousScans:
            "Previous Scans"
        }
    }

    var symbol: String {
        switch self {
        case .newScan:
            "camera.aperture"
        case .mogBattle:
            "person.2.fill"
        case .skinLabs:
            "sparkles.rectangle.stack.fill"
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
    let isLoading: Bool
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
    /// Called when a fresh face scan hands off to the routine. Defaults to `onOpenRoutine`.
    var onOpenRoutineAfterFaceScan: (() -> Void)?
    var onOpenGlowUpPlan: (PersistedScanRecord) -> Void = { _ in }
    var onOpenGlowUpTracker: () -> Void = {}
    var onRequestPremiumFeature: (AIScendPremiumFeature, String) -> Void = { _, _ in }

    @State private var selectedTab: ScanStudioTab = .newScan
    @State private var showScanFlow = false
    @State private var pendingRoutineHandoff = false
    @State private var showSkinAnalysisFlow = false
    @State private var selectedArchivedScan: ArchivedScanPresentation?
    @StateObject private var premiumAccessManager = PremiumAccessManager.shared
    @StateObject private var scanTrendStore = DashboardScanTrendStore()

    private var snapshot: DashboardSnapshot {
        .live(from: model)
    }

    private var scanStudioStats: ScanStudioStats {
        switch scanTrendStore.phase {
        case .loaded(let liveTrendModel):
            return ScanStudioStats(
                savedScansCount: liveTrendModel.scanCount,
                latestScoreLabel: String(format: "%.1f", liveTrendModel.highlightedScore),
                isLoadedFromSavedScans: true,
                isLoading: false
            )
        case .empty:
            return ScanStudioStats(
                savedScansCount: 0,
                latestScoreLabel: "Scan needed",
                isLoadedFromSavedScans: true,
                isLoading: false
            )
        case .idle, .loading:
            return ScanStudioStats(
                savedScansCount: 0,
                latestScoreLabel: "Scan needed",
                isLoadedFromSavedScans: false,
                isLoading: true
            )
        case .failed:
            return ScanStudioStats(
                savedScansCount: 0,
                latestScoreLabel: "Unavailable",
                isLoadedFromSavedScans: false,
                isLoading: false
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
        .fullScreenCover(isPresented: $showScanFlow, onDismiss: {
            // Hand off only after the scan cover has fully closed, so the
            // routine setup is never presented on top of a dismissing screen.
            guard pendingRoutineHandoff else { return }
            pendingRoutineHandoff = false
            (onOpenRoutineAfterFaceScan ?? onOpenRoutine)()
        }) {
            ScanFlowCoordinatorView(
                session: session,
                badgeManager: badgeManager,
                dailyCheckInStore: dailyCheckInStore,
                notificationManager: notificationManager,
                isPremium: isPremium,
                onOpenRoutine: {
                    pendingRoutineHandoff = true
                    showScanFlow = false
                },
                onOpenGlowUpPlan: onOpenGlowUpPlan,
                onOpenChat: onOpenChat,
                onReturnHome: {
                    showScanFlow = false
                },
                onDismiss: {
                    showScanFlow = false
                },
                onOpenSkinLabs: {
                    showScanFlow = false
                    selectedTab = .skinLabs
                    // Present after the scan cover has finished closing; UIKit
                    // drops a cover presented during another's dismissal.
                    Task { @MainActor in
                        await AIscendPresentationGate.waitUntilIdle()
                        showSkinAnalysisFlow = true
                    }
                }
            )
        }
        .fullScreenCover(isPresented: $showSkinAnalysisFlow) {
            SkinLabsScanEntryView(
                userID: session.user?.id,
                onOpenRoutine: {
                    showSkinAnalysisFlow = false
                    onOpenRoutine()
                },
                onDismiss: { showSkinAnalysisFlow = false }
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
                freeScansUsedThisWeek: premiumAccessManager.freeScansUsedThisWeek,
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
        case .mogBattle:
            MogBattleView(session: session, showsBackdrop: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    ScanStudioHeader(stats: scanStudioStats)
                    ScanStudioModeToggle(selection: $selectedTab)
                }
            }
        case .skinLabs:
            AIscendSkinLabsStudioPage(
                selection: $selectedTab,
                stats: scanStudioStats,
                authenticatedUserUID: session.user?.id,
                onStartSkinScan: {
                    showSkinAnalysisFlow = true
                },
                onBuildSkinCareRoutine: onOpenRoutine
            )
        case .previousScans:
            AIscendPreviousScansStudioPage(
                selection: $selectedTab,
                stats: scanStudioStats,
                session: session,
                isUserPremium: isPremium,
                onOpenGlowUpTracker: onOpenGlowUpTracker,
                onOpenScanRecord: { record in
                    // Free accounts may open any saved scan; the results flow itself
                    // still blurs and paywalls the premium sections, same as a fresh scan.
                    let resolvedID = record.meta.scanId?.trimmingCharacters(in: .whitespacesAndNewlines)
                    selectedArchivedScan = ArchivedScanPresentation(
                        id: resolvedID?.isEmpty == false ? resolvedID! : UUID().uuidString,
                        record: record
                    )
                }
            )
        }
    }

}

private struct AIscendSkinLabsStudioPage: View {
    @Binding var selection: ScanStudioTab
    let stats: ScanStudioStats
    let authenticatedUserUID: String?
    let onStartSkinScan: () -> Void
    let onBuildSkinCareRoutine: () -> Void

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                ScanStudioHeader(stats: stats)
                ScanStudioModeToggle(selection: $selection)
                AIscendSkinLabsDashboardPage(
                    authenticatedUserUID: authenticatedUserUID,
                    onStartSkinScan: onStartSkinScan,
                    onBuildSkinCareRoutine: onBuildSkinCareRoutine
                )
            }
            .padding(.horizontal, AIscendTheme.Spacing.screenInset)
            .padding(.top, AIscendTheme.Spacing.large)
            .padding(.bottom, AIscendTheme.Layout.floatingTabBarClearance)
        }
        .aiscendPausesAnimationsWhileScrolling()
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("scan-studio-skin-labs-page")
    }
}

private struct ScanStudioHeader: View {
    let stats: ScanStudioStats

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(spacing: AIscendTheme.Spacing.small) {
                ScanStudioBadge(title: "Scan Studio", symbol: "viewfinder.circle.fill")
                if stats.isLoading {
                    AIscendSkeletonBlock(cornerRadius: 16)
                        .frame(width: 82, height: 30)
                        .accessibilityHidden(true)
                } else {
                    ScanStudioBadge(title: "\(stats.savedScansCount) saved", symbol: "clock.fill")
                }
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
                studioMetric(title: "Latest", value: stats.latestScoreLabel, isLoading: stats.isLoading)
                studioMetric(title: "Scans", value: "\(stats.savedScansCount)", isLoading: stats.isLoading)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: stats.isLoading ? .ignore : .contain)
        .accessibilityLabel(stats.isLoading ? "Loading scan summary" : "Scan summary")
    }

    private func studioMetric(title: String, value: String, isLoading: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)

            if isLoading {
                AIscendSkeletonLine(width: title == "Latest" ? 94 : 54, height: 18)
                    .padding(.vertical, 2)
            } else {
                Text(value)
                    .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)
            }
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
    let freeScansUsedThisWeek: Int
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
                    freeScansUsedThisWeek: freeScansUsedThisWeek,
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
    let freeScansUsedThisWeek: Int
    let onPremiumUpsell: () -> Void
    let onStartNewScan: () -> Void

    @ObservedObject private var premium = PremiumAccessManager.shared

    private var bonusScans: Int { PremiumAccessManager.shared.bonusScanCredits }

    private var weeklyPrice: String? {
        premium.products.first { $0.id == StoreProductID.weekly.rawValue }?.displayPrice
    }

    private var planLine: String {
        let plans = premium.paywallOffering.plans
        guard plans.contains(.weekly) else {
            // Price-test offering without weekly: name only the plans it sells.
            return plans.map { $0.plan.rawValue.capitalized }.joined(separator: " or ") + " · cancel anytime"
        }
        return weeklyPrice.map { "Most popular: Weekly, \($0)/week · cancel anytime" } ?? "Weekly, monthly or yearly · cancel anytime"
    }

    private var remainingFreeScansThisWeek: Int {
        max(PremiumAccessManager.weeklyFreeScanLimit - freeScansUsedThisWeek, 0) + bonusScans
    }

    private var isOutOfFreeScans: Bool {
        !isUserPremium && remainingFreeScansThisWeek == 0
    }

    private let journey: [(title: String, symbol: String)] = [
        ("Front", "face.smiling"),
        ("Side", "person.crop.square"),
        ("Upload", "icloud.and.arrow.up"),
        ("Measure", "ruler"),
        ("Results", "sparkles")
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            DashboardGlassCard(tone: .hero) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                        ScanStudioBadge(title: "Face scan", symbol: "camera.metering.center.weighted")

                        Text("New Scan")
                            .aiscendTextStyle(.sectionTitle)

                        Text("Two photos, about a minute. You can leave the app—progress follows you on your Lock Screen.")
                            .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    journeyStrip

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

                    if !isUserPremium {
                        freeScanMeter
                    }

                    if isOutOfFreeScans {
                        Button(action: onPremiumUpsell) {
                            AIscendButtonLabel(
                                title: "Unlock unlimited scans",
                                leadingSymbol: "crown.fill"
                            )
                        }
                        .buttonStyle(AIscendButtonStyle(variant: .primary))
                        .accessibilityIdentifier("scan-studio-unlock-scans")
                    } else {
                        Button(action: onStartNewScan) {
                            AIscendButtonLabel(
                                title: isUserPremium ? "Start New Scan" : "Start free scan",
                                leadingSymbol: "camera.aperture"
                            )
                        }
                        .buttonStyle(AIscendButtonStyle(variant: isUserPremium ? .primary : .secondary))
                        .accessibilityIdentifier("scan-studio-start-scan")

                        if !isUserPremium {
                            Label("No subscription needed — free shows your overall score, potential, eyes and symmetry.", systemImage: "checkmark.circle.fill")
                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                                .foregroundStyle(AIscendTheme.Colors.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }

            if !isUserPremium {
                preScanPremiumPush
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("scan-studio-new-scan-root")
    }

    private var journeyStrip: some View {
        HStack(spacing: 0) {
            ForEach(Array(journey.enumerated()), id: \.offset) { index, step in
                VStack(spacing: 6) {
                    Image(systemName: step.symbol)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.accentGlow)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(AIscendTheme.Colors.accentPrimary.opacity(0.18)))
                        .overlay(Circle().stroke(AIscendTheme.Colors.accentGlow.opacity(0.3), lineWidth: 1))
                    Text(step.title)
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .frame(maxWidth: .infinity)

                if index < journey.count - 1 {
                    Capsule()
                        .fill(AIscendTheme.Colors.accentGlow.opacity(0.35))
                        .frame(width: 10, height: 2)
                        .padding(.bottom, 18)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Scan steps: front photo, side photo, upload, measure, results")
    }

    private var freeScanMeter: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(isOutOfFreeScans ? "Free scans used this week" : "Free scans left this week")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                Spacer()
                Text(bonusScans > 0
                     ? "\(remainingFreeScansThisWeek) left · \(bonusScans) bonus"
                     : "\(remainingFreeScansThisWeek)/\(PremiumAccessManager.weeklyFreeScanLimit)")
                    .font(.system(size: 13, weight: .heavy, design: .rounded))
                    .foregroundStyle(isOutOfFreeScans ? AIscendTheme.Colors.warning : AIscendTheme.Colors.accentGlow)
                    .monospacedDigit()
            }

            HStack(spacing: 6) {
                ForEach(0..<(PremiumAccessManager.weeklyFreeScanLimit + bonusScans), id: \.self) { index in
                    Capsule()
                        .fill(index < remainingFreeScansThisWeek ? AnyShapeStyle(AIscendTheme.Colors.accentGlow) : AnyShapeStyle(Color.white.opacity(0.12)))
                        .frame(height: 6)
                }
            }

            if isOutOfFreeScans {
                Text("Your free scans refresh next week — or earn a bonus scan by finishing an Ascend Sprint on Home. Premium scans are unlimited.")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.5))
        )
    }

    /// Free users can scan without paying, but this is the loudest card on the page:
    /// it spells out exactly what the same scan unlocks with Premium.
    private var preScanPremiumPush: some View {
        let unlocks: [(symbol: String, text: String)] = [
            ("square.stack.3d.up.fill", "All 11 result pages — jaw, side profile, lips, colour"),
            ("chart.bar.fill", "Every score + all 4 pillars"),
            ("list.bullet.clipboard.fill", "Your full routine built from this scan"),
            ("infinity", "Unlimited scans to track your change")
        ]

        return VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(spacing: AIscendTheme.Spacing.small) {
                AIscendIconOrb(symbol: "crown.fill", accent: .dawn, size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text("GET THE FULL SCAN")
                        .font(.system(size: 11, weight: .black, design: .rounded))
                        .tracking(1.4)
                        .foregroundStyle(AIscendTheme.Colors.accentAmber)
                    Text("Free shows a preview. Premium shows everything.")
                        .aiscendTextStyle(.cardTitle)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                ForEach(unlocks, id: \.text) { item in
                    HStack(spacing: 10) {
                        Image(systemName: item.symbol)
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(AIscendTheme.Colors.accentAmber)
                            .frame(width: 22)
                        Text(item.text)
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            Button(action: onPremiumUpsell) {
                AIscendButtonLabel(
                    title: "Unlock my full scan",
                    leadingSymbol: "crown.fill",
                    trailingSymbol: "arrow.right"
                )
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
            .accessibilityIdentifier("scan-studio-premium-push")

            Text(planLine)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
                .frame(maxWidth: .infinity, alignment: .center)
        }
        .padding(AIscendTheme.Spacing.mediumLarge)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.extraLarge, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            AIscendTheme.Colors.accentAmber.opacity(0.16),
                            AIscendTheme.Colors.accentDeep.opacity(0.40),
                            AIscendTheme.Colors.cardGradientEnd.opacity(0.98)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.extraLarge, style: .continuous)
                .stroke(AIscendTheme.Colors.accentAmber.opacity(0.45), lineWidth: 1.2)
        )
        .accessibilityElement(children: .contain)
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

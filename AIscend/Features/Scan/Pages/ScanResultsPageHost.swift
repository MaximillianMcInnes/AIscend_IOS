//
//  ScanResultsPageHost.swift
//  AIscend
//

import SwiftUI

struct ScanResultsPageHost: View {
    let page: ScanResultsPageID
    let pageIndex: Int
    @ObservedObject var viewModel: ScanResultsViewModel
    @ObservedObject var badgeManager: BadgeManager
    @ObservedObject var dailyCheckInStore: DailyCheckInStore
    let onShare: (ScanResultsPageID) -> Void
    let onPresentPaywall: (PaywallVariant, Bool, String?, Bool) -> Void
    let allowsPostResultActions: Bool
    let isUserPremium: Bool
    let onOpenRoutine: () -> Void
    let onOpenGlowUpPlan: (PersistedScanRecord) -> Void
    let onOpenChat: () -> Void
    let onOpenCheckIn: () -> Void
    let onOpenStreakHub: () -> Void
    let onReturnHome: () -> Void
    let showsBackToOverviewAction: Bool

    private var canViewPremiumResults: Bool {
        isUserPremium && viewModel.canViewSection(page)
    }

    var body: some View {
        if viewModel.shouldBlurSection(page) {
            LockedPremiumSectionPage(
                title: viewModel.title(for: page),
                subtitle: viewModel.subtitle(for: page),
                step: pageIndex + 1,
                total: viewModel.pageCount,
                onUpgrade: {
                    onPresentPaywall(.deepReport, true, "locked-\(page.rawValue)", true)
                },
                onBackToOverview: {
                    viewModel.goToPage(0)
                }
            )
        } else {
        switch page {
        case .overview:
            OverviewResultsPage(
                viewModel: viewModel,
                pageIndex: pageIndex,
                onShare: { onShare(.overview) },
                onContinue: viewModel.advance
            )

        case .placement:
            PlacementResultsPage(
                pageIndex: pageIndex,
                totalPages: viewModel.pageCount,
                title: viewModel.title(for: .placement),
                subtitle: viewModel.subtitle(for: .placement),
                result: viewModel.result,
                onShare: { onShare(.placement) },
                onContinue: viewModel.advance
            )

        case .harmony:
            HarmonyResultsPage(
                face: viewModel.harmonyProfile(),
                isPaid: isUserPremium,
                step: pageIndex + 1,
                total: viewModel.pageCount,
                goNext: viewModel.advance,
                onUpgrade: {
                    onPresentPaywall(.deepReport, true, "harmony-premium", true)
                }
            )

        case .eyes:
            EyesResultsPage(
                traits: viewModel.sectionTraits(for: .eyes),
                isPaid: isUserPremium,
                step: pageIndex + 1,
                total: viewModel.pageCount,
                goNext: viewModel.advance,
                onUpgrade: {
                    onPresentPaywall(.lockedInsight, true, "locked-eyes", false)
                }
            )

        case .lips:
            LipsResultsPage(
                lips: viewModel.lipsProfile(),
                face: viewModel.combinedFrontProfile(),
                isPaid: canViewPremiumResults,
                step: pageIndex + 1,
                total: viewModel.pageCount,
                goNext: viewModel.advance,
                onUpgrade: {
                    onPresentPaywall(.deepReport, true, "lips-premium", false)
                }
            )

        case .jaw:
            JawResultsPage(
                traits: viewModel.sectionTraits(for: .jaw),
                isPaid: canViewPremiumResults,
                step: pageIndex + 1,
                total: viewModel.pageCount,
                goNext: viewModel.advance,
                onUpgrade: {
                    onPresentPaywall(.deepReport, true, "jaw-premium", true)
                }
            )

        case .sideProfile:
            SideProfileResultsPage(
                sideProfile: viewModel.combinedSideProfile(),
                isPaid: canViewPremiumResults,
                step: pageIndex + 1,
                total: viewModel.pageCount,
                goNext: viewModel.advance,
                onUpgrade: {
                    onPresentPaywall(.deepReport, true, "side-premium", true)
                }
            )

        case .premiumPush:
            HardPaywallResultsPage(
                title: viewModel.title(for: .premiumPush),
                step: pageIndex + 1,
                total: viewModel.pageCount,
                onUpgrade: {
                    onPresentPaywall(.rewardLoop, true, "premium-push-primary", true)
                },
                onContinue: viewModel.advance
            )

        case .done:
            DoneResultsPage(
                pageIndex: pageIndex,
                totalPages: viewModel.pageCount,
                title: viewModel.title(for: .done),
                subtitle: viewModel.subtitle(for: .done),
                isPremium: isUserPremium,
                cards: viewModel.completionCards,
                primaryTitle: viewModel.primaryDoneTitle(isUserPremium: isUserPremium),
                allowsPostResultActions: allowsPostResultActions,
                onPrimary: {
                    guard allowsPostResultActions else {
                        return
                    }

                    if isUserPremium, let result = viewModel.result {
                        badgeManager.recordGlowUpOpened()
                        onOpenGlowUpPlan(result)
                    } else {
                        onPresentPaywall(.glowUpGate, true, "glow-up-gate", true)
                    }
                },
                onOpenResults: {
                    guard allowsPostResultActions else {
                        return
                    }

                    viewModel.goToPage(0)
                },
                onOpenChat: {
                    guard allowsPostResultActions else {
                        return
                    }

                    badgeManager.recordAdvisorOpened()
                    onOpenChat()
                },
                onOpenCheckIn: onOpenCheckIn,
                onOpenStreakHub: onOpenStreakHub,
                streakDays: dailyCheckInStore.snapshot.currentStreak,
                checkedInToday: dailyCheckInStore.hasCheckedInToday,
                badgeCount: badgeManager.earnedBadges.count,
                onShare: { onShare(.done) },
                onReturnHome: onReturnHome,
                showsBackToOverviewAction: showsBackToOverviewAction
            )
        }
        }
    }
}

private extension ScanResultsPageID {
    var requiresPremiumAccess: Bool {
        switch self {
        case .placement, .lips, .jaw, .sideProfile:
            return true
        case .overview, .harmony, .eyes, .premiumPush, .done:
            return false
        }
    }
}

private struct LockedPremiumSectionPage: View {
    let title: String
    let subtitle: String
    let step: Int
    let total: Int
    let onUpgrade: () -> Void
    let onBackToOverview: () -> Void

    @State private var appeared = false

    var body: some View {
        ResultsFullscreenShell(
            title: title,
            subtitle: subtitle,
            step: step,
            total: total,
            topRight: {
                ScanResultsAccessPill(isPaid: false, onUpgrade: onUpgrade)
            },
            bottomCTA: {
                ResultsNextButton(title: "Unlock Premium", systemImage: "lock.open.fill", action: onUpgrade)
            },
            content: {
                PremiumBlurContainer(
                    onUnlock: onUpgrade,
                    onStartTrial: onUpgrade
                ) {
                    LockedSectionPlaceholder(title: title)
                }
                .opacity(appeared ? 1 : 0)
                .offset(y: appeared ? 0 : 14)

                VStack(spacing: AIscendTheme.Spacing.small) {
                    Button(action: onBackToOverview) {
                        AIscendButtonLabel(title: "Back to Overview", leadingSymbol: "arrow.uturn.left")
                    }
                    .buttonStyle(AIscendButtonStyle(variant: .secondary))
                }
                .opacity(appeared ? 1 : 0)
                .offset(y: appeared ? 0 : 14)
            }
        )
        .onAppear {
            AIScendPaywallAnalytics.track(
                "scan_results_premium_gate",
                params: ["section": title]
            )
            withAnimation(.smooth(duration: 0.32)) {
                appeared = true
            }
        }
    }
}

private struct HardPaywallResultsPage: View {
    let title: String
    let step: Int
    let total: Int
    let onUpgrade: () -> Void
    let onContinue: () -> Void

    var body: some View {
        ResultsFullscreenShell(
            title: title,
            subtitle: "The full report is ready.",
            step: step,
            total: total,
            topRight: {
                ScanResultsAccessPill(isPaid: false, onUpgrade: onUpgrade)
            },
            bottomCTA: {
                ResultsNextButton(title: "Unlock Premium", systemImage: "lock.open.fill", action: onUpgrade)
            },
            content: {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    PremiumGateView(onUnlock: onUpgrade, onStartTrial: onUpgrade)

                    Button(action: onContinue) {
                        AIscendButtonLabel(title: "Preview Locked Sections", trailingSymbol: "arrow.right")
                    }
                    .buttonStyle(AIscendButtonStyle(variant: .secondary))
                }
            }
        )
    }
}

private struct LockedSectionPlaceholder: View {
    let title: String

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            ForEach(0..<4, id: \.self) { index in
                ResultsAuroraPanel(intensity: index == 0 ? .hero : .quiet, cornerRadius: 26) {
                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                        HStack {
                            RoundedRectangle(cornerRadius: 999, style: .continuous)
                                .fill(Color.white.opacity(0.16))
                                .frame(width: index == 0 ? 180 : 132, height: 16)

                            Spacer()

                            Circle()
                                .fill(AIscendTheme.Colors.accentGlow.opacity(0.18))
                                .frame(width: 34, height: 34)
                        }

                        RoundedRectangle(cornerRadius: 999, style: .continuous)
                            .fill(Color.white.opacity(0.10))
                            .frame(height: 12)

                        RoundedRectangle(cornerRadius: 999, style: .continuous)
                            .fill(Color.white.opacity(0.08))
                            .frame(width: index == 0 ? 220 : 170, height: 12)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

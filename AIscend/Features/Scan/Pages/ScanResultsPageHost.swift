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

        case .facialScoring:
            FacialScoringResultsPage(
                result: viewModel.result?.payload.result,
                isPaid: isUserPremium,
                step: pageIndex + 1,
                total: viewModel.pageCount,
                goNext: viewModel.advance
            )

        case .harmony:
            HarmonyResultsPage(
                result: viewModel.result?.payload.result,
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
                result: viewModel.result?.payload.result,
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
                result: viewModel.result?.payload.result,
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
                result: viewModel.result?.payload.result,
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
                result: viewModel.result?.payload.result,
                isPaid: canViewPremiumResults,
                step: pageIndex + 1,
                total: viewModel.pageCount,
                goNext: viewModel.advance,
                onUpgrade: {
                    onPresentPaywall(.deepReport, true, "side-premium", true)
                }
            )

        case .colourAnalysis:
            ColourAnalysisResultsPage(
                analysis: viewModel.result?.payload.result.colouring,
                isPaid: canViewPremiumResults,
                step: pageIndex + 1,
                total: viewModel.pageCount,
                goNext: viewModel.advance,
                onUpgrade: {
                    onPresentPaywall(.deepReport, true, "colour-analysis-premium", true)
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
        case .placement, .lips, .jaw, .sideProfile, .colourAnalysis:
            return true
        case .overview, .facialScoring, .harmony, .eyes, .premiumPush, .done:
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
                LockedPremiumPreviewSummary(title: title)

                PremiumBlurContainer(
                    onUnlock: onUpgrade,
                    onStartTrial: onUpgrade
                ) {
                    LockedSectionPlaceholder(title: title)
                }
                .resultsCardEntrance(index: 0)

                LockedPremiumValueStack()
                    .resultsCardEntrance(index: 1)

                VStack(spacing: AIscendTheme.Spacing.small) {
                    Button(action: onBackToOverview) {
                        AIscendButtonLabel(title: "Back to Overview", leadingSymbol: "arrow.uturn.left")
                    }
                    .buttonStyle(AIscendButtonStyle(variant: .secondary))
                }
                .resultsCardEntrance(index: 2)
            }
        )
        .onAppear {
            AIScendPaywallAnalytics.track(
                "scan_results_premium_gate",
                params: ["section": title]
            )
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
            subtitle: "The deeper read is ready when you want it.",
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
                    PremiumGateView(
                        headline: "Unlock the deeper scan map",
                        subheadline: "Open the sections that explain why each score landed where it did, plus the most useful next moves.",
                        onUnlock: onUpgrade,
                        onStartTrial: onUpgrade
                    )
                    .resultsCardEntrance(index: 0)

                    ResultsPremiumComparisonPanel()
                        .resultsCardEntrance(index: 1)

                    Button(action: onContinue) {
                        AIscendButtonLabel(title: "Preview locked sections", trailingSymbol: "arrow.right")
                    }
                    .buttonStyle(AIscendButtonStyle(variant: .secondary))
                    .resultsCardEntrance(index: 2)
                }
            }
        )
    }
}

private struct LockedPremiumPreviewSummary: View {
    let title: String

    var body: some View {
        ResultsAuroraPanel(intensity: .standard, cornerRadius: 26) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                HStack(spacing: AIscendTheme.Spacing.small) {
                    AIscendIconOrb(symbol: "lock.fill", accent: .dawn, size: 42)

                    VStack(alignment: .leading, spacing: 3) {
                        Text("\(title) is locked")
                            .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)

                        Text("Premium section")
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentGlow)
                    }
                }

                Text("This page holds the deeper context: score placement, feature-specific notes, and what the result means for your routine. The preview keeps the report understandable without throwing a locked list at you.")
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

private struct LockedPremiumValueStack: View {
    private let rows = [
        ("Why it scored this way", "Feature notes, placement context, and signal confidence."),
        ("What to do next", "Routine priorities that map back to the scan result."),
        ("Progress comparison", "Use future scans to see whether the signal is moving.")
    ]

    var body: some View {
        ResultsAuroraPanel(intensity: .quiet, cornerRadius: 26) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                Text("Premium adds the interpretation layer")
                    .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)

                VStack(spacing: AIscendTheme.Spacing.small) {
                    ForEach(rows, id: \.0) { row in
                        HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
                            Image(systemName: "checkmark.seal.fill")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(AIscendTheme.Colors.accentGlow)
                                .frame(width: 26, height: 26)
                                .background(Circle().fill(AIscendTheme.Colors.accentGlow.opacity(0.13)))

                            VStack(alignment: .leading, spacing: 3) {
                                Text(row.0)
                                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)

                                Text(row.1)
                                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
            }
        }
    }
}

private struct ResultsPremiumComparisonPanel: View {
    private let columns = [
        GridItem(.flexible(), spacing: AIscendTheme.Spacing.small),
        GridItem(.flexible(), spacing: AIscendTheme.Spacing.small)
    ]

    var body: some View {
        ResultsAuroraPanel(intensity: .standard, cornerRadius: 26) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                Text("What changes after unlock")
                    .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)

                LazyVGrid(columns: columns, spacing: AIscendTheme.Spacing.small) {
                    comparisonTile(title: "Preview", detail: "Overall score, harmony read, and a light section sample.", symbol: "eye.fill", isHighlighted: false)
                    comparisonTile(title: "Premium", detail: "Full placement, feature rows, explanations, and next moves.", symbol: "crown.fill", isHighlighted: true)
                }
            }
        }
    }

    private func comparisonTile(title: String, detail: String, symbol: String, isHighlighted: Bool) -> some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(isHighlighted ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.textSecondary)

            Text(title)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)

            Text(detail)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(AIscendTheme.Spacing.medium)
        .frame(maxWidth: .infinity, minHeight: 138, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(isHighlighted ? AIscendTheme.Colors.accentGlow.opacity(0.12) : Color.white.opacity(0.055))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(isHighlighted ? AIscendTheme.Colors.accentGlow.opacity(0.28) : Color.white.opacity(0.10), lineWidth: 1)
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

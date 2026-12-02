//
//  ScanResultsPageHost.swift
//  AIscend
//

import SwiftUI

struct ScanResultsPageHost: View, Equatable {
    let page: ScanResultsPageID
    let pageIndex: Int
    /// Deliberately not observed: `contentRevision` carries every change a page renders,
    /// so page swipes (which publish `currentPageIndex`) do not re-render every page.
    let viewModel: ScanResultsViewModel
    @ObservedObject var badgeManager: BadgeManager
    @ObservedObject var dailyCheckInStore: DailyCheckInStore
    let onSave: (ScanResultsPageID) -> Void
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
    let contentRevision: Int

    nonisolated static func == (lhs: ScanResultsPageHost, rhs: ScanResultsPageHost) -> Bool {
        lhs.page == rhs.page
            && lhs.pageIndex == rhs.pageIndex
            && lhs.contentRevision == rhs.contentRevision
            && lhs.isUserPremium == rhs.isUserPremium
            && lhs.allowsPostResultActions == rhs.allowsPostResultActions
            && lhs.showsBackToOverviewAction == rhs.showsBackToOverviewAction
    }

    /// Locked pages still lead on to the next page, so a free report never dead-ends.
    private var nextPageShortTitle: String {
        let pages = viewModel.pages
        guard pages.indices.contains(pageIndex + 1) else { return "Continue" }
        return "Next: " + pages[pageIndex + 1].shortTitle
    }

    private var canViewPremiumResults: Bool {
        isUserPremium && viewModel.canViewSection(page)
    }

    /// Colour-first users get their season free; undertone, contrast and the palette stay locked.
    private var freeReveal: (label: String, value: String)? {
        guard page == .colourAnalysis,
              let season = viewModel.result?.payload.result.colouring.seasonalColour?
                .trimmingCharacters(in: .whitespacesAndNewlines),
              !season.isEmpty else { return nil }
        return ("Your colour season", season)
    }

    var body: some View {
        if viewModel.shouldBlurSection(page) {
            LockedPremiumSectionPage(
                page: page,
                title: viewModel.title(for: page),
                subtitle: viewModel.subtitle(for: page),
                lockedItems: LockedSectionTeaser.items(for: page, result: viewModel.result?.payload.result)
                    .filter { freeReveal == nil || !$0.localizedCaseInsensitiveContains("season") },
                freeReveal: freeReveal,
                nextTitle: nextPageShortTitle,
                step: pageIndex + 1,
                total: viewModel.pageCount,
                onUpgrade: {
                    onPresentPaywall(.deepReport, true, "locked-\(page.rawValue)", true)
                },
                onContinue: viewModel.advance
            )
        } else {
        switch page {
        case .overview:
            OverviewResultsPage(
                viewModel: viewModel,
                pageIndex: pageIndex,
                isPaid: isUserPremium,
                onSave: { onSave(.overview) },
                onShare: { onShare(.overview) },
                onContinue: viewModel.advance,
                onUpgrade: {
                    onPresentPaywall(.deepReport, true, "overview-scores-premium", true)
                }
            )

        case .placement:
            PlacementResultsPage(
                pageIndex: pageIndex,
                totalPages: viewModel.pageCount,
                title: viewModel.title(for: .placement),
                subtitle: viewModel.subtitle(for: .placement),
                result: viewModel.result,
                onSave: { onSave(.placement) },
                onShare: { onShare(.placement) },
                onContinue: viewModel.advance
            )

        case .facialScoring:
            FacialScoringResultsPage(
                result: viewModel.result?.payload.result,
                isPaid: isUserPremium,
                step: pageIndex + 1,
                total: viewModel.pageCount,
                onSave: { onSave(.facialScoring) },
                onShare: { onShare(.facialScoring) },
                goNext: viewModel.advance,
                onUpgrade: {
                    onPresentPaywall(.deepReport, true, "four-pillars-premium", true)
                }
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
                result: viewModel.result,
                isPremium: isUserPremium,
                allowsPostResultActions: allowsPostResultActions,
                onPrimary: {
                    guard allowsPostResultActions else {
                        return
                    }

                    onOpenRoutine()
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
                onUpgrade: {
                    onPresentPaywall(.rewardLoop, true, "scan-complete-premium", true)
                }
            )
        }
        }
    }
}

private extension ScanResultsPageID {
    var requiresPremiumAccess: Bool {
        switch self {
        case .placement, .lips, .sideProfile, .colourAnalysis:
            return true
        case .overview, .facialScoring, .harmony, .eyes, .jaw, .premiumPush, .done:
            return false
        }
    }
}

private struct LockedPremiumSectionPage: View {
    let page: ScanResultsPageID
    let title: String
    let subtitle: String
    let lockedItems: [String]
    var freeReveal: (label: String, value: String)?
    let nextTitle: String
    let step: Int
    let total: Int
    let onUpgrade: () -> Void
    let onContinue: () -> Void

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
                ResultsNextButton(title: nextTitle, systemImage: "arrow.right", action: onContinue)
            },
            content: {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    LockedSectionTeaserCard(
                        page: page,
                        items: lockedItems,
                        freeReveal: freeReveal,
                        onUpgrade: onUpgrade
                    )
                    .resultsCardEntrance(index: 0)
                }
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

/// What a locked page holds, named from the real scan where the result carries it.
enum LockedSectionTeaser {
    static func items(for page: ScanResultsPageID, result: ScanResult?) -> [String] {
        let measured = ScanResultPagePresentation.sections(for: page, result: result)
            .flatMap { $0.metrics }
            .map { $0.title }
        var seen = Set<String>()
        let unique = measured.filter { seen.insert($0.lowercased()).inserted }
        if unique.count >= 3 {
            return Array(unique.prefix(6))
        }
        return fallback(for: page)
    }

    private static func fallback(for page: ScanResultsPageID) -> [String] {
        switch page {
        case .placement:
            ["Your percentile placement", "Score band for your age", "Strongest feature rank", "Feature holding you back"]
        case .lips:
            ["Lip fullness", "Upper-to-lower lip ratio", "Mouth width", "Philtrum length"]
        case .sideProfile:
            ["Facial convexity", "Nose projection", "Chin projection", "Jaw-to-neck angle"]
        case .colourAnalysis:
            ["Your colour season", "Skin undertone", "Contrast level", "Colours to wear near your face"]
        default:
            ["Feature measurements", "Ideal-range comparison", "What to work on first"]
        }
    }
}

private struct LockedSectionTeaserCard: View {
    let page: ScanResultsPageID
    let items: [String]
    var freeReveal: (label: String, value: String)?
    let onUpgrade: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var glow = false

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 30, style: .continuous) }

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(alignment: .center, spacing: AIscendTheme.Spacing.small) {
                ZStack {
                    Circle()
                        .fill(AIscendTheme.Colors.accentGlow.opacity(glow ? 0.30 : 0.16))
                        .frame(width: 54, height: 54)
                        .blur(radius: 8)
                    CendiView(mood: .curious, size: 40, isInteractive: false)
                }
                .frame(width: 54, height: 54)
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 3) {
                    Text("\(items.count) reads ready on this page")
                        .font(.system(size: 18, weight: .heavy, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Already measured from your photos. Premium shows the numbers.")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            VStack(spacing: 8) {
                if let freeReveal {
                    freeLine(freeReveal.label, value: freeReveal.value)
                }
                ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                    lockedLine(item, index: index)
                }
            }

            Button(action: onUpgrade) {
                AIscendButtonLabel(title: "Reveal my \(page.shortTitle.lowercased())", leadingSymbol: "lock.open.fill")
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
            .accessibilityIdentifier("locked-section-unlock-button")

            Label("Your free pages stay free either way", systemImage: "checkmark.shield.fill")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
                .frame(maxWidth: .infinity)
        }
        .padding(AIscendTheme.Spacing.mediumLarge)
        .background(
            ZStack {
                shape.fill(AIscendTheme.Colors.surface)
                RadialGradient(
                    colors: [AIscendTheme.Colors.accentGlow.opacity(0.22), .clear],
                    center: UnitPoint(x: 0.15, y: 0.0),
                    startRadius: 4,
                    endRadius: 260
                )
                .clipShape(shape)
            }
        )
        .overlay(
            shape.stroke(
                LinearGradient(
                    colors: [AIscendTheme.Colors.accentGlow.opacity(0.55), Color.white.opacity(0.06)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 1
            )
        )
        .shadow(color: AIscendTheme.Colors.accentGlow.opacity(0.16), radius: 26, y: 12)
        .onAppear {
            guard !reduceMotion else { return }
            // Bounded, not `.repeatForever`: once built this card is never torn
            // down (results pages stay mounted after a swipe away), so a forever
            // loop behind a `.blur()` kept recomputing every frame for the rest
            // of the results session on every locked page visited.
            withAnimation(.easeInOut(duration: 1.8).repeatCount(3, autoreverses: true)) { glow = true }
        }
    }

    private func freeLine(_ label: String, value: String) -> some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            Text(label)
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 8)
            Text(value)
                .font(.system(size: 15, weight: .heavy, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.accentMint)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.accentMint)
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 46)
        .background(AIscendTheme.Colors.accentMint.opacity(0.08), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(AIscendTheme.Colors.accentMint.opacity(0.25), lineWidth: 1))
        .accessibilityElement(children: .combine)
    }

    private func lockedLine(_ item: String, index: Int) -> some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            Text(item)
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            Spacer(minLength: 8)

            // A blurred stand-in, never the user's real value.
            Text(["72.4", "Ideal", "1.08", "Strong", "61%", "Within"][index % 6])
                .font(.system(size: 15, weight: .heavy, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.accentGlow)
                .blur(radius: 5)
                .accessibilityHidden(true)

            Image(systemName: "lock.fill")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 46)
        .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.white.opacity(0.07), lineWidth: 1))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(item), locked")
    }
}

extension ScanResultsPageID {
    /// Short name for "Next:" buttons and unlock labels.
    var shortTitle: String {
        switch self {
        case .overview: "Overview"
        case .placement: "Placement"
        case .facialScoring: "4 Pillars"
        case .harmony: "Harmony"
        case .eyes: "Eyes & brows"
        case .lips: "Lips"
        case .jaw: "Jaw & chin"
        case .sideProfile: "Side profile"
        case .colourAnalysis: "Colour analysis"
        case .premiumPush: "Full report"
        case .done: "Your plan"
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
            subtitle: "Everything's measured. The rest is one tap away.",
            step: step,
            total: total,
            topRight: {
                ScanResultsAccessPill(isPaid: false, onUpgrade: onUpgrade)
            },
            bottomCTA: {
                ResultsNextButton(title: "Next: Your plan", systemImage: "arrow.right", action: onContinue)
            },
            content: {
                ResultsAuroraPanel(intensity: .hero, cornerRadius: 30) {
                    VStack(spacing: AIscendTheme.Spacing.large) {
                        CendiView(mood: .happy, size: 104, isInteractive: false)
                            .frame(height: 124)
                            .accessibilityHidden(true)

                        CendiBubble(
                            text: "I've already measured the rest of your face. Unlock it and I'll turn every score into your plan.",
                            fontSize: 16,
                            tailEdge: .top,
                            alignment: .center
                        )

                        Button(action: onUpgrade) {
                            AIscendButtonLabel(title: "Unlock my full report", leadingSymbol: "lock.open.fill")
                        }
                        .buttonStyle(AIscendButtonStyle(variant: .primary))
                        .accessibilityIdentifier("premium-push-unlock-button")
                    }
                    .frame(maxWidth: .infinity)
                }
                .resultsCardEntrance(index: 0)
            }
        )
    }
}

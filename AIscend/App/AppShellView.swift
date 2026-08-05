//
//  AppShellView.swift
//  AIscend
//
//  Created by Codex on 4/7/26.
//

import Foundation
import PhotosUI
import SwiftUI

struct AppShellView: View {
    @Bindable var model: AppModel
    @Bindable var session: AuthSessionStore

    var body: some View {
        MainTabContainer(model: model, session: session)
    }
}

private enum RoutineWorkspaceTab: String, CaseIterable, Identifiable {
    case routine
    case exercises
    case tracking

    var id: String { rawValue }

    var title: String {
        switch self {
        case .routine:
            "Routine"
        case .exercises:
            "Exercises"
        case .tracking:
            "Tracking"
        }
    }
}

private enum RoutinePlanTab: String, CaseIterable, Identifiable {
    case daily
    case skinCare
    case weekly
    case badges

    var id: String { rawValue }

    var title: String {
        switch self {
        case .daily:
            "Daily"
        case .skinCare:
            "Skin Care"
        case .weekly:
            "Weekly"
        case .badges:
            "Badges"
        }
    }
}

private enum RoutineTrackerTab: String, CaseIterable, Identifiable {
    case hydration
    case electrolytes
    case calories

    var id: String { rawValue }

    var title: String {
        switch self {
        case .hydration:
            "Hydration"
        case .electrolytes:
            "Electrolytes"
        case .calories:
            "Calories"
        }
    }
}

struct RoutineCleanSlateView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Bindable var model: AppModel
    @ObservedObject var dailyCheckInStore: DailyCheckInStore
    @ObservedObject var hydrationStore: HydrationTrackingStore
    @ObservedObject var electrolyteStore: ElectrolyteTrackingStore
    @ObservedObject var badgeManager: BadgeManager
    @ObservedObject var gamificationStore: GamificationStore
    @ObservedObject var routineIntelligenceStore: RoutineIntelligenceStore
    @ObservedObject var notificationManager: NotificationManager
    let authenticatedUserID: String?
    let isPremium: Bool
    @Binding var isProtocolTrackerPresented: Bool
    let onOpenCheckIn: () -> Void
    let onOpenConsistency: () -> Void
    let onOpenHydrationChat: (String) -> Void
    let onOpenNutrition: () -> Void
    let onOpenGlowUpRoutine: () -> Void
    let hydrationNavigationRequest: Int
    let onRequestPremiumFeature: (AIScendPremiumFeature, String) -> Void
    let onRefine: () -> Void

    @State private var selectedTab: RoutineWorkspaceTab = .routine
    @State private var selectedRoutinePlanTab: RoutinePlanTab = .daily
    @State private var selectedTrackerTab: RoutineTrackerTab = .hydration
    @State private var selectedDailySectionID: String?
    @State private var selectedWeeklySectionID: String?
    @State private var showingJawTraining = false
    @State private var showingFacialTraining = false
    @State private var showingRoutineAnalytics = false
    @State private var routineConfettiEvent: RoutineCompletionConfettiEvent?
    @StateObject private var jawTrainingStore = JawTrainingStore()
    @StateObject private var facialTrainingStore = FacialTrainingStore()
    @StateObject private var scanRoutineTaskStore = ScanGeneratedRoutineTaskStore()
    @AppStorage("aiscend.skinCare.completedStepIDs") private var completedSkinCareStepIDsData = ""
    @AppStorage("aiscend.weeklyRoutine.completedStepIDs") private var completedWeeklyRoutineStepIDsData = ""

    private var hydrationDrinkSummary: HydrationDaySummary {
        hydrationStore.todayHydrationSummary
    }

    private var hydrationElectrolyteSummary: ElectrolyteDailySummary {
        let base = electrolyteStore.todaySummary(waterIntakeMl: hydrationDrinkSummary.hydrationCreditMl)
        return HydrationGoalEngine().combinedElectrolyteSummary(
            base: base,
            drinkSummary: hydrationDrinkSummary,
            waterIntakeMl: hydrationDrinkSummary.hydrationCreditMl
        )
    }

    private var hydrationWaterSummary: WaterDailySummary {
        hydrationStore.todaySummary(electrolyteSummary: hydrationElectrolyteSummary)
    }

    private var hydrationCompletionCount: Int {
        [
            hydrationWaterSummary.hydrationState == .optimal || hydrationWaterSummary.hydrationState == .high,
            hydrationElectrolyteSummary.balanceState == .balanced
        ]
        .filter { $0 }
        .count
    }

    private var hydrationHeroTitle: String {
        if hydrationWaterSummary.totalWaterMl == 0 {
            return "Hydration ready"
        }

        return "\(HydrationTrackingEngine.formatWater(hydrationWaterSummary.totalWaterMl, prefersCompact: true)) logged"
    }

    private var hydrationHeroDetail: String {
        hydrationStore.combinedInsight(electrolyteSummary: hydrationElectrolyteSummary)
    }

    private var hydrationBalanceMetricDetail: String {
        hydrationElectrolyteSummary.balanceState == .unknown
            ? "Log electrolytes to score"
            : "\(hydrationCompletionCount)/2 signals aligned"
    }

    private var routineSectionsForAnalytics: [RoutineSection] {
        let generatedSections = ScanRoutineTaskCategory.allCases.compactMap { category -> RoutineSection? in
            let tasks = scanRoutineTaskStore.tasks
                .filter { $0.category == category }
                .sorted { lhs, rhs in
                    if lhs.frequency.rawValue != rhs.frequency.rawValue {
                        return lhs.frequency.rawValue < rhs.frequency.rawValue
                    }

                    return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
                }
                .map(\.routineStep)

            guard !tasks.isEmpty else {
                return nil
            }

            return RoutineSection(
                id: "scan-generated-\(category.rawValue)",
                title: category.title,
                subtitle: "Generated from scan",
                accent: category.accent,
                steps: tasks
            )
        }

        return model.dailyRoutineSections + generatedSections
    }

    private var routineAnalyticsSnapshot: RoutineAnalyticsSnapshot {
        RoutineAnalyticsEngine.makeSnapshot(
            records: routineIntelligenceStore.completionRecords,
            routineSections: routineSectionsForAnalytics,
            streakSnapshot: dailyCheckInStore.snapshot
        )
    }

    private var activeRoutineGoals: [RoutineGoal] {
        RoutineGoal.goals(from: model.analysisGoals)
    }

    private var personalisationInsights: [RoutinePersonalisationInsight] {
        RoutinePersonalisationEngine.generateInsights(
            analytics: routineAnalyticsSnapshot,
            records: routineIntelligenceStore.completionRecords,
            activeGoals: activeRoutineGoals
        )
    }

    private var routineSuggestions: [RoutineSuggestion] {
        RoutinePersonalisationEngine.generateSuggestions(
            analytics: routineAnalyticsSnapshot,
            records: routineIntelligenceStore.completionRecords,
            activeGoals: activeRoutineGoals,
            dismissedSuggestionIDs: routineIntelligenceStore.dismissedSuggestionIDs,
            notificationAuthorization: notificationManager.authorizationState
        )
    }

    private var goalAdaptedDailySections: [RoutineSection] {
        model.dailyRoutineSections
            .enumerated()
            .map { index, section in
                (index: index, section: section, score: goalAdaptationScore(for: section))
            }
            .sorted { lhs, rhs in
                if lhs.score != rhs.score {
                    return lhs.score > rhs.score
                }

                return lhs.index < rhs.index
            }
            .map(\.section)
    }

    private var availableDailyRoutineSections: [RoutineSection] {
        isPremium ? goalAdaptedDailySections : Array(goalAdaptedDailySections.prefix(1))
    }

    private var dailyDisplaySections: [RoutineDisplaySection] {
        availableDailyRoutineSections.map(routineDisplaySection)
        + [dietDisplaySection]
        + scanGeneratedDisplaySections(allowedFrequencies: [.daily], includesSkincare: false)
    }

    private var selectedDailyDisplaySection: RoutineDisplaySection? {
        selectedDisplaySection(in: dailyDisplaySections, selectedID: selectedDailySectionID)
    }

    private var weeklyDisplaySections: [RoutineDisplaySection] {
        [weeklyReviewDisplaySection]
        + scanGeneratedDisplaySections(allowedFrequencies: [.weekly], includesSkincare: false)
    }

    private var weeklyNavigationItems: [RoutineSectionJumpItem] {
        var items = weeklyDisplaySections.map(RoutineSectionJumpItem.init(section:))
        if routineAnalyticsSnapshot.hasEnoughData {
            items.append(
                RoutineSectionJumpItem(
                    id: "weekly-analytics",
                    title: "Analytics",
                    symbol: "chart.xyaxis.line",
                    accent: .sky,
                    completedCount: routineAnalyticsSnapshot.weeklySummary.fullRoutineCompletionDays,
                    totalCount: 7
                )
            )
        }
        items.append(
            RoutineSectionJumpItem(
                id: "weekly-actions",
                title: "Actions",
                symbol: "slider.horizontal.3",
                accent: .dawn,
                completedCount: dailyCheckInStore.hasCheckedInToday ? 1 : 0,
                totalCount: 2
            )
        )
        return items
    }

    private var selectedWeeklyDisplaySection: RoutineDisplaySection? {
        selectedDisplaySection(in: weeklyDisplaySections, selectedID: selectedWeeklySectionID)
    }

    var body: some View {
        ZStack {
            AIscendBackdrop()
            DashboardAmbientLayer()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    routineHeader
                    routineTabBar
                    selectedRoutineContent
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.bottom, AIscendTheme.Spacing.xxLarge)
            }
            .contentMargins(.top, AIscendTheme.Spacing.large, for: .scrollContent)
            .safeAreaPadding(.top, AIscendTheme.Spacing.medium)

            if let routineConfettiEvent {
                RoutineCompletionConfettiOverlay(
                    event: routineConfettiEvent,
                    reduceMotion: reduceMotion
                )
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
                .zIndex(3)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showingJawTraining) {
            JawTrainingView(store: jawTrainingStore)
        }
        .fullScreenCover(isPresented: $showingFacialTraining) {
            FacialTrainingView(store: facialTrainingStore) {
                showingFacialTraining = false
            }
        }
        .sheet(isPresented: $showingRoutineAnalytics) {
            RoutineWeeklySummaryView(snapshot: routineAnalyticsSnapshot) {
                showingRoutineAnalytics = false
            }
        }
        .sheet(item: gamificationPopupBinding) { popup in
            RoutineGamificationPopupSheet(popup: popup) {
                dismissGamificationPopup(popup)
            }
            .presentationDetents([.height(300), .medium])
            .presentationDragIndicator(.visible)
        }
        .task(id: authenticatedUserID) {
            await facialTrainingStore.applyAuthenticatedUserID(authenticatedUserID)
            await scanRoutineTaskStore.load(userId: authenticatedUserID)
            await notificationManager.refreshAuthorizationStatus()
            gamificationStore.refreshForCurrentDate(streakSnapshot: dailyCheckInStore.snapshot)
        }
        .onAppear {
            gamificationStore.refreshForCurrentDate(streakSnapshot: dailyCheckInStore.snapshot)
            openHydrationTrackerIfRequested(hydrationNavigationRequest)
        }
        .onChange(of: hydrationNavigationRequest) { _, newValue in
            openHydrationTrackerIfRequested(newValue)
        }
    }

    private var routineHeader: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            AIscendBadge(
                title: "Routine OS",
                symbol: "sparkles",
                style: .accent
            )

            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: AIscendTheme.Spacing.small) {
                    routineTitle
                    routineStreakButton
                }

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                    routineTitle
                    routineStreakButton
                }
            }

            Text("Daily execution, facial exercise planning, and health tracking in one calmer routine workspace.")
                .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
        }
    }

    private var routineTitle: some View {
        Text("Routine")
            .font(.system(size: 40, weight: .bold, design: .rounded))
            .foregroundStyle(AIscendTheme.Colors.textPrimary)
            .lineLimit(1)
            .minimumScaleFactor(0.82)
    }

    private var routineStreakButton: some View {
        Button(action: onOpenConsistency) {
            RoutineStreakBadge(
                streakDays: dailyCheckInStore.snapshot.currentStreak,
                checkedInToday: dailyCheckInStore.hasCheckedInToday
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Open daily streak")
    }

    private var routineTabBar: some View {
        RoutineWorkspaceToggle(selection: $selectedTab)
    }

    @ViewBuilder
    private var selectedRoutineContent: some View {
        switch selectedTab {
        case .routine:
            routineHero
            RoutinePlanToggle(selection: $selectedRoutinePlanTab)
            selectedRoutinePlanContent
        case .exercises:
            exerciseRoutinePlaceholderTab
        case .tracking:
            routineHero
            trackersTab
        }
    }

    @ViewBuilder
    private var selectedRoutinePlanContent: some View {
        switch selectedRoutinePlanTab {
        case .daily:
            dailyRoutineTab
        case .skinCare:
            if isPremium {
                skinCareRoutineTab
            } else {
                routinePremiumGate(
                    feature: .routineSkinCare,
                    source: "routine-skin-care-tab",
                    eyebrow: "Premium skin care",
                    title: "Unlock the skin care layer",
                    subtitle: "Skin care routines are part of Premium so the AM, PM, and texture-support actions stay connected to your scan and routine history.",
                    symbol: "sparkles",
                    accent: .mint
                )
            }
        case .weekly:
            if isPremium {
                weeklyRoutineTab
            } else {
                routinePremiumGate(
                    feature: .routineWeekly,
                    source: "routine-weekly-tab",
                    eyebrow: "Premium weekly loop",
                    title: "Unlock weekly planning",
                    subtitle: "Weekly reviews, progress photo checks, and routine tune-ups are Premium tools for users actively compounding progress.",
                    symbol: "calendar.badge.clock",
                    accent: .dawn
                )
            }
        case .badges:
            badgesRoutineTab
        }
    }

    private var nutritionEntryCard: some View {
        Button {
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            onOpenNutrition()
        } label: {
            HStack(alignment: .center, spacing: AIscendTheme.Spacing.medium) {
                ZStack {
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    AIscendTheme.Colors.accentPrimary.opacity(0.28),
                                    AIscendTheme.Colors.accentCyan.opacity(0.14)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 64, height: 64)
                        .overlay(
                            RoundedRectangle(cornerRadius: 24, style: .continuous)
                                .stroke(AIscendTheme.Colors.accentGlow.opacity(0.34), lineWidth: 1)
                        )

                    Image(systemName: "fork.knife.circle.fill")
                        .font(.system(size: 25, weight: .semibold))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                }

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                    HStack(spacing: AIscendTheme.Spacing.xSmall) {
                        AIscendBadge(
                            title: "Nutrition OS",
                            symbol: "sparkles",
                            style: .accent
                        )

                        AIscendBadge(
                            title: "AI facial impact",
                            symbol: "face.smiling.inverse",
                            style: .neutral
                        )
                    }

                    Text("Aesthetic nutrition intelligence")
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .multilineTextAlignment(.leading)

                    Text("Calories, macros, sodium, hydration, and recovery mapped to puffiness risk, skin support, and jawline sharpness.")
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                        .multilineTextAlignment(.leading)
                }

                Spacer(minLength: 0)

                Image(systemName: "arrow.up.right")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
            }
            .padding(AIscendTheme.Spacing.large)
            .background(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.extraLarge, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                AIscendTheme.Colors.cardGradientStart.opacity(0.97),
                                AIscendTheme.Colors.accentPrimary.opacity(0.18),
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
            .shadow(color: AIscendTheme.Colors.accentPrimary.opacity(0.14), radius: 26, x: 0, y: 14)
        }
        .buttonStyle(.plain)
    }

    private var jawTrainingEntryCard: some View {
        Button {
            showingJawTraining = true
        } label: {
            HStack(alignment: .center, spacing: AIscendTheme.Spacing.medium) {
                ZStack {
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .fill(RoutineAccent.sky.gradient.opacity(0.24))
                        .frame(width: 64, height: 64)
                        .overlay(
                            RoundedRectangle(cornerRadius: 24, style: .continuous)
                                .stroke(AIscendTheme.Colors.accentGlow.opacity(0.34), lineWidth: 1)
                        )

                    Image(systemName: "waveform.path.ecg")
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                }

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                    HStack(spacing: AIscendTheme.Spacing.xSmall) {
                        AIscendBadge(
                            title: jawTrainingStore.hasCompletedToday ? "Completed today" : "Jaw Training",
                            symbol: jawTrainingStore.hasCompletedToday ? "checkmark.seal.fill" : "sparkles",
                            style: jawTrainingStore.hasCompletedToday ? .success : .accent
                        )

                        AIscendBadge(
                            title: "\(jawTrainingStore.currentStreak)d streak",
                            symbol: "flame.fill",
                            style: .neutral
                        )
                    }

                    Text("Facial posture and tension reset")
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .multilineTextAlignment(.leading)

                    Text("Gentle jaw, neck, and tongue posture routines with safety notes and local completion tracking.")
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                        .multilineTextAlignment(.leading)
                }

                Spacer(minLength: 0)

                Image(systemName: "arrow.up.right")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
            }
            .padding(AIscendTheme.Spacing.large)
            .background(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.extraLarge, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                AIscendTheme.Colors.cardGradientStart.opacity(0.96),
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
            .shadow(color: AIscendTheme.Colors.accentPrimary.opacity(0.12), radius: 24, x: 0, y: 12)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Open Jaw Training")
    }

    private var routineHero: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                    Text(routineHeroEyebrow)
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentGlow)

                    Text(routineHeroTitle)
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)

                    Text(routineHeroDetail)
                        .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                }

                Spacer(minLength: 0)

                VStack(alignment: .trailing, spacing: AIscendTheme.Spacing.xSmall) {
                    Text("LVL \(model.routineLevel)")
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)

                    Text("\(model.routineXP) XP")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                }
            }

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                HStack {
                    Text("XP progress")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)

                    Spacer()

                    Text("\(model.xpIntoCurrentLevel)/\(model.xpRequiredForNextLevel)")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
                }

                RoutineSlateProgressBar(progress: max(model.xpProgress, 0.04))
            }
        }
        .padding(AIscendTheme.Spacing.xLarge)
        .background(
            RoundedRectangle(cornerRadius: 34, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(hex: "111114").opacity(0.96),
                            AIscendTheme.Colors.secondaryBackground.opacity(0.98)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 34, style: .continuous)
                .stroke(AIscendTheme.Colors.accentGlow.opacity(0.18), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.42), radius: 28, x: 0, y: 18)
    }

    private var routineHeroEyebrow: String {
        switch selectedTab {
        case .routine:
            "Today's progress"
        case .exercises:
            "Facial exercise"
        case .tracking:
            selectedTrackerTab.title
        }
    }

    private var routineHeroTitle: String {
        switch selectedTab {
        case .routine:
            "\(model.completedRoutineCount)/\(max(model.totalRoutineCount, 1)) complete"
        case .exercises:
            "Build exercise history"
        case .tracking:
            hydrationHeroTitle
        }
    }

    private var routineHeroDetail: String {
        switch selectedTab {
        case .routine:
            model.nextOpenStep?.detail ?? "Everything is handled. Keep the streak protected and close the day cleanly."
        case .exercises:
            "A guided facial exercise routine space is being staged for jaw, posture, and tension work."
        case .tracking:
            hydrationHeroDetail
        }
    }

    private var routineWeekDates: [Date] {
        let calendar = Calendar.current
        let startOfToday = calendar.startOfDay(for: .now)
        let startOfWeek = calendar.dateInterval(of: .weekOfYear, for: startOfToday)?.start ?? startOfToday

        return (0..<7).compactMap { offset in
            calendar.date(byAdding: .day, value: offset, to: startOfWeek)
        }
    }

    private var routineWeekStrip: some View {
        HStack(spacing: AIscendTheme.Spacing.xSmall) {
            ForEach(routineWeekDates, id: \.self) { date in
                RoutineDayPill(
                    date: date,
                    isToday: Calendar.current.isDateInToday(date)
                )
            }
        }
    }

    private var dailyProgressSubtitle: String {
        if combinedRoutineProgress >= 1 {
            return "Daily routine complete."
        }

        if combinedCompletedRoutineCount == 0 {
            return "Start with one clean action."
        }

        return "\(combinedCompletedRoutineCount)/\(max(combinedRoutineCount, 1)) complete."
    }

    private var weeklyProgressSubtitle: String {
        let summary = routineAnalyticsSnapshot.weeklySummary

        if summary.fullRoutineCompletionDays > 0 {
            return "\(summary.fullRoutineCompletionDays) full routine days logged."
        }

        if summary.totalCompletedRoutineItems > 0 {
            return "\(summary.totalCompletedRoutineItems) routine actions logged."
        }

        return "Build the week one simple action at a time."
    }

    private var skinCareRoutineSections: [SkinCareSimpleSection] {
        var sections = [
            skinCareRoutineSection(
                id: "skincare-am",
                title: "AM Skin Care",
                subtitle: "Morning steps, kept light.",
                frequency: .am,
                symbol: "sun.max.fill",
                accent: .sky,
                fallbackSteps: morningSkinCareFallbackSteps
            ),
            skinCareRoutineSection(
                id: "skincare-pm",
                title: "PM Skin Care",
                subtitle: "Evening reset and recovery.",
                frequency: .pm,
                symbol: "moon.stars.fill",
                accent: .mint,
                fallbackSteps: eveningSkinCareFallbackSteps
            ),
            skinCareRoutineSection(
                id: "skincare-weekly",
                title: "Weekly Skin Care",
                subtitle: "Lower-frequency checks and tune-ups.",
                frequency: .weekly,
                symbol: "calendar.badge.clock",
                accent: .dawn,
                fallbackSteps: weeklySkinCareFallbackSteps
            )
        ]

        if let insightSection = skinCareInsightSection {
            sections.append(insightSection)
        }

        return sections
    }

    private var skinCareRoutineProgress: Double {
        let generatedSteps = skinCareRoutineSections
            .flatMap(\.steps)
            .filter(\.isGenerated)

        guard !generatedSteps.isEmpty else {
            return 0
        }

        let completedSteps = generatedSteps.filter(\.isComplete).count
        return Double(completedSteps) / Double(max(generatedSteps.count, 1))
    }

    private var skinCareProgressSubtitle: String {
        let generatedSteps = skinCareRoutineSections
            .flatMap(\.steps)
            .filter(\.isGenerated)

        guard !generatedSteps.isEmpty else {
            return "Complete a scan to personalise these steps."
        }

        let completedSteps = generatedSteps.filter(\.isComplete).count
        if completedSteps == generatedSteps.count {
            return "Skin care routine complete."
        }

        return "\(completedSteps)/\(generatedSteps.count) skin care steps complete."
    }

    private func skinCareRoutineSection(
        id: String,
        title: String,
        subtitle: String,
        frequency: ScanRoutineTaskFrequency,
        symbol: String,
        accent: RoutineAccent,
        fallbackSteps: [SkinCareSimpleStep]
    ) -> SkinCareSimpleSection {
        let generatedSteps = scanRoutineTaskStore.tasks
            .filter { $0.category.isSkincare && $0.frequency == frequency }
            .sorted(by: skinCareTaskSort)
            .flatMap(skinCareSteps)

        return SkinCareSimpleSection(
            id: id,
            title: title,
            subtitle: subtitle,
            cadence: frequency.title,
            symbol: symbol,
            accent: accent,
            steps: generatedSteps.isEmpty ? fallbackSteps : generatedSteps
        )
    }

    private var skinCareInsightSection: SkinCareSimpleSection? {
        let insightSteps = scanRoutineTaskStore.recommendations
            .filter { $0.category.isSkincare }
            .sorted { lhs, rhs in
                if lhs.priority.sortRank != rhs.priority.sortRank {
                    return lhs.priority.sortRank < rhs.priority.sortRank
                }

                return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
            }
            .map { recommendation in
                SkinCareSimpleStep(
                    id: recommendation.id,
                    title: recommendation.title,
                    detail: recommendation.description,
                    symbol: "sparkles.rectangle.stack.fill",
                    accent: recommendation.category.accent,
                    isComplete: false,
                    sourceTask: nil,
                    sourceStepCount: 1,
                    completionKey: nil
                )
            }

        guard !insightSteps.isEmpty else {
            return nil
        }

        return SkinCareSimpleSection(
            id: "skincare-insights",
            title: "Skin Insights",
            subtitle: "Scan notes to keep the routine calm.",
            cadence: "Insight",
            symbol: "sparkles.rectangle.stack.fill",
            accent: .mint,
            steps: insightSteps
        )
    }

    private func skinCareSteps(from task: ScanGeneratedRoutineTask) -> [SkinCareSimpleStep] {
        let titles = parsedSkinCareStepTitles(from: task)
        return titles.enumerated().map { offset, title in
            let completionKey = skinCareCompletionKey(for: task, stepIndex: offset)
            return SkinCareSimpleStep(
                id: "\(task.id)-step-\(offset)",
                title: title,
                detail: skinCareStepDetail(for: task, stepIndex: offset + 1),
                symbol: skinCareStepSymbol(for: title, frequency: task.frequency),
                accent: skinCareStepAccent(for: title, frequency: task.frequency),
                isComplete: skinCareStepIsComplete(
                    task: task,
                    completionKey: completionKey,
                    sourceStepCount: titles.count
                ),
                sourceTask: task,
                sourceStepCount: titles.count,
                completionKey: completionKey
            )
        }
    }

    private func parsedSkinCareStepTitles(from task: ScanGeneratedRoutineTask) -> [String] {
        let numberedSteps = task.description
            .split(whereSeparator: \.isNewline)
            .compactMap { line -> String? in
                let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
                let stripped = trimmed.replacingOccurrences(
                    of: #"^\d+[\.)]\s*"#,
                    with: "",
                    options: .regularExpression
                )

                guard stripped != trimmed else {
                    return nil
                }

                return stripped.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
            }

        if !numberedSteps.isEmpty {
            return numberedSteps
        }

        let titleSteps = splitCompositeSkinCareSteps(task.title)
        if titleSteps.count > 1 {
            return titleSteps
        }

        let descriptionSteps = splitCompositeSkinCareSteps(task.description)
        if descriptionSteps.count > 1 {
            return descriptionSteps
        }

        return [task.title]
    }

    private func splitCompositeSkinCareSteps(_ text: String) -> [String] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let candidate = trimmed.trimmingCharacters(in: CharacterSet(charactersIn: "."))
        guard
            !candidate.isEmpty,
            !candidate.contains("."),
            candidate.contains(",") || candidate.contains(";")
        else {
            return [trimmed].filter { !$0.isEmpty }
        }

        let separators = CharacterSet(charactersIn: ",;")
        let steps = candidate
            .components(separatedBy: separators)
            .map {
                $0.trimmingCharacters(in: .whitespacesAndNewlines)
                    .replacingOccurrences(
                        of: #"^(and|then)\s+"#,
                        with: "",
                        options: [.regularExpression, .caseInsensitive]
                    )
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            }
            .filter { !$0.isEmpty }

        return steps.isEmpty ? [candidate] : steps
    }

    private func skinCareStepIsComplete(
        task: ScanGeneratedRoutineTask,
        completionKey: String,
        sourceStepCount: Int
    ) -> Bool {
        if completedSkinCareStepIDs().contains(completionKey) {
            return true
        }

        return sourceStepCount == 1 && task.isCompleteForCurrentCadence
    }

    private func skinCareCompletionKey(for task: ScanGeneratedRoutineTask, stepIndex: Int) -> String {
        "\(task.id)|\(skinCareCompletionBucket(for: task))|\(stepIndex)"
    }

    private func skinCareCompletionBucket(for task: ScanGeneratedRoutineTask) -> String {
        switch task.frequency {
        case .am, .pm, .daily:
            return ScanGeneratedRoutineTask.todayKey()
        case .weekly:
            return ScanGeneratedRoutineTask.currentWeekDateKeys().first ?? ScanGeneratedRoutineTask.todayKey()
        case .insight:
            return "insight"
        }
    }

    private func completedSkinCareStepIDs() -> Set<String> {
        Set(
            completedSkinCareStepIDsData
                .split(separator: "\n")
                .map(String.init)
        )
    }

    private func storeCompletedSkinCareStepIDs(_ ids: Set<String>) {
        completedSkinCareStepIDsData = ids.sorted().suffix(300).joined(separator: "\n")
    }

    private func skinCareStepDetail(for task: ScanGeneratedRoutineTask, stepIndex: Int) -> String {
        let cadence: String
        switch task.frequency {
        case .am:
            cadence = "AM"
        case .pm:
            cadence = "PM"
        case .weekly:
            cadence = "Weekly"
        case .daily:
            cadence = "Daily"
        case .insight:
            cadence = "Insight"
        }

        if let trigger = task.triggerValue.nilIfEmpty {
            return "\(cadence) step \(stepIndex). Personalised from \(trigger)."
        }

        return "\(cadence) step \(stepIndex). Personalised from your latest scan."
    }

    private func skinCareTaskSort(_ lhs: ScanGeneratedRoutineTask, _ rhs: ScanGeneratedRoutineTask) -> Bool {
        let lhsRank = skinCareStepSortRank(lhs)
        let rhsRank = skinCareStepSortRank(rhs)
        if lhsRank != rhsRank {
            return lhsRank < rhsRank
        }

        return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
    }

    private func skinCareStepSortRank(_ task: ScanGeneratedRoutineTask) -> Int {
        skinCareStepSortRank(for: "\(task.title) \(task.description)")
    }

    private func skinCareStepSortRank(for text: String) -> Int {
        let normalized = text.lowercased()

        if normalized.contains("cleanser") || normalized.contains("cleanse") {
            return 0
        }

        if normalized.contains("shave prep") {
            return 1
        }

        if normalized.contains("moisturiser") || normalized.contains("moisturizer") {
            return 2
        }

        if normalized.contains("spf") {
            return 3
        }

        if normalized.contains("avoid") {
            return 4
        }

        if normalized.contains("progress skin photo") || normalized.contains("progress photo") {
            return 10
        }

        if normalized.contains("blade replacement") || normalized.contains("shave hygiene") {
            return 11
        }

        if normalized.contains("trigger review") {
            return 12
        }

        if normalized.contains("recovery night") || normalized.contains("barrier recovery") {
            return 13
        }

        return 20
    }

    private func skinCareStepSymbol(for title: String, frequency: ScanRoutineTaskFrequency) -> String {
        let normalized = title.lowercased()

        if normalized.contains("spf") {
            return "sun.max.fill"
        }

        if normalized.contains("cleanser") || normalized.contains("cleanse") {
            return "drop.fill"
        }

        if normalized.contains("moisturiser") || normalized.contains("moisturizer") || normalized.contains("barrier") {
            return "shield.lefthalf.filled"
        }

        if normalized.contains("photo") {
            return "photo.on.rectangle.angled"
        }

        if normalized.contains("shave") || normalized.contains("blade") {
            return "scissors"
        }

        if normalized.contains("avoid") || normalized.contains("trigger") {
            return "exclamationmark.triangle.fill"
        }

        switch frequency {
        case .am:
            return "sun.max.fill"
        case .pm:
            return "moon.stars.fill"
        case .weekly:
            return "calendar.badge.clock"
        case .daily:
            return "checkmark.seal.fill"
        case .insight:
            return "sparkles.rectangle.stack.fill"
        }
    }

    private func skinCareStepAccent(for title: String, frequency: ScanRoutineTaskFrequency) -> RoutineAccent {
        let normalized = title.lowercased()

        if normalized.contains("spf") || normalized.contains("weekly") || normalized.contains("trigger") {
            return .dawn
        }

        if frequency == .am {
            return .sky
        }

        return .mint
    }

    private var morningSkinCareFallbackSteps: [SkinCareSimpleStep] {
        [
            staticSkinCareStep(id: "fallback-am-cleanse", title: "Gentle cleanse", detail: "Reset oil and sleep buildup before the day starts.", symbol: "drop.fill", accent: .sky),
            staticSkinCareStep(id: "fallback-am-moisturise", title: "Moisturiser", detail: "Keep the barrier supported before training or outdoor time.", symbol: "shield.lefthalf.filled", accent: .mint),
            staticSkinCareStep(id: "fallback-am-spf", title: "SPF 30+", detail: "Protect progress from UV exposure and texture drift.", symbol: "sun.max.fill", accent: .dawn)
        ]
    }

    private var eveningSkinCareFallbackSteps: [SkinCareSimpleStep] {
        [
            staticSkinCareStep(id: "fallback-pm-cleanse", title: "Evening cleanse", detail: "Remove sweat, sunscreen, and day buildup.", symbol: "drop.fill", accent: .sky),
            staticSkinCareStep(id: "fallback-pm-repair", title: "Barrier support", detail: "Moisturise and keep the night routine low-irritation.", symbol: "moon.stars.fill", accent: .mint)
        ]
    }

    private var weeklySkinCareFallbackSteps: [SkinCareSimpleStep] {
        [
            staticSkinCareStep(id: "fallback-weekly-review", title: "Progress review", detail: "Check texture, redness, shave irritation, and product reactions once a week.", symbol: "calendar.badge.clock", accent: .dawn),
            staticSkinCareStep(id: "fallback-weekly-recovery", title: "Recovery night", detail: "Keep one night simple if the skin feels dry or irritated.", symbol: "leaf.fill", accent: .mint)
        ]
    }

    private func staticSkinCareStep(
        id: String,
        title: String,
        detail: String,
        symbol: String,
        accent: RoutineAccent
    ) -> SkinCareSimpleStep {
        SkinCareSimpleStep(
            id: id,
            title: title,
            detail: detail,
            symbol: symbol,
            accent: accent,
            isComplete: false,
            sourceTask: nil,
            sourceStepCount: 1,
            completionKey: nil
        )
    }

    private var dailyRoutineTab: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            routineWeekStrip

            RoutineSimpleProgressCard(
                title: "Daily Progress",
                subtitle: dailyProgressSubtitle,
                progress: combinedRoutineProgress,
                percentText: "\(Int((combinedRoutineProgress * 100).rounded()))%",
                accent: .sky
            )

            RoutineSectionJumpBar(
                items: dailyDisplaySections.map(RoutineSectionJumpItem.init(section:)),
                selectedID: selectedDailyDisplaySection?.id
            ) { id in
                selectedDailySectionID = id
            }

            if let section = selectedDailyDisplaySection {
                RoutineDisplaySectionCard(section: section) { step in
                    handleRoutineDisplayStep(step)
                }
            }

            if !isPremium && goalAdaptedDailySections.count > availableDailyRoutineSections.count {
                routinePremiumGate(
                    feature: .dailyRoutineAdvanced,
                    source: "routine-daily-advanced",
                    eyebrow: "Premium daily stack",
                    title: "Unlock the rest of Daily",
                    subtitle: "The first routine block stays free. Premium opens the remaining daily sections, deeper habit structure, and stronger consistency loops.",
                    symbol: "lock.shield.fill",
                    accent: .sky
                )
            }
        }
    }

    private var badgesRoutineTab: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            LevelProgressCard(xpState: gamificationStore.xpState)

            ViewThatFits(in: .horizontal) {
                HStack(spacing: AIscendTheme.Spacing.small) {
                    RoutineSlateMetric(
                        title: "Unlocked",
                        value: "\(gamificationStore.achievements.count)",
                        detail: "Badges earned",
                        accent: .dawn
                    )

                    RoutineSlateMetric(
                        title: "Weekly XP",
                        value: "\(gamificationStore.xpState.weeklyXP)",
                        detail: "This week",
                        accent: .mint
                    )
                }

                VStack(spacing: AIscendTheme.Spacing.small) {
                    RoutineSlateMetric(
                        title: "Unlocked",
                        value: "\(gamificationStore.achievements.count)",
                        detail: "Badges earned",
                        accent: .dawn
                    )

                    RoutineSlateMetric(
                        title: "Weekly XP",
                        value: "\(gamificationStore.xpState.weeklyXP)",
                        detail: "This week",
                        accent: .mint
                    )
                }
            }

            AchievementGrid(items: gamificationStore.achievementDisplayItems)
                .padding(AIscendTheme.Spacing.large)
                .aiscendPanel(.elevated)

            WeeklyRewardCard(xpState: gamificationStore.xpState)
        }
    }

    private var routinePersonalisationSection: some View {
        PersonalisedInsightSection(
            insights: personalisationInsights,
            suggestions: routineSuggestions,
            notificationState: notificationManager.authorizationState,
            onApply: applyRoutineSuggestion,
            onDismiss: dismissRoutineSuggestion,
            onEnableReminders: enableRoutineReminderSuggestion
        )
    }

    private func selectedDisplaySection(
        in sections: [RoutineDisplaySection],
        selectedID: String?
    ) -> RoutineDisplaySection? {
        if let selectedID, let section = sections.first(where: { $0.id == selectedID }) {
            return section
        }

        return sections.first
    }

    private func routineDisplaySection(_ section: RoutineSection) -> RoutineDisplaySection {
        RoutineDisplaySection(
            id: "routine-\(section.id)",
            title: section.title,
            subtitle: section.subtitle,
            cadence: "Daily",
            symbol: section.steps.first?.symbol ?? "checklist",
            accent: section.accent,
            steps: section.steps.map { step in
                RoutineDisplayStep(
                    id: step.id,
                    title: step.title,
                    detail: step.detail,
                    symbol: step.symbol,
                    accent: step.accent,
                    isComplete: step.isComplete,
                    action: .routineStep(step, section)
                )
            }
        )
    }

    private var dietDisplaySection: RoutineDisplaySection {
        RoutineDisplaySection(
            id: "routine-diet",
            title: "Diet",
            subtitle: "Meal logging and facial-impact nutrition live here.",
            cadence: "Tracker",
            symbol: "fork.knife.circle.fill",
            accent: .dawn,
            steps: [
                RoutineDisplayStep(
                    id: "open-nutrition",
                    title: "Open nutrition tracker",
                    detail: "Log meals, calories, hydration context, and skin-support signals.",
                    symbol: "fork.knife.circle.fill",
                    accent: .dawn,
                    isComplete: false,
                    action: .openNutrition
                )
            ]
        )
    }

    private var weeklyReviewDisplaySection: RoutineDisplaySection {
        RoutineDisplaySection(
            id: "weekly-review",
            title: "Review",
            subtitle: "Weekly checks, kept short and confirmable.",
            cadence: "Weekly",
            symbol: "calendar.badge.clock",
            accent: .dawn,
            steps: [
                weeklyDisplayStep(
                    id: "progress-photo-review",
                    title: "Progress photo review",
                    detail: "Compare lighting, angles, and notes once this week.",
                    symbol: "photo.on.rectangle.angled",
                    accent: .sky
                ),
                weeklyDisplayStep(
                    id: "de-puff-reset",
                    title: "De-puff reset",
                    detail: "Pick one lower-sodium, higher-potassium day if the week ran heavy.",
                    symbol: "leaf.fill",
                    accent: .mint
                ),
                weeklyDisplayStep(
                    id: "routine-tune-up",
                    title: "Routine tune-up",
                    detail: "Adjust your anchors around what actually happened this week.",
                    symbol: "slider.horizontal.3",
                    accent: .dawn
                )
            ]
        )
    }

    private func weeklyDisplayStep(
        id: String,
        title: String,
        detail: String,
        symbol: String,
        accent: RoutineAccent
    ) -> RoutineDisplayStep {
        let completionKey = weeklyCompletionKey(for: id)
        return RoutineDisplayStep(
            id: completionKey,
            title: title,
            detail: detail,
            symbol: symbol,
            accent: accent,
            isComplete: completedWeeklyRoutineStepIDs().contains(completionKey),
            action: .weeklyStatic(completionKey)
        )
    }

    private func scanGeneratedDisplaySections(
        allowedFrequencies: Set<ScanRoutineTaskFrequency>,
        includesSkincare: Bool
    ) -> [RoutineDisplaySection] {
        scanRoutineTaskStore.groupedSections
            .filter { allowedFrequencies.contains($0.frequency) }
            .flatMap { section in
                section.categoryGroups.compactMap { group -> RoutineDisplaySection? in
                    guard includesSkincare || !group.category.isSkincare else {
                        return nil
                    }

                    let tasks = group.tasks
                    guard !tasks.isEmpty else {
                        return nil
                    }

                    return RoutineDisplaySection(
                        id: "scan-\(section.frequency.rawValue)-\(group.categoryKey)",
                        title: group.title,
                        subtitle: "\(section.frequency.title) actions from your latest scan.",
                        cadence: section.frequency.title,
                        symbol: group.icon,
                        accent: group.accent,
                        steps: tasks.map { task in
                            RoutineDisplayStep(
                                id: task.id,
                                title: task.title,
                                detail: task.description,
                                symbol: task.symbol,
                                accent: task.accent,
                                isComplete: task.isCompleteForCurrentCadence,
                                action: .scanTask(task)
                            )
                        }
                    )
                }
            }
    }

    private func handleRoutineDisplayStep(_ step: RoutineDisplayStep) {
        switch step.action {
        case .routineStep(let routineStep, let section):
            toggleRoutineStep(routineStep, section: section)
        case .scanTask(let task):
            toggleScanGeneratedTask(task)
        case .weeklyStatic(let completionKey):
            toggleWeeklyRoutineStep(completionKey)
        case .openNutrition:
            AIscendHaptics.selection()
            onOpenNutrition()
        }
    }

    private func weeklyCompletionKey(for id: String) -> String {
        let weekKey = ScanGeneratedRoutineTask.currentWeekDateKeys().first ?? ScanGeneratedRoutineTask.todayKey()
        return "\(weekKey)|\(id)"
    }

    private func completedWeeklyRoutineStepIDs() -> Set<String> {
        Set(
            completedWeeklyRoutineStepIDsData
                .split(separator: "\n")
                .map(String.init)
        )
    }

    private func storeCompletedWeeklyRoutineStepIDs(_ ids: Set<String>) {
        completedWeeklyRoutineStepIDsData = ids.sorted().suffix(300).joined(separator: "\n")
    }

    private func toggleWeeklyRoutineStep(_ completionKey: String) {
        var completedIDs = completedWeeklyRoutineStepIDs()
        let wasComplete = completedIDs.contains(completionKey)

        if wasComplete {
            completedIDs.remove(completionKey)
            AIscendHaptics.selection()
            playRoutineSound(.undo)
        } else {
            completedIDs.insert(completionKey)
            playRoutineCompletionFeedback(accent: .sky)
        }

        storeCompletedWeeklyRoutineStepIDs(completedIDs)
    }

    private func routinePremiumBreakdownCard(_ section: RoutineSection) -> some View {
        DashboardGlassCard(tone: .standard) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                    AIscendIconOrb(symbol: section.steps.first?.symbol ?? "checklist", accent: section.accent, size: 44)

                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                        AIscendBadge(title: "\(section.steps.filter(\.isComplete).count)/\(max(section.steps.count, 1)) complete", symbol: "checkmark.seal.fill", style: .neutral)

                        Text(section.title)
                            .aiscendTextStyle(.cardTitle)

                        Text(section.subtitle)
                            .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer(minLength: 0)
                }

                RoutineSlateProgressBar(progress: sectionProgress(section))

                VStack(spacing: AIscendTheme.Spacing.small) {
                    ForEach(section.steps) { step in
                        let category = RoutineAnalyticsEngine.category(for: step, section: section)

                        PremiumRoutineCard(
                            step: step,
                            category: category,
                            difficulty: adaptiveDifficulty(for: step, section: section),
                            estimatedMinutes: RoutineDurationEstimator.estimatedDuration(for: step.id, category: category),
                            xpReward: XPSystem.baseXP(forRoutineItemID: step.id)
                        ) {
                            toggleRoutineStep(step, section: section)
                        }
                    }
                }
            }
        }
    }

    private var routineAnalyticsEntryCard: some View {
        Button {
            AIscendHaptics.mediumImpact()
            playRoutineSound(.selection)
            showingRoutineAnalytics = true
        } label: {
            HStack(alignment: .center, spacing: AIscendTheme.Spacing.medium) {
                RoutineProgressRing(
                    progress: routineAnalyticsSnapshot.weeklySummary.completionRate,
                    valueText: "\(Int((routineAnalyticsSnapshot.weeklySummary.completionRate * 100).rounded()))%",
                    label: "week",
                    size: 72,
                    lineWidth: 8
                )

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                    HStack(spacing: AIscendTheme.Spacing.xSmall) {
                        AIscendBadge(title: "Analytics", symbol: "chart.xyaxis.line", style: .accent)
                        AIscendBadge(
                            title: routineAnalyticsSnapshot.hasEnoughData ? "Live" : "Unlocking",
                            symbol: routineAnalyticsSnapshot.hasEnoughData ? "sparkles" : "lock.open.fill",
                            style: .neutral
                        )
                    }

                    Text("Weekly routine intelligence")
                        .font(.system(size: 21, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .multilineTextAlignment(.leading)

                    Text(routineAnalyticsSnapshot.insightText)
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                        .multilineTextAlignment(.leading)
                }

                Spacer(minLength: 0)

                Image(systemName: "arrow.up.right")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
            }
            .padding(AIscendTheme.Spacing.large)
            .background(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.extraLarge, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                AIscendTheme.Colors.cardGradientStart.opacity(0.97),
                                AIscendTheme.Colors.accentPrimary.opacity(0.18),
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
            .shadow(color: AIscendTheme.Colors.accentPrimary.opacity(0.12), radius: 22, x: 0, y: 12)
        }
        .buttonStyle(.plain)
    }

    private var glowUpRoutineEntryCard: some View {
        Button {
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            onOpenGlowUpRoutine()
        } label: {
            HStack(alignment: .center, spacing: AIscendTheme.Spacing.medium) {
                AIscendIconOrb(symbol: "scope", accent: .sky, size: 56)

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                    HStack(spacing: AIscendTheme.Spacing.xSmall) {
                        AIscendBadge(title: "Glow-Up", symbol: "sparkles", style: .accent)
                        AIscendBadge(
                            title: isPremium ? "Saved plan" : "Premium",
                            symbol: isPremium ? "tray.full.fill" : "lock.fill",
                            style: .neutral
                        )
                    }

                    Text(isPremium ? "Open Glow-Up routine" : "Unlock Glow-Up routine")
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .multilineTextAlignment(.leading)

                    Text(isPremium ? "Load your saved personalised scan-generated plan, then swipe through haircut, brows, jaw, lips, side profile, skin, and general actions." : "Premium opens the saved scan-generated plan and turns scan insights into action.")
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                        .multilineTextAlignment(.leading)
                }

                Spacer(minLength: 0)

                Image(systemName: "arrow.up.right")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
            }
            .padding(AIscendTheme.Spacing.large)
            .background(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.extraLarge, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                AIscendTheme.Colors.cardGradientStart.opacity(0.98),
                                AIscendTheme.Colors.accentDeep.opacity(0.30),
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
            .shadow(color: AIscendTheme.Colors.accentPrimary.opacity(0.14), radius: 26, x: 0, y: 14)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Open Glow-Up routine")
    }

    private func routinePremiumGate(
        feature: AIScendPremiumFeature,
        source: String,
        eyebrow: String,
        title: String,
        subtitle: String,
        symbol: String,
        accent: RoutineAccent
    ) -> some View {
        Button {
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
            onRequestPremiumFeature(feature, source)
        } label: {
            HStack(alignment: .center, spacing: AIscendTheme.Spacing.medium) {
                AIscendIconOrb(symbol: symbol, accent: accent, size: 56)

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                    AIscendBadge(title: eyebrow, symbol: "lock.fill", style: .accent)

                    Text(title)
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .multilineTextAlignment(.leading)

                    Text(subtitle)
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                        .multilineTextAlignment(.leading)
                }

                Spacer(minLength: 0)

                Image(systemName: "arrow.up.right")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.accentGlow)
            }
            .padding(AIscendTheme.Spacing.large)
            .background(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.extraLarge, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                AIscendTheme.Colors.cardGradientStart.opacity(0.98),
                                AIscendTheme.Colors.accentDeep.opacity(0.32),
                                AIscendTheme.Colors.cardGradientEnd.opacity(0.98)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.extraLarge, style: .continuous)
                    .stroke(AIscendTheme.Colors.accentGlow.opacity(0.26), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private var skinCareRoutineTab: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            routineWeekStrip

            RoutineSimpleProgressCard(
                title: "Skin Care Progress",
                subtitle: skinCareProgressSubtitle,
                progress: skinCareRoutineProgress,
                percentText: "\(Int((skinCareRoutineProgress * 100).rounded()))%",
                accent: .mint
            )

            ForEach(skinCareRoutineSections) { section in
                SkinCareSimpleBreakdownCard(section: section) { step in
                    toggleSkinCareStep(step, section: section)
                }
            }
        }
    }

    private var weeklyRoutineTab: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            routineWeekStrip

            RoutineSimpleProgressCard(
                title: "Weekly Progress",
                subtitle: weeklyProgressSubtitle,
                progress: routineAnalyticsSnapshot.weeklySummary.completionRate,
                percentText: "\(Int((routineAnalyticsSnapshot.weeklySummary.completionRate * 100).rounded()))%",
                accent: .dawn
            )

            RoutineSectionJumpBar(
                items: weeklyNavigationItems,
                selectedID: selectedWeeklySectionID ?? weeklyNavigationItems.first?.id
            ) { id in
                selectedWeeklySectionID = id
            }

            switch selectedWeeklySectionID ?? weeklyNavigationItems.first?.id {
            case .some("weekly-analytics"):
                RoutineConsistencyGraph(days: routineAnalyticsSnapshot.daySummaries)
                RoutineCompletionHeatmap(days: routineAnalyticsSnapshot.daySummaries)
                weeklyHabitInsightStack
                HabitCategoryBreakdownView(stats: routineAnalyticsSnapshot.categoryStats)
            case .some("weekly-actions"):
                Button(action: onOpenCheckIn) {
                    AIscendButtonLabel(
                        title: dailyCheckInStore.hasCheckedInToday ? "Review Daily Check-In" : "Complete Daily Check-In",
                        leadingSymbol: "calendar.badge.checkmark"
                    )
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))

                Button(action: onRefine) {
                    AIscendButtonLabel(title: "Refine Plan", leadingSymbol: "slider.horizontal.3")
                }
                .buttonStyle(AIscendButtonStyle(variant: .secondary))
            default:
                if let section = selectedWeeklyDisplaySection {
                    RoutineDisplaySectionCard(section: section) { step in
                        handleRoutineDisplayStep(step)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var weeklyHabitInsightStack: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            if let best = routineAnalyticsSnapshot.weeklySummary.bestHabit {
                HabitInsightCard(
                    title: "\(best.title) is your strongest lane",
                    detail: "Keep this setup stable. It is the clearest consistency signal in this week's routine.",
                    category: best,
                    accent: .mint
                )
            }

            if let weakest = routineAnalyticsSnapshot.weeklySummary.weakestArea {
                HabitInsightCard(
                    title: "\(weakest.title) needs less friction",
                    detail: "Try an earlier time, shorter version, or reminder before you change the whole routine.",
                    category: weakest,
                    accent: .sky
                )
            }
        }
    }

    private var leaderboardComingSoonTab: some View {
        RoutineComingSoonCard(
            eyebrow: "Leaderboard",
            title: "Build consistency history",
            subtitle: "Complete routines and check-ins to unlock rank, streak context, and consistency comparisons from real activity.",
            symbol: "trophy.fill",
            accent: .dawn
        )
    }

    private var exerciseRoutinePlaceholderTab: some View {
        RoutineComingSoonCard(
            eyebrow: "Exercise tracking",
            title: "Log exercises to unlock tracking",
            subtitle: "Start recording completed sessions to build adherence, recovery, and progression history.",
            symbol: "figure.mind.and.body",
            accent: .mint
        )
    }

    private var planTab: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            AIscendEditorialHeroCard(
                eyebrow: "Plan",
                title: "What today is built around",
                subtitle: "Keep the planning layer brief so it guides the day instead of replacing action.",
                accent: .sky
            ) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: AIscendTheme.Spacing.small) {
                        AIscendStatChip(title: "Focus", value: model.profile.focusTrack.title, symbol: model.profile.focusTrack.symbol, accent: .sky)
                        AIscendStatChip(title: "Wake", value: model.profile.wakeLabel, symbol: "alarm.fill", accent: .dawn)
                        AIscendStatChip(title: "XP title", value: gamificationStore.currentLevel.title, symbol: "sparkles.rectangle.stack", accent: .mint)
                    }

                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                        AIscendStatChip(title: "Focus", value: model.profile.focusTrack.title, symbol: model.profile.focusTrack.symbol, accent: .sky)
                        AIscendStatChip(title: "Wake", value: model.profile.wakeLabel, symbol: "alarm.fill", accent: .dawn)
                        AIscendStatChip(title: "XP title", value: gamificationStore.currentLevel.title, symbol: "sparkles.rectangle.stack", accent: .mint)
                    }
                }
            }

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                AIscendSectionHeader(
                    eyebrow: "Intent",
                    title: "Main directive",
                    subtitle: model.profile.intention
                )
            }
            .padding(AIscendTheme.Spacing.large)
            .aiscendPanel(.elevated)

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                AIscendSectionHeader(
                    eyebrow: "Anchors",
                    title: "Stability drivers",
                    subtitle: "These are the behaviors supporting the day when motivation is inconsistent."
                )

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: AIscendTheme.Spacing.small) {
                    ForEach(model.profile.anchors, id: \.self) { anchor in
                        AIscendCapsule(title: anchor.title, symbol: anchor.symbol, isActive: true)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, AIscendTheme.Spacing.xSmall)
                    }
                }
            }
            .padding(AIscendTheme.Spacing.large)
            .aiscendPanel(.standard)

            VStack(spacing: AIscendTheme.Spacing.small) {
                Button(action: onOpenCheckIn) {
                    AIscendButtonLabel(
                        title: dailyCheckInStore.hasCheckedInToday ? "Review Daily Check-In" : "Complete Daily Check-In",
                        leadingSymbol: "calendar.badge.checkmark"
                    )
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))

                Button(action: onOpenConsistency) {
                    AIscendButtonLabel(title: "Open Streaks", leadingSymbol: "flame.fill")
                }
                .buttonStyle(AIscendButtonStyle(variant: .secondary))

                Button(action: onRefine) {
                    AIscendButtonLabel(title: "Refine Plan", leadingSymbol: "slider.horizontal.3")
                }
                .buttonStyle(AIscendButtonStyle(variant: .ghost))
            }
        }
    }

    private var trackersTab: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            NavigationLink {
                ProtocolTrackerRootView(
                    authenticatedUserID: authenticatedUserID,
                    userDisplayName: model.profile.displayName,
                    notificationManager: notificationManager
                )
                    .onAppear {
                        isProtocolTrackerPresented = true
                    }
                    .onDisappear {
                        isProtocolTrackerPresented = false
                    }
            } label: {
                ProtocolTrackerEntryCard()
            }
            .buttonStyle(.plain)

            RoutineTrackerToggle(selection: $selectedTrackerTab)

            ViewThatFits(in: .horizontal) {
                HStack(spacing: AIscendTheme.Spacing.small) {
                    RoutineSlateMetric(
                        title: "Water",
                        value: HydrationTrackingEngine.formatWater(hydrationWaterSummary.totalWaterMl, prefersCompact: true),
                        detail: "Target \(HydrationTrackingEngine.formatWater(hydrationWaterSummary.targetWaterMl, prefersCompact: true))",
                        accent: .mint
                    )

                    RoutineSlateMetric(
                        title: "Balance",
                        value: hydrationElectrolyteSummary.balanceState.title,
                        detail: hydrationBalanceMetricDetail,
                        accent: .dawn
                    )
                }

                VStack(spacing: AIscendTheme.Spacing.small) {
                    RoutineSlateMetric(
                        title: "Water",
                        value: HydrationTrackingEngine.formatWater(hydrationWaterSummary.totalWaterMl, prefersCompact: true),
                        detail: "Target \(HydrationTrackingEngine.formatWater(hydrationWaterSummary.targetWaterMl, prefersCompact: true))",
                        accent: .mint
                    )

                    RoutineSlateMetric(
                        title: "Balance",
                        value: hydrationElectrolyteSummary.balanceState.title,
                        detail: hydrationBalanceMetricDetail,
                        accent: .dawn
                    )
                }
            }

            switch selectedTrackerTab {
            case .hydration:
                hydrationTrackerCard
            case .electrolytes:
                electrolyteTrackerCard
            case .calories:
                caloriesComingSoonCard
            }
        }
    }

    private var hydrationTrackerCard: some View {
        HydrationTrackingView(
            store: hydrationStore,
            electrolyteStore: electrolyteStore,
            onOpenChat: onOpenHydrationChat
        )
    }

    private var electrolyteTrackerCard: some View {
        ElectrolyteTrackingView(
            store: electrolyteStore,
            waterIntakeMl: hydrationDrinkSummary.hydrationCreditMl,
            drinkSummary: hydrationDrinkSummary,
            onOpenChat: onOpenHydrationChat
        )
    }

    private var caloriesComingSoonCard: some View {
        RoutineComingSoonCard(
            eyebrow: "Calories",
            title: "Log meals to unlock calories",
            subtitle: "Upload or capture meals to build nutrition history from real food entries.",
            symbol: "fork.knife.circle.fill",
            accent: .dawn
        )
    }

    private var electrolyteProgress: Double {
        switch hydrationElectrolyteSummary.balanceState {
        case .balanced:
            1
        case .moderate:
            0.66
        case .low, .lowSodiumHighWater, .highSodiumLowPotassium:
            0.38
        case .unknown:
            0.08
        }
    }

    private var electrolyteQuickActions: [RoutineTrackerAction] {
        Array(electrolyteStore.presets.prefix(2)).enumerated().map { index, preset in
            RoutineTrackerAction(
                id: "electrolyte-\(preset.id)",
                title: "Add \(preset.title)",
                symbol: preset.iconName,
                variant: index == 0 ? .primary : .secondary,
                action: { electrolyteStore.addPreset(preset) }
            )
        }
    }

    private var calorieProgressLabel: String {
        let remaining = model.trackerState.calorieGoal - model.trackerState.caloriesLogged
        return remaining >= 0 ? "\(remaining) kcal remaining" : "\(abs(remaining)) kcal above target"
    }

    private var calorieStatusLabel: String {
        if model.trackerState.caloriesLogged == 0 {
            return "Not started"
        }

        return model.trackerState.caloriesLogged > model.trackerState.calorieGoal ? "Above target" : "On track"
    }

    private func trackerProgress(_ value: Int, goal: Int) -> Double {
        guard goal > 0 else {
            return 0
        }

        return min(max(Double(value) / Double(goal), 0), 1)
    }

    private func scanGeneratedRoutineGroupedSections(
        allowedFrequencies: Set<ScanRoutineTaskFrequency>? = nil,
        allowedCategoryKeys: Set<String>? = nil
    ) -> some View {
        let sections = scanRoutineTaskStore.groupedSections.compactMap { section in
            filteredScanGeneratedSection(
                section,
                allowedFrequencies: allowedFrequencies,
                allowedCategoryKeys: allowedCategoryKeys
            )
        }

        return VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            if sections.isEmpty {
                scanGeneratedEmptyState
            } else {
                ForEach(sections) { section in
                    scanGeneratedMainSection(section)
                }
            }
        }
    }

    private func filteredScanGeneratedSection(
        _ section: ScanGeneratedRoutineMainSection,
        allowedFrequencies: Set<ScanRoutineTaskFrequency>?,
        allowedCategoryKeys: Set<String>?
    ) -> ScanGeneratedRoutineMainSection? {
        if let allowedFrequencies, !allowedFrequencies.contains(section.frequency) {
            return nil
        }

        let categoryGroups = section.categoryGroups.filter { group in
            guard let allowedCategoryKeys else {
                return true
            }

            return allowedCategoryKeys.contains(group.categoryKey)
        }

        guard !categoryGroups.isEmpty else {
            return nil
        }

        return ScanGeneratedRoutineMainSection(
            id: section.id,
            title: section.title,
            subtitle: section.subtitle,
            frequency: section.frequency,
            categoryGroups: categoryGroups
        )
    }

    private func scanGeneratedMainSection(_ section: ScanGeneratedRoutineMainSection) -> some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            scanGeneratedSectionHeader(
                title: section.title,
                subtitle: section.subtitle,
                symbol: scanGeneratedSymbol(for: section.frequency),
                accent: scanGeneratedAccent(for: section.frequency)
            )

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                ForEach(section.categoryGroups) { group in
                    scanGeneratedCategoryGroup(group)
                }
            }
        }
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel(.elevated)
    }

    private func scanGeneratedCategoryGroup(_ group: ScanGeneratedRoutineCategoryGroup) -> some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(spacing: AIscendTheme.Spacing.small) {
                Image(systemName: group.icon)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(group.accent.tint)
                    .frame(width: 24, height: 24)
                    .background(
                        Circle()
                            .fill(group.accent.tint.opacity(0.14))
                    )

                Text(group.title)
                    .aiscendTextStyle(.cardTitle)
            }

            VStack(spacing: AIscendTheme.Spacing.small) {
                ForEach(group.tasks) { task in
                    ScanGeneratedRoutineCard(task: task) {
                        toggleScanGeneratedTask(task)
                    }
                }

                ForEach(group.recommendations) { recommendation in
                    ScanGeneratedRecommendationCard(recommendation: recommendation)
                }
            }
        }
    }

    private func scanGeneratedSymbol(for frequency: ScanRoutineTaskFrequency) -> String {
        switch frequency {
        case .am:
            "sun.max.fill"
        case .pm:
            "moon.stars.fill"
        case .daily:
            "calendar.badge.checkmark"
        case .weekly:
            "calendar.badge.clock"
        case .insight:
            "sparkles.rectangle.stack.fill"
        }
    }

    private func scanGeneratedAccent(for frequency: ScanRoutineTaskFrequency) -> RoutineAccent {
        switch frequency {
        case .am, .pm, .daily:
            .mint
        case .weekly:
            .dawn
        case .insight:
            .sky
        }
    }

    private func scanGeneratedSectionHeader(
        title: String,
        subtitle: String,
        symbol: String,
        accent: RoutineAccent
    ) -> some View {
        HStack(alignment: .center, spacing: AIscendTheme.Spacing.medium) {
            AIscendIconOrb(symbol: symbol, accent: accent, size: 42)

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                Text(title)
                    .aiscendTextStyle(.cardTitle)

                Text(subtitle)
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var scanGeneratedEmptyState: some View {
        Text("Complete a scan to generate your personalised routine.")
            .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(AIscendTheme.Spacing.medium)
            .background(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                    .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.42))
            )
            .overlay(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                    .stroke(AIscendTheme.Colors.accentGlow.opacity(0.16), lineWidth: 1)
            )
    }

    private func toggleSkinCareStep(_ step: SkinCareSimpleStep, section: SkinCareSimpleSection) {
        guard let task = step.sourceTask, let completionKey = step.completionKey else {
            return
        }

        let wasComplete = step.isComplete
        var completedIDs = completedSkinCareStepIDs()
        if wasComplete {
            completedIDs.remove(completionKey)
        } else {
            completedIDs.insert(completionKey)
        }
        storeCompletedSkinCareStepIDs(completedIDs)

        let routineStep = RoutineStep(
            id: step.id,
            title: step.title,
            detail: step.detail,
            symbol: step.symbol,
            accent: step.accent,
            isComplete: !wasComplete
        )
        let routineSection = RoutineSection(
            id: section.id,
            title: section.title,
            subtitle: section.subtitle,
            accent: section.accent,
            steps: section.steps.map {
                RoutineStep(
                    id: $0.id,
                    title: $0.title,
                    detail: $0.detail,
                    symbol: $0.symbol,
                    accent: $0.accent,
                    isComplete: $0.id == step.id ? !wasComplete : $0.isComplete
                )
            }
        )

        if !wasComplete {
            routineIntelligenceStore.recordCompletion(step: routineStep, section: routineSection)
            gamificationStore.completeRoutineItem(
                stepID: step.id,
                title: step.title,
                completedCount: combinedCompletedRoutineCount,
                totalCount: combinedRoutineCount,
                streakSnapshot: dailyCheckInStore.snapshot
            )
            playRoutineCompletionFeedback(accent: step.accent)
        } else {
            routineIntelligenceStore.recordSkippedOrRemoved(step: routineStep, section: routineSection)
            AIscendHaptics.selection()
            playRoutineSound(.undo)
        }

        syncSkinCareSourceTask(task, from: section, completedIDs: completedIDs)
        badgeManager.recordRoutineProgress(
            progress: combinedRoutineProgress,
            streak: dailyCheckInStore.snapshot.currentStreak
        )
        NotificationCenter.default.post(name: .aiscendRoutineStateChanged, object: nil)
    }

    private func syncSkinCareSourceTask(
        _ task: ScanGeneratedRoutineTask,
        from section: SkinCareSimpleSection,
        completedIDs: Set<String>
    ) {
        let sourceStepKeys = section.steps
            .filter { $0.sourceTask?.id == task.id }
            .compactMap(\.completionKey)
        let shouldCompleteTask = !sourceStepKeys.isEmpty && sourceStepKeys.allSatisfy { completedIDs.contains($0) }

        guard shouldCompleteTask != task.isCompleteForCurrentCadence else {
            return
        }

        Task {
            _ = await scanRoutineTaskStore.toggleCompletion(task)
        }
    }

    private func toggleScanGeneratedTask(_ task: ScanGeneratedRoutineTask) {
        let wasComplete = task.isCompleteForCurrentCadence

        Task {
            let updatedTask = await scanRoutineTaskStore.toggleCompletion(task)
            let step = updatedTask.routineStep
            let section = RoutineSection(
                id: "scan-generated-\(updatedTask.category.rawValue)",
                title: updatedTask.category.title,
                subtitle: "Generated from scan",
                accent: updatedTask.accent,
                steps: [step]
            )

            if !wasComplete {
                routineIntelligenceStore.recordCompletion(step: step, section: section)
                gamificationStore.completeRoutineItem(
                    stepID: updatedTask.id,
                    title: updatedTask.title,
                    completedCount: combinedCompletedRoutineCount,
                    totalCount: combinedRoutineCount,
                    streakSnapshot: dailyCheckInStore.snapshot
                )
                playRoutineCompletionFeedback(accent: updatedTask.accent)
            } else {
                routineIntelligenceStore.recordSkippedOrRemoved(step: step, section: section)
                AIscendHaptics.selection()
                playRoutineSound(.undo)
            }

            badgeManager.recordRoutineProgress(
                progress: combinedRoutineProgress,
                streak: dailyCheckInStore.snapshot.currentStreak
            )
            NotificationCenter.default.post(name: .aiscendRoutineStateChanged, object: nil)
        }
    }

    private var combinedCompletedRoutineCount: Int {
        model.completedRoutineCount
        + generatedNonSkinCareTasks.filter(\.isCompleteForCurrentCadence).count
        + generatedSkinCareSteps.filter(\.isComplete).count
    }

    private var combinedRoutineCount: Int {
        model.totalRoutineCount + generatedNonSkinCareTasks.count + generatedSkinCareSteps.count
    }

    private var generatedNonSkinCareTasks: [ScanGeneratedRoutineTask] {
        scanRoutineTaskStore.tasks.filter { !$0.category.isSkincare }
    }

    private var generatedSkinCareSteps: [SkinCareSimpleStep] {
        skinCareRoutineSections
            .flatMap(\.steps)
            .filter(\.isGenerated)
    }

    private var combinedRoutineProgress: Double {
        guard combinedRoutineCount > 0 else {
            return 0
        }

        return Double(combinedCompletedRoutineCount) / Double(combinedRoutineCount)
    }

    private func sectionProgress(_ section: RoutineSection) -> Double {
        guard !section.steps.isEmpty else {
            return 0
        }

        return Double(section.steps.filter(\.isComplete).count) / Double(section.steps.count)
    }

    private func goalAdaptationScore(for section: RoutineSection) -> Int {
        section.steps.reduce(0) { score, step in
            let category = RoutineAnalyticsEngine.category(for: step, section: section)
            return score + (activeRoutineGoals.contains(category.goal) ? 1 : 0)
        }
    }

    private func adaptiveDifficulty(for step: RoutineStep, section: RoutineSection) -> RoutineDifficultyLevel {
        let category = RoutineAnalyticsEngine.category(for: step, section: section)
        let base = RoutineDifficultyLevel.inferred(stepID: step.id, category: category)

        if let stat = routineAnalyticsSnapshot.categoryStats.first(where: { $0.category == category }),
           stat.expected >= 2 {
            if stat.completionRate < 0.45 {
                return .beginner
            }

            if stat.completionRate >= 0.78 {
                return .advanced
            }
        }

        if activeRoutineGoals.contains(category.goal), base == .beginner {
            return .standard
        }

        return base
    }

    private func playRoutineSound(_ sound: AIscendRoutineFeedbackSound) {
        sound.play(enabled: routineIntelligenceStore.isSoundFeedbackEnabled)
    }

    private func playRoutineCompletionFeedback(accent: RoutineAccent) {
        AIscendHaptics.success()
        playRoutineSound(.completion)
        showRoutineCompletionConfetti(accent: accent)
    }

    private func showRoutineCompletionConfetti(accent: RoutineAccent) {
        guard !reduceMotion else {
            return
        }

        let event = RoutineCompletionConfettiEvent(accent: accent)
        withAnimation(.easeOut(duration: 0.12)) {
            routineConfettiEvent = event
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
            guard routineConfettiEvent?.id == event.id else {
                return
            }

            withAnimation(.easeOut(duration: 0.2)) {
                routineConfettiEvent = nil
            }
        }
    }

    private func routineChecklistRow(_ step: RoutineStep, section: RoutineSection) -> some View {
        let category = RoutineAnalyticsEngine.category(for: step, section: section)

        return PremiumRoutineCard(
            step: step,
            category: category,
            difficulty: adaptiveDifficulty(for: step, section: section),
            estimatedMinutes: RoutineDurationEstimator.estimatedDuration(for: step.id, category: category),
            xpReward: XPSystem.baseXP(forRoutineItemID: step.id)
        ) {
            toggleRoutineStep(step, section: section)
        }
    }

    private func toggleRoutineStep(_ step: RoutineStep, section: RoutineSection) {
        let wasComplete = step.isComplete
        withAnimation(AIscendTheme.Motion.reveal) {
            model.toggleStep(step.id)
        }

        if !wasComplete {
            routineIntelligenceStore.recordCompletion(step: step, section: section)
            gamificationStore.completeRoutineItem(
                stepID: step.id,
                title: step.title,
                completedCount: combinedCompletedRoutineCount,
                totalCount: combinedRoutineCount,
                streakSnapshot: dailyCheckInStore.snapshot
            )
            playRoutineCompletionFeedback(accent: step.accent)
        } else {
            routineIntelligenceStore.recordSkippedOrRemoved(step: step, section: section)
            AIscendHaptics.selection()
            playRoutineSound(.undo)
        }

        badgeManager.recordRoutineProgress(
            progress: combinedRoutineProgress,
            streak: dailyCheckInStore.snapshot.currentStreak
        )
        NotificationCenter.default.post(name: .aiscendRoutineStateChanged, object: nil)
    }

    private func applyRoutineSuggestion(_ suggestion: RoutineSuggestion) {
        routineIntelligenceStore.applySuggestion(suggestion)
        AIscendHaptics.success()
        playRoutineSound(.apply)
    }

    private func dismissRoutineSuggestion(_ suggestion: RoutineSuggestion) {
        routineIntelligenceStore.dismissSuggestion(suggestion)
        AIscendHaptics.selection()
        playRoutineSound(.selection)
    }

    private func enableRoutineReminderSuggestion(_ suggestion: RoutineSuggestion) {
        Task {
            let schedule = smartRoutineReminderSchedule(for: suggestion)
            await notificationManager.setRoutineReminderSchedule(
                hour: schedule.hour,
                minute: schedule.minute,
                title: schedule.title,
                body: schedule.body
            )

            routineIntelligenceStore.applySuggestion(suggestion)
            AIscendHaptics.success()
            playRoutineSound(.apply)
        }
    }

    private func smartRoutineReminderSchedule(
        for suggestion: RoutineSuggestion
    ) -> (hour: Int, minute: Int, title: String, body: String) {
        let time: (hour: Int, minute: Int)
        switch suggestion.recommendedWindow ?? .morning {
        case .morning:
            time = (8, 15)
        case .midday:
            time = (12, 10)
        case .evening:
            time = (18, 0)
        case .night:
            time = (21, 0)
        case .unknown:
            time = (9, 15)
        }

        let categoryTitle = suggestion.category?.title ?? "Routine"
        let title = "\(categoryTitle) reminder"
        let body: String
        if let category = suggestion.category {
            body = "\(category.title) has been the routine lane to protect this week. Open AIScend and make the next version lighter."
        } else {
            body = "Open AIScend for a quick routine nudge shaped around your recent completion rhythm."
        }

        return (time.hour, time.minute, title, body)
    }

    private func routineCareRow(title: String, detail: String, symbol: String, accent: RoutineAccent) -> some View {
        HStack(spacing: AIscendTheme.Spacing.medium) {
            AIscendIconOrb(symbol: symbol, accent: accent, size: 38)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)

                Text(detail)
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    .lineLimit(2)
            }

            Spacer(minLength: 0)
        }
        .padding(AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.72))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(accent.tint.opacity(0.18), lineWidth: 1)
        )
    }

    private func xpRewardLabel(for stepID: String) -> Int {
        switch stepID {
        case "mission", "pace":
            12
        case "deep-work", "noise-down":
            18
        case "primary-anchor", "secondary-anchor":
            14
        default:
            10
        }
    }

    private func openHydrationTrackerIfRequested(_ request: Int) {
        guard request > 0 else {
            return
        }

        withAnimation(AIscendTheme.Motion.reveal) {
            selectedTab = .tracking
            selectedTrackerTab = .hydration
        }
    }

    private var activeGamificationPopup: RoutineGamificationPopup? {
        if let level = gamificationStore.latestLevelUp {
            return .level(level)
        }

        if let achievement = gamificationStore.latestAchievementUnlock {
            return .achievement(achievement)
        }

        if let milestone = gamificationStore.latestStreakMilestone {
            return .milestone(milestone)
        }

        return nil
    }

    private var gamificationPopupBinding: Binding<RoutineGamificationPopup?> {
        Binding(
            get: { activeGamificationPopup },
            set: { newValue in
                if newValue == nil {
                    clearGamificationPopups()
                }
            }
        )
    }

    private func dismissGamificationPopup(_ popup: RoutineGamificationPopup) {
        switch popup {
        case .level:
            gamificationStore.latestLevelUp = nil
        case .achievement:
            gamificationStore.latestAchievementUnlock = nil
        case .milestone:
            gamificationStore.latestStreakMilestone = nil
        }
    }

    private func clearGamificationPopups() {
        gamificationStore.latestLevelUp = nil
        gamificationStore.latestAchievementUnlock = nil
        gamificationStore.latestStreakMilestone = nil
    }
}

private struct ScanGeneratedRoutineCard: View {
    let task: ScanGeneratedRoutineTask
    let action: () -> Void

    @State private var pulse = false

    var body: some View {
        Button {
            AIscendHaptics.lightTap()
            action()
        } label: {
            HStack(alignment: .center, spacing: AIscendTheme.Spacing.medium) {
                statusIcon

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                    HStack(spacing: AIscendTheme.Spacing.xSmall) {
                        AIscendBadge(title: "Generated from scan", symbol: "viewfinder", style: .accent)
                        ScanGeneratedTaskPill(title: task.frequency.title, symbol: "repeat")
                    }

                    Text(task.title)
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .strikethrough(task.isCompleteForCurrentCadence, color: AIscendTheme.Colors.textMuted.opacity(0.8))
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(task.description)
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                        .lineLimit(task.category.isSkincare ? 8 : 3)
                        .fixedSize(horizontal: false, vertical: true)

                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: AIscendTheme.Spacing.xSmall) {
                            ScanGeneratedTaskPill(title: task.category.title, symbol: task.category.symbol)
                            ScanGeneratedTaskPill(title: task.priority.title, symbol: "dial.medium.fill")
                            ScanGeneratedTaskPill(title: "+\(task.xpReward) XP", symbol: "sparkles")
                            ScanGeneratedTaskPill(title: "\(task.estimatedMinutes)m", symbol: "clock.fill")
                        }

                        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                            HStack(spacing: AIscendTheme.Spacing.xSmall) {
                                ScanGeneratedTaskPill(title: task.category.title, symbol: task.category.symbol)
                                ScanGeneratedTaskPill(title: task.priority.title, symbol: "dial.medium.fill")
                            }

                            HStack(spacing: AIscendTheme.Spacing.xSmall) {
                                ScanGeneratedTaskPill(title: "+\(task.xpReward) XP", symbol: "sparkles")
                                ScanGeneratedTaskPill(title: "\(task.estimatedMinutes)m", symbol: "clock.fill")
                            }
                        }
                    }
                }

                Spacer(minLength: 0)
            }
            .padding(AIscendTheme.Spacing.medium)
            .background(cardBackground)
            .overlay(RoutineCompletionGlow(isActive: task.isCompleteForCurrentCadence))
            .overlay(cardBorder)
            .overlay(alignment: .topTrailing) {
                if pulse && task.isCompleteForCurrentCadence {
                    RoutineCompletionBurst(accent: task.accent)
                        .padding(.top, -8)
                        .padding(.trailing, 10)
                }
            }
            .shadow(
                color: task.isCompleteForCurrentCadence ? task.accent.glow.opacity(0.28) : .clear,
                radius: 16,
                x: 0,
                y: 8
            )
            .scaleEffect(pulse ? 1.012 : 1)
        }
        .buttonStyle(PressableScaleButtonStyle())
        .onChange(of: task.isCompleteForCurrentCadence) { _, isComplete in
            guard isComplete else { return }
            withAnimation(.spring(response: 0.24, dampingFraction: 0.62)) {
                pulse = true
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) {
                withAnimation(.easeOut(duration: 0.18)) {
                    pulse = false
                }
            }
        }
    }

    private var statusIcon: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(
                    task.isCompleteForCurrentCadence
                    ? AnyShapeStyle(task.accent.gradient)
                    : AnyShapeStyle(AIscendTheme.Colors.surfaceHighlight.opacity(0.82))
                )
                .frame(width: 38, height: 38)
                .shadow(
                    color: task.isCompleteForCurrentCadence ? task.accent.glow.opacity(pulse ? 0.42 : 0.22) : .clear,
                    radius: pulse ? 18 : 8,
                    x: 0,
                    y: 0
                )

            Image(systemName: task.isCompleteForCurrentCadence ? "checkmark" : task.symbol)
                .font(.system(size: task.isCompleteForCurrentCadence ? 14 : 15, weight: .bold))
                .foregroundStyle(task.isCompleteForCurrentCadence ? .white : task.accent.tint)
                .contentTransition(.symbolEffect(.replace))
        }
    }

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
            .fill(
                LinearGradient(
                    colors: [
                        AIscendTheme.Colors.surfaceHighlight.opacity(task.isCompleteForCurrentCadence ? 0.94 : 0.70),
                        task.accent.tint.opacity(task.isCompleteForCurrentCadence ? 0.15 : 0.06),
                        AIscendTheme.Colors.surfaceMuted.opacity(0.74)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
    }

    private var cardBorder: some View {
        RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
            .stroke(
                LinearGradient(
                    colors: [
                        task.isCompleteForCurrentCadence ? task.accent.tint.opacity(0.50) : task.accent.tint.opacity(0.20),
                        AIscendTheme.Colors.borderSubtle,
                        AIscendTheme.Colors.accentGlow.opacity(task.isCompleteForCurrentCadence ? 0.24 : 0.10)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 1
            )
    }
}

private struct ScanGeneratedRecommendationCard: View {
    let recommendation: ScanGeneratedRoutineRecommendation

    var body: some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.82))
                    .frame(width: 38, height: 38)

                Image(systemName: recommendation.symbol)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(recommendation.accent.tint)
            }

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                HStack(spacing: AIscendTheme.Spacing.xSmall) {
                    AIscendBadge(title: "Generated from scan", symbol: "viewfinder", style: .accent)
                    ScanGeneratedTaskPill(title: recommendation.priority.title, symbol: "dial.medium.fill")
                }

                Text(recommendation.title)
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)

                Text(recommendation.description)
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    .lineLimit(4)
                    .fixedSize(horizontal: false, vertical: true)

                ScanGeneratedTaskPill(title: recommendation.category.title, symbol: recommendation.category.symbol)
            }

            Spacer(minLength: 0)
        }
        .padding(AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            AIscendTheme.Colors.surfaceHighlight.opacity(0.70),
                            recommendation.accent.tint.opacity(0.07),
                            AIscendTheme.Colors.surfaceMuted.opacity(0.74)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(
                    LinearGradient(
                        colors: [
                            recommendation.accent.tint.opacity(0.22),
                            AIscendTheme.Colors.borderSubtle,
                            AIscendTheme.Colors.accentGlow.opacity(0.10)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        )
    }
}

private struct ScanGeneratedTaskPill: View {
    let title: String
    let symbol: String

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .bold))

            Text(title)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.82)
        }
        .foregroundStyle(AIscendTheme.Colors.textSecondary)
        .padding(.horizontal, AIscendTheme.Spacing.small)
        .padding(.vertical, AIscendTheme.Spacing.xSmall)
        .background(
            Capsule(style: .continuous)
                .fill(AIscendTheme.Colors.surfaceMuted.opacity(0.72))
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }
}

private enum RoutineGamificationPopup: Identifiable, Equatable {
    case level(LevelDefinition)
    case achievement(UserAchievement)
    case milestone(Int)

    var id: String {
        switch self {
        case .level(let level):
            "level-\(level.level)"
        case .achievement(let achievement):
            "achievement-\(achievement.id.rawValue)"
        case .milestone(let milestone):
            "milestone-\(milestone)"
        }
    }

    var title: String {
        switch self {
        case .level(let level):
            level.identityText
        case .achievement(let achievement):
            AchievementSystem.definition(for: achievement.id).title
        case .milestone(let milestone):
            "\(milestone)-day streak"
        }
    }

    var eyebrow: String {
        switch self {
        case .level:
            "Level up"
        case .achievement:
            "Badge unlocked"
        case .milestone:
            "Streak milestone"
        }
    }

    var detail: String {
        switch self {
        case .level:
            "Your routine XP moved you into the next level."
        case .achievement(let achievement):
            AchievementSystem.definition(for: achievement.id).description
        case .milestone:
            "Your consistency streak hit a new marker."
        }
    }

    var symbol: String {
        switch self {
        case .level:
            "arrow.up.forward.circle.fill"
        case .achievement(let achievement):
            AchievementSystem.definition(for: achievement.id).icon
        case .milestone:
            "flame.fill"
        }
    }

    var accent: RoutineAccent {
        switch self {
        case .level:
            .sky
        case .achievement:
            .dawn
        case .milestone:
            .mint
        }
    }
}

private struct RoutineGamificationPopupSheet: View {
    let popup: RoutineGamificationPopup
    let onDismiss: () -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            AIscendBackdrop()

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                    AIscendIconOrb(symbol: popup.symbol, accent: popup.accent, size: 56)

                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                        AIscendBadge(title: popup.eyebrow, symbol: "sparkles", style: .accent)

                        Text(popup.title)
                            .font(.system(size: 27, weight: .black, design: .rounded))
                            .foregroundStyle(AIscendTheme.Colors.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)

                        Text(popup.detail)
                            .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer(minLength: 0)
                }

                Button {
                    onDismiss()
                    dismiss()
                } label: {
                    AIscendButtonLabel(title: "Continue", leadingSymbol: "checkmark")
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
            }
            .padding(AIscendTheme.Spacing.large)
        }
        .preferredColorScheme(.dark)
    }
}

private struct RoutineDayPill: View {
    let date: Date
    let isToday: Bool

    private var weekday: String {
        let symbols = Calendar.current.shortWeekdaySymbols
        let index = max(Calendar.current.component(.weekday, from: date) - 1, 0)
        return String(symbols[min(index, symbols.count - 1)].prefix(3))
    }

    private var dayNumber: Int {
        Calendar.current.component(.day, from: date)
    }

    var body: some View {
        VStack(spacing: 4) {
            Text(weekday)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(isToday ? AIscendTheme.Colors.textPrimary : AIscendTheme.Colors.textMuted)
                .lineLimit(1)

            Text("\(dayNumber)")
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(isToday ? AIscendTheme.Colors.textPrimary : AIscendTheme.Colors.textSecondary)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity)
        .frame(height: 52)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                .fill(isToday ? RoutineAccent.sky.gradient : LinearGradient(
                    colors: [
                        AIscendTheme.Colors.surfaceHighlight.opacity(0.70),
                        AIscendTheme.Colors.surfaceMuted.opacity(0.54)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                .stroke(isToday ? AIscendTheme.Colors.accentGlow.opacity(0.28) : AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }
}

struct RoutineProgressRing: View {
    let progress: Double
    let valueText: String
    let label: String
    let size: CGFloat
    let lineWidth: CGFloat

    private var clampedProgress: Double {
        min(max(progress, 0), 1)
    }

    var body: some View {
        ZStack {
            Circle()
                .stroke(AIscendTheme.Colors.surfaceHighlight.opacity(0.80), lineWidth: lineWidth)

            Circle()
                .trim(from: 0, to: clampedProgress)
                .stroke(
                    LinearGradient(
                        colors: [
                            AIscendTheme.Colors.accentMint,
                            AIscendTheme.Colors.accentGlow
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))

            VStack(spacing: 1) {
                Text(valueText)
                    .font(.system(size: max(13, size * 0.22), weight: .black, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .monospacedDigit()
                    .minimumScaleFactor(0.72)

                if !label.isEmpty {
                    Text(label.uppercased())
                        .font(.system(size: max(8, size * 0.09), weight: .bold, design: .rounded))
                        .foregroundStyle(AIscendTheme.Colors.textMuted)
                }
            }
            .padding(lineWidth + 4)
        }
        .frame(width: size, height: size)
        .accessibilityLabel("\(valueText) \(label)")
    }
}

private struct RoutineSimpleProgressCard: View {
    let title: String
    let subtitle: String
    let progress: Double
    let percentText: String
    let accent: RoutineAccent

    var body: some View {
        HStack(alignment: .center, spacing: AIscendTheme.Spacing.medium) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                Text(title)
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(AIscendTheme.Colors.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)

                Text(subtitle)
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    .lineLimit(2)
            }

            Spacer(minLength: AIscendTheme.Spacing.small)

            RoutineProgressRing(
                progress: progress,
                valueText: percentText,
                label: "",
                size: 86,
                lineWidth: 9
            )
            .accessibilityHidden(true)
        }
        .padding(AIscendTheme.Spacing.large)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceMuted.opacity(0.78))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(accent.tint.opacity(0.20), lineWidth: 1)
        )
    }
}

private struct RoutineDisplaySection: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let cadence: String
    let symbol: String
    let accent: RoutineAccent
    let steps: [RoutineDisplayStep]

    var completedCount: Int {
        steps.filter(\.isComplete).count
    }
}

private struct RoutineDisplayStep: Identifiable {
    let id: String
    let title: String
    let detail: String
    let symbol: String
    let accent: RoutineAccent
    let isComplete: Bool
    let action: RoutineDisplayAction
}

private struct RoutineCompletionConfettiEvent: Identifiable {
    let id = UUID()
    let accent: RoutineAccent
}

private struct RoutineCompletionConfettiOverlay: View {
    let event: RoutineCompletionConfettiEvent
    let reduceMotion: Bool

    @State private var isExpanded = false

    var body: some View {
        ZStack {
            if reduceMotion {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 30, weight: .bold))
                    .foregroundStyle(event.accent.tint)
            } else {
                ForEach(Array(Self.pieces.enumerated()), id: \.offset) { index, piece in
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(color(for: index))
                        .frame(width: piece.width, height: piece.height)
                        .rotationEffect(.degrees(isExpanded ? piece.rotation : 0))
                        .offset(
                            x: isExpanded ? piece.x : 0,
                            y: isExpanded ? piece.y : -4
                        )
                        .opacity(isExpanded ? 0 : 1)
                        .animation(.easeOut(duration: 0.62).delay(piece.delay), value: isExpanded)
                }
            }
        }
        .frame(width: 138, height: 108)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(.top, 118)
        .allowsHitTesting(false)
        .id(event.id)
        .onAppear {
            guard !reduceMotion else {
                return
            }

            isExpanded = false
            withAnimation(.easeOut(duration: 0.62)) {
                isExpanded = true
            }
        }
    }

    private func color(for index: Int) -> Color {
        switch index % 3 {
        case 0:
            event.accent.tint
        case 1:
            AIscendTheme.Colors.accentGlow
        default:
            Color.white.opacity(0.86)
        }
    }

    private static let pieces: [RoutineConfettiPiece] = [
        RoutineConfettiPiece(x: -52, y: -30, rotation: -42, width: 5, height: 16, delay: 0.00),
        RoutineConfettiPiece(x: -32, y: -48, rotation: 34, width: 6, height: 12, delay: 0.03),
        RoutineConfettiPiece(x: -12, y: -58, rotation: -18, width: 4, height: 18, delay: 0.05),
        RoutineConfettiPiece(x: 12, y: -58, rotation: 22, width: 5, height: 14, delay: 0.02),
        RoutineConfettiPiece(x: 34, y: -46, rotation: -34, width: 6, height: 12, delay: 0.04),
        RoutineConfettiPiece(x: 54, y: -28, rotation: 46, width: 5, height: 16, delay: 0.00),
        RoutineConfettiPiece(x: -42, y: -8, rotation: 78, width: 4, height: 11, delay: 0.06),
        RoutineConfettiPiece(x: 42, y: -8, rotation: -72, width: 4, height: 11, delay: 0.06)
    ]
}

private struct RoutineConfettiPiece {
    let x: CGFloat
    let y: CGFloat
    let rotation: Double
    let width: CGFloat
    let height: CGFloat
    let delay: Double
}

private enum RoutineDisplayAction {
    case routineStep(RoutineStep, RoutineSection)
    case scanTask(ScanGeneratedRoutineTask)
    case weeklyStatic(String)
    case openNutrition
}

private struct RoutineSectionJumpItem: Identifiable {
    let id: String
    let title: String
    let symbol: String
    let accent: RoutineAccent
    let completedCount: Int
    let totalCount: Int

    init(
        id: String,
        title: String,
        symbol: String,
        accent: RoutineAccent,
        completedCount: Int,
        totalCount: Int
    ) {
        self.id = id
        self.title = title
        self.symbol = symbol
        self.accent = accent
        self.completedCount = completedCount
        self.totalCount = totalCount
    }

    init(section: RoutineDisplaySection) {
        self.init(
            id: section.id,
            title: section.title,
            symbol: section.symbol,
            accent: section.accent,
            completedCount: section.completedCount,
            totalCount: section.steps.count
        )
    }
}

private struct RoutineSectionJumpBar: View {
    let items: [RoutineSectionJumpItem]
    let selectedID: String?
    let onSelect: (String) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: AIscendTheme.Spacing.small) {
                ForEach(items) { item in
                    Button {
                        AIscendHaptics.selection()
                        withAnimation(AIscendTheme.Motion.reveal) {
                            onSelect(item.id)
                        }
                    } label: {
                        HStack(spacing: AIscendTheme.Spacing.xSmall) {
                            Image(systemName: item.symbol)
                                .font(.system(size: 12, weight: .bold))

                            Text(item.title)
                                .font(.system(size: 13, weight: .bold, design: .rounded))
                                .lineLimit(1)

                            if item.totalCount > 0 {
                                Text("\(item.completedCount)/\(item.totalCount)")
                                    .font(.system(size: 11, weight: .bold, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(selectedID == item.id ? .white.opacity(0.86) : AIscendTheme.Colors.textMuted)
                            }
                        }
                        .foregroundStyle(selectedID == item.id ? .white : AIscendTheme.Colors.textSecondary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(
                            Capsule(style: .continuous)
                                .fill(selectedID == item.id ? item.accent.tint.opacity(0.90) : AIscendTheme.Colors.surfaceHighlight.opacity(0.62))
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .stroke(item.accent.tint.opacity(selectedID == item.id ? 0.32 : 0.16), lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 1)
        }
    }
}

private struct RoutineDisplaySectionCard: View {
    let section: RoutineDisplaySection
    let onToggle: (RoutineDisplayStep) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                AIscendIconOrb(symbol: section.symbol, accent: section.accent, size: 42)

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                    AIscendBadge(
                        title: "\(section.completedCount)/\(max(section.steps.count, 1)) complete",
                        symbol: "checkmark.seal.fill",
                        style: .neutral
                    )

                    Text(section.title)
                        .aiscendTextStyle(.cardTitle)

                    Text(section.subtitle)
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                        .lineLimit(2)
                }

                Spacer(minLength: 0)

                Text(section.cadence)
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(section.accent.tint)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(
                        Capsule(style: .continuous)
                            .fill(section.accent.tint.opacity(0.12))
                    )
            }

            Divider()
                .overlay(AIscendTheme.Colors.borderSubtle)

            VStack(spacing: AIscendTheme.Spacing.small) {
                ForEach(section.steps) { step in
                    RoutineSimpleStepRow(
                        title: step.title,
                        detail: step.detail,
                        symbol: step.symbol,
                        accent: step.accent,
                        isComplete: step.isComplete
                    ) {
                        onToggle(step)
                    }
                }
            }
        }
        .padding(AIscendTheme.Spacing.large)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceMuted.opacity(0.70))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(section.accent.tint.opacity(0.14), lineWidth: 1)
        )
    }
}

private struct RoutineSimpleBreakdownCard: View {
    let section: RoutineSection
    let onToggle: (RoutineStep) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                Text(section.title)
                    .aiscendTextStyle(.cardTitle)

                Text(section.subtitle)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                    .lineLimit(2)
            }

            Divider()
                .overlay(AIscendTheme.Colors.borderSubtle)

            VStack(spacing: AIscendTheme.Spacing.small) {
                ForEach(section.steps) { step in
                    RoutineSimpleStepRow(
                        title: step.title,
                        detail: step.detail,
                        symbol: step.symbol,
                        accent: step.accent,
                        isComplete: step.isComplete
                    ) {
                        onToggle(step)
                    }
                }
            }
        }
        .padding(AIscendTheme.Spacing.large)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceMuted.opacity(0.70))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(section.accent.tint.opacity(0.14), lineWidth: 1)
        )
    }
}

private struct RoutineSimpleStaticItem: Identifiable {
    let title: String
    let detail: String
    let symbol: String
    let accent: RoutineAccent
    let isComplete: Bool

    var id: String { title }
}

private struct SkinCareSimpleSection: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let cadence: String
    let symbol: String
    let accent: RoutineAccent
    let steps: [SkinCareSimpleStep]

    var completedCount: Int {
        steps.filter(\.isComplete).count
    }
}

private struct SkinCareSimpleStep: Identifiable {
    let id: String
    let title: String
    let detail: String
    let symbol: String
    let accent: RoutineAccent
    let isComplete: Bool
    let sourceTask: ScanGeneratedRoutineTask?
    let sourceStepCount: Int
    let completionKey: String?

    var isGenerated: Bool {
        sourceTask != nil
    }
}

private struct SkinCareSimpleBreakdownCard: View {
    let section: SkinCareSimpleSection
    let onToggle: (SkinCareSimpleStep) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                AIscendIconOrb(symbol: section.symbol, accent: section.accent, size: 42)

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                    AIscendBadge(
                        title: "\(section.completedCount)/\(max(section.steps.count, 1)) complete",
                        symbol: "checkmark.seal.fill",
                        style: .neutral
                    )

                    Text(section.title)
                        .aiscendTextStyle(.cardTitle)

                    Text(section.subtitle)
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                        .lineLimit(2)
                }

                Spacer(minLength: 0)

                Text(section.cadence)
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(section.accent.tint)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(
                        Capsule(style: .continuous)
                            .fill(section.accent.tint.opacity(0.12))
                    )
            }

            Divider()
                .overlay(AIscendTheme.Colors.borderSubtle)

            VStack(spacing: AIscendTheme.Spacing.small) {
                ForEach(section.steps) { step in
                    if step.sourceTask != nil {
                        RoutineSimpleStepRow(
                            title: step.title,
                            detail: step.detail,
                            symbol: step.symbol,
                            accent: step.accent,
                            isComplete: step.isComplete
                        ) {
                            onToggle(step)
                        }
                    } else {
                        RoutineSimpleStepRow(
                            title: step.title,
                            detail: step.detail,
                            symbol: step.symbol,
                            accent: step.accent,
                            isComplete: step.isComplete,
                            action: nil
                        )
                    }
                }
            }
        }
        .padding(AIscendTheme.Spacing.large)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceMuted.opacity(0.70))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(section.accent.tint.opacity(0.14), lineWidth: 1)
        )
    }
}

private struct RoutineSimpleStaticBreakdownCard: View {
    let title: String
    let subtitle: String
    let accent: RoutineAccent
    let items: [RoutineSimpleStaticItem]

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                Text(title)
                    .aiscendTextStyle(.cardTitle)

                Text(subtitle)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
            }

            Divider()
                .overlay(AIscendTheme.Colors.borderSubtle)

            VStack(spacing: AIscendTheme.Spacing.small) {
                ForEach(items) { item in
                    RoutineSimpleStepRow(
                        title: item.title,
                        detail: item.detail,
                        symbol: item.symbol,
                        accent: item.accent,
                        isComplete: item.isComplete,
                        action: nil
                    )
                }
            }
        }
        .padding(AIscendTheme.Spacing.large)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceMuted.opacity(0.70))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(accent.tint.opacity(0.14), lineWidth: 1)
        )
    }
}

private struct RoutineSimpleStepRow: View {
    let title: String
    let detail: String
    let symbol: String
    let accent: RoutineAccent
    let isComplete: Bool
    let action: (() -> Void)?

    init(
        title: String,
        detail: String,
        symbol: String,
        accent: RoutineAccent,
        isComplete: Bool,
        action: (() -> Void)? = nil
    ) {
        self.title = title
        self.detail = detail
        self.symbol = symbol
        self.accent = accent
        self.isComplete = isComplete
        self.action = action
    }

    var body: some View {
        Group {
            if let action {
                Button(action: action) {
                    content
                }
                .buttonStyle(.plain)
            } else {
                content
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var content: some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
            Image(systemName: isComplete ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(isComplete ? accent.tint : AIscendTheme.Colors.textMuted)
                .frame(width: 28)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundStyle(isComplete ? AIscendTheme.Colors.textPrimary : AIscendTheme.Colors.textSecondary)
                    .lineLimit(2)

                Text(detail)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                    .lineLimit(2)
            }

            Spacer(minLength: 0)

            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(accent.tint.opacity(isComplete ? 0.86 : 0.50))
                .frame(width: 18)
        }
        .padding(.vertical, AIscendTheme.Spacing.xSmall)
    }
}

private extension String {
    var nilIfEmpty: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

private struct RoutineWorkspaceToggle: View {
    @Binding var selection: RoutineWorkspaceTab

    var body: some View {
        HStack(spacing: 6) {
            ForEach(RoutineWorkspaceTab.allCases) { tab in
                Button {
                    guard selection != tab else {
                        return
                    }
                    AIscendHaptics.selection()
                    withAnimation(AIscendTheme.Motion.reveal) {
                        selection = tab
                    }
                } label: {
                    Text(tab.title)
                        .aiscendTextStyle(.caption, color: selection == tab ? .white : AIscendTheme.Colors.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.78)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .padding(.horizontal, AIscendTheme.Spacing.xxSmall)
                        .background(
                            Capsule(style: .continuous)
                                .fill(
                                    selection == tab
                                        ? AnyShapeStyle(RoutineAccent.sky.gradient)
                                        : AnyShapeStyle(Color.clear)
                                )
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .stroke(
                                    selection == tab ? AIscendTheme.Colors.accentGlow.opacity(0.5) : Color.clear,
                                    lineWidth: 1
                                )
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(5)
        .background(
            Capsule(style: .continuous)
                .fill(Color.black.opacity(0.24))
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }
}

private struct RoutinePlanToggle: View {
    @Binding var selection: RoutinePlanTab

    var body: some View {
        HStack(spacing: 6) {
            ForEach(RoutinePlanTab.allCases) { tab in
                Button {
                    guard selection != tab else {
                        return
                    }
                    AIscendHaptics.selection()
                    withAnimation(AIscendTheme.Motion.reveal) {
                        selection = tab
                    }
                } label: {
                    Text(tab.title)
                        .aiscendTextStyle(.caption, color: selection == tab ? .white : AIscendTheme.Colors.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.78)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .padding(.horizontal, AIscendTheme.Spacing.xxSmall)
                        .background(
                            Capsule(style: .continuous)
                                .fill(
                                    selection == tab
                                        ? AnyShapeStyle(RoutineAccent.mint.gradient)
                                        : AnyShapeStyle(Color.clear)
                                )
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .stroke(
                                    selection == tab ? AIscendTheme.Colors.accentGlow.opacity(0.46) : Color.clear,
                                    lineWidth: 1
                                )
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(5)
        .background(
            Capsule(style: .continuous)
                .fill(Color.black.opacity(0.24))
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }
}

private struct RoutineTrackerToggle: View {
    @Binding var selection: RoutineTrackerTab

    var body: some View {
        HStack(spacing: 6) {
            ForEach(RoutineTrackerTab.allCases) { tab in
                Button {
                    guard selection != tab else {
                        return
                    }
                    AIscendHaptics.selection()
                    withAnimation(AIscendTheme.Motion.reveal) {
                        selection = tab
                    }
                } label: {
                    Text(tab.title)
                        .aiscendTextStyle(.caption, color: selection == tab ? .white : AIscendTheme.Colors.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.78)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .padding(.horizontal, AIscendTheme.Spacing.xxSmall)
                        .background(
                            Capsule(style: .continuous)
                                .fill(
                                    selection == tab
                                        ? AnyShapeStyle(RoutineAccent.mint.gradient)
                                        : AnyShapeStyle(Color.clear)
                                )
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .stroke(
                                    selection == tab ? AIscendTheme.Colors.accentGlow.opacity(0.5) : Color.clear,
                                    lineWidth: 1
                                )
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(5)
        .background(
            Capsule(style: .continuous)
                .fill(Color.black.opacity(0.24))
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }
}

private struct RoutineTrackerStat: Identifiable {
    let id: String
    let title: String
    let value: String
    let symbol: String
    let accent: RoutineAccent

    init(title: String, value: String, symbol: String, accent: RoutineAccent) {
        self.id = title
        self.title = title
        self.value = value
        self.symbol = symbol
        self.accent = accent
    }
}

private struct RoutineTrackerAction: Identifiable {
    let id: String
    let title: String
    let symbol: String
    let variant: AIscendButtonVariant
    let action: () -> Void
}

private struct RoutineTrackerDetailCard: View {
    let eyebrow: String
    let title: String
    let subtitle: String
    let accent: RoutineAccent
    let progress: Double
    let progressLabel: String
    let stats: [RoutineTrackerStat]
    let actions: [RoutineTrackerAction]

    var body: some View {
        AIscendEditorialHeroCard(
            eyebrow: eyebrow,
            title: title,
            subtitle: subtitle,
            accent: accent
        ) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                    HStack {
                        Text("Progress")
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)

                        Spacer()

                        Text(progressLabel)
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
                    }

                    RoutineSlateProgressBar(progress: max(progress, 0.04))
                }

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: AIscendTheme.Spacing.small) {
                        ForEach(stats) { stat in
                            AIscendStatChip(
                                title: stat.title,
                                value: stat.value,
                                symbol: stat.symbol,
                                accent: stat.accent
                            )
                        }
                    }

                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                        ForEach(stats) { stat in
                            AIscendStatChip(
                                title: stat.title,
                                value: stat.value,
                                symbol: stat.symbol,
                                accent: stat.accent
                            )
                        }
                    }
                }

                VStack(spacing: AIscendTheme.Spacing.small) {
                    ForEach(actions) { action in
                        Button(action: action.action) {
                            AIscendButtonLabel(title: action.title, leadingSymbol: action.symbol)
                        }
                        .buttonStyle(AIscendButtonStyle(variant: action.variant))
                    }
                }
            }
        }
    }
}

private struct RoutineComingSoonCard: View {
    let eyebrow: String
    let title: String
    let subtitle: String
    let symbol: String
    let accent: RoutineAccent

    var body: some View {
        AIscendEditorialHeroCard(
            eyebrow: eyebrow,
            title: title,
            subtitle: subtitle,
            accent: accent
        ) {
            HStack(alignment: .center, spacing: AIscendTheme.Spacing.medium) {
                ZStack {
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .fill(accent.gradient.opacity(0.22))
                        .frame(width: 64, height: 64)

                    Image(systemName: symbol)
                        .font(.system(size: 25, weight: .semibold))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                }

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                    AIscendBadge(title: "Coming soon", symbol: "clock.fill", style: .neutral)

                    Text("Preview mode")
                        .aiscendTextStyle(.cardTitle)

                    Text("The space is ready for the finished flow without making the feature feel live too early.")
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                }

                Spacer(minLength: 0)
            }
        }
    }
}

struct MoreHubView: View {
    @Bindable var model: AppModel
    @Bindable var session: AuthSessionStore
    @ObservedObject var dailyCheckInStore: DailyCheckInStore
    @ObservedObject var badgeManager: BadgeManager
    @ObservedObject var notificationManager: NotificationManager
    let isPremium: Bool
    @Binding var isProtocolTrackerPresented: Bool
    let onStartLookalikeScan: () -> Void
    let onStartStyleScan: () -> Void
    @State private var isVoiceMaxxingPresented = false

    var body: some View {
        ZStack {
            AIscendBackdrop()
            DashboardAmbientLayer()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    HStack(alignment: .center, spacing: AIscendTheme.Spacing.medium) {
                        AIscendBrandMark(size: 48)

                        Spacer(minLength: 0)

                        AIscendBadge(title: "Menu", symbol: "square.grid.2x2.fill", style: .neutral)
                    }

                    VStack(spacing: AIscendTheme.Spacing.small) {
                        NavigationLink {
                            destinationView(for: .profile)
                        } label: {
                            MoreHubTabChip(tab: .profile)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("more-profile")

                        ForEach(MoreHubTab.availableTabs) { tab in
                            if tab == .voiceMaxxing {
                                Button {
                                    isVoiceMaxxingPresented = true
                                } label: {
                                    MoreHubTabChip(tab: tab)
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("more-voice-maxxing")
                            } else if tab == .peptideTracking {
                                Button {
                                    isProtocolTrackerPresented = true
                                } label: {
                                    MoreHubTabChip(tab: tab)
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("more-peptide-tracking")
                            } else if tab == .lookalike {
                                Button(action: {}) {
                                    MoreHubTabChip(tab: tab, isDisabled: true)
                                }
                                .buttonStyle(.plain)
                                .disabled(true)
                                .accessibilityLabel("Lookalike, coming soon")
                                .accessibilityHint("This feature is currently unavailable")
                                .accessibilityIdentifier("more-lookalike")
                            } else {
                                NavigationLink {
                                    destinationView(for: tab)
                                } label: {
                                    MoreHubTabChip(tab: tab)
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("more-\(tab.rawValue.lowercased().replacingOccurrences(of: " ", with: "-"))")
                            }
                        }
                    }
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, AIscendTheme.Spacing.xLarge)
                .padding(.bottom, AIscendTheme.Layout.floatingTabBarClearance)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .fullScreenCover(isPresented: $isVoiceMaxxingPresented) {
            MoreVoiceMaxxingRouteView(
                userID: session.user?.id ?? "local-user",
                notificationManager: notificationManager
            )
        }
        .fullScreenCover(isPresented: $isProtocolTrackerPresented) {
            ProtocolTrackerRootView(
                authenticatedUserID: session.user?.id,
                userDisplayName: session.user?.displayName ?? model.profile.displayName,
                notificationManager: notificationManager
            )
        }
    }

    @ViewBuilder
    private func destinationView(for tab: MoreHubTab) -> some View {
        switch tab {
        case .profile:
            AccountView(
                model: model,
                session: session,
                dailyCheckInStore: dailyCheckInStore,
                badgeManager: badgeManager,
                notificationManager: notificationManager
            )
        case .lookalike:
            CelebrityLookalikeView(onStartScan: onStartLookalikeScan)
        case .style:
            AIscendStyleDashboardView(onStartScan: onStartStyleScan)
        case .peptideTracking:
            EmptyView()
        case .ratings:
            RatingsView()
        case .voiceMaxxing:
            EmptyView()
        }
    }
}

private enum MoreHubTab: String, CaseIterable, Identifiable {
    case profile = "Profile"
    case lookalike = "Lookalike"
    case style = "Style"
    case peptideTracking = "Peptide Tracking"
    case ratings = "Ratings"
    case voiceMaxxing = "Voice Maxxing"

    var id: String { rawValue }

    static var availableTabs: [MoreHubTab] {
        [.ratings, .voiceMaxxing, .peptideTracking, .style, .lookalike]
    }

    var symbol: String {
        switch self {
        case .profile:
            "person.crop.circle.fill"
        case .lookalike:
            "person.2.fill"
        case .style:
            "tshirt.fill"
        case .peptideTracking:
            "waveform.path.ecg.rectangle.fill"
        case .ratings:
            "rectangle.split.2x1.fill"
        case .voiceMaxxing:
            "waveform.and.mic"
        }
    }

    var subtitle: String {
        switch self {
        case .profile:
            "Account, privacy, subscription, and routine controls."
        case .lookalike:
            "Celebrity matching is temporarily unavailable."
        case .style:
            "Palette, grooming, and outfit guidance from face analysis."
        case .peptideTracking:
            "Peptides, doses, inventory, active levels, bloodwork, documents, and daily notes inside AIScend."
        case .ratings:
            "Community comparisons, your private rating, leaderboards, and safety controls."
        case .voiceMaxxing:
            "Record your voice and track its average frequency in Hz across sessions."
        }
    }

    var statusLabel: String {
        switch self {
        case .profile:
            "Open"
        case .peptideTracking, .style, .ratings, .voiceMaxxing:
            "Open"
        case .lookalike:
            "Coming soon"
        }
    }
}

private struct MoreHubTabChip: View {
    let tab: MoreHubTab
    var isDisabled = false

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.medium) {
            ZStack {
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .fill(Color.white.opacity(0.055))
                    .overlay(
                        RoundedRectangle(cornerRadius: 15, style: .continuous)
                            .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
                    )

                Image(systemName: tab.symbol)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(isDisabled ? AIscendTheme.Colors.textMuted : AIscendTheme.Colors.textSecondary)
            }
            .frame(width: 44, height: 44)

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                HStack(spacing: AIscendTheme.Spacing.xSmall) {
                    Text(tab.rawValue)
                        .aiscendTextStyle(
                            .cardTitle,
                            color: isDisabled ? AIscendTheme.Colors.textMuted : AIscendTheme.Colors.textPrimary
                        )
                        .lineLimit(1)

                    AIscendBadge(
                        title: tab.statusLabel,
                        symbol: isDisabled ? "clock.fill" : "checkmark.circle.fill",
                        style: .neutral
                    )
                }

                Text(tab.subtitle)
                    .aiscendTextStyle(
                        .caption,
                        color: isDisabled ? AIscendTheme.Colors.textMuted : AIscendTheme.Colors.textSecondary
                    )
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: AIscendTheme.Spacing.small)

            Image(systemName: isDisabled ? "lock.fill" : "chevron.right")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
        }
        .padding(AIscendTheme.Spacing.mediumLarge)
        .frame(maxWidth: .infinity, minHeight: 88, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceMuted.opacity(0.90))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle.opacity(0.88), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.12), radius: 12, x: 0, y: 7)
        .grayscale(isDisabled ? 1 : 0)
        .opacity(isDisabled ? 0.52 : 1)
    }
}

private struct MoreVoiceMaxxingRouteView: View {
    @Environment(\.dismiss) private var dismiss

    let userID: String
    @ObservedObject var notificationManager: NotificationManager

    var body: some View {
        VoiceMaxxingDashboardView(
            userId: userID,
            notificationManager: notificationManager
        )
        .safeAreaInset(edge: .top, spacing: 0) {
            HStack {
                Button {
                    dismiss()
                } label: {
                    Label("Back", systemImage: "chevron.left")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .padding(.horizontal, AIscendTheme.Spacing.medium)
                        .frame(height: 40)
                        .background(
                            Capsule(style: .continuous)
                                .fill(AIscendTheme.Colors.surfaceGlass.opacity(0.96))
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Back to More")

                Spacer()
            }
            .padding(.horizontal, AIscendTheme.Spacing.screenInset)
            .padding(.vertical, AIscendTheme.Spacing.xSmall)
            .background(AIscendTheme.Colors.appBackground.opacity(0.94))
        }
    }
}

private enum MoreHubSection: String, CaseIterable, Identifiable {
    case profile = "Profile"
    case leaderboard = "Leaderboard"
    case lookalike = "Lookalike"
    case skinLab = "Skin Lab"
    case peptideTracking = "Peptide Tracking"
    case threeDLab = "3D Lab"

    var id: String { rawValue }

    var title: String { rawValue }

    var symbol: String {
        switch self {
        case .profile:
            "person.crop.circle.fill"
        case .leaderboard:
            "trophy.fill"
        case .lookalike:
            "person.2.fill"
        case .skinLab:
            "sparkles"
        case .peptideTracking:
            "waveform.path.ecg.rectangle.fill"
        case .threeDLab:
            "cube.fill"
        }
    }

    var accent: RoutineAccent {
        switch self {
        case .profile:
            .sky
        case .leaderboard:
            .dawn
        case .lookalike:
            .dawn
        case .skinLab:
            .mint
        case .peptideTracking:
            .sky
        case .threeDLab:
            .sky
        }
    }

    var heroEyebrow: String {
        switch self {
        case .profile:
            "Profile"
        case .leaderboard:
            "Leaderboard"
        case .lookalike:
            "Instant match"
        case .skinLab:
            "Skin diagnostics"
        case .peptideTracking:
            "Peptide tracker"
        case .threeDLab:
            "Spatial read"
        }
    }

    var heroTitle: String {
        switch self {
        case .profile:
            "Profile"
        case .leaderboard:
            "Leaderboard"
        case .lookalike:
            "Celebrity Lookalike"
        case .skinLab:
            "Skin Lab"
        case .peptideTracking:
            "AIScend Peptide Tracking"
        case .threeDLab:
            "3D Lab"
        }
    }

    var heroSubtitle: String {
        switch self {
        case .profile:
            "Your private AIscend workspace"
        case .leaderboard:
            "A low-pressure XP board for consistency, streaks, and routine completion is being prepared inside More."
        case .lookalike:
            "Fast similarity matching, reference stacks, and aesthetic inspiration boards are being shaped into a one-tap experience."
        case .skinLab:
            "Texture reads, clarity tracking, and routine-response visuals are being built as a calmer diagnostics layer."
        case .peptideTracking:
            "Track peptides, doses, metrics, and progress in one control centre."
        case .threeDLab:
            "Depth-guided face maps, angle replay, and structure overlays are on deck for a more spatial read of progress."
        }
    }

    var modeLabel: String {
        switch self {
        case .profile:
            "Live"
        case .leaderboard:
            "Soon"
        case .lookalike:
            "Style"
        case .skinLab:
            "Analysis"
        case .peptideTracking:
            "Tracking"
        case .threeDLab:
            "Depth"
        }
    }

    var rootSummary: String {
        switch self {
        case .profile:
            "Open your full profile page with account identity, routine settings, and workspace controls."
        case .leaderboard:
            "Preview the coming-soon leaderboard space for XP, consistency rank, and streak comparison."
        case .lookalike:
            "Preview the future similarity and reference engine as its own dedicated lab page."
        case .skinLab:
            "Open the upcoming skin diagnostics surface with cleaner tracking and visual feedback."
        case .peptideTracking:
            "Open the Peptide Tracking control centre for doses, metrics, bloodwork, documents, and journal context."
        case .threeDLab:
            "Step into the future 3D structure page for depth, angle, and symmetry experiments."
        }
    }

    var previewTitle: String {
        switch self {
        case .profile:
            "Profile"
        case .leaderboard:
            "A leaderboard designed around consistency without making progress feel noisy"
        case .lookalike:
            "A fast celebrity-reference layer without turning the app into a gimmick"
        case .skinLab:
            "A cleaner diagnostics board for tone, texture, and routine feedback"
        case .peptideTracking:
            "A careful coming-soon page for peptide schedules and personal notes"
        case .threeDLab:
            "A spatial lab for structure, angles, and 3D-style visual context"
        }
    }

    var previewBody: String {
        switch self {
        case .profile:
            "Profile"
        case .leaderboard:
            "The board is planned as a quiet routine surface: XP movement, weekly rank, streak context, and comparison that stays opt-in rather than crowding the daily plan."
        case .lookalike:
            "The goal is instant visual payoff: take a scan, surface strong public-reference matches, and translate them into styling ideas that still feel aligned with your own face."
        case .skinLab:
            "This lab is aimed at clearer skin-quality reads, not louder dashboards. Expect cleaner scoring, visual overlays, and easier before-and-after comparisons."
        case .peptideTracking:
            "This section is planned as a simple tracker, not medical advice: log dates, doses, notes, and reminders while keeping safety context clear and easy to review."
        case .threeDLab:
            "3D Lab is being designed as a premium-feeling structure surface with depth-aware comparisons, rotation previews, and a more architectural read of change over time."
        }
    }

    var teasers: [MoreHubTeaser] {
        switch self {
        case .profile:
            return []
        case .leaderboard:
            return [
                MoreHubTeaser(title: "XP ladder", detail: "See level movement from routine completion, hydration, and check-ins.", symbol: "chart.line.uptrend.xyaxis", accent: .dawn),
                MoreHubTeaser(title: "Consistency rank", detail: "Compare steady weekly execution without turning every day into a contest.", symbol: "list.number", accent: .sky),
                MoreHubTeaser(title: "Streak context", detail: "Keep streak pressure readable with freeze and recovery context nearby.", symbol: "flame.fill", accent: .mint)
            ]
        case .lookalike:
            return [
                MoreHubTeaser(title: "Instant match", detail: "One-tap celebrity similarity board with ranked visual matches.", symbol: "bolt.fill", accent: .dawn),
                MoreHubTeaser(title: "Reference wall", detail: "Swipe through styling references that echo your strongest facial cues.", symbol: "square.stack.fill", accent: .sky),
                MoreHubTeaser(title: "Vibe transfer", detail: "Translate public looks into grounded haircut, beard, or framing ideas.", symbol: "sparkles", accent: .mint)
            ]
        case .skinLab:
            return [
                MoreHubTeaser(title: "Texture map", detail: "See surface changes with cleaner visual emphasis instead of noisy charts.", symbol: "waveform.path.ecg", accent: .mint),
                MoreHubTeaser(title: "Barrier read", detail: "Track recovery, irritation risk, and support signals in one place.", symbol: "shield.fill", accent: .sky),
                MoreHubTeaser(title: "Routine response", detail: "Understand what products and habits are actually moving the skin.", symbol: "drop.fill", accent: .dawn)
            ]
        case .peptideTracking:
            return [
                MoreHubTeaser(title: "Dose log", detail: "Track schedule, dose notes, and cycle timing in one clean timeline.", symbol: "calendar.badge.clock", accent: .sky),
                MoreHubTeaser(title: "Reminder stack", detail: "Plan check-ins, refill dates, and consistency nudges without clutter.", symbol: "bell.badge.fill", accent: .mint),
                MoreHubTeaser(title: "Progress notes", detail: "Attach subjective notes and routine context beside each entry.", symbol: "note.text", accent: .dawn)
            ]
        case .threeDLab:
            return [
                MoreHubTeaser(title: "Depth mesh", detail: "Preview a more dimensional read of face structure and volume.", symbol: "cube.fill", accent: .sky),
                MoreHubTeaser(title: "Angle replay", detail: "Spin through saved viewpoints and compare them more naturally.", symbol: "rotate.right.fill", accent: .dawn),
                MoreHubTeaser(title: "Symmetry volume", detail: "Spot asymmetry and structural balance with a stronger spatial frame.", symbol: "square.grid.3x3.fill", accent: .mint)
            ]
        }
    }
}

private struct MoreHubTeaser: Identifiable {
    let title: String
    let detail: String
    let symbol: String
    let accent: RoutineAccent

    var id: String { title }
}

private struct MoreHubSectionChip: View {
    let section: MoreHubSection
    let isSelected: Bool

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            Image(systemName: section.symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(isSelected ? AIscendTheme.Colors.textPrimary : AIscendTheme.Colors.textSecondary)

            Text(section.title)
                .aiscendTextStyle(.caption, color: isSelected ? AIscendTheme.Colors.textPrimary : AIscendTheme.Colors.textSecondary)
        }
        .padding(.horizontal, AIscendTheme.Spacing.medium)
        .padding(.vertical, AIscendTheme.Spacing.small)
        .background(
            Capsule(style: .continuous)
                .fill(
                    isSelected
                    ? AnyShapeStyle(section.accent.gradient)
                    : AnyShapeStyle(AIscendTheme.Colors.surfaceHighlight.opacity(0.72))
                )
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke(
                    isSelected ? section.accent.tint.opacity(0.20) : AIscendTheme.Colors.borderSubtle,
                    lineWidth: 1
                )
        )
        .shadow(color: isSelected ? section.accent.glow : .clear, radius: 18, x: 0, y: 8)
    }
}

private struct MoreHubTeaserCard: View {
    let teaser: MoreHubTeaser

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(alignment: .top) {
                AIscendIconOrb(symbol: teaser.symbol, accent: teaser.accent, size: 42)

                Spacer(minLength: 0)

                AIscendBadge(title: "Soon", symbol: "clock.fill", style: .neutral)
            }

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                Text(teaser.title)
                    .aiscendTextStyle(.cardTitle)

                Text(teaser.detail)
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 176, alignment: .topLeading)
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel(.elevated)
    }
}

private struct MoreHubDestinationCard: View {
    let section: MoreHubSection

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.medium) {
            AIscendIconOrb(symbol: section.symbol, accent: section.accent, size: 48)

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                HStack(spacing: AIscendTheme.Spacing.xSmall) {
                    Text(section.title)
                        .aiscendTextStyle(.cardTitle)

                    if section != .profile {
                        AIscendBadge(title: "Preview", symbol: "clock.fill", style: .neutral)
                    }
                }

                Text(section.rootSummary)
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: AIscendTheme.Spacing.small)

            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
        }
        .padding(AIscendTheme.Spacing.large)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.extraLarge, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceMuted.opacity(0.94))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.extraLarge, style: .continuous)
                .stroke(section.accent.tint.opacity(0.14), lineWidth: 1)
        )
    }
}

private struct MoreLabDetailView: View {
    @Environment(\.dismiss) private var dismiss
    let section: MoreHubSection

    var body: some View {
        ZStack {
            AIscendBackdrop()
            DashboardAmbientLayer()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    HStack {
                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                                .frame(width: 40, height: 40)
                                .background(
                                    Circle()
                                        .fill(AIscendTheme.Colors.surfaceGlass)
                                )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Close \(section.title)")

                        Spacer(minLength: 0)
                    }

                    AIscendEditorialHeroCard(
                        eyebrow: section.heroEyebrow,
                        title: section.heroTitle,
                        subtitle: section.heroSubtitle,
                        accent: section.accent
                    ) {
                        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                            AIscendBadge(
                                title: "Coming soon",
                                symbol: "clock.fill",
                                style: .accent
                            )

                            ViewThatFits(in: .horizontal) {
                                HStack(spacing: AIscendTheme.Spacing.small) {
                                    AIscendStatChip(title: "Status", value: "Preview", symbol: "sparkles", accent: section.accent)
                                    AIscendStatChip(title: "Mode", value: section.modeLabel, symbol: section.symbol, accent: section.accent)
                                    AIscendStatChip(title: "Launch", value: "Soon", symbol: "arrow.up.right", accent: .dawn)
                                }

                                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                                    AIscendStatChip(title: "Status", value: "Preview", symbol: "sparkles", accent: section.accent)
                                    AIscendStatChip(title: "Mode", value: section.modeLabel, symbol: section.symbol, accent: section.accent)
                                    AIscendStatChip(title: "Launch", value: "Soon", symbol: "arrow.up.right", accent: .dawn)
                                }
                            }
                        }
                    }

                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: AIscendTheme.Spacing.small) {
                        ForEach(section.teasers) { teaser in
                            MoreHubTeaserCard(teaser: teaser)
                        }
                    }

                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                        AIscendBadge(
                            title: "Early preview",
                            symbol: "square.stack.fill",
                            style: .neutral
                        )

                        Text(section.previewTitle)
                            .aiscendTextStyle(.sectionTitle)

                        Text(section.previewBody)
                            .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)
                    }
                    .padding(AIscendTheme.Spacing.large)
                    .aiscendPanel(.hero)
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, AIscendTheme.Spacing.large)
                .padding(.bottom, AIscendTheme.Layout.floatingTabBarClearance)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
    }
}

private struct RoutineSlateMetric: View {
    let title: String
    let value: String
    let detail: String
    let accent: RoutineAccent

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
            Text(title)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)

            Text(value)
                .font(.system(size: 24, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)

            Text(detail)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.82))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(accent.tint.opacity(0.18), lineWidth: 1)
        )
    }
}

private struct RoutineStreakBadge: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let streakDays: Int
    let checkedInToday: Bool

    @State private var breathes = false
    @State private var pulses = false

    private var isAtRisk: Bool {
        !checkedInToday && streakDays > 0
    }

    private var accent: Color {
        if checkedInToday {
            return AIscendTheme.Colors.success
        }

        return isAtRisk ? AIscendTheme.Colors.accentAmber : AIscendTheme.Colors.accentGlow
    }

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.xSmall) {
            ZStack {
                Circle()
                    .fill(accent.opacity(breathes && !reduceMotion ? 0.28 : 0.16))
                    .frame(width: 25, height: 25)
                    .blur(radius: 4)

                Image(systemName: checkedInToday ? "flame.fill" : "flame")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.accentAmber)
            }

            Text("\(streakDays)")
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(AIscendTheme.Colors.textPrimary)

            if isAtRisk {
                Image(systemName: "exclamationmark")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(accent)
            }
        }
        .padding(.horizontal, AIscendTheme.Spacing.small)
        .padding(.vertical, 8)
        .background(
            Capsule(style: .continuous)
                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.88))
                .overlay(
                    LinearGradient(
                        colors: [
                            accent.opacity(checkedInToday ? 0.18 : 0.10),
                            .clear
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    .clipShape(Capsule(style: .continuous))
                )
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke(accent.opacity(isAtRisk ? 0.48 : 0.30), lineWidth: 1)
        )
        .shadow(color: accent.opacity(checkedInToday || isAtRisk ? 0.22 : 0.10), radius: breathes && !reduceMotion ? 16 : 10, x: 0, y: 0)
        .scaleEffect(pulses && !reduceMotion ? 1.045 : 1)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.8).repeatForever(autoreverses: true)) {
                breathes = true
            }
        }
        .onChange(of: streakDays) { oldValue, newValue in
            guard newValue > oldValue, !reduceMotion else { return }
            withAnimation(.spring(response: 0.22, dampingFraction: 0.62)) {
                pulses = true
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.26) {
                withAnimation(.easeOut(duration: 0.18)) {
                    pulses = false
                }
            }
        }
    }
}

private struct RoutineSlateProgressBar: View {
    let progress: Double

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shimmerOffset: CGFloat = -0.8

    private var clampedProgress: Double {
        min(max(progress, 0), 1)
    }

    private var progressGradient: LinearGradient {
        let colors: [Color]
        if clampedProgress >= 0.92 {
            colors = [
                AIscendTheme.Colors.accentMint,
                AIscendTheme.Colors.accentGlow,
                AIscendTheme.Colors.accentAmber
            ]
        } else if clampedProgress >= 0.55 {
            colors = [
                AIscendTheme.Colors.accentCyan,
                AIscendTheme.Colors.accentGlow,
                AIscendTheme.Colors.accentPrimary
            ]
        } else {
            colors = [
                AIscendTheme.Colors.accentPrimary,
                AIscendTheme.Colors.accentCyan
            ]
        }

        return LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing)
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.6))

                Capsule(style: .continuous)
                    .fill(progressGradient)
                    .frame(width: max(14, geometry.size.width * clampedProgress))
                    .overlay(alignment: .leading) {
                        if !reduceMotion {
                            Capsule(style: .continuous)
                                .fill(
                                    LinearGradient(
                                        colors: [
                                            .clear,
                                            Color.white.opacity(0.38),
                                            .clear
                                        ],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .frame(width: max(40, geometry.size.width * 0.22))
                                .offset(x: geometry.size.width * shimmerOffset)
                                .blendMode(.screen)
                        }
                    }
                    .clipShape(Capsule(style: .continuous))
                    .shadow(
                        color: AIscendTheme.Colors.accentGlow.opacity(clampedProgress >= 0.92 ? 0.36 : 0.18),
                        radius: clampedProgress >= 0.92 ? 14 : 8,
                        x: 0,
                        y: 0
                    )
            }
        }
        .frame(height: 10)
        .animation(reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.82), value: clampedProgress)
        .onAppear {
            guard !reduceMotion else {
                return
            }

            withAnimation(.linear(duration: 1.9).repeatForever(autoreverses: false)) {
                shimmerOffset = 1.12
            }
        }
    }
}

private struct ProfileSignalCard: View {
    let title: String
    let value: String
    let detail: String
    let accent: RoutineAccent

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
            Text(title)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)

            Text(value)
                .font(.system(size: 26, weight: .bold, design: .rounded))
                .foregroundStyle(AIscendTheme.Colors.textPrimary)

            Text(detail)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, AIscendTheme.Spacing.mediumLarge)
        .padding(.vertical, AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.86))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(accent.tint.opacity(0.16), lineWidth: 1)
        )
    }
}

private struct ProfileActionRow: View {
    let title: String
    let detail: String
    let symbol: String
    let accent: RoutineAccent
    var destructive: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: AIscendTheme.Spacing.medium) {
                AIscendIconOrb(symbol: symbol, accent: accent, size: 40)

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                        .foregroundStyle(destructive ? AIscendTheme.Colors.error : AIscendTheme.Colors.textPrimary)

                    Text(detail)
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                }

                Spacer(minLength: AIscendTheme.Spacing.small)

                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(AIscendTheme.Colors.textMuted)
            }
            .padding(.horizontal, AIscendTheme.Spacing.large)
            .padding(.vertical, AIscendTheme.Spacing.mediumLarge)
        }
        .buttonStyle(.plain)
    }
}

private struct ProfileActionDivider: View {
    var body: some View {
        Rectangle()
            .fill(AIscendTheme.Colors.borderSubtle)
            .frame(height: 1)
            .padding(.horizontal, AIscendTheme.Spacing.large)
    }
}

struct RoutineBlueprintView: View {
    @Bindable var model: AppModel
    @ObservedObject var dailyCheckInStore: DailyCheckInStore
    @ObservedObject var badgeManager: BadgeManager
    let onOpenCheckIn: () -> Void
    let onOpenConsistency: () -> Void

    var body: some View {
        ZStack {
            AIscendBackdrop()
            DashboardAmbientLayer()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xLarge) {
                    blueprintHero
                    consistencyPanel
                    intentionPanel
                    anchorPanel
                    routineSections
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, AIscendTheme.Spacing.large)
                .padding(.bottom, AIscendTheme.Layout.floatingTabBarClearance)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private var consistencyPanel: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            AIscendSectionHeader(
                eyebrow: "Consistency",
                title: dailyCheckInStore.hasCheckedInToday ? "Today's chain is protected" : "Today's chain is still open",
                subtitle: "AIScend keeps the routine tied to a daily accountability loop so the plan feels lived, not just admired."
            )

            HStack(spacing: AIscendTheme.Spacing.small) {
                AIscendMetricCard(
                    title: "Current streak",
                    value: "\(dailyCheckInStore.snapshot.currentStreak)d",
                    detail: dailyCheckInStore.snapshot.motivationalLine,
                    symbol: dailyCheckInStore.hasCheckedInToday ? "checkmark.seal.fill" : "flame.fill",
                    accent: .sky,
                    highlighted: true
                )
                AIscendMetricCard(
                    title: "Badges",
                    value: "\(badgeManager.earnedCount)",
                    detail: "Quiet status markers earned through follow-through.",
                    symbol: "sparkles",
                    accent: .mint
                )
            }

            HStack(spacing: AIscendTheme.Spacing.small) {
                Button(action: onOpenCheckIn) {
                    AIscendButtonLabel(
                        title: dailyCheckInStore.hasCheckedInToday ? "Review Daily Check-In" : "Complete Daily Check-In",
                        leadingSymbol: "calendar.badge.checkmark"
                    )
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))

                Button(action: onOpenConsistency) {
                    AIscendButtonLabel(title: "Open Streaks", leadingSymbol: "flame.fill")
                }
                .buttonStyle(AIscendButtonStyle(variant: .secondary))
            }

            Button {
                withAnimation(AIscendTheme.Motion.reveal) {
                    model.resetOnboarding()
                }
            } label: {
                AIscendButtonLabel(title: "Refine routine", leadingSymbol: "slider.horizontal.3")
            }
            .buttonStyle(AIscendButtonStyle(variant: .secondary))
        }
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel(.elevated)
    }

    private var blueprintHero: some View {
        AIscendEditorialHeroCard(
            eyebrow: "Routine blueprint",
            title: "Your current operating structure",
            subtitle: "AIScend is applying the following routine model. Refine onboarding any time you want to alter the tempo or intent.",
            accent: .sky
        ) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: AIscendTheme.Spacing.small) {
                    AIscendStatChip(title: "Focus", value: model.profile.focusTrack.title, symbol: model.profile.focusTrack.symbol, accent: .sky)
                    AIscendStatChip(title: "Wake", value: model.profile.wakeLabel, symbol: "alarm.fill", accent: .dawn)
                    AIscendStatChip(title: "Anchors", value: "\(max(model.profile.anchors.count, 1)) active", symbol: "sparkles.rectangle.stack", accent: .mint)
                }

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                    AIscendStatChip(title: "Focus", value: model.profile.focusTrack.title, symbol: model.profile.focusTrack.symbol, accent: .sky)
                    AIscendStatChip(title: "Wake", value: model.profile.wakeLabel, symbol: "alarm.fill", accent: .dawn)
                    AIscendStatChip(title: "Anchors", value: "\(max(model.profile.anchors.count, 1)) active", symbol: "sparkles.rectangle.stack", accent: .mint)
                }
            }
        }
    }

    private var intentionPanel: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            AIscendSectionHeader(
                eyebrow: "Intent",
                title: "What the system is optimized around",
                subtitle: model.profile.intention
            )

            HStack(spacing: AIscendTheme.Spacing.small) {
                compactMetric(
                    title: "Identity",
                    value: model.profile.displayName,
                    symbol: "figure.hiking"
                )
                compactMetric(
                    title: "Wake-up",
                    value: model.profile.wakeLabel,
                    symbol: "clock.fill"
                )
            }
        }
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel(.elevated)
    }

    private var anchorPanel: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            AIscendSectionHeader(
                eyebrow: "Anchors",
                title: "Stability drivers",
                subtitle: "These are the habit anchors currently supporting the operating model."
            )

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: AIscendTheme.Spacing.small) {
                ForEach(model.profile.anchors, id: \.self) { anchor in
                    AIscendCapsule(title: anchor.title, symbol: anchor.symbol, isActive: true)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, AIscendTheme.Spacing.xSmall)
                }
            }

            if model.profile.anchors.isEmpty {
                Text("No anchors are active yet.")
                    .aiscendTextStyle(.secondaryBody)
            }
        }
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel(.standard)
    }

    private var routineSections: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            AIscendSectionHeader(
                eyebrow: "Flow",
                title: "How the day is sequenced",
                subtitle: "Each section below maps the current operating mode into a concrete cadence."
            )

            ForEach(model.routineSections) { section in
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                    HStack {
                        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                            Text(section.title)
                                .aiscendTextStyle(.sectionTitle)

                            Text(section.subtitle)
                                .aiscendTextStyle(.body)
                        }

                        Spacer()

                        AIscendBadge(
                            title: "\(section.steps.count) steps",
                            symbol: "list.number",
                            style: .neutral
                        )
                    }

                    ForEach(Array(section.steps.enumerated()), id: \.element.id) { index, step in
                        routineStepRow(
                            step: step,
                            index: index + 1,
                            isLast: index == section.steps.count - 1
                        )
                    }
                }
                .padding(AIscendTheme.Spacing.large)
                .aiscendPanel(.standard)
            }
        }
    }

    private func compactMetric(title: String, value: String, symbol: String) -> some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            AIscendIconOrb(symbol: symbol, accent: .dawn, size: 38)

            Text(title)
                .aiscendTextStyle(.caption)

            Text(value)
                .aiscendTextStyle(.cardTitle)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AIscendTheme.Spacing.mediumLarge)
        .aiscendPanel(.muted)
    }

    private func routineStepRow(step: RoutineStep, index: Int, isLast: Bool) -> some View {
        HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
            VStack(spacing: 0) {
                ZStack {
                    Circle()
                        .fill(step.accent.gradient.opacity(0.24))
                        .frame(width: 34, height: 34)

                    Text("\(index)")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
                }

                if !isLast {
                    RoundedRectangle(cornerRadius: 999, style: .continuous)
                        .fill(step.accent.tint.opacity(0.22))
                        .frame(width: 2, height: 34)
                        .padding(.top, AIscendTheme.Spacing.xSmall)
                }
            }

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                HStack(spacing: AIscendTheme.Spacing.small) {
                    AIscendIconOrb(symbol: step.symbol, accent: step.accent, size: 38)

                    Text(step.title)
                        .aiscendTextStyle(.cardTitle)
                }

                Text(step.detail)
                    .aiscendTextStyle(.body)
            }

            Spacer()
        }
        .padding(AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.68))
                .overlay(
                    RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                        .fill(Color.white.opacity(0.02))
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }
}

struct AccountView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var model: AppModel
    @Bindable var session: AuthSessionStore
    @ObservedObject var dailyCheckInStore: DailyCheckInStore
    @ObservedObject var badgeManager: BadgeManager
    @ObservedObject var notificationManager: NotificationManager
    @State private var showingDailyCheckIn = false
    @State private var showingStreaks = false
    @State private var draftName = ""
    @State private var draftIntention = ""
    @State private var draftWakeTime = Date.now
    @State private var draftFocusTrack: FocusTrack = .momentum
    @State private var draftAnchors: [HabitAnchor] = []
    @State private var selectedAvatarItem: PhotosPickerItem?
    @State private var profileMessage: String?
    @State private var isSavingProfile = false
    @State private var isDeletingAccount = false
    @State private var showingAccountExitForm = false
    @State private var showingFaceDataDisclosure = false
    @State private var showingNotificationSettings = false
    @State private var showingReferralDashboard = false
    @State private var hasHydratedProfileEditor = false
    @State private var subscriptionQuota: AIscendChatQuota = .unknown
    @State private var isLoadingSubscription = true
    @State private var scanArchive: [PersistedScanRecord] = []
    @State private var isLoadingScanStats = true
    @State private var activePremiumPaywall: AIScendPremiumPaywallPresentation?
    @StateObject private var premiumAccessManager = PremiumAccessManager.shared

    var body: some View {
        ZStack {
            AIscendBackdrop()
            DashboardAmbientLayer()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    topBar
                    profileIdentitySection
                    profileSubscriptionSection
                    profileScanStatsSection
                    profileProgressSection
                    profileSettingsSection
                    profilePrivacySection
                    profileLogoutSection

                    if let errorMessage = session.errorMessage {
                        profileMessageSection(title: "Auth status", message: errorMessage)
                    } else if let configurationMessage = session.configurationMessage {
                        profileMessageSection(title: "Firebase setup", message: configurationMessage)
                    }
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, AIscendTheme.Spacing.large)
                .padding(.bottom, AIscendTheme.Layout.floatingTabBarClearance)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task {
            await notificationManager.refreshAuthorizationStatus()
            hydrateProfileEditorIfNeeded()
            await premiumAccessManager.refresh(userID: session.user?.id, email: session.user?.email)
            await refreshProfileStatus()
        }
        .onChange(of: selectedAvatarItem) { _, newValue in
            guard let newValue else {
                return
            }

            Task {
                await importAvatar(from: newValue)
            }
        }
        .sheet(isPresented: $showingDailyCheckIn) {
            DailyCheckInView(
                dailyCheckInStore: dailyCheckInStore,
                badgeManager: badgeManager,
                notificationManager: notificationManager,
                isPremium: premiumAccessManager.isPremium,
                onComplete: {},
                onRequestPremiumFeature: { feature, _ in
                    activePremiumPaywall = AIScendPremiumPaywallPresentation(
                        variant: feature.paywallVariant,
                        offer: feature.paywallOffer
                    )
                },
                onDismiss: { showingDailyCheckIn = false }
            )
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showingStreaks) {
            StreaksView(
                dailyCheckInStore: dailyCheckInStore,
                badgeManager: badgeManager,
                notificationManager: notificationManager,
                onOpenCheckIn: {
                    showingStreaks = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
                        showingDailyCheckIn = true
                    }
                },
                onDismiss: { showingStreaks = false }
            )
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showingFaceDataDisclosure) {
            FaceDataDisclosureView(
                onRequestDeletion: {
                    showingFaceDataDisclosure = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
                        showingAccountExitForm = true
                    }
                }
            )
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showingNotificationSettings) {
            NotificationSettingsView(notificationManager: notificationManager)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .fullScreenCover(isPresented: $showingReferralDashboard) {
            ReferralDashboardView()
        }
        .fullScreenCover(isPresented: $showingAccountExitForm) {
            AccountExitFormView(
                isPremium: hasPremiumAccess,
                currentPlanDetail: currentPlanDetail,
                primaryEmail: primaryEmail,
                isDeletingAccount: isDeletingAccount,
                onOpenSubscriptionManagement: {
                    premiumAccessManager.openManageSubscriptions()
                },
                onDeleteAccount: {
                    await deleteAccount()
                }
            )
            .preferredColorScheme(.dark)
        }
        .fullScreenCover(item: $activePremiumPaywall) { presentation in
            AIScendPremiumPaywallView(
                variant: presentation.variant,
                offer: presentation.offer,
                baseplate: presentation.baseplate,
                isDismissable: presentation.isDismissable,
                onDismiss: {
                    activePremiumPaywall = nil
                },
                onPurchase: { productId in
                    if await premiumAccessManager.purchase(productID: productId) {
                        activePremiumPaywall = nil
                        await refreshProfileStatus()
                        return true
                    }
                    return false
                },
                onRestore: {
                    if await premiumAccessManager.restorePurchases() {
                        activePremiumPaywall = nil
                        await refreshProfileStatus()
                        return true
                    }
                    await refreshProfileStatus()
                    return false
                }
            )
        }
    }

    private var topBar: some View {
        HStack(alignment: .center, spacing: AIscendTheme.Spacing.small) {
            AIscendTopBarButton(symbol: "chevron.left", action: { dismiss() })

            AIscendBadge(
                title: "Profile",
                symbol: "person.crop.circle.fill",
                style: .neutral
            )

            Spacer(minLength: 0)
        }
    }

    private var profileIdentitySection: some View {
        ProfileSectionCard(
            eyebrow: "Identity",
            title: displayName,
            subtitle: primaryEmail,
            symbol: "person.crop.circle.fill",
            accent: .sky,
            tone: .hero
        ) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                HStack(alignment: .center, spacing: AIscendTheme.Spacing.mediumLarge) {
                    ProfileAvatarView(
                        localURL: model.profileAvatarURL,
                        remoteURL: session.user?.photoURL,
                        initials: session.user?.initials ?? String(model.profile.displayName.prefix(2)).uppercased(),
                        size: 76
                    )

                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                        ProfileStatusPill(
                            title: session.user == nil ? "Local profile" : "Signed in",
                            symbol: session.user == nil ? "iphone" : "checkmark.seal.fill",
                            accent: session.user == nil ? .dawn : .mint
                        )

                        Text(session.providerSummary)
                            .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                            .lineLimit(2)

                        Text("Your account identity, routine preferences, and private progress live here.")
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                            .lineLimit(3)
                    }
                }

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: AIscendTheme.Spacing.small) {
                        PhotosPicker(selection: $selectedAvatarItem, matching: .images) {
                            AIscendButtonLabel(title: "Change photo", leadingSymbol: "photo.badge.plus")
                        }
                        .buttonStyle(AIscendButtonStyle(variant: .secondary))

                        if model.profileAvatarURL != nil {
                            Button {
                                model.removeProfileAvatar()
                                profileMessage = "Profile photo removed."
                            } label: {
                                AIscendButtonLabel(title: "Remove", leadingSymbol: "trash")
                            }
                            .buttonStyle(AIscendButtonStyle(variant: .ghost))
                        }
                    }

                    VStack(spacing: AIscendTheme.Spacing.small) {
                        PhotosPicker(selection: $selectedAvatarItem, matching: .images) {
                            AIscendButtonLabel(title: "Change photo", leadingSymbol: "photo.badge.plus")
                        }
                        .buttonStyle(AIscendButtonStyle(variant: .secondary))

                        if model.profileAvatarURL != nil {
                            Button {
                                model.removeProfileAvatar()
                                profileMessage = "Profile photo removed."
                            } label: {
                                AIscendButtonLabel(title: "Remove photo", leadingSymbol: "trash")
                            }
                            .buttonStyle(AIscendButtonStyle(variant: .ghost))
                        }
                    }
                }

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                    Text("Display name")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentGlow)

                    TextField("Your name", text: $draftName)
                        .textInputAutocapitalization(.words)
                        .disableAutocorrection(true)
                        .aiscendInputField()
                }

                if let profileMessage {
                    Text(profileMessage)
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentGlow)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

            }
        }
    }

    private var profileSubscriptionSection: some View {
        ProfileSectionCard(
            eyebrow: "Subscription",
            title: hasPremiumAccess ? "Premium layer active" : "Free layer",
            subtitle: subscriptionDetail,
            symbol: hasPremiumAccess ? "crown.fill" : "lock.open.fill",
            accent: hasPremiumAccess ? .sky : .dawn,
            tone: hasPremiumAccess ? .hero : .standard
        ) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                if isLoadingSubscription {
                    ProfileLoadingRows()
                } else {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: AIscendTheme.Spacing.small) {
                            ProfileMetricTile(
                                title: "Status",
                                value: hasPremiumAccess ? "Premium" : "Free",
                                detail: hasPremiumAccess ? "Full access signal" : "Preview access",
                                symbol: hasPremiumAccess ? "crown.fill" : "person.fill",
                                accent: hasPremiumAccess ? .sky : .dawn
                            )

                            ProfileMetricTile(
                                title: "Advisor",
                                value: subscriptionQuota.compactLabel,
                                detail: subscriptionQuota.sourceDescription ?? "Current account limits",
                                symbol: "message.fill",
                                accent: .mint
                            )
                        }

                        VStack(spacing: AIscendTheme.Spacing.small) {
                            ProfileMetricTile(
                                title: "Status",
                                value: hasPremiumAccess ? "Premium" : "Free",
                                detail: hasPremiumAccess ? "Full access signal" : "Preview access",
                                symbol: hasPremiumAccess ? "crown.fill" : "person.fill",
                                accent: hasPremiumAccess ? .sky : .dawn
                            )

                            ProfileMetricTile(
                                title: "Advisor",
                                value: subscriptionQuota.compactLabel,
                                detail: subscriptionQuota.sourceDescription ?? "Current account limits",
                                symbol: "message.fill",
                                accent: .mint
                            )
                        }
                    }

                    subscriptionPlanSummary
                }

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: AIscendTheme.Spacing.small) {
                        premiumActionButtons
                    }

                    VStack(spacing: AIscendTheme.Spacing.small) {
                        premiumActionButtons
                    }
                }

                #if DEBUG
                debugEntitlementStateCard
                #endif
            }
        }
    }

    private var profileScanStatsSection: some View {
        ProfileSectionCard(
            eyebrow: "Scan stats",
            title: "Archive signal",
            subtitle: latestScanSubtitle,
            symbol: "viewfinder.circle.fill",
            accent: .mint
        ) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                if isLoadingScanStats {
                    ProfileLoadingRows()
                } else if scanArchive.isEmpty {
                    ProfileEmptyState(
                        title: "No scans archived yet",
                        detail: "Run your first scan to build a private baseline and start tracking the read over time.",
                        symbol: "viewfinder"
                    )
                } else {
                    LazyVGrid(columns: profileMetricColumns, spacing: AIscendTheme.Spacing.small) {
                        ProfileMetricTile(
                            title: "Scans",
                            value: "\(scanArchive.count)",
                            detail: "Account archive",
                            symbol: "tray.full.fill",
                            accent: .sky
                        )
                        ProfileMetricTile(
                            title: "Latest",
                            value: latestScoreText,
                            detail: latestScan?.tierTitle ?? "No score",
                            symbol: "sparkles.rectangle.stack.fill",
                            accent: .dawn
                        )
                        ProfileMetricTile(
                            title: "Best",
                            value: bestScoreText,
                            detail: "Highest archived score",
                            symbol: "arrow.up.right",
                            accent: .mint
                        )
                        ProfileMetricTile(
                            title: "Access",
                            value: latestScan?.accessLevel.profileTitle ?? "None",
                            detail: latestScanDateText,
                            symbol: latestScan?.accessLevel == .premium ? "crown.fill" : "lock.open.fill",
                            accent: latestScan?.accessLevel == .premium ? .sky : .dawn
                        )
                    }
                }
            }
        }
    }

    private var premiumActionButtons: some View {
        Group {
            Button {
                activePremiumPaywall = AIScendPremiumPaywallPresentation(variant: .progress)
                AIScendPaywallAnalytics.track(
                    hasPremiumAccess ? "settings_change_premium_plan" : "settings_upgrade_to_premium",
                    params: ["access_plan": hasPremiumAccess ? "premium" : "free"]
                )
            } label: {
                AIscendButtonLabel(
                    title: hasPremiumAccess ? "Change Plan" : "Choose Premium Plan",
                    leadingSymbol: hasPremiumAccess ? "arrow.triangle.2.circlepath" : "crown.fill"
                )
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))

            Button {
                premiumAccessManager.openManageSubscriptions()
            } label: {
                AIscendButtonLabel(title: "Manage Apple Plan", leadingSymbol: "person.crop.circle.badge.checkmark")
            }
            .buttonStyle(AIscendButtonStyle(variant: .secondary))

            if hasPremiumAccess {
                Button {
                    showingAccountExitForm = true
                } label: {
                    AIscendButtonLabel(title: "Cancel Subscription", leadingSymbol: "xmark.circle.fill")
                }
                .buttonStyle(AIscendButtonStyle(variant: .ghost))
            }

            Button {
                Task {
                    _ = await premiumAccessManager.restorePurchases()
                    await refreshProfileStatus()
                }
            } label: {
                AIscendButtonLabel(title: "Restore Purchases", leadingSymbol: "arrow.clockwise")
            }
            .buttonStyle(AIscendButtonStyle(variant: .ghost))
        }
    }

    private var subscriptionPlanSummary: some View {
        VStack(spacing: AIscendTheme.Spacing.small) {
            ProfileInfoRow(
                title: "Current plan",
                detail: currentPlanDetail,
                symbol: hasPremiumAccess ? "crown.fill" : "lock.open.fill",
                accent: hasPremiumAccess ? .sky : .dawn
            )

            if hasPremiumAccess {
                ProfileInfoRow(
                    title: "Renews",
                    detail: premiumRenewalDetail,
                    symbol: "calendar.badge.clock",
                    accent: .mint
                )
            }
        }
    }

    #if DEBUG
    private var debugEntitlementStateCard: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            Text("DEBUG Entitlement")
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentGlow)

            ProfileInfoRow(
                title: "StoreKit",
                detail: "\(premiumAccessManager.subscriptionStatus.rawValue) · \(premiumAccessManager.isPremium ? "Premium" : "Free")",
                symbol: "shippingbox.fill",
                accent: .sky
            )

            ProfileInfoRow(
                title: "Product",
                detail: premiumAccessManager.premiumProductID ?? "No verified entitlement",
                symbol: "tag.fill",
                accent: .mint
            )

            ProfileInfoRow(
                title: "Scans left",
                detail: premiumAccessManager.scansLeft.map(String.init) ?? "Unknown",
                symbol: "viewfinder",
                accent: .dawn
            )
        }
        .padding(AIscendTheme.Spacing.medium)
        .aiscendPanel(.muted)
    }
    #endif

    private var profileProgressSection: some View {
        ProfileSectionCard(
            eyebrow: "Progress",
            title: "Streak and routine summary",
            subtitle: dailyCheckInStore.snapshot.statusTitle,
            symbol: dailyCheckInStore.hasCheckedInToday ? "checkmark.seal.fill" : "flame.fill",
            accent: .dawn
        ) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                LazyVGrid(columns: profileMetricColumns, spacing: AIscendTheme.Spacing.small) {
                    ProfileMetricTile(
                        title: "Current streak",
                        value: "\(dailyCheckInStore.snapshot.currentStreak)d",
                        detail: dailyCheckInStore.hasCheckedInToday ? "Protected today" : "Open today",
                        symbol: "flame.fill",
                        accent: .dawn
                    )
                    ProfileMetricTile(
                        title: "Best streak",
                        value: "\(dailyCheckInStore.snapshot.bestStreak)d",
                        detail: "\(dailyCheckInStore.snapshot.totalCheckIns) check-ins",
                        symbol: "scope",
                        accent: .mint
                    )
                    ProfileMetricTile(
                        title: "Routine",
                        value: model.progressLabel,
                        detail: "\(model.completedRoutineCount) of \(model.totalRoutineCount) steps",
                        symbol: "square.grid.2x2.fill",
                        accent: .sky
                    )
                    ProfileMetricTile(
                        title: "Badges",
                        value: "\(badgeManager.earnedCount)",
                        detail: badgeManager.earnedBadges.first?.title ?? "No badges yet",
                        symbol: "sparkles",
                        accent: .mint
                    )
                }

                ProfileWeeklyProgressStrip(
                    title: "7-day check-in rate",
                    completed: dailyCheckInStore.completionCount(days: 7),
                    total: 7
                )

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: AIscendTheme.Spacing.small) {
                        Button {
                            showingDailyCheckIn = true
                        } label: {
                            AIscendButtonLabel(
                                title: dailyCheckInStore.hasCheckedInToday ? "Review Check-In" : "Complete Check-In",
                                leadingSymbol: "calendar.badge.checkmark"
                            )
                        }
                        .buttonStyle(AIscendButtonStyle(variant: .primary))

                        Button {
                            showingStreaks = true
                        } label: {
                            AIscendButtonLabel(title: "Open Streaks", leadingSymbol: "flame.fill")
                        }
                        .buttonStyle(AIscendButtonStyle(variant: .secondary))
                    }

                    VStack(spacing: AIscendTheme.Spacing.small) {
                        Button {
                            showingDailyCheckIn = true
                        } label: {
                            AIscendButtonLabel(
                                title: dailyCheckInStore.hasCheckedInToday ? "Review Check-In" : "Complete Check-In",
                                leadingSymbol: "calendar.badge.checkmark"
                            )
                        }
                        .buttonStyle(AIscendButtonStyle(variant: .primary))

                        Button {
                            showingStreaks = true
                        } label: {
                            AIscendButtonLabel(title: "Open Streaks", leadingSymbol: "flame.fill")
                        }
                        .buttonStyle(AIscendButtonStyle(variant: .secondary))
                    }
                }
            }
        }
    }

    private var profileSettingsSection: some View {
        ProfileSectionCard(
            eyebrow: "Settings",
            title: "Routine controls",
            subtitle: "Keep the account surface clean and the daily system tuned.",
            symbol: "slider.horizontal.3",
            accent: .sky
        ) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                Button {
                    showingReferralDashboard = true
                } label: {
                    ProfileActionButton(
                        title: "Invite Friends",
                        detail: "Earn Premium, badges, profile glow, themes, and ambassador status.",
                        symbol: "gift.fill",
                        accent: .sky
                    )
                }
                .buttonStyle(.plain)

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                    Text("Climb statement")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentGlow)

                    TextEditor(text: $draftIntention)
                        .scrollContentBackground(.hidden)
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .font(.system(size: 15, weight: .regular))
                        .frame(minHeight: 86)
                        .padding(AIscendTheme.Spacing.small)
                        .background(
                            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                                .fill(AIscendTheme.Colors.fieldFill)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
                        )
                }

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                    ProfileInfoRow(
                        title: "Wake-up time",
                        detail: model.profile.wakeLabel,
                        symbol: "alarm.fill",
                        accent: .dawn
                    ) {
                        DatePicker(
                            "Wake-up time",
                            selection: $draftWakeTime,
                            displayedComponents: .hourAndMinute
                        )
                        .labelsHidden()
                    }

                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                        Text("Focus track")
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentGlow)

                        Picker("Focus track", selection: $draftFocusTrack) {
                            ForEach(FocusTrack.allCases) { track in
                                Text(track.title).tag(track)
                            }
                        }
                        .pickerStyle(.segmented)

                        Text(draftFocusTrack.routinePrompt)
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)
                    }
                    .padding(AIscendTheme.Spacing.medium)
                    .aiscendPanel(.muted)
                }

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                    Text("Habit anchors")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentGlow)

                    LazyVGrid(columns: profileMetricColumns, spacing: AIscendTheme.Spacing.small) {
                        ForEach(HabitAnchor.allCases) { anchor in
                            Button {
                                toggleDraftAnchor(anchor)
                            } label: {
                                ProfileAnchorChip(
                                    title: anchor.title,
                                    symbol: anchor.symbol,
                                    isSelected: draftAnchors.contains(anchor)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                Button {
                    Task {
                        await saveProfile()
                    }
                } label: {
                    AIscendButtonLabel(
                        title: isSavingProfile ? "Saving Profile" : "Save Profile",
                        leadingSymbol: "checkmark.circle.fill"
                    )
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
                .disabled(isSavingProfile)
            }
        }
    }

    private var profilePrivacySection: some View {
        ProfileSectionCard(
            eyebrow: "Privacy & security",
            title: "Account controls",
            subtitle: session.user == nil ? "Local profile mode" : "Firebase-authenticated session",
            symbol: "lock.shield.fill",
            accent: .mint
        ) {
            VStack(spacing: AIscendTheme.Spacing.small) {
                ProfileInfoRow(
                    title: "Provider",
                    detail: session.providerSummary,
                    symbol: "person.badge.key.fill",
                    accent: .sky
                )

                Button {
                    showingNotificationSettings = true
                } label: {
                    ProfileInfoRow(
                        title: "Notifications",
                        detail: "\(notificationManager.preferences.enabledCount) active · \(notificationManager.authorizationState.badgeTitle)",
                        symbol: "bell.badge.fill",
                        accent: .dawn
                    )
                }
                .buttonStyle(.plain)

                ProfileInfoRow(
                    title: "Local data",
                    detail: "Profile settings, streaks, and archived scan summaries stay on this device unless synced by an app feature.",
                    symbol: "iphone.gen3",
                    accent: .mint
                )

                Button {
                    showingFaceDataDisclosure = true
                } label: {
                    ProfileActionButton(
                        title: "Face data & AI processing",
                        detail: "See what scan data is collected, where it is processed, retention, and deletion options.",
                        symbol: "faceid",
                        accent: .mint
                    )
                }
                .buttonStyle(.plain)

                Button {
                    withAnimation(AIscendTheme.Motion.reveal) {
                        model.resetOnboarding()
                    }
                } label: {
                    ProfileActionButton(title: "Refine onboarding", detail: "Retune goals and first-run preferences.", symbol: "slider.horizontal.3", accent: .sky)
                }
                .buttonStyle(.plain)

                Button {
                    withAnimation(AIscendTheme.Motion.reveal) {
                        model.resetRoutineProgress()
                    }
                } label: {
                    ProfileActionButton(title: "Reset today's progress", detail: "Clear only the current routine completion state.", symbol: "arrow.counterclockwise", accent: .dawn)
                }
                .buttonStyle(.plain)

                Button {
                    showingAccountExitForm = true
                } label: {
                    ProfileActionButton(
                        title: isDeletingAccount ? "Deleting account" : "Delete Account",
                        detail: "Settings > Account > Delete Account. Initiate permanent account deletion in-app.",
                        symbol: "trash.fill",
                        accent: .dawn,
                        destructive: true
                    )
                }
                .buttonStyle(.plain)
                .disabled(isDeletingAccount || session.isPerformingAuthAction)
                .accessibilityIdentifier("profile-delete-account-button")
            }
        }
    }

    private var profileLogoutSection: some View {
        Button {
            session.signOut()
        } label: {
            HStack(spacing: AIscendTheme.Spacing.medium) {
                Image(systemName: "rectangle.portrait.and.arrow.right")
                    .font(.system(size: 17, weight: .bold))

                Text("Log out")
                    .aiscendTextStyle(.buttonLabel, color: AIscendTheme.Colors.textPrimary)

                Spacer()
            }
            .padding(AIscendTheme.Spacing.large)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                    .fill(AIscendTheme.Colors.error.opacity(0.14))
            )
            .overlay(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                    .stroke(AIscendTheme.Colors.error.opacity(0.32), lineWidth: AIscendTheme.Stroke.thin)
            )
        }
        .buttonStyle(.plain)
    }

    private var displayName: String {
        let value = session.user?.displayName ?? model.profile.displayName
        let trimmedValue = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedValue.isEmpty ? "AIScend profile" : trimmedValue
    }

    private var primaryEmail: String {
        let value = session.user?.email ?? ""
        let trimmedValue = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedValue.isEmpty ? "Local profile mode" : trimmedValue
    }

    private var hasPremiumAccess: Bool {
        premiumAccessManager.isPremium
    }

    private var subscriptionDetail: String {
        if isLoadingSubscription {
            return "Checking account access..."
        }

        return hasPremiumAccess
            ? "Full advisor and results access is active."
            : "Preview access is active with upgrade paths available."
    }

    private var currentPlanDetail: String {
        guard hasPremiumAccess else {
            return "Free preview access. Choose a weekly or yearly Premium plan when you are ready."
        }

        let planName = readablePremiumPlanName(from: premiumAccessManager.premiumProductID)
        let status = premiumAccessManager.subscriptionStatus.rawValue.capitalized
        return "\(planName) · \(status)"
    }

    private var premiumRenewalDetail: String {
        guard let expiresAt = premiumAccessManager.premiumExpiresAt else {
            return "Managed by Apple. Open plan management to change, cancel, or confirm billing."
        }

        return "Next billing checkpoint \(expiresAt.formatted(date: .abbreviated, time: .omitted))."
    }

    private func readablePremiumPlanName(from productID: String?) -> String {
        guard let productID else {
            return "Premium"
        }

        let normalizedProductID = productID.lowercased()
        if normalizedProductID.contains("year") {
            return "Premium Yearly"
        }

        if normalizedProductID.contains("week") {
            return "Premium Weekly"
        }

        if normalizedProductID.contains("month") {
            return "Premium Monthly"
        }

        return "Premium"
    }

    private var latestScan: PersistedScanRecord? {
        scanArchive
            .filter(\.isDisplayable)
            .max { lhs, rhs in
                (lhs.savedAt ?? .distantPast) < (rhs.savedAt ?? .distantPast)
            }
    }

    private var bestScan: PersistedScanRecord? {
        scanArchive
            .filter(\.isDisplayable)
            .max { lhs, rhs in
                lhs.overallScore < rhs.overallScore
            }
    }

    private var latestScanSubtitle: String {
        guard let latestScan else {
            return "No archived scans yet."
        }

        return "Latest result saved \(formattedScanDate(latestScan.savedAt))."
    }

    private var latestScoreText: String {
        scoreText(latestScan?.overallScore)
    }

    private var bestScoreText: String {
        scoreText(bestScan?.overallScore)
    }

    private var latestScanDateText: String {
        formattedScanDate(latestScan?.savedAt)
    }

    private var profileMetricColumns: [GridItem] {
        [
            GridItem(.flexible(), spacing: AIscendTheme.Spacing.small),
            GridItem(.flexible(), spacing: AIscendTheme.Spacing.small)
        ]
    }

    private func profileMessageSection(title: String, message: String) -> some View {
        messagePanel(title: title, message: message)
    }

    private func formattedScanDate(_ date: Date?) -> String {
        guard let date else {
            return "No scan date"
        }

        return date.formatted(date: .abbreviated, time: .shortened)
    }

    private func scoreText(_ value: Double?) -> String {
        guard let value, value.isFinite else {
            return "Scan needed"
        }

        return "\(Int(value.rounded()))"
    }

    private func refreshProfileStatus() async {
        // Performance: profile data is fetched from task scope instead of from body/onAppear loops.
        async let archive = ScanResultsRepository().loadPersistedArchive()
        async let repositoryQuota = AIscendChatRepository().loadQuota(
            for: session.user?.email,
            userID: session.user?.id
        )
        async let authQuota = AIscendChatService().loadAuthQuotaSnapshot()

        let loadedArchive = await archive
            .filter(\.isDisplayable)
            .sorted { lhs, rhs in
                (lhs.savedAt ?? .distantPast) > (rhs.savedAt ?? .distantPast)
            }
        let resolvedQuota = mergeQuota(repository: await repositoryQuota, auth: await authQuota)

        scanArchive = loadedArchive
        subscriptionQuota = resolvedQuota
        if premiumAccessManager.isPremium {
            subscriptionQuota.isPremium = true
        }
        isLoadingScanStats = false
        isLoadingSubscription = false
    }

    private func mergeQuota(repository: AIscendChatQuota, auth: AIscendChatQuota) -> AIscendChatQuota {
        var merged = repository
        merged.isPremium = repository.isPremium || auth.isPremium

        if merged.remainingChats == nil {
            merged.remainingChats = auth.remainingChats
        }

        if merged.monthlyLimit == nil {
            merged.monthlyLimit = auth.monthlyLimit
        }

        if merged.usedChats == nil {
            merged.usedChats = auth.usedChats
        }

        merged.trialEligible = repository.trialEligible && auth.trialEligible

        if merged.sourceDescription == nil {
            merged.sourceDescription = auth.sourceDescription
        }

        return merged
    }

    private var userPanel: some View {
        AIscendEditorialHeroCard(
            eyebrow: "Profile hub",
            title: session.user?.displayName ?? model.profile.displayName,
            subtitle: session.user?.subtitle ?? "Local profile",
            accent: .sky
        ) {
            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                HStack(alignment: .top, spacing: AIscendTheme.Spacing.mediumLarge) {
                    ProfileAvatarView(
                        localURL: model.profileAvatarURL,
                        remoteURL: session.user?.photoURL,
                        initials: session.user?.initials ?? String(model.profile.displayName.prefix(2)).uppercased()
                    )

                    VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                        Text(session.providerSummary)
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentGlow)

                        Text("A cleaner identity surface for your account, routine posture, and personal operating settings.")
                            .aiscendTextStyle(.body, color: AIscendTheme.Colors.textSecondary)

                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: AIscendTheme.Spacing.small) {
                                AIscendStatChip(title: "Mode", value: model.profile.focusTrack.title, symbol: model.profile.focusTrack.symbol, accent: .sky)
                                AIscendStatChip(title: "Wake", value: model.profile.wakeLabel, symbol: "alarm.fill", accent: .dawn)
                            }

                            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                                AIscendStatChip(title: "Mode", value: model.profile.focusTrack.title, symbol: model.profile.focusTrack.symbol, accent: .sky)
                                AIscendStatChip(title: "Wake", value: model.profile.wakeLabel, symbol: "alarm.fill", accent: .dawn)
                            }
                        }
                    }
                }

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                    Text("Climb statement")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentGlow)

                    Text(model.profile.intention)
                        .aiscendTextStyle(.body, color: AIscendTheme.Colors.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(AIscendTheme.Spacing.mediumLarge)
                        .background(
                            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.78))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
                        )
                }

                HStack(spacing: AIscendTheme.Spacing.small) {
                    PhotosPicker(selection: $selectedAvatarItem, matching: .images) {
                        AIscendButtonLabel(title: "Change photo", leadingSymbol: "photo.badge.plus")
                    }
                    .buttonStyle(AIscendButtonStyle(variant: .secondary))

                    if model.profileAvatarURL != nil {
                        Button {
                            model.removeProfileAvatar()
                            profileMessage = "Profile photo removed."
                        } label: {
                            AIscendButtonLabel(title: "Remove photo", leadingSymbol: "trash")
                        }
                        .buttonStyle(AIscendButtonStyle(variant: .destructive))
                    }
                }

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                    Text("Display name")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentGlow)

                    TextField("Your name", text: $draftName)
                        .textInputAutocapitalization(.words)
                        .disableAutocorrection(true)
                        .aiscendInputField()
                }

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                    Text("Climb statement")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentGlow)

                    TextEditor(text: $draftIntention)
                        .scrollContentBackground(.hidden)
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .font(.system(size: 15, weight: .regular))
                        .frame(minHeight: 108)
                        .padding(AIscendTheme.Spacing.small)
                        .background(
                            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                                .fill(AIscendTheme.Colors.fieldFill)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
                        )
                }

                if let profileMessage {
                    Text(profileMessage)
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentGlow)
                }
            }
        }
    }

    private var profileSnapshotPanel: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            AIscendSectionHeader(
                eyebrow: "Snapshot",
                title: "Your profile at a glance",
                subtitle: "See the identity, consistency, and habit structure together before changing settings."
            )

            ViewThatFits(in: .horizontal) {
                HStack(spacing: AIscendTheme.Spacing.small) {
                    ProfileSignalCard(
                        title: "Streak",
                        value: "\(dailyCheckInStore.snapshot.currentStreak)d",
                        detail: dailyCheckInStore.hasCheckedInToday ? "Protected today" : "Still open",
                        accent: .dawn
                    )
                    ProfileSignalCard(
                        title: "Badges",
                        value: "\(badgeManager.earnedCount)",
                        detail: badgeManager.earnedBadges.first?.title ?? "Quiet progress",
                        accent: .mint
                    )
                    ProfileSignalCard(
                        title: "Reminders",
                        value: "\(notificationManager.preferences.enabledCount)",
                        detail: notificationManager.authorizationState.badgeTitle,
                        accent: .sky
                    )
                }

                VStack(spacing: AIscendTheme.Spacing.small) {
                    ProfileSignalCard(
                        title: "Streak",
                        value: "\(dailyCheckInStore.snapshot.currentStreak)d",
                        detail: dailyCheckInStore.hasCheckedInToday ? "Protected today" : "Still open",
                        accent: .dawn
                    )
                    ProfileSignalCard(
                        title: "Badges",
                        value: "\(badgeManager.earnedCount)",
                        detail: badgeManager.earnedBadges.first?.title ?? "Quiet progress",
                        accent: .mint
                    )
                    ProfileSignalCard(
                        title: "Reminders",
                        value: "\(notificationManager.preferences.enabledCount)",
                        detail: notificationManager.authorizationState.badgeTitle,
                        accent: .sky
                    )
                }
            }

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                Text("Active anchors")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentGlow)

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: AIscendTheme.Spacing.small) {
                    ForEach(model.profile.anchors.isEmpty ? [.movement] : model.profile.anchors, id: \.self) { anchor in
                        AIscendCapsule(title: anchor.title, symbol: anchor.symbol, isActive: true)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, AIscendTheme.Spacing.xSmall)
                    }
                }
            }
        }
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel(.standard)
    }

    private var routineStatePanel: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            AIscendSectionHeader(
                eyebrow: "Preferences",
                title: "Tune how your profile behaves",
                subtitle: "Keep the account identity and routine layer aligned in one place."
            )

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                    Text("Wake-up time")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentGlow)

                    DatePicker(
                        "Wake-up time",
                        selection: $draftWakeTime,
                        displayedComponents: .hourAndMinute
                    )
                    .labelsHidden()
                    .datePickerStyle(.wheel)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(AIscendTheme.Spacing.mediumLarge)
                .aiscendPanel(.muted)

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                    Text("Focus track")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentGlow)

                    Picker("Focus track", selection: $draftFocusTrack) {
                        ForEach(FocusTrack.allCases) { track in
                            Text(track.title).tag(track)
                        }
                    }
                    .pickerStyle(.segmented)

                    Text(draftFocusTrack.routinePrompt)
                        .aiscendTextStyle(.secondaryBody)
                }
                .padding(AIscendTheme.Spacing.mediumLarge)
                .aiscendPanel(.muted)
            }

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                Text("Habit anchors")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentGlow)

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: AIscendTheme.Spacing.small) {
                    ForEach(HabitAnchor.allCases) { anchor in
                        Button {
                            toggleDraftAnchor(anchor)
                        } label: {
                            HStack(spacing: AIscendTheme.Spacing.small) {
                                Image(systemName: anchor.symbol)
                                    .font(.system(size: 14, weight: .semibold))

                                Text(anchor.title)
                                    .aiscendTextStyle(.buttonLabel, color: AIscendTheme.Colors.textPrimary)

                                Spacer()
                            }
                            .padding(.horizontal, AIscendTheme.Spacing.medium)
                            .padding(.vertical, AIscendTheme.Spacing.medium)
                            .background(
                                RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                                    .fill(
                                        draftAnchors.contains(anchor)
                                        ? AIscendTheme.Colors.accentPrimary.opacity(0.18)
                                        : AIscendTheme.Colors.surfaceHighlight.opacity(0.78)
                                    )
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                                    .stroke(
                                        draftAnchors.contains(anchor)
                                        ? AIscendTheme.Colors.accentGlow.opacity(0.38)
                                        : AIscendTheme.Colors.borderSubtle,
                                        lineWidth: 1
                                    )
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Button {
                Task {
                    await saveProfile()
                }
            } label: {
                AIscendButtonLabel(
                    title: isSavingProfile ? "Saving Profile" : "Save Profile",
                    leadingSymbol: "checkmark.circle.fill"
                )
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
            .disabled(isSavingProfile)
        }
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel(.standard)
    }

    private var actionsPanel: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            AIscendSectionHeader(
                eyebrow: "Actions",
                title: "Manage this workspace",
                subtitle: "Keep the environment current without losing your profile setup."
            )

            Button {
                withAnimation(AIscendTheme.Motion.reveal) {
                    model.resetOnboarding()
                }
            } label: {
                AIscendButtonLabel(title: "Refine onboarding", leadingSymbol: "slider.horizontal.3")
            }
            .buttonStyle(AIscendButtonStyle(variant: .secondary))

            Button {
                withAnimation(AIscendTheme.Motion.reveal) {
                    model.resetRoutineProgress()
                }
            } label: {
                AIscendButtonLabel(title: "Reset today's progress", leadingSymbol: "arrow.counterclockwise")
            }
            .buttonStyle(AIscendButtonStyle(variant: .secondary))

            Button {
                session.signOut()
            } label: {
                AIscendButtonLabel(title: "Sign out", leadingSymbol: "rectangle.portrait.and.arrow.right")
            }
            .buttonStyle(AIscendButtonStyle(variant: .destructive))

            ProfileActionDivider()

            Button {
                showingAccountExitForm = true
            } label: {
                AIscendButtonLabel(
                    title: isDeletingAccount ? "Deleting account" : "Delete account",
                    leadingSymbol: "trash.fill"
                )
            }
            .buttonStyle(AIscendButtonStyle(variant: .destructive))
            .disabled(isDeletingAccount || session.isPerformingAuthAction)
            .accessibilityIdentifier("profile-delete-account-button")
        }
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel(.elevated)
    }

    private var consistencyPanel: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            AIscendSectionHeader(
                eyebrow: "Consistency",
                title: "Your private discipline layer",
                subtitle: "Streaks, badges, and daily accountability now sit inside the account hub instead of floating as isolated features."
            )

            HStack(spacing: AIscendTheme.Spacing.small) {
                AIscendMetricCard(
                    title: "Current streak",
                    value: "\(dailyCheckInStore.snapshot.currentStreak)d",
                    detail: dailyCheckInStore.snapshot.statusTitle,
                    symbol: dailyCheckInStore.hasCheckedInToday ? "checkmark.seal.fill" : "flame.fill",
                    accent: .sky,
                    highlighted: true
                )
                AIscendMetricCard(
                    title: "Best streak",
                    value: "\(dailyCheckInStore.snapshot.bestStreak)d",
                    detail: "Highest sustained run so far.",
                    symbol: "scope",
                    accent: .mint
                )
            }

            HStack(spacing: AIscendTheme.Spacing.small) {
                AIscendMetricCard(
                    title: "Badges",
                    value: "\(badgeManager.earnedCount)",
                    detail: badgeManager.earnedBadges.first?.title ?? "No markers earned yet.",
                    symbol: "sparkles",
                    accent: .dawn
                )
                AIscendMetricCard(
                    title: "Reminders",
                    value: "\(notificationManager.preferences.enabledCount)",
                    detail: notificationManager.authorizationState.badgeTitle,
                    symbol: "bell.badge.fill",
                    accent: .sky
                )
            }

            if !badgeManager.earnedBadges.isEmpty {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                    Text("Latest badges")
                        .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentGlow)

                    ForEach(Array(badgeManager.earnedBadges.prefix(3))) { badge in
                        HStack(spacing: AIscendTheme.Spacing.small) {
                            AIscendIconOrb(symbol: badge.symbol, accent: badge.accent, size: 34)

                            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                                Text(badge.title)
                                    .aiscendTextStyle(.cardTitle)

                                Text(badge.detail)
                                    .aiscendTextStyle(.secondaryBody)
                                    .lineLimit(2)
                            }
                        }
                        .padding(AIscendTheme.Spacing.medium)
                        .background(
                            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                                .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.68))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                                .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
                        )
                    }
                }
            }

            HStack(spacing: AIscendTheme.Spacing.small) {
                Button {
                    showingDailyCheckIn = true
                } label: {
                    AIscendButtonLabel(
                        title: dailyCheckInStore.hasCheckedInToday ? "Review Daily Check-In" : "Complete Daily Check-In",
                        leadingSymbol: "calendar.badge.checkmark"
                    )
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))

                Button {
                    showingStreaks = true
                } label: {
                    AIscendButtonLabel(title: "Open Streaks", leadingSymbol: "flame.fill")
                }
                .buttonStyle(AIscendButtonStyle(variant: .secondary))
            }
        }
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel(.standard)
    }

    private func messagePanel(title: String, message: String) -> some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            AIscendBadge(title: title, symbol: "info.circle.fill", style: .neutral)

            Text(message)
                .aiscendTextStyle(.body)
        }
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel(.muted)
    }

    private func hydrateProfileEditorIfNeeded() {
        guard !hasHydratedProfileEditor else {
            return
        }

        draftName = model.profile.name
        draftIntention = model.profile.intention
        draftWakeTime = model.profile.wakeDate
        draftFocusTrack = model.profile.focusTrack
        draftAnchors = model.profile.anchors
        hasHydratedProfileEditor = true
    }

    private func toggleDraftAnchor(_ anchor: HabitAnchor) {
        if let index = draftAnchors.firstIndex(of: anchor) {
            if draftAnchors.count > 1 {
                draftAnchors.remove(at: index)
            }
        } else {
            draftAnchors.append(anchor)
        }
    }

    private func saveProfile() async {
        let trimmedName = draftName.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedIntention = draftIntention.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !trimmedName.isEmpty else {
            profileMessage = "Add a name before saving."
            return
        }

        isSavingProfile = true
        defer { isSavingProfile = false }

        let calendar = Calendar.current
        let components = calendar.dateComponents([.hour, .minute], from: draftWakeTime)

        model.profile.name = trimmedName
        model.profile.intention = trimmedIntention.isEmpty
            ? "Move with clarity and make today's climb count."
            : trimmedIntention
        model.profile.focusTrack = draftFocusTrack
        model.profile.anchors = draftAnchors.isEmpty ? [.movement] : draftAnchors
        model.profile.wakeUpHour = components.hour ?? 7
        model.profile.wakeUpMinute = components.minute ?? 0

        if session.user != nil {
            await session.updateDisplayName(trimmedName)
        }

        if let errorMessage = session.errorMessage, !errorMessage.isEmpty {
            profileMessage = errorMessage
        } else {
            profileMessage = "Profile updated."
        }
    }

    private func deleteAccount() async -> Bool {
        isDeletingAccount = true
        defer { isDeletingAccount = false }

        guard session.user != nil else {
            ScanLocalAccountDataStore.clear(user: session.user)
            model.clearLocalAccountData()
            profileMessage = "Local account data cleared."
            return true
        }

        let deletingUser = session.user
        let didDelete = await session.deleteAccount()
        if didDelete {
            ScanLocalAccountDataStore.clear(user: deletingUser)
            model.clearLocalAccountData()
            profileMessage = "Account deleted. You have been signed out."
            return true
        } else if let errorMessage = session.errorMessage, !errorMessage.isEmpty {
            profileMessage = errorMessage
        } else {
            profileMessage = "Account deletion could not be completed right now."
        }

        return false
    }

    private func importAvatar(from item: PhotosPickerItem) async {
        do {
            guard let data = try await item.loadTransferable(type: Data.self) else {
                profileMessage = "That photo could not be loaded."
                return
            }

            guard let compressedData = await Task.detached(priority: .userInitiated, operation: {
                UIImage(data: data)?.jpegData(compressionQuality: 0.86)
            }).value else {
                profileMessage = "That photo format is not supported."
                return
            }

            try model.saveProfileAvatar(data: compressedData)
            profileMessage = "Profile photo updated."
        } catch {
            profileMessage = error.localizedDescription
        }
    }
}

private enum AccountExitIntent: String, CaseIterable, Identifiable {
    case cancelSubscription
    case deleteAccount

    var id: String { rawValue }

    var title: String {
        switch self {
        case .cancelSubscription:
            "Cancel subscription"
        case .deleteAccount:
            "Delete account"
        }
    }

    var detail: String {
        switch self {
        case .cancelSubscription:
            "Stop future Apple billing while keeping your AIScend profile."
        case .deleteAccount:
            "Remove your account and clear account data from this device."
        }
    }

    var symbol: String {
        switch self {
        case .cancelSubscription:
            "creditcard.trianglebadge.exclamationmark.fill"
        case .deleteAccount:
            "trash.fill"
        }
    }
}

private enum AccountExitReason: String, CaseIterable, Identifiable {
    case tooExpensive
    case notUsing
    case missingFeature
    case appIssue
    case privacy
    case switching
    case other

    var id: String { rawValue }

    var title: String {
        switch self {
        case .tooExpensive:
            "Too expensive"
        case .notUsing:
            "Not using it"
        case .missingFeature:
            "Missing feature"
        case .appIssue:
            "App issue"
        case .privacy:
            "Privacy concern"
        case .switching:
            "Switching tools"
        case .other:
            "Other"
        }
    }

    var symbol: String {
        switch self {
        case .tooExpensive:
            "dollarsign.circle.fill"
        case .notUsing:
            "clock.badge.exclamationmark.fill"
        case .missingFeature:
            "sparkles.rectangle.stack.fill"
        case .appIssue:
            "exclamationmark.triangle.fill"
        case .privacy:
            "lock.shield.fill"
        case .switching:
            "arrow.triangle.2.circlepath"
        case .other:
            "ellipsis.circle.fill"
        }
    }
}

private struct AccountExitFormView: View {
    @Environment(\.dismiss) private var dismiss

    let isPremium: Bool
    let currentPlanDetail: String
    let primaryEmail: String
    let isDeletingAccount: Bool
    let onOpenSubscriptionManagement: () -> Void
    let onDeleteAccount: () async -> Bool

    @State private var selectedIntent: AccountExitIntent
    @State private var selectedReason: AccountExitReason = .tooExpensive
    @State private var notes = ""
    @State private var typedConfirmation = ""
    @State private var understandsAppleBilling = false
    @State private var understandsDeletionPermanent = false
    @State private var understandsSubscriptionSeparate = false
    @State private var statusMessage: String?
    @State private var showingDeleteConfirmation = false

    init(
        isPremium: Bool,
        currentPlanDetail: String,
        primaryEmail: String,
        isDeletingAccount: Bool,
        onOpenSubscriptionManagement: @escaping () -> Void,
        onDeleteAccount: @escaping () async -> Bool
    ) {
        self.isPremium = isPremium
        self.currentPlanDetail = currentPlanDetail
        self.primaryEmail = primaryEmail
        self.isDeletingAccount = isDeletingAccount
        self.onOpenSubscriptionManagement = onOpenSubscriptionManagement
        self.onDeleteAccount = onDeleteAccount
        self._selectedIntent = State(initialValue: isPremium ? .cancelSubscription : .deleteAccount)
    }

    var body: some View {
        ZStack {
            AIscendBackdrop()
            DashboardAmbientLayer()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    header
                    accountSummary
                    intentSection
                    reasonSection
                    notesSection
                    selectedIntentGuidance
                    finalActions
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, AIscendTheme.Spacing.xxLarge)
                .padding(.bottom, AIscendTheme.Spacing.xxLarge)
            }
        }
        .confirmationDialog(
            "Delete account after review?",
            isPresented: $showingDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("Delete account", role: .destructive) {
                Task {
                    let didDelete = await onDeleteAccount()
                    if didDelete {
                        statusMessage = "Account deleted successfully. You have been signed out."
                    } else {
                        statusMessage = "Account deletion could not be completed. If prompted, sign in again and retry deletion."
                    }
                }
            }

            Button("Keep account", role: .cancel) {}
        } message: {
            Text("This permanently deletes the AIScend account when signed in, clears account data from this device, and may require a fresh sign-in if the session is old.")
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack {
                AIscendIconOrb(symbol: selectedIntent.symbol, accent: selectedIntent == .deleteAccount ? .dawn : .sky, size: 52)

                Spacer()

                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(AIscendTheme.Colors.textPrimary)
                        .frame(width: 38, height: 38)
                        .background(Circle().fill(AIscendTheme.Colors.surfaceInteractive.opacity(0.72)))
                        .overlay(Circle().stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close account cancellation form")
            }

            AIscendSectionHeader(
                eyebrow: "Account request",
                title: "Cancel or delete account",
                subtitle: "Review the impact, leave context if useful, then choose the action you want to complete.",
                prominence: .hero
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel(.hero)
    }

    private var accountSummary: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            ProfileInfoRow(
                title: "Account",
                detail: primaryEmail,
                symbol: "person.crop.circle.fill",
                accent: .mint
            )

            ProfileInfoRow(
                title: "Plan",
                detail: currentPlanDetail,
                symbol: isPremium ? "crown.fill" : "lock.open.fill",
                accent: isPremium ? .sky : .dawn
            )
        }
    }

    private var intentSection: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            AIscendSectionHeader(
                eyebrow: "Request type",
                title: "What do you want to do?",
                subtitle: "Subscription cancellation and account deletion are separate actions."
            )

            VStack(spacing: AIscendTheme.Spacing.small) {
                ForEach(AccountExitIntent.allCases) { intent in
                    Button {
                        withAnimation(AIscendTheme.Motion.reveal) {
                            selectedIntent = intent
                            statusMessage = nil
                        }
                    } label: {
                        AccountExitIntentRow(
                            intent: intent,
                            isSelected: selectedIntent == intent,
                            isPremium: isPremium
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel(.standard)
    }

    private var reasonSection: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            AIscendSectionHeader(
                eyebrow: "Context",
                title: "Reason",
                subtitle: "This stays optional context for AIScend and does not block the action."
            )

            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: AIscendTheme.Spacing.small),
                    GridItem(.flexible(), spacing: AIscendTheme.Spacing.small)
                ],
                spacing: AIscendTheme.Spacing.small
            ) {
                ForEach(AccountExitReason.allCases) { reason in
                    Button {
                        selectedReason = reason
                    } label: {
                        AccountExitReasonChip(
                            reason: reason,
                            isSelected: selectedReason == reason
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel(.standard)
    }

    private var notesSection: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            AIscendSectionHeader(
                eyebrow: "Details",
                title: "Anything else?",
                subtitle: "Add details for support or leave this blank."
            )

            TextEditor(text: $notes)
                .scrollContentBackground(.hidden)
                .foregroundStyle(AIscendTheme.Colors.textPrimary)
                .font(.system(size: 15, weight: .regular))
                .frame(minHeight: 126)
                .padding(AIscendTheme.Spacing.small)
                .background(
                    RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                        .fill(AIscendTheme.Colors.fieldFill)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                        .stroke(AIscendTheme.Colors.borderSubtle, lineWidth: 1)
                )
                .accessibilityLabel("Cancellation or account deletion notes")
        }
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel(.standard)
    }

    @ViewBuilder
    private var selectedIntentGuidance: some View {
        switch selectedIntent {
        case .cancelSubscription:
            subscriptionCancellationGuidance
        case .deleteAccount:
            accountDeletionGuidance
        }
    }

    private var subscriptionCancellationGuidance: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            AIscendSectionHeader(
                eyebrow: "Apple billing",
                title: "Cancel Premium",
                subtitle: "AIScend can take you to Apple's subscription screen. Apple completes billing changes."
            )

            AccountExitBulletCard(
                symbol: "checkmark.seal.fill",
                accent: .mint,
                title: "What stays",
                bullets: [
                    "Your AIScend account can remain active.",
                    "Local profile settings and progress stay on this device.",
                    "Premium access may continue until Apple's current paid period ends."
                ]
            )

            AccountExitCheckbox(
                title: "I understand Apple manages the active subscription and final cancellation.",
                isOn: $understandsAppleBilling
            )
        }
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel(.standard)
    }

    private var accountDeletionGuidance: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            AIscendSectionHeader(
                eyebrow: "Deletion",
                title: "Delete AIScend account",
                subtitle: "Account deletion clears local account data and attempts to delete the signed-in Firebase account."
            )

            AccountExitBulletCard(
                symbol: "exclamationmark.triangle.fill",
                accent: .dawn,
                title: "Before deleting",
                bullets: [
                    "This removes the signed-in AIScend account when the session is current.",
                    "Firestore profile and scan ownership are deleted or removed where available.",
                    "Local account data on this device is cleared.",
                    "Firebase Auth user deletion is attempted and you are signed out.",
                    "Apple subscriptions are separate, so cancel Premium in Apple settings if needed."
                ]
            )

            AccountExitCheckbox(
                title: "I understand account deletion is permanent.",
                isOn: $understandsDeletionPermanent
            )

            AccountExitCheckbox(
                title: "I understand subscription cancellation must be handled separately through Apple.",
                isOn: $understandsSubscriptionSeparate
            )

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
                Text("Type DELETE to confirm")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentGlow)

                TextField("DELETE", text: $typedConfirmation)
                    .textInputAutocapitalization(.characters)
                    .disableAutocorrection(true)
                    .aiscendInputField()
                    .accessibilityLabel("Type DELETE to confirm account deletion")
            }
        }
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel(.standard)
    }

    private var finalActions: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            if let statusMessage {
                Text(statusMessage)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.accentGlow)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.bottom, AIscendTheme.Spacing.xSmall)
            }

            if selectedIntent == .cancelSubscription {
                Button {
                    onOpenSubscriptionManagement()
                    statusMessage = "Apple subscription settings opened. Return here when you are done."
                } label: {
                    AIscendButtonLabel(title: "Open Apple Subscription Settings", leadingSymbol: "arrow.up.right.square.fill")
                }
                .buttonStyle(AIscendButtonStyle(variant: .primary))
                .disabled(!understandsAppleBilling)
            } else {
                Button(role: .destructive) {
                    showingDeleteConfirmation = true
                } label: {
                    AIscendButtonLabel(
                        title: isDeletingAccount ? "Deleting Account" : "Delete AIScend Account",
                        leadingSymbol: "trash.fill"
                    )
                }
                .buttonStyle(AIscendButtonStyle(variant: .destructive))
                .disabled(!canDeleteAccount || isDeletingAccount)
            }

            Button {
                dismiss()
            } label: {
                AIscendButtonLabel(title: "Keep Account", leadingSymbol: "checkmark.circle.fill")
            }
            .buttonStyle(AIscendButtonStyle(variant: .secondary))
        }
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel(.elevated)
    }

    private var canDeleteAccount: Bool {
        understandsDeletionPermanent
            && understandsSubscriptionSeparate
            && typedConfirmation.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() == "DELETE"
    }
}

private struct AccountExitIntentRow: View {
    let intent: AccountExitIntent
    let isSelected: Bool
    let isPremium: Bool

    var body: some View {
        HStack(alignment: .center, spacing: AIscendTheme.Spacing.medium) {
            AIscendIconOrb(
                symbol: intent.symbol,
                accent: intent == .deleteAccount ? .dawn : .sky,
                size: 40
            )

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                Text(intent.title)
                    .aiscendTextStyle(.buttonLabel, color: AIscendTheme.Colors.textPrimary)

                Text(intent == .cancelSubscription && !isPremium ? "No active Premium plan was detected. You can still open Apple settings to verify." : intent.detail)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: AIscendTheme.Spacing.small)

            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(isSelected ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.textMuted)
        }
        .padding(AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill(isSelected ? AIscendTheme.Colors.accentPrimary.opacity(0.16) : AIscendTheme.Colors.surfaceHighlight.opacity(0.66))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke(isSelected ? AIscendTheme.Colors.accentGlow.opacity(0.36) : AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }
}

private struct AccountExitReasonChip: View {
    let reason: AccountExitReason
    let isSelected: Bool

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            Image(systemName: reason.symbol)
                .font(.system(size: 13, weight: .semibold))

            Text(reason.title)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.72)

            Spacer(minLength: 0)
        }
        .foregroundStyle(AIscendTheme.Colors.textPrimary)
        .padding(AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                .fill(isSelected ? AIscendTheme.Colors.accentPrimary.opacity(0.18) : AIscendTheme.Colors.surfaceHighlight.opacity(0.72))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                .stroke(isSelected ? AIscendTheme.Colors.accentGlow.opacity(0.36) : AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }
}

private struct AccountExitBulletCard: View {
    let symbol: String
    let accent: RoutineAccent
    let title: String
    let bullets: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(spacing: AIscendTheme.Spacing.medium) {
                AIscendIconOrb(symbol: symbol, accent: accent, size: 38)

                Text(title)
                    .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)
            }

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                ForEach(bullets, id: \.self) { bullet in
                    HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(accent.tint)
                            .padding(.top, 2)

                        Text(bullet)
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .padding(AIscendTheme.Spacing.medium)
        .aiscendPanel(.muted)
    }
}

private struct AccountExitCheckbox: View {
    let title: String
    @Binding var isOn: Bool

    var body: some View {
        Button {
            isOn.toggle()
        } label: {
            HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
                Image(systemName: isOn ? "checkmark.square.fill" : "square")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(isOn ? AIscendTheme.Colors.accentGlow : AIscendTheme.Colors.textMuted)

                Text(title)
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 0)
            }
            .padding(AIscendTheme.Spacing.medium)
            .background(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                    .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.72))
            )
            .overlay(
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                    .stroke(isOn ? AIscendTheme.Colors.accentGlow.opacity(0.36) : AIscendTheme.Colors.borderSubtle, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}

private struct FaceDataDisclosureView: View {
    @Environment(\.dismiss) private var dismiss

    let onRequestDeletion: () -> Void

    private let privacyPolicyURL = URL(string: "https://aiscend.co.uk/privacy")
    private let termsURL = URL(string: "https://aiscend.co.uk/privacy/terms")

    var body: some View {
        ZStack {
            AIscendBackdrop()
            DashboardAmbientLayer()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
                    header
                    disclosureSections
                    actions
                }
                .padding(.horizontal, AIscendTheme.Spacing.screenInset)
                .padding(.top, AIscendTheme.Spacing.xxLarge)
                .padding(.bottom, AIscendTheme.Spacing.xxLarge)
            }
        }
        .preferredColorScheme(.dark)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            AIscendIconOrb(symbol: "faceid", accent: .mint, size: 52)

            AIscendSectionHeader(
                eyebrow: "Privacy",
                title: "Facial Data, Scan Images & Biometric-Related Information",
                subtitle: "AIScend shows this disclosure in-app so scan processing is clear before face images are uploaded.",
                prominence: .hero
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel(.hero)
    }

    private var disclosureSections: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            FaceDataDisclosureCard(
                title: "Scan consent wording",
                symbol: "photo.stack.fill",
                detail: ScanFaceDataConsentCopy.requiredDisclosure,
                bullets: [
                    ScanFaceDataConsentCopy.storageDisclosure,
                    ScanFaceDataConsentCopy.consentLabel
                ]
            )

            FaceDataDisclosureCard(
                title: "Why it is collected",
                symbol: "sparkles",
                detail: "AIScend uses face data to provide the requested scan result, display analysis inside the app, maintain scan history where enabled, operate app functionality, protect security, debug issues, and meet legal obligations.",
                bullets: [
                    "Generating user-requested facial scan analysis",
                    "Displaying results and saved scan history",
                    "Supporting account functionality, security, debugging, and reliability"
                ]
            )

            FaceDataDisclosureCard(
                title: "Storage and processing",
                symbol: "icloud.fill",
                detail: ScanFaceDataConsentCopy.storageDisclosure,
                bullets: [
                    "Firebase Storage",
                    "Firebase Firestore",
                    "AIScend backend infrastructure",
                    "Google Cloud Run / Google Cloud infrastructure"
                ]
            )

            FaceDataDisclosureCard(
                title: "What AIScend does not do",
                symbol: "hand.raised.fill",
                detail: ScanFaceDataConsentCopy.limitsDisclosure,
                bullets: [
                    "No identity verification, authentication, or surveillance",
                    "No matching users against external databases",
                    "No sale of face data"
                ]
            )

            FaceDataDisclosureCard(
                title: "Retention and deletion",
                symbol: "trash.fill",
                detail: ScanFaceDataConsentCopy.deletionDisclosure,
                bullets: [
                    "Facial photos, scan records, and derived facial analysis outputs are included",
                    "Delete scans/account data from Settings > Account > Delete Account",
                    "Deletion requests can also be sent to maxmcinnes08@gmail.com"
                ]
            )
        }
    }

    private var actions: some View {
        VStack(spacing: AIscendTheme.Spacing.small) {
            if let privacyPolicyURL {
                Link(destination: privacyPolicyURL) {
                    AIscendButtonLabel(title: "Open Privacy Policy", leadingSymbol: "lock.doc.fill", trailingSymbol: "arrow.up.right")
                }
                .buttonStyle(AIscendButtonStyle(variant: .secondary))
            }

            if let termsURL {
                Link(destination: termsURL) {
                    AIscendButtonLabel(title: "Open Terms of Use", leadingSymbol: "doc.text.fill", trailingSymbol: "arrow.up.right")
                }
                .buttonStyle(AIscendButtonStyle(variant: .ghost))
            }

            Button(role: .destructive, action: onRequestDeletion) {
                AIscendButtonLabel(title: "Delete Account Data", leadingSymbol: "trash.fill")
            }
            .buttonStyle(AIscendButtonStyle(variant: .destructive))

            Button {
                dismiss()
            } label: {
                AIscendButtonLabel(title: "Done", leadingSymbol: "checkmark.circle.fill")
            }
            .buttonStyle(AIscendButtonStyle(variant: .primary))
        }
    }
}

private struct FaceDataDisclosureCard: View {
    let title: String
    let symbol: String
    let detail: String
    let bullets: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.medium) {
            HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                AIscendIconOrb(symbol: symbol, accent: .mint, size: 38)

                VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                    Text(title)
                        .aiscendTextStyle(.cardTitle, color: AIscendTheme.Colors.textPrimary)

                    Text(detail)
                        .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xSmall) {
                ForEach(bullets, id: \.self) { bullet in
                    HStack(alignment: .top, spacing: AIscendTheme.Spacing.small) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(AIscendTheme.Colors.accentGlow)
                            .padding(.top, 2)

                        Text(bullet)
                            .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel(.standard)
    }
}

private struct ProfileSectionCard<Content: View>: View {
    enum Tone {
        case standard
        case hero
    }

    let eyebrow: String
    let title: String
    let subtitle: String
    let symbol: String
    let accent: RoutineAccent
    var tone: Tone = .standard
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.large) {
            HStack(alignment: .top, spacing: AIscendTheme.Spacing.medium) {
                AIscendIconOrb(symbol: symbol, accent: accent, size: tone == .hero ? 50 : 42)

                AIscendSectionHeader(
                    eyebrow: eyebrow,
                    title: title,
                    subtitle: subtitle,
                    prominence: tone == .hero ? .hero : .standard
                )
            }

            content
        }
        .padding(AIscendTheme.Spacing.large)
        .aiscendPanel(tone == .hero ? .hero : .standard)
    }
}

private struct ProfileStatusPill: View {
    let title: String
    let symbol: String
    let accent: RoutineAccent

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.xSmall) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .bold))

            Text(title)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textPrimary)
        }
        .foregroundStyle(AIscendTheme.Colors.textPrimary)
        .padding(.horizontal, AIscendTheme.Spacing.small)
        .padding(.vertical, 8)
        .background(Capsule(style: .continuous).fill(accent.tint.opacity(0.18)))
        .overlay(Capsule(style: .continuous).stroke(accent.tint.opacity(0.30), lineWidth: 1))
    }
}

private struct ProfileLoadingRows: View {
    var body: some View {
        VStack(spacing: AIscendTheme.Spacing.small) {
            ForEach(0..<3, id: \.self) { _ in
                RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                    .fill(AIscendTheme.Colors.surfaceHighlight.opacity(0.62))
                    .frame(height: 48)
                    .redacted(reason: .placeholder)
            }
        }
    }
}

private struct ProfileEmptyState: View {
    let title: String
    let detail: String
    let symbol: String

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            AIscendIconOrb(symbol: symbol, accent: .sky, size: 42)

            Text(title)
                .aiscendTextStyle(.cardTitle)

            Text(detail)
                .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AIscendTheme.Spacing.medium)
        .aiscendPanel(.muted)
    }
}

private struct ProfileMetricTile: View {
    let title: String
    let value: String
    let detail: String
    let symbol: String
    let accent: RoutineAccent

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            AIscendIconOrb(symbol: symbol, accent: accent, size: 36)

            Text(title)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)

            Text(value)
                .aiscendTextStyle(.cardTitle)
                .lineLimit(1)
                .minimumScaleFactor(0.72)

            Text(detail)
                .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AIscendTheme.Spacing.medium)
        .aiscendPanel(.muted)
    }
}

private struct ProfileWeeklyProgressStrip: View {
    let title: String
    let completed: Int
    let total: Int

    private var progress: CGFloat {
        guard total > 0 else { return 0 }
        return CGFloat(min(max(completed, 0), total)) / CGFloat(total)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AIscendTheme.Spacing.small) {
            HStack {
                Text(title)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)

                Spacer()

                Text("\(min(max(completed, 0), total))/\(total)")
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
                    .monospacedDigit()
            }

            GeometryReader { geometry in
                Capsule(style: .continuous)
                    .fill(AIscendTheme.Colors.surfaceInteractive.opacity(0.66))
                    .overlay(alignment: .leading) {
                        Capsule(style: .continuous)
                            .fill(AIscendTheme.Colors.accentGlow)
                            .frame(width: max(8, geometry.size.width * progress))
                    }
            }
            .frame(height: 8)
        }
        .padding(AIscendTheme.Spacing.medium)
        .aiscendPanel(.muted)
    }
}

private struct ProfileInfoRow<Trailing: View>: View {
    let title: String
    let detail: String
    let symbol: String
    let accent: RoutineAccent
    @ViewBuilder let trailing: Trailing

    init(
        title: String,
        detail: String,
        symbol: String,
        accent: RoutineAccent,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.title = title
        self.detail = detail
        self.symbol = symbol
        self.accent = accent
        self.trailing = trailing()
    }

    init(
        title: String,
        detail: String,
        symbol: String,
        accent: RoutineAccent
    ) where Trailing == EmptyView {
        self.init(title: title, detail: detail, symbol: symbol, accent: accent) {
            EmptyView()
        }
    }

    var body: some View {
        HStack(alignment: .center, spacing: AIscendTheme.Spacing.medium) {
            AIscendIconOrb(symbol: symbol, accent: accent, size: 38)

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                Text(title)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textMuted)

                Text(detail)
                    .aiscendTextStyle(.secondaryBody, color: AIscendTheme.Colors.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: AIscendTheme.Spacing.small)

            trailing
        }
        .padding(AIscendTheme.Spacing.medium)
        .aiscendPanel(.muted)
    }
}

private struct ProfileAnchorChip: View {
    let title: String
    let symbol: String
    let isSelected: Bool

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.small) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))

            Text(title)
                .aiscendTextStyle(.buttonLabel, color: AIscendTheme.Colors.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.76)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, AIscendTheme.Spacing.medium)
        .padding(.vertical, AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                .fill(isSelected ? AIscendTheme.Colors.accentPrimary.opacity(0.18) : AIscendTheme.Colors.surfaceHighlight.opacity(0.78))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.medium, style: .continuous)
                .stroke(isSelected ? AIscendTheme.Colors.accentGlow.opacity(0.38) : AIscendTheme.Colors.borderSubtle, lineWidth: 1)
        )
    }
}

private struct ProfileActionButton: View {
    let title: String
    let detail: String
    let symbol: String
    let accent: RoutineAccent
    var destructive = false

    var body: some View {
        HStack(spacing: AIscendTheme.Spacing.medium) {
            AIscendIconOrb(symbol: symbol, accent: accent, size: 38)

            VStack(alignment: .leading, spacing: AIscendTheme.Spacing.xxSmall) {
                Text(title)
                    .aiscendTextStyle(.buttonLabel, color: AIscendTheme.Colors.textPrimary)

                Text(detail)
                    .aiscendTextStyle(.caption, color: AIscendTheme.Colors.textSecondary)
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(AIscendTheme.Colors.textMuted)
        }
        .padding(AIscendTheme.Spacing.medium)
        .background(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .fill((destructive ? AIscendTheme.Colors.error : accent.tint).opacity(destructive ? 0.14 : 0.10))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AIscendTheme.Radius.large, style: .continuous)
                .stroke((destructive ? AIscendTheme.Colors.error : accent.tint).opacity(0.28), lineWidth: 1)
        )
    }
}

private extension ScanResultsAccess {
    var profileTitle: String {
        switch self {
        case .free:
            "Free"
        case .premium:
            "Premium"
        }
    }
}

struct ProfileAvatarView: View {
    let localURL: URL?
    let remoteURL: URL?
    let initials: String
    var size: CGFloat = 88

    var body: some View {
        ZStack {
            Circle()
                .fill(AIscendTheme.Colors.accentPrimary.opacity(0.18))
                .frame(width: size, height: size)
                .overlay(
                    Circle()
                        .stroke(AIscendTheme.Colors.accentGlow.opacity(0.34), lineWidth: AIscendTheme.Stroke.thin)
                )

            if localURL != nil || remoteURL != nil {
                AIscendCachedImage(
                    localURL: localURL,
                    remoteURL: remoteURL,
                    maxPixelDimension: size * 3
                ) {
                    fallbackInitials
                }
                    .frame(width: size, height: size)
                    .clipShape(Circle())
            } else {
                fallbackInitials
            }
        }
        .frame(width: size, height: size)
    }

    private var fallbackInitials: some View {
        Text(initials.isEmpty ? "AI" : initials)
            .font(.system(size: max(13, size * 0.3), weight: .bold, design: .rounded))
            .foregroundStyle(AIscendTheme.Colors.textPrimary)
    }
}

#Preview {
    AppShellView(model: AppModel(), session: AuthSessionStore())
}

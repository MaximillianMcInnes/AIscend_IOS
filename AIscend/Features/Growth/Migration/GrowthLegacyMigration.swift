//
//  GrowthLegacyMigration.swift
//  AIscend
//

import Foundation

struct LegacyGrowthProfileSnapshot: Sendable {
    let userID: String
    let analysisGoals: [AnalysisGoal]
    let routineProfile: RoutineProfile
    let onboardingComplete: Bool
    let notificationPreferences: AIScendNotificationPreferences
    let dailyCheckInRecords: [DailyCheckInRecord]
    let streakSnapshot: StreakSnapshot
    let xpState: UserXPState
    let daysSinceInstall: Int
    let timeZoneIdentifier: String
}

struct GrowthLegacyProfileMigrator: Sendable {
    func makeProfile(from legacy: LegacyGrowthProfileSnapshot, now: Date = .now) -> UserGrowthProfile {
        let goals = legacy.analysisGoals.map(growthGoal)
        let domains = uniqueDomains(goals.map(\.domain))
        let anchors = legacy.routineProfile.anchors.map {
            GrowthContextAnchor(
                id: $0.rawValue,
                title: $0.title,
                detail: $0.detail,
                source: "legacy_routine_profile"
            )
        }
        let routineTimes = preferredRoutineTimes(from: legacy.routineProfile)
        let previousContinuity = GrowthContinuityInfo(
            currentDays: legacy.streakSnapshot.currentStreak,
            longestDays: legacy.streakSnapshot.bestStreak,
            lastQualifiedDateKey: legacy.streakSnapshot.lastCompletedDateKey,
            graceDaysRemaining: legacy.streakSnapshot.freezesRemaining,
            lastRecoveryAt: legacy.streakSnapshot.usedFreezeRecently ? now : nil
        )
        let evidence = legacy.dailyCheckInRecords.map {
            GrowthDayEvidence(
                dateKey: $0.ymd,
                meaningfulActionCount: ($0.routineCompleted ? 1 : 0) + ($0.selfCareCompleted ? 1 : 0),
                continuityActionCount: ($0.routineCompleted || $0.selfCareCompleted) ? 1 : 0,
                scheduledCoreActionCount: 1,
                completedCoreActionCount: $0.routineCompleted ? 1 : 0,
                mode: .full
            )
        }
        let metrics = GrowthMetricsCalculator().calculate(
            evidence: evidence,
            previousContinuity: previousContinuity,
            now: now,
            timeZoneIdentifier: legacy.timeZoneIdentifier
        )

        return UserGrowthProfile(
            userID: legacy.userID,
            // Legacy onboarding did not collect a primary/secondary ranking. All
            // explicit selections remain primary rather than inventing hierarchy.
            primaryGoals: goals,
            secondaryGoals: [],
            selectedDomains: domains,
            preferredRoutineTimes: routineTimes,
            preferredContextualAnchors: anchors,
            currentGrowthStage: stage(daysSinceInstall: legacy.daysSinceInstall),
            onboardingComplete: legacy.onboardingComplete,
            timeZoneIdentifier: legacy.timeZoneIdentifier,
            notificationPreferences: legacy.notificationPreferences,
            difficultyPreference: difficulty(from: legacy.routineProfile.focusTrack),
            currentConsistency: mergedConsistency(
                calculated: metrics.consistency,
                legacy: legacy.streakSnapshot,
                now: now
            ),
            continuity: mergedContinuity(calculated: metrics.continuity, legacy: legacy.streakSnapshot),
            recoveryState: legacy.streakSnapshot.currentStreak > 0 ? .active : metrics.recoveryState,
            xp: legacy.xpState.totalXP,
            ascendLevel: legacy.xpState.currentLevel,
            currentPlan: nil,
            extensionData: [
                "migrationSource": "ios_legacy_growth_state",
                "legacyRoutineCollection": "Routines"
            ]
        )
    }

    private func growthGoal(_ goal: AnalysisGoal) -> GrowthGoal {
        GrowthGoal(
            id: goal.rawValue,
            title: goal.title,
            domain: domain(for: goal),
            source: "legacy_analysis_goals"
        )
    }

    private func domain(for goal: AnalysisGoal) -> GrowthDomain {
        switch goal {
        case .skin: .skin
        case .hair: .hair
        case .jawline, .eyes, .symmetry, .overallAttractiveness: .facialAesthetics
        }
    }

    private func uniqueDomains(_ values: [GrowthDomain]) -> [GrowthDomain] {
        var seen = Set<GrowthDomain>()
        return values.filter { seen.insert($0).inserted }
    }

    private func preferredRoutineTimes(from profile: RoutineProfile) -> [GrowthRoutineTimePreference] {
        var values: [GrowthRoutineTimePreference] = [
            GrowthRoutineTimePreference(
                id: "morning_start",
                label: "Morning routine",
                time: GrowthClockTime(
                    hour: profile.lifestyle.wakeUpHour ?? profile.wakeUpHour,
                    minute: profile.lifestyle.wakeUpMinute ?? profile.wakeUpMinute
                )
            )
        ]
        if let hour = profile.lifestyle.bedTimeHour, let minute = profile.lifestyle.bedTimeMinute {
            values.append(
                GrowthRoutineTimePreference(
                    id: "evening_wind_down",
                    label: "Evening routine",
                    time: GrowthClockTime(hour: hour, minute: minute)
                )
            )
        }
        return values
    }

    private func stage(daysSinceInstall: Int) -> GrowthStage {
        switch max(daysSinceInstall, 0) {
        case 0...7: .start
        case 8...42: .build
        case 43...183: .ascend
        default: .maintain
        }
    }

    private func difficulty(from focusTrack: FocusTrack) -> GrowthDifficulty {
        switch focusTrack {
        case .momentum: .adaptive
        case .mastery: .challenging
        case .balance: .low
        }
    }

    private func mergedConsistency(
        calculated: GrowthConsistencySummary,
        legacy: StreakSnapshot,
        now: Date
    ) -> GrowthConsistencySummary {
        GrowthConsistencySummary(
            sevenDayRate: max(calculated.sevenDayRate, legacy.recentCompletionRate),
            thirtyDayRate: calculated.thirtyDayRate,
            ninetyDayRate: calculated.ninetyDayRate,
            lifetimeQualifiedDays: max(calculated.lifetimeQualifiedDays, legacy.totalCheckIns),
            lifetimeMeaningfulActions: max(calculated.lifetimeMeaningfulActions, legacy.totalCheckIns),
            lastCalculatedAt: now
        )
    }

    private func mergedContinuity(
        calculated: GrowthContinuityInfo,
        legacy: StreakSnapshot
    ) -> GrowthContinuityInfo {
        GrowthContinuityInfo(
            currentDays: max(calculated.currentDays, legacy.currentStreak),
            longestDays: max(calculated.longestDays, legacy.bestStreak),
            lastQualifiedDateKey: calculated.lastQualifiedDateKey ?? legacy.lastCompletedDateKey,
            graceDaysRemaining: legacy.freezesRemaining,
            lastRecoveryAt: calculated.lastRecoveryAt
        )
    }
}

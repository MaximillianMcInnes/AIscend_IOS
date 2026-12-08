//
//  EntryOnboardingProgressStoreTests.swift
//  AIscendTests
//

import Foundation
import Testing
@testable import AIscend

/// A missing page fails the check instead of force-unwrapping nil and crashing the whole test run.
private func page(_ page: EntryOnboardingPage, follows previous: EntryOnboardingPage, in pages: [EntryOnboardingPage]) -> Bool {
    guard let index = pages.firstIndex(of: previous) else { return false }
    return pages.firstIndex(of: page) == index + 1
}

struct EntryOnboardingProgressStoreTests {
    @Test func inProgressDraftRoundTripsAndKeepsTheCurrentPage() throws {
        let suiteName = "EntryOnboardingProgressStoreTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        var draft = EntryOnboardingDraft()
        draft.outcomeGoals = [.confidence, .career]
        draft.goals = [.skin, .symmetry]
        draft.behavioralContext.opportunity = .morning
        draft.behavioralContext.anchor = .wakeUp
        draft.behavioralContext.fallback = .beforeBed
        draft.gender = .male
        draft.name = "Max"
        draft.notificationChoice = .skipped
        draft.compoundUses = [.supplements]

        let snapshot = EntryOnboardingProgressSnapshot(
            page: .routineFallback,
            draft: draft,
            starterAction: nil,
            starterActionCompleted: false,
            routineBuildIsComplete: false
        )
        EntryOnboardingProgressStore.save(snapshot, defaults: defaults)

        let restored = try #require(EntryOnboardingProgressStore.load(defaults: defaults))
        let restoredDraft = restored.restoringDraft()
        #expect(restored.page == .routineFallback)
        #expect(restoredDraft.outcomeGoals == [.confidence, .career])
        #expect(restoredDraft.goals == [.skin, .symmetry])
        #expect(restoredDraft.behavioralContext == draft.behavioralContext)
        #expect(restoredDraft.gender == .male)
        #expect(restoredDraft.name == "Max")
        #expect(restoredDraft.notificationChoice == .skipped)
        #expect(restoredDraft.compoundUses == [.supplements])
        #expect(EntryOnboardingProgressStore.hasSavedProgress(defaults: defaults))
    }

    @MainActor
    @Test func completingEntryOnboardingClearsPartialProgress() throws {
        let suiteName = "EntryOnboardingProgressStoreTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let snapshot = EntryOnboardingProgressSnapshot(
            page: .outcomeGoals,
            draft: EntryOnboardingDraft(),
            starterAction: nil,
            starterActionCompleted: false,
            routineBuildIsComplete: false
        )
        EntryOnboardingProgressStore.save(snapshot, defaults: defaults)
        defaults.set(3, forKey: EntryWelcomeProgressStore.pageKey)

        let model = AppModel(defaults: defaults, arguments: [])
        model.completeEntryOnboarding()

        #expect(EntryOnboardingProgressStore.load(defaults: defaults) == nil)
        #expect(defaults.object(forKey: EntryWelcomeProgressStore.pageKey) == nil)
    }

    @Test func connectionNoticeOnlyAppearsForUnavailableOrLimitedPaths() {
        #expect(NetworkConnectionStatus.offline.needsConnectionNotice)
        #expect(!NetworkConnectionStatus.limited.needsConnectionNotice)
        #expect(!NetworkConnectionStatus.online.needsConnectionNotice)
        #expect(!NetworkConnectionStatus.checking.needsConnectionNotice)
    }

    @Test func activeProbeClassifiesSlowAndUnavailableConnections() {
        #expect(
            NetworkConnectionPolicy.status(
                for: .reachable(responseTime: 0.2),
                isConstrained: false
            ) == .online
        )
        #expect(
            NetworkConnectionPolicy.status(
                for: .reachable(responseTime: 3),
                isConstrained: false
            ) == .limited
        )
        #expect(
            NetworkConnectionPolicy.status(
                for: .reachable(responseTime: 0.2),
                isConstrained: true
            ) == .limited
        )
        #expect(
            NetworkConnectionPolicy.status(
                for: .unreachable,
                isConstrained: false
            ) == .offline
        )
    }

    @Test func signedOutJourneyEndsAtAccountCreationBeforeFaceCapture() {
        let pages = EntryOnboardingFlowView.classicPages

        #expect(pages.first == .meetCendi)
        #expect(pages[1] == .gender)
        #expect(pages.contains(.outcomeGoals))
        #expect(!pages.contains(.skinLabsTour))
        #expect(!pages.contains(.protocolTrackerTour))
        #expect(!pages.contains(.ratingsTour))
        #expect(pages.contains(.compoundUse))
        #expect(pages.contains(.routineBuild))
        #expect(!pages.contains(.habits))
        #expect(!pages.contains(.routineActiveDays))
        #expect(!pages.contains(.routineDayActivity))
        #expect(!pages.contains(.routineWorkout))
        #expect(!pages.contains(.routineMeals))
        // The Premium page follows the Best Self preview, right before sign-in.
        #expect(pages.last == .socialProof)
        #expect(page(.socialProof, follows: .bestVersion, in: pages))
        #expect(pages.count == 31)
        #expect(!pages.contains(.confidence))
        #expect(!pages.contains(.blindspots))
        #expect(!pages.contains(.journeyStartsNow))
        #expect(!pages.contains(.haloEffect))
        // Fitness Cendi and the five pillars moved to after sign-in.
        #expect(!pages.contains(.fitnessCendi))
        #expect(!pages.contains(.pillars))
        #expect(page(.dedication, follows: .celebrities, in: pages))
        #expect(page(.firstSteps, follows: .dedication, in: pages))
        #expect(page(.symmetry, follows: .firstSteps, in: pages))
        #expect(page(.everythingNeeded, follows: .routineWorkEnd, in: pages))
        #expect(page(.routineBuild, follows: .everythingNeeded, in: pages))
        #expect(!pages.contains(.appReview))
        #expect(page(.notifications, follows: .starterProgress, in: pages))
        #expect(!pages.contains(.growthIntro))
        #expect(!pages.contains(.routineOpportunity))
        #expect(!pages.contains(.routineContextAnchor))
        #expect(!pages.contains(.routineFallback))
        #expect(pages.contains(.starterAction))
        #expect(pages.contains(.starterProgress))
    }

    @Test func streamlinedJourneyAsksTheSameQuestionsOnFewerPages() {
        let classic = EntryOnboardingFlowView.classicPages
        let streamlined = EntryOnboardingFlowView.streamlinedPages

        // Gender/name/age and the goal pages are back to one question per page; only Your day stays merged.
        #expect(streamlined.count == 28)
        #expect(streamlined.first == .gender)
        #expect(streamlined.last == .socialProof)
        #expect(Set(streamlined).count == streamlined.count)

        // Every classic page is either kept or folded into a merged page.
        for page in classic {
            let host = EntryOnboardingFlowView.resumePage(for: page, in: .streamlined)
            #expect(host.map(streamlined.contains) == true, "\(page) has no home in the streamlined journey")
        }

        #expect(page(.age, follows: .gender, in: streamlined))
        #expect(page(.name, follows: .age, in: streamlined))
        #expect(page(.heightWeight, follows: .name, in: streamlined))
        #expect(page(.outcomePlan, follows: .goals, in: streamlined))
        // Your day sits where the first routine-time question used to be.
        #expect(page(.yourDay, follows: .compoundUse, in: streamlined))
        // Notifications follow Your day, so its example nudges use their own times.
        #expect(page(.notifications, follows: .yourDay, in: streamlined))
        // Optional notes for Cendi sit between the reminders and the plan build.
        #expect(page(.cendiNotes, follows: .notifications, in: streamlined))
        // yourPotential already shows the projection's numbers.
        #expect(!streamlined.contains(.potentialProjection))
        #expect(page(.everythingNeeded, follows: .cendiNotes, in: streamlined))
        #expect(!streamlined.contains(.aboutYou))
        #expect(!streamlined.contains(.focusGoals))
        #expect(!streamlined.contains(.meetCendi))
        #expect(!streamlined.contains(.routineBedTime))
    }

    @Test func savedProgressMovesBetweenVariants() {
        #expect(EntryOnboardingFlowView.resumePage(for: .name, in: .streamlined) == .name)
        #expect(EntryOnboardingFlowView.resumePage(for: .goals, in: .streamlined) == .goals)
        #expect(EntryOnboardingFlowView.resumePage(for: .aboutYou, in: .streamlined) == .gender)
        #expect(EntryOnboardingFlowView.resumePage(for: .meetCendi, in: .streamlined) == .gender)
        #expect(EntryOnboardingFlowView.resumePage(for: .focusGoals, in: .streamlined) == .outcomeGoals)
        #expect(EntryOnboardingFlowView.resumePage(for: .routineWorkEnd, in: .streamlined) == .yourDay)
        #expect(EntryOnboardingFlowView.resumePage(for: .routineMeals, in: .streamlined) == .routineBuild)
        #expect(EntryOnboardingFlowView.resumePage(for: .aboutYou, in: .classic) == .gender)
        #expect(EntryOnboardingFlowView.resumePage(for: .focusGoals, in: .classic) == .outcomeGoals)
        #expect(EntryOnboardingFlowView.resumePage(for: .yourDay, in: .classic) == .routineWakeTime)
    }

    @Test func bodyMetricDefaultsOnlyFillUntouchedValues() {
        var draft = EntryOnboardingDraft()
        draft.gender = .male
        draft.applyTypicalBodyMetricsIfUntouched(usesMetric: true)
        #expect(draft.usesMetricMeasurements)
        #expect(draft.heightCentimeters == 178)
        #expect(draft.heightFeet == 5 && draft.heightInches == 10)

        var edited = EntryOnboardingDraft()
        edited.gender = .female
        edited.weightPounds = 190
        edited.applyTypicalBodyMetricsIfUntouched(usesMetric: true)
        #expect(edited.weightPounds == 190)
        #expect(!edited.usesMetricMeasurements)
    }

    @Test func retiredAppReviewPageResumesAtNotifications() {
        #expect(EntryOnboardingFlowView.resumePage(for: .appReview) == .notifications)
    }

    @Test func retiredEndingPagesResumeAtTheSingleValueReveal() {
        let retiredPages: [EntryOnboardingPage] = [
            .growthIntro,
            .routineOpportunity,
            .routineContextAnchor,
            .routineFallback
        ]

        for page in retiredPages {
            #expect(EntryOnboardingFlowView.resumePage(for: page) == .valueReveal)
        }
        #expect(EntryOnboardingFlowView.resumePage(for: .skinLabsTour) == .symmetry)
        #expect(EntryOnboardingFlowView.resumePage(for: .habits) == .compoundUse)
        #expect(EntryOnboardingFlowView.resumePage(for: .routineWorkout) == .routineBuild)
        #expect(EntryOnboardingFlowView.resumePage(for: .routineBuild) == .routineBuild)
    }
}

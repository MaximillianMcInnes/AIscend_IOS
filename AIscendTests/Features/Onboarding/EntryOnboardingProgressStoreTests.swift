//
//  EntryOnboardingProgressStoreTests.swift
//  AIscendTests
//

import Foundation
import Testing
@testable import AIscend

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
        #expect(pages.last == .faceScan)
        #expect(pages.count == 30)
        #expect(!pages.contains(.confidence))
        #expect(!pages.contains(.blindspots))
        #expect(!pages.contains(.journeyStartsNow))
        #expect(pages.firstIndex(of: .celebrities)! + 1 == pages.firstIndex(of: .haloEffect)!)
        #expect(pages.firstIndex(of: .haloEffect)! + 1 == pages.firstIndex(of: .dedication)!)
        #expect(pages.firstIndex(of: .dedication)! + 1 == pages.firstIndex(of: .firstSteps)!)
        #expect(pages.firstIndex(of: .firstSteps)! + 1 == pages.firstIndex(of: .symmetry)!)
        #expect(pages.firstIndex(of: .routineWorkEnd)! + 1 == pages.firstIndex(of: .everythingNeeded)!)
        #expect(pages.firstIndex(of: .everythingNeeded)! + 1 == pages.firstIndex(of: .routineBuild)!)
        #expect(!pages.contains(.appReview))
        #expect(pages.firstIndex(of: .starterProgress)! + 1 == pages.firstIndex(of: .notifications)!)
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

        #expect(streamlined.count == 24)
        #expect(streamlined.first == .meetCendi)
        #expect(streamlined.last == .faceScan)
        #expect(Set(streamlined).count == streamlined.count)

        // Every classic page is either kept or folded into a merged page.
        for page in classic {
            let host = EntryOnboardingFlowView.resumePage(for: page, in: .streamlined)
            #expect(host.map(streamlined.contains) == true, "\(page) has no home in the streamlined journey")
        }

        // Merged pages sit where the first question they replace used to be.
        #expect(streamlined.firstIndex(of: .aboutYou)! + 1 == streamlined.firstIndex(of: .heightWeight)!)
        #expect(streamlined.firstIndex(of: .focusGoals)! + 1 == streamlined.firstIndex(of: .outcomePlan)!)
        #expect(streamlined.firstIndex(of: .compoundUse)! + 1 == streamlined.firstIndex(of: .yourDay)!)
        #expect(streamlined.firstIndex(of: .yourDay)! + 1 == streamlined.firstIndex(of: .everythingNeeded)!)
        #expect(!streamlined.contains(.gender))
        #expect(!streamlined.contains(.goals))
        #expect(!streamlined.contains(.routineBedTime))
    }

    @Test func savedProgressMovesBetweenVariants() {
        #expect(EntryOnboardingFlowView.resumePage(for: .name, in: .streamlined) == .aboutYou)
        #expect(EntryOnboardingFlowView.resumePage(for: .goals, in: .streamlined) == .focusGoals)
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

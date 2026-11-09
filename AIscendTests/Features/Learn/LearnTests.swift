import Foundation
import Testing

@testable import AIscend

@MainActor
struct LearnTests {
    private let now = Date(timeIntervalSince1970: 1_793_700_000)
    private let offer = LearnOffer.glowPlanSmile

    private func store() -> LearnProgressStore {
        LearnProgressStore(userID: "tester", defaults: UserDefaults(suiteName: "LearnTests.\(UUID().uuidString)")!, now: now)
    }

    // MARK: Catalogue rules

    @Test func everyCitedSourceExists() {
        for lesson in LearnCatalogue.lessons {
            #expect(lesson.sources.count == lesson.sourceIDs.count, "\(lesson.id) cites a missing source")
        }
    }

    @Test func healthAndSafetyLessonsAreSourcedAndComplete() {
        for lesson in LearnCatalogue.lessons where lesson.status == .ready {
            #expect(!lesson.objective.isEmpty && !lesson.explanation.isEmpty && !lesson.example.isEmpty && !lesson.action.isEmpty, "\(lesson.id)")
            if lesson.evidence != .styleTip {
                #expect(!lesson.sourceIDs.isEmpty, "\(lesson.id) makes health claims without a source")
            }
        }
    }

    @Test func safetyAndTechniqueAreNeverPremium() {
        for lesson in LearnCatalogue.lessons where lesson.access == .premium {
            #expect(lesson.evidence == .styleTip, "\(lesson.id) locks health or safety content")
        }
    }

    @Test func futureLessonsHaveNoContentAndHairIsFuture() {
        let hair = LearnCatalogue.lesson("hair.guide")
        #expect(hair?.status == .future)
        for lesson in LearnCatalogue.lessons where lesson.status == .future {
            #expect(lesson.explanation.isEmpty && lesson.action.isEmpty)
        }
    }

    @Test func checksPointAtARealOption() {
        for lesson in LearnCatalogue.lessons {
            if let check = lesson.check {
                #expect(check.options.indices.contains(check.answerIndex), "\(lesson.id)")
            }
        }
    }

    @Test func focusAreasOrderTopicsWithoutHidingAny() {
        let ordered = LearnCatalogue.pillars(focus: [.skin])
        #expect(ordered.first == .skin)
        #expect(Set(ordered) == Set(LearnCatalogue.pillars(focus: [])))
    }

    // MARK: Progress

    @Test func completionAndAnswersPersist() {
        let defaults = UserDefaults(suiteName: "LearnTests.\(UUID().uuidString)")!
        let lesson = LearnCatalogue.lesson("smile.brushing")!
        let first = LearnProgressStore(userID: "u", defaults: defaults, now: now)
        first.answer(lesson, option: 1)
        first.answer(lesson, option: 0) // first answer sticks
        first.complete(lesson)

        let reopened = LearnProgressStore(userID: "u", defaults: defaults, now: now.addingTimeInterval(8 * 86_400))
        #expect(reopened.isCompleted(lesson))
        #expect(reopened.progress.checkAnswers[lesson.id] == 1)
        #expect(reopened.previousVisit == now)

        LearnProgressStore.clearStoredData(userID: "u", defaults: defaults)
        #expect(!LearnProgressStore(userID: "u", defaults: defaults).isCompleted(lesson))
    }

    @Test func nextLessonSkipsDoneAndLockedLessons() {
        let store = store()
        let freeOnly = LearnCatalogue.visibleLessons.filter { $0.status == .ready && $0.access == .free }
        freeOnly.forEach { store.complete($0) }
        #expect(store.nextLesson(focus: [], isPremium: false) == nil)
        #expect(store.nextLesson(focus: [], isPremium: true)?.access == .premium)
    }

    // MARK: Offer limits

    @Test func premiumUsersNeverSeeOffers() {
        #expect(!LearnOfferRules.canShow(offer, progress: LearnProgress(), isPremium: true, now: now))
        #expect(LearnOfferRules.canShow(offer, progress: LearnProgress(), isPremium: false, now: now))
    }

    @Test func oneOfferPerDayButTheSameOneCanReappear() {
        let store = store()
        let lesson = LearnCatalogue.lesson("smile.brushing")!
        let other = LearnOffer(id: "other", feature: .glowUpRoutine, cendiLine: "", includes: [], free: "", notPromised: "")
        store.recordShown(offer, lesson: lesson, now: now)
        #expect(store.canShow(offer, isPremium: false, now: now))
        #expect(!store.canShow(other, isPremium: false, now: now))
        #expect(store.canShow(other, isPremium: false, now: now.addingTimeInterval(86_400)))
    }

    @Test func dismissalSnoozesThenStopsForGood() {
        let store = store()
        let lesson = LearnCatalogue.lesson("smile.brushing")!
        store.dismiss(offer, lesson: lesson, now: now)
        #expect(!store.canShow(offer, isPremium: false, now: now.addingTimeInterval(29 * 86_400)))
        let later = now.addingTimeInterval(31 * 86_400)
        #expect(store.canShow(offer, isPremium: false, now: later))
        store.dismiss(offer, lesson: lesson, now: later)
        #expect(!store.canShow(offer, isPremium: false, now: later.addingTimeInterval(365 * 86_400)))
    }
}

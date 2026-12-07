import Foundation
import Testing

@testable import AIscend

// MARK: - Fixtures

private enum Fixture {
    static let timezone = "Europe/London"

    static var calendar: Calendar { GlowPlanDates.calendar(timezoneID: timezone) }

    static func date(_ key: String, hour: Int = 9) -> Date {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: hour))!
    }

    struct Face {
        var faceShape = "Round"
        var faceLength = "ideal"
        var thirds = "ideal"
        var browColour = "light brown"
        var browSymmetry = "Symetical"
        var jaw = "normal"
        var contrast = "medium"
        var noseWidth = "ideal"
        var quality = #"{"blur_score": 0.92, "face_visibility": 0.97, "warnings": []}"#
        var scanID = "scan-a"
        var savedAt = Fixture.date("2026-10-08")
    }

    static func record(_ face: Face = Face()) -> PersistedScanRecord {
        let json = """
        {
          "data": {
            "Scores": {"overall": 72, "potential": 84, "eyes": 70, "jaw": 71},
            "front_profile": {
              "face": {"face_shape": "\(face.faceShape)", "width_height": "\(face.faceLength)", "facial_thirds": "\(face.thirds)", "nose_width": "\(face.noseWidth)", "facial_symmetry": "Good"},
              "eyes": {"eyebrows_colour": "\(face.browColour)", "eyebrow_symmetry": "\(face.browSymmetry)", "eyebrow_type": "Straight Brows", "canthal_tilt": "neutral"},
              "jaw_area": {"visibility": "\(face.jaw)", "chin": "ideal"}
            },
            "colouring": {"contrast": "\(face.contrast)", "undertone": "neutral"},
            "landmark_analysis": {
              "overall": {"score": 72, "confidence": 0.9, "valid": true},
              "categories": {"symmetry": {"score": 80, "confidence": 0.9, "valid": true, "metrics": {}}},
              "quality": \(face.quality)
            }
          }
        }
        """
        let payload = try! JSONDecoder().decode(ScanPayload.self, from: Data(json.utf8))
        return PersistedScanRecord(
            payload: payload,
            meta: ScanResultMeta(frontUrl: "https://example.test/\(face.scanID).jpg", sideUrl: nil, type: "premium", scanId: face.scanID, source: "scan-flow"),
            savedAt: face.savedAt
        )
    }

    static func preferences(_ configure: (inout GlowPlanPreferences) -> Void = { _ in }) -> GlowPlanPreferences {
        var prefs = GlowPlanPreferences()
        prefs.currencyCode = "GBP"
        prefs.maintenanceWeekday = 1
        configure(&prefs)
        return prefs
    }

    static func plan(
        _ prefs: GlowPlanPreferences,
        face: Face? = Face(),
        mode: GlowPlanMode = .personalised,
        start: String = "2026-10-08",
        timezone: String = Fixture.timezone
    ) throws -> GlowPlan {
        let assessment = face.map { GlowPlanObservations.assess(record($0)) }
        return try GlowPlanEngine.makePlan(
            GlowPlanInput(ownerID: "user-1", mode: mode, preferences: prefs, assessment: assessment,
                          startDate: start, timezoneID: timezone, now: date(start))
        )
    }

    static func projects(_ plan: GlowPlan) -> Set<String> {
        Set(plan.activeActions.compactMap { GlowPlanCatalogue.template($0.templateID)?.projectID })
    }

    static let hairAndBrows = preferences {
        $0.priorities = [.hair, .brows]
        $0.browLook = .moreDefined
        $0.hairTexture = .straight
        $0.hairLength = .short
        $0.hasBarberAccess = true
        $0.reversibleCosmeticsOK = true
        $0.budget = .moderate
        $0.ageBand = .age25to34
        $0.completedIntake = true
    }

    static let beardAndClothes = preferences {
        $0.priorities = [.facialHair, .clothes]
        $0.presentation = [.sharper]
        $0.facialHair = .full
        $0.wantsFacialHair = true
        $0.facialHairStyle = .shortBeard
        $0.budget = .low
        $0.ageBand = .age25to34
        $0.completedIntake = true
    }
}

private struct NoCloud: GlowPlanCloudSyncing {
    func push(plan: GlowPlan, preferences: GlowPlanPreferences, userID: String) async throws {}
    func fetch(userID: String) async throws -> (plan: GlowPlan, preferences: GlowPlanPreferences)? { nil }
}

@MainActor
private func makeStore(defaults: UserDefaults, now: @escaping () -> Date = { Fixture.date("2026-10-08") }) -> GlowPlanStore {
    GlowPlanStore(defaults: defaults, cloud: NoCloud(), clock: now, timezone: { TimeZone(identifier: Fixture.timezone)! })
}

private func freshDefaults() -> UserDefaults {
    let name = "glowplan-tests-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defaults.removePersistentDomain(forName: name)
    return defaults
}

// MARK: - Plan generation and calendar

struct GlowPlanGenerationTests {
    @Test func reliableScanProducesADated60DayCalendar() throws {
        let plan = try Fixture.plan(Fixture.hairAndBrows)
        let calendar = Fixture.calendar

        #expect(plan.mode == .personalised)
        #expect(plan.startDate == "2026-10-08")
        for offset in [0, 9, 20, 29, 59] {
            let day = GlowPlanDates.adding(offset, to: plan.startDate, calendar: calendar)
            let items = GlowPlanCalendar.occurrences(in: plan, on: day, today: plan.startDate)
            #expect(items.contains { $0.actionID == "oral.morning" }, "day \(offset) has daily foundations")
            #expect(items.allSatisfy { $0.localDate == day })
        }
        // Day 1 is the setup step; project steps are spread across the following days.
        #expect(plan.action("review.setup")?.scheduledDate == "2026-10-08")
        #expect(plan.action("review.reflection")?.scheduledDate == "2026-11-06")
        #expect(plan.action("review.programme")?.scheduledDate == "2026-12-06")
        let datedSteps = plan.activeActions.filter { $0.recurrence.isOneOff && $0.scheduledDate != nil }
        let days = datedSteps.compactMap(\.scheduledDate)
        #expect(Set(days).count == days.count, "at most one dated step per day")
        // Deterministic interleaving: top project's first step on Day 2, the next project's on Day 3.
        #expect(plan.action("brows.lightCheck")?.scheduledDate == "2026-10-09")
        #expect(plan.action("hair.silhouetteTrial")?.scheduledDate == "2026-10-10")
        #expect(plan.action("hair.cut")?.scheduledDate == nil, "no appointment date is invented")
    }

    @Test func differentProfilesGetDifferentProjectsButShareFoundations() throws {
        let a = try Fixture.plan(Fixture.hairAndBrows)
        let b = try Fixture.plan(Fixture.beardAndClothes)

        #expect(Fixture.projects(a).isSuperset(of: ["hair", "brows"]))
        #expect(!Fixture.projects(a).contains("facialHair"))
        #expect(Fixture.projects(b).isSuperset(of: ["facialHair", "wardrobe"]))
        #expect(!Fixture.projects(b).contains("hair"))
        #expect(a.action("oral.morning")?.reason == b.action("oral.morning")?.reason)
        #expect(a.action("oral.morning")?.basis == .general)
        #expect(a.chosenPriorities.map(\.id) != b.chosenPriorities.map(\.id))
    }

    @Test func lowQualityScanIsUnusableAndFallsBackHonestly() throws {
        var face = Fixture.Face()
        face.quality = #"{"blur_score": 0.2, "face_visibility": 0.5, "warnings": ["too dark"]}"#
        let assessment = GlowPlanObservations.assess(Fixture.record(face))
        #expect(assessment.status == .unusable)
        #expect(assessment.usableObservations.isEmpty)

        let plan = try Fixture.plan(Fixture.hairAndBrows, face: face)
        #expect(plan.activeActions.allSatisfy { $0.basis != .scanAndPreference })
        #expect(plan.action("brows.lightCheck") == nil)
    }

    @Test func lightingWarningExcludesOnlyColourReadings() throws {
        var face = Fixture.Face()
        face.quality = #"{"blur_score": 0.9, "face_visibility": 0.95, "warnings": ["Image too dark"]}"#
        let assessment = GlowPlanObservations.assess(Fixture.record(face))
        #expect(assessment.status == .limited)
        #expect(assessment.usable(GlowPlanFields.browColour) == nil)
        #expect(assessment.usable(GlowPlanFields.faceShape) != nil)
        #expect(assessment.excludedObservations.first { $0.field == GlowPlanFields.browColour }?.unusableReason?.contains("lighting") == true)

        let plan = try Fixture.plan(Fixture.hairAndBrows, face: face)
        #expect(plan.action("brows.tempTrial")?.basis == .preference, "trial still offered from the stated preference, not the scan")
        #expect(plan.action("hair.silhouetteTrial")?.basis == .scanAndPreference)
    }

    @Test func lowTimeZeroBudgetHasNoPaidDefaultsAndDefersProjects() throws {
        var prefs = Fixture.hairAndBrows
        prefs.budget = GlowPlanBudget.none
        prefs.capacity = .low
        let plan = try Fixture.plan(prefs)

        let paid = plan.activeActions.filter { GlowPlanCatalogue.template($0.templateID)?.cost.requiresSpending == true }
        #expect(paid.isEmpty)
        #expect(plan.action("hair.book") == nil)
        #expect(plan.action("brows.tempTrial") == nil)
        let activeProjects = Fixture.projects(plan)
        #expect(activeProjects.count == 1, "low-time mode keeps one project active")
        #expect(plan.actions.contains { $0.deferred })
        let today = GlowPlanCalendar.occurrences(in: plan, on: "2026-10-10", today: "2026-10-10")
        let dailies = today.filter { plan.action($0.actionID)?.recurrence.rule == .daily }
        #expect(dailies.count <= 3)
    }

    @Test func statedTimeBudgetAlsoActivatesLowTimeScheduling() throws {
        var prefs = Fixture.hairAndBrows
        prefs.capacity = .standard
        prefs.dailyMinutes = 5
        prefs.weeklyProjectMinutes = 20
        let plan = try Fixture.plan(prefs)

        #expect(prefs.usesLowTimeScheduling)
        #expect(Fixture.projects(plan).count == 1)
        #expect(plan.actions.contains { $0.deferred })
        let firstProjectDates = plan.activeActions
            .filter { GlowPlanCatalogue.template($0.templateID)?.projectID != nil && $0.recurrence.isOneOff }
            .compactMap(\.scheduledDate)
            .sorted()
        if firstProjectDates.count > 1 {
            #expect(GlowPlanDates.days(from: firstProjectDates[0], to: firstProjectDates[1], calendar: Fixture.calendar) >= 2)
        }
    }

    @Test func unknownEligibilityNeverSchedulesPurchasesOrAppointments() throws {
        var prefs = Fixture.hairAndBrows
        prefs.budget = nil
        prefs.hasBarberAccess = nil
        prefs.reversibleCosmeticsOK = nil
        let plan = try Fixture.plan(prefs)

        #expect(plan.activeActions.allSatisfy { GlowPlanCatalogue.template($0.templateID)?.cost.requiresSpending != true })
        #expect(plan.action("hair.book") == nil)
        #expect(plan.action("hair.cut") == nil)
        #expect(plan.action("brows.tempTrial") == nil)
    }

    @Test func exclusionsRemoveProjectsAndDependents() throws {
        var noBeard = Fixture.beardAndClothes
        noBeard.facialHair = GlowPlanFacialHair.none
        #expect(!Fixture.projects(try Fixture.plan(noBeard)).contains("facialHair"))

        var tint = Fixture.hairAndBrows
        tint.tintInterest = true
        tint.hasBrowProfessionalAccess = true
        #expect(try Fixture.plan(tint).action("brows.tintAppointment") != nil)

        var reacted = tint
        reacted.exclusions = [.dyeReaction]
        let plan = try Fixture.plan(reacted)
        #expect(plan.action("brows.tintConsult") == nil)
        #expect(plan.action("brows.tintAppointment") == nil)

        var minor = tint
        minor.ageBand = .under18
        #expect(try Fixture.plan(minor).action("brows.tintConsult") == nil)

        var noTint = tint
        noTint.tintInterest = false
        #expect(try Fixture.plan(noTint).action("brows.tintTest") == nil)
    }

    @Test func darkBrowsGetShapeNotColour() throws {
        var face = Fixture.Face()
        face.browColour = "black"
        let plan = try Fixture.plan(Fixture.hairAndBrows, face: face)
        #expect(plan.action("brows.tempTrial") == nil)
        #expect(plan.action("brows.brush") != nil)
        #expect(plan.chosenPriorities.first { $0.id == "brows" }?.explanation.contains("black") == true)
    }

    @Test func changingARelevantObservationChangesTheActionButIrrelevantOnesDoNot() throws {
        let base = try Fixture.plan(Fixture.hairAndBrows)

        var longFace = Fixture.Face()
        longFace.faceShape = "Rectangular"
        let changed = try Fixture.plan(Fixture.hairAndBrows, face: longFace)
        #expect(base.action("hair.silhouetteTrial")?.personalNote != changed.action("hair.silhouetteTrial")?.personalNote)

        var wideNose = Fixture.Face()
        wideNose.noseWidth = "Too wide"
        let irrelevant = try Fixture.plan(Fixture.hairAndBrows, face: wideNose)
        func signature(_ plan: GlowPlan) -> [String] {
            plan.actions.map { "\($0.id)|\($0.reason)|\($0.personalNote ?? "")|\($0.scheduledDate ?? "")" }
        }
        #expect(signature(base) == signature(irrelevant))
    }

    @Test func everyScanBasedActionResolvesToThisScanVersion() throws {
        let plan = try Fixture.plan(Fixture.hairAndBrows)
        let assessment = try #require(plan.assessment)
        #expect(plan.scanVersion == assessment.scanVersion)
        let scanBased = plan.actions.filter { $0.basis == .scanAndPreference }
        #expect(!scanBased.isEmpty)
        for action in scanBased {
            #expect(!action.preferenceIDs.isEmpty)
            for id in action.observationIDs {
                let observation = try #require(assessment.observation(id: id))
                #expect(observation.scanID == plan.scanID)
                #expect(observation.isUsable)
            }
        }
        for action in plan.actions where action.basis == .general {
            #expect(action.observationIDs.isEmpty)
        }
        #expect(GlowPlanBasis.scanAndPreference.label == "Based on your scan")
        #expect(GlowPlanBasis.preference.label == "Based on your goals")
        #expect(GlowPlanBasis.general.label == "General habit")
    }

    @Test func starterPlanIsMinimalAndNeverScanBased() throws {
        let plan = try Fixture.plan(Fixture.preferences(), face: nil, mode: .basic)
        let dailies = plan.actions.filter { $0.recurrence.rule == .daily }
        #expect(dailies.map(\.id) == ["oral.morning", "starter.tidy", "oral.evening"])
        #expect(plan.actions.filter { if case .weekly = $0.recurrence.rule { return true }; return false }.count == 1)
        #expect(plan.actions.filter { if case .monthlyOnDay = $0.recurrence.rule { return true }; return false }.count == 1)
        #expect(plan.actions.allSatisfy { $0.basis == .general })
        #expect(plan.assessment == nil)
        #expect(plan.actions.allSatisfy { GlowPlanCatalogue.template($0.templateID)?.projectID == nil })
    }
}

// MARK: - Recurrence, dependencies and time

struct GlowPlanSchedulingTests {
    @Test func crossDeviceMergeKeepsBothHistoriesAndCreatesANewerRevision() throws {
        var local = try Fixture.plan(Fixture.hairAndBrows)
        var remote = local
        local.revision = 4
        remote.revision = 5
        local.updatedAt = Fixture.date("2026-10-09")
        remote.updatedAt = Fixture.date("2026-10-10")
        local.records["oral.morning@2026-10-09"] = GlowPlanOccurrenceRecord(
            occurrenceID: "oral.morning@2026-10-09", actionID: "oral.morning", localDate: "2026-10-09",
            status: .completed, completedAt: Fixture.date("2026-10-09"), decision: nil,
            snoozedUntil: nil, userEdited: true, updatedAt: Fixture.date("2026-10-09")
        )
        remote.records["oral.evening@2026-10-10"] = GlowPlanOccurrenceRecord(
            occurrenceID: "oral.evening@2026-10-10", actionID: "oral.evening", localDate: "2026-10-10",
            status: .completed, completedAt: Fixture.date("2026-10-10"), decision: nil,
            snoozedUntil: nil, userEdited: true, updatedAt: Fixture.date("2026-10-10")
        )

        let merged = GlowPlanMerger.reconcile(local: local, remote: remote)

        #expect(merged.records.count == 2)
        #expect(merged.revision == 6)
        #expect(merged.updatedAt > remote.updatedAt)
    }

    @Test func oneOffsAppearExactlyOnce() throws {
        let plan = try Fixture.plan(Fixture.hairAndBrows)
        let calendar = Fixture.calendar
        var count = 0
        for offset in 0..<90 {
            let day = GlowPlanDates.adding(offset, to: plan.startDate, calendar: calendar)
            count += GlowPlanCalendar.occurrences(in: plan, on: day, today: plan.startDate).filter { $0.actionID == "hair.references" }.count
        }
        #expect(count == 1)
    }

    @Test func monthlyRuleClampsShortMonthsAndLeapYears() {
        let calendar = Fixture.calendar
        func monthly(start: String, days: Int) -> [String] {
            (0..<days).map { GlowPlanDates.adding($0, to: start, calendar: calendar) }
                .filter { GlowPlanCalendar.isMonthlyOccurrence($0, anchorDay: 31, start: start, calendar: calendar) }
        }
        #expect(monthly(start: "2027-01-31", days: 100) == ["2027-04-30"])
        #expect(monthly(start: "2028-01-31", days: 70) == ["2028-03-31"])
    }

    @Test func completionAnchoredIntervalsFollowTheLastCompletion() throws {
        var plan = try Fixture.plan(Fixture.beardAndClothes)
        let calendar = Fixture.calendar
        let maintain = try #require(plan.action("facialHair.maintain"))
        #expect(GlowPlanCalendar.nextDue(maintain, in: plan, calendar: calendar) == nil, "not due until the first shape is done")

        func complete(_ id: String, on day: String, decision: GlowPlanDecision? = nil) {
            plan.records["\(id)@\(day)"] = GlowPlanOccurrenceRecord(
                occurrenceID: "\(id)@\(day)", actionID: id, localDate: day, status: .completed,
                completedAt: Fixture.date(day), decision: decision, snoozedUntil: nil, userEdited: true, updatedAt: Fixture.date(day)
            )
        }
        complete("facialHair.compare", on: "2026-10-09", decision: .done)
        complete("facialHair.firstShape", on: "2026-10-12", decision: .keep)
        #expect(GlowPlanCalendar.nextDue(maintain, in: plan, calendar: calendar) == "2026-10-19")

        // Done three days late: the next one counts from the actual completion, not the old schedule.
        complete("facialHair.maintain", on: "2026-10-22")
        #expect(GlowPlanCalendar.nextDue(maintain, in: plan, calendar: calendar) == "2026-10-29")

        // Overdue shows once today, never one row per missed interval.
        let overdue = GlowPlanCalendar.occurrences(in: plan, on: "2026-11-10", today: "2026-11-10").filter { $0.actionID == "facialHair.maintain" }
        #expect(overdue.count == 1)
        #expect(overdue.first?.overdueSince == "2026-10-29")
    }

    @Test func daylightSavingNeitherDuplicatesNorDropsDates() {
        for (zone, start, transition) in [("Europe/London", "2026-10-20", "2026-10-25"), ("America/New_York", "2027-03-08", "2027-03-14")] {
            let calendar = GlowPlanDates.calendar(timezoneID: zone)
            let keys = (0..<28).map { GlowPlanDates.adding($0, to: start, calendar: calendar) }
            #expect(Set(keys).count == 28)
            #expect(keys.filter { $0 == transition }.count == 1)
            #expect(GlowPlanDates.days(from: start, to: keys[27], calendar: calendar) == 27)
        }
    }

    @Test func missingAWeekCreatesNoBacklog() throws {
        let plan = try Fixture.plan(Fixture.hairAndBrows)
        let today = "2026-10-18"
        let items = GlowPlanCalendar.occurrences(in: plan, on: today, today: today)
        #expect(items.filter { $0.actionID == "oral.morning" }.count == 1)
        #expect(items.allSatisfy { $0.localDate == today })
        let past = GlowPlanCalendar.occurrences(in: plan, on: "2026-10-12", today: today)
        #expect(past.first { $0.actionID == "oral.morning" }?.status == .missed)
        // Missed one-offs become rescheduling choices, not stacked rows.
        #expect(!GlowPlanCalendar.needsReschedule(in: plan, today: today).isEmpty)
        #expect(!items.contains { $0.actionID == "hair.silhouetteTrial" })
    }

    @Test func dependencyCyclesAreRejected() throws {
        var plan = try Fixture.plan(Fixture.hairAndBrows)
        let index = try #require(plan.actions.firstIndex { $0.id == "hair.references" })
        plan.actions[index].prerequisiteActionIDs = ["hair.barberBrief"]
        #expect(throws: GlowPlanValidationError.self) {
            try GlowPlanValidator.validate(plan, preferences: Fixture.hairAndBrows)
        }
    }
}

// MARK: - Content safety

struct GlowPlanContentTests {
    @Test func catalogueHasNoUnsupportedOrSkincareContent() {
        for template in GlowPlanCatalogue.templates {
            let text = ([template.title, template.outcome, template.limitations, template.safety ?? ""] + template.steps)
                .joined(separator: " ").lowercased()
            for term in GlowPlanCatalogue.forbiddenTerms {
                #expect(!text.contains(term), "\(template.id) contains \(term)")
            }
            for source in template.sourceIDs {
                #expect(GlowPlanSources.source(source) != nil, "\(template.id) cites unknown source \(source)")
            }
            #expect(!template.completionCriterion.isEmpty)
            #expect(!template.steps.isEmpty)
        }
    }

    @Test func mewingIsAnsweredButNeverScheduled() throws {
        #expect(GlowPlanCatalogue.mewingAnswer.contains("no established evidence"))
        #expect(GlowPlanCatalogue.mewingSourceIDs.allSatisfy { GlowPlanSources.source($0) != nil })
        #expect(GlowPlanCatalogue.templates.allSatisfy { !$0.id.lowercased().contains("mew") })

        var plan = try Fixture.plan(Fixture.hairAndBrows)
        let index = try #require(plan.actions.firstIndex { $0.id == "hair.dailyStyle" })
        plan.actions[index].tailoredSteps = ["Hold mewing tongue posture for 10 minutes."]
        #expect(throws: GlowPlanValidationError.self) {
            try GlowPlanValidator.validate(plan, preferences: Fixture.hairAndBrows)
        }
    }

    @Test func scanBasisWithoutObservationIsRejected() throws {
        var plan = try Fixture.plan(Fixture.hairAndBrows)
        let index = try #require(plan.actions.firstIndex { $0.id == "oral.morning" })
        plan.actions[index].basis = .scanAndPreference
        #expect(throws: GlowPlanValidationError.self) {
            try GlowPlanValidator.validate(plan, preferences: Fixture.hairAndBrows)
        }
    }

    @Test func personalisedPlanMustMatchItsAssessmentVersion() throws {
        var plan = try Fixture.plan(Fixture.hairAndBrows)
        plan.scanVersion = "stale-version"
        #expect(throws: GlowPlanValidationError.self) {
            try GlowPlanValidator.validate(plan, preferences: Fixture.hairAndBrows)
        }
    }
}

// MARK: - Access states

struct GlowPlanAccessTests {
    @Test func accessStateFollowsAllFourInputs() {
        let resolve = GlowPlanAccess.resolve
        #expect(resolve(false, .gated, .none, .idle, .basic) == .starterNoScan(signedIn: false))
        #expect(resolve(true, .gated, .none, .idle, .basic).primaryCTA == .startScan)
        #expect(resolve(true, .granted, .none, .idle, .basic) == .starterEntitledNoScan)
        #expect(resolve(true, .granted, .none, .idle, .basic).primaryCTA != .unlockPlan)
        #expect(resolve(true, .gated, .usable, .idle, .basic).primaryCTA == .unlockPlan)
        #expect(resolve(true, .granted, .unusable, .idle, .basic).primaryCTA == .retryScan)
        #expect(resolve(true, .gated, .unusable, .idle, .basic).primaryCTA == .retryScan, "payment can't fix scan quality")
        #expect(resolve(true, .granted, .usable, .failed("x"), .personalised) == .generationFailed(hasPreviousPlan: true))
        #expect(resolve(true, .granted, .usable, .failed("x"), .basic).primaryCTA == .retryGeneration, "technical failures never ask for payment")
        #expect(resolve(true, .granted, .unusable, .failed("x"), .personalised) == .scanUnusable, "scan recovery outranks an old generation failure")
        #expect(resolve(true, .granted, .none, .failed("x"), .personalised) == .starterEntitledNoScan, "missing scan never shows a stale generation error")
        #expect(resolve(true, .granted, .limited, .ready, .personalised) == .personalised)
    }
}

// MARK: - Store

@MainActor
struct GlowPlanStoreTests {
    @Test func guestAndSignedInWithoutScanGetWorkingStarterTasks() throws {
        let store = makeStore(defaults: freshDefaults())
        store.configure(userID: nil, isEntitled: false, onboardingGoals: [])
        #expect(store.renderState == .starterNoScan(signedIn: false))
        #expect(store.plan?.mode == .basic)
        let today = store.occurrences(on: store.todayKey)
        #expect(today.map(\.actionID) == ["oral.morning", "starter.tidy", "oral.evening"])

        let first = try #require(today.first)
        store.complete(first)
        #expect(store.occurrences(on: store.todayKey).first?.status == .completed)

        store.configure(userID: "user-1", isEntitled: true, onboardingGoals: [.hair])
        #expect(store.renderState == .starterEntitledNoScan)
        #expect(store.renderState.primaryCTA == .startScan)
        #expect(store.occurrences(on: store.todayKey).first { $0.actionID == "oral.morning" }?.status == .completed, "guest progress migrates on sign-in")
    }

    @Test func progressPersistsAcrossRestart() throws {
        let defaults = freshDefaults()
        let store = makeStore(defaults: defaults)
        store.configure(userID: "user-1", isEntitled: true, onboardingGoals: [.hair, .eyes])
        store.savePreferences(Fixture.hairAndBrows)
        store.ingest(Fixture.record(), isFreshScan: true)
        #expect(store.plan?.mode == .personalised)

        let today = store.occurrences(on: store.todayKey)
        let oral = try #require(today.first { $0.actionID == "oral.morning" })
        let wind = try #require(today.first { $0.actionID == "sleep.windDown" })
        store.complete(oral)
        store.skip(wind)
        let trial = try #require(store.plan?.action("hair.silhouetteTrial"))
        store.reschedule(actionID: trial.id, to: "2026-10-15")

        let reopened = makeStore(defaults: defaults)
        reopened.configure(userID: "user-1", isEntitled: true, onboardingGoals: [.hair, .eyes])
        let after = reopened.occurrences(on: reopened.todayKey)
        #expect(after.first { $0.actionID == "oral.morning" }?.status == .completed)
        #expect(after.first { $0.actionID == "sleep.windDown" }?.status == .skipped)
        #expect(reopened.plan?.action("hair.silhouetteTrial")?.scheduledDate == "2026-10-15")
        #expect(reopened.plan?.revision == store.plan?.revision, "reopening doesn't regenerate")
    }

    @Test func upgradeCarriesStarterProgressWithoutDuplicates() throws {
        let store = makeStore(defaults: freshDefaults())
        store.configure(userID: "user-1", isEntitled: false, onboardingGoals: [.hair])
        store.ingest(Fixture.record(), isFreshScan: true)
        #expect(store.renderState == .gatedPreview)
        #expect(store.plan?.mode == .basic)
        let oral = try #require(store.occurrences(on: store.todayKey).first { $0.actionID == "oral.morning" })
        store.complete(oral)

        // Purchase succeeds; the plan is generated separately and only then shown.
        store.configure(userID: "user-1", isEntitled: true, onboardingGoals: [.hair])
        #expect(store.renderState == .personalised)
        #expect(store.plan?.actions.filter { $0.id == "oral.morning" }.count == 1)
        #expect(store.occurrences(on: store.todayKey).first { $0.actionID == "oral.morning" }?.status == .completed)
        #expect(store.plan?.action("starter.tidy") == nil)
        #expect(store.state.changeNotice != nil)
    }

    @Test func gatedPreviewIsRealOrAbsent() throws {
        let withGoal = makeStore(defaults: freshDefaults())
        withGoal.configure(userID: "user-1", isEntitled: false, onboardingGoals: [.hair])
        withGoal.ingest(Fixture.record(), isFreshScan: true)
        let preview = try #require(withGoal.preview())
        #expect(preview.action.basis == .scanAndPreference)
        #expect(preview.action.reason.contains("“Round”"))

        let noGoals = makeStore(defaults: freshDefaults())
        noGoals.configure(userID: "user-2", isEntitled: false, onboardingGoals: [])
        noGoals.ingest(Fixture.record(), isFreshScan: true)
        #expect(noGoals.preview() == nil, "no preference link, so no claimed personal preview")
    }

    @Test func newScanPreservesHistoryBookingsAndIgnoresStaleResults() throws {
        let store = makeStore(defaults: freshDefaults())
        store.configure(userID: "user-1", isEntitled: true, onboardingGoals: [])
        store.savePreferences(Fixture.hairAndBrows)
        store.ingest(Fixture.record(), isFreshScan: true)

        let oral = try #require(store.occurrences(on: store.todayKey).first { $0.actionID == "oral.morning" })
        store.complete(oral)
        #expect(store.confirmAppointment(actionID: "hair.cut", date: "2026-10-20") == false, "booking step must come first")

        var newer = Fixture.Face()
        newer.scanID = "scan-b"
        newer.faceShape = "Rectangular"
        newer.browColour = "black"
        newer.savedAt = Fixture.date("2026-10-09")
        store.ingest(Fixture.record(newer), isFreshScan: true)

        if store.state.proposal != nil { store.acceptProposal() }
        #expect(store.plan?.scanID == "scan-b")
        #expect(store.plan?.records["oral.morning@2026-10-08"]?.status == .completed)
        #expect(store.plan?.action("brows.tempTrial") == nil, "dark brows on the new scan drop the colour trial")

        // An older scan arriving late can't overwrite the newer accepted plan.
        let revision = store.plan?.revision
        store.ingest(Fixture.record(), isFreshScan: false)
        #expect(store.plan?.scanID == "scan-b")
        #expect(store.plan?.revision == revision)
    }

    @Test func tintAppointmentNeedsEveryPrerequisite() throws {
        var prefs = Fixture.hairAndBrows
        prefs.tintInterest = true
        prefs.hasBrowProfessionalAccess = true
        let store = makeStore(defaults: freshDefaults())
        store.configure(userID: "user-1", isEntitled: true, onboardingGoals: [])
        store.savePreferences(prefs)
        store.ingest(Fixture.record(), isFreshScan: true)

        #expect(store.confirmAppointment(actionID: "brows.tintAppointment", date: "2026-10-30") == false)

        func finish(_ id: String, _ decision: GlowPlanDecision) {
            let date = store.plan?.action(id)?.scheduledDate ?? store.todayKey
            store.complete(GlowPlanOccurrence(id: "\(id)@\(date)", actionID: id, planRevision: 0, localDate: date, timezone: Fixture.timezone,
                                              slot: .appointment, status: .pending, completedAt: nil, decision: nil, overdueSince: nil), decision: decision)
        }
        finish("brows.tempTrial", .keep)
        finish("brows.trialDecision", .seekConsultation)
        #expect(store.confirmAppointment(actionID: "brows.tintConsult", date: "2026-10-20"))
        finish("brows.tintConsult", .done)
        #expect(store.confirmAppointment(actionID: "brows.tintAppointment", date: "2026-10-30") == false, "no test result yet")

        finish("brows.tintTest", .reaction)
        let plan = try #require(store.plan)
        guard case .cancelled = GlowPlanCalendar.gate(for: "brows.tintAppointment", in: plan) else {
            Issue.record("a reaction must cancel the appointment")
            return
        }
        #expect(store.confirmAppointment(actionID: "brows.tintAppointment", date: "2026-10-30") == false)
    }

    @Test func removingAParentCancelsDependents() throws {
        let store = makeStore(defaults: freshDefaults())
        store.configure(userID: "user-1", isEntitled: true, onboardingGoals: [])
        store.savePreferences(Fixture.hairAndBrows)
        store.ingest(Fixture.record(), isFreshScan: true)
        store.remove(actionID: "hair.references")
        let plan = try #require(store.plan)
        guard case .cancelled = GlowPlanCalendar.gate(for: "hair.barberBrief", in: plan) else {
            Issue.record("dependent should be cancelled")
            return
        }
    }

    @Test func alreadyHandledIsARevisionedPersistedEdit() throws {
        let defaults = freshDefaults()
        let store = makeStore(defaults: defaults)
        store.configure(userID: "user-1", isEntitled: true, onboardingGoals: [])
        let before = try #require(store.plan?.revision)

        store.setAlreadyHandled(actionID: "oral.morning", true)

        #expect(store.plan?.revision == before + 1)
        #expect(store.occurrences(on: store.todayKey).contains { $0.actionID == "oral.morning" } == false)
        let reopened = makeStore(defaults: defaults)
        reopened.configure(userID: "user-1", isEntitled: true, onboardingGoals: [])
        #expect(reopened.plan?.action("oral.morning")?.alreadyHandled == true)
        #expect(reopened.plan?.revision == before + 1)
    }

    @Test func valueCardDismissalPersistsForAPeriod() {
        var now = Fixture.date("2026-10-08")
        let store = makeStore(defaults: freshDefaults(), now: { now })
        store.configure(userID: nil, isEntitled: false, onboardingGoals: [])
        #expect(store.shouldShowValueCard)
        store.dismissValueCard()
        #expect(!store.shouldShowValueCard)
        now = Fixture.date("2026-10-30")
        #expect(store.shouldShowValueCard)

        let entitled = makeStore(defaults: freshDefaults())
        entitled.configure(userID: "u", isEntitled: true, onboardingGoals: [])
        entitled.ingest(Fixture.record(), isFreshScan: true)
        #expect(!entitled.shouldShowValueCard, "entitled users with a plan never see an upgrade card")
    }
}

/// Each push is a Firestore transaction that parks a GCD worker; 64 at once froze build 32 (0x8BADF00D).
private actor CountingCloud: GlowPlanCloudSyncing {
    private(set) var active = 0
    private(set) var maxActive = 0
    private(set) var pushes = 0
    private(set) var lastRevision: Int?

    func push(plan: GlowPlan, preferences: GlowPlanPreferences, userID: String) async throws {
        active += 1
        pushes += 1
        maxActive = max(maxActive, active)
        try? await Task.sleep(for: .milliseconds(20))
        lastRevision = plan.revision
        active -= 1
    }

    func fetch(userID: String) async throws -> (plan: GlowPlan, preferences: GlowPlanPreferences)? { nil }
}

@MainActor
struct GlowPlanSyncTests {
    @Test func rapidChangesPushOneAtATimeAndSendTheLatest() async throws {
        let cloud = CountingCloud()
        let store = GlowPlanStore(
            defaults: freshDefaults(), cloud: cloud,
            clock: { Fixture.date("2026-10-08") }, timezone: { TimeZone(identifier: Fixture.timezone)! }
        )
        store.configure(userID: "user-1", isEntitled: true, onboardingGoals: [])
        for round in 0..<30 {
            store.setAlreadyHandled(actionID: "oral.morning", round.isMultiple(of: 2))
        }
        #expect(await store.retrySync())

        #expect(await cloud.maxActive == 1)
        #expect(await cloud.pushes <= GlowPlanStore.maxPushRounds * 2)
        #expect(await cloud.lastRevision == store.plan?.revision)
    }
}

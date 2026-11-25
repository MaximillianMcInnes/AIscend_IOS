//
//  GlowPlanEngine.swift
//  AIscend
//
//  Deterministic selection, scheduling, calendar evaluation and validation.
//  The same inputs always produce the same plan, so it stays stable between
//  app opens and only changes when the scan, the answers or the user's edits do.
//

import Foundation

struct GlowPlanInput: Sendable {
    let ownerID: String
    let mode: GlowPlanMode
    let preferences: GlowPlanPreferences
    /// Only passed for personalised plans; never consulted for the starter.
    let assessment: GlowPlanScanAssessment?
    let startDate: String
    let timezoneID: String
    let now: Date

    var calendar: Calendar { GlowPlanDates.calendar(timezoneID: timezoneID) }

    var generationKey: String {
        GlowPlanHash.stable([
            ownerID,
            mode.rawValue,
            assessment?.scanVersion ?? "no-scan",
            preferences.fingerprint,
            String(GlowPlanCatalogue.version)
        ].joined(separator: "|"))
    }
}

enum GlowPlanEngine {
    /// One programme length shared by generation, Routine and checkpoint UI.
    static let programmeDays = 60
    static let midpointDay = 30

    /// Builds, schedules and validates a plan. Throws instead of returning anything unvalidated.
    static func makePlan(_ input: GlowPlanInput, revision: Int = 1) throws -> GlowPlan {
        let selection = input.mode == .basic
            ? GlowPlanSelector.starter(input)
            : GlowPlanSelector.personalised(input)

        var actions = selection.actions
        GlowPlanScheduler.schedule(
            &actions,
            records: [:],
            startDate: input.startDate,
            notBefore: input.startDate,
            preferences: input.preferences,
            calendar: input.calendar
        )

        let plan = GlowPlan(
            id: "glowplan-\(input.ownerID)-\(input.generationKey)",
            ownerID: input.ownerID,
            mode: input.mode,
            revision: revision,
            generationKey: input.generationKey,
            scanID: input.mode == .personalised ? input.assessment?.scanID : nil,
            scanVersion: input.mode == .personalised ? input.assessment?.scanVersion : nil,
            catalogueVersion: GlowPlanCatalogue.version,
            startDate: input.startDate,
            timezoneID: input.timezoneID,
            actions: actions,
            records: [:],
            chosenPriorities: selection.priorities,
            assessment: input.mode == .personalised ? input.assessment : nil,
            changeSummary: [],
            createdAt: input.now,
            updatedAt: input.now
        )

        try GlowPlanValidator.validate(plan, preferences: input.preferences)
        return plan
    }
}

// MARK: - Selection

struct GlowPlanSelection: Sendable {
    var actions: [GlowPlanAction]
    var priorities: [GlowPlanPriorityExplanation]
}

enum GlowPlanSelector {
    // MARK: Starter

    static func starter(_ input: GlowPlanInput) -> GlowPlanSelection {
        let prefs = input.preferences
        let startDay = GlowPlanDates.dayOfMonth(of: input.startDate)
        var evening = make("oral.evening", basis: .general, reason: generalReason, prefs: prefs)
        evening.tailoredSteps = (GlowPlanCatalogue.template("oral.evening")?.steps ?? [])
            + ["Optional: start winding down — dim screens about 30 minutes before bed."]

        var actions = [
            make("oral.morning", basis: .general, reason: generalReason, prefs: prefs),
            make("starter.tidy", basis: .general, reason: "A quick tidy of how you already wear your hair and grooming. General, not based on facial analysis.", prefs: prefs),
            evening,
            make("starter.weekly", basis: .general, reason: generalReason, prefs: prefs, recurrence: .weekly([prefs.maintenanceWeekday])),
            make("starter.monthly", basis: .general, reason: generalReason, prefs: prefs, recurrence: .monthly(day: startDay))
        ]
        applyExistingHabits(&actions, prefs: prefs)
        return GlowPlanSelection(actions: actions, priorities: [])
    }

    // MARK: Personalised

    private struct ProjectSelection {
        let projectID: String
        var actions: [GlowPlanAction]
        let explanation: String
        let basis: GlowPlanBasis
        let score: Int
    }

    static func personalised(_ input: GlowPlanInput) -> GlowPlanSelection {
        let prefs = input.preferences
        let assessment = input.assessment.flatMap { $0.status == .unusable ? nil : $0 }
        let startDay = GlowPlanDates.dayOfMonth(of: input.startDate)

        var foundations = [
            make("review.setup", basis: .general, reason: "Day 1: confirm what you want before anything else is scheduled.", prefs: prefs),
            make("oral.morning", basis: .general, reason: generalReason, prefs: prefs),
            make("oral.evening", basis: .general, reason: generalReason, prefs: prefs),
            make("sleep.windDown", basis: .general, reason: "An optional cue timed from your sleep schedule. General wellbeing, not a facial treatment.", prefs: prefs),
            make("review.weekly", basis: .general, reason: "Keeps the plan the right size; nothing piles up.", prefs: prefs, recurrence: .weekly([prefs.maintenanceWeekday])),
            make("review.monthly", basis: .general, reason: "Maintenance happens when it's due, not on autopilot.", prefs: prefs, recurrence: .monthly(day: startDay)),
            make("review.reflection", basis: .general, reason: "Optional: check satisfaction and practicality.", prefs: prefs),
            make("review.programme", basis: .general, reason: "Choose what to carry into next month.", prefs: prefs)
        ]
        applyExistingHabits(&foundations, prefs: prefs)

        var projects = [
            hairProject(prefs, assessment),
            browProject(prefs, assessment),
            facialHairProject(prefs, assessment),
            smileProject(prefs),
            wardrobeProject(prefs, assessment),
            glassesProject(prefs),
            postureProject(prefs),
            movementProject(prefs)
        ].compactMap { $0 }

        // Rank by the user's priorities, reliability, reversibility, effort and cost — never by a "worst score".
        projects.sort { lhs, rhs in
            if lhs.score != rhs.score { return lhs.score > rhs.score }
            return projectOrder(lhs.projectID) < projectOrder(rhs.projectID)
        }

        var actions = foundations
        var priorities: [GlowPlanPriorityExplanation] = []
        for (index, project) in projects.enumerated() {
            let rank = index + 1
            // Low-time mode keeps the top project and pauses the rest instead of pretending to do them.
            let deferred = prefs.usesLowTimeScheduling && index > 0
            for var action in project.actions {
                action.priorityRank = rank
                action.deferred = deferred
                actions.append(action)
            }
            if priorities.count < 3, !deferred || priorities.isEmpty, project.projectID != "movement" {
                priorities.append(
                    GlowPlanPriorityExplanation(
                        id: project.projectID,
                        title: GlowPlanCatalogue.project(project.projectID)?.title ?? project.projectID,
                        explanation: project.explanation,
                        basis: project.basis
                    )
                )
            }
        }

        if prefs.usesLowTimeScheduling, let index = actions.firstIndex(where: { $0.id == "sleep.windDown" }) {
            actions[index].deferred = true
        }

        if prefs.completedIntake, let index = actions.firstIndex(where: { $0.id == "review.setup" }) {
            actions[index].preferenceIDs = ["intake.completed"]
        }

        return GlowPlanSelection(actions: actions, priorities: priorities)
    }

    // MARK: Projects

    private static func hairProject(_ prefs: GlowPlanPreferences, _ assessment: GlowPlanScanAssessment?) -> ProjectSelection? {
        let preferenceIDs = ids(prefs, priority: .hair, goal: "hair")
        guard !preferenceIDs.isEmpty else { return nil }

        let silhouette = GlowPlanInterpretation.hairSilhouette(assessment: assessment, presentation: prefs.presentation)
        let basis: GlowPlanBasis = silhouette == nil ? .preference : .scanAndPreference
        let observations = silhouette.map { [$0.observation.id] } ?? []
        let reason: String
        let note: String?
        if let silhouette {
            reason = "\(silhouette.observation.plainReading) You chose hair as a priority, so this project tests \(silhouette.experiment). It's a reversible experiment, not a rule for your face."
            note = "Outline to test: \(silhouette.experiment)."
        } else {
            reason = "You chose hair as a priority. Your scan didn't give a reliable outline reading, so pick references by texture and upkeep."
            note = nil
        }

        var actions: [GlowPlanAction] = [
            make("hair.silhouetteTrial", basis: basis, reason: reason, prefs: prefs, observations: observations, preferences: preferenceIDs, note: note),
            make("hair.references", basis: basis, reason: reason, prefs: prefs, observations: observations, preferences: preferenceIDs, note: note),
            make("hair.barberBrief", basis: .preference, reason: "Turns your references into something a barber can follow.", prefs: prefs, preferences: preferenceIDs)
        ]

        if GlowPlanRuleID.budgetAllowsAppointment.passes(prefs, assessment: assessment),
           GlowPlanRuleID.barberAccess.passes(prefs, assessment: assessment) {
            actions.append(make("hair.book", basis: .preference, reason: "Only if you want a new cut. You enter the real date; nothing is assumed.", prefs: prefs, preferences: preferenceIDs))
            actions.append(make("hair.cut", basis: .preference, reason: "Appears on the date you confirm.", prefs: prefs, preferences: preferenceIDs))
            actions.append(make("hair.cutReview", basis: .preference, reason: "Checks the cut after ordinary wear.", prefs: prefs, preferences: preferenceIDs))
            let interval = prefs.hairLength?.trimReviewDays ?? 28
            actions.append(make(
                "hair.trimCheck", basis: .preference,
                reason: "A check counted from your actual appointment, so trims follow the cut rather than a fixed monthly rule.",
                prefs: prefs, preferences: preferenceIDs,
                recurrence: .everyDays(interval, from: .appointment, action: "hair.cut")
            ))
        }

        var daily = make("hair.dailyStyle", basis: basis, reason: reason, prefs: prefs, observations: observations, preferences: preferenceIDs, note: note)
        daily.tailoredSteps = hairStylingSteps(prefs)
        daily.estimatedMinutes = prefs.stylingTolerance == .minimal ? 2 : 4
        actions.append(daily)

        return ProjectSelection(
            projectID: "hair",
            actions: actions,
            explanation: silhouette.map { "Your scan read \($0.observation.label.lowercased()) as “\($0.observation.value)”, and you picked hair. You'll test \($0.experiment) before changing your cut." }
                ?? "You picked hair. You'll test a styling change with what you have before deciding on a cut.",
            basis: basis,
            score: score(prefs, priority: .hair, goal: "hair", scanLinked: silhouette != nil, project: "hair", actions: actions)
        )
    }

    private static func browProject(_ prefs: GlowPlanPreferences, _ assessment: GlowPlanScanAssessment?) -> ProjectSelection? {
        var preferenceIDs = ids(prefs, priority: .brows, goal: "eyes")
        if prefs.browLook == .moreDefined { preferenceIDs.append("browLook.moreDefined") }
        guard !preferenceIDs.isEmpty, prefs.browLook != .natural || prefs.priorities.contains(.brows) else { return nil }

        var actions: [GlowPlanAction] = []
        var scanLinked = false
        var explanation = "You picked brows. Daily brushing shapes them without changing anything permanent."
        var basis: GlowPlanBasis = .preference

        let asymmetry = GlowPlanInterpretation.browAsymmetry(assessment)
        var brush = make(
            "brows.brush",
            basis: asymmetry == nil ? .preference : .scanAndPreference,
            reason: asymmetry.map { "\($0.plainReading) Brushing both brows the same way evens out how they sit. Nothing gets plucked to match a measurement." }
                ?? "You picked brows. Brushing into shape is the simplest way to make them look neater.",
            prefs: prefs,
            observations: asymmetry.map { [$0.id] } ?? [],
            preferences: preferenceIDs
        )
        if asymmetry != nil {
            brush.tailoredSteps = (GlowPlanCatalogue.template("brows.brush")?.steps ?? [])
                + ["If one brow has obvious stray hairs, tidy only those. Don't thin either brow to make them match."]
            scanLinked = true
        }
        actions.append(brush)

        if let colour = assessment?.usable(GlowPlanFields.browColour) {
            actions.append(make(
                "brows.lightCheck", basis: .scanAndPreference,
                reason: "\(colour.plainReading) Lighting changes how brows photograph, so check in daylight before acting on it.",
                prefs: prefs, observations: [colour.id], preferences: preferenceIDs
            ))
            scanLinked = true
        }

        let wantsDefinition = prefs.browLook == .moreDefined
        let dark = GlowPlanInterpretation.browsReadDark(assessment)
        let light = GlowPlanInterpretation.browsReadLight(assessment)
        let trialTemplate = GlowPlanCatalogue.template("brows.tempTrial")
        let canTrial = trialTemplate?.isEligible(prefs, assessment: assessment) == true

        if wantsDefinition, let dark {
            explanation = "Your scan read your brows as “\(dark.value)”, and you want more definition. They already have strong colour, so shape and brushing will make the bigger difference — no colour trial."
            basis = .scanAndPreference
        } else if wantsDefinition, canTrial {
            let trialReason: String
            let trialObservations: [String]
            let trialBasis: GlowPlanBasis
            if let light {
                trialReason = "Your scan suggests lighter brow contrast (read as “\(light.value)”), and you chose a more defined look. Try a subtle removable brow product before considering a longer-lasting change."
                trialObservations = [light.id]
                trialBasis = .scanAndPreference
                scanLinked = true
            } else {
                trialReason = "You chose a more defined brow look. A removable product lets you test it before anything longer-lasting."
                trialObservations = []
                trialBasis = .preference
            }
            explanation = trialReason
            basis = trialBasis
            actions.append(make("brows.tempTrial", basis: trialBasis, reason: trialReason, prefs: prefs, observations: trialObservations, preferences: preferenceIDs))
            actions.append(make("brows.trialDecision", basis: .preference, reason: "Only a look you've tried and liked goes any further.", prefs: prefs, preferences: preferenceIDs))

            let tintIDs = preferenceIDs + ["tintInterest"]
            let tint = GlowPlanCatalogue.browTint.map(\.id)
            if tint.allSatisfy({ GlowPlanCatalogue.template($0)?.isEligible(prefs, assessment: assessment) == true }) {
                let reason = "You said you're interested in a longer-lasting tint. It only goes ahead after a trial you liked, a consultation and a test the professional clears."
                actions += tint.map { make($0, basis: .preference, reason: reason, prefs: prefs, preferences: tintIDs) }
            }
        } else if asymmetry != nil {
            basis = .scanAndPreference
            explanation = brush.reason
        } else if actions.contains(where: { $0.basis == .scanAndPreference }) {
            basis = .scanAndPreference
        }

        return ProjectSelection(
            projectID: "brows",
            actions: actions,
            explanation: explanation,
            basis: basis,
            score: score(prefs, priority: .brows, goal: "eyes", scanLinked: scanLinked, project: "brows", actions: actions)
        )
    }

    private static func facialHairProject(_ prefs: GlowPlanPreferences, _ assessment: GlowPlanScanAssessment?) -> ProjectSelection? {
        var preferenceIDs = ids(prefs, priority: .facialHair, goal: "jawline")
        guard !preferenceIDs.isEmpty,
              GlowPlanRuleID.hasAndWantsFacialHair.passes(prefs, assessment: assessment),
              GlowPlanRuleID.facialHairAllowed.passes(prefs, assessment: assessment) else {
            return nil
        }
        preferenceIDs.append("facialHair.\(prefs.facialHair?.rawValue ?? "unknown")")

        let jaw = GlowPlanInterpretation.softJawDefinition(assessment)
        let wantsDefinition = prefs.presentation.contains(.sharper)
            || prefs.presentation.contains(.traditionallyMasculine)
            || prefs.onboardingGoalIDs.contains("jawline")
        let linkedJaw = wantsDefinition ? jaw : nil
        let scanLinked = linkedJaw != nil
        let basis: GlowPlanBasis = scanLinked ? .scanAndPreference : .preference
        let reason = linkedJaw.map {
            "\($0.plainReading) You want a more defined look, and you have facial hair you want to keep. A clean neckline and cheek line make the lower face read more defined — it changes the outline, not the jawbone."
        } ?? "You have and want facial hair. A chosen style with a clean outline is easy to keep up."
        let observations = linkedJaw.map { [$0.id] } ?? []

        var maintain = make(
            "facialHair.maintain", basis: basis, reason: reason, prefs: prefs, observations: observations, preferences: preferenceIDs,
            recurrence: .everyDays(prefs.facialHairStyle?.maintenanceDays ?? 7, from: .completion)
        )
        maintain.tailoredSteps = facialHairSteps(prefs.facialHairStyle)

        let actions = [
            make("facialHair.compare", basis: basis, reason: reason, prefs: prefs, observations: observations, preferences: preferenceIDs),
            make("facialHair.firstShape", basis: basis, reason: reason, prefs: prefs, observations: observations, preferences: preferenceIDs),
            maintain
        ]
        return ProjectSelection(
            projectID: "facialHair",
            actions: actions,
            explanation: reason,
            basis: basis,
            score: score(prefs, priority: .facialHair, goal: "jawline", scanLinked: scanLinked, project: "facialHair", actions: actions)
        )
    }

    private static func smileProject(_ prefs: GlowPlanPreferences) -> ProjectSelection? {
        guard prefs.priorities.contains(.smile) else { return nil }
        let actions = [make("smile.checkup", basis: .preference, reason: "You picked smile care. Your dentist sets the check-up interval and can talk through whitening safely.", prefs: prefs, preferences: ["priority.smile"])]
        return ProjectSelection(projectID: "smile", actions: actions, explanation: actions[0].reason, basis: .preference,
                                score: score(prefs, priority: .smile, goal: nil, scanLinked: false, project: "smile", actions: actions))
    }

    private static func wardrobeProject(_ prefs: GlowPlanPreferences, _ assessment: GlowPlanScanAssessment?) -> ProjectSelection? {
        let structured = !prefs.presentation.isDisjoint(with: [.sharper, .polished, .traditionallyMasculine])
        guard prefs.priorities.contains(.clothes) else { return nil }
        let preferenceIDs = ["priority.clothes"]
        var actions = [
            make("style.outfitCompare", basis: .preference, reason: "You picked clothes. Better fit from what you already own comes before buying anything.", prefs: prefs, preferences: preferenceIDs)
        ]
        if structured {
            let presentationIDs = prefs.presentation.intersection([.sharper, .polished, .traditionallyMasculine]).map { "presentation.\($0.rawValue)" }.sorted()
            actions.append(make("style.structuredLayer", basis: .preference, reason: "You want a sharper or more polished look; a structured layer is a quick way to test that.", prefs: prefs, preferences: preferenceIDs + presentationIDs))
        }
        if let contrast = GlowPlanInterpretation.colourContrast(assessment) {
            actions.append(make("style.colourCompare", basis: .scanAndPreference,
                                reason: "\(contrast.plainReading) Lighting shifts colour readings, so compare fabrics yourself in daylight rather than trusting a label.",
                                prefs: prefs, observations: [contrast.id], preferences: preferenceIDs))
        } else {
            actions.append(make("style.colourCompare", basis: .preference, reason: "Compare colours you own in daylight and keep the ones you like.", prefs: prefs, preferences: preferenceIDs))
        }
        actions.append(make("style.outfitPrep", basis: .preference, reason: "A small weekly rotation keeps clothes and shoes ready.", prefs: prefs, preferences: preferenceIDs,
                            recurrence: .weekly([prefs.maintenanceWeekday])))
        return ProjectSelection(projectID: "wardrobe", actions: actions, explanation: actions[0].reason, basis: .preference,
                                score: score(prefs, priority: .clothes, goal: nil, scanLinked: false, project: "wardrobe", actions: actions))
    }

    private static func glassesProject(_ prefs: GlowPlanPreferences) -> ProjectSelection? {
        guard GlowPlanRuleID.wearsGlassesOrPriority.passes(prefs, assessment: nil) else { return nil }
        let preferenceIDs = prefs.wearsGlasses == true ? ["wearsGlasses"] : ["priority.glasses"]
        let reason = "You wear glasses or picked them as a priority. Compare frames on comfort, prescription and what you like — no purchase required."
        let actions = GlowPlanCatalogue.glasses.map { make($0.id, basis: .preference, reason: reason, prefs: prefs, preferences: preferenceIDs) }
        return ProjectSelection(projectID: "glasses", actions: actions, explanation: reason, basis: .preference,
                                score: score(prefs, priority: .glasses, goal: nil, scanLinked: false, project: "glasses", actions: actions))
    }

    private static func postureProject(_ prefs: GlowPlanPreferences) -> ProjectSelection? {
        guard prefs.priorities.contains(.presentation) || prefs.priorities.contains(.fitness) else { return nil }
        let preferenceIDs = [GlowPlanPriority.presentation, .fitness].filter(prefs.priorities.contains).map { "priority.\($0.rawValue)" }
        var actions = [make("posture.workspace", basis: .preference, reason: "You picked presentation or fitness. A comfortable setup and regular movement breaks are a practical start.", prefs: prefs, preferences: preferenceIDs)]
        if prefs.priorities.contains(.presentation) {
            actions.append(make("posture.event", basis: .preference, reason: "A relaxed stance for photos and events.", prefs: prefs, preferences: ["priority.presentation"]))
        }
        return ProjectSelection(projectID: "posture", actions: actions, explanation: actions[0].reason, basis: .preference,
                                score: score(prefs, priority: .presentation, goal: "overallAttractiveness", scanLinked: false, project: "posture", actions: actions))
    }

    private static func movementProject(_ prefs: GlowPlanPreferences) -> ProjectSelection? {
        guard let template = GlowPlanCatalogue.template("move.session"), template.isEligible(prefs, assessment: nil) else { return nil }
        let days = movementDays(avoiding: prefs.maintenanceWeekday)
        var session = make("move.session", basis: .preference, reason: "You opted into movement. It's scheduled around your week as its own time, separate from grooming.", prefs: prefs, preferences: ["movementOptIn"], recurrence: .weekly(days))
        if prefs.isMinor {
            session.tailoredSteps = [
                "Do a sport or activity you enjoy.",
                "Young people are generally encouraged to be active every day, at a level that suits them.",
                "Stop if anything hurts, and tell a parent, coach or doctor about pain that persists."
            ]
        }
        if prefs.existingHabits.contains(.regularExercise) {
            session.alreadyHandled = true
        }
        return ProjectSelection(projectID: "movement", actions: [session], explanation: session.reason, basis: .preference,
                                score: score(prefs, priority: .fitness, goal: nil, scanLinked: false, project: "movement", actions: [session]) - 50)
    }

    // MARK: Helpers

    private static let generalReason = "A shared foundation for everyone. General guidance, not based on your scan."

    static func make(
        _ templateID: String,
        basis: GlowPlanBasis,
        reason: String,
        prefs: GlowPlanPreferences,
        observations: [String] = [],
        preferences: [String] = [],
        note: String? = nil,
        recurrence: GlowPlanRecurrence? = nil
    ) -> GlowPlanAction {
        let template = GlowPlanCatalogue.template(templateID)
        return GlowPlanAction(
            id: templateID,
            templateID: templateID,
            templateVersion: template?.version ?? 0,
            observationIDs: basis == .scanAndPreference ? observations : [],
            preferenceIDs: basis == .general ? [] : preferences,
            reason: reason,
            basis: basis,
            selected: true,
            prerequisiteActionIDs: template?.prerequisites ?? [],
            recurrence: recurrence ?? template?.recurrence ?? .once,
            estimatedMinutes: template?.minutes ?? 5,
            costAmount: nil,
            currency: prefs.currencyCode,
            scheduledDate: nil,
            confirmedAppointmentDate: nil,
            bookingPending: false,
            priorityRank: 0,
            personalNote: note,
            tailoredSteps: nil,
            alreadyHandled: false,
            removedByUser: false,
            userEdited: false,
            deferred: false
        )
    }

    private static func applyExistingHabits(_ actions: inout [GlowPlanAction], prefs: GlowPlanPreferences) {
        for index in actions.indices {
            switch actions[index].id {
            case "oral.morning":
                actions[index].alreadyHandled = prefs.existingHabits.contains(.brushesTwiceDaily)
            case "oral.evening":
                actions[index].alreadyHandled = prefs.existingHabits.contains(.brushesTwiceDaily)
                    && prefs.existingHabits.contains(.cleansBetweenTeeth)
            case "sleep.windDown":
                actions[index].alreadyHandled = prefs.existingHabits.contains(.windDownRoutine)
            default:
                break
            }
        }
    }

    private static func ids(_ prefs: GlowPlanPreferences, priority: GlowPlanPriority, goal: String?) -> [String] {
        var result: [String] = []
        if prefs.priorities.contains(priority) { result.append("priority.\(priority.rawValue)") }
        if let goal, prefs.onboardingGoalIDs.contains(goal) { result.append("onboarding.goal.\(goal)") }
        return result
    }

    private static func score(
        _ prefs: GlowPlanPreferences,
        priority: GlowPlanPriority,
        goal: String?,
        scanLinked: Bool,
        project: String,
        actions: [GlowPlanAction]
    ) -> Int {
        var score = 0
        if prefs.priorities.contains(priority) { score += 100 }
        if let goal, prefs.onboardingGoalIDs.contains(goal) { score += 60 }
        if scanLinked { score += 20 }
        if GlowPlanCatalogue.project(project)?.reversible == true { score += 10 }
        let minutes = actions.reduce(0) { $0 + $1.estimatedMinutes }
        score -= minutes / 10
        if actions.contains(where: { GlowPlanCatalogue.template($0.templateID)?.cost.requiresSpending == true }) { score -= 15 }
        return score
    }

    private static func projectOrder(_ id: String) -> Int {
        GlowPlanCatalogue.projects.firstIndex { $0.id == id } ?? 99
    }

    private static func movementDays(avoiding weekday: Int) -> [Int] {
        // Two non-consecutive days that don't land on the review day.
        let candidates = [[3, 6], [2, 5], [4, 7]]
        return candidates.first { !$0.contains(weekday) } ?? [3, 6]
    }

    static func hairStylingSteps(_ prefs: GlowPlanPreferences) -> [String] {
        switch (prefs.hairTexture, prefs.stylingTolerance) {
        case (.curly?, _), (.coily?, _):
            return [
                "No need to wash daily. Refresh with water or a leave-in conditioner as you normally would.",
                "Shape and define with your fingers or a wide-tooth comb in the direction you chose.",
                prefs.hasProtectiveStyle
                    ? "In a protective style, just tidy your edges and follow your stylist's care advice."
                    : "Check the outline in ordinary light."
            ]
        case (_, .minimal):
            return [
                "Dampen or comb through.",
                "Push it in the direction you chose in your trial.",
                "Done in under two minutes."
            ]
        case (.straight?, _), (.wavy?, _):
            return [
                "Start with damp hair. Blow-dry it in the direction you want it to sit — lift at the roots for height, or keep the sides flatter or fuller to match your chosen outline.",
                "Work a small amount of product through, only if you already use one.",
                "Check in ordinary light."
            ]
        default:
            return GlowPlanCatalogue.template("hair.dailyStyle")?.steps ?? []
        }
    }

    static func facialHairSteps(_ style: GlowPlanFacialHairStyle?) -> [String] {
        switch style {
        case .cleanShaven?:
            return ["Shave with the grain on clean, damp skin.", "Skip any irritated patches and let them settle first."]
        case .stubble?:
            return ["Trim the whole area back to your chosen guard.", "Re-edge the neckline if it has blurred."]
        case .shortBeard?, .longerBeard?:
            return ["Trim back to your chosen length.", "Re-edge the neckline and cheek line.", "Only do it when it's grown out of shape."]
        case nil:
            return GlowPlanCatalogue.template("facialHair.maintain")?.steps ?? []
        }
    }
}

// MARK: - Scheduling

enum GlowPlanScheduler {
    /// Assigns dates to one-off project steps: dependencies first, at most one
    /// project step per day (one every other day in low-time mode), interleaving
    /// projects so no single project crowds a week. Completed, user-moved and
    /// already-dated steps keep their dates. Appointments only use confirmed dates.
    static func schedule(
        _ actions: inout [GlowPlanAction],
        records: [String: GlowPlanOccurrenceRecord],
        startDate: String,
        notBefore: String,
        preferences: GlowPlanPreferences,
        calendar: Calendar
    ) {
        let lastDay = GlowPlanEngine.programmeDays - 1
        let midpointDayIndex = GlowPlanEngine.midpointDay - 1
        let finalDayIndex = lastDay
        let fixedDays: [String: Int] = [
            "review.setup": 0,
            "review.reflection": midpointDayIndex,
            "review.programme": finalDayIndex
        ]
        let spacing = preferences.usesLowTimeScheduling ? 2 : 1
        let floor = max(0, GlowPlanDates.days(from: startDate, to: notBefore, calendar: calendar))

        func dayIndex(_ key: String?) -> Int? {
            key.map { GlowPlanDates.days(from: startDate, to: $0, calendar: calendar) }
        }
        func key(_ index: Int) -> String {
            GlowPlanDates.adding(index, to: startDate, calendar: calendar)
        }
        func isCompleted(_ id: String) -> Bool {
            records.values.contains { $0.actionID == id && $0.status == .completed }
        }
        func completionIndex(_ id: String) -> Int? {
            records.values
                .filter { $0.actionID == id && $0.status == .completed }
                .compactMap { dayIndex($0.completedAt.map { GlowPlanDates.key(for: $0, calendar: calendar) } ?? $0.localDate) }
                .max()
        }

        for (id, offset) in fixedDays {
            guard let index = actions.firstIndex(where: { $0.id == id }), !actions[index].userEdited else { continue }
            actions[index].scheduledDate = key(offset)
        }

        // Appointment steps live on their confirmed date and nowhere else.
        for index in actions.indices {
            guard let template = GlowPlanCatalogue.template(actions[index].templateID), template.needsConfirmedDate else { continue }
            actions[index].scheduledDate = actions[index].confirmedAppointmentDate
        }

        let blockedWeekday = preferences.maintenanceWeekday
        var occupied = Set<Int>()

        /// Earliest day a step may sit on; nil while a prerequisite is undated (e.g. an unconfirmed booking).
        func earliest(for id: String) -> Int? {
            guard let action = actions.first(where: { $0.id == id }),
                  let template = GlowPlanCatalogue.template(action.templateID) else { return nil }
            var start = max(1, floor)
            for prerequisite in action.prerequisiteActionIDs {
                guard let parent = actions.first(where: { $0.id == prerequisite }), parent.isActive else { return nil }
                if let done = completionIndex(prerequisite) {
                    start = max(start, done + template.gapDays)
                } else if let date = dayIndex(parent.scheduledDate) {
                    start = max(start, date + max(template.gapDays, 1))
                } else {
                    return nil
                }
            }
            return start
        }

        // Project builders list prerequisites before dependents and intentionally put the user's
        // first reversible experiment first. Preserve that order so catalogue declaration order
        // cannot silently change the first week. Valid future dates are kept so the plan doesn't
        // reshuffle on every edit.
        var queues: [(project: String, rank: Int, steps: [String])] = []
        let candidates = actions
            .filter { action in
                guard action.isActive, action.recurrence.isOneOff, fixedDays[action.id] == nil,
                      let template = GlowPlanCatalogue.template(action.templateID), !template.needsConfirmedDate else { return false }
                return true
            }

        var needsDate: [GlowPlanAction] = []
        for candidate in candidates {
            guard let index = actions.firstIndex(where: { $0.id == candidate.id }) else { continue }
            let current = dayIndex(actions[index].scheduledDate)
            if isCompleted(candidate.id) || actions[index].userEdited || (current.map { $0 < floor } ?? false) {
                if let current { occupied.insert(current) }
                continue
            }
            if let current, let start = earliest(for: candidate.id), current >= start, !occupied.contains(current),
               GlowPlanDates.weekday(of: key(current), calendar: calendar) != blockedWeekday {
                occupied.insert(current)
                continue
            }
            actions[index].scheduledDate = nil
            needsDate.append(actions[index])
        }

        let grouped = Dictionary(grouping: needsDate) { GlowPlanCatalogue.template($0.templateID)?.projectID ?? $0.id }
        for (project, steps) in grouped {
            queues.append((project, steps.map(\.priorityRank).min() ?? 99, steps.map(\.id)))
        }
        queues.sort { $0.rank != $1.rank ? $0.rank < $1.rank : $0.project < $1.project }

        var day = max(1, floor)
        var pointer = 0
        var lastPlaced = -spacing
        let horizon = lastDay + 90
        while queues.contains(where: { !$0.steps.isEmpty }), day <= horizon {
            let weekday = GlowPlanDates.weekday(of: key(day), calendar: calendar)
            let quiet = occupied.contains(day) || fixedDays.values.contains(day) || weekday == blockedWeekday || day - lastPlaced < spacing
            if !quiet {
                for attempt in 0..<queues.count {
                    let q = (pointer + attempt) % queues.count
                    guard let next = queues[q].steps.first else { continue }
                    guard let start = earliest(for: next) else {
                        // A prerequisite has no date yet; the rest of this project waits too.
                        queues[q].steps.removeAll()
                        continue
                    }
                    guard start <= day else { continue }
                    if let index = actions.firstIndex(where: { $0.id == next }) {
                        actions[index].scheduledDate = key(day)
                    }
                    queues[q].steps.removeFirst()
                    occupied.insert(day)
                    lastPlaced = day
                    pointer = (q + 1) % queues.count
                    break
                }
            }
            day += 1
        }
    }
}

// MARK: - Calendar evaluation

enum GlowPlanGate: Equatable {
    case ready
    case blocked(String)
    case cancelled(String)
}

enum GlowPlanCalendar {
    static func occurrences(in plan: GlowPlan, on date: String, today: String) -> [GlowPlanOccurrence] {
        let calendar = GlowPlanDates.calendar(timezoneID: plan.timezoneID)
        guard GlowPlanDates.days(from: plan.startDate, to: date, calendar: calendar) >= 0 else { return [] }

        return plan.actions.compactMap { action -> GlowPlanOccurrence? in
            guard action.isActive, !action.alreadyHandled,
                  let template = GlowPlanCatalogue.template(action.templateID) else { return nil }

            var occurrenceDate: String?
            var overdueSince: String?

            switch action.recurrence.rule {
            case .once:
                if action.scheduledDate == date { occurrenceDate = date }
            case .daily:
                occurrenceDate = date
            case .weekly(let weekdays):
                if weekdays.contains(GlowPlanDates.weekday(of: date, calendar: calendar)) { occurrenceDate = date }
            case .monthlyOnDay(let day):
                if isMonthlyOccurrence(date, anchorDay: day, start: plan.startDate, calendar: calendar) { occurrenceDate = date }
            case .everyDays:
                if let due = nextDue(action, in: plan, calendar: calendar) {
                    if due == date {
                        occurrenceDate = date
                    } else if date == today, GlowPlanDates.days(from: due, to: today, calendar: calendar) > 0 {
                        // Shown once today; never one row per missed interval.
                        occurrenceDate = due
                        overdueSince = due
                    }
                }
            }

            guard let occurrenceDate else { return nil }
            let id = "\(action.id)@\(occurrenceDate)"
            let record = plan.records[id]
            let status: GlowPlanOccurrenceStatus
            if let record {
                status = record.status == .snoozed && (record.snoozedUntil ?? .distantPast) < Date() ? .pending : record.status
            } else {
                switch gate(for: action.id, in: plan) {
                case .cancelled: status = .cancelled
                case .blocked: status = .blocked
                case .ready:
                    let past = GlowPlanDates.days(from: occurrenceDate, to: today, calendar: calendar) > 0
                    status = past && overdueSince == nil && !action.recurrence.isOneOff ? .missed : .pending
                }
            }

            return GlowPlanOccurrence(
                id: id,
                actionID: action.id,
                planRevision: plan.revision,
                localDate: overdueSince == nil ? occurrenceDate : today,
                timezone: plan.timezoneID,
                slot: template.needsConfirmedDate || (action.recurrence.isOneOff && template.projectID != nil) ? .appointment : template.slot,
                status: status,
                completedAt: record?.completedAt,
                decision: record?.decision,
                overdueSince: overdueSince
            )
        }
        .sorted { lhs, rhs in
            if lhs.slot.sortRank != rhs.slot.sortRank { return lhs.slot.sortRank < rhs.slot.sortRank }
            let l = plan.action(lhs.actionID)?.priorityRank ?? 0
            let r = plan.action(rhs.actionID)?.priorityRank ?? 0
            return l != r ? l < r : lhs.actionID < rhs.actionID
        }
    }

    /// Calendar-month rule: the anchor day each month, clamped to short months,
    /// starting after the first 60-day programme.
    static func isMonthlyOccurrence(_ date: String, anchorDay: Int, start: String, calendar: Calendar) -> Bool {
        guard GlowPlanDates.days(from: start, to: date, calendar: calendar) >= GlowPlanEngine.programmeDays else { return false }
        let clamped = min(anchorDay, GlowPlanDates.daysInMonth(of: date, calendar: calendar))
        return GlowPlanDates.dayOfMonth(of: date) == clamped
    }

    /// The next due date of an interval task, counted from its anchor. Nil until the anchor exists.
    static func nextDue(_ action: GlowPlanAction, in plan: GlowPlan, calendar: Calendar) -> String? {
        guard case .everyDays(let days) = action.recurrence.rule else { return nil }
        if case .cancelled = gate(for: action.id, in: plan) { return nil }

        let ownLast = lastCompletion(of: action.id, in: plan, calendar: calendar)
        let anchorDate: String?
        switch action.recurrence.anchor {
        case .appointment:
            // Counts from the appointment the user actually attended, never a booking alone.
            let attended = action.recurrence.anchorActionID.flatMap { lastCompletion(of: $0, in: plan, calendar: calendar) }
            anchorDate = [ownLast, attended].compactMap { $0 }.max()
        default:
            let parent = action.prerequisiteActionIDs.compactMap { lastCompletion(of: $0, in: plan, calendar: calendar) }.max()
            anchorDate = ownLast ?? parent
        }
        return anchorDate.map { GlowPlanDates.adding(days, to: $0, calendar: calendar) }
    }

    static func lastCompletion(of actionID: String, in plan: GlowPlan, calendar: Calendar) -> String? {
        plan.records.values
            .filter { $0.actionID == actionID && $0.status == .completed }
            .map { record in record.completedAt.map { GlowPlanDates.key(for: $0, calendar: calendar) } ?? record.localDate }
            .max()
    }

    /// Whether this step can happen now. Elapsed time never counts as a pass.
    static func gate(for actionID: String, in plan: GlowPlan) -> GlowPlanGate {
        guard let action = plan.action(actionID) else { return .ready }
        let prerequisites = prerequisiteGate(for: actionID, in: plan)
        if let template = GlowPlanCatalogue.template(action.templateID), template.needsConfirmedDate,
           action.confirmedAppointmentDate == nil {
            if case .cancelled = prerequisites { return prerequisites }
            if case .blocked = prerequisites { return prerequisites }
            return .blocked("Waiting for a confirmed booking date.")
        }
        return prerequisites
    }

    /// Prerequisites only: used before a booking date may be entered.
    static func prerequisiteGate(for actionID: String, in plan: GlowPlan, visited: Set<String> = []) -> GlowPlanGate {
        guard !visited.contains(actionID), let action = plan.action(actionID) else { return .ready }
        for prerequisite in action.prerequisiteActionIDs {
            guard let parent = plan.action(prerequisite) else { continue }
            let parentTitle = GlowPlanCatalogue.template(parent.templateID)?.title ?? prerequisite
            if parent.removedByUser || !parent.selected {
                return .cancelled("“\(parentTitle)” was removed.")
            }
            if case .cancelled(let reason) = prerequisiteGate(for: prerequisite, in: plan, visited: visited.union([actionID])) {
                return .cancelled(reason)
            }
            let completions = plan.records.values.filter { $0.actionID == prerequisite && $0.status == .completed }
            guard let latest = completions.max(by: { ($0.completedAt ?? .distantPast) < ($1.completedAt ?? .distantPast) }) else {
                let skipped = plan.records.values.contains { $0.actionID == prerequisite && $0.status == .skipped }
                return skipped ? .cancelled("“\(parentTitle)” was skipped.") : .blocked("After “\(parentTitle)”.")
            }
            if let decision = latest.decision {
                if decision == .pending {
                    return .blocked("Waiting for a booking.")
                }
                if prerequisite == "brows.trialDecision", decision != .seekConsultation {
                    return .cancelled("You chose not to ask a professional.")
                }
                if !decision.unlocksDependents {
                    return .cancelled(decision == .reaction
                        ? "A reaction was recorded, so this won't go ahead."
                        : "You chose “\(decision.title)” on “\(parentTitle)”.")
                }
            }
        }
        return .ready
    }

    /// One-off steps whose date has passed without being done. Offered as rescheduling choices, never stacked onto today.
    static func needsReschedule(in plan: GlowPlan, today: String) -> [GlowPlanAction] {
        let calendar = GlowPlanDates.calendar(timezoneID: plan.timezoneID)
        return plan.actions.filter { action in
            guard action.isActive, action.recurrence.isOneOff, let date = action.scheduledDate,
                  GlowPlanDates.days(from: date, to: today, calendar: calendar) > 0,
                  gate(for: action.id, in: plan) == .ready else { return false }
            let record = plan.records["\(action.id)@\(date)"]
            return record == nil || record?.status == .pending || record?.status == .snoozed
        }
    }

    /// Grooming minutes for a day, with fitness and already-established habits kept separate.
    static func minutes(for occurrences: [GlowPlanOccurrence], in plan: GlowPlan) -> (grooming: Int, fitness: Int) {
        occurrences.reduce(into: (0, 0)) { total, occurrence in
            guard occurrence.status != .cancelled, let action = plan.action(occurrence.actionID),
                  let template = GlowPlanCatalogue.template(action.templateID) else { return }
            if template.countsAsGrooming {
                total.0 += action.estimatedMinutes
            } else {
                total.1 += action.estimatedMinutes
            }
        }
    }
}

// MARK: - Validation

struct GlowPlanValidationError: Error, Equatable {
    let code: String
    let detail: String
}

enum GlowPlanValidator {
    static func validate(_ plan: GlowPlan, preferences: GlowPlanPreferences) throws {
        if plan.mode == .personalised {
            guard let assessment = plan.assessment,
                  plan.scanID == assessment.scanID,
                  plan.scanVersion == assessment.scanVersion else {
                throw GlowPlanValidationError(code: "scan_version_mismatch", detail: plan.scanID ?? "missing")
            }
        }
        var seen = Set<String>()
        for action in plan.actions {
            guard seen.insert(action.id).inserted else {
                throw GlowPlanValidationError(code: "duplicate_action", detail: action.id)
            }
            guard let template = GlowPlanCatalogue.template(action.templateID), template.version == action.templateVersion else {
                throw GlowPlanValidationError(code: "unknown_template", detail: action.templateID)
            }
            for prerequisite in action.prerequisiteActionIDs where plan.action(prerequisite) == nil {
                throw GlowPlanValidationError(code: "missing_prerequisite", detail: "\(action.id)->\(prerequisite)")
            }
            guard action.selected else { continue }

            if !template.isEligible(preferences, assessment: plan.assessment) {
                throw GlowPlanValidationError(code: "ineligible", detail: action.id)
            }
            if template.cost == .lowCost,
               !GlowPlanRuleID.budgetAllowsPurchase.passes(preferences, assessment: plan.assessment) {
                throw GlowPlanValidationError(code: "purchase_without_budget", detail: action.id)
            }
            if template.cost == .appointmentFee,
               !GlowPlanRuleID.budgetAllowsAppointment.passes(preferences, assessment: plan.assessment) {
                throw GlowPlanValidationError(code: "appointment_without_budget", detail: action.id)
            }
            if template.sourceIDs.contains(where: { GlowPlanSources.source($0) == nil }) {
                throw GlowPlanValidationError(code: "unknown_source", detail: action.id)
            }

            switch action.basis {
            case .scanAndPreference:
                guard plan.mode == .personalised, let assessment = plan.assessment, !action.observationIDs.isEmpty,
                      !action.preferenceIDs.isEmpty,
                      action.observationIDs.allSatisfy({ id in
                          guard let observation = assessment.observation(id: id) else { return false }
                          return observation.isUsable && observation.scanID == plan.scanID
                      }) else {
                    throw GlowPlanValidationError(code: "untraceable_scan_basis", detail: action.id)
                }
            case .preference:
                guard !action.preferenceIDs.isEmpty, action.observationIDs.isEmpty else {
                    throw GlowPlanValidationError(code: "untraceable_preference_basis", detail: action.id)
                }
            case .general:
                guard action.observationIDs.isEmpty else {
                    throw GlowPlanValidationError(code: "general_with_observation", detail: action.id)
                }
            }

            if template.needsConfirmedDate, action.scheduledDate != action.confirmedAppointmentDate {
                throw GlowPlanValidationError(code: "unconfirmed_appointment", detail: action.id)
            }

            let text = ([template.title, action.reason, action.personalNote ?? ""] + (action.tailoredSteps ?? template.steps))
                .joined(separator: " ")
                .lowercased()
            if let term = GlowPlanCatalogue.forbiddenTerms.first(where: { text.contains($0) }) {
                throw GlowPlanValidationError(code: "forbidden_content", detail: "\(action.id): \(term)")
            }
        }

        if let cycle = findCycle(plan) {
            throw GlowPlanValidationError(code: "dependency_cycle", detail: cycle)
        }
    }

    private static func findCycle(_ plan: GlowPlan) -> String? {
        var state: [String: Int] = [:]
        func visit(_ id: String) -> String? {
            if state[id] == 1 { return id }
            if state[id] == 2 { return nil }
            state[id] = 1
            for prerequisite in plan.action(id)?.prerequisiteActionIDs ?? [] {
                if let cycle = visit(prerequisite) { return "\(id)->\(cycle)" }
            }
            state[id] = 2
            return nil
        }
        for action in plan.actions {
            if let cycle = visit(action.id) { return cycle }
        }
        return nil
    }
}

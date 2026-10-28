//
//  ScanGeneratedRoutineTasks.swift
//  AIscend
//

import Foundation
import SwiftUI

#if canImport(FirebaseFirestore)
import FirebaseFirestore
#endif

enum ScanRoutineTaskCategory: String, Codable, CaseIterable, Hashable, Sendable {
    case facialHarmony
    case eyes
    case lips
    case jaw
    case phenotype
    case hair
    case sideProfile
    case nose
    case skincareAM
    case skincarePM
    case skincareWeekly
    case skincareInsights
    case maintenance

    var title: String {
        switch self {
        case .facialHarmony:
            "Facial Harmony"
        case .eyes:
            "Eyes & Brows"
        case .lips:
            "Lips"
        case .jaw:
            "Jaw"
        case .phenotype:
            "Phenotype"
        case .hair:
            "Hair"
        case .sideProfile:
            "Side Profile"
        case .nose:
            "Nose"
        case .skincareAM, .skincarePM, .skincareWeekly, .skincareInsights:
            "Skincare"
        case .maintenance:
            "Maintenance"
        }
    }

    var symbol: String {
        switch self {
        case .facialHarmony:
            "face.smiling.inverse"
        case .eyes:
            "eye.fill"
        case .lips:
            "mouth.fill"
        case .jaw:
            "triangle.bottomhalf.filled"
        case .phenotype:
            "paintpalette.fill"
        case .hair:
            "scissors"
        case .sideProfile:
            "person.crop.rectangle.stack.fill"
        case .nose:
            "camera.filters"
        case .skincareAM:
            "sun.max.fill"
        case .skincarePM:
            "moon.stars.fill"
        case .skincareWeekly:
            "drop.degreesign.fill"
        case .skincareInsights:
            "sparkles.rectangle.stack.fill"
        case .maintenance:
            "checkmark.seal.fill"
        }
    }

    var accent: RoutineAccent {
        switch self {
        case .facialHarmony:
            .sky
        case .eyes:
            .mint
        case .lips, .nose, .hair:
            .dawn
        case .jaw, .sideProfile:
            .sky
        case .phenotype:
            .mint
        case .skincareAM, .skincarePM, .skincareWeekly, .skincareInsights:
            .mint
        case .maintenance:
            .dawn
        }
    }

    var routineHabitCategory: RoutineHabitCategory {
        switch self {
        case .facialHarmony, .eyes, .lips, .jaw, .phenotype, .hair, .sideProfile, .nose,
             .skincareAM, .skincarePM, .skincareWeekly, .skincareInsights:
            .grooming
        case .maintenance:
            .recovery
        }
    }

    var isSkincare: Bool {
        switch self {
        case .skincareAM, .skincarePM, .skincareWeekly, .skincareInsights:
            true
        default:
            false
        }
    }

    var displayGroupKey: String {
        isSkincare ? "skincare" : rawValue
    }

    var categorySortRank: Int {
        switch self {
        case .skincareAM, .skincarePM, .skincareWeekly, .skincareInsights:
            0
        case .facialHarmony:
            1
        case .eyes:
            2
        case .hair:
            3
        case .lips:
            4
        case .jaw:
            5
        case .sideProfile:
            6
        case .nose:
            7
        case .phenotype:
            8
        case .maintenance:
            9
        }
    }
}

enum ScanRoutineTaskFrequency: String, Codable, CaseIterable, Hashable, Sendable {
    case am
    case pm
    case daily
    case weekly
    case insight

    var title: String {
        switch self {
        case .am:
            "AM"
        case .pm:
            "PM"
        case .daily:
            "Daily"
        case .weekly:
            "Weekly"
        case .insight:
            "Insight"
        }
    }
}

enum ScanRoutineTaskPriority: String, Codable, CaseIterable, Hashable, Sendable {
    case low
    case medium
    case high

    var title: String {
        rawValue.capitalized
    }

    var sortRank: Int {
        switch self {
        case .high:
            0
        case .medium:
            1
        case .low:
            2
        }
    }
}

struct ScanGeneratedRoutineTask: Identifiable, Hashable, Sendable {
    let id: String
    let scanId: String
    let userId: String
    let title: String
    let description: String
    let category: ScanRoutineTaskCategory
    let frequency: ScanRoutineTaskFrequency
    let priority: ScanRoutineTaskPriority
    let linkedFeature: String
    let triggerValue: String
    let estimatedMinutes: Int
    let xpReward: Int
    let isActive: Bool
    let isGeneratedFromScan: Bool
    var completedDates: [String]
    var currentStreak: Int
    var longestStreak: Int
    var lastCompletedDate: String?
    let createdAt: Date?
    let updatedAt: Date?
    /// How, when, why, done-when and benefit. Nil only on tasks saved before schema 2.
    var guidance: RoutineActionGuidance? = nil
    /// Set if the user ever edits the task; migrations never rewrite or retire those.
    var isUserEdited: Bool = false

    /// Tasks written with `guidance` carry this; older documents read as 1.
    static let actionSchemaVersion = 2

    var accent: RoutineAccent {
        category.accent
    }

    var symbol: String {
        category.symbol
    }

    /// Skin Labs steps are titled with the product the user picked, not a verb.
    var actionKind: RoutineActionKind {
        id.hasPrefix("skin_builder_") ? .productStep : .action
    }

    var actionViolations: [RoutineActionViolation] {
        RoutineActionValidator.violations(title: title, guidance: guidance, kind: actionKind)
    }

    /// The same task (id, completion history, streaks) with a concrete action in place
    /// of an older, vaguer one.
    func replacingAction(
        title: String,
        description: String,
        category: ScanRoutineTaskCategory,
        guidance: RoutineActionGuidance
    ) -> ScanGeneratedRoutineTask {
        ScanGeneratedRoutineTask(
            id: id,
            scanId: scanId,
            userId: userId,
            title: title,
            description: description,
            category: category,
            frequency: frequency,
            priority: priority,
            linkedFeature: linkedFeature,
            triggerValue: triggerValue,
            estimatedMinutes: estimatedMinutes,
            xpReward: xpReward,
            isActive: isActive,
            isGeneratedFromScan: isGeneratedFromScan,
            completedDates: completedDates,
            currentStreak: currentStreak,
            longestStreak: longestStreak,
            lastCompletedDate: lastCompletedDate,
            createdAt: createdAt,
            updatedAt: updatedAt,
            guidance: guidance,
            isUserEdited: isUserEdited
        )
    }

    var routineStep: RoutineStep {
        RoutineStep(
            id: id,
            title: title,
            detail: description,
            symbol: symbol,
            accent: accent,
            isComplete: isCompleteForCurrentCadence
        )
    }

    var isCompleteForCurrentCadence: Bool {
        switch frequency {
        case .am, .pm, .daily:
            return completedDates.contains(Self.todayKey())
        case .weekly:
            let currentWeekKeys = Set(Self.currentWeekDateKeys())
            return completedDates.contains { currentWeekKeys.contains($0) }
        case .insight:
            return false
        }
    }

    var firestorePayload: [String: Any] {
        var data: [String: Any] = [
            "id": id,
            "scanId": scanId,
            "userId": userId,
            "uid": userId,
            "uuid": userId,
            "ownerUid": userId,
            "title": title,
            "description": description,
            "category": category.rawValue,
            "frequency": frequency.rawValue,
            "priority": priority.rawValue,
            "linkedFeature": linkedFeature,
            "triggerValue": triggerValue,
            "estimatedMinutes": estimatedMinutes,
            "xpReward": xpReward,
            "isActive": isActive,
            "isGeneratedFromScan": isGeneratedFromScan,
            "completedDates": completedDates,
            "currentStreak": currentStreak,
            "longestStreak": longestStreak,
            "createdAt": serverTimestampValue(),
            "updatedAt": serverTimestampValue()
        ]

        if let guidance {
            data["guidance"] = guidance.firestorePayload
            data["actionSchemaVersion"] = Self.actionSchemaVersion
        }

        if let lastCompletedDate {
            data["lastCompletedDate"] = lastCompletedDate
        } else {
            #if canImport(FirebaseFirestore)
            data["lastCompletedDate"] = FieldValue.delete()
            #endif
        }

        return data
    }

    func completionToggled(now: Date = .now) -> ScanGeneratedRoutineTask {
        let today = Self.dateKey(for: now)
        var updated = self
        var dates = Set(completedDates)

        switch frequency {
        case .am, .pm, .daily:
            if dates.contains(today) {
                dates.remove(today)
            } else {
                dates.insert(today)
            }
        case .weekly:
            let weekKeys = Set(Self.currentWeekDateKeys(now: now))
            if dates.contains(where: { weekKeys.contains($0) }) {
                dates.subtract(weekKeys)
            } else {
                dates.insert(today)
            }
        case .insight:
            return self
        }

        updated.completedDates = dates.sorted()
        updated.lastCompletedDate = updated.completedDates.last
        let streak = Self.streak(from: updated.completedDates, now: now)
        updated.currentStreak = streak
        updated.longestStreak = max(longestStreak, streak)
        return updated
    }

    static func todayKey(now: Date = .now) -> String {
        dateKey(for: now)
    }

    static func dateKey(for date: Date) -> String {
        DailyCheckInStore.ymd(for: date)
    }

    static func currentWeekDateKeys(now: Date = .now) -> [String] {
        let calendar = Calendar.current
        let interval = calendar.dateInterval(of: .weekOfYear, for: now)
        let start = interval?.start ?? calendar.startOfDay(for: now)

        return (0..<7).compactMap { offset in
            calendar.date(byAdding: .day, value: offset, to: start).map(dateKey(for:))
        }
    }

    private static func streak(from completedDates: [String], now: Date) -> Int {
        let completed = Set(completedDates)
        guard !completed.isEmpty else {
            return 0
        }

        let calendar = Calendar.current
        var cursor = calendar.startOfDay(for: now)
        var streak = 0

        while completed.contains(dateKey(for: cursor)) {
            streak += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: cursor) else {
                break
            }
            cursor = previous
        }

        return streak
    }

    private func serverTimestampValue() -> Any {
        #if canImport(FirebaseFirestore)
        return FieldValue.serverTimestamp()
        #else
        return Date()
        #endif
    }
}

struct ScanGeneratedRoutineRecommendation: Identifiable, Hashable, Sendable {
    let id: String
    let scanId: String
    let userId: String
    let title: String
    let description: String
    let category: ScanRoutineTaskCategory
    let priority: ScanRoutineTaskPriority
    let linkedFeature: String
    let triggerValue: String
    let isGeneratedFromScan: Bool
    let createdAt: Date?
    let updatedAt: Date?

    var accent: RoutineAccent {
        category.accent
    }

    var symbol: String {
        category.symbol
    }

    var firestorePayload: [String: Any] {
        [
            "id": id,
            "scanId": scanId,
            "userId": userId,
            "uid": userId,
            "uuid": userId,
            "ownerUid": userId,
            "title": title,
            "description": description,
            "category": category.rawValue,
            "priority": priority.rawValue,
            "linkedFeature": linkedFeature,
            "triggerValue": triggerValue,
            "isGeneratedFromScan": isGeneratedFromScan,
            "isActive": true,
            "createdAt": serverTimestampValue(),
            "updatedAt": serverTimestampValue()
        ]
    }

    private func serverTimestampValue() -> Any {
        #if canImport(FirebaseFirestore)
        return FieldValue.serverTimestamp()
        #else
        return Date()
        #endif
    }
}

struct ScanGeneratedRoutineMainSection: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let subtitle: String
    let frequency: ScanRoutineTaskFrequency
    let categoryGroups: [ScanGeneratedRoutineCategoryGroup]
}

struct ScanGeneratedRoutineCategoryGroup: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let icon: String
    let accent: RoutineAccent
    let category: ScanRoutineTaskCategory
    let categoryKey: String
    let tasks: [ScanGeneratedRoutineTask]
    let recommendations: [ScanGeneratedRoutineRecommendation]
}

enum ScanGeneratedRoutineGenerator {
    /// A scan can flag 20+ things. Only the highest-priority ones become tasks so the
    /// routine stays doable; the rest still show as insights.
    static let maximumDailyTasks = 6
    static let maximumWeeklyTasks = 6

    static func tasks(from record: PersistedScanRecord, userId: String) -> [ScanGeneratedRoutineTask] {
        guard let scanId = record.meta.scanId?.trimmedNonEmpty else {
            return []
        }

        // A real skin analysis (acne level / skin features) drives the skincare tasks
        // below; the face scan's skin score only fills in when that is missing.
        let hasSkinAnalysis = !matchedSkinRules(in: record.payload).isEmpty
        let improvements = ScanGlowupFindings.findings(in: record.payload).filter { finding in
            finding.kind == .improve && !(hasSkinAnalysis && finding.category.isSkincare)
        }

        var dailyTasks: [ScanGeneratedRoutineTask] = []
        var weeklyTasks: [ScanGeneratedRoutineTask] = []
        var seenActions = Set<String>()

        for finding in improvements {
            if let action = finding.daily,
               dailyTasks.count < maximumDailyTasks,
               seenActions.insert(action.dedupeKey).inserted,
               let task = validated(makeTask(scanId: scanId, userId: userId, finding: finding, frequency: finding.dailyFrequency, action: action)) {
                dailyTasks.append(task)
            }

            if let action = finding.weekly,
               weeklyTasks.count < maximumWeeklyTasks,
               seenActions.insert(action.dedupeKey).inserted,
               let task = validated(makeTask(scanId: scanId, userId: userId, finding: finding, frequency: .weekly, action: action)) {
                weeklyTasks.append(task)
            }
        }

        return dailyTasks + weeklyTasks + skincareTasks(from: record, userId: userId, scanId: scanId).compactMap(validated)
    }

    /// The schema gate: a task the user couldn't act on never reaches the routine.
    static func validated(_ task: ScanGeneratedRoutineTask) -> ScanGeneratedRoutineTask? {
        let violations = task.actionViolations
        guard violations.isEmpty else {
            #if DEBUG
            print("AIscend dropped non-actionable routine task \(task.id):", violations)
            #endif
            return nil
        }
        return task
    }

    static func recommendations(
        from record: PersistedScanRecord,
        userId: String
    ) -> [ScanGeneratedRoutineRecommendation] {
        guard let scanId = record.meta.scanId?.trimmedNonEmpty else {
            return []
        }

        let generalRecommendations = ScanGlowupFindings.findings(in: record.payload).map { finding in
            let title: String
            let description: String
            switch finding.kind {
            case .improve:
                title = "\(finding.feature): \(finding.value)"
                let routineActions = [finding.daily, finding.weekly].compactMap { $0?.title }
                let inRoutine = routineActions.isEmpty
                    ? nil
                    : "In your routine: \(routineActions.joined(separator: "; "))."
                description = [finding.insight, finding.note, inRoutine]
                    .compactMap { $0 }
                    .joined(separator: " ")
            case .keep:
                title = "Strength: \(finding.feature)"
                description = finding.insight
            case .info:
                title = "\(finding.feature): \(finding.value)"
                description = finding.insight
            }

            return ScanGeneratedRoutineRecommendation(
                id: "\(scanId)_\(safeIdentifier(finding.linkedFeature))_general",
                scanId: scanId,
                userId: userId,
                title: title,
                description: description,
                category: finding.category.isSkincare ? .skincareInsights : finding.category,
                priority: finding.priority,
                linkedFeature: finding.linkedFeature,
                triggerValue: finding.value,
                isGeneratedFromScan: true,
                createdAt: nil,
                updatedAt: nil
            )
        }

        return generalRecommendations + skincareRecommendations(from: record, userId: userId, scanId: scanId)
    }

    private static func skincareTasks(
        from record: PersistedScanRecord,
        userId: String,
        scanId: String
    ) -> [ScanGeneratedRoutineTask] {
        let matches = matchedSkinRules(in: record.payload)
        guard !matches.isEmpty else {
            return []
        }

        let priority = highestPriority(in: matches.map(\.rule.priority))
        let triggerValue = matches.map(\.triggerValue).joined(separator: " + ")
        let linkedFeature = "skin.skincare_routine"

        return makeSkincareStepTasks(
            scanId: scanId,
            userId: userId,
            steps: amSkincareSteps(from: matches),
            category: .skincareAM,
            frequency: .am,
            priority: priority,
            linkedFeature: linkedFeature,
            triggerValue: triggerValue
        ) + makeSkincareStepTasks(
            scanId: scanId,
            userId: userId,
            steps: pmSkincareSteps(from: matches),
            category: .skincarePM,
            frequency: .pm,
            priority: priority,
            linkedFeature: linkedFeature,
            triggerValue: triggerValue
        ) + makeSkincareStepTasks(
            scanId: scanId,
            userId: userId,
            steps: weeklySkincareSteps(from: matches),
            category: .skincareWeekly,
            frequency: .weekly,
            priority: priority,
            linkedFeature: linkedFeature,
            triggerValue: triggerValue
        )
    }

    private static func makeSkincareStepTasks(
        scanId: String,
        userId: String,
        steps: [String],
        category: ScanRoutineTaskCategory,
        frequency: ScanRoutineTaskFrequency,
        priority: ScanRoutineTaskPriority,
        linkedFeature: String,
        triggerValue: String
    ) -> [ScanGeneratedRoutineTask] {
        // Cautions ("Avoid harsh scrubs") and optional extras aren't steps; the catalog
        // folds them into the real steps' instructions and returns nil for them here.
        let actions = uniqueSteps(steps).compactMap { SkinCareScanStepCatalog.action(for: $0, frequency: frequency) }
        var seen = Set<String>()
        return actions.filter { seen.insert($0.dedupeKey).inserted }.enumerated().map { index, action in
            makeSkincareTask(
                scanId: scanId,
                userId: userId,
                title: action.title,
                description: action.howTo,
                category: category,
                frequency: frequency,
                priority: priority,
                linkedFeature: linkedFeature,
                triggerValue: triggerValue,
                idSuffix: "\(frequency.rawValue)_\(index + 1)_\(safeIdentifier(action.title))",
                guidance: action.guidance(
                    basis: SkinCareScanStepCatalog.basis(triggerValue: triggerValue),
                    frequency: frequency
                )
            )
        }
    }

    private static func skincareRecommendations(
        from record: PersistedScanRecord,
        userId: String,
        scanId: String
    ) -> [ScanGeneratedRoutineRecommendation] {
        matchedSkinRules(in: record.payload).map { match in
            let rule = match.rule
            return ScanGeneratedRoutineRecommendation(
                id: "\(scanId)_\(safeIdentifier(rule.linkedFeature))_insight",
                scanId: scanId,
                userId: userId,
                title: "\(rule.title) insight",
                description: rule.generalAction,
                category: .skincareInsights,
                priority: rule.priority,
                linkedFeature: rule.linkedFeature,
                triggerValue: match.triggerValue,
                isGeneratedFromScan: true,
                createdAt: nil,
                updatedAt: nil
            )
        }
    }

    private static func makeTask(
        scanId: String,
        userId: String,
        finding: ScanGlowupFinding,
        frequency: ScanRoutineTaskFrequency,
        action: GlowupAction
    ) -> ScanGeneratedRoutineTask {
        ScanGeneratedRoutineTask(
            id: "\(scanId)_\(safeIdentifier(finding.linkedFeature))_\(frequency.rawValue)",
            scanId: scanId,
            userId: userId,
            title: action.title,
            description: action.howTo,
            category: finding.taskCategory(for: action),
            frequency: frequency,
            priority: finding.priority,
            linkedFeature: finding.linkedFeature,
            triggerValue: finding.value,
            estimatedMinutes: estimatedMinutes(for: frequency, priority: finding.priority),
            xpReward: xpReward(for: frequency, priority: finding.priority),
            isActive: true,
            isGeneratedFromScan: true,
            completedDates: [],
            currentStreak: 0,
            longestStreak: 0,
            lastCompletedDate: nil,
            createdAt: nil,
            updatedAt: nil,
            guidance: action.guidance(basis: finding.basis, frequency: frequency)
        )
    }

    private static func makeSkincareTask(
        scanId: String,
        userId: String,
        title: String,
        description: String,
        category: ScanRoutineTaskCategory,
        frequency: ScanRoutineTaskFrequency,
        priority: ScanRoutineTaskPriority,
        linkedFeature: String,
        triggerValue: String,
        idSuffix: String? = nil,
        guidance: RoutineActionGuidance
    ) -> ScanGeneratedRoutineTask {
        let resolvedSuffix = idSuffix ?? safeIdentifier(title)

        return ScanGeneratedRoutineTask(
            id: "\(scanId)_\(safeIdentifier(linkedFeature))_\(frequency.rawValue)_\(resolvedSuffix)",
            scanId: scanId,
            userId: userId,
            title: title,
            description: description,
            category: category,
            frequency: frequency,
            priority: priority,
            linkedFeature: linkedFeature,
            triggerValue: triggerValue,
            estimatedMinutes: estimatedMinutes(for: frequency, priority: priority),
            xpReward: xpReward(for: frequency, priority: priority),
            isActive: true,
            isGeneratedFromScan: true,
            completedDates: [],
            currentStreak: 0,
            longestStreak: 0,
            lastCompletedDate: nil,
            createdAt: nil,
            updatedAt: nil,
            guidance: guidance
        )
    }

    private static func matchedSkinRules(in payload: ScanPayload) -> [MatchedSkinRule] {
        skinRecommendationRules.compactMap { rule in
            guard let match = rule.firstMatch(in: payload) else {
                return nil
            }

            return MatchedSkinRule(rule: rule, triggerValue: match)
        }
    }

    private static func amSkincareSteps(from matches: [MatchedSkinRule]) -> [String] {
        let triggers = skinTriggerSet(from: matches)
        var steps: [String] = []

        if triggers.intersects(["clear skin", "face redness", "forehead wrinkles"]) {
            steps.append("Gentle cleanser")
        }

        if triggers.contains("razor bumps") {
            steps.append("Clean shave prep if shaving day")
        }

        if triggers.contains("face redness") {
            steps.append("Calming lightweight moisturiser")
        } else if triggers.contains("forehead wrinkles") {
            steps.append("Hydrating moisturiser")
        } else if triggers.contains("clear skin") {
            steps.append("Lightweight moisturiser")
        } else if triggers.contains("razor bumps") {
            steps.append("Soothing moisturiser")
        }

        if triggers.intersects(["clear skin", "face redness", "forehead wrinkles", "razor bumps"]) {
            steps.append("SPF 30+")
        }

        if triggers.contains("face redness") {
            steps.append("Avoid harsh scrubs")
        }

        if triggers.contains("forehead wrinkles") || triggers.contains("clear skin") {
            steps.append("Optional hydration support")
        }

        return uniqueSteps(steps)
    }

    private static func pmSkincareSteps(from matches: [MatchedSkinRule]) -> [String] {
        let triggers = skinTriggerSet(from: matches)
        var steps: [String] = []

        if triggers.intersects(["clear skin", "face redness", "razor bumps"]) {
            steps.append("Gentle cleanser")
        }

        if triggers.contains("face redness") {
            steps.append("Barrier-support moisturiser")
        } else if triggers.contains("forehead wrinkles") {
            steps.append("Hydrating moisturiser")
        } else if triggers.contains("clear skin") {
            steps.append("Moisturiser")
        } else if triggers.contains("razor bumps") {
            steps.append("Calming moisturiser")
        }

        if triggers.contains("clear skin") {
            steps.append("Optional hydration serum")
        }

        if triggers.contains("forehead wrinkles") {
            steps.append("Optional peptide/retinol-compatible routine if already tolerated")
        }

        if triggers.intersects(["face redness", "razor bumps"]) {
            steps.append("Avoid irritation stacking")
        }

        if triggers.contains("face redness") {
            steps.append("Recovery-focused routine")
        }

        return uniqueSteps(steps)
    }

    private static func weeklySkincareSteps(from matches: [MatchedSkinRule]) -> [String] {
        let triggers = skinTriggerSet(from: matches)
        var steps: [String] = []

        if triggers.contains("minor breakout") {
            steps.append("BHA - 2-3x/week - Salicylic Acid (BHA) - Minor breakout pore support")
            steps.append("Retinol - 2-3x/week - Retinol, Retinal - Minor breakout turnover support")
            steps.append("Clay Mask - 1x/week - Bentonite, Kaolin - Minor breakout oil control")
        } else if triggers.contains("moderate acne") {
            steps.append("BHA - 3-4x/week - Salicylic Acid (BHA) - Moderate acne pore exfoliation")
            steps.append("Retinoid - 3-5x/week - Retinoid, Adapalene - Moderate acne turnover support")
            steps.append("Recovery Night - 1-2x/week - Centella, Panthenol, Ceramides - Moderate acne recovery support")
        } else if triggers.contains("severe acne") {
            steps.append("Prescription Retinoid - Per dermatologist - Prescription retinoid - Use only as directed")
            steps.append("Barrier Recovery - 2-4x/week - Centella, Panthenol, Ceramides - Prioritise recovery")
            steps.append("Minimal Exfoliation - Low frequency - PHA - Avoid over-exfoliation")
        } else if triggers.contains("clear skin") {
            steps.append("Retinol - 2-3x/week - Retinol, Retinal - Clear skin maintenance")
            steps.append("AHA - 1x/week - Glycolic Acid, Lactic Acid - Clear skin smoothing")
            steps.append("Hydration Mask - 1-2x/week - Ceramides, Hyaluronic Acid - Hydration support")
        }

        steps.append(contentsOf: triggers.sorted().compactMap(weeklyTreatmentStep))

        if triggers.contains("dry skin") {
            steps.removeAll { step in
                let normalized = step.scanRoutineNormalized
                return normalized.contains("clay mask") || normalized.contains("bha clay")
            }
        }

        if triggers.contains("face redness") {
            steps.removeAll { $0.scanRoutineNormalized.contains("peel treatment") }
            steps.append("Barrier Recovery Night - 1-3x/week - Centella, Panthenol, Ceramides - Reduce irritation")
        }

        return uniqueSteps(steps)
    }

    private static func weeklyTreatmentStep(for trigger: String) -> String? {
        switch trigger.scanRoutineNormalized {
        case "forehead wrinkles":
            "Retinol Night - 2-5x/week - Retinol, Retinal, Peptides - Anti-ageing / collagen support"
        case "under eye wrinkles":
            "Eye Retinol Treatment - 2-3x/week - Retinol eye cream, Peptides - Use lower strength"
        case "dull skin":
            "AHA Exfoliation - 1-2x/week - Glycolic Acid, Lactic Acid - Brightens + smoother skin"
        case "rough texture on face":
            "Chemical Exfoliation - 1-3x/week - AHA, PHA, Retinoids - Texture improvement"
        case "blackheads":
            "BHA Treatment - 2-4x/week - Salicylic Acid (BHA) - Deep pore cleaning"
        case "sebaceous filaments":
            "BHA + Clay Mask - 1-3x/week - Salicylic Acid, Kaolin Clay - Oil + pore control"
        case "large pores on face":
            "BHA / Clay Mask - 1-2x/week - Salicylic Acid, Niacinamide - Appearance reduction"
        case "oily skin":
            "Clay Mask - 1-2x/week - Bentonite, Kaolin - Oil absorption"
        case "dry skin":
            "Hydration Mask - 1-3x/week - Ceramides, Hyaluronic Acid - Barrier repair"
        case "face redness":
            "Barrier Recovery Night - 1-3x/week - Centella, Panthenol, Ceramides - Reduce irritation"
        case "dark spots on face":
            "Brightening Treatment Night - 2-4x/week - Azelaic Acid, Retinol, Tranexamic Acid - Pigmentation support"
        case "razor bumps":
            "Gentle Acid Exfoliation - 1-2x/week - Glycolic Acid, Salicylic Acid - Ingrown prevention"
        case "eye bags":
            "Cooling Eye Treatment - 2-4x/week - Caffeine, Cooling masks - Temporary improvement"
        case "dark circles on face":
            "Eye Brightening Treatment - 2-4x/week - Vitamin C, Retinol - Pigment support"
        default:
            nil
        }
    }

    private static func skinTriggerSet(from matches: [MatchedSkinRule]) -> Set<String> {
        Set(matches.map { $0.triggerValue.scanRoutineNormalized })
    }

    private static func uniqueSteps(_ steps: [String]) -> [String] {
        var seen: Set<String> = []
        return steps.filter { step in
            let key = step.scanRoutineNormalized
            guard !seen.contains(key) else {
                return false
            }

            seen.insert(key)
            return true
        }
    }

    private static func formatRoutineSteps(_ steps: [String]) -> String {
        steps.enumerated()
            .map { "\($0.offset + 1). \($0.element)" }
            .joined(separator: "\n")
    }

    private static func highestPriority(in priorities: [ScanRoutineTaskPriority]) -> ScanRoutineTaskPriority {
        if priorities.contains(.high) {
            return .high
        }

        if priorities.contains(.medium) {
            return .medium
        }

        return .low
    }

    private static func estimatedMinutes(
        for frequency: ScanRoutineTaskFrequency,
        priority: ScanRoutineTaskPriority
    ) -> Int {
        switch (frequency, priority) {
        case (.am, .low), (.pm, .low), (.daily, .low):
            2
        case (.am, .medium), (.pm, .medium), (.daily, .medium):
            4
        case (.am, .high), (.pm, .high), (.daily, .high):
            6
        case (.weekly, .low):
            5
        case (.weekly, .medium):
            8
        case (.weekly, .high):
            10
        case (.insight, _):
            0
        }
    }

    private static func xpReward(
        for frequency: ScanRoutineTaskFrequency,
        priority: ScanRoutineTaskPriority
    ) -> Int {
        switch (frequency, priority) {
        case (.am, .low), (.pm, .low), (.daily, .low):
            8
        case (.am, .medium), (.pm, .medium), (.daily, .medium):
            12
        case (.am, .high), (.pm, .high), (.daily, .high):
            16
        case (.weekly, .low):
            14
        case (.weekly, .medium):
            20
        case (.weekly, .high):
            26
        case (.insight, _):
            0
        }
    }

    private static func safeIdentifier(_ value: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "._-"))
        let mapped = value.unicodeScalars.map { scalar in
            allowed.contains(scalar) ? Character(scalar) : "_"
        }

        return String(mapped)
            .replacingOccurrences(of: "__+", with: "_", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "_"))
    }
}

struct GenericSkinCareCompletionState: Codable, Equatable, Sendable {
    var dateKey: String
    var completedStepIDs: [String]
    var currentStreak: Int
    var longestStreak: Int
    var lastCompletedDateKey: String?

    static let empty = GenericSkinCareCompletionState(
        dateKey: "",
        completedStepIDs: [],
        currentStreak: 0,
        longestStreak: 0,
        lastCompletedDateKey: nil
    )
}

protocol ScanGeneratedRoutineTaskWriting: Sendable {
    func overwriteGeneratedTasks(for record: PersistedScanRecord, userId: String) async throws
    func loadActiveTasks(userId: String?) async throws -> [ScanGeneratedRoutineTask]
    func loadRecommendations(userId: String?) async throws -> [ScanGeneratedRoutineRecommendation]
    func updateCompletion(_ task: ScanGeneratedRoutineTask, userId: String) async throws
    func loadGenericSkinCareCompletion(userId: String?) async throws -> GenericSkinCareCompletionState
    func saveGenericSkinCareCompletion(_ state: GenericSkinCareCompletionState, userId: String) async throws
    /// Writes a saved-plan migration: new action fields for upgraded tasks, `isActive: false`
    /// for retired ones. Completion history is never part of the write.
    func applyActionMigration(_ migration: ScanRoutineTaskMigration.Outcome, userId: String) async throws
}

extension ScanGeneratedRoutineTaskWriting {
    func applyActionMigration(_ migration: ScanRoutineTaskMigration.Outcome, userId: String) async throws {}
}

actor ScanGeneratedRoutineTaskRepository: ScanGeneratedRoutineTaskWriting, BuiltSkinCareRoutinePersisting {
    #if canImport(FirebaseFirestore)
    private let firestore: Firestore

    init(firestore: Firestore = Firestore.firestore()) {
        self.firestore = firestore
    }
    #else
    init() {}
    #endif

    func overwriteGeneratedTasks(for record: PersistedScanRecord, userId: String) async throws {
        let uid = userId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !uid.isEmpty else {
            return
        }

        let tasks = ScanGeneratedRoutineGenerator.tasks(from: record, userId: uid)
        let recommendations = ScanGeneratedRoutineGenerator.recommendations(from: record, userId: uid)

        #if canImport(FirebaseFirestore)
        try await ensureRoutineDocument(userId: uid)

        for task in tasks {
            let reference = taskReference(userId: uid, taskId: task.id)
            try await setData(task.firestorePayload, on: reference, merge: true)
        }

        for recommendation in recommendations {
            let reference = recommendationReference(userId: uid, recommendationId: recommendation.id)
            try await setData(recommendation.firestorePayload, on: reference, merge: true)
        }

        // The newest scan replaces the last one's plan: retire actions it no longer
        // triggers (e.g. brows that now read neutral) instead of leaving them active.
        // Skin-routine tasks are owned by the skin routine builder and left alone.
        guard !tasks.isEmpty || !recommendations.isEmpty else { return }
        let retired: [AnyHashable: Any] = ["isActive": false, "updatedAt": FieldValue.serverTimestamp()]

        let taskIDs = Set(tasks.map(\.id))
        for document in try await getDocuments(routineTasksQuery(userId: uid)).documents {
            let data = document.data()
            guard !taskIDs.contains(document.documentID),
                  data["linkedFeature"] as? String != "skin.skincare_routine",
                  (data["linkedFeature"] as? String)?.hasPrefix("ascension_plan.") != true
            else { continue }
            try await updateData(retired, on: taskReference(userId: uid, taskId: document.documentID))
        }

        let recommendationIDs = Set(recommendations.map(\.id))
        for document in try await getDocuments(routineRecommendationsQuery(userId: uid)).documents
        where !recommendationIDs.contains(document.documentID) && document.data()["isActive"] as? Bool != false {
            try await updateData(retired, on: recommendationReference(userId: uid, recommendationId: document.documentID))
        }
        #endif
    }

    func saveBuiltSkinCareRoutine(
        _ routine: BuiltSkinCareRoutine,
        scanID: String?,
        userID: String
    ) async throws {
        let uid = userID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !uid.isEmpty else { throw SkinCareRoutinePersistenceError.missingUserID }

        let tasks = BuiltSkinCareRoutineTaskAdapter.tasks(
            from: routine,
            scanID: scanID,
            userID: uid
        )
        guard !tasks.isEmpty else { throw SkinCareRoutinePersistenceError.noRecommendations }

        #if canImport(FirebaseFirestore)
        try await ensureRoutineDocument(userId: uid)

        let replacementIDs = Set(tasks.map(\.id))
        let existing = try await getDocuments(routineTasksQuery(userId: uid))
        for document in existing.documents {
            let data = document.data()
            guard data["linkedFeature"] as? String == "skin.skincare_routine",
                  !replacementIDs.contains(document.documentID)
            else { continue }

            try await updateData(
                [
                    "isActive": false,
                    "updatedAt": FieldValue.serverTimestamp()
                ],
                on: taskReference(userId: uid, taskId: document.documentID)
            )
        }

        for task in tasks {
            try await setData(
                task.firestorePayload,
                on: taskReference(userId: uid, taskId: task.id),
                merge: true
            )
        }
        #else
        throw SkinCareRoutinePersistenceError.firebaseUnavailable
        #endif
    }

    func loadActiveTasks(userId: String?) async throws -> [ScanGeneratedRoutineTask] {
        guard let uid = userId?.trimmedNonEmpty else {
            return []
        }

        #if canImport(FirebaseFirestore)
        return try await loadDocuments(
            primary: routineTasksQuery(userId: uid),
            fallback: legacyRoutineTasksQuery(userId: uid),
            transform: Self.task(from:data:),
            sort: taskSort
        )
        #else
        return []
        #endif
    }

    func loadRecommendations(userId: String?) async throws -> [ScanGeneratedRoutineRecommendation] {
        guard let uid = userId?.trimmedNonEmpty else {
            return []
        }

        #if canImport(FirebaseFirestore)
        return try await loadDocuments(
            primary: routineRecommendationsQuery(userId: uid),
            fallback: legacyRoutineRecommendationsQuery(userId: uid),
            transform: Self.recommendation(from:data:),
            sort: recommendationSort
        )
        #else
        return []
        #endif
    }

    func updateCompletion(_ task: ScanGeneratedRoutineTask, userId: String) async throws {
        let uid = userId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !uid.isEmpty else {
            return
        }

        #if canImport(FirebaseFirestore)
        var data: [AnyHashable: Any] = [
            "completedDates": task.completedDates,
            "currentStreak": task.currentStreak,
            "longestStreak": task.longestStreak,
            "updatedAt": FieldValue.serverTimestamp()
        ]

        data["lastCompletedDate"] = task.lastCompletedDate ?? FieldValue.delete()

        do {
            try await updateData(data, on: taskReference(userId: uid, taskId: task.id))
        } catch {
            try await updateData(data, on: legacyTaskReference(userId: uid, taskId: task.id))
        }
        #endif
    }

    func applyActionMigration(_ migration: ScanRoutineTaskMigration.Outcome, userId: String) async throws {
        let uid = userId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !uid.isEmpty, migration.needsWrite else { return }

        #if canImport(FirebaseFirestore)
        for task in migration.upgraded {
            guard let guidance = task.guidance else { continue }
            try await updateData(
                [
                    "title": task.title,
                    "description": task.description,
                    "category": task.category.rawValue,
                    "guidance": guidance.firestorePayload,
                    "actionSchemaVersion": ScanGeneratedRoutineTask.actionSchemaVersion,
                    "updatedAt": FieldValue.serverTimestamp()
                ],
                on: taskReference(userId: uid, taskId: task.id)
            )
        }

        for task in migration.retired {
            try await updateData(
                [
                    "isActive": false,
                    "retiredReason": "non_actionable",
                    "retiredAt": FieldValue.serverTimestamp(),
                    "actionSchemaVersion": ScanGeneratedRoutineTask.actionSchemaVersion,
                    "updatedAt": FieldValue.serverTimestamp()
                ],
                on: taskReference(userId: uid, taskId: task.id)
            )
        }
        #endif
    }

    func loadGenericSkinCareCompletion(userId: String?) async throws -> GenericSkinCareCompletionState {
        guard let uid = userId?.trimmedNonEmpty else {
            return .empty
        }

        #if canImport(FirebaseFirestore)
        let snapshot = try await getDocument(genericSkinCareReference(userId: uid))
        guard let data = snapshot.data() else {
            return .empty
        }

        return GenericSkinCareCompletionState(
            dateKey: data["dateKey"] as? String ?? "",
            completedStepIDs: data["completedStepIDs"] as? [String] ?? [],
            currentStreak: data["currentStreak"] as? Int ?? 0,
            longestStreak: data["longestStreak"] as? Int ?? 0,
            lastCompletedDateKey: data["lastCompletedDateKey"] as? String
        )
        #else
        return .empty
        #endif
    }

    func saveGenericSkinCareCompletion(_ state: GenericSkinCareCompletionState, userId: String) async throws {
        let uid = userId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !uid.isEmpty else {
            return
        }

        #if canImport(FirebaseFirestore)
        try await ensureRoutineDocument(userId: uid)

        var payload: [String: Any] = [
            "dateKey": state.dateKey,
            "completedStepIDs": state.completedStepIDs,
            "currentStreak": state.currentStreak,
            "longestStreak": state.longestStreak,
            "updatedAt": FieldValue.serverTimestamp()
        ]

        if let lastCompletedDateKey = state.lastCompletedDateKey {
            payload["lastCompletedDateKey"] = lastCompletedDateKey
        } else {
            payload["lastCompletedDateKey"] = FieldValue.delete()
        }

        try await setData(payload, on: genericSkinCareReference(userId: uid), merge: true)
        #endif
    }

    private func taskSort(_ lhs: ScanGeneratedRoutineTask, _ rhs: ScanGeneratedRoutineTask) -> Bool {
        let lhsRank = sortRank(for: lhs)
        let rhsRank = sortRank(for: rhs)
        if lhsRank != rhsRank {
            return lhsRank < rhsRank
        }

        return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
    }

    private func recommendationSort(
        _ lhs: ScanGeneratedRoutineRecommendation,
        _ rhs: ScanGeneratedRoutineRecommendation
    ) -> Bool {
        let lhsRank = sortRank(for: lhs.priority)
        let rhsRank = sortRank(for: rhs.priority)
        if lhsRank != rhsRank {
            return lhsRank < rhsRank
        }

        return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
    }

    private func sortRank(for task: ScanGeneratedRoutineTask) -> Int {
        let frequencyRank: Int
        switch task.frequency {
        case .am:
            frequencyRank = 0
        case .daily:
            frequencyRank = 1
        case .pm:
            frequencyRank = 2
        case .weekly:
            frequencyRank = 10
        case .insight:
            frequencyRank = 20
        }

        return frequencyRank + sortRank(for: task.priority)
    }

    private func sortRank(for priority: ScanRoutineTaskPriority) -> Int {
        switch priority {
        case .high:
            return 0
        case .medium:
            return 1
        case .low:
            return 2
        }
    }

    #if canImport(FirebaseFirestore)
    private func ensureRoutineDocument(userId: String) async throws {
        try await setData(
            [
                "id": userId,
                "uid": userId,
                "uuid": userId,
                "userId": userId,
                "ownerUid": userId,
                "routineId": userId,
                "routineType": "glowup",
                "isActive": true,
                "updatedAt": FieldValue.serverTimestamp()
            ],
            on: routineReference(userId: userId),
            merge: true
        )
    }

    private func routineReference(userId: String) -> DocumentReference {
        firestore
            .collection("Routines")
            .document(userId)
    }

    private func taskReference(userId: String, taskId: String) -> DocumentReference {
        routineReference(userId: userId)
            .collection("routineTasks")
            .document(taskId)
    }

    private func recommendationReference(userId: String, recommendationId: String) -> DocumentReference {
        routineReference(userId: userId)
            .collection("routineRecommendations")
            .document(recommendationId)
    }

    private func genericSkinCareReference(userId: String) -> DocumentReference {
        routineReference(userId: userId)
            .collection("genericSkinCare")
            .document("state")
    }

    private func legacyTaskReference(userId: String, taskId: String) -> DocumentReference {
        firestore
            .collection("Users")
            .document(userId)
            .collection("routineTasks")
            .document(taskId)
    }

    private func routineTasksQuery(userId: String) -> Query {
        routineReference(userId: userId)
            .collection("routineTasks")
            .whereField("isActive", isEqualTo: true)
            .whereField("isGeneratedFromScan", isEqualTo: true)
    }

    private func routineRecommendationsQuery(userId: String) -> Query {
        routineReference(userId: userId)
            .collection("routineRecommendations")
            .whereField("isGeneratedFromScan", isEqualTo: true)
    }

    private func legacyRoutineTasksQuery(userId: String) -> Query {
        firestore
            .collection("Users")
            .document(userId)
            .collection("routineTasks")
            .whereField("isActive", isEqualTo: true)
            .whereField("isGeneratedFromScan", isEqualTo: true)
    }

    private func legacyRoutineRecommendationsQuery(userId: String) -> Query {
        firestore
            .collection("Users")
            .document(userId)
            .collection("routineRecommendations")
            .whereField("isGeneratedFromScan", isEqualTo: true)
    }

    private func loadDocuments<T>(
        primary: Query,
        fallback: Query,
        transform: (String, [String: Any]) -> T?,
        sort: (T, T) -> Bool
    ) async throws -> [T] {
        do {
            let primaryItems = try await getDocuments(primary).documents
                .compactMap { transform($0.documentID, $0.data()) }

            if !primaryItems.isEmpty {
                return primaryItems.sorted(by: sort)
            }
        } catch {
            let fallbackItems = try await getDocuments(fallback).documents
                .compactMap { transform($0.documentID, $0.data()) }

            if !fallbackItems.isEmpty {
                return fallbackItems.sorted(by: sort)
            }

            throw error
        }

        let fallbackItems = try await getDocuments(fallback).documents
            .compactMap { transform($0.documentID, $0.data()) }
        return fallbackItems.sorted(by: sort)
    }

    private func setData(_ data: [String: Any], on reference: DocumentReference, merge: Bool) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            reference.setData(data, merge: merge) { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: ())
                }
            }
        }
    }

    private func updateData(_ data: [AnyHashable: Any], on reference: DocumentReference) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            reference.updateData(data) { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: ())
                }
            }
        }
    }

    private func getDocument(_ reference: DocumentReference) async throws -> DocumentSnapshot {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<DocumentSnapshot, Error>) in
            reference.getDocument { snapshot, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let snapshot {
                    continuation.resume(returning: snapshot)
                } else {
                    continuation.resume(throwing: ScanGeneratedRoutineTaskRepositoryError.missingSnapshot)
                }
            }
        }
    }

    private func getDocuments(_ query: Query) async throws -> QuerySnapshot {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<QuerySnapshot, Error>) in
            query.getDocuments { snapshot, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let snapshot {
                    continuation.resume(returning: snapshot)
                } else {
                    continuation.resume(throwing: ScanGeneratedRoutineTaskRepositoryError.missingSnapshot)
                }
            }
        }
    }
    #endif

    private static func task(from documentID: String, data: [String: Any]) -> ScanGeneratedRoutineTask? {
        let id = stringValue(for: ["id"], in: data) ?? documentID
        guard
            let scanId = stringValue(for: ["scanId"], in: data),
            let userId = stringValue(for: ["userId"], in: data),
            let title = stringValue(for: ["title"], in: data),
            let description = stringValue(for: ["description"], in: data),
            let category = ScanRoutineTaskCategory(rawValue: stringValue(for: ["category"], in: data) ?? ""),
            let frequency = ScanRoutineTaskFrequency(rawValue: stringValue(for: ["frequency"], in: data) ?? ""),
            let priority = ScanRoutineTaskPriority(rawValue: stringValue(for: ["priority"], in: data) ?? ""),
            let linkedFeature = stringValue(for: ["linkedFeature"], in: data),
            let triggerValue = stringValue(for: ["triggerValue"], in: data)
        else {
            return nil
        }

        return ScanGeneratedRoutineTask(
            id: id,
            scanId: scanId,
            userId: userId,
            title: title,
            description: description,
            category: category,
            frequency: frequency,
            priority: priority,
            linkedFeature: linkedFeature,
            triggerValue: triggerValue,
            estimatedMinutes: intValue(for: ["estimatedMinutes"], in: data) ?? 4,
            xpReward: intValue(for: ["xpReward"], in: data) ?? 12,
            isActive: boolValue(for: ["isActive"], in: data) ?? true,
            isGeneratedFromScan: boolValue(for: ["isGeneratedFromScan"], in: data) ?? true,
            completedDates: stringArrayValue(for: ["completedDates"], in: data),
            currentStreak: intValue(for: ["currentStreak"], in: data) ?? 0,
            longestStreak: intValue(for: ["longestStreak"], in: data) ?? 0,
            lastCompletedDate: stringValue(for: ["lastCompletedDate"], in: data),
            createdAt: dateValue(for: ["createdAt"], in: data),
            updatedAt: dateValue(for: ["updatedAt"], in: data),
            guidance: RoutineActionGuidance(firestore: data["guidance"]),
            isUserEdited: boolValue(for: ["userEdited", "isUserEdited"], in: data) ?? false
        )
    }

    private static func recommendation(
        from documentID: String,
        data: [String: Any]
    ) -> ScanGeneratedRoutineRecommendation? {
        let id = stringValue(for: ["id"], in: data) ?? documentID
        guard
            let scanId = stringValue(for: ["scanId"], in: data),
            let userId = stringValue(for: ["userId"], in: data),
            let title = stringValue(for: ["title"], in: data),
            let description = stringValue(for: ["description"], in: data),
            let category = ScanRoutineTaskCategory(rawValue: stringValue(for: ["category"], in: data) ?? ""),
            let priority = ScanRoutineTaskPriority(rawValue: stringValue(for: ["priority"], in: data) ?? ""),
            let linkedFeature = stringValue(for: ["linkedFeature"], in: data),
            let triggerValue = stringValue(for: ["triggerValue"], in: data),
            boolValue(for: ["isActive"], in: data) != false
        else {
            return nil
        }

        return ScanGeneratedRoutineRecommendation(
            id: id,
            scanId: scanId,
            userId: userId,
            title: title,
            description: description,
            category: category,
            priority: priority,
            linkedFeature: linkedFeature,
            triggerValue: triggerValue,
            isGeneratedFromScan: boolValue(for: ["isGeneratedFromScan"], in: data) ?? true,
            createdAt: dateValue(for: ["createdAt"], in: data),
            updatedAt: dateValue(for: ["updatedAt"], in: data)
        )
    }

    private static func stringValue(for keys: [String], in data: [String: Any]) -> String? {
        for key in keys {
            if let value = data[key] as? String {
                let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    return trimmed
                }
            }
        }

        return nil
    }

    private static func stringArrayValue(for keys: [String], in data: [String: Any]) -> [String] {
        for key in keys {
            if let values = data[key] as? [String] {
                return values
            }

            if let values = data[key] as? [Any] {
                return values.compactMap { $0 as? String }
            }
        }

        return []
    }

    private static func intValue(for keys: [String], in data: [String: Any]) -> Int? {
        for key in keys {
            if let value = data[key] as? Int {
                return value
            }

            if let value = data[key] as? NSNumber {
                return value.intValue
            }
        }

        return nil
    }

    private static func boolValue(for keys: [String], in data: [String: Any]) -> Bool? {
        for key in keys {
            if let value = data[key] as? Bool {
                return value
            }

            if let value = data[key] as? NSNumber {
                return value.boolValue
            }
        }

        return nil
    }

    private static func dateValue(for keys: [String], in data: [String: Any]) -> Date? {
        for key in keys {
            #if canImport(FirebaseFirestore)
            if let timestamp = data[key] as? Timestamp {
                return timestamp.dateValue()
            }
            #endif

            if let date = data[key] as? Date {
                return date
            }
        }

        return nil
    }
}

enum ScanGeneratedRoutineTaskRepositoryError: Error {
    case missingSnapshot
}

@MainActor
final class ScanGeneratedRoutineTaskStore: ObservableObject {
    enum LoadState: Equatable {
        case idle
        case loading
        case loaded
        case empty
        case failed(String)
    }

    @Published private(set) var loadState: LoadState = .idle
    @Published private(set) var tasks: [ScanGeneratedRoutineTask] = [] {
        didSet { groupedSectionsCache = nil }
    }
    @Published private(set) var recommendations: [ScanGeneratedRoutineRecommendation] = [] {
        didSet { groupedSectionsCache = nil }
    }
    @Published private(set) var genericSkinCareCompletion: GenericSkinCareCompletionState = .empty

    private let repository: ScanGeneratedRoutineTaskWriting
    private var userId: String?
    private var lastLoadedAt: Date?
    private var groupedSectionsCache: [ScanGeneratedRoutineMainSection]?

    /// Read several times per Routine render; rebuilt only when the tasks change.
    var groupedSections: [ScanGeneratedRoutineMainSection] {
        if let groupedSectionsCache { return groupedSectionsCache }
        let sections = Self.makeGroupedSections(tasks: tasks, recommendations: recommendations)
        groupedSectionsCache = sections
        return sections
    }

    /// Tasks only change when a scan is saved or the user builds a skin routine, and both
    /// paths reload explicitly. Revisiting the Routine tab within this window reuses them.
    static let freshnessWindow: TimeInterval = 10 * 60

    func loadIfStale(userId: String?) async {
        if let lastLoadedAt,
           self.userId == userId,
           loadState == .loaded || loadState == .empty,
           Date().timeIntervalSince(lastLoadedAt) < Self.freshnessWindow {
            return
        }
        await load(userId: userId)
    }

    init(repository: ScanGeneratedRoutineTaskWriting = ScanGeneratedRoutineTaskRepository()) {
        self.repository = repository
    }

    func load(userId: String?) async {
        self.userId = userId
        guard let userId = userId?.trimmedNonEmpty else {
            tasks = []
            recommendations = []
            loadState = .empty
            return
        }

        // Keep what's on screen while refreshing; only a first load shows the loading state.
        if tasks.isEmpty && recommendations.isEmpty {
            loadState = .loading
        }

        do {
            async let loadedTasks = repository.loadActiveTasks(userId: userId)
            async let loadedRecommendations = repository.loadRecommendations(userId: userId)
            let (resolvedTasks, resolvedRecommendations) = try await (loadedTasks, loadedRecommendations)
            guard !Task.isCancelled else { return }

            // Plans saved by older versions can hold tasks nobody could act on
            // ("Facial Harmony Daily"). Upgrade or retire them before they're shown.
            let migration = ScanRoutineTaskMigration.migrate(resolvedTasks)
            let deduplicatedTasks = Self.deduplicatedTasks(migration.kept)
            let deduplicatedRecommendations = Self.deduplicatedRecommendations(resolvedRecommendations)
            tasks = deduplicatedTasks
            recommendations = deduplicatedRecommendations
            loadState = deduplicatedTasks.isEmpty && deduplicatedRecommendations.isEmpty ? .empty : .loaded
            lastLoadedAt = Date()

            if migration.needsWrite {
                let repository = repository
                Task.detached(priority: .utility) {
                    try? await repository.applyActionMigration(migration, userId: userId)
                }
            }
        } catch {
            // A failed refresh keeps the routine the user already has on screen.
            guard tasks.isEmpty && recommendations.isEmpty else { return }
            loadState = .failed("Scan-generated routine tasks could not load right now.")
        }
    }

    func tasks(frequency: ScanRoutineTaskFrequency) -> [ScanGeneratedRoutineTask] {
        tasks.filter { $0.frequency == frequency }
    }

    func tasks(category: ScanRoutineTaskCategory) -> [ScanGeneratedRoutineTask] {
        tasks.filter { $0.category == category }
    }

    func recommendations(category: ScanRoutineTaskCategory) -> [ScanGeneratedRoutineRecommendation] {
        recommendations.filter { $0.category == category }
    }

    private static func makeGroupedSections(
        tasks: [ScanGeneratedRoutineTask],
        recommendations: [ScanGeneratedRoutineRecommendation]
    ) -> [ScanGeneratedRoutineMainSection] {
        let taskSections: [ScanGeneratedRoutineMainSection] = [
            ScanRoutineTaskFrequency.daily,
            .am,
            .pm,
            .weekly
        ].compactMap { frequency in
            let sectionTasks = tasks.filter { $0.frequency == frequency }
            guard !sectionTasks.isEmpty else {
                return nil
            }

            return ScanGeneratedRoutineMainSection(
                id: frequency.rawValue,
                title: sectionTitle(for: frequency),
                subtitle: sectionSubtitle(for: frequency),
                frequency: frequency,
                categoryGroups: categoryGroups(for: sectionTasks, recommendations: [], sectionID: frequency.rawValue)
            )
        }

        let insightSection: ScanGeneratedRoutineMainSection? = recommendations.isEmpty ? nil : ScanGeneratedRoutineMainSection(
            id: ScanRoutineTaskFrequency.insight.rawValue,
            title: sectionTitle(for: .insight),
            subtitle: sectionSubtitle(for: .insight),
            frequency: .insight,
            categoryGroups: categoryGroups(for: [], recommendations: recommendations, sectionID: ScanRoutineTaskFrequency.insight.rawValue)
        )

        return taskSections + [insightSection].compactMap { $0 }
    }

    private static func categoryGroups(
        for tasks: [ScanGeneratedRoutineTask],
        recommendations: [ScanGeneratedRoutineRecommendation],
        sectionID: String
    ) -> [ScanGeneratedRoutineCategoryGroup] {
        let groupedKeys = Set(tasks.map { $0.category.displayGroupKey } + recommendations.map { $0.category.displayGroupKey })

        return groupedKeys.compactMap { key in
            let groupTasks = tasks
                .filter { $0.category.displayGroupKey == key }
                .sorted(by: taskDisplaySort)
            let groupRecommendations = recommendations
                .filter { $0.category.displayGroupKey == key }
                .sorted(by: recommendationDisplaySort)

            guard let category = groupTasks.first?.category ?? groupRecommendations.first?.category else {
                return nil
            }

            return ScanGeneratedRoutineCategoryGroup(
                id: "\(sectionID)_\(key)",
                title: category.title,
                icon: category.symbol,
                accent: category.accent,
                category: category,
                categoryKey: key,
                tasks: groupTasks,
                recommendations: groupRecommendations
            )
        }
        .sorted { lhs, rhs in
            if lhs.category.categorySortRank != rhs.category.categorySortRank {
                return lhs.category.categorySortRank < rhs.category.categorySortRank
            }

            return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
        }
    }

    private static func deduplicatedTasks(_ loadedTasks: [ScanGeneratedRoutineTask]) -> [ScanGeneratedRoutineTask] {
        let activeTasks = loadedTasks.filter { $0.isActive && $0.isGeneratedFromScan }
        let combinedSkincareFrequencies = Set(
            activeTasks
                .filter { $0.category.isSkincare && $0.linkedFeature == "skin.skincare_routine" }
                .map(\.frequency)
        )

        let filteredTasks = activeTasks.filter { task in
            guard task.category.isSkincare, combinedSkincareFrequencies.contains(task.frequency) else {
                return true
            }

            return task.linkedFeature == "skin.skincare_routine"
        }

        var bestByKey: [String: ScanGeneratedRoutineTask] = [:]
        for task in filteredTasks {
            let key = taskDeduplicationKey(for: task)
            if let current = bestByKey[key] {
                if isNewer(task, than: current) {
                    bestByKey[key] = task
                }
            } else {
                bestByKey[key] = task
            }
        }

        return Array(bestByKey.values).sorted(by: taskDisplaySort)
    }

    private static func deduplicatedRecommendations(
        _ loadedRecommendations: [ScanGeneratedRoutineRecommendation]
    ) -> [ScanGeneratedRoutineRecommendation] {
        let generatedRecommendations = loadedRecommendations.filter(\.isGeneratedFromScan)
        var bestByKey: [String: ScanGeneratedRoutineRecommendation] = [:]

        for recommendation in generatedRecommendations {
            let key = "\(recommendation.category.displayGroupKey)|\(recommendation.linkedFeature)"
            if let current = bestByKey[key] {
                if isNewer(recommendation, than: current) {
                    bestByKey[key] = recommendation
                }
            } else {
                bestByKey[key] = recommendation
            }
        }

        return Array(bestByKey.values).sorted(by: recommendationDisplaySort)
    }

    private static func taskDeduplicationKey(for task: ScanGeneratedRoutineTask) -> String {
        if task.category.isSkincare {
            if let skincareKey = skincareDeduplicationKey(for: task) {
                return skincareKey
            }

            return "skincare|\(task.frequency.rawValue)|\(task.title.scanRoutineNormalizedKey)"
        }

        // Several findings share one action ("Walk 8,000+ steps"); show it once.
        if task.guidance != nil {
            return "action|\(task.frequency.rawValue)|\(task.title.scanRoutineNormalizedKey)"
        }

        return "\(task.category.displayGroupKey)|\(task.linkedFeature)|\(task.frequency.rawValue)"
    }

    private static func skincareDeduplicationKey(for task: ScanGeneratedRoutineTask) -> String? {
        let text = "\(task.title) \(task.description)".scanRoutineNormalized
        let frequency = task.frequency.rawValue

        if text.contains("cleanser") || text.contains("cleanse") {
            return "skincare|\(frequency)|cleanser"
        }

        if text.contains("moisturiser") || text.contains("moisturizer") {
            return "skincare|\(frequency)|moisturiser"
        }

        if text.contains("spf") {
            return "skincare|\(frequency)|spf"
        }

        if text.contains("progress skin photo") || text.contains("progress photo") {
            return "skincare|\(frequency)|progress_photo"
        }

        if text.contains("trigger review") {
            return "skincare|\(frequency)|trigger_review"
        }

        if text.contains("blade replacement") || text.contains("shave hygiene") {
            return "skincare|\(frequency)|blade_replacement"
        }

        if text.contains("recovery night") || text.contains("barrier recovery") {
            return "skincare|\(frequency)|recovery_night"
        }

        return nil
    }

    private static func taskDisplaySort(_ lhs: ScanGeneratedRoutineTask, _ rhs: ScanGeneratedRoutineTask) -> Bool {
        if lhs.category.isSkincare, rhs.category.isSkincare, lhs.frequency == rhs.frequency {
            let lhsRank = skincareStepSortRank(lhs)
            let rhsRank = skincareStepSortRank(rhs)
            if lhsRank != rhsRank {
                return lhsRank < rhsRank
            }
        }

        if lhs.priority.sortRank != rhs.priority.sortRank {
            return lhs.priority.sortRank < rhs.priority.sortRank
        }

        return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
    }

    private static func skincareStepSortRank(_ task: ScanGeneratedRoutineTask) -> Int {
        let text = "\(task.title) \(task.description)".scanRoutineNormalized

        if text.contains("cleanser") || text.contains("cleanse") {
            return 0
        }

        if text.contains("shave prep") {
            return 1
        }

        if text.contains("moisturiser") || text.contains("moisturizer") {
            return 2
        }

        if text.contains("spf") {
            return 3
        }

        if text.contains("avoid") {
            return 4
        }

        if text.contains("progress skin photo") || text.contains("progress photo") {
            return 10
        }

        if text.contains("blade replacement") || text.contains("shave hygiene") {
            return 11
        }

        if text.contains("trigger review") {
            return 12
        }

        if text.contains("recovery night") || text.contains("barrier recovery") {
            return 13
        }

        return 20
    }

    private static func recommendationDisplaySort(
        _ lhs: ScanGeneratedRoutineRecommendation,
        _ rhs: ScanGeneratedRoutineRecommendation
    ) -> Bool {
        if lhs.priority.sortRank != rhs.priority.sortRank {
            return lhs.priority.sortRank < rhs.priority.sortRank
        }

        return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
    }

    private static func isNewer(_ candidate: ScanGeneratedRoutineTask, than current: ScanGeneratedRoutineTask) -> Bool {
        let candidateDate = candidate.updatedAt ?? candidate.createdAt
        let currentDate = current.updatedAt ?? current.createdAt

        if let candidateDate, let currentDate, candidateDate != currentDate {
            return candidateDate > currentDate
        }

        if candidateDate != nil && currentDate == nil {
            return true
        }

        return candidate.scanId > current.scanId
    }

    private static func isNewer(
        _ candidate: ScanGeneratedRoutineRecommendation,
        than current: ScanGeneratedRoutineRecommendation
    ) -> Bool {
        let candidateDate = candidate.updatedAt ?? candidate.createdAt
        let currentDate = current.updatedAt ?? current.createdAt

        if let candidateDate, let currentDate, candidateDate != currentDate {
            return candidateDate > currentDate
        }

        if candidateDate != nil && currentDate == nil {
            return true
        }

        return candidate.scanId > current.scanId
    }

    private static func sectionTitle(for frequency: ScanRoutineTaskFrequency) -> String {
        switch frequency {
        case .daily:
            "Today's Scan-Based Tasks"
        case .am:
            "Morning Skincare Routine"
        case .pm:
            "Evening Skincare Routine"
        case .weekly:
            "Weekly Skin Care"
        case .insight:
            "General Scan Insights"
        }
    }

    private static func sectionSubtitle(for frequency: ScanRoutineTaskFrequency) -> String {
        switch frequency {
        case .daily:
            "Daily scan-generated actions grouped by focus area."
        case .am:
            "Morning skin-care actions generated from your latest skin scan signals."
        case .pm:
            "Evening skin-care actions generated from your latest skin scan signals."
        case .weekly:
            "Weekly treatments generated from acne level, skin features, and active-safety rules."
        case .insight:
            "Static recommendations generated from matching scan signals."
        }
    }

    @discardableResult
    func toggleCompletion(_ task: ScanGeneratedRoutineTask) async -> ScanGeneratedRoutineTask {
        let updatedTask = task.completionToggled()

        if let index = tasks.firstIndex(where: { $0.id == task.id }) {
            tasks[index] = updatedTask
        }

        if let userId = userId?.trimmedNonEmpty {
            try? await repository.updateCompletion(updatedTask, userId: userId)
        }

        return updatedTask
    }

    func loadGenericSkinCareCompletion() async {
        guard let userId = userId?.trimmedNonEmpty else {
            return
        }

        if let loaded = try? await repository.loadGenericSkinCareCompletion(userId: userId) {
            genericSkinCareCompletion = loaded
        }
    }

    func setGenericSkinCareCompletion(_ state: GenericSkinCareCompletionState) async {
        genericSkinCareCompletion = state

        guard let userId = userId?.trimmedNonEmpty else {
            return
        }

        try? await repository.saveGenericSkinCareCompletion(state, userId: userId)
    }
}

private struct SkinRecommendationRule: Hashable, Sendable {
    let title: String
    let linkedFeature: String
    let valuePaths: [[String]]
    let triggers: [String]
    let amRoutine: String
    let pmRoutine: String
    let weeklyAction: String
    let generalAction: String
    let priority: ScanRoutineTaskPriority

    func firstMatch(in payload: ScanPayload) -> String? {
        for path in valuePaths {
            let values = payload.scanRoutineStrings(at: path)

            for value in values {
                if let trigger = triggers.first(where: { value.scanRoutineNormalized == $0.scanRoutineNormalized }) {
                    return trigger
                }
            }
        }

        return nil
    }
}

private struct MatchedSkinRule: Hashable, Sendable {
    let rule: SkinRecommendationRule
    let triggerValue: String
}

private let acneValuePaths = [
    ["Acne_level"],
    ["acne_level"],
    ["acneLevel"],
    ["front_profile", "skin", "acne_level"]
]

private let skinFeatureValuePaths = [
    ["Skin_features"],
    ["skin_features"],
    ["skinFeatures"],
    ["front_profile", "skin", "features"]
]

private func acneRule(_ title: String, priority: ScanRoutineTaskPriority) -> SkinRecommendationRule {
    SkinRecommendationRule(
        title: title,
        linkedFeature: "Acne_level.\(title.scanRoutineNormalizedKey)",
        valuePaths: acneValuePaths,
        triggers: [title],
        amRoutine: "Gentle cleanser, moisturiser, SPF",
        pmRoutine: "Gentle cleanser, treatment, moisturiser",
        weeklyAction: "Use the acne-based weekly active schedule.",
        generalAction: "Match active frequency to acne severity and protect the barrier.",
        priority: priority
    )
}

private func skinFeatureRule(
    _ title: String,
    weeklyAction: String,
    priority: ScanRoutineTaskPriority = .medium
) -> SkinRecommendationRule {
    SkinRecommendationRule(
        title: PersistedScanRecord.normalizedLabel(for: title),
        linkedFeature: "Skin_features.\(title.scanRoutineNormalizedKey)",
        valuePaths: skinFeatureValuePaths,
        triggers: [title],
        amRoutine: "Gentle cleanser, moisturiser, SPF",
        pmRoutine: "Gentle cleanser, targeted treatment, moisturiser",
        weeklyAction: weeklyAction,
        generalAction: weeklyAction,
        priority: priority
    )
}

private let skinRecommendationRules: [SkinRecommendationRule] = [
    acneRule("Clear Skin", priority: .low),
    acneRule("Minor Breakout", priority: .medium),
    acneRule("Moderate Acne", priority: .high),
    acneRule("Severe Acne", priority: .high),
    skinFeatureRule("FOREHEAD WRINKLES", weeklyAction: "Retinol Night, 2-5x/week, Retinol, Retinal, Peptides.", priority: .medium),
    skinFeatureRule("UNDER-EYE WRINKLES", weeklyAction: "Eye Retinol Treatment, 2-3x/week, Retinol eye cream, Peptides.", priority: .medium),
    skinFeatureRule("DULL SKIN", weeklyAction: "AHA Exfoliation, 1-2x/week, Glycolic Acid, Lactic Acid.", priority: .medium),
    skinFeatureRule("ROUGH TEXTURE ON FACE", weeklyAction: "Chemical Exfoliation, 1-3x/week, AHA, PHA, Retinoids.", priority: .medium),
    skinFeatureRule("BLACKHEADS", weeklyAction: "BHA Treatment, 2-4x/week, Salicylic Acid.", priority: .medium),
    skinFeatureRule("SEBACEOUS FILAMENTS", weeklyAction: "BHA + Clay Mask, 1-3x/week, Salicylic Acid, Kaolin Clay.", priority: .medium),
    skinFeatureRule("LARGE PORES ON FACE", weeklyAction: "BHA / Clay Mask, 1-2x/week, Salicylic Acid, Niacinamide.", priority: .medium),
    skinFeatureRule("OILY SKIN", weeklyAction: "Clay Mask, 1-2x/week, Bentonite, Kaolin.", priority: .medium),
    skinFeatureRule("DRY SKIN", weeklyAction: "Hydration Mask, 1-3x/week, Ceramides, Hyaluronic Acid.", priority: .medium),
    skinFeatureRule("FACE REDNESS", weeklyAction: "Barrier Recovery Night, 1-3x/week, Centella, Panthenol, Ceramides.", priority: .high),
    skinFeatureRule("DARK SPOTS ON FACE", weeklyAction: "Brightening Treatment Night, 2-4x/week, Azelaic Acid, Retinol, Tranexamic Acid.", priority: .medium),
    skinFeatureRule("RAZOR BUMPS", weeklyAction: "Gentle Acid Exfoliation, 1-2x/week, Glycolic Acid, Salicylic Acid.", priority: .high),
    skinFeatureRule("EYE BAGS", weeklyAction: "Cooling Eye Treatment, 2-4x/week, Caffeine, cooling masks.", priority: .low),
    skinFeatureRule("DARK CIRCLES ON FACE", weeklyAction: "Eye Brightening Treatment, 2-4x/week, Vitamin C, Retinol.", priority: .medium)
]

extension ScanPayload {
    /// The string value(s) at a backend JSON path; arrays come back element by element.
    func scanRoutineStrings(at path: [String]) -> [String] {
        guard let value = scanRoutineValue(at: path) else {
            return []
        }

        if let array = value.arrayValue {
            return array.compactMap(\.displayString)
        }

        return value.displayString.map { [$0] } ?? []
    }

    private func scanRoutineValue(at path: [String]) -> ScanJSONValue? {
        guard !path.isEmpty else {
            return nil
        }

        var current: [String: ScanJSONValue]
        let components: [String]

        if path.first?.scanRoutineNormalizedKey == "frontprofile" {
            current = frontProfile
            components = Array(path.dropFirst())
        } else if path.first?.scanRoutineNormalizedKey == "sideprofile" {
            current = sideProfile
            components = Array(path.dropFirst())
        } else {
            current = raw
            components = path
        }

        for (index, component) in components.enumerated() {
            guard let value = current.scanRoutineValue(for: component) else {
                return nil
            }

            if index == components.count - 1 {
                return value
            }

            guard let object = value.objectValue else {
                return nil
            }

            current = object
        }

        return nil
    }
}

private extension Dictionary where Key == String, Value == ScanJSONValue {
    func scanRoutineValue(for key: String) -> ScanJSONValue? {
        if let exact = self[key] {
            return exact
        }

        let normalizedKey = key.scanRoutineNormalizedKey
        return first { element in
            element.key.scanRoutineNormalizedKey == normalizedKey
        }?.value
    }
}

private extension String {
    var scanRoutineNormalized: String {
        trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: #"[\s_-]+"#, with: " ", options: .regularExpression)
    }

    var scanRoutineNormalizedKey: String {
        trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: #"[^a-z0-9]+"#, with: "", options: .regularExpression)
    }

    var trimmedNonEmpty: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

private extension Set where Element == String {
    func intersects(_ values: [String]) -> Bool {
        values.contains { contains($0) }
    }
}

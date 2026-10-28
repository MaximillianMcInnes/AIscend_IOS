//
//  ScanRoutineTaskMigration.swift
//  AIscend
//
//  Plans saved by older versions can hold tasks nobody could act on ("Facial Harmony
//  Daily", "Gentle cleanser"). Each saved task is kept, upgraded to the current action
//  for the same finding, or retired. Completion history and streaks are never touched.
//

import Foundation

enum ScanRoutineTaskMigration {
    struct Outcome: Sendable {
        /// What the routine shows: valid tasks plus the upgraded ones.
        var kept: [ScanGeneratedRoutineTask] = []
        /// Tasks whose action fields need writing back.
        var upgraded: [ScanGeneratedRoutineTask] = []
        /// Tasks with no actionable replacement; written back as inactive.
        var retired: [ScanGeneratedRoutineTask] = []

        var needsWrite: Bool { !upgraded.isEmpty || !retired.isEmpty }
    }

    static func migrate(_ tasks: [ScanGeneratedRoutineTask]) -> Outcome {
        var outcome = Outcome()

        for task in tasks {
            // The user's own edits and Skin Labs product steps are theirs; never rewrite them.
            if task.isUserEdited || task.actionKind == .productStep || task.actionViolations.isEmpty {
                outcome.kept.append(task)
                continue
            }

            if let upgraded = upgrade(task), upgraded.actionViolations.isEmpty {
                outcome.kept.append(upgraded)
                outcome.upgraded.append(upgraded)
            } else {
                outcome.retired.append(task)
            }
        }

        return outcome
    }

    /// The current action for the finding or skin step the task was generated from.
    private static func upgrade(_ task: ScanGeneratedRoutineTask) -> ScanGeneratedRoutineTask? {
        if let match = ScanGlowupFindings.currentAction(
            linkedFeature: task.linkedFeature,
            frequency: task.frequency
        ) {
            return task.replacingAction(
                title: match.action.title,
                description: match.action.howTo,
                category: match.finding.taskCategory(for: match.action),
                guidance: match.action.guidance(basis: match.finding.basis, frequency: task.frequency)
            )
        }

        if let action = SkinCareScanStepCatalog.action(for: task.title, frequency: task.frequency) {
            return task.replacingAction(
                title: action.title,
                description: action.howTo,
                category: task.category,
                guidance: action.guidance(
                    basis: SkinCareScanStepCatalog.basis(triggerValue: task.triggerValue),
                    frequency: task.frequency
                )
            )
        }

        return nil
    }
}

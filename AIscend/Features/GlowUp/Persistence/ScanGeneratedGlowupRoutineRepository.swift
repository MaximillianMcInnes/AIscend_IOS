//
//  ScanGeneratedGlowupRoutineRepository.swift
//  AIscend
//

import Foundation

#if canImport(FirebaseFirestore)
import FirebaseFirestore
#endif

protocol ScanGeneratedGlowupRoutineSaving: Sendable {
    func saveGeneratedRoutine(from record: PersistedScanRecord, userId: String) async throws
}

actor ScanGeneratedGlowupRoutineRepository: ScanGeneratedGlowupRoutineSaving {
    #if canImport(FirebaseFirestore)
    private let firestore: Firestore

    init(firestore: Firestore = Firestore.firestore()) {
        self.firestore = firestore
    }
    #else
    init() {}
    #endif

    func saveGeneratedRoutine(from record: PersistedScanRecord, userId: String) async throws {
        let uid = userId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !uid.isEmpty else {
            return
        }

        let input = buildGlowupInputFromScanResult(scanResult: record)
        let glowupJson = input.firestoreSections.reduce(into: [String: Any]()) { partialResult, element in
            partialResult[element.key.rawValue] = firestorePayload(for: element.value)
        }

        #if canImport(FirebaseFirestore)
        var data: [String: Any] = [
            "id": uid,
            "uid": uid,
            "uuid": uid,
            "userId": uid,
            "ownerUid": uid,
            "routineId": uid,
            "routineType": "glowup",
            "isActive": true,
            "glowupJson": glowupJson,
            "glowupFeatureScoresJson": featureScoresPayload(for: record),
            "glowupRoutineSource": input.source,
            "glowupRoutineFingerprint": input.fingerprint,
            "glowupRoutineSummary": sanitizedString(input.generatedFromSummary, fallback: "Generated from scan results."),
            "glowupRoutineUpdatedAt": FieldValue.serverTimestamp(),
            "createdAt": FieldValue.serverTimestamp(),
            "updatedAt": FieldValue.serverTimestamp()
        ]

        if let skincareRoutine = input.skincareRoutine {
            data["skincareRoutine"] = try skincareRoutinePayload(for: skincareRoutine)
            data["skincareRoutineUpdatedAt"] = FieldValue.serverTimestamp()
        }

        if let scanId = input.scanId?.trimmingCharacters(in: .whitespacesAndNewlines), !scanId.isEmpty {
            data["glowupRoutineScanId"] = scanId
        }

        try await setData(data, on: firestore.collection("Routines").document(uid), merge: true)
        #endif
    }

    private func featureScoresPayload(for record: PersistedScanRecord) -> [String: Any] {
        let fallback = record.overallScore
        let scores: [(key: String, label: String, value: Double?)] = [
            ("overall", "Overall", record.overallScore),
            ("potential", "Potential", record.potentialScore),
            ("eyes", "Eyes", record.payload.scores.eyes),
            ("jaw", "Jaw", record.payload.scores.jaw),
            ("side_profile", "Side Profile", record.payload.scores.side),
            ("skin", "Skin", record.payload.scores.skin)
        ]

        return scores.reduce(into: [String: Any]()) { partialResult, score in
            guard let value = score.value ?? fallbackValue(for: score.key, fallback: fallback) else {
                return
            }

            partialResult[score.key] = [
                "label": score.label,
                "score": clampedScore(value),
                "source": score.value == nil ? "fallback" : "scan"
            ]
        }
    }

    private func skincareRoutinePayload(for routine: GeneratedSkincareRoutine) throws -> [String: Any] {
        let data = try JSONEncoder().encode(routine)
        return (try JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
    }

    private func fallbackValue(for key: String, fallback: Double) -> Double? {
        switch key {
        case "overall":
            fallback
        case "potential":
            min(fallback + 6, 99)
        case "eyes":
            max(fallback - 3, 0)
        case "jaw":
            max(fallback - 1, 0)
        case "side_profile":
            max(fallback - 2, 0)
        case "skin":
            max(fallback - 4, 0)
        default:
            nil
        }
    }

    private func firestorePayload(for payload: GlowupSectionPayload) -> [String: Any] {
        var data: [String: Any] = [
            "title": sanitizedString(payload.title, fallback: "Glow-Up section"),
            "goal": sanitizedString(payload.goal, fallback: payload.summary),
            "summary": sanitizedString(payload.summary, fallback: "Generated from scan results."),
            "goals": sanitizedGoalSubSections(payload.goals),
            "observedSignals": sanitizedStringArray(payload.observedSignals),
            "actions": sanitizedStringArray(payload.actions),
            "personalisedTips": sanitizedStringArray(payload.personalisedTips),
            "snapshotChips": sanitizedStringArray(payload.snapshotChips),
            "avoid": sanitizedStringArray(payload.avoid),
            "source": payload.source == "scan_results" ? payload.source : "scan_results",
            "fingerprint": sanitizedString(payload.fingerprint, fallback: "unknown"),
            "generatedAt": serverTimestampValue(),
            "updatedAt": serverTimestampValue()
        ]

        if let scanId = payload.scanId?.trimmingCharacters(in: .whitespacesAndNewlines), !scanId.isEmpty {
            data["scanId"] = scanId
        }

        return data
    }

    private func sanitizedString(_ value: String, fallback: String) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? fallback : String(trimmed.prefix(600))
    }

    private func sanitizedStringArray(_ values: [String]) -> [String] {
        var seen = Set<String>()

        return values.compactMap { value in
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else {
                return nil
            }

            let normalized = String(trimmed.prefix(360))
            guard seen.insert(normalized.lowercased()).inserted else {
                return nil
            }

            return normalized
        }
        .prefix(12)
        .map { $0 }
    }

    private func sanitizedGoalSubSections(_ goals: [GlowupGoalSubSection]) -> [[String: Any]] {
        goals.compactMap { goal in
            let actions = sanitizedStringArray(goal.actions)
            let personalisedTips = sanitizedStringArray(goal.personalisedTips)
            guard !actions.isEmpty || !personalisedTips.isEmpty else {
                return nil
            }

            return [
                "title": sanitizedString(goal.title, fallback: "Routine goal"),
                "goal": sanitizedString(goal.goal, fallback: goal.title),
                "actions": actions,
                "personalisedTips": personalisedTips
            ]
        }
        .prefix(8)
        .map { $0 }
    }

    private func clampedScore(_ value: Double) -> Double {
        min(max(value.isFinite ? value : 0, 0), 100)
    }

    private func serverTimestampValue() -> Any {
        #if canImport(FirebaseFirestore)
        return FieldValue.serverTimestamp()
        #else
        return Date()
        #endif
    }

    #if canImport(FirebaseFirestore)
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
    #endif
}

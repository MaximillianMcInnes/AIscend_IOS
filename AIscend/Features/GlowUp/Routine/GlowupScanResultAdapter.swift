//
//  GlowupScanResultAdapter.swift
//  AIscend
//

import Foundation

func buildGlowupInputFromScanResult(scanResult: PersistedScanRecord) -> GlowupRoutineInput {
    GlowupScanResultAdapter(scanResult: scanResult).build()
}

private struct GlowupScanResultAdapter {
    let scanResult: PersistedScanRecord
    /// The scan's classification labels mapped to concrete actions (see ScanGlowupFindings).
    private let findings: [ScanGlowupFinding]

    init(scanResult: PersistedScanRecord) {
        self.scanResult = scanResult
        self.findings = ScanGlowupFindings.findings(in: scanResult.payload)
    }

    func build() -> GlowupRoutineInput {
        let overallLabel = ScanJSONValue.formatted(number: scanResult.overallScore.rounded())
        let potentialLabel = ScanJSONValue.formatted(number: scanResult.potentialScore.rounded())
        let summary = "Built from this scan's \(overallLabel) overall read and \(potentialLabel) potential read."
        let skincareRoutine = SkincareRoutineEngine(scanResult: scanResult).build()

        return GlowupRoutineInput(
            scanId: scanResult.meta.scanId?.trimmedNonEmpty,
            source: "scan_results",
            fingerprint: scanResult.saveFingerprint,
            overallScore: scanResult.overallScore,
            potentialScore: scanResult.potentialScore,
            generatedFromSummary: summary,
            skincareRoutine: skincareRoutine,
            sections: [
                furtherRecommendations(),
                eyebrowRecommendations(),
                jawAreaRecommendationsSimple(),
                lipRecommendations(),
                sideProfileGlowUpCard(),
                skinCareRecommendations(from: skincareRoutine),
                generalRecommendations()
            ]
        )
    }

    private func furtherRecommendations() -> GlowupRoutineSection {
        let signals = signals(
            for: .haircut,
            matching: ["face_shape", "fwhr", "width_height", "facial_thirds", "symmetry", "cheekbone", "harmony"],
            fallbackLabels: ["Overall score", "Potential score"]
        )

        return buildHaircutSection(
            signals: signals,
            snapshotChips: chips(from: signals),
            personalisedTips: personalisedTips(for: .haircut, signals: signals, fallback: "Anchor haircut changes to the strongest returned harmony signal, then rescan before changing direction.")
        )
    }

    private func buildHaircutSection(
        signals: [GlowupScanSignal],
        snapshotChips: [String],
        personalisedTips: [String]
    ) -> GlowupRoutineSection {
        let primarySignal = signals.first.map { "\($0.label.lowercased()) signal (\($0.value))" } ?? "available facial balance read"
        let matchedActions = [
            "Use the \(primarySignal) as the haircut anchor instead of a generic face-shape preset.",
            "Ask for controlled side volume and a cleaner perimeter so the upper face reads intentional.",
            "Bring 2-3 reference photos with similar hair density and texture, then compare in matched lighting before changing length again."
        ]
        let stylingActions = [
            "Style with direction rather than extra width: towel-dry, set the part or push-back, then use a small amount of matte product.",
            "Keep enough top length to support the strongest harmony or proportion read without fully hiding the forehead.",
            "If the sides expand during the day, use less product there and ask for tighter taper control next cut."
        ]
        let productActions = [
            "Wash and condition on a steady schedule that keeps the hair clean without stripping it.",
            "Use lightweight, low-irritation products and avoid heavy buildup around the hairline.",
            "Track scalp dryness, itch, flatness, or oiliness before adding another styling product."
        ]
        let goals = [
            GlowupGoalSubSection(
                title: "Haircut matched to your face",
                goal: "Choose a cut that balances the scan-returned proportions and facial framing signals.",
                actions: matchedActions,
                personalisedTips: Array(personalisedTips.prefix(1))
            ),
            GlowupGoalSubSection(
                title: "Style your hair accordingly",
                goal: "Use styling that reinforces the cut and enhances visible structure.",
                actions: stylingActions,
                personalisedTips: signals.first.map { ["Watch whether the \($0.label.lowercased()) read improves after the next scan."] } ?? []
            ),
            GlowupGoalSubSection(
                title: "Use natural products for hair",
                goal: "Keep hair healthy and consistent with simple, low-irritation product habits.",
                actions: productActions,
                personalisedTips: Array(personalisedTips.dropFirst().prefix(2))
            )
        ]

        return GlowupRoutineSection(
            key: .haircut,
            title: "Haircut & Harmony",
            goal: "Use haircut shape and grooming contrast to support the scan's harmony and proportion signals.",
            summary: "Use the haircut as a framing tool around \(primarySignal), without pretending the scan returned a fixed face-shape label.",
            goals: goals,
            observedSignals: signals,
            actions: goals.flatMap(\.actions),
            personalisedTips: personalisedTips,
            snapshotChips: snapshotChips,
            avoid: [
                "Do not choose a cut from a generic face-shape preset if this scan did not return that value.",
                "Avoid extreme bulk changes until the next scan confirms the framing is helping."
            ],
            symbol: "scissors",
            accent: .sky
        )
    }

    private func eyebrowRecommendations() -> GlowupRoutineSection {
        let signals = signals(
            for: .eyebrow,
            matching: ["brow", "eyebrow", "eye", "canthal"],
            fallbackLabels: ["Eye score"]
        )

        return buildEyebrowSection(
            signals: signals,
            snapshotChips: chips(from: signals),
            personalisedTips: personalisedTips(for: .eyebrow, signals: signals, fallback: "Make small brow edits and compare them against the exact eye-area signal shown here.")
        )
    }

    private func buildEyebrowSection(
        signals: [GlowupScanSignal],
        snapshotChips: [String],
        personalisedTips: [String]
    ) -> GlowupRoutineSection {
        let primarySignal = signals.first.map { "\($0.label.lowercased()) (\($0.value))" } ?? "eye-area snapshot"
        let shapeActions = [
            "Use the \(primarySignal) as the brow baseline, then tidy only obvious stray hairs under the natural line.",
            "Brush brows upward before trimming so length changes stay small and symmetrical.",
            "Preserve density through the middle and tail unless the scan clearly shows the area reads too heavy."
        ]
        let liftActions = [
            "Set the brow tail slightly up and outward with clear gel to improve the lift impression without forcing a new shape.",
            "Keep inner starts soft and balanced so the eye-area spacing reads clean rather than harsh.",
            "Recheck under neutral lighting before removing more hair; small direction changes usually show faster than plucking."
        ]
        let dailyActions = [
            "Spend 2-3 minutes brushing, setting, and checking both brows in the same mirror light.",
            "Use a cold rinse or simple caffeine eye product only if puffiness is part of your eye-area read.",
            "Take one matched-light photo after grooming so the next scan has a fair comparison."
        ]
        let goals = [
            GlowupGoalSubSection(
                title: "Shape & flow",
                goal: "Build clean structure without thinning the brows or changing expression dramatically.",
                actions: shapeActions,
                personalisedTips: Array(personalisedTips.prefix(1))
            ),
            GlowupGoalSubSection(
                title: "Lift & spacing illusion",
                goal: "Use brow direction and inner-start softness to improve framing from the scan's eye-area fields.",
                actions: liftActions,
                personalisedTips: signals.first.map { ["Compare this against the returned \($0.label.lowercased()) value on your next scan."] } ?? []
            ),
            GlowupGoalSubSection(
                title: "Daily 2-3 minute routine",
                goal: "Make the eye-area routine repeatable so the next scan reflects consistent grooming, not random changes.",
                actions: dailyActions,
                personalisedTips: Array(personalisedTips.dropFirst().prefix(2))
            )
        ]

        return GlowupRoutineSection(
            key: .eyebrow,
            title: "Eyebrows & Eye Area",
            goal: "Sharpen the upper-face frame while preserving the scan's natural eye-area balance.",
            summary: "The brow plan is based on the scan's eye-area fields, with restraint so the expression stays natural.",
            goals: goals,
            observedSignals: signals,
            actions: goals.flatMap(\.actions),
            personalisedTips: personalisedTips,
            snapshotChips: snapshotChips,
            avoid: [
                "Avoid over-thinning the brow, especially when the scan already reads the upper face as balanced.",
                "Do not force a dramatic arch from a single scan."
            ],
            symbol: "eye.fill",
            accent: .mint
        )
    }

    private func jawAreaRecommendationsSimple() -> GlowupRoutineSection {
        let signals = signals(
            for: .jaw,
            matching: ["jaw_area", "jaw", "chin"],
            fallbackLabels: ["Jaw score", "Overall score"]
        )
        let personalisedTips = self.personalisedTips(
            for: .jaw,
            signals: signals,
            fallback: "Baseline: consistent neckline, posture, and matched lighting will show the fastest change in photos."
        )

        let postureActions = [
            "Mewing cue: tongue fully on palate, lips closed, nasal breathing. Use light pressure, not force.",
            "Posture: stack ears over shoulders and do gentle chin-tuck reps 2x/day for 10 reps.",
            "Nasal breathing check-in 3x/day: lips sealed, tongue up, jaw relaxed."
        ]
        let chewingActions = [
            "Chew firm gum for 10 minutes once per day. Stop if you get pain, clicking, locking, or headaches.",
            "Eat harder foods sometimes, like apples, carrots, or lean meat, and chew evenly on both sides.",
            "Alternate chewing sides every minute when doing deliberate chewing work to reduce asymmetry."
        ]
        let groomingActions = [
            "Keep the neckline 1-2 finger widths above the Adam's apple; do not set it too high.",
            "De-bloat basics: hydrate, moderate sodium at night, and keep sleep consistent so the jaw edge shows.",
            "Keep facial hair edges crisp every 5-7 days and match both sides carefully.",
            "For photos, use top-front lighting and a slight chin tuck so definition shows accurately."
        ]
        let goals = [
            GlowupGoalSubSection(
                title: "Posture and mewing",
                goal: "Improve how the jawline presents through relaxed tongue posture, nasal breathing, and stacked alignment.",
                actions: postureActions,
                personalisedTips: ["Aim for relaxed tongue posture. If it hurts, reduce pressure."]
            ),
            GlowupGoalSubSection(
                title: "Chewing and diet",
                goal: "Use safe, low-dose chewing and harder-food habits without aggravating the jaw.",
                actions: chewingActions,
                personalisedTips: ["Hard chewing is not for everyone. If your jaw clicks or hurts, stop and reduce intensity."]
            ),
            GlowupGoalSubSection(
                title: "Grooming and definition",
                goal: "Make the lower face easier to read with clean edges, symmetry, and unobstructed photos.",
                actions: groomingActions,
                personalisedTips: personalisedTips
            )
        ]

        return GlowupRoutineSection(
            key: .jaw,
            title: "Jaw - Quick Wins",
            goal: "Improve the lower-face read through posture, grooming edges, recovery, and clearer cheek/jaw visibility.",
            summary: "Jaw work is saved as three practical goals: posture and mewing cues, safe chewing habits, and grooming definition.",
            goals: goals,
            observedSignals: signals,
            actions: goals.flatMap(\.actions),
            personalisedTips: personalisedTips,
            snapshotChips: uniqueStrings(chips(from: signals) + ["Fastest win: neckline + posture", "Daily dose: 5-10 min"]),
            avoid: [
                "Avoid claims or routines promising bone growth or permanent jaw structure changes.",
                "Stop any exercise that causes pain, clicking, locking, dizziness, or headaches."
            ],
            symbol: "triangle.bottomhalf.filled",
            accent: .dawn
        )
    }

    private func lipRecommendations() -> GlowupRoutineSection {
        let signals = signals(
            for: .lip,
            matching: ["lips", "philtrum", "cupid"],
            fallbackLabels: ["Overall score"]
        )
        let personalisedTips = uniqueStrings(
            findingTips(for: .lip) + [
                "Day: use SPF lip balm outdoors and reapply after eating or drinking.",
                "Night: use a thicker occlusive layer and avoid lip-licking because it dries the lips out."
            ]
        )
        .prefixArray(3)

        let hydrationActions = [
            "AM: apply hyaluronic acid or a simple hydrating serum on damp lips.",
            "Immediately seal with petrolatum or an occlusive balm to lock water in.",
            "Reapply after eating or drinking if lips feel dry or tight."
        ]
        let edgeActions = [
            "2-3x/week max: use a soft toothbrush or mild scrub for 10-15 seconds.",
            "Exfoliate at night, then immediately seal with balm. No acids needed.",
            "Never exfoliate cracked lips. Heal first, then restart."
        ]
        let expressionActions = [
            "Day: use SPF lip balm outdoors and reapply every 2 hours when in sun or wind.",
            "Use a thin glossy or occlusive layer for reflectivity and an instant fullness effect.",
            "Before photos: hydrate, seal, then dab excess so it looks natural rather than greasy."
        ]
        let goals = [
            GlowupGoalSubSection(
                title: "Hydrate and seal daily",
                goal: "Build a stronger lip barrier so lips stay smoother, fuller-looking, and comfortable.",
                actions: hydrationActions,
                personalisedTips: ["If irritation happens, simplify to occlusive balm only for 3-5 days."]
            ),
            GlowupGoalSubSection(
                title: "Gentle exfoliation",
                goal: "Remove flaky texture without triggering irritation.",
                actions: edgeActions,
                personalisedTips: ["Over-exfoliation is the main reason lips look worse. Less wins."]
            ),
            GlowupGoalSubSection(
                title: "Protect and enhance",
                goal: "Preserve lip definition and boost reflectivity for a fast fuller look.",
                actions: expressionActions,
                personalisedTips: personalisedTips
            )
        ]

        return GlowupRoutineSection(
            key: .lip,
            title: "Lip Fullness Guide",
            goal: "Keep the mouth area hydrated, sealed, protected, and more reflective for a fast non-surgical upgrade.",
            summary: "The lip section now saves the hydrate-and-seal routine, gentle exfoliation limits, and SPF/gloss payoff stack.",
            goals: goals,
            observedSignals: signals,
            actions: goals.flatMap(\.actions),
            personalisedTips: personalisedTips,
            snapshotChips: uniqueStrings(chips(from: signals) + ["Fastest win: gloss/occlusion", "Main driver: barrier health", "Protect: SPF balm", "Cadence: AM + PM"]),
            avoid: [
                "Avoid aggressive exfoliation, especially on cracked or irritated lips.",
                "Avoid lip-licking because it increases dryness and can make lips look smaller.",
                "Do not infer filler-style changes from a scan that only reports visual proportion."
            ],
            symbol: "mouth.fill",
            accent: .sky
        )
    }

    private func sideProfileGlowUpCard() -> GlowupRoutineSection {
        let signals = signals(
            for: .side,
            matching: ["side_profile"],
            fallbackLabels: ["Side profile score", "Potential score"]
        )

        return buildSideProfileSection(
            signals: signals,
            snapshotChips: chips(from: signals),
            personalisedTips: personalisedTips(for: .side, signals: signals, fallback: "Keep side-profile comparisons strict: same lens height, same distance, same relaxed jaw.")
        )
    }

    private func buildSideProfileSection(
        signals: [GlowupScanSignal],
        snapshotChips: [String],
        personalisedTips: [String]
    ) -> GlowupRoutineSection {
        let resolvedTips = uniqueStrings(personalisedTips + [
            "Maintain clean borders: neckline tidy and consistent lighting for definition."
        ])
        .prefixArray(3)

        let cameraActions = [
            "Use raised top-front light, ideally window light slightly above eye line.",
            "Try a 3/4 angle with a 10-15 degree turn to reduce flatness.",
            "Keep the camera slightly above eye line rather than low angle."
        ]
        let postureActions = [
            "Use a long neck and small chin tuck for a cleaner jaw edge.",
            "Practice tall neck posture and relaxed jaw position before photos.",
            "Keep the jaw relaxed; do not clench or force a forward position for the scan."
        ]
        let groomingActions = [
            "Keep the neckline crisp: 1-2 fingers above the Adam's apple and trim every 5-7 days.",
            "Keep collar, hair, and beard edges from hiding the neck and chin line.",
            "Use clean sideburn and neckline edges if facial hair is part of the profile frame."
        ]

        return GlowupRoutineSection(
            key: .side,
            title: "Side Profile (Non-Surgical)",
            goal: "Make the profile read stronger through lighting, camera technique, neck posture, and clean grooming edges.",
            summary: "This side-profile section turns the scan into camera, posture, and framing actions that can change the visual read fast.",
            goals: [
                GlowupGoalSubSection(
                    title: "Camera cheat codes",
                    goal: "Keep every side-profile check comparable so the routine responds to the scan, not camera drift.",
                    actions: cameraActions,
                    personalisedTips: Array(resolvedTips.prefix(1))
                ),
                GlowupGoalSubSection(
                    title: "Posture reset",
                    goal: "Use relaxed alignment cues that improve the visual read without making structural claims.",
                    actions: postureActions,
                    personalisedTips: signals.first.map { ["Watch the returned \($0.label.lowercased()) signal when comparing side photos."] } ?? []
                ),
                GlowupGoalSubSection(
                    title: "Profile framing",
                    goal: "Keep hair, collar, and grooming edges from obscuring the side-profile lines.",
                    actions: groomingActions,
                    personalisedTips: Array(resolvedTips.dropFirst().prefix(2))
                )
            ],
            observedSignals: signals,
            actions: cameraActions + postureActions + groomingActions,
            personalisedTips: resolvedTips,
            snapshotChips: uniqueStrings(snapshotChips + ["Fastest win: posture + lighting", "Today: 2 min setup"]),
            avoid: [
                "Avoid judging progress from a single low-angle side photo.",
                "Avoid ultra-low camera angles when checking profile progress.",
                "Do not treat posture cues as a medical or orthodontic fix."
            ],
            symbol: "person.crop.rectangle.stack.fill",
            accent: .mint
        )
    }

    private func skinCareRecommendations(from routine: GeneratedSkincareRoutine) -> GlowupRoutineSection {
        return buildSkinSection(
            weeklyTreatments: routine.weekly,
            warnings: routine.warnings
        )
    }

    private static func displayAction(for step: SkincareRoutineStep) -> String {
        let frequencyPrefix = step.frequency.map { "\($0): " } ?? ""
        let ingredients = step.ingredientSummary.map { " - \($0)" } ?? ""
        return "\(frequencyPrefix)\(step.step)\(ingredients) - \(step.reason)"
    }

    private func buildSkinSection(
        weeklyTreatments: [SkincareRoutineStep],
        warnings: [String]
    ) -> GlowupRoutineSection {
        let goals = weeklyTreatments.map { treatment in
            GlowupGoalSubSection(
                title: treatment.step,
                goal: [treatment.frequency?.trimmedNonEmpty, treatment.ingredientSummary?.trimmedNonEmpty]
                    .compactMap { $0 }
                    .joined(separator: " · "),
                actions: [treatment.reason],
                personalisedTips: []
            )
        }

        return GlowupRoutineSection(
            key: .skin,
            title: "Weekly Skin Care",
            goal: "Use only the matched weekly treatments. Keep retinoids, acids, clay, and recovery nights separated.",
            summary: "Weekly treatments now follow the active, acne, and compatibility rules from the treatment table.",
            goals: goals,
            observedSignals: [],
            actions: weeklyTreatments.map(Self.displayAction(for:)),
            personalisedTips: [],
            snapshotChips: [],
            avoid: [
                "Avoid retinol with strong AHA or BHA on the same night.",
                "Avoid stacking multiple exfoliants.",
                "Avoid daily clay masks.",
                "Avoid high-strength acids when face redness is active.",
                "If irritation happens, reduce frequency first.",
                "See a clinician for painful, severe, or persistent skin concerns."
            ] + warnings,
            symbol: "drop.fill",
            accent: .mint
        )
    }

    private func generalRecommendations() -> GlowupRoutineSection {
        let signals = signals(
            for: .general,
            matching: ["scores", "landmark_scores", "colouring"],
            fallbackLabels: ["Overall score", "Potential score"]
        )
        let personalisedTips = self.personalisedTips(for: .general, signals: signals, fallback: "Use the scan as a directional read, not a verdict. Adjust one variable at a time.")
        let photoActions = [
            "Take the next comparison photo with the same lighting, distance, lens height, and expression.",
            "Save one front and one side reference so future scans are judged against consistent evidence.",
            "Ask the AI advisor to explain any scan field before making a bigger change."
        ]
        let movementActions = [
            "Do 30 minutes of easy cardio 3-5 times per week or use a step goal that fits your current baseline.",
            "Add short mobility sessions for shoulders, neck, and upper back so posture reads cleaner.",
            "Keep the routine repeatable; consistency matters more than a single intense day."
        ]
        let nutritionActions = [
            "Build meals around protein, fruit or vegetables, training carbs, and healthy fats.",
            "Keep water and salt intake consistent so puffiness changes are easier to interpret.",
            "Plan treats instead of letting random snacks drive day-to-day energy and skin changes."
        ]
        let sleepActions = [
            "Aim for a stable sleep and wake time that supports skin, mood, and training recovery.",
            "Dim screens before bed when possible and get daylight soon after waking.",
            "Track whether poor sleep affects the next scan before changing multiple routine variables."
        ]
        let goals = [
            GlowupGoalSubSection(
                title: "Scan review",
                goal: "Make every scan comparable so the routine can update from real changes.",
                actions: photoActions,
                personalisedTips: Array(personalisedTips.prefix(1))
            ),
            GlowupGoalSubSection(
                title: "Cardio & daily movement",
                goal: "Improve fitness, posture, energy, and overall presentation through consistency.",
                actions: movementActions,
                personalisedTips: []
            ),
            GlowupGoalSubSection(
                title: "Protein, hydration & low-bloat habits",
                goal: "Support recovery and a fresher look while keeping day-to-day variables stable.",
                actions: nutritionActions,
                personalisedTips: signals.first.map { ["Watch how the \($0.label.lowercased()) signal responds after two consistent weeks."] } ?? []
            ),
            GlowupGoalSubSection(
                title: "Sleep & recovery",
                goal: "Support skin, mood, training recovery, and day-to-day performance.",
                actions: sleepActions,
                personalisedTips: Array(personalisedTips.dropFirst().prefix(2))
            )
        ]

        return GlowupRoutineSection(
            key: .general,
            title: "General",
            goal: "Turn the scan into a repeatable weekly loop: one grooming move, one recovery move, one honest check-in.",
            summary: "The routine stays tied to the scan without overreaching beyond what the JSON actually contains.",
            goals: goals,
            observedSignals: signals,
            actions: goals.flatMap(\.actions),
            personalisedTips: personalisedTips,
            snapshotChips: chips(from: signals),
            avoid: [
                "Avoid chasing every section at once.",
                "Do not treat appearance scoring as medical diagnosis or permanent identity."
            ],
            symbol: "sparkles.rectangle.stack.fill",
            accent: .dawn
        )
    }

    /// Section signals come from the classified findings first, so chips show the
    /// backend's real labels (e.g. "Brow tilt: negative"); raw fields are a fallback.
    private func signals(for section: GlowupSectionKey, matching keywords: [String], fallbackLabels: [String]) -> [GlowupScanSignal] {
        let fromFindings = findings
            .filter { $0.section == section }
            .map { GlowupScanSignal(id: $0.path, label: $0.feature, value: $0.value, detail: $0.insight) }
        let deduplicatedFindings = deduplicated(fromFindings)
        if !deduplicatedFindings.isEmpty {
            return Array(deduplicatedFindings.prefix(4))
        }
        return signals(matching: keywords, fallbackLabels: fallbackLabels)
    }

    /// Actions tied to what this scan actually returned for the section.
    private func findingTips(for section: GlowupSectionKey) -> [String] {
        findings
            .filter { $0.section == section && $0.kind == .improve }
            .compactMap { finding in
                finding.tipText.map { "\(finding.feature) (\(finding.value)): \($0)" }
            }
    }

    private func personalisedTips(for section: GlowupSectionKey, signals: [GlowupScanSignal], fallback: String) -> [String] {
        let tips = uniqueStrings(findingTips(for: section))
        return tips.isEmpty ? self.tips(from: signals, fallback: fallback) : tips.prefixArray(3)
    }

    private func signals(matching keywords: [String], fallbackLabels: [String]) -> [GlowupScanSignal] {
        let matched = flattenedSignals()
            .filter { signal in
                let searchable = "\(signal.id) \(signal.label)".lowercased()
                return keywords.contains(where: { searchable.contains($0) })
            }

        let deduped = deduplicated(matched)
        if !deduped.isEmpty {
            return Array(deduped.prefix(4))
        }

        return fallbackSignals(labels: fallbackLabels)
    }

    private func flattenedSignals() -> [GlowupScanSignal] {
        var values: [String: ScanJSONValue] = scanResult.payload.raw
        values["front_profile"] = .object(scanResult.payload.frontProfile)
        values["side_profile"] = .object(scanResult.payload.sideProfile)
        values["scores"] = .object(scanResult.payload.scores.asObject)

        return flatten(values).compactMap { key, value in
            guard !Self.isExcludedSignal(key),
                  !value.isScanPlaceholder,
                  let display = value.displayString?.trimmedNonEmpty
            else {
                return nil
            }

            let object = value.objectValue
            let detail = object?["description"]?.stringValue
                ?? object?["why"]?.stringValue
                ?? object?["notes"]?.stringValue
            return GlowupScanSignal(
                id: key,
                label: PersistedScanRecord.normalizedLabel(for: key.components(separatedBy: ".").last ?? key),
                value: display,
                detail: detail?.trimmedNonEmpty
            )
        }
    }

    /// Fields that look like signals but aren't usable ones: raw ratios and RGB samples,
    /// landmark distances, account metadata, and `chin_projection`, which the backend
    /// currently computes as ~0 for every scan.
    private static func isExcludedSignal(_ key: String) -> Bool {
        let lowered = key.lowercased()
        if lowered.hasPrefix("ratios.") || lowered.hasPrefix("colouring.samples") || lowered == "email" {
            return true
        }
        let leaf = lowered.components(separatedBy: ".").last ?? lowered
        return ["chin_projection", "jaw_width", "bigonial_width", "jaw_to_bigonial_ratio", "nose_symmetry_score"].contains(leaf)
    }

    private func fallbackSignals(labels: [String]) -> [GlowupScanSignal] {
        labels.compactMap { label in
            switch label {
            case "Overall score":
                return GlowupScanSignal(
                    id: "score.overall",
                    label: label,
                    value: ScanJSONValue.formatted(number: scanResult.overallScore.rounded()),
                    detail: "Used because the scan did not include a more specific field for this section."
                )
            case "Potential score":
                return GlowupScanSignal(
                    id: "score.potential",
                    label: label,
                    value: ScanJSONValue.formatted(number: scanResult.potentialScore.rounded()),
                    detail: "Used as a broad upside signal when the section field is missing."
                )
            case "Eye score":
                return scoreSignal(id: "score.eyes", label: label, value: scanResult.payload.scores.eyes)
            case "Jaw score":
                return scoreSignal(id: "score.jaw", label: label, value: scanResult.payload.scores.jaw)
            case "Side profile score":
                return scoreSignal(id: "score.side", label: label, value: scanResult.payload.scores.side)
            case "Skin score":
                return scoreSignal(id: "score.skin", label: label, value: scanResult.payload.scores.skin)
            default:
                return GlowupScanSignal(
                    id: "fallback.\(label.lowercased().replacingOccurrences(of: " ", with: "-"))",
                    label: label,
                    value: "Unavailable in this scan",
                    detail: "No dedicated scan JSON field was returned for this section."
                )
            }
        }
    }

    private func scoreSignal(id: String, label: String, value: Double?) -> GlowupScanSignal {
        GlowupScanSignal(
            id: id,
            label: label,
            value: value.map { ScanJSONValue.formatted(number: $0.rounded()) } ?? "Unavailable in this scan",
            detail: value == nil ? "No dedicated score was returned for this section." : nil
        )
    }

    private func flatten(_ values: [String: ScanJSONValue], prefix: String = "") -> [(key: String, value: ScanJSONValue)] {
        values.flatMap { key, value in
            let composedKey = prefix.isEmpty ? key : "\(prefix).\(key)"

            if let object = value.objectValue {
                return flatten(object, prefix: composedKey)
            }

            return [(key: composedKey, value: value)]
        }
    }

    private func deduplicated(_ signals: [GlowupScanSignal]) -> [GlowupScanSignal] {
        var seen = Set<String>()
        var unique: [GlowupScanSignal] = []

        for signal in signals {
            let identity = "\(signal.label.lowercased())|\(signal.value.lowercased())"
            guard seen.insert(identity).inserted else {
                continue
            }
            unique.append(signal)
        }

        return unique
    }

    private func tips(from signals: [GlowupScanSignal], fallback: String) -> [String] {
        let detailed = signals.compactMap { signal -> String? in
            guard let detail = signal.detail?.trimmedNonEmpty else {
                return nil
            }

            return "\(signal.label): \(detail)"
        }

        if detailed.isEmpty {
            return [fallback]
        }

        return Array(detailed.prefix(3))
    }

    private func chips(from signals: [GlowupScanSignal]) -> [String] {
        let chips = signals.map { "\($0.label): \($0.value)" }
        return chips.isEmpty ? ["Scan signal unavailable"] : Array(chips.prefix(4))
    }

    private func uniqueStrings(_ values: [String]) -> [String] {
        var seen = Set<String>()
        return values.compactMap { value in
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else {
                return nil
            }

            guard seen.insert(trimmed.lowercased()).inserted else {
                return nil
            }

            return trimmed
        }
    }
}

private struct SkincareRoutineEngine {
    static let notAnalysed = "Not analysed"

    let scanResult: PersistedScanRecord

    func build() -> GeneratedSkincareRoutine {
        let acneLevel = resolvedAcneLevel()
        let features = resolvedSkinFeatures()
        let difficulty = difficulty(for: acneLevel, features: features)

        var am = baseAM(for: difficulty)
        var pm = basePM(for: difficulty)
        var weekly = baseWeekly(for: difficulty)
        var warnings = baseWarnings(for: acneLevel)

        applyAcneRules(
            acneLevel,
            difficulty: difficulty,
            am: &am,
            pm: &pm,
            weekly: &weekly,
            warnings: &warnings
        )

        for feature in features {
            applyFeatureRule(
                feature,
                am: &am,
                pm: &pm,
                weekly: &weekly,
                warnings: &warnings
            )
        }

        applyCompatibilityRules(
            features: features,
            pm: &pm,
            weekly: &weekly,
            warnings: &warnings
        )

        return GeneratedSkincareRoutine(
            difficulty: difficulty,
            acneLevel: acneLevel,
            skinFeatures: features,
            am: uniqueSteps(am, maxCount: difficulty == .simple ? 5 : 7),
            pm: uniqueSteps(pm, maxCount: difficulty == .simple ? 5 : 7),
            weekly: uniqueSteps(weekly, maxCount: difficulty == .simple ? 5 : 10),
            warnings: uniqueStrings(warnings).prefixArray(8)
        )
    }

    private func resolvedAcneLevel() -> String {
        let candidates = [
            value(at: ["Acne_level"]),
            value(at: ["acne_level"]),
            value(at: ["acneLevel"]),
            value(at: ["front_profile", "skin", "acne_level"]),
            value(at: ["frontProfile", "skin", "acne_level"])
        ]

        // The face scan has no acne field; only a separate skin analysis adds one.
        // Without it, don't claim the skin is clear.
        return candidates.compactMap(\.?.trimmedNonEmpty).first ?? Self.notAnalysed
    }

    private func resolvedSkinFeatures() -> [String] {
        let arrays = [
            arrayValues(at: ["Skin_features"]),
            arrayValues(at: ["skin_features"]),
            arrayValues(at: ["skinFeatures"]),
            arrayValues(at: ["front_profile", "skin", "features"]),
            arrayValues(at: ["frontProfile", "skin", "features"])
        ]

        let values = arrays.flatMap { $0 }
        return uniqueStrings(values.map(Self.normalizedFeature)).prefixArray(8)
    }

    private func difficulty(for acneLevel: String, features: [String]) -> SkincareRoutineDifficulty {
        let acne = acneLevel.lowercased()

        if acne.contains("severe") || features.count >= 5 {
            return .advanced
        }

        if acne.contains("moderate") || features.count >= 3 || features.contains(where: advancedFeature) {
            return .medium
        }

        return .simple
    }

    private func advancedFeature(_ feature: String) -> Bool {
        ["DARK SPOTS ON FACE", "ROUGH TEXTURE ON FACE", "FOREHEAD WRINKLES", "UNDER-EYE WRINKLES", "DARK CIRCLES ON FACE"]
            .contains(feature)
    }

    private func baseAM(for difficulty: SkincareRoutineDifficulty) -> [SkincareRoutineStep] {
        switch difficulty {
        case .simple:
            [
                step("Gentle cleanser", "Keeps the routine low-friction while removing sweat and oil."),
                step("Moisturiser", "Supports the skin barrier before SPF."),
                step("SPF 30-50", "Protects tone, redness, acne marks, and wrinkle-prone areas.")
            ]
        case .medium:
            [
                step("Gentle cleanser", "Starts the routine without stripping the barrier."),
                step("Hydrating or antioxidant serum", "Adds baseline glow and support before targeted treatment."),
                step("Feature-specific treatment", "Targets the scan-returned skin features."),
                step("Moisturiser", "Locks hydration in and reduces irritation risk."),
                step("SPF 30-50", "Prevents darkening, redness, and early texture changes.")
            ]
        case .advanced:
            [
                step("Gentle cleanser", "Prepares skin without over-cleansing."),
                step("Toner or essence", "Optional hydration layer before actives.", frequency: "Optional"),
                step("Antioxidant or hydration serum", "Supports brightness and barrier function."),
                step("Targeted active", "Addresses the highest-priority skin features."),
                step("Moisturiser", "Buffers actives and keeps the barrier steady."),
                step("SPF 50", "Mandatory when using brighteners, acids, or retinoids.")
            ]
        }
    }

    private func basePM(for difficulty: SkincareRoutineDifficulty) -> [SkincareRoutineStep] {
        switch difficulty {
        case .simple:
            [
                step("Gentle cleanser", "Removes SPF, sweat, and daily buildup."),
                step("Treatment", "Keeps one focused active in the routine."),
                step("Moisturiser", "Repairs the barrier overnight.")
            ]
        case .medium:
            [
                step("Cleanser", "Clears SPF and oil before actives."),
                step("Active treatment", "Targets acne, texture, redness, or aging signals."),
                step("Recovery hydration layer", "Reduces dryness from actives."),
                step("Moisturiser", "Locks in recovery and lowers irritation risk.")
            ]
        case .advanced:
            [
                step("Double cleanse", "Useful when wearing SPF, sweat, or heavier products.", frequency: "Optional"),
                step("Exfoliant or retinoid schedule", "Improves texture while keeping active nights separated."),
                step("Repair serum", "Adds barrier support after active treatment."),
                step("Moisturiser", "Keeps skin comfortable overnight."),
                step("Occlusive or barrier balm", "Use only when skin feels dry, tight, or irritated.", frequency: "As needed")
            ]
        }
    }

    private func baseWeekly(for difficulty: SkincareRoutineDifficulty) -> [SkincareRoutineStep] {
        guard difficulty == .advanced else {
            return []
        }

        return [
            step(
                "Peel Treatment",
                "Advanced users only; avoid if the barrier is sensitive or damaged.",
                frequency: "1-2x/month",
                ingredients: ["AHA", "BHA", "PHA"]
            )
        ]
    }

    private func applyAcneRules(
        _ acneLevel: String,
        difficulty: SkincareRoutineDifficulty,
        am: inout [SkincareRoutineStep],
        pm: inout [SkincareRoutineStep],
        weekly: inout [SkincareRoutineStep],
        warnings: inout [String]
    ) {
        let acne = acneLevel.lowercased()

        if acne.contains("minor") || acne.contains("breakout") {
            am.append(step("Niacinamide", "Helps control visible oil and congestion."))
            pm.append(step("Salicylic acid or benzoyl peroxide spot treatment", "Targets clogged pores and active breakouts.", frequency: "2-4 nights/week"))
            weekly.append(activeTreatment("BHA", "2-3x/week", ["Salicylic Acid (BHA)"], "Minor breakout pore support."))
            weekly.append(activeTreatment("Retinol", "2-3x/week", ["Retinol", "Retinal"], "Minor breakout turnover support."))
            weekly.append(activeTreatment("Clay Mask", "1x/week", ["Bentonite", "Kaolin"], "Minor breakout oil control."))
        } else if acne.contains("moderate") {
            am.append(step("Acne cleanser", "Helps reduce congestion without adding extra leave-on actives."))
            am.append(step("Niacinamide", "Supports oil control and redness from blemishes."))
            pm.append(step("Adapalene or retinoid", "Supports acne, clogged pores, and texture.", frequency: "2-3 nights/week"))
            weekly.append(activeTreatment("BHA", "3-4x/week", ["Salicylic Acid (BHA)"], "Moderate acne pore exfoliation."))
            weekly.append(activeTreatment("Retinoid", "3-5x/week", ["Retinoid", "Adapalene"], "Moderate acne turnover support."))
            weekly.append(activeTreatment("Recovery Night", "1-2x/week", ["Centella", "Panthenol", "Ceramides"], "Moderate acne recovery support."))
            warnings.append("Avoid heavy oils and over-exfoliation while acne is active.")
        } else if acne.contains("severe") {
            am.append(step("Barrier serum", "Protects irritated skin while acne is active."))
            pm.append(step("Prescription or clinician-guided acne active", "Severe acne usually needs medical-grade management."))
            weekly.append(activeTreatment("Prescription Retinoid", "Per dermatologist", ["Prescription retinoid"], "Use only as directed by a dermatologist."))
            weekly.append(activeTreatment("Barrier Recovery", "2-4x/week", ["Centella", "Panthenol", "Ceramides"], "Prioritise recovery over extra treatments."))
            weekly.append(activeTreatment("Minimal Exfoliation", "Low frequency", ["PHA"], "Keep exfoliation minimal while acne is severe."))
            warnings.append("Consider a dermatologist for severe, painful, scarring, or persistent acne.")
            warnings.append("Do not stack strong acne actives without clinician guidance.")
        } else if acneLevel == Self.notAnalysed {
            let skinScore = scanResult.payload.result.scores.skin.map { "\(Int($0.rounded()))/100" }
            let context = skinScore.map { "Your face scan rated skin quality \($0), but it doesn't measure acne or texture." }
                ?? "Your face scan doesn't measure acne or texture."
            am.append(step("Hydrating serum", "Low-irritation hydration that suits any skin type. \(context)"))
            pm.append(step("Hydrating treatment", "Keeps the barrier steady without guessing at actives."))
            weekly.append(activeTreatment("Hydration Mask", "1x/week", ["Ceramides", "Hyaluronic Acid"], "Low-risk barrier support until a skin analysis identifies specific concerns."))
            warnings.append("Run a skin analysis before adding retinoids or acids. This face scan only returns an overall skin score.")
        } else {
            am.append(step("Hydrating serum", "Maintains clear skin and helps prevent dullness."))
            pm.append(step("Hydrating treatment", "Keeps the barrier steady while maintaining clear skin."))
            weekly.append(activeTreatment("Retinol", "2-3x/week", ["Retinol", "Retinal"], "Clear skin maintenance and texture support."))
            weekly.append(activeTreatment("AHA", "1x/week", ["Glycolic Acid", "Lactic Acid"], "Clear skin surface smoothing."))
            weekly.append(activeTreatment("Hydration Mask", "1-2x/week", ["Ceramides", "Hyaluronic Acid"], "Clear skin hydration support."))
        }
    }

    private func applyFeatureRule(
        _ feature: String,
        am: inout [SkincareRoutineStep],
        pm: inout [SkincareRoutineStep],
        weekly: inout [SkincareRoutineStep],
        warnings: inout [String]
    ) {
        switch feature {
        case "OILY SKIN":
            am.append(step("Foaming cleanser", "Helps reduce excess oil without adding heaviness."))
            am.append(step("Niacinamide", "Helps oil control and pore appearance."))
            pm.append(step("Lightweight gel moisturiser", "Hydrates without a heavy finish."))
            weekly.append(weeklyTreatment(for: feature))
            warnings.append("Avoid heavy creams if they make oiliness or congestion worse.")
        case "DRY SKIN":
            am.append(step("Hydrating cleanser", "Cleanses without stripping already dry skin."))
            am.append(step("Hyaluronic acid", "Pulls water into the routine before moisturiser."))
            pm.append(step("Ceramide moisturiser", "Supports barrier repair overnight."))
            weekly.append(weeklyTreatment(for: feature))
            warnings.append("Reduce salicylic acid and exfoliation frequency if dryness appears.")
        case "FACE REDNESS":
            am.append(step("Centella, panthenol, or niacinamide", "Calms visible redness and supports the barrier."))
            pm.append(step("Barrier repair cream", "Reduces reactivity overnight."))
            weekly.append(weeklyTreatment(for: feature))
            warnings.append("Avoid harsh acids, strong scrubs, and aggressive exfoliation while redness is present.")
        case "DARK SPOTS ON FACE":
            am.append(step("Vitamin C", "Supports brightness and dark-spot prevention."))
            am.append(step("SPF 50", "Dark spots worsen without strict daily sunscreen."))
            pm.append(step("Azelaic acid or retinoid rotation", "Supports tone and texture without stacking actives.", frequency: "Alternate nights"))
            weekly.append(weeklyTreatment(for: feature))
        case "DULL SKIN":
            am.append(step("Vitamin C", "Adds brightness and antioxidant support."))
            pm.append(step("Mild exfoliant", "Helps remove dull surface buildup.", frequency: "1-2 nights/week"))
            weekly.append(weeklyTreatment(for: feature))
        case "LARGE PORES ON FACE":
            am.append(step("Niacinamide", "Improves the look of pores and oil balance."))
            pm.append(step("Salicylic acid", "Targets oil inside pores.", frequency: "2-3 nights/week"))
            weekly.append(weeklyTreatment(for: feature))
        case "BLACKHEADS":
            pm.append(step("Salicylic acid", "Targets blackhead-prone clogged pores.", frequency: "2-4 nights/week"))
            weekly.append(weeklyTreatment(for: feature))
        case "SEBACEOUS FILAMENTS":
            pm.append(step("Oil cleanse", "Helps dissolve sunscreen and oil buildup."))
            pm.append(step("Salicylic acid", "Targets filament visibility.", frequency: "2-3 nights/week"))
            weekly.append(weeklyTreatment(for: feature))
        case "ROUGH TEXTURE ON FACE":
            pm.append(step("Lactic acid or retinoid", "Improves uneven texture over time.", frequency: "2-3 nights/week"))
            weekly.append(weeklyTreatment(for: feature))
        case "FOREHEAD WRINKLES":
            am.append(step("Peptide or antioxidant serum", "Supports wrinkle-prone areas under SPF."))
            pm.append(step("Retinoid", "Best long-term active for forehead lines.", frequency: "2-3 nights/week"))
            weekly.append(weeklyTreatment(for: feature))
        case "UNDER-EYE WRINKLES":
            am.append(step("Eye cream", "Adds comfort and hydration around the under-eye area."))
            pm.append(step("Low-strength retinol eye product", "Targets fine lines with lower irritation risk.", frequency: "2 nights/week"))
            weekly.append(weeklyTreatment(for: feature))
        case "EYE BAGS":
            am.append(step("Caffeine eye serum", "Helps morning puffiness look tighter."))
            pm.append(step("Cooling eye treatment", "Supports under-eye recovery."))
            weekly.append(weeklyTreatment(for: feature))
        case "DARK CIRCLES ON FACE":
            am.append(step("Vitamin C eye treatment", "Supports brightness around the eye area."))
            pm.append(step("Retinol eye cream", "Supports long-term under-eye texture.", frequency: "2 nights/week"))
            weekly.append(weeklyTreatment(for: feature))
        case "RAZOR BUMPS":
            am.append(step("Gentle cleanser", "Keeps shaved areas clean without extra irritation."))
            pm.append(step("Salicylic or glycolic acid", "Helps reduce bumps and trapped hairs.", frequency: "2-3 nights/week"))
            weekly.append(weeklyTreatment(for: feature))
            warnings.append("Shave with the grain and reduce pressure when razor bumps are active.")
        default:
            break
        }
    }

    private func applyCompatibilityRules(
        features: [String],
        pm: inout [SkincareRoutineStep],
        weekly: inout [SkincareRoutineStep],
        warnings: inout [String]
    ) {
        warnings.append("Do not use retinol and strong AHA on the same night.")
        warnings.append("Do not use retinol and strong BHA on the same night.")
        warnings.append("Avoid stacking multiple exfoliants.")
        warnings.append("Avoid daily clay masks.")

        if features.contains("DRY SKIN") {
            pm = pm.map { step in
                guard containsAny(step.step, ["Salicylic", "acid", "exfoliant", "glycolic", "lactic"]) else {
                    return step
                }

                return SkincareRoutineStep(
                    step: step.step,
                    reason: "\(step.reason) Keep frequency low because dry skin was detected.",
                    frequency: step.frequency ?? "1-2 nights/week"
                )
            }
        }

        if features.contains("FACE REDNESS") {
            pm = pm.map { step in
                guard containsAny(step.step, ["Retinoid", "retinol", "retinal", "Adapalene"]) else {
                    return step
                }

                return SkincareRoutineStep(
                    step: step.step,
                    reason: "\(step.reason) Buffer with moisturiser because redness was detected.",
                    frequency: step.frequency ?? "1-2 nights/week"
                )
            }
        }

        if features.contains("DRY SKIN") || features.contains("FACE REDNESS") {
            if features.contains("DRY SKIN") {
                weekly.removeAll { containsAny($0.step, ["Clay mask", "BHA + Clay", "BHA / Clay"]) }
            }

            if features.contains("FACE REDNESS") {
                weekly.removeAll { containsAny($0.step, ["Peel Treatment"]) }
            }

            weekly.append(activeTreatment("Barrier Recovery Night", "1-3x/week", ["Centella", "Panthenol", "Ceramides"], "Reduce irritation and let the barrier settle."))
        }
    }

    private func value(at path: [String]) -> String? {
        value(in: scanResult.payload.raw, path: path)?.stringValue
    }

    private func arrayValues(at path: [String]) -> [String] {
        guard let value = value(in: scanResult.payload.raw, path: path) else {
            return []
        }

        if let array = value.arrayValue {
            return array.compactMap(\.stringValue)
        }

        return value.stringValue.map { [$0] } ?? []
    }

    private func value(in object: [String: ScanJSONValue], path: [String]) -> ScanJSONValue? {
        guard let first = path.first else {
            return nil
        }

        guard let value = object[first] ?? object.first(where: { $0.key.caseInsensitiveCompare(first) == .orderedSame })?.value else {
            return nil
        }

        guard path.count > 1 else {
            return value
        }

        guard let nested = value.objectValue else {
            return nil
        }

        return self.value(in: nested, path: Array(path.dropFirst()))
    }

    private func step(
        _ step: String,
        _ reason: String,
        frequency: String? = nil,
        ingredients: [String] = []
    ) -> SkincareRoutineStep {
        SkincareRoutineStep(step: step, reason: reason, frequency: frequency, ingredients: ingredients)
    }

    private func activeTreatment(
        _ treatment: String,
        _ frequency: String,
        _ ingredients: [String],
        _ note: String
    ) -> SkincareRoutineStep {
        step(treatment, note, frequency: frequency, ingredients: ingredients)
    }

    private func weeklyTreatment(for feature: String) -> SkincareRoutineStep {
        switch feature {
        case "FOREHEAD WRINKLES":
            activeTreatment("Retinol Night", "2-5x/week", ["Retinol", "Retinal", "Peptides"], "Anti-ageing / collagen support.")
        case "UNDER-EYE WRINKLES":
            activeTreatment("Eye Retinol Treatment", "2-3x/week", ["Retinol eye cream", "Peptides"], "Use lower strength.")
        case "DULL SKIN":
            activeTreatment("AHA Exfoliation", "1-2x/week", ["Glycolic Acid", "Lactic Acid"], "Brightens + smoother skin.")
        case "ROUGH TEXTURE ON FACE":
            activeTreatment("Chemical Exfoliation", "1-3x/week", ["AHA", "PHA", "Retinoids"], "Texture improvement.")
        case "BLACKHEADS":
            activeTreatment("BHA Treatment", "2-4x/week", ["Salicylic Acid (BHA)"], "Deep pore cleaning.")
        case "SEBACEOUS FILAMENTS":
            activeTreatment("BHA + Clay Mask", "1-3x/week", ["Salicylic Acid", "Kaolin Clay"], "Oil + pore control.")
        case "LARGE PORES ON FACE":
            activeTreatment("BHA / Clay Mask", "1-2x/week", ["Salicylic Acid", "Niacinamide"], "Appearance reduction.")
        case "OILY SKIN":
            activeTreatment("Clay Mask", "1-2x/week", ["Bentonite", "Kaolin"], "Oil absorption.")
        case "DRY SKIN":
            activeTreatment("Hydration Mask", "1-3x/week", ["Ceramides", "Hyaluronic Acid"], "Barrier repair.")
        case "FACE REDNESS":
            activeTreatment("Barrier Recovery Night", "1-3x/week", ["Centella", "Panthenol", "Ceramides"], "Reduce irritation.")
        case "DARK SPOTS ON FACE":
            activeTreatment("Brightening Treatment Night", "2-4x/week", ["Azelaic Acid", "Retinol", "Tranexamic Acid"], "Pigmentation support.")
        case "RAZOR BUMPS":
            activeTreatment("Gentle Acid Exfoliation", "1-2x/week", ["Glycolic Acid", "Salicylic Acid"], "Ingrown prevention.")
        case "EYE BAGS":
            activeTreatment("Cooling Eye Treatment", "2-4x/week", ["Caffeine", "Cooling masks"], "Temporary improvement.")
        case "DARK CIRCLES ON FACE":
            activeTreatment("Eye Brightening Treatment", "2-4x/week", ["Vitamin C", "Retinol"], "Pigment support.")
        default:
            activeTreatment("Barrier Recovery Night", "1-3x/week", ["Centella", "Panthenol", "Ceramides"], "Recovery support.")
        }
    }

    private func uniqueSteps(_ steps: [SkincareRoutineStep], maxCount: Int) -> [SkincareRoutineStep] {
        var seen = Set<String>()
        return steps.compactMap { step in
            let identity = step.step.lowercased()
            guard seen.insert(identity).inserted else {
                return nil
            }

            return step
        }
        .prefixArray(maxCount)
    }

    private func uniqueStrings(_ values: [String]) -> [String] {
        var seen = Set<String>()
        return values.compactMap { value in
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, seen.insert(trimmed.lowercased()).inserted else {
                return nil
            }

            return trimmed
        }
    }

    private func baseWarnings(for acneLevel: String) -> [String] {
        acneLevel.lowercased().contains("severe") ? ["Severe acne should be reviewed by a dermatologist."] : []
    }

    private func containsAny(_ value: String, _ needles: [String]) -> Bool {
        let lower = value.lowercased()
        return needles.contains { lower.contains($0.lowercased()) }
    }

    private static func normalizedFeature(_ feature: String) -> String {
        feature
            .replacingOccurrences(of: "_", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .uppercased()
    }
}

private extension String {
    var trimmedNonEmpty: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

private extension Array {
    func prefixArray(_ maxLength: Int) -> [Element] {
        Array(prefix(maxLength))
    }
}

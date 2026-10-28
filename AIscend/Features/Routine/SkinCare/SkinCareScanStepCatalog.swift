//
//  SkinCareScanStepCatalog.swift
//  AIscend
//
//  Turns the skin-scan step names the routine generator produces ("Gentle cleanser",
//  "BHA - 2-3x/week - Salicylic Acid (BHA) - Minor breakout pore support") into
//  verb-led actions that pass `RoutineActionValidator`.
//

import Foundation

enum SkinCareScanStepCatalog {
    /// The action for one generated step, or nil for cautions ("Avoid harsh scrubs") and
    /// optional extras, which aren't something to tick off.
    static func action(for step: String, frequency: ScanRoutineTaskFrequency) -> GlowupAction? {
        let normalized = normalize(step)
        guard !normalized.isEmpty,
              !normalized.hasPrefix("avoid"),
              !normalized.hasPrefix("optional"),
              !normalized.contains("routine")
        else { return nil }

        if step.contains(" - ") {
            return treatment(from: step)
        }
        if normalized.contains("cleanser") {
            return cleanse
        }
        if normalized.contains("shave") {
            return shavePrep
        }
        if normalized.contains("spf") || normalized.contains("sunscreen") {
            return sunscreen
        }
        if normalized.contains("moisturiser") || normalized.contains("moisturizer") {
            return moisturise(variant: step, frequency: frequency)
        }
        return nil
    }

    /// Why a skin task exists, from the scan values that triggered it.
    static func basis(triggerValue: String) -> String {
        let trimmed = triggerValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return "Your Skin Labs scan suggested this step for your skin."
        }
        return "Your Skin Labs scan picked up \(trimmed.lowercased())."
    }

    // MARK: Daily steps

    private static let cleanse = GlowupAction(
        "Wash your face with a gentle cleanser",
        how: "Massage a pea-sized amount over damp skin for 30–60 seconds, rinse with lukewarm water and pat dry. Skip scrubs and hot water.",
        done: "Face cleansed, rinsed and patted dry",
        benefit: "Clears oil, sweat and sunscreen so the next steps sit on clean skin. It won't change skin type on its own."
    )

    private static let shavePrep = GlowupAction(
        "Prep your skin before shaving",
        how: "On shaving days, soften stubble with warm water first, use a fresh blade and shave with the grain using light strokes.",
        cadence: "Each time you shave",
        done: "Shaved with prepped skin and a clean blade",
        benefit: "Less tugging and fewer razor bumps; it reduces irritation rather than preventing it completely."
    )

    private static let sunscreen = GlowupAction(
        "Apply SPF 30+ sunscreen",
        how: "Use about two finger-lengths for face and neck as the last morning step. Reapply every 2 hours when you're outdoors.",
        done: "Sunscreen on before you go outside",
        benefit: "Daily sun protection helps prevent new dark spots and early lines. It can't undo existing damage."
    )

    private static func moisturise(variant step: String, frequency: ScanRoutineTaskFrequency) -> GlowupAction {
        let kind = step
            .replacingOccurrences(of: "moisturiser", with: "", options: .caseInsensitive)
            .replacingOccurrences(of: "moisturizer", with: "", options: .caseInsensitive)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        let title = kind.isEmpty ? "Apply moisturiser" : "Apply a \(kind) moisturiser"
        let timing = frequency == .pm ? "after cleansing in the evening" : "after cleansing, before sunscreen"
        return GlowupAction(
            title,
            how: "Smooth a thin layer over face and neck \(timing), while skin is still slightly damp.",
            done: "Moisturiser applied to face and neck",
            benefit: "Keeps the skin barrier hydrated, which can make skin look smoother and less irritated over a few weeks."
        )
    }

    // MARK: Weekly treatments ("Name - cadence - ingredients - purpose")

    private static func treatment(from step: String) -> GlowupAction? {
        let parts = step.components(separatedBy: " - ").map {
            $0.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard let name = parts.first, !name.isEmpty else { return nil }
        let cadence = parts.count > 1 ? parts[1] : ""
        let ingredients = parts.count > 2 ? parts[2] : ""
        let purpose = parts.count > 3 ? parts[3] : ""
        let key = normalize(name)

        let isPrescription = key.contains("prescription") || cadence.lowercased().contains("dermatologist")
        let title: String
        if isPrescription {
            title = "Use your prescription retinoid as directed"
        } else if key.contains("recovery") {
            title = "Use a barrier-recovery night"
        } else if key.contains("minimal exfoliation") {
            title = "Use a gentle PHA exfoliant"
        } else if key.contains("mask") {
            title = "Apply a \(displayName(name)) mask".replacingOccurrences(of: " mask mask", with: " mask")
        } else if key.contains("exfoliation") {
            title = "Apply a chemical exfoliant"
        } else if key.contains("eye") {
            title = "Apply \(withArticle(displayName(name)))"
        } else {
            let bare = displayName(name).replacingOccurrences(of: #"\s+night$"#, with: "", options: .regularExpression)
            title = "Apply \(bare) at night"
        }

        let howTo: String
        if isPrescription {
            howTo = "Apply exactly as your dermatologist prescribed. Don't add other acids or retinol on the same night unless they've said so."
        } else {
            let using = ingredients.isEmpty ? "" : "Use a product with \(ingredients). "
            howTo = "\(using)Apply a thin layer to clean, dry skin and follow with moisturiser. Patch-test first and skip a night if your skin stings."
        }

        let cadenceText: String
        if isPrescription {
            cadenceText = "As your dermatologist directed"
        } else if cadence.isEmpty || cadence.lowercased().contains("low frequency") {
            cadenceText = "Once a week at most, in the evening"
        } else {
            cadenceText = "\(cadence.replacingOccurrences(of: "x/week", with: " evenings a week")), not on the same night as other actives"
        }

        let benefit = purpose.isEmpty
            ? "Supports clearer, smoother-looking skin over several weeks. Results vary from person to person."
            : "\(purpose). Changes show over several weeks and vary from person to person."

        return GlowupAction(
            title,
            how: howTo,
            cadence: cadenceText,
            done: "Treatment applied on a planned evening",
            benefit: benefit,
            category: nil
        )
    }

    /// Same folding the routine generator uses for its step keys.
    private static func normalize(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: #"[\s_-]+"#, with: " ", options: .regularExpression)
    }

    private static func withArticle(_ phrase: String) -> String {
        let vowelStart = phrase.lowercased().first.map { "aeiou".contains($0) } ?? false
        return (vowelStart ? "an " : "a ") + phrase
    }

    /// Keeps acronyms (BHA, AHA, PHA) and lowercases everything else.
    private static func displayName(_ name: String) -> String {
        name.split(separator: " ")
            .map { word in
                let text = String(word)
                return text.count <= 4 && text == text.uppercased() && text.rangeOfCharacter(from: .letters) != nil
                    ? text
                    : text.lowercased()
            }
            .joined(separator: " ")
    }
}

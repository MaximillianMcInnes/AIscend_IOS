import SwiftUI

struct SkinCareStepTimerPlan: Equatable, Identifiable {
    struct Phase: Equatable, Identifiable {
        enum Kind: Equatable {
            case apply, wait, washOff, massage, cool
        }

        let kind: Kind
        /// Zero means the user confirms this phase at their own pace.
        var seconds = 0
        let instruction: String
        var label: String? = nil
        var demonstration: SkinCareTechnique? = nil
        var isContactLimit = false

        var isTimed: Bool { seconds > 0 }

        var id: String { "\(kind)-\(label ?? "")-\(seconds)" }

        var technique: SkinCareTechnique {
            if let demonstration { return demonstration }
            switch kind {
            case .apply: return .spread
            case .wait: return .wait
            case .washOff, .cool: return .rinse
            case .massage: return .cleanse
            }
        }

        var title: String {
            if let label { return label }
            switch kind {
            case .apply: return "Apply"
            case .wait: return "Wait"
            case .washOff: return "Rinse"
            case .massage: return "Massage"
            case .cool: return "Cool"
            }
        }

        var symbol: String { technique.symbol }

        var tint: Color {
            switch kind {
            case .apply: AIscendTheme.Colors.accentGlow
            case .wait: AIscendTheme.Colors.accentAmber
            case .washOff, .cool: AIscendTheme.Colors.accentCyan
            case .massage: AIscendTheme.Colors.accentMint
            }
        }
    }

    let productName: String
    let phases: [Phase]

    var id: String { productName }
    var totalSeconds: Int { phases.reduce(0) { $0 + $1.seconds } }
    var hasCountdown: Bool { phases.contains(where: \.isTimed) }

    static let gentleMassage = Phase(
        kind: .massage, seconds: 30,
        instruction: "Gently massage over damp skin in small circles. Rinse sooner if your product directs."
    )
    static let rinse = Phase(kind: .washOff, instruction: "Rinse with lukewarm water, then pat dry.")

    static var sunscreen: Phase {
        Phase(
            kind: .apply,
            instruction: "At least 1 teaspoon for your face, about two finger-lengths, plus ears and neck. Apply about 15 minutes before going outside, or as the label directs.",
            demonstration: .sunscreen
        )
    }

    /// Saved routines store product titles. Only use a product-specific contact limit for a known formula.
    static func plan(for productName: String) -> SkinCareStepTimerPlan {
        let name = productName.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        func has(_ words: String...) -> Bool { words.contains { name.contains($0) } }

        let phases: [Phase]
        switch name {
        case "the ordinary salicylic acid 2% masque":
            // Manufacturer directions say no more than ten minutes. Count from first contact.
            phases = [
                .init(kind: .wait, seconds: 600,
                      instruction: "Keep this screen open. Start as the mask first touches clean, dry skin. Apply evenly, avoid the eye area and rinse sooner if irritated.",
                      label: "Mask contact limit", demonstration: .wait, isContactLimit: true),
                .init(kind: .washOff, instruction: "Rinse thoroughly with lukewarm water.", label: "Rinse now")
            ]
        case _ where has("prescribed", "prescription", "tretinoin"):
            phases = [.init(kind: .apply, instruction: "Follow your prescriber's application and timing directions.",
                            demonstration: .label)]
        case _ where has("lip balm", "lip mask", "lip masque"):
            phases = [.init(kind: .apply, instruction: "Spread an even layer over the lips. Follow the product directions.",
                            demonstration: .lips)]
        case _ where has("spf", "sunscreen", "sun cream"):
            phases = [sunscreen]
        case _ where has("cleanser", "cleanse", "face wash", "cleansing wash"):
            if has("acid", "acne", "peroxide", "medicated", "exfoliat", "scrub") {
                phases = [.init(kind: .apply, instruction: "Follow your cleanser's label for application and contact time.",
                                demonstration: .label), rinse]
            } else {
                phases = [gentleMassage, rinse]
            }
        case _ where has("mask", "masque", "peel", "scrub"):
            phases = [.init(kind: .apply, instruction: "Check the label for application, contact time and whether to rinse.",
                            demonstration: .label)]
        case _ where has("eye", "caffeine solution"):
            phases = [.init(kind: .apply, instruction: "A small amount, ring finger, gently pat around the eye. Follow the label.",
                            demonstration: .eyes)]
        case _ where has("retinol", "retinal", "retinoid", "adapalene"):
            phases = [.init(kind: .apply, instruction: "About a pea-sized amount on clean, dry skin at bedtime, or as the label directs.",
                            demonstration: .peaSize)]
        case _ where has("serum", "essence"):
            phases = [.init(kind: .apply, instruction: "Gently apply with your fingertips, following the label. Don't scrub.",
                            demonstration: .pressIn)]
        case _ where has("moisturiser", "moisturizer", "moisturising", "moisturizing", "cream", "balm", "lotion"):
            phases = [.init(kind: .apply, instruction: "Dot it on, then smooth it down gently without rubbing. Follow the product directions.",
                            demonstration: .dotSpread)]
        default:
            phases = [.init(kind: .apply, instruction: "Apply as directed on the product label.",
                            demonstration: .label)]
        }
        return SkinCareStepTimerPlan(productName: productName, phases: phases)
    }
}

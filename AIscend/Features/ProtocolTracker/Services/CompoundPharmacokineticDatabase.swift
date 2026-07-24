//
//  CompoundPharmacokineticDatabase.swift
//  AIscend
//

import Foundation

enum CompoundPharmacokineticDatabase {
    static let profiles: [CompoundPharmacokineticProfile] = [
        profile(
            "testosterone-cypionate",
            name: "Testosterone Cypionate",
            aliases: ["test c", "cypionate", "trt"],
            category: .hormone,
            halfLifeHours: 192,
            onsetHours: 24,
            peakHours: 48,
            route: "intramuscular",
            unit: "mg",
            storage: "Store at controlled room temperature according to pharmacy label."
        ),
        profile(
            "testosterone-enanthate",
            name: "Testosterone Enanthate",
            aliases: ["test e", "enanthate"],
            category: .hormone,
            halfLifeHours: 108,
            onsetHours: 24,
            peakHours: 48,
            route: "intramuscular",
            unit: "mg",
            storage: "Store at controlled room temperature according to pharmacy label."
        ),
        profile(
            "testosterone-propionate",
            name: "Testosterone Propionate",
            aliases: ["test p", "propionate"],
            category: .hormone,
            halfLifeHours: 19,
            onsetHours: 12,
            peakHours: 24,
            route: "intramuscular",
            unit: "mg",
            storage: "Store at controlled room temperature according to pharmacy label."
        ),
        profile(
            "semaglutide",
            name: "Semaglutide",
            aliases: ["ozempic", "wegovy"],
            category: .glp1,
            halfLifeHours: 168,
            onsetHours: 24,
            peakHours: 56,
            route: "subcutaneous",
            unit: "mg",
            storage: "Follow product label or pharmacy instructions; protect from heat and light."
        ),
        profile(
            "tirzepatide",
            name: "Tirzepatide",
            aliases: ["mounjaro", "zepbound"],
            category: .glp1,
            halfLifeHours: 120,
            onsetHours: 24,
            peakHours: 48,
            route: "subcutaneous",
            unit: "mg",
            storage: "Follow product label or pharmacy instructions; protect from heat and light."
        ),
        profile(
            "retatrutide",
            name: "Retatrutide",
            aliases: ["reta"],
            category: .glp1,
            halfLifeHours: 144,
            onsetHours: nil,
            peakHours: nil,
            route: "subcutaneous",
            unit: "mg",
            storage: "Research compound storage varies by supplier; use documented product handling data only."
        ),
        profile(
            "metformin",
            name: "Metformin",
            aliases: ["glucophage"],
            category: .other,
            halfLifeHours: 6.2,
            onsetHours: 1,
            peakHours: 3,
            route: "oral",
            unit: "mg",
            storage: "Store at room temperature according to product label."
        ),
        profile(
            "caffeine",
            name: "Caffeine",
            aliases: ["coffee", "caffeine anhydrous"],
            category: .supplement,
            halfLifeHours: 5,
            onsetHours: 0.25,
            peakHours: 1,
            route: "oral",
            unit: "mg",
            storage: "Store sealed in a cool, dry place."
        ),
        profile(
            "melatonin",
            name: "Melatonin",
            aliases: [],
            category: .supplement,
            halfLifeHours: 0.75,
            onsetHours: 0.5,
            peakHours: 1,
            route: "oral",
            unit: "mg",
            storage: "Store sealed in a cool, dry place."
        ),
        profile(
            "bpc-157",
            name: "BPC-157",
            aliases: ["bpc"],
            category: .recovery,
            halfLifeHours: nil,
            onsetHours: nil,
            peakHours: nil,
            route: "research only",
            unit: "mcg",
            storage: "Use supplier-provided storage data; do not infer pharmacokinetic handling."
        ),
        profile(
            "ghk-cu",
            name: "GHK-Cu",
            aliases: ["copper peptide"],
            category: .skincare,
            halfLifeHours: nil,
            onsetHours: nil,
            peakHours: nil,
            route: "topical",
            unit: "mg",
            storage: "Use product-specific storage data; do not infer pharmacokinetic handling."
        ),
        profile(
            "creatine",
            name: "Creatine",
            aliases: ["creatine monohydrate"],
            category: .supplement,
            halfLifeHours: nil,
            onsetHours: nil,
            peakHours: nil,
            route: "oral",
            unit: "g",
            storage: "Store sealed in a cool, dry place."
        )
    ]

    static func profile(matching name: String) -> CompoundPharmacokineticProfile? {
        let normalizedName = normalized(name)
        return profiles.first { profile in
            normalized(profile.name) == normalizedName
            || profile.aliases.contains { normalized($0) == normalizedName }
            || normalizedName.contains(normalized(profile.name))
            || profile.aliases.contains { normalizedName.contains(normalized($0)) }
        }
    }

    static func applyProfileIfAvailable(to protocolItem: AIScendProtocol) -> AIScendProtocol {
        guard let profile = profile(matching: protocolItem.name) else {
            return protocolItem
        }

        var updated = protocolItem
        updated.halfLifeHours = updated.halfLifeHours ?? profile.halfLifeHours
        updated.onsetHours = updated.onsetHours ?? profile.onsetHours
        updated.peakHours = updated.peakHours ?? profile.peakHours
        updated.steadyStateMultiplier = profile.steadyStateMultiplier
        updated.storageConditions = updated.storageConditions.isEmpty ? profile.storageConditions : updated.storageConditions
        updated.commonDosingUnits = updated.commonDosingUnits.isEmpty ? profile.commonDosingUnits : updated.commonDosingUnits
        updated.pharmacokineticSource = updated.pharmacokineticSource.isEmpty ? profile.sourceNote : updated.pharmacokineticSource
        if updated.route == "unspecified" {
            updated.route = profile.administrationRoute
        }
        if updated.doseUnit.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || updated.doseUnit == "unit" {
            updated.doseUnit = profile.unit
        }
        return updated
    }

    private static func profile(
        _ id: String,
        name: String,
        aliases: [String],
        category: ProtocolCategory,
        halfLifeHours: Double?,
        onsetHours: Double?,
        peakHours: Double?,
        route: String,
        unit: String,
        storage: String
    ) -> CompoundPharmacokineticProfile {
        CompoundPharmacokineticProfile(
            id: id,
            name: name,
            aliases: aliases,
            category: category,
            halfLifeHours: halfLifeHours,
            onsetHours: onsetHours,
            peakHours: peakHours,
            steadyStateMultiplier: 5,
            administrationRoute: route,
            unit: unit,
            commonDosingUnits: [unit],
            storageConditions: storage,
            sourceNote: "Reference pharmacokinetic profile for tracking estimates only; verify against the specific label, lab, or clinician-provided data."
        )
    }

    private static func normalized(_ value: String) -> String {
        value
            .lowercased()
            .replacingOccurrences(of: "-", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

//
//  BloodMarkerDefinitionSeed.swift
//  AIscend
//

import Foundation

enum BloodMarkerDefinitionSeed {
    static let definitions: [BloodMarkerDefinition] = [
        definition("total-testosterone", "Total Testosterone", .hormones, ["ng/dL", "nmol/L"], 10),
        definition("free-testosterone", "Free Testosterone", .hormones, ["pg/mL", "pmol/L"], 20),
        definition("shbg", "SHBG", .hormones, ["nmol/L"], 30),
        definition("estradiol", "Estradiol", .hormones, ["pg/mL", "pmol/L"], 40, aliases: ["E2"]),
        definition("lh", "LH", .hormones, ["IU/L"], 50),
        definition("fsh", "FSH", .hormones, ["IU/L"], 60),
        definition("prolactin", "Prolactin", .hormones, ["ng/mL", "mIU/L"], 70),
        definition("tsh", "TSH", .thyroid, ["mIU/L"], 80),
        definition("free-t3", "Free T3", .thyroid, ["pg/mL", "pmol/L"], 90),
        definition("free-t4", "Free T4", .thyroid, ["ng/dL", "pmol/L"], 100),
        definition("alt", "ALT", .liver, ["U/L"], 110),
        definition("ast", "AST", .liver, ["U/L"], 120),
        definition("alp", "ALP", .liver, ["U/L"], 130),
        definition("ggt", "GGT", .liver, ["U/L"], 140),
        definition("bilirubin", "Bilirubin", .liver, ["mg/dL", "umol/L"], 150),
        definition("creatinine", "Creatinine", .kidney, ["mg/dL", "umol/L"], 160),
        definition("egfr", "eGFR", .kidney, ["mL/min/1.73m2"], 170),
        definition("urea", "Urea", .kidney, ["mg/dL", "mmol/L"], 180),
        definition("haemoglobin", "Haemoglobin", .bloodCount, ["g/dL", "g/L"], 190, aliases: ["Hemoglobin"]),
        definition("haematocrit", "Haematocrit", .bloodCount, ["%", "L/L"], 200, aliases: ["Hematocrit"]),
        definition("rbc", "RBC", .bloodCount, ["x10^12/L"], 210),
        definition("wbc", "WBC", .bloodCount, ["x10^9/L"], 220),
        definition("platelets", "Platelets", .bloodCount, ["x10^9/L"], 230),
        definition("neutrophils", "Neutrophils", .bloodCount, ["x10^9/L"], 240),
        definition("lymphocytes", "Lymphocytes", .bloodCount, ["x10^9/L"], 250),
        definition("total-cholesterol", "Total Cholesterol", .lipids, ["mg/dL", "mmol/L"], 260),
        definition("hdl", "HDL", .lipids, ["mg/dL", "mmol/L"], 270),
        definition("ldl", "LDL", .lipids, ["mg/dL", "mmol/L"], 280),
        definition("triglycerides", "Triglycerides", .lipids, ["mg/dL", "mmol/L"], 290),
        definition("apob", "ApoB", .lipids, ["mg/dL", "g/L"], 300),
        definition("hba1c", "HbA1c", .glucoseInsulin, ["%", "mmol/mol"], 310),
        definition("fasting-glucose", "Fasting Glucose", .glucoseInsulin, ["mg/dL", "mmol/L"], 320),
        definition("fasting-insulin", "Fasting Insulin", .glucoseInsulin, ["uIU/mL", "pmol/L"], 330),
        definition("crp", "CRP", .inflammation, ["mg/L"], 340),
        definition("ferritin", "Ferritin", .vitaminsMinerals, ["ng/mL", "ug/L"], 350),
        definition("vitamin-d", "Vitamin D", .vitaminsMinerals, ["ng/mL", "nmol/L"], 360),
        definition("b12", "B12", .vitaminsMinerals, ["pg/mL", "pmol/L"], 370),
        definition("folate", "Folate", .vitaminsMinerals, ["ng/mL", "nmol/L"], 380),
        definition("magnesium", "Magnesium", .vitaminsMinerals, ["mg/dL", "mmol/L"], 390),
        definition("sodium", "Sodium", .performanceRecovery, ["mmol/L"], 400),
        definition("potassium", "Potassium", .performanceRecovery, ["mmol/L"], 410)
    ]

    static func match(for query: String) -> [BloodMarkerDefinition] {
        let normalizedQuery = BloodworkAnalytics.normalized(query)
        guard !normalizedQuery.isEmpty else { return definitions }
        return definitions.filter { definition in
            BloodworkAnalytics.normalized(definition.name).contains(normalizedQuery)
                || definition.aliases.contains { BloodworkAnalytics.normalized($0).contains(normalizedQuery) }
        }
    }

    private static func definition(
        _ id: String,
        _ name: String,
        _ category: BloodworkCategory,
        _ units: [String],
        _ sortOrder: Int,
        aliases: [String] = []
    ) -> BloodMarkerDefinition {
        BloodMarkerDefinition(
            markerId: id,
            name: name,
            aliases: aliases,
            category: category,
            commonUnits: units,
            description: "\(name) is a lab marker commonly tracked as part of a broader health-awareness panel.",
            educationalInfo: "This marker can provide context when reviewed alongside symptoms, history, medications, training load, nutrition, and the lab's own reference range.",
            warningText: "Reference ranges vary by lab, age, sex, method, and unit. Discuss out-of-range results with a qualified clinician.",
            sortOrder: sortOrder
        )
    }
}

//
//  PeptideSourceLibrary.swift
//  AIscend
//
//  Citations shown next to every peptide / compound profile (App Store guideline 1.4.1).
//  Each study below was checked against PubMed or doi.org; the search links always
//  resolve to the live PubMed, ClinicalTrials.gov and DailyMed records.
//

import Foundation

struct PeptideSource: Identifiable, Hashable, Sendable {
    enum Kind: String, Sendable {
        case study, label, trials, search, guideline
    }

    let title: String
    let publisher: String
    let url: URL
    let kind: Kind

    var id: String { url.absoluteString }

    static func pubmed(_ pmid: String, _ title: String, _ journal: String, _ year: String) -> PeptideSource {
        PeptideSource(
            title: title,
            publisher: "\(journal), \(year) · PubMed \(pmid)",
            url: URL(string: "https://pubmed.ncbi.nlm.nih.gov/\(pmid)/")!,
            kind: .study
        )
    }

    static func doi(_ doi: String, _ title: String, _ journal: String, _ year: String) -> PeptideSource {
        PeptideSource(
            title: title,
            publisher: "\(journal), \(year) · doi:\(doi)",
            url: URL(string: "https://doi.org/\(doi)")!,
            kind: .study
        )
    }

    static func pubmedSearch(_ term: String) -> PeptideSource {
        PeptideSource(
            title: "All published research on \(term)",
            publisher: "PubMed · U.S. National Library of Medicine",
            url: searchURL("https://pubmed.ncbi.nlm.nih.gov/", query: ["term": term]),
            kind: .search
        )
    }

    static func clinicalTrials(_ term: String) -> PeptideSource {
        PeptideSource(
            title: "Registered clinical trials for \(term)",
            publisher: "ClinicalTrials.gov · U.S. National Institutes of Health",
            url: searchURL("https://clinicaltrials.gov/search", query: ["term": term]),
            kind: .trials
        )
    }

    static func dailyMed(_ term: String) -> PeptideSource {
        PeptideSource(
            title: "Official prescribing information for \(term)",
            publisher: "DailyMed · U.S. National Library of Medicine (FDA labels)",
            url: searchURL("https://dailymed.nlm.nih.gov/dailymed/search.cfm", query: ["labeltype": "all", "query": term]),
            kind: .label
        )
    }

    private static func searchURL(_ base: String, query: [String: String]) -> URL {
        var components = URLComponents(string: base)!
        components.queryItems = query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        return components.url!
    }
}

enum PeptideSourceLibrary {
    /// Shown on catalogue-wide screens and alongside every compound.
    static let general: [PeptideSource] = [
        .pubmed("41966639", "Safety and Efficacy of Approved and Unapproved Peptide Therapies for Musculoskeletal Injuries and Athletic Performance", "Sports Med", "2026"),
        .pubmed("41476424", "Injectable Peptide Therapy: A Primer for Orthopaedic and Sports Medicine Physicians", "Am J Sports Med", "2026")
    ]

    /// Shown wherever half-life figures or the active-level decay model appear.
    static let pharmacokinetics: [PeptideSource] = [
        .pubmed("32119385", "Elimination Half-Life of Drugs", "StatPearls, NCBI Bookshelf", "2025")
    ]

    /// Catalogue IDs (peptide_catalogue_v1.json) → curated studies.
    private static let studies: [String: [PeptideSource]] = [
        "retatrutide": [.doi("10.1056/NEJMoa2301972", "Triple–Hormone-Receptor Agonist Retatrutide for Obesity — A Phase 2 Trial", "N Engl J Med", "2023")],
        "cagrilintide": [
            .doi("10.1016/S0140-6736(21)01751-7", "Once-weekly cagrilintide for weight management in people with overweight and obesity: a dose-finding phase 2 trial", "Lancet", "2021"),
            .pubmed("39676787", "Efficacy and Safety of Cagrilintide Alone and in Combination with Semaglutide (Cagrisema) as Anti-Obesity Medications: A Systematic Review and Meta-Analysis", "Indian J Endocrinol Metab", "2024")
        ],
        "tirzepatide": [.doi("10.1056/NEJMoa2206038", "Tirzepatide Once Weekly for the Treatment of Obesity", "N Engl J Med", "2022")],
        "semaglutide": [.doi("10.1056/NEJMoa2032183", "Once-Weekly Semaglutide in Adults with Overweight or Obesity", "N Engl J Med", "2021")],
        "tesamorelin": [.doi("10.1056/NEJMoa072375", "Metabolic Effects of a Growth Hormone–Releasing Factor in Patients with HIV", "N Engl J Med", "2007")],
        "aod_9604": [.pubmed("15134286", "AOD-9604 Metabolic", "Curr Opin Investig Drugs", "2004")],
        "cjc_1295_dac": [.pubmed("16352683", "Prolonged stimulation of growth hormone (GH) and insulin-like growth factor I secretion by CJC-1295, a long-acting analog of GH-releasing hormone, in healthy adults", "J Clin Endocrinol Metab", "2006")],
        "ipamorelin": [.pubmed("9849822", "Ipamorelin, the first selective growth hormone secretagogue", "Eur J Endocrinol", "1998")],
        "mod_grf_1_29": [.pubmed("2874984", "Growth hormone-releasing hormone", "Endocr Rev", "1986")],
        "peg_mgf": [
            .pubmed("20130113", "Minireview: Mechano-growth factor: a putative product of IGF-I gene expression involved in tissue repair and regeneration", "Endocrinology", "2010"),
            .pubmed("37171185", "The role of mechano growth factor in chondrocytes and cartilage defects: a concise review", "Acta Biochim Biophys Sin (Shanghai)", "2023")
        ],
        "bpc_157": [
            .pubmed("40756949", "Emerging Use of BPC-157 in Orthopaedic Sports Medicine: A Systematic Review", "HSS J", "2025"),
            .pubmed("30915550", "Gastric pentadecapeptide body protection compound BPC 157 and its role in accelerating musculoskeletal soft tissue healing", "Cell Tissue Res", "2019")
        ],
        "tb_500": [.pubmed("17468232", "beta-Thymosins", "Ann N Y Acad Sci", "2007")],
        "ghk_cu": [
            .pubmed("29986520", "Regenerative and Protective Actions of the GHK-Cu Peptide in the Light of the New Gene Data", "Int J Mol Sci", "2018"),
            .pubmed("26236730", "GHK Peptide as a Natural Modulator of Multiple Cellular Pathways in Skin Regeneration", "Biomed Res Int", "2015")
        ],
        "kpv": [.pubmed("12851308", "New insights into the functions of alpha-MSH and related peptides in the immune system", "Ann N Y Acad Sci", "2003")],
        "larazotide": [.pubmed("34339872", "Larazotide acetate for treatment of celiac disease: A systematic review and meta-analysis of randomized controlled trials", "Clin Res Hepatol Gastroenterol", "2022")],
        "ptd_dbm": [.pubmed("40497955", "Revolutionary Approaches to Hair Regrowth: Follicle Neogenesis, Wnt/ß-Catenin Signaling, and Emerging Therapies", "Cells", "2025")],
        "dsip": [.pubmed("6145137", "Delta-sleep-inducing peptide (DSIP): a review", "Neurosci Biobehav Rev", "1984")],
        "epitalon": [.pubmed("40141333", "Overview of Epitalon — Highly Bioactive Pineal Tetrapeptide with Promising Properties", "Int J Mol Sci", "2025")],
        "mots_c": [.pubmed("36761202", "MOTS-c: A promising mitochondrial-derived peptide for therapeutic exploitation", "Front Endocrinol (Lausanne)", "2023")],
        "humanin_analogue": [.pubmed("37106758", "Humanin and Its Pathophysiological Roles in Aging: A Systematic Review", "Biology (Basel)", "2023")],
        "ss_31": [.pubmed("39940712", "Elamipretide: A Review of Its Structure, Mechanism of Action, and Therapeutic Potential", "Int J Mol Sci", "2025")],
        "five_amino_1mq": [.pubmed("30753815", "Small molecule nicotinamide N-methyltransferase inhibitor activates senescent muscle stem cells and improves regenerative capacity of aged skeletal muscle", "Biochem Pharmacol", "2019")],
        "dihexa": [.pubmed("25649658", "The Brain Hepatocyte Growth Factor/c-Met Receptor System: A New Target for the Treatment of Alzheimer's Disease", "J Alzheimers Dis", "2015")],
        "cerebrolysin": [.pubmed("36979317", "Cerebrolysin in Patients with TBI: Systematic Review and Meta-Analysis", "Brain Sci", "2023")],
        "semax": [.pubmed("32342318", "Functional Connectomic Approach to Studying Selank and Semax Effects", "Dokl Biol Sci", "2020")],
        "selank": [.pubmed("32342318", "Functional Connectomic Approach to Studying Selank and Semax Effects", "Dokl Biol Sci", "2020")],
        "thymosin_alpha_1": [
            .pubmed("11381492", "Thymosin alpha-1", "Am J Health Syst Pharm", "2001"),
            .pubmed("41373628", "Aging and Thymosin Alpha-1", "Int J Mol Sci", "2025")
        ],
        "ll_37": [.pubmed("32947991", "Psoriasis and Antimicrobial Peptides", "Int J Mol Sci", "2020")],
        "pt_141": [.doi("10.1097/AOG.0000000000003500", "Bremelanotide for the Treatment of Hypoactive Sexual Desire Disorder", "Obstet Gynecol", "2019")],
        "melanotan_ii": [
            .pubmed("31953620", "Melanotan II: a possible cause of renal infarction: review of the literature and case report", "CEN Case Rep", "2020"),
            .pubmed("31119650", "Eruptive Melanocytic Nevi: A Review", "Am J Clin Dermatol", "2019")
        ],
        "afamelanotide": [
            .doi("10.1056/NEJMoa1411481", "Afamelanotide for Erythropoietic Protoporphyria", "N Engl J Med", "2015"),
            .pubmed("38784937", "Afamelanotide in protoporphyria and other skin diseases: a review", "Postepy Dermatol Alergol", "2024")
        ],
        "thymosin_beta_4_derivatives": [.pubmed("30063853", "Thymosin beta 4 and the eye: the journey from bench to bedside", "Expert Opin Biol Ther", "2018")],
        "rgn_259": [
            .pubmed("41347649", "Medical and surgical interventions for neurotrophic keratopathy", "Cochrane Database Syst Rev", "2025"),
            .pubmed("30063853", "Thymosin beta 4 and the eye: the journey from bench to bedside", "Expert Opin Biol Ther", "2018")
        ],
        "minoxidil": [
            .pubmed("32622136", "Oral minoxidil treatment for hair loss: A review of efficacy and safety", "J Am Acad Dermatol", "2021"),
            .pubmed("31496654", "Minoxidil and its use in hair disorders: a review", "Drug Des Devel Ther", "2019")
        ],
        "melatonin": [.pubmed("33417003", "Effect of melatonin supplementation on sleep quality: a systematic review and meta-analysis of randomized controlled trials", "J Neurol", "2022")],
        "exercise": [
            PeptideSource(
                title: "WHO guidelines on physical activity and sedentary behaviour",
                publisher: "World Health Organization, 2020",
                url: URL(string: "https://www.who.int/publications/i/item/9789240015128")!,
                kind: .guideline
            )
        ],
        "high_protein_diet": [.doi("10.1186/s12970-017-0177-8", "International Society of Sports Nutrition Position Stand: protein and exercise", "J Int Soc Sports Nutr", "2017")]
    ]

    /// Search term used for PubMed / ClinicalTrials.gov / DailyMed links.
    private static let searchTerms: [String: String] = [
        "aod_9604": "AOD-9604", "cjc_1295_dac": "CJC-1295", "mod_grf_1_29": "GHRH (1-29)",
        "igf_1_lr3": "IGF-1 LR3", "peg_mgf": "mechano growth factor", "bpc_157": "BPC-157",
        "tb_500": "thymosin beta-4", "ghk_cu": "GHK-Cu", "kpv": "KPV peptide", "ptd_dbm": "PTD-DBM",
        "dsip": "delta sleep-inducing peptide", "mots_c": "MOTS-c", "humanin_analogue": "humanin",
        "ss_31": "elamipretide", "five_amino_1mq": "5-amino-1MQ", "thymosin_alpha_1": "thymosin alpha 1",
        "ll_37": "LL-37 cathelicidin", "pt_141": "bremelanotide", "melanotan_ii": "melanotan II",
        "thymosin_beta_4_derivatives": "thymosin beta 4 eye", "rgn_259": "RGN-259",
        "high_protein_diet": "dietary protein and exercise", "exercise": "physical activity health"
    ]

    /// Compounds with an FDA label on DailyMed.
    private static let labelTerms: [String: String] = [
        "tirzepatide": "tirzepatide", "semaglutide": "semaglutide", "tesamorelin": "tesamorelin",
        "pt_141": "bremelanotide", "afamelanotide": "afamelanotide", "minoxidil": "minoxidil"
    ]

    /// Lowercased, alphanumeric-only names and aliases → catalogue ID, so Firestore
    /// references and tracker templates find the same citations.
    private static let aliases: [String: String] = [
        "retatrutide": "retatrutide", "cagrilintide": "cagrilintide", "tirzepatide": "tirzepatide",
        "mounjaro": "tirzepatide", "zepbound": "tirzepatide", "semaglutide": "semaglutide",
        "ozempic": "semaglutide", "wegovy": "semaglutide", "tesamorelin": "tesamorelin", "egrifta": "tesamorelin",
        "aod9604": "aod_9604", "cjc1295": "cjc_1295_dac", "cjc1295dac": "cjc_1295_dac", "cjc1295nodac": "mod_grf_1_29",
        "ipamorelin": "ipamorelin", "modgrf129": "mod_grf_1_29", "igf1lr3": "igf_1_lr3", "pegmgf": "peg_mgf", "mgf": "peg_mgf",
        "bpc157": "bpc_157", "tb500": "tb_500", "thymosinbeta4": "tb_500", "tb4": "tb_500",
        "ghkcu": "ghk_cu", "ghk": "ghk_cu", "copperpeptide": "ghk_cu", "kpv": "kpv", "larazotide": "larazotide",
        "ptddbm": "ptd_dbm", "dsip": "dsip", "epitalon": "epitalon", "epithalon": "epitalon",
        "motsc": "mots_c", "humanin": "humanin_analogue", "humaninanalogue": "humanin_analogue",
        "ss31": "ss_31", "elamipretide": "ss_31", "ss31elamipretide": "ss_31", "5amino1mq": "five_amino_1mq",
        "dihexa": "dihexa", "cerebrolysin": "cerebrolysin", "semax": "semax", "selank": "selank",
        "thymosinalpha1": "thymosin_alpha_1", "ta1": "thymosin_alpha_1", "thymalfasin": "thymosin_alpha_1",
        "ll37": "ll_37", "pt141": "pt_141", "bremelanotide": "pt_141", "pt141bremelanotide": "pt_141",
        "melanotanii": "melanotan_ii", "melanotan2": "melanotan_ii", "mt2": "melanotan_ii",
        "afamelanotide": "afamelanotide", "scenesse": "afamelanotide",
        "thymosinbeta4derivatives": "thymosin_beta_4_derivatives", "rgn259": "rgn_259",
        "minoxidil": "minoxidil", "melatonin": "melatonin", "exercise": "exercise",
        "highproteindiet": "high_protein_diet", "proteinintake": "high_protein_diet"
    ]

    static func catalogueID(matching name: String) -> String? {
        let key = name.lowercased().filter { $0.isLetter || $0.isNumber }
        if let id = aliases[key] { return id }
        if studies[name] != nil { return name }
        return nil
    }

    /// Citations for one catalogue compound: curated studies, FDA label if approved,
    /// then live PubMed and ClinicalTrials.gov searches.
    static func sources(forCatalogueID id: String, name: String) -> [PeptideSource] {
        let term = searchTerms[id] ?? name
        var result = studies[id] ?? []
        if let label = labelTerms[id] { result.append(.dailyMed(label)) }
        result.append(.pubmedSearch(term))
        if id != "exercise" && id != "high_protein_diet" { result.append(.clinicalTrials(term)) }
        return unique(result)
    }

    /// Citations for any compound name (Firestore references, user-entered protocols).
    /// Unknown names still get live PubMed and ClinicalTrials.gov searches.
    static func sources(forName name: String, extra: [PeptideSource] = []) -> [PeptideSource] {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return extra }
        if let id = catalogueID(matching: trimmed) {
            return unique(extra + sources(forCatalogueID: id, name: trimmed))
        }
        return unique(extra + [.pubmedSearch(trimmed), .clinicalTrials(trimmed)])
    }

    static func sources(forCatalogueIDs ids: [String], names: [String: String]) -> [PeptideSource] {
        unique(ids.flatMap { sources(forCatalogueID: $0, name: names[$0] ?? $0) })
    }

    /// Turns free-text reference strings from the Firestore peptide database into
    /// tappable sources. Strings without a URL become a PubMed search on that text.
    static func sources(fromReferenceStrings references: [String]) -> [PeptideSource] {
        references.compactMap { reference in
            let text = reference.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return nil }
            let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
            let match = detector?.firstMatch(in: text, range: NSRange(text.startIndex..., in: text))
            if let url = match?.url, url.scheme?.hasPrefix("http") == true {
                let title = text.replacingOccurrences(of: url.absoluteString, with: "").trimmingCharacters(in: .whitespacesAndNewlines)
                return PeptideSource(title: title.isEmpty ? (url.host ?? text) : title, publisher: url.host ?? "", url: url, kind: .study)
            }
            return PeptideSource(title: text, publisher: "Find on PubMed", url: PeptideSource.pubmedSearch(text).url, kind: .study)
        }
    }

    private static func unique(_ sources: [PeptideSource]) -> [PeptideSource] {
        var seen = Set<String>()
        return sources.filter { seen.insert($0.id).inserted }
    }
}

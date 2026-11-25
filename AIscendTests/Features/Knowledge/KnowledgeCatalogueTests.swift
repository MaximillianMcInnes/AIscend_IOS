import Testing

@testable import AIscend

struct KnowledgeCatalogueTests {
    @Test func catalogueIsValid() {
        #expect(KnowledgeCatalogue.validationProblems() == [])
    }

    @Test func validatorCatchesBadTasks() {
        let bad = KnowledgeTask(
            id: "Bad ID", group: .structure, title: "", cendiLine: "Top 1% jaw guaranteed", steps: [],
            minutes: 0, cadence: .daily, slot: .anytime, pillars: [], metricKeys: [], goals: [],
            changeability: .fixed, evidence: .limited, isSafety: false, source: "x", reviewIDs: [], caution: nil
        )
        #expect(KnowledgeCatalogue.validationProblems([bad, bad]).count >= 10)
    }

    @Test func skinAndTeethCoverageKeepsStableTaskIDs() {
        let ids = Set(KnowledgeCatalogue.all.filter { $0.group == .skinTeeth }.map(\.id))
        #expect(ids == [
            "skin.evening-cleanse", "skin.morning-moisturise", "skin.daily-spf",
            "skin.reapply-spf-outdoors", "skin.lip-balm", "skin.hands-off-spots",
            "skin.rinse-after-sweat", "skin.check-ingredients", "skin.patch-test-new",
            "skin.gentle-exfoliate", "skin.vitamin-c-morning", "skin.lower-sugar-swap",
            "skin.balanced-skin-foods", "skin.weekly-photo", "skin.see-dermatologist",
            "teeth.brush-twice", "teeth.soft-brush", "teeth.floss-daily",
            "teeth.tongue-scrape", "teeth.rinse-after-meals", "teeth.whitening-strips",
            "teeth.skip-charcoal", "teeth.oil-pulling", "teeth.dental-cleaning",
            "teeth.gum-check", "teeth.grinding-check"
        ])
    }

    @Test func bleachingIsAOneOffProfessionalSafetyCheck() throws {
        let task = try #require(KnowledgeCatalogue.task("teeth.whitening-strips"))
        let guidance = (task.steps + [task.caution ?? ""]).joined(separator: " ").lowercased()

        #expect(task.cadence == .oneOff)
        #expect(task.isSafety)
        #expect(guidance.contains("dentist"))
        #expect(guidance.contains("enamel"))
        #expect(guidance.contains("chlorine-dioxide"))
    }

    @Test func prescriptionsAndProceduresAreGuidanceOnly() throws {
        let dermatologist = try #require(KnowledgeCatalogue.task("skin.see-dermatologist"))
        let actionSteps = KnowledgeCatalogue.all
            .filter { $0.group == .skinTeeth }
            .flatMap(\.steps)
            .joined(separator: " ")
            .lowercased()

        #expect(dermatologist.isSafety)
        #expect(dermatologist.caution?.contains("doctor's call") == true)
        #expect(!actionSteps.contains("tretinoin"))
        #expect(!actionSteps.contains("isotretinoin"))
        #expect(!actionSteps.contains("microneedling"))
        #expect(!actionSteps.contains("laser whitening"))
        #expect(!actionSteps.contains("veneer"))
    }
}

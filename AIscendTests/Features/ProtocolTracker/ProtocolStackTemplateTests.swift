//
//  ProtocolStackTemplateTests.swift
//  AIscendTests
//

import Foundation
import Testing
@testable import AIscend

struct ProtocolStackTemplateTests {
    @Test func stackTemplatesHaveUniqueIDsAndRequiredGoals() {
        let ids = ProtocolStackTemplate.all.map(\.id)
        #expect(Set(ids).count == ids.count)
        #expect(Set(ProtocolStackTemplate.all.map(\.goal)) == Set(ProtocolStackGoal.allCases))
    }

    @Test func stackTemplatesCarrySafetyNotes() {
        #expect(ProtocolStackTemplate.all.allSatisfy { !$0.safetyNotes.isEmpty })
        #expect(ProtocolStackTemplate.all.allSatisfy { template in
            template.safetyNotes.joined(separator: " ").localizedCaseInsensitiveContains("Educational tracking only")
        })
    }

    @Test func stackTemplatesDoNotEncodeDosesOrSchedules() {
        var fields: [String] = []
        for template in ProtocolStackTemplate.all {
            fields.append(template.title)
            fields.append(template.overview)
            fields.append(contentsOf: template.tags)
            fields.append(contentsOf: template.checklistItems)
            fields.append(contentsOf: template.protocolIdeaNames)
            fields.append(contentsOf: template.safetyNotes)
            for signal in template.trackingSignals {
                fields.append(signal.title)
                fields.append(signal.unit)
                fields.append(signal.prompt)
            }
        }
        let haystack = fields.joined(separator: " ").lowercased()

        #expect(!haystack.contains("recommended dose"))
        #expect(!haystack.contains("dose:"))
        #expect(!haystack.contains("daily dose"))
        #expect(!haystack.contains("weekly dose"))
    }
}

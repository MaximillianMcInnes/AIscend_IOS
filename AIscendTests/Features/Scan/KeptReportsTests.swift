import Foundation
import Testing
@testable import AIscend

struct KeptReportsTests {
    private func freshDefaults() -> UserDefaults {
        let name = "kept-reports-\(UUID().uuidString)"
        return UserDefaults(suiteName: name)!
    }

    @Test func keptScanStaysUnlockedAndOthersDoNot() {
        let defaults = freshDefaults()
        #expect(!KeptReports.contains("scan-a", defaults: defaults))
        KeptReports.keep("scan-a", defaults: defaults)
        KeptReports.keep("scan-a", defaults: defaults)
        #expect(KeptReports.contains("scan-a", defaults: defaults))
        #expect(!KeptReports.contains("scan-b", defaults: defaults))
        #expect(defaults.stringArray(forKey: KeptReports.key) == ["scan-a"])
    }

    @Test func missingIDsAreNeverKept() {
        let defaults = freshDefaults()
        KeptReports.keep(nil, defaults: defaults)
        KeptReports.keep("", defaults: defaults)
        #expect(!KeptReports.contains(nil, defaults: defaults))
        #expect(!KeptReports.contains("", defaults: defaults))
    }

    @Test func pdfRowsSkipMissingScoresAndClamp() {
        let rows = ReportPDFExport.rows(for: ScanScoreSummary(
            combinedOverall: 71.6, combinedSummary: nil, regularOverall: nil, potential: nil,
            eyes: 104, jaw: 60, sideProfile: nil, skin: .nan
        ))
        #expect(rows.map(\.label) == ["Overall", "Eyes", "Jaw"])
        #expect(rows.map(\.score) == [72, 100, 60])
    }

    @Test func paywallPrivacyLineMatchesPath() {
        #expect(AIScendPremiumPaywallView.privacyAndKeepLine(for: .skin).contains("never uploaded"))
        #expect(AIScendPremiumPaywallView.privacyAndKeepLine(for: .face).contains("ask before uploading"))
    }
}

import Foundation
import Testing

@testable import AIscend

/// The recap's scan score spans first scan → latest, not the recap week, and never
/// credits the routine for a higher number.
struct WeeklyRecapScoreTests {
    @Test func scoreCarriesItsOwnDatesAndNeutralCopy() {
        let first = Date(timeIntervalSince1970: 1_790_000_000)
        let latest = first.addingTimeInterval(40 * 86_400)
        let flat = WeeklyRecap.ScanChange(from: 60, to: 60, fromDate: first, toDate: latest)
        #expect(flat.delta == 0)
        #expect(flat.spanText?.contains("→") == true)
        #expect(WeeklyRecap.ScanChange(from: 60, to: 60).spanText == nil)

        let up = recap(WeeklyRecap.ScanChange(from: 58, to: 62, fromDate: first, toDate: latest))
        #expect(up.closingLine == "Your scan score is up 4 since your first scan.")
        #expect(!up.closingLine.contains("work"))
        // An unchanged score falls through to the week's real activity instead.
        #expect(recap(flat).closingLine.contains("showed up"))
    }

    private func recap(_ change: WeeklyRecap.ScanChange) -> WeeklyRecap {
        WeeklyRecap(
            weekKey: "2026-W46", startDate: .now, endDate: .now,
            daysShownUp: 3, routineDays: 2, currentStreak: 3, checkInsAnswered: 0, tweaksDone: 0,
            highlight: nil, photosThisWeek: 0, timelapsePhotos: [], scanChange: change
        )
    }
}

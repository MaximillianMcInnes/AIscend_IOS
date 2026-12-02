import Testing

@testable import AIscend

struct EntryCelebrityPreferenceTests {
    /// Onboarding names every reference by first and last name, never a nickname alone.
    @Test func everyReferenceHasAFullName() {
        for preference in EntryCelebrityPreference.allCases {
            #expect(preference.title.split(separator: " ").count >= 2, "\(preference.rawValue): \(preference.title)")
        }
    }
}

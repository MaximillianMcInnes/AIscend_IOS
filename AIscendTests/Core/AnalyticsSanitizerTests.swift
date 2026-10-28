import Foundation
import Testing
@testable import AIscend

@MainActor
@Suite("Analytics sanitizer")
struct AnalyticsSanitizerTests {
    @Test func categoryValuesContainingSensitiveSubstringsPass() {
        // "page", "usage", "manage" and "stage" used to be redacted because they contain "age".
        for value in ["onboarding_page", "usage", "manage_subscription", "stage_two", "message_sent"] {
            #expect(AnalyticsManager.privacySafeString(value) == value)
        }
    }

    @Test func sensitiveWordsAreRedacted() {
        #expect(AnalyticsManager.privacySafeString("rosacea") == "[redacted]")
        #expect(AnalyticsManager.privacySafeString("mild acne on cheeks") == "[redacted]")
        #expect(AnalyticsManager.privacySafeString("face shape oval") == "[redacted]")
    }

    @Test func emailsAreRedacted() {
        #expect(AnalyticsManager.privacySafeString("someone@example.com") == "[redacted]")
    }

    @Test func descriptiveKeysAreAllowed() {
        for key in ["screen_name", "step_name", "onboarding_step", "image_count", "page", "scan_type"] {
            #expect(AnalyticsManager.isAllowedParameterKey(key), "\(key) should be allowed")
        }
    }

    @Test func personalDataKeysAreBlocked() {
        for key in ["name", "full_name", "display_name", "email", "user_email", "face_image_url",
                    "selfie", "image_data", "phone_number", "id_token", "message", "age_estimate"] {
            #expect(!AnalyticsManager.isAllowedParameterKey(key), "\(key) should be blocked")
        }
    }
}

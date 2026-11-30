//
//  BestVersionScanServiceTests.swift
//  AIscendTests
//

import Foundation
import Testing
@testable import AIscend

struct BestVersionScanServiceTests {

    @Test func preauthUploadAttemptStaysStableUntilANewFaceIsSubmitted() throws {
        let suiteName = "BestVersionScanServiceTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let firstAttempt = PreauthImageUploadStore.beginNewUploadAttempt(defaults: defaults)
        #expect(PreauthImageUploadStore.activeUploadAttemptID(defaults: defaults) == firstAttempt)

        PreauthImageUploadStore.cacheUploadedPreview(
            deviceID: firstAttempt,
            imageURL: "https://cdn.example.com/first.jpg",
            storagePath: "preauth/\(firstAttempt)/best-version/face.jpg",
            defaults: defaults
        )

        let secondAttempt = PreauthImageUploadStore.beginNewUploadAttempt(defaults: defaults)

        #expect(secondAttempt != firstAttempt)
        #expect(PreauthImageUploadStore.activeUploadAttemptID(defaults: defaults) == secondAttempt)
        #expect(PreauthImageUploadStore.cachedPreview(defaults: defaults) == nil)
    }

    @Test func improvementRequestEncodesPreauthPayloadWithoutLegacyAuthKeys() throws {
        let request = BestVersionScanRequest(
            imageURL: "https://cdn.example.com/face.jpg",
            sessionID: "session-123",
            preauthToken: "preauth-token",
            userImprovements: ["jawline", "skin clarity"],
            userGoals: ["look more photogenic"],
            userLookmodels: ["David Gandy", "Jordan Barrett"]
        )

        let data = try JSONEncoder().encode(request)
        let object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])

        #expect(object["image_url"] as? String == "https://cdn.example.com/face.jpg")
        #expect(object["session_id"] as? String == "session-123")
        #expect(object["preauth_token"] as? String == "preauth-token")
        #expect(object["user_improvements"] as? [String] == ["jawline", "skin clarity"])
        #expect(object["user_goals"] as? [String] == ["look more photogenic"])
        #expect(object["user_lookmodels"] as? [String] == ["David Gandy", "Jordan Barrett"])
        #expect(object["firebase_token"] == nil)
        #expect(object["user_selections"] == nil)
        #expect(object["user_model_likes"] == nil)
    }

    @Test func preauthStartRequestEncodesNullableDeviceID() throws {
        let request = BestVersionPreauthStartRequest(deviceID: nil)
        let data = try JSONEncoder().encode(request)
        let object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])

        #expect(object.keys.contains("device_id"))
        #expect(object["device_id"] is NSNull)
    }

    @Test func bestVersionResponseDecodesSnakeCaseImageURLs() throws {
        let data = Data("""
        {
          "success": true,
          "scan_id": "scan-123",
          "session_id": "session-123",
          "original_image_url": "https://cdn.example.com/original.jpg",
          "generated_image_url": "https://cdn.example.com/generated.jpg"
        }
        """.utf8)

        let response = try JSONDecoder().decode(BestVersionScanResponse.self, from: data)

        #expect(response.scanID == "scan-123")
        #expect(response.sessionID == "session-123")
        #expect(response.originalImageURL == "https://cdn.example.com/original.jpg")
        #expect(response.generatedImageURL == "https://cdn.example.com/generated.jpg")
    }

    @Test func userInputSanitizerTrimsDeduplicatesAndLimitsLookmodels() {
        let values = BestVersionInputSanitizer.sanitized(
            [" David Gandy ", "", "david gandy", "Jordan Barrett", "Francisco Lachowski", "Zayn", "Henry Cavill"],
            limit: 5
        )

        #expect(values == ["David Gandy", "Jordan Barrett", "Francisco Lachowski", "Zayn", "Henry Cavill"])
    }

    @Test func entryNameValidatorFiltersAndRequiresUsableName() {
        #expect(EntryOnboardingNameValidator.filtered("  J@am3es!!  ") == "James ")
        #expect(EntryOnboardingNameValidator.normalized("  J@am3es!!  ") == "James")
        #expect(EntryOnboardingNameValidator.filtered("--A") == "A")
        #expect(EntryOnboardingNameValidator.filtered("Anne-Marie O'Neill") == "Anne-Marie O'Neill")
        #expect(EntryOnboardingNameValidator.filtered("Anne-") == "Anne-")
        #expect(EntryOnboardingNameValidator.normalized("Anne-") == "Anne")
        #expect(!EntryOnboardingNameValidator.isValid("A"))
        #expect(EntryOnboardingNameValidator.isValid("Ava"))
    }

    @Test func backendErrorsMapToCleanUserFacingMessages() {
        let badRequestError = BestVersionScanError.backend(statusCode: 400, message: "BAD_REQUEST")
        let localFaceError = BestVersionScanError.localFaceValidation(
            "Multiple faces detected. Please use a photo with only one person."
        )
        let rateLimitError = BestVersionScanError.backend(statusCode: 429, message: "Too Many Requests")
        let serverError = BestVersionScanError.backend(statusCode: 500, message: "Traceback: internal stack")

        #expect(badRequestError.recoveryMessage == "We couldn't read that image. Please upload it again.")
        // A 400 is the photo's fault: the retake card, not a retry.
        #expect(badRequestError.isFaceDetectionFailure)
        #expect(BestVersionScanError.backend(statusCode: 400, message: "Image must contain exactly one face").recoveryMessage
            == "We couldn't find exactly one clear face in that photo. Try another one.")
        #expect(!serverError.isFaceDetectionFailure)
        #expect(BestVersionScanError.preauthStartFailed.recoveryMessage.contains("not your connection"))
        #expect(localFaceError.recoveryMessage == "Multiple faces detected. Please use a photo with only one person.")
        #expect(localFaceError.isFaceDetectionFailure)
        #expect(rateLimitError.recoveryMessage == "Too many attempts. Please wait a moment and try again.")
        #expect(serverError.recoveryMessage == "Our preview server is busy or waking up. That's on our side, not your connection.")
    }
}

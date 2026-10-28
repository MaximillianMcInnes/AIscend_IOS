import XCTest
@testable import AIscend

final class RatingsBattleCandidateDecoderTests: XCTestCase {
    func testDecodesCurrentActivePhotoFields() throws {
        let candidate = try RatingsBattleCandidateDecoder.decode(
            documentID: "current",
            data: [
                "eligibleForRatings": true,
                "isActive": true,
                "activePhotoId": "photo-current",
                "activePhotoURL": "https://example.com/current.jpg",
                "elo": Int64(1_287),
                "comparisonsReceivedCount": Int64(111)
            ]
        ).get()

        XCTAssertEqual(candidate.id, "current")
        XCTAssertEqual(candidate.comparisonsReceived, 111)
        XCTAssertEqual(candidate.elo, 1_287)
    }

    func testDecodesImportedProfileAliases() throws {
        let candidate = try RatingsBattleCandidateDecoder.decode(
            documentID: "ian-somerhalder",
            data: [
                "eligibleForRatings": true,
                "isActive": true,
                "activePhotoId": "ian-somerhalder-photo",
                "imageURL": "https://i.pinimg.com/1200/example.jpg",
                "photoURL": "https://i.pinimg.com/1200/example.jpg",
                "elo": Int64(1_287),
                "comparisonsReceivedCount": Int64(1),
                "comparisonsReceived": Int64(111),
                "ratingsReceived": Int64(111)
            ]
        ).get()

        XCTAssertEqual(candidate.id, "ian-somerhalder")
        XCTAssertEqual(candidate.activePhotoId, "ian-somerhalder-photo")
        XCTAssertEqual(candidate.imageURL.absoluteString, "https://i.pinimg.com/1200/example.jpg")
        XCTAssertEqual(candidate.comparisonsReceived, 111)
        XCTAssertEqual(candidate.league, .platinum)
    }

    func testExplainsMissingPhotoURL() {
        let result = RatingsBattleCandidateDecoder.decode(
            documentID: "missing-url",
            data: [
                "eligibleForRatings": true,
                "isActive": true,
                "activePhotoId": "photo"
            ]
        )

        XCTAssertEqual(result.failure, .missingPhotoURL)
    }

    func testRejectsInactiveProfile() {
        let result = RatingsBattleCandidateDecoder.decode(
            documentID: "inactive",
            data: [
                "eligibleForRatings": true,
                "isActive": false,
                "activePhotoId": "photo",
                "photoURL": "https://example.com/photo.jpg"
            ]
        )

        XCTAssertEqual(result.failure, .ineligible)
    }
}

private extension Result {
    var failure: Failure? {
        guard case .failure(let error) = self else { return nil }
        return error
    }
}

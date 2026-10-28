//
//  ScanPhotoIssueParserTests.swift
//  AIscendTests
//

import Foundation
import Testing
import UIKit
@testable import AIscend

struct ScanPhotoIssueParserTests {
    @Test func scanPNGPreparationConvertsLocallyAndKeepsWithinUploadLimit() throws {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 2_400, height: 1_600))
        let source = renderer.image { context in
            UIColor.systemPurple.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 2_400, height: 1_600))
        }

        let prepared = try #require(source.aiscendPreparedScanImage(
            maxPixelDimension: 1_200,
            maxByteCount: 3_500_000,
            cropToPortrait: false,
            encoding: .png
        ))

        #expect(ScanPhotoUploadEncoding.png.matches(prepared.data))
        #expect(!ScanPhotoUploadEncoding.jpeg.matches(prepared.data))
        #expect(prepared.data.count <= 3_500_000)
        #expect(prepared.image.size.width == 1_200)
        #expect(prepared.image.size.height == 800)
    }

    @Test func structuredBackendRejectionNamesEachPhoto() throws {
        let body = """
        {"detail": {"code": "PHOTO_REJECTED", "message": "x", "photos": [
            {"photo": "front", "reason": "multiple_faces", "message": "Front is busy."},
            {"photo": "side", "reason": "no_face"}
        ]}}
        """
        let issues = ScanPhotoIssueParser.issues(fromResponseBody: try #require(body.data(using: .utf8)))

        #expect(issues.map(\.slot) == [.front, .side])
        #expect(issues[0].message == "Front is busy.")
        #expect(issues[1].message.contains("side photo"))
    }

    @Test func legacyTextRejectionIsMappedToTheRightPhoto() throws {
        let body = #"{"detail": "Side image rejected: Multiple faces detected."}"#
        let issues = ScanPhotoIssueParser.issues(fromResponseBody: try #require(body.data(using: .utf8)))

        #expect(issues == [ScanPhotoIssue(slot: .side, message: "More than one face is in your side photo. Make sure only you are in the shot.")])
    }

    @Test func legacyFaceTooSmallMapsToFront() {
        let issues = ScanPhotoIssueParser.issues(fromMessage: "Front face is too small in the image.")
        #expect(issues.map(\.slot) == [.front])
    }

    @Test func serverFaultsAreNotBlamedOnPhotos() throws {
        let body = #"{"detail": "Face detector is unavailable on the scan server."}"#
        #expect(ScanPhotoIssueParser.issues(fromResponseBody: try #require(body.data(using: .utf8))).isEmpty)
        #expect(ScanPhotoIssueParser.issues(fromMessage: "AISCEND_FACE_ANALYSIS_CALLABLE is not configured").isEmpty)
    }

    @Test func workerFailureMentioningSideLandmarksFlagsSide() {
        let issues = ScanPhotoIssueParser.issues(fromMessage: "Landmark extraction failed for side profile image")
        #expect(issues.map(\.slot) == [.side])
    }
}

struct MogBattleRejectedSlotTests {
    @Test func identifiesContenderFromDetailsOrMessage() {
        #expect(MogBattleSubmissionError.rejectedSlot(statusCode: 400, code: "NO_FACE_DETECTED", message: "No face", details: #"{"image":"image_2"}"#) == .person2)
        #expect(MogBattleSubmissionError.rejectedSlot(statusCode: 400, code: "INVALID_IMAGE", message: "Image1URL could not be downloaded", details: nil) == .person1)
        #expect(MogBattleSubmissionError.rejectedSlot(statusCode: 422, code: nil, message: "person1_image is invalid", details: nil) == .person1)
    }

    @Test func ambiguousOrNonPhotoErrorsStayGeneric() {
        #expect(MogBattleSubmissionError.rejectedSlot(statusCode: 400, code: "NO_FACE_DETECTED", message: "No face in image_1 or image_2", details: nil) == nil)
        #expect(MogBattleSubmissionError.rejectedSlot(statusCode: 500, code: "MODEL_FAILURE", message: "image_1 crashed", details: nil) == nil)
    }

    @Test func rejectedPhotoMessageNamesTheContender() {
        let error = MogBattleSubmissionError.photoRejected(slot: .person2, code: "MULTIPLE_FACES_DETECTED", message: "x")
        #expect(error.errorDescription == "Contender 2's photo was rejected. Use an image with only one face.")
    }
}

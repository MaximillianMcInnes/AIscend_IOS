//
//  FacePresentationGeometryTests.swift
//  AIscendTests
//

import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import AIscend

/// The Vision pipeline tests use a local photo that isn't in the repo; they skip when it's absent.
private let faceFixtureAvailable = FileManager.default.fileExists(atPath: URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .appendingPathComponent("celebrity_face_dataset/images/Ryan_Reynolds/candidate_1.jpg").path)

struct FacePresentationGeometryTests {
    private let size = CGSize(width: 1_000, height: 2_000)

    @Test func normalizedPointAcceptsUnitCoordinates() {
        #expect(NormalizedFacePoint(x: 0, y: 1).isValid)
    }

    @Test func normalizedPointRejectsNegativeX() {
        #expect(!NormalizedFacePoint(x: -0.01, y: 0.5).isValid)
    }

    @Test func normalizedPointRejectsYAboveOne() {
        #expect(!NormalizedFacePoint(x: 0.5, y: 1.01).isValid)
    }

    @Test func normalizedPointRejectsNonFiniteValue() {
        #expect(!NormalizedFacePoint(x: .nan, y: 0.5).isValid)
    }

    @Test func visionRectConvertsLowerLeftToTopLeft() {
        let rect = FaceCoordinateConverter.visionRectToTopLeftPixels(
            CGRect(x: 0.2, y: 0.25, width: 0.5, height: 0.5),
            orientedSize: size
        )
        #expect(close(rect.minX, 200))
        #expect(close(rect.minY, 500))
        #expect(close(rect.width, 500))
        #expect(close(rect.height, 1_000))
    }

    @Test func visionLandmarkConvertsThroughFaceBox() {
        let point = FaceCoordinateConverter.visionLandmarkToTopLeftPixels(
            CGPoint(x: 0.5, y: 0.5),
            faceBoundingBox: CGRect(x: 0.2, y: 0.25, width: 0.5, height: 0.5),
            orientedSize: size
        )
        #expect(close(point.x, 450))
        #expect(close(point.y, 1_000))
    }

    @Test func cropLocalSubtractsCropOrigin() {
        let point = FaceCoordinateConverter.cropLocalPoint(CGPoint(x: 45, y: 70), cropRect: CGRect(x: 20, y: 30, width: 100, height: 100))
        #expect(point == CGPoint(x: 25, y: 40))
    }

    @Test func normalizedCropPointUsesTopLeftContract() throws {
        let point = try #require(FaceCoordinateConverter.normalizedCropPoint(
            CGPoint(x: 70, y: 80),
            cropRect: CGRect(x: 20, y: 30, width: 100, height: 100)
        ))
        #expect(close(point.x, 0.5))
        #expect(close(point.y, 0.5))
    }

    @Test func normalizedCropRejectsOutsidePoint() {
        #expect(FaceCoordinateConverter.normalizedCropPoint(
            CGPoint(x: -1, y: 40),
            cropRect: CGRect(x: 0, y: 0, width: 100, height: 100)
        ) == nil)
    }

    @Test func mirrorFlipsOnlyHorizontalAxis() {
        let point = FaceCoordinateConverter.mirrored(NormalizedFacePoint(x: 0.2, y: 0.7))
        #expect(close(point.x, 0.8))
        #expect(close(point.y, 0.7))
    }

    @Test func mirroringTwiceReturnsOriginalPoint() {
        let original = NormalizedFacePoint(x: 0.31, y: 0.62)
        let result = FaceCoordinateConverter.mirrored(FaceCoordinateConverter.mirrored(original))
        #expect(close(result.x, original.x))
        #expect(close(result.y, original.y))
    }

    @Test func upOrientationPreservesPixelSize() {
        #expect(FaceCoordinateConverter.orientedPixelSize(for: size, orientation: .up) == size)
    }

    @Test func downMirroredOrientationPreservesPixelSize() {
        #expect(FaceCoordinateConverter.orientedPixelSize(for: size, orientation: .downMirrored) == size)
    }

    @Test func leftOrientationSwapsPixelAxes() {
        #expect(FaceCoordinateConverter.orientedPixelSize(for: size, orientation: .left) == CGSize(width: 2_000, height: 1_000))
    }

    @Test func rightMirroredOrientationSwapsPixelAxes() {
        #expect(FaceCoordinateConverter.orientedPixelSize(for: size, orientation: .rightMirrored) == CGSize(width: 2_000, height: 1_000))
    }

    @Test func selectionRejectsNoFaces() {
        #expect(throws: FacePresentationError.self) {
            try FaceCandidateSelector.primary(from: [], options: .skinLabs)
        }
    }

    @Test func selectionRejectsLowConfidenceFace() {
        #expect(throws: FacePresentationError.self) {
            try FaceCandidateSelector.primary(from: [candidate(confidence: 0.1)], options: .skinLabs)
        }
    }

    @Test func selectionRejectsSmallFace() {
        let small = FaceCandidate(boundingBox: CGRect(x: 0.45, y: 0.45, width: 0.1, height: 0.1), confidence: 0.9, hasLandmarks: true)
        #expect(throws: FacePresentationError.self) {
            try FaceCandidateSelector.primary(from: [small], options: .skinLabs)
        }
    }

    @Test func selectionAcceptsCenteredLargeFace() throws {
        let selected = try FaceCandidateSelector.primary(from: [candidate()], options: .skinLabs)
        #expect(selected.boundingBox == candidate().boundingBox)
    }

    @Test func selectionPrefersCenteredCandidate() throws {
        let edge = FaceCandidate(boundingBox: CGRect(x: 0.04, y: 0.3, width: 0.32, height: 0.4), confidence: 0.92, hasLandmarks: true)
        let center = candidate(confidence: 0.88)
        let selected = try FaceCandidateSelector.primary(from: [edge, center], options: .skinLabs)
        #expect(selected == center)
    }

    @Test func selectionRejectsEdgeClippedPrimary() {
        let edge = FaceCandidate(boundingBox: CGRect(x: 0.005, y: 0.25, width: 0.5, height: 0.55), confidence: 0.95, hasLandmarks: true)
        #expect(throws: FacePresentationError.self) {
            try FaceCandidateSelector.primary(from: [edge], options: .skinLabs)
        }
    }

    @Test func selectionRejectsAmbiguousProminentFaces() {
        let first = FaceCandidate(boundingBox: CGRect(x: 0.16, y: 0.27, width: 0.32, height: 0.42), confidence: 0.9, hasLandmarks: true)
        let second = FaceCandidate(boundingBox: CGRect(x: 0.52, y: 0.27, width: 0.32, height: 0.42), confidence: 0.9, hasLandmarks: true)
        var options = FacePresentationOptions.skinLabs
        options.ambiguityScoreTolerance = 0.2
        #expect(throws: FacePresentationError.self) {
            try FaceCandidateSelector.primary(from: [first, second], options: options)
        }
    }

    @Test func landmarksIncreaseOtherwiseEqualCandidateScore() {
        let box = CGRect(x: 0.3, y: 0.3, width: 0.4, height: 0.45)
        let plain = FaceCandidate(boundingBox: box, confidence: 0.8, hasLandmarks: false)
        let landmarked = FaceCandidate(boundingBox: box, confidence: 0.8, hasLandmarks: true)
        #expect(FaceCandidateSelector.score(landmarked) > FaceCandidateSelector.score(plain))
    }

    @Test func cropUsesThreeByFourAspect() throws {
        let crop = try FaceCropGeometry.cropRect(around: faceRect(), imageSize: size, options: .skinLabs)
        #expect(close(crop.width / crop.height, 0.75, tolerance: 0.002))
    }

    @Test func cropContainsFaceCenter() throws {
        let face = faceRect()
        let crop = try FaceCropGeometry.cropRect(around: face, imageSize: size, options: .skinLabs)
        #expect(crop.contains(CGPoint(x: face.midX, y: face.midY)))
    }

    @Test func cropPreservesForeheadPadding() throws {
        let face = faceRect()
        let crop = try FaceCropGeometry.cropRect(around: face, imageSize: size, options: .skinLabs)
        #expect(crop.minY < face.minY)
    }

    @Test func cropPreservesChinPadding() throws {
        let face = faceRect()
        let crop = try FaceCropGeometry.cropRect(around: face, imageSize: size, options: .skinLabs)
        #expect(crop.maxY > face.maxY)
    }

    @Test func wideRectExpandsVerticallyForAspect() {
        let input = CGRect(x: 0, y: 0, width: 800, height: 500)
        let output = FaceCropGeometry.expanded(input, toAspectRatio: 0.8)
        #expect(close(output.height, 1_000))
        #expect(close(output.midY, input.midY))
    }

    @Test func tallRectExpandsHorizontallyForAspect() {
        let input = CGRect(x: 0, y: 0, width: 300, height: 1_000)
        let output = FaceCropGeometry.expanded(input, toAspectRatio: 0.8)
        #expect(close(output.width, 800))
        #expect(close(output.midX, input.midX))
    }

    @Test func clampShiftsLeftOverflowIntoBounds() {
        let output = FaceCropGeometry.clampedPreservingSize(CGRect(x: -20, y: 20, width: 80, height: 90), inside: CGRect(x: 0, y: 0, width: 200, height: 200))
        #expect(output.minX == 0)
        #expect(output.width == 80)
    }

    @Test func clampShiftsRightOverflowIntoBounds() {
        let output = FaceCropGeometry.clampedPreservingSize(CGRect(x: 160, y: 20, width: 80, height: 90), inside: CGRect(x: 0, y: 0, width: 200, height: 200))
        #expect(output.maxX == 200)
        #expect(output.width == 80)
    }

    @Test func clampReducesOversizedRectToBounds() {
        let output = FaceCropGeometry.clampedPreservingSize(CGRect(x: -20, y: -20, width: 300, height: 400), inside: CGRect(x: 0, y: 0, width: 200, height: 200))
        #expect(output == CGRect(x: 0, y: 0, width: 200, height: 200))
    }

    @Test func centroidReturnsNilForMissingLandmark() {
        #expect(FaceRegionDeriver.centroid([]) == nil)
    }

    @Test func centroidAveragesLandmarkPoints() throws {
        let center = try #require(FaceRegionDeriver.centroid([CGPoint(x: 10, y: 20), CGPoint(x: 30, y: 40)]))
        #expect(center == CGPoint(x: 20, y: 30))
    }

    @Test func regionDerivationProvidesCoreBackendRegions() {
        let result = derivedRegions()
        #expect(result.points[.forehead] != nil)
        #expect(result.points[.leftCheek] != nil)
        #expect(result.points[.rightCheek] != nil)
        #expect(result.points[.nose] != nil)
        #expect(result.points[.chin] != nil)
    }

    @Test func regionDerivationCreatesSeparateUnderEyes() {
        let result = derivedRegions()
        #expect(result.points[.leftUnderEye] != nil)
        #expect(result.points[.rightUnderEye] != nil)
        #expect(result.points[.underEyes] == nil)
    }

    @Test func anatomicalLeftRemainsDistinctFromRight() throws {
        let result = derivedRegions()
        let left = try #require(result.points[.leftUnderEye])
        let right = try #require(result.points[.rightUnderEye])
        #expect(left.x > right.x)
    }

    @Test func missingEyeLandmarksKeepCheeksBelowTheEyeLine() throws {
        let result = FaceRegionDeriver.derive(
            faceRect: faceRect(),
            cropRect: CGRect(x: 100, y: 300, width: 800, height: 1_000),
            landmarks: FaceLandmarkMap(points: [:]),
            minimumReliability: 0.5
        )
        let leftCheek = try #require(result.points[.leftCheek])
        let faceTopInCrop = (faceRect().minY - 300) / 1_000
        #expect(leftCheek.y > faceTopInCrop + 0.2)
    }

    @Test func missingLandmarksUseLowerReliabilityFallbacks() throws {
        let result = FaceRegionDeriver.derive(
            faceRect: faceRect(),
            cropRect: CGRect(x: 100, y: 150, width: 800, height: 1_000),
            landmarks: FaceLandmarkMap(points: [:]),
            minimumReliability: 0.5
        )
        #expect(try #require(result.reliabilities[.nose]) < 0.7)
        #expect(try #require(result.reliabilities[.chin]) < 0.7)
    }

    @Test func reliabilityThresholdRemovesFallbacks() {
        let result = FaceRegionDeriver.derive(
            faceRect: faceRect(),
            cropRect: CGRect(x: 100, y: 150, width: 800, height: 1_000),
            landmarks: FaceLandmarkMap(points: [:]),
            minimumReliability: 0.8
        )
        #expect(result.points[.nose] == nil)
        #expect(result.points[.chin] == nil)
    }

    @Test func displayedPointSupportsAspectFit() throws {
        let point = try #require(FaceCoordinateConverter.displayedPoint(
            NormalizedFacePoint(x: 0.5, y: 0.5),
            imageSize: CGSize(width: 400, height: 500),
            containerSize: CGSize(width: 400, height: 600),
            mode: .aspectFit
        ))
        #expect(point == CGPoint(x: 200, y: 300))
    }

    @Test func displayedPointCanMirrorPresentationOnly() throws {
        let point = try #require(FaceCoordinateConverter.displayedPoint(
            NormalizedFacePoint(x: 0.2, y: 0.5),
            imageSize: CGSize(width: 400, height: 500),
            containerSize: CGSize(width: 400, height: 500),
            mode: .aspectFit,
            mirrored: true
        ))
        #expect(close(point.x, 320))
    }

    @Test(.enabled(if: faceFixtureAvailable, "Local celebrity_face_dataset photo not present")) func segmentationFailureFallsBackToCropPresentation() async throws {
        let crop = try await fixturePresentation()
        let resolved = FaceSegmentationFallback.resolved(
            crop: crop,
            segmentation: .failure(FacePresentationError.segmentationUnavailable)
        )
        #expect(resolved.extractionMode == .faceCrop)
        #expect(resolved.displayImage === crop.displayImage)
    }

    @Test(.enabled(if: faceFixtureAvailable, "Local celebrity_face_dataset photo not present")) func cacheReusesProcessedPresentation() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let cache = FacePresentationCache(directory: directory)
        let key = cacheKey(scanID: "reuse")
        let presentation = try await fixturePresentation()
        await cache.insert(presentation, for: key)

        let reused = await cache.value(for: key)

        #expect(reused?.processingVersion == presentation.processingVersion)
        #expect(reused?.regionPoints == presentation.regionPoints)
    }

    @Test(.enabled(if: faceFixtureAvailable, "Local celebrity_face_dataset photo not present")) func cacheInvalidationRemovesScanPresentation() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let cache = FacePresentationCache(directory: directory)
        let key = cacheKey(scanID: "delete-me")
        await cache.insert(try await fixturePresentation(), for: key)

        await cache.invalidate(scanID: "delete-me")

        let invalidated = await cache.value(for: key)
        #expect(invalidated == nil)
    }

    @Test(.enabled(if: faceFixtureAvailable, "Local celebrity_face_dataset photo not present")) func localFixtureDecodesWithOrientationMetadata() async throws {
        let url = fixtureURL()
        let source = try await FacePresentationSourceLoader.load(url: url, maximumPixelDimension: 900)
        #expect(source.image.width <= 900)
        #expect(source.image.height <= 900)
        #expect(source.orientation == .up)
    }

    @Test(.enabled(if: faceFixtureAvailable, "Local celebrity_face_dataset photo not present")) func localFixtureRunsFullVisionCropPipeline() async throws {
        let source = try await FacePresentationSourceLoader.load(url: fixtureURL(), maximumPixelDimension: 1_200)
        var options = FacePresentationOptions.skinLabs
        options.enablesSegmentation = false
        let result: ProcessedFacePresentation
        do {
            result = try await VisionFacePresentationProcessor.shared.process(
                image: source.image,
                orientation: source.orientation,
                options: options
            )
        } catch let error as NSError where error.domain == "com.apple.Vision" && error.code == 9 {
            // Some simulator runtimes do not expose a Vision inference context. The same fixture
            // continues through the full pipeline on supported simulator runtimes and devices.
            return
        }
        #expect(result.extractionMode == .faceCrop)
        #expect(close(Double(result.displayImage.width) / Double(result.displayImage.height), 0.75, tolerance: 0.01))
        #expect(result.regionPoints[.nose]?.isValid == true)
        #expect(result.faceConfidence >= options.minimumFaceConfidence)
    }

    private func candidate(confidence: Double = 0.9) -> FaceCandidate {
        FaceCandidate(boundingBox: CGRect(x: 0.28, y: 0.25, width: 0.44, height: 0.5), confidence: confidence, hasLandmarks: true)
    }

    private func faceRect() -> CGRect {
        CGRect(x: 300, y: 500, width: 400, height: 700)
    }

    private func derivedRegions() -> DerivedFaceRegions {
        FaceRegionDeriver.derive(
            faceRect: faceRect(),
            cropRect: CGRect(x: 100, y: 300, width: 800, height: 1_000),
            landmarks: FaceLandmarkMap(points: [
                .leftEye: [CGPoint(x: 610, y: 720), CGPoint(x: 650, y: 720)],
                .rightEye: [CGPoint(x: 350, y: 720), CGPoint(x: 390, y: 720)],
                .leftEyebrow: [CGPoint(x: 630, y: 650)],
                .rightEyebrow: [CGPoint(x: 370, y: 650)],
                .nose: [CGPoint(x: 500, y: 830)],
                .outerLips: [CGPoint(x: 470, y: 1_000), CGPoint(x: 530, y: 1_000)],
                .faceContour: [CGPoint(x: 500, y: 1_180)]
            ]),
            minimumReliability: 0.5
        )
    }

    private func fixtureURL() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("celebrity_face_dataset/images/Ryan_Reynolds/candidate_1.jpg")
    }

    private func fixturePresentation() async throws -> ProcessedFacePresentation {
        let source = try await FacePresentationSourceLoader.load(url: fixtureURL(), maximumPixelDimension: 600)
        return ProcessedFacePresentation(
            displayImage: source.image,
            croppedFaceImage: source.image,
            segmentedImage: nil,
            sourcePixelSize: CGSize(width: source.image.width, height: source.image.height),
            orientedPixelSize: CGSize(width: source.image.width, height: source.image.height),
            faceRectInOrientedPixels: CGRect(x: 100, y: 100, width: 300, height: 350),
            cropRectInOrientedPixels: CGRect(x: 0, y: 0, width: source.image.width, height: source.image.height),
            regionPoints: [.nose: NormalizedFacePoint(x: 0.5, y: 0.5)],
            regionReliabilities: [.nose: 0.9],
            faceConfidence: 0.9,
            extractionMode: .faceCrop,
            processingVersion: VisionFacePresentationProcessor.processingVersion
        )
    }

    private func cacheKey(scanID: String) -> FacePresentationCacheKey {
        FacePresentationCacheKey(
            scanID: scanID,
            sourceIdentifier: fixtureURL().absoluteString,
            orientationRawValue: CGImagePropertyOrientation.up.rawValue,
            processingVersion: VisionFacePresentationProcessor.processingVersion,
            segmentationEnabled: true
        )
    }

    private func close(_ lhs: CGFloat, _ rhs: CGFloat, tolerance: CGFloat = 0.001) -> Bool {
        abs(lhs - rhs) <= tolerance
    }

    private func close(_ lhs: Double, _ rhs: Double, tolerance: Double = 0.001) -> Bool {
        abs(lhs - rhs) <= tolerance
    }
}

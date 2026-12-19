import XCTest
import UIKit
@testable import Flapse

final class FrameAlignerTests: XCTestCase {
    func testStructuralReferenceJoinsLocallyAccurateSegmentsWithoutReplacingThem() throws {
        let local: [CGAffineTransform?] = [.identity, .init(translationX: -0.06, y: 0.02), nil,
                                           .init(translationX: 0.04, y: -0.05)]
        let links: [CGAffineTransform?] = [.init(translationX: 0.13, y: 0), .init(translationX: -0.11, y: 0.08)]
        let joined = FrameAligner.joinedSceneSegments(local, starts: [0, 2], links: links)
        XCTAssertEqual(try XCTUnwrap(joined[1]).tx, 0.07, accuracy: 0.0001)
        XCTAssertEqual(try XCTUnwrap(joined[2]).tx, -0.11, accuracy: 0.0001)
        XCTAssertEqual(try XCTUnwrap(joined[3]).ty, 0.03, accuracy: 0.0001)
        XCTAssertEqual(FrameAligner.joinedSceneSegments(local, starts: [0, 2], links: [nil, links[1]]), local)
        XCTAssertEqual(FrameAligner.joinedSceneSegments(local, starts: [0, 2],
            links: [links[0], .init(translationX: 0.41, y: 0)]), local)
    }

    func testBabyLocksToRepeatedTargetAndDoesNotSubstituteAnAdult() {
        // First frame is the father, fourth frame is the mother, and the
        // intended subject switches sides in the mixed photos.
        let identities = [[0], [1], [0, 1], [2], [1, 2], [2, 1], [1]]
        let evidence = [[false], [true], [false, false], [false], [true, false], [false, true], [true]]
        let selected = FrameAligner.faceSelections(evidence: evidence, subject: .baby) { a, b in
            identities[a.frame][a.index] == identities[b.frame][b.index] ? 0.24 : 0.92
        }
        XCTAssertEqual(selected, [nil, 0, 1, nil, 0, 1, 0])
    }

    func testBabyRejectsTwoCompetingYoungSubjectsAndNearTies() {
        let tied = FrameAligner.faceSelections(evidence: [[true], [true], [true, true]], subject: .baby) { _, _ in 0.96 }
        XCTAssertEqual(tied, [nil, nil, nil])
        let uncertain = FrameAligner.faceSelections(evidence: [[true], [false, false]], subject: .child) { _, candidate in
            candidate.index == 0 ? 0.32 : 0.35
        }
        XCTAssertEqual(uncertain, [0, nil])
    }

    func testPortraitUsesSoloReferenceInMixedPhotosRatherThanFaceSize() {
        let identities = [[0], [0], [1, 0], [1], [0, 1]]
        let selected = FrameAligner.faceSelections(
            evidence: identities.map { $0.map { _ in false } }, subject: .face
        ) { a, b in identities[a.frame][a.index] == identities[b.frame][b.index] ? 0.20 : 0.9 }
        XCTAssertEqual(selected, [0, 0, 1, nil, 0])
    }

    private func pattern(offsetX: CGFloat, offsetY: CGFloat) -> Data {
        let size = CGSize(width: 480, height: 640)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let image = UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            UIColor.black.setFill()
            UIRectFill(CGRect(origin: .zero, size: size))
            let c = ctx.cgContext
            UIColor.white.setFill()
            c.fill(CGRect(x: 210 + offsetX, y: 210 + offsetY, width: 60, height: 60))
            UIColor(white: 0.55, alpha: 1).setFill()
            c.fillEllipse(in: CGRect(x: 140 + offsetX, y: 330 + offsetY, width: 60, height: 60))
            UIColor.white.setFill()
            c.fill(CGRect(x: 300 + offsetX, y: 380 + offsetY, width: 34, height: 110))
        }
        return image.jpegData(compressionQuality: 0.95)!
    }

    func test_translationOffset_detectsKnownShift_withConsistentSign() {
        let reference = pattern(offsetX: 0, offsetY: 0)
        let target = pattern(offsetX: 48, offsetY: 64)

        guard let offset = FrameAligner.translationOffset(targetData: target, referenceData: reference) else {
            return XCTFail("Kayıt (registration) bir öteleme döndürmeliydi")
        }

        XCTAssertEqual(offset.width, -0.1, accuracy: 0.035)
        XCTAssertEqual(offset.height, 0.1, accuracy: 0.035)
    }

    func test_translationOffset_identicalFrames_isNearZero() {
        let reference = pattern(offsetX: 0, offsetY: 0)

        guard let offset = FrameAligner.translationOffset(targetData: reference, referenceData: reference) else {
            return XCTFail("Aynı kare için öteleme sıfıra yakın olmalı")
        }

        XCTAssertEqual(offset.width, 0, accuracy: 0.02)
        XCTAssertEqual(offset.height, 0, accuracy: 0.02)
    }

    func testSceneTransformDetectsKnownShiftInUIKitCoordinates() {
        let reference = pattern(offsetX: 0, offsetY: 0)
        let target = pattern(offsetX: 48, offsetY: 64)

        guard let transform = FrameAligner.sceneTransform(
            targetData: target,
            referenceData: reference
        ) else {
            return XCTFail("Sahne eşleşmesi bir dönüşüm üretmeliydi")
        }

        XCTAssertEqual(transform.tx, -0.1, accuracy: 0.04)
        XCTAssertEqual(transform.ty, -0.1, accuracy: 0.04)
        XCTAssertEqual(hypot(transform.a, transform.b), 1, accuracy: 0.08)
        XCTAssertEqual(hypot(transform.c, transform.d), 1, accuracy: 0.08)
    }

    func testNormalizedSceneShiftDoesNotGrowWhenCanvasAspectChanges() {
        let normalized = CGAffineTransform(translationX: -0.1, y: 0.08)
        let portrait = FrameAligner.canvasTransform(
            from: normalized,
            canvas: CGSize(width: 1080, height: 1920)
        )
        let landscape = FrameAligner.canvasTransform(
            from: normalized,
            canvas: CGSize(width: 1920, height: 1080)
        )

        XCTAssertEqual(portrait.tx, -108, accuracy: 0.001)
        XCTAssertEqual(portrait.ty, 153.6, accuracy: 0.001)
        XCTAssertEqual(landscape.tx, -192, accuracy: 0.001)
        XCTAssertEqual(landscape.ty, 86.4, accuracy: 0.001)
    }

    func testCoupleMatchingMirrorsOnlyWhenCrossedIdentityCostIsLower() {
        XCTAssertTrue(FrameAligner.shouldMirror(sameDistance: 1.2, mirroredDistance: 0.3))
        XCTAssertFalse(FrameAligner.shouldMirror(sameDistance: 0.3, mirroredDistance: 1.2))
        XCTAssertFalse(FrameAligner.shouldMirror(sameDistance: 0.31, mirroredDistance: 0.30))
    }

    func testCoupleModeDoesNotProduceGeometricAnchor() {
        XCTAssertNil(FrameAligner.anchor(in: pattern(offsetX: 0, offsetY: 0), subject: .group))
    }

    func testSceneModeUsesRegistrationInsteadOfSubjectAnchor() {
        XCTAssertNil(FrameAligner.anchor(in: pattern(offsetX: 0, offsetY: 0), subject: .scene))
    }

    func testPetFaceUsesTheSameNoseWithOneEyeOccluded() throws {
        let size = CGSize(width: 920, height: 1300)
        let nose = PetFaceLandmarks.Point(location: CGPoint(x: 0.71, y: 0.46), confidence: 0.93)
        let left = PetFaceLandmarks.Point(location: CGPoint(x: 0.63, y: 0.40), confidence: 0.87)
        let right = PetFaceLandmarks.Point(location: CGPoint(x: 0.79, y: 0.40), confidence: 0.88)
        let frontal = try XCTUnwrap(PetFaceLandmarks.geometry([.nose: nose, .leftEye: left, .rightEye: right], frameSize: size))
        let profile = try XCTUnwrap(PetFaceLandmarks.geometry([.nose: nose, .leftEye: left], frameSize: size))
        XCTAssertEqual(frontal.nose, nose.location)
        XCTAssertEqual(profile.nose, frontal.nose)
        XCTAssertEqual(profile.height, frontal.height, accuracy: 0.0001)
        XCTAssertNil(profile.roll, "A single eye is not evidence of rotation")
    }

    func testTwoVisiblePetsAreAmbiguousButDuplicateDetectionsAreNot() {
        let cat = CGRect(x: 0.02, y: 0.03, width: 0.49, height: 0.79)
        let duplicate = CGRect(x: 0.04, y: 0.05, width: 0.44, height: 0.75)
        let behind = CGRect(x: 0.58, y: 0.37, width: 0.36, height: 0.53)
        XCTAssertFalse(PetFaceLandmarks.hasDistinctAnimals([cat, duplicate]))
        XCTAssertTrue(PetFaceLandmarks.hasDistinctAnimals([behind, cat]))
    }

    func testPetFaceRejectsScaleWithoutAnatomicalSupportAndHandlesReversedEyeOrdering() throws {
        let size = CGSize(width: 920, height: 1300)
        let nose = PetFaceLandmarks.Point(location: CGPoint(x: 0.6, y: 0.48), confidence: 0.91)
        let left = PetFaceLandmarks.Point(location: CGPoint(x: 0.52, y: 0.38), confidence: 0.8)
        let right = PetFaceLandmarks.Point(location: CGPoint(x: 0.68, y: 0.40), confidence: 0.8)
        XCTAssertNil(PetFaceLandmarks.geometry([.nose: nose], frameSize: size))
        let normal = try XCTUnwrap(PetFaceLandmarks.geometry([.nose: nose, .leftEye: left, .rightEye: right], frameSize: size))
        let reversed = try XCTUnwrap(PetFaceLandmarks.geometry([.nose: nose, .leftEye: right, .rightEye: left], frameSize: size))
        XCTAssertEqual(normal.roll, reversed.roll)
        XCTAssertEqual(try XCTUnwrap(normal.roll), atan2(0.02, 0.16 * 920 / 1300), accuracy: 0.001)
    }

    func testRecoveredSubjectDoesNotTrackTheStationaryBackgroundInAnUnrelatedFrame() {
        let reference = pattern(offsetX: 0, offsetY: 0)
        let changed = pattern(offsetX: 100, offsetY: 30)
        let anchor = FrameAnchor(center: CGPoint(x: 0.14, y: 0.15), height: 0.13, roll: 0)
        let result = FrameAligner.recoveredSubjectAnchors([anchor, nil, anchor], frames: [reference, changed, reference])
        XCTAssertNil(result[1], "The anchor neighborhood is blank, even when other regions can register.")
    }

    func testCoveringScaleAccountsForRotationAndOffCenterSource() {
        let image = CGSize(width: 340, height: 260)
        let canvas = CGSize(width: 240, height: 310)
        let source = CGPoint(x: 215, y: 116)
        let target = CGPoint(x: 117, y: 144)
        let angle = 0.22
        let scale = TimelapseFrameLayout.coveringScale(image: image, canvas: canvas, source: source, target: target, roll: angle)
        let transform = CGAffineTransform(translationX: -source.x, y: -source.y)
            .concatenating(CGAffineTransform(scaleX: scale, y: scale))
            .concatenating(CGAffineTransform(rotationAngle: angle))
            .concatenating(CGAffineTransform(translationX: target.x, y: target.y))
        let tolerance = CGRect(origin: .zero, size: image).insetBy(dx: -0.01, dy: -0.01)
        let corners = [CGPoint.zero, CGPoint(x: canvas.width, y: 0),
                       CGPoint(x: 0, y: canvas.height), CGPoint(x: canvas.width, y: canvas.height)]
        XCTAssertTrue(corners.allSatisfy { tolerance.contains($0.applying(transform.inverted())) })
        XCTAssertEqual(source.applying(transform).x, target.x, accuracy: 0.001)
        XCTAssertEqual(source.applying(transform).y, target.y, accuracy: 0.001)
    }

    func testPlaneRegistrationUsesCornersAndRejectsAnUnrelatedShape() throws {
        let reference = PlanarSubjectRegistration.Surface(corners: [
            CGPoint(x: 0.18, y: 0.20), CGPoint(x: 0.82, y: 0.20),
            CGPoint(x: 0.82, y: 0.80), CGPoint(x: 0.18, y: 0.80)
        ], confidence: 1)
        let move = CGAffineTransform(translationX: -0.5, y: -0.5)
            .concatenating(CGAffineTransform(rotationAngle: 0.12).scaledBy(x: 0.91, y: 0.91))
            .concatenating(CGAffineTransform(translationX: 0.56, y: 0.44))
        let moved = PlanarSubjectRegistration.Surface(corners: reference.corners.map { $0.applying(move) }, confidence: 1)
        let correct = try XCTUnwrap(PlanarSubjectRegistration.estimate(reference: reference, target: moved))
        for (before, after) in zip(reference.corners, moved.corners) {
            XCTAssertEqual(before.x, after.applying(correct).x, accuracy: 0.0001)
            XCTAssertEqual(before.y, after.applying(correct).y, accuracy: 0.0001)
        }
        let narrower = PlanarSubjectRegistration.Surface(corners: reference.corners.map {
            CGPoint(x: 0.50 + ($0.x - 0.50) * 0.60, y: $0.y)
        }, confidence: 1)
        XCTAssertNil(PlanarSubjectRegistration.estimate(reference: reference, target: narrower))
    }

    func testProjectivePlaneMovesAllFourCornersAndRejectsDegenerateOutlines() throws {
        let source = PlanarSubjectRegistration.Surface(corners: [
            .zero, CGPoint(x: 1, y: 0), CGPoint(x: 1, y: 1), CGPoint(x: 0, y: 1)
        ], confidence: 1)
        let desired = PlanarSubjectRegistration.Surface(corners: [
            CGPoint(x: 0.12, y: 0.08), CGPoint(x: 0.81, y: 0.15),
            CGPoint(x: 0.96, y: 0.90), CGPoint(x: 0.04, y: 0.78)
        ], confidence: 1)
        let result = try XCTUnwrap(PlanarSubjectRegistration.projection(reference: desired, target: source))
        for (estimated, vertex) in zip(result.imageCorners, desired.corners) {
            XCTAssertEqual(estimated.x, vertex.x, accuracy: 0.0001)
            XCTAssertEqual(estimated.y, vertex.y, accuracy: 0.0001)
        }
        let empty = PlanarSubjectRegistration.Surface(corners: Array(repeating: .zero, count: 4), confidence: 1)
        XCTAssertNil(PlanarSubjectRegistration.projection(reference: desired, target: empty))
    }

    func testSceneTransformsTrackGradualMotionBeyondFirstFrameOverlap() {
        let frames = (0..<5).map { pattern(offsetX: CGFloat($0 * 24), offsetY: 0) }
        let transforms = FrameAligner.sceneTransforms(for: frames, keyframeInterval: 2)

        XCTAssertEqual(transforms.count, frames.count)
        XCTAssertEqual(transforms[0]?.tx ?? 1, 0, accuracy: 0.001)
        XCTAssertNotNil(transforms[4])
        XCTAssertLessThan(transforms[4]?.tx ?? 0, -0.12)
        XCTAssertLessThanOrEqual(abs(transforms[4]?.ty ?? 1), 0.05)
    }

    func testPropagatedAnimalAnchorPreservesSemanticScaleAcrossTranslation() {
        let reference = FrameAnchor(
            center: CGPoint(x: 0.45, y: 0.40),
            height: 0.16,
            roll: 0.05,
            confidence: 0.9
        )
        let recovered = FrameAligner.propagatedAnchor(
            reference,
            targetToReference: CGAffineTransform(translationX: -0.10, y: 0.04)
        )

        XCTAssertEqual(recovered?.center.x ?? 0, 0.55, accuracy: 0.001)
        XCTAssertEqual(recovered?.center.y ?? 0, 0.36, accuracy: 0.001)
        XCTAssertEqual(recovered?.height ?? 0, 0.16, accuracy: 0.001)
        XCTAssertEqual(recovered?.roll ?? 0, 0.05, accuracy: 0.001)
        XCTAssertEqual(recovered?.confidence ?? 0, 0.585, accuracy: 0.001)
    }

    func testPropagatedAnimalAnchorAccountsForScaleAndRotation() {
        let reference = FrameAnchor(
            center: CGPoint(x: 0.5, y: 0.5),
            height: 0.20,
            roll: 0.10,
            confidence: 1
        )
        let transform = CGAffineTransform(rotationAngle: 0.08).scaledBy(x: 0.8, y: 0.8)
        let recovered = FrameAligner.propagatedAnchor(reference, targetToReference: transform)

        XCTAssertEqual(recovered?.height ?? 0, 0.25, accuracy: 0.001)
        XCTAssertEqual(recovered?.roll ?? 0, 0.02, accuracy: 0.001)
    }

    func testManualApplyToAllTracksSelectedRegionAcrossTranslatedFrame() {
        let reference = pattern(offsetX: 0, offsetY: 0)
        let target = pattern(offsetX: 48, offsetY: 64)
        let selected = ManualAlignment(
            center: CGPoint(x: 0.5, y: 0.375),
            zoom: 1.25,
            rotation: 7
        )

        let matches = FrameAligner.manualAlignmentMatches(
            frames: [reference, target],
            referenceIndex: 0,
            selected: selected
        )

        XCTAssertEqual(matches.count, 2)
        XCTAssertEqual(matches[0], selected)
        XCTAssertEqual(matches[1]?.center.x ?? 0, 0.60, accuracy: 0.05)
        XCTAssertEqual(matches[1]?.center.y ?? 0, 0.475, accuracy: 0.05)
        XCTAssertEqual(matches[1]?.zoom ?? 0, selected.zoom, accuracy: 0.001)
        XCTAssertEqual(matches[1]?.rotation ?? 0, selected.rotation, accuracy: 0.001)
    }

    func testManualApplyToAllDoesNotInventMatchForUnrelatedBlankFrame() {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let unrelated = UIGraphicsImageRenderer(
            size: CGSize(width: 480, height: 640),
            format: format
        ).image { _ in
            UIColor.red.setFill()
            UIRectFill(CGRect(x: 0, y: 0, width: 480, height: 640))
        }.jpegData(compressionQuality: 0.95)!

        let matches = FrameAligner.manualAlignmentMatches(
            frames: [pattern(offsetX: 0, offsetY: 0), unrelated],
            referenceIndex: 0,
            selected: ManualAlignment(center: CGPoint(x: 0.5, y: 0.375), zoom: 1)
        )

        XCTAssertNil(matches[1])
    }

    func testManualSelectionConfirmsKnownRegistrationOnlyAtTheMatchingPatch() throws {
        let reference = try XCTUnwrap(UIImage(data: pattern(offsetX: 0, offsetY: 0))?.cgImage)
        let target = try XCTUnwrap(UIImage(data: pattern(offsetX: 48, offsetY: 64))?.cgImage)
        let matcher = try XCTUnwrap(SceneSimilarityMatcher(reference: reference, target: target))
        let selected = CGPoint(x: 0.5, y: 0.375)
        XCTAssertTrue(matcher.confirmsLandmark(
            center: selected, radius: 0.10,
            targetToReference: CGAffineTransform(translationX: -0.10, y: -0.10)
        ))
        XCTAssertFalse(matcher.confirmsLandmark(center: selected, radius: 0.10, targetToReference: .identity))
    }
}

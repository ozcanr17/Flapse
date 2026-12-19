import AVFoundation
import CoreImage
import SwiftData
import UIKit
import XCTest
import Vision
@testable import Flapse

@MainActor
final class MediaQualificationTests: XCTestCase {
    private var fixtures: URL { FileManager.default.temporaryDirectory.appendingPathComponent("qa-media", isDirectory: true) }
    private var output: URL { fixtures.appendingPathComponent("outputs", isDirectory: true) }

    private func requireFixtures() throws {
        guard ProcessInfo.processInfo.environment["FLAPSE_QA_MEDIA"] == "1" else {
            throw XCTSkip("Stage synthetic fixtures in the isolated simulator storage and opt in.")
        }
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
    }

    func testCategoryAlignmentFromDeliberatelyMisalignedPhotos() async throws {
        try requireFixtures()
        let photoCategories = ProjectCategory.allCases.filter { !$0.isVideoMode }
        var results = [String]()
        for category in photoCategories {
            let photo = try source(category)
            let mirror = category == .coupleMode
            let samples = [
                try transformed(photo),
                try transformed(photo, dx: mirror ? 0 : 0.12, dy: mirror ? 0 : -0.07, turn: mirror ? 0 : 0.09, zoom: mirror ? 1 : 1.08, mirror: mirror),
                try transformed(photo, dx: mirror ? 0 : -0.10, dy: mirror ? 0 : 0.06, turn: mirror ? 0 : -0.08, zoom: mirror ? 1 : 0.96)
            ]
            let input = [samples[0], samples[0], samples[1], samples[1], samples[2], samples[2]]
            let frames = input.enumerated().map { index, bytes in
                TimelapseFrame(imageData: bytes, capturedAt: Date(timeIntervalSince1970: 86_400 * Double(index)))
            }
            let subject = AlignmentSubject(category: category)
            var measured: [Double] = []
            for enabled in [false, true] {
                let settings = TimelapseExportSettings(
                    renderSize: CGSize(width: 360, height: 360), framesPerSecond: 4,
                    includesWatermark: false, overlay: .init(showAppMark: false),
                    smartAlignment: enabled, alignmentSubject: subject
                )
                let video = try await TimelapseComposer().makeVideo(from: frames, settings: settings, onProgress: { _ in })
                let points = try await sampleImages(video, frames: [2, 19, 35])
                let result = try points.dropFirst().map { try centerDifference(points[0], $0) }.reduce(0, +) / 2
                try keep(video, as: "\(category.rawValue)-\(enabled ? "on" : "off").mp4")
                measured.append(result)
            }
            let diagnostic = "\(category.rawValue) \(subject.rawValue) \(measured[0]) \(measured[1])"
            results.append(diagnostic)
            XCTAssertGreaterThan(measured[0], 5, "Control pictures should be visibly different: \(diagnostic)")
            XCTAssertLessThan(measured[1], measured[0] * 0.85, "Alignment should measurably reduce drift: \(diagnostic)")
        }
        XCTAssertEqual(results.count, 13)
        try results.joined(separator: "\n").write(to: output.appendingPathComponent("alignment.txt"), atomically: true, encoding: .utf8)
    }

    func testQRDecodesFromRealExportAtPortraitAndWideSizes() async throws {
        try requireFixtures()
        let frames = try [ProjectCategory.plant, .interiorDecor].map { category in
            TimelapseFrame(imageData: try transformed(source(category)), capturedAt: Date.now)
        }
        for size in [CGSize(width: 720, height: 1280), CGSize(width: 720, height: 720), CGSize(width: 720, height: 404)] {
            let name = "outro-\(Int(size.width))x\(Int(size.height))"
            let video = try await TimelapseComposer().makeVideo(from: frames, settings: .init(
                renderSize: size, framesPerSecond: 4, includesWatermark: true
            ), onProgress: { _ in })
            let duration = try await AVURLAsset(url: video).load(.duration).seconds
            let image = try await sampleImages(video, frames: [Int((duration - 0.3) * 30)])[0]
            try XCTUnwrap(UIImage(cgImage: image).pngData()).write(to: output.appendingPathComponent("\(name).png"))
            try keep(video, as: "\(name).mp4")
            let detector = try XCTUnwrap(CIDetector(ofType: CIDetectorTypeQRCode, context: CIContext(options: [.useSoftwareRenderer: true]), options: [CIDetectorAccuracy: CIDetectorAccuracyHigh]))
            let observed = detector.features(in: CIImage(cgImage: image)).compactMap { ($0 as? CIQRCodeFeature)?.messageString }
            XCTAssertEqual(observed, [LegalLinks.appSite.absoluteString], name)
        }
    }

    func testSceneRegistrationUnderStrongCameraMotion() throws {
        try requireFixtures()
        let room = try source(.interiorDecor)
        let art = try contactSheetTile(named: "drawing-contact.png", index: 8)
        let motions: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
            (0.10, -0.08, 11, 0.88),
            (-0.12, 0.07, -13, 1.17),
            (0.14, 0.07, 16, 0.81),
            (-0.11, -0.12, -17, 1.23)
        ]
        let landmarks = [CGPoint(x: 0.33, y: 0.33), CGPoint(x: 0.67, y: 0.33),
                         CGPoint(x: 0.33, y: 0.67), CGPoint(x: 0.67, y: 0.67)]
        var evidence = ["scene roll_degrees scale dx dy raw_error_pct registered_error_pct"]
        var totals: [(Double, Double)] = []
        for (name, image) in [("room", room), ("drawing", art)] {
            let reference = try transformed(image)
            for (dx, dy, degrees, scale) in motions {
                let angle = degrees * .pi / 180
                let target = try transformed(image, dx: dx, dy: dy, turn: angle, zoom: scale)
                let knownMotion = CGAffineTransform(translationX: -0.5, y: -0.5)
                    .concatenating(CGAffineTransform(scaleX: scale, y: scale))
                    .concatenating(CGAffineTransform(rotationAngle: angle))
                    .concatenating(CGAffineTransform(translationX: 0.5 + dx, y: 0.5 + dy))
                let estimated = FrameAligner.sceneTransform(targetData: target, referenceData: reference) ?? .identity
                func averageError(_ correction: CGAffineTransform) -> Double {
                    100 * landmarks.reduce(0) { partial, point in
                        let observed = point.applying(knownMotion).applying(correction)
                        return partial + hypot(observed.x - point.x, observed.y - point.y)
                    } / Double(landmarks.count)
                }
                let raw = averageError(.identity)
                let registered = averageError(estimated)
                evidence.append("\(name) \(degrees) \(scale) \(dx) \(dy) \(raw) \(registered)")
                totals.append((raw, registered))
            }
        }
        try evidence.joined(separator: "\n").write(to: output.appendingPathComponent("strong-scene-motion.txt"), atomically: true, encoding: .utf8)
        XCTAssertLessThan(totals.map(\.1).reduce(0, +), totals.map(\.0).reduce(0, +) * 0.85,
                          evidence.joined(separator: "\n"))
        let unrelated = try transformed(contactSheetTile(named: "cat-views-contact.png", index: 2))
        let roomData = try transformed(room)
        let unmatched = FrameAligner.sceneTransform(targetData: unrelated, referenceData: roomData)
        if let unmatched {
            let center = CGPoint(x: 0.5, y: 0.5)
            let mapped = center.applying(unmatched)
            XCTAssertLessThan(hypot(mapped.x - center.x, mapped.y - center.y), 0.04, "An unrelated photo should not receive a large warp.")
        }
    }

    func testGeneratedCatViewsWithDifferentDistancesAndAngles() async throws {
        try requireFixtures()
        let sources = try (0..<9).map { index in
            TimelapseFrame(imageData: try transformed(contactSheetTile(named: "cat-views-contact.png", index: index)),
                           capturedAt: Date(timeIntervalSince1970: Double(index) * 86_400))
        }
        func noses(in images: [CGImage]) -> [CGPoint?] {
            images.map { image in
                let request = VNDetectAnimalBodyPoseRequest()
                do { try VNImageRequestHandler(cgImage: image).perform([request]) }
                catch { return nil }
                guard let animal = request.results?.first,
                      let nose = try? animal.recognizedPoint(.nose), nose.confidence >= 0.3 else { return nil }
                return CGPoint(x: nose.location.x, y: 1 - nose.location.y)
            }
        }
        var observations: [[CGPoint?]] = []
        for enabled in [false, true] {
            let video = try await TimelapseComposer().makeVideo(
                from: sources,
                settings: .init(renderSize: CGSize(width: 480, height: 480), framesPerSecond: 5, includesWatermark: false,
                                overlay: .init(showAppMark: false), smartAlignment: enabled, alignmentSubject: .animal),
                onProgress: { _ in }
            )
            let images = try await sampleImages(video, frames: (0..<sources.count).map { $0 * 6 + 2 })
            observations.append(noses(in: images))
            try keep(video, as: enabled ? "cat-views-aligned.mp4" : "cat-views-unaligned.mp4")
        }
        let paired = zip(observations[0], observations[1]).compactMap { before, after in
            if let before, let after { return (before, after) }
            return nil as (CGPoint, CGPoint)?
        }
        func scatter(_ points: [CGPoint]) -> CGFloat {
            guard !points.isEmpty else { return 0 }
            let center = CGPoint(x: points.map(\.x).reduce(0, +) / CGFloat(points.count),
                                 y: points.map(\.y).reduce(0, +) / CGFloat(points.count))
            return points.map { hypot($0.x - center.x, $0.y - center.y) }.reduce(0, +) / CGFloat(points.count)
        }
        let before = scatter(paired.map(\.0))
        let after = scatter(paired.map(\.1))
        let found = observations.map { $0.compactMap { $0 }.count }
        let nativeCount = sources.compactMap { FrameAligner.anchor(in: $0.imageData, subject: .animal) }.count
        let evidence = "nose observations on decoded frames (off/on): \(found); paired: \(paired.count); mean normalized deviation: \(before) -> \(after); trusted native face observations: \(nativeCount) of 9\n"
        try evidence.write(to: output.appendingPathComponent("cat-view-alignment.txt"), atomically: true, encoding: .utf8)
        if found == [0, 0] {
            throw XCTSkip("Animal pose is unavailable or undetected on this runtime. Both MP4s were generated for independent visual review.")
        }
        XCTAssertGreaterThanOrEqual(paired.count, 5, evidence)
        XCTAssertGreaterThan(before, 0.045, evidence)
        XCTAssertLessThan(after, before * 0.88, evidence)
    }

    func testAnimalVisionComputeAvailability() throws {
        try requireFixtures()
        let image = try XCTUnwrap(contactSheetTile(named: "cat-views-contact.png", index: 0).cgImage)
        for cpu in [false, true] {
            let request = VNDetectAnimalBodyPoseRequest()
            if cpu {
                for (stage, devices) in (try? request.supportedComputeStageDevices) ?? [:] {
                    if let device = devices.first(where: { if case .cpu = $0 { true } else { false } }) {
                        request.setComputeDevice(device, for: stage)
                    }
                }
            }
            do {
                try VNImageRequestHandler(cgImage: image).perform([request])
                print("ANIMAL_CAPABILITY cpu=\(cpu): \(request.results?.count ?? 0)")
            } catch {
                print("ANIMAL_CAPABILITY cpu=\(cpu): \(error)")
            }
        }
    }

    func testCatExportWithNativeLandmarkMeasurements() async throws {
        try requireFixtures()
        guard ProcessInfo.processInfo.environment["FLAPSE_QA_HOST_PET_ANCHORS"] == "1" else {
            throw XCTSkip("Measure the exported cat fixture with probe-pet-face.swift on macOS first.")
        }
        struct Measurement: Decodable {
            let x: CGFloat
            let y: CGFloat
            let height: CGFloat
            let roll: CGFloat
            let confidence: Float
        }
        let measurements = try JSONDecoder().decode([Measurement?].self, from: Data(
            contentsOf: fixtures.appendingPathComponent("cat-native-macos-anchors.json")
        ))
        let sources = try (0..<9).map { index in
            TimelapseFrame(imageData: try transformed(contactSheetTile(named: "cat-views-contact.png", index: index)),
                           capturedAt: Date(timeIntervalSince1970: Double(index) * 86_400))
        }
        XCTAssertEqual(measurements.count, sources.count)
        XCTAssertGreaterThanOrEqual(measurements.compactMap { $0 }.count, 7)
        let anchors = zip(sources, measurements).reduce(into: [Data: FrameAnchor]()) { result, pair in
            guard let value = pair.1 else { return }
            result[pair.0.imageData] = FrameAnchor(center: CGPoint(x: value.x, y: value.y),
                                                  height: value.height, roll: value.roll, confidence: value.confidence)
        }
        let composer = TimelapseComposer { data, subject, _ in
            subject == .animal ? anchors[data] : nil
        }
        let aligned = try await composer.makeVideo(from: sources, settings: .init(
            renderSize: CGSize(width: 480, height: 480), framesPerSecond: 5, includesWatermark: false,
            overlay: .init(showAppMark: false), smartAlignment: true, alignmentSubject: .animal
        ), onProgress: { _ in })
        let stills = try await sampleImages(aligned, frames: (0..<sources.count).map { $0 * 6 + 2 })
        XCTAssertEqual(stills.count, sources.count)
        try keep(aligned, as: "cat-views-native-anchors-ios-render.mp4")
    }

    func testMissingFaceFrameDoesNotJumpToStationaryBackground() async throws {
        let positions = [CGPoint(x: 0.27, y: 0.37), CGPoint(x: 0.40, y: 0.55), CGPoint(x: 0.56, y: 0.53)]
        let photos = try positions.enumerated().map { index, center in
            try localTrackingFixture(centers: [center], angle: index == 1 ? 0.035 : 0)
        }
        let known = [photos[0]: FrameAnchor(center: positions[0], height: 0.30, roll: 0),
                     photos[2]: FrameAnchor(center: positions[2], height: 0.30, roll: 0)]
        let composer = TimelapseComposer { data, _, _ in known[data] }
        let video = try await composer.makeVideo(
            from: photos.map { TimelapseFrame(imageData: $0, capturedAt: .now) },
            settings: .init(renderSize: CGSize(width: 320, height: 320), framesPerSecond: 5,
                            includesWatermark: false, overlay: .init(showAppMark: false),
                            smartAlignment: true, alignmentSubject: .animal),
            onProgress: { _ in }
        )
        defer { try? FileManager.default.removeItem(at: video) }
        let images = try await sampleImages(video, frames: [2, 8, 14])
        let markers = try images.map { try markerCenter(in: $0) }
        let error = hypot(markers[1].x - markers[0].x, markers[1].y - markers[0].y)
        print("Missing-face MP4 drift: \(error); marker centers: \(markers)")
        if ProcessInfo.processInfo.environment["FLAPSE_QA_MEDIA"] == "1" {
            try requireFixtures()
            try "missing-face MP4 drift=\(error); centers=\(markers)\n"
                .write(to: output.appendingPathComponent("subject-gap-drift.txt"), atomically: true, encoding: .utf8)
            try keep(video, as: "subject-gap-aligned.mp4")
        }
        XCTAssertLessThan(error, 0.032, "The unstabilized middle frame should not jump: \(markers)")
    }

    func testLocalTrackingRejectsDuplicatedSubjects() throws {
        let subject = CGPoint(x: 0.50, y: 0.50)
        let one = try localTrackingFixture(centers: [subject])
        let two = try localTrackingFixture(centers: [CGPoint(x: 0.32, y: 0.50), CGPoint(x: 0.68, y: 0.50)])
        let reference = try XCTUnwrap(UIImage(data: one)?.cgImage)
        let target = try XCTUnwrap(UIImage(data: two)?.cgImage)
        let matcher = try XCTUnwrap(SceneSimilarityMatcher(reference: reference, target: target))
        guard case .ambiguous = matcher.matchLandmark(center: subject, radius: 0.114, preferred: nil) else {
            return XCTFail("Two comparable local peaks should be detected as ambiguous, not as a unique match.")
        }
        let anchor = FrameAnchor(center: subject, height: 0.30, roll: 0)
        let track = FrameAligner.recoveredSubjectAnchors([anchor, nil, anchor], frames: [one, two, one])
        XCTAssertNil(track[1], "Matching two equivalent local patches is not proof of identity")
    }

    private func localTrackingFixture(centers: [CGPoint], angle: CGFloat = 0) throws -> Data {
        let side: CGFloat = 480
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let image = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { context in
            let cg = context.cgContext
            // A more textured, stationary background wins whole-scene matching.
            for y in 0..<24 {
                for x in 0..<24 {
                    let seed = x * 37 + y * 59 + x * y * 23
                    let shade = CGFloat(65 + seed % 93) / 255
                    UIColor(white: shade, alpha: 1).setFill()
                    cg.fill(CGRect(x: x * 20, y: y * 20, width: 20, height: 20))
                }
            }
            for point in centers {
                cg.saveGState()
                cg.translateBy(x: point.x * side, y: point.y * side)
                cg.rotate(by: angle)
                UIColor(red: 0.19, green: 0.33, blue: 0.57, alpha: 1).setFill()
                cg.fill(CGRect(x: -66, y: -66, width: 132, height: 132))
                let patches: [(CGRect, CGFloat)] = [
                    (CGRect(x: -52, y: -31, width: 28, height: 67), 0.84),
                    (CGRect(x: -32, y: -53, width: 78, height: 19), 0.27),
                    (CGRect(x: 18, y: -18, width: 35, height: 53), 0.75),
                    (CGRect(x: -20, y: 28, width: 42, height: 21), 0.43)
                ]
                for (rect, shade) in patches {
                    UIColor(white: shade, alpha: 1).setFill()
                    cg.fill(rect)
                }
                UIColor.red.setFill()
                cg.fillEllipse(in: CGRect(x: -10, y: -10, width: 20, height: 20))
                cg.restoreGState()
            }
        }
        return try XCTUnwrap(image.jpegData(compressionQuality: 0.94))
    }

    private func markerCenter(in image: CGImage) throws -> CGPoint {
        let width = image.width
        let height = image.height
        var rgba = [UInt8](repeating: 0, count: width * height * 4)
        let rendered = rgba.withUnsafeMutableBytes { bytes -> Bool in
            guard let context = CGContext(data: bytes.baseAddress, width: width, height: height,
                                          bitsPerComponent: 8, bytesPerRow: width * 4,
                                          space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        XCTAssertTrue(rendered)
        var count = 0, xSum = 0, ySum = 0
        for index in 0..<(width * height) {
            if rgba[index * 4] > 200, rgba[index * 4 + 1] < 65, rgba[index * 4 + 2] < 65 {
                count += 1
                xSum += index % width
                ySum += index / width
            }
        }
        XCTAssertGreaterThan(count, 20)
        return CGPoint(x: Double(xSum) / Double(max(count, 1) * width),
                       y: Double(ySum) / Double(max(count, 1) * height))
    }

    func testObservedGrowthIsNotResizedToTheSameHeight() async throws {
        let size = CGSize(width: 320, height: 320)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        func frame(height: CGFloat) throws -> Data {
            let image = UIGraphicsImageRenderer(size: size, format: format).image { _ in
                UIColor(white: 0.22, alpha: 1).setFill()
                UIRectFill(CGRect(origin: .zero, size: size))
                UIColor(white: 0.55, alpha: 1).setFill()
                UIRectFill(CGRect(x: 31, y: 40, width: 30, height: 190))
                UIRectFill(CGRect(x: 255, y: 95, width: 26, height: 143))
                UIColor.green.setFill()
                UIRectFill(CGRect(x: 135, y: 232 - height, width: 42, height: height))
            }
            return try XCTUnwrap(image.jpegData(compressionQuality: 0.96))
        }
        let short = try frame(height: 57)
        let tall = try frame(height: 123)
        let source = [short, tall].map { TimelapseFrame(imageData: $0, capturedAt: .now) }
        let composer = TimelapseComposer { data, _, _ in
            let height: CGFloat = data == short ? 57 : 123
            return FrameAnchor(center: CGPoint(x: 0.49, y: (232 - height * 0.5) / 320), height: height / 320, roll: 0)
        }
        for subject: AlignmentSubject in [.foreground, .body, .belly] {
            let url = try await composer.makeVideo(from: source, settings: .init(
                renderSize: size, framesPerSecond: 5, includesWatermark: false, overlay: .init(showAppMark: false),
                smartAlignment: true, alignmentSubject: subject
            ), onProgress: { _ in })
            defer { try? FileManager.default.removeItem(at: url) }
            let images = try await sampleImages(url, frames: [2, 8])
            let heights = images.map { image -> Int in
                var rgba = [UInt8](repeating: 0, count: image.width * image.height * 4)
                let rendered = rgba.withUnsafeMutableBytes { bytes -> Bool in
                    guard let context = CGContext(data: bytes.baseAddress, width: image.width, height: image.height,
                                                  bitsPerComponent: 8, bytesPerRow: image.width * 4,
                                                  space: CGColorSpaceCreateDeviceRGB(),
                                                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
                    context.draw(image, in: CGRect(origin: .zero, size: size))
                    return true
                }
                XCTAssertTrue(rendered)
                return (0..<image.height).count { y in
                    let offset = (y * image.width + image.width / 2) * 4
                    return rgba[offset + 1] > 150 && rgba[offset] < 100 && rgba[offset + 2] < 100
                }
            }
            XCTAssertLessThanOrEqual(abs(heights[0] - 57), 4, subject.rawValue)
            XCTAssertLessThanOrEqual(abs(heights[1] - 123), 5, subject.rawValue)
        }
    }

    func testChangingJourneysKeepVisibleProgressAfterAlignment() async throws {
        try requireFixtures()
        let motion: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
            (0, 0, 0, 1), (-0.08, 0.05, -0.10, 0.94), (0.09, 0.04, 0.11, 1.09),
            (0.01, -0.08, 0.06, 1.06), (0.08, 0.07, -0.07, 0.92),
            (-0.09, 0, -0.12, 1.11), (-0.04, 0.08, 0.10, 0.91),
            (0.10, -0.04, 0.05, 1.09), (-0.06, -0.07, -0.10, 1)
        ]
        let size = CGSize(width: 360, height: 360)
        var evidence: [String] = []
        for (name, subject) in [("plant", AlignmentSubject.foreground), ("drawing", .auto)] {
            let series = try motion.enumerated().map { index, move in
                let picture = try contactSheetTile(named: "\(name)-contact.png", index: index)
                return TimelapseFrame(imageData: try transformed(picture, dx: move.0, dy: move.1, turn: move.2, zoom: move.3),
                                      capturedAt: Date(timeIntervalSince1970: 86_400 * Double(index)))
            }
            var metrics: [(early: Double, late: Double, potDrift: Double)] = []
            var pageCorners: [[[CGPoint]?]] = []
            for enabled in [false, true] {
                let url = try await TimelapseComposer().makeVideo(from: series, settings: .init(
                    renderSize: size, framesPerSecond: 5, includesWatermark: false, overlay: .init(showAppMark: false),
                    smartAlignment: enabled, alignmentSubject: subject
                ), onProgress: { _ in })
                let images = try await sampleImages(url, frames: series.indices.map { $0 * 6 + 2 })
                let measurements = try images.map { try journeyColors($0, plant: name == "plant") }
                let points = measurements.compactMap(\.pot)
                let mean = points.reduce(CGPoint.zero) { CGPoint(x: $0.x + $1.x, y: $0.y + $1.y) }
                let center = CGPoint(x: mean.x / CGFloat(max(points.count, 1)), y: mean.y / CGFloat(max(points.count, 1)))
                let drift = points.reduce(0) { $0 + hypot($1.x - center.x, $1.y - center.y) } / CGFloat(max(points.count, 1))
                if name == "plant" { XCTAssertEqual(points.count, series.count) }
                if name == "drawing" {
                    pageCorners.append(images.map { image in
                        PlanarSubjectRegistration.candidates(in: image).max { $0.area < $1.area }?.corners
                    })
                }
                metrics.append((measurements[0].progress, measurements[8].progress, Double(drift)))
                try keep(url, as: "changing-\(name)-\(enabled ? "on" : "off").mp4")
            }
            let line = "\(name): off progress=\(metrics[0].early)→\(metrics[0].late), pot drift=\(metrics[0].potDrift); on progress=\(metrics[1].early)→\(metrics[1].late), pot drift=\(metrics[1].potDrift)"
            evidence.append(line)
            XCTAssertGreaterThan(metrics[1].late - metrics[1].early, name == "plant" ? 0.055 : 0.09, line)
            if name == "plant" { XCTAssertLessThan(metrics[1].potDrift, metrics[0].potDrift * 0.70, line) }
            if name == "drawing" {
                let pairs = zip(pageCorners[0], pageCorners[1]).compactMap { off, on -> ([CGPoint], [CGPoint])? in
                    guard let off, let on else { return nil }
                    return (off, on)
                }
                if pairs.count >= 2, let reference = pairs.first {
                    func distance(_ corners: [CGPoint], reference: [CGPoint]) -> CGFloat {
                        zip(corners, reference).reduce(0) { $0 + hypot($1.0.x - $1.1.x, $1.0.y - $1.1.y) } / 4
                    }
                    let off = pairs.reduce(0) { $0 + distance($1.0, reference: reference.0) } / CGFloat(pairs.count)
                    let on = pairs.reduce(0) { $0 + distance($1.1, reference: reference.1) } / CGFloat(pairs.count)
                    evidence.append("drawing corners: \(pairs.count) pairs; \(off)→\(on)")
                }
                let planned = FrameAligner.sceneTransforms(for: series.map(\.imageData),
                                                           working: FrameAligner.registrationCanvas(for: size), trackPlane: true)
                let controls = [CGPoint(x: 0.19, y: 0.21), CGPoint(x: 0.81, y: 0.21),
                                CGPoint(x: 0.81, y: 0.79), CGPoint(x: 0.19, y: 0.79)]
                var before = 0.0, after = 0.0
                for (index, move) in motion.enumerated().dropFirst() {
                    let injected = CGAffineTransform(translationX: -0.5, y: -0.5)
                        .concatenating(CGAffineTransform(rotationAngle: move.2).scaledBy(x: move.3, y: move.3))
                        .concatenating(CGAffineTransform(translationX: 0.5 + move.0, y: 0.5 + move.1))
                    for point in controls {
                        let raw = point.applying(injected)
                        let fixed = raw.applying(planned[index] ?? .identity)
                        before += hypot(raw.x - point.x, raw.y - point.y)
                        after += hypot(fixed.x - point.x, fixed.y - point.y)
                    }
                }
                let sampleCount = Double((motion.count - 1) * controls.count)
                evidence.append("drawing ground-truth camera motion: \(before / sampleCount)→\(after / sampleCount)")
                XCTAssertLessThan(after, before * 0.70, evidence.joined(separator: "\n"))
            }
        }
        try evidence.joined(separator: "\n").write(to: output.appendingPathComponent("changing-journeys.txt"), atomically: true, encoding: .utf8)
    }

    private func journeyColors(_ image: CGImage, plant: Bool) throws -> (progress: Double, pot: CGPoint?) {
        let width = image.width
        let height = image.height
        var rgba = [UInt8](repeating: 0, count: width * height * 4)
        let rendered = rgba.withUnsafeMutableBytes { bytes -> Bool in
            guard let context = CGContext(data: bytes.baseAddress, width: width, height: height,
                                          bitsPerComponent: 8, bytesPerRow: width * 4,
                                          space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard rendered else { throw CocoaError(.fileReadCorruptFile) }
        var progress = 0, potCount = 0, totalX = 0, totalY = 0, sampleCount = 0
        for y in 0..<height {
            let v = Double(y) / Double(height)
            for x in 0..<width {
                let u = Double(x) / Double(width)
                guard u > 0.16, u < 0.84 else { continue }
                let offset = (y * width + x) * 4
                let r = Int(rgba[offset]), g = Int(rgba[offset + 1]), b = Int(rgba[offset + 2])
                if (plant ? 0.17...0.66 : 0.20...0.80).contains(v) {
                    sampleCount += 1
                    if plant ? (g > r + 7 && g > b + 20) : (b > r + 12 && b > g + 4) { progress += 1 }
                }
                if plant, v > 0.33, v < 0.96, r > g + 30, g > b + 13, r < 230 {
                    potCount += 1
                    totalX += x
                    totalY += y
                }
            }
        }
        let pot = potCount > 50 ? CGPoint(x: Double(totalX) / Double(potCount * width),
                                           y: Double(totalY) / Double(potCount * height)) : nil
        return (Double(progress) / Double(max(sampleCount, 1)), pot)
    }

    func testManualReferenceOnCatAndRejectUnrelatedScene() throws {
        try requireFixtures()
        let pet = try source(.pet)
        let reference = try transformed(pet)
        let shifted = try transformed(pet, dx: 0.10, dy: -0.06)
        let selection = ManualAlignment(center: CGPoint(x: 0.55, y: 0.26), zoom: 1.12)
        let matches = FrameAligner.manualAlignmentMatches(frames: [reference, shifted], referenceIndex: 0, selected: selection)
        let corrected = try XCTUnwrap(matches.last ?? nil)
        XCTAssertEqual(corrected.center.x, 0.65, accuracy: 0.045)
        XCTAssertEqual(corrected.center.y, 0.20, accuracy: 0.045)
        let unrelated = try transformed(source(.interiorDecor))
        let first = try XCTUnwrap(UIImage(data: reference)?.cgImage)
        let second = try XCTUnwrap(UIImage(data: unrelated)?.cgImage)
        XCTAssertNil(SceneSimilarityMatcher(reference: first, target: second)?.solve())
    }

    func testImportedSoundtrackCutsMatchDecodedVideoAndAudio() async throws {
        try requireFixtures()
        let startOffset = 0.21
        let source = fixtures.appendingPathComponent("QA-Uneven-Beat.wav")
        let attacks = try JSONDecoder().decode([Double].self, from: Data(contentsOf: fixtures.appendingPathComponent("attacks.json")))
        let prepared = await SoundtrackTranscoder.aacFile(from: source)
        let detected = try await AudioBeatAnalyzer.beats(in: prepared)
        try "prepared: \(prepared.pathExtension)\n\(detected)".write(to: output.appendingPathComponent("detected-beats.txt"), atomically: true, encoding: .utf8)
        let colors: [UIColor] = [.red, .green, .blue, .yellow, .purple, .cyan, .orange, .magenta, .brown]
        let frames = try colors.enumerated().map { index, color in
            TimelapseFrame(imageData: try colorFrame(color), capturedAt: Date(timeIntervalSince1970: Double(index) * 86_400))
        }
        let vm = TimelapseExportViewModel()
        vm.export(frames: frames, isPro: false, soundtrackURL: prepared, beatSync: true, slowEndingFrames: 2, soundtrackStartTime: startOffset, overlay: .init(showAppMark: false))
        await vm.waitForRender()
        guard case .finished(let url) = vm.phase else {
            let length = try await AVURLAsset(url: prepared).load(.duration).seconds
            let beats = TimelapseExportViewModel.soundtrackCutTimes(beats: detected, frameCount: frames.count, duration: length, startOffset: startOffset, slowEndingFrames: 2)
            let settings = TimelapseExportSettings.current(isPro: false, soundtrackURL: prepared, beatTimes: beats, soundtrackStartTime: startOffset)
            _ = try await TimelapseComposer().makeVideo(from: frames, settings: settings, onProgress: { _ in })
            return XCTFail("\(vm.phase)")
        }
        let result = try await checkCuts(in: url, colors: colors, attacks: attacks.map { $0 - startOffset })
        try result.write(to: output.appendingPathComponent("soundtrack-cuts.txt"), atomically: true, encoding: .utf8)
        try keep(url, as: "uneven-beats.mp4")
    }

    func testSeedLongAndRhythmProjectsForDeviceUI() throws {
        try requireFixtures()
        let container = AppModelContainer.makeProduction().container
        let ctx = container.mainContext
        let projects = try ctx.fetch(FetchDescriptor<Project>())
        let specs: [(String, ProjectCategory, Int)] = [
            ("QA Long Render", .interiorDecor, 365), ("QA Beat Render", .other, 9), ("QA Batch Metadata", .other, 3)
        ]
        for (title, category, count) in specs where !projects.contains(where: { $0.title == title }) {
            let project = Project(title: title, category: category)
            ctx.insert(project)
            let colors: [UIColor] = [.red, .green, .blue, .yellow, .purple, .cyan, .orange, .magenta, .brown]
            let photo = try source(.interiorDecor)
            let photos: [Data] = try (0..<18).map { index in
                let dx = CGFloat(index % 6 - 3) / 50
                let dy = CGFloat(index / 6 - 1) / 30
                let turn = CGFloat(index % 3 - 1) / 50
                return try transformed(photo, dx: dx, dy: dy, turn: turn)
            }
            for index in 0..<count {
                let data = category == .other ? try colorFrame(colors[index]) : photos[index % photos.count]
                let entry = Entry(capturedAt: Date.now.addingTimeInterval(Double(index - count) * 86_400), imageData: data)
                if title == "QA Batch Metadata" {
                    entry.latitude = 41
                    entry.longitude = 29
                    entry.placeName = "QA Start Location"
                }
                entry.project = project
                ctx.insert(entry)
            }
            try ctx.save()
            XCTAssertEqual(project.sortedEntries.count, count)
        }
    }

    func testSeedHomeProjectLockForUI() throws {
        try requireFixtures()
        let container = AppModelContainer.makeProduction().container
        let context = container.mainContext
        let projects = try context.fetch(FetchDescriptor<Project>())
        let base = max(Date.now, projects.map(\.createdAt).max() ?? .distantPast)
        for (index, title) in ["QA Locked Older", "QA Unlocked Newest"].enumerated() {
            let project = projects.first { $0.title == title } ?? Project(title: title, category: .other)
            if project.modelContext == nil { context.insert(project) }
            project.createdAt = base.addingTimeInterval(Double(index + 1))
        }
        try context.save()
    }

    private func colorFrame(_ color: UIColor) throws -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return try XCTUnwrap(UIGraphicsImageRenderer(size: CGSize(width: 120, height: 160), format: format).image { _ in
            color.setFill()
            UIRectFill(CGRect(x: 0, y: 0, width: 120, height: 160))
        }.jpegData(compressionQuality: 0.9))
    }

    private func checkCuts(in url: URL, colors: [UIColor], attacks: [Double]) async throws -> String {
        let maxBodyTime = try await AVURLAsset(url: url).load(.duration).seconds - TimelapseComposer.outroDuration
        let decoded = try await sampleImages(url, frames: Array(0..<Int((maxBodyTime * 30).rounded())), maximumSize: CGSize(width: 32, height: 32))
        let expectedRGB = colors.map { color in
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            color.getRed(&r, green: &g, blue: &b, alpha: &a)
            return [Double(r * 255), Double(g * 255), Double(b * 255)]
        }
        var cuts: [(Int, Double)] = []
        for (frame, image) in decoded.enumerated() {
            var bytes = [UInt8](repeating: 0, count: 4)
            try bytes.withUnsafeMutableBytes { storage in
                let context = try XCTUnwrap(CGContext(data: storage.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
                let center = try XCTUnwrap(image.cropping(to: CGRect(x: image.width / 2, y: image.height / 2, width: 2, height: 2)))
                context.draw(center, in: CGRect(x: 0, y: 0, width: 1, height: 1))
            }
            func distance(_ rgb: [Double]) -> Double { zip(bytes, rgb).reduce(0) { $0 + pow(Double($1.0) - $1.1, 2) } }
            let label = try XCTUnwrap(expectedRGB.indices.min { distance(expectedRGB[$0]) < distance(expectedRGB[$1]) })
            if cuts.last?.0 != label { cuts.append((label, Double(frame) / 30)) }
        }
        XCTAssertEqual(cuts.map(\.0), Array(colors.indices), "Each input must appear exactly once and in order.")
        let audio = try AVAudioFile(forReading: url)
        let rate = audio.processingFormat.sampleRate
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: audio.processingFormat, frameCapacity: AVAudioFrameCount(audio.length)))
        try audio.read(into: buffer)
        let samples = try XCTUnwrap(buffer.floatChannelData?[0])
        var lines = ["input-index video-cut expected-beat decoded-onset video-audio-error-ms"]
        for (label, cut) in cuts.dropFirst() {
            let beat = try XCTUnwrap(attacks.min { abs($0 - cut) < abs($1 - cut) })
            let lower = Int(max(0, beat - 0.06) * rate)
            let upper = min(Int(buffer.frameLength), Int((beat + 0.07) * rate))
            guard lower < upper else { XCTFail("Expected an audio attack inside the decoded file: \(beat)"); continue }
            let window = lower..<upper
            let peak = window.map { abs(samples[$0]) }.max() ?? 0
            let onset = window.first { abs(samples[$0]) > max(0.015, peak * 0.23) }
            let decodedTime = Double(try XCTUnwrap(onset, "Audio attack missing near \(beat)")) / rate
            let error = abs(decodedTime - cut) * 1000
            lines.append("\(label) \(cut) \(beat) \(decodedTime) \(error)")
            XCTAssertLessThanOrEqual(abs(cut - beat), 0.05, "Video cut missed the authored beat: \(lines.last ?? "")")
            XCTAssertLessThanOrEqual(error, 50, "Video cut missed the decoded AAC attack: \(lines.last ?? "")")
        }
        if cuts.count == colors.count {
            XCTAssertGreaterThan(cuts[8].1 - cuts[7].1, 0.8, "The chosen ending skips a beat instead of cutting off-grid.")
        }
        return lines.joined(separator: "\n")
    }

    private func source(_ category: ProjectCategory) throws -> UIImage {
        if category == .plant || category == .interiorDecor {
            let name = category == .plant ? "plant.jpg" : "room.jpg"
            return try XCTUnwrap(UIImage(contentsOfFile: fixtures.appendingPathComponent(name).path))
        }
        let tile: Int
        switch category {
        case .child: tile = 1
        case .baby: tile = 2
        case .pet: tile = 3
        case .fitness: tile = 4
        case .pregnancy: tile = 5
        case .outfit: tile = 6
        case .coupleMode: tile = 7
        case .other: tile = 8
        default: tile = 0
        }
        return try contactSheetTile(named: "subject-contact.png", index: tile)
    }

    private func contactSheetTile(named name: String, index: Int) throws -> UIImage {
        let sheet = try XCTUnwrap(UIImage(contentsOfFile: fixtures.appendingPathComponent(name).path)?.cgImage)
        let width = sheet.width / 3
        let height = sheet.height / 3
        let rect = CGRect(x: index % 3 * width + 2, y: index / 3 * height + 2, width: width - 4, height: height - 4)
        return UIImage(cgImage: try XCTUnwrap(sheet.cropping(to: rect)))
    }

    private func transformed(_ image: UIImage, dx: CGFloat = 0, dy: CGFloat = 0, turn: CGFloat = 0, zoom: CGFloat = 1, mirror: Bool = false) throws -> Data {
        let side: CGFloat = 480
        let size = CGSize(width: side, height: side)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let rendered = UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            UIColor(white: 0.22, alpha: 1).setFill()
            UIRectFill(CGRect(origin: .zero, size: size))
            ctx.cgContext.translateBy(x: side * (0.5 + dx), y: side * (0.5 + dy))
            ctx.cgContext.rotate(by: turn)
            let scale = side / max(image.size.width, image.size.height) * zoom
            let width = image.size.width * scale
            let height = image.size.height * scale
            if mirror { ctx.cgContext.scaleBy(x: -1, y: 1) }
            image.draw(in: CGRect(x: -width / 2, y: -height / 2, width: width, height: height))
        }
        return try XCTUnwrap(rendered.jpegData(compressionQuality: 0.94))
    }

    private func sampleImages(_ url: URL, frames: [Int], maximumSize: CGSize = .zero) async throws -> [CGImage] {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        generator.maximumSize = maximumSize
        var results: [CGImage] = []
        for frame in frames {
            let result = try await generator.image(at: CMTime(value: Int64(frame), timescale: 30))
            results.append(result.image)
        }
        return results
    }

    private func centerDifference(_ lhs: CGImage, _ rhs: CGImage) throws -> Double {
        func grayscale(_ image: CGImage) throws -> [UInt8] {
            let center = CGRect(x: image.width / 5, y: image.height / 5, width: image.width * 3 / 5, height: image.height * 3 / 5)
            let crop = try XCTUnwrap(image.cropping(to: center))
            var pixels = [UInt8](repeating: 0, count: 64 * 64)
            try pixels.withUnsafeMutableBytes { buffer in
                let context = try XCTUnwrap(CGContext(data: buffer.baseAddress, width: 64, height: 64, bitsPerComponent: 8, bytesPerRow: 64, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue))
                context.draw(crop, in: CGRect(x: 0, y: 0, width: 64, height: 64))
            }
            return pixels
        }
        return try Double(zip(grayscale(lhs), grayscale(rhs)).reduce(0) { $0 + abs(Int($1.0) - Int($1.1)) }) / 4096
    }

    private func keep(_ url: URL, as name: String) throws {
        let destination = output.appendingPathComponent(name)
        if FileManager.default.fileExists(atPath: destination.path) {
            _ = try FileManager.default.replaceItemAt(destination, withItemAt: url)
        } else {
            try FileManager.default.moveItem(at: url, to: destination)
        }
    }
}

import AVFoundation
import SwiftData
import UIKit
import XCTest
@testable import Flapse

@MainActor
final class SportsBallAlignmentTests: XCTestCase {
    private struct Label: Decodable {
        let image: String, x: Double?, y: Double?, h: Double?
    }

    private var fixtureDirectory: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("qa-sports")
    }

    func testSportsCategoryUsesBallAlignmentWithoutChangingOtherCategories() {
        XCTAssertEqual(ProjectCategory(rawValue: "sports"), .sports)
        XCTAssertEqual(AlignmentSubject(category: .sports), .ball)
        XCTAssertEqual(AlignmentSubject(category: .pet), .animal)
        XCTAssertEqual(AlignmentSubject(category: .interiorDecor), .scene)
        XCTAssertFalse(ProjectCategory.sports.isVideoMode)
    }

    func testPositionsScalesAndRotationsMapToIdenticalCircularTarget() throws {
        let canvas = CGSize(width: 720, height: 1280)
        for (image, center, diameter, rotation) in [
            (CGSize(width: 1400, height: 2100), CGPoint(x: 0.16, y: 0.39), 71.0, 0.0),
            (CGSize(width: 2100, height: 1400), CGPoint(x: 0.81, y: 0.22), 295.0, 28.0),
            (CGSize(width: 900, height: 900), CGPoint(x: 0.62, y: 0.78), 620.0, -32.0)
        ] {
            let transform = try XCTUnwrap(SportsBallLayout.placement(
                image: image, canvas: canvas, center: center, diameterInPixels: diameter, rotation: rotation
            ))
            let original = CGPoint(x: center.x * image.width, y: center.y * image.height)
            XCTAssertEqual(original.applying(transform).x, canvas.width / 2, accuracy: 0.001)
            XCTAssertEqual(original.applying(transform).y, canvas.height / 2, accuracy: 0.001)
            XCTAssertEqual(hypot(transform.a, transform.b) * diameter, canvas.width * 0.14, accuracy: 0.001)
            XCTAssertEqual(hypot(transform.c, transform.d) * diameter, canvas.width * 0.14, accuracy: 0.001)
        }
        XCTAssertNil(SportsBallLayout.placement(image: canvas, canvas: canvas, center: .zero, diameterInPixels: 0))
    }

    func testContourFitsRoundBallAndRejectsElongatedResemblance() throws {
        let ring = (0..<24).map { index in
            let angle = Double(index) * .pi / 12
            return CGPoint(x: 56 + cos(angle) * 28, y: 140 + sin(angle) * 27)
        }
        let circle = try XCTUnwrap(SportsBallDetector.circle(around: ring))
        XCTAssertEqual(circle.box.midX, 56, accuracy: 0.01)
        XCTAssertEqual(circle.box.midY, 140, accuracy: 0.01)
        XCTAssertEqual(circle.box.width, 55, accuracy: 0.01)
        XCTAssertNil(SportsBallDetector.circle(around: ring.map { CGPoint(x: $0.x, y: $0.y * 0.5) }))
    }

    func testUncertainFramesRemainUnchangedInSmartAndManualRender() async throws {
        let canvas = CGSize(width: 400, height: 400)
        let centers = [CGPoint(x: 0.25, y: 0.4), CGPoint(x: 0.73, y: 0.28), CGPoint(x: 0.66, y: 0.72)]
        let diameters: [CGFloat] = [24, 77, 134]
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let photos = try centers.indices.map { i in
            let r = diameters[i] / 2
            let image = UIGraphicsImageRenderer(size: canvas, format: format).image { context in
                UIColor.black.setFill()
                context.fill(CGRect(origin: .zero, size: canvas))
                UIColor.magenta.setFill()
                context.cgContext.fillEllipse(in: CGRect(x: centers[i].x * canvas.width - r,
                    y: centers[i].y * canvas.height - r, width: r * 2, height: r * 2))
            }
            return TimelapseFrame(imageData: try XCTUnwrap(image.pngData()), capturedAt: Date(timeIntervalSince1970: Double(i)))
        }
        let anchors = centers.indices.map { i -> FrameAnchor? in
            i == 1 ? nil : FrameAnchor(center: centers[i], height: diameters[i] / canvas.height, roll: 0)
        }
        let manuals = centers.indices.map { i in
            ManualAlignment(center: centers[i], zoom: 1, targetDiameter: i == 1 ? nil : diameters[i] / canvas.height)
        }
        for useManual in [false, true] {
            let composer = TimelapseComposer(detectSubject: { data, _, _ in
                photos.firstIndex(where: { $0.imageData == data }).flatMap { anchors[$0] }
            })
            let url = try await composer.makeVideo(from: photos, settings: .init(
                renderSize: canvas, framesPerSecond: 5, includesWatermark: false, overlay: .init(showAppMark: false),
                smartAlignment: !useManual, manualAnchors: useManual ? manuals : nil, alignmentSubject: .ball
            ), onProgress: { _ in })
            defer { try? FileManager.default.removeItem(at: url) }
            let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
            generator.requestedTimeToleranceBefore = .zero
            generator.requestedTimeToleranceAfter = .zero
            for i in photos.indices {
                let decoded = try await generator.image(at: CMTime(value: Int64(i * 6 + 2), timescale: 30)).image
                let box = try XCTUnwrap(magentaBounds(decoded))
                let expected = i == 1 ? centers[i] : CGPoint(x: 0.5, y: 0.5)
                XCTAssertEqual(box.midX, expected.x * canvas.width, accuracy: 2, "Frame \(i), manual=\(useManual)")
                XCTAssertEqual(box.midY, expected.y * canvas.height, accuracy: 2)
                XCTAssertEqual(box.width, i == 1 ? diameters[i] : canvas.width * 0.14, accuracy: 3)
                XCTAssertEqual(box.height, box.width, accuracy: 2)
            }
        }
    }

    func testLocalReferenceReelWithMovedBall() async throws {
        let directory = fixtureDirectory
        guard FileManager.default.fileExists(atPath: directory.appendingPathComponent("labels.json").path) else {
            throw XCTSkip("Optional: place annotated local reference stills in the app container's tmp/qa-sports folder.")
        }
        let labels = try JSONDecoder().decode([Label].self, from: Data(contentsOf: directory.appendingPathComponent("labels.json")))
        let images = try labels.map { try Data(contentsOf: directory.appendingPathComponent($0.image)) }
        let started = ContinuousClock.now
        for (label, bytes) in zip(labels, images) {
            let anchor = FrameAligner.anchor(in: bytes, subject: .ball)
            if let x = label.x, let y = label.y, let h = label.h {
                guard let anchor else {
                    XCTFail("Sports ball missing in \(label.image)")
                    continue
                }
                let photo = try XCTUnwrap(UIImage(data: bytes))
                let errorInDiameters = hypot((anchor.center.x - x) * photo.size.width / photo.size.height,
                                             anchor.center.y - y) / h
                print("Sports QA \(label.image): center error \(errorInDiameters) diameters; scale ratio \(anchor.height / h)")
                XCTAssertLessThan(errorInDiameters, 0.18, label.image)
                XCTAssertEqual(anchor.height, h, accuracy: h * 0.27, label.image)
            } else {
                XCTAssertNil(anchor, "A distractor was accepted in \(label.image)")
            }
        }
        print("Sports QA \(labels.count) real-image scans: \(started.duration(to: .now))")
        let first = try XCTUnwrap(labels.first)
        let photo = try XCTUnwrap(UIImage(data: images[0]))
        let x = try XCTUnwrap(first.x), y = try XCTUnwrap(first.y), h = try XCTUnwrap(first.h)
        let results = FrameAligner.manualAlignmentMatches(
            frames: images, referenceIndex: 0,
            selected: ManualAlignment(center: CGPoint(x: x, y: y), zoom: 1,
                                      targetDiameter: h * photo.size.height / min(photo.size.width, photo.size.height)),
            subject: .ball
        )
        for (label, result) in zip(labels, results) {
            XCTAssertEqual(result != nil, label.x != nil, "Apply to All: \(label.image)")
        }
        let frames = images.enumerated().map {
            TimelapseFrame(imageData: $0.element, capturedAt: Date(timeIntervalSince1970: Double($0.offset)))
        }
        let size = CGSize(width: 540, height: 960)
        let rendered = try await TimelapseComposer().makeVideo(from: frames, settings: .init(
            renderSize: size, framesPerSecond: 5, includesWatermark: false, overlay: .init(showAppMark: false),
            smartAlignment: true, alignmentSubject: .ball
        ), onProgress: { _ in })
        defer { try? FileManager.default.removeItem(at: rendered) }
        let artifact = directory.appendingPathComponent("sports-reference-output.mp4")
        if FileManager.default.fileExists(atPath: artifact.path) { try FileManager.default.removeItem(at: artifact) }
        try FileManager.default.copyItem(at: rendered, to: artifact)
        let movie = AVURLAsset(url: artifact)
        let videoTracks = try await movie.loadTracks(withMediaType: .video)
        XCTAssertEqual(videoTracks.count, 1)
    }

    func testLocalSoccerAndBasketballPhotos() throws {
        let manifest = fixtureDirectory.appendingPathComponent("public-labels.json")
        guard FileManager.default.fileExists(atPath: manifest.path) else {
            throw XCTSkip("Optional: place the public QA photos and their labels in tmp/qa-sports.")
        }
        let labels = try JSONDecoder().decode([Label].self, from: Data(contentsOf: manifest))
        for label in labels {
            let data = try Data(contentsOf: fixtureDirectory.appendingPathComponent(label.image))
            let x = try XCTUnwrap(label.x), y = try XCTUnwrap(label.y), h = try XCTUnwrap(label.h)
            guard let anchor = FrameAligner.anchor(in: data, subject: .ball) else {
                XCTFail("Ball missing in \(label.image)")
                continue
            }
            let photo = try XCTUnwrap(UIImage(data: data))
            let error = hypot((anchor.center.x - x) * photo.size.width / photo.size.height, anchor.center.y - y) / h
            print("Sports QA \(label.image): center error \(error) diameters; scale ratio \(anchor.height / h)")
            XCTAssertLessThan(error, 0.24, label.image)
            XCTAssertEqual(anchor.height, h, accuracy: h * 0.25, label.image)
        }
    }

    func testSeedSportsProjectForLocalUI() throws {
        guard ProcessInfo.processInfo.environment["FLAPSE_QA_SPORTS_SEED"] == "1" else {
            throw XCTSkip("Run only on a disposable QA simulator with staged sports photos.")
        }
        let filenames = ["source-16.25.png", "shift-clean.png", "shift-wide.png"]
        let photos = try filenames.map { try Data(contentsOf: fixtureDirectory.appendingPathComponent($0)) }
        let container = AppModelContainer.makeProduction().container
        let context = container.mainContext
        let title = "QA Ball Sports"
        let existing = try context.fetch(FetchDescriptor<Project>(predicate: #Predicate { $0.title == title }))
        guard existing.isEmpty else { return }
        let project = Project(title: title, category: .sports)
        context.insert(project)
        for (index, photo) in photos.enumerated() {
            let entry = Entry(capturedAt: .now.addingTimeInterval(Double(index - photos.count) * 86_400), imageData: photo)
            entry.project = project
            context.insert(entry)
        }
        try context.save()
        XCTAssertEqual(project.sortedEntries.count, photos.count)
    }

    private func magentaBounds(_ image: CGImage) throws -> CGRect? {
        let width = image.width, height = image.height
        var bytes = [UInt8](repeating: 0, count: 4 * width * height)
        return try bytes.withUnsafeMutableBytes { buffer in
            let context = try XCTUnwrap(CGContext(
                data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 4 * width,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
            ))
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            var minX = width, minY = height, maxX = 0, maxY = 0
            for y in 0..<height {
                for x in 0..<width {
                    let offset = 4 * (y * width + x)
                    guard buffer[offset] > 160, buffer[offset + 1] < 85, buffer[offset + 2] > 160 else { continue }
                    minX = min(minX, x)
                    minY = min(minY, y)
                    maxX = max(maxX, x)
                    maxY = max(maxY, y)
                }
            }
            guard maxX > minX, maxY > minY else { return nil }
            return CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
        }
    }
}

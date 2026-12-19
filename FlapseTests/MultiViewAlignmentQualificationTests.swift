import AVFoundation
import UIKit
import XCTest
@testable import Flapse

/// Real changed composition across dates, not several affine copies of one still.
/// Video files are independently inspected by the companion QA script.
@MainActor
final class MultiViewAlignmentQualificationTests: XCTestCase {
    private let canvas = CGSize(width: 480, height: 480)
    private var fixtureRoot: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("qa-multiview", isDirectory: true)
    }

    private struct Source: Decodable {
        let id: String
        let board: String
        let row: Int
    }
    private struct Replay: Decodable {
        struct Point: Decodable {
            let x: CGFloat, y: CGFloat, height: CGFloat, roll: CGFloat
            let confidence: Float
            let extent: [CGFloat]?
            var anchor: FrameAnchor {
                let bounds = extent.flatMap { values in
                    values.count == 4 ? CGRect(x: values[0], y: values[1], width: values[2], height: values[3]) : nil
                }
                return FrameAnchor(center: CGPoint(x: x, y: y), height: height, roll: roll,
                                   confidence: confidence, extent: bounds)
            }
        }
        let anchors: [Point?]
        let mirror: [Bool]?
    }

    private var stressRoot: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("qa-alignment-stress", isDirectory: true)
    }

    private struct StressCase: Decodable {
        struct Frame: Decodable { let file: String }
        let id: String
        let category: String
        let frames: [Frame]
    }

    func testTwelveMisframedStillsInEveryPhotoCategory() async throws {
        guard ProcessInfo.processInfo.environment["FLAPSE_QA_ALIGNMENT_STRESS"] == "1" else {
            throw XCTSkip("Stage the 12-frame fixture sets in the disposable simulator.")
        }
        let cases = try JSONDecoder().decode([StressCase].self, from:
            Data(contentsOf: stressRoot.appendingPathComponent("cases.json")))
        let primary = cases.filter { $0.id == $0.category }
        let expected = ProjectCategory.allCases.filter { !$0.isVideoMode }
        XCTAssertEqual(Set(primary.map(\.category)), Set(expected.map(\.rawValue)))
        XCTAssertEqual(primary.count, expected.count)
        let native = ProcessInfo.processInfo.environment["FLAPSE_QA_ALIGNMENT_NATIVE"] == "1"
        let output = stressRoot.appendingPathComponent(native ? "native" : "split")
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let replay = native ? [:] : try JSONDecoder().decode([String: Replay].self,
            from: Data(contentsOf: stressRoot.appendingPathComponent("host-native.json")))
        var observations = [String]()
        for item in cases {
            let subject = AlignmentSubject(category: try XCTUnwrap(ProjectCategory(rawValue: item.category)))
            let photos = try item.frames.enumerated().map { index, spec in
                let url = stressRoot.appendingPathComponent(item.id).appendingPathComponent(spec.file)
                return TimelapseFrame(imageData: try Data(contentsOf: url), capturedAt: Date(timeIntervalSince1970: Double(index) * 86400))
            }
            XCTAssertEqual(photos.count, 12, item.id)
            XCTAssertEqual(Set(photos.map(\.imageData)).count, photos.count, item.id)
            let composer: TimelapseComposer
            if let known = replay[item.id] {
                let anchors = known.anchors.map { $0?.anchor }
                XCTAssertEqual(anchors.count, photos.count)
                let mirrored = known.mirror ?? Array(repeating: false, count: photos.count)
                let byPhoto = Dictionary(zip(photos.map(\.imageData), anchors), uniquingKeysWith: { first, _ in first })
                composer = TimelapseComposer(detectPair: { _, _ in
                    .init(anchors: anchors, mirrored: mirrored)
                }, detectSubject: { data, _, _ in byPhoto[data] ?? nil },
                detectFaceTrack: { _, _, _, _ in anchors })
                observations.append("\(item.id): macOS detector \(anchors.compactMap { $0 }.count)/\(photos.count)")
            } else {
                XCTAssertTrue(native || subject.usesSceneRegistration, "Missing replay for \(item.id)")
                composer = TimelapseComposer()
                observations.append("\(item.id): simulator native")
            }
            for enabled in [false, true] {
                let movie = try await composer.makeVideo(from: photos, settings: .init(
                    renderSize: canvas, framesPerSecond: 5, includesWatermark: false,
                    overlay: .init(showAppMark: false), smartAlignment: enabled, alignmentSubject: subject
                ), onProgress: { _ in })
                defer { try? FileManager.default.removeItem(at: movie) }
                let asset = AVURLAsset(url: movie)
                let duration = try await asset.load(.duration).seconds
                XCTAssertEqual(duration, Double(photos.count) / 5 + TimelapseComposer.outroDuration, accuracy: 0.05)
                let generator = AVAssetImageGenerator(asset: asset)
                generator.requestedTimeToleranceBefore = .zero
                generator.requestedTimeToleranceAfter = .zero
                for index in photos.indices {
                    let still = try await generator.image(at: CMTime(value: Int64(index * 6 + 2), timescale: 30)).image
                    XCTAssertEqual(still.width, Int(canvas.width), item.id)
                    XCTAssertEqual(still.height, Int(canvas.height), item.id)
                }
                try saveQAExport(movie, to: output.appendingPathComponent("\(item.id)-\(enabled ? "on" : "off").mp4"))
            }
        }
        try observations.joined(separator: "\n").write(to: output.appendingPathComponent("paths.txt"), atomically: true, encoding: .utf8)
    }

    func testTwelveMovingClipsKeepOrderTimingAndFramingInVideoCategory() async throws {
        guard ProcessInfo.processInfo.environment["FLAPSE_QA_ALIGNMENT_STRESS"] == "1" else {
            throw XCTSkip("Stage the 12 moving video fixtures in the disposable simulator.")
        }
        let folder = stressRoot.appendingPathComponent("video")
        let urls = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "mp4" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
        XCTAssertEqual(urls.count, 12)
        let inputs = urls.map { AVURLAsset(url: $0) }
        let clips = urls.enumerated().map {
            TimelapseFrame(imageData: Data(), capturedAt: Date(timeIntervalSince1970: Double($0.offset)), videoFileURL: $0.element)
        }
        let offsets = [CMTime(value: 2, timescale: 30), CMTime(value: 9, timescale: 30)]
        var expected = [[[UInt8]]]()
        var starts = [CMTime]()
        var length = CMTime.zero
        for asset in inputs {
            starts.append(length)
            length = length + (try await asset.load(.duration))
            let source = try await lumaSamples(asset, times: offsets)
            XCTAssertGreaterThan(lumaDifference(source[0], source[1]), 1, "Clips must actually move")
            expected.append(source)
        }
        for enabled in [false, true] {
            let movie = try await VideoClipComposer().makeVideo(from: clips, settings: .init(
                renderSize: canvas, framesPerSecond: 4, includesWatermark: false,
                overlay: .init(showAppMark: false), smartAlignment: enabled, alignmentSubject: AlignmentSubject(category: .video)
            ), onProgress: { _ in })
            defer { try? FileManager.default.removeItem(at: movie) }
            let asset = AVURLAsset(url: movie)
            let duration = try await asset.load(.duration).seconds
            XCTAssertEqual(duration, length.seconds + TimelapseComposer.outroDuration, accuracy: 0.05)
            var errors = [Double]()
            for (index, start) in starts.enumerated() {
                let observed = try await lumaSamples(asset, times: offsets.map { $0 + start })
                for (reference, decoded) in zip(expected[index], observed) {
                    let error = lumaDifference(reference, decoded)
                    errors.append(error)
                    XCTAssertLessThan(error, 5, "Video clip \(index + 1), smart=\(enabled)")
                }
            }
            try saveQAExport(movie, to: stressRoot.appendingPathComponent(enabled ? "video-on.mp4" : "video-off.mp4"))
            try XCTUnwrap(errors.max()).description.write(
                to: stressRoot.appendingPathComponent(enabled ? "video-on-error.txt" : "video-off-error.txt"),
                atomically: true, encoding: .utf8
            )
        }
    }

    private func lumaSamples(_ asset: AVURLAsset, times: [CMTime]) async throws -> [[UInt8]] {
        let generator = AVAssetImageGenerator(asset: asset)
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        var result = [[UInt8]]()
        for time in times {
            let frame = try await generator.image(at: time).image
            var pixels = [UInt8](repeating: 0, count: 64 * 64)
            try pixels.withUnsafeMutableBytes { storage in
                let context = try XCTUnwrap(CGContext(data: storage.baseAddress, width: 64, height: 64,
                    bitsPerComponent: 8, bytesPerRow: 64, space: CGColorSpaceCreateDeviceGray(),
                    bitmapInfo: CGImageAlphaInfo.none.rawValue))
                context.draw(frame, in: CGRect(x: 0, y: 0, width: 64, height: 64))
            }
            result.append(pixels)
        }
        return result
    }

    private func lumaDifference(_ a: [UInt8], _ b: [UInt8]) -> Double {
        Double(zip(a, b).reduce(0) { $0 + abs(Int($1.0) - Int($1.1)) }) / Double(a.count)
    }

    private func saveQAExport(_ movie: URL, to destination: URL) throws {
        if FileManager.default.fileExists(atPath: destination.path) {
            _ = try FileManager.default.replaceItemAt(destination, withItemAt: movie)
        } else {
            try FileManager.default.copyItem(at: movie, to: destination)
        }
    }

    func testIndependentViewsExportAllPhotoCategories() async throws {
        guard ProcessInfo.processInfo.environment["FLAPSE_QA_MULTIVIEW"] == "1" else {
            throw XCTSkip("Prepare and stage the independent QA contact sheets first.")
        }
        let manifest = try JSONDecoder().decode([Source].self,
            from: Data(contentsOf: fixtureRoot.appendingPathComponent("manifest.json")))
        let categories = ProjectCategory.allCases.filter { !$0.isVideoMode }
        let configured = Set(manifest.map(\.id))
        XCTAssertEqual(configured, Set(categories.map(\.rawValue)))
        XCTAssertEqual(manifest.count, categories.count)
        let selection = ProcessInfo.processInfo.environment["FLAPSE_QA_MULTIVIEW_FILTER"]
            .map { Set($0.split(separator: ",").map(String.init)) }
        let variant = ProcessInfo.processInfo.environment["FLAPSE_QA_MULTIVIEW_VARIANT"] ?? "native"
        guard variant.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" }) else {
            throw CocoaError(.fileWriteInvalidFileName)
        }
        let output = fixtureRoot.appendingPathComponent(variant)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let replay: [String: Replay]
        if ProcessInfo.processInfo.environment["FLAPSE_QA_MULTIVIEW_HOST_LANDMARKS"] == "1" {
            replay = try JSONDecoder().decode([String: Replay].self, from:
                Data(contentsOf: fixtureRoot.appendingPathComponent("host-native.json")))
        } else {
            replay = [:]
        }
        var report: [String] = []
        let extra = [Source(id: "pet-dog", board: "pets", row: 1),
                     Source(id: "pet-ambiguity", board: "pets", row: 2)]
        for source in manifest + extra where selection?.contains(source.id) ?? true {
            let category = ProjectCategory(rawValue: source.id) ?? .pet
            let input = try makeFrames(source)
            let subject = AlignmentSubject(category: category)
            let composer: TimelapseComposer
            if let captured = replay[source.id] {
                XCTAssertEqual(captured.anchors.count, input.count)
                let known = captured.anchors.compactMap { $0 }.count
                if source.id == "pet-ambiguity" {
                    XCTAssertLessThan(known, 2, "Two pets must not establish a single-subject lock in this fixture")
                } else {
                    XCTAssertEqual(known, input.count, "Missing source landmarks for \(source.id)")
                }
                let anchors = captured.anchors.map { $0?.anchor }
                let mirrored = captured.mirror ?? Array(repeating: false, count: input.count)
                let perPhoto = zip(input, anchors).reduce(into: [Data: FrameAnchor]()) { result, pair in
                    result[pair.0.imageData] = pair.1
                }
                composer = TimelapseComposer(detectPair: { _, _ in
                    .init(anchors: anchors, mirrored: mirrored)
                }, detectSubject: { data, _, _ in perPhoto[data] })
            } else {
                composer = TimelapseComposer()
            }
            for enabled in [false, true] {
                let options = TimelapseExportSettings(
                    renderSize: canvas, framesPerSecond: 5, includesWatermark: false,
                    overlay: .init(showAppMark: false), smartAlignment: enabled, alignmentSubject: subject
                )
                let movie = try await composer.makeVideo(from: input, settings: options, onProgress: { _ in })
                defer { try? FileManager.default.removeItem(at: movie) }
                let asset = AVURLAsset(url: movie)
                let duration = try await asset.load(.duration).seconds
                XCTAssertEqual(duration, Double(input.count) * 0.2 + TimelapseComposer.outroDuration, accuracy: 0.05)
                for index in input.indices {
                    let frame = try await AVAssetImageGenerator(asset: asset)
                        .image(at: CMTime(value: Int64(index * 6 + 2), timescale: 30)).image
                    XCTAssertEqual(frame.width, Int(canvas.width))
                    XCTAssertEqual(frame.height, Int(canvas.height))
                }
                let target = output.appendingPathComponent("\(source.id)-\(enabled ? "on" : "off").mp4")
                if FileManager.default.fileExists(atPath: target.path) {
                    _ = try FileManager.default.replaceItemAt(target, withItemAt: movie)
                } else {
                    try FileManager.default.copyItem(at: movie, to: target)
                }
            }
            let direct: String
            if replay[source.id] != nil {
                direct = "macOS production detector; simulator MP4"
            } else if subject.usesSceneRegistration {
                direct = "scene"
            } else if subject == .group {
                let mirrored = FrameAligner.coupleMirrorFlags(for: input.map(\.imageData))
                direct = "pair " + zip(input, mirrored).map {
                    let found = FrameAligner.pairAnchor(in: $0.imageData, mirrored: $1) != nil
                    return "\(found ? 1 : 0)/\($1 ? 1 : 0)"
                }.joined(separator: ",")
            } else {
                direct = "detected " + input.map {
                    FrameAligner.anchor(in: $0.imageData, subject: subject) == nil ? "0" : "1"
                }.joined(separator: ",")
            }
            report.append("\(source.id) \(direct)")
        }
        XCTAssertFalse(report.isEmpty)
        try report.joined(separator: "\n").write(to: output.appendingPathComponent("native-paths.txt"), atomically: true, encoding: .utf8)
    }

    func testVideoCategoryKeepsClipOrderAndPositionWithoutPhotoAlignment() async throws {
        let size = CGSize(width: 256, height: 256)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        var clips: [TimelapseFrame] = []
        var clipDurations: [CMTime] = []
        defer { clips.compactMap(\.videoFileURL).forEach { try? FileManager.default.removeItem(at: $0) } }
        for (index, x) in [48, 208].enumerated() {
            let still = UIGraphicsImageRenderer(size: size, format: format).image { _ in
                UIColor.black.setFill()
                UIRectFill(CGRect(origin: .zero, size: size))
                UIColor.white.setFill()
                UIRectFill(CGRect(x: x - 13, y: 115, width: 26, height: 26))
            }
            let jpeg = try XCTUnwrap(still.jpegData(compressionQuality: 0.94))
            let shot = TimelapseFrame(imageData: jpeg, capturedAt: .now)
            let video = try await TimelapseComposer().makeVideo(
                from: [shot, shot],
                settings: .init(renderSize: size, framesPerSecond: 4, includesWatermark: false, overlay: .init(showAppMark: false)),
                onProgress: { _ in }
            )
            clips.append(TimelapseFrame(imageData: jpeg, capturedAt: Date(timeIntervalSince1970: Double(index)), videoFileURL: video))
            clipDurations.append(try await AVURLAsset(url: video).load(.duration))
        }
        for option in [false, true] {
            let url = try await VideoClipComposer().makeVideo(from: clips, settings: .init(
                renderSize: size, framesPerSecond: 4, includesWatermark: false, overlay: .init(showAppMark: false),
                smartAlignment: option, alignmentSubject: AlignmentSubject(category: .video)
            ), onProgress: { _ in })
            defer { try? FileManager.default.removeItem(at: url) }
            let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
            generator.requestedTimeToleranceBefore = .zero
            generator.requestedTimeToleranceAfter = .zero
            let first = CMTime(value: 2, timescale: 30)
            for (index, time) in [first, clipDurations[0] + first].enumerated() {
                let frame = try await generator.image(at: time).image
                let row = try XCTUnwrap(frame.cropping(to: CGRect(x: 0, y: 126, width: 256, height: 4)))
                var luma = [UInt8](repeating: 0, count: 256 * 4)
                let decoded = luma.withUnsafeMutableBytes { pixels -> Bool in
                    guard let draw = CGContext(data: pixels.baseAddress, width: 256, height: 4, bitsPerComponent: 8,
                                               bytesPerRow: 256, space: CGColorSpaceCreateDeviceGray(),
                                               bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
                    draw.draw(row, in: CGRect(x: 0, y: 0, width: 256, height: 4))
                    return true
                }
                XCTAssertTrue(decoded)
                XCTAssertGreaterThan(luma[index == 0 ? 48 : 208], 210)
                XCTAssertLessThan(luma[index == 0 ? 208 : 48], 25)
            }
        }
    }

    private func makeFrames(_ source: Source) throws -> [TimelapseFrame] {
        let url = fixtureRoot.appendingPathComponent(source.board + ".png")
        let board = try XCTUnwrap(UIImage(contentsOfFile: url.path)?.cgImage)
        let width = board.width / 3
        let height = board.height / 3
        let frames = try (0..<3).map { col -> TimelapseFrame in
            let rect = CGRect(x: width * col + 3, y: height * source.row + 3, width: width - 6, height: height - 6)
            let tile = try XCTUnwrap(board.cropping(to: rect))
            return TimelapseFrame(imageData: try XCTUnwrap(UIImage(cgImage: tile).jpegData(compressionQuality: 0.95)),
                                  capturedAt: Date(timeIntervalSince1970: 86400 * Double(col)))
        }
        XCTAssertEqual(Set(frames.map(\.imageData)).count, frames.count)
        return frames
    }
}

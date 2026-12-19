import AVFoundation
import SwiftUI
import UIKit

/// Separate, disposable development app. No Photos/CloudKit/StoreKit or access
/// to the installed Flapse container. It compiles the production renderer.
@main
struct ProbeApp: App {
    var body: some Scene { WindowGroup { ProbeView() } }
}

struct ProbeView: View {
    @State private var status = "Starting"
    var body: some View {
        VStack(spacing: 14) {
            Text("Flapse Alignment QA").font(.title2)
            Text(status).font(.body.monospaced()).multilineTextAlignment(.center)
            Text("Synthetic fixtures only · separate from Flapse").font(.footnote)
        }
        .padding()
        .task { await renderAll() }
    }

    private struct Source: Decodable {
        let id: String
        let board: String
        let row: Int
    }

    @MainActor
    private func renderAll() async {
        do {
            let documents = try FileManager.default.url(for: .documentDirectory, in: .userDomainMask,
                                                        appropriateFor: nil, create: true)
            let output = documents.appendingPathComponent("NativeMultiView", isDirectory: true)
            try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
            let manifestURL = try resource("manifest", "json")
            let source = try JSONDecoder().decode([Source].self, from: Data(contentsOf: manifestURL))
            let extra = [Source(id: "pet-dog", board: "pets", row: 1),
                         Source(id: "pet-ambiguity", board: "pets", row: 2)]
            var report: [String] = []
            for item in source + extra {
                status = item.id
                let category = ProjectCategory(rawValue: item.id) ?? .pet
                let subject = AlignmentSubject(category: category)
                let shots = try photos(item)
                let direct: String
                if subject.usesSceneRegistration {
                    direct = "scene"
                } else if subject == .group {
                    let flags = FrameAligner.coupleMirrorFlags(for: shots.map(\.imageData))
                    direct = "pair " + zip(shots, flags).map {
                        let valid = FrameAligner.pairAnchor(in: $0.imageData, mirrored: $1) != nil
                        return "\(valid ? 1 : 0)/\($1 ? 1 : 0)"
                    }.joined(separator: ",")
                } else {
                    direct = "detected " + shots.map {
                        FrameAligner.anchor(in: $0.imageData, subject: subject) == nil ? "0" : "1"
                    }.joined(separator: ",")
                }
                let clock = ContinuousClock.now
                for enabled in [false, true] {
                    let options = TimelapseExportSettings(
                        renderSize: CGSize(width: 480, height: 480), framesPerSecond: 5, includesWatermark: false,
                        overlay: .init(showAppMark: false), smartAlignment: enabled, alignmentSubject: subject
                    )
                    let movie = try await TimelapseComposer().makeVideo(from: shots, settings: options, onProgress: { _ in })
                    let name = "\(item.id)-\(enabled ? "on" : "off").mp4"
                    try save(movie, to: output.appendingPathComponent(name))
                }
                report.append("\(item.id) \(direct) \(clock.duration(to: .now))")
                try report.joined(separator: "\n").write(to: output.appendingPathComponent("native-paths.txt"),
                                                             atomically: true, encoding: .utf8)
            }
            status = "video: validating clip order"
            let videoResult = try await verifyVideo(in: output)
            try videoResult.write(to: output.appendingPathComponent("video-qualification.txt"), atomically: true, encoding: .utf8)
            status = "Complete: \(report.count) photo series + video"
            try status.write(to: output.appendingPathComponent("complete.txt"), atomically: true, encoding: .utf8)
        } catch {
            status = String(describing: error)
        }
    }

    private func resource(_ name: String, _ type: String) throws -> URL {
        guard let url = Bundle.main.url(forResource: name, withExtension: type) else {
            throw CocoaError(.fileNoSuchFile)
        }
        return url
    }

    private func photos(_ entry: Source) throws -> [TimelapseFrame] {
        let url = try resource(entry.board, "png")
        guard let board = UIImage(contentsOfFile: url.path)?.cgImage else { throw CocoaError(.fileReadCorruptFile) }
        let width = board.width / 3
        let height = board.height / 3
        return try (0..<3).map { col in
            let crop = CGRect(x: width * col + 3, y: height * entry.row + 3, width: width - 6, height: height - 6)
            guard let tile = board.cropping(to: crop),
                  let jpeg = UIImage(cgImage: tile).jpegData(compressionQuality: 0.95) else {
                throw CocoaError(.fileReadCorruptFile)
            }
            return TimelapseFrame(imageData: jpeg, capturedAt: Date(timeIntervalSince1970: Double(col) * 86400))
        }
    }

    private func save(_ source: URL, to target: URL) throws {
        defer { try? FileManager.default.removeItem(at: source) }
        if FileManager.default.fileExists(atPath: target.path) {
            _ = try FileManager.default.replaceItemAt(target, withItemAt: source)
        } else {
            try FileManager.default.copyItem(at: source, to: target)
        }
    }

    @MainActor
    private func verifyVideo(in folder: URL) async throws -> String {
        let urls = ["plant-off.mp4", "interior_decor-off.mp4"].map { folder.appendingPathComponent($0) }
        let assets = urls.map { AVURLAsset(url: $0) }
        let firstDuration = try await assets[0].load(.duration)
        let probe = CMTime(value: 2, timescale: 30)
        let clocks = [probe, firstDuration + probe]
        var references: [[UInt8]] = []
        for asset in assets { references.append(try await fingerprint(asset, time: probe)) }
        let separation = difference(references[0], references[1])
        guard separation > 8 else { throw CocoaError(.fileReadCorruptFile) }
        let clips = urls.enumerated().map {
            TimelapseFrame(imageData: Data(), capturedAt: Date(timeIntervalSince1970: Double($0.offset)), videoFileURL: $0.element)
        }
        var errors: [[Double]] = []
        for flag in [false, true] {
            let movie = try await VideoClipComposer().makeVideo(from: clips, settings: .init(
                renderSize: CGSize(width: 480, height: 480), framesPerSecond: 4, includesWatermark: false,
                overlay: .init(showAppMark: false), smartAlignment: flag, alignmentSubject: AlignmentSubject(category: .video)
            ), onProgress: { _ in })
            let asset = AVURLAsset(url: movie)
            var current: [Double] = []
            for (i, time) in clocks.enumerated() {
                let frame = try await fingerprint(asset, time: time)
                current.append(difference(frame, references[i]))
            }
            errors.append(current)
            try save(movie, to: folder.appendingPathComponent(flag ? "video-on.mp4" : "video-off.mp4"))
        }
        guard errors.flatMap({ $0 }).allSatisfy({ $0 < 5 }) else { throw CocoaError(.fileReadCorruptFile) }
        return "Video clip order / position: PASS; input separation=\(separation); per-clip error for smart flag off/on=\(errors)"
    }

    private func fingerprint(_ asset: AVURLAsset, time: CMTime) async throws -> [UInt8] {
        let generator = AVAssetImageGenerator(asset: asset)
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        let image = try await generator.image(at: time).image
        var pixels = [UInt8](repeating: 0, count: 64 * 64)
        let rendered = pixels.withUnsafeMutableBytes { bytes -> Bool in
            guard let context = CGContext(data: bytes.baseAddress, width: 64, height: 64,
                                          bitsPerComponent: 8, bytesPerRow: 64, space: CGColorSpaceCreateDeviceGray(),
                                          bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: 64, height: 64))
            return true
        }
        guard rendered else { throw CocoaError(.fileReadCorruptFile) }
        return pixels
    }

    private func difference(_ a: [UInt8], _ b: [UInt8]) -> Double {
        Double(zip(a, b).reduce(0) { $0 + abs(Int($1.0) - Int($1.1)) }) / Double(a.count)
    }
}

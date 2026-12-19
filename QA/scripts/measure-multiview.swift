import AVFoundation
import Foundation
import Vision

/// Independent macOS measurement of the encoded iOS exports. No result feeds
/// back into the renderer. Missing detections remain missing in the output.
@main
struct MeasureMultiView {
    enum Mode: String { case face, body, belly, group, animal, scene }

    struct Tray: Codable {
        let id: String
        let board: String
        let row: Int
        var frames: [Frame]? = nil
        struct Frame: Codable { let file: String }
    }

    struct Observation: Codable {
        let x: Double
        let y: Double
        let size: Double?
        let roll: Double?
        let pairWidth: Double?

        init(_ point: CGPoint, size: Double? = nil, roll: Double? = nil, pairWidth: Double? = nil) {
            x = point.x; y = point.y; self.size = size; self.roll = roll; self.pairWidth = pairWidth
        }
    }

    struct Result: Codable {
        let id: String
        let mode: String
        let off: [Observation?]
        let on: [Observation?]
        let pairs: Int
        let offScatter: Double?
        let onScatter: Double?
    }

    static func main() async throws {
        guard CommandLine.arguments.count == 3 else { throw CocoaError(.fileReadInvalidFileName) }
        let manifest = try JSONDecoder().decode([Tray].self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))
        let outputs = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
        var results: [Result] = []
        let extra = [Tray(id: "pet-dog", board: "pets", row: 1), Tray(id: "pet-ambiguity", board: "pets", row: 2)]
        for entry in manifest + (manifest.contains { $0.frames != nil } ? [] : extra) where entry.id != "baby-mixed" {
            let mode: Mode = switch entry.id {
            case "fitness", "outfit": .body
            case "pregnancy": .belly
            case "capture_together": .group
            case "pet", "pet-dog", "pet-ambiguity": .animal
            case "plant", "interior_decor", "other": .scene
            default: .face
            }
            let off = outputs.appendingPathComponent(entry.id + "-off.mp4")
            let on = outputs.appendingPathComponent(entry.id + "-on.mp4")
            guard FileManager.default.fileExists(atPath: on.path) else { continue }
            guard mode != .scene else { continue }
            let a = try await measure(off, mode: mode, count: entry.frames?.count ?? 3)
            let b = try await measure(on, mode: mode, count: entry.frames?.count ?? 3)
            let paired = zip(a, b).compactMap { left, right -> (Observation, Observation)? in
                guard let left, let right else { return nil }
                return (left, right)
            }
            results.append(Result(id: entry.id, mode: mode.rawValue, off: a, on: b, pairs: paired.count,
                                  offScatter: scatter(paired.map(\.0)), onScatter: scatter(paired.map(\.1))))
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        FileHandle.standardOutput.write(try encoder.encode(results))
    }

    static func measure(_ url: URL, mode: Mode, count: Int) async throws -> [Observation?] {
        let asset = AVURLAsset(url: url)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        var observations: [Observation?] = []
        for index in 0..<count {
            let frame = try await generator.image(at: CMTime(value: Int64(index * 6 + 2), timescale: 30)).image
            observations.append(measure(frame, mode: mode))
        }
        return observations
    }

    static func measure(_ image: CGImage, mode: Mode) -> Observation? {
        let handler = VNImageRequestHandler(cgImage: image)
        switch mode {
        case .face, .group:
            let request = VNDetectFaceLandmarksRequest()
            guard (try? handler.perform([request])) != nil, let faces = request.results else { return nil }
            let visible = faces.filter { $0.confidence >= 0.3 }.sorted { area($0.boundingBox) > area($1.boundingBox) }
            if mode == .group {
                guard visible.count == 2 else { return nil }
                let a = visible[0].boundingBox, b = visible[1].boundingBox
                let center = CGPoint(x: (a.midX + b.midX) / 2, y: 1 - (a.midY + b.midY) / 2)
                return Observation(center, pairWidth: abs(a.midX - b.midX))
            }
            guard let face = visible.first else { return nil }
            let box = face.boundingBox
            if let left = eye(face.landmarks?.leftEye, box: box), let right = eye(face.landmarks?.rightEye, box: box) {
                let ordered = [left, right].sorted { $0.x < $1.x }
                return Observation(midpoint(left, right), size: box.height,
                                   roll: atan2(ordered[1].y - ordered[0].y, ordered[1].x - ordered[0].x))
            }
            return Observation(CGPoint(x: box.midX, y: 1 - box.midY), size: box.height)
        case .body, .belly:
            let request = VNDetectHumanBodyPoseRequest()
            guard (try? handler.perform([request])) != nil, let pose = request.results?.first else { return nil }
            func joint(_ key: VNHumanBodyPoseObservation.JointName) -> CGPoint? {
                guard let item = try? pose.recognizedPoint(key), item.confidence >= 0.24 else { return nil }
                return flip(item.location)
            }
            func pair(_ a: CGPoint?, _ b: CGPoint?) -> CGPoint? {
                if let a, let b { return midpoint(a, b) }
                return a ?? b
            }
            guard let top = pair(joint(.leftShoulder), joint(.rightShoulder)) ?? joint(.neck),
                  let bottom = pair(joint(.leftHip), joint(.rightHip)) ?? joint(.root) else { return nil }
            let t = mode == .belly ? 0.3 : 0.5
            return Observation(CGPoint(x: bottom.x + (top.x - bottom.x) * t,
                                       y: bottom.y + (top.y - bottom.y) * t),
                               size: hypot(top.x - bottom.x, top.y - bottom.y))
        case .animal:
            let request = VNDetectAnimalBodyPoseRequest()
            guard (try? handler.perform([request])) != nil,
                  let animal = request.results?.first,
                  let nose = try? animal.recognizedPoint(.nose), nose.confidence >= 0.3 else { return nil }
            return Observation(flip(nose.location))
        case .scene:
            return nil  // Stable landmark/line measurements are scene-specific.
        }
    }

    static func area(_ q: CGRect) -> Double { q.width * q.height }
    static func midpoint(_ a: CGPoint, _ b: CGPoint) -> CGPoint {
        CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
    }
    static func flip(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x, y: 1 - p.y) }

    static func eye(_ eye: VNFaceLandmarkRegion2D?, box: CGRect) -> CGPoint? {
        guard let points = eye?.normalizedPoints, !points.isEmpty else { return nil }
        let n = CGFloat(points.count)
        let p = CGPoint(x: points.reduce(0) { $0 + $1.x } / n, y: points.reduce(0) { $0 + $1.y } / n)
        return CGPoint(x: box.minX + p.x * box.width, y: 1 - box.minY - p.y * box.height)
    }

    static func scatter(_ points: [Observation]) -> Double? {
        guard points.count >= 2 else { return nil }
        let n = Double(points.count)
        let x = points.reduce(0) { $0 + $1.x } / n
        let y = points.reduce(0) { $0 + $1.y } / n
        return points.reduce(0) { $0 + hypot($1.x - x, $1.y - y) } / n
    }
}

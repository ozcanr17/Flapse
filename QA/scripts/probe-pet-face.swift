import AVFoundation
import Foundation

/// Runs the production detector on macOS, where the Animal Pose weights are
/// present. The synthetic 30 fps fixture holds each still for six frames.
@main
struct ProbePetFace {
    static func main() async throws {
        guard CommandLine.arguments.count == 2 else { throw CocoaError(.fileReadInvalidFileName) }
        let video = URL(fileURLWithPath: CommandLine.arguments[1])
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: video))
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        var output: [[String: Any]?] = []
        for index in 0..<9 {
            let frame = try await generator.image(at: CMTime(value: Int64(index * 6 + 2), timescale: 30)).image
            if let face = PetFaceLandmarks.detect(in: frame) {
                output.append(["x": face.nose.x, "y": face.nose.y, "height": face.height,
                               "roll": face.roll ?? 0, "confidence": face.confidence])
            } else {
                output.append(nil)
            }
        }
        let encoderReady: [Any] = output.map { value in
            if let value { return value }
            return NSNull()
        }
        let data = try JSONSerialization.data(withJSONObject: encoderReady, options: [.prettyPrinted, .sortedKeys])
        FileHandle.standardOutput.write(data)
    }
}

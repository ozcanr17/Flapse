import AVFoundation
import Foundation
import Vision

func point(_ image: CGImage) throws -> CGPoint? {
    let request = VNDetectAnimalBodyPoseRequest()
    try VNImageRequestHandler(cgImage: image).perform([request])
    guard let pose = request.results?.first,
          let nose = try? pose.recognizedPoint(.nose), nose.confidence >= 0.3 else { return nil }
    return CGPoint(x: nose.location.x, y: 1 - nose.location.y)
}

func movement(_ points: [CGPoint]) -> CGFloat {
    guard !points.isEmpty else { return 0 }
    let center = CGPoint(x: points.map(\.x).reduce(0, +) / CGFloat(points.count),
                         y: points.map(\.y).reduce(0, +) / CGFloat(points.count))
    return points.map { hypot($0.x - center.x, $0.y - center.y) }.reduce(0, +) / CGFloat(points.count)
}

guard CommandLine.arguments.count == 3 else {
    throw CocoaError(.fileReadInvalidFileName)
}
var observations: [[CGPoint?]] = []
for path in CommandLine.arguments.dropFirst() {
    let generator = AVAssetImageGenerator(asset: AVURLAsset(url: URL(fileURLWithPath: path)))
    generator.requestedTimeToleranceBefore = .zero
    generator.requestedTimeToleranceAfter = .zero
    var series: [CGPoint?] = []
    for index in 0..<9 {
        let frame = try await generator.image(at: CMTime(value: Int64(index * 6 + 2), timescale: 30)).image
        series.append(try point(frame))
    }
    observations.append(series)
}
let paired = zip(observations[0], observations[1]).compactMap { before, after -> (CGPoint, CGPoint)? in
    guard let before, let after else { return nil }
    return (before, after)
}
for index in observations[0].indices {
    print("frame", index + 1, "off:", observations[0][index] as Any, "on:", observations[1][index] as Any)
}
print("paired", paired.count, "of 9")
print("mean distance from own series center (% of canvas):", movement(paired.map(\.0)) * 100,
      "->", movement(paired.map(\.1)) * 100)

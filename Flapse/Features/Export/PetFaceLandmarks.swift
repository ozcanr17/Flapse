import CoreGraphics
import Vision

/// Head geometry only. Never use a body box or the composition's most salient
/// feature as a substitute for a face. Coordinates are normalized, top-left.
enum PetFaceLandmarks {
    enum Joint: Hashable { case nose, leftEye, rightEye, leftEar, rightEar }

    struct Point {
        let location: CGPoint
        let confidence: Float
    }

    struct Face {
        let nose: CGPoint
        let height: CGFloat
        let roll: CGFloat?
        let confidence: Float
        let points: [Joint: Point]
    }

    static func detect(in image: CGImage, cancelled: () -> Bool = { Task.isCancelled }) -> Face? {
        guard !cancelled() else { return nil }
        let frameSize = CGSize(width: image.width, height: image.height)
        let unit = CGRect(x: 0, y: 0, width: 1, height: 1)
        do {
            let faces = try poses(in: image, region: unit, frameSize: frameSize)
            guard !cancelled() else { return nil }

            // A single pose can belong to the background animal while the
            // closer face is too occluded for pose. Consult independent body
            // detections before trusting even a high-confidence single pose.
            let request = VNRecognizeAnimalsRequest()
            guard (try? VNImageRequestHandler(cgImage: image).perform([request])) != nil else { return unambiguousFace(faces) }
            let boxes = (request.results ?? []).filter { ($0.labels.first?.confidence ?? 0) >= 0.55 }
            guard !hasDistinctAnimals(boxes.map(\.boundingBox)) else { return nil }
            if faces.count > 1 { return unambiguousFace(faces) }
            if let face = faces.first, face.confidence >= 0.45 { return face }
            // Retry a distant/profile face within the single detected body.
            guard boxes.count == 1, let box = boxes.first?.boundingBox, !cancelled() else { return faces.first }
            let topLeft = CGRect(x: box.minX, y: 1 - box.maxY, width: box.width, height: box.height)
            let expanded = topLeft.insetBy(dx: -0.08 * box.width, dy: -0.14 * box.height).intersection(unit)
            let pixels = CGRect(x: expanded.minX * frameSize.width, y: expanded.minY * frameSize.height,
                                width: expanded.width * frameSize.width, height: expanded.height * frameSize.height)
                .integral.intersection(CGRect(origin: .zero, size: frameSize))
            guard pixels.width >= 32, pixels.height >= 32,
                  min(box.width, box.height) < 0.75, let crop = image.cropping(to: pixels) else { return faces.first }
            let actual = CGRect(x: pixels.minX / frameSize.width, y: pixels.minY / frameSize.height,
                                width: pixels.width / frameSize.width, height: pixels.height / frameSize.height)
            let retried = (try? poses(in: crop, region: actual, frameSize: frameSize)) ?? []
            guard let candidate = unambiguousFace(retried) else { return faces.first }
            return candidate.confidence >= (faces.first?.confidence ?? 0) ? candidate : faces.first
        } catch {
            return nil
        }
    }

    static func hasDistinctAnimals(_ boxes: [CGRect]) -> Bool {
        let ranked = boxes.sorted { $0.width * $0.height > $1.width * $1.height }
        guard let primary = ranked.first else { return false }
        let primaryArea = primary.width * primary.height
        return ranked.dropFirst().contains { box in
            let area = box.width * box.height
            guard area >= primaryArea * 0.25 else { return false }
            let shared = primary.intersection(box)
            let overlap = shared.isNull ? 0 : shared.width * shared.height / max(area, 0.001)
            return overlap < 0.52 && hypot(primary.midX - box.midX, primary.midY - box.midY) > 0.15
        }
    }

    private static func poses(in image: CGImage, region: CGRect, frameSize: CGSize) throws -> [Face] {
        let request = VNDetectAnimalBodyPoseRequest()
        try VNImageRequestHandler(cgImage: image).perform([request])
        let joints: [(Joint, VNAnimalBodyPoseObservation.JointName)] = [
            (.nose, .nose), (.leftEye, .leftEye), (.rightEye, .rightEye),
            (.leftEar, .leftEarTop), (.rightEar, .rightEarTop)
        ]
        return (request.results ?? []).compactMap { observation in
            var points: [Joint: Point] = [:]
            for (key, joint) in joints {
                guard let point = try? observation.recognizedPoint(joint) else { continue }
                let location = CGPoint(x: region.minX + point.location.x * region.width,
                                       y: region.minY + (1 - point.location.y) * region.height)
                points[key] = Point(location: location, confidence: point.confidence)
            }
            return geometry(points, frameSize: frameSize)
        }
    }

    private static func unambiguousFace(_ faces: [Face]) -> Face? {
        let ordered = faces.sorted { $0.height * CGFloat($0.confidence) > $1.height * CGFloat($1.confidence) }
        guard let first = ordered.first else { return nil }
        if ordered.count > 1 {
            let second = ordered[1]
            // Some requests return overlapping detections of the same animal.
            let separated = hypot(first.nose.x - second.nose.x, first.nose.y - second.nose.y) > 0.08
            if separated && first.height * CGFloat(first.confidence) < 1.7 * second.height * CGFloat(second.confidence) {
                return nil
            }
        }
        return first
    }

    static func geometry(_ observations: [Joint: Point], frameSize: CGSize) -> Face? {
        let points = observations.filter { _, point in
            point.confidence >= 0.22 && (0...1).contains(point.location.x) && (0...1).contains(point.location.y)
        }
        guard let nose = points[.nose], nose.confidence >= 0.30, frameSize.height > 0 else { return nil }
        let aspect = frameSize.width / frameSize.height
        func distance(_ a: Point, _ b: Point) -> CGFloat {
            hypot((a.location.x - b.location.x) * aspect, a.location.y - b.location.y)
        }

        // Nose-to-eye remains the same anatomical measurement when the far eye
        // is occluded. Nose-to-ear is only used when neither eye is visible.
        let eyes = [points[.leftEye], points[.rightEye]].compactMap { $0 }
        let ears = [points[.leftEar], points[.rightEar]].compactMap { $0 }
        let measurements = (eyes.isEmpty ? ears : eyes).map { distance(nose, $0) }.filter { (0.012...0.42).contains($0) }
        guard !measurements.isEmpty else { return nil }
        let height = min(max(measurements.reduce(0, +) / CGFloat(measurements.count) * (eyes.isEmpty ? 1.1 : 2.35), 0.05), 0.65)

        var roll: CGFloat?
        if eyes.count == 2, distance(eyes[0], eyes[1]) >= 0.027 {
            let ordered = eyes.sorted { $0.location.x < $1.location.x }
            let delta = CGPoint(x: (ordered[1].location.x - ordered[0].location.x) * aspect,
                                y: ordered[1].location.y - ordered[0].location.y)
            let value = atan2(delta.y, delta.x)
            // A nearly vertical eye line on a profile often isn't camera roll.
            if abs(value) <= 26 * .pi / 180 { roll = value }
        }
        return Face(nose: nose.location, height: height, roll: roll,
                    confidence: nose.confidence, points: points)
    }
}

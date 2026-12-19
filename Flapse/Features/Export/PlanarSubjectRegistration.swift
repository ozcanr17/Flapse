import CoreGraphics
import Vision
import simd

/// A page/canvas can change much of its color and texture between photos. Its
/// four corners are better registration evidence than the pixels being painted.
enum PlanarSubjectRegistration {
    struct Projection {
        let imageCorners: [CGPoint] // Full source crop, projected into the reference crop.
    }
    struct Surface {
        let corners: [CGPoint] // TL, TR, BR, BL; normalized top-left
        let confidence: Float

        var center: CGPoint {
            CGPoint(x: corners.reduce(0) { $0 + $1.x } / 4,
                    y: corners.reduce(0) { $0 + $1.y } / 4)
        }

        var perimeterBasis: CGAffineTransform {
            let a = corners[0], b = corners[1], c = corners[2], d = corners[3]
            return CGAffineTransform(a: (b.x - a.x + c.x - d.x) * 0.5,
                                     b: (b.y - a.y + c.y - d.y) * 0.5,
                                     c: (d.x - a.x + c.x - b.x) * 0.5,
                                     d: (d.y - a.y + c.y - b.y) * 0.5,
                                     tx: center.x, ty: center.y)
        }

        var area: CGFloat {
            let t = perimeterBasis
            return t.a * t.d - t.b * t.c
        }

        var aspect: CGFloat {
            let t = perimeterBasis
            return hypot(t.a, t.b) / max(hypot(t.c, t.d), 0.001)
        }
    }

    static func candidates(in image: CGImage) -> [Surface] {
        let request = VNDetectRectanglesRequest()
        request.maximumObservations = 5
        request.minimumConfidence = 0.77
        request.minimumSize = 0.39
        request.minimumAspectRatio = 0.56
        request.quadratureTolerance = 20
        guard (try? VNImageRequestHandler(cgImage: image).perform([request])) != nil else { return [] }
        return (request.results ?? []).compactMap { result in
            let corners = [result.topLeft, result.topRight, result.bottomRight, result.bottomLeft]
                .map { CGPoint(x: $0.x, y: 1 - $0.y) }
            let surface = Surface(corners: corners, confidence: result.confidence)
            guard (0.22...0.89).contains(surface.area),
                  abs(surface.center.x - 0.5) <= 0.22, abs(surface.center.y - 0.5) <= 0.22,
                  corners.allSatisfy({ (0.009...0.991).contains($0.x) && (0.009...0.991).contains($0.y) })
            else { return nil }
            return surface
        }
    }

    static func estimate(reference: Surface, target: Surface, partialOutline: Bool = false) -> CGAffineTransform? {
        guard reference.area > 0.1, target.area > 0.1,
              abs(log(target.aspect / reference.aspect)) < (partialOutline ? 0.36 : 0.13) else { return nil }
        let transform = target.perimeterBasis.inverted().concatenating(reference.perimeterBasis)
        let residual = zip(target.corners, reference.corners).reduce(CGFloat(0)) { error, pair in
            let mapped = pair.0.applying(transform)
            return max(error, hypot(mapped.x - pair.1.x, mapped.y - pair.1.y))
        }
        return residual < (partialOutline ? 0.085 : 0.035) ? transform : nil
    }

    /// A page on a table is a plane: match its four corners rather than
    /// averaging the rotation of the near edge and the far edge.
    static func projection(reference: Surface, target: Surface) -> Projection? {
        func toQuad(_ quad: [CGPoint]) -> simd_double3x3? {
            guard quad.count == 4 else { return nil }
            let p = quad[0], q = quad[1], r = quad[2], s = quad[3]
            let a = q.x - r.x, b = s.x - r.x
            let c = q.y - r.y, d = s.y - r.y
            let det = a * d - b * c
            guard abs(det) > 0.055 else { return nil }
            let x = p.x - q.x + r.x - s.x
            let y = p.y - q.y + r.y - s.y
            let g = (x * d - b * y) / det
            let h = (a * y - x * c) / det
            return simd_double3x3(
                SIMD3(q.x - p.x + g * q.x, q.y - p.y + g * q.y, g),
                SIMD3(s.x - p.x + h * s.x, s.y - p.y + h * s.y, h),
                SIMD3(p.x, p.y, 1)
            )
        }
        guard let to = toQuad(reference.corners), let from = toQuad(target.corners),
              abs(from.determinant) > 0.12 else { return nil }
        let projection = to * from.inverse
        let outer = [CGPoint.zero, CGPoint(x: 1, y: 0), CGPoint(x: 1, y: 1), CGPoint(x: 0, y: 1)]
        var mapped: [CGPoint] = []
        for point in outer {
            let q = projection * SIMD3<Double>(point.x, point.y, 1)
            guard q.z.isFinite, q.z > 0.48 else { return nil }
            let x = q.x / q.z, y = q.y / q.z
            guard (-0.48...1.48).contains(x), (-0.48...1.48).contains(y) else { return nil }
            mapped.append(CGPoint(x: x, y: y))
        }
        return Projection(imageCorners: mapped)
    }
}

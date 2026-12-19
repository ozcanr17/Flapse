import CoreGraphics
import Foundation

/// Scene-specific fallback references. They shift the framing only: no
/// perspective is invented for a three-dimensional scene with low overlap.
enum StructuralAlignment {
    struct Reference {
        let point: CGPoint
        let confidence: Double
    }

    private struct Pixel {
        let r: Double, g: Double, b: Double
        var luma: Double { r * 0.213 + g * 0.715 + b * 0.072 }
        var foliage: Bool { g - r > 5 && g - b > 12 && g > 35 }
    }

    private struct Raster {
        static let side = 96
        let bytes: [UInt8]
        init?(_ image: CGImage) {
            let s = Self.side
            var data = [UInt8](repeating: 0, count: s * s * 4)
            let success = data.withUnsafeMutableBytes { target -> Bool in
                guard let draw = CGContext(data: target.baseAddress, width: s, height: s,
                                           bitsPerComponent: 8, bytesPerRow: s * 4,
                                           space: CGColorSpaceCreateDeviceRGB(),
                                           bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
                draw.interpolationQuality = .medium
                draw.draw(image, in: CGRect(x: 0, y: 0, width: s, height: s))
                return true
            }
            guard success else { return nil }
            bytes = data
        }
        subscript(x: Int, y: Int) -> Pixel {
            let index = (y * Self.side + x) * 4
            return Pixel(r: Double(bytes[index]), g: Double(bytes[index + 1]), b: Double(bytes[index + 2]))
        }
    }

    /// Detects the junction of two supported ceiling/wall boundaries. Bounding
    /// the search to the upper wall and requiring both arms avoids a couch,
    /// plant, or single window edge steering the frame.
    static func roomCorner(in image: CGImage, diagnostic: (([Reference]) -> Void)? = nil) -> Reference? {
        guard let raster = Raster(image) else { return nil }
        let n = Raster.side
        var gradients = [Double](repeating: 0, count: n * n)
        for y in 3..<(n / 2 + 2) {
            for x in 1..<(n - 1) {
                let above = raster[x, y - 2].luma
                let below = raster[x, y + 2].luma
                gradients[y * n + x] = max(-22, min(46, above - below))
            }
        }
        let slopes = [0.10, 0.16, 0.22, 0.29, 0.37, 0.46, 0.56]
        func ray(x: Int, y: Int, direction: Int, slope: Double) -> Double {
            var sum = 0.0, count = 0, support = 0
            for offset in stride(from: 6, through: 30, by: 2) {
                let i = x + direction * offset
                let j = y - Int((Double(offset) * slope).rounded())
                guard i >= 1, i < n - 1, j >= 4, j < n / 2 else { continue }
                let value = max(gradients[j * n + i], gradients[(j - 1) * n + i] * 0.84,
                                gradients[(j + 1) * n + i] * 0.84)
                sum += value
                count += 1
                if value > 10 { support += 1 }
            }
            guard count >= 8, support * 4 >= count * 3 else { return -1 }
            return sum / Double(count)
        }
        func wallJunction(x: Int, y: Int) -> Double {
            var differences: [Double] = []
            for down in stride(from: 5, through: 23, by: 2) {
                let row = y + down
                let left = (raster[x - 4, row].luma + raster[x - 2, row].luma) * 0.5
                let right = (raster[x + 4, row].luma + raster[x + 2, row].luma) * 0.5
                differences.append(left - right)
            }
            differences.sort()
            // A consistent luminance split below the ceiling rules out
            // sliding the corner candidate along a single horizontal trim.
            let median = differences[differences.count / 2]
            let agree = differences.reduce(0) { $0 + ($1 * median > 0 ? 1 : 0) }
            return agree >= 8 ? min(abs(median), 18) : 0
        }
        var candidates: [Reference] = []
        for y in stride(from: 8, through: 45, by: 1) {
            for x in stride(from: 14, through: 82, by: 1) {
                let left = slopes.map { ray(x: x, y: y, direction: -1, slope: $0) }.max() ?? -1
                guard left >= 13 else { continue }
                let right = slopes.map { ray(x: x, y: y, direction: 1, slope: $0) }.max() ?? -1
                guard right >= 13 else { continue }
                let vertical = wallJunction(x: x, y: y)
                guard vertical >= 2.5 else { continue }
                let score = min(left, right) * 0.60 + max(left, right) * 0.40 + vertical * 1.45
                candidates.append(Reference(point: CGPoint(x: Double(x) / Double(n), y: Double(y) / Double(n)),
                                            confidence: score))
            }
        }
        let ranked = candidates.sorted { $0.confidence > $1.confidence }
        if let diagnostic {
            var peaks: [Reference] = []
            for candidate in ranked {
                if !peaks.contains(where: { hypot($0.point.x - candidate.point.x, $0.point.y - candidate.point.y) < 0.08 }) {
                    peaks.append(candidate)
                }
                if peaks.count == 5 { break }
            }
            diagnostic(peaks)
        }
        guard let winner = ranked.first, winner.confidence >= 17 else { return nil }
        // Several close peaks along the same crown molding are one ridge, not
        // separate room corners. Competing junctions at different levels are
        // ambiguous; treat them as a cut rather than choosing new furniture.
        if ranked.contains(where: {
            abs($0.point.y - winner.point.y) > 0.11 && $0.confidence >= winner.confidence * 0.98
        }) { return nil }
        var x = 0.0, y = 0.0, weight = 0.0
        for candidate in ranked where abs(candidate.point.y - winner.point.y) < 0.043
            && candidate.confidence >= winner.confidence * 0.86 {
            let w = candidate.confidence - winner.confidence * 0.85
            x += candidate.point.x * w
            y += candidate.point.y * w
            weight += w
        }
        guard weight > 0 else { return nil }
        return Reference(point: CGPoint(x: x / weight, y: y / weight), confidence: winner.confidence)
    }

    /// Follows the horizontal location of a coherent lower foliage cluster
    /// when the whole scene cannot register. Vertical alignment stays untouched
    /// because leaves extending upward/downward are part of the actual growth.
    static func plantAxis(in image: CGImage) -> Reference? {
        guard let raster = Raster(image) else { return nil }
        let n = Raster.side
        var todo = [Bool](repeating: false, count: n * n)
        for y in 14..<78 {
            for x in 8..<88 where raster[x, y].foliage { todo[y * n + x] = true }
        }
        var components: [(weight: Double, ref: Reference)] = []
        for start in todo.indices where todo[start] {
            var points = [start], head = 0
            todo[start] = false
            var minX = n, minY = n, maxX = 0, maxY = 0
            while head < points.count {
                let index = points[head]
                head += 1
                let x = index % n, y = index / n
                minX = min(minX, x); maxX = max(maxX, x)
                minY = min(minY, y); maxY = max(maxY, y)
                for neighbor in [index - 1, index + 1, index - n, index + n]
                    where todo.indices.contains(neighbor) && todo[neighbor] {
                    todo[neighbor] = false
                    points.append(neighbor)
                }
            }
            guard points.count >= 12, maxY >= 40, minX > 8, maxX < 87, minY > 14, maxY < 77,
                  maxX - minX >= 3, maxX - minX < 57 else { continue }
            let lower = points.filter { $0 / n >= minY + (maxY - minY) / 2 }
            guard !lower.isEmpty else { continue }
            let mean = Double(lower.reduce(0) { $0 + $1 % n }) / Double(lower.count * n)
            guard (0.22...0.78).contains(mean) else { continue }
            let weight = sqrt(Double(points.count)) / (1 + abs(mean - 0.5) * 2)
            components.append((weight, Reference(point: CGPoint(x: mean, y: 0.5), confidence: weight)))
        }
        let ranked = components.sorted { $0.weight > $1.weight }
        guard let best = ranked.first else { return nil }
        if ranked.dropFirst().contains(where: { abs($0.ref.point.x - best.ref.point.x) > 0.14 && $0.weight > best.weight * 0.74 }) {
            return nil
        }
        return best.ref
    }

    /// Recovers a high-contrast plane whose corners are partly outside the
    /// photo. The required four long, consistently polarized segments are
    /// observed; only their intersections may be outside the captured pixels.
    static func planeOutline(in image: CGImage, near reference: PlanarSubjectRegistration.Surface) -> PlanarSubjectRegistration.Surface? {
        guard let raster = Raster(image) else { return nil }
        let n = Raster.side
        let n1 = Double(n - 1)
        var ink = [Double](repeating: 0, count: n * n)
        for y in 0..<n {
            for x in 0..<n {
                let p = raster[x, y]
                ink[y * n + x] = p.luma - 0.38 * (p.r - p.b)
            }
        }
        func sample(_ x: Int, _ y: Int) -> Double? {
            guard (0..<n).contains(x), (0..<n).contains(y) else { return nil }
            return ink[y * n + x]
        }
        struct Line { var cross: Double; var slope: Double; var strength: Double }
        func line(side: Int, expected: Double, expectedSlope: Double) -> Line? {
            let vertical = side == 1 || side == 3
            let inward = side == 0 || side == 3 ? 1 : -1
            var best: Line?
            let start = max(-10, Int((expected - 0.28) * n1))
            let end = min(n + 9, Int((expected + 0.28) * n1))
            guard start < end else { return nil }
            for crossing in start...end {
                for turn in -12...12 {
                    let slope = Double(turn) * 0.045
                    guard abs(slope - expectedSlope) <= 0.52 else { continue }
                    var hits = 0, visible = 0
                    var edgeStrength = 0.0
                    var firstHit = n, lastHit = 0
                    for point in stride(from: 6, to: n - 6, by: 2) {
                        let at = Int((Double(crossing) + slope * (Double(point) - n1 * 0.5)).rounded())
                        let u = at + 2 * inward, v = at - 2 * inward
                        let inside = vertical ? sample(u, point) : sample(point, u)
                        let outside = vertical ? sample(v, point) : sample(point, v)
                        guard let inside, let outside else { continue }
                        visible += 1
                        let value = inside - outside
                        if value >= 19 {
                            hits += 1
                            firstHit = min(firstHit, point)
                            lastHit = max(lastHit, point)
                            edgeStrength += min(value, 95)
                        }
                    }
                    guard visible >= 13, hits >= 9, hits * 5 >= visible * 2, lastHit - firstHit >= 26 else { continue }
                    let score = edgeStrength / Double(visible) + Double(hits) * 0.30
                    if score > (best?.strength ?? 0) {
                        best = Line(cross: Double(crossing) / n1, slope: slope, strength: score)
                    }
                }
            }
            return best
        }
        var edges: [Line] = []
        for side in 0..<4 {
            let a = reference.corners[side], b = reference.corners[(side + 1) % 4]
            let vertical = side == 1 || side == 3
            let along = vertical ? b.y - a.y : b.x - a.x
            let against = vertical ? b.x - a.x : b.y - a.y
            guard abs(along) > 0.3 else { return nil }
            let slope = against / along
            let origin = vertical ? a.x - slope * (a.y - 0.5) : a.y - slope * (a.x - 0.5)
            // This fallback handles a lighter plane against a darker
            // surround only. Other materials use the ordinary registration.
            guard let match = line(side: side, expected: origin, expectedSlope: slope) else { return nil }
            edges.append(match)
        }
        func intersect(_ horizontal: Line, _ vertical: Line) -> CGPoint? {
            let h = horizontal.cross - 0.5 * horizontal.slope
            let v = vertical.cross - 0.5 * vertical.slope
            let determinant = 1 - horizontal.slope * vertical.slope
            guard abs(determinant) > 0.5 else { return nil }
            let x = (v + vertical.slope * h) / determinant
            let y = h + horizontal.slope * x
            guard (-0.19...1.19).contains(x), (-0.19...1.19).contains(y) else { return nil }
            return CGPoint(x: x, y: y)
        }
        guard let tl = intersect(edges[0], edges[3]), let tr = intersect(edges[0], edges[1]),
              let br = intersect(edges[2], edges[1]), let bl = intersect(edges[2], edges[3])
        else { return nil }
        let surface = PlanarSubjectRegistration.Surface(corners: [tl, tr, br, bl], confidence: 0.8)
        guard (0.24...1.04).contains(surface.area),
              (0.68...1.48).contains(surface.aspect / reference.aspect) else { return nil }
        return surface
    }
}

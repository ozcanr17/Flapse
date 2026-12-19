import CoreGraphics
import Foundation

struct SceneSimilarityMatcher {
    private static let side = 64
    private let reference: [UInt8]
    private let target: [UInt8]

    init?(reference: CGImage, target: CGImage) {
        guard let reference = Self.luma(reference), let target = Self.luma(target) else { return nil }
        self.reference = reference
        self.target = target
    }

    private struct Candidate {
        var x = 0.0
        var y = 0.0
        var angle = 0.0
        var scale = 1.0

        var referenceToTarget: CGAffineTransform {
            CGAffineTransform(translationX: -0.5, y: -0.5)
                .concatenating(CGAffineTransform(rotationAngle: angle).scaledBy(x: scale, y: scale))
                .concatenating(CGAffineTransform(translationX: 0.5 + x, y: 0.5 + y))
        }
    }

    func score(targetToReference: CGAffineTransform) -> Double {
        score(referenceToTarget: targetToReference.inverted())
    }

    func confirmsLandmark(center: CGPoint, radius: CGFloat, targetToReference: CGAffineTransform) -> Bool {
        guard center.x.isFinite, center.y.isFinite, radius.isFinite, radius > 0 else { return false }
        let region = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        return score(referenceToTarget: targetToReference.inverted(), region: region) >= 0.94
    }

    enum LandmarkMatch {
        case missing
        case ambiguous
        case match(targetToReference: CGAffineTransform, score: Double)
    }

    /// Track the texture around the last trusted landmark independently of the
    /// room. A sofa can remain still while the cat moves to the other side.
    func matchLandmark(center: CGPoint, radius: CGFloat, preferred: CGAffineTransform?) -> LandmarkMatch {
        let region = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        struct Peak {
            let transform: CGAffineTransform
            let position: CGPoint
            let score: Double
        }
        func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat { hypot(a.x - b.x, a.y - b.y) }
        func peak(_ transform: CGAffineTransform) -> Peak? {
            let position = center.applying(transform)
            guard (0.03...0.97).contains(position.x), (0.03...0.97).contains(position.y),
                  abs(position.x - center.x) <= 0.235, abs(position.y - center.y) <= 0.235 else { return nil }
            let value = score(referenceToTarget: transform, region: region)
            return value > -1 ? Peak(transform: transform, position: position, score: value) : nil
        }
        func translatedPatch(x: CGFloat, y: CGFloat, scale: CGFloat) -> CGAffineTransform {
            CGAffineTransform(translationX: -center.x, y: -center.y)
                .concatenating(CGAffineTransform(scaleX: scale, y: scale))
                .concatenating(CGAffineTransform(translationX: center.x + x, y: center.y + y))
        }
        var coarse: [Peak] = []
        if let preferred, let geometry = peak(preferred.inverted()) { coarse.append(geometry) }
        for x in -5...5 {
            if Task.isCancelled { return .missing }
            for y in -5...5 {
                for scale: CGFloat in [0.91, 1, 1.09] {
                    if let candidate = peak(translatedPatch(x: CGFloat(x) * 0.043, y: CGFloat(y) * 0.043, scale: scale)) {
                        coarse.append(candidate)
                    }
                }
            }
        }
        var seeds: [Peak] = []
        for candidate in coarse.sorted(by: { $0.score > $1.score }) {
            if !seeds.contains(where: { distance($0.position, candidate.position) < 0.065 }) {
                seeds.append(candidate)
                if seeds.count == 5 { break }
            }
        }
        // Refine several spatially distinct hypotheses, not just the strongest
        // one. Two near-equal separated peaks indicate a duplicate/distractor.
        let refined = seeds.map { seed in
            var best = seed
            for step: CGFloat in [0.017, 0.008, 0.0035] {
                let origin = best.transform
                for dx in -1...1 {
                    for dy in -1...1 {
                        let transform = origin.concatenating(
                            CGAffineTransform(translationX: CGFloat(dx) * step, y: CGFloat(dy) * step)
                        )
                        if let candidate = peak(transform), candidate.score > best.score { best = candidate }
                    }
                }
            }
            return best
        }.sorted { $0.score > $1.score }
        guard let best = refined.first, best.score >= 0.90 else { return .missing }
        if refined.dropFirst().contains(where: { distance($0.position, best.position) >= 0.065 && $0.score >= best.score - 0.075 }) {
            return .ambiguous
        }
        return .match(targetToReference: best.transform.inverted(), score: best.score)
    }

    func confirmsMirror() -> Bool {
        let mirrored = score(referenceToTarget: CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: 1, ty: 0))
        let original = score(referenceToTarget: .identity)
        return mirrored >= 0.93 && mirrored - original >= 0.20
    }

    func solve() -> CGAffineTransform? {
        solve { score(referenceToTarget: $0) }
    }

    /// Match the persistent light/dark boundary of a selected plane. Interior
    /// pixels can change completely, and an off-screen corner need not make
    /// the other three visible sides useless.
    func solvePlane(corners: [CGPoint], preferred: CGAffineTransform?) -> CGAffineTransform? {
        guard corners.count == 4 else { return nil }
        let center = CGPoint(x: corners.reduce(0) { $0 + $1.x } / 4, y: corners.reduce(0) { $0 + $1.y } / 4)
        let span = Double(Self.side - 1)
        struct Sample {
            let inside: CGPoint
            let outside: CGPoint
            let sign: Double
        }
        var sides: [[Sample]] = []
        for index in corners.indices {
            let a = corners[index]
            let b = corners[(index + 1) % corners.count]
            var samples: [Sample] = []
            for tick in 2...16 {
                let t = Double(tick) / 18
                let border = CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
                let dx = center.x - border.x
                let dy = center.y - border.y
                let length = max(hypot(dx, dy), 0.001)
                let step = 1.65 / span
                let inside = CGPoint(x: border.x + step * dx / length, y: border.y + step * dy / length)
                let outside = CGPoint(x: border.x - step * dx / length, y: border.y - step * dy / length)
                guard let near = luma(at: inside, in: reference), let far = luma(at: outside, in: reference),
                      abs(near - far) >= 21 else { continue }
                samples.append(Sample(inside: inside, outside: outside, sign: near > far ? 1 : -1))
            }
            sides.append(samples)
        }
        guard sides.filter({ $0.count >= 7 }).count >= 3 else { return nil }

        func boundaryScore(_ transform: CGAffineTransform) -> Double {
            var sideScores = [Double](repeating: -1, count: 4)
            for (side, samples) in sides.enumerated() where samples.count >= 7 {
                var sum = 0.0, count = 0
                for sample in samples {
                    guard let near = luma(at: sample.inside.applying(transform), in: target),
                          let far = luma(at: sample.outside.applying(transform), in: target) else { continue }
                    sum += min(max((near - far) * sample.sign / 54, -1), 1)
                    count += 1
                }
                if count >= max(5, samples.count * 2 / 3) { sideScores[side] = sum / Double(count) }
            }
            let strong = sideScores.filter { $0 >= 0.48 }
            let horizontal = max(sideScores[0], sideScores[2])
            let vertical = max(sideScores[1], sideScores[3])
            guard horizontal >= 0.50, vertical >= 0.50, strong.count >= 2 else { return -1 }
            return strong.reduce(0, +) / Double(strong.count) - Double(4 - strong.count) * 0.08
        }

        let direct = preferred.map { boundaryScore($0.inverted()) } ?? -1
        if direct >= 0.81 { return preferred }
        let estimate = solve(score: boundaryScore, forPlane: true)
        if let estimate, boundaryScore(estimate.inverted()) > direct + 0.025 { return estimate }
        if direct >= 0.66 { return preferred }
        return estimate
    }

    private func luma(at point: CGPoint, in pixels: [UInt8]) -> Double? {
        let side = Self.side
        let edge = Double(side - 1)
        let x = point.x * edge, y = point.y * edge
        guard x >= 0, y >= 0, x < edge, y < edge else { return nil }
        let ix = Int(x), iy = Int(y)
        let fx = x - Double(ix), fy = y - Double(iy)
        let index = iy * side + ix
        let top = Double(pixels[index]) * (1 - fx) + Double(pixels[index + 1]) * fx
        let bottom = Double(pixels[index + side]) * (1 - fx) + Double(pixels[index + side + 1]) * fx
        return top * (1 - fy) + bottom * fy
    }

    private func solve(score: (CGAffineTransform) -> Double, forPlane: Bool = false) -> CGAffineTransform? {
        let identityScore = score(.identity)
        guard identityScore < 0.96 else { return .identity }
        var best = Candidate()
        var bestScore = identityScore
        var wideSearch = false

        func consider(_ candidate: Candidate) {
            let rotations = wideSearch ? 0.32 : 0.18
            let scales = wideSearch ? 0.79...1.25 : 0.87...1.15
            guard abs(candidate.x) <= 0.22, abs(candidate.y) <= 0.22,
                  abs(candidate.angle) <= rotations, scales.contains(candidate.scale) else { return }
            let value = score(candidate.referenceToTarget)
            if value > bestScore {
                best = candidate
                bestScore = value
            }
        }

        for x in -4...4 {
            if Task.isCancelled { return nil }
            for y in -4...4 {
                for angle in [-0.12, 0.0, 0.12] {
                    for scale in [0.92, 1.0, 1.08] {
                        consider(Candidate(x: Double(x) * 0.05, y: Double(y) * 0.05, angle: angle, scale: scale))
                    }
                }
            }
        }
        if bestScore < (forPlane ? 0.77 : 0.88) {
            wideSearch = true
            for x in -3...3 {
                if Task.isCancelled { return nil }
                for y in -3...3 {
                    for angle in [-0.30, -0.20, 0, 0.20, 0.30] {
                        for scale in [0.81, 0.90, 1.12, 1.23] {
                            consider(Candidate(x: Double(x) * 0.06, y: Double(y) * 0.06, angle: angle, scale: scale))
                        }
                    }
                }
            }
        }
        for step in [0.025, 0.0125, 0.00625] {
            let start = best
            for x in -1...1 {
                for y in -1...1 {
                    for turn in -1...1 {
                        for scale in -1...1 {
                            consider(Candidate(x: start.x + Double(x) * step, y: start.y + Double(y) * step,
                                               angle: start.angle + Double(turn) * step * 2.4, scale: start.scale + Double(scale) * step * 1.6))
                        }
                    }
                }
            }
        }
        let largeMotion = abs(best.angle) > 0.18 || !(0.87...1.15).contains(best.scale)
        if forPlane {
            guard bestScore >= (largeMotion ? 0.72 : 0.66) else { return nil }
            if bestScore - identityScore < 0.025 { return .identity }
            return best.referenceToTarget.inverted()
        }
        guard bestScore >= (largeMotion ? 0.89 : 0.86),
              bestScore - identityScore >= (largeMotion ? 0.12 : 0.07) else { return nil }
        return best.referenceToTarget.inverted()
    }

    private func score(referenceToTarget t: CGAffineTransform, region: CGRect? = nil) -> Double {
        let side = Self.side
        let edge = Double(side - 1)
        let dx = t.tx * edge
        let dy = t.ty * edge
        var n = 0.0, a = 0.0, b = 0.0, aa = 0.0, bb = 0.0, ab = 0.0
        let minX = region.map { max(1, Int($0.minX * edge)) } ?? 12
        let minY = region.map { max(1, Int($0.minY * edge)) } ?? 12
        let maxX = region.map { min(side - 1, Int(ceil($0.maxX * edge))) } ?? side - 12
        let maxY = region.map { min(side - 1, Int(ceil($0.maxY * edge))) } ?? side - 12
        let spacing = region == nil ? 3 : 1
        guard maxX > minX, maxY > minY else { return -1 }
        for y in stride(from: minY, to: maxY, by: spacing) {
            let rowX = Double(y) * t.c + dx
            let rowY = Double(y) * t.d + dy
            for x in stride(from: minX, to: maxX, by: spacing) {
                let px = Double(x) * t.a + rowX
                let py = Double(x) * t.b + rowY
                guard px >= 0, py >= 0, px < edge, py < edge else { continue }
                let ix = Int(px), iy = Int(py)
                let fx = px - Double(ix), fy = py - Double(iy)
                let i = iy * side + ix
                let top = Double(target[i]) * (1 - fx) + Double(target[i + 1]) * fx
                let bottom = Double(target[i + side]) * (1 - fx) + Double(target[i + side + 1]) * fx
                let u = Double(reference[y * side + x])
                let v = top * (1 - fy) + bottom * fy
                n += 1; a += u; b += v; aa += u * u; bb += v * v; ab += u * v
            }
        }
        let minimum = region == nil ? 160 : max(24, Double((maxX - minX) * (maxY - minY)) * 0.72)
        guard n >= minimum else { return -1 }
        let va = aa - a * a / n, vb = bb - b * b / n
        guard va > n * 64, vb > n * 64 else { return -1 }
        return (ab - a * b / n) / sqrt(va * vb)
    }

    private static func luma(_ image: CGImage) -> [UInt8]? {
        var pixels = [UInt8](repeating: 0, count: side * side)
        let drawn = pixels.withUnsafeMutableBytes { bytes -> Bool in
            guard let context = CGContext(data: bytes.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side,
                                          space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        return drawn ? pixels : nil
    }
}

import CoreGraphics
import CoreML
import os
import Vision

enum SportsBallDetector {
    struct Circle {
        let box: CGRect
        let score: CGFloat
    }

    private struct Detection {
        let box: CGRect
        let confidence: Float
    }

    private struct ModelState {
        var didLoad = false
        var model: MLModel?
    }

    private static let modelState = OSAllocatedUnfairLock(uncheckedState: ModelState())

    private static func loadObjectModel() -> MLModel? {
        guard let url = Bundle.main.url(forResource: "YOLOv3TinyInt8LUT", withExtension: "mlmodelc") else { return nil }
        let config = MLModelConfiguration()
        #if targetEnvironment(simulator)
        config.computeUnits = .cpuOnly
        #endif
        return try? MLModel(contentsOf: url, configuration: config)
    }

    static func anchor(
        in image: CGImage,
        reference: VNFeaturePrintObservation? = nil,
        cancelled: () -> Bool = { Task.isCancelled }
    ) -> FrameAnchor? {
        guard !cancelled() else { return nil }
        let width = CGFloat(image.width), height = CGFloat(image.height)
        let bounds = CGRect(x: 0, y: 0, width: width, height: height)
        let detections = objectDetections(in: image, bounds: bounds, cancelled: cancelled)
        if let detection = choose(detections, in: image, reference: reference), !cancelled() {
            let modelBox = circularBox(from: detection.box)
            let region = modelBox.insetBy(dx: -modelBox.width * 2.05, dy: -modelBox.height * 2.05)
                .integral.intersection(bounds)
            if let thumbnail = image.cropping(to: region) {
                let refined = contours(in: thumbnail, cancelled: cancelled).map {
                    Circle(box: $0.box.offsetBy(dx: region.minX, dy: region.minY), score: $0.score)
                }.filter {
                    hypot($0.box.midX - modelBox.midX, $0.box.midY - modelBox.midY) <= modelBox.width * 0.46
                    && (0.54...4.00).contains($0.box.width / modelBox.width)
                }.max {
                    refinementScore($0, around: modelBox) < refinementScore($1, around: modelBox)
                }
                let edge = fitRadialEdge(in: thumbnail, seed: modelBox.offsetBy(dx: -region.minX, dy: -region.minY),
                                         cancelled: cancelled)?.offsetBy(dx: region.minX, dy: region.minY)
                return cancelled() ? nil : makeAnchor(edge ?? refined?.box ?? modelBox, confidence: detection.confidence, bounds: bounds)
            }
            return makeAnchor(circularBox(from: detection.box), confidence: detection.confidence, bounds: bounds)
        }
        guard detections.isEmpty || reference != nil else { return nil }
        return contourFallback(in: image, reference: reference, bounds: bounds, cancelled: cancelled)
    }

    private static func objectDetections(in image: CGImage, bounds: CGRect, cancelled: () -> Bool) -> [Detection] {
        modelState.withLockUnchecked { state in
            guard !cancelled() else { return [] }
            if !state.didLoad {
                state.model = loadObjectModel()
                state.didLoad = true
            }
            guard let objectModel = state.model, let model = try? VNCoreMLModel(for: objectModel) else { return [] }
            return predictions(in: image, bounds: bounds, model: model, cancelled: cancelled)
        }
    }

    private static func predictions(
        in image: CGImage, bounds: CGRect, model: VNCoreMLModel, cancelled: () -> Bool
    ) -> [Detection] {
        model.featureProvider = try? MLDictionaryFeatureProvider(dictionary: ["iouThreshold": 0.45, "confidenceThreshold": 0.15])
        let side = min(bounds.width, bounds.height)
        func predictions(in region: CGRect, using pixels: CGImage) -> [Detection] {
            guard !cancelled() else { return [] }
            let request = VNCoreMLRequest(model: model)
            request.imageCropAndScaleOption = .scaleFill
            guard (try? VNImageRequestHandler(cgImage: pixels).perform([request])) != nil else { return [] }
            return (request.results as? [VNRecognizedObjectObservation] ?? []).compactMap { object in
                guard let label = object.labels.first, label.identifier == "sports ball", label.confidence >= 0.19 else { return nil }
                let r = object.boundingBox
                let rect = CGRect(x: region.minX + r.minX * region.width,
                                  y: region.minY + (1 - r.maxY) * region.height,
                                  width: r.width * region.width, height: r.height * region.height)
                guard min(rect.width, rect.height) >= side * 0.020,
                      max(rect.width, rect.height) <= side * 0.92,
                      min(rect.width, rect.height) >= max(rect.width, rect.height) * 0.61,
                      region.insetBy(dx: 0.5, dy: 0.5).contains(rect) else { return nil }
                return Detection(box: rect, confidence: label.confidence)
            }
        }
        let full = predictions(in: bounds, using: image)
        var merged = full
        if !full.contains(where: { $0.confidence >= 0.43 }), abs(bounds.width - bounds.height) >= 8 {
            let tall = bounds.height > bounds.width
            let travel = max(bounds.width, bounds.height) - side
            for fraction in [0.0, 0.5, 1.0] {
                guard !cancelled() else { return [] }
                let offset = (travel * fraction).rounded()
                let rect = CGRect(x: tall ? 0 : offset, y: tall ? offset : 0, width: side, height: side)
                if let tile = image.cropping(to: rect) { merged += predictions(in: rect, using: tile) }
            }
        }
        if !merged.contains(where: { $0.confidence >= 0.32 }) {
            let tileSize = (side * 0.66).rounded(.down)
            for y in [0.25, 0.75] {
                for x in [0.15, 0.5, 0.85] {
                    guard !cancelled() else { return [] }
                    let rect = CGRect(x: ((bounds.width - tileSize) * x).rounded(),
                                      y: ((bounds.height - tileSize) * y).rounded(), width: tileSize, height: tileSize)
                    if let tile = image.cropping(to: rect) { merged += predictions(in: rect, using: tile) }
                }
            }
        }
        var unique: [Detection] = []
        for item in merged.sorted(by: { $0.confidence > $1.confidence }) {
            if !unique.contains(where: { other in
                hypot(item.box.midX - other.box.midX, item.box.midY - other.box.midY) < max(item.box.width, other.box.width) * 0.5
            }) { unique.append(item) }
        }
        return unique
    }

    private static func choose(_ candidates: [Detection], in image: CGImage, reference: VNFeaturePrintObservation?) -> Detection? {
        let ranked = candidates.prefix(6).map { candidate -> (Detection, Float) in
            let appearance = reference.map { similarity($0, in: image, box: candidate.box) } ?? 0
            return (candidate, candidate.confidence + Float(appearance) * 0.95)
        }.sorted { $0.1 > $1.1 }
        guard let best = ranked.first, best.1 >= 0.24,
              ranked.dropFirst().first.map({ best.1 - $0.1 >= 0.12 }) ?? true else { return nil }
        return best.0
    }

    private static func circularBox(from rect: CGRect) -> CGRect {
        let diameter = sqrt(rect.width * rect.height)
        return CGRect(x: rect.midX - diameter / 2, y: rect.midY - diameter / 2, width: diameter, height: diameter)
    }

    private static func refinementScore(_ circle: Circle, around box: CGRect) -> CGFloat {
        let distance = hypot(circle.box.midX - box.midX, circle.box.midY - box.midY) / box.width
        return circle.score - distance - abs(log(circle.box.width / box.width)) * 0.5
    }

    private static let radialDirections: [CGPoint] = (0..<40).map {
        let angle = Double($0) * 2 * .pi / 40
        return CGPoint(x: cos(angle), y: sin(angle))
    }

    private static func fitRadialEdge(in image: CGImage, seed: CGRect, cancelled: () -> Bool) -> CGRect? {
        let scale = min(1, 228 / CGFloat(max(image.width, image.height)))
        let w = max(1, Int((CGFloat(image.width) * scale).rounded()))
        let h = max(1, Int((CGFloat(image.height) * scale).rounded()))
        let baseX = seed.midX * scale, baseY = seed.midY * scale
        let d = seed.width * scale
        guard d >= 7, w >= 16, h >= 16 else { return nil }
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        return pixels.withUnsafeMutableBytes { buffer in
            guard let ctx = CGContext(data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                      bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            let bytes = buffer.bindMemory(to: UInt8.self)
            var best: (x: CGFloat, y: CGFloat, r: CGFloat, score: CGFloat)?
            func inspect(x: CGFloat, y: CGFloat, r: CGFloat) {
                guard (0.29...2.05).contains(r / d) else { return }
                let delta = max(1.3, min(r * 0.075, 3.3))
                let outer = r + delta, inner = r - delta
                guard x - outer >= 1, y - outer >= 1, x + outer < CGFloat(w - 1), y + outer < CGFloat(h - 1) else { return }
                var contrast = 0, support = 0
                for dir in radialDirections {
                    let i = 4 * (Int(y + dir.y * inner) * w + Int(x + dir.x * inner))
                    let o = 4 * (Int(y + dir.y * outer) * w + Int(x + dir.x * outer))
                    let difference = max(abs(Int(bytes[i]) - Int(bytes[o])),
                                         abs(Int(bytes[i + 1]) - Int(bytes[o + 1])),
                                         abs(Int(bytes[i + 2]) - Int(bytes[o + 2])))
                    support += difference >= 29 ? 1 : 0
                    contrast += min(difference, 96)
                }
                guard support >= 21 else { return }
                let score = CGFloat(contrast) / 96 + CGFloat(support) * 0.38
                    - hypot(x - baseX, y - baseY) / d * 4 + log(2 * r / d) * 7
                if best.map({ score > $0.score }) ?? true { best = (x, y, r, score) }
            }
            for dy in -3...3 {
                guard !cancelled() else { return nil }
                for dx in -3...3 {
                    for step in 3...24 {
                        inspect(x: baseX + CGFloat(dx) * d * 0.14, y: baseY + CGFloat(dy) * d * 0.14,
                                r: CGFloat(step) * d * 0.088)
                    }
                }
            }
            guard let coarse = best else { return nil }
            for dy in -2...2 {
                for dx in -2...2 {
                    for dr in -2...2 {
                        inspect(x: coarse.x + CGFloat(dx) * max(d * 0.033, 0.8),
                                y: coarse.y + CGFloat(dy) * max(d * 0.033, 0.8),
                                r: coarse.r + CGFloat(dr) * max(d * 0.023, 0.65))
                    }
                }
            }
            guard let match = best else { return nil }
            return CGRect(x: (match.x - match.r) / scale, y: (match.y - match.r) / scale,
                          width: 2 * match.r / scale, height: 2 * match.r / scale)
        }
    }

    private static func makeAnchor(_ box: CGRect, confidence: Float, bounds: CGRect) -> FrameAnchor {
        let width = bounds.width, height = bounds.height
        return FrameAnchor(
            center: CGPoint(x: box.midX / width, y: box.midY / height),
            height: box.height / height, roll: 0, confidence: confidence,
            extent: CGRect(x: box.minX / width, y: box.minY / height,
                           width: box.width / width, height: box.height / height)
        )
    }

    private static func contours(in image: CGImage, cancelled: () -> Bool) -> [Circle] {
        let width = CGFloat(image.width), height = CGFloat(image.height)
        let bounds = CGRect(x: 0, y: 0, width: width, height: height)
        var proposals: [Circle] = []
        for darkOnLight in [true, false] {
            guard !cancelled() else { return [] }
            let request = VNDetectContoursRequest()
            request.maximumImageDimension = 640
            request.detectsDarkOnLight = darkOnLight
            let handler = VNImageRequestHandler(cgImage: image)
            guard (try? handler.perform([request])) != nil, let contours = request.results?.first else { continue }
            for index in 0..<contours.contourCount {
                guard !cancelled() else { return [] }
                guard let contour = try? contours.contour(at: index), contour.pointCount >= 10 else { continue }
                let rect = contour.normalizedPath.boundingBox
                let shortSide = min(rect.width * width, rect.height * height)
                let longSide = max(rect.width * width, rect.height * height)
                guard shortSide >= max(12, 0.022 * min(width, height)),
                      longSide <= 0.87 * min(width, height), shortSide / longSide >= 0.73 else { continue }
                let points = contour.normalizedPoints.map { CGPoint(x: CGFloat($0.x) * width, y: (1 - CGFloat($0.y)) * height) }
                if let circle = circle(around: points), bounds.contains(circle.box) { proposals.append(circle) }
            }
        }
        return proposals
    }

    private static func contourFallback(
        in image: CGImage, reference: VNFeaturePrintObservation?, bounds: CGRect, cancelled: () -> Bool
    ) -> FrameAnchor? {
        var distinct: [Circle] = []
        for proposal in contours(in: image, cancelled: cancelled).sorted(by: { $0.score > $1.score }) {
            let box = proposal.box
            guard !distinct.contains(where: {
                let other = $0.box
                return hypot(other.midX - box.midX, other.midY - box.midY) < max(other.width, box.width) * 0.3
                    && abs(log(other.width / box.width)) < 0.45
            }) else { continue }
            distinct.append(proposal)
            if distinct.count == 10 { break }
        }

        var ranked: [(circle: Circle, score: CGFloat)] = []
        for candidate in distinct {
            guard !cancelled() else { return nil }
            let box = candidate.box
            guard let crop = crop(image, box: box, padding: 0.16) else { continue }
            let request = VNClassifyImageRequest()
            let handler = VNImageRequestHandler(cgImage: crop)
            let classifications = (try? handler.perform([request])) != nil ? request.results : nil
            let recognition = classifications?.filter { isBallLabel($0.identifier) }
                .map(\.confidence).max() ?? 0
            let appearance = reference.map { similarity($0, in: image, box: box) } ?? 0
            guard recognition >= 0.16 || appearance >= 0.32 else { continue }
            let score = CGFloat(recognition) * 0.65 + candidate.score * 0.20 + appearance * 0.65
            ranked.append((candidate, score))
        }

        ranked.sort { $0.score > $1.score }
        guard let best = ranked.first,
              ranked.dropFirst().first.map({ best.score - $0.score >= 0.08 }) ?? true else { return nil }
        return makeAnchor(best.circle.box, confidence: Float(min(best.score, 1)), bounds: bounds)
    }

    private static func similarity(_ reference: VNFeaturePrintObservation, in image: CGImage, box: CGRect) -> CGFloat {
        guard let target = fingerprint(in: image, box: box) else { return 0 }
        var distance: Float = 0
        guard (try? reference.computeDistance(&distance, to: target)) != nil, distance < 0.55 else { return 0 }
        return CGFloat(1 - distance / 0.55)
    }

    static func circle(around points: [CGPoint]) -> Circle? {
        let xs = points.map(\.x), ys = points.map(\.y)
        guard points.count >= 10, let minX = xs.min(), let maxX = xs.max(),
              let minY = ys.min(), let maxY = ys.max() else { return nil }
        let width = maxX - minX, height = maxY - minY
        let long = max(width, height)
        guard long > 0, min(width, height) / long >= 0.73 else { return nil }
        let center = CGPoint(x: (maxX + minX) / 2, y: (maxY + minY) / 2)
        let diameter = (width + height) / 2
        let radius = diameter / 2
        var variance: CGFloat = 0, polygonArea: CGFloat = 0
        for index in points.indices {
            let point = points[index], next = points[(index + 1) % points.count]
            let radialError = hypot(point.x - center.x, point.y - center.y) / radius - 1
            variance += radialError * radialError
            polygonArea += (point.x - center.x) * (next.y - center.y) - (point.y - center.y) * (next.x - center.x)
        }
        let residual = sqrt(variance / CGFloat(points.count))
        let areaRatio = abs(polygonArea) / (2 * .pi * radius * radius)
        guard residual <= 0.19, (0.68...1.12).contains(areaRatio) else { return nil }
        return Circle(box: CGRect(x: center.x - radius, y: center.y - radius, width: diameter, height: diameter),
                      score: max(0, 1 - residual * 2 - abs(1 - areaRatio)))
    }

    static func fingerprint(in image: CGImage, box: CGRect) -> VNFeaturePrintObservation? {
        guard let crop = crop(image, box: box, padding: 0.08) else { return nil }
        let request = VNGenerateImageFeaturePrintRequest()
        guard (try? VNImageRequestHandler(cgImage: crop).perform([request])) != nil else { return nil }
        return request.results?.first
    }

    private static func isBallLabel(_ label: String) -> Bool {
        let normalized = label.lowercased().replacingOccurrences(of: "_", with: " ")
        let names = ["soccer ball", "sports ball", "sport ball", "foot ball", "football",
                     "basketball", "volleyball", "volley ball", "handball", "netball", "tennis ball"]
        return names.contains { normalized.contains($0) }
    }

    private static func crop(_ image: CGImage, box: CGRect, padding: CGFloat) -> CGImage? {
        let bounds = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        let rect = box.insetBy(dx: -box.width * padding, dy: -box.height * padding).integral.intersection(bounds)
        guard !rect.isNull, rect.width >= 10, rect.height >= 10 else { return nil }
        return image.cropping(to: rect)
    }
}

enum SportsBallLayout {
    static let outputDiameterFraction: CGFloat = 0.14
    static let selectableDiameter: ClosedRange<Double> = 0.025...0.90

    static func placement(
        image: CGSize, canvas: CGSize, center: CGPoint, diameterInPixels: CGFloat, rotation: Double = 0
    ) -> CGAffineTransform? {
        guard min(image.width, image.height, canvas.width, canvas.height) > 0,
              (0...1).contains(center.x), (0...1).contains(center.y),
              diameterInPixels.isFinite, diameterInPixels >= min(image.width, image.height) * 0.018,
              diameterInPixels <= min(image.width, image.height) * 0.95, rotation.isFinite else { return nil }
        let scale = min(canvas.width, canvas.height) * outputDiameterFraction / diameterInPixels
        return CGAffineTransform(translationX: -center.x * image.width, y: -center.y * image.height)
            .concatenating(CGAffineTransform(scaleX: scale, y: scale))
            .concatenating(CGAffineTransform(rotationAngle: CGFloat(rotation) * .pi / 180))
            .concatenating(CGAffineTransform(translationX: canvas.width / 2, y: canvas.height / 2))
    }
}

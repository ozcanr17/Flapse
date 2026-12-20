import Vision
import CoreGraphics
import ImageIO
import simd

/// Bir karedeki hizalama çıpası: öznenin normalize (0…1, origin sol-üst) merkezi,
/// karakteristik yüksekliği ve dönüş açısı (roll, radyan).
struct FrameAnchor: Equatable, Sendable {
    let center: CGPoint
    let height: CGFloat
    let roll: CGFloat
    let confidence: Float
    let extent: CGRect?

    init(center: CGPoint, height: CGFloat, roll: CGFloat, confidence: Float = 1, extent: CGRect? = nil) {
        self.center = center
        self.height = height
        self.roll = roll
        self.confidence = confidence
        self.extent = extent
    }
}

enum AlignmentSubject: String, Equatable {
    case auto
    case face
    case baby
    case child
    case group
    case body
    case belly
    case animal
    case foreground
    case scene
    case ball

    init(category: ProjectCategory) {
        switch category {
        case .coupleMode: self = .group
        case .fitness, .outfit: self = .body
        case .pregnancy: self = .belly
        case .pet: self = .animal
        case .plant: self = .foreground
        case .interiorDecor: self = .scene
        case .sports: self = .ball
        case .baby: self = .baby
        case .child: self = .child
        case .selfPortrait, .person, .hairAndBeard: self = .face
        case .video, .other: self = .auto
        }
    }

    /// For these projects the measured size (body or plant growth) is part of
    /// the story. Scene registration may correct camera zoom; a changing
    /// subject box must not itself drive zoom.
    var preservesSubjectScale: Bool {
        self == .body || self == .belly || self == .foreground || self == .group
    }

    var usesSceneRegistration: Bool {
        self == .scene || self == .foreground || self == .auto
    }

    var usesFaceTrack: Bool {
        self == .face || self == .baby || self == .child
    }
}

enum FrameAligner {

    private enum ManualLandmark: Hashable {
        case animalNose, animalLeftEye, animalRightEye, animalLeftEar, animalRightEar
        case faceNose, faceLeftEye, faceRightEye, faceCenter
        case human(String)
    }

    private struct LandmarkSet {
        var points: [ManualLandmark: CGPoint] = [:]

        func closest(to point: CGPoint, maximumDistance: CGFloat = 0.16) -> ManualLandmark? {
            points.min {
                FrameAligner.normalizedDistance($0.value, point)
                    < FrameAligner.normalizedDistance($1.value, point)
            }
            .flatMap {
                FrameAligner.normalizedDistance($0.value, point) <= maximumDistance ? $0.key : nil
            }
        }
    }

    private struct CoupleFacePair {
        let left: VNFeaturePrintObservation
        let right: VNFeaturePrintObservation
    }

    static func coupleMirrorFlags(for frames: [Data]) -> [Bool] {
        let pairs = frames.map(coupleFacePair)
        let reference = pairs.compactMap { $0 }.first
        let firstImage = frames.first.flatMap(decodedCGImage)
        return pairs.enumerated().map { index, pair in
            guard let reference, let pair,
                  let leftToLeft = featureDistance(reference.left, pair.left),
                  let rightToRight = featureDistance(reference.right, pair.right),
                  let leftToRight = featureDistance(reference.left, pair.right),
                  let rightToLeft = featureDistance(reference.right, pair.left)
            else {
                guard index > 0, let firstImage, let target = decodedCGImage(frames[index]) else { return false }
                return SceneSimilarityMatcher(reference: firstImage, target: target)?.confirmsMirror() ?? false
            }
            return shouldMirror(
                sameDistance: leftToLeft + rightToRight,
                mirroredDistance: leftToRight + rightToLeft
            )
        }
    }

    static func shouldMirror(sameDistance: Float, mirroredDistance: Float) -> Bool {
        mirroredDistance + 0.02 < sameDistance
    }

    /// “Tümüne Uygula” için seçilen kaynak noktasını diğer karelerde gerçekten
    /// arar. Öncelik aynı semantik Vision landmark'ıdır (ör. hayvan burnu veya insan
    /// bileği). Ardından seçili bölgede doğrulanan sahne kaydı gelir. Doğrulama
    /// başarısızsa neural feature print ile aramaya devam edilir; güvenli sonuç
    /// yoksa eşleşme üretilmez.
    static func manualAlignmentMatches(
        frames: [Data],
        referenceIndex: Int,
        selected: ManualAlignment,
        subject: AlignmentSubject = .auto,
        cancelled: () -> Bool = { Task.isCancelled }
    ) -> [ManualAlignment?] {
        guard frames.indices.contains(referenceIndex), !frames.isEmpty else { return [] }
        guard let referenceImage = decodedCGImage(frames[referenceIndex]) else {
            return frames.indices.map { $0 == referenceIndex ? selected : nil }
        }
        if subject == .ball {
            guard let diameter = selected.targetDiameter else {
                return frames.indices.map { $0 == referenceIndex ? selected : nil }
            }
            let width = CGFloat(referenceImage.width), height = CGFloat(referenceImage.height)
            let radius = diameter * min(width, height) / 2
            let referenceBox = CGRect(x: selected.center.x * width - radius, y: selected.center.y * height - radius,
                                      width: radius * 2, height: radius * 2)
            let fingerprint = SportsBallDetector.fingerprint(in: referenceImage, box: referenceBox)
            return frames.indices.map { index in
                guard index != referenceIndex else { return selected }
                return autoreleasepool {
                    guard !cancelled(), let image = decodedCGImage(frames[index]),
                          let anchor = SportsBallDetector.anchor(in: image, reference: fingerprint, cancelled: cancelled)
                    else { return nil }
                    return ManualAlignment(center: anchor.center, zoom: 1, rotation: 0,
                                           targetDiameter: anchor.height * CGFloat(image.height) / CGFloat(min(image.width, image.height)))
                }
            }
        }

        let referenceLandmarks = manualLandmarks(in: referenceImage)
        let landmark = referenceLandmarks.closest(to: selected.center)
        let side = referenceRegionSide(for: selected.zoom)
        let referenceTexture = textureEnergy(referenceImage)
        // Feature Print bazı Simulator/runtime kombinasyonlarında neural engine
        // bağlamı kuramayabilir. Optional tutarak semantik landmark ve registration
        // yollarının yine çalışmasına izin veriyoruz.
        let referencePrint = regionalFeaturePrint(
            image: referenceImage,
            center: selected.center,
            side: side
        )

        return frames.indices.map { index -> ManualAlignment? in
            autoreleasepool {
                guard index != referenceIndex else { return selected }
                guard !cancelled(), let targetImage = decodedCGImage(frames[index]) else { return nil }
                let targetTexture = textureEnergy(targetImage)
                guard targetTexture > 0.0005 else { return nil }
                // Referansta anlamlı bir landmark bulunduysa hedefte yalnız ilgili
                // Vision modelini çalıştır. Yüzlerce karede hayvan + insan + yüz
                // modellerini gereksiz yere üçlü çalıştırmayız.
                let targetLandmarks = manualLandmarks(in: targetImage, preferred: landmark)

                // Aynı anlamlı nokta mevcutsa görünüm/arka plan değişse bile doğrudan
                // onu seçeriz. Kedinin burnu örneğinde ana başarı yolu budur.
                if let landmark,
                   let point = targetLandmarks.points[landmark] {
                    return ManualAlignment(center: point, zoom: selected.zoom, rotation: selected.rotation)
                }

                let registration = comparableTexture(referenceTexture, targetTexture)
                    ? sceneTransform(
                        targetData: frames[index],
                        referenceData: frames[referenceIndex]
                    )
                    : nil
                let registeredPoint = registration.flatMap {
                    propagatedAnchor(
                        FrameAnchor(center: selected.center, height: side, roll: 0),
                        targetToReference: $0
                    )?.center
                }
                if let registration, let registeredPoint,
                   let matcher = SceneSimilarityMatcher(reference: referenceImage, target: targetImage),
                   matcher.confirmsLandmark(center: selected.center, radius: side / 2, targetToReference: registration) {
                    return ManualAlignment(center: registeredPoint, zoom: selected.zoom, rotation: selected.rotation)
                }

                let candidates = regionalCandidates(
                    image: targetImage,
                    registeredPoint: registeredPoint,
                    semanticPoints: Array(targetLandmarks.points.values)
                )
                if let referencePrint,
                   let matched = bestRegionalMatch(
                       reference: referencePrint,
                       target: targetImage,
                       candidates: candidates,
                       side: side
                   ) {
                    return ManualAlignment(center: matched, zoom: selected.zoom, rotation: selected.rotation)
                }

                // Görsel özellik baskısı kararsızsa yalnız Vision registration'ın güvenli
                // sınırlar içinde doğruladığı noktayı kullan; aksi halde mevcut kareyi
                // değiştirmemesi için nil döndür.
                return registeredPoint.map {
                    ManualAlignment(center: $0, zoom: selected.zoom, rotation: selected.rotation)
                }
            }
        }
    }

    static func anchor(
        in imageData: Data,
        subject: AlignmentSubject = .auto,
        cancelled: () -> Bool = { Task.isCancelled }
    ) -> FrameAnchor? {
        // Vision does not gain useful alignment precision from a 12–48 MP source.
        // Decode a transformed thumbnail so large projects do not briefly retain a
        // full-resolution bitmap for every face/body/mask analysis.
        guard !cancelled(), let cgImage = decodedCGImage(imageData) else { return nil }
        let imageSize = CGSize(width: cgImage.width, height: cgImage.height)
        let handler = VNImageRequestHandler(cgImage: cgImage, orientation: .up, options: [:])

        switch subject {
        case .ball:
            return SportsBallDetector.anchor(in: cgImage, cancelled: cancelled)
        case .group, .scene:
            return nil
        case .face:
            return faceBasedAnchor(handler: handler, imageSize: imageSize)
        case .baby, .child:
            let matches = faceCandidates(in: cgImage, subject: subject, cancelled: cancelled).filter(\.isCategoryMatch)
            return matches.count == 1 ? matches.first?.anchor : nil
        case .auto:
            return faceBasedAnchor(handler: handler, imageSize: imageSize)
                ?? foregroundAnchor(handler: handler)
                ?? saliencyAnchor(handler: handler)
        case .body, .belly:
            return bodyAnchor(handler: handler, mode: subject)
        case .animal:
            return PetFaceLandmarks.detect(in: cgImage, cancelled: cancelled).map(petAnchor)
        case .foreground:
            return foregroundAnchor(handler: handler)
                ?? saliencyAnchor(handler: handler)
        }
    }

    static func petAnchor(_ face: PetFaceLandmarks.Face) -> FrameAnchor {
        let head = extent(of: face.points.values.map(\.location), padding: face.height * 0.19)
        return FrameAnchor(center: face.nose, height: face.height, roll: face.roll ?? 0,
                           confidence: face.confidence, extent: head)
    }

    /// A two-face midpoint follows the pair, rather than snapping to whichever
    /// person is closer. The caller accounts for any identity-based mirroring.
    static func pairAnchor(in data: Data, mirrored: Bool) -> FrameAnchor? {
        guard let image = decodedCGImage(data) else { return nil }
        let request = VNDetectFaceRectanglesRequest()
        try? VNImageRequestHandler(cgImage: image).perform([request])
        guard let faces = request.results?.filter({ $0.confidence >= 0.5 }), faces.count == 2 else { return nil }
        let left = faces[0].boundingBox
        let right = faces[1].boundingBox
        let x = (left.midX + right.midX) * 0.5
        let y = 1 - (left.midY + right.midY) * 0.5
        let union = left.union(right)
        let frame = CGRect(x: mirrored ? 1 - union.maxX : union.minX, y: 1 - union.maxY,
                           width: union.width, height: union.height)
        return FrameAnchor(center: CGPoint(x: mirrored ? 1 - x : x, y: y),
                           height: max(left.height, right.height), roll: 0,
                           confidence: min(faces[0].confidence, faces[1].confidence), extent: frame)
    }

    /// Fill only a gap next to a directly observed landmark. Never use an
    /// estimated position as the template for the next estimate.
    static func recoveredSubjectAnchors(
        _ anchors: [FrameAnchor?],
        frames: [Data],
        cancelled: () -> Bool = { Task.isCancelled }
    ) -> [FrameAnchor?] {
        guard anchors.count == frames.count, anchors.count > 1 else { return anchors }
        var result = anchors
        for index in anchors.indices where anchors[index] == nil {
            if cancelled() { return result }
            let left = index > 0 ? anchors[index - 1].map { recoverLocalAnchor($0, from: frames[index - 1], in: frames[index]) } : nil
            if cancelled() { return result }
            let right = index + 1 < anchors.count
                ? anchors[index + 1].map { recoverLocalAnchor($0, from: frames[index + 1], in: frames[index]) } : nil
            switch (left ?? .missing, right ?? .missing) {
            case let (.match(a, scoreA), .match(b, scoreB)):
                guard normalizedDistance(a.center, b.center) <= 0.043,
                      (0.76...1.31).contains(a.height / max(b.height, 0.001)) else { continue }
                let mix = CGFloat(scoreA / (scoreA + scoreB))
                let better = scoreA >= scoreB ? a : b
                result[index] = FrameAnchor(
                    center: CGPoint(x: a.center.x * mix + b.center.x * (1 - mix),
                                    y: a.center.y * mix + b.center.y * (1 - mix)),
                    height: better.height, roll: better.roll, confidence: better.confidence, extent: better.extent
                )
            case let (.match(anchor, score), .missing), let (.missing, .match(anchor, score)):
                // One-sided recovery requires stronger evidence; this also
                // covers missing leading/trailing frames without extrapolation.
                if score >= 0.956 { result[index] = anchor }
            case (.ambiguous, _), (_, .ambiguous), (.missing, .missing):
                break
            }
        }
        return result
    }

    private enum RecoveredLandmark {
        case missing
        case ambiguous
        case match(FrameAnchor, Double)
    }

    private static func recoverLocalAnchor(_ anchor: FrameAnchor, from referenceData: Data, in targetData: Data) -> RecoveredLandmark {
        if referenceData == targetData { return .match(anchor, 1) }
        return autoreleasepool {
            guard let reference = decodedCGImage(referenceData), let target = decodedCGImage(targetData) else { return .missing }
            let aspect = CGFloat(reference.width) / CGFloat(reference.height)
            let targetAspect = CGFloat(target.width) / CGFloat(target.height)
            guard abs(aspect / targetAspect - 1) < 0.015,
                  let matcher = SceneSimilarityMatcher(reference: reference, target: target) else { return .missing }
            let working = registrationCanvas(for: CGSize(width: reference.width, height: reference.height))
            let scene = sceneTransform(targetData: targetData, referenceData: referenceData, working: working)
            switch matcher.matchLandmark(center: anchor.center, radius: min(max(anchor.height * 0.38, 0.08), 0.20), preferred: scene) {
            case .missing: return .missing
            case .ambiguous: return .ambiguous
            case let .match(transform, score):
                guard let recovered = propagatedAnchor(anchor, targetToReference: transform) else { return .missing }
                return .match(recovered, score)
            }
        }
    }

    static func propagatedAnchor(
        _ reference: FrameAnchor,
        targetToReference transform: CGAffineTransform
    ) -> FrameAnchor? {
        let determinant = transform.a * transform.d - transform.b * transform.c
        guard determinant.isFinite, abs(determinant) > 0.000_001 else { return nil }
        let inverse = transform.inverted()
        let center = reference.center.applying(inverse)
        let scale = sqrt(abs(determinant))
        guard (0...1).contains(center.x), (0...1).contains(center.y), scale.isFinite, scale > 0 else { return nil }
        let rotation = atan2(transform.b, transform.a)
        return FrameAnchor(
            center: center,
            height: min(max(reference.height / scale, 0.06), 0.60),
            roll: reference.roll - rotation,
            confidence: reference.confidence * 0.65,
            extent: reference.extent?.applying(inverse).intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
        )
    }

    static func translationOffset(targetData: Data, referenceData: Data) -> CGSize? {
        let working = CGSize(width: 480, height: 640)
        guard
            let target = normalized(targetData, size: working),
            let reference = normalized(referenceData, size: working)
        else { return nil }

        return translationOffset(target: target, reference: reference, working: working)
    }

    private static func translationOffset(
        target: CGImage,
        reference: CGImage,
        working: CGSize
    ) -> CGSize? {
        let request = VNTranslationalImageRegistrationRequest(targetedCGImage: target)
        do {
            try VNImageRequestHandler(cgImage: reference, options: [:]).perform([request])
        } catch { return nil }

        guard let observation = request.results?.first as? VNImageTranslationAlignmentObservation else {
            return nil
        }
        let transform = observation.alignmentTransform
        return CGSize(width: transform.tx / working.width, height: transform.ty / working.height)
    }

    /// Sabit sahneler için tüm görüntüyü eşler. Vision'ın homografik kaydı küçük
    /// kamera dönüşlerini, ölçek değişimini ve perspektif farkını da tahmin eder.
    /// Renderer affine dönüşüm kullandığı için homografinin görüntü merkezindeki
    /// en iyi affine yaklaşımını üretiriz; aşırı/kararsız sonuçları reddedip güvenli
    /// öteleme kaydına geri döneriz.
    static func registrationCanvas(for size: CGSize) -> CGSize {
        let scale = 640 / max(size.width, size.height, 1)
        return CGSize(width: max((size.width * scale).rounded(), 1),
                      height: max((size.height * scale).rounded(), 1))
    }

    static func sceneTransform(
        targetData: Data,
        referenceData: Data,
        working: CGSize = CGSize(width: 480, height: 640)
    ) -> CGAffineTransform? {
        if targetData == referenceData { return .identity }
        guard
            let target = normalized(targetData, size: working),
            let reference = normalized(referenceData, size: working)
        else { return nil }

        let matcher = SceneSimilarityMatcher(reference: reference, target: target)
        let fallback = translationOffset(target: target, reference: reference, working: working)
            .map { CGAffineTransform(translationX: $0.width, y: -$0.height) }
            .flatMap { isSafeTranslationFallback($0) ? $0 : nil }

        let request = VNHomographicImageRegistrationRequest(targetedCGImage: target)
        do {
            try VNImageRequestHandler(cgImage: reference, options: [:]).perform([request])
        } catch {
            return bestSceneTransform(matcher: matcher, preferred: fallback)
        }

        if let observation = request.results?.first as? VNImageHomographicAlignmentObservation,
           let transform = affineApproximation(of: observation.warpTransform, imageSize: working),
           isSafeSceneTransform(transform) {
            // Two independent estimators disagreeing this much generally means
            // insufficient overlap (a scene cut or a substantially different room
            // angle). Applying either result is more distracting than preserving
            // the original framing. A near-identity homography on a low-texture
            // wall is the one safe exception for a small translation fallback.
            if let fallback {
                let disagreement = hypot(transform.tx - fallback.tx, transform.ty - fallback.ty)
                if disagreement > 0.075 {
                    let homographyMotion = hypot(transform.tx, transform.ty)
                    return bestSceneTransform(matcher: matcher, preferred: homographyMotion < 0.02 ? fallback : nil)
                }
            }
            return bestSceneTransform(matcher: matcher, preferred: transform)
        }
        return bestSceneTransform(matcher: matcher, preferred: fallback)
    }

    private static func bestSceneTransform(matcher: SceneSimilarityMatcher?, preferred: CGAffineTransform?) -> CGAffineTransform? {
        guard let matcher else { return nil }
        let confidence = preferred.map { matcher.score(targetToReference: $0) } ?? -1
        if confidence >= 0.90 { return preferred }
        if let estimated = matcher.solve(), matcher.score(targetToReference: estimated) > confidence + 0.04 {
            return estimated
        }
        return confidence >= 0.84 ? preferred : nil
    }

    /// Registers short sections against a nearby keyframe instead of forcing every
    /// photo to match the first photo in a potentially long project. When overlap is
    /// lost, a new segment starts at identity; unrelated views are never dragged
    /// across the canvas by a guessed transform.
    static func sceneTransforms(for frames: [Data], keyframeInterval: Int = 8,
                                working: CGSize = CGSize(width: 480, height: 640),
                                trackPlane: Bool = false,
                                structuralFallback: AlignmentSubject? = nil,
                                onProjection: (Int, PlanarSubjectRegistration.Projection) -> Void = { _, _ in },
                                cancelled: () -> Bool = { Task.isCancelled }, onFrame: (Int) -> Void = { _ in }) -> [CGAffineTransform?] {
        guard !frames.isEmpty else { return [] }
        guard frames.count > 1 else { return [.identity] }

        let interval = max(keyframeInterval, 2)
        let plane = trackPlane ? planarTransforms(for: frames, working: working, cancelled: cancelled) : nil
        var results: [CGAffineTransform?] = [.identity]
        var segmentStarts = [0]
        var keyframeIndex = 0
        var keyframeToSegment = CGAffineTransform.identity
        var previousToSegment = CGAffineTransform.identity

        for index in 1..<frames.count {
            if cancelled() { return results + Array(repeating: nil, count: frames.count - results.count) }
            onFrame(index)
            let measuredPlane = plane?[index] ?? nil
            if let projection = measuredPlane?.projection { onProjection(index, projection) }
            var candidate = measuredPlane?.affine

            if candidate == nil, let toKeyframe = sceneTransform(
                targetData: frames[index],
                referenceData: frames[keyframeIndex],
                working: working
            ) {
                let chained = toKeyframe.concatenating(keyframeToSegment)
                if isSafeCumulativeSceneTransform(chained) { candidate = chained }
            }

            // A nearby frame can still overlap when a section's keyframe does not.
            if candidate == nil,
               let toPrevious = sceneTransform(
                   targetData: frames[index],
                referenceData: frames[index - 1],
                working: working
               ) {
                let chained = toPrevious.concatenating(previousToSegment)
                if isSafeCumulativeSceneTransform(chained) { candidate = chained }
            }

            guard let resolved = candidate else {
                // Treat this as a scene cut. Starting a fresh segment avoids a bad
                // warp while allowing following photos to align with this new view.
                results.append(nil)
                segmentStarts.append(index)
                keyframeIndex = index
                keyframeToSegment = .identity
                previousToSegment = .identity
                continue
            }

            results.append(resolved)
            previousToSegment = resolved
            if index - keyframeIndex >= interval {
                keyframeIndex = index
                keyframeToSegment = resolved
            }
        }
        let strong = results.dropFirst().reduce(0) { $0 + ($1 == nil ? 0 : 1) }
        if let structuralFallback, !cancelled() {
            if strong * 2 < frames.count - 1,
               let plan = structuralTransforms(for: frames, subject: structuralFallback, working: working, cancelled: cancelled) {
                return plan
            }
            // Good local matches don't imply the sequence has a single coordinate
            // system. Link independently registered neighborhoods by their stable
            // structural reference, without discarding the accurate local warps.
            if segmentStarts.count > 1,
               let links = structuralTransforms(for: segmentStarts.map { frames[$0] }, subject: structuralFallback,
                                                working: working, cancelled: cancelled) {
                return joinedSceneSegments(results, starts: segmentStarts, links: links)
            }
        }
        return results
    }

    static func joinedSceneSegments(
        _ local: [CGAffineTransform?], starts: [Int], links: [CGAffineTransform?]
    ) -> [CGAffineTransform?] {
        // A partial set of links cannot define a common reference. When a link or
        // its composition would exceed the crop budget, keep that sequence local.
        guard starts.first == 0, starts.count == links.count,
              links.allSatisfy({ $0 != nil }) else { return local }
        var result = local
        for (i, start) in starts.enumerated() {
            let end = i + 1 < starts.count ? starts[i + 1] : local.count
            guard start >= 0, start < end, end <= local.count, let link = links[i] else { return local }
            for index in start..<end {
                guard let localCorrection = local[index] ?? (index == start ? .identity : nil) else { continue }
                let combined = localCorrection.concatenating(link)
                guard isSafeCumulativeSceneTransform(combined) else { return local }
                result[index] = combined
            }
        }
        return result
    }

    private static func structuralTransforms(
        for frames: [Data], subject: AlignmentSubject, working: CGSize, cancelled: () -> Bool
    ) -> [CGAffineTransform?]? {
        guard subject == .scene || subject == .foreground else { return nil }
        var points: [CGPoint?] = []
        for data in frames {
            guard !cancelled() else { return nil }
            let point: CGPoint? = autoreleasepool {
                guard let image = normalized(data, size: working) else { return nil }
                return (subject == .scene ? StructuralAlignment.roomCorner(in: image)
                        : StructuralAlignment.plantAxis(in: image))?.point
            }
            points.append(point)
        }
        let accepted = points.compactMap { $0 }
        guard accepted.count >= max(2, (frames.count * 2 + 2) / 3) else { return nil }
        let x = accepted.map(\.x).sorted()[accepted.count / 2]
        let y = accepted.map(\.y).sorted()[accepted.count / 2]
        return points.map { point in
            guard let point else { return nil }
            let dx = x - point.x, dy = y - point.y
            guard abs(dx) <= 0.26, abs(dy) <= 0.20 else { return nil }
            return CGAffineTransform(translationX: dx, y: dy)
        }
    }

    private struct PlaneMatch {
        let affine: CGAffineTransform
        var projection: PlanarSubjectRegistration.Projection? = nil
    }

    private static func planarTransforms(
        for frames: [Data], working: CGSize, cancelled: () -> Bool
    ) -> [PlaneMatch?]? {
        guard frames.count >= 3, !cancelled(),
              let first = frames.first, let image = normalized(first, size: working) else { return nil }
        let initial = PlanarSubjectRegistration.candidates(in: image).sorted { $0.area > $1.area }
        guard let reference = initial.first else { return nil }
        if initial.count > 1, initial[1].area > reference.area * 0.80,
           normalizedDistance(initial[1].center, reference.center) > 0.10 { return nil }
        var candidates: [PlaneMatch?] = [PlaneMatch(affine: .identity)]
        var outlineVerified: Bool?
        let needed = max(3, (frames.count * 2 + 2) / 3)
        var found = 1
        for data in frames.dropFirst() {
            if cancelled() { return nil }
            let transform: PlaneMatch? = autoreleasepool {
                guard let target = normalized(data, size: working),
                      let matcher = SceneSimilarityMatcher(reference: image, target: target) else { return nil }
                let matches = PlanarSubjectRegistration.candidates(in: target).filter {
                    abs(log($0.aspect / reference.aspect)) < 0.13
                }.sorted {
                    normalizedDistance($0.center, reference.center) < normalizedDistance($1.center, reference.center)
                }
                var preferred: CGAffineTransform?
                if let surface = matches.first,
                   matches.count == 1 || matches[1].area <= surface.area * 0.80
                    || normalizedDistance(matches[1].center, surface.center) <= 0.10 {
                    preferred = PlanarSubjectRegistration.estimate(reference: reference, target: surface)
                }
                if let estimate = matcher.solvePlane(corners: reference.corners, preferred: preferred),
                   isSafeSceneTransform(estimate) { return PlaneMatch(affine: estimate) }
                if outlineVerified == nil {
                    outlineVerified = StructuralAlignment.planeOutline(in: image, near: reference)
                        .map { normalizedDistance($0.center, reference.center) < 0.06 } ?? false
                }
                guard outlineVerified == true, let outline = StructuralAlignment.planeOutline(in: target, near: reference),
                      let estimate = PlanarSubjectRegistration.estimate(reference: reference, target: outline, partialOutline: true),
                      isSafePlaneTransform(estimate) else { return nil }
                let projection = PlanarSubjectRegistration.projection(reference: reference, target: outline)
                return PlaneMatch(affine: estimate, projection: projection)
            }
            if transform != nil { found += 1 }
            candidates.append(transform)
            if found + frames.count - candidates.count < needed { return nil }
        }
        return found >= needed ? candidates : nil
    }

    /// Normalize sahne dönüşümünü gerçek render tuvaline taşır. Tuval oranı değişse
    /// bile örneğin %10 yatay düzeltme her zaman tuval genişliğinin %10'u kalır.
    static func canvasTransform(
        from normalized: CGAffineTransform,
        canvas: CGSize
    ) -> CGAffineTransform {
        let width = max(canvas.width, 1)
        let height = max(canvas.height, 1)
        return CGAffineTransform(
            a: normalized.a,
            b: normalized.b * height / width,
            c: normalized.c * width / height,
            d: normalized.d,
            tx: normalized.tx * width,
            ty: normalized.ty * height
        )
    }

    /// Homografiyi görüntü merkezinde örnekleyerek normalize UIKit koordinatlarında
    /// (0…1, origin sol-üst) affine dönüşüme yaklaştırır.
    private static func affineApproximation(
        of matrix: simd_float3x3,
        imageSize: CGSize
    ) -> CGAffineTransform? {
        func projected(_ point: CGPoint) -> CGPoint? {
            let visionPoint = SIMD3<Float>(
                Float(point.x * imageSize.width),
                Float((1 - point.y) * imageSize.height),
                1
            )
            let result = matrix * visionPoint
            guard result.z.isFinite, abs(result.z) > 0.000_001 else { return nil }
            let x = CGFloat(result.x / result.z) / imageSize.width
            let y = 1 - CGFloat(result.y / result.z) / imageSize.height
            guard x.isFinite, y.isFinite else { return nil }
            return CGPoint(x: x, y: y)
        }

        let center = CGPoint(x: 0.5, y: 0.5)
        let step: CGFloat = 0.25
        guard
            let mappedCenter = projected(center),
            let mappedX = projected(CGPoint(x: center.x + step, y: center.y)),
            let mappedY = projected(CGPoint(x: center.x, y: center.y + step))
        else { return nil }

        let a = (mappedX.x - mappedCenter.x) / step
        let b = (mappedX.y - mappedCenter.y) / step
        let c = (mappedY.x - mappedCenter.x) / step
        let d = (mappedY.y - mappedCenter.y) / step
        return CGAffineTransform(
            a: a,
            b: b,
            c: c,
            d: d,
            tx: mappedCenter.x - a * center.x - c * center.y,
            ty: mappedCenter.y - b * center.x - d * center.y
        )
    }

    /// Yanlış görsel eşleşmenin kareyi ekrandan fırlatmasına izin verme. Günlük
    /// çekimde beklenen küçük el hareketleri korunur; büyük perspektif sıçramaları
    /// daha muhafazakâr öteleme fallback'ine bırakılır.
    private static func isSafeSceneTransform(_ transform: CGAffineTransform) -> Bool {
        let scaleX = hypot(transform.a, transform.b)
        let scaleY = hypot(transform.c, transform.d)
        let rotation = atan2(transform.b, transform.a)
        let determinant = transform.a * transform.d - transform.b * transform.c
        return determinant > 0
            && (0.78...1.28).contains(scaleX)
            && (0.78...1.28).contains(scaleY)
            && abs(rotation) <= 18 * .pi / 180
            && abs(transform.tx) <= 0.35
            && abs(transform.ty) <= 0.35
    }

    private static func isSafePlaneTransform(_ transform: CGAffineTransform) -> Bool {
        let center = CGPoint(x: 0.5, y: 0.5)
        let determinant = transform.a * transform.d - transform.b * transform.c
        return determinant > 0
            && (0.62...1.58).contains(hypot(transform.a, transform.b))
            && (0.62...1.58).contains(hypot(transform.c, transform.d))
            && abs(atan2(transform.b, transform.a)) <= 0.53
            && normalizedDistance(center, center.applying(transform)) <= 0.28
    }

    private static func isSafeTranslationFallback(_ transform: CGAffineTransform) -> Bool {
        abs(transform.tx) <= 0.18 && abs(transform.ty) <= 0.18
    }

    private static func isSafeCumulativeSceneTransform(_ transform: CGAffineTransform) -> Bool {
        let scaleX = hypot(transform.a, transform.b)
        let scaleY = hypot(transform.c, transform.d)
        let rotation = atan2(transform.b, transform.a)
        let determinant = transform.a * transform.d - transform.b * transform.c
        return determinant > 0
            && (0.72...1.38).contains(scaleX)
            && (0.72...1.38).contains(scaleY)
            && abs(rotation) <= 22 * .pi / 180
            && abs(transform.tx) <= 0.42
            && abs(transform.ty) <= 0.42
    }

    private static func faceBasedAnchor(handler: VNImageRequestHandler, imageSize: CGSize) -> FrameAnchor? {
        let request = VNDetectFaceLandmarksRequest()
        try? handler.perform([request])
        guard let faces = request.results, !faces.isEmpty else { return nil }

        let ranked = faces.sorted { $0.boundingBox.width * $0.boundingBox.height > $1.boundingBox.width * $1.boundingBox.height }
        guard let first = ranked.first else { return nil }
        if ranked.count > 1,
           first.boundingBox.width * first.boundingBox.height
            < 1.6 * ranked[1].boundingBox.width * ranked[1].boundingBox.height { return nil }
        return faceAnchor(first, aspect: imageSize.width / max(imageSize.height, 1))
    }

    private struct FaceCandidate {
        let anchor: FrameAnchor
        let isCategoryMatch: Bool
        let print: VNFeaturePrintObservation?
    }

    /// Establish the story's subject once per export; never score the largest face as the target.
    /// Descriptors are used in memory to disambiguate the crop, not persisted as identities.
    static func faceTrack(
        for photos: [Data], subject: AlignmentSubject, cancelled: () -> Bool,
        onScan: (Int) -> Void = { _ in }
    ) -> [FrameAnchor?] {
        let candidates: [[FaceCandidate]] = photos.enumerated().map { index, data in
            guard !cancelled() else { return [] }
            onScan(index)
            return autoreleasepool {
                decodedCGImage(data).map { faceCandidates(in: $0, subject: subject, cancelled: cancelled) } ?? []
            }
        }
        guard !cancelled() else { return Array(repeating: nil, count: photos.count) }
        let selections = faceSelections(
            evidence: candidates.map { $0.map(\.isCategoryMatch) }, subject: subject, cancelled: cancelled
        ) { first, second in
            guard let a = candidates[first.frame][first.index].print,
                  let b = candidates[second.frame][second.index].print else { return nil }
            return featureDistance(a, b)
        }
        return zip(candidates, selections).map { faces, index in index.map { faces[$0].anchor } }
    }

    struct FaceLocation: Equatable {
        let frame: Int
        let index: Int
    }

    /// Kept separate from Vision so ambiguous matches and detector dropouts can be tested deterministically.
    static func faceSelections(
        evidence: [[Bool]], subject: AlignmentSubject, cancelled: () -> Bool = { false },
        distance: (FaceLocation, FaceLocation) -> Float?
    ) -> [Int?] {
        let ageSpecific = subject == .baby || subject == .child
        if !ageSpecific, evidence.allSatisfy({ $0.count <= 1 }) {
            // Preserve the single-person portrait path, including across large changes in appearance.
            return evidence.map { $0.isEmpty ? nil : 0 }
        }
        let seeds = evidence.enumerated().compactMap { frame, faces -> FaceLocation? in
            let indices = ageSpecific ? faces.indices.filter { faces[$0] } : Array(faces.indices)
            guard indices.count == 1, let index = indices.first else { return nil }
            return FaceLocation(frame: frame, index: index)
        }
        let unresolved = [Int?](repeating: nil, count: evidence.count)
        guard !seeds.isEmpty else { return unresolved }
        // A bounded, evenly spaced sample keeps the comparison budget linear on large projects.
        let sample = seeds.count <= 16 ? seeds : (0..<16).map { seeds[$0 * (seeds.count - 1) / 15] }
        let sameAppearance: Float = ageSpecific ? 0.74 : 0.56
        let ranked = sample.map { seed in
            (seed, sample.filter { $0 == seed || (distance(seed, $0) ?? .infinity) <= sameAppearance })
        }.sorted { $0.1.count > $1.1.count }
        guard let (reference, supporting) = ranked.first, !cancelled() else { return unresolved }
        // Two differently appearing plausible subjects with equal support have no safe automatic tie-break.
        if ranked.contains(where: { seed, others in
            others.count == supporting.count && !supporting.contains(seed)
        }) { return unresolved }
        let gallery = [reference] + supporting.filter { $0 != reference }.prefix(5)
        return evidence.enumerated().map { frame, faces in
            guard !cancelled() else { return nil }
            if let seeded = gallery.first(where: { $0.frame == frame }) { return seeded.index }
            let semanticCount = faces.filter { $0 }.count
            let rankedFaces = faces.indices.compactMap { index -> (Int, Float)? in
                let location = FaceLocation(frame: frame, index: index)
                guard let minimum = gallery.compactMap({ distance($0, location) }).min() else { return nil }
                return (index, minimum)
            }.sorted { $0.1 < $1.1 }
            guard let (index, score) = rankedFaces.first else { return nil }
            if ageSpecific, semanticCount > 0, !faces[index] { return nil }
            // A strong age label helps the same subject through pose/lighting change.
            // It cannot override a closer different face or a very weak appearance match.
            let confirmed = ageSpecific && faces[index] && semanticCount == 1
            guard score <= (confirmed ? 0.80 : 0.48) else { return nil }
            if rankedFaces.count > 1, rankedFaces[1].1 - score < (confirmed ? 0.055 : 0.085) { return nil }
            return index
        }
    }

    private static func faceCandidates(
        in image: CGImage, subject: AlignmentSubject, cancelled: () -> Bool
    ) -> [FaceCandidate] {
        let request = VNDetectFaceLandmarksRequest()
        try? VNImageRequestHandler(cgImage: image, orientation: .up).perform([request])
        let aspect = CGFloat(image.width) / CGFloat(max(image.height, 1))
        return (request.results ?? []).filter { $0.confidence >= 0.5 }.map { face in
            autoreleasepool {
                let anchor = faceAnchor(face, aspect: aspect)
                guard !cancelled(), let crop = faceCrop(image, box: face.boundingBox, padding: 0.1) else {
                    return FaceCandidate(anchor: anchor, isCategoryMatch: false, print: nil)
                }
                let printRequest = VNGenerateImageFeaturePrintRequest()
                printRequest.revision = VNGenerateImageFeaturePrintRequestRevision2
                try? VNImageRequestHandler(cgImage: crop, orientation: .up).perform([printRequest])
                // A tight face crop can look adult to image classification even
                // when the wider head and shoulders clearly describe a child.
                // Use context only for the age cue; appearance matching still
                // uses the tight crop, and other people's faces are not evidence.
                let tightMatch = childCategoryMatch(crop, subject: subject)
                let contextMatches = !tightMatch && subject == .child && request.results?.count == 1
                    && faceCrop(image, box: face.boundingBox, padding: 0.65)
                        .map { childCategoryMatch($0, subject: subject) } == true
                return FaceCandidate(anchor: anchor, isCategoryMatch: tightMatch || contextMatches,
                                     print: printRequest.results?.first as? VNFeaturePrintObservation)
            }
        }
    }

    private static func childCategoryMatch(_ crop: CGImage, subject: AlignmentSubject) -> Bool {
        guard subject == .baby || subject == .child else { return false }
        let request = VNClassifyImageRequest()
        try? VNImageRequestHandler(cgImage: crop, orientation: .up).perform([request])
        let scores = request.results ?? []
        let babyLabels: Set<String> = ["baby", "infant", "newborn", "toddler"]
        let positive = subject == .baby ? babyLabels : babyLabels.union(["child", "boy", "girl", "kid"])
        let opposing: Set<String> = ["adult", "woman", "man"]
        let score = scores.filter { positive.contains($0.identifier) }.map(\.confidence).max() ?? 0
        let adult = scores.filter { opposing.contains($0.identifier) }.map(\.confidence).max() ?? 0
        if subject == .baby { return score >= 0.26 && score > adult * 1.25 }
        // Vision can describe an older child as both "child" and "adult".
        // Treat the age label as weak evidence for the series, not a hard age estimate.
        return score >= 0.22 && score > adult * 0.35
    }

    private static func coupleFacePair(_ imageData: Data) -> CoupleFacePair? {
        guard let cgImage = decodedCGImage(imageData) else { return nil }
        let request = VNDetectFaceRectanglesRequest()
        let handler = VNImageRequestHandler(cgImage: cgImage, orientation: .up, options: [:])
        try? handler.perform([request])
        guard let faces = request.results, faces.count >= 2 else { return nil }
        let primaryFaces = faces
            .sorted { lhs, rhs in
                lhs.boundingBox.width * lhs.boundingBox.height > rhs.boundingBox.width * rhs.boundingBox.height
            }
            .prefix(2)
            .sorted { $0.boundingBox.midX < $1.boundingBox.midX }
        guard primaryFaces.count == 2,
              let leftImage = faceCrop(cgImage, box: primaryFaces[0].boundingBox),
              let rightImage = faceCrop(cgImage, box: primaryFaces[1].boundingBox),
              let left = featurePrint(leftImage),
              let right = featurePrint(rightImage)
        else { return nil }
        return CoupleFacePair(left: left, right: right)
    }

    private static func faceCrop(_ image: CGImage, box: CGRect, padding: CGFloat = 0.35) -> CGImage? {
        let width = CGFloat(image.width)
        let height = CGFloat(image.height)
        var rect = CGRect(
            x: box.minX * width,
            y: (1 - box.maxY) * height,
            width: box.width * width,
            height: box.height * height
        )
        rect = rect.insetBy(dx: -rect.width * padding, dy: -rect.height * padding)
        rect = rect.intersection(CGRect(x: 0, y: 0, width: width, height: height))
        guard rect.width >= 32, rect.height >= 32 else { return nil }
        return image.cropping(to: rect.integral)
    }

    private static func featurePrint(_ image: CGImage) -> VNFeaturePrintObservation? {
        let request = VNGenerateImageFeaturePrintRequest()
        try? VNImageRequestHandler(cgImage: image, orientation: .up, options: [:]).perform([request])
        return request.results?.first as? VNFeaturePrintObservation
    }

    private static func featureDistance(
        _ reference: VNFeaturePrintObservation,
        _ candidate: VNFeaturePrintObservation
    ) -> Float? {
        var distance: Float = 0
        guard (try? reference.computeDistance(&distance, to: candidate)) != nil else { return nil }
        return distance
    }

    /// Torso/outfit or belly framing. The renderer follows the measured
    /// position without making the body the same size in every photograph.
    private static func bodyAnchor(handler: VNImageRequestHandler, mode: AlignmentSubject) -> FrameAnchor? {
        let request = VNDetectHumanBodyPoseRequest()
        try? handler.perform([request])
        guard let poses = request.results?.filter({ $0.confidence >= 0.35 }),
              poses.count == 1, let observation = poses.first else { return nil }

        func point(_ joint: VNHumanBodyPoseObservation.JointName) -> CGPoint? {
            guard let recognized = try? observation.recognizedPoint(joint), recognized.confidence > 0.2 else { return nil }
            return CGPoint(x: recognized.location.x, y: 1 - recognized.location.y)
        }

        let leftShoulder = point(.leftShoulder)
        let rightShoulder = point(.rightShoulder)
        let leftHip = point(.leftHip)
        let rightHip = point(.rightHip)

        guard
            let top = midpoint(leftShoulder, rightShoulder) ?? point(.neck),
            let bottom = midpoint(leftHip, rightHip) ?? point(.root)
        else { return nil }

        let torsoHeight = max(hypot(bottom.x - top.x, bottom.y - top.y), 0.05)

        let center: CGPoint
        switch mode {
        case .belly:
            center = CGPoint(x: bottom.x + 0.30 * (top.x - bottom.x), y: bottom.y + 0.30 * (top.y - bottom.y))
        default:
            center = CGPoint(x: (top.x + bottom.x) / 2, y: (top.y + bottom.y) / 2)
        }
        let visible = [top, bottom] + [
            point(.nose), point(.leftShoulder), point(.rightShoulder),
            point(.leftHip), point(.rightHip), point(.leftWrist), point(.rightWrist),
            point(.leftKnee), point(.rightKnee), point(.leftAnkle), point(.rightAnkle)
        ].compactMap { $0 }
        return FrameAnchor(center: center, height: torsoHeight, roll: 0, confidence: observation.confidence,
                           extent: extent(of: visible, padding: min(max(torsoHeight * 0.21, 0.045), 0.09)))
    }

    private static func extent(of points: [CGPoint], padding: CGFloat) -> CGRect? {
        guard let first = points.first else { return nil }
        let bounds = points.dropFirst().reduce(CGRect(origin: first, size: .zero)) {
            $0.union(CGRect(origin: $1, size: .zero))
        }
        let result = bounds.insetBy(dx: -padding, dy: -padding).intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
        return result.isNull || result.isEmpty ? nil : result
    }

    /// Bitki ve genel nesnelerde arka plandan ayrılabilen tüm ön plan örneklerinin
    /// birleşik sınırını kullanır. İnsan yüzü veya hayvan pozu gibi semantik bir
    /// hedef bulunmadığında salt dikkat haritasından daha kararlı bir ölçek üretir.
    private static func foregroundAnchor(handler: VNImageRequestHandler) -> FrameAnchor? {
        let request = VNGenerateForegroundInstanceMaskRequest()
        try? handler.perform([request])
        guard
            let observation = request.results?.first,
            !observation.allInstances.isEmpty,
            let mask = try? observation.generateMask(forInstances: observation.allInstances),
            let box = maskBoundingBox(mask)
        else { return nil }
        return FrameAnchor(
            center: CGPoint(x: box.midX, y: box.midY),
            height: max(box.height, 0.05),
            roll: 0,
            confidence: observation.confidence
        )
    }

    private static func maskBoundingBox(_ mask: CVPixelBuffer) -> CGRect? {
        CVPixelBufferLockBaseAddress(mask, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(mask, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(mask) else { return nil }
        let width = CVPixelBufferGetWidth(mask)
        let height = CVPixelBufferGetHeight(mask)
        let stride = CVPixelBufferGetBytesPerRow(mask) / MemoryLayout<Float>.stride
        let values = base.assumingMemoryBound(to: Float.self)
        var minX = width, minY = height, maxX = -1, maxY = -1
        for y in 0..<height {
            for x in 0..<width where values[y * stride + x] > 0.25 {
                minX = min(minX, x)
                minY = min(minY, y)
                maxX = max(maxX, x)
                maxY = max(maxY, y)
            }
        }
        guard maxX >= minX, maxY >= minY else { return nil }
        return CGRect(
            x: CGFloat(minX) / CGFloat(width),
            y: CGFloat(minY) / CGFloat(height),
            width: CGFloat(maxX - minX + 1) / CGFloat(width),
            height: CGFloat(maxY - minY + 1) / CGFloat(height)
        )
    }

    /// Yüz/gövde bulunamayınca son çare: dikkat-temelli belirginlik (saliency) ile
    /// karedeki en dikkat çeken bölgeyi kilitler.
    private static func saliencyAnchor(handler: VNImageRequestHandler) -> FrameAnchor? {
        let request = VNGenerateAttentionBasedSaliencyImageRequest()
        try? handler.perform([request])
        guard
            let observation = request.results?.first as? VNSaliencyImageObservation,
            let salient = observation.salientObjects?.max(by: { $0.confidence < $1.confidence })
        else { return nil }
        let box = salient.boundingBox
        return FrameAnchor(
            center: CGPoint(x: box.midX, y: 1 - box.midY),
            height: max(box.height, 0.05),
            roll: 0,
            confidence: salient.confidence
        )
    }

    private static func faceAnchor(_ face: VNFaceObservation, aspect: CGFloat) -> FrameAnchor {
        let box = face.boundingBox
        if
            let left = eyeCenter(face.landmarks?.leftEye, box: box),
            let right = eyeCenter(face.landmarks?.rightEye, box: box)
        {
            let eyes = [left, right].sorted { $0.x < $1.x }
            return FrameAnchor(
                center: CGPoint(x: (left.x + right.x) / 2, y: (left.y + right.y) / 2),
                height: box.height,
                roll: atan2(eyes[1].y - eyes[0].y, (eyes[1].x - eyes[0].x) * aspect),
                confidence: face.confidence
            )
        }
        return FrameAnchor(
            center: CGPoint(x: box.midX, y: 1 - box.midY),
            height: box.height,
            roll: CGFloat(truncating: face.roll ?? 0),
            confidence: face.confidence
        )
    }

    private static func midpoint(_ a: CGPoint?, _ b: CGPoint?) -> CGPoint? {
        switch (a, b) {
        case let (a?, b?): CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
        case let (a?, nil): a
        case let (nil, b?): b
        default: nil
        }
    }

    private static func normalized(_ data: Data, size: CGSize) -> CGImage? {
        guard let image = decodedCGImage(data),
              let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: Int(size.width), height: Int(size.height),
                                      bitsPerComponent: 8, bytesPerRow: 0, space: colorSpace,
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        let imageSize = CGSize(width: image.width, height: image.height)
        let scale = max(size.width / imageSize.width, size.height / imageSize.height)
        let drawSize = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        let origin = CGPoint(x: (size.width - drawSize.width) / 2, y: (size.height - drawSize.height) / 2)
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(origin: origin, size: drawSize))
        return context.makeImage()
    }

    private static func eyeCenter(_ region: VNFaceLandmarkRegion2D?, box: CGRect) -> CGPoint? {
        guard let points = region?.normalizedPoints, !points.isEmpty else { return nil }
        let sum = points.reduce(CGPoint.zero) { CGPoint(x: $0.x + $1.x, y: $0.y + $1.y) }
        let count = CGFloat(points.count)
        let inBox = CGPoint(x: sum.x / count, y: sum.y / count)
        let imageBottomLeft = CGPoint(x: box.minX + inBox.x * box.width, y: box.minY + inBox.y * box.height)
        return CGPoint(x: imageBottomLeft.x, y: 1 - imageBottomLeft.y)
    }

    // MARK: - Manual semantic region tracking

    private static func decodedCGImage(_ data: Data) -> CGImage? {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: 1280
        ] as CFDictionary)
    }

    private static func manualLandmarks(
        in image: CGImage,
        preferred: ManualLandmark? = nil
    ) -> LandmarkSet {
        let human = VNDetectHumanBodyPoseRequest()
        let face = VNDetectFaceLandmarksRequest()
        let handler = VNImageRequestHandler(cgImage: image, orientation: .up, options: [:])
        switch preferred {
        case .animalNose, .animalLeftEye, .animalRightEye, .animalLeftEar, .animalRightEar:
            break
        case .human:
            try? handler.perform([human])
        case .faceNose, .faceLeftEye, .faceRightEye, .faceCenter:
            try? handler.perform([face])
        case nil:
            try? handler.perform([human])
            try? handler.perform([face])
        }

        var result = LandmarkSet()

        let animalJoints: [(ManualLandmark, PetFaceLandmarks.Joint)] = [
                (.animalNose, .nose),
                (.animalLeftEye, .leftEye),
                (.animalRightEye, .rightEye),
                (.animalLeftEar, .leftEar),
                (.animalRightEar, .rightEar)
        ]
        if (preferred == nil || animalJoints.contains(where: { $0.0 == preferred })),
           let anatomy = PetFaceLandmarks.detect(in: image) {
            for (landmark, joint) in animalJoints {
                result.points[landmark] = anatomy.points[joint]?.location
            }
        }

        if let observation = human.results?.max(by: { $0.confidence < $1.confidence }) {
            let humanJoints: [(String, VNHumanBodyPoseObservation.JointName)] = [
                ("nose", .nose), ("leftEye", .leftEye), ("rightEye", .rightEye),
                ("leftEar", .leftEar), ("rightEar", .rightEar), ("neck", .neck),
                ("leftShoulder", .leftShoulder), ("rightShoulder", .rightShoulder),
                ("leftElbow", .leftElbow), ("rightElbow", .rightElbow),
                ("leftWrist", .leftWrist), ("rightWrist", .rightWrist),
                ("root", .root), ("leftHip", .leftHip), ("rightHip", .rightHip),
                ("leftKnee", .leftKnee), ("rightKnee", .rightKnee),
                ("leftAnkle", .leftAnkle), ("rightAnkle", .rightAnkle)
            ]
            for (name, joint) in humanJoints {
                if let point = try? observation.recognizedPoint(joint), point.confidence >= 0.2 {
                    result.points[.human(name)] = CGPoint(x: point.location.x, y: 1 - point.location.y)
                }
            }
        }

        if let observation = face.results?.max(by: {
            $0.boundingBox.width * $0.boundingBox.height < $1.boundingBox.width * $1.boundingBox.height
        }) {
            let box = observation.boundingBox
            result.points[.faceCenter] = CGPoint(x: box.midX, y: 1 - box.midY)
            if let point = eyeCenter(observation.landmarks?.nose, box: box) {
                result.points[.faceNose] = point
            }
            if let point = eyeCenter(observation.landmarks?.leftEye, box: box) {
                result.points[.faceLeftEye] = point
            }
            if let point = eyeCenter(observation.landmarks?.rightEye, box: box) {
                result.points[.faceRightEye] = point
            }
        }
        return result
    }

    private static func referenceRegionSide(for zoom: CGFloat) -> CGFloat {
        // Büyük zoom'da kullanıcının seçtiği ayrıntı daha küçük bir alanı temsil eder.
        min(max(0.22 / sqrt(max(zoom, 0.5)), 0.11), 0.28)
    }

    private static func regionalFeaturePrint(
        image: CGImage,
        center: CGPoint,
        side: CGFloat
    ) -> VNFeaturePrintObservation? {
        guard let crop = squareCrop(image: image, center: center, normalizedSide: side) else { return nil }
        return featurePrint(crop)
    }

    private static func squareCrop(
        image: CGImage,
        center: CGPoint,
        normalizedSide: CGFloat
    ) -> CGImage? {
        let width = CGFloat(image.width)
        let height = CGFloat(image.height)
        let side = max(min(width, height) * normalizedSide, 48)
        var rect = CGRect(
            x: center.x * width - side / 2,
            y: center.y * height - side / 2,
            width: side,
            height: side
        )
        rect.origin.x = min(max(rect.origin.x, 0), max(width - side, 0))
        rect.origin.y = min(max(rect.origin.y, 0), max(height - side, 0))
        rect.size.width = min(rect.width, width)
        rect.size.height = min(rect.height, height)
        guard rect.width >= 32, rect.height >= 32 else { return nil }
        return image.cropping(to: rect.integral)
    }

    private static func regionalCandidates(
        image: CGImage,
        registeredPoint: CGPoint?,
        semanticPoints: [CGPoint]
    ) -> [CGPoint] {
        var candidates = semanticPoints
        candidates.append(contentsOf: saliencyCenters(in: image))

        if let registeredPoint {
            // Registration yalnız başlangıç tahminidir. Yerel 3x3 arama öznenin
            // arka plandan bağımsız küçük hareketlerini de yakalar.
            for y in [-0.12, 0.0, 0.12] {
                for x in [-0.12, 0.0, 0.12] {
                    candidates.append(clamped(CGPoint(
                        x: registeredPoint.x + x,
                        y: registeredPoint.y + y
                    )))
                }
            }
        } else {
            // Sahne kaydı kurulamadığında sınırlı bir global arama yap. Aday sayısı
            // kasıtlı olarak küçük tutulur; yüzlerce kareli projede bellek/CPU taşmaz.
            for y in [0.18, 0.39, 0.61, 0.82] {
                for x in [0.18, 0.39, 0.61, 0.82] {
                    candidates.append(CGPoint(x: x, y: y))
                }
            }
        }

        var unique: [CGPoint] = []
        for candidate in candidates.map(clamped) where !unique.contains(where: {
            normalizedDistance($0, candidate) < 0.035
        }) {
            unique.append(candidate)
        }
        return unique
    }

    private static func saliencyCenters(in image: CGImage) -> [CGPoint] {
        let request = VNGenerateAttentionBasedSaliencyImageRequest()
        try? VNImageRequestHandler(cgImage: image, orientation: .up, options: [:]).perform([request])
        guard let observation = request.results?.first as? VNSaliencyImageObservation else { return [] }
        return (observation.salientObjects ?? [])
            .sorted { $0.confidence > $1.confidence }
            .prefix(4)
            .map { CGPoint(x: $0.boundingBox.midX, y: 1 - $0.boundingBox.midY) }
    }

    private static func bestRegionalMatch(
        reference: VNFeaturePrintObservation,
        target: CGImage,
        candidates: [CGPoint],
        side: CGFloat
    ) -> CGPoint? {
        let ranked: [(point: CGPoint, distance: Float)] = candidates.compactMap { point in
            guard
                let print = regionalFeaturePrint(image: target, center: point, side: side),
                let distance = featureDistance(reference, print)
            else { return nil }
            return (point, distance)
        }
        .sorted { $0.distance < $1.distance }

        guard let best = ranked.first else { return nil }
        let margin = ranked.dropFirst().first.map { $0.distance - best.distance } ?? .greatestFiniteMagnitude
        // Mutlak eşik yanlış nesneyi; ayrım eşiği birbirine benzeyen iki adaydan
        // rastgele birini seçmeyi önler. Güven yoksa caller registration'a döner.
        guard best.distance <= 0.48 || (best.distance <= 0.68 && margin >= 0.08) else { return nil }
        return best.point
    }

    private static func clamped(_ point: CGPoint) -> CGPoint {
        CGPoint(x: min(max(point.x, 0.04), 0.96), y: min(max(point.y, 0.04), 0.96))
    }

    private static func normalizedDistance(_ lhs: CGPoint, _ rhs: CGPoint) -> CGFloat {
        hypot(lhs.x - rhs.x, lhs.y - rhs.y)
    }

    /// Registration düşük dokulu, ilişkisiz bir kare için bazen identity döndürebilir.
    /// Bu metrik eşleşme yapmaz; yalnız tamamen boş/blur bir hedefi dokulu bir kaynakla
    /// "başarılı" saymayı engelleyen ucuz bir güvenlik kapısıdır.
    private static func comparableTexture(_ a: CGFloat, _ b: CGFloat) -> Bool {
        let high = max(a, b)
        guard high > 0.01 else { return true }
        return min(a, b) / high >= 0.22
    }

    private static func textureEnergy(_ image: CGImage) -> CGFloat {
        let side = 32
        var pixels = [UInt8](repeating: 0, count: side * side)
        guard
            let context = CGContext(
                data: &pixels,
                width: side,
                height: side,
                bitsPerComponent: 8,
                bytesPerRow: side,
                space: CGColorSpaceCreateDeviceGray(),
                bitmapInfo: CGImageAlphaInfo.none.rawValue
            )
        else { return 0 }
        context.interpolationQuality = .low
        context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
        var difference = 0
        for y in 0..<side {
            for x in 0..<side {
                let value = Int(pixels[y * side + x])
                if x > 0 { difference += abs(value - Int(pixels[y * side + x - 1])) }
                if y > 0 { difference += abs(value - Int(pixels[(y - 1) * side + x])) }
            }
        }
        return CGFloat(difference) / CGFloat(side * side * 2 * 255)
    }

}

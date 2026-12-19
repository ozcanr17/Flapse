import Vision
import UIKit

protocol SubjectClassifying: Sendable {
    func signature(for imageData: Data) async -> SubjectSignature
}

struct SubjectClassifier: SubjectClassifying {

    func signature(for imageData: Data) async -> SubjectSignature {
        await Task.detached(priority: .userInitiated) {
            Self.compute(imageData)
        }.value
    }

    static func compute(_ data: Data) -> SubjectSignature {
        guard
            let image = ImageDownsampler.image(from: data, maxPixelSize: 1024),
            let cgImage = image.cgImage
        else { return .empty }
        let handler = VNImageRequestHandler(cgImage: cgImage, orientation: .up, options: [:])

        let faceRequest = VNDetectFaceRectanglesRequest()
        let animalRequest = VNRecognizeAnimalsRequest()
        let classifyRequest = VNClassifyImageRequest()
        // An unavailable model must not suppress results from the other requests.
        try? handler.perform([faceRequest])
        try? handler.perform([animalRequest])
        try? handler.perform([classifyRequest])

        var kind: SubjectKind = .unknown
        var labels: [String] = []
        var subjectBox: CGRect?
        let faces = faceRequest.results?.filter { $0.confidence >= 0.45 } ?? []
        let animals = animalRequest.results?.filter { $0.confidence >= 0.5 } ?? []

        if !faces.isEmpty {
            kind = .person
            subjectBox = largestFaceBox(faces)
        } else if !animals.isEmpty {
            kind = .animal
            let subject = animals.max { priority($0.boundingBox, $0.confidence) < priority($1.boundingBox, $1.confidence) }
            labels = subject?.labels.prefix(2).map(\.identifier) ?? []
            subjectBox = subject?.boundingBox
        } else {
            // Profiles, distant faces and shots from behind still contain a person.
            let people = VNDetectHumanRectanglesRequest()
            people.upperBodyOnly = false
            try? handler.perform([people])
            if let person = people.results?.filter({ $0.confidence >= 0.6 })
                .max(by: { priority($0.boundingBox, $0.confidence) < priority($1.boundingBox, $1.confidence) }) {
                kind = .person
                subjectBox = person.boundingBox
            } else if let classifications = classifyRequest.results {
                let top = classifications.filter { $0.confidence > 0.1 }.prefix(6)
                labels = top.map(\.identifier)
                kind = kindFromLabels(labels)
                if kind == .object || kind == .plant {
                    let attention = VNGenerateObjectnessBasedSaliencyImageRequest()
                    try? handler.perform([attention])
                    subjectBox = attention.results?.first?.salientObjects?
                        .filter { $0.boundingBox.width * $0.boundingBox.height >= 0.08 }
                        .max(by: { priority($0.boundingBox, $0.confidence) < priority($1.boundingBox, $1.confidence) })?.boundingBox
                }
            }
        }

        var focus = cgImage
        if let box = subjectBox,
           let crop = subjectCrop(cgImage, normalizedBox: box, padding: faces.isEmpty ? 0.18 : 0.45) {
            focus = crop
        }

        let vector = featurePrint(focus)
        return SubjectSignature(kind: kind, vector: FeatureVector.normalized(vector), labels: labels)
    }

    /// Kişi fotoğraflarında imza tüm sahneden değil YÜZ bölgesinden çıkarılır; böylece
    /// arka plan ve kıyafet değişse de aynı kişi aynı projeye eşleşir.
    private static func largestFaceBox(_ faces: [VNFaceObservation]?) -> CGRect? {
        faces?.max(by: { $0.boundingBox.width * $0.boundingBox.height < $1.boundingBox.width * $1.boundingBox.height })?.boundingBox
    }

    private static func priority(_ box: CGRect, _ confidence: Float) -> CGFloat {
        let distance = hypot(box.midX - 0.5, box.midY - 0.5)
        return box.width * box.height * CGFloat(confidence) / (1 + distance)
    }

    private static func subjectCrop(_ cgImage: CGImage, normalizedBox box: CGRect, padding: CGFloat) -> CGImage? {
        let width = CGFloat(cgImage.width)
        let height = CGFloat(cgImage.height)
        var rect = CGRect(
            x: box.minX * width,
            y: (1 - box.maxY) * height,
            width: box.width * width,
            height: box.height * height
        )
        rect = rect.insetBy(dx: -rect.width * padding, dy: -rect.height * padding)
        rect = rect.intersection(CGRect(x: 0, y: 0, width: width, height: height))
        guard rect.width >= 32, rect.height >= 32 else { return nil }
        return cgImage.cropping(to: rect.integral)
    }

    private static func featurePrint(_ cgImage: CGImage) -> [Float] {
        let request = VNGenerateImageFeaturePrintRequest()
        let handler = VNImageRequestHandler(cgImage: cgImage, orientation: .up, options: [:])
        try? handler.perform([request])
        guard let observation = request.results?.first as? VNFeaturePrintObservation else { return [] }
        let data = observation.data
        let count = observation.elementCount
        return data.withUnsafeBytes { raw in
            let base = raw.bindMemory(to: Float.self)
            return Array(UnsafeBufferPointer(start: base.baseAddress, count: min(count, base.count)))
        }
    }

    static func kindFromLabels(_ labels: [String]) -> SubjectKind {
        let tokens = labels.flatMap { $0.lowercased().split { !$0.isLetter } }
        let people: Set<Substring> = ["person", "human", "portrait", "selfie", "man", "woman", "child", "people"]
        let animals: Set<Substring> = ["animal", "dog", "cat", "kitten", "puppy", "bird", "horse", "rabbit"]
        if tokens.contains(where: people.contains) { return .person }
        if tokens.contains(where: animals.contains) { return .animal }
        let plantKeywords = ["plant", "flower", "tree", "leaf", "succulent", "cactus", "houseplant", "fern", "bonsai", "garden", "seedling", "fruit", "vegetable"]
        for label in labels {
            let lower = label.lowercased()
            if plantKeywords.contains(where: { lower.contains($0) }) {
                return .plant
            }
        }
        return labels.isEmpty ? .unknown : .object
    }

}

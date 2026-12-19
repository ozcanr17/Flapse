import Foundation
import ImageIO
import UniformTypeIdentifiers

// QA-only equivalent for the iOS composer's manual-edit value type.
struct ManualAlignment {
    var center: CGPoint
    var zoom: CGFloat
    var rotation: Double
}

@main
struct ProbeMultiViewDetector {
    struct Case: Decodable {
        struct Frame: Decodable { let file: String }
        let id: String
        let board: String
        let row: Int
        var category: String? = nil
        var frames: [Frame]? = nil
    }
    struct Landmark: Encodable {
        let x: CGFloat, y: CGFloat, height: CGFloat, roll: CGFloat
        let confidence: Float
        let extent: [CGFloat]?
        init(_ value: FrameAnchor) {
            x = value.center.x; y = value.center.y; height = value.height
            roll = value.roll; confidence = value.confidence
            extent = value.extent.map { [$0.minX, $0.minY, $0.width, $0.height] }
        }
    }
    struct Track: Encodable {
        let anchors: [Landmark?]
        let mirror: [Bool]?
    }
    static func main() throws {
        guard CommandLine.arguments.count == 3 else { throw CocoaError(.fileReadInvalidFileName) }
        let manifest = URL(fileURLWithPath: CommandLine.arguments[1])
        let folder = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
        let declared = try JSONDecoder().decode([Case].self, from: Data(contentsOf: manifest))
        let extra = [Case(id: "pet-dog", board: "pets", row: 1), Case(id: "pet-ambiguity", board: "pets", row: 2)]
        var tracks: [String: Track] = [:]
        for item in declared + (declared.contains { $0.frames != nil } ? [] : extra) {
            let category = ProjectCategory(rawValue: item.category ?? item.id) ?? .pet
            let subject = AlignmentSubject(category: category)
            let frames: [Data]
            if let specs = item.frames {
                frames = try specs.map { try Data(contentsOf: folder.appendingPathComponent(item.id).appendingPathComponent($0.file)) }
            } else {
                let url = folder.appendingPathComponent(item.board + ".png")
                guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
                      let board = CGImageSourceCreateImageAtIndex(src, 0, nil) else {
                    throw CocoaError(.fileReadCorruptFile)
                }
                frames = try (0..<3).map { col in
                    let w = board.width / 3, h = board.height / 3
                    let rect = CGRect(x: w * col + 3, y: h * item.row + 3, width: w - 6, height: h - 6)
                    let bytes = NSMutableData()
                    guard let tile = board.cropping(to: rect),
                          let destination = CGImageDestinationCreateWithData(bytes, UTType.jpeg.identifier as CFString, 1, nil)
                    else { throw CocoaError(.fileReadCorruptFile) }
                    CGImageDestinationAddImage(destination, tile, [kCGImageDestinationLossyCompressionQuality: 0.95] as CFDictionary)
                    guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
                    return bytes as Data
                }
            }
            if subject.usesSceneRegistration {
                let working = CGSize(width: 480, height: 480)
                let shifts = FrameAligner.sceneTransforms(for: frames, working: working,
                                                           trackPlane: subject == .auto, structuralFallback: subject,
                                                           onProjection: { i, p in
                    FileHandle.standardError.write(Data("plane \(i) corners \(p.imageCorners)\n".utf8))
                })
                let diagnostic = "\(item.id): \(shifts)\n"
                FileHandle.standardError.write(Data(diagnostic.utf8))
                if subject == .scene && item.frames == nil {
                    for (i, frame) in frames.enumerated() {
                        guard let src = CGImageSourceCreateWithData(frame as CFData, nil),
                              let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { continue }
                        _ = StructuralAlignment.roomCorner(in: img) { peaks in
                            FileHandle.standardError.write(Data("room \(i) peaks \(peaks.map { ($0.point, $0.confidence) })\n".utf8))
                        }
                    }
                }
            } else if category == .coupleMode {
                let flags = FrameAligner.coupleMirrorFlags(for: frames)
                tracks[item.id] = Track(anchors: zip(frames, flags).map {
                    FrameAligner.pairAnchor(in: $0, mirrored: $1).map(Landmark.init)
                }, mirror: flags)
            } else if subject.usesFaceTrack {
                tracks[item.id] = Track(anchors:
                    FrameAligner.faceTrack(for: frames, subject: subject, cancelled: { false }).map { $0.map(Landmark.init) },
                    mirror: nil)
            } else {
                tracks[item.id] = Track(anchors: frames.map { FrameAligner.anchor(in: $0, subject: subject).map(Landmark.init) },
                                        mirror: nil)
            }
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        FileHandle.standardOutput.write(try encoder.encode(tracks))
    }
}

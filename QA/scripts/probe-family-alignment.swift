import Foundation
import ImageIO
import UniformTypeIdentifiers
import Vision

struct ManualAlignment {
    var center: CGPoint
    var zoom: CGFloat
    var rotation: Double
}

@main
struct FamilyAlignmentProbe {
    static func main() throws {
        guard CommandLine.arguments.count == 2,
              let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: CommandLine.arguments[1]) as CFURL, nil),
              let board = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let frames = try (0..<9).map { index -> Data in
            let w = board.width / 3, h = board.height / 3
            let rect = CGRect(x: index % 3 * w + 2, y: index / 3 * h + 2, width: w - 4, height: h - 4)
            let bytes = NSMutableData()
            guard let tile = board.cropping(to: rect),
                  let dest = CGImageDestinationCreateWithData(bytes, UTType.png.identifier as CFString, 1, nil) else {
                throw CocoaError(.fileReadCorruptFile)
            }
            CGImageDestinationAddImage(dest, tile, nil)
            guard CGImageDestinationFinalize(dest) else { throw CocoaError(.fileWriteUnknown) }
            return bytes as Data
        }
        let expected = [nil, CGRect(x: 0.07, y: 0.23, width: 0.33, height: 0.26),
                        CGRect(x: 0.58, y: 0.43, width: 0.33, height: 0.25),
                        CGRect(x: 0.12, y: 0.52, width: 0.37, height: 0.24),
                        CGRect(x: 0.39, y: 0.59, width: 0.31, height: 0.24), nil, nil,
                        CGRect(x: 0.54, y: 0.32, width: 0.42, height: 0.27),
                        CGRect(x: 0.05, y: 0.49, width: 0.24, height: 0.23)]
        var failures = 0
        for subject in [AlignmentSubject.baby, .child] {
            let track = FrameAligner.faceTrack(for: frames, subject: subject, cancelled: { false })
            for i in frames.indices {
                let old = FrameAligner.anchor(in: frames[i], subject: .face)?.center
                let new = track[i]?.center
                let correct = expected[i].map { box in new.map { box.contains($0) } ?? false } ?? (new == nil)
                if !correct { failures += 1 }
                print("\(subject.rawValue) \(i + 1) old=\(String(describing: old)) new=\(String(describing: new)) \(correct ? "PASS" : "FAIL")")
            }
            let mixed = [2, 3, 4, 8]
            let groupOnly = FrameAligner.faceTrack(for: mixed.map { frames[$0] }, subject: subject, cancelled: { false })
            for (index, anchor) in zip(mixed, groupOnly) {
                let correct = expected[index].map { box in anchor.map { box.contains($0.center) } ?? false } ?? false
                if !correct { failures += 1 }
                print("\(subject.rawValue) mixed-only \(index + 1) \(correct ? "PASS" : "FAIL")")
            }
            let withoutTarget = FrameAligner.faceTrack(for: [frames[0], frames[5], frames[6]], subject: subject, cancelled: { false })
            if withoutTarget.contains(where: { $0 != nil }) { failures += 1 }
            print("\(subject.rawValue) no target \(withoutTarget.allSatisfy { $0 == nil } ? "PASS" : "FAIL")")
        }
        if failures != 0 { exit(EXIT_FAILURE) }
    }
}

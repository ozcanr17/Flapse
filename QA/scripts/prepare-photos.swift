import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

struct Photo: Codable {
    let filename: String
    let sequence: Int
    let exifCaptureDate: String
    let width: Int
    let height: Int
    let orientation: Int
    let format: String
    let bytes: Int
    let sourceTile: Int
}

func prepare() throws {
    let args = CommandLine.arguments
    guard (5...6).contains(args.count), let count = Int(args[4]), (1...500).contains(count),
          let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: args[1]) as CFURL, nil),
          let sheet = CGImageSourceCreateImageAtIndex(source, 0, nil),
          sheet.width >= 90, sheet.height >= 90 else {
        throw CocoaError(.fileReadCorruptFile)
    }
    let dataset = args[2]
    let variant = args.count == 6 ? args[5] : ""
    let landscape = variant == "landscape"
    let output = URL(fileURLWithPath: args[3], isDirectory: true)
    try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
    let dateFormat = DateFormatter()
    dateFormat.locale = Locale(identifier: "en_US_POSIX")
    dateFormat.timeZone = TimeZone(secondsFromGMT: 0)
    dateFormat.dateFormat = "yyyy:MM:dd HH:mm:ss"
    var records: [Photo] = []
    for index in 0..<count {
        let tile = min(8, index * 9 / count)
        let x = tile % 3
        let y = tile / 3
        let tileWidth = sheet.width / 3 - 4
        let tileHeight = sheet.height / 3 - 4
        let height = landscape ? min(tileHeight, tileWidth * 9 / 16) : tileHeight
        let rect = CGRect(x: x * sheet.width / 3 + 2,
                          y: y * sheet.height / 3 + 2 + (tileHeight - height) / 2,
                          width: tileWidth, height: height)
        let filename = String(format: "%@-%03d.jpg", dataset, index + 1)
        let url = output.appendingPathComponent(filename)
        let start: TimeInterval = variant == "recent" ? 1_795_996_800 : (landscape ? 1_767_268_800 : 1_735_732_800)
        let date = dateFormat.string(from: Date(timeIntervalSince1970: start + Double(index) * 86_400))
        guard let image = sheet.cropping(to: rect),
              let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil)
        else { throw CocoaError(.fileWriteUnknown) }
        CGImageDestinationAddImage(dest, image, [
            kCGImageDestinationLossyCompressionQuality: 0.92,
            kCGImagePropertyOrientation: 1,
            kCGImagePropertyExifDictionary: [
                kCGImagePropertyExifDateTimeOriginal: date,
                kCGImagePropertyExifDateTimeDigitized: date,
                kCGImagePropertyExifOffsetTimeOriginal: "+00:00"
            ]
        ] as CFDictionary)
        guard CGImageDestinationFinalize(dest),
              let encoded = CGImageSourceCreateWithURL(url as CFURL, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(encoded, 0, nil) as? [CFString: Any],
              let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any],
              exif[kCGImagePropertyExifDateTimeOriginal] as? String == date
        else { throw CocoaError(.fileWriteUnknown) }
        let bytes = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        records.append(Photo(filename: filename, sequence: index + 1, exifCaptureDate: date,
                             width: image.width, height: image.height, orientation: 1,
                             format: "JPEG", bytes: bytes, sourceTile: tile + 1))
    }
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    try encoder.encode(records).write(to: output.appendingPathComponent("manifest.json"), options: .atomic)
}

try prepare()

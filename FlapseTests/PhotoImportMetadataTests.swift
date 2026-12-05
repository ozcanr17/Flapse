import ImageIO
import UniformTypeIdentifiers
import UIKit
import XCTest
@testable import Flapse

@MainActor
final class PhotoImportMetadataTests: XCTestCase {
    func testPreparedPhotoImportStress() async throws {
        guard ProcessInfo.processInfo.environment["FLAPSE_QA_STRESS"] == "1" else {
            throw XCTSkip("Copy the prepared stress365 JPEGs into the disposable test host's tmp/qa-stress first.")
        }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("qa-stress", isDirectory: true)
        let photos = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "jpg" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        XCTAssertEqual(photos.count, 365)
        for count in [9, 100, 365] {
            let sources = photos.prefix(count).reversed().enumerated().map { index, url in
                PhotoImportSource(assetIdentifier: url.lastPathComponent, selectionIndex: index) {
                    await Task.detached(priority: .utility) { try? Data(contentsOf: url) }.value
                }
            }
            let started = ContinuousClock.now
            let entries = await PhotoLibraryImporter().buildEntries(from: sources) { _ in }
            let elapsed = ContinuousClock.now - started
            XCTAssertEqual(entries.count, count)
            XCTAssertEqual(entries.map(\.capturedAt), entries.map(\.capturedAt).sorted())
            print("FLAPSE_QA_IMPORT count=\(count) elapsed=\(elapsed)")
        }
    }

    func testEXIFOffsetsPreserveChronologyAcrossTimeZones() throws {
        let first = try jpeg(timestamp: "2025:01:01 19:00:00", offset: "+09:00")
        let second = try jpeg(timestamp: "2025:01:01 05:00:00", offset: "-08:00")
        let earlier = try XCTUnwrap(PhotoLibraryImporter.exifDate(from: first))
        let later = try XCTUnwrap(PhotoLibraryImporter.exifDate(from: second))
        XCTAssertEqual(earlier, ISO8601DateFormatter().date(from: "2025-01-01T10:00:00Z"))
        XCTAssertEqual(later.timeIntervalSince(earlier), 3 * 3600, accuracy: 0.001)
    }

    private func jpeg(timestamp: String, offset: String) throws -> Data {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 32, height: 32)).image {
            UIColor.green.setFill()
            $0.fill(CGRect(x: 0, y: 0, width: 32, height: 32))
        }
        let output = NSMutableData()
        let destination = try XCTUnwrap(CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, try XCTUnwrap(image.cgImage), [
            kCGImagePropertyExifDictionary: [
                kCGImagePropertyExifDateTimeOriginal: timestamp,
                kCGImagePropertyExifOffsetTimeOriginal: offset
            ]
        ] as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        return output as Data
    }
}

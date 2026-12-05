import Foundation
import SwiftData
import XCTest
@testable import Flapse

@MainActor
final class SavedTimelapseIntegrityTests: XCTestCase {
    func testReadOnlyDatabaseDeletionDoesNotUnlinkSavedVideo() throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("SavedIntegrity-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let database = folder.appendingPathComponent("saved.store")
        let name = "qa-\(UUID().uuidString).mp4"
        let payload = Data([0, 1, 2, 3])
        let video = TimelapseLibrary.directory.appendingPathComponent(name)
        try payload.write(to: video, options: .atomic)
        defer { try? FileManager.default.removeItem(at: video) }
        do {
            let settings = ModelConfiguration(url: database, cloudKitDatabase: .none)
            let writer = try ModelContainer(for: SavedTimelapse.self, configurations: settings)
            writer.mainContext.insert(SavedTimelapse(title: "QA", fileName: name, duration: 1, posterData: nil))
            try writer.mainContext.save()
        }
        let settings = ModelConfiguration(url: database, allowsSave: false, cloudKitDatabase: .none)
        let reader = try ModelContainer(for: SavedTimelapse.self, configurations: settings)
        let item = try XCTUnwrap(reader.mainContext.fetch(FetchDescriptor<SavedTimelapse>()).first)
        XCTAssertThrowsError(try TimelapseLibrary.delete(item, context: reader.mainContext))
        XCTAssertEqual(try Data(contentsOf: video), payload)
    }
}

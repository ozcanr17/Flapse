import SwiftUI
import XCTest
@testable import Flapse

final class LogoMarkTests: XCTestCase {
    func testTopApertureBladePointsDownAndLeftAsInAppIcon() {
        let path = ApertureShape().path(in: CGRect(x: 0, y: 0, width: 100, height: 100))
        var vertices: [CGPoint] = []
        path.forEach { element in
            switch element {
            case .move(let point), .line(let point): vertices.append(point)
            default: break
            }
        }
        XCTAssertEqual(vertices.count, 12)
        guard vertices.count >= 2 else { return }
        XCTAssertEqual(vertices[0].x, 50, accuracy: 0.001)
        XCTAssertEqual(vertices[0].y, 0, accuracy: 0.001)
        XCTAssertLessThan(vertices[1].x, vertices[0].x)
        XCTAssertGreaterThan(vertices[1].y, vertices[0].y)
    }
}

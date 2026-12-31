import XCTest
@testable import Hearth

@MainActor
final class HomeKitTileWaitTests: XCTestCase {
    func testAccessProblemsAreImmediate() {
        for status in [HomeKitCameras.Access.restricted, .denied] {
            XCTAssertEqual(HomeKitTileWait.device(enabled: true, access: status, loaded: false), .immediate)
        }
        XCTAssertEqual(HomeKitTileWait.device(enabled: false, access: .off, loaded: false), .immediate)
        for reason in [HomeKitCameras.Missing.off, .denied, .restricted] {
            XCTAssertEqual(HomeKitTileWait.camera(reason), .immediate)
        }
    }
    func testDiscoveryIsBounded() {
        XCTAssertEqual(HomeKitTileWait.device(enabled: true, access: .allowed, loaded: false), .discovery)
        XCTAssertEqual(HomeKitTileWait.camera(.looking), .discovery)
        XCTAssertEqual(HomeKitTileWait.camera(.asking), .discovery)
        XCTAssertLessThanOrEqual(HomeKitTileWait.discovery.delay, .seconds(2))
    }
    func testMatchingSpansTheDashboardUpdateWindow() {
        XCTAssertEqual(HomeKitTileWait.device(enabled: true, access: .allowed, loaded: true), .matching)
        XCTAssertEqual(HomeKitTileWait.camera(.unmatched), .matching)
        XCTAssertGreaterThan(HomeKitTileWait.matching.delay, .milliseconds(100))
        XCTAssertLessThan(HomeKitTileWait.matching.delay, .milliseconds(400))
    }
}

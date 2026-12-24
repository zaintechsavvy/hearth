import XCTest
@testable import Hearth

/// A change the home logs moves Activity's version on, so a reader that loaded before it reads again and shows it.
@MainActor
final class ActivityChangesTests: XCTestCase {
    func testChangesMadeAfterTheFirstPageAreReadAgain() async throws {
        let store = HomeStore(backend: .demo(DemoHome()))
        let first = try await store.loadRecentActivity()
        let version = store.activityVersion
        let fan = try XCTUnwrap(store.snapshot?.devices.first { $0.kind == "fan" && $0.isOn })

        try await store.send(fan, .power(false))
        try await store.send(fan, .power(true))

        XCTAssertNotEqual(store.activityVersion, version)
        let page = try await store.loadRecentActivity()
        let lines = page.entries.prefix(2).filter { $0.deviceId == fan.id }.map(\.what)
        XCTAssertEqual(lines, ["turned on", "turned off"])
        XCTAssertEqual(store.recentActivity, page.entries)
        XCTAssertNotEqual(page.entries, first.entries)
    }
}

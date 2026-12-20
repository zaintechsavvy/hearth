import XCTest
@testable import Hearth

final class WallSettingsTests: XCTestCase {
    private func decode(_ json: String) throws -> WallSettings { try JSONDecoder().decode(WallSettings.self, from: Data(json.utf8)) }

    func testFreshSettingsNeverDim() throws {
        let fresh = try decode(#"{"enabled":true}"#)
        XCTAssertFalse(fresh.dimAtNight)
        XCTAssertEqual(fresh.clockBrightness, 1)
        XCTAssertFalse(fresh.isNight(try XCTUnwrap(Calendar.current.date(bySettingHour: 2, minute: 0, second: 0, of: Date()))))
        XCTAssertEqual(fresh.restBrightness(night: false), 1)
    }

    func testSavedDimmingIsKept() throws {
        let saved = try decode(#"{"enabled":true,"dimAtNight":true,"clockBrightness":0.6,"dimLevel":0.4}"#)
        XCTAssertTrue(saved.dimAtNight)
        XCTAssertEqual(saved.clockBrightness, 0.6)
        XCTAssertEqual(saved.dimLevel, 0.4)
    }
}

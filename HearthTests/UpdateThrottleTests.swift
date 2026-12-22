import XCTest
@testable import Hearth

final class UpdateThrottleTests: XCTestCase {
    private let start = Date(timeIntervalSinceReferenceDate: 1000)

    func testALoneUpdateAppliesAtOnce() {
        var throttle = UpdateThrottle(interval: 0.1)
        XCTAssertEqual(throttle.request(at: start), .now)
        XCTAssertEqual(throttle.request(at: start.addingTimeInterval(0.5)), .now)
    }

    func testABurstCollapsesIntoOneAtTheEndOfTheInterval() {
        var throttle = UpdateThrottle(interval: 0.1)
        XCTAssertEqual(throttle.request(at: start), .now)
        guard case .after(let wait) = throttle.request(at: start.addingTimeInterval(0.03)) else { return XCTFail("expected a wait") }
        XCTAssertEqual(wait, 0.07, accuracy: 0.0001)
        for step in 4...9 { XCTAssertEqual(throttle.request(at: start.addingTimeInterval(Double(step) / 100)), .waiting) }
        throttle.fired(at: start.addingTimeInterval(0.1))
        guard case .after(let next) = throttle.request(at: start.addingTimeInterval(0.12)) else { return XCTFail("expected a wait") }
        XCTAssertEqual(next, 0.08, accuracy: 0.0001)
    }

    func testAQuietSpellAfterAFlushAppliesAtOnce() {
        var throttle = UpdateThrottle(interval: 0.1)
        _ = throttle.request(at: start)
        _ = throttle.request(at: start.addingTimeInterval(0.05))
        throttle.fired(at: start.addingTimeInterval(0.1))
        XCTAssertEqual(throttle.request(at: start.addingTimeInterval(0.3)), .now)
    }
}

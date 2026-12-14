import XCTest

/// Unlocking the demo home's front door from its tile: a full hold unlocks, letting go early does nothing, a tap shows
/// how, and with the household PIN a tap opens the PIN pad.
@MainActor
final class HoldToOpenUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
    }

    private func launch(_ arguments: String...) {
        app.launchArguments = ["-demo", "YES", "-hearth-wall", #""{\"enabled\":false}""#, "-page", "home", "-tile", ""] + arguments
        app.launch()
    }

    private func waitForLockedDoor() {
        XCTAssertTrue(lock.waitForExistence(timeout: 15))
        XCTAssertEqual(lock.label, "Front door, Locked")
    }

    private func tab(_ name: String) -> XCUIElement {
        app.tabBars.buttons[name].exists ? app.tabBars.buttons[name] : app.buttons[name].firstMatch
    }

    private var tile: XCUIElement { app.descendants(matching: .any).matching(identifier: "tile-front-lock").firstMatch }
    private var lock: XCUIElement { tile.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Front door'")).firstMatch }
    private var unlockButton: XCUICoordinate { tile.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 1)).withOffset(CGVector(dx: 0, dy: -40)) }

    private func snap(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func becomes(_ element: XCUIElement, _ format: String, timeout: TimeInterval = 4) -> Bool {
        XCTWaiter.wait(for: [expectation(for: NSPredicate(format: format), evaluatedWith: element)], timeout: timeout) == .completed
    }

    func testHoldingUnlockUnlocks() {
        launch()
        waitForLockedDoor()
        unlockButton.press(forDuration: 1.2)
        XCTAssertTrue(becomes(lock, "label BEGINSWITH 'Front door, Unlock'"))
        XCTAssertFalse(app.buttons["Done"].exists)
        snap("held-to-unlock")
    }

    func testLettingGoEarlyDoesNothing() {
        launch("-holdHint", "8")
        waitForLockedDoor()
        unlockButton.press(forDuration: 0.4)
        XCTAssertFalse(becomes(lock, "label != 'Front door, Locked'", timeout: 2))
        XCTAssertEqual(lock.value as? String ?? "", "")
        XCTAssertFalse(app.buttons["Done"].exists)
        XCTAssertFalse(app.alerts.firstMatch.exists)
    }

    func testTapShowsHowToUnlock() {
        launch("-holdHint", "8")
        waitForLockedDoor()
        unlockButton.tap()
        XCTAssertTrue(becomes(lock, "value == 'Hold to unlock'", timeout: 3))
        snap("tap-hint")
        XCTAssertTrue(becomes(lock, "value == ''", timeout: 15))
        XCTAssertEqual(lock.label, "Front door, Locked")
    }

    func testWithThePinATapOpensThePinPad() {
        launch()
        waitForLockedDoor()
        tab("Settings").tap()
        let security = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Doors & Alarm'")).firstMatch
        XCTAssertTrue(security.waitForExistence(timeout: 10))
        security.tap()
        let pin = app.buttons["Household PIN"].firstMatch
        XCTAssertTrue(pin.waitForExistence(timeout: 10))
        pin.tap()
        let first = app.secureTextFields["New PIN"]
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        first.tap()
        first.typeText("2468")
        app.secureTextFields["Confirm PIN"].tap()
        app.secureTextFields["Confirm PIN"].typeText("2468")
        app.buttons["Save"].tap()
        XCTAssertTrue(first.waitForNonExistence(timeout: 10))
        if app.buttons["BackButton"].exists { app.buttons["BackButton"].tap() }
        tab("Home").tap()
        waitForLockedDoor()
        unlockButton.tap()
        XCTAssertTrue(app.secureTextFields["Household PIN"].waitForExistence(timeout: 5))
        snap("pin-pad")
    }
}

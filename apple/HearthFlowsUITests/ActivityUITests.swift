import XCTest

/// The demo home's Activity: runs read as one line that opens to each step, and tapping a line mutes its device until
/// it is unmuted from the Muted list.
@MainActor
final class ActivityUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-demo", "YES", "-tab", "activity"]
        app.launch()
    }

    /// A line on the Activity page, whose detail reads "Room · by someone", rather than the dashboard tile's copy of it.
    private func line(_ prefix: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@ AND label CONTAINS ' · '", prefix)).firstMatch
    }

    private func snap(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testRunsReadAsOneLineAndOpen() {
        XCTAssertTrue(line("Garage door opened and closed twice").waitForExistence(timeout: 15))
        XCTAssertTrue(line("Front door unlocked and locked").exists)
        XCTAssertTrue(line("Living room was set from 20° to 22°").exists)
        XCTAssertTrue(line("Porch light turned on and off twice").exists)
        snap("activity-grouped")
        line("Garage door opened and closed twice").tap()
        XCTAssertTrue(app.buttons["Mute Garage door"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts.matching(NSPredicate(format: "label == 'opened'")).count, 2)
        snap("activity-expanded")
        app.buttons["Mute Garage door"].tap()
        XCTAssertTrue(app.buttons["Mute in Activity"].waitForExistence(timeout: 5))
    }

    func testMutingFromAnEntry() {
        let pendants = line("Pendants turned on")
        XCTAssertTrue(pendants.waitForExistence(timeout: 15))
        pendants.tap()
        let mute = app.buttons["Mute in Activity"]
        XCTAssertTrue(mute.waitForExistence(timeout: 5))
        snap("activity-mute-options")
        mute.tap()
        XCTAssertTrue(pendants.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Pendants muted"].waitForExistence(timeout: 5))

        let muted = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Muted: Pendants'")).firstMatch
        XCTAssertTrue(muted.waitForExistence(timeout: 5))
        muted.tap()
        let unmute = app.buttons["Unmute Pendants"]
        XCTAssertTrue(unmute.waitForExistence(timeout: 5))
        snap("activity-muted-list")
        unmute.tap()
        XCTAssertTrue(pendants.waitForExistence(timeout: 5))
        XCTAssertTrue(muted.waitForNonExistence(timeout: 5))
    }
}

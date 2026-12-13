import XCTest

/// Settings, Cameras, Apple Home in the demo home: the switch, HomeKit's own permission prompt, the cameras it finds,
/// the demo's sample Apple Home camera on a page, full screen, and in Add a tile, and a tile this device cannot see.
@MainActor
final class AppleHomeUITests: XCTestCase {
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    override func setUp() {
        continueAfterFailure = false
    }

    private func launch(_ arguments: String...) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "YES"] + arguments
        app.launch()
        return app
    }

    /// Starts from Settings, Cameras with the switch off and HomeKit never asked.
    private func settingsOff() -> XCUIApplication {
        let app = XCUIApplication()
        app.resetAuthorizationStatus(for: .homeKit)
        app.launchArguments = ["-demo", "YES", "-tab", "settings", "-settings", "cameras"]
        app.launch()
        if !app.switches["homeKitToggle"].waitForExistence(timeout: 20) {
            let tab = app.tabBars.buttons["Settings"].exists ? app.tabBars.buttons["Settings"] : app.buttons["Settings"].firstMatch
            tab.tap()
            let cameras = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Cameras'")).firstMatch
            if cameras.waitForExistence(timeout: 10) { cameras.tap() }
        }
        let toggle = toggle(app)
        XCTAssertTrue(toggle.waitForExistence(timeout: 30))
        if toggle.value as? String == "1" { flip(toggle) }
        XCTAssertTrue(toggle.label.contains("Show Apple Home cameras on this device"))
        XCTAssertLessThanOrEqual(toggle.frame.maxX, app.windows.firstMatch.frame.maxX)
        XCTAssertFalse(app.staticTexts["Garden"].exists)
        snap(app, "apple-home-off")
        return app
    }

    private func toggle(_ app: XCUIApplication) -> XCUIElement {
        let toggle = app.switches["homeKitToggle"]
        if toggle.waitForExistence(timeout: 30), !toggle.isHittable { app.swipeUp() }
        return toggle
    }

    /// Taps the switch itself, at the end of its row.
    private func flip(_ toggle: XCUIElement) {
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
    }

    /// Turns the switch on and allows Home access at HomeKit's own prompt. Denying is left out: the simulator's HomeKit
    /// keeps a denial after `resetAuthorizationStatus`, so the next run would never be asked again.
    private func allowHomeAccess(_ app: XCUIApplication) {
        flip(toggle(app))
        let alert = springboard.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 30))
        XCTAssertTrue(app.staticTexts["Waiting for your answer"].waitForExistence(timeout: 5))
        snap(app, "apple-home-asking")
        alert.buttons.element(boundBy: alert.buttons.count - 1).tap()
    }

    /// Lets springs and glass settle first, so the picture shows where things rest.
    private func snap(_ app: XCUIApplication, _ name: String) {
        sleep(2)
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testAllowingHomeAccessListsTheSampleCameraOnAPage() {
        let app = settingsOff()
        allowHomeAccess(app)
        XCTAssertTrue(app.staticTexts["Garden"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["Hearth can't see your homes"].exists)
        snap(app, "apple-home-list")

        app.terminate()
        let home = launch("-page", "cameras", "-tile", "")
        let garden = home.descendants(matching: .any).matching(identifier: "cameras-garden").firstMatch
        XCTAssertTrue(garden.waitForExistence(timeout: 30))
        XCTAssertTrue(garden.label.contains("Garden"))
        snap(home, "apple-home-tile")
        garden.tap()
        XCTAssertTrue(home.buttons["Close"].waitForExistence(timeout: 5))
        XCTAssertTrue(home.buttons["Save a snapshot"].exists)
        snap(home, "apple-home-full-screen")
        home.buttons["Close"].tap()

        home.terminate()
        let editing = launch("-page", "cameras", "-tile", "", "-edit", "YES")
        let add = editing.buttons["Add tile"]
        XCTAssertTrue(add.waitForExistence(timeout: 30))
        add.tap()
        let cameras = editing.buttons["kind-camera"]
        XCTAssertTrue(cameras.waitForExistence(timeout: 5))
        cameras.tap()
        let row = editing.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'add-homekit:sample-garden?name=Garden'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(row.label.contains("Apple Home"))
        snap(editing, "apple-home-add-tile")
    }

    func testTheDemoShowsTheSampleAppleHomeCameraWhileAppleHomeIsOff() {
        let app = settingsOff()
        app.terminate()
        let home = launch("-page", "cameras", "-tile", "")
        let garden = home.descendants(matching: .any).matching(identifier: "cameras-garden").firstMatch
        XCTAssertTrue(garden.waitForExistence(timeout: 30))
        XCTAssertTrue(garden.label.contains("Garden"))
        XCTAssertFalse(home.descendants(matching: .any).matching(identifier: "homeKitAway").firstMatch.exists)
        snap(home, "apple-home-off-sample")
    }
}

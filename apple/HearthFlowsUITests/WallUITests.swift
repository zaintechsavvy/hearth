import XCTest

/// Wall tablet mode in the demo home, upright and on its side: nothing runs under the corner menu or overlaps another tile.
@MainActor
final class WallUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
    }

    private func launch(_ orientation: UIDeviceOrientation, _ arguments: String...) -> XCUIApplication {
        XCUIDevice.shared.orientation = orientation
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "YES", "-hearth-wall", #""{\"enabled\":true}""#, "-wallNight", "NO"] + arguments
        app.launch()
        return app
    }

    func testDashboardKeepsClearOfTheCorner() {
        for orientation in [UIDeviceOrientation.portrait, .landscapeLeft] {
            let app = launch(orientation)
            let menu = app.buttons["Wall tablet options"]
            let header = app.descendants(matching: .any)["wallHeader"]
            let tiles = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'tile-'"))
            XCTAssertTrue(menu.waitForExistence(timeout: 15))
            XCTAssertTrue(header.waitForExistence(timeout: 10))
            XCTAssertTrue(tiles.firstMatch.waitForExistence(timeout: 10))

            let window = app.windows.firstMatch.frame
            XCTAssertTrue(window.contains(menu.frame))
            XCTAssertFalse(menu.frame.intersects(header.frame), "The corner menu overlaps the greeting in \(orientation.rawValue)")
            XCTAssertFalse(app.buttons["All"].exists, "The room bar shows on the wall; rooms live in the corner menu")

            let frames = tiles.allElementsBoundByIndex.map(\.frame).filter { $0.intersects(window) }
            XCTAssertGreaterThan(frames.count, 3)
            for (index, frame) in frames.enumerated() {
                XCTAssertGreaterThanOrEqual(frame.minY, header.frame.maxY, "A tile rides up under the greeting")
                XCTAssertFalse(frame.intersects(menu.frame), "A tile runs under the corner menu")
                XCTAssertGreaterThanOrEqual(frame.minX, window.minX + 16)
                XCTAssertLessThanOrEqual(frame.maxX, window.maxX - 16)
                for other in frames[(index + 1)...] {
                    let overlap = frame.intersection(other)
                    XCTAssertTrue(overlap.width < 1 || overlap.height < 1, "Tiles overlap at \(frame) and \(other)")
                }
            }
            app.terminate()
        }
    }

    func testSettingsOpenTheirPages() {
        for orientation in [UIDeviceOrientation.portrait, .landscapeLeft] {
            let app = launch(orientation, "-tab", "settings", "-settings", "wall")
            let toggle = app.switches["Use this screen as a wall tablet"]
            XCTAssertTrue(toggle.waitForExistence(timeout: 15))
            XCTAssertFalse(toggle.frame.intersects(app.buttons["Wall tablet options"].frame))

            app.buttons.matching(NSPredicate(format: "label == 'Clock' AND value == 'Digital'")).firstMatch.tap()
            XCTAssertTrue(app.staticTexts["Face"].waitForExistence(timeout: 5))
            app.swipeUp()
            app.buttons.matching(NSPredicate(format: "label == 'Luxury'")).firstMatch.tap()
            XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label == 'Clock' AND value == 'Luxury'")).firstMatch.waitForExistence(timeout: 5))
            XCTAssertTrue(app.buttons["At night"].firstMatch.waitForExistence(timeout: 5))
            app.buttons["At night"].firstMatch.tap()
            XCTAssertTrue(app.switches["Red at night"].waitForExistence(timeout: 5))
            app.terminate()
        }
    }

    func testRestWakesAndMomentsClose() {
        let app = launch(.landscapeLeft, "-wallRest", "YES")
        let wake = app.buttons["Wake the screen"].firstMatch
        XCTAssertTrue(wake.waitForExistence(timeout: 15))
        wake.tap()
        XCTAssertTrue(app.descendants(matching: .any)["wallHeader"].waitForExistence(timeout: 5))
        XCTAssertTrue(wake.waitForNonExistence(timeout: 5))
        app.terminate()

        let moment = launch(.landscapeLeft, "-wallMoment", "garage")
        let caption = moment.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Garage door opened' AND NOT label CONTAINS 'opened and'")).firstMatch
        XCTAssertTrue(caption.waitForExistence(timeout: 15))
        moment.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(caption.waitForNonExistence(timeout: 5))
    }
}

import XCTest

/// A demo camera opened full screen from its tile or its sheet, and closed again with Close or a swipe down.
@MainActor
final class CameraUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    private func launch(_ arguments: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "YES", "-page", "cameras"] + arguments
        app.launch()
        return app
    }

    private func openFrontCamera(_ arguments: String...) -> XCUIApplication {
        let app = launch(["-tile", ""] + arguments)
        let tile = app.descendants(matching: .any).matching(identifier: "cameras-front").firstMatch
        XCTAssertTrue(tile.waitForExistence(timeout: 30))
        tile.tap()
        XCTAssertTrue(app.buttons["Close"].waitForExistence(timeout: 5))
        sleep(1)
        return app
    }

    func testCloseClosesTheFullScreenCameraWhereverItIsTapped() {
        for offset in [CGVector(dx: 0.5, dy: 0.5), CGVector(dx: 0.2, dy: 0.2), CGVector(dx: 0.8, dy: 0.8)] {
            let app = openFrontCamera()
            app.buttons["Close"].coordinate(withNormalizedOffset: offset).tap()
            XCTAssertTrue(app.buttons["Close"].waitForNonExistence(timeout: 5))
            app.terminate()
        }
    }

    func testCloseClosesTheFullScreenCameraOnAWallTablet() {
        let app = openFrontCamera("-hearth-wall", #""{\"enabled\":true}""#, "-wallNight", "NO")
        app.buttons["Close"].tap()
        XCTAssertTrue(app.buttons["Close"].waitForNonExistence(timeout: 5))
    }

    func testCloseClosesTheFullScreenCameraOpenedFromItsSheet() {
        let app = launch(["-tile", "cameras-front"])
        XCTAssertTrue(app.buttons["Full screen"].waitForExistence(timeout: 30))
        app.buttons["Full screen"].tap()
        XCTAssertTrue(app.buttons["Save a snapshot"].waitForExistence(timeout: 5))
        sleep(1)
        app.buttons.matching(identifier: "Close").element(boundBy: 0).tap()
        XCTAssertTrue(app.buttons["Save a snapshot"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Full screen"].exists)
    }

    func testSwipingDownClosesTheFullScreenCamera() {
        let app = openFrontCamera()
        let window = app.windows.firstMatch
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)).press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)))
        XCTAssertTrue(app.buttons["Close"].waitForNonExistence(timeout: 5))
    }
}

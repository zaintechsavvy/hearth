import XCTest

/// Drives the dashboard's editing in the demo home: holding to edit, moving, customizing, adding, leaving, and dimming.
@MainActor
final class EditingUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
    }

    /// The night page keeps its lights above the fold on a phone, where the home page's thermostat would need scrolling past.
    private func launch(page: String = "home") {
        app.launchArguments = ["-demo", "YES", "-hearth-wall", #""{\"enabled\":false}""#, "-page", page, "-tile", ""]
        app.launch()
        XCTAssertTrue(tile(page == "home" ? "tile-main-chandelier" : "tile-bedside").waitForExistence(timeout: 15))
    }

    private func edit(page: String = "home") {
        launch(page: page)
        tile(page == "home" ? "tile-side-light" : "tile-porch").press(forDuration: 1.0)
        XCTAssertTrue(done.waitForExistence(timeout: 3))
    }

    private func tile(_ id: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: id).firstMatch }
    private var done: XCUIElement { app.buttons["Done"] }

    private func light(_ id: String, named name: String) -> XCUIElement {
        tile(id).descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
    }

    private func snap(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testHoldEntersEditingWithoutSwitchingTheTile() {
        launch()
        let lamp = light("tile-main-chandelier", named: "Main chandelier")
        let before = lamp.label
        tile("tile-main-chandelier").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2)).press(forDuration: 1.0)
        XCTAssertTrue(done.waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["remove-tile-main-chandelier"].exists)
        XCTAssertEqual(light("tile-main-chandelier", named: "Main chandelier").label, before)
        snap("hold-to-edit")
    }

    /// Front door and garage door are the same size, so they trade places and the thermostat between them stays put. Frames
    /// are compared from the thermostat, as the grid moves down a row when editing begins.
    func testHoldThenDragReordersInOneTouch() {
        launch()
        let moving = tile("tile-front-lock"), target = tile("tile-garage"), thermostat = tile("tile-thermostat")
        let from = { (element: XCUIElement) in CGVector(dx: element.frame.midX - thermostat.frame.midX, dy: element.frame.midY - thermostat.frame.midY) }
        let start = from(moving), destination = from(target), width = thermostat.frame.width
        moving.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
            .press(forDuration: 0.8, thenDragTo: target.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)), withVelocity: .slow, thenHoldForDuration: 0.4)
        XCTAssertTrue(done.waitForExistence(timeout: 3))
        let near = { (a: CGVector, b: CGVector) in hypot(a.dx - b.dx, a.dy - b.dy) < 8 }
        let swapped = expectation(for: NSPredicate { _, _ in near(from(moving), destination) && near(from(target), start) }, evaluatedWith: nil)
        wait(for: [swapped], timeout: 4)
        XCTAssertEqual(thermostat.frame.width, width, accuracy: 2)
        snap("drag-to-reorder")
    }

    func testTapWhileEditingOpensSettings() {
        edit()
        tile("tile-bedroom-chandelier").tap()
        XCTAssertTrue(app.buttons["remove-tile"].waitForExistence(timeout: 3))
        snap("tile-settings")
        app.buttons["settings-done"].tap()
        XCTAssertTrue(done.waitForExistence(timeout: 3))
    }

    func testAddTile() {
        edit()
        let add = app.buttons["Add tile"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()
        XCTAssertTrue(app.buttons["kind-light"].waitForExistence(timeout: 3))
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 3))
        snap("add-tile")
        search.tap()
        search.typeText("Hallway")
        let row = app.buttons["add-demo:hall-motion"]
        XCTAssertTrue(row.waitForExistence(timeout: 3))
        snap("add-tile-search")
        row.tap()
        let added = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Hallway motion'")).firstMatch
        XCTAssertTrue(added.waitForExistence(timeout: 3))
        snap("tile-added")
    }

    func testIdentifyingMovesTheSwitchedLightToTheTop() {
        edit()
        let add = app.buttons["Add tile"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()
        let lights = app.buttons["kind-light"]
        XCTAssertTrue(lights.waitForExistence(timeout: 3))
        lights.tap()
        let identify = app.buttons["identify"]
        XCTAssertTrue(identify.waitForExistence(timeout: 3))
        identify.tap()
        XCTAssertTrue(tile("identify-hint").waitForExistence(timeout: 3))
        XCTAssertEqual(identify.label, "Stop Identifying")
        let identified = app.staticTexts["Identified"]
        XCTAssertTrue(identified.waitForExistence(timeout: 6))
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'add-'")).allElementsBoundByIndex.filter(\.isHittable)
        XCTAssertLessThan(identified.frame.minY, rows.map(\.frame.minY).min() ?? 0)
        snap("identified")
        identify.tap()
        XCTAssertTrue(app.buttons["Start Identifying"].waitForExistence(timeout: 3))
        XCTAssertFalse(tile("identify-hint").exists)
    }

    func testDoneAndEmptySpaceLeaveEditing() {
        edit()
        snap("editing")
        done.tap()
        XCTAssertTrue(app.buttons["Home options"].waitForExistence(timeout: 3))
        tile("tile-main-chandelier").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2)).press(forDuration: 1.0)
        XCTAssertTrue(done.waitForExistence(timeout: 3))
        app.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0)).withOffset(CGVector(dx: 6, dy: tile("tile-main-chandelier").frame.midY)).tap()
        XCTAssertTrue(app.buttons["Home options"].waitForExistence(timeout: 3))
    }

    func testDragSidewaysDimsALight() {
        launch(page: "night")
        let lamp = tile("tile-bedside")
        let before = light("tile-bedside", named: "Bedside lamp").label
        lamp.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo: lamp.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)), withVelocity: .default, thenHoldForDuration: 0.1)
        let changed = expectation(for: NSPredicate { _, _ in self.light("tile-bedside", named: "Bedside lamp").label != before }, evaluatedWith: nil)
        wait(for: [changed], timeout: 4)
        XCTAssertFalse(done.exists)
        snap("drag-to-dim")
    }

    func testSelectAndDelete() {
        edit()
        app.buttons["Select"].tap()
        tile("tile-tv").tap()
        tile("tile-side-light").tap()
        XCTAssertTrue(app.staticTexts["2 selected"].waitForExistence(timeout: 3))
        snap("select")
        app.buttons["Delete"].tap()
        XCTAssertTrue(app.buttons["Undo"].waitForExistence(timeout: 3))
        XCTAssertFalse(tile("tile-tv").exists)
    }

    func testCreateSceneFromSceneTileLinksIt() {
        edit(page: "night")
        tile("tile-scene:good-night").tap()
        let advanced = app.buttons["tile-advanced"]
        XCTAssertTrue(advanced.waitForExistence(timeout: 3))
        advanced.tap()
        let create = app.buttons["create-scene"]
        XCTAssertTrue(create.waitForExistence(timeout: 3))
        for _ in 0..<4 where !create.isHittable { app.swipeUp() }
        create.tap()
        let name = app.textFields["sceneName"]
        XCTAssertTrue(name.waitForExistence(timeout: 3))
        name.tap()
        name.typeText("Wind down")
        app.buttons["scene-add-devices"].tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 3))
        search.tap()
        search.typeText("Ceiling")
        let pick = app.buttons["scene-pick-demo:bedroom-fan"]
        XCTAssertTrue(pick.waitForExistence(timeout: 3))
        pick.tap()
        app.buttons[UIDevice.current.userInterfaceIdiom == .pad ? "Clear text" : "Close"].tap()
        for device in ["dining", "living-lamp", "thermostat"] {
            let row = app.buttons["scene-pick-demo:\(device)"]
            for _ in 0..<4 where !row.isHittable { app.swipeUp() }
            row.tap()
        }
        snap("scene-devices")
        app.buttons["scene-devices-done"].tap()
        let fan = app.buttons["scene-tile-demo:bedroom-fan"]
        XCTAssertTrue(fan.waitForExistence(timeout: 3))
        snap("scene-editor")
        fan.press(forDuration: 0.8)
        let off = app.segmentedControls["scene-power-demo:bedroom-fan"].buttons["Off"]
        XCTAssertTrue(off.waitForExistence(timeout: 3))
        off.tap()
        snap("scene-device")
        app.buttons["scene-device-done"].tap()
        XCTAssertEqual(fan.value as? String, "Off")
        app.buttons["saveScene"].tap()
        XCTAssertTrue(app.staticTexts["Wind down"].waitForExistence(timeout: 5))
        snap("scene-linked")
    }
}

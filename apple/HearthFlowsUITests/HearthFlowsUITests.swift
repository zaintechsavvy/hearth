import XCTest

/// The main paths through the app, run against the demo home so they need no server.
@MainActor
final class HearthFlowsUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    private func launch(_ arguments: String...) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = arguments
        app.launch()
        return app
    }

    private func tab(_ app: XCUIApplication, _ name: String) -> XCUIElement {
        app.tabBars.buttons[name].exists ? app.tabBars.buttons[name] : app.buttons[name].firstMatch
    }

    func testSignInToTheDemo() {
        let app = launch("-demo", "NO")
        let demo = app.buttons["tryDemo"]
        XCTAssertTrue(demo.waitForExistence(timeout: 10))
        XCTAssertTrue(app.textFields["Email"].exists)
        XCTAssertTrue(app.secureTextFields["Password"].exists)
        demo.tap()
        XCTAssertTrue(tab(app, "Activity").waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Front door"].waitForExistence(timeout: 10))
    }

    func testSwitchingTabs() {
        let app = launch("-demo", "YES")
        XCTAssertTrue(tab(app, "Automations").waitForExistence(timeout: 10))
        tab(app, "Automations").tap()
        XCTAssertTrue(app.buttons["newAutomation"].waitForExistence(timeout: 5))
        tab(app, "Activity").tap()
        XCTAssertFalse(app.buttons["newAutomation"].isHittable)
        tab(app, "Settings").tap()
        XCTAssertTrue(app.staticTexts["Connections"].firstMatch.waitForExistence(timeout: 5))
        tab(app, "Home").tap()
        XCTAssertTrue(app.buttons["Front door"].waitForExistence(timeout: 5))
    }

    func testSearchRunsAndOpens() {
        let app = launch("-demo", "YES")
        XCTAssertTrue(tab(app, "Search").waitForExistence(timeout: 10))
        tab(app, "Search").tap()
        let field = app.textFields["searchField"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("kitchen")
        let open = app.buttons["Open Kitchen"]
        XCTAssertTrue(open.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Ask Hearth \u{201C}kitchen\u{201D}"].exists)
        XCTAssertTrue(app.buttons.containing(NSPredicate(format: "label BEGINSWITH 'Turn off Pendants'")).firstMatch.exists)
        open.tap()
        XCTAssertTrue(app.buttons["Pendants"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Garage door"].exists)
    }

    func testCreatingAnAutomation() {
        let app = launch("-demo", "YES")
        XCTAssertTrue(tab(app, "Automations").waitForExistence(timeout: 10))
        tab(app, "Automations").tap()
        let new = app.buttons["newAutomation"]
        XCTAssertTrue(new.waitForExistence(timeout: 10))
        new.tap()
        let name = app.textFields["automationName"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 20) + "Kettle reminder")
        XCTAssertTrue(app.buttons["Starts: At"].exists)
        XCTAssertTrue(app.buttons["Days: every day"].exists)
        app.buttons["saveAutomation"].tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Kettle reminder")).firstMatch.waitForExistence(timeout: 5))
    }

    func testOpeningARoom() {
        let app = launch("-demo", "YES")
        let room = app.buttons["Kitchen"]
        XCTAssertTrue(room.waitForExistence(timeout: 10))
        room.tap()
        XCTAssertTrue(app.buttons["Pendants"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Garage door"].exists)
        app.buttons["All"].tap()
        XCTAssertTrue(app.buttons["Garage door"].waitForExistence(timeout: 5))
    }
}

import XCTest

/// Drives the dashboard's editing in the demo home: holding to edit, moving, customizing, adding, leaving, and dimming.
@MainActor
final class EditingUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
    }

    private func launch() {
        app.launchArguments = ["-demo", "YES", "-page", "home", "-tile", ""]
        app.launch()
        XCTAssertTrue(tile("tile-dining").waitForExistence(timeout: 15))
    }

    private func edit() {
        launch()
        tile("tile-porch").press(forDuration: 1.0)
        XCTAssertTrue(done.waitForExistence(timeout: 3))
    }

    /// Scrolls until the element sits clear of the bars, since a press at a coordinate never scrolls by itself.
    private func reveal(_ element: XCUIElement) {
        let visible = app.windows.firstMatch.frame.insetBy(dx: 0, dy: 140)
        for _ in 0..<6 where !visible.contains(element.frame) {
            element.frame.midY > visible.midY ? app.swipeUp(velocity: .slow) : app.swipeDown(velocity: .slow)
        }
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
        let lamp = light("tile-dining", named: "Dining chandelier")
        let before = lamp.label
        tile("tile-dining").press(forDuration: 1.0)
        XCTAssertTrue(done.waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["remove-tile-dining"].exists)
        XCTAssertEqual(light("tile-dining", named: "Dining chandelier").label, before)
        snap("hold-to-edit")
    }

    func testHoldThenDragReordersInOneTouch() {
        launch()
        let moving = tile("tile-dining"), target = tile("tile-bedside")
        reveal(target)
        let start = moving.frame, destination = target.frame
        let away = hypot(start.midX - destination.midX, start.midY - destination.midY)
        moving.press(forDuration: 0.8, thenDragTo: target, withVelocity: .slow, thenHoldForDuration: 0.4)
        XCTAssertTrue(done.waitForExistence(timeout: 3))
        let moved = expectation(for: NSPredicate { _, _ in hypot(moving.frame.midX - destination.midX, moving.frame.midY - destination.midY) < away / 2 }, evaluatedWith: nil)
        wait(for: [moved], timeout: 4)
        snap("drag-to-reorder")
    }

    func testTapWhileEditingOpensSettings() {
        edit()
        tile("tile-kitchen-pendants").tap()
        XCTAssertTrue(app.buttons["remove-tile"].waitForExistence(timeout: 3))
        snap("tile-settings")
        app.buttons["Close"].firstMatch.tap()
        XCTAssertTrue(done.waitForExistence(timeout: 3))
    }

    func testAddTile() {
        edit()
        let add = app.buttons["Add tile"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()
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

    func testDoneAndEmptySpaceLeaveEditing() {
        edit()
        snap("editing")
        done.tap()
        XCTAssertTrue(app.buttons["Edit"].waitForExistence(timeout: 3))
        tile("tile-dining").press(forDuration: 1.0)
        XCTAssertTrue(done.waitForExistence(timeout: 3))
        app.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0)).withOffset(CGVector(dx: 6, dy: tile("tile-dining").frame.midY)).tap()
        XCTAssertTrue(app.buttons["Edit"].waitForExistence(timeout: 3))
    }

    func testHoldAndDragDimsALight() {
        launch()
        let lamp = tile("tile-living-lamp")
        reveal(lamp)
        let before = light("tile-living-lamp", named: "Floor lamp").label
        lamp.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85))
            .press(forDuration: 0.3, thenDragTo: lamp.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.05)), withVelocity: .default, thenHoldForDuration: 0.1)
        let changed = expectation(for: NSPredicate { _, _ in self.light("tile-living-lamp", named: "Floor lamp").label != before }, evaluatedWith: nil)
        wait(for: [changed], timeout: 4)
        XCTAssertFalse(done.exists)
        snap("drag-to-dim")
    }
}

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
        if ProcessInfo.processInfo.environment["LANDSCAPE"] == "1" { XCUIDevice.shared.orientation = .landscapeLeft }
        app.launch()
        return app
    }

    private func tab(_ app: XCUIApplication, _ name: String) -> XCUIElement {
        app.tabBars.buttons[name].exists ? app.tabBars.buttons[name] : app.buttons[name].firstMatch
    }

    func testLateHomeDoesNotExposeCachedTiles() {
        let app = launch("-demo", "YES", "-slowHome", "5")
        let door = app.buttons["Front door"]
        XCTAssertTrue(tab(app, "Activity").waitForExistence(timeout: 4))
        XCTAssertFalse(door.exists)
        XCTAssertTrue(door.waitForExistence(timeout: 8))
    }

    func testWelcomeServerSignInAndTheDemo() {
        let app = launch("-demo", "NO")
        let connect = app.buttons["welcomeSignIn"]
        XCTAssertTrue(connect.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["tryDemo"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["welcomePrivacy"].firstMatch.isHittable)
        attach(app, "Welcome")
        connect.tap()
        let address = app.textFields["Hearth address"]
        XCTAssertTrue(address.waitForExistence(timeout: 5))
        XCTAssertFalse((address.value as? String ?? "").isEmpty)
        attach(app, "Your Hearth")
        app.buttons["Back"].tap()
        let demo = app.buttons["tryDemo"]
        XCTAssertTrue(demo.waitForExistence(timeout: 5))
        demo.tap()
        XCTAssertTrue(tab(app, "Activity").waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Front door"].waitForExistence(timeout: 10))
    }

    func testSignInAsksOnlyForEmailAndPassword() {
        let app = launch("-demo", "NO", "-welcome", "signin")
        XCTAssertTrue(app.textFields["Email"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.secureTextFields["Password"].exists)
        app.buttons["signInSwitch"].tap()
        XCTAssertTrue(app.staticTexts["Create your account"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.textFields["Name"].exists)
        attach(app, "Create an account")
    }

    func testFirstRunOpensEachStep() {
        let app = launch("-demo", "YES", "-welcome", "YES")
        XCTAssertTrue(app.staticTexts["Bring your home in"].waitForExistence(timeout: 10))
        attach(app, "Bring your home in")
        app.buttons["setupAppleHome"].tap()
        XCTAssertTrue(app.buttons["appleHomeContinue"].waitForExistence(timeout: 5))
        attach(app, "Apple Home primer")
        app.buttons["Back"].tap()
        let next = app.buttons["homeContinue"]
        XCTAssertTrue(next.waitForExistence(timeout: 5))
        next.tap()
        if app.buttons["wallContinue"].waitForExistence(timeout: 3) {
            attach(app, "Wall")
            app.buttons["wallContinue"].tap()
        }
        XCTAssertTrue(app.buttons["Front door"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["Bring your home in"].exists)
    }

    func testNameStepPreviewsTheGreeting() {
        let app = launch("-demo", "YES", "-welcome", "name")
        XCTAssertTrue(app.staticTexts["What should we call you?"].waitForExistence(timeout: 10))
        attach(app, "Name")
    }

    func testTemplateStepFillsTheDashboard() {
        let app = launch("-demo", "YES", "-welcome", "template")
        let minimal = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Minimal'")).firstMatch
        XCTAssertTrue(minimal.waitForExistence(timeout: 10))
        attach(app, "Templates")
        minimal.tap()
        app.buttons["templateUse"].tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "tile-front-lock").firstMatch.waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["Start from a template"].exists)
    }

    func testSwitchingTabs() {
        let app = launch("-demo", "YES")
        XCTAssertTrue(tab(app, "Settings").waitForExistence(timeout: 10))
        XCTAssertFalse(tab(app, "Automations").exists)
        tab(app, "Settings").tap()
        XCTAssertTrue(app.staticTexts["Connections"].firstMatch.waitForExistence(timeout: 5))
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Automations'")).firstMatch.tap()
        XCTAssertTrue(app.buttons["newAutomation"].waitForExistence(timeout: 5))
        tab(app, "Activity").tap()
        XCTAssertFalse(app.buttons["newAutomation"].isHittable)
        tab(app, "Home").tap()
        XCTAssertTrue(app.buttons["Front door"].waitForExistence(timeout: 5))
    }

    /// Waits for `-tab settings` to land, tapping the tab only if it never does: a tap as it lands would pop a
    /// `-settings` page back to the root.
    /// Opens a Settings page named by `-settings`, or from its row should the tab have landed on the root.
    private func openSection(_ app: XCUIApplication, _ title: String, showing marker: XCUIElement) {
        openSettings(app)
        if !marker.waitForExistence(timeout: 5) {
            let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
            for _ in 0..<4 where !(row.exists && row.isHittable) { app.swipeUp() }
            row.tap()
        }
        XCTAssertTrue(marker.waitForExistence(timeout: 5))
    }

    private func openSettings(_ app: XCUIApplication) {
        XCTAssertTrue(tab(app, "Settings").waitForExistence(timeout: 15))
        let home = app.buttons["Home options"]
        for _ in 0..<10 where home.exists && home.isHittable { usleep(500_000) }
        if home.exists && home.isHittable { tab(app, "Settings").tap() }
        sleep(1)
    }

    func testPublicLinksInSettings() {
        let app = launch("-demo", "YES", "-tab", "settings")
        openSettings(app)
        let privacy = app.descendants(matching: .any)["hearthPrivacy"].firstMatch
        for _ in 0..<6 where !(privacy.exists && privacy.isHittable) { app.swipeUp() }
        XCTAssertTrue(privacy.isHittable)
        XCTAssertTrue(app.descendants(matching: .any)["hearthSupport"].firstMatch.isHittable)
        attach(app, "Hearth support and privacy")
    }

    func testSettingsOpensASection() {
        let app = launch("-demo", "YES", "-tab", "settings")
        openSettings(app)
        let rooms = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Rooms'")).firstMatch
        XCTAssertTrue(rooms.waitForExistence(timeout: 15))
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Alex'")).firstMatch.exists)
        rooms.tap()
        XCTAssertTrue(app.buttons["Add Room"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Kitchen'")).firstMatch.exists)
    }

    func testSettingsDeepLinkAndConfirmation() {
        let app = launch("-demo", "YES", "-tab", "settings", "-settings", "account")
        openSettings(app)
        let leave = app.buttons["Leave Demo Home"]
        XCTAssertTrue(leave.waitForExistence(timeout: 15))
        leave.tap()
        let confirm = app.buttons["Leave"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72)).tap()
        XCTAssertTrue(confirm.waitForNonExistence(timeout: 5))
        XCTAssertTrue(leave.exists)
    }

    func testLeavingTheDemoFromAccountReturnsToTheWelcome() {
        leaveDemo(launch("-demo", "YES", "-tab", "settings"))
    }

    func testReturningToTheDemoStartsItAfresh() {
        let app = launch("-demo", "YES", "-tab", "settings")
        let sam = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Sam'")).firstMatch
        openSection(app, "Household", showing: sam)
        sam.tap()
        app.buttons["Remove from Home"].tap()
        app.buttons["Remove"].tap()
        XCTAssertTrue(sam.waitForNonExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        leaveDemo(app)
        let demo = app.buttons["tryDemo"]
        XCTAssertTrue(demo.waitForExistence(timeout: 5))
        demo.tap()
        tab(app, "Settings").tap()
        openSection(app, "Household", showing: sam)
        attach(app, "Household after returning")
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Connections'")).firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Sign in to connect your own home."].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Add Connection"].exists)
    }

    private func leaveDemo(_ app: XCUIApplication) {
        openSettings(app)
        XCTAssertTrue(app.staticTexts["Connections"].firstMatch.waitForExistence(timeout: 15))
        let account = app.buttons["accountRow"]
        for _ in 0..<5 where !(account.exists && account.isHittable) { app.swipeUp() }
        attach(app, "Settings account row")
        account.tap()
        let leave = app.buttons["Leave Demo Home"]
        XCTAssertTrue(leave.waitForExistence(timeout: 5))
        attach(app, "Account")
        leave.tap()
        app.buttons["Leave"].tap()
        XCTAssertTrue(app.buttons["tryDemo"].waitForExistence(timeout: 10))
    }

    func testAppearanceOpensOnItsBackgrounds() {
        let app = launch("-demo", "YES", "-tab", "settings", "-settings", "appearance")
        openSection(app, "Appearance", showing: app.buttons["Photo or Gradient"])
        XCTAssertTrue(app.staticTexts["Background"].exists)
        XCTAssertTrue(app.staticTexts["Accent"].exists)
        attach(app, "Appearance")
    }

    func testMutedLightLeavesTheHeaderCount() {
        let app = launch("-demo", "YES", "-tab", "settings", "-settings", "headerLights")
        let pendants = app.switches["count-demo:kitchen-pendants"]
        openSection(app, "Header Light Count", showing: pendants)
        XCTAssertTrue(app.buttons["identify"].exists)
        XCTAssertEqual(pendants.value as? String, "1")
        pendants.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        XCTAssertEqual(pendants.value as? String, "0")
        attach(app, "Header Light Count")
        tab(app, "Home").tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS '2 lights on'")).firstMatch.waitForExistence(timeout: 5))
        tab(app, "Settings").tap()
        app.buttons["Select None"].tap()
        tab(app, "Home").tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'All lights off'")).firstMatch.waitForExistence(timeout: 5))
        tab(app, "Settings").tap()
        app.buttons["Select All"].tap()
        tab(app, "Home").tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS '3 lights on'")).firstMatch.waitForExistence(timeout: 5))
    }

    /// Notifications are turned on in Settings first, then the demo doorbell rings shortly after launch, once the app is in
    /// the background. A freshly booted simulator can still deliver it quietly, with no banner, so it is then looked for in
    /// Notification Center.
    func testRingingTheDemoDoorbellPostsANotification() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let settings = launch("-demo", "YES", "-tab", "settings", "-settings", "alerts")
        let turnOn = settings.buttons["Turn On Notifications"]
        if turnOn.waitForExistence(timeout: 10) {
            turnOn.tap()
            let allow = springboard.buttons["Allow"]
            if allow.waitForExistence(timeout: 5) { allow.tap() }
            XCTAssertTrue(turnOn.waitForNonExistence(timeout: 5))
        }
        _ = launch("-demo", "YES", "-ring", "YES")
        XCUIDevice.shared.press(.home)
        let banner = springboard.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Someone is at the door'")).firstMatch
        let bannered = banner.waitForExistence(timeout: 20)
        if !bannered {
            springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.001)).press(forDuration: 0.1, thenDragTo: springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.7)))
        }
        XCTAssertTrue(banner.waitForExistence(timeout: 10))
        sleep(1)
        attachScreen("Doorbell notification")
        guard bannered, UIDevice.current.userInterfaceIdiom == .phone else { return }
        banner.press(forDuration: 1.5)
        XCTAssertTrue(springboard.buttons["View camera"].waitForExistence(timeout: 5))
        XCTAssertTrue(springboard.buttons["Dismiss"].exists)
        sleep(1)
        attachScreen("Doorbell notification expanded")
    }

    private func attachScreen(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testCustomColourPickerAlignsWithLastPreset() {
        let app = launch("-demo", "YES", "-page", "home", "-tile", "tile-night-lamp")
        let red = app.buttons["Red"].firstMatch
        let picker = app.buttons["light-custom-colour"].firstMatch
        XCTAssertTrue(red.waitForExistence(timeout: 10))
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        XCTAssertEqual(picker.frame.midX, red.frame.midX, accuracy: 1)
        XCTAssertEqual(picker.frame.width, red.frame.width * 40 / 44, accuracy: 1)
    }

    func testAskHearthFromHome() {
        let app = launch("-demo", "YES", "-demoAsk", "YES")
        XCTAssertTrue(app.buttons["Front door"].waitForExistence(timeout: 10))
        let ask = tab(app, "Ask Hearth")
        XCTAssertTrue(ask.exists)
        XCTAssertFalse(tab(app, "Search").exists)
        ask.tap()
        let field = app.textFields["Ask Hearth"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("Turn off the downstairs lights\n")
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label ENDSWITH '· Off'")).firstMatch.waitForExistence(timeout: 20))
    }

    func testAskHearthRemembersTheDevice() {
        let app = launch("-demo", "YES", "-demoAsk", "YES")
        XCTAssertTrue(app.buttons["Front door"].waitForExistence(timeout: 10))
        tab(app, "Ask Hearth").tap()
        let field = app.textFields["Ask Hearth"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("Turn on the ceiling fan\n")
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH 'Standing fan · '")).firstMatch.waitForExistence(timeout: 20))
        field.tap()
        field.typeText("Turn it off\n")
        XCTAssertTrue(app.staticTexts["Standing fan · Off"].waitForExistence(timeout: 20))
        field.tap()
        field.typeText("Turn it back on\n")
        XCTAssertFalse(app.staticTexts["Which device?"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH 'Standing fan · ' AND NOT label ENDSWITH 'Off'")).firstMatch.waitForExistence(timeout: 20))
    }

    func testAskHearthActsOnAFollowUpAfterSmallTalk() {
        let app = launch("-demo", "YES", "-demoAsk", "YES")
        XCTAssertTrue(app.buttons["Front door"].waitForExistence(timeout: 10))
        tab(app, "Ask Hearth").tap()
        let field = app.textFields["Ask Hearth"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        let off = app.staticTexts.matching(NSPredicate(format: "label == 'Standing fan · Off'"))
        let on = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Standing fan · ' AND NOT label ENDSWITH 'Off'"))
        let ask = { (question: String) in
            field.tap()
            field.typeText(question + "\n")
        }
        let wait = { (query: XCUIElementQuery, count: Int) in
            let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "count == \(count)"), object: query)
            XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 20), .completed)
        }
        ask("Turn off the ceiling fan")
        wait(off, 1)
        ask("Turn it back on")
        wait(on, 1)
        ask("Actually never mind, I'm getting cold")
        XCTAssertTrue(app.staticTexts["Want me to turn off the standing fan?"].waitForExistence(timeout: 20))
        ask("Turn it off, actually")
        wait(off, 2)
        ask("Is the ceiling fan on?")
        XCTAssertTrue(app.staticTexts["No, the standing fan is off."].waitForExistence(timeout: 20))
        ask("It's not. Now turn it on.")
        wait(on, 2)
    }

    func testAskHearthPausesTheMusicAndAsksWhichLamp() {
        let app = launch("-demo", "YES", "-demoAsk", "YES")
        XCTAssertTrue(app.buttons["Front door"].waitForExistence(timeout: 10))
        tab(app, "Ask Hearth").tap()
        let field = app.textFields["Ask Hearth"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("Pause the music\n")
        XCTAssertTrue(app.staticTexts["Music · Paused"].waitForExistence(timeout: 20))
        field.tap()
        field.typeText("Turn off the lamp\n")
        XCTAssertTrue(app.staticTexts["Which one, Floor lamp, Bedside lamp or Night lamp?"].waitForExistence(timeout: 20))
        field.tap()
        field.typeText("The floor one\n")
        XCTAssertTrue(app.staticTexts["Floor lamp · Off"].waitForExistence(timeout: 20))
    }

    func testCreatingAnAutomation() {
        let app = launch("-demo", "YES", "-tab", "automations")
        let new = app.buttons["newAutomation"]
        XCTAssertTrue(new.waitForExistence(timeout: 15))
        new.tap()
        let time = app.buttons["start-time"]
        XCTAssertTrue(time.waitForExistence(timeout: 5))
        attach(app, "What starts it")
        time.tap()
        let weekdays = app.buttons["Weekdays"]
        let days = app.buttons["automationDays"]
        XCTAssertTrue(days.waitForExistence(timeout: 3))
        days.tap()
        if !weekdays.waitForExistence(timeout: 3) { days.tap() }
        XCTAssertTrue(weekdays.waitForExistence(timeout: 3))
        weekdays.tap()
        app.navigationBars["Repeat"].buttons.firstMatch.tap()
        XCTAssertTrue(text(app, "On weekdays").waitForExistence(timeout: 3))
        app.buttons["addCondition"].tap()
        let dark = app.buttons["After dark"]
        XCTAssertTrue(dark.waitForExistence(timeout: 3))
        dark.tap()
        XCTAssertTrue(app.buttons["Remove"].waitForExistence(timeout: 3))
        attach(app, "Time of day with a condition")
        app.buttons["automationNext"].tap()
        let alert = app.buttons["first-notify"]
        XCTAssertTrue(alert.waitForExistence(timeout: 3))
        alert.tap()
        let title = app.textFields["Title"]
        XCTAssertTrue(title.waitForExistence(timeout: 3))
        title.tap()
        title.typeText("Kettle")
        app.buttons["stepDone"].tap()
        app.buttons["automationNext"].tap()
        let name = app.textFields["automationName"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        XCTAssertTrue(text(app, "At 7:00").exists)
        XCTAssertTrue(text(app, "Only after dark").exists)
        name.tap()
        name.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 30) + "Kettle reminder")
        attach(app, "Summary")
        app.buttons["saveAutomation"].tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Kettle reminder")).firstMatch.waitForExistence(timeout: 5))
    }

    /// A room gathers its devices' tiles from every page: Kitchen's back door sensor is on Climate, not Home.
    func testOpeningARoom() {
        let app = launch("-demo", "YES", "-page", "home", "-tile", "")
        let room = app.buttons["place-room-Kitchen"]
        XCTAssertTrue(room.waitForExistence(timeout: 10))
        room.tap()
        XCTAssertTrue(app.buttons["Pendants"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["tile-back-door"].exists)
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Garage door'")).firstMatch.exists)
        app.buttons["place-page-home"].tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Garage door'")).firstMatch.waitForExistence(timeout: 5))
    }

    func testWakingASleepingGoogleSpeaker() {
        let app = launch("-demo", "YES", "-page", "home", "-tile", "", "-player", "tile-music", "-playerPanel", "speakers")
        let mini = app.buttons["speaker:Bedroom mini"]
        XCTAssertTrue(mini.waitForExistence(timeout: 10))
        XCTAssertTrue(text(app, "Waking Google speakers with Spotcast.").exists)
        mini.tap()
        XCTAssertTrue(text(app, "Waking Bedroom mini…").waitForExistence(timeout: 3))
        attach(app, "Waking")
        XCTAssertTrue(text(app, "Playing on Bedroom mini").waitForExistence(timeout: 8))
        attach(app, "Playing")
    }

    private func text(_ app: XCUIApplication, _ words: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch
    }

    private func device(_ app: XCUIApplication, _ label: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", label)).firstMatch
    }

    private func attach(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

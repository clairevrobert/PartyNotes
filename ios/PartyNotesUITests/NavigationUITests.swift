import XCTest

/// Waves 2 and 3: the three bottom tabs, logging gated behind Start the Night, the People tab
/// (named circle, Friends button), the Profile tab (Settings gear) and the Trophies section.
/// Run with PN_UI_ONLY="NavigationUITests" scripts/run_ui_tests.sh (isolated emulator).
final class NavigationUITests: XCTestCase {
    func testTabsGatingCircleNameAndTrophy() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestFreshUser"] + TestEmulator.portArguments
        app.launch()

        let me = TestAccount.unique("nav")
        TestAccount.signUp(app, email: me.email, displayName: "Nav", username: me.username)
        TestAccount.onboard(app)

        // Three tabs.
        for name in ["Home", "People", "Profile"] {
            XCTAssertTrue(app.tabBars.buttons[name].waitForExistence(timeout: 30), "\(name) tab")
        }

        // Home, no night: only Start the Night and PartyCircle; logging is not offered.
        XCTAssertTrue(app.buttons["startNightButton"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["partyLink"].exists)
        XCTAssertTrue(app.staticTexts["levelLabel"].exists, "the level stays prominent")
        XCTAssertFalse(app.buttons["logButton"].exists, "no logging before Start the Night")
        XCTAssertFalse(app.buttons["photoLogButton"].exists)
        XCTAssertFalse(app.buttons["endNightButton"].exists)

        // People, no circle: Friends top right, Create (with a name) and Join.
        TestAccount.tab(app, "People")
        XCTAssertTrue(app.buttons["friendsLink"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["joinPartyLink"].exists)
        let nameField = app.textFields["circleNameField"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 10))
        nameField.tap(); nameField.typeText("Fiesta")
        app.buttons["createPartyButton"].tap()
        let title = app.staticTexts["circleName"]
        XCTAssertTrue(title.waitForExistence(timeout: 20), "circle header")
        XCTAssertEqual(title.label, "Fiesta")
        XCTAssertTrue(app.buttons["inviteFriendLink"].exists, "Invite Friends at the top")

        // Home with a night: start it, logging appears, PartyCircle stays.
        TestAccount.tab(app, "Home")
        app.buttons["startNightButton"].tap()
        app.buttons["confirmStartNight"].tap()
        XCTAssertTrue(app.buttons["logButton"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["partyLink"].exists)
        XCTAssertFalse(app.buttons["startNightButton"].exists)

        // End the night with nothing logged: Untouched Liver shows on the Profile tab.
        app.buttons["endNightButton"].tap()
        app.sheets.buttons["End the night"].tap()
        TestAccount.tab(app, "Profile")
        XCTAssertTrue(app.buttons["settingsLink"].waitForExistence(timeout: 10), "Settings gear on Profile")
        XCTAssertTrue(app.otherElements["trophiesSection"].exists || app.staticTexts["Trophies"].exists)
        XCTAssertTrue(app.staticTexts["The Untouched Liver"].waitForExistence(timeout: 30), "the trophy is earned and shown")
    }
}

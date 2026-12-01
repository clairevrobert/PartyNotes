import XCTest

/// Sign-up, sign-in and sign-out steps shared by the UI tests (CONTRACTS section 5: email and
/// password only). Each run uses fresh random emails and usernames, so runs never collide.
enum TestAccount {
    static let password = "password1"

    static func unique(_ prefix: String) -> (email: String, username: String) {
        let n = Int.random(in: 10_000_000...99_999_999)
        return ("\(prefix)\(n)@example.test", "\(prefix)\(n)")   // username: 3 to 20 of a-z 0-9
    }

    private static func type(_ app: XCUIApplication, _ field: XCUIElement, _ text: String) {
        XCTAssertTrue(field.waitForExistence(timeout: 30), "field \(field)")
        field.tap()
        field.typeText(text)
    }

    /// From the sign-in screen: create an account. Ends on the next screen (username gate or onboarding).
    static func signUp(_ app: XCUIApplication, email: String, displayName: String, username: String) {
        let mode = app.segmentedControls["authMode"]
        XCTAssertTrue(mode.waitForExistence(timeout: 30))
        mode.buttons["Sign up"].tap()
        type(app, app.textFields["authEmail"], email)
        type(app, app.secureTextFields["authPassword"], password)
        type(app, app.textFields["authDisplayName"], displayName)
        type(app, app.textFields["authUsername"], username)
        app.buttons["authSubmit"].tap()
    }

    static func signIn(_ app: XCUIApplication, email: String) {
        let mode = app.segmentedControls["authMode"]
        XCTAssertTrue(mode.waitForExistence(timeout: 30))
        mode.buttons["Sign in"].tap()
        type(app, app.textFields["authEmail"], email)
        type(app, app.secureTextFields["authPassword"], password)
        app.buttons["authSubmit"].tap()
    }

    /// Onboarding: weight, then Continue.
    static func onboard(_ app: XCUIApplication, weight: String = "180") {
        let w = app.textFields["weightField"]
        XCTAssertTrue(w.waitForExistence(timeout: 30))
        w.tap(); w.typeText(weight)
        app.buttons["continueButton"].tap()
    }

    /// Selects a bottom tab: "Home", "People" or "Profile" (Wave 2).
    /// A tap right after the tab bar first appears can be dropped while the app is still loading its data,
    /// so tap, check the tab is selected, and tap again if not.
    static func tab(_ app: XCUIApplication, _ name: String) {
        let button = app.tabBars.buttons[name]
        XCTAssertTrue(button.waitForExistence(timeout: 30), "\(name) tab")
        for _ in 0..<5 {
            button.tap()
            let selected = NSPredicate(format: "isSelected == true")
            let done = XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: selected, object: button)], timeout: 3)
            if done == .completed { return }
        }
        XCTFail("\(name) tab never became selected")
    }

    /// People tab, then the top-right Friends button (Wave 3).
    static func openFriends(_ app: XCUIApplication) {
        tab(app, "People")
        let link = app.buttons["friendsLink"]
        XCTAssertTrue(link.waitForExistence(timeout: 10), "Friends link")
        link.tap()
    }

    /// From the Friends screen: the top-right Add Friends button opens the username search.
    static func openAddFriends(_ app: XCUIApplication) {
        let add = app.buttons["addFriendsButton"]
        XCTAssertTrue(add.waitForExistence(timeout: 10), "Add Friends button")
        add.tap()
    }

    /// Profile tab, then the Settings gear, then Sign out.
    static func signOut(_ app: XCUIApplication) {
        tab(app, "Profile")
        let gear = app.buttons["settingsLink"]
        XCTAssertTrue(gear.waitForExistence(timeout: 30))
        gear.tap()
        let out = app.buttons["signOutButton"]
        XCTAssertTrue(out.waitForExistence(timeout: 10))
        out.tap()
    }
}

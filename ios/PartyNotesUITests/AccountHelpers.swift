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

    /// Opens Friends from Home. The row is at the bottom of a lazy List, so scroll until it exists.
    static func openFriends(_ app: XCUIApplication) {
        let link = app.buttons["friendsLink"]
        var tries = 0
        while !link.exists && tries < 8 { app.swipeUp(); tries += 1 }
        XCTAssertTrue(link.waitForExistence(timeout: 10), "Friends link")
        link.tap()
    }

    /// Home, then Settings, then Sign out.
    static func signOut(_ app: XCUIApplication) {
        let gear = app.buttons["settingsLink"]
        XCTAssertTrue(gear.waitForExistence(timeout: 30))
        gear.tap()
        let out = app.buttons["signOutButton"]
        XCTAssertTrue(out.waitForExistence(timeout: 10))
        out.tap()
    }
}

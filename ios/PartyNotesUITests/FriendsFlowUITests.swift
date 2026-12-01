import XCTest

/// Stretch 1 flow on one simulator, three accounts: a taken username is refused and the person
/// must pick another; Ben finds Ann by exact username and sends a request; Ann accepts; both
/// are friends and Ann's profile opens. Run it with scripts/run_ui_tests.sh (isolated emulator,
/// firebase/firestore.rules).
final class FriendsFlowUITests: XCTestCase {
    func testUsernameUniquenessRequestAcceptAndProfile() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestFreshUser"] + TestEmulator.portArguments
        app.launch()

        // Ann signs up and finishes onboarding.
        let ann = TestAccount.unique("ann")
        TestAccount.signUp(app, email: ann.email, displayName: "Ann", username: ann.username)
        TestAccount.onboard(app, weight: "150")
        TestAccount.signOut(app)

        // A second person cannot take Ann's username: the account exists, so they land on the
        // pick-a-username screen with an error and cannot reach the app until they choose another.
        let dup = TestAccount.unique("dup")
        TestAccount.signUp(app, email: dup.email, displayName: "Dup", username: ann.username)
        let gate = app.textFields["gateUsername"]
        XCTAssertTrue(gate.waitForExistence(timeout: 30), "taken username sends the person to the gate")
        XCTAssertTrue(app.staticTexts["gateError"].waitForExistence(timeout: 10), "the taken-name message is shown")
        gate.tap(); gate.typeText(ann.username)               // still taken
        app.buttons["gateSubmit"].tap()
        XCTAssertTrue(app.staticTexts["gateError"].waitForExistence(timeout: 20), "still refused")
        // Clear the field (one delete per character; extra deletes on an empty field do nothing),
        // then type a brand-new free username.
        gate.tap()
        gate.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: ann.username.count + 2))
        gate.typeText(TestAccount.unique("free").username)
        app.buttons["gateSubmit"].tap()
        XCTAssertTrue(app.textFields["weightField"].waitForExistence(timeout: 30), "free username gets in")
        // Back out of this account.
        TestAccount.onboard(app)
        TestAccount.signOut(app)

        // Ben signs up, finds Ann by her exact username, and sends a request.
        let ben = TestAccount.unique("ben")
        TestAccount.signUp(app, email: ben.email, displayName: "Ben", username: ben.username)
        TestAccount.onboard(app)
        TestAccount.openFriends(app)
        TestAccount.openAddFriends(app)
        let search = app.textFields["friendSearchField"]
        XCTAssertTrue(search.waitForExistence(timeout: 20))
        search.tap(); search.typeText(ann.username)
        app.buttons["friendSearchButton"].tap()
        let add = app.buttons["addFriendButton"]
        XCTAssertTrue(add.waitForExistence(timeout: 20), "Ann is found by exact username")
        add.tap()
        XCTAssertTrue(app.staticTexts["friendsMessage"].waitForExistence(timeout: 15))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        TestAccount.signOut(app)

        // Ann signs back in and accepts.
        TestAccount.signIn(app, email: ann.email)
        XCTAssertTrue(app.tabBars.buttons["Profile"].waitForExistence(timeout: 30), "signed in")
        TestAccount.openFriends(app)
        let accept = app.buttons["acceptRequestButton"]
        XCTAssertTrue(accept.waitForExistence(timeout: 20), "Ann sees Ben's request")
        accept.tap()
        let benRow = app.staticTexts["@\(ben.username)"]
        XCTAssertTrue(benRow.waitForExistence(timeout: 20), "Ben is in Ann's friends list")
        benRow.tap()
        XCTAssertTrue(app.staticTexts["No nights shared yet"].waitForExistence(timeout: 20),
                      "a friend's profile opens (they have no finished night yet)")
    }
}

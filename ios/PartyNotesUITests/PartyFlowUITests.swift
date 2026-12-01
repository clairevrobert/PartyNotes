import XCTest

/// Phase 4 single-device flow: create a party, start a night shared with it, log a drink,
/// see it in the party, End the Night, and check in. Run it with scripts/run_party_ui_test.sh,
/// which starts an isolated emulator (Auth 9599, Firestore 8580) with firebase/firestore.rules.
/// The two-device case (Alice's drink on Bob's phone) is check C and the manual demo.
final class PartyFlowUITests: XCTestCase {
    func testCreatePartyShareNightLogDrinkEndAndCheckIn() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestFreshUser", "-displayName", "Alice",
                               "-emulatorAuthPort", "9599", "-emulatorFirestorePort", "8580"]
        app.launch()

        let me = TestAccount.unique("alice")
        TestAccount.signUp(app, email: me.email, displayName: "Alice", username: me.username)

        let weight = app.textFields["weightField"]
        XCTAssertTrue(weight.waitForExistence(timeout: 30))
        weight.tap(); weight.typeText("180")
        app.buttons["continueButton"].tap()

        // Create a party. The Home "PartyCircle" button switches to the People tab.
        let partyLink = app.buttons["partyLink"]
        XCTAssertTrue(partyLink.waitForExistence(timeout: 30))
        partyLink.tap()
        XCTAssertTrue(app.buttons["createPartyButton"].waitForExistence(timeout: 20))
        app.buttons["createPartyButton"].tap()
        let code = app.staticTexts["partyCode"]
        XCTAssertTrue(code.waitForExistence(timeout: 20), "party created")
        // The label is "Party code, XXXXXXXX" (title plus value): check the 8-character code at the end.
        let alphabet = Set("123456789ABCDEFGHJKLMNPQRSTUVWXYZ")
        let shownCode = String(code.label.suffix(8))
        XCTAssertEqual(shownCode.count, 8)
        XCTAssertTrue(Set(shownCode).isSubset(of: alphabet), shownCode)
        TestAccount.tab(app, "Home")

        // Start a night shared with the party (preselected), then log a standard drink.
        app.buttons["startNightButton"].tap()
        XCTAssertTrue(app.switches["shareToggle"].waitForExistence(timeout: 10), "party is offered")
        app.buttons["confirmStartNight"].tap()
        let log = app.buttons["logButton"]
        XCTAssertTrue(log.waitForExistence(timeout: 15))
        log.tap()
        app.buttons["logStandardButton"].tap()

        // The party shows Alice's drink and the group total (14 g, 1 drink), no BAC number.
        XCTAssertTrue(partyLink.waitForExistence(timeout: 15))
        partyLink.tap()
        let totals = app.staticTexts["groupTotals"]
        XCTAssertTrue(totals.waitForExistence(timeout: 20))
        let shown = NSPredicate(format: "label CONTAINS '14 g' AND label CONTAINS '1 drink'")
        wait(for: [expectation(for: shown, evaluatedWith: totals)], timeout: 20)
        // The member list shows a count; the drinks are one tap away (the member's drink history).
        app.buttons["member-Alice"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Standard drink"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Unsure"].exists, "unsure drinks carry a badge")
        app.navigationBars.buttons.element(boundBy: 0).tap()   // back to the member list (each tab keeps its own stack)
        TestAccount.tab(app, "Home")

        // End the night, then check in.
        app.buttons["endNightButton"].tap()
        app.sheets.buttons["End the night"].tap()   // the home button has the same title
        let checkIn = app.buttons["checkInButton"]
        XCTAssertTrue(checkIn.waitForExistence(timeout: 15))
        checkIn.tap()
        XCTAssertTrue(app.staticTexts["checkedInLabel"].waitForExistence(timeout: 15)
                      || app.staticTexts["Checked in: home safe"].waitForExistence(timeout: 5))

        // The only member's night has ended, so the circle has ended: People goes back to
        // Create/Join, with no party code and no Invite Friends (Claire, Dec 1).
        partyLink.tap()
        XCTAssertTrue(app.buttons["createPartyButton"].waitForExistence(timeout: 30))
        XCTAssertTrue(app.buttons["joinPartyLink"].exists)
        XCTAssertFalse(app.staticTexts["partyCode"].exists)
        XCTAssertFalse(app.buttons["inviteFriendLink"].exists)
    }
}

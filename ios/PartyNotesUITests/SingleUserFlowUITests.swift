import XCTest

/// Phase 2 smoke test against the local emulators (Auth 9099, Firestore 8080 by default).
/// The -uiTestFreshUser flag signs out first; each run signs up a new account, then onboards.
final class SingleUserFlowUITests: XCTestCase {
    func testOnboardLogDrinkAndLabelFalls() throws {
        let app = XCUIApplication()
        // The two port flags let scripts/run_ui_tests.sh use an isolated emulator; a plain Xcode run
        // without them still uses 9099 and 8080 as before.
        app.launchArguments = ["-uiTestFreshUser"] + TestEmulator.portArguments
        app.launch()

        // Sign-up (email and password), then onboarding.
        let me = TestAccount.unique("solo")
        TestAccount.signUp(app, email: me.email, displayName: "Solo", username: me.username)

        // Onboarding: Continue is disabled until the weight is a positive number.
        let weight = app.textFields["weightField"]
        XCTAssertTrue(weight.waitForExistence(timeout: 30))
        let cont = app.buttons["continueButton"]
        weight.tap(); weight.typeText("0")
        XCTAssertFalse(cont.isEnabled, "zero weight must be rejected")
        weight.typeText(XCUIKeyboardKey.delete.rawValue)
        weight.typeText("180")
        XCTAssertTrue(cont.isEnabled)
        cont.tap()

        // Home: start the night (logging is disabled before that), then log one standard drink.
        let startNight = app.buttons["startNightButton"]
        XCTAssertTrue(startNight.waitForExistence(timeout: 30))
        startNight.tap()
        app.buttons["confirmStartNight"].tap()
        let logButton = app.buttons["logButton"]
        XCTAssertTrue(logButton.waitForExistence(timeout: 30))
        logButton.tap()
        app.buttons["logStandardButton"].tap()

        let zero = app.staticTexts["timeToZero"]
        XCTAssertTrue(zero.waitForExistence(timeout: 15))
        let first = zero.label
        print("UITEST time-to-zero at log: \(first)")
        XCTAssertEqual(app.staticTexts["levelLabel"].label, "Buzzed")

        // No new input: the 30 s timer must make time-to-zero shrink (wait up to 100 s).
        let changed = expectation(for: NSPredicate(format: "label != %@", first),
                                  evaluatedWith: app.staticTexts["timeToZero"])
        wait(for: [changed], timeout: 100)
        print("UITEST time-to-zero later: \(app.staticTexts["timeToZero"].label)")
    }
}

/// Set by scripts/run_ui_tests.sh (PN_EMULATOR_AUTH_PORT and PN_EMULATOR_FIRESTORE_PORT).
enum TestEmulator {
    static var portArguments: [String] {
        let env = ProcessInfo.processInfo.environment
        guard let a = env["PN_EMULATOR_AUTH_PORT"], let f = env["PN_EMULATOR_FIRESTORE_PORT"] else { return [] }
        return ["-emulatorAuthPort", a, "-emulatorFirestorePort", f]
    }
}

import XCTest
import BACKit
@testable import NightKit

// Every expected value is transcribed from "Check E" in testdata/bac/expected_values.md
// (case id in each comment). None is computed by the code under test.

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)   // this is "L" in E1 to E4
private func at(_ seconds: TimeInterval) -> Date { t0.addingTimeInterval(seconds) }
private let hour: TimeInterval = 3600
private let bacTol = 0.0005

private final class TestClock: Clock {
    var now: Date
    init(_ now: Date) { self.now = now }
}

/// 180 lb male with one night that started and had its last activity at t0.
private func tracker(_ clock: TestClock, grams: Double = 14) throws -> NightTracker {
    let t = NightTracker(clock: clock, weightLbs: 180, sex: .male)
    try t.startNight()
    try t.logDrink(grams: grams)
    return t
}

final class CheckETests: XCTestCase {

    // E1
    func testE1_justUnderSixHours_notEnded() throws {
        let clock = TestClock(t0)
        let t = try tracker(clock)
        clock.now = at(6 * hour - 1)
        t.evaluateInactivity()
        XCTAssertFalse(t.isEnded)
        XCTAssertNil(t.night?.endedAt)
    }

    // E2
    func testE2_exactlySixHours_endedAtLastPlusSix() throws {
        let clock = TestClock(t0)
        let t = try tracker(clock)
        clock.now = at(6 * hour)
        t.evaluateInactivity()
        XCTAssertTrue(t.isEnded)
        XCTAssertEqual(t.night?.endReason, .inactivity)
        XCTAssertEqual(t.night?.endedAt, at(6 * hour))
    }

    // E3
    func testE3_openedLong_endedAtLastPlusSixNotNow() throws {
        let clock = TestClock(t0)
        let t = try tracker(clock)
        clock.now = at(10 * hour)
        t.evaluateInactivity()
        XCTAssertTrue(t.isEnded)
        XCTAssertEqual(t.night?.endReason, .inactivity)
        XCTAssertEqual(t.night?.endedAt, at(6 * hour))
    }

    // E4
    func testE4_newDrinkResetsTheClock() throws {
        let clock = TestClock(t0)
        let t = try tracker(clock)
        clock.now = at(5 * hour)
        try t.logDrink(grams: 14)                 // lastActivityAt becomes L + 5 h
        clock.now = at(10 * hour + 59 * 60 + 59)
        t.evaluateInactivity()
        XCTAssertFalse(t.isEnded)
        clock.now = at(11 * hour)
        t.evaluateInactivity()
        XCTAssertTrue(t.isEnded)
        XCTAssertEqual(t.night?.endedAt, at(11 * hour))
    }

    // E5: label falls with no new input. 112 g at t0, 180 lb male.
    func testE5_labelFallsWithNoNewInput() throws {
        let clock = TestClock(t0)
        let t = try tracker(clock, grams: 112)
        let rows: [(h: Double, bac: Double, label: BACLabel)] = [
            (0, 0.2017, .blackoutRisk),
            (6, 0.1117, .drunk),
            (9, 0.0667, .tipsy),
            (14, 0, .sober),
        ]
        var previous = Double.infinity
        for row in rows {
            clock.now = at(row.h * hour)
            t.evaluateInactivity()
            let e = try t.estimate()
            XCTAssertEqual(e.bac, row.bac, accuracy: bacTol, "BAC at +\(row.h) h")
            XCTAssertEqual(e.label, row.label, "label at +\(row.h) h")
            XCTAssertLessThanOrEqual(e.bac, previous, "level rose at +\(row.h) h")
            previous = e.bac
        }
    }

    // E6: an ended night still shows the real decaying BAC
    func testE6_endedNightStillShowsDecayingLevel() throws {
        let clock = TestClock(t0)
        let t = try tracker(clock, grams: 112)
        clock.now = at(6 * hour)
        t.evaluateInactivity()
        XCTAssertTrue(t.isEnded)
        let e = try t.estimate()
        XCTAssertEqual(e.bac, 0.1117, accuracy: bacTol)
        XCTAssertEqual(e.label, .drunk)
    }

    // E7: no active night, or ended night: drink is not added
    func testE7_noNight_drinkNotAdded() {
        let t = NightTracker(clock: TestClock(t0), weightLbs: 180, sex: .male)
        XCTAssertThrowsError(try t.logDrink(grams: 14)) {
            XCTAssertEqual($0 as? NightError, .noActiveNight)
        }
        XCTAssertTrue(t.drinks.isEmpty)
    }

    func testE7_endedNight_drinkNotAdded() throws {
        let clock = TestClock(t0)
        let t = try tracker(clock)
        clock.now = at(7 * hour)
        t.evaluateInactivity()
        XCTAssertThrowsError(try t.logDrink(grams: 14)) {
            XCTAssertEqual($0 as? NightError, .noActiveNight)
        }
        XCTAssertEqual(t.drinks.count, 1)
    }
}

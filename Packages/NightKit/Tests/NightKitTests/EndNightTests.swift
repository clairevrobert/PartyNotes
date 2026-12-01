import XCTest
import BACKit
@testable import NightKit

// Expected values come from CONTRACTS.md section 3: "End the night: the owner sets endedAt
// with endReason = button", "Activity means a drink, photo, post, or check-in", and a drink
// cannot be added to a night that has ended (same rule as check E, case E7).

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
private func at(_ s: TimeInterval) -> Date { t0.addingTimeInterval(s) }
private let hour: TimeInterval = 3600

private final class TestClock: Clock {
    var now: Date
    init(_ now: Date) { self.now = now }
}

private func tracker(_ clock: TestClock) throws -> NightTracker {
    let t = NightTracker(clock: clock, weightLbs: 180, sex: .male)
    try t.startNight()
    try t.logDrink(grams: 14)
    return t
}

final class EndNightTests: XCTestCase {
    func testEndNightSetsEndedAtNowWithReasonButton() throws {
        let clock = TestClock(t0)
        let t = try tracker(clock)
        clock.now = at(hour)
        try t.endNight()
        XCTAssertEqual(t.night?.endedAt, at(hour))
        XCTAssertEqual(t.night?.endReason, .button)
        XCTAssertTrue(t.isEnded)
        XCTAssertFalse(t.isActive)
    }

    func testNoDrinkAfterEndNight() throws {
        let clock = TestClock(t0)
        let t = try tracker(clock)
        try t.endNight()
        XCTAssertThrowsError(try t.logDrink(grams: 14)) { XCTAssertEqual($0 as? NightError, .noActiveNight) }
    }

    func testEndedNightKeepsDecaying() throws {
        let clock = TestClock(t0)
        let t = try tracker(clock)
        try t.endNight()
        clock.now = at(hour)
        // By hand: 14 g / (81,646.56 g x 0.68) x 100 = 0.0252; minus 0.015 for 1 h = 0.0102.
        XCTAssertEqual(try t.estimate().bac, 0.0102, accuracy: 0.0005)
    }

    func testEndNightWithNoNightThrows() {
        let t = NightTracker(clock: TestClock(t0), weightLbs: 180, sex: .male)
        XCTAssertThrowsError(try t.endNight()) { XCTAssertEqual($0 as? NightError, .noActiveNight) }
    }

    func testEndNightTwiceKeepsFirstEndTime() throws {
        let clock = TestClock(t0)
        let t = try tracker(clock)
        clock.now = at(hour)
        try t.endNight()
        clock.now = at(2 * hour)
        XCTAssertThrowsError(try t.endNight()) { XCTAssertEqual($0 as? NightError, .noActiveNight) }
        XCTAssertEqual(t.night?.endedAt, at(hour))
    }

    // Check-in is activity: it restarts the 6-hour clock (same idea as E4).
    func testRecordActivityResetsTheSixHourClock() throws {
        let clock = TestClock(t0)
        let t = try tracker(clock)
        clock.now = at(5 * hour)
        try t.recordActivity()
        XCTAssertEqual(t.night?.lastActivityAt, at(5 * hour))
        clock.now = at(10 * hour + 59 * 60)   // 5 h 59 min after the check-in
        t.evaluateInactivity()
        XCTAssertFalse(t.isEnded)
        clock.now = at(11 * hour)             // exactly 6 h after
        t.evaluateInactivity()
        XCTAssertTrue(t.isEnded)
        XCTAssertEqual(t.night?.endedAt, at(11 * hour))
    }

    func testRecordActivityOnEndedNightThrows() throws {
        let clock = TestClock(t0)
        let t = try tracker(clock)
        try t.endNight()
        XCTAssertThrowsError(try t.recordActivity()) { XCTAssertEqual($0 as? NightError, .noActiveNight) }
    }
}

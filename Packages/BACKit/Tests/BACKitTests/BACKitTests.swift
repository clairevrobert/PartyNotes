import XCTest
@testable import BACKit

// Every expected value below is transcribed from testdata/bac/expected_values.md
// (case id in each comment). None is computed by BACKit.

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
private func hours(_ h: Double) -> Date { t0.addingTimeInterval(h * 3600) }

private let bacTol = 0.0005      // A1 to A3, A5
private let exactTol = 0.000001  // A4, A6
private let hoursTol = 0.05      // hoursUntilZero A1 to A3

private func drinks(_ count: Int, at time: Date = t0) -> [DrinkEvent] {
    (0..<count).map { _ in DrinkEvent(time: time, grams: 14) }
}

final class CheckATests: XCTestCase {

    // A1
    func testA1_180lbMale_4drinks_2hLater() throws {
        let e = try BACKit.estimate(weightLbs: 180, sex: .male, drinks: drinks(4), now: hours(2))
        XCTAssertEqual(e.bac, 0.0709, accuracy: bacTol)
        XCTAssertEqual(e.label, .tipsy)
        XCTAssertEqual(e.hoursUntilZero, 4.72, accuracy: hoursTol)
    }

    // A2
    func testA2_125lbFemale_3drinks_2hLater() throws {
        let e = try BACKit.estimate(weightLbs: 125, sex: .female, drinks: drinks(3), now: hours(2))
        XCTAssertEqual(e.bac, 0.1047, accuracy: bacTol)
        XCTAssertEqual(e.label, .drunk)
        XCTAssertEqual(e.hoursUntilZero, 6.98, accuracy: hoursTol)
    }

    // A3: 8 pm and 11 pm
    private var a3Drinks: [DrinkEvent] {
        [DrinkEvent(time: t0, grams: 14), DrinkEvent(time: hours(3), grams: 14)]
    }

    func testA3_twoSpacedDrinks_rightAfterSecond() throws {
        let e = try BACKit.estimate(weightLbs: 180, sex: .male, drinks: a3Drinks, now: hours(3))
        XCTAssertEqual(e.bac, 0.0252, accuracy: bacTol)
        XCTAssertEqual(e.label, .buzzed)
        XCTAssertEqual(e.hoursUntilZero, 1.68, accuracy: hoursTol)
        // Wrong "total minus elapsed" method gives 0.0054 / sober; must not happen.
        XCTAssertGreaterThan(abs(e.bac - 0.0054), 0.0005)
    }

    func testA3_followUp_1hAfterSecond() throws {
        let e = try BACKit.estimate(weightLbs: 180, sex: .male, drinks: a3Drinks, now: hours(4))
        XCTAssertEqual(e.bac, 0.0102, accuracy: bacTol)
        XCTAssertEqual(e.label, .sober)
    }

    func testA3_followUp_2hAfterSecond() throws {
        let e = try BACKit.estimate(weightLbs: 180, sex: .male, drinks: a3Drinks, now: hours(5))
        XCTAssertEqual(e.bac, 0, accuracy: bacTol)
        XCTAssertEqual(e.label, .sober)
    }

    // A4: decay only from 0.200 (labels deliberately not asserted: edge rows)
    func testA4_decayTable() {
        let table: [(Double, Double)] = [
            (0, 0.200), (1, 0.185), (2, 0.170), (3, 0.155), (4, 0.140), (5, 0.125),
            (6, 0.110), (7, 0.095), (8, 0.080), (9, 0.065), (10, 0.050), (11, 0.035),
            (12, 0.020), (13, 0.005), (14, 0.000),
        ]
        for (h, expected) in table {
            XCTAssertEqual(BACKit.decayed(bac: 0.200, from: t0, to: hours(h)), expected,
                           accuracy: exactTol, "hours \(h)")
        }
    }

    func testA4_extraRows_floorAtZero() {
        XCTAssertEqual(BACKit.decayed(bac: 0.200, from: t0, to: hours(13.333)), 0, accuracy: 0.001)
        XCTAssertEqual(BACKit.decayed(bac: 0.200, from: t0, to: hours(20)), 0, accuracy: exactTol)
        XCTAssertGreaterThanOrEqual(BACKit.decayed(bac: 0.200, from: t0, to: hours(100)), 0)
    }

    // A5: A1's person and drinks at later times
    func testA5_fallingOverTime() throws {
        let rows: [(Double, Double, BACLabel)] = [
            (0, 0.1009, .drunk), (1, 0.0859, .drunk), (2, 0.0709, .tipsy), (3, 0.0559, .tipsy),
            (4, 0.0409, .buzzed), (5, 0.0259, .buzzed), (6, 0.0109, .sober), (7, 0, .sober),
        ]
        var previous = Double.infinity
        for (h, expected, label) in rows {
            let e = try BACKit.estimate(weightLbs: 180, sex: .male, drinks: drinks(4), now: hours(h))
            XCTAssertEqual(e.bac, expected, accuracy: bacTol, "+\(h) h")
            XCTAssertEqual(e.label, label, "+\(h) h")
            XCTAssertLessThanOrEqual(e.bac, previous, "level rose at +\(h) h")
            previous = e.bac
        }
    }

    // A6
    func testA6_snapshotDecay() {
        let a = BACKit.decayed(bac: 0.100, from: t0, to: hours(2))
        XCTAssertEqual(a, 0.070, accuracy: exactTol)
        XCTAssertEqual(BACKit.label(for: a), .tipsy)
        XCTAssertEqual(BACKit.decayed(bac: 0.030, from: t0, to: hours(3)), 0, accuracy: exactTol)
        XCTAssertEqual(BACKit.decayed(bac: 0.050, from: t0, to: hours(0)), 0.050, accuracy: exactTol)
    }

    // A7
    func testA7_grams() {
        XCTAssertEqual(BACKit.grams(sizeMl: 354.88, abvPercent: 5), 14.0, accuracy: 0.05)
        XCTAssertEqual(BACKit.grams(sizeMl: 147.87, abvPercent: 12), 14.0, accuracy: 0.05)
        XCTAssertEqual(BACKit.grams(sizeMl: 44.36, abvPercent: 40), 14.0, accuracy: 0.05)
        XCTAssertEqual(BACKit.grams(sizeMl: 354.88, abvPercent: 10), 28.0, accuracy: 0.05)
        XCTAssertEqual(BACKit.grams(sizeMl: 0, abvPercent: 5), 0, accuracy: 0.05)
        XCTAssertEqual(BACKit.grams(sizeMl: 0, abvPercent: 40), 0, accuracy: 0.05)
        XCTAssertEqual(BACKit.standardDrinkGrams, 14.0)
    }

    // A8
    func testA8_noDrinks() throws {
        let e = try BACKit.estimate(weightLbs: 180, sex: .male, drinks: [], now: hours(2))
        XCTAssertEqual(e.bac, 0)
        XCTAssertEqual(e.label, .sober)
        XCTAssertEqual(e.hoursUntilZero, 0)
    }

    func testA8_unorderedDrinksSameAsSorted() throws {
        let sorted = a3Drinks
        let shuffled = Array(sorted.reversed())
        let a = try BACKit.estimate(weightLbs: 180, sex: .male, drinks: sorted, now: hours(3))
        let b = try BACKit.estimate(weightLbs: 180, sex: .male, drinks: shuffled, now: hours(3))
        XCTAssertEqual(a.bac, b.bac, accuracy: 1e-12)
        XCTAssertEqual(a.label, b.label)
        XCTAssertEqual(a.hoursUntilZero, b.hoursUntilZero, accuracy: 1e-12)
        XCTAssertEqual(b.bac, 0.0252, accuracy: bacTol) // guards against both being wrong
    }

    func testA8_futureDrinkIgnored() throws {
        let withFuture = drinks(4) + [DrinkEvent(time: hours(5), grams: 14)]
        let e = try BACKit.estimate(weightLbs: 180, sex: .male, drinks: withFuture, now: hours(2))
        XCTAssertEqual(e.bac, 0.0709, accuracy: bacTol) // same as A1
    }

    func testA8_invalidWeightThrows() {
        for w in [0.0, -1, -180, Double.nan, Double.infinity, -Double.infinity] {
            XCTAssertThrowsError(
                try BACKit.estimate(weightLbs: w, sex: .male, drinks: drinks(1), now: hours(1)),
                "weight \(w)"
            ) { error in
                guard case BACError.invalidWeight = error else {
                    return XCTFail("wrong error \(error) for weight \(w)")
                }
            }
        }
    }

    func testA8_extremeWeightsWork() throws {
        for w in [90.0, 400.0] {
            let e = try BACKit.estimate(weightLbs: w, sex: .male, drinks: drinks(2), now: hours(1))
            XCTAssertGreaterThan(e.bac, 0, "weight \(w)")
            XCTAssertTrue(e.bac.isFinite)
        }
    }
}

final class CheckDTests: XCTestCase {
    func testLabelBoundaries() {
        let rows: [(Double, BACLabel)] = [
            (0, .sober), (0.0199, .sober), (0.02, .buzzed), (0.049, .buzzed), (0.0495, .buzzed),
            (0.05, .tipsy), (0.079, .tipsy), (0.0799, .tipsy), (0.08, .drunk), (0.149, .drunk),
            (0.15, .veryDrunk), (0.199, .veryDrunk), (0.20, .blackoutRisk), (0.299, .blackoutRisk),
            (0.30, .dangerous), (0.45, .dangerous),
        ]
        for (bac, expected) in rows {
            XCTAssertEqual(BACKit.label(for: bac), expected, "bac \(bac)")
        }
    }
}

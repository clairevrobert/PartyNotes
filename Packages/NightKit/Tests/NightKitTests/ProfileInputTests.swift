import XCTest
@testable import NightKit

// Rules from docs/CONTRACTS.md section 0: any positive number is accepted;
// only non-numbers, zero and negatives are rejected. No weight limits.
final class ProfileInputTests: XCTestCase {
    func testAcceptsAnyPositiveNumber() {
        XCTAssertEqual(ProfileInput.parseWeightLbs("180"), 180)
        XCTAssertEqual(ProfileInput.parseWeightLbs("90"), 90)
        XCTAssertEqual(ProfileInput.parseWeightLbs("400"), 400)
        XCTAssertEqual(ProfileInput.parseWeightLbs(" 125.5 "), 125.5)
        XCTAssertEqual(ProfileInput.parseWeightLbs("1"), 1)
        XCTAssertEqual(ProfileInput.parseWeightLbs("900"), 900)
    }

    func testRejectsZeroNegativeAndNonNumbers() {
        for bad in ["0", "0.0", "-5", "-0.1", "abc", "", "  ", "12abc", "nan", "inf", "-inf", "infinity"] {
            XCTAssertNil(ProfileInput.parseWeightLbs(bad), "should reject: \(bad)")
        }
    }
}

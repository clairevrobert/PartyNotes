import XCTest
@testable import NightKit

// Expected values are transcribed from testdata/trophies/expected_values.md ("Circle names") and
// docs/CONTRACTS.md "Stretch 1b" (name 1 to 40 characters, default "<creator>’s Party Circle").
final class CircleNameTests: XCTestCase {
    func testCustomNameIsUsed() { XCTAssertEqual(CircleNaming.resolve(custom: "Fiesta", creatorName: "Claire"), "Fiesta") }
    func testCustomNameIsTrimmed() { XCTAssertEqual(CircleNaming.resolve(custom: "  Fiesta  ", creatorName: "Claire"), "Fiesta") }
    func testBlankOrNilGetsTheDefault() {
        for custom in [nil, "", "   ", "\n"] as [String?] {
            XCTAssertEqual(CircleNaming.resolve(custom: custom, creatorName: "Claire"), "Claire’s Party Circle", "\(String(describing: custom))")
        }
    }
    func testLongNameIsCutToForty() {
        let long = String(repeating: "x", count: 45)
        XCTAssertEqual(CircleNaming.resolve(custom: long, creatorName: "Claire"), String(repeating: "x", count: 40))
    }
    func testCreateWritesTheName() {
        let w = CircleRules.create(code: "ABCD2345", creatorUid: "alice", displayName: "Alice", name: "Fiesta")
        XCTAssertEqual(w.first { $0.path == "circles/ABCD2345" }?.fields["name"], .string("Fiesta"))
    }
    func testCreateWithoutANameWritesTheDefault() {
        let w = CircleRules.create(code: "ABCD2345", creatorUid: "alice", displayName: "Alice")
        XCTAssertEqual(w.first { $0.path == "circles/ABCD2345" }?.fields["name"], .string("Alice’s Party Circle"))
    }
}

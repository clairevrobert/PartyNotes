import XCTest
@testable import AnalysisKit

final class AnalysisParserTests: XCTestCase {
    private func identified(_ data: Data, file: StaticString = #filePath, line: UInt = #line) -> IdentifiedDrink? {
        guard case .identified(let d) = AnalysisParser.parse(data) else {
            XCTFail("expected identified", file: file, line: line); return nil
        }
        return d
    }
    private func assertUnsure(_ data: Data, file: StaticString = #filePath, line: UInt = #line) {
        if case .identified = AnalysisParser.parse(data) { XCTFail("expected unsure", file: file, line: line) }
    }

    // MARK: valid responses

    func testValidResponseIsIdentifiedWithAllFields() {
        let d = identified(responseJSON())
        XCTAssertEqual(d?.brand, "Bud Light")
        XCTAssertEqual(d?.productName, "Bud Light")
        XCTAssertEqual(d?.drinkType, .beer)
        XCTAssertEqual(d?.sizeMl, 355)
        XCTAssertEqual(d?.abvPercent, 4.2)
        XCTAssertEqual(d?.containerType, .can)
        XCTAssertNil(d?.packCount)
        XCTAssertEqual(d?.confidence, .high)
        XCTAssertEqual(d?.sources, [AnalysisSource(field: "brand", kind: .visibleOnPackage, url: nil)])
    }

    func testNewAllowedValuesReadyToDrinkAndCartonAreAccepted() {
        let d = identified(responseJSON(["drinkType": "ready_to_drink", "containerType": "carton"]))
        XCTAssertEqual(d?.drinkType, .readyToDrink)
        XCTAssertEqual(d?.containerType, .carton)
    }

    func testPackCountIsKeptForPacks() {
        let d = identified(responseJSON(["containerType": "pack", "packCount": 6]))
        XCTAssertEqual(d?.containerType, .pack)
        XCTAssertEqual(d?.packCount, 6)
    }

    func testMissingOptionalKeysAreTolerated() {
        let d = identified(responseJSON(remove: ["brand", "productName", "packCount", "sources", "notes"]))
        XCTAssertNil(d?.brand)
        XCTAssertEqual(d?.sources, [])
    }

    func testUnknownExtraKeysAreIgnored() {
        XCTAssertNotNil(identified(responseJSON(["somethingNew": 1])))
    }

    func testIntegerAndDecimalAbvAreEqual() {
        let a = identified(responseJSON(["abvPercent": 5]))
        let b = identified(responseJSON(["abvPercent": 5.0]))
        XCTAssertEqual(a?.abvPercent, b?.abvPercent)
    }

    // MARK: range boundaries (contract: 1 <= sizeMl <= 2000, 0 <= abvPercent <= 95)

    func testSizeBoundaries() {
        XCTAssertNotNil(identified(responseJSON(["sizeMl": 1])))
        XCTAssertNotNil(identified(responseJSON(["sizeMl": 2000])))
        assertUnsure(responseJSON(["sizeMl": 0.99]))
        assertUnsure(responseJSON(["sizeMl": 0]))
        assertUnsure(responseJSON(["sizeMl": -355]))
        assertUnsure(responseJSON(["sizeMl": 2000.5]))
    }

    func testAbvBoundariesAndZeroIsAllowed() {
        XCTAssertEqual(identified(responseJSON(["abvPercent": 0]))?.abvPercent, 0)   // non-alcoholic
        XCTAssertNotNil(identified(responseJSON(["abvPercent": 95])))
        assertUnsure(responseJSON(["abvPercent": 95.1]))
        assertUnsure(responseJSON(["abvPercent": -0.1]))
        assertUnsure(responseJSON(["abvPercent": 120]))
    }

    func testOutOfRangeReasonsNameTheField() {
        XCTAssertEqual(AnalysisParser.parse(responseJSON(["sizeMl": 5000])), .unsure(.outOfRange("sizeMl")))
        XCTAssertEqual(AnalysisParser.parse(responseJSON(["abvPercent": 200])), .unsure(.outOfRange("abvPercent")))
    }

    // MARK: unsure and missing values

    func testStatusUnsureIsUnsureEvenWithGoodNumbers() {
        XCTAssertEqual(AnalysisParser.parse(responseJSON(["status": "unsure"])), .unsure(.statusUnsure))
    }

    func testNullSizeOrAbvIsUnsure() {
        assertUnsure(responseJSON(["sizeMl": nil]))
        assertUnsure(responseJSON(["abvPercent": nil]))
        assertUnsure(responseJSON(remove: ["sizeMl"]))
        assertUnsure(responseJSON(remove: ["abvPercent"]))
    }

    func testNullOrMissingContainerTypeIsUnsure() {   // contract table, last row
        assertUnsure(responseJSON(["containerType": nil]))
        assertUnsure(responseJSON(remove: ["containerType"]))
    }

    func testUnknownContainerTypeValueIsAllowedAsIs() {
        XCTAssertEqual(identified(responseJSON(["containerType": "unknown"]))?.containerType, .unknown)
    }

    // MARK: malformed input never crashes

    func testNotJSONIsUnsure() {
        for text in ["", "   ", "hello", "{", "{\"status\":", "```json\n{}\n```", "null", "[]", "42", "\"identified\""] {
            XCTAssertEqual(AnalysisParser.parse(Data(text.utf8)).isUnsure, true, "input: \(text)")
        }
    }

    func testInvalidUTF8IsUnsure() {
        XCTAssertEqual(AnalysisParser.parse(Data([0xFF, 0xFE, 0x00, 0x7B])).isUnsure, true)
    }

    func testEmptyObjectIsUnsure() {
        XCTAssertEqual(AnalysisParser.parse(Data("{}".utf8)).isUnsure, true)
    }

    func testWrongTypesAreUnsure() {
        assertUnsure(responseJSON(["sizeMl": "355"]))
        assertUnsure(responseJSON(["abvPercent": "4.2"]))
        assertUnsure(responseJSON(["sizeMl": true]))
        assertUnsure(responseJSON(["abvPercent": false]))
        assertUnsure(responseJSON(["sizeMl": [355]]))
        assertUnsure(responseJSON(["status": 1]))
        assertUnsure(responseJSON(["drinkType": 5]))
    }

    func testValuesOutsideTheAllowedListAreUnsure() {
        assertUnsure(responseJSON(["status": "maybe"]))
        assertUnsure(responseJSON(["drinkType": "kombucha"]))
        assertUnsure(responseJSON(["drinkType": nil]))
        assertUnsure(responseJSON(["containerType": "keg"]))
        assertUnsure(responseJSON(["confidence": "very high"]))
        assertUnsure(responseJSON(["confidence": nil]))
    }

    // MARK: partial detail that must not sink a good response

    func testBadPackCountBecomesNilNotUnsure() {
        for bad: Any in [-1, 0, 2.5, "six", 1000] {
            let d = identified(responseJSON(["containerType": "pack", "packCount": bad]))
            XCTAssertNil(d?.packCount, "packCount \(bad)")
        }
    }

    func testBadSourceEntriesAreDropped() {
        let sources: [Any] = [
            ["field": "brand", "kind": "visible_on_package", "url": NSNull()],
            ["field": "abvPercent", "kind": "rumor", "url": NSNull()],
            "not an object",
            ["kind": "estimate"],
        ]
        let d = identified(responseJSON(["sources": sources]))
        XCTAssertEqual(d?.sources.count, 1)
        XCTAssertEqual(d?.sources.first?.field, "brand")
    }

    func testSourcesThatIsNotAnArrayIsEmpty() {
        XCTAssertEqual(identified(responseJSON(["sources": "none"]))?.sources, [])
    }
}

extension AnalysisResult {
    var isUnsure: Bool { if case .unsure = self { return true } else { return false } }
}

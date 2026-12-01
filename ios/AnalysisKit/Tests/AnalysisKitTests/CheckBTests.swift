import XCTest
@testable import AnalysisKit

/// Scorer logic on small synthetic fixtures (not Claire's ground truth).
final class CheckBTests: XCTestCase {
    private func dir(_ files: [String: String]) throws -> URL {
        let d = FileManager.default.temporaryDirectory.appendingPathComponent("cb-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: d.appendingPathComponent("replay"), withIntermediateDirectories: true)
        for (n, c) in files { try c.write(to: d.appendingPathComponent("replay/\(n).json"), atomically: true, encoding: .utf8) }
        return d
    }
    private func resp(_ o: [String: Any?]) -> String {
        String(decoding: responseJSON(o), as: UTF8.self)
    }
    private func label(_ id: String, type: String = "beer", brand: String = "Bud Light", size: Double = 355,
                       abv: Double = 4.2, packaged: Bool = true) -> LabelRow {
        LabelRow(photoId: id, drinkType: type, brand: brand, sizeMl: size, abvPercent: abv, packaged: packaged, notes: "")
    }

    func testCSVParsesRowsAndRejectsBadHeaderOrRow() throws {
        let rows = try LabelsCSV.parse("photoId,drinkType,brand,sizeMl,abvPercent,packaged,notes\n01_a,beer,Bud Light,355,4.2,true,can\n09_b,wine,,148,12,false,glass, with comma\n")
        XCTAssertEqual(rows.count, 2)
        XCTAssertEqual(rows[1].brand, "")
        XCTAssertEqual(rows[1].notes, "glass, with comma")
        XCTAssertFalse(rows[1].packaged)
        XCTAssertThrowsError(try LabelsCSV.parse("a,b\n1,2"))
        XCTAssertThrowsError(try LabelsCSV.parse("photoId,drinkType,brand,sizeMl,abvPercent,packaged,notes\nx,beer,B,notnum,4,true,n"))
    }

    func testExactMatchIsNotAMiss_andFiveEqualsFivePointZero() throws {
        let d = try dir(["a": resp(["abvPercent": 5, "sizeMl": 355])])
        let s = CheckB.score(labels: [label("a", abv: 5.0)], replayDir: d)
        XCTAssertFalse(s[0].isMiss)
        XCTAssertEqual(s[0].gramsError ?? -1, 0, accuracy: 1e-9)
    }

    func testPackagedAbvMustBeExact() throws {
        let d = try dir(["a": resp(["abvPercent": 4.3])])
        let s = CheckB.score(labels: [label("a", abv: 4.2)], replayDir: d)
        XCTAssertTrue(s[0].isMiss)
        XCTAssertFalse(s[0].abvOK)
        XCTAssertGreaterThan(s[0].gramsError ?? 0, 0)
    }

    func testBrandIgnoresCaseAndPunctuation_butNotDifferentBrands() throws {
        let d = try dir(["a": resp(["brand": "BUD-LIGHT"]), "b": resp(["brand": "Miller"])])
        let s = CheckB.score(labels: [label("a"), label("b")], replayDir: d)
        XCTAssertFalse(s[0].isMiss)
        XCTAssertTrue(s[1].isMiss)
    }

    func testSizeToleranceIsOneMl() throws {
        let d = try dir(["a": resp(["sizeMl": 740]), "b": resp(["sizeMl": 750])])
        let s = CheckB.score(labels: [label("a", size: 739), label("b", size: 739)], replayDir: d)
        XCTAssertTrue(s[0].sizeOK)
        XCTAssertFalse(s[1].sizeOK)
    }

    func testUnlabeledIsMissOnlyWhenTypeIsWrong() throws {
        let d = try dir(["a": resp(["drinkType": "wine", "sizeMl": 250, "abvPercent": 14, "brand": "Whatever"]),
                         "b": resp(["drinkType": "beer"])])
        let labels = [label("a", type: "wine", brand: "", size: 148, abv: 12, packaged: false),
                      label("b", type: "wine", brand: "", size: 148, abv: 12, packaged: false)]
        let s = CheckB.score(labels: labels, replayDir: d)
        XCTAssertFalse(s[0].isMiss)                   // size and ABV differ, still reported only
        XCTAssertGreaterThan(s[0].gramsError ?? 0, 0)      // ...but the grams error is still shown
        XCTAssertTrue(s[1].isMiss)
    }

    func testUnsureResponseCountsAs14GramsAndIsAMiss() throws {
        let d = try dir(["a": resp(["status": "unsure", "sizeMl": nil, "abvPercent": nil])])
        let s = CheckB.score(labels: [label("a")], replayDir: d)
        XCTAssertTrue(s[0].isMiss)
        XCTAssertEqual(s[0].appLoggedGrams, 14.0)
        XCTAssertEqual(s[0].gramsError ?? -1, abs(14.0 - s[0].labelGrams), accuracy: 1e-9)
    }

    func testMissingReplayFileIsReportedNotInvented() throws {
        let s = CheckB.score(labels: [label("zzz")], replayDir: try dir([:]))
        XCTAssertFalse(s[0].responseFound)
        XCTAssertTrue(s[0].isMiss)
        XCTAssertNil(s[0].gramsError)
        XCTAssertTrue(CheckB.report(s).contains("NO REPLAY FILE"))
    }

    func testReportSeparatesPackagedFromUnlabeled() throws {
        let d = try dir(["a": resp([:]), "b": resp(["drinkType": "wine"])])
        let s = CheckB.score(labels: [label("a"), label("b", type: "wine", brand: "", size: 148, abv: 12, packaged: false)], replayDir: d)
        let r = CheckB.report(s)
        XCTAssertTrue(r.contains("## Packaged drinks: 1 of 1 match"))
        XCTAssertTrue(r.contains("## Unlabeled drinks"))
    }
}

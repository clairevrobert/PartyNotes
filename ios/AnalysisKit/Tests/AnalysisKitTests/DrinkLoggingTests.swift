import XCTest
@testable import AnalysisKit

/// Unsure-to-14 g rule, nothing logged before a required answer, grams from BACKit,
/// and user corrections. Expected grams: see Support.swift (A7).
final class DrinkLoggingTests: XCTestCase {
    // MARK: unsure -> one standard drink

    func testUnsureDraftIsOneStandardDrink() {
        let d = DrinkLogging.unsureDraft()
        XCTAssertEqual(d.grams, 14.0)
        XCTAssertEqual(d.gramsBasis, .standardDefault)
        XCTAssertEqual(d.flag, .unsure)
        XCTAssertNil(d.sizeMl)
        XCTAssertNil(d.abvPercent)
    }

    func testEveryUnsureReasonPlansTheStandardDrink() {
        let reasons: [UnsureReason] = [.malformedJSON, .notAnObject, .statusUnsure,
                                       .invalidField("drinkType"), .outOfRange("sizeMl")]
        for r in reasons {
            guard case .ready(let d) = DrinkLogging.plan(.unsure(r)) else { return XCTFail("\(r)") }
            XCTAssertEqual(d.grams, 14.0, "\(r)")
            XCTAssertEqual(d.gramsBasis, .standardDefault)
            XCTAssertEqual(d.flag, .unsure)
        }
    }

    func testGarbageResponseEndToEndLogsOneStandardDrink() {
        let result = AnalysisParser.parse(Data("not json at all".utf8))
        guard case .ready(let d) = DrinkLogging.plan(result) else { return XCTFail() }
        XCTAssertEqual(d.grams, 14.0)
        XCTAssertEqual(d.flag, .unsure)
    }

    // MARK: identified drinks

    func testPlainBeerLogsWholeContainerByDefault() {
        let beer = drink(size: 354.88, abv: 5)
        guard case .wholeByDefault(let same, let d) = DrinkLogging.plan(.identified(beer)) else { return XCTFail() }
        XCTAssertEqual(same, beer)
        XCTAssertEqual(d.grams, 14.0, accuracy: gramsTolerance)          // A7 row 1
        XCTAssertEqual(d.sizeMl ?? -1, 354.88, accuracy: 0.001)
        XCTAssertEqual(d.abvPercent, 5)
        XCTAssertEqual(d.gramsBasis, .ai)
        XCTAssertEqual(d.flag, .none)
    }

    func testStrongerBeerGramsMatchA7Row4() {
        let d = DrinkLogging.draft(drink(size: 354.88, abv: 10), answer: .wholeContainer)
        XCTAssertEqual(d?.grams ?? -1, 28.0, accuracy: gramsTolerance)
    }

    func testFlagFollowsConfidence() {
        XCTAssertEqual(DrinkLogging.draft(drink(confidence: .high), answer: .wholeContainer)?.flag, DrinkFlag.none)
        XCTAssertEqual(DrinkLogging.draft(drink(confidence: .medium), answer: .wholeContainer)?.flag, DrinkFlag.none)
        XCTAssertEqual(DrinkLogging.draft(drink(confidence: .low), answer: .wholeContainer)?.flag, .lowConfidence)
        XCTAssertEqual(DrinkLogging.draft(drink(confidence: .low), answer: .wholeContainer)?.gramsBasis, .ai)
    }

    func testNonAlcoholicDrinkLogsZeroGramsAsAI() {                      // A7 row 5; contract amended Dec 1
        let water = drink(type: .other, size: 237, abv: 0, container: .bottle)
        let d = DrinkLogging.draft(water, answer: .wholeContainer)
        XCTAssertEqual(d?.grams, 0)
        XCTAssertEqual(d?.gramsBasis, .ai)
        XCTAssertEqual(d?.flag, DrinkFlag.none)
    }

    func testDraftUsesNameAndTypeFromTheAnalysis() {
        let d = DrinkLogging.draft(drink(type: .readyToDrink, name: "Twisted Tea"), answer: .wholeContainer)
        XCTAssertEqual(d?.name, "Twisted Tea")
        XCTAssertEqual(d?.drinkType, "ready_to_drink")
    }

    // MARK: nothing is logged until a required question is answered

    func testPackAndMultiServePlansHaveNoDraftUntilAnswered() {
        let pack = drink(container: .pack, packCount: 6)
        guard case .needsAnswer(.packCount(prefill: 6), pack) = DrinkLogging.plan(.identified(pack)) else {
            return XCTFail("pack must need an answer")
        }
        let vodka = drink(type: .spirit, size: 750, abv: 40, container: .bottle)
        guard case .needsAnswer(.shotsOrGlasses(.shot), vodka) = DrinkLogging.plan(.identified(vodka)) else {
            return XCTFail("bottle must need an answer")
        }
    }

    func testDraftRefusesAnAnswerThatDoesNotMatchTheQuestion() {
        let pack = drink(container: .pack, packCount: 6)
        XCTAssertNil(DrinkLogging.draft(pack, answer: .wholeContainer))   // never log the whole pack silently
        let vodka = drink(type: .spirit, size: 750, abv: 40, container: .bottle)
        XCTAssertNil(DrinkLogging.draft(vodka, answer: .wholeContainer))
        XCTAssertNil(DrinkLogging.draft(vodka, answer: .servings(0)))
    }

    func testPackOfTwoDrinkedLogsVolumeDrunkAndGramsFromThatVolume() {
        let pack = drink(size: 354.88, abv: 5, container: .pack, packCount: 6)
        let d = DrinkLogging.draft(pack, answer: .containers(2))
        XCTAssertEqual(d?.sizeMl ?? 0, 709.76, accuracy: 0.001)            // logged sizeMl = volume drunk
        XCTAssertEqual(d?.grams ?? 0, 28.0, accuracy: gramsTolerance)      // two A7-row-1 beers
    }

    func testOneShotAndOneGlassGramsMatchA7() {
        let vodka = drink(type: .spirit, size: 750, abv: 40, container: .bottle)
        XCTAssertEqual(DrinkLogging.draft(vodka, answer: .servings(1))?.grams ?? 0, 14.0, accuracy: gramsTolerance)
        let wine = drink(type: .wine, size: 750, abv: 12, container: .bottle)
        XCTAssertEqual(DrinkLogging.draft(wine, answer: .servings(1))?.grams ?? 0, 14.0, accuracy: gramsTolerance)
        XCTAssertEqual(DrinkLogging.draft(vodka, answer: .customFlOz(1.5))?.grams ?? 0, 14.0, accuracy: gramsTolerance)
    }

    func testFortyOunceBeerIsAboutThreePointThreeStandardDrinks() {
        let d = DrinkLogging.draft(drink(size: 1182.9, abv: 5, container: .bottle), answer: .wholeContainer)
        XCTAssertEqual((d?.grams ?? 0) / 14.0, 3.3, accuracy: 0.05)        // contract: "about 3.3"
    }

    func testHalfOfACanHalvesTheGrams() {
        let d = DrinkLogging.draft(drink(size: 354.88, abv: 5), answer: .fractionOfContainer(0.5))
        XCTAssertEqual(d?.grams ?? 0, 7.0, accuracy: gramsTolerance)       // half of A7 row 1
    }

    // MARK: user correction (rule 4)

    func testCorrectingSizeAndAbvRecomputesGramsAndMarksUser() throws {
        var d = try XCTUnwrap(DrinkLogging.draft(drink(size: 355, abv: 4.2, confidence: .low), answer: .wholeContainer))
        XCTAssertEqual(d.flag, .lowConfidence)
        d = try XCTUnwrap(DrinkLogging.correct(d, name: "House beer", sizeMl: 354.88, abvPercent: 10))
        XCTAssertEqual(d.grams, 28.0, accuracy: gramsTolerance)            // A7 row 4
        XCTAssertEqual(d.gramsBasis, .user)
        XCTAssertEqual(d.flag, DrinkFlag.none)
        XCTAssertEqual(d.name, "House beer")
        XCTAssertEqual(d.sizeMl, 354.88)
        XCTAssertEqual(d.abvPercent, 10)
    }

    func testCorrectionFixesAnUnsureDrink() {
        let d = DrinkLogging.correct(DrinkLogging.unsureDraft(), name: "Shot", sizeMl: 44.36, abvPercent: 40)
        XCTAssertEqual(d?.grams ?? 0, 14.0, accuracy: gramsTolerance)      // A7 row 3
        XCTAssertEqual(d?.gramsBasis, .user)
        XCTAssertEqual(d?.flag, DrinkFlag.none)
    }

    func testCorrectionAllowsZeroAbvButNotBadValues() throws {
        let base = try XCTUnwrap(DrinkLogging.draft(drink(), answer: .wholeContainer))
        XCTAssertEqual(DrinkLogging.correct(base, name: "Water", sizeMl: 237, abvPercent: 0)?.grams, 0)
        XCTAssertNil(DrinkLogging.correct(base, name: "x", sizeMl: 0, abvPercent: 5))
        XCTAssertNil(DrinkLogging.correct(base, name: "x", sizeMl: -1, abvPercent: 5))
        XCTAssertNil(DrinkLogging.correct(base, name: "x", sizeMl: 355, abvPercent: -1))
        XCTAssertNil(DrinkLogging.correct(base, name: "x", sizeMl: 355, abvPercent: 96))
        XCTAssertNil(DrinkLogging.correct(base, name: "x", sizeMl: .nan, abvPercent: 5))
        XCTAssertNil(DrinkLogging.correct(base, name: "x", sizeMl: nil, abvPercent: 5))
        XCTAssertNil(DrinkLogging.correct(base, name: "x", sizeMl: 355, abvPercent: nil))
    }

    func testCorrectionAllowsVolumesAbovePlausibleLabelRange() {
        // a pack answer can exceed 2000 mL, and a later edit must not be blocked by the AI range
        let d = DrinkLogging.correct(DrinkLogging.unsureDraft(), name: "Case", sizeMl: 4258.56, abvPercent: 5)
        XCTAssertEqual(d?.grams ?? 0, 168.0, accuracy: gramsTolerance)      // twelve A7-row-1 beers
    }

    func testBlankNameFallsBackToPreviousName() throws {
        let base = try XCTUnwrap(DrinkLogging.draft(drink(name: "Corona"), answer: .wholeContainer))
        XCTAssertEqual(DrinkLogging.correct(base, name: "  ", sizeMl: 355, abvPercent: 4.6)?.name, "Corona")
    }
}

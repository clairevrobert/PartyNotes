import XCTest
@testable import AnalysisKit

/// Container and servings rules, CONTRACTS section 2 "Containers and servings".
final class ServingPlannerTests: XCTestCase {
    // MARK: which question is asked

    func testPackAlwaysAsksHowMany_prefilledFromPackCount() {
        let d = drink(container: .pack, packCount: 6)
        XCTAssertEqual(ServingPlanner.question(for: d), .packCount(prefill: 6))
    }

    func testPackWithoutCountAsksWithNoPrefill() {
        XCTAssertEqual(ServingPlanner.question(for: drink(container: .pack, packCount: nil)),
                       .packCount(prefill: nil))
    }

    func testPackRuleBeatsMultiServeRule() {
        let d = drink(type: .spirit, size: 750, abv: 40, container: .pack, packCount: 2)
        XCTAssertEqual(ServingPlanner.question(for: d), .packCount(prefill: 2))
    }

    func testSpiritAboveThresholdAsksShots() {
        let d = drink(type: .spirit, size: 750, abv: 40, container: .bottle)
        XCTAssertEqual(ServingPlanner.question(for: d), .shotsOrGlasses(.shot))
    }

    func testWineAboveThresholdAsksGlasses() {
        let d = drink(type: .wine, size: 750, abv: 12, container: .bottle)
        XCTAssertEqual(ServingPlanner.question(for: d), .shotsOrGlasses(.glass))
    }

    func testThresholdIsStrictlyAbove200() {
        XCTAssertEqual(ServingRules.multiServeMinMl, 200)   // pending Claire's confirmation
        XCTAssertEqual(ServingPlanner.question(for: drink(type: .spirit, size: 200, abv: 40, container: .bottle)),
                       .wholeContainer)
        XCTAssertEqual(ServingPlanner.question(for: drink(type: .spirit, size: 200.5, abv: 40, container: .bottle)),
                       .shotsOrGlasses(.shot))
    }

    func testSmallSpiritAndWineLogWholeContainer() {
        XCTAssertEqual(ServingPlanner.question(for: drink(type: .spirit, size: 50, abv: 33, container: .bottle)),
                       .wholeContainer)   // shooter bottle
        XCTAssertEqual(ServingPlanner.question(for: drink(type: .wine, size: 187, abv: 12, container: .bottle)),
                       .wholeContainer)   // split
    }

    func testEverythingElseLogsWholeContainerAtAnySize() {
        let beer40oz = drink(type: .beer, size: 1182.9, abv: 5, container: .bottle)
        XCTAssertEqual(ServingPlanner.question(for: beer40oz), .wholeContainer)
        for t in [DrinkType.beer, .seltzer, .readyToDrink, .cocktail, .other, .unknown] {
            XCTAssertEqual(ServingPlanner.question(for: drink(type: t, size: 710, abv: 5)), .wholeContainer, "\(t)")
        }
        XCTAssertEqual(ServingPlanner.question(for: drink(type: .readyToDrink, size: 500, abv: 11.1, container: .carton)),
                       .wholeContainer)
    }

    func testBigNonSpiritNonWineDoesNotAskShots() {
        // a 750 mL "cocktail" or "other" bottle is not covered by the spirit/wine rule
        XCTAssertEqual(ServingPlanner.question(for: drink(type: .cocktail, size: 750, abv: 15, container: .bottle)),
                       .wholeContainer)
    }

    // MARK: volume drunk

    func testPackVolumeIsCountTimesOneContainer() {
        let d = drink(size: 354.88, container: .pack, packCount: 6)
        XCTAssertEqual(ServingPlanner.volumeDrunkMl(for: d, answer: .containers(2)) ?? -1, 709.76, accuracy: 0.001)
        XCTAssertEqual(ServingPlanner.volumeDrunkMl(for: d, answer: .containers(6)) ?? -1, 2129.28, accuracy: 0.001)
    }

    func testPackRejectsAnswersThatWouldLogTheWholePackOrBadCounts() {
        let d = drink(size: 354.88, container: .pack, packCount: 6)
        XCTAssertNil(ServingPlanner.volumeDrunkMl(for: d, answer: .wholeContainer))
        XCTAssertNil(ServingPlanner.volumeDrunkMl(for: d, answer: .containers(0)))
        XCTAssertNil(ServingPlanner.volumeDrunkMl(for: d, answer: .containers(-1)))
        XCTAssertNil(ServingPlanner.volumeDrunkMl(for: d, answer: .fractionOfContainer(0.5)))
    }

    func testShotAndGlassSizesMatchTheContract() {
        let spirit = drink(type: .spirit, size: 750, abv: 40, container: .bottle)
        XCTAssertEqual(ServingPlanner.volumeDrunkMl(for: spirit, answer: .servings(1)) ?? -1, 44.36, accuracy: 0.001)
        XCTAssertEqual(ServingPlanner.volumeDrunkMl(for: spirit, answer: .servings(3)) ?? -1, 133.08, accuracy: 0.001)
        let wine = drink(type: .wine, size: 750, abv: 12, container: .bottle)
        XCTAssertEqual(ServingPlanner.volumeDrunkMl(for: wine, answer: .servings(1)) ?? -1, 147.87, accuracy: 0.001)
        XCTAssertEqual(ServingPlanner.volumeDrunkMl(for: wine, answer: .servings(2)) ?? -1, 295.74, accuracy: 0.001)
    }

    func testMultiServeCustomAmountsInMlAndOunces() {
        let spirit = drink(type: .spirit, size: 750, abv: 40, container: .bottle)
        XCTAssertEqual(ServingPlanner.volumeDrunkMl(for: spirit, answer: .customMl(90)) ?? -1, 90, accuracy: 0.001)
        // 1.5 fl oz is the contract's shot (44.36 mL)
        XCTAssertEqual(ServingPlanner.volumeDrunkMl(for: spirit, answer: .customFlOz(1.5)) ?? -1, 44.36, accuracy: 0.01)
    }

    func testMultiServeRejectsZeroNegativeNonFiniteAndWholeContainer() {
        let spirit = drink(type: .spirit, size: 750, abv: 40, container: .bottle)
        for bad in [ServingAnswer.servings(0), .servings(-1), .customMl(0), .customMl(-5),
                    .customFlOz(0), .servings(.nan), .customMl(.infinity), .wholeContainer,
                    .containers(1), .fractionOfContainer(0.5)] {
            XCTAssertNil(ServingPlanner.volumeDrunkMl(for: spirit, answer: bad), "\(bad)")
        }
    }

    func testWholeContainerDefaultAndLowering() {
        let can = drink(size: 354.88, container: .can)
        XCTAssertEqual(ServingPlanner.volumeDrunkMl(for: can, answer: .wholeContainer) ?? -1, 354.88, accuracy: 0.001)
        XCTAssertEqual(ServingPlanner.volumeDrunkMl(for: can, answer: .fractionOfContainer(0.5)) ?? -1, 177.44, accuracy: 0.001)
        XCTAssertEqual(ServingPlanner.volumeDrunkMl(for: can, answer: .fractionOfContainer(1)) ?? -1, 354.88, accuracy: 0.001)
        XCTAssertEqual(ServingPlanner.volumeDrunkMl(for: can, answer: .customMl(100)) ?? -1, 100, accuracy: 0.001)
        XCTAssertEqual(ServingPlanner.volumeDrunkMl(for: can, answer: .customFlOz(4)) ?? -1, 118.294, accuracy: 0.001)
    }

    func testLoweringCannotRaiseOrZeroTheAmount() {
        let can = drink(size: 354.88, container: .can)
        for bad in [ServingAnswer.fractionOfContainer(0), .fractionOfContainer(-0.5), .fractionOfContainer(1.5),
                    .customMl(0), .customMl(400), .customFlOz(13), .fractionOfContainer(.nan),
                    .containers(2), .servings(1)] {
            XCTAssertNil(ServingPlanner.volumeDrunkMl(for: can, answer: bad), "\(bad)")
        }
    }
}

import XCTest
import BACKit
import NightKit
@testable import TrophyKit

// Every expected value is transcribed from testdata/trophies/expected_values.md (case id in each
// test name or comment) or from docs/CONTRACTS.md "Stretch 1b". None is computed by the code under test.

private let gmt6 = TimeZone(secondsFromGMT: -6 * 3600)!
private let utc = TimeZone(secondsFromGMT: 0)!
private let localMidnight: TimeInterval = 1_799_992_800            // Jan 15 2027 00:00 at GMT-6
private func L(_ h: Double) -> Date { Date(timeIntervalSince1970: localMidnight + h * 3600) }
private let T = L(20)
private func at(_ hours: Double) -> Date { T.addingTimeInterval(hours * 3600) }

final class PersonalTrophyTests: XCTestCase {
    private func night(peak: BACLabel, drinks: Int, start: Date = L(20), end: Date = L(25),
                       reason: EndReason = .button) -> PersonalNight {
        PersonalNight(startedAt: start, endedAt: end, endReason: reason, peak: peak, alcoholicDrinkCount: drinks)
    }
    private func won(_ n: PersonalNight, _ z: TimeZone = gmt6) -> Set<TrophyId> { Trophies.personal(n, timeZone: z) }

    func testP1UntouchedLiverWithNoAlcohol() {
        XCTAssertTrue(won(night(peak: .sober, drinks: 0)).contains(.untouchedLiver))
    }
    func testP2AlcoholMeansNoUntouchedLiver() {
        XCTAssertFalse(won(night(peak: .sober, drinks: 3)).contains(.untouchedLiver))
    }
    func testP3Buzzed() {
        let w = won(night(peak: .buzzed, drinks: 2))
        XCTAssertTrue(w.contains(.buzzingForJoy)); XCTAssertFalse(w.contains(.goldilocksZone))
    }
    func testP4TipsyIsNeither() {
        let w = won(night(peak: .tipsy, drinks: 3))
        XCTAssertFalse(w.contains(.buzzingForJoy)); XCTAssertFalse(w.contains(.goldilocksZone))
    }
    func testP5Drunk() {
        let w = won(night(peak: .drunk, drinks: 4))
        XCTAssertTrue(w.contains(.goldilocksZone)); XCTAssertFalse(w.contains(.buzzingForJoy))
    }
    func testP6OtherLevelsGetNeither() {
        for label in [BACLabel.veryDrunk, .blackoutRisk, .dangerous, .sober] {
            let w = won(night(peak: label, drinks: 4))
            XCTAssertFalse(w.contains(.goldilocksZone), "\(label)")
            XCTAssertFalse(w.contains(.buzzingForJoy), "\(label)")
        }
    }
    func testP7P8NoDrinkCountMinimum() {
        XCTAssertTrue(won(night(peak: .drunk, drinks: 1)).contains(.goldilocksZone))
        XCTAssertTrue(won(night(peak: .buzzed, drinks: 1)).contains(.buzzingForJoy))
    }
    func testP9GoldilocksAndCinderellaTogether() {
        XCTAssertEqual(won(night(peak: .drunk, drinks: 3, start: L(20), end: L(23))),
                       [.goldilocksZone, .cinderellaAward])
    }

    // Cinderella (C1 to C9)
    func testC1EndedBeforeMidnight() { XCTAssertTrue(won(night(peak: .tipsy, drinks: 2, start: L(20), end: L(23.5))).contains(.cinderellaAward)) }
    func testC2EndedAfterMidnight() { XCTAssertFalse(won(night(peak: .tipsy, drinks: 2, start: L(20), end: L(24.5))).contains(.cinderellaAward)) }
    func testC3EndedExactlyAtMidnight() { XCTAssertFalse(won(night(peak: .tipsy, drinks: 2, start: L(20), end: L(24))).contains(.cinderellaAward)) }
    func testC4InactivityEndDoesNotCount() {
        XCTAssertFalse(won(night(peak: .tipsy, drinks: 2, start: L(20), end: L(23), reason: .inactivity)).contains(.cinderellaAward))
    }
    func testC5StartBeforeSixAmNeverQualifies() { XCTAssertFalse(won(night(peak: .tipsy, drinks: 2, start: L(24.5), end: L(27))).contains(.cinderellaAward)) }
    func testC6StartAtSixAmIsAllowed() { XCTAssertTrue(won(night(peak: .tipsy, drinks: 2, start: L(6), end: L(11))).contains(.cinderellaAward)) }
    func testC7StartAt0559IsNot() { XCTAssertFalse(won(night(peak: .tipsy, drinks: 2, start: L(5) .addingTimeInterval(59 * 60), end: L(11))).contains(.cinderellaAward)) }
    func testC8OneSecondBeforeMidnight() {
        XCTAssertTrue(won(night(peak: .tipsy, drinks: 2, start: L(20), end: L(24).addingTimeInterval(-1))).contains(.cinderellaAward))
    }
    func testC9TimeZoneMatters() {
        let n = night(peak: .tipsy, drinks: 2, start: L(20), end: L(23.5))
        XCTAssertTrue(won(n, gmt6).contains(.cinderellaAward))
        XCTAssertFalse(won(n, utc).contains(.cinderellaAward))   // 02:00 UTC start is before 6:00 local
    }
}

// MARK: circle trophies

private func beer(_ id: String, _ t: Date) -> DrinkRecord { DrinkRecord(id: id, time: t, name: "Beer", drinkType: "beer", sizeMl: 100, abvPercent: 10) }
private func double(_ id: String, _ t: Date) -> DrinkRecord { DrinkRecord(id: id, time: t, name: "Double", drinkType: "beer", sizeMl: 200, abvPercent: 10) }
private func water(_ id: String, _ t: Date, ml: Double) -> DrinkRecord { DrinkRecord(id: id, time: t, name: "Water", drinkType: "water", sizeMl: ml, abvPercent: 0) }
private func unsure(_ id: String, _ t: Date) -> DrinkRecord { DrinkRecord(id: id, time: t, name: "Mystery", drinkType: "other", sizeMl: nil, abvPercent: nil, flag: "unsure") }

private func member(_ uid: String, drinks: [DrinkRecord], ended: Date?, reason: EndReason? = .button, last: Date? = nil) -> CircleMemberNight {
    CircleMemberNight(night: NightSource(id: "n-\(uid)", ownerUid: uid, startedAt: T, lastActivityAt: last ?? ended ?? T,
                                         endedAt: ended, endReason: ended == nil ? nil : reason, circleIds: ["ABCD2345"],
                                         snapshotBAC: 0.05, snapshotAsOf: T), drinks: drinks)
}

private func scenarioS1() -> [CircleMemberNight] {
    [member("alice", drinks: [beer("a1", at(1)), beer("a2", at(1 + 10.0 / 60)), beer("a3", at(3)), water("aw", at(2), ml: 500)], ended: at(4)),
     member("bob", drinks: [double("b1", at(0.5)), double("b2", at(2)), water("bw1", at(1), ml: 250), water("bw2", at(2), ml: 250)], ended: at(3)),
     member("carol", drinks: [beer("c1", at(1)), beer("c2", at(1.5)), water("cw", at(4), ml: 300)], ended: at(11), reason: .inactivity, last: at(5))]
}

final class CircleTrophyTests: XCTestCase {
    func testS1Winners() {
        let w = Trophies.circleWinners(scenarioS1())
        XCTAssertEqual(w[.hydroHomie], ["alice", "bob"])
        XCTAssertEqual(w[.heavyweightChampion], ["bob"])
        XCTAssertEqual(w[.speedrunner], ["alice"])
        XCTAssertEqual(w[.earlyCheckout], ["bob"])
        XCTAssertEqual(w[.lastCallLegend], ["carol"])
    }
    func testE1OneMemberGetsNothing() {
        XCTAssertTrue(Trophies.circleWinners([scenarioS1()[0]]).values.allSatisfy { $0.isEmpty })
    }
    func testE2NoWaterAndNoAlcoholMeansNoHydroOrHeavyweight() {
        let w = Trophies.circleWinners([member("alice", drinks: [], ended: at(3)), member("bob", drinks: [], ended: at(4))])
        XCTAssertNil(w[.hydroHomie]); XCTAssertNil(w[.heavyweightChampion])
    }
    func testE3SpeedrunnerNeedsTwoQualifyingMembers() {
        let w = Trophies.circleWinners([member("alice", drinks: [beer("a1", at(1)), beer("a2", at(2))], ended: at(3)),
                                         member("bob", drinks: [beer("b1", at(1))], ended: at(4))])
        XCTAssertNil(w[.speedrunner])
    }
    func testE4E5EarlyCheckoutTieWithinOneSecond() {
        func run(_ bobOffset: TimeInterval) -> Set<String>? {
            Trophies.circleWinners([member("alice", drinks: [], ended: at(3)), member("bob", drinks: [], ended: at(3).addingTimeInterval(bobOffset))])[.earlyCheckout]
        }
        XCTAssertEqual(run(0.5), ["alice", "bob"])
        XCTAssertEqual(run(2), ["alice"])
    }
    func testE6NobodyUsedTheButton() {
        let w = Trophies.circleWinners([member("alice", drinks: [], ended: at(9), reason: .inactivity, last: at(3)),
                                         member("bob", drinks: [], ended: at(10), reason: .inactivity, last: at(4))])
        XCTAssertNil(w[.earlyCheckout])
        XCTAssertEqual(w[.lastCallLegend], ["bob"])
    }
    func testE7UnsureDrinkCountsAsOneStandardDrink() {
        let w = Trophies.circleWinners([member("alice", drinks: [unsure("a1", at(1))], ended: at(3)),
                                         member("bob", drinks: [beer("b1", at(1))], ended: at(4))])
        XCTAssertEqual(w[.heavyweightChampion], ["alice"])
    }
    func testE8HeavyweightTie() {
        let w = Trophies.circleWinners([member("alice", drinks: [beer("a1", at(1))], ended: at(3)),
                                         member("bob", drinks: [beer("b1", at(2))], ended: at(4))])
        XCTAssertEqual(w[.heavyweightChampion], ["alice", "bob"])
    }
    func testE9ZeroGapIsValid() {
        let w = Trophies.circleWinners([member("alice", drinks: [beer("a1", at(1)), beer("a2", at(1))], ended: at(3)),
                                         member("bob", drinks: [beer("b1", at(1)), beer("b2", at(1 + 10.0 / 60))], ended: at(4))])
        XCTAssertEqual(w[.speedrunner], ["alice"])
    }

    // E10 to E12: gating and membership
    private let circle = CircleInfo(id: "ABCD2345", creatorUid: "alice", createdAt: T)
    private func awards(_ uid: String, _ members: [CircleMemberNight], now: Date, removed: Set<String> = [],
                        memberUids: Set<String> = ["alice", "bob", "carol"]) -> Set<TrophyId> {
        Trophies.circleAwards(for: uid, circle: circle, members: members, memberUids: memberUids, removed: removed, now: now)
    }
    func testE10CircleNotEndedAwardsNothing() {
        var m = scenarioS1()
        m[2] = member("carol", drinks: [], ended: nil, last: at(10.5))     // still active at now = at(11)
        for uid in ["alice", "bob", "carol"] { XCTAssertTrue(awards(uid, m, now: at(11)).isEmpty, uid) }
    }
    func testE11EndedCircleGivesEachMemberTheirOwn() {
        let now = at(20)                                                  // 6 h after carol's last activity
        XCTAssertEqual(awards("alice", scenarioS1(), now: now), [.hydroHomie, .speedrunner])
        XCTAssertEqual(awards("bob", scenarioS1(), now: now), [.hydroHomie, .heavyweightChampion, .earlyCheckout])
        XCTAssertEqual(awards("carol", scenarioS1(), now: now), [.lastCallLegend])
    }
    func testE12RemovedMemberIsIgnored() {
        // Without bob: hydro alice 500 vs carol 300 -> alice; heavyweight alice 23.67 vs carol 15.78 -> alice
        let a = awards("alice", scenarioS1(), now: at(20), removed: ["bob"], memberUids: ["alice", "carol"])
        XCTAssertTrue(a.contains(.heavyweightChampion)); XCTAssertTrue(a.contains(.hydroHomie))
        XCTAssertTrue(awards("bob", scenarioS1(), now: at(20), removed: ["bob"], memberUids: ["alice", "carol"]).isEmpty)
    }
}

final class AwardWriteTests: XCTestCase {
    func testWriteShape() {
        XCTAssertEqual(Trophies.awardWrites(uid: "alice", nightId: "n1", trophies: [.goldilocksZone], existingAwardIds: []),
                       [FirestoreWrite(path: "users/alice/trophies/n1_goldilocks_zone", op: .create,
                                       fields: ["trophyId": .string("goldilocks_zone"), "nightId": .string("n1"), "earnedAt": .serverTimestamp])])
    }
    func testExistingAwardIsSkipped() {
        let w = Trophies.awardWrites(uid: "alice", nightId: "n1", trophies: [.goldilocksZone, .cinderellaAward],
                                     existingAwardIds: ["n1_cinderella_award"])
        XCTAssertEqual(w.map(\.path), ["users/alice/trophies/n1_goldilocks_zone"])
    }
    func testNothingNewWritesNothing() {
        XCTAssertTrue(Trophies.awardWrites(uid: "alice", nightId: "n1", trophies: [.cinderellaAward],
                                           existingAwardIds: ["n1_cinderella_award"]).isEmpty)
    }
    func testOrderIsSortedByRawId() {
        let w = Trophies.awardWrites(uid: "a", nightId: "n1", trophies: [.untouchedLiver, .cinderellaAward, .hydroHomie], existingAwardIds: [])
        XCTAssertEqual(w.map(\.path), ["users/a/trophies/n1_cinderella_award", "users/a/trophies/n1_hydro_homie", "users/a/trophies/n1_untouched_liver"])
    }
}

final class CountAndLabelTests: XCTestCase {
    func testCounts() {
        XCTAssertEqual(Trophies.counts([.hydroHomie, .hydroHomie, .hydroHomie, .goldilocksZone]), [.hydroHomie: 3, .goldilocksZone: 1])
    }
    func testTitles() {
        let expected: [TrophyId: String] = [
            .untouchedLiver: "The Untouched Liver", .hydroHomie: "The Hydro Homie", .buzzingForJoy: "Buzzing for Joy",
            .goldilocksZone: "The Goldilocks Zone", .heavyweightChampion: "The Heavyweight Champion",
            .speedrunner: "The Speedrunner", .earlyCheckout: "The Early Checkout",
            .cinderellaAward: "The Cinderella Award", .lastCallLegend: "Last Call Legend"]
        XCTAssertEqual(Set(expected.keys), Set(TrophyId.allCases))
        for (id, title) in expected { XCTAssertEqual(Trophies.title(id), title) }
    }
    func testLabelSuffix() {
        XCTAssertEqual(Trophies.label(.hydroHomie, count: 3), "The Hydro Homie x3")
        XCTAssertEqual(Trophies.label(.hydroHomie, count: 1), "The Hydro Homie")
        XCTAssertEqual(Trophies.label(.hydroHomie, count: 12), "The Hydro Homie x12")
    }
}

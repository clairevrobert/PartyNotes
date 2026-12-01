import XCTest
import BACKit
@testable import NightKit

// Every expected value is transcribed from testdata/circle/expected_values.md (case id in
// each comment) or from CONTRACTS.md section 3. None is computed by the code under test.

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
private func at(_ s: TimeInterval) -> Date { t0.addingTimeInterval(s) }
private let hour: TimeInterval = 3600
private let day: TimeInterval = 24 * 3600

private struct SeededRNG: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {   // SplitMix64
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

private let circle = CircleInfo(id: "ABCD2345", creatorUid: "alice", createdAt: t0)

private func night(id: String = "n1", owner: String = "alice", started: Date = t0,
                   last: Date = t0, ended: Date? = nil, circles: [String] = [],
                   bac: Double = 0.100, asOf: Date = t0) -> NightSource {
    NightSource(id: id, ownerUid: owner, startedAt: started, lastActivityAt: last,
                endedAt: ended, circleIds: circles, snapshotBAC: bac, snapshotAsOf: asOf)
}

private func beer(_ id: String = "d1", time: Date = t0) -> DrinkRecord {
    DrinkRecord(id: id, time: time, name: "Beer", drinkType: "beer",
                sizeMl: 354.88, abvPercent: 5, photoPath: "drinkPhotos/alice/n1/\(id).jpg", gramsBasis: "ai")
}

final class CircleCodeTests: XCTestCase {
    // C6
    func testCodeIsEightCharsFromAlphabetWithoutLookAlikes() {
        var rng = SeededRNG(state: 42)
        let allowed = Set("123456789ABCDEFGHJKLMNPQRSTUVWXYZ")
        for _ in 0..<200 {
            let code = CircleRules.generateCode(using: &rng)
            XCTAssertEqual(code.count, 8)
            XCTAssertTrue(Set(code).isSubset(of: allowed), code)
        }
    }

    // Claire, Dec 1: typed codes are case-insensitive (uppercased) and trimmed.
    func testTypedCodeIsTrimmedAndUppercased() {
        XCTAssertEqual(CircleRules.normalizeCode("abcd2345"), "ABCD2345")
        XCTAssertEqual(CircleRules.normalizeCode("  ab1l2345\n"), "AB1L2345")
        XCTAssertEqual(CircleRules.normalizeCode("ABCD2345"), "ABCD2345")
    }

    // Claire, Dec 1: L and 1 are allowed; 0, O and I are not.
    func testAlphabetContainsLAndOneButNotZeroOrI() {
        XCTAssertEqual(CircleRules.codeAlphabet, "123456789ABCDEFGHJKLMNPQRSTUVWXYZ")
        XCTAssertTrue(CircleRules.codeAlphabet.contains("L"))
        XCTAssertTrue(CircleRules.codeAlphabet.contains("1"))
        for c in "0OI" { XCTAssertFalse(CircleRules.codeAlphabet.contains(c)) }
    }

    func testCodesDiffer() {
        var rng = SeededRNG(state: 7)
        let a = CircleRules.generateCode(using: &rng)
        let b = CircleRules.generateCode(using: &rng)
        XCTAssertNotEqual(a, b)
    }

    // CONTRACTS: on a collision the creator generates a new code and tries again.
    func testCollisionRetries() {
        var rng = SeededRNG(state: 99)
        var probe = rng
        let taken = CircleRules.generateCode(using: &probe)
        var calls = 0
        let code = CircleRules.generateUniqueCode(using: &rng) { c in calls += 1; return c == taken }
        XCTAssertNotEqual(code, taken)
        XCTAssertEqual(code.count, 8)
        XCTAssertEqual(calls, 2)
    }
}

final class CircleMembershipTests: XCTestCase {
    // CONTRACTS: circle doc and the creator's members doc go in one batch.
    func testCreateWritesCircleAndCreatorMemberTogether() {
        let w = CircleRules.create(code: "ABCD2345", creatorUid: "alice", displayName: "Alice")
        XCTAssertEqual(w.map(\.path).sorted(), ["circles/ABCD2345", "circles/ABCD2345/members/alice"])
        let c = w.first { $0.path == "circles/ABCD2345" }
        XCTAssertEqual(c?.op, .create)   // only if the ID does not exist
        XCTAssertEqual(c?.fields["creatorUid"], .string("alice"))
        XCTAssertEqual(c?.fields["createdAt"], .serverTimestamp)
        let m = w.first { $0.path.hasSuffix("members/alice") }
        XCTAssertEqual(m?.fields["displayName"], .string("Alice"))
        XCTAssertNotNil(m?.fields["joinedAt"])
    }

    func testJoinWritesOnlyOwnMemberDoc() throws {
        let w = try CircleRules.join(circleId: "ABCD2345", uid: "bob", displayName: "Bob",
                                     knownCircle: nil, removed: false, ended: false, now: at(hour))
        XCTAssertEqual(w.map(\.path), ["circles/ABCD2345/members/bob"])
        XCTAssertEqual(w.first?.op, .create)
        XCTAssertEqual(w.first?.fields["displayName"], .string("Bob"))
    }

    // C4a, C4b
    func testJoinWindowIsUnderThreeDays() throws {
        XCTAssertNoThrow(try CircleRules.join(circleId: circle.id, uid: "bob", displayName: "Bob",
            knownCircle: circle, removed: false, ended: false, now: at(3 * day - 1)))
        XCTAssertThrowsError(try CircleRules.join(circleId: circle.id, uid: "bob", displayName: "Bob",
            knownCircle: circle, removed: false, ended: false, now: at(3 * day))) {
            XCTAssertEqual($0 as? CircleError, .circleTooOld)
        }
        XCTAssertTrue(CircleRules.canJoin(circle: circle, removed: [], uid: "bob", ended: false, now: at(3 * day - 1)))
        XCTAssertFalse(CircleRules.canJoin(circle: circle, removed: [], uid: "bob", ended: false, now: at(3 * day)))
    }

    // C4c
    func testRemovedUserCannotRejoin() {
        XCTAssertThrowsError(try CircleRules.join(circleId: circle.id, uid: "bob", displayName: "Bob",
            knownCircle: circle, removed: true, ended: false, now: at(hour))) {
            XCTAssertEqual($0 as? CircleError, .removed)
        }
        XCTAssertFalse(CircleRules.canJoin(circle: circle, removed: ["bob"], uid: "bob", ended: false, now: at(hour)))
    }

    // C4f
    func testEndedCircleCodeStopsWorking() {
        XCTAssertThrowsError(try CircleRules.join(circleId: circle.id, uid: "bob", displayName: "Bob",
            knownCircle: circle, removed: false, ended: true, now: at(hour))) {
            XCTAssertEqual($0 as? CircleError, .circleEnded)
        }
    }

    // CONTRACTS: Remove = creator deletes members/{uid} and creates removed/{uid}.
    func testCreatorRemovesMember() throws {
        let w = try CircleRules.remove(circle: circle, actor: "alice", target: "bob", now: at(hour))
        XCTAssertEqual(w.count, 2)
        XCTAssertEqual(w.first { $0.path == "circles/ABCD2345/members/bob" }?.op, .delete)
        let r = w.first { $0.path == "circles/ABCD2345/removed/bob" }
        XCTAssertEqual(r?.op, .create)
        XCTAssertNotNil(r?.fields["removedAt"])
    }

    // Access rules, test 6: only the creator can remove a member.
    func testOnlyCreatorCanRemove() {
        for actor in ["bob", "carol", "target"] {
            XCTAssertThrowsError(try CircleRules.remove(circle: circle, actor: actor, target: "target", now: at(hour))) {
                XCTAssertEqual($0 as? CircleError, .notCreator, actor)
            }
        }
    }

    func testLeaveDeletesOnlyOwnMemberDoc() {
        let w = CircleRules.leave(circleId: "ABCD2345", uid: "bob")
        XCTAssertEqual(w.map(\.path), ["circles/ABCD2345/members/bob"])
        XCTAssertEqual(w.first?.op, .delete)
    }

    func testMembershipStates() {
        XCTAssertEqual(CircleView.membership(uid: "a", members: ["a"], removed: []), .member)
        XCTAssertEqual(CircleView.membership(uid: "b", members: ["a"], removed: ["b"]), .removed)
        XCTAssertEqual(CircleView.membership(uid: "c", members: ["a"], removed: ["b"]), .notMember)
    }
}

final class CircleEndedTests: XCTestCase {
    private func ended(_ nights: [MemberNight], members: Set<String>, removed: Set<String> = [], now: Date) -> Bool {
        CircleRules.isEnded(circle: circle, memberNights: nights, members: members, removed: removed, now: now)
    }

    // C3a
    func testAllEndedMeansEnded() {
        let n = [MemberNight(uid: "alice", lastActivityAt: t0, endedAt: at(hour)),
                 MemberNight(uid: "bob", lastActivityAt: t0, endedAt: at(hour))]
        XCTAssertTrue(ended(n, members: ["alice", "bob"], now: at(2 * hour)))
    }

    // C3b
    func testOneOpenNightMeansActive() {
        let now = at(10 * hour)
        let n = [MemberNight(uid: "alice", lastActivityAt: t0, endedAt: at(hour)),
                 MemberNight(uid: "bob", lastActivityAt: now.addingTimeInterval(-(6 * hour - 60)))]
        XCTAssertFalse(ended(n, members: ["alice", "bob"], now: now))
    }

    // C3c
    func testSixHoursSinceActivityCountsAsEnded() {
        let now = at(10 * hour)
        let n = [MemberNight(uid: "alice", lastActivityAt: t0, endedAt: at(hour)),
                 MemberNight(uid: "bob", lastActivityAt: now.addingTimeInterval(-6 * hour))]
        XCTAssertTrue(ended(n, members: ["alice", "bob"], now: now))
    }

    // C3d
    func testRemovedMembersAreIgnored() {
        let n = [MemberNight(uid: "alice", lastActivityAt: t0, endedAt: at(hour)),
                 MemberNight(uid: "bob", lastActivityAt: t0, endedAt: at(hour)),
                 MemberNight(uid: "dan", lastActivityAt: at(2 * hour))]   // open, but removed
        XCTAssertTrue(ended(n, members: ["alice", "bob"], removed: ["dan"], now: at(3 * hour)))
    }

    // C3e, C3f
    func testThreeDayCap() {
        let open = [MemberNight(uid: "alice", lastActivityAt: at(3 * day - hour))]
        XCTAssertTrue(ended(open, members: ["alice"], now: at(3 * day)))
        XCTAssertFalse(ended(open, members: ["alice"], now: at(3 * day - 1)))
    }

    // C3g, C3h (Claire: a circle with no nights is active until the 3-day cap)
    func testNoNightsYetIsActiveUntilCap() {
        XCTAssertFalse(ended([], members: ["alice", "bob"], now: at(hour)))
        XCTAssertTrue(ended([], members: ["alice", "bob"], now: at(3 * day)))
    }
}

final class SharingGuardTests: XCTestCase {
    // C4d, C4e
    func testNightMayStartUpToTwelveHoursBeforeCircle() {
        XCTAssertTrue(CircleRules.canShare(nightStartedAt: at(-12 * hour), circle: circle, ended: false, now: at(hour)))
        XCTAssertFalse(CircleRules.canShare(nightStartedAt: at(-12 * hour - 1), circle: circle, ended: false, now: at(hour)))
    }

    func testCannotShareIntoEndedOrOldCircle() {
        XCTAssertFalse(CircleRules.canShare(nightStartedAt: t0, circle: circle, ended: true, now: at(hour)))
        XCTAssertFalse(CircleRules.canShare(nightStartedAt: t0, circle: circle, ended: false, now: at(3 * day)))
    }

    func testAttachThrowsWhenGuardFails() {
        let n = night(started: at(-13 * hour))
        XCTAssertThrowsError(try NightSync.attach(n, drinks: [], to: circle, ended: false, now: at(hour))) {
            XCTAssertEqual($0 as? CircleError, .cannotShare)
        }
    }

    // CONTRACTS: joining while a night is active attaches it: circleIds gets the code,
    // a mirror night and the drinks are created.
    func testAttachAddsCircleIdAndMirrorsNightAndDrinks() throws {
        let n = night(circles: [])
        let (updated, w) = try NightSync.attach(n, drinks: [beer("d1"), beer("d2")], to: circle, ended: false, now: at(hour))
        XCTAssertEqual(updated.circleIds, ["ABCD2345"])
        let paths = Set(w.map(\.path))
        XCTAssertTrue(paths.contains("circles/ABCD2345/nights/n1"))
        XCTAssertTrue(paths.contains("circles/ABCD2345/nights/n1/drinks/d1"))
        XCTAssertTrue(paths.contains("circles/ABCD2345/nights/n1/drinks/d2"))
        XCTAssertTrue(paths.contains("users/alice/nights/n1"))   // circleIds on the source
        XCTAssertEqual(w.first { $0.path == "users/alice/nights/n1" }?.fields["circleIds"], .stringArray(["ABCD2345"]))
    }
}

final class MirrorBatchTests: XCTestCase {
    // C5: source night + one mirror per circle.
    func testNightWritesAreSourcePlusOneMirrorPerCircle() {
        let w = NightSync.nightWrites(night(circles: ["AAAA2222", "BBBB3333"]))
        XCTAssertEqual(Set(w.map(\.path)), ["users/alice/nights/n1",
                                            "circles/AAAA2222/nights/n1",
                                            "circles/BBBB3333/nights/n1"])
        XCTAssertEqual(w.count, 3)
    }

    func testNoCirclesMeansOnlySource() {
        XCTAssertEqual(NightSync.nightWrites(night()).map(\.path), ["users/alice/nights/n1"])
    }

    // C5: a drink add with 2 circles is 6 writes.
    func testAddDrinkWithTwoCirclesIsSixWrites() {
        let w = NightSync.addDrink(beer(), to: night(circles: ["AAAA2222", "BBBB3333"]))
        XCTAssertEqual(w.count, 6)
        XCTAssertEqual(Set(w.map(\.path)), [
            "users/alice/nights/n1", "users/alice/nights/n1/drinks/d1",
            "circles/AAAA2222/nights/n1", "circles/AAAA2222/nights/n1/drinks/d1",
            "circles/BBBB3333/nights/n1", "circles/BBBB3333/nights/n1/drinks/d1"])
    }

    // C5 + CONTRACTS section 3/4: exact mirror fields, nothing private.
    func testMirrorFieldsAreExactlyTheContractLists() {
        let w = NightSync.addDrink(beer(), to: night(circles: ["AAAA2222"]))
        let md = w.first { $0.path == "circles/AAAA2222/nights/n1/drinks/d1" }
        XCTAssertEqual(Set(md.map { Array($0.fields.keys) } ?? []), ["time", "name", "drinkType", "sizeMl", "abvPercent", "flag"])
        XCTAssertEqual(md?.fields["sizeMl"], .double(354.88))
        XCTAssertEqual(md?.fields["abvPercent"], .double(5))
        let mn = w.first { $0.path == "circles/AAAA2222/nights/n1" }
        XCTAssertEqual(Set(mn.map { Array($0.fields.keys) } ?? []),
                       ["ownerUid", "startedAt", "lastActivityAt", "endedAt", "endReason", "checkedInAt", "snapshot"])
        XCTAssertEqual(mn?.fields["snapshot"], .map(["bac": .double(0.100), "asOf": .timestamp(t0)]))
    }

    func testSourceDrinkKeepsPhotoPathAndBasis() {
        let w = NightSync.addDrink(beer(), to: night())
        let sd = w.first { $0.path == "users/alice/nights/n1/drinks/d1" }
        XCTAssertEqual(sd?.fields["photoPath"], .string("drinkPhotos/alice/n1/d1.jpg"))
        XCTAssertEqual(sd?.fields["gramsBasis"], .string("ai"))
    }

    // The owner's own copy keeps the logged grams (Phase 2 reloads them); mirrors never get it.
    func testSourceDrinkKeepsGramsAndMirrorDoesNot() {
        var d = beer()
        d.grams = 14.0
        let w = NightSync.addDrink(d, to: night(circles: ["AAAA2222"]))
        XCTAssertEqual(w.first { $0.path == "users/alice/nights/n1/drinks/d1" }?.fields["grams"], .double(14.0))
        XCTAssertNil(w.first { $0.path == "circles/AAAA2222/nights/n1/drinks/d1" }?.fields["grams"])
    }

    func testNoWeightOrSexInAnyWrite() {
        let all = NightSync.addDrink(beer(), to: night(circles: ["AAAA2222"])) +
                  NightSync.nightWrites(night(circles: ["AAAA2222"]))
        for w in all {
            XCTAssertNil(w.fields["weightLbs"]); XCTAssertNil(w.fields["sex"])
            XCTAssertFalse(w.path.contains("private"))
        }
    }

    func testDeleteDrinkRemovesSourceAndMirrors() {
        let w = NightSync.deleteDrink(id: "d1", from: night(circles: ["AAAA2222"]))
        let deletes = w.filter { $0.op == .delete }.map(\.path)
        XCTAssertEqual(Set(deletes), ["users/alice/nights/n1/drinks/d1", "circles/AAAA2222/nights/n1/drinks/d1"])
    }
}

final class EndAndCheckInTests: XCTestCase {
    // CONTRACTS: End the night sets endedAt and reason "button" on the source and every mirror.
    func testEndNightWritesSourceAndEveryMirror() {
        let (n, w) = NightSync.endNight(night(circles: ["AAAA2222", "BBBB3333"]), now: at(2 * hour))
        XCTAssertEqual(n.endedAt, at(2 * hour))
        XCTAssertEqual(n.endReason, .button)
        XCTAssertEqual(Set(w.map(\.path)), ["users/alice/nights/n1", "circles/AAAA2222/nights/n1", "circles/BBBB3333/nights/n1"])
        for x in w {
            XCTAssertEqual(x.fields["endedAt"], .timestamp(at(2 * hour)))
            XCTAssertEqual(x.fields["endReason"], .string("button"))
        }
    }

    // CONTRACTS: check-in sets checkedInAt on the source and every mirror; it is activity.
    func testCheckInWritesSourceAndEveryMirror() {
        let (n, w) = NightSync.checkIn(night(circles: ["AAAA2222"]), now: at(hour))
        XCTAssertEqual(n.checkedInAt, at(hour))
        XCTAssertEqual(n.lastActivityAt, at(hour))
        XCTAssertEqual(Set(w.map(\.path)), ["users/alice/nights/n1", "circles/AAAA2222/nights/n1"])
        for x in w { XCTAssertEqual(x.fields["checkedInAt"], .timestamp(at(hour))) }
    }

    // Check E on open, now with mirrors (E2: exactly 6 h is ended, endedAt = last + 6 h).
    func testOpenAtExactlySixHoursEndsByInactivity() {
        let n = night(last: t0, circles: ["AAAA2222"])
        let (u, w) = NightSync.evaluateOnOpen(n, now: at(6 * hour))
        XCTAssertEqual(u.endedAt, at(6 * hour))
        XCTAssertEqual(u.endReason, .inactivity)
        XCTAssertEqual(Set(w.map(\.path)), ["users/alice/nights/n1", "circles/AAAA2222/nights/n1"])
        for x in w { XCTAssertEqual(x.fields["endReason"], .string("inactivity")) }
    }

    // E1: 5 h 59 min 59 s is not ended; nothing is written.
    func testOpenJustUnderSixHoursWritesNothing() {
        let n = night(last: t0, circles: ["AAAA2222"])
        let (u, w) = NightSync.evaluateOnOpen(n, now: at(6 * hour - 1))
        XCTAssertNil(u.endedAt)
        XCTAssertTrue(w.isEmpty)
    }

    func testOpenOnAlreadyEndedNightWritesNothing() {
        let n = night(last: t0, ended: at(hour), circles: ["AAAA2222"])
        XCTAssertTrue(NightSync.evaluateOnOpen(n, now: at(20 * hour)).writes.isEmpty)
    }

    // The owner reopens late: endedAt is last + 6 h, not "now".
    func testLateOpenUsesLastActivityPlusSixHours() {
        let (u, _) = NightSync.evaluateOnOpen(night(last: at(hour)), now: at(30 * hour))
        XCTAssertEqual(u.endedAt, at(7 * hour))
    }
}

final class ViewerDisplayTests: XCTestCase {
    private func shown(_ s: TimeInterval, last: Date = t0, ended: Date? = nil) -> MemberDisplay {
        CircleView.display(night: night(last: last, ended: ended, bac: 0.100, asOf: t0), drinks: [], now: at(s))
    }

    // C2 rows
    func testLabelsFallOnTheViewersScreen() {
        XCTAssertEqual(shown(0).label, .drunk)
        XCTAssertEqual(shown(hour).label, .drunk)
        XCTAssertEqual(shown(2 * hour).label, .tipsy)
        XCTAssertEqual(shown(4 * hour).label, .buzzed)
        XCTAssertEqual(shown(7 * hour).label, .sober)
    }

    func testHoursUntilZero() {
        XCTAssertEqual(shown(0).hoursUntilZero, 6.667, accuracy: 0.001)
        XCTAssertEqual(shown(hour).hoursUntilZero, 5.667, accuracy: 0.001)
        XCTAssertEqual(shown(2 * hour).hoursUntilZero, 4.667, accuracy: 0.001)
        XCTAssertEqual(shown(4 * hour).hoursUntilZero, 2.667, accuracy: 0.001)
        XCTAssertEqual(shown(7 * hour).hoursUntilZero, 0, accuracy: 0.001)
    }

    // CONTRACTS: until the owner writes endedAt, peers treat 6 h of silence as ended.
    func testPeerTreatsSixHoursOfSilenceAsEnded() {
        XCTAssertFalse(shown(6 * hour - 1).isEnded)
        XCTAssertTrue(shown(6 * hour).isEnded)
        XCTAssertTrue(shown(hour, ended: at(30 * 60)).isEnded)
    }

    func testCheckedInShown() {
        var n = night(); n.checkedInAt = at(hour)
        XCTAssertTrue(CircleView.display(night: n, drinks: [], now: at(2 * hour)).checkedIn)
        XCTAssertFalse(shown(hour).checkedIn)
    }

    // Claire: zero-ABV entries are shown as water, with no effect on levels.
    func testWaterIsMarkedAndOthersAreNot() throws {
        let water = DrinkRecord(id: "w", time: t0, name: "Water", drinkType: "water", sizeMl: 500, abvPercent: 0)
        let d = CircleView.display(night: night(), drinks: [beer(), water], now: at(hour)).drinks
        XCTAssertEqual(d.count, 2)
        XCTAssertFalse(try XCTUnwrap(d.first { $0.name == "Beer" }).isWater)
        XCTAssertTrue(try XCTUnwrap(d.first { $0.name == "Water" }).isWater)
    }

    // C1
    func testGroupTotals() {
        let shot = DrinkRecord(id: "s", time: t0, name: "Shot", drinkType: "spirit", sizeMl: 44.36, abvPercent: 40)
        let water = DrinkRecord(id: "w", time: t0, name: "Water", drinkType: "water", sizeMl: 500, abvPercent: 0)
        let alice = CircleView.totals([beer("a1"), beer("a2")])
        XCTAssertEqual(alice.grams, 28.0, accuracy: 0.05)
        XCTAssertEqual(alice.drinkCount, 2)
        let bob = CircleView.totals([shot, water])
        XCTAssertEqual(bob.grams, 14.0, accuracy: 0.05)
        XCTAssertEqual(bob.drinkCount, 1)
        let group = CircleView.totals([beer("a1"), beer("a2"), shot, water])
        XCTAssertEqual(group.grams, 42.0, accuracy: 0.05)
        XCTAssertEqual(group.drinkCount, 3)
    }

    // CONTRACTS section 2 rule 2: an "unsure" drink is logged as one standard drink (14 g)
    // with no size or ABV. The mirror has no grams field, so viewers must count a drink
    // with no size or no ABV as 14 g (BACKit.standardDrinkGrams = 14, CONTRACTS section 0).
    func testUnsureDrinkWithNoSizeCountsAsOneStandardDrink() {
        let unsure = DrinkRecord(id: "u", time: t0, name: "Standard drink", drinkType: "other",
                                 sizeMl: nil, abvPercent: nil, flag: "unsure")
        let t = CircleView.totals([unsure, beer()])
        XCTAssertEqual(t.grams, 28.0, accuracy: 0.05)   // 14 + 14.0 (beer, C1)
        XCTAssertEqual(t.drinkCount, 2)
    }
}
